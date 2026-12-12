extends Node

## Offers only. A marker never seeks, advances the queue or marks a film watched on its own.
const FileKey := preload("res://scripts/play/file_key.gd")
const RepeatIntro := preload("res://scripts/play/repeated_intro.gd")
const KINDS := ["intro", "recap", "credits"]

signal changed

var main: Node3D
var offer := {}
var scanning := false
var checked := false
var repeated := {}
var _chapters := {}
var _saved := {}
var _opening := -1
var _key := ""
var _duration := 0.0
var _timer := 0.0
var _task := -1
var _announced := {}


func _ready() -> void:
	main.file_opened.connect(_open)
	main.player.connecting.connect(func(_p: String) -> void: _open(""))
	main.player.seeked.connect(func(_t: float) -> void: _refresh())
	main.features.queue.changed.connect(_refresh.bind(true))
	main.features.chapters.chapters_changed.connect(func(_list: Array) -> void:
		if _opening == main.player.opening_id():
			_rebuild())


func _open(path: String) -> void:
	_opening = main.player.opening_id()
	_saved = {}
	_key = ""
	repeated = {}
	checked = false
	_announced.clear()
	if path != "" and main.player.has_source() and main.player.source.get_kind() in ["hw", "stub"] \
			and not main.player.source.is_placeholder:
		_key = FileKey.key(path)
		var data: Variant = main.settings.get_value("episode_skips", _key, {})
		if data is Dictionary:
			_saved = data.duplicate(true)
	_rebuild()


func available() -> bool:
	return _key != "" and _opening == main.player.opening_id() and main.player.can_seek() \
			and is_finite(_duration) and _duration > 0.0


static func classify(title: String) -> String:
	var name := title.strip_edges().to_lower().trim_suffix(":")
	match name:
		"intro", "opening", "opening credits", "opening titles", "main titles", "op", "片头", "片头曲":
			return "intro"
		"recap", "previously", "previously on", "previously on...", "前情提要", "前情回顾":
			return "recap"
		"credits", "end credits", "closing credits", "end titles", "ending", "ed", "片尾", "片尾曲":
			return "credits"
	return "recap" if name.begins_with("previously on ") else ""


func valid(kind: String, start: float, end: float) -> bool:
	return available() and kind in KINDS and start >= 0.0 and end > start and end <= _duration \
			and (kind == "credits" or end < _duration)


func _rebuild() -> void:
	_duration = main.player.get_duration()
	_chapters = {}
	if available():
		for c: Dictionary in main.features.chapters.chapters:
			var kind := classify(c.title)
			if not valid(kind, c.start, c.end) or _chapters.has(kind):
				continue
			if kind == "credits" and c.start < _duration * 0.5:
				continue
			_chapters[kind] = {"start": c.start, "end": c.end}
	_refresh(true)


func origin(kind: String) -> String:
	if _saved.has(kind):
		var data: Variant = _saved[kind]
		if is_same(data, false):
			return "disabled"
		if data is Dictionary and typeof(data.get("start")) in [TYPE_FLOAT, TYPE_INT] \
				and typeof(data.get("end")) in [TYPE_FLOAT, TYPE_INT] and valid(kind, data.start, data.end):
			return "saved"
	if _chapters.has(kind):
		return "chapter"
	if kind == "intro" and not repeated.is_empty():
		return "repeat"
	return ""


func marker(kind: String) -> Dictionary:
	match origin(kind):
		"saved": return _saved[kind]
		"chapter": return _chapters[kind]
		"repeat": return repeated
	return {}


## null restores suggestions, false suppresses this kind for this file.
func edit(kind: String, value: Variant) -> void:
	if not available() or not kind in KINDS:
		return
	if value == null:
		_saved.erase(kind)
	elif is_same(value, false):
		_saved[kind] = false
	elif value is Dictionary and valid(kind, value.get("start", -1.0), value.get("end", -1.0)):
		_saved[kind] = {"start": value.start, "end": value.end}
	else:
		return
	main.settings.set_value("episode_skips", _key, null if _saved.is_empty() else _saved.duplicate(true))
	_refresh(true)


func _next_path() -> String:
	var i: int = main.playlist_index
	if i < 0 or i + 1 >= main.playlist.size() or main.playlist[i] != main.current_path:
		return ""
	return main.playlist[i + 1]


func _current() -> Dictionary:
	if not available():
		return {}
	var t: float = main.player.get_position()
	var suggestion := {}
	for kind in KINDS:
		var m := marker(kind)
		if m.is_empty() or t < m.start or t >= m.end:
			continue
		var path := _next_path() if kind == "credits" else ""
		if kind == "credits" and path == "":
			continue
		var candidate := {"kind": kind, "end": m.end, "next": path, "opening": _opening}
		if origin(kind) == "saved":
			return candidate
		if suggestion.is_empty():
			suggestion = candidate
	return suggestion


func activate(expected: Dictionary) -> void:
	if expected.is_empty() or expected != _current():
		_refresh()
		return
	if expected.kind == "credits":
		main.next_file()
	else:
		main.player.seek(expected.end)


func label() -> String:
	match offer.get("kind", ""):
		"intro": return tr("Skip intro")
		"recap": return tr("Skip recap")
		"credits": return tr("Play next")
	return ""


func _refresh(force := false) -> void:
	var now := _current()
	if force or now != offer:
		offer = now
		changed.emit()


func _process(delta: float) -> void:
	if _key == "":
		return
	_timer += delta
	if _timer < 0.25:
		return
	_timer = 0.0
	if main.player.get_duration() != _duration:
		_rebuild()
	else:
		_refresh()
	if not offer.is_empty() and not _announced.has(offer.kind) and main.player.is_playing() \
			and not main.menu_shown and main.ui != null and main.player.source.get_kind() == "hw":
		_announced[offer.kind] = true
		main.ui.notify(tr("%s in Quick") % label(), 3.0)


func neighbour() -> String:
	if available() and main.playlist_index >= 0:
		for i: int in [main.playlist_index + 1, main.playlist_index - 1]:
			if i >= 0 and i < main.playlist.size() and RepeatIntro.neighbours(main.current_path, main.playlist[i]):
				return main.playlist[i]
	return ""


func scan() -> void:
	var other := neighbour()
	if scanning or other == "" or origin("intro") != "":
		return
	var path: String = main.current_path
	var id := _opening
	scanning = true
	changed.emit()
	_task = WorkerThreadPool.add_task(func() -> void:
		var result := RepeatIntro.compare(path, other)
		_finish_scan.call_deferred(id, other, result), false, "Check repeated intro")


func _finish_scan(id: int, other: String, result: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	scanning = false
	if id == _opening and other == neighbour():
		checked = true
		if not result.is_empty() and valid("intro", result.start, result.end):
			repeated = result
	_refresh(true)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
