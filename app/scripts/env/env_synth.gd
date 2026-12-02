extends RefCounted

## The room's synthesised sounds (docs/environments.md, "The audio buses" and "Sound and music"): made here from sines
## and noise, so they are ours (no samples, no licence). Each is made at the film's reference level (REFERENCE_DB RMS
## over its sounding part), so the Environment bus's default (-18 dB) puts it 18 dB under the film. Cached per name.
## Static; preload to use.
##   EnvSynth.stream(name) -> AudioStreamWAV     NAMES; the beds (LOOPS) loop without a seam
##   EnvSynth.make(name) -> AudioStreamWAV       the same, made anew and not cached: safe on a worker thread
##   EnvSynth.put(name, stream), cached(name)    the cache (the main thread)
##   EnvSynth.rms_db(stream) -> float            its RMS level (dBFS); loudest_db(stream, seconds): its loudest window
##   EnvSynth.piano_note(midi, detune_cents)     a player piano's note (scripts/env/systems/music.gd), cached
##   EnvSynth.organ_note(midi, stop)             a pipe organ's note: an attack and a looped steady tone, cached
## The first seven (chime .. creak) are the foundation's, made exactly as before: the cinema's chime is unchanged.

const RATE := 44100
## The film's reference level: dialogue in a film mixed for the home is about -20 dBFS RMS.
const REFERENCE_DB := -20.0
const NAMES: Array[String] = ["chime", "gong", "rumble", "tick", "noise", "whale", "creak",
		"projector", "wall_rumble", "cicadas", "moped", "train", "huskies", "hull_creak", "radiator", "rain_glass",
		"rain_leaves", "gas_hiss", "bird", "purr", "crickets", "fire", "drips", "wind", "hum", "deep_hum", "fountain",
		"clock", "tube_whine", "three_bells", "candle", "ice_creak", "vcr", "tape_load", "switch_clunk", "valve_hum",
		"crt_off", "channel_clunk", "sonar", "bubbles", "far_car", "scops_owl", "church_bell", "city", "tawny_owl",
		"hooves", "boat_engine", "water_lap", "paddle_wheel", "ship_horn", "ferry_diesel", "ferry_chime",
		"rail_joints", "train_whistle", "diesel_horn", "airship_engines", "jet_cabin", "cabin_chime",
		"coach_diesel", "car_motorway", "climber_hum", "rover_drive", "telegraph_bell",
		"cavern_hum", "cloud_wind", "temple_bell", "aerostat_hum", "giant_clock",
		"foghorn", "ocean_surf", "bamboo_clack", "rain_tin", "grand_clock",
		"gt_w12", "rain_roof", "rain_windscreen", "wiper_swish", "bridge_whoosh", "thunder_roll",
		"rain_panel", "rain_hard", "rain_soft",
		"train_running", "train_wheels", "train_tunnel", "train_idle", "train_horn", "train_doors", "train_knock",
		"rail_bridge", "crossing_bell",
		"leaves_rustle", "wind_chimes", "leaf_gust", "sea_wall_waves", "harbour_lap", "halt_bell",
		"night_crickets", "mountain_wind", "valley_brook",
		"spring_birds", "nightingale", "bamboo_wind", "lake_ice", "owl_hoots", "undersea", "deep_sea",
		"whale_song", "clock_tick", "tower_chime", "desert_wind", "hawk_cry", "sleigh_bells", "lavender_bees", "turbine_hum", "habitat_air", "lava_bubble", "fire_crackle", "buoy_surf", "cicadas", "jungle_morning", "harbour_gulls", "city_night", "neon_buzz", "meadow_ground", "bumblebee_pass"]
## The sounds that are recordings, not synthesised: cut from CC0 field recordings (environments/CREDITS.md;
## tools/rain_samples/make.py and tools/train_samples/make.py make them). 16-bit mono PCM, read as they are.
const RECORDED := {"rain_panel": "res://environments/sounds/rain_panel.wav",
		"rain_hard": "res://environments/sounds/rain_hard.wav", "rain_soft": "res://environments/sounds/rain_soft.wav",
		"train_running": "res://environments/sounds/train_running.wav",
		"train_wheels": "res://environments/sounds/train_wheels.wav",
		"train_knock": "res://environments/sounds/train_knock.wav",
		"train_tunnel": "res://environments/sounds/train_tunnel.wav",
		"train_idle": "res://environments/sounds/train_idle.wav",
		"train_horn": "res://environments/sounds/train_horn.wav",
		"train_doors": "res://environments/sounds/train_doors.wav",
		# The journeys that never were (tools/journey_samples/make.py).
		"leaves_rustle": "res://environments/sounds/leaves_rustle.wav",
		"wind_chimes": "res://environments/sounds/wind_chimes.wav",
		"leaf_gust": "res://environments/sounds/leaf_gust.wav",
		"sea_wall_waves": "res://environments/sounds/sea_wall_waves.wav",
		"harbour_lap": "res://environments/sounds/harbour_lap.wav",
		"halt_bell": "res://environments/sounds/halt_bell.wav",
		"night_crickets": "res://environments/sounds/night_crickets.wav",
		"mountain_wind": "res://environments/sounds/mountain_wind.wav",
		"valley_brook": "res://environments/sounds/valley_brook.wav",
		"spring_birds": "res://environments/sounds/spring_birds.wav",
		"nightingale": "res://environments/sounds/nightingale.wav",
		"bamboo_wind": "res://environments/sounds/bamboo_wind.wav",
		"lake_ice": "res://environments/sounds/lake_ice.wav",
		"owl_hoots": "res://environments/sounds/owl_hoots.wav",
		"undersea": "res://environments/sounds/undersea.wav",
		"deep_sea": "res://environments/sounds/deep_sea.wav",
		"whale_song": "res://environments/sounds/whale_song.wav",
		"clock_tick": "res://environments/sounds/clock_tick.wav",
		"tower_chime": "res://environments/sounds/tower_chime.wav",
		"desert_wind": "res://environments/sounds/desert_wind.wav",
		"hawk_cry": "res://environments/sounds/hawk_cry.wav",
		"sleigh_bells": "res://environments/sounds/sleigh_bells.wav",
		"lavender_bees": "res://environments/sounds/lavender_bees.wav",
		"turbine_hum": "res://environments/sounds/turbine_hum.wav",
		"habitat_air": "res://environments/sounds/habitat_air.wav",
		"lava_bubble": "res://environments/sounds/lava_bubble.wav",
		"fire_crackle": "res://environments/sounds/fire_crackle.wav",
		"buoy_surf": "res://environments/sounds/buoy_surf.wav",
		"cicadas": "res://environments/sounds/cicadas.wav",
		"jungle_morning": "res://environments/sounds/jungle_morning.wav",
		"harbour_gulls": "res://environments/sounds/harbour_gulls.wav",
		"city_night": "res://environments/sounds/city_night.wav",
		"neon_buzz": "res://environments/sounds/neon_buzz.wav",
		"meadow_ground": "res://environments/sounds/meadow_ground.wav",
		"bumblebee_pass": "res://environments/sounds/bumblebee_pass.wav"}
## Seconds each lasts (a loop: its loop's length).
const LENGTHS := {"chime": 2.5, "gong": 4.0, "rumble": 3.0, "tick": 0.08, "noise": 4.0, "whale": 5.0, "creak": 1.2,
		"projector": 4.0, "wall_rumble": 8.0, "cicadas": 6.0, "moped": 8.0, "train": 40.0, "huskies": 7.0,
		"hull_creak": 3.5, "radiator": 16.0, "rain_glass": 6.0, "rain_leaves": 6.0, "gas_hiss": 4.0, "bird": 1.2,
		"purr": 4.0, "crickets": 6.0, "fire": 8.0, "drips": 8.0, "wind": 12.0, "hum": 4.0, "deep_hum": 8.0,
		"fountain": 6.0, "clock": 4.0, "tube_whine": 2.0, "three_bells": 3.2, "candle": 0.9, "ice_creak": 2.6,
		"vcr": 4.5, "tape_load": 8.0, "switch_clunk": 0.6, "valve_hum": 8.0, "crt_off": 1.4, "channel_clunk": 0.45,
		"sonar": 3.0, "bubbles": 6.0, "far_car": 34.0, "scops_owl": 9.0, "church_bell": 14.0, "city": 12.0,
		"tawny_owl": 7.0, "hooves": 16.0, "boat_engine": 8.0, "water_lap": 12.0, "paddle_wheel": 6.0,
		"ship_horn": 5.5, "ferry_diesel": 8.0, "ferry_chime": 3.4,
		"rail_joints": 8.0, "train_whistle": 4.5, "diesel_horn": 4.2, "airship_engines": 8.0,
		"jet_cabin": 8.0, "cabin_chime": 2.4,
		"coach_diesel": 8.0, "car_motorway": 8.0, "climber_hum": 8.0, "rover_drive": 8.0, "telegraph_bell": 3.0,
		"cavern_hum": 8.0, "cloud_wind": 12.0, "temple_bell": 5.5, "aerostat_hum": 8.0, "giant_clock": 4.0,
		"foghorn": 6.0, "ocean_surf": 12.0, "bamboo_clack": 3.2, "rain_tin": 6.0, "grand_clock": 4.0,
		"gt_w12": 8.0, "rain_roof": 6.0, "rain_windscreen": 6.0, "wiper_swish": 6.0,
		"bridge_whoosh": 1.4, "thunder_roll": 6.5, "rain_panel": 44.0, "rain_hard": 44.0, "rain_soft": 40.0,
		"train_running": 38.0, "train_wheels": 34.7, "train_tunnel": 20.0, "train_idle": 38.0, "train_horn": 4.6, "train_doors": 6.8, "train_knock": 0.22,
		"rail_bridge": 8.0, "crossing_bell": 1.6}
## The sounds that loop (beds); the rest play once.
const LOOPS: Array[String] = ["noise", "projector", "wall_rumble", "cicadas", "radiator", "rain_glass", "rain_leaves",
		"gas_hiss", "crickets", "fire", "drips", "wind", "hum", "deep_hum", "fountain", "clock", "tube_whine", "bubbles",
		"city", "boat_engine", "water_lap", "paddle_wheel", "ferry_diesel",
		"rail_joints", "airship_engines", "jet_cabin",
		"coach_diesel", "car_motorway", "climber_hum", "rover_drive",
		"cavern_hum", "cloud_wind", "aerostat_hum", "giant_clock",
		"ocean_surf", "rain_tin", "grand_clock",
		"gt_w12", "rain_roof", "rain_windscreen", "wiper_swish", "rain_panel", "rain_hard", "rain_soft",
		"train_running", "train_wheels", "train_tunnel", "train_idle", "rail_bridge",
		"leaves_rustle", "wind_chimes", "sea_wall_waves", "harbour_lap", "night_crickets", "mountain_wind", "valley_brook",
		"spring_birds", "nightingale", "bamboo_wind", "lake_ice", "owl_hoots", "undersea", "deep_sea", "clock_tick", "desert_wind", "lavender_bees", "turbine_hum", "habitat_air", "lava_bubble", "fire_crackle", "buoy_surf", "cicadas", "jungle_morning", "harbour_gulls", "city_night", "neon_buzz", "meadow_ground"]
## Sample rates below RATE for the far and low sounds (less to make, nothing lost above their band).
const RATES := {"wall_rumble": 22050, "train": 22050, "huskies": 22050, "radiator": 22050, "moped": 32000,
		"hull_creak": 32000, "purr": 22050, "crickets": 32000, "fire": 32000, "drips": 32000, "wind": 22050,
		"hum": 22050, "deep_hum": 22050, "fountain": 32000, "candle": 32000, "ice_creak": 32000, "vcr": 32000,
		"tape_load": 32000, "switch_clunk": 32000, "valve_hum": 22050, "crt_off": 32000, "channel_clunk": 32000,
		"sonar": 32000, "bubbles": 32000, "far_car": 22050, "scops_owl": 32000, "church_bell": 22050, "city": 22050,
		"tawny_owl": 22050, "hooves": 32000, "boat_engine": 22050, "water_lap": 32000, "paddle_wheel": 22050,
		"ship_horn": 22050, "ferry_diesel": 22050, "ferry_chime": 32000,
		"rail_joints": 22050, "train_whistle": 22050, "diesel_horn": 22050, "airship_engines": 22050,
		"jet_cabin": 22050, "cabin_chime": 32000,
		"coach_diesel": 22050, "car_motorway": 22050, "climber_hum": 22050, "rover_drive": 22050,
		"telegraph_bell": 32000,
		"cavern_hum": 22050, "cloud_wind": 22050, "temple_bell": 32000, "aerostat_hum": 22050, "giant_clock": 32000,
		"foghorn": 22050, "ocean_surf": 22050, "bamboo_clack": 32000, "rain_tin": 32000, "grand_clock": 32000,
		"gt_w12": 22050, "rain_roof": 22050, "rain_windscreen": 32000, "wiper_swish": 32000,
		"bridge_whoosh": 22050, "thunder_roll": 22050,
		"rain_panel": 24000, "rain_hard": 24000, "rain_soft": 24000,
		"train_running": 24000, "train_wheels": 24000, "train_tunnel": 24000, "train_idle": 24000, "train_horn": 24000, "train_doors": 24000, "train_knock": 24000,
		"rail_bridge": 22050, "crossing_bell": 32000}
## The new sounds' peaks stay under this (sparse clicks would clip at the reference RMS).
const PEAK := 0.89
## Seconds of a loop's crossfade (its end into its start).
const CROSSFADE := 0.25
## Music: the piano's notes at these MIDI pitches, the rest by pitch_scale (at most 2 semitones away).
const PIANO_RATE := 32000
const PIANO_STEP := 4
const PIANO_LOW := 33
const PIANO_HIGH := 97
const ORGAN_RATE := 44100
## An organ stop's harmonics (amplitude by harmonic number, from 1).
const STOPS := {
	"flute": [1.0, 0.22, 0.1, 0.42, 0.04, 0.07, 0.0, 0.03],
	"principal": [1.0, 0.55, 0.36, 0.25, 0.18, 0.12, 0.08, 0.06, 0.04, 0.03],
	"full": [1.0, 0.72, 0.38, 0.52, 0.22, 0.32, 0.12, 0.3, 0.08, 0.12, 0.05, 0.16, 0.04, 0.06, 0.03, 0.08],
	"theatre": [1.0, 0.16, 0.07, 0.03],
}

static var _cache := {}
static var _notes := {}


static func stream(sound: String) -> AudioStreamWAV:
	if _cache.has(sound):
		return _cache[sound]
	var w := make(sound)
	if w != null:
		_cache[sound] = w
	return w


static func cached(sound: String) -> bool:
	return _cache.has(sound)


static func put(sound: String, w: AudioStreamWAV) -> void:
	if w != null and not _cache.has(sound):
		_cache[sound] = w


static func make(sound: String) -> AudioStreamWAV:
	if not (sound in NAMES):
		return null
	if RECORDED.has(sound):
		return _recorded(str(RECORDED[sound]), LOOPS.has(sound))
	if NAMES.find(sound) >= 7:
		return _make_new(sound)
	var n := int(RATE * float(LENGTHS[sound]))
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sound)
	var lp := 0.0
	var lp2 := 0.0
	var b := [0.0, 0.0, 0.0]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		match sound:
			"chime":
				for k: Array in [[523.25, 1.0], [1046.5, 0.4], [1568.0, 0.2], [2637.0, 0.08]]:
					v += sin(TAU * float(k[0]) * t) * float(k[1]) * exp(-t * (1.2 + float(k[0]) / 1500.0))
				v *= minf(t / 0.004, 1.0)
			"gong":
				for k: Array in [[98.0, 1.0], [147.0, 0.6], [233.0, 0.4], [311.0, 0.3], [415.0, 0.2]]:
					v += sin(TAU * float(k[0]) * t + sin(TAU * 0.7 * t) * 0.3) * float(k[1]) * exp(-t * 0.8)
				v *= minf(t / 0.01, 1.0)
			"rumble":
				lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.01
				lp2 += (lp - lp2) * 0.01
				v = lp2 * 40.0 * sin(PI * t / float(LENGTHS[sound]))
			"tick":
				v = rng.randf_range(-1.0, 1.0) * exp(-t * 120.0) + sin(TAU * 2400.0 * t) * exp(-t * 200.0) * 0.5
			"noise":
				# Pink-ish noise (three one-pole stages), looped: a bed under rain, wind, a far road.
				var wn := rng.randf_range(-1.0, 1.0)
				b[0] = 0.99765 * b[0] + wn * 0.099
				b[1] = 0.963 * b[1] + wn * 0.2965
				b[2] = 0.57 * b[2] + wn * 1.0527
				v = b[0] + b[1] + b[2] + wn * 0.1848
			"whale":
				var f := 180.0 + 120.0 * sin(PI * t / float(LENGTHS[sound]))
				lp += f / RATE
				v = sin(TAU * lp) * sin(PI * t / float(LENGTHS[sound])) + sin(TAU * lp * 2.0) * 0.2
			"creak":
				var pulse := fmod(t * (30.0 + 25.0 * sin(TAU * 0.6 * t)), 1.0)
				v = (exp(-pulse * 18.0) - 0.05) * sin(PI * t / float(LENGTHS[sound]))
		s[i] = v
	# To the reference level, by the RMS of the part that sounds (over a tenth of the peak).
	var peak := 0.0
	for v in s:
		peak = maxf(peak, absf(v))
	var sum := 0.0
	var count := 0
	for v in s:
		if absf(v) > peak * 0.1:
			sum += v * v
			count += 1
	var rms := sqrt(sum / maxf(count, 1))
	var gain := db_to_linear(REFERENCE_DB) / maxf(rms, 1e-9)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, clampi(int(s[i] * gain * 32767.0), -32767, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if sound == "noise":
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w


## A recorded loop: a 16-bit mono PCM WAV with the plain 44-byte header, looped over its whole length.
static func _recorded(path: String, loops := true) -> AudioStreamWAV:
	var bytes := FileAccess.get_file_as_bytes(path)
	if (bytes.size() < 46 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF"
			or bytes.slice(36, 40).get_string_from_ascii() != "data" or bytes.decode_u16(20) != 1
			or bytes.decode_u16(22) != 1 or bytes.decode_u16(34) != 16):
		push_error("env_synth: %s is not a 16-bit mono PCM WAV with a plain header" % path)
		return null
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(bytes.decode_u32(24))
	w.stereo = false
	w.data = bytes.slice(44, 44 + mini(int(bytes.decode_u32(40)), bytes.size() - 44))
	if loops:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = w.data.size() / 2
	return w


## A 16-bit mono stream's RMS level over its whole length (dBFS).
static func rms_db(w: AudioStreamWAV) -> float:
	var data := w.data
	var n := data.size() / 2
	var sum := 0.0
	for i in n:
		var v := data.decode_s16(i * 2) / 32767.0
		sum += v * v
	return linear_to_db(sqrt(sum / maxf(n, 1)))


## Its loudest window of `seconds` (RMS, dBFS): a one-shot's loud part (a train passing).
static func loudest_db(w: AudioStreamWAV, seconds := 1.0) -> float:
	var data := w.data
	var n := data.size() / 2
	var win := maxi(int(w.mix_rate * seconds), 1)
	var best := 0.0
	var i := 0
	while i < n:
		var sum := 0.0
		var end := mini(i + win, n)
		for j in range(i, end):
			var v := data.decode_s16(j * 2) / 32767.0
			sum += v * v
		best = maxf(best, sum / win)
		i += win / 2
	return linear_to_db(sqrt(best)) if best > 0.0 else -120.0


## How loud it plays (dBFS at 0 dB): a loop's RMS over its length, a one-shot's loudest second. The sound_bed
## system sets its players from this, so a bed sits at its designed level whatever its peaks.
static func level_db(w: AudioStreamWAV) -> float:
	return rms_db(w) if w.loop_mode == AudioStreamWAV.LOOP_FORWARD else loudest_db(w, 1.0)


static func peak_db(w: AudioStreamWAV) -> float:
	var data := w.data
	var peak := 0
	for i in data.size() / 2:
		peak = maxi(peak, absi(data.decode_s16(i * 2)))
	return linear_to_db(peak / 32767.0) if peak > 0 else -120.0


# --- The beds and one-shots of the sound_bed system --------------------------------------------------------------------

## Filters, one sample at a time (state in a small array the caller keeps).
static func _lp(st: PackedFloat32Array, k: int, x: float, a: float) -> float:
	st[k] += (x - st[k]) * a
	return st[k]


## One-pole coefficient for a cut-off (Hz) at a rate.
static func _a(fc: float, rate: float) -> float:
	return 1.0 - exp(-TAU * fc / rate)


## A two-pole resonator: state at k, k+1; coefficients [2 r cos w, -r^2].
static func _res_c(f: float, r: float, rate: float) -> PackedFloat32Array:
	return PackedFloat32Array([2.0 * r * cos(TAU * f / rate), -r * r, 1.0 - r])


static func _res(st: PackedFloat32Array, k: int, x: float, c: PackedFloat32Array) -> float:
	var y := c[2] * x + c[0] * st[k] + c[1] * st[k + 1]
	st[k + 1] = st[k]
	st[k] = y
	return y


## The same resonator at a frequency that moves (its coefficients worked out each sample, nothing allocated).
static func _res_f(st: PackedFloat32Array, k: int, x: float, f: float, rr: float, rate: float) -> float:
	var y := (1.0 - rr) * x + 2.0 * rr * cos(TAU * f / rate) * st[k] - rr * rr * st[k + 1]
	st[k + 1] = st[k]
	st[k] = y
	return y


## Adds a small water drop at `at` seconds into s (a bubble's tone whose pitch rises as it rings, and a soft tap).
static func _plink(s: PackedFloat32Array, rate: float, lead: int, at: float, f0: float, amp: float, rise: float,
		decay: float, rng: RandomNumberGenerator) -> void:
	var start := int(at * rate) + lead
	var ph := 0.0
	for j in int(5.0 / decay * rate):
		var i := start + j
		if i < 0:
			continue
		if i >= s.size():
			break
		var dt := float(j) / rate
		ph += f0 * (1.0 + rise * dt) / rate
		s[i] += (sin(TAU * ph) * exp(-dt * decay) + rng.randf_range(-1.0, 1.0) * exp(-dt * 1500.0) * 0.25) * amp


static func _make_new(sound: String) -> AudioStreamWAV:
	var rate := int(RATES.get(sound, RATE))
	var looped := sound in LOOPS
	var n := int(rate * float(LENGTHS[sound]))
	# A loop is made with a lead-in (the filters settle) and a tail for the crossfade.
	var lead := int(rate * 0.3) if looped else 0
	var xf := int(rate * CROSSFADE) if looped else 0
	var total := lead + n + xf
	var raw := _render(sound, rate, total, lead)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		s[i] = raw[lead + i]
	if looped:
		for i in xf:
			var f := float(i) / xf
			s[i] = s[i] * sqrt(f) + raw[lead + n + i] * sqrt(1.0 - f)
	else:
		# One-shots start and end at rest.
		var edge := mini(int(rate * 0.01), n / 4)
		for i in edge:
			s[i] *= float(i) / edge
			s[n - 1 - i] *= float(i) / edge
	var peak := 0.0
	for v in s:
		peak = maxf(peak, absf(v))
	var sum := 0.0
	var count := 0
	for v in s:
		if absf(v) > peak * 0.1:
			sum += v * v
			count += 1
	var rms := sqrt(sum / maxf(count, 1))
	var gain := minf(db_to_linear(REFERENCE_DB) / maxf(rms, 1e-9), PEAK / maxf(peak, 1e-9))
	return _wav(s, gain, rate, looped)


static func _wav(s: PackedFloat32Array, gain: float, rate: int, looped: bool, loop_begin := 0) -> AudioStreamWAV:
	var n := s.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, clampi(int(s[i] * gain * 32767.0), -32767, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = loop_begin
		w.loop_end = n
	return w


static func _render(sound: String, rate: int, total: int, lead: int) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(total)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sound)
	var st := PackedFloat32Array()
	st.resize(32)
	var r := float(rate)
	match sound:
		"projector":
			# A projector in its booth behind: the claw's pull-down 24 times a second (a sharp click and a knock),
			# its return, the two-blade shutter's whir (48 Hz) and the motor's hum. Every period divides the loop.
			var click := _res_c(2900.0, 0.965, r)
			var body := _res_c(1250.0, 0.94, r)
			var a_whir := _a(700.0, r)
			var amp := PackedFloat32Array()
			for f in 24 * 5:
				amp.append(rng.randf_range(0.75, 1.0))
			for i in total:
				var t := float(i - lead) / r
				var tt := t + 1.0
				var frame := int(floor(tt * 24.0))
				var dt := tt - frame / 24.0
				var k: float = amp[posmod(frame, amp.size())]
				var ex := rng.randf_range(-1.0, 1.0)
				var burst := ex * (exp(-dt * 1100.0) + 0.45 * exp(-maxf(dt - 0.021, 0.0) * 1400.0)
						* (1.0 if dt > 0.021 else 0.0)) * k
				var v := _res(st, 0, burst, click) * 3.0 + _res(st, 2, burst, body) * 1.5
				v += sin(TAU * 190.0 * dt) * exp(-dt * 70.0) * 0.35 * k
				var whir := _lp(st, 4, ex, a_whir) * (0.75 + 0.25 * sin(TAU * 48.0 * tt))
				v += whir * 0.9 + sin(TAU * 100.0 * tt) * 0.05 + sin(TAU * 200.0 * tt) * 0.025
				s[i] = v
		"wall_rumble":
			# The next screen's bass through a wall: low noise under 110 Hz and two low tones that swell slowly
			# (the sound_bed's level follows film.bass).
			var a1 := _a(110.0, r)
			var a2 := _a(70.0, r)
			for i in total:
				var t := float(i - lead) / r
				var x := _lp(st, 1, _lp(st, 0, rng.randf_range(-1.0, 1.0), a1), a2)
				var swell := 0.6 + 0.4 * sin(TAU * t / 8.0) * sin(TAU * t / 4.0 + 0.7)
				s[i] = (x * 9.0 + sin(TAU * 41.0 * t) * 0.18 + sin(TAU * 55.0 * t + 1.0) * 0.12) * swell
		"cicadas":
			# A tree of cicadas on a warm night: three voices, each a buzz (narrow noise near 4-6 kHz) pulsed fast,
			# swelling and falling in turn.
			var voices := [[4300.0, 118.0, 0.0, 1], [5200.0, 92.0, 2.1, 2], [6100.0, 151.0, 4.0, 3]]
			var cs: Array = []
			for vo: Array in voices:
				cs.append(_res_c(float(vo[0]), 0.992, r))
			for i in total:
				var t := float(i - lead) / r
				var x := rng.randf_range(-1.0, 1.0)
				var v := 0.0
				for j in 3:
					var vo: Array = voices[j]
					var pulse := maxf(sin(TAU * float(vo[1]) * t), 0.0)
					pulse *= pulse
					var chorus := 0.5 + 0.5 * sin(TAU * t * float(vo[3]) / 6.0 + float(vo[2]))
					v += _res(st, j * 2, x, cs[j]) * pulse * chorus * chorus
				s[i] = v
		"moped":
			# A small two-stroke passing at about 10 m/s, 15 m away at its closest (half-way): the firing pulses'
			# buzz, its pitch carried up and down by the passing, its brightness by the distance.
			var a_buzz := _a(2200.0, r)
			var nasal := _res_c(1150.0, 0.97, r)
			var phase := 0.0
			var length := float(total) / r
			for i in total:
				var t := float(i) / r
				var x := 10.0 * (t - length * 0.5)
				var radial := -10.0 * x / sqrt(x * x + 225.0)
				var f := (88.0 + 6.0 * sin(TAU * 0.4 * t)) * 343.0 / (343.0 - radial)
				phase = fmod(phase + f / r, 1.0)
				var pulse := 1.0 if phase < 0.18 else -0.22
				var near := 15.0 / sqrt(x * x + 225.0)
				var bright := _lp(st, 0, pulse + rng.randf_range(-0.3, 0.3), a_buzz * (0.3 + 0.7 * near))
				s[i] = (bright + _res(st, 2, pulse, nasal) * 0.6) * (0.25 + 0.75 * near)
		"far_car":
			# A big old car on the highway behind a drive-in (since 2026-11-08), 78 m off at its closest and
			# 25 m/s, crossing over the length: the tyres' roar on concrete (the slabs' joints a soft double knock
			# four times a second), a V8's low, uneven burble at cruise under it. Its pitch rides the passing
			# (Doppler); the air dulls it the farther it is. The level by distance is left to the 3D player (its
			# reach the closest distance), so only the far ends fade here.
			var length := float(total) / r
			var phase := 0.0
			var joint := 0.0
			var since := 10.0
			var a_knock := _a(260.0, r)
			var a_drone := _a(320.0, r)
			for i in total:
				var t := float(i) / r
				var x := 25.0 * (t - length * 0.5)
				var d := sqrt(x * x + 78.0 * 78.0)
				var dop := 343.0 / (343.0 + 25.0 * x / d)
				var near := 78.0 / d
				# The tyres: noise round 500 Hz (a broad resonance) and its low rumble, brighter when near.
				var wn := rng.randf_range(-1.0, 1.0)
				var a_air := _a((550.0 + 2300.0 * near * near) * dop, r)
				var roar := _res_f(st, 0, wn, 480.0 * dop, 0.86, r) * 0.9 + _lp(st, 2, wn, a_air) * 0.6
				roar = _lp(st, 3, roar, a_air)
				# The slab joints: the front then the rear wheels over each, 6 m apart.
				joint += 25.0 / 6.0 / r
				if joint >= 1.0:
					joint -= 1.0
					since = 0.0
				since += 1.0 / r
				var knock := 0.0
				for off: float in [0.0, 0.12]:
					var k := since - off
					if k >= 0.0:
						knock += exp(-k * 38.0) * sin(TAU * 62.0 * dop * k)
				knock += _lp(st, 4, wn, a_knock) * knock * 2.0
				# The V8 at about 2200 rpm: firing at 147 Hz with a lope (cylinders uneven) and its half order.
				phase = fmod(phase + 147.0 * dop / r, 8.0)
				var cyl := int(phase)
				var pulse := (1.0 if fmod(phase, 1.0) < 0.3 else -0.35) * (1.0 + 0.25 * sin(float(cyl) * 2.3))
				var drone := _lp(st, 6, _lp(st, 5, pulse, a_drone), a_drone) * 3.2
				var env := smoothstep(0.0, 8.0, t) * (1.0 - smoothstep(length - 8.0, length, t))
				s[i] = (roar * 1.0 + knock * 0.35 * near + drone * (0.35 + 0.25 * near)) * env
		"train":
			# A freight train far off: a low roll that rises and dies away over the run, the wheels on the rail
			# joints (pairs of knocks), and early on the horn's two notes, dulled by the distance.
			var a_roll := _a(160.0, r)
			var a_far := _a(1100.0, r)
			var a_knock := _a(400.0, r)
			var length := float(total) / r
			var joint := 0.0
			var since := 10.0
			var ph1 := 0.0
			var ph2 := 0.0
			for i in total:
				var t := float(i) / r
				var env := smoothstep(0.0, 12.0, t) * (1.0 - smoothstep(length - 16.0, length, t))
				var roll := _lp(st, 1, _lp(st, 0, rng.randf_range(-1.0, 1.0), a_roll), a_roll) * 7.0
				joint += 1.15 / r
				if joint >= 1.0:
					joint -= 1.0
					since = 0.0
				since += 1.0 / r
				var knock := 0.0
				for off: float in [0.0, 0.13]:
					var d := since - off
					if d >= 0.0:
						knock += exp(-d * 45.0) * (sin(TAU * 68.0 * d) + _lp(st, 2, rng.randf_range(-1.0, 1.0),
								a_knock) * 2.0)
				var horn := 0.0
				var hv := smoothstep(5.0, 5.2, t) * (1.0 - smoothstep(7.4, 7.7, t)) \
						+ smoothstep(8.1, 8.3, t) * (1.0 - smoothstep(9.3, 9.6, t))
				if hv > 0.0:
					ph1 = fmod(ph1 + 233.0 / r, 1.0)
					ph2 = fmod(ph2 + 294.0 / r, 1.0)
					horn = ((ph1 * 2.0 - 1.0) + (ph2 * 2.0 - 1.0)) * hv * 0.5
				var mix := roll * 0.8 + knock * 0.5 + horn * 0.9
				s[i] = _lp(st, 4, _lp(st, 3, mix, a_far), a_far) * env
		"huskies":
			# Huskies far off across the snow: three long howls that overlap, a few yips, an echo off the land.
			var howls := [[0.2, 3.2, 390.0, 610.0, 0.0], [1.6, 2.9, 450.0, 680.0, 1.3], [3.4, 3.0, 360.0, 560.0, 2.2],
					[5.6, 0.16, 720.0, 900.0, 0.0], [5.85, 0.14, 760.0, 940.0, 0.0], [6.2, 0.15, 700.0, 880.0, 0.0]]
			var phases := PackedFloat32Array()
			phases.resize(howls.size())
			var a_far := _a(1500.0, r)
			var delay := int(0.38 * r)
			for i in total:
				var t := float(i) / r
				var v := 0.0
				for j in howls.size():
					var h: Array = howls[j]
					var u := (t - float(h[0])) / float(h[1])
					if u < 0.0 or u > 1.0:
						continue
					var f := lerpf(float(h[2]), float(h[3]), smoothstep(0.0, 0.3, u)) \
							- (float(h[3]) - float(h[2])) * 0.4 * smoothstep(0.8, 1.0, u)
					f += sin(TAU * 5.2 * t + float(h[4])) * 7.0 * smoothstep(0.2, 0.4, u)
					phases[j] = fmod(phases[j] + f / r, 1.0)
					var p := TAU * phases[j]
					var tone := sin(p) + 0.45 * sin(2.0 * p) + 0.22 * sin(3.0 * p) + 0.1 * sin(4.0 * p)
					v += tone * sin(PI * u) * (0.6 if float(h[1]) < 0.5 else 1.0)
				v = _lp(st, 0, v, a_far)
				s[i] = v + (s[i - delay] * 0.3 if i >= delay else 0.0)
		"hull_creak":
			# A steel hull under pressure: stick-slip pulses that speed up and slow down, ringing a low groan and
			# the metal's own bright, unrelated partials; a dull knock at the start.
			var bank := [[150.0, 0.996, 1.0], [235.0, 0.995, 0.7], [610.0, 0.997, 0.35], [1340.0, 0.998, 0.2],
					[2210.0, 0.998, 0.12]]
			var cs: Array = []
			for b: Array in bank:
				cs.append(_res_c(float(b[0]), float(b[1]), r))
			var phase := 0.0
			var length := float(total) / r
			for i in total:
				var t := float(i) / r
				var rate_hz := 11.0 + 34.0 * pow(sin(PI * t / length), 2.0) + 6.0 * sin(TAU * 1.3 * t)
				phase += rate_hz / r
				var ex := 0.0
				if phase >= 1.0:
					phase -= 1.0
					ex = rng.randf_range(0.6, 1.0)
				var v := 0.0
				for j in bank.size():
					v += _res(st, j * 2, ex, cs[j]) * float(bank[j][2])
				v *= pow(sin(PI * t / length), 0.7)
				v += sin(TAU * 42.0 * t) * exp(-t * 6.0) * 0.08
				s[i] = v
		"radiator":
			# A radiator warming up: metal ticks at odd moments (now and then two close together) and the faint
			# trickle of water inside.
			var ticks: Array = []
			var t0 := 0.6
			var length := float(total - lead) / r
			while t0 < length - 0.3:
				ticks.append([t0, rng.randf_range(2600.0, 3600.0), rng.randf_range(0.5, 1.0)])
				if rng.randf() < 0.3:
					ticks.append([t0 + rng.randf_range(0.12, 0.3), rng.randf_range(2400.0, 3400.0),
							rng.randf_range(0.3, 0.7)])
				t0 += rng.randf_range(1.2, 3.6)
			var a_water := _a(900.0, r)
			var bubble := 0.0
			for i in total:
				var t := float(i - lead) / r
				var v := 0.0
				for tk: Array in ticks:
					var d := t - float(tk[0])
					if d >= 0.0 and d < 0.03:
						v += sin(TAU * float(tk[1]) * d) * exp(-d * 260.0) * float(tk[2]) \
								+ sin(TAU * 420.0 * d) * exp(-d * 120.0) * 0.4 * float(tk[2])
				if rng.randf() < 3.0 / r:
					bubble = 1.0
				bubble *= 0.9995
				var water := _lp(st, 0, rng.randf_range(-1.0, 1.0), a_water) - _lp(st, 1, rng.randf_range(-1.0, 1.0),
						_a(300.0, r))
				s[i] = v + water * 0.05 * (0.3 + bubble)
		"rain_glass":
			# Rain on a window pane: many small sharp drops (each rings one of four bright pane modes), now and then
			# a big one lower down, and the soft wash of the rain beyond.
			var modes := [_res_c(2600.0, 0.93, r), _res_c(3700.0, 0.92, r), _res_c(5200.0, 0.9, r),
					_res_c(7000.0, 0.88, r), _res_c(1500.0, 0.97, r)]
			var a_wash := _a(5000.0, r)
			var a_low := _a(900.0, r)
			for i in total:
				var x := rng.randf_range(-1.0, 1.0)
				var v := 0.0
				var drop := rng.randf()
				var hit := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
				if drop < 70.0 / r:
					hit[rng.randi_range(0, 3)] = rng.randf_range(0.2, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)
				elif drop < 74.0 / r:
					hit[4] = rng.randf_range(0.6, 1.0)
				for j in 5:
					v += _res(st, j * 2, hit[j] * 40.0, modes[j])
				var wash := _lp(st, 10, x, a_wash) - _lp(st, 11, x, a_low)
				s[i] = v + wash * 0.25
		"rain_leaves":
			# Rain on leaves: a dense soft patter (many small drops on broad, damped leaf modes), heavier drips
			# from the leaves above, the wash of the rain.
			var modes := [_res_c(900.0, 0.95, r), _res_c(1500.0, 0.94, r), _res_c(2300.0, 0.93, r),
					_res_c(3400.0, 0.92, r), _res_c(700.0, 0.985, r)]
			var a_wash := _a(3500.0, r)
			var a_low := _a(400.0, r)
			for i in total:
				var x := rng.randf_range(-1.0, 1.0)
				var v := 0.0
				var drop := rng.randf()
				var hit := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
				if drop < 320.0 / r:
					hit[rng.randi_range(0, 3)] = rng.randf_range(0.1, 0.6) * (1.0 if rng.randf() < 0.5 else -1.0)
				elif drop < 322.5 / r:
					hit[4] = rng.randf_range(0.5, 1.0)
				for j in 5:
					v += _res(st, j * 2, hit[j] * 18.0, modes[j])
				var wash := _lp(st, 10, x, a_wash) - _lp(st, 11, x, a_low)
				s[i] = v + wash * 0.5
		"gas_hiss":
			# A gas lamp's steady hiss: bright noise with a slight flutter, a soft roar of the flame under it.
			var a_hp := _a(2500.0, r)
			var a_roar := _a(300.0, r)
			var bump := _res_c(6000.0, 0.8, r)
			var flutter_a := _a(4.0, r)
			for i in total:
				var t := float(i - lead) / r
				var x := rng.randf_range(-1.0, 1.0)
				var hp := x - _lp(st, 0, x, a_hp)
				hp = hp - _lp(st, 1, hp, a_hp)
				var flutter := 1.0 + 0.06 * sin(TAU * 3.0 * t) + _lp(st, 2, rng.randf_range(-1.0, 1.0), flutter_a) * 3.0
				s[i] = (hp + _res(st, 4, x, bump) * 0.6) * flutter + _lp(st, 3, x, a_roar) * 0.4
		"bird":
			# A small songbird's call (life.gd's birds): three falling whistles, then a quick trill. Each note
			# glides from f0 to f1 under a smooth swell, with a little of its octave.
			var notes: Array = []
			var at := 0.03
			for k in 3:
				var f0 := rng.randf_range(3600.0, 4400.0) - k * 150.0
				var d := rng.randf_range(0.07, 0.11)
				notes.append([at, d, f0, f0 - rng.randf_range(900.0, 1400.0), 1.0 - k * 0.1])
				at += d + rng.randf_range(0.05, 0.08)
			at += 0.06
			var trill := rng.randf_range(4600.0, 5200.0)
			for k in 7:
				notes.append([at, 0.026, trill + 300.0, trill - 300.0, 0.55])
				at += 0.04
			var phase := PackedFloat32Array()
			phase.resize(notes.size())
			for i in total:
				var t := float(i - lead) / r
				var v := 0.0
				for j in notes.size():
					var nt: Array = notes[j]
					var u := (t - float(nt[0])) / float(nt[1])
					if u < 0.0 or u >= 1.0:
						continue
					var f := lerpf(float(nt[2]), float(nt[3]), u * u * (3.0 - 2.0 * u))
					phase[j] += f / r
					var env := pow(sin(PI * u), 2.0)
					v += (sin(TAU * phase[j]) + 0.15 * sin(TAU * 2.0 * phase[j])) * env * float(nt[4])
				s[i] = v
		"purr":
			# A cat's purr (life.gd's cat): a pulse about 25 times a second, through a low throat and chest,
			# louder on the breath out than on the breath in, two breaths.
			var throat := _res_c(140.0, 0.97, r)
			var chest := _res_c(65.0, 0.985, r)
			var a_lp := _a(500.0, r)
			var breaths := [[0.05, 1.15, 26.0, 1.0], [1.3, 0.75, 23.0, 0.55], [2.15, 1.1, 26.5, 0.95],
					[3.35, 0.6, 23.5, 0.5]]
			var pulse_phase := 0.0
			for i in total:
				var t := float(i - lead) / r
				var amp := 0.0
				var rate_hz := 25.0
				for b: Array in breaths:
					var u := (t - float(b[0])) / float(b[1])
					if u >= 0.0 and u < 1.0:
						amp = pow(sin(PI * u), 0.6) * float(b[3])
						rate_hz = float(b[2])
				pulse_phase = fmod(pulse_phase + rate_hz / r, 1.0)
				var x := rng.randf_range(-1.0, 1.0)
				var burst := x * exp(-pulse_phase * 9.0) * amp
				var v := _lp(st, 0, burst, a_lp)
				v = v * 0.6 + _res(st, 1, v, throat) * 6.0 + _res(st, 3, v, chest) * 8.0
				s[i] = v
		"crickets":
			# Field crickets on a summer night: four, each at its own pitch and steady rate, each chirp three or four
			# short syllables of a pure tone; the near one louder. Every rate divides the loop: no seam.
			var crickets := [[4600.0, 0.5, 0.0, 3, 1.0], [4250.0, 0.375, 0.11, 4, 0.6], [5000.0, 0.6, 0.27, 3, 0.45],
					[4450.0, 0.4, 0.05, 3, 0.3]]
			var syl := 0.016
			var step := 0.026
			var ph := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
			for i in total:
				var t := float(i - lead) / r
				var v := 0.0
				for j in 4:
					var c: Array = crickets[j]
					var tc := fposmod(t - float(c[2]), float(c[1]))
					var k := int(tc / step)
					var u := (tc - k * step) / syl
					if k >= int(c[3]) or u >= 1.0:
						continue
					ph[j] = fmod(ph[j] + float(c[0]) * (1.0 - 0.02 * u) / r, 1.0)
					var swell := 0.8 + 0.2 * sin(TAU * t * float(j + 1) / 6.0 + j)
					v += sin(TAU * ph[j]) * pow(sin(PI * u), 2.0) * float(c[4]) * swell
				s[i] = v
		"fire":
			# A wood or coal fire in the grate: the flames' soft roar (low noise that flickers), a little hiss, and the
			# crackles: many small sharp ones and now and then a pop, each ringing one of a few modes.
			var a_roar := _a(260.0, r)
			var a_flick := _a(3.0, r)
			var a_hiss := _a(2500.0, r)
			var modes := [_res_c(1900.0, 0.9, r), _res_c(3300.0, 0.88, r), _res_c(5200.0, 0.85, r),
					_res_c(850.0, 0.95, r)]
			var env := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
			var decay := PackedFloat32Array([exp(-900.0 / r), exp(-1100.0 / r), exp(-1300.0 / r), exp(-350.0 / r)])
			for i in total:
				var x := rng.randf_range(-1.0, 1.0)
				var e := rng.randf()
				if e < 14.0 / r:
					var k := rng.randi_range(0, 2)
					env[k] = maxf(env[k], rng.randf_range(0.2, 1.0))
				elif e < 14.8 / r:
					env[3] = maxf(env[3], rng.randf_range(0.6, 1.0))
				var v := 0.0
				for j in 4:
					v += _res(st, j * 2, x * env[j], modes[j]) * (6.0 if j < 3 else 4.0)
					env[j] *= decay[j]
				var flicker := clampf(0.75 + _lp(st, 8, rng.randf_range(-1.0, 1.0), a_flick) * 6.0, 0.3, 1.3)
				var roar := _lp(st, 10, _lp(st, 9, x, a_roar), a_roar) * 3.0 * flicker
				var hiss := (x - _lp(st, 11, x, a_hiss)) * 0.03 * flicker
				s[i] = v + roar + hiss
		"drips":
			# Drips after the rain: drops from leaves and a roof's edge into puddles, each a small plink, at odd
			# moments; two steady leaks among them, whose periods divide the loop.
			var t_end := float(total - lead) / r
			var tt := -float(lead) / r
			while tt < t_end:
				_plink(s, r, lead, tt, rng.randf_range(700.0, 2400.0), rng.randf_range(0.25, 1.0), 16.0, 45.0, rng)
				tt += rng.randf_range(0.08, 0.7)
			for leak: Array in [[1.6, 0.3, 1250.0, 0.7], [2.0, 1.1, 1700.0, 0.5]]:
				var k := -1
				while true:
					var at := float(leak[1]) + k * float(leak[0])
					if at > t_end:
						break
					_plink(s, r, lead, at, float(leak[2]), float(leak[3]), 14.0, 40.0, rng)
					k += 1
		"wind":
			# A soft wind past an opening: noise through a broad band that drifts with the gusts, a faint low roar, and
			# a thin whistle that comes in the strongest gusts. Every swell divides the loop.
			var a_low := _a(180.0, r)
			for i in total:
				var t := float(i - lead) / r
				var gust := 0.55 + 0.22 * sin(TAU * t / 12.0) + 0.15 * sin(TAU * t / 4.0 + 1.3) \
						+ 0.08 * sin(TAU * t / 3.0 + 0.4)
				var x := rng.randf_range(-1.0, 1.0)
				var band := _res_f(st, 0, x, 320.0 + 380.0 * gust, 0.985, r)
				var whistle := _res_f(st, 2, x, 780.0 + 90.0 * sin(TAU * t / 6.0), 0.9985, r)
				var low := _lp(st, 5, _lp(st, 4, x, a_low), a_low)
				s[i] = band * gust * gust * 2.0 + whistle * maxf(gust - 0.6, 0.0) * 6.0 + low * 2.0 * gust
		"hum":
			# A motor's hum through glass (a pool's filter pump, a fridge): the mains' hum and its harmonics, beating
			# with the motor's turning, a little water in the pipe, dulled by the pane. Whole cycles in the loop.
			var a_glass := _a(450.0, r)
			var a_water := _a(700.0, r)
			var a_water_low := _a(150.0, r)
			for i in total:
				var t := float(i - lead) / r
				var turn := 1.0 + 0.25 * sin(TAU * 24.0 * t)
				var v := (sin(TAU * 100.0 * t) + 0.5 * sin(TAU * 200.0 * t + 0.6) + 0.3 * sin(TAU * 300.0 * t + 1.1)
						+ 0.12 * sin(TAU * 400.0 * t)) * turn
				var x := rng.randf_range(-1.0, 1.0)
				var water := _lp(st, 0, x, a_water) - _lp(st, 1, x, a_water_low)
				s[i] = _lp(st, 2, v * 0.6 + water * 0.8, a_glass)
		"deep_hum":
			# The hum of the deep on a hull: low tones beating slowly against each other, with enough of their
			# harmonics to be heard on small speakers, a band of low noise (the water moving), a slow swell. Whole
			# cycles in the loop.
			var a_low := _a(140.0, r)
			for i in total:
				var t := float(i - lead) / r
				var swell := 0.75 + 0.25 * sin(TAU * t / 8.0)
				var v := sin(TAU * 55.0 * t) + sin(TAU * 55.25 * t + 0.4) * 0.8 + sin(TAU * 82.5 * t + 1.0) * 0.35 \
						+ sin(TAU * 110.0 * t + 0.2) * 0.3 + sin(TAU * 165.0 * t + 2.0) * 0.12
				var sea := _lp(st, 1, _lp(st, 0, rng.randf_range(-1.0, 1.0), a_low), a_low) * 8.0
				s[i] = (v * 0.5 + sea) * swell
		"fountain":
			# A small fountain's trickle: water falling into a basin, many small bubbles (short tones whose pitch rises
			# as they ring) over the soft splash of the fall.
			var t_end := float(total - lead) / r
			var tt := -float(lead) / r
			while tt < t_end:
				var f0 := lerpf(500.0, 1900.0, pow(rng.randf(), 1.6))
				_plink(s, r, lead, tt, f0, rng.randf_range(0.1, 0.6), 10.0, rng.randf_range(60.0, 110.0), rng)
				tt += rng.randf_range(0.002, 0.022)
			var a_hi := _a(3000.0, r)
			var a_lo := _a(600.0, r)
			var a_flick := _a(30.0, r)
			for i in total:
				var x := rng.randf_range(-1.0, 1.0)
				var splash := _lp(st, 0, x, a_hi) - _lp(st, 1, x, a_lo)
				s[i] += splash * (0.5 + _lp(st, 2, rng.randf_range(-1.0, 1.0), a_flick) * 4.0) * 0.6
		"clock":
			# A clock on a shelf: the escapement's two beats each second, a tick and a slightly duller, slightly early
			# tock, ringing the wooden case.
			var modes := [_res_c(3100.0, 0.95, r), _res_c(1650.0, 0.96, r), _res_c(430.0, 0.985, r)]
			var a_dull := _a(2000.0, r)
			for i in total:
				var t := float(i - lead) / r
				var two := fposmod(t, 2.0)
				var tock := two >= 0.97
				var dt := two - (0.97 if tock else 0.0)
				var ex := rng.randf_range(-1.0, 1.0) * exp(-dt * 3000.0) if dt < 0.006 else 0.0
				if tock:
					ex = _lp(st, 6, ex, a_dull) * 1.4
				var v := _res(st, 0, ex, modes[0]) * (1.0 if not tock else 0.5) + _res(st, 2, ex, modes[1]) * 1.2 \
						+ _res(st, 4, ex, modes[2]) * 1.5
				s[i] = v
		"tube_whine":
			# A picture tube's line whine (the line scan at 15 625 Hz; at pitch 0.648 a 405-line set's 10 125 Hz) and a
			# faint hum of its valves. Whole cycles in the loop.
			for i in total:
				var t := float(i - lead) / r
				s[i] = sin(TAU * 15625.0 * t) * (1.0 + 0.05 * sin(TAU * 0.5 * t)) + sin(TAU * 100.0 * t) * 0.12 \
						+ sin(TAU * 50.0 * t + 0.3) * 0.06
		"three_bells":
			# A soft house bell of three tones before the show, as struck bars ring (the tone, its fourth and tenth
			# partials, which fade first): up a fifth, then down a minor third. Our own call.
			var notes := [[0.02, 587.33], [0.47, 880.0], [0.92, 739.99]]
			for i in total:
				var t := float(i) / r
				var v := 0.0
				for nt: Array in notes:
					var d := t - float(nt[0])
					if d < 0.0:
						continue
					var f := float(nt[1])
					v += (sin(TAU * f * d) + 0.25 * sin(TAU * f * 4.0 * d) * exp(-d * 6.0)
							+ 0.06 * sin(TAU * f * 10.0 * d) * exp(-d * 14.0)) * exp(-d * 1.6) * minf(d / 0.004, 1.0)
				s[i] = v
		"candle":
			# A candle gutters: a puff of the flame (low noise that wavers about nine times a second) and three or
			# four tiny sputters of wax.
			var a_puff := _a(500.0, r)
			var a_puff_low := _a(120.0, r)
			var spit := _res_c(3400.0, 0.9, r)
			var spits: Array = []
			var at := rng.randf_range(0.12, 0.2)
			while at < 0.75:
				spits.append([at, rng.randf_range(0.4, 1.0)])
				at += rng.randf_range(0.1, 0.22)
			var length := float(total) / r
			for i in total:
				var t := float(i) / r
				var x := rng.randf_range(-1.0, 1.0)
				var puff := (_lp(st, 0, x, a_puff) - _lp(st, 1, x, a_puff_low)) * 3.0
				puff *= pow(sin(PI * t / length), 1.5) * (0.7 + 0.3 * sin(TAU * 9.0 * t))
				var ex := 0.0
				for sp: Array in spits:
					var d := t - float(sp[0])
					if d >= 0.0 and d < 0.004:
						ex += x * exp(-d * 1500.0) * float(sp[1])
				s[i] = puff + _res(st, 2, ex, spit) * 8.0
		"sonar":
			# A sonar's ping (the Bathysphere's pre-show, since 2026-11-08): a soft, round tone at 1.18 kHz that swells
			# in over 15 ms and rings down slowly with a faint beat (two close partials), a lower octave under it, and
			# 1.25 s later its echo off the sea floor: duller (low-passed), a third as loud, smeared. Our own.
			var a_echo := _a(900.0, r)
			for i in total:
				var t := float(i) / r
				var v := 0.0
				for k: Array in [[0.0, 1.0, 1.0], [1.25, 0.33, 2.2]]:
					var d := t - float(k[0])
					if d < 0.0:
						continue
					var env := minf(d / 0.015, 1.0) * exp(-d * 3.2 / float(k[2]) * 1.6)
					var tone := sin(TAU * 1180.0 * d) + 0.6 * sin(TAU * 1183.0 * d + 0.5) + 0.25 * sin(TAU * 590.0 * d)
					var e := tone * env * float(k[1])
					v += _lp(st, 0, e, a_echo) * 1.8 if k[0] > 0.0 else e
				s[i] = v
		"scops_owl":
			# A scops owl somewhere over the roofs (the Atmospheric 1928's pre-show, since 2026-11-08): its call, a soft
			# whistled "tew" about every two and a half seconds, four times. Each a near-pure tone gliding down from
			# 1.25 kHz to 1.17, swelling in over 30 ms and falling away, a breath of air in it, a little of its octave;
			# softened by the distance (low-passed). Our own; no recording.
			var a_air := _a(2200.0, r)
			var a_far := _a(3000.0, r)
			var hoots := [[0.35, 1.0], [2.85, 0.92], [5.4, 1.0], [7.92, 0.85]]
			var ph := 0.0
			for i in total:
				var t := float(i) / r
				var v := 0.0
				for h: Array in hoots:
					var d := t - float(h[0])
					if d < 0.0 or d > 0.24:
						continue
					var u := d / 0.24
					var f := lerpf(1250.0, 1170.0, u)
					ph = fmod(ph + f / r, 1.0)
					var env := minf(d / 0.03, 1.0) * pow(1.0 - u, 1.6) * float(h[1])
					var air := _lp(st, 0, rng.randf_range(-1.0, 1.0), a_air) * 0.35
					v += (sin(TAU * ph) + 0.08 * sin(TAU * 2.0 * ph) + air) * env
				s[i] = _lp(st, 1, v, a_far)
		"bubbles":
			# A vent's bubbles streaming up through deep water: bursts of small bubbles (short tones that rise as they
			# ring, low because they are large and far) between quiet spells, and the water's soft hiss round them.
			var t_end := float(total - lead) / r
			var tt := -float(lead) / r
			while tt < t_end:
				var burst := rng.randf_range(0.25, 0.9)
				var t1 := tt + burst
				while tt < t1:
					var f0 := lerpf(180.0, 720.0, pow(rng.randf(), 1.4))
					_plink(s, r, lead, tt, f0, rng.randf_range(0.15, 0.6), 6.0, rng.randf_range(35.0, 70.0), rng)
					tt += rng.randf_range(0.01, 0.06)
				tt += rng.randf_range(0.1, 0.7)
			var a_hiss := _a(1200.0, r)
			var a_low := _a(250.0, r)
			for i in total:
				var x := rng.randf_range(-1.0, 1.0)
				s[i] += (_lp(st, 0, x, a_hiss) - _lp(st, 1, x, a_low)) * 0.25
		"ice_creak":
			# Ice settling: a crack that sings down (a high ping falling fast, as ice does), then a low groan of
			# stick-slip pulses through the block's dull modes.
			var bank := [[110.0, 0.994, 1.0], [175.0, 0.993, 0.7], [420.0, 0.995, 0.3], [960.0, 0.996, 0.15]]
			var cs: Array = []
			for b: Array in bank:
				cs.append(_res_c(float(b[0]), float(b[1]), r))
			var ph := 0.0
			var slip := 0.0
			for i in total:
				var t := float(i) / r
				var v := 0.0
				var d := t - 0.05
				if d >= 0.0 and d < 0.4:
					ph += (350.0 + 2450.0 * exp(-d * 18.0)) / r
					v += sin(TAU * ph) * exp(-d * 10.0) * 0.6 + rng.randf_range(-1.0, 1.0) * exp(-d * 400.0)
				var u := (t - 0.4) / 2.1
				if u >= 0.0 and u < 1.0:
					slip += (18.0 + 22.0 * sin(PI * u) + 5.0 * sin(TAU * 1.7 * t)) / r
					var ex := 0.0
					if slip >= 1.0:
						slip -= 1.0
						ex = rng.randf_range(0.6, 1.0) * pow(sin(PI * u), 0.8)
					for j in bank.size():
						v += _res(st, j * 2, ex, cs[j]) * float(bank[j][2]) * 0.8
				s[i] = v
		"vcr":
			# A video recorder takes a tape: the tray's clunk, the motor's whirr rising as it threads the tape (the
			# guides' clicks), the heads engaging (a softer clunk), then the drum's steady whirr, fading out.
			var a_thud := _a(800.0, r)
			var a_motor := _a(900.0, r)
			var whirr := _res_c(1400.0, 0.97, r)
			var drum := _res_c(750.0, 0.99, r)
			var clunks := [[0.05, 1.0], [1.75, 0.6]]
			var clicks := [[0.55, 0.4], [0.95, 0.35], [1.35, 0.45], [2.1, 0.25]]
			var click := _res_c(2600.0, 0.93, r)
			var saw := 0.0
			for i in total:
				var t := float(i) / r
				var x := rng.randf_range(-1.0, 1.0)
				var v := 0.0
				for c: Array in clunks:
					var d := t - float(c[0])
					if d >= 0.0 and d < 0.3:
						v += (sin(TAU * 85.0 * d) * exp(-d * 30.0) + _lp(st, 0, x, a_thud) * 3.0 * exp(-d * 120.0)) \
								* float(c[1])
				var ex := 0.0
				for c: Array in clicks:
					var d := t - float(c[0])
					if d >= 0.0 and d < 0.003:
						ex += x * float(c[1])
				v += _res(st, 1, ex, click) * 6.0
				var speed := smoothstep(0.3, 1.0, t) * (1.0 - smoothstep(3.6, 4.5, t))
				saw = fmod(saw + (45.0 + 75.0 * smoothstep(0.3, 1.2, t)) / r, 1.0)
				v += _lp(st, 3, saw * 2.0 - 1.0, a_motor) * 0.3 * speed
				v += _res(st, 4, x, whirr) * 1.5 * speed
				var spin := smoothstep(1.8, 2.4, t) * (1.0 - smoothstep(3.6, 4.5, t))
				v += _res(st, 6, x, drum) * 3.0 * spin * (0.8 + 0.2 * sin(TAU * 25.0 * t))
				s[i] = v
		"tape_load":
			# A home computer loads a program from a cassette: a steady pilot tone, a short gap, then the data's harsh
			# warble (two tones, one for each bit, switching a thousand times a second); the tape's hiss under it.
			var a_tape := _a(3200.0, r)
			var a_hiss := _a(4000.0, r)
			var ph := 0.0
			var bit := 0
			var bit_at := -1
			for i in total:
				var t := float(i) / r
				var wow := 1.0 + 0.004 * sin(TAU * 0.6 * t)
				var on := 0.0
				var f := 800.0
				if t >= 0.1 and t < 2.6:
					on = 1.0
				elif t >= 2.75 and t < 7.7:
					on = 0.9
					var b := int((t - 2.75) * 1000.0)
					if b != bit_at:
						bit_at = b
						bit = rng.randi_range(0, 1)
					f = 2000.0 if bit == 1 else 1000.0
				ph = fmod(ph + f * wow / r, 1.0)
				var sq := (1.0 if ph < 0.5 else -1.0) * on
				var x := rng.randf_range(-1.0, 1.0)
				var hiss := (x - _lp(st, 1, x, a_hiss)) * 0.06 * smoothstep(0.0, 0.05, t) \
						* (1.0 - smoothstep(7.85, 8.0, t))
				s[i] = _lp(st, 2, _lp(st, 0, sq, a_tape), a_tape) + hiss
		"switch_clunk":
			# A telly's mechanical power switch: the toggle's snap (a sharp click through two small resonances), the
			# contacts' bounce a few milliseconds after, the cabinet's wooden knock, and the speaker's soft thump as the
			# amplifier wakes.
			var snap := _res_c(2800.0, 0.95, r)
			var body := _res_c(1150.0, 0.93, r)
			var wood := _res_c(220.0, 0.985, r)
			var a_knock := _a(600.0, r)
			var hits := [[0.02, 1.0], [0.026, 0.45], [0.034, 0.25]]
			for i in total:
				var t := float(i) / r
				var x := rng.randf_range(-1.0, 1.0)
				var ex := 0.0
				for h: Array in hits:
					var d := t - float(h[0])
					if d >= 0.0 and d < 0.002:
						ex += x * float(h[1])
				var v := _res(st, 0, ex, snap) * 5.0 + _res(st, 2, ex, body) * 3.0 + _res(st, 4, ex, wood) * 6.0
				var d0 := t - 0.02
				if d0 >= 0.0:
					v += _lp(st, 6, x, a_knock) * 2.0 * exp(-d0 * 90.0)
				var dp := t - 0.11
				if dp >= 0.0:
					v += sin(TAU * 55.0 * dp) * exp(-dp * 22.0) * 0.35 * minf(dp / 0.01, 1.0)
				s[i] = v
		"valve_hum":
			# A valve set warming up: the mains transformer's hum (100 Hz and its harmonics, a faint 50 Hz) and a little
			# buzz, the speaker's soft rush coming up as the valves warm over five seconds, then settling to a murmur and
			# fading (a tube_whine bed can take over).
			var a_rush := _a(2500.0, r)
			var a_rush_lo := _a(300.0, r)
			for i in total:
				var t := float(i) / r
				var rise := smoothstep(0.3, 5.5, t)
				var settle := (1.0 - 0.6 * smoothstep(5.5, 7.0, t)) * (1.0 - smoothstep(7.2, 8.0, t)) \
						* smoothstep(0.0, 0.3, t)
				var hum := sin(TAU * 50.0 * t) * 0.25 + sin(TAU * 100.0 * t) + sin(TAU * 150.0 * t) * 0.35 \
						+ sin(TAU * 200.0 * t) * 0.3 + sin(TAU * 300.0 * t) * 0.12
				var buzz := (sin(TAU * 400.0 * t) * 0.5 + sin(TAU * 500.0 * t) * 0.35 + sin(TAU * 700.0 * t) * 0.2) * 0.1
				var x := rng.randf_range(-1.0, 1.0)
				var rush := (_lp(st, 0, x, a_rush) - _lp(st, 1, x, a_rush_lo)) * 0.8 * smoothstep(1.5, 6.0, t)
				s[i] = (hum * (0.15 + 0.85 * rise) + buzz * rise + rush) * settle
		"crt_off":
			# A picture tube switched off: a soft thunk as the high voltage lets go, a tiny tick, then the glass's static
			# crackling faintly now and then as it discharges.
			var a_thunk := _a(400.0, r)
			var tick := _res_c(4200.0, 0.9, r)
			var cracks: Array = []
			var at := 0.25
			while at < 1.2:
				cracks.append([at, rng.randf_range(0.2, 0.7)])
				at += rng.randf_range(0.06, 0.25)
			for i in total:
				var t := float(i) / r
				var x := rng.randf_range(-1.0, 1.0)
				var v := 0.0
				var d := t - 0.03
				if d >= 0.0:
					v += sin(TAU * 70.0 * d) * exp(-d * 28.0) * 0.6 + _lp(st, 0, x, a_thunk) * 1.5 * exp(-d * 60.0)
				var ex := 0.0
				if t >= 0.05 and t < 0.052:
					ex += x
				for c: Array in cracks:
					var dc := t - float(c[0])
					if dc >= 0.0 and dc < 0.0015:
						ex += x * float(c[1]) * 0.5
				s[i] = v + _res(st, 1, ex, tick) * 4.0
		"channel_clunk":
			# A rotary channel knob turned one step: the detent's ratchet as it climbs, the spring's snap into the next
			# notch and a softer second snap, the knock through the wooden cabinet.
			var snap := _res_c(2300.0, 0.95, r)
			var tick := _res_c(3800.0, 0.9, r)
			var wood := _res_c(180.0, 0.985, r)
			var a_knock := _a(700.0, r)
			var hits := [[0.012, 0.25, 0], [0.028, 0.3, 0], [0.044, 0.35, 0], [0.09, 1.0, 1], [0.118, 0.5, 1]]
			for i in total:
				var t := float(i) / r
				var x := rng.randf_range(-1.0, 1.0)
				var ex_tick := 0.0
				var ex_snap := 0.0
				for h: Array in hits:
					var dh := t - float(h[0])
					if dh >= 0.0 and dh < 0.0015:
						if int(h[2]) == 0:
							ex_tick += x * float(h[1])
						else:
							ex_snap += x * float(h[1])
				var v := _res(st, 0, ex_snap, snap) * 5.0 + _res(st, 2, ex_tick, tick) * 3.0 \
						+ _res(st, 4, ex_snap, wood) * 7.0
				var d := t - 0.09
				if d >= 0.0:
					v += _lp(st, 6, x, a_knock) * 1.5 * exp(-d * 100.0)
				s[i] = v
		"church_bell":
			# A church's bell across the roofs (the Athens rooftop's pre-show, since 2026-11-08): three strokes four
			# seconds apart, each a cast bell's partials (the hum an octave under, the prime, a minor third's tierce,
			# the quint, the nominal an octave over, two higher), the higher dying first, each partial a hair out of
			# tune with itself so it beats slowly; the clapper's knock; the far roofs' echo; softened by the distance.
			# Our own; no recording.
			var f0 := 233.0
			# [ratio, amplitude, decay per second]; the nominal and the prime each with a twin 0.7 Hz off (the beat).
			var partials := [[0.5, 0.55, 0.28], [1.0, 0.8, 0.45], [1.003, 0.3, 0.45], [1.19, 0.6, 0.6], [1.5, 0.3, 0.8],
					[2.0, 0.9, 0.9], [2.0015, 0.32, 0.9], [2.52, 0.35, 1.4], [3.01, 0.22, 1.9]]
			var strokes := [0.15, 4.35, 8.55]
			var a_far := _a(2600.0, r)
			var a_knock := _a(1800.0, r)
			# One stroke, rung by damped oscillators (each partial a two-pole filter's ring: cheap), then laid down
			# three times.
			var ring := PackedFloat32Array()
			ring.resize(int(r * 9.0))
			for p: Array in partials:
				var w := TAU * f0 * float(p[0]) / r
				var rr := exp(-float(p[2]) / r)
				var c1 := 2.0 * rr * cos(w)
				var c2 := rr * rr
				var amp := float(p[1])
				var y1 := sin(w) * amp
				var y2 := 0.0
				for i in range(1, ring.size()):
					ring[i] += y1
					var y := c1 * y1 - c2 * y2
					y2 = y1
					y1 = y
			for i in mini(int(r * 0.12), ring.size()):
				ring[i] += _lp(st, 0, rng.randf_range(-1.0, 1.0), a_knock) * exp(-float(i) / r * 60.0) * 1.6
			var dry := PackedFloat32Array()
			dry.resize(total)
			for k in strokes.size():
				var start := int(float(strokes[k]) * r)
				var strike := 1.0 - 0.06 * k
				for j in ring.size():
					if start + j >= total:
						break
					dry[start + j] += ring[j] * strike
			for i in total:
				dry[i] = _lp(st, 1, dry[i], a_far)
			# The echo off the roofs a quarter second on, softer and duller.
			var lag := int(0.27 * r)
			for i in total:
				var e := dry[i - lag] * 0.32 if i >= lag else 0.0
				s[i] = dry[i] + _lp(st, 2, e, a_far * 0.6)
		"city":
			# A city at night heard from a roof (the Athens rooftop, since 2026-11-08): the low murmur of traffic in
			# the streets round about, swelling and easing (every swell divides the loop), the hiss of far tyres over
			# it, and now and then a distant engine rising and falling away. Pink-ish noise through soft filters;
			# nothing in the speech band stands out.
			var a_low := _a(320.0, r)
			var a_low2 := _a(140.0, r)
			var a_hiss_hi := _a(2200.0, r)
			var a_hiss_lo := _a(700.0, r)
			var span := float(total - lead) / r
			var passes := [[1.5, 3.2, 92.0], [6.8, 3.8, 74.0], [10.2, 2.6, 110.0]]
			var ph := 0.0
			for i in total:
				var t := float(i - lead) / r
				var x := rng.randf_range(-1.0, 1.0)
				var swell := 0.8 + 0.12 * sin(TAU * t / span) + 0.08 * sin(TAU * 3.0 * t / span + 1.1)
				var low := _lp(st, 1, _lp(st, 0, x, a_low), a_low2) * 6.0
				var hiss := (_lp(st, 2, x, a_hiss_hi) - _lp(st, 3, x, a_hiss_lo)) * 0.3
				var v := (low + hiss) * swell
				for p: Array in passes:
					var d := t - float(p[0])
					if d > 0.0 and d < float(p[1]):
						var u := d / float(p[1])
						var env := sin(PI * u) * sin(PI * u)
						ph = fmod(ph + float(p[2]) * (0.9 + 0.2 * u) / r, 1.0)
						v += (sin(TAU * ph) * 0.5 + _lp(st, 4, x, a_low)) * env * 0.35
				s[i] = v
		"tawny_owl":
			# A tawny owl in the churchyard's trees (the Nave's pre-show, since 2026-11-08): the long call of the
			# woods at night, a hollow "hooo" sliding a little down from about 420 Hz, a pause, a short "hu", then a
			# long wavering "hoo-oo-oo-oo" (the voice trembling about eight times a second). Near-pure tones with a
			# little of their octave and a breath of air, swelling in and falling away, softened by the distance and
			# the walls (low-passed). Our own; no recording.
			var a_air := _a(1500.0, r)
			var a_far := _a(1600.0, r)
			# [start, length, from Hz, to Hz, level, tremble]
			var calls := [[0.3, 0.75, 425.0, 395.0, 1.0, 0.0], [3.6, 0.14, 380.0, 400.0, 0.55, 0.0],
					[4.05, 1.75, 410.0, 380.0, 0.9, 1.0]]
			var ph := 0.0
			for i in total:
				var t := float(i) / r
				var v := 0.0
				for h: Array in calls:
					var d := t - float(h[0])
					if d < 0.0 or d > float(h[1]):
						continue
					var u := d / float(h[1])
					var shake := float(h[5]) * sin(TAU * 7.6 * d) * smoothstep(0.08, 0.3, u)
					var f := lerpf(float(h[2]), float(h[3]), u) * (1.0 + 0.012 * shake)
					ph = fmod(ph + f / r, 1.0)
					var env := minf(d / 0.06, 1.0) * pow(1.0 - u, 0.9) * float(h[4]) * (1.0 + 0.3 * shake)
					var air := _lp(st, 0, rng.randf_range(-1.0, 1.0), a_air) * 0.25
					v += (sin(TAU * ph) + 0.12 * sin(TAU * 2.0 * ph) + air) * env
				s[i] = _lp(st, 1, v, a_far)
		"hooves":
			# A horse and cart passing in the street outside (Shopfront 1906's pre-show, since 2026-11-08): a horse
			# at a walk on granite setts, four beats a stride (about 1.7 strides a second), each hoof's strike a
			# hard knock with the stone's ring and the shoe's clink, the near feet louder; the cart's iron tyres
			# rumbling over the setts' joints, a harness jingle now and then. It comes from far off, passes and goes;
			# the 3D player carries it across (the sound_bed's `to`), so only its far ends fade here. Our own; no
			# recording.
			var length := float(total) / r
			var knock := _res_c(1850.0, 0.955, r)
			var ring := _res_c(3300.0, 0.975, r)
			var thud := _res_c(420.0, 0.93, r)
			var a_rumble := _a(240.0, r)
			var a_tyre := _a(900.0, r)
			var stride := 1.0 / 1.7
			# The walk's footfalls in a stride: left hind, left fore, right hind, right fore.
			var beats := [0.0, 0.26, 0.5, 0.76]
			var level := [0.85, 1.0, 0.7, 0.9]
			var jitter := PackedFloat32Array()
			for k in 256:
				jitter.append(rng.randf_range(-0.018, 0.018))
			var joint := 0.0
			for i in total:
				var t := float(i) / r
				var fade := smoothstep(0.0, 3.5, t) * smoothstep(length, length - 3.5, t)
				var hit := 0.0
				var n_stride := int(floor(t / stride))
				for b in 4:
					var at := (n_stride + float(beats[b])) * stride + jitter[(n_stride * 4 + b) % 256]
					var d := t - at
					if d >= 0.0 and d < 0.06:
						hit += exp(-d * 260.0) * float(level[b]) * (0.85 + 0.3 * jitter[(n_stride * 4 + b + 7) % 256]
								/ 0.018 * 0.5)
				var ex := rng.randf_range(-1.0, 1.0)
				var v := _res(st, 0, ex * hit, knock) * 2.2 + _res(st, 2, ex * hit, ring) * 0.9
				v += _res(st, 4, hit * 0.8, thud) * 1.6
				# The tyres on the setts: a low rumble, a knock at each joint (the setts about 13 cm, the cart at
				# 1.7 m/s: thirteen a second), a little grit.
				joint += 1.7 / 0.13 / r
				if joint >= 1.0:
					joint -= 1.0
				var bump := exp(-joint * 6.0)
				var rumble := _lp(st, 6, ex, a_rumble) * (0.6 + 0.6 * bump)
				var grit := _lp(st, 7, ex, a_tyre) * 0.12
				v += rumble * 2.2 + grit
				# The harness: a small tink now and then.
				var jt := fmod(t * 0.83 + 0.37, 1.0)
				if jt < 0.03:
					v += sin(TAU * 4100.0 * t) * exp(-jt * 120.0) * 0.12
				s[i] = v * fade
		"boat_engine":
			# A narrowboat's slow single-cylinder diesel under the stern deck, heard through a bulkhead (the
			# Narrowboat, since 2026-11-09): it fires four times a second, each beat a low thump with its octave and
			# a short knock of the block, each a little stronger or weaker than the last; a low drone and a rumble
			# under it; all of it dulled by the bulkhead. 32 beats and the drone's cycles divide the loop.
			var strengths := PackedFloat32Array()
			for k in 32:
				strengths.append(rng.randf_range(0.85, 1.0))
			var knock := _res_c(420.0, 0.97, r)
			var a_rumble := _a(90.0, r)
			var a_wall := _a(600.0, r)
			for i in total:
				var t := float(i - lead) / r
				var beat := floorf(t * 4.0)
				var dt := t - beat / 4.0
				var strength: float = strengths[posmod(int(beat), 32)]
				var thump := (sin(TAU * 58.0 * dt) * exp(-dt * 22.0) + 0.45 * sin(TAU * 116.0 * dt) * exp(-dt * 30.0)) \
						* strength
				var noise := rng.randf_range(-1.0, 1.0)
				var block := _res(st, 0, noise * exp(-dt * 60.0), knock) * 0.25 * strength
				var drone := sin(TAU * 29.0 * t) * 0.12
				var rumble := _lp(st, 3, _lp(st, 2, noise, a_rumble), a_rumble) * 4.0 * 0.12
				s[i] = _lp(st, 4, thump + block + drone + rumble, a_wall)
		"water_lap":
			# Water against a steel hull, slow and uneven (the Narrowboat, since 2026-11-09): laps now and then, each
			# a band of noise that swells in and dies away as its pitch falls; a drop after every second lap; a soft
			# wash of the water under it all the time.
			var at := 0.4
			var lap := 0
			while at < 10.6:
				var amp := rng.randf_range(0.3, 1.0)
				# Each lap its own two filter slots, at rest when it starts.
				var k := 6 + 2 * (lap % 12)
				st[k] = 0.0
				st[k + 1] = 0.0
				var start := int(at * r) + lead
				for j in int(0.9 * r):
					var i := start + j
					if i >= total:
						break
					var dt := float(j) / r
					var e := minf(dt / 0.15, 1.0) * exp(-maxf(dt - 0.15, 0.0) * 5.0)
					var f := lerpf(900.0, 500.0, minf(dt / 0.6, 1.0))
					s[i] += _res_f(st, k, rng.randf_range(-1.0, 1.0), f, 0.99, r) * e * amp * 6.0
				lap += 1
				if lap % 2 == 0:
					_plink(s, r, lead, at + 0.25, rng.randf_range(700.0, 1400.0), rng.randf_range(0.1, 0.3), 12.0, 70.0,
							rng)
				at += rng.randf_range(0.9, 2.2)
			var a_hi := _a(1200.0, r)
			var a_lo := _a(250.0, r)
			for i in total:
				var x := rng.randf_range(-1.0, 1.0)
				s[i] += (_lp(st, 0, x, a_hi) - _lp(st, 1, x, a_lo)) * 0.08
		"paddle_wheel":
			# A sternwheeler's buckets slap the water three times a second, with wash and a slow engine under them.
			# Eighteen slaps and nine engine beats divide the loop; the lead-in lets the filters settle.
			var strengths := PackedFloat32Array()
			for k in 18:
				strengths.append(rng.randf_range(0.7, 1.0))
			var a_slap := _a(900.0, r)
			var a_hi := _a(1500.0, r)
			var a_lo := _a(200.0, r)
			var a_out := _a(1800.0, r)
			for i in total:
				var t := float(i - lead) / r
				var tt := t + 1.0
				var beat := int(floor(tt * 3.0))
				var dt := tt - beat / 3.0
				var strength: float = strengths[posmod(beat, 18)]
				var env := minf(dt / 0.04, 1.0) * exp(-maxf(dt - 0.04, 0.0) * 9.0)
				var noise := rng.randf_range(-1.0, 1.0)
				var slap := _lp(st, 0, noise, a_slap) * env * strength * 3.0
				var n2 := rng.randf_range(-1.0, 1.0)
				var wash := (_lp(st, 1, n2, a_hi) - _lp(st, 2, n2, a_lo)) * 0.5 \
						* (1.0 + 0.3 * sin(TAU * tt / 3.0))
				var dt2: float = tt - floor(tt * 1.5) / 1.5
				var chuff := sin(TAU * 45.0 * dt2) * exp(-dt2 * 12.0) * 0.5
				s[i] = _lp(st, 3, slap + wash + chuff, a_out)
		"ship_horn":
			# An ocean liner's deep twin-tone steam whistle heard inside a lounge (Liner 1936): two warm resonant
			# bass tones a major third apart (73 and 92 Hz) with mellow harmonics, soft steam breath and a gentle
			# harbour echo tail, low-passed as through glass and distance.
			var a_steam := _a(650.0, r)
			var a_lo := _a(180.0, r)
			var a_out := _a(480.0, r)
			var ph1 := 0.0
			var ph2 := 0.0
			for i in total:
				var t := float(i) / r
				var attack := smoothstep(0.0, 0.55, t)
				var sustain := 1.0 - smoothstep(2.6, 3.6, t)
				var tail := 0.24 * smoothstep(1.2, 2.8, t) * exp(-maxf(t - 2.8, 0.0) * 1.15)
				var env := attack * sustain + tail
				# Slight warm pitch settle on attack and gentle sag at release, as steam pressure falls.
				var bend := 1.0 - 0.015 * exp(-t * 4.0) - 0.012 * smoothstep(2.6, 3.8, t)
				ph1 += 73.0 * bend / r
				ph2 += 92.0 * bend / r
				var tone1 := sin(TAU * ph1) + 0.55 * sin(TAU * 2.0 * ph1 + 0.3) + 0.28 * sin(TAU * 3.0 * ph1) \
						+ 0.12 * sin(TAU * 4.0 * ph1)
				var tone2 := sin(TAU * ph2 + 0.7) + 0.45 * sin(TAU * 2.0 * ph2) + 0.2 * sin(TAU * 3.0 * ph2)
				var wn := rng.randf_range(-1.0, 1.0)
				var steam := (_lp(st, 0, wn, a_steam) - _lp(st, 1, wn, a_lo)) * 0.18 * attack * sustain
				var v := (tone1 * 0.62 + tone2 * 0.42 + steam) * env
				s[i] = _lp(st, 2, v, a_out)
		"ferry_diesel":
			# Twin medium-speed marine diesels heard through a steel passenger deck (Night ferry 1994): two deep
			# fundamentals beating gently (34.0 and 34.375 Hz: exact 3 beats per 8 s loop, zero seam), deck-plate
			# harmonics, a subtle 6 Hz twin-shaft vibration and warm low-passed engine-room ventilation hum.
			var a_rumble := _a(220.0, r)
			var a_vent := _a(420.0, r)
			var a_out := _a(360.0, r)
			for i in total:
				var t := float(i) / r
				var shaft := 0.86 + 0.14 * sin(TAU * 6.0 * t)
				var d1 := sin(TAU * 34.0 * t) + 0.52 * sin(TAU * 68.0 * t + 0.4) + 0.24 * sin(TAU * 102.0 * t)
				var d2 := sin(TAU * 34.375 * t + 1.1) + 0.42 * sin(TAU * 68.75 * t) + 0.16 * sin(TAU * 137.5 * t)
				var wn := rng.randf_range(-1.0, 1.0)
				var rumble := _lp(st, 0, wn, a_rumble) * 0.55
				var vent := _lp(st, 1, wn, a_vent) * 0.18
				s[i] = _lp(st, 2, ((d1 * 0.55 + d2 * 0.45) * shaft + rumble + vent) * 0.7, a_out)
		"ferry_chime":
			# A synthetic 3-note maritime ceiling-PA chime before departure (Night ferry 1994, no voice): tiny relay
			# click followed by three warm struck-bar tones (E5, C5, G5) band-limited as through a lounge tannoy.
			var a_hi := _a(2400.0, r)
			var a_lo := _a(260.0, r)
			var notes := [[0.14, 659.25, 1.0], [0.58, 523.25, 0.92], [1.04, 783.99, 1.0]]
			for i in total:
				var t := float(i) / r
				var v := 0.0
				# Soft PA microphone relay click before the chime.
				if t >= 0.02 and t < 0.045:
					v += rng.randf_range(-0.35, 0.35) * exp(-(t - 0.02) * 180.0)
				for n: Array in notes:
					var dt := t - float(n[0])
					if dt >= 0.0:
						var f := float(n[1])
						var env := minf(dt / 0.008, 1.0) * exp(-dt * 2.15) * float(n[2])
						var bar := sin(TAU * f * dt) + 0.22 * sin(TAU * 2.0 * f * dt) * exp(-dt * 4.5) \
								+ 0.08 * sin(TAU * 3.0 * f * dt) * exp(-dt * 8.0)
						v += bar * env
				var bp := _lp(st, 0, v, a_hi) - _lp(st, 1, v, a_lo)
				s[i] = bp
		"rail_joints":
			# Rhythmic railway carriage bogies crossing rail joints (da-dum ... da-dum, 4 cycles per 8 s loop, zero
			# seam): paired front/rear axle knocks with bogie steel resonance over a warm low-passed rolling bed.
			var a_roll := _a(280.0, r)
			var a_out := _a(680.0, r)
			var bogie := _res_c(185.0, 0.94, r)
			var rail := _res_c(480.0, 0.9, r)
			var hits := [0.05, 0.19, 0.72, 0.86]
			for i in total:
				var t := float(i) / r
				var cyc := fposmod(t, 2.0)
				var wn := rng.randf_range(-1.0, 1.0)
				var ex := 0.0
				for h: float in hits:
					var dt := cyc - h
					if dt >= 0.0 and dt < 0.045:
						ex += (0.55 + 0.45 * wn) * exp(-dt * 75.0)
				var knock := _res(st, 0, ex, bogie) * 2.2 + _res(st, 2, ex, rail) * 1.1
				var sway := 0.88 + 0.12 * sin(TAU * 0.5 * t)
				var roll := _lp(st, 4, wn, a_roll) * 0.65 * sway + sin(TAU * 42.0 * t) * 0.08
				s[i] = _lp(st, 5, roll + knock * 0.52, a_out)
		"train_whistle":
			# Vintage three-chime steam locomotive whistle drifting across night hills/snow: warm multi-pipe chord
			# (311, 392, 466 Hz) with slight steam-pressure attack sag, breath hiss and soft valley echo tail.
			var a_steam := _a(1100.0, r)
			var a_lo := _a(260.0, r)
			var a_out := _a(1200.0, r)
			var ph1 := 0.0
			var ph2 := 0.0
			var ph3 := 0.0
			for i in total:
				var t := float(i) / r
				var env := smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(2.1, 2.9, t)) \
						+ 0.25 * smoothstep(1.2, 2.3, t) * exp(-maxf(t - 2.3, 0.0) * 1.3)
				var bend := 1.0 - 0.014 * exp(-t * 6.0) - 0.01 * smoothstep(2.0, 2.9, t)
				ph1 += 311.13 * bend / r
				ph2 += 392.0 * bend / r
				ph3 += 466.16 * bend / r
				var chord := (sin(TAU * ph1) + 0.35 * sin(TAU * 2.0 * ph1)) * 0.45 \
						+ (sin(TAU * ph2 + 0.4) + 0.28 * sin(TAU * 2.0 * ph2)) * 0.38 \
						+ (sin(TAU * ph3 + 0.9) + 0.22 * sin(TAU * 2.0 * ph3)) * 0.32
				var wn := rng.randf_range(-1.0, 1.0)
				var steam := (_lp(st, 0, wn, a_steam) - _lp(st, 1, wn, a_lo)) * 0.22
				s[i] = _lp(st, 2, (chord + steam) * env, a_out)
		"diesel_horn":
			# 1950s streamliner three-chime air horn over desert plains (261.6, 311.1, 440.0 Hz): brassy reed harmonics,
			# crisp air attack and wide open-desert decay.
			var a_out := _a(1400.0, r)
			var a_air := _a(900.0, r)
			for i in total:
				var t := float(i) / r
				var blast1 := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(1.35, 1.7, t))
				var blast2 := smoothstep(1.9, 2.04, t) * (1.0 - smoothstep(3.15, 3.6, t))
				var echo := 0.18 * exp(-maxf(t - 3.3, 0.0) * 1.8) * smoothstep(2.9, 3.4, t)
				var env := clampf(blast1 + blast2 + echo, 0.0, 1.0)
				var v := 0.0
				for f: float in [261.63, 311.13, 440.0]:
					v += sin(TAU * f * t) * 0.4 + sin(TAU * 2.0 * f * t) * 0.22 + sin(TAU * 3.0 * f * t) * 0.1
				var air := _lp(st, 0, rng.randf_range(-1.0, 1.0), a_air) * 0.14
				s[i] = _lp(st, 1, (v + air) * env, a_out)
		"airship_engines":
			# Distant multi-blade Zeppelin aero-engines heard from a promenade lounge: soft low-frequency propeller
			# thrum (24 Hz + 24.25 Hz: 2 gentle beats per 8 s loop, zero seam) under a silky high-altitude air whisper.
			var a_air := _a(420.0, r)
			var a_out := _a(340.0, r)
			for i in total:
				var t := float(i) / r
				var p1 := sin(TAU * 24.0 * t) + 0.55 * sin(TAU * 48.0 * t + 0.3) + 0.25 * sin(TAU * 72.0 * t)
				var p2 := sin(TAU * 24.25 * t + 1.0) + 0.45 * sin(TAU * 48.5 * t) + 0.2 * sin(TAU * 97.0 * t)
				var air := _lp(st, 0, rng.randf_range(-1.0, 1.0), a_air) * 0.48
				s[i] = _lp(st, 1, (p1 * 0.34 + p2 * 0.3 + air) * 0.8, a_out)
		"jet_cabin":
			# High-altitude 1960s jetliner cabin ambience: silky band-shaped fuselage airflow with a faint steady
			# twin-turbine hum (112 Hz + 112.25 Hz, 2 soft beats per 8 s loop, zero seam).
			var a_hi := _a(1350.0, r)
			var a_lo := _a(110.0, r)
			var a_bass := _a(220.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var rush := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo)) * 0.72
				var bass := _lp(st, 2, wn, a_bass) * 0.45
				var turb := (sin(TAU * 112.0 * t) + sin(TAU * 112.25 * t + 0.8)) * 0.045 \
						+ sin(TAU * 224.0 * t) * 0.02
				s[i] = rush + bass + turb
		"cabin_chime":
			# Crisp 1960s two-tone airline seatbelt / boarding cabin chime (G5 -> E5) through an overhead speaker.
			var a_hi := _a(2800.0, r)
			var a_lo := _a(320.0, r)
			var notes := [[0.08, 783.99, 1.0], [0.58, 659.25, 0.92]]
			for i in total:
				var t := float(i) / r
				var v := 0.0
				for n: Array in notes:
					var dt := t - float(n[0])
					if dt >= 0.0:
						var f := float(n[1])
						var env := minf(dt / 0.006, 1.0) * exp(-dt * 2.5) * float(n[2])
						v += (sin(TAU * f * dt) + 0.18 * sin(TAU * 2.0 * f * dt) * exp(-dt * 5.0)) * env
				s[i] = _lp(st, 0, v, a_hi) - _lp(st, 1, v, a_lo)
		"coach_diesel":
			# 1988 touring coach rear-mounted turbocharged diesel & soft motorway tyre hum (54 Hz + 54.25 Hz: 2 gentle
			# beats per 8 s loop, zero seam, mellow low-passed coach interior resonance).
			var a_tyre := _a(520.0, r)
			var a_lo := _a(95.0, r)
			var a_out := _a(460.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var tyre := (_lp(st, 0, wn, a_tyre) - _lp(st, 1, wn, a_lo)) * 0.55
				var eng := sin(TAU * 54.0 * t) * 0.42 + sin(TAU * 54.25 * t + 0.7) * 0.34 \
						+ sin(TAU * 108.0 * t) * 0.2 + sin(TAU * 162.0 * t) * 0.08
				var sway := 0.92 + 0.08 * sin(TAU * 0.375 * t)
				s[i] = _lp(st, 2, (eng * 0.65 + tyre) * sway, a_out)
		"car_motorway":
			# Enclosed 2004 family car cruising on a wet night motorway: silky petrol engine purr (68 Hz + 136 Hz)
			# blended with smooth wet-tarmac tyre hush and soft cabin ventilation.
			var a_wet := _a(980.0, r)
			var a_lo := _a(140.0, r)
			var a_bass := _a(210.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var wet := (_lp(st, 0, wn, a_wet) - _lp(st, 1, wn, a_lo)) * 0.58
				var bass := _lp(st, 2, wn, a_bass) * 0.48
				var eng := sin(TAU * 68.0 * t) * 0.14 + sin(TAU * 136.0 * t + 0.5) * 0.07 \
						+ sin(TAU * 68.25 * t) * 0.08
				var swell := 0.94 + 0.06 * sin(TAU * 0.25 * t)
				s[i] = (wet + bass + eng) * swell
		"climber_hum":
			# Silky electromagnetic linear-motor drive hum of an orbital elevator climber ascending its carbon tether:
			# pure low harmonic shimmer (60, 120, 180 Hz with slow 0.25 Hz magnetic beat) + faint pressurised air.
			var a_air := _a(680.0, r)
			var a_lo := _a(150.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var air := (_lp(st, 0, wn, a_air) - _lp(st, 1, wn, a_lo)) * 0.28
				var mag := sin(TAU * 60.0 * t) * 0.38 + sin(TAU * 60.25 * t + 1.1) * 0.26 \
						+ sin(TAU * 120.0 * t + 0.4) * 0.18 + sin(TAU * 180.0 * t) * 0.09 \
						+ sin(TAU * 240.0 * t) * 0.035
				var shimmer := 0.9 + 0.1 * sin(TAU * 0.25 * t)
				s[i] = mag * shimmer * 0.65 + air
		"rover_drive":
			# Pressurised Mars rover-train electric bogies rolling across Martian regolith: gentle muted electric
			# traction whine (90 / 180 Hz) over a deep soft granular crunch heard through a thick pressure hull.
			var a_grit := _a(560.0, r)
			var a_lo := _a(90.0, r)
			var a_hull := _a(380.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var grit := (_lp(st, 0, wn, a_grit) - _lp(st, 1, wn, a_lo)) * 0.68
				var motor := sin(TAU * 90.0 * t) * 0.22 + sin(TAU * 90.25 * t + 0.8) * 0.16 \
						+ sin(TAU * 180.0 * t) * 0.08
				var pulse := 0.88 + 0.12 * sin(TAU * 1.5 * t)
				s[i] = _lp(st, 2, (grit * pulse + motor * 0.75), a_hull)
		"telegraph_bell":
			# Crisp brass Victorian submarine engine-room Chadburn telegraph double-ring chime (two bright bronze
			# bell strikes 0.34 s apart with metallic inharmonic partials ringing inside a steel hull).
			var a_out := _a(4200.0, r)
			var strikes := [[0.06, 1.0], [0.40, 0.92]]
			for i in total:
				var t := float(i) / r
				var v := 0.0
				for st_ev: Array in strikes:
					var dt := t - float(st_ev[0])
					if dt >= 0.0:
						var amp := float(st_ev[1])
						var env := minf(dt / 0.004, 1.0) * exp(-dt * 2.4) * amp
						var ring := sin(TAU * 880.0 * dt) * 0.55 \
								+ sin(TAU * 1764.0 * dt + 0.3) * 0.28 * exp(-dt * 1.4) \
								+ sin(TAU * 2385.0 * dt + 0.9) * 0.18 * exp(-dt * 2.2) \
								+ sin(TAU * 3510.0 * dt) * 0.1 * exp(-dt * 4.5)
						v += ring * env
				s[i] = _lp(st, 0, v, a_out)
		"cavern_hum":
			# Resonant subterranean limestone cenote air and distant underground river murmur: soft cave Helmholz
			# modes (55 / 82.5 / 110 Hz with slow 0.25 Hz breath) over warm low-passed stone-filtered water flow.
			var a_water := _a(380.0, r)
			var a_lo := _a(70.0, r)
			var a_out := _a(420.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var water := (_lp(st, 0, wn, a_water) - _lp(st, 1, wn, a_lo)) * 0.72
				var mode := sin(TAU * 55.0 * t) * 0.22 + sin(TAU * 82.5 * t + 0.6) * 0.14 \
						+ sin(TAU * 110.25 * t + 1.1) * 0.08
				var breath := 0.86 + 0.14 * sin(TAU * 0.25 * t)
				s[i] = _lp(st, 2, (water + mode) * breath, a_out)
		"cloud_wind":
			# Silky high-altitude sunlit breeze sweeping softly across marble columns above an endless cloud sea:
			# smooth drifting mid-air band with gentle 0.1667 Hz swell (2 slow swells per 12 s loop, zero harshness).
			var a_hi := _a(920.0, r)
			var a_lo := _a(190.0, r)
			var a_air := _a(1800.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var body := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo)) * 0.78
				var silk := (_lp(st, 2, wn, a_air) - _lp(st, 0, wn, a_hi)) * 0.22
				var swell := 0.72 + 0.22 * sin(TAU * (2.0 / 12.0) * t) + 0.06 * sin(TAU * (3.0 / 12.0) * t + 1.2)
				s[i] = (body + silk) * swell
		"temple_bell":
			# Deep warm bronze singing-bowl / temple bell strike (196 Hz G3 fundamental + warm slightly beating fifth
			# and octave partials with slow golden bloom and smooth decay).
			var a_out := _a(3400.0, r)
			for i in total:
				var t := float(i) / r
				var env := smoothstep(0.0, 0.025, t) * exp(-t * 0.72)
				var beat := 0.88 + 0.12 * sin(TAU * 1.4 * t)
				var v := sin(TAU * 196.0 * t) * 0.65 * beat \
						+ sin(TAU * 293.66 * t + 0.4) * 0.24 * exp(-t * 0.55) \
						+ sin(TAU * 392.4 * t + 1.1) * 0.20 * exp(-t * 0.85) \
						+ sin(TAU * 587.3 * t + 0.2) * 0.10 * exp(-t * 1.35) \
						+ sin(TAU * 784.0 * t) * 0.05 * exp(-t * 2.2)
				s[i] = _lp(st, 0, v * env, a_out)
		"aerostat_hum":
			# Buoyant copper-and-glass Venusian cloud gondola: warm pressurised cabin airflow, faint harmonic hull
			# resonance (48 / 96 Hz) and slow gentle cloud-canyon atmospheric surge (0.25 Hz, zero seam).
			var a_hi := _a(640.0, r)
			var a_lo := _a(105.0, r)
			var a_out := _a(520.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var air := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo)) * 0.66
				var hull := sin(TAU * 48.0 * t) * 0.28 + sin(TAU * 48.25 * t + 0.9) * 0.22 \
						+ sin(TAU * 96.0 * t + 0.4) * 0.10
				var surge := 0.88 + 0.12 * sin(TAU * 0.25 * t)
				s[i] = _lp(st, 2, (air + hull * 0.65) * surge, a_out)
		"giant_clock":
			# Magnified brass pocket watch resting on a giant's mahogany study desk: velvety low-mid wooden-desk
			# resonance tick-tock (4 ticks per 4 s loop, alternating 340 Hz / 295 Hz damped wood-body thumps + warm
			# brass gear ring, over a faint warm study-room air floor so RMS stays gentle without spiky clicks).
			var a_room := _a(320.0, r)
			var a_out := _a(1800.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var room_air := _lp(st, 0, wn, a_room) * 0.09
				var idx := int(floor(t))
				var dt := t - float(idx)
				var is_tock := (idx % 2) == 1
				var f_body := 295.0 if is_tock else 340.0
				var f_brass := 920.0 if is_tock else 1080.0
				var e_body := smoothstep(0.0, 0.004, dt) * exp(-dt * 26.0)
				var e_brass := smoothstep(0.0, 0.002, dt) * exp(-dt * 42.0)
				var tick_v := sin(TAU * f_body * dt) * 0.72 * e_body \
						+ sin(TAU * (f_body * 0.5) * dt) * 0.45 * e_body \
						+ sin(TAU * f_brass * dt + 0.5) * 0.22 * e_brass
				s[i] = _lp(st, 1, room_air + tick_v * 0.85, a_out)
		"foghorn":
			# Haunting two-tone coastal lighthouse diaphone foghorn: warm brassy 110 Hz (A2) note gliding down into
			# a classic falling 82.4 Hz (E2) diaphone grunt over misty Atlantic air, with soft sea-echo decay.
			var a_horn := _a(580.0, r)
			var a_air := _a(340.0, r)
			var phase := 0.0
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var air := _lp(st, 0, wn, a_air) * 0.08
				var glide := smoothstep(2.45, 2.90, t)
				var f := lerpf(110.0, 82.4, glide)
				phase += TAU * f / r
				var env := smoothstep(0.06, 0.24, t) * (1.0 - smoothstep(3.55, 4.15, t))
				var echo_env := smoothstep(0.45, 0.90, t) * exp(-maxf(t - 3.6, 0.0) * 1.15) * 0.28
				var tone := sin(phase) * 0.62 + sin(phase * 2.0 + 0.3) * 0.34 \
						+ sin(phase * 3.0 + 0.8) * 0.16 + sin(phase * 4.0) * 0.07
				var v := tone * (env + echo_env) + air * (env + echo_env * 1.2)
				s[i] = _lp(st, 1, v, a_horn)
		"ocean_surf":
			# Rhythmic Atlantic headland ocean surf rolling against rocks below a lighthouse: 2 slow wave cycles per
			# 12 s loop, pairing deep sub-surf swell with slightly delayed cresting foam wash (seamless loop).
			var a_deep := _a(190.0, r)
			var a_foam := _a(1280.0, r)
			var a_lo := _a(220.0, r)
			var a_out := _a(1400.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var deep := _lp(st, 0, wn, a_deep) * 0.85
				var foam := (_lp(st, 1, wn, a_foam) - _lp(st, 2, wn, a_lo)) * 0.48
				var w_cyc := TAU * (2.0 / 12.0) * t
				var swell_deep := 0.62 + 0.38 * (0.5 + 0.5 * sin(w_cyc))
				var swell_foam := 0.38 + 0.62 * pow(0.5 + 0.5 * sin(w_cyc - 0.65), 1.6)
				var undertow := 0.92 + 0.08 * sin(TAU * (3.0 / 12.0) * t + 0.9)
				s[i] = _lp(st, 3, (deep * swell_deep + foam * swell_foam) * undertow, a_out)
		"bamboo_clack":
			# Serene Japanese garden shishi-odoshi (bamboo deer-scarer): gentle filling water trickle followed by a
			# hollow resonant bamboo-on-wet-stone knock (335 / 682 / 1140 Hz wood-tube modes) and soft settling splash.
			var a_water := _a(2200.0, r)
			var a_wlo := _a(380.0, r)
			var a_out := _a(3600.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var trickle := (_lp(st, 0, wn, a_water) - _lp(st, 1, wn, a_wlo)) * 0.22
				var water_env := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(2.65, 3.15, t)) \
						* (0.45 + 0.55 * exp(-absf(t - 0.55) * 2.2))
				var knock := 0.0
				for ev: Array in [[0.34, 1.0, 1.0], [0.435, 0.34, 1.03]]:
					var dt := t - float(ev[0])
					if dt >= 0.0:
						var amp := float(ev[1])
						var p := float(ev[2])
						var e1 := minf(dt / 0.0025, 1.0) * exp(-dt * 12.5)
						var e2 := minf(dt / 0.0018, 1.0) * exp(-dt * 24.0)
						knock += amp * (sin(TAU * 335.0 * p * dt) * 0.64 * e1
								+ sin(TAU * 682.0 * p * dt + 0.4) * 0.38 * e1
								+ sin(TAU * 1140.0 * p * dt + 1.1) * 0.22 * e2
								+ sin(TAU * 1760.0 * p * dt) * 0.10 * e2)
				s[i] = _lp(st, 2, trickle * water_env + knock * 0.78, a_out)
		"rain_tin":
			# Warm cozy rain pattering on a corrugated tin treehouse roof: soft steady rain wash blended with dense
			# damped roof-panel drop pings (580-1750 Hz, ~22 drops/s) so it feels soothing and organic, zero harshness.
			var a_hi := _a(3200.0, r)
			var a_lo := _a(220.0, r)
			var a_body := _a(760.0, r)
			var a_out := _a(3400.0, r)
			# Pre-schedule seamless soft drop hits across the full buffer (including crossfade lead).
			var n_drops := 148
			var drop_t := PackedFloat32Array()
			var drop_f := PackedFloat32Array()
			var drop_a := PackedFloat32Array()
			drop_t.resize(n_drops)
			drop_f.resize(n_drops)
			drop_a.resize(n_drops)
			var dur_s := float(total) / r
			for d in n_drops:
				drop_t[d] = rng.randf() * dur_s
				drop_f[d] = rng.randf_range(580.0, 1750.0)
				drop_a[d] = rng.randf_range(0.18, 0.52)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var wash := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo)) * 0.44
				var body := _lp(st, 2, wn, a_body) * 0.34
				s[i] = wash + body
			for d in n_drops:
				var i0 := int(drop_t[d] * r)
				var f := drop_f[d]
				var amp := drop_a[d] * 0.48
				var span := mini(int(0.055 * r), total)
				for k in span:
					var dt := float(k) / r
					var env := minf(dt / 0.0015, 1.0) * exp(-dt * 72.0)
					var ping := (sin(TAU * f * dt) * 0.72 + sin(TAU * f * 1.48 * dt + 0.6) * 0.28) * env * amp
					s[(i0 + k) % total] += ping
			for i in total:
				s[i] = _lp(st, 3, s[i], a_out)
		"grand_clock":
			# Stately oak-case grandfather pendulum clock in a quiet late-night bookshop: warm deep cabinet tick-tock
			# (4 beats per 4 s loop, alternating 215 Hz / 182 Hz wood-case resonance + soft brass escapement over a
			# hushed bookshop room-air floor).
			var a_room := _a(280.0, r)
			var a_out := _a(1500.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var room_air := _lp(st, 0, wn, a_room) * 0.11
				var idx := int(floor(t))
				var dt := t - float(idx)
				var is_tock := (idx % 2) == 1
				var f_cab := 182.0 if is_tock else 215.0
				var f_esc := 650.0 if is_tock else 760.0
				var e_cab := smoothstep(0.0, 0.005, dt) * exp(-dt * 20.0)
				var e_esc := smoothstep(0.0, 0.002, dt) * exp(-dt * 38.0)
				var beat := sin(TAU * f_cab * dt) * 0.74 * e_cab \
						+ sin(TAU * (f_cab * 0.5) * dt) * 0.42 * e_cab \
						+ sin(TAU * f_esc * dt + 0.4) * 0.18 * e_esc
				s[i] = _lp(st, 1, room_air + beat * 0.80, a_out)
		"gt_w12":
			# Silky 2004 British Grand Tourer twin-turbo W12 cruising at 70 mph (~1750 rpm) inside double-glazed
			# coachwork: turbine-smooth 87.5 Hz / 175 Hz W12 murmur, subtle 58.3 Hz burble, and velvety damped
			# motorway asphalt tyre purr with gentle speed-coupled shimmer (8 s seamless loop).
			var a_tyre := _a(420.0, r)
			var a_road := _a(125.0, r)
			var a_air := _a(1150.0, r)
			var a_alo := _a(320.0, r)
			var a_out := _a(1450.0, r)
			var f_base := 58.5
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var tyre := _lp(st, 0, wn, a_tyre) * 0.54 + _lp(st, 1, wn, a_road) * 0.58
				var slip := (_lp(st, 2, wn, a_air) - _lp(st, 3, wn, a_alo)) * 0.14
				var drift := 1.0 + 0.008 * sin(TAU * (1.0 / 8.0) * t) + 0.005 * sin(TAU * (3.0 / 8.0) * t + 1.1)
				var w12 := sin(TAU * f_base * t * drift) * 0.16 \
						+ sin(TAU * (f_base * 1.5) * t * drift + 0.6) * 0.24 \
						+ sin(TAU * (f_base * 3.0) * t * drift + 1.2) * 0.14 \
						+ sin(TAU * (f_base * 6.0) * t * drift) * 0.04
				var swell := 0.94 + 0.06 * sin(TAU * (2.0 / 8.0) * t + 0.4)
				s[i] = _lp(st, 4, (tyre + slip + w12) * swell, a_out)
		"rain_roof":
			# Muffled motorway rain drumming overhead on an insulated steel-and-Alcantara GT saloon roof:
			# warm low-mid wash (160-950 Hz) with soft damped roof-panel drop thuds (6 s seamless loop).
			var a_hi := _a(960.0, r)
			var a_lo := _a(145.0, r)
			var a_body := _a(380.0, r)
			var a_out := _a(1150.0, r)
			var n_drops := 110
			var drop_t := PackedFloat32Array()
			var drop_f := PackedFloat32Array()
			var drop_a := PackedFloat32Array()
			drop_t.resize(n_drops)
			drop_f.resize(n_drops)
			drop_a.resize(n_drops)
			var dur_s := float(total) / r
			for d in n_drops:
				drop_t[d] = rng.randf() * dur_s
				drop_f[d] = rng.randf_range(240.0, 640.0)
				drop_a[d] = rng.randf_range(0.16, 0.44)
			for i in total:
				var wn := rng.randf_range(-1.0, 1.0)
				var wash := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo)) * 0.56
				var body := _lp(st, 2, wn, a_body) * 0.42
				s[i] = wash + body
			for d in n_drops:
				var i0 := int(drop_t[d] * r)
				var f := drop_f[d]
				var amp := drop_a[d] * 0.36
				var span := mini(int(0.045 * r), total)
				for k in span:
					var dt := float(k) / r
					var env := minf(dt / 0.0025, 1.0) * exp(-dt * 85.0)
					s[(i0 + k) % total] += sin(TAU * f * dt) * env * amp
			for i in total:
				s[i] = _lp(st, 3, s[i], a_out)
		"rain_windscreen":
			# Crisp forward motorway rain slapping raked laminated windscreen glass at 70 mph:
			# brighter droplet spray (650-3800 Hz) over aerodynamic mist rush (6 s seamless loop).
			var a_hi := _a(3800.0, r)
			var a_lo := _a(580.0, r)
			var a_mid := _a(1550.0, r)
			var a_out := _a(4200.0, r)
			var n_drops := 190
			var drop_t := PackedFloat32Array()
			var drop_f := PackedFloat32Array()
			var drop_a := PackedFloat32Array()
			drop_t.resize(n_drops)
			drop_f.resize(n_drops)
			drop_a.resize(n_drops)
			var dur_s := float(total) / r
			for d in n_drops:
				drop_t[d] = rng.randf() * dur_s
				drop_f[d] = rng.randf_range(950.0, 2900.0)
				drop_a[d] = rng.randf_range(0.14, 0.42)
			for i in total:
				var wn := rng.randf_range(-1.0, 1.0)
				var spray := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo)) * 0.48
				var hiss := _lp(st, 2, wn, a_mid) * 0.24
				s[i] = spray + hiss
			for d in n_drops:
				var i0 := int(drop_t[d] * r)
				var f := drop_f[d]
				var amp := drop_a[d] * 0.40
				var span := mini(int(0.028 * r), total)
				for k in span:
					var dt := float(k) / r
					var env := minf(dt / 0.001, 1.0) * exp(-dt * 125.0)
					s[(i0 + k) % total] += (sin(TAU * f * dt) * 0.7 + sin(TAU * f * 1.62 * dt) * 0.3) * env * amp
			for i in total:
				s[i] = _lp(st, 3, s[i], a_out)
		"wiper_swish":
			# Muted luxury front wiper blades sweeping wet glass: 4 rhythmic 1.5 s cycles per 6 s loop,
			# combining soft wet-rubber glide on up/down strokes with a barely audible damped reversal thump.
			var a_hi := _a(1950.0, r)
			var a_lo := _a(320.0, r)
			var a_out := _a(2200.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var rubber := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo))
				var cyc := fposmod(t, 1.5)
				# Upstroke (0.05..0.58 s), apex pause, downstroke (0.68..1.20 s)
				var up_env := smoothstep(0.04, 0.16, cyc) * (1.0 - smoothstep(0.46, 0.60, cyc))
				var dn_env := smoothstep(0.66, 0.78, cyc) * (1.0 - smoothstep(1.08, 1.22, cyc)) * 0.85
				var swish := rubber * (up_env + dn_env) * 0.62
				# Soft damped blade-flip thump at turnaround points (0.06 s & 0.64 s)
				var thump := 0.0
				for flip_t: float in [0.06, 0.64]:
					var dt := cyc - flip_t
					if dt >= 0.0 and dt < 0.07:
						thump += sin(TAU * 118.0 * dt) * minf(dt / 0.003, 1.0) * exp(-dt * 52.0) * 0.32
				s[i] = _lp(st, 2, swish + thump, a_out)
		"bridge_whoosh":
			# Motorway overbridge acoustic pass-under (1.4 s one-shot): quick warm concrete hollow air-compression
			# swell and Doppler pitch drop as the car flashes underneath a road or rail bridge at 70 mph.
			var a_hi := _a(1400.0, r)
			var a_lo := _a(95.0, r)
			var a_sub := _a(175.0, r)
			var a_out := _a(1500.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var air := (_lp(st, 0, wn, a_hi) - _lp(st, 1, wn, a_lo)) * 0.62
				var sub := _lp(st, 2, wn, a_sub) * 0.74
				var env := smoothstep(0.05, 0.42, t) * (1.0 - smoothstep(0.58, 1.32, t))
				var deck_tone := sin(TAU * lerpf(165.0, 92.0, smoothstep(0.15, 1.05, t)) * t) * 0.16
				s[i] = _lp(st, 3, (air + sub + deck_tone) * env, a_out)
		"thunder_roll":
			# Distant rolling British motorway thunderstorm rumble (6.5 s one-shot): crack-free low-passed
			# valley-echoing cloud-sheet thunder swelling gently across the hills (35-260 Hz).
			var a_low := _a(190.0, r)
			var a_sub := _a(78.0, r)
			var a_out := _a(280.0, r)
			for i in total:
				var t := float(i) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var low := _lp(st, 0, wn, a_low) * 0.72
				var sub := _lp(st, 1, wn, a_sub) * 0.92
				var surge := smoothstep(0.15, 0.85, t) * exp(-maxf(t - 0.85, 0.0) * 0.62)
				var echo := 0.68 + 0.32 * sin(TAU * 0.85 * t + 0.4) * exp(-t * 0.35)
				var tail := 1.0 - smoothstep(5.2, 6.45, t)
				s[i] = _lp(st, 2, (low + sub) * surge * echo * tail, a_out)
		"rail_bridge":
			# Hollow resonant stone/steel viaduct rumble heard inside a carriage crossing a railway bridge (8 s seamless
			# loop): deep arch/girder cavity resonances (76 / 122 Hz), subtle 64-128 Hz steel-span hum and rolling air
			# resonance modulated at integer cycles of the loop.
			var res_arch := _res_c(76.0, 0.965, r)
			var res_span := _res_c(122.0, 0.955, r)
			var a_sub := _a(95.0, r)
			var a_air_hi := _a(480.0, r)
			var a_air_lo := _a(140.0, r)
			var a_out := _a(820.0, r)
			for i in total:
				var t := float(i - lead) / r
				var wn := rng.randf_range(-1.0, 1.0)
				var span_mod := 0.86 + 0.09 * sin(TAU * (16.0 / 8.0) * t) + 0.05 * sin(TAU * (24.0 / 8.0) * t + 0.9)
				var arch := _res(st, 0, wn, res_arch) * 0.55 + _res(st, 2, wn, res_span) * 0.42
				var sub := _lp(st, 4, wn, a_sub) * 0.85
				var air := (_lp(st, 5, wn, a_air_hi) - _lp(st, 6, wn, a_air_lo)) * 0.52
				var hum_env := 0.85 + 0.15 * sin(TAU * (2.0 / 8.0) * t)
				var hum := (sin(TAU * 64.0 * t) * 0.14 + sin(TAU * 96.0 * t + 0.7) * 0.11
						+ sin(TAU * 128.0 * t + 1.4) * 0.06) * hum_env
				s[i] = _lp(st, 7, (arch + sub + air + hum) * span_mod, a_out)
		"crossing_bell":
			# Two gentle distant metallic UK level-crossing two-tone chimes/yodels as the train passes (1.6 s one-shot),
			# softened by carriage glass and outdoor air rolloff with a faint passing Doppler drift.
			var a_air := _a(2200.0, r)
			var a_out := _a(2900.0, r)
			var echo_delay := int(0.095 * r)
			var notes := [[0.03, 880.0, 0.90], [0.36, 660.0, 1.0], [0.72, 880.0, 0.82], [1.05, 660.0, 0.76]]
			for i in total:
				var t := float(i) / r
				var dop := lerpf(1.018, 0.982, smoothstep(0.0, 1.55, t))
				var v := 0.0
				for nt: Array in notes:
					var dt := t - float(nt[0])
					if dt >= 0.0 and dt < 0.45:
						var f := float(nt[1]) * dop
						var amp := float(nt[2])
						var atk := smoothstep(0.0, 0.012, dt)
						var e1 := atk * exp(-dt * 6.5)
						var e2 := atk * exp(-dt * 12.5)
						var e3 := atk * exp(-dt * 20.0)
						var warble := 1.0 + 0.004 * sin(TAU * 14.0 * dt)
						v += amp * (sin(TAU * f * warble * dt) * 0.72 * e1
								+ sin(TAU * f * 2.01 * dt + 0.5) * 0.28 * e2
								+ sin(TAU * f * 2.74 * dt + 1.1) * 0.12 * e3)
				var env := smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(1.38, 1.59, t))
				var sig := _lp(st, 1, _lp(st, 0, v * env, a_air), a_out)
				s[i] = sig + (s[i - echo_delay] * 0.22 if i >= echo_delay else 0.0)
	return s


# --- Instruments (scripts/env/systems/music.gd) --------------------------------------------------------------------------

## A single-cycle table (2048 samples) of these harmonics. Not cached: notes are made on worker threads.
static func _table(harm: Array) -> PackedFloat32Array:
	var size := 2048
	var tb := PackedFloat32Array()
	tb.resize(size)
	for i in size:
		var x := TAU * float(i) / size
		var v := 0.0
		for h in harm.size():
			v += sin(x * (h + 1)) * float(harm[h])
		tb[i] = v
	return tb


static func _look(tb: PackedFloat32Array, phase: float) -> float:
	var p := phase * 2048.0
	var i := int(p)
	var f := p - i
	return lerpf(tb[i & 2047], tb[(i + 1) & 2047], f)


## The piano note nearest a pitch (its base pitch: midi rounded to the PIANO_STEP grid).
static func piano_base(midi: int) -> int:
	return clampi(PIANO_LOW + roundi(float(midi - PIANO_LOW) / PIANO_STEP) * PIANO_STEP, PIANO_LOW, PIANO_HIGH)


## A player piano's note at a base pitch: two strings a little out of tune with each other (an upright's honky-tonk),
## bright at the hammer's strike and mellower as it rings, a double decay (fast, then slow), a felt thump. Made at the
## reference level's peak budget; cached. Safe on a worker thread when not cached yet (no shared writes but the end).
static func piano_note(base: int, detune_cents := 6.0) -> AudioStreamWAV:
	var key := piano_key(base, detune_cents)
	if _notes.has(key):
		return _notes[key]
	var w := make_piano_note(base, detune_cents)
	_notes[key] = w
	return w


## The notes' cache by key (piano_key, organ_key): made on a worker (make_*_note), put here on the main thread.
static func piano_key(base: int, detune_cents: float) -> String:
	return "piano:%d:%d" % [base, roundi(detune_cents * 10.0)]


static func organ_key(midi: int, stop: String) -> String:
	return "organ:%d:%s" % [midi, stop]


static func note(key: String) -> AudioStreamWAV:
	return _notes.get(key)


static func put_note(key: String, w: AudioStreamWAV) -> void:
	if w != null and not _notes.has(key):
		_notes[key] = w


static func make_piano_note(base: int, detune_cents := 6.0) -> AudioStreamWAV:
	var r := float(PIANO_RATE)
	var f := 440.0 * pow(2.0, (base - 69) / 12.0)
	# Harmonics under 12 kHz even two semitones up.
	var top := clampi(int(12000.0 / (f * 1.13)), 1, 14)
	var bright: Array = []
	for h in top:
		var n := h + 1
		# A hammer struck an eighth of the way along: the eighth harmonic is weak.
		bright.append(absf(sin(PI * n / 8.0)) / pow(n, 0.9) if n % 8 != 0 else 0.02)
	var mellow: Array = [1.0, 0.3, 0.1, 0.04].slice(0, mini(4, top))
	var tb := _table(bright)
	var tm := _table(mellow)
	var length := clampf(3.4 - (base - 36) * 0.045, 0.9, 3.4)
	var n_samples := int(length * r)
	var s := PackedFloat32Array()
	s.resize(n_samples)
	var d := pow(2.0, detune_cents / 1200.0)
	var p1 := 0.0
	var p2 := 0.37
	var inc1 := f * d / r
	var inc2 := f / d / r
	var low := clampf(float(96 - base) / 60.0, 0.0, 1.0)
	var t_fast := 0.18 + 0.4 * low
	var t_slow := 1.0 + 2.6 * low
	var t_bright := 0.08 + 0.25 * low
	var e_fast := 1.0
	var e_slow := 1.0
	var e_bright := 1.0
	var k_fast := exp(-1.0 / (t_fast * r))
	var k_slow := exp(-1.0 / (t_slow * r))
	var k_bright := exp(-1.0 / (t_bright * r))
	var rng := RandomNumberGenerator.new()
	rng.seed = base
	var thump := 0.0
	var a_thump := _a(500.0, r)
	var attack := int(0.002 * r)
	var release := int(0.05 * r)
	for i in n_samples:
		p1 += inc1
		p1 -= floorf(p1)
		p2 += inc2
		p2 -= floorf(p2)
		var b := _look(tb, p1) + _look(tb, p2)
		var m := _look(tm, p1) + _look(tm, p2)
		var v := (m + (b - m) * e_bright) * (0.62 * e_fast + 0.38 * e_slow) * 0.5
		thump += (rng.randf_range(-1.0, 1.0) - thump) * a_thump
		v += thump * e_bright * e_bright * 0.6
		if i < attack:
			v *= float(i) / attack
		if i > n_samples - release:
			v *= float(n_samples - i) / release
		e_fast *= k_fast
		e_slow *= k_slow
		e_bright *= k_bright
		s[i] = v
	return _wav(s, _note_gain(s), PIANO_RATE, false)


## A note's gain: its first half second at the reference RMS, its peak under PEAK.
static func _note_gain(s: PackedFloat32Array) -> float:
	var n := mini(s.size(), PIANO_RATE / 2)
	var sum := 0.0
	var peak := 0.0
	for i in s.size():
		peak = maxf(peak, absf(s[i]))
	for i in n:
		sum += s[i] * s[i]
	var rms := sqrt(sum / maxf(n, 1))
	return minf(db_to_linear(REFERENCE_DB) / maxf(rms, 1e-9), PEAK / maxf(peak, 1e-9))


## A pipe organ's note: the stop's harmonics (additive synthesis), a breath of wind noise at the speech (the chiff),
## the tone rising over 50 ms, then a steady tone that loops for as long as the key is held. The loop is a whole
## number of cycles, so the pitch is a little off: organ_pitch_scale(midi) puts it right. Cached.
static func organ_note(midi: int, stop := "principal") -> AudioStreamWAV:
	var key := organ_key(midi, stop)
	if _notes.has(key):
		return _notes[key]
	var w := make_organ_note(midi, stop)
	_notes[key] = w
	return w


## Samples in one cycle of an organ note (the loop's period).
static func organ_cycle(midi: int) -> int:
	return maxi(roundi(ORGAN_RATE / (440.0 * pow(2.0, (midi - 69) / 12.0))), 8)


static func organ_pitch_scale(midi: int) -> float:
	var f := 440.0 * pow(2.0, (midi - 69) / 12.0)
	return f / (float(ORGAN_RATE) / organ_cycle(midi))


static func make_organ_note(midi: int, stop := "principal") -> AudioStreamWAV:
	var r := float(ORGAN_RATE)
	var cyc := organ_cycle(midi)
	var f := r / cyc
	var harm: Array = (STOPS.get(stop, STOPS["principal"]) as Array).duplicate()
	while harm.size() > 1 and f * harm.size() > 15000.0:
		harm.pop_back()
	# The attack: whole cycles over about 60 ms; the loop: whole cycles over at least 2048 samples.
	var attack_cycles := maxi(ceili(0.06 * f), 1)
	var loop_cycles := maxi(ceili(2048.0 / cyc), 1)
	var n := (attack_cycles + loop_cycles) * cyc
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = midi * 31 + stop.length()
	var chiff := _res_c(minf(f * 4.0, 6000.0), 0.97, r)
	var st := PackedFloat32Array()
	st.resize(4)
	var attack_n := attack_cycles * cyc
	for i in n:
		var x := TAU * float(i % cyc) / cyc
		var v := 0.0
		for h in harm.size():
			v += sin(x * (h + 1)) * float(harm[h])
		if i < attack_n:
			var t := float(i) / r
			v *= smoothstep(0.0, 0.05, t)
			v += _res(st, 0, rng.randf_range(-1.0, 1.0), chiff) * 6.0 * exp(-t * 60.0)
		s[i] = v
	# Its steady part at the reference RMS.
	var sum := 0.0
	var peak := 0.0
	for i in n:
		peak = maxf(peak, absf(s[i]))
		if i >= attack_n:
			sum += s[i] * s[i]
	var rms := sqrt(sum / maxf(n - attack_n, 1))
	var gain := minf(db_to_linear(REFERENCE_DB) / maxf(rms, 1e-9), PEAK / maxf(peak, 1e-9))
	return _wav(s, gain, ORGAN_RATE, true, attack_n)
