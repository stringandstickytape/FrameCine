extends Node

## Favourites and search (ideas #76), the data side; the pane shows them, with the on-pane keyboard for the query.
##
## Favourites: files (and folders) the user starred, newest first.
##   favourites()                 [{path, title, is_dir, added}]
##   is_favourite(path), add_favourite(path, title, is_dir), remove_favourite(path), toggle_favourite(path, is_dir)
##   signal favourites_changed
##
## Search: every word of the query must appear in the name (case and accents ignored; dots, dashes and underscores
## count as spaces). Names that start with the query, and favourites, come first.
##   search_known(query) -> [{path, title, is_dir, source}]   favourites, watch history (resume) and the queue
##   search_folder(root, query)    a local folder and its subfolders, on a worker thread; the answer comes as
##                                 folder_results(query, results); a newer search drops an older one's answer.
##                                 At most MAX_DEPTH levels and MAX_VISITED folders. Shares (smb://) are not walked:
##                                 each listing is a network round trip and the browser holds the connection; their
##                                 known files are still found by search_known.
##   static matches(name, query), static score(name, query)
## Settings: [favourites] items (an array of dictionaries).

const Index := preload("res://scripts/library/library_index.gd")
const Metadata := preload("res://scripts/library/search_metadata.gd")
const VideoSourceFactory := preload("res://scripts/video/video_source_factory.gd")

signal favourites_changed
signal folder_results(query: String, results: Array)

const MAX_DEPTH := 6
const MAX_VISITED := 2000
const MAX_RESULTS := 200

var main: Node3D
var _favs: Array = []
var _search_id := 0
var _tasks: Array[int] = []
var _cancel := Semaphore.new()


func _ready() -> void:
	var stored: Variant = main.settings.get_value("favourites", "items", [])
	_favs = stored if stored is Array else []


func favourites() -> Array:
	return _favs.duplicate(true)


func is_favourite(path: String) -> bool:
	return _index(path) >= 0


func add_favourite(path: String, title := "", is_dir := false) -> void:
	if path == "" or is_favourite(path):
		return
	_favs.push_front({"path": path, "title": title if title != "" else _title(path), "is_dir": is_dir,
			"added": int(Time.get_unix_time_from_system())})
	_store()


func remove_favourite(path: String) -> void:
	var i := _index(path)
	if i >= 0:
		_favs.remove_at(i)
		_store()


func toggle_favourite(path: String, is_dir := false) -> bool:
	if is_favourite(path):
		remove_favourite(path)
		return false
	add_favourite(path, "", is_dir)
	return true


func _index(path: String) -> int:
	for i in _favs.size():
		if str(_favs[i].get("path", "")) == path:
			return i
	return -1


func _store() -> void:
	main.settings.set_value("favourites", "items", _favs.duplicate(true))
	favourites_changed.emit()


static func _title(path: String) -> String:
	var t := path.trim_suffix("/").get_file()
	return t if t != "" else path


## Favourites, watch history and the queue, matched against the query, best first, no duplicates.
func search_known(query: String) -> Array:
	var seen := {}
	var out: Array = []
	var add := func(path: String, title: String, is_dir: bool, source: String) -> void:
		if path == "" or not matches(title + " " + path.trim_suffix("/").get_file(), query):
			return
		if seen.has(path):
			var hit: Dictionary = seen[path]
			if source not in hit.sources:
				hit.sources.append(source)
			return
		out.append({"path": path, "title": title, "is_dir": is_dir, "source": source, "sources": [source],
				"_score": score(title, query) + (100 if source == "favourite" else 0)})
		seen[path] = out.back()
	for f: Dictionary in _favs:
		add.call(str(f["path"]), str(f.get("title", _title(str(f["path"])))), bool(f.get("is_dir", false)), "favourite")
	for e: Dictionary in main.features.resume.recent_entries():
		var title := str(e.get("title", ""))
		add.call(str(e["path"]), title if title != "" else str(e["path"]).get_file(), false, "history")
	for p: String in main.playlist:
		add.call(p, p.get_file() if not p.begins_with("stub://") else p, false, "queue")
	return _ranked(out)


## Walks a local folder on a worker thread; folder_results(query, results) follows (results as search_known's,
## source "folder").
func search_folder(root: String, query: String, include_library := false) -> void:
	_search_id += 1
	_cancel.post()
	_cancel = Semaphore.new()
	var cancel := _cancel
	var id := _search_id
	if (not include_library and not local_path(root)) or query.strip_edges() == "" or (include_library and root == "" and not local_path(Index.root())):
		folder_results.emit(query, [])
		return
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var found := walk_local(root, query, cancel) if include_library else walk(root, query)
		_on_folder_done.call_deferred(id, query, found), false, "search " + root))


func _on_folder_done(id: int, query: String, found: Array) -> void:
	for i in range(_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_tasks[i])
			_tasks.remove_at(i)
	if id == _search_id:
		folder_results.emit(query, found)


static func local_path(path: String) -> bool:
	return path.is_absolute_path() and not path.contains("://") and not path.begins_with("//") \
			and not path.contains("\\") and path.simplify_path().trim_suffix("/") == path.trim_suffix("/")


## Exclude remote mounts reported by Linux too, including shares under a local parent.
static func remote_mounts() -> PackedStringArray:
	var mounts := PackedStringArray()
	if OS.get_name() != "Linux":
		return mounts
	var file := FileAccess.open("/proc/self/mountinfo", FileAccess.READ)
	if file != null:
		while true:
			var line := file.get_line()
			if line == "":
				break
			var kind := line.get_slice(" - ", 1).get_slice(" ", 0)
			if kind in ["cifs", "smb3", "nfs", "nfs4", "fuse.sshfs", "fuse.gvfsd-fuse", "davfs", "autofs", "fuse.rclone"]:
				mounts.append(line.get_slice(" ", 4).replace("\\040", " "))
	return mounts


static func _safe_root(path: String, mounts := remote_mounts()) -> bool:
	if not local_path(path):
		return false
	for mount in mounts:
		if path == mount or path.begins_with(mount + "/"):
			return false
	var dir := path.simplify_path()
	var chain: Array[String] = []
	while dir != dir.get_base_dir():
		chain.push_front(dir)
		dir = dir.get_base_dir()
	for p in chain:
		var parent := DirAccess.open(p.get_base_dir())
		if parent == null or parent.is_link(p.get_file()):
			return false
	return DirAccess.dir_exists_absolute(path)


static func combine(first: Array, second: Array) -> Array:
	var by_path := {}
	for hit: Dictionary in first + second:
		if not by_path.has(hit.path):
			var result := hit.duplicate(true)
			result.sources = result.get("sources", [hit.source])
			by_path[hit.path] = result
			continue
		var existing: Dictionary = by_path[hit.path]
		for source in hit.get("sources", [hit.source]):
			if source not in existing.sources:
				existing.sources.append(source)
		if hit.source == "library" and existing.source != "favourite":
			existing.title = hit.title
	return by_path.values()


static func walk_local(folder: String, query: String, cancel: Semaphore = null) -> Array:
	var library := Index.root()
	var hits := walk(library, query, MAX_DEPTH, MAX_VISITED, MAX_RESULTS, "library", "", cancel)
	if folder != library and not Index.is_inside(folder):
		hits = combine(hits, walk(folder, query, MAX_DEPTH, MAX_VISITED, MAX_RESULTS, "folder", library, cancel))
	return hits


## Breadth first, with bounded metadata reads. Never follow a directory or sidecar link.
static func walk(root: String, query: String, max_depth := MAX_DEPTH, max_visited := MAX_VISITED,
		max_results := MAX_RESULTS, source := "folder", exclude := "", cancel: Semaphore = null) -> Array:
	var out: Array = []
	var words := normalise(query).split(" ", false)
	var mounts := remote_mounts()
	if words.is_empty() or not _safe_root(root, mounts):
		return out
	var queue: Array = [[root, 0, {}]]
	var visited := 0
	var inspected := 0
	while not queue.is_empty() and visited < max_visited and out.size() < max_results:
		if cancel != null and cancel.try_wait():
			cancel.post()
			return []
		var item: Array = queue.pop_front()
		var path := str(item[0])
		var dir := DirAccess.open(path)
		visited += 1
		if dir == null:
			continue
		dir.include_hidden = false
		var parent := Metadata.folder(dir, item[2])
		var title: String = parent.title if parent.title != "" else path.get_file()
		if item[1] > 0 and matches(title + " " + path.get_file() + " " + parent.text, query):
			out.append({"path": path, "title": title, "is_dir": true, "source": source, "_score": score(title, query)})
		if int(item[1]) < max_depth:
			for d in dir.get_directories():
				if visited + queue.size() >= max_visited:
					break
				var p := path.path_join(d)
				if p != exclude and p not in mounts and not dir.is_link(d):
					queue.append([p, int(item[1]) + 1, parent])
		for f in dir.get_files():
			if cancel != null and cancel.try_wait():
				cancel.post()
				return []
			if out.size() >= max_results or inspected >= 20000:
				return _ranked(out)
			if not (VideoSourceFactory.is_video_file(f) or VideoSourceFactory.is_music_file(f)) or dir.is_link(f):
				continue
			inspected += 1
			var info := Metadata.media(dir, f, parent)
			var text := normalise(f + " " + info.title + " " + info.text)
			var matched := true
			for word in words:
				if not text.contains(word):
					matched = false
					break
			if matched:
				out.append({"path": path.path_join(f), "title": info.title, "is_dir": false,
						"source": source, "_score": score(info.title, query)})
	return _ranked(out)


static func _ranked(list: Array) -> Array:
	list.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if x["_score"] != y["_score"]:
			return x["_score"] > y["_score"]
		return str(x["title"]).naturalnocasecmp_to(str(y["title"])) < 0)
	for e: Dictionary in list:
		e.erase("_score")
	return list


static func normalise(text: String) -> String:
	var t := text.to_lower()
	for c in [".", "_", "-", "(", ")", "[", "]", ","]:
		t = t.replace(c, " ")
	# Common accents, so "cafe" finds "Café".
	var from := "àáâäãåèéêëìíîïòóôöõùúûüçñÿ"
	var to := "aaaaaaeeeeiiiiooooouuuucny"
	for i in from.length():
		t = t.replace(from[i], to[i])
	return " ".join(t.split(" ", false))


static func matches(name: String, query: String) -> bool:
	var n := normalise(name)
	var words := normalise(query).split(" ", false)
	if words.is_empty():
		return false
	for w in words:
		if not n.contains(w):
			return false
	return true


## Higher is better: the name starts with the query, then a word starts with it, then anywhere.
static func score(name: String, query: String) -> int:
	var n := normalise(name)
	var q := normalise(query)
	if n.begins_with(q):
		return 3
	if (" " + n).contains(" " + q):
		return 2
	return 1


func _exit_tree() -> void:
	_cancel.post()
	for t in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()
