extends RefCounted

## Persistent settings in user://settings.cfg (on the headset: ~/.local/share/godot/app_userdata/FrameCine/).
## Writes are batched: set() marks the file dirty, save_if_dirty() (called every second and on exit) writes it.

const PATH := "user://settings.cfg"
const ConfigStore := preload("res://scripts/config_store.gd")
var _store := ConfigStore.new(PATH)

## Tests and screenshot runs: start from defaults and never write.
var read_only := false
## One-way for this process. Never allow a later save to merge temporary settings.
var privacy := ""
var _cfg := ConfigFile.new()
var _dirty := false
## A file's rules take the place of just these settings for its lifetime.
## Even manual changes to these keys stay local until explicitly saved as a rule.
var _playback := {}
## An open personal room shadows only its own keys. It survives a file change.
var room_layer := {}


func override_for_playback(section: String, values: Dictionary) -> void:
	_playback[section] = values.duplicate(true)


func clear_playback_overrides() -> void:
	_playback.clear()


func load_file() -> void:
	if read_only:
		return
	_dirty = _store.load_into(_cfg)


func get_value(section: String, key: String, default: Variant) -> Variant:
	if _playback.has(section) and _playback[section].has(key):
		var value: Variant = _playback[section][key]
		return default if value == null else value
	if room_layer.has(section) and room_layer[section].has(key):
		var v: Variant = room_layer[section][key]
		return default if v == null else v
	return _cfg.get_value(section, key, default)


func has_value(section: String, key: String) -> bool:
	if _playback.has(section) and _playback[section].has(key):
		return _playback[section][key] != null
	if room_layer.has(section) and room_layer[section].has(key):
		return room_layer[section][key] != null
	return _cfg.has_section_key(section, key)


## The keys of a section ([] if it doesn't exist).
func get_keys(section: String) -> PackedStringArray:
	var keys := _cfg.get_section_keys(section) if _cfg.has_section(section) else PackedStringArray()
	for layer: Dictionary in [room_layer, _playback]:
		if not layer.has(section):
			continue
		for key: String in layer[section]:
			if layer[section][key] == null:
				var i := keys.find(key)
				if i >= 0:
					keys.remove_at(i)
			elif key not in keys:
				keys.append(key)
	return keys


## value null erases the key.
func set_value(section: String, key: String, value: Variant) -> void:
	if _playback.has(section) and _playback[section].has(key):
		_playback[section][key] = value
		return
	if room_layer.has(section) and (room_layer[section].has(key) or section.begins_with("room:")):
		room_layer[section][key] = value
		return
	if value == null:
		if _cfg.has_section_key(section, key):
			_cfg.erase_section_key(section, key)
			_dirty = true
		return
	if _cfg.has_section_key(section, key) and _cfg.get_value(section, key) == value:
		return
	_cfg.set_value(section, key, value)
	_dirty = true


func begin_temporary(mode: String) -> void:
	if privacy != "" or mode not in ["private", "guest"]:
		return
	save_if_dirty()
	privacy = mode
	read_only = true
	set_value("companion", "enabled", null)
	if mode == "guest":
		for pair in [["player", "last_file"], ["resume", "last_episode"], ["browser", "last_folder"],
				["browser", "last_url"], ["queue", "session"], ["queue", "saved"], ["view", "recent_rooms"],
				["pc_windows", "enabled"]]:
			set_value(pair[0], pair[1], null)


func save_if_dirty() -> void:
	if not _dirty or read_only or privacy != "":
		return
	var err := _store.save(_cfg)
	if err != OK:
		push_warning("Can't write %s: %s" % [PATH, error_string(err)])
		return
	_dirty = false


## Remembered mode for a file, or "" (keys are the path's hash; the path itself is kept for reference).
func get_file_mode(file_path: String) -> String:
	return str(_cfg.get_value("files", _file_key(file_path), ""))


func set_file_mode(file_path: String, mode_id: String) -> void:
	set_value("files", _file_key(file_path), mode_id)


func _file_key(file_path: String) -> String:
	return "m" + file_path.md5_text().substr(0, 16)
