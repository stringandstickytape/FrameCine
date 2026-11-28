extends RefCounted

## What to watch next, for the companion's turn after a programme (docs/companion.md, "After the programme"): the
## <watch_next> text, built from what the app itself knows, with no network: the next item in the queue (and whether
## it is the next episode of this series), the next episode of this series when the library has it (or that it does
## not), the viewer's "continue watching" entries (title, how far in), and the titles of the shows and films in the
## library (kind, title, year when known; at most MAX_TITLES, the most recently added or watched first). Titles only,
## as the library and the overlay show them: no path and no file name (a file outside the library is named by its
## cleaned-up name, companion_programme.gd clean_name(), never the name itself). With share_library_titles off
## ([companion] share_library_titles), only the next episode of the same series.
##
##   const WatchNext := preload("res://scripts/companion/companion_watch_next.gd")
##   WatchNext.read(current, queue_next, continue_paths, share) -> Dictionary   blocking (NFOs, folders): a worker
##       thread. current: the file just watched; queue_next: the next path in the queue or ""; continue_paths:
##       [{path, position, duration}] (resume.gd continue_watching()); share: the library's titles too.
##       -> {next_episode: {show, label, title, in_library, is_queue_next} or {}, queue_next: {title,
##           is_next_episode} or {}, continue: [{title, position, duration}], cards: [{kind, title, year, keys,
##           added}]}
##   WatchNext.text(data, share, watched: Callable(key) -> Unix seconds or 0) -> String   main thread (the resume
##       data's times are the main thread's); the lines inside <watch_next>
##   WatchNext.title_of(path) -> String   the library's title, else the cleaned-up file name (no extension, no folder)

const LibraryIndex := preload("res://scripts/library/library_index.gd")
const Programme := preload("res://scripts/companion/companion_programme.gd")

## The library's titles sent at most (the most recently added or watched first).
const MAX_TITLES := 300
## Continue-watching entries sent at most.
const MAX_CONTINUE := 10


static func read(current: String, queue_next: String, continue_paths: Array, share: bool) -> Dictionary:
	var out := {"next_episode": next_episode(current), "queue_next": {}, "continue": [], "cards": []}
	var ne: Dictionary = out["next_episode"]
	if queue_next != "":
		var is_next := str(ne.get("path", "")) == queue_next if not ne.is_empty() else _follows(current, queue_next)
		out["queue_next"] = {"title": title_of(queue_next), "is_next_episode": is_next}
		if not ne.is_empty() and is_next:
			ne["is_queue_next"] = true
	if ne.is_empty() and queue_next != "" and bool(out["queue_next"]["is_next_episode"]):
		# Outside the library: the queue's next file is the next episode by its name.
		var c := Programme.clean_name(queue_next.get_file())
		out["next_episode"] = {"show": str(c["show"]), "label": "S%02dE%02d" % [maxi(int(c["series"]), 0),
			int(c["episode"])], "title": str(c["title"]), "in_library": false, "is_queue_next": true,
			"in_queue_only": true}
	if not share:
		return out
	for e: Dictionary in continue_paths:
		var p := str(e.get("path", ""))
		if p == "" or p == current:
			continue
		(out["continue"] as Array).append({"title": title_of(p), "position": float(e.get("position", 0.0)),
			"duration": float(e.get("duration", 0.0))})
		if (out["continue"] as Array).size() >= MAX_CONTINUE:
			break
	var root := LibraryIndex.root()
	if DirAccess.dir_exists_absolute(root):
		var home := LibraryIndex.read(root)
		for c: Dictionary in (home.get("shows", []) as Array) + (home.get("films", []) as Array):
			(out["cards"] as Array).append({"kind": "film" if str(c.get("kind", "")) == "movie" else "show",
				"title": str(c.get("title", "")), "year": int(c.get("year", 0)), "keys": c.get("keys", []),
				"added": _added(str(c.get("path", "")))})
	return out


## The next episode after `current` when it is an episode of the library: {show, label, title, in_library: true, path
## (for comparing with the queue; never sent)}; {show, label: the one after, in_library: false} when the library has
## no later one; {} when the file is not a library episode.
static func next_episode(current: String) -> Dictionary:
	if current == "" or current.contains("://") or not LibraryIndex.is_inside(current):
		return {}
	var d := LibraryIndex.details_for(current)
	if str(d.get("kind", "")) != "episode" or int(d.get("episode", -1)) < 0:
		return {}
	var dir := current.get_base_dir()
	var show_dir := dir if FileAccess.file_exists(dir.path_join(LibraryIndex.SHOW_NFO)) else dir.get_base_dir()
	var view := LibraryIndex.read(show_dir)
	var all: Array = (view.get("episodes", []) as Array).duplicate()
	for s: Dictionary in view.get("seasons", []):
		all.append_array(LibraryIndex.read(str(s["path"])).get("episodes", []))
	all = all.filter(func(e: Dictionary) -> bool: return int(e["episode"]) >= 0)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _order(a) < _order(b))
	var me := -1
	for i in all.size():
		if str(all[i]["path"]) == current:
			me = i
	var show := str(d.get("show", ""))
	if me >= 0 and me + 1 < all.size():
		var n: Dictionary = all[me + 1]
		return {"show": show, "label": str(n["label"]), "title": str(n["title"]), "in_library": true,
			"path": str(n["path"])}
	return {"show": show, "label": "S%02dE%02d" % [maxi(int(d["season"]), 0), int(d["episode"]) + 1], "title": "",
		"in_library": false}


## Specials (season 0) after the seasons, as the library orders them.
static func _order(e: Dictionary) -> int:
	var s := int(e["season"])
	return (s if s != 0 else 99999) * 100000 + int(e["episode"])


## By the names alone: `next` is the episode after `current` (same show, the next number, or the first of the next
## series).
static func _follows(current: String, next: String) -> bool:
	var a := Programme.clean_name(current.get_file())
	var b := Programme.clean_name(next.get_file())
	if int(a["episode"]) < 0 or int(b["episode"]) < 0 or str(a["show"]).to_lower() != str(b["show"]).to_lower():
		return false
	return (int(b["series"]) == int(a["series"]) and int(b["episode"]) == int(a["episode"]) + 1) \
			or (int(b["series"]) == int(a["series"]) + 1 and int(b["episode"]) == 1)


## A folder's newest change, itself or one level down (a new episode lands in a season folder).
static func _added(dir: String) -> int:
	if dir == "":
		return 0
	var t := int(FileAccess.get_modified_time(dir))
	for sub in DirAccess.get_directories_at(dir):
		t = maxi(t, int(FileAccess.get_modified_time(dir.path_join(sub))))
	return t


## What the library calls the file, else its cleaned-up name: "Show S01E02: Title", "Title (2001)", "Show S01E02".
static func title_of(path: String) -> String:
	if path != "" and not path.contains("://") and LibraryIndex.is_inside(path):
		var t := LibraryIndex.title_for(path)
		if t != "":
			return t
	var c := Programme.clean_name(path.get_file())
	var name := str(c["show"])
	if int(c["episode"]) >= 0:
		name = ("%s S%02dE%02d" % [name, maxi(int(c["series"]), 0), int(c["episode"])]).strip_edges()
		if str(c["title"]) != "":
			name += ": " + str(c["title"])
	elif name == "":
		name = str(c["title"])
	return name if name != "" else "(untitled)"


static func text(data: Dictionary, share: bool, watched: Callable) -> String:
	var lines := PackedStringArray()
	var ne: Dictionary = data.get("next_episode", {})
	var qn: Dictionary = data.get("queue_next", {})
	if not ne.is_empty():
		var name := ("%s %s" % [ne["show"], ne["label"]]).strip_edges()
		if bool(ne.get("in_library", false)) or bool(ne.get("in_queue_only", false)):
			var t := name + (": " + str(ne["title"]) if str(ne.get("title", "")) != "" else "")
			var where := "in the library" if bool(ne.get("in_library", false)) else "in the queue"
			lines.append("Next episode of this series: %s (%s%s; not watched yet)." % [t, where,
				", next in the queue: play_next puts it on" if bool(ne.get("is_queue_next", false)) else ""])
		else:
			lines.append("Next episode of this series: %s is not in the library." % name)
	if share:
		if not qn.is_empty() and not bool(qn.get("is_next_episode", false)):
			lines.append("Next in the queue: %s (play_next puts it on)." % qn["title"])
		elif qn.is_empty():
			lines.append("Nothing is next in the queue.")
		var cont: Array = data.get("continue", [])
		if not cont.is_empty():
			lines.append("Continue watching (started, not finished):")
			for e: Dictionary in cont:
				var d := float(e["duration"])
				var how := "%d of %d minutes" % [int(float(e["position"]) / 60.0), roundi(d / 60.0)] if d > 0.0 \
						else "%d minutes in" % int(float(e["position"]) / 60.0)
				lines.append("- %s: %s" % [e["title"], how])
		var cards: Array = (data.get("cards", []) as Array).duplicate()
		for c: Dictionary in cards:
			var w := 0
			for k: Variant in c.get("keys", []):
				w = maxi(w, int(watched.call(str(k))) if watched.is_valid() else 0)
			c["_t"] = maxi(int(c.get("added", 0)), w)
		cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["_t"]) > int(b["_t"]) if int(a["_t"]) != int(b["_t"]) \
					else str(a["title"]).naturalnocasecmp_to(str(b["title"])) < 0)
		if not cards.is_empty():
			lines.append("In the library (%d; the most recently added or watched first):" % mini(cards.size(),
				MAX_TITLES))
			for c: Dictionary in cards.slice(0, MAX_TITLES):
				lines.append("- %s: %s%s" % [c["kind"], c["title"],
					" (%d)" % int(c["year"]) if int(c.get("year", 0)) > 0 else ""])
		else:
			lines.append("The library has no shows or films in it.")
	if lines.is_empty():
		lines.append("Nothing is known about what comes next.")
	return "\n".join(lines)
