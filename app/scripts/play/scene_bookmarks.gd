extends Node

## Scene marks belong to one recording. Keep thumbnails out of the frequently
## written settings and resume files. Read only when someone asks for the list.
const FileKey := preload("res://scripts/play/file_key.gd")
const ConfigStore := preload("res://scripts/config_store.gd")
const FOLDER := "user://bookmarks"
const NOTE_LIMIT := 120

signal changed

var main: Node3D
var busy := false
var _opening := -1
var _key := ""
var _loaded := false
var _store: ConfigStore
var _marks: Array = []
var _memory := {}
var _revision := 0
var _menu_gaze := Vector3.ZERO


func _ready() -> void:
	main.file_opened.connect(_open)
	main.player.connecting.connect(func(_p: String) -> void: _open(""))
	main.player.seeked.connect(func(_t: float) -> void: _revision += 1)
	main.mode_changed.connect(func(_m, _text: String) -> void: _revision += 1)


func begin_temporary() -> void:
	_memory.clear()
	_open(main.current_path)


func _open(path: String) -> void:
	_revision += 1
	_opening = main.player.opening_id()
	_menu_gaze = Vector3.ZERO
	main.screen.clear_scene_rotation()
	_key = ""
	_marks = []
	_store = null
	_loaded = false
	if path != "" and main.player.has_source() and not main.player.source.is_placeholder \
			and main.player.source.get_kind() in ["hw", "stub"]:
		_key = FileKey.key(path)
	changed.emit()


func available() -> bool:
	var duration: float = main.player.get_duration()
	return _key != "" and _opening == main.player.opening_id() and main.player.can_seek() \
			and is_finite(duration) and duration > 0.0


func can_add() -> bool:
	return available() and not busy and main.player.source.has_frame() and not main.player.is_settling() \
			and main.player.get_position() < main.player.get_duration()


func menu_changed(shown: bool) -> void:
	# Remember what was in front of the viewer before looking down at the tablet.
	_menu_gaze = -main.camera.global_basis.z.normalized() if shown and main.mode.is_spherical() else Vector3.ZERO


func _gaze() -> Vector3:
	return _menu_gaze if _menu_gaze != Vector3.ZERO else -main.camera.global_basis.z.normalized()


func _load() -> void:
	if _loaded or not available():
		return
	_loaded = true
	if main.settings.read_only:
		_marks = _memory.get(_key, []).duplicate(true)
		return
	_store = ConfigStore.new(FOLDER.path_join(_key + ".cfg"))
	var cfg := ConfigFile.new()
	_store.load_into(cfg)
	_marks = decode(cfg.get_value("scenes", "marks", []))


static func decode(raw: Variant) -> Array:
	var out := []
	if raw is Array:
		for m: Variant in raw:
			if not m is Dictionary or typeof(m.get("time")) not in [TYPE_FLOAT, TYPE_INT] \
					or not is_finite(m.time) or m.time < 0.0:
				continue
			var direction: Variant = m.get("direction")
			if not direction is Vector3 or not direction.is_finite() or not direction.is_normalized():
				direction = Vector3.ZERO
			var jpg: Variant = m.get("jpg")
			out.append({"time": float(m.time), "direction": direction,
					"note": str(m.get("note", "")).left(NOTE_LIMIT),
					"jpg": jpg if jpg is String and jpg.length() <= 131072 else ""})
	return out


func entries() -> Array:
	if not available():
		return []
	_load()
	return _marks.filter(func(m: Dictionary) -> bool: return m.time < main.player.get_duration())


## Keep the original snapshot for recovery. Never replace marks at the new path.
func copy_for_move(old: String, key: String) -> bool:
	if main.settings.read_only:
		if _memory.has(key):
			return _memory.has(old) and _memory[old] == _memory[key]
		if _memory.has(old):
			_memory[key] = _memory[old].duplicate(true)
		return true
	var dest := ConfigStore.new(FOLDER.path_join(key + ".cfg"))
	var exists := FileAccess.file_exists(dest.path) or FileAccess.file_exists(dest.path + ".bak")
	var source := ConfigStore.new(FOLDER.path_join(old + ".cfg"))
	if not FileAccess.file_exists(source.path) and not FileAccess.file_exists(source.path + ".bak"):
		return not exists
	var cfg := ConfigFile.new()
	source.load_into(cfg)
	if not cfg.has_section_key("scenes", "marks"):
		return false
	if exists:
		var other := ConfigFile.new()
		dest.load_into(other)
		return cfg.encode_to_text() == other.encode_to_text()
	return dest.save(cfg) == OK


func _commit(next: Array) -> bool:
	if main.settings.read_only:
		_memory[_key] = next
	else:
		var cfg := ConfigFile.new()
		cfg.set_value("scenes", "marks", next)
		if DirAccess.make_dir_recursive_absolute(FOLDER) != OK or _store.save(cfg) != OK:
			main.ui.notify(tr("Could not save bookmarks. Check free space."))
			return false
	_marks = next
	changed.emit()
	return true


func add() -> bool:
	if not can_add():
		return false
	_load()
	var revision := _revision
	var t: float = main.player.get_position()
	var view := Basis.IDENTITY
	var direction := Vector3.ZERO
	if main.mode.is_spherical():
		var gaze := _gaze()
		view = main.screen.sphere_basis().inverse() * Basis.looking_at(gaze,
				Vector3.UP if absf(gaze.y) < 0.9999 else Vector3.BACK)
		direction = -view.z.normalized()
	busy = true
	var image: Image = await main.features.screenshot.thumbnail(view)
	busy = false
	if revision != _revision or not available():
		return false
	var jpg := ""
	if image != null and not image.is_empty():
		jpg = Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.8))
	var next := _marks.duplicate()
	next.append({"time": t, "note": "", "direction": direction, "jpg": jpg})
	next.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	return _commit(next)


static func thumbnail(mark: Dictionary) -> Texture2D:
	if mark.jpg == "":
		return null
	var image := Image.new()
	if image.load_jpg_from_buffer(Marshalls.base64_to_raw(mark.jpg)) != OK:
		return null
	return ImageTexture.create_from_image(image)


## Buttons can outlive their rows by a frame, even when reopening the same
## path. Only accept the actual record belonging to this opening.
func _index(mark: Dictionary) -> int:
	if available():
		for i in _marks.size():
			if is_same(_marks[i], mark):
				return i
	return -1


func edit(mark: Dictionary, note: String) -> bool:
	var i := _index(mark)
	if i < 0:
		return false
	var next := _marks.duplicate()
	next[i] = mark.duplicate()
	next[i].note = note.strip_edges().left(NOTE_LIMIT)
	return _commit(next)


func remove(mark: Dictionary) -> bool:
	var i := _index(mark)
	if i < 0:
		return false
	var next := _marks.duplicate()
	next.remove_at(i)
	return _commit(next)


func jump(mark: Dictionary) -> bool:
	if _index(mark) < 0 or mark.time >= main.player.get_duration():
		return false
	if main.mode.is_spherical() and mark.direction != Vector3.ZERO:
		main.screen.align_scene(mark.direction, _gaze())
	main.player.seek(mark.time)
	return true
