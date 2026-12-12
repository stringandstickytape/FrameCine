extends RefCounted
## Multipliers on authored room levels. Leave film, interface, ducking, and the room's own
## time-varying gains alone. Like the Environment bus, one active mix spans room changes.
signal changed
const SECTION := "room_mixes"
const CHANNELS := ["weather", "machinery", "distance", "animals", "music", "reverb", "events"]
const SLOTS := ["A", "B", "C"]
const Synth := preload("res://scripts/env/env_synth.gd")
const WEATHER := ["drips", "wind", "rain_glass", "rain_leaves", "cloud_wind", "rain_tin", "rain_roof",
		"rain_windscreen", "thunder_roll", "rain_panel", "rain_hard", "rain_soft", "leaves_rustle",
		"leaf_gust", "mountain_wind", "bamboo_wind", "desert_wind", "lake_ice"]
const ANIMALS := ["cicadas", "huskies", "whale", "bird", "purr", "crickets", "scops_owl", "tawny_owl",
		"hooves", "night_crickets", "spring_birds", "nightingale", "owl_hoots", "whale_song", "hawk_cry",
		"lavender_bees", "jungle_morning", "harbour_gulls", "bumblebee_pass"]
const DISTANCE := ["wall_rumble", "moped", "train", "rumble", "fountain", "fire", "far_car", "city",
		"church_bell", "ocean_surf", "water_lap", "sea_wall_waves", "harbour_lap", "valley_brook",
		"undersea", "deep_sea", "fire_crackle", "buoy_surf", "city_night", "meadow_ground", "lava_bubble",
		"candle", "bubbles", "bamboo_clack", "ice_creak", "cavern_hum"]
static var _levels := {}
var settings: RefCounted


static func category(sound: String) -> String:
	if sound in WEATHER:
		return "weather"
	if sound in ANIMALS:
		return "animals"
	if sound in DISTANCE:
		return "distance"
	return "machinery"


static func gain(channel: String) -> float:
	return float(_levels.get(channel, 1.0))


static func sound_gain(sound: String) -> float:
	if _levels.is_empty():
		return 1.0
	return gain(category(sound)) * (1.0 if sound in Synth.LOOPS else gain("events"))


static func track_event(voice: Node, sound: String, base_db: float) -> void:
	voice.set_meta("mix_sound", sound)
	voice.set_meta("mix_db", base_db)
	voice.add_to_group("room_mix_events")
	update_event(voice)


static func update_event(voice: Node) -> void:
	var v := sound_gain(voice.get_meta("mix_sound"))
	voice.volume_db = float(voice.get_meta("mix_db")) + linear_to_db(maxf(v, 1e-6))


static func _clean(data: Variant) -> Dictionary:
	var out := {}
	if data is Dictionary:
		for key: String in CHANNELS:
			var v: Variant = data.get(key)
			if (v is float or v is int) and is_finite(float(v)) and v < 1:
				out[key] = maxf(0.0, v)
	return out


func load_active(store: RefCounted) -> void:
	settings = store
	_levels = _clean(settings.get_value(SECTION, "active", {}))
	changed.emit()


func _apply(values: Dictionary) -> void:
	_levels = _clean(values)
	settings.set_value(SECTION, "active", _levels.duplicate())
	changed.emit()


func set_gain(channel: String, amount: float) -> void:
	if channel in CHANNELS and is_finite(amount):
		var values := _levels.duplicate()
		values[channel] = amount
		_apply(values)


func reset() -> void:
	_apply({})


func exists(slot: String) -> bool:
	return slot in SLOTS and settings.get_value(SECTION, slot, false) is Dictionary


func save(slot: String) -> void:
	if slot in SLOTS:
		settings.set_value(SECTION, slot, _levels.duplicate())
		changed.emit()


func recall(slot: String) -> void:
	if exists(slot):
		_apply(settings.get_value(SECTION, slot, {}))
