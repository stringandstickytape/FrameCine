extends Node

## Profiles copy preferences into the normal controls. No file paths, stream
## indices, current head pose or device calibration are part of a profile.
const SECTION := "viewing_profiles"
const NAME_LIMIT := 40
# i18n: begin name
const STARTERS := {
	"film": {"name": "Film night", "room": "cinema", "spatial": true, "light": 0.7, "dip": 1.0},
	"tv": {"name": "TV", "room": "dim_room", "width": 1.9, "distance": 3.2, "boost": 1.5},
	"bed": {"name": "Bedtime", "room": "void", "width": 1.85, "distance": 2.4, "lying": true,
			"night": true, "captions": true, "size": 1.2, "ambient": -60.0, "brightness": -0.06},
	"music": {"name": "Music", "room": "void", "width": 1.3, "distance": 3.0, "ambient": -60.0},
	"documentary": {"name": "Documentary", "room": "dim_room", "width": 3.6, "distance": 3.2,
			"captions": true, "size": 1.15, "background": 0.4, "boost": 3.0, "sharpen": 0.15},
	"vr": {"name": "VR180", "room": "void", "width": 3.0, "distance": 2.5, "spatial": true,
			"reverb": 0.0, "ambient": -60.0, "position": "inside", "edge": 0.03},
}
# i18n: end

signal changed

var main: Node3D
var error := ""
var previous := {}


func ids() -> Array:
	var keys := STARTERS.keys()
	for id: String in main.settings.get_keys(SECTION):
		if id.begins_with("user_"):
			keys.append(id)
	return keys


func title(id: String) -> String:
	if STARTERS.has(id):
		return tr(STARTERS[id].name)
	var entry: Variant = main.settings.get_value(SECTION, id, {})
	return str(entry.get("name", "")).left(NAME_LIMIT) if entry is Dictionary else ""


func customised(id: String) -> bool:
	return main.settings.has_value(SECTION, id)


func room_name(id: String) -> String:
	for room: Array in main.get_environment_list():
		if id == room[0]:
			return str(room[1])
	return ""


func capture() -> Dictionary:
	var f: Node = main.features
	var sub: Node = f.subtitles.display
	var seat: int = f.seat.seat
	var names: Array = f.seat.names()
	return {
		"room": main.env_id, "fixed": main.screen_fixed(), "light": main.room_light, "dim": f.light_follow.enabled,
		"play_level": f.light_follow.play_level, "seat": names[seat] if seat >= 0 and seat < names.size() else "",
		"nudge": f.seat.nudge, "width": main.screen_width, "distance": main.screen_distance,
		"height": main.screen_height_offset, "yaw": main.screen_yaw, "curve": f.curve.amount,
		"lying": f.pose.lying, "follow": f.pose.follow,
		"captions": bool(main.settings.get_value("subtitles", "enabled", false)),
		"forced": f.languages.forced_auto, "subtitle_languages": f.languages.subtitle_languages.duplicate(),
		"size": sub.scale_factor, "position": sub.position_mode, "offset": sub.offset,
		"spherical_mode": sub.spherical_mode,
		"original_bitmaps": sub.original_bitmaps,
		"depth": sub.depth, "background": sub.background,
		"audio_languages": f.languages.audio_languages.duplicate(), "volume": main.volume,
		"night": f.night.night, "strength": f.night.strength, "boost": f.night.boost_db,
		"dialogue_mode": f.night.dialogue_mode,
		"ambient": f.env_audio.environment_db, "dip": f.env_audio.dip,
		"spatial": f.speakers.enabled, "reverb": f.speakers.reverb, "lfe": f.speakers.lfe,
		"picture": f.picture.values.duplicate(), "steady": f.picture.steady,
		"hdr": f.hdr.values.duplicate(), "tone_map": f.hdr.enabled,
		"edge": f.edge_fade.width, "grain": f.projector.grain, "weave": f.projector.weave,
	}


## Starters deliberately keep the listener's volume and language preferences.
## VR180 sets viewing preferences, leaving the file's own projection intact.
func _starter(id: String) -> Dictionary:
	var p := capture()
	p.merge({"light": 1.0, "dim": true, "play_level": 0.35, "seat": "", "nudge": Vector3.ZERO,
			"height": 0.0, "yaw": 0.0, "curve": 0.0, "lying": false, "follow": false,
			"captions": false, "size": 1.0, "position": "below", "offset": 0.0, "depth": 0.0,
			"background": 0.0, "night": false, "dialogue_mode": false, "strength": 1.0, "boost": 0.0, "ambient": -18.0,
			"dip": 1.0, "spatial": false, "reverb": 1.0, "lfe": false, "steady": true,
			"tone_map": true, "edge": 0.0, "grain": 0.0, "weave": 0.0}, true)
	p.picture = main.features.picture.defaults()
	p.fixed = id == "film"
	for k: String in main.features.hdr.RANGES:
		p.hdr[k] = main.features.hdr.RANGES[k][2]
	for k: String in STARTERS[id]:
		if p.has(k):
			p[k] = STARTERS[id][k]
		elif p.picture.has(k):
			p.picture[k] = STARTERS[id][k]
	return p


static func _matches(p: Dictionary, template: Dictionary) -> bool:
	for k: String in template:
		var value: Variant = p.get(k)
		if typeof(value) != typeof(template[k]):
			return false
		if value is float and not is_finite(value):
			return false
		if value is Vector3 and not value.is_finite():
			return false
		if value is Dictionary and not _matches(value, template[k]):
			return false
	return true


func read(id: String) -> Dictionary:
	if STARTERS.has(id) and not customised(id):
		return _starter(id)
	var record: Variant = main.settings.get_value(SECTION, id, {})
	if record is Dictionary and record.get("values") is Dictionary:
		var values: Dictionary = record.values.duplicate(true)
		# Old profiles predate the spherical placement choice.
		if not values.has("spherical_mode"):
			values.spherical_mode = "original"
		if not values.has("original_bitmaps"):
			values.original_bitmaps = false
		if not values.has("dialogue_mode"):
			values.dialogue_mode = false
		if _matches(values, capture()):
			return values
	return {}


func save_as(label: String) -> String:
	var clean := label.strip_edges().left(NAME_LIMIT)
	if clean.is_empty():
		error = tr("Enter a profile name.")
		return ""
	for id: String in ids():
		if title(id).nocasecmp_to(clean) == 0:
			error = tr("That profile name is already in use.")
			return ""
	var key := "user_" + clean.to_lower().sha256_text().left(16)
	return key if _store(key, clean) else ""


func update(id: String) -> bool:
	return id in ids() and _store(id, title(id))


func _store(id: String, label: String) -> bool:
	if room_name(main.env_id).is_empty():
		error = tr("Save the room before saving a profile.")
		return false
	error = ""
	main.settings.set_value(SECTION, id, {"name": label, "values": capture()})
	changed.emit()
	return true


func remove(id: String) -> void:
	if id in ids():
		main.settings.set_value(SECTION, id, null)
		changed.emit()


func use(id: String) -> bool:
	var before := capture()
	if not _apply(read(id)):
		return false
	previous = before if not room_name(before.room).is_empty() else {}
	changed.emit()
	return true


func restore() -> bool:
	if previous.is_empty() or not _apply(previous):
		return false
	previous = {}
	changed.emit()
	return true


func _apply(p: Dictionary) -> bool:
	error = ""
	if p.is_empty():
		error = tr("This profile is incomplete.")
		return false
	if room_name(p.room).is_empty():
		error = tr("This profile's room is unavailable.")
		return false
	# Let the room load its own defaults first. An asset pack may still be
	# downloading. Do not apply any of the remaining preferences if it failed.
	var sphere_yaw: float = main.screen.sphere_yaw
	if main.env_id != p.room:
		main.set_environment(p.room)
		if main.env_id != p.room:
			error = tr("This profile's room is unavailable.")
			return false
	var f: Node = main.features
	_place(p)
	main.screen.sphere_yaw = sphere_yaw
	main.set_room_light(clampf(p.light, 0.0, 2.0))
	f.light_follow.set_enabled(p.dim)
	f.light_follow.set_play_level(p.play_level)
	for k: String in f.picture.RANGES:
		f.picture.set_value(k, p.picture[k])
	f.picture.set_steady(p.steady)
	for k: String in f.hdr.RANGES:
		f.hdr.set_value(k, p.hdr[k])
	f.hdr.set_enabled(p.tone_map)
	f.edge_fade.set_width(p.edge)
	f.projector.set_grain(p.grain)
	f.projector.set_weave(p.weave)
	var sub: Node = f.subtitles.display
	sub.set_scale_factor(p.size)
	sub.set_position_mode(p.position)
	sub.set_spherical_mode(p.spherical_mode)
	sub.set_original_bitmaps(p.original_bitmaps)
	sub.set_offset(p.offset)
	sub.set_depth(p.depth)
	sub.set_background(p.background)
	f.languages.apply_preferences(p.audio_languages, p.subtitle_languages, p.captions, p.forced)
	f.night.set_strength(p.strength)
	f.night.set_dialogue_boost(p.boost)
	f.night.set_night(p.night)
	f.night.set_dialogue_mode(p.dialogue_mode)
	f.env_audio.set_environment_db(p.ambient)
	f.env_audio.set_dip(p.dip)
	f.speakers.set_reverb(p.reverb)
	f.speakers.set_lfe(p.lfe)
	main.set_volume(p.volume)
	# A source opened without discrete audio needs to reopen to supply it.
	# Never restart a live stream. Its next open will take the new preference.
	if f.speakers.enabled != p.spatial:
		f.speakers.set_enabled(p.spatial, main.player.can_seek())
	return true


func _place(p: Dictionary) -> void:
	var f: Node = main.features
	f.pose.set_follow(false)
	f.pose.set_lying(false)
	var names: Array = f.seat.names()
	var index := names.find(p.seat) if p.seat != "" else -1
	if index != f.seat.seat:
		f.seat.choose_seat(index)
	f.seat.set_nudge(p.nudge)
	if main.room_owns_screen():
		# The room's screen follows its anchor and seat, even if the room has
		# changed since the profile was saved.
		f.seat.home_screen()
	f.pose.set_lying(p.lying)
	if not main.screen_fixed():
		main.screen_yaw = p.yaw
		main.screen_turn = NAN
		f.pose.yaw = p.yaw
		main.set_screen(p.width, p.distance, p.height)
		f.curve.set_amount(p.curve)
	f.pose.set_follow(p.follow)
