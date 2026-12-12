extends RefCounted
## Long changes are functions of film position. No cumulative snow, missed triggers or replay
## of the intervening events after a seek. Leave the room's short ambient loops running.
var enabled := false
var fire := 1.0
var mist := 0.0
var snow := 0.0
var village := 1.0
var progress := -1.0
var _weather: Node
var _intensity := 1.0
var _sky: Node
var _original := {}
var _mode := ""


func setup(host: Node, sunset: bool) -> void:
	_weather = host.system("weather")
	if _weather != null and _weather.params.has("intensity"):
		_intensity = _weather.params.intensity
	if sunset:
		_sky = host.system("sky")
		if _sky != null:
			for key in ["hour", "dusk", "glow", "sun_altitude", "sun_disc", "twilight_horizon"]:
				if _sky.params.has(key):
					_original[key] = _sky.params[key]


func update(host: Node) -> bool:
	var on: bool = host.setting("film_evening") == true
	if not on and not enabled:
		return false
	var t := clampf(float(host.channel("film.progress")), 0.0, 1.0)
	var mode := str(host.setting("snowfall"))
	if enabled == on and mode == _mode and absf(progress - t) < 0.0005 and t != 1.0 and t != 0.0:
		return false
	if enabled == on and mode == _mode and progress == t:
		return false
	progress = t
	enabled = on
	_mode = mode
	var night := smoothstep(0.06, 0.62, t)
	var storm := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.52, 0.94, t))
	var depth := 0.0 if mode in ["clear", "fog"] else (0.55 if mode in ["light", "gentle"] else 1.0)
	fire = 1.0 - 0.86 * smoothstep(0.08, 0.98, t) if on else 1.0
	mist = night * (0.44 + 0.4 * depth) if on else 0.0
	snow = depth * smoothstep(0.04, 0.91, t) if on else 0.0
	village = night if on else 1.0
	if _weather != null:
		_weather.set_param("intensity", _intensity * (0.22 + 0.78 * storm) if on else _intensity)
	if _sky != null and not _original.is_empty():
		_sky.set_params({"dusk": lerpf(0.05, 0.96, night), "hour": lerpf(16.0, 22.8, t),
				"sun_altitude": lerpf(7.0, -9.0, smoothstep(0.0, 0.48, t)), "sun_disc": 0.6 * (1.0 - night),
				"glow": Color("ff975f").lerp(Color("7492c2"), night),
				"twilight_horizon": Color("ec9862")} if on else _original)
	return true


## Three separate walks, measured in film seconds so longer films don't slow a passenger down.
static func passenger(progress_now: float, seconds: float) -> float:
	if progress_now <= 0.0 or seconds <= 0.0:
		return -2.0
	var duration := seconds / progress_now
	if duration < 60.0:
		return -2.0
	for middle: float in [0.055, 0.44, 0.937]:
		var offset := seconds - middle * duration
		if absf(offset) <= 1.6:
			return 0.5 + offset * (-0.62 if middle == 0.44 else 0.62)
	return -2.0
