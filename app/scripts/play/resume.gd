extends Node

## Resume per file (ideas #7): remembers where each file was left, resumes there (or offers to), and keeps the data
## for a "continue watching" row in the browser.
##
## Positions live in their own file, user://resume.cfg (not settings.cfg: it changes every few seconds while
## playing), one section per file key (scripts/play/file_key.gd: hash of path and size, path only on a share):
##   path, title, position, duration, updated (Unix time), finished (bool)
## A position is saved every SAVE_SECONDS while playing, on pause, when another file opens, and on exit. Positions
## under MIN_POSITION are not saved and don't replace a saved one, so opening a file by mistake keeps its place.
## Within the last 5% or the last minute (whichever is longer, capped at 10% for short clips), the
## file counts as finished. Its position is cleared and the completion lives in user://watched.cfg.
## Only the resume cache is capped at MAX_ENTRIES. A rewatch can have both a completion and a position.
##
## Behaviour on open, setting [resume] mode:
##   "auto" (default)  seek to the saved position, then emit resumed(position). The pane can show "Resumed at 0:42:17,
##                     start over?"; start_over() goes back to 0.
##   "ask"             don't seek; emit resume_offered(position). The pane calls resume() or start_over().
##   "off"             neither saves nor resumes.
## API: position_for(path), entry_for(path), continue_watching(limit), forget(path), resume(), start_over(),
##      pending_position (the offered position in "ask" mode, or -1).
## Test patterns (stub://) are included (they are how this is tested on a desktop); windows are not.

const FileKey := preload("res://scripts/play/file_key.gd")
const LibraryIndex := preload("res://scripts/library/library_index.gd")
const ConfigStore := preload("res://scripts/config_store.gd")

signal resumed(position: float)
signal resume_offered(position: float)
## The saved data changed (a row's marker or the continue-watching list may need a refresh).
signal entries_changed

const PATH := "user://resume.cfg"
const WATCHED_PATH := "user://watched.cfg"
const SAVE_SECONDS := 5.0
const MIN_POSITION := 30.0
const FINISHED_FRACTION := 0.05
const FINISHED_SECONDS := 60.0
const MAX_FINISHED_FRACTION := 0.10
const MAX_ENTRIES := 500
## Resume this far before the saved position, so the scene is picked up again.
const REWIND := 3.0

var main: Node3D
var mode := "auto"
## Offered position in "ask" mode, or -1.
var pending_position := -1.0
var _continue_opening := -1
var read_only := false
var _cfg := ConfigFile.new()
var _store := ConfigStore.new(PATH)
var _watched := ConfigFile.new()
var _watched_store := ConfigStore.new(WATCHED_PATH)
var _watched_dirty := false
var _manual := false
var _hidden := false
var _completed := false
var _dirty := false
var _path := ""
var _key := ""
var _last_pos := 0.0
var _last_duration := 0.0
var _timer := 0.0
var _save_timer := 0.0


func _ready() -> void:
	mode = str(main.settings.get_value("resume", "mode", "auto"))
	if main.settings.privacy != "":
		mode = "off"
	read_only = main.settings.read_only
	if not read_only:
		_load_history()
	main.file_opened.connect(_on_file_opened)
	main.player.playing_changed.connect(func(playing: bool) -> void:
		if not playing:
			_record())
	main.player.ended.connect(_on_ended)


func begin_temporary() -> void:
	mode = "off"
	read_only = true
	_cfg.clear()
	_watched.clear()
	_key = ""
	_manual = true
	pending_position = -1.0
	entries_changed.emit()


func _load_history() -> void:
	_dirty = _store.load_into(_cfg)
	_watched_dirty = _watched_store.load_into(_watched)
	# Older versions put completed records in the position cache. Write the history first
	# so an interruption during migration leaves at least one copy of every completion.
	for key in _cfg.get_sections():
		if bool(_cfg.get_value(key, "finished", false)):
			if not _watched.has_section(key):
				_watched.set_value(key, "entry", _read_position(key))
				_watched_dirty = true
			_clear_position(key)


func _clear_position(key: String) -> void:
	if _cfg.has_section(key):
		_cfg.erase_section(key)
		_dirty = true


func _process(delta: float) -> void:
	if _key != "" and main.player.has_source():
		_last_pos = main.player.get_position()
		var d: float = main.player.get_duration()
		if d > 0.0:
			_last_duration = d
		_timer += delta
		if _timer >= SAVE_SECONDS and main.player.is_playing():
			_timer = 0.0
			_record()
	_save_timer += delta
	if _save_timer >= 10.0:
		_save_timer = 0.0
		save_if_dirty()


func _on_file_opened(path: String) -> void:
	# The file before: its last known position.
	_record()
	_path = path
	_manual = false
	_hidden = false
	_completed = false
	_key = ""
	_last_pos = 0.0
	_last_duration = 0.0
	_timer = 0.0
	pending_position = -1.0
	if main.settings.privacy != "" or path == "" or mode == "off" or not _tracked(path) or not main.player.has_source() \
			or main.player.source.is_placeholder:
		return
	_key = FileKey.key(path)
	if path.is_absolute_path() and not path.contains("://") and \
			LibraryIndex.episode_numbers(path.get_file())[1] >= 0:
		main.settings.set_value("resume", "last_episode", path)
	if not main.player.session.recovery.is_empty():
		return
	var pos := position_for(path)
	if pos <= 0.0:
		return
	if mode == "ask" and main.player.opening_id() != _continue_opening:
		pending_position = pos
		resume_offered.emit(pos)
	else:
		# Next frame: the source has just been opened in this call chain.
		_seek_and_announce.call_deferred(pos, main.player.opening_id())


func _seek_and_announce(pos: float, opening: int) -> void:
	if _manual or main.settings.privacy != "" or opening != main.player.opening_id() or not main.player.can_seek():
		return
	if main.player.get_position() > 0.5:
		return  # Already playing on from elsewhere (picture in picture swapped in, #87): keep its place.
	main.player.seek(maxf(pos - REWIND, 0.0))
	resumed.emit(pos)
	print("Resumed at %s" % _clock(pos))


## Selecting Continue watching is an explicit choice, even in ask mode. A network opening
## may still be connecting. Restrict the choice to that exact attempt, including on retry.
func accept_current_opening() -> void:
	if mode != "ask":
		return
	if main.player.connecting_path != "":
		_continue_opening = main.player.opening_id()
	elif pending_position > 0.0:
		var pos := pending_position
		pending_position = -1.0
		_seek_and_announce.call_deferred(pos, main.player.opening_id())


## "ask" mode: go to the offered position.
func resume() -> void:
	if pending_position > 0.0:
		var pos := pending_position
		pending_position = -1.0
		_seek_and_announce(pos, main.player.opening_id())


func start_over() -> void:
	_manual = false
	_completed = false
	_hidden = false
	pending_position = -1.0
	if main.player.has_source():
		main.player.seek(0.0)
		_last_pos = 0.0
	if _key != "" and _cfg.has_section(_key):
		_clear_position(_key)
		entries_changed.emit()


func _on_ended() -> void:
	if _key == "":
		return
	_last_pos = _last_duration
	_record()


## Saves the current file's position (or marks it finished).
func _record() -> void:
	if _key == "" or _manual or mode == "off" or not main.player.has_source():
		return
	var pos := _last_pos
	var duration := _last_duration
	if duration <= 0.0:
		return
	var margin := minf(duration * MAX_FINISHED_FRACTION, maxf(duration * FINISHED_FRACTION, FINISHED_SECONDS))
	var finished := pos >= duration - margin
	if not finished and pos < MIN_POSITION:
		# A short visit doesn't wipe a saved place (start_over() does).
		return
	var title: String = main.display_title() if main.current_path == _path else _path.get_file()
	if finished:
		if not _completed:
			_completed = true
			_complete(_key, _path, title, duration)
			entries_changed.emit()
		return
	_completed = false
	# Rebuild the rows only for new or newly visible positions.
	var notable := not _cfg.has_section(_key) or bool(_cfg.get_value(_key, "hidden", false)) != _hidden
	_cfg.set_value(_key, "path", _path)
	_cfg.set_value(_key, "title", title)
	_cfg.set_value(_key, "position", snappedf(pos, 0.1))
	_cfg.set_value(_key, "duration", snappedf(duration, 0.1))
	_cfg.set_value(_key, "updated", int(Time.get_unix_time_from_system()))
	_cfg.set_value(_key, "hidden", _hidden)
	_dirty = true
	_prune()
	if notable:
		entries_changed.emit()


func _complete(key: String, path: String, title: String, duration: float) -> void:
	_watched.set_value(key, "entry", {"path": path, "title": title, "duration": snappedf(duration, 0.1),
			"position": 0.0, "progress": 0.0, "finished": true, "watched": true,
			"updated": int(Time.get_unix_time_from_system())})
	_watched_dirty = true
	_clear_position(key)


## An explicit mark wins over pause, periodic saves and shutdown for this opening.
func mark_watched(path: String, watched := true) -> void:
	if read_only and main != null and main.settings.privacy != "":
		return
	if path == "" or not _tracked(path):
		return
	var key := FileKey.key(path)
	if key == _key:
		_manual = true
		pending_position = -1.0
	if watched:
		var old := _entry(key)
		_complete(key, path, str(old.get("title", path.get_file())), float(old.get("duration", 0.0)))
	else:
		if _watched.has_section(key):
			_watched.erase_section(key)
			_watched_dirty = true
		if _cfg.has_section(key) and bool(_cfg.get_value(key, "finished", false)):
			_clear_position(key)
	_clear_last_episode(path)
	entries_changed.emit()


## Hide the suggestion only. Browsing to the same file still resumes from the saved position.
func remove_from_continue(path: String) -> void:
	var key := FileKey.key(path)
	if key == _key:
		_hidden = true
	if _cfg.has_section(key):
		_cfg.set_value(key, "hidden", true)
		_dirty = true
	_clear_last_episode(path)
	entries_changed.emit()


func _clear_last_episode(path: String) -> void:
	if main.settings.get_value("resume", "last_episode", "") == path:
		main.settings.set_value("resume", "last_episode", null)


## Saved position for a file (0 when none, or finished).
func position_for(path: String) -> float:
	var k := FileKey.key(path)
	return float(_cfg.get_value(k, "position", 0.0)) if _cfg.has_section(k) else 0.0


## {path, title, position, duration, updated, finished, progress 0..1}, or {} when the file has no entry.
func entry_for(path: String) -> Dictionary:
	return _entry(FileKey.key(path))


## The same by the file's key (FileKey), for what a worker thread worked out: no file is opened.
func entry_by_key(key: String) -> Dictionary:
	return _entry(key)


## Files started and not finished, most recent first: [{path, title, position, duration, updated, progress}].
func continue_watching(limit := 10) -> Array[Dictionary]:
	return recent_entries(true).slice(0, limit)


## Snapshot for Home. The worker reading season folders never touches the live ConfigFile.
func recent_entries(unfinished_only := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not unfinished_only:
		for k in _watched.get_sections():
			if not _cfg.has_section(k):
				var completed := _entry(k)
				completed["key"] = k
				out.append(completed)
	for k in _cfg.get_sections():
		var e := _entry(k)
		if not unfinished_only or (not e["finished"] and not e.hidden and float(e["position"]) > 0.0):
			e["key"] = k
			out.append(e)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["updated"]) > int(b["updated"]))
	return out


## Called after matching a missing original to a destination with no existing history.
func relocate(old: String, key: String, path: String) -> void:
	if _cfg.has_section(old):
		for field in _cfg.get_section_keys(old):
			_cfg.set_value(key, field, _cfg.get_value(old, field))
		_cfg.set_value(key, "path", path)
		_clear_position(old)
	if _watched.has_section(old):
		var entry: Dictionary = _watched.get_value(old, "entry", {}).duplicate()
		entry["path"] = path
		_watched.set_value(key, "entry", entry)
		_watched.erase_section(old)
		_watched_dirty = true
	entries_changed.emit()


func update_title(path: String, title: String) -> void:
	var key := FileKey.key(path)
	if _cfg.has_section(key):
		_cfg.set_value(key, "title", title)
		_dirty = true
	if _watched.has_section(key):
		var entry: Dictionary = _watched.get_value(key, "entry", {}).duplicate()
		entry.title = title
		_watched.set_value(key, "entry", entry)
		_watched_dirty = true
	entries_changed.emit()


func forget(path: String) -> void:
	_clear_last_episode(path)
	var k := FileKey.key(path)
	if k == _key:
		_manual = true
		pending_position = -1.0
	if _watched.has_section(k):
		_watched.erase_section(k)
		_watched_dirty = true
	_clear_position(k)
	entries_changed.emit()


func _entry(k: String) -> Dictionary:
	if _cfg.has_section(k):
		return _read_position(k)
	return _watched.get_value(k, "entry", {}).duplicate()


func _read_position(k: String) -> Dictionary:
	var d := float(_cfg.get_value(k, "duration", 0.0))
	var p := float(_cfg.get_value(k, "position", 0.0))
	return {"path": str(_cfg.get_value(k, "path", "")), "title": str(_cfg.get_value(k, "title", "")), "position": p,
			"duration": d, "updated": int(_cfg.get_value(k, "updated", 0)),
			"finished": bool(_cfg.get_value(k, "finished", false)), "progress": p / d if d > 0.0 else 0.0,
			"hidden": bool(_cfg.get_value(k, "hidden", false)),
			"watched": _watched.has_section(k) or bool(_cfg.get_value(k, "finished", false))}


func _prune() -> void:
	var sections := _cfg.get_sections()
	if sections.size() <= MAX_ENTRIES:
		return
	var by_age := Array(sections)
	by_age.erase(_key) # Timestamp ties should never evict the current file.
	by_age.sort_custom(func(a: String, b: String) -> bool:
		return int(_cfg.get_value(a, "updated", 0)) < int(_cfg.get_value(b, "updated", 0)))
	for i in sections.size() - MAX_ENTRIES:
		_cfg.erase_section(by_age[i])


static func _tracked(path: String) -> bool:
	return not (path.begins_with("browser://") or path.begins_with("window://") or path.begins_with("pcwindow://"))


static func _clock(t: float) -> String:
	var s := int(t)
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]


## Records the current position and writes the file now (the sleep timer, before the headset goes quiet).
func save_now() -> void:
	_record()
	save_if_dirty()


func save_if_dirty() -> void:
	if read_only:
		return
	if _watched_dirty:
		var result := _watched_store.save(_watched)
		if result != OK:
			push_warning("Can't write %s: %s" % [_watched_store.path, error_string(result)])
			return
		_watched_dirty = false
	if not _dirty:
		return
	var err := _store.save(_cfg)
	if err != OK:
		push_warning("Can't write %s: %s" % [PATH, error_string(err)])
		return
	_dirty = false


func _exit_tree() -> void:
	_record()
	save_if_dirty()
