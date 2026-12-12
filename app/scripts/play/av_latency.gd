extends Node

## The A/V offset per display refresh rate (ideas #24): the picture's delay through the display differs at 72, 90 and
## 120 Hz, so the offset found with the A/V sync card (lab://av_sync: a flash and a beep each second) is remembered
## for the rate it was set at, and put back whenever the display runs at that rate again. main.set_av_offset() (the
## Sound tab's slider) calls remember(). Legacy offsets are read until a profile has its own calibration.
##
##   refresh_rate() -> int        the display's rate now (the XR runtime's, else the screen's), 0 if unknown
##   remember(seconds)            store for the rate now
##   offset_for(rate) -> Variant  the stored offset, or null
##   rate_override                tests: a rate to use instead of the display's (0: the display's)
##   signal applied(rate, seconds)
## Settings: [audio] av_offset_<profile>_<rate> (seconds). Output changes take effect immediately.

signal applied(rate: int, seconds: float)

const CHECK_SECONDS := 2.0

var main: Node3D
var base_offset := 0.0 # Excludes the live network correction applied by PC audio.
var bass := 0.0
var treble := 0.0
var _eq: AudioEffectEQ6
var _profile := ""
var rate_override := 0
var _rate := -1
var _since := 0.0


func _ready() -> void:
	main.features.speakers.changed.connect(func(_active: bool) -> void: _check())
	_check()


func refresh_rate() -> int:
	if rate_override > 0:
		return rate_override
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized() and "display_refresh_rate" in xr:
		var r := float(xr.get("display_refresh_rate"))
		if r > 0.0:
			return roundi(r)
	var s := DisplayServer.screen_get_refresh_rate()
	return roundi(s) if s > 0.0 else 0


func offset_for(rate: int) -> Variant:
	if rate <= 0:
		return null
	for key in ["av_offset_%s_%d" % [_profile, rate], "av_offset_%d" % rate]:
		if main.settings.has_value("audio", key):
			return float(main.settings.get_value("audio", key, 0.0))
	return null


func remember(seconds: float) -> void:
	_rate = refresh_rate()
	var key := "av_offset_" + _profile
	main.settings.set_value("audio", key, seconds)
	if _rate > 0:
		main.settings.set_value("audio", key + "_%d" % _rate, seconds)
	_apply_offset(seconds)


func _apply_offset(seconds: float) -> void:
	base_offset = seconds
	main.player.av_offset = seconds
	applied.emit(_rate, seconds)


func set_bass(db: float) -> void:
	bass = clampf(db, -6.0, 6.0)
	main.settings.set_value("audio", "bass_" + _profile, bass)
	_apply_eq()


func set_treble(db: float) -> void:
	treble = clampf(db, -6.0, 6.0)
	main.settings.set_value("audio", "treble_" + _profile, treble)
	_apply_eq()


func _apply_eq() -> void:
	if is_zero_approx(bass) and is_zero_approx(treble):
		_remove_eq()
		return
	if _eq == null:
		_eq = AudioEffectEQ6.new()
		AudioServer.add_bus_effect(0, _eq)
	for i in [0, 1]:
		_eq.set_band_gain_db(i, bass)
		_eq.set_band_gain_db(5 - i, treble)


func _remove_eq() -> void:
	if _eq == null:
		return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _eq:
			AudioServer.remove_bus_effect(0, i)
			break
	_eq = null


func _exit_tree() -> void:
	_remove_eq()


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK_SECONDS:
		_since = 0.0
		_check()


func _check() -> void:
	var rate := refresh_rate()
	var profile: String = main.features.speakers.profile()
	if rate == _rate and profile == _profile:
		return
	_rate = rate
	if profile != _profile:
		_profile = profile
		var legacy := float(main.settings.get_value("audio", "volume", 1.0))
		main.volume = clampf(float(main.settings.get_value("audio", "volume_" + profile,
				minf(main.volume, legacy))), 0.0, 1.0)
		main._apply_volume()
		bass = clampf(float(main.settings.get_value("audio", "bass_" + profile, 0.0)), -6.0, 6.0)
		treble = clampf(float(main.settings.get_value("audio", "treble_" + profile, 0.0)), -6.0, 6.0)
		_apply_eq()
	var v: Variant = offset_for(rate)
	if v == null:
		v = main.settings.get_value("audio", "av_offset_" + profile, main.settings.get_value("audio", "av_offset", 0.0))
	_apply_offset(float(v))
	main.audio_settings_changed.emit()
