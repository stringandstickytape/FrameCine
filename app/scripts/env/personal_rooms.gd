extends Node

## Named, local room copies. Switching files doesn't end a visit. Leaving the room does.
## Layouts are separate from recipes and editing a copy never writes the source document.
signal changed
const Store := preload("res://scripts/config_store.gd")
const Library := preload("res://scripts/env/env_library.gd")
const Room := preload("res://scripts/assistant/assistant_room.gd")
const Schema := preload("res://scripts/assistant/room_schema.gd")
const PATH := "user://personal_rooms.cfg"
const SECTION := "rooms"
const LIMIT := 32
var main: Node3D
var active := ""
var error := ""
var store := Store.new(PATH)
var _cfg := ConfigFile.new()
var _previous := {}


func _ready() -> void:
	if not main.settings.read_only:
		store.load_into(_cfg)


func names() -> PackedStringArray:
	var result := PackedStringArray()
	if _cfg.has_section(SECTION):
		for key in _cfg.get_section_keys(SECTION):
			var item: Variant = _cfg.get_value(SECTION, key)
			if item is Dictionary and item.get("name") is String and key == _id(item.name):
				result.append(item.name)
	result.sort()
	return result


static func _id(label: String) -> String:
	return "v" + label.strip_edges().to_lower().sha256_text()


func read(label: String) -> Dictionary:
	var item: Variant = _cfg.get_value(SECTION, _id(label), {})
	if item is Dictionary and item.get("name") is String and item.get("room") is String \
			and item.get("settings") is Dictionary and item.get("doc") is Dictionary and item.get("shared") is Dictionary:
		return item.duplicate(true)
	return {}


func _shared() -> Dictionary:
	var f: Node = main.features
	return {"db": f.env_audio.environment_db, "dip": f.env_audio.dip, "time": f.time_of_day.mode,
			"windows": f.real_windows.windows.duplicate(true), "light_min": f.real_windows.light_min}


func _apply_shared(s: Dictionary) -> void:
	var f: Node = main.features
	f.env_audio.set_environment_db(s.db)
	f.env_audio.set_dip(s.dip)
	f.time_of_day.set_mode(s.time)
	f.real_windows.set_light_min(s.light_min)
	f.real_windows.windows = s.windows.duplicate(true)
	f.real_windows._rebuild()


func _capture(label: String) -> Dictionary:
	var f: Node = main.features
	f.physics.settle_all()
	var id: String = main.env_id
	var screen := {}
	for k in ["width", "distance", "height_offset", "yaw", "room_default", "curve_radius"]:
		screen[k] = main.settings.get_value("screen_" + id, k, null) if main.settings.has_value("screen_" + id, k) else null
	var seat: int = f.seat.seat
	var seats: Array = f.seat.names()
	var doc := {}
	if main.env.get_script() == Room:
		doc = main.env.doc.duplicate(true)
	return {"name": label, "room": id, "settings": f.room_settings.values(), "light": main.room_light,
			"seat": seat, "seat_name": seats[seat] if seat >= 0 and seat < seats.size() else "",
			"nudge": f.seat.nudge, "screen": screen, "shared": _shared(), "doc": doc}


func _write(label: String, data: Dictionary) -> bool:
	var key := _id(label)
	var old: Variant = _cfg.get_value(SECTION, key) if _cfg.has_section_key(SECTION, key) else null
	if data.is_empty():
		_cfg.erase_section_key(SECTION, key)
	else:
		_cfg.set_value(SECTION, key, data)
	if (not main.settings.read_only or store.path != PATH) and store.save(_cfg) != OK:
		if old != null:
			_cfg.set_value(SECTION, key, old)
		else:
			_cfg.erase_section_key(SECTION, key)
		error = tr("Could not save personal rooms. Check free space.")
		return false
	return true


func save_as(label: String, replace := false) -> bool:
	error = ""
	label = label.strip_edges()
	if label == "" or label.length() > 40 or (not replace and (names().size() >= LIMIT or not read(label).is_empty())):
		error = tr("Choose a unique name up to 40 characters. You can keep 32 rooms.")
		return false
	if replace and (label != active or read(label).is_empty()):
		return false
	if main.features.real_windows.marking or str(main.env_id).begins_with("assistant:"):
		error = tr("Finish editing before saving this room.")
		return false
	var data := _capture(label)
	if not _write(label, data):
		return false
	_begin(data)
	main.env.set_meta("personal_variant", active)
	changed.emit()
	return true


func _begin(data: Dictionary) -> void:
	if active.is_empty():
		_previous = _shared()
	active = data.name
	var id: String = data.room
	var declared: Dictionary = data.settings.duplicate(true)
	for k in main.settings.get_keys("room:" + id):
		if not declared.has(k):
			declared[k] = null
	var layer := {"room:" + id: declared, "env_" + id: {"light": data.light},
			"screen_" + id: data.screen.duplicate(true), "seats": {id: data.seat}, "seat_names": {id: data.seat_name},
			"seat_nudge": {id: data.nudge}, "audio": {"environment_db": null, "film_dip": null},
			"time_of_day": {"mode": null}, "real_room": {"light_min": null},
			"view": {"environment": id, "recent_rooms": PackedStringArray(main.settings.get_value("view", "recent_rooms", PackedStringArray()))}}
	main.settings.room_layer = layer
	main.features.real_windows.temporary_layout = true
	_apply_shared(data.shared)


static func _valid(data: Dictionary) -> bool:
	if not data.get("nudge") is Vector3 or not data.get("seat") is int or not data.get("seat_name") is String \
			or not data.get("screen") is Dictionary or typeof(data.get("light")) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var shared: Dictionary = data.shared
	if not shared.get("time") is String or not shared.get("windows") is Array or shared.windows.size() > 16:
		return false
	for key in ["db", "dip", "light_min"]:
		if typeof(shared.get(key)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(shared[key])):
			return false
	for w: Variant in shared.windows:
		if not w is Dictionary or not w.get("id") is String or not w.get("on") is bool:
			return false
		for key in ["center", "size"]:
			if not w.get(key) is Array or w[key].size() != 3:
				return false
			for v: Variant in w[key]:
				if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)):
					return false
	return true


func use(label: String) -> bool:
	error = tr("This personal room is unavailable. Check its base room and objects.")
	var data := read(label)
	if data.is_empty() or main.features.real_windows.marking or not _valid(data):
		return false
	var entry: Array = []
	for e: Array in main.all_environments():
		if e[0] == data.room:
			entry = e
			break
	if entry.is_empty() or main.features.assets.blocks(entry):
		return false
	var node: Node3D
	if data.doc.is_empty():
		node = Library.instantiate(entry)
	elif Schema.validate(data.doc, "new").ok:
		node = Room.from_document(data.doc, data.name)
	if node == null:
		return false
	node.set_meta("personal_variant", data.name)
	_begin(data)
	main.use_environment(node, data.room)
	error = ""
	changed.emit()
	return true


func leave() -> void:
	if active.is_empty():
		return
	if main.features.real_windows.marking:
		main.features.real_windows.cancel_mark()
	_apply_shared(_previous)
	main.features.real_windows.temporary_layout = false
	main.settings.room_layer = {}
	active = ""
	_previous = {}
	changed.emit()


func original() -> void:
	if active != "":
		main.set_environment(main.env_id)


func remove(label: String) -> bool:
	if read(label).is_empty() or (active == label and not _can_leave()):
		return false
	if not _write(label, {}):
		return false
	changed.emit()
	return true


func _can_leave() -> bool:
	original()
	return active == ""
