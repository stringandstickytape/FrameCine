extends Node3D

## The companion's toast (design 3; docs/companion.md, "In the player"): a small themed text panel in the world at the
## edge of the view. NOT head-locked: placed once when a toast appears, below and to one side of where the viewer is
## looking, moved further out when it would cover the screen's picture, and left there until it goes. One toast at a
## time (the session's scheduler keeps it so); a new one replaces the old and is placed afresh.
##
## Text wraps at about MEASURE_CHARS characters, MAX_LINES lines a page; a longer toast pages with a "More" button
## (Label.lines_skipped: simpler than a scroll, and the laser and the trigger are all it needs). It fades in and out
## (the theme's fade_ms). It is a laser target (ui_layer.gd point_hit(), the way the watch-along card is): the
## trigger on a button presses it, anywhere else on the panel does nothing. Buttons: Good one and Shush on remarks
## only, More on a long one, Dismiss always. No controller button is remapped and nothing reacts to gaze: explicit
## selection only (docs/dev/surfaces-design.md).
##
##   toast.show_toast({id, kind, text, seconds, stays?})   kind: remark | reply | transcript | lookup_pending | notice;
##                               stays (the closing piece after a programme): no time limit
##   toast.hide_toast(id)        fades out if that toast is showing (a reply ignores it: it stays until dismissed,
##                               the next toast, or REPLY_SECONDS)
##   toast.ray_hit(origin, dir) -> {distance, point} or {}; toast.click(point) -> the button's action or ""
##   toast.button_point(action) -> a world point on that button (tests), toast.is_showing(), toast.current
##   signal feedback(id, kind)   "good" | "shush"
##   signal dismissed(id)        the viewer's Dismiss (or Shush, which dismisses too)
## The text shows as given: the companion's words, or a notice the caller translated (docs/i18n.md).

const PaneStyle := preload("res://ui/pane_style.gd")
const W := preload("res://ui/pane_widgets.gd")
const Pane := preload("res://ui/pane.gd")

signal feedback(id: String, kind: String)
signal dismissed(id: String)

## Characters a line, for a comfortable measure (the width is this many average letters of the theme's font).
const MEASURE_CHARS := 38
## Lines a page; more pages behind "More".
const MAX_LINES := 12
## Metres from the head. Near enough to read without the room's walls getting in front (the watch-along card keeps to
## 2 m for that), far enough not to feel in the face. A best estimate: check in the headset.
const DISTANCE := 1.0
## Texture pixels a degree of view: the watch-along card's (480 px over 24 degrees, its 15 px text about 0.75 degree
## tall, readable in the headset).
const PX_PER_DEGREE := 20.0
## Where it goes from where the viewer looks: this far to the side (to the centre of the panel) and this far down.
const SIDE_DEGREES := 24.0
const DOWN_DEGREES := 16.0
## Moved further out by this step, up to this far, while it would cover the screen's picture.
const STEP_DEGREES := 4.0
const MAX_SIDE_DEGREES := 75.0
## 1: to the right of the gaze; -1: to the left.
const SIDE := 1.0
## A reply stays until it is dismissed or the next toast comes, but no longer than this.
const REPLY_SECONDS := 120.0
## The least a toast stays (the scheduler's seconds are longer for long text).
const MIN_SECONDS := 4.0

## The camera to place it by (main.camera).
var head: Node3D
## The film's screen (main.screen: global_transform and get_flat_size()), or null: not checked.
var screen: Node3D
## Returns true while the picture is all around (180 / 360): nothing to keep clear of then.
var spherical: Callable
var current := {}
var size_m := Vector2(0.4, 0.2)
var viewport: SubViewport
var _root: PanelContainer
var _text: Label
var _buttons: HBoxContainer
var _more: Button
var _good: Button
var _shush: Button
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _width_px := 440
var _left := 0.0
var _opacity := 0.0
var _target := 0.0


func _ready() -> void:
	top_level = true
	viewport = SubViewport.new()
	viewport.name = "ToastViewport"
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	_root = PanelContainer.new()
	_root.theme = PaneStyle.theme()
	_root.theme_type_variation = &"PaneRoot"
	viewport.add_child(_root)
	var box := W.vbox()
	_root.add_child(box)
	_text = W.label("")
	W.content(_text)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.max_lines_visible = MAX_LINES
	box.add_child(_text)
	_good = _button("Good one", "good")
	_shush = _button("Shush", "shush")
	_more = _button("More", "more")
	_buttons = W.hbox([_good, _shush, _more, _button("Dismiss", "dismiss")])
	box.add_child(_buttons)
	var font := _text.get_theme_font(&"font")
	var fsize := _text.get_theme_font_size(&"font_size")
	var measure := "the quick brown fox jumps over the lazy dog ".repeat(2).left(MEASURE_CHARS)
	if font != null:
		_width_px = int(font.get_string_size(measure, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x) \
				+ 2 * PaneStyle.constant(&"pad")
	_width_px = clampi(_width_px, 300, 900)
	_root.custom_minimum_size = Vector2(_width_px, 0)
	_text.custom_minimum_size = Vector2(_width_px - 2 * PaneStyle.constant(&"pad"), 0)
	viewport.size = Vector2i(_width_px, 120)
	_mat = ShaderMaterial.new()
	var shader := Shader.new()
	# No depth test: in a small room (a car) the walls are nearer than the toast and hid it (the user, in the
	# headset, 2026-11-27).
	shader.code = Pane.PANE_SHADER.replace("depth_draw_opaque", "depth_draw_never, depth_test_disabled")
	_mat.shader = shader
	_mat.set_shader_parameter("tex", viewport.get_texture())
	_mat.set_shader_parameter("opacity", 0.0)
	# Above the things drawn at the screen without a depth test (priorities up to 11), under the pane.
	_mat.render_priority = 11
	_mesh = MeshInstance3D.new()
	_mesh.name = "ToastQuad"
	_mesh.mesh = QuadMesh.new()
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	visible = false


func _button(text: String, action: String) -> Button:
	var b: Button = W.button(text, func() -> void: pass)
	b.set_meta(&"action", action)
	return b


func is_showing() -> bool:
	return visible and _target > 0.0


func show_toast(toast: Dictionary) -> void:
	current = toast.duplicate()
	var kind := str(toast.get("kind", "notice"))
	_text.text = str(toast.get("text", ""))
	_text.lines_skipped = 0
	_good.visible = kind == "remark"
	_shush.visible = kind == "remark"
	_more.visible = false
	var seconds := maxf(float(toast.get("seconds", MIN_SECONDS)), MIN_SECONDS)
	_left = REPLY_SECONDS if kind == "reply" else seconds
	if bool(toast.get("stays", false)):
		# The closing piece after a programme: until it is dismissed or the next toast comes.
		_left = INF
	_target = 1.0
	visible = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fit()
	place()


func clear_now() -> void:
	visible = false
	current = {}
	_left = 0.0
	_target = 0.0
	_opacity = 0.0
	_mat.set_shader_parameter("opacity", 0.0)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func hide_toast(id: String) -> void:
	if is_showing() and str(current.get("id", "")) == id and str(current.get("kind", "")) != "reply":
		_target = 0.0


## Fits the viewport and the quad to the text's height (one page at most).
func _fit() -> void:
	_more.visible = _text.get_line_count() > MAX_LINES
	_root.size = Vector2(_width_px, 0)
	var h := clampi(int(_root.get_combined_minimum_size().y), 60, 1200)
	viewport.size = Vector2i(_width_px, h)
	_root.size = Vector2(_width_px, h)
	var deg := _width_px / PX_PER_DEGREE
	var w := 2.0 * DISTANCE * tan(deg_to_rad(deg) * 0.5)
	size_m = Vector2(w, w * float(h) / _width_px)
	(_mesh.mesh as QuadMesh).size = size_m


## Places it once, from the head as it is now: to the side of and below the gaze, further out while it would cover
## the picture.
func place() -> void:
	if head == null or not is_instance_valid(head):
		return
	var h := head.global_transform
	var look := -h.basis.z
	var yaw := atan2(look.x, -look.z)
	var pitch := asin(clampf(look.y, -1.0, 1.0))
	var check := screen != null and is_instance_valid(screen) \
			and not (spherical.is_valid() and bool(spherical.call()))
	var t := _at(h.origin, yaw, pitch, SIDE_DEGREES, DOWN_DEGREES)
	if check:
		var side := SIDE_DEGREES
		while _covers_picture(t, h.origin) and side < MAX_SIDE_DEGREES:
			side += STEP_DEGREES
			t = _at(h.origin, yaw, pitch, side, DOWN_DEGREES + (side - SIDE_DEGREES) * 0.25)
	global_transform = t


func _at(origin: Vector3, yaw: float, pitch: float, side_deg: float, down_deg: float) -> Transform3D:
	var y := yaw + deg_to_rad(side_deg) * SIDE
	var p := clampf(pitch - deg_to_rad(down_deg), deg_to_rad(-70.0), deg_to_rad(60.0))
	var dir := Vector3(sin(y) * cos(p), sin(p), -cos(y) * cos(p))
	var pos := origin + dir * DISTANCE
	var to_head := origin - pos
	to_head.y = 0.0
	var basis := Basis.looking_at(to_head, Vector3.UP, true) if to_head.length() > 0.01 else Basis()
	return Transform3D(basis, pos)


## True when any corner or the middle of the panel, seen from the head, lies over the screen's flat picture.
func _covers_picture(t: Transform3D, eye: Vector3) -> bool:
	var flat: Vector2 = screen.call("get_flat_size") if screen.has_method("get_flat_size") else Vector2.ZERO
	if flat.x <= 0.0 or flat.y <= 0.0:
		return false
	var inv := screen.global_transform.affine_inverse()
	var o := inv * eye
	for c in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2.ZERO]:
		var p := t * Vector3(c.x * size_m.x, c.y * size_m.y, 0.0)
		var d := inv.basis * (p - eye)
		if absf(d.z) < 1e-6:
			continue
		var k := -o.z / d.z
		if k <= 0.0:
			continue
		var hit := o + d * k
		if absf(hit.x) <= flat.x * 0.5 and absf(hit.y) <= flat.y * 0.5:
			return true
	return false


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		_target = 0.0
	var step := delta / maxf(PaneStyle.constant(&"fade_ms") / 1000.0, 0.001)
	_opacity = move_toward(_opacity, _target, step)
	_mat.set_shader_parameter("opacity", _opacity)
	if _opacity <= 0.0 and _target <= 0.0:
		visible = false
		current = {}
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


## The trigger on the panel at `point` (a ray_hit point): the button there, or "" (nothing happens).
func click(point: Vector3) -> String:
	if not is_showing():
		return ""
	var p := global_transform.affine_inverse() * point
	var px := Vector2((p.x / size_m.x + 0.5) * viewport.size.x, (0.5 - p.y / size_m.y) * viewport.size.y)
	for b in _buttons.get_children():
		if b is Button and (b as Button).visible and (b as Control).get_global_rect().grow(4.0).has_point(px):
			var action := str(b.get_meta(&"action"))
			press(action)
			return action
	return ""


## A button's action, as the trigger on it does.
func press(action: String) -> void:
	var id := str(current.get("id", ""))
	match action:
		"good":
			feedback.emit(id, "good")
		"shush":
			feedback.emit(id, "shush")
			_target = 0.0
			dismissed.emit(id)
		"more":
			var next := _text.lines_skipped + MAX_LINES
			_text.lines_skipped = next if next < _text.get_line_count() else 0
			_left = maxf(_left, MIN_SECONDS * 2.0)
		"dismiss":
			_target = 0.0
			dismissed.emit(id)


## A world point on a button (tests; aiming), or null when it is not shown.
func button_point(action: String) -> Variant:
	for b in _buttons.get_children():
		if b is Button and (b as Button).visible and str(b.get_meta(&"action")) == action:
			var c := (b as Control).get_global_rect().get_center()
			return global_transform * Vector3((c.x / viewport.size.x - 0.5) * size_m.x,
					(0.5 - c.y / viewport.size.y) * size_m.y, 0.0)
	return null


## {"distance", "point"} where the ray meets the panel, or {}.
func ray_hit(origin: Vector3, direction: Vector3) -> Dictionary:
	if not is_showing():
		return {}
	var inv := global_transform.affine_inverse()
	var o := inv * origin
	var dv := inv.basis * direction
	if o.z <= 0.0 or dv.z >= -1e-6:
		return {}
	var k := -o.z / dv.z
	var p := o + dv * k
	if absf(p.x) > size_m.x * 0.5 or absf(p.y) > size_m.y * 0.5:
		return {}
	var world := global_transform * p
	return {"distance": world.distance_to(origin), "point": world}
