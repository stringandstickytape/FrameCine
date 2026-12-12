extends "res://scripts/env/systems/env_system.gd"

## A sound bed (docs/environments.md, "Sound and music"): one looped bed or one-shot of the room, from our own
## synthesiser (scripts/env/env_synth.gd), placed in the room: everywhere, at a place, or around the viewer; a
## one-shot can come back every so often and travel (a moped passing). A room has one sound_bed per sound, each with
## its own id. All of it plays on the room's bus (acoustics.gd BUS, under Environment): ducked under the film, at the
## Environment sound slider and the room's Ambience.
##
## Levels: each sound has its designed level (LEVELS: dBFS RMS at the slider's default, with no film; a one-shot's
## loudest second), 10 dB or more under the level check's target (env_audio.gd LEVEL_TARGET_DB). The player is set
## from the stream's own measured level, so the bed sits there whatever its peaks. gain_db moves it from there; level
## (0..1, live: film.bass for the wall's rumble, weather.rain for rain) scales it; the bed sits film_db lower while
## the film plays (starting, playing, credits) and comes back up in the pre-show, paused, the intermission and after
## the end, over `fade` seconds. "silence" plays nothing: a room that is meant to be silent (the crater) says so.
##
## The streams are made on a worker thread the first time (a few hundred ms each on a desktop), then cached.
##   playing() -> bool, players() -> Array, volume_db() -> float (the player's, before 3D attenuation)
##   designed_db() -> float     where it sits now at the slider's default (no film, before the duck)

const EnvSynth := preload("res://scripts/env/env_synth.gd")
const EnvAudio := preload("res://scripts/env/env_audio.gd")
const Acoustics := preload("res://scripts/env/systems/acoustics.gd")

const SOUNDS: Array[String] = ["silence", "projector", "wall_rumble", "cicadas", "moped", "train", "huskies",
		"hull_creak", "radiator", "rain_glass", "rain_leaves", "gas_hiss", "noise", "rumble", "tick", "creak", "whale",
		"chime", "gong", "bird", "purr", "crickets", "fire", "drips", "wind", "hum", "deep_hum", "fountain", "clock",
		"tube_whine", "three_bells", "candle", "ice_creak", "vcr", "tape_load", "switch_clunk", "valve_hum", "crt_off",
		"channel_clunk", "sonar", "bubbles", "far_car", "scops_owl", "church_bell", "city", "tawny_owl",
		"hooves", "boat_engine", "water_lap", "paddle_wheel", "ship_horn", "ferry_diesel", "ferry_chime",
		"rail_joints", "train_whistle", "diesel_horn", "airship_engines", "jet_cabin", "cabin_chime",
		"coach_diesel", "car_motorway", "climber_hum", "rover_drive", "telegraph_bell",
		"cavern_hum", "cloud_wind", "temple_bell", "aerostat_hum", "giant_clock",
		"foghorn", "ocean_surf", "bamboo_clack", "rain_tin", "grand_clock",
		"gt_w12", "rain_roof", "rain_windscreen", "wiper_swish", "bridge_whoosh", "thunder_roll",
		"rain_panel", "rain_hard", "rain_soft",
		"train_running", "train_wheels", "train_tunnel", "train_idle", "train_horn", "train_doors", "train_knock",
		"leaves_rustle", "wind_chimes", "leaf_gust", "sea_wall_waves", "harbour_lap", "halt_bell", "night_crickets", "mountain_wind", "valley_brook",
		"spring_birds", "nightingale", "bamboo_wind", "lake_ice", "owl_hoots", "undersea", "deep_sea",
		"whale_song", "clock_tick", "tower_chime",
		"rail_bridge", "crossing_bell", "desert_wind", "hawk_cry", "sleigh_bells", "lavender_bees", "turbine_hum", "habitat_air", "lava_bubble", "fire_crackle", "buoy_surf", "jungle_morning", "harbour_gulls", "city_night", "neon_buzz", "meadow_ground", "bumblebee_pass"]
## Each sound's designed level: dBFS RMS on Environment at the slider's default (-18 dB), full level, no film; a
## one-shot's loudest second. The level check's target is -38 dBFS; every bed is 12 dB or more under it.
const LEVELS := {"projector": -51.0, "wall_rumble": -50.0, "cicadas": -54.0, "moped": -52.0, "train": -52.0,
		"huskies": -54.0, "hull_creak": -52.0, "radiator": -55.0, "rain_glass": -52.0, "rain_leaves": -52.0,
		"gas_hiss": -58.0, "noise": -54.0, "rumble": -52.0, "tick": -55.0, "creak": -54.0, "whale": -52.0,
		"chime": -50.0, "gong": -52.0, "bird": -54.0, "purr": -56.0, "crickets": -55.0, "fire": -54.0, "drips": -56.0,
		"wind": -55.0, "hum": -58.0, "deep_hum": -54.0, "fountain": -56.0, "clock": -56.0, "tube_whine": -62.0,
		"three_bells": -50.0, "candle": -58.0, "ice_creak": -55.0, "vcr": -54.0, "tape_load": -58.0,
		"switch_clunk": -54.0, "valve_hum": -58.0, "crt_off": -60.0, "channel_clunk": -55.0, "sonar": -56.0,
		"bubbles": -57.0, "far_car": -56.0, "scops_owl": -58.0, "church_bell": -54.0, "city": -58.0,
		"tawny_owl": -58.0, "hooves": -56.0, "boat_engine": -52.0, "water_lap": -57.0,
		"paddle_wheel": -54.0, "ship_horn": -54.0, "ferry_diesel": -53.0, "ferry_chime": -53.0,
		"rail_joints": -53.0, "train_whistle": -54.0, "diesel_horn": -54.0, "airship_engines": -55.0,
		"jet_cabin": -55.0, "cabin_chime": -53.0,
		"coach_diesel": -53.0, "car_motorway": -54.0, "climber_hum": -55.0, "rover_drive": -54.0,
		"telegraph_bell": -53.0,
		"cavern_hum": -55.0, "cloud_wind": -56.0, "temple_bell": -54.0, "aerostat_hum": -55.0,
		"giant_clock": -56.0,
		"foghorn": -54.0, "ocean_surf": -55.0, "bamboo_clack": -55.0, "rain_tin": -53.0, "grand_clock": -56.0,
		"gt_w12": -54.0, "rain_roof": -53.0, "rain_windscreen": -54.0, "wiper_swish": -58.0,
		"bridge_whoosh": -53.0, "thunder_roll": -52.0,
		"rain_panel": -52.0, "rain_hard": -53.0, "rain_soft": -56.0,
		"train_running": -51.0, "train_wheels": -51.0, "train_tunnel": -50.0, "train_idle": -58.0, "train_horn": -52.0, "train_doors": -55.0, "train_knock": -50.0,
		"rail_bridge": -53.0, "crossing_bell": -58.0,
		# Keep the later journey sounds at their original fallback mix explicitly.
		"leaves_rustle": -60.0, "wind_chimes": -60.0, "leaf_gust": -60.0, "sea_wall_waves": -60.0,
		"harbour_lap": -60.0, "halt_bell": -60.0, "night_crickets": -60.0, "mountain_wind": -60.0,
		"valley_brook": -60.0, "spring_birds": -60.0, "nightingale": -60.0, "bamboo_wind": -60.0,
		"lake_ice": -60.0, "owl_hoots": -60.0, "undersea": -60.0, "deep_sea": -60.0, "whale_song": -60.0,
		"clock_tick": -60.0, "tower_chime": -60.0, "desert_wind": -60.0, "hawk_cry": -60.0,
		"sleigh_bells": -60.0, "lavender_bees": -60.0, "turbine_hum": -60.0, "habitat_air": -60.0,
		"lava_bubble": -60.0, "fire_crackle": -60.0, "buoy_surf": -60.0, "jungle_morning": -60.0,
		"harbour_gulls": -60.0, "city_night": -60.0, "neon_buzz": -60.0, "meadow_ground": -60.0,
		"bumblebee_pass": -60.0}
## The states in which the film plays: the bed sits film_db lower.
const FILM_STATES: Array[String] = ["starting", "playing", "credits"]
## Under this linear gain a bed stops its players.
const OFF := 0.001


static func spec() -> Dictionary:
	return {
		"kind": "sound",
		"description": "A looped bed or a one-shot from our own synthesiser, placed in the room: projector clatter, "
				+ "rumble through a wall, cicadas, a passing moped, a far freight train, far huskies, hull creaks, a "
				+ "ticking radiator, rain on glass or leaves, gas lamp hiss, crickets, a fire's crackle, drips, wind, "
				+ "a motor's hum, the deep's hum, a fountain, a clock, a picture tube's whine, a three-tone house bell, "
				+ "a candle's gutter, ice creaking, a video recorder taking a tape, a cassette loading, a telly's power "
				+ "switch, its valves' hum warming up, its tube's tick as it goes off, a channel knob's clunk, a "
				+ "sonar's ping, a vent's bubbles, a far car on a highway, a scops owl's call over the roofs, a far "
				+ "church bell, a city's murmur from the streets below, a tawny owl in the trees, a horse and cart "
				+ "passing on setts, a narrowboat's slow diesel through a bulkhead, water lapping on a hull, "
				+ "a sternwheeler's paddle wheel, an ocean liner's horn, a ferry's twin diesels, a maritime PA chime, a bird, a purr or silence. It sits well under the film (its designed "
				+ "level, ducked under the film, lower while the film plays) and can follow a channel by its level "
				+ "(film.bass, weather.rain, weather.wet).",
		"params": {
			"sound": {"type": "enum", "values": SOUNDS, "default": "silence",
					"description": "the sound; silence plays nothing"},
			"gain_db": {"type": "float", "min": -30.0, "max": 6.0, "default": 0.0, "live": true, "loudness": true,
					"description": "dB from the sound's designed level (12 dB or more under the level check's target)"},
			"level": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true, "loudness": true,
					"description": "how much of it (linear; 0: off); bind it to film.bass, weather.rain or a setting"},
			"film_db": {"type": "float", "min": -40.0, "max": 0.0, "default": -8.0, "live": true,
					"description": "dB lower while the film plays (starting, playing, credits); up again in the "
					+ "pre-show, paused, the intermission and after the end"},
			"fade": {"type": "float", "min": 0.1, "max": 20.0, "default": 3.0,
					"description": "seconds a change of state takes"},
			"place": {"type": "enum", "values": ["everywhere", "at", "around", "points"], "default": "everywhere",
					"description": "everywhere (no direction), at a place, around the viewer (voices round at), or at "
					+ "each of points (a loop: each starts elsewhere in it, so no two are alike: rain all over a roof)"},
			"points": {"type": "list", "of": {"type": "vec3", "min": -500.0, "max": 500.0}, "max": 12, "default": [], "live": true,
					"description": "points: where the voices are, in the room's frame (together they are the bed's level)"},
			"at": {"type": "vec3", "min": -500.0, "max": 500.0, "default": [0.0, 1.2, 0.0], "live": true,
					"description": "where it is, in the room's frame (the seat at the origin, the screen to -Z)"},
			"to": {"type": "vec3", "min": -500.0, "max": 500.0, "default": null, "nullable": true,
					"description": "a one-shot travels from at to here over its length (a moped passing)"},
			"radius": {"type": "float", "min": 0.5, "max": 50.0, "default": 3.0,
					"description": "around: metres from at"},
			"voices": {"type": "int", "min": 1, "max": 4, "default": 4,
					"description": "around: how many places round the viewer (each starts the loop elsewhere)"},
			"reach": {"type": "float", "min": 0.5, "max": 500.0, "default": 4.0,
					"description": "metres within which a placed sound is at its level; it falls off beyond"},
			"every": {"type": "float", "min": 0.0, "max": 7200.0, "default": 0.0,
					"description": "a one-shot: seconds between plays (0: only when a cue plays it); a loop ignores it"},
			"jitter": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.3,
					"description": "how much each gap varies (a share of every)"},
			"pitch": {"type": "float", "min": 0.5, "max": 2.0, "default": 1.0,
					"description": "playback pitch (and speed)"},
			"vary": {"type": "float", "min": 0.0, "max": 0.3, "default": 0.05,
					"description": "a one-shot's pitch varies this much each time"},
		},
		"actions": {"play": "plays the one-shot now (args: gain_db)", "stop": "fades the bed out (args: seconds)",
				"start": "fades it back in (args: seconds)"},
		"cost": {"draws": 0, "triangles": 0, "lights": 0, "particles": 0, "texture_mb": 0, "voices": 12},
	}


var _stream: AudioStreamWAV
var _stream_level := 0.0
var _task := -1
var _made: AudioStreamWAV
var _made_level := 0.0
var _players: Array[Node] = []
var _state_db := 0.0
var _state_target := 0.0
## The stop / start actions: 1 sounding, 0 faded out.
var _on := 1.0
var _on_target := 1.0
var _on_seconds := 1.0
var _until := 0.0
## A travelling one-shot: [player, from, to, seconds, t]
var _travel: Array = []
var _rng := RandomNumberGenerator.new()
var _pending_play := false
## Live linear multiplier from another system (e.g. motorway overbridge rain occlusion); 1.0 by default.
var external_gain := 1.0
## One-shots played (tests).
var plays := 0


func _sound() -> String:
	return str(params.get("sound", "silence"))


func is_loop() -> bool:
	return _sound() in EnvSynth.LOOPS


func setup() -> void:
	_rng.seed = hash(id + _sound())
	if _sound() == "silence":
		return
	Acoustics.ensure_bus()
	_state_db = _film_db() if _in_film() else 0.0
	_state_target = _state_db
	var every := float(params["every"])
	_until = every * _rng.randf_range(0.2, 1.0) if every > 0.0 else 0.0
	if EnvSynth.cached(_sound()):
		_ready_stream(EnvSynth.stream(_sound()))
	else:
		_task = WorkerThreadPool.add_task(_make_job, false, "sound_bed " + _sound())


func _make_job() -> void:
	_made = EnvSynth.make(_sound())
	_made_level = EnvSynth.level_db(_made)


## The streams' measured levels, by sound (the main thread).
static var _levels := {}


func _ready_stream(w: AudioStreamWAV) -> void:
	_stream = w
	if _made == w:
		_levels[_sound()] = _made_level
	elif not _levels.has(_sound()):
		_levels[_sound()] = EnvSynth.level_db(w)
	_stream_level = float(_levels[_sound()])
	if is_loop():
		_start_loop()
	elif _pending_play:
		_pending_play = false
		_play_once(0.0)


func _in_film() -> bool:
	return host != null and host.get("timeline") != null and str(host.timeline.state) in FILM_STATES


func _film_db() -> float:
	return float(params["film_db"])


## The player's volume for the bed's level now (before 3D attenuation), per voice.
func volume_db() -> float:
	return designed_db() - EnvAudio.DEFAULT_DB - _stream_level - 10.0 * log(float(_voices())) / log(10.0)


## Where the bed sits now at the slider's default (dBFS RMS, no film): its level, gain, level, state and fades.
func designed_db() -> float:
	var g := _gain()
	return float(LEVELS.get(_sound(), -60.0)) + float(params["gain_db"]) + _state_db * EnvAudio.dip + linear_to_db(maxf(g, 1e-6))


func _gain() -> float:
	return float(params["level"]) * _on * clampf(external_gain, 0.0, 1.0) * EnvAudio.RoomMix.sound_gain(_sound())


func _voices() -> int:
	if str(params["place"]) == "points":
		return maxi((params["points"] as Array).size(), 1) if is_loop() else 1
	return int(params["voices"]) if str(params["place"]) == "around" and is_loop() else 1


func _new_player(at: Variant) -> Node:
	var p: Node
	if at is Vector3:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = float(params["reach"])
		p3.max_db = 0.0
		p3.attenuation_filter_db = 0.0
		p3.position = at
		p = p3
	else:
		p = AudioStreamPlayer.new()
	p.name = "%s_%d" % [id, _players.size()]
	p.set("bus", Acoustics.BUS)
	p.set("stream", _stream)
	p.set("pitch_scale", float(params["pitch"]))
	own(p)
	_players.append(p)
	return p


func _places() -> Array:
	var at := RoomSchemaRef.vec3(params["at"])
	match str(params["place"]):
		"at":
			return [at]
		"points":
			var pts: Array = (params["points"] as Array).map(func(v: Variant) -> Vector3: return RoomSchemaRef.vec3(v))
			if pts.is_empty():
				return [at]
			return pts if is_loop() else [pts[0]]
		"around":
			var out: Array = []
			var n := _voices()
			var r := float(params["radius"])
			for k in n:
				var a := TAU * (k + 0.5) / n
				out.append(at + Vector3(sin(a) * r, 0.0, cos(a) * r))
			return out
	return [null]


func _start_loop() -> void:
	# A saved document can build its systems before the room enters the tree.
	# Let the first live tick start cached loops once the players can actually play.
	if not is_inside_tree() or _stream == null or not _players.is_empty() or _gain() < OFF:
		return
	var places := _places()
	var length := _stream.get_length()
	for k in places.size():
		var p := _new_player(places[k])
		p.set("volume_db", volume_db())
		p.call("play", fmod(length * (float(k) / places.size() + _rng.randf_range(0.0, 0.2)), length))


func _stop_players() -> void:
	for p in _players:
		if is_instance_valid(p):
			_owned.erase(p)
			p.queue_free()
	_players.clear()
	_travel.clear()


func _play_once(extra_db: float) -> void:
	if _stream == null:
		_pending_play = true
		return
	if _gain() < OFF:
		return
	var places := _places()
	var to: Variant = params.get("to")
	var at: Variant = places[0]
	if to != null and at == null:
		at = RoomSchemaRef.vec3(params["at"])
	var p := _new_player(at)
	p.set("volume_db", volume_db() + extra_db)
	p.set("pitch_scale", float(params["pitch"]) * (1.0 + float(params["vary"]) * _rng.randf_range(-1.0, 1.0)))
	p.set_meta("extra_db", extra_db)
	p.connect("finished", _on_finished.bind(p))
	plays += 1
	p.call("play")
	if to != null:
		_travel.append([p, at, RoomSchemaRef.vec3(to), _stream.get_length() / float(p.get("pitch_scale")), 0.0])


func _on_finished(p: Node) -> void:
	_players.erase(p)
	_owned.erase(p)
	for i in range(_travel.size() - 1, -1, -1):
		if _travel[i][0] == p:
			_travel.remove_at(i)
	p.queue_free()


func act(action: String, args: Dictionary) -> void:
	match action:
		"play":
			if not is_loop() and _sound() != "silence":
				_play_once(float(args.get("gain_db", 0.0)))
		"stop":
			_on_target = 0.0
			_on_seconds = maxf(float(args.get("seconds", 2.0)), 0.01)
		"start":
			_on_target = 1.0
			_on_seconds = maxf(float(args.get("seconds", 2.0)), 0.01)


func on_state(state: String, _previous: String) -> void:
	_state_target = _film_db() if state in FILM_STATES else 0.0


func _param_changed(param: String, _value: Variant) -> void:
	if param == "film_db":
		_state_target = _film_db() if _in_film() else 0.0
	elif param == "points" or param == "at":
		_sync_positions()


func _sync_positions() -> void:
	if _players.is_empty():
		return
	var places := _places()
	if is_loop():
		var same := places.size() == _players.size()
		if same:
			for k in places.size():
				if not is_instance_valid(_players[k]) or (places[k] is Vector3) != (_players[k] is AudioStreamPlayer3D):
					same = false
					break
		if same:
			for k in places.size():
				if places[k] is Vector3:
					(_players[k] as AudioStreamPlayer3D).position = places[k]
		else:
			_stop_players()
			_start_loop()
	elif not places.is_empty() and places[0] is Vector3:
		for p in _players:
			if is_instance_valid(p) and p is AudioStreamPlayer3D:
				(p as AudioStreamPlayer3D).position = places[0]


## Moves the bed's `at` point and every active 3D player (e.g. a passing train sweeping past the carriage).
func set_at(pos: Vector3) -> void:
	params["at"] = [pos.x, pos.y, pos.z]
	if str(params.get("place", "everywhere")) == "around":
		_sync_positions()
		return
	for p in _players:
		if is_instance_valid(p) and p is AudioStreamPlayer3D:
			(p as AudioStreamPlayer3D).position = pos


func tick(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		EnvSynth.put(_sound(), _made)
		_ready_stream(_made)
	if _stream == null:
		return
	var rate := absf(_film_db()) / float(params["fade"]) if absf(_film_db()) > 0.0 else 100.0
	_state_db = move_toward(_state_db, _state_target, rate * delta)
	_on = move_toward(_on, _on_target, delta / _on_seconds)
	if is_loop():
		if _gain() < OFF:
			if not _players.is_empty():
				_stop_players()
		elif _players.is_empty():
			_start_loop()
	else:
		var every := float(params["every"])
		if every > 0.0:
			_until -= delta
			if _until <= 0.0:
				_until = every * (1.0 + float(params["jitter"]) * _rng.randf_range(-1.0, 1.0))
				_play_once(0.0)
		for tr: Array in _travel:
			tr[4] = float(tr[4]) + delta
			var p: Node3D = tr[0]
			if is_instance_valid(p):
				p.position = (tr[1] as Vector3).lerp(tr[2], clampf(float(tr[4]) / float(tr[3]), 0.0, 1.0))
	var v := volume_db()
	for p in _players:
		if is_instance_valid(p):
			p.set("volume_db", v + float(p.get_meta("extra_db", 0.0)))


func playing() -> bool:
	return _players.any(func(p: Node) -> bool: return is_instance_valid(p) and bool(p.call("is_playing")))


func players() -> Array[Node]:
	return _players


func stream() -> AudioStreamWAV:
	return _stream


## Tests: wait for the worker (the stream ready now).
func finish_loading() -> void:
	if _task >= 0:
		tick(0.0)
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			EnvSynth.put(_sound(), _made)
			_ready_stream(_made)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
