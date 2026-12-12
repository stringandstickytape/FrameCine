extends Node

## Picture controls (ideas #27): brightness, contrast, saturation, gamma, a dark-scene lift, a light sharpen (#90,
## off by default) and Smooth banding (deband, on at 0.5; video_common.gdshaderinc), applied in video.gdshader (pc_* uniforms, skipped entirely at the defaults), remembered per
## environment: a dark cinema and the void want different settings.
##
##   values                  {brightness, contrast, saturation, gamma, lift, sharpen, deband} in effect
##   RANGES                  name -> [min, max, default, step] for the pane's sliders
##   set_value(name, v)      clamped, applied, saved for the current environment
##   reset()                 this environment back to the defaults
##   signal changed(values)
## Settings: [picture_<environment id>] brightness, contrast, saturation, gamma, lift, sharpen, deband (only values
## that differ from the default are stored); [picture] steady_detail (false: the footprint filter off; on by default).
##   steady, set_steady(on)    the footprint filter (video_common.gdshaderinc footprint_taps 3, or 1 off)
##   set_banding(on)           Smooth banding on (back to its value before, or the default) or off (0)
##   set_comparing(on)         bypass picture processing until release, without editing any setting

signal changed(values: Dictionary)

const RANGES := {
	"brightness": [-0.3, 0.3, 0.0, 0.01],
	"contrast": [0.5, 1.5, 1.0, 0.02],
	"saturation": [0.0, 2.0, 1.0, 0.05],
	"gamma": [0.6, 1.6, 1.0, 0.02],
	"lift": [0.0, 0.25, 0.0, 0.01],
	# Light sharpen (ideas #90): off by default.
	"sharpen": [0.0, 1.0, 0.0, 0.05],
	# Smooth banding: the deband's strength (8-bit sources), on at half by default.
	"deband": [0.0, 1.0, 0.5, 0.05],
}
## Applied whatever the others are: not part of the pc_enabled block.
const ALWAYS := ["deband"]

var main: Node3D
var values := {}
var _env := ""
## The footprint filter on (Steady detail); the deband's value before it was turned off.
var steady := true
var comparing := false
var _banding_was := -1.0


func _ready() -> void:
	main.environment_changed.connect(func(id: String, _l: float) -> void: load_for(id))
	main.file_opened.connect(func(_path: String) -> void: set_comparing(false))
	main.player.connecting.connect(func(_path: String) -> void: set_comparing(false))
	steady = bool(main.settings.get_value("picture", "steady_detail", true))
	load_for(main.env_id)


## The screen and the film layer share this switch. Leave every live uniform
## alone so changes made during a hold are visible as soon as it ends.
func set_comparing(on: bool) -> void:
	if on == comparing or (on and (not main.player.has_source() or main.player.source.is_placeholder)):
		return
	comparing = on
	main.screen.material.set_shader_parameter("show_original", on)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		set_comparing(false)


func set_steady(on: bool) -> void:
	steady = on
	main.settings.set_value("picture", "steady_detail", null if on else false)
	_apply()


func set_banding(on: bool) -> void:
	var now := float(values.get("deband", 0.0))
	if on == (now > 0.0):
		return
	if on:
		set_value("deband", _banding_was if _banding_was > 0.0 else float(RANGES["deband"][2]))
	else:
		_banding_was = now
		set_value("deband", 0.0)


static func defaults() -> Dictionary:
	var d := {}
	for k: String in RANGES:
		d[k] = RANGES[k][2]
	return d


func load_for(env_id: String) -> void:
	_env = env_id
	values = defaults()
	for k: String in RANGES:
		values[k] = clampf(float(main.settings.get_value(_section(), k, RANGES[k][2])), RANGES[k][0], RANGES[k][1])
	_apply()


func set_value(key: String, v: float) -> void:
	if not RANGES.has(key):
		push_warning("Picture controls: no '%s'" % key)
		return
	var r: Array = RANGES[key]
	v = clampf(snappedf(v, 0.001), r[0], r[1])
	values[key] = v
	main.settings.set_value(_section(), key, null if is_equal_approx(v, r[2]) else v)
	_apply()


func reset() -> void:
	for k: String in RANGES:
		main.settings.set_value(_section(), k, null)
	load_for(_env)


func is_default() -> bool:
	for k: String in RANGES:
		if k in ALWAYS:
			continue
		if not is_equal_approx(float(values[k]), float(RANGES[k][2])):
			return false
	return true


func _section() -> String:
	return "picture_" + _env


func _apply() -> void:
	var m: ShaderMaterial = main.screen.material
	m.set_shader_parameter("pc_enabled", not is_default())
	for k: String in RANGES:
		m.set_shader_parameter("pc_" + k, values[k])
	m.set_shader_parameter("footprint_taps", 3 if steady else 1)
	changed.emit(values)
