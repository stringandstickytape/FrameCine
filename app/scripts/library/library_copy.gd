extends Node

## Copies a file from a saved SMB host into the Library (docs/library.md): the headset has no SMB mount and no smbclient,
## and the login stays in the app, so an assistant names the file and the app reads it. One file at a time, on a worker
## thread. Explicit tablet downloads retain their partial video on interruption. Cancel discards it.
## One-shot assistant copies and local imports clean up on failure. Keeps
## AssistantFetch.KEEP_FREE of the disk free.
##
## The engine's MediaBrowser reads any size in pieces (open_read, fork branch frame/library-copy). An older engine has
## only read_file(), up to 64 MiB in memory: NFOs and pictures, not videos; a bigger file is refused with that reason.
##
##   LibraryCopy.ensure(tree) -> node
##   start(from, to) -> {ok, result | error, refused};  cancel();  status() -> {...} or null (in /state)
##   signal event(data)  {state: started | progress | done | failed | cancelled, name, ...}: the `library_copy` event
## The card shows the progress, with Cancel.

signal event(data: Dictionary)

const AssistantFetch := preload("res://scripts/assistant/assistant_fetch.gd")
const Downloads := preload("res://scripts/library/offline_downloads.gd")
const Manage := preload("res://scripts/library/library_manage.gd")
const LibraryIndex := preload("res://scripts/library/library_index.gd")
const NetworkHosts := preload("res://scripts/net/network_hosts.gd")
const VideoSourceFactory := preload("res://scripts/video/video_source_factory.gd")

const NODE_NAME := "LibraryCopy"
const CARD_ID := "library_copy"
const PROGRESS_EVERY := 1.0
const CHUNK := 4194304
const SPACE_CHECK_EVERY := 268435456
## What else may sit beside the videos.
const OTHER_FILES := ["nfo", "jpg", "jpeg", "png", "webp", "srt", "ass", "ssa", "vtt", "sub", "idx", "sup"]
const MAX_DEPTH := 4

## Tests: () -> a reader with open_read, read_next, close_read, get_last_error.
static var reader_override: Callable

var _thread: Thread
var _mutex := Mutex.new()
## The copy now (shared with the thread under _mutex): from, to, name, path, part, state, bytes, total, reason, cancel.
var _job := {}
var downloads := Downloads.new()
var _last_progress_msec := 0
var _last_bytes := 0


static func ensure(tree: SceneTree) -> Node:
	var n := tree.root.get_node_or_null(NODE_NAME)
	if n != null:
		return n
	if tree.root.has_meta(NODE_NAME) and is_instance_valid(tree.root.get_meta(NODE_NAME)):
		return tree.root.get_meta(NODE_NAME)
	n = (load("res://scripts/library/library_copy.gd") as GDScript).new()
	if LibraryIndex.root_override != "":
		n.downloads = Downloads.new(LibraryIndex.root().path_join(".downloads.cfg"))
	n.name = NODE_NAME
	tree.root.set_meta(NODE_NAME, n)
	tree.root.add_child.call_deferred(n)
	return n


## Why `to` may not be written, or "". It must name a file under TV Shows, Movies or Music Videos of the Library, by the layout's plain
## folder names: nothing can climb out of the Library, land on a hidden file, or be a program.
static func to_refusal(to: String) -> String:
	if to == "" or to.begins_with("/") or to.begins_with("~") or to.contains("\\") or to.contains("://"):
		return "to: a path inside the Library, e.g. TV Shows/Show (2001)/Season 01/Show - S01E01 - Title.mkv"
	var parts := to.split("/")
	if not parts[0] in [LibraryIndex.TV_SHOWS, LibraryIndex.MOVIES, LibraryIndex.MUSIC_VIDEOS]:
		return "to: starts with %s/, %s/ or %s/" % [LibraryIndex.TV_SHOWS, LibraryIndex.MOVIES, LibraryIndex.MUSIC_VIDEOS]
	if parts.size() < 2 or parts.size() > MAX_DEPTH:
		return "to: at most %d levels: TV Shows/<Show (Year)>/Season 01/<file>" % MAX_DEPTH
	for part in parts:
		if part != AssistantFetch.clean_name(part) or part == "":
			return "to: %s is not a plain name (no leading dots, no : * ? \" < > |)" % part
	var ext := to.get_extension().to_lower()
	if not (VideoSourceFactory.is_video_file(to) or ext in OTHER_FILES):
		return "to: a video, or one of %s" % ", ".join(OTHER_FILES)
	return ""


func busy() -> bool:
	return not _job.is_empty()


## `open_refusal` of the commands has checked `from` is on a saved host: this checks it is a file there.
func start(from: String, to: String) -> Dictionary:
	if not NetworkHosts.is_smb(from) or from.contains("/../") or from.ends_with("/.."):
		return {"ok": false, "refused": true, "error": "from: an smb:// file on a host saved in the player"}
	return _start(from, to, {})


## Tablet only. The assistant API remains restricted to saved SMB shares.
func import_video(d: Dictionary) -> Dictionary:
	var error := Manage.validate(d)
	if error != "" or LibraryIndex.is_inside(d.source):
		return {"ok": false, "error": error if error != "" else "Already in the Library."}
	return _start(d.source, Manage.destination(d), d.duplicate(true))


func retry(id: String) -> Dictionary:
	var entry := downloads.get_entry(id)
	if entry.is_empty() or entry.state != "partial" or Manage.validate(entry.fields) != "" \
			or entry.path != LibraryIndex.root().path_join(Manage.destination(entry.fields)):
		return {"ok": false, "error": "Check the saved share and download destination."}
	return _start(entry.fields.source, Manage.destination(entry.fields), entry.fields, entry.token)


func _start(from: String, to: String, fields: Dictionary, token := "") -> Dictionary:
	if busy():
		return {"ok": false, "refused": true, "error": "a copy is already running (%s): one at a time; " % _job["name"]
				+ "the library_copy event says when it ends, copy_cancel stops it"}
	var why := to_refusal(to)
	if why != "":
		return {"ok": false, "refused": true, "error": why}
	var path := LibraryIndex.root().path_join(to)
	if not Manage.safe(path) or FileAccess.file_exists(path):
		return {"ok": false, "refused": true, "error": "%s is already in the Library" % to}
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return {"ok": false, "error": "could not make the folder %s" % path.get_base_dir()}
	var shown := path.get_file()
	if NetworkHosts.is_smb(from) and not fields.is_empty() and token == "":
		if downloads.get_entry(Downloads.id_for(path)).get("state") == "partial":
			return {"ok": false, "error": "Use Offline downloads to resume or discard the previous download."}
		var entry := downloads.begin(path, fields)
		if entry.is_empty():
			return {"ok": false, "error": "Cannot save the download. Check free space."}
		token = entry.token
	_job = {"fields": fields, "from": from, "to": to, "name": shown, "path": path, "part": Downloads.partial(path, token), "token": token, "digest": "", "shutdown": false, "state": "reading", "bytes": 0,
			"total": -1, "reason": "", "cancel": false}
	_last_progress_msec = Time.get_ticks_msec()
	_last_bytes = 0
	_thread = Thread.new()
	if _thread.start(_work) != OK:
		_thread = null
		_job = {}
		return {"ok": false, "error": "Could not start the copy worker."}
	event.emit({"state": "started", "name": shown, "from": from, "to": to})
	_card("Copying %s ..." % shown, true)
	return {"ok": true, "result": {"state": "started", "name": shown, "path": path, "events": "library_copy: progress "
			+ "at most once a second, then done (path), failed (reason) or cancelled"}}


func cancel() -> Dictionary:
	if not busy():
		return {"ok": false, "error": "no copy is running"}
	_mutex.lock()
	_job["cancel"] = true
	var n := str(_job["name"])
	_mutex.unlock()
	return {"ok": true, "result": {"cancelling": n}}


## The copy in progress for /state, or null.
func status() -> Variant:
	if not busy():
		return null
	_mutex.lock()
	var s := {"name": _job["name"], "to": _job["to"], "state": _job["state"], "bytes": _job["bytes"],
			"total": _job["total"], "verified": _job.get("verified", 0)}
	_mutex.unlock()
	return s


func _process(_delta: float) -> void:
	if not busy():
		return
	_mutex.lock()
	var state := str(_job["state"])
	var bytes := int(_job["bytes"])
	var total := int(_job["total"])
	if state == "checking":
		bytes = int(_job.get("verified", 0))
	var n := str(_job["name"])
	var part := str(_job["part"])
	_mutex.unlock()
	if state in ["done", "failed", "cancelled"]:
		_finish()
		return
	if _thread != null and not _thread.is_alive():
		# The worker may have completed since the snapshot above.
		if str(_job_get("state")) in ["done", "failed", "cancelled"]:
			_finish()
			return
		_mutex.lock()
		_job["state"] = "failed"
		_job["reason"] = "the copy stopped unexpectedly"
		_mutex.unlock()
		if str(_job_get("token")) == "" and Manage.safe(part) and FileAccess.file_exists(part):
			DirAccess.remove_absolute(part)
		_finish()
		return
	var now := Time.get_ticks_msec()
	if now - _last_progress_msec >= PROGRESS_EVERY * 1000.0:
		var rate := (bytes - _last_bytes) * 1000.0 / maxf(now - _last_progress_msec, 1.0)
		_last_progress_msec = now
		_last_bytes = bytes
		event.emit({"state": "progress", "name": n, "bytes": bytes, "total": total, "rate": roundi(rate)})
		_card_text("%s %s, %s%s" % ["Checking" if state == "checking" else "Copying", n, String.humanize_size(bytes), " of " + String.humanize_size(total)
				if total > 0 else ""])


func _finish() -> void:
	_thread.wait_to_finish()
	_thread = null
	var job := _job.duplicate()
	_job = {}
	if job.token != "" and not downloads.finish(job):
		push_warning("Could not update the download journal")
	var n := str(job["name"])
	match str(job["state"]):
		"done":
			event.emit({"state": "done", "name": n, "path": job["path"], "bytes": job["bytes"]})
			_card("%s is in the Library (%s)." % [n, AssistantFetch.gb(int(job["bytes"]))], false, 8.0)
			var main := get_tree().current_scene if is_inside_tree() else null
			if main != null and main.get("ui") != null and main.ui.get("ui") != null:
				main.ui.ui.files.refresh_library()
		"failed":
			event.emit({"state": "failed", "name": n, "reason": job["reason"]})
			_card("Copying %s failed: %s" % [n, job["reason"]], false, 12.0)
		_:
			event.emit({"state": "cancelled", "name": n})
			_card("Copy of %s cancelled." % n, false, 5.0)


func _card_node() -> Node:
	var main := get_tree().current_scene if is_inside_tree() else null
	if main == null or main.get("ui") == null:
		return null
	var card: Node = main.ui.get("card")
	return card if card != null and card.has_method("show_card") else null


func _card(text: String, with_cancel: bool, seconds := 0.0) -> void:
	var card := _card_node()
	if card == null:
		return
	var data := {"id": CARD_ID, "title": "Library", "text": text, "seconds": seconds}
	if with_cancel:
		data["actions"] = [{"id": "cancel", "label": "Cancel copy"}]
	card.show_card(data)
	if with_cancel and card.has_signal("dismissed") and not card.dismissed.is_connected(_on_card_dismissed):
		card.dismissed.connect(_on_card_dismissed)


func _card_text(text: String) -> void:
	var card := _card_node()
	if card != null and card.has_method("set_card_text"):
		card.set_card_text(CARD_ID, text)


func _on_card_dismissed(id: String, how: String) -> void:
	if id == CARD_ID and how == "cancel" and busy():
		cancel()


# --- The worker thread -----------------------------------------------------------------------------------------------

## What read_file() can do, for an engine without open_read: the whole file in memory.
class WholeFile:
	extends RefCounted
	var browser: Object
	var bytes := PackedByteArray()
	var at := 0

	func open_read(path: String) -> int:
		bytes = browser.call("read_file", path)
		at = 0
		return bytes.size() if str(browser.call("get_last_error")) == "" else -1

	func read_next(max_bytes: int) -> PackedByteArray:
		var piece := bytes.slice(at, at + max_bytes)
		at += piece.size()
		return piece

	func close_read() -> void:
		bytes = PackedByteArray()

	func get_last_error() -> String:
		return str(browser.call("get_last_error"))


func _job_get(key: String) -> Variant:
	_mutex.lock()
	var v: Variant = _job.get(key)
	_mutex.unlock()
	return v


func _set_job(values: Dictionary) -> void:
	_mutex.lock()
	_job.merge(values, true)
	_mutex.unlock()


func _fail(reason: String) -> void:
	_set_job({"state": "cancelled" if bool(_job_get("cancel")) else "failed", "reason": reason})


static func _reader() -> Object:
	if reader_override.is_valid():
		return reader_override.call()
	if not ClassDB.class_exists("MediaBrowser"):
		return null
	var browser: Object = ClassDB.instantiate("MediaBrowser")
	if browser.has_method("open_read"):
		return browser
	var whole := WholeFile.new()
	whole.browser = browser
	return whole


class LocalReader:
	extends RefCounted
	var file: FileAccess

	func open_read(path: String) -> int:
		file = FileAccess.open(path, FileAccess.READ)
		return file.get_length() if file != null else -1

	func read_next(n: int) -> PackedByteArray:
		return file.get_buffer(mini(n, file.get_length() - file.get_position()))

	func close_read() -> void:
		file.close()

	func get_last_error() -> String:
		return "Cannot read the local file."


func _work() -> void:
	var from := str(_job_get("from"))
	var to := str(_job_get("to"))
	var fields: Dictionary = _job_get("fields")
	var batch := {"items": [{"from": from, "to": to}]} if fields.is_empty() else Manage.plan(fields, to)
	if batch.has("error"):
		_fail(batch.error)
		return
	var staged: Array[String] = []
	var why := ""
	for item: Dictionary in batch.items:
		var path := LibraryIndex.root().path_join(item.to)
		var token := str(_job_get("token"))
		var part := Downloads.partial(path, token)
		var primary: bool = path == _job_get("path")
		if item.has("data") and Manage.safe(path) and FileAccess.file_exists(path) \
				and Downloads.size_of(path) == item.data.size() and FileAccess.get_file_as_bytes(path) == item.data:
			continue
		if to_refusal(item.to) != "" or not Manage.safe(path) or not Manage.safe(part) \
				or FileAccess.file_exists(path) or (token == "" and FileAccess.file_exists(part)):
			why = "Destination unavailable: " + str(item.to)
			break
		if bool(_job_get("cancel")):
			why = "cancelled"
			break
		staged.append(path)
		if item.has("data"):
			var left := AssistantFetch.space_left(part.get_base_dir())
			if left >= 0 and left - item.data.size() < AssistantFetch.KEEP_FREE:
				why = "Not enough free space for metadata."
				break
			var file := FileAccess.open(part, FileAccess.WRITE)
			if file == null or not file.store_buffer(item.data):
				why = "Cannot write metadata."
			if file != null:
				file.close()
		else:
			why = _transfer(item["from"], part, primary)
		if why != "":
			break
	if bool(_job_get("cancel")):
		why = "cancelled"
	# Publish the video last so the first refresh sees its details and captions.
	if why == "":
		staged.reverse()
		for path in staged:
			if FileAccess.file_exists(path) or DirAccess.rename_absolute(Downloads.partial(path, str(_job_get("token"))), path) != OK:
				why = "Could not publish " + path.get_file()
				break
	if why != "":
		for path in staged:
			var token := str(_job_get("token"))
			if token != "" and path == _job_get("path") and (why != "cancelled" or _job_get("shutdown")):
				continue
			var part := Downloads.partial(path, token)
			if Manage.safe(part) and FileAccess.file_exists(part):
				DirAccess.remove_absolute(part)
		_fail(why)
		return
	_set_job({"state": "done"})


func _transfer(from: String, part: String, primary: bool) -> String:
	var reader: Object = _reader() if NetworkHosts.is_smb(from) else LocalReader.new()
	if reader == null:
		return "this build can't read SMB shares"
	if reader.has_method("set_timeout"):
		reader.call("set_timeout", 30.0)
	if NetworkHosts.is_smb(from):
		NetworkHosts.apply_credentials((reader as WholeFile).browser if reader is WholeFile else reader, from)
	var total: int = reader.call("open_read", from)
	if total == 0 and primary and str(_job_get("token")) != "":
		reader.call("close_read")
		return "The video is empty."
	if total < 0:
		var why := str(reader.call("get_last_error"))
		if why == "":
			why = "Cannot open " + from.get_file()
		return why + " This engine copies files of up to 64 MiB; a newer one copies any size." if reader is WholeFile else why
	var resumable := primary and str(_job_get("token")) != ""
	var kept := Downloads.size_of(part) if resumable else 0
	if kept > total:
		reader.call("close_read")
		return "The source changed. Discard the partial download to start again."
	if primary:
		_set_job({"total": total, "bytes": kept, "state": "checking" if kept > 0 else "body"})
	var dir := part.get_base_dir()
	var left := AssistantFetch.space_left(dir)
	if left >= 0 and left - (total - kept) < AssistantFetch.KEEP_FREE:
		reader.call("close_read")
		return "the file is %s; the headset has %s free and keeps %s free" % [AssistantFetch.gb(total),
				AssistantFetch.gb(left), AssistantFetch.gb(AssistantFetch.KEEP_FREE)]
	var f := FileAccess.open(part, FileAccess.READ_WRITE if kept > 0 else FileAccess.WRITE)
	if f == null:
		reader.call("close_read")
		return "could not write %s" % part
	var hash_ctx := HashingContext.new()
	if resumable:
		hash_ctx.start(HashingContext.HASH_SHA256)
	var bytes := 0
	var why := ""
	var next_check := SPACE_CHECK_EVERY
	while bytes < total:
		if bool(_job_get("cancel")):
			why = "cancelled"
			break
		# Some SMB engines offer only a sequential reader. Compare the retained prefix
		# byte-for-byte before appending. A changed source can never be spliced in.
		var request := mini(CHUNK, kept - bytes) if bytes < kept else CHUNK
		var piece: PackedByteArray = reader.call("read_next", request)
		if piece.is_empty():
			why = str(reader.call("get_last_error"))
			why = why if why != "" else "the file ended at %s of %s" % [AssistantFetch.gb(bytes), AssistantFetch.gb(total)]
			break
		if resumable:
			hash_ctx.update(piece)
		if bytes < kept:
			if piece.size() > request or f.get_buffer(piece.size()) != piece:
				why = "The source changed. Discard the partial download to start again."
				break
			bytes += piece.size()
			_set_job({"verified": bytes, "state": "body" if bytes == kept else "checking"})
			continue
		if bytes + piece.size() > total or not f.store_buffer(piece) or f.get_error() != OK:
			why = "writing failed or the file changed"
			break
		bytes += piece.size()
		if primary:
			_set_job({"bytes": bytes})
		if bytes >= next_check:
			next_check += SPACE_CHECK_EVERY
			left = AssistantFetch.space_left(dir)
			if left >= 0 and left < AssistantFetch.KEEP_FREE:
				why = "the disk is down to %s free (it keeps %s)" % [AssistantFetch.gb(left),
						AssistantFetch.gb(AssistantFetch.KEEP_FREE)]
				break
	f.close()
	reader.call("close_read")
	if why == "" and Downloads.size_of(part) != total:
		return "The local file was not fully written."
	if why == "" and resumable:
		_set_job({"digest": hash_ctx.finish().hex_encode()})
	return why


func _exit_tree() -> void:
	if _thread != null:
		_mutex.lock()
		_job["cancel"] = true
		_job["shutdown"] = true
		_mutex.unlock()
		_thread.wait_to_finish()
		_thread = null
		if _job.token != "" and _job.state == "done":
			downloads.finish(_job)
		_job = {}
