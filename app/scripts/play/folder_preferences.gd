extends Node

## Resolve each control group separately. A file override can change just the
## speed while languages and the room come from two different parent folders.
const FolderModes := preload("res://scripts/play/folder_modes.gd")
const FileKey := preload("res://scripts/play/file_key.gd")
const Picture := preload("res://scripts/play/picture_controls.gd")
const Hdr := preload("res://scripts/play/hdr_tone_map.gd")
const GROUPS := ["speed", "languages", "room", "continuous", "picture"]
const SECTION := "folder_preferences"

signal changed

var main: Node3D
var active := {}
var unavailable_room := ""
var _session_speed := 1.0
var _usual_room := ""


func capture(group: String) -> Variant:
	var f: Node = main.features
	match group:
		"speed":
			return f.speed.speed
		"languages":
			return {"audio": f.languages.audio_languages.duplicate(),
					"subtitles": f.languages.subtitle_languages.duplicate(),
					"enabled": bool(main.settings.get_value("subtitles", "enabled", false)),
					"forced_auto": f.languages.forced_auto}
		"room":
			return main.env_id if not f.profiles.room_name(main.env_id).is_empty() else null
		"continuous":
			return f.queue.continuous
		"picture":
			return {"values": f.picture.values.duplicate(), "steady": f.picture.steady,
					"hdr": f.hdr.values.duplicate(), "tone_map": f.hdr.enabled}
	return null


static func _in_range(values: Variant, ranges: Dictionary) -> bool:
	if not values is Dictionary:
		return false
	for k: String in ranges:
		var v: Variant = values.get(k)
		if not (v is float or v is int) or not (v >= ranges[k][0] and v <= ranges[k][1]):
			return false
	return true


static func _valid(group: String, value: Variant) -> bool:
	match group:
		"speed":
			return (value is float or value is int) and value >= 0.5 and value <= 2.0
		"languages":
			return value is Dictionary and value.get("audio") is PackedStringArray \
					and value.get("subtitles") is PackedStringArray and value.get("enabled") is bool \
					and value.get("forced_auto") is bool
		"room":
			return value is String and value != ""
		"continuous":
			return value is bool
		"picture":
			return value is Dictionary and value.get("steady") is bool and value.get("tone_map") is bool \
					and _in_range(value.get("values"), Picture.RANGES) and _in_range(value.get("hdr"), Hdr.RANGES)
	return false


func _read(key: String) -> Dictionary:
	var data: Variant = main.settings.get_value(SECTION, key, {})
	return data if data is Dictionary else {}


## The nearest matching folder remains visible even if the file wins.
func rule_for(path: String, group: String) -> Dictionary:
	if not FolderModes.can_save(path) or group not in GROUPS:
		return {}
	path = path.replace("\\", "/")
	var folders := _read(group)
	var nearest := ""
	for folder: Variant in folders:
		if folder is String and folder.ends_with("/") and path.begins_with(folder) \
				and folder.length() > nearest.length() and _valid(group, folders[folder]):
			nearest = folder
	var special: Variant = _read(FileKey.key(path)).get(group)
	if _valid(group, special):
		return {"file": true, "folder": nearest, "value": special}
	if nearest != "":
		return {"file": false, "folder": nearest, "value": folders[nearest]}
	return {}


## Saves and removals affect the next open. Keep the current controls in
## place so a viewer can save more groups without reconfiguring playback.
func save_current(group: String, file_only: bool) -> bool:
	var path: String = main.current_path.replace("\\", "/")
	if not FolderModes.can_save(path):
		return false
	var value: Variant = capture(group)
	if not _valid(group, value):
		return false
	var key := FileKey.key(path) if file_only else group
	var data := _read(key).duplicate()
	data[group if file_only else FolderModes.normalise(path.get_base_dir())] = value
	main.settings.set_value(SECTION, key, data)
	changed.emit()
	return true


func clear_current(group: String, file_only: bool) -> void:
	var path: String = main.current_path.replace("\\", "/")
	var rule := rule_for(path, group)
	if rule.is_empty() or (file_only and not rule.file) or (not file_only and rule.folder == ""):
		return
	var key := FileKey.key(path) if file_only else group
	var data := _read(key).duplicate()
	data.erase(group if file_only else rule.folder)
	main.settings.set_value(SECTION, key, null if data.is_empty() else data)
	changed.emit()


func prepare(path: String) -> void:
	var previous := active
	active = {}
	unavailable_room = ""
	for group: String in GROUPS:
		var rule := rule_for(path, group)
		if not rule.is_empty():
			active[group] = rule
	if previous.is_empty() and active.is_empty():
		return
	var f: Node = main.features
	var settings: RefCounted = main.settings
	settings.clear_playback_overrides()
	# These two features publish the new values to the player and the UI on file_opened.
	if not previous.has("speed"):
		_session_speed = f.speed.speed
	f.speed.speed = float(active.speed.value) if active.has("speed") else _session_speed
	if active.has("continuous"):
		settings.override_for_playback("queue", {"continuous": active.continuous.value})
	if active.has("continuous") or previous.has("continuous"):
		f.queue.continuous = bool(settings.get_value("queue", "continuous", false))
	if active.has("languages"):
		var langs: Dictionary = active.languages.value
		settings.override_for_playback("language", {"audio": langs.audio, "subtitles": langs.subtitles})
		settings.override_for_playback("subtitles", {"enabled": langs.enabled, "forced_auto": langs.forced_auto})
	if active.has("languages") or previous.has("languages"):
		f.languages.load_preferences()
	if active.has("room") or previous.has("room"):
		_apply_room(previous.has("room"))
	if active.has("picture"):
		var p: Dictionary = active.picture.value
		settings.override_for_playback("picture_" + main.env_id, p["values"])
		settings.override_for_playback("picture", {"steady_detail": p.steady})
		settings.override_for_playback("tonemap_" + main.env_id, p.hdr)
		settings.override_for_playback("hdr", {"tone_map": p.tone_map})
	if active.has("picture") or previous.has("picture"):
		f.picture.steady = bool(settings.get_value("picture", "steady_detail", true))
		f.picture.load_for(main.env_id)
		f.hdr.enabled = bool(settings.get_value("hdr", "tone_map", true))
		f.hdr.load_for(main.env_id)


func _apply_room(was_overridden: bool) -> void:
	if not was_overridden:
		_usual_room = main.env_id
	if active.has("room"):
		var target: String = active.room.value
		if not main.features.profiles.room_name(target).is_empty():
			main.settings.override_for_playback("view", {"environment": target})
			if target != main.env_id:
				main.set_environment(target)
			if main.env_id == target:
				return
			# An asset pack is still downloading. Don't shadow future room choices.
			main.settings.override_for_playback("view", {})
		unavailable_room = target
		active.erase("room")
	if main.env_id != _usual_room and not main.features.profiles.room_name(_usual_room).is_empty():
		main.set_environment(_usual_room)
