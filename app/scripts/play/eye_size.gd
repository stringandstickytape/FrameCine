extends Node

## A larger eye image for VR video (docs/features.md, "Sharper VR video"). The runtime recommends 1728 x 1728 for each
## eye on the Frame (vrcmd --info, 2026-12-07): about 10 pixels a degree at the centre, less than the panels show. In
## a room that is right: the film is on a layer of its own (film_layer.gd) and is not drawn into the eye image, and
## the room's cost goes up with the size. A 180 or 360 degree video is drawn into the eye image, and nothing else is
## (the room is hidden), so there a larger eye image gives a sharper film. The engine makes the eye images again when
## the multiplier changes (OpenXRInterface.render_target_size_multiplier); the picture may blink once.
##
##   mode                 "standard" (the default), "sharper" (1.5 times each way), "sharpest" (2 times)
##                        ([picture] vr_sharpness)
##   set_mode(m)
##   static scale_for(mode, spherical) -> float
##   wanted() -> float    the multiplier for the mode and for what shows now; 1.0 for a flat screen in a room
##   available() -> bool  XR, with an interface that has the multiplier; else nothing is ever set
##   applied              the multiplier set last (1.0 at the start)
##   setter               tests: called with the multiplier in place of the interface
##   signal changed(mode)

signal changed(mode: String)

const MODES := ["standard", "sharper", "sharpest"]
const SCALES := {"standard": 1.0, "sharper": 1.5, "sharpest": 2.0}

var main: Node3D
var mode := "standard"
var setter := Callable()
var applied := 1.0


func _ready() -> void:
	mode = str(main.settings.get_value("picture", "vr_sharpness", "standard"))
	if not mode in MODES:
		mode = "standard"
	main.mode_changed.connect(func(_mode: Variant, _text: String) -> void: _update())
	_update.call_deferred()
	_report.call_deferred()


func set_mode(m: String) -> void:
	mode = m if m in MODES else "standard"
	main.settings.set_value("picture", "vr_sharpness", null if mode == "standard" else mode)
	_update()
	changed.emit(mode)


func available() -> bool:
	if setter.is_valid():
		return true
	return main.use_xr and _interface() != null


static func scale_for(p_mode: String, spherical: bool) -> float:
	return float(SCALES.get(p_mode, 1.0)) if spherical else 1.0


func wanted() -> float:
	return scale_for(mode, main.mode != null and main.mode.is_spherical())


func _interface() -> XRInterface:
	var xr := XRServer.find_interface("OpenXR")
	return xr if xr != null and xr.is_initialized() and "render_target_size_multiplier" in xr else null


func _update() -> void:
	if not available():
		return
	var scale := wanted()
	if is_equal_approx(scale, applied):
		return
	applied = scale
	if setter.is_valid():
		setter.call(scale)
		return
	_interface().set("render_target_size_multiplier", scale)
	# The size the engine reports follows at once; the eye images themselves at the next frame drawn.
	get_tree().create_timer(1.0).timeout.connect(_report)


func _report() -> void:
	var xr := _interface()
	if xr != null and not setter.is_valid():
		print("Eye image: %s for each eye (%s, %.2f times the runtime's size)" % [Vector2i(xr.get_render_target_size()), mode, applied])
