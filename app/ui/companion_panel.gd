extends Node3D

## The companion's chat panel (docs/companion.md, "The panel"): a themed panel in the world beside the film's screen,
## where the conversation stacks up: each remark, each thing the viewer said (as heard), each reply (with the sources
## of a lookup under it), the lookup notes and the notices, newest at the bottom. It is the companion's display when
## [companion] display = "panel" (the default); "toasts" is ui/companion_toast.gd as before, which also stands in while
## the picture is all around (180 / 360: no screen edge to sit by) or the screen is not shown.
##
## Where: fixed to the screen, not to the head. Its right edge GAP_SHARE of the picture's width from the picture's
## left edge, as tall as the picture, WIDTH_SHARE of its width, in the screen's plane and facing the same way; on a
## curved screen it carries on along the curve's tangent at the left edge. Placed again every frame it shows (a few
## multiplications; the screen also moves without a signal: the auto crop's growth, a pose override, a recentre).
## Text size is set by angle from the head, not by metres: the texture has PX_PER_DEGREE pixels a degree (the toast's
## density), so the theme's body text is about as tall in the view as the toast's, at 0.6 m or 15 m. Flowed again
## when the head's distance changes by more than REFLOW_CHANGE or the picture's size by more than RESIZE_CHANGE.
## Too narrow for MIN_CHARS characters a line: wider, up to MAX_WIDTH_SHARE, then smaller text, down to MIN_TEXT_SCALE
## of the toast's (both reported by metrics()).
##
## Seen: no depth test, render priority 11 (the toast's; under the pane's 12), because rooms put things in front of
## the screen's surround: a telly's cabinet and a car's dashboard stand nearer than the picture's plane, and would hide
## a panel in that plane (docs/companion.md). Not on the film layer's front bit: it is beside the picture, never
## between the eyes and it, so the layers over the film neither draw it nor cut it.
##
## Using it: a laser target (ui_layer.gd point_hit(), the toast's way, marked "companion"). The stick scrolls it while
## the laser is on it; Good one and Shush show only on the remark the laser is over (their space is kept on every
## remark, so nothing moves under the laser); Hide in the header; New in the header while newer items wait below.
## No controller button is remapped and nothing reacts to gaze (docs/dev/surfaces-design.md).
##
##   panel.add_item({id, kind, text, seconds, sources?}, film_seconds)   kind: remark | reply | transcript |
##       lookup_pending | notice. Stays until clear() (a new programme) or MAX_ITEMS newer ones.
##   panel.clear(), panel.set_listening(on), panel.items (Array of {id, kind, text, at, sources, feedback})
##   panel.active             the companion wants it shown (set every frame); shown while also can_show()
##   panel.can_show() -> bool a flat picture is on the screen
##   panel.is_showing(), panel.is_new(id), panel.at_bottom(), panel.unseen (items arrived while scrolled up)
##   panel.ray_hit(origin, dir) -> {distance, point} or {}; panel.contains(point); panel.click(point) -> action or ""
##       ("good", "shush", "hide", "bottom"); panel.hover(point or null); panel.scroll_stick(axis, delta) -> bool;
##       panel.scroll_by(pixels) (positive: up, towards older items)
##   panel.press(id, "good" | "shush"), panel.newest(kind := "") -> the newest item of a kind, or {}
##   panel.button_point(id, action) / panel.item_point(id) / panel.header_point(action) -> a world point (tests)
##   panel.metrics() -> {width_share, text_scale, px_per_degree, chars, distance, size_m, viewport}
##   panel.set_gate(text, actions)   the getting-ready line under the header (docs/companion-prepare.md): its text and
##       its buttons ("start" Start, "skip" Skip, in that order; [] for none); set_gate("", []) takes it away.
##       panel.gate_shown(), panel.gate_point(action) -> a world point (tests); click() returns "start" or "skip"
##   signal feedback(id, kind)   "good" | "shush"
##   signal hide_requested       the viewer's Hide
##   signal gate_pressed(action) "start" | "skip"
## The text shows as given: the companion's words, or a notice the caller translated (docs/i18n.md).

const PaneStyle := preload("res://ui/pane_style.gd")
const W := preload("res://ui/pane_widgets.gd")
const Pane := preload("res://ui/pane.gd")
const CompanionToast := preload("res://ui/companion_toast.gd")

signal feedback(id: String, kind: String)
signal hide_requested
signal gate_pressed(action: String)

## The panel's width as a share of the picture's width (the viewer's "maybe 20 %").
const WIDTH_SHARE := 0.4
## The gap between the panel's right edge and the picture's left edge, as a share of the picture's width: clear of
## the picture, near enough to read as belonging to it.
const GAP_SHARE := 0.03
## Texture pixels a degree of view, from the head: the toast's, so the theme's 15 px body text is about 0.75 degree
## tall, which read well in the headset on the toast.
## The panel's text is this much larger in angle than the toast's (the viewer: "always just a little too small",
## 2026-11-27): 15 px text is about 0.94 degree tall.
const TEXT_BOOST := 1.25
const PX_PER_DEGREE := CompanionToast.PX_PER_DEGREE / TEXT_BOOST
## The fewest average characters a line must hold to read as a conversation rather than a column of words.
const MIN_CHARS := 18
## Fewer fit: the panel widens, up to this share of the picture's width (it still leaves the picture its room)...
const MAX_WIDTH_SHARE := 0.6
## ...and if that is not enough, the text gets smaller in angle, down to this much of the toast's (0.6 degree).
const MIN_TEXT_SCALE := 0.8
## Flowed again when the distance from the head changed by more than this share since the last flow...
const REFLOW_CHANGE := 0.2
## ...or the picture's size by more than this share (the auto crop grows it in small steps).
const RESIZE_CHANGE := 0.02
## The texture's sides stay within these (a huge near screen; a tiny far one).
const MIN_VIEW_PX := 64
const MAX_VIEW_PX := 2048
## The inner margin, texture pixels: narrower than the pane's 16 px, the panel is narrow.
const PAD_PX := 10
## Between items, texture pixels.
const ITEM_GAP_PX := 10
## The viewer's lines are indented from the left and the replies from the right by this share of the text width, so
## the two sides of the conversation read apart at a glance.
const INDENT_SHARE := 0.15
## Good one / Shush / Hide / New: small buttons, label-sized text, this tall (texture pixels).
const SMALL_BUTTON_PX := 24
## Items kept for a programme; the oldest go.
const MAX_ITEMS := 300
## The stick: dead zone, curve (a light push creeps, a full one runs) and visible heights a second at full push.
const STICK_DEAD := 0.2
const STICK_CURVE := 1.6
const STICK_PAGES_PER_SECOND := 1.5
## This near the end (texture pixels) counts as at the bottom.
const BOTTOM_SLACK_PX := 4
## The newest item is marked new for the seconds its toast would have lasted: at least this...
const MIN_NEW_SECONDS := CompanionToast.MIN_SECONDS
## A new item washes the whole panel with the accent for a moment, to catch the corner of the eye while the viewer
## watches the film (the viewer's word, 2026-11-27: "gentle ... nothing too much"): this strong at its start,
## fading to nothing (ease-out) over this long. Not for what the viewer said themselves.
const FLASH_ALPHA := 0.22
const FLASH_SECONDS := 1.1
## ...and a reply as long as its toast stayed.
const REPLY_NEW_SECONDS := CompanionToast.REPLY_SECONDS

## The camera (main.camera): the distance the text size is set by.
var head: Node3D
## The film's screen (main.screen: global_transform, get_flat_size(), curve_radius, is_shown()).
var screen: Node3D
## Returns true while the picture is all around (180 / 360).
var spherical: Callable
## The companion wants it shown (see the header).
var active := false
var items: Array[Dictionary] = []
var _flash: ColorRect
## Seconds of the flash left (0: none).
var flash_left := 0.0
## Newer items arrived while the viewer was scrolled up.
var unseen := false
var viewport: SubViewport
var size_m := Vector2(0.4, 0.8)

var _root: PanelContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _empty: Label
var _listening: Label
var _new_button: Button
var _hide_button: Button
var _gate: VBoxContainer
var _gate_label: Label
var _gate_buttons := {}
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _opacity := 0.0
var _share := WIDTH_SHARE
var _text_scale := 1.0
var _density := PX_PER_DEGREE
var _char_px := 7.0
var _flowed_distance := -1.0
var _flowed_size := Vector2.ZERO
var _follow := true
var _pos := 0.0
var _hover_id := ""
var _hover_button: Button
var _dirty := 2


func _ready() -> void:
	top_level = true
	viewport = SubViewport.new()
	viewport.name = "PanelViewport"
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	_root = PanelContainer.new()
	_root.theme = PaneStyle.theme()
	_root.theme_type_variation = &"PaneRoot"
	var sb := PaneStyle.theme().get_stylebox(&"panel", &"PaneRoot")
	if sb != null:
		sb = sb.duplicate()
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			sb.set_content_margin(side, PAD_PX)
		_root.add_theme_stylebox_override(&"panel", sb)
	viewport.add_child(_root)
	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(PaneStyle.color(&"accent"), 0.0)
	_flash.visible = false
	viewport.add_child(_flash)
	var box := W.vbox()
	_root.add_child(box)
	_new_button = _small_button("New", "bottom")
	_new_button.visible = false
	_hide_button = _small_button("Hide", "hide")
	var title := W.caps("Companion")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(W.hbox([title, _new_button, _hide_button]))
	# The getting-ready line (set_gate): the text, then Start and Skip, ordinary-sized buttons.
	_gate = VBoxContainer.new()
	_gate.add_theme_constant_override("separation", 4)
	_gate_label = _wrapped(W.label("", &""))
	W.content(_gate_label)
	_gate.add_child(_gate_label)
	var gate_row := HFlowContainer.new()
	gate_row.add_theme_constant_override("h_separation", PaneStyle.constant(&"gap"))
	for a: String in ["start", "skip"]:
		var b: Button = W.button("Start" if a == "start" else "Skip", func() -> void: pass)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_meta(&"action", a)
		b.visible = false
		gate_row.add_child(b)
		_gate_buttons[a] = b
	_gate.add_child(gate_row)
	_gate.visible = false
	box.add_child(_gate)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", ITEM_GAP_PX)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_empty = _wrapped(W.label("Remarks and replies show here.", &"MutedLabel"))
	_list.add_child(_empty)
	_listening = _wrapped(W.label("Listening...", &"MutedLabel"))
	_listening.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_listening.visible = false
	_list.add_child(_listening)
	var font := PaneStyle.theme().default_font
	var fsize := PaneStyle.theme().default_font_size
	if font != null and fsize > 0:
		var measure := "the quick brown fox jumps over the lazy dog "
		_char_px = font.get_string_size(measure, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x / measure.length()
	_mat = ShaderMaterial.new()
	var shader := Shader.new()
	# No depth test: a telly's cabinet and a car's dashboard stand nearer than the screen's plane (see the header).
	shader.code = Pane.PANE_SHADER.replace("depth_draw_opaque", "depth_draw_never, depth_test_disabled")
	_mat.shader = shader
	_mat.set_shader_parameter("tex", viewport.get_texture())
	_mat.set_shader_parameter("opacity", 0.0)
	# The toast's: above what is drawn at the screen without a depth test (up to 11), under the pane (12).
	_mat.render_priority = 11
	_mesh = MeshInstance3D.new()
	_mesh.name = "PanelQuad"
	_mesh.mesh = QuadMesh.new()
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	visible = false


func _small_button(text: String, action: String) -> Button:
	var b: Button = W.button(text, func() -> void: pass)
	b.custom_minimum_size = Vector2(0, SMALL_BUTTON_PX)
	b.add_theme_font_size_override(&"font_size", PaneStyle.font_size(&"label"))
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.set_meta(&"action", action)
	return b


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(1, 0)
	return l


# --- Items -----------------------------------------------------------------------------------------------------------

## Adds one item at the bottom (see the header). A transcript ends the listening line.
func add_item(item: Dictionary, film_s: float) -> void:
	var kind := str(item.get("kind", "notice"))
	var seconds := maxf(float(item.get("seconds", MIN_NEW_SECONDS)), MIN_NEW_SECONDS)
	var rec := {"id": str(item.get("id", "")), "kind": kind, "text": str(item.get("text", "")), "at": film_s,
		"sources": (item.get("sources", []) as Array).duplicate(), "feedback": "",
		"new_until": Time.get_ticks_msec() + int(1000.0 * (REPLY_NEW_SECONDS if kind == "reply" else seconds))}
	for old: Dictionary in items:
		old["new_until"] = 0
	rec["node"] = _build(rec)
	items.append(rec)
	_list.add_child(rec["node"])
	if kind == "transcript":
		_listening.visible = false
	_list.move_child(_listening, -1)
	_empty.visible = false
	while items.size() > MAX_ITEMS:
		var gone: Dictionary = items.pop_front()
		(gone["node"] as Node).queue_free()
		if str(gone["id"]) == _hover_id:
			_hover_id = ""
	if not _follow:
		unseen = true
		_new_button.visible = true
	_mark_new()
	if kind != "transcript":
		flash_left = FLASH_SECONDS
	_dirty = 2


## A new programme: a new list.
func clear() -> void:
	for rec: Dictionary in items:
		(rec["node"] as Node).queue_free()
	items.clear()
	_hover_id = ""
	_hover_button = null
	_listening.visible = false
	_empty.visible = true
	_follow = true
	_pos = 0.0
	unseen = false
	_new_button.visible = false
	_dirty = 2


## The quiet "listening" line at the bottom while the viewer holds B; a transcript replaces it.
func set_listening(on: bool) -> void:
	if _listening.visible == on:
		return
	_listening.visible = on
	_list.move_child(_listening, -1)
	_dirty = 2


func is_new(id: String) -> bool:
	for rec: Dictionary in items:
		if str(rec["id"]) == id:
			return int(rec["new_until"]) > Time.get_ticks_msec()
	return false


## Builds an item's controls. Remarks: the time, then the text, plain; Good one and Shush below, shown only under the
## laser. The viewer's lines: indented from the left, right-aligned, on the toast's fill, "You" by the time. Replies:
## indented from the right, on a card, the sources under them. Lookup notes and notices: muted.
func _build(rec: Dictionary) -> Control:
	var kind := str(rec["kind"])
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var clock := W.clock(float(rec["at"]))
	var time := W.caps(tr("You") + "  ·  " + clock if kind == "transcript" else clock)
	W.content(time)
	rec["time"] = time
	box.add_child(time)
	var text := _wrapped(W.label(str(rec["text"]), &"MutedLabel" if kind in ["lookup_pending", "notice"] else &""))
	W.content(text)
	match kind:
		"transcript":
			time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var bubble := PanelContainer.new()
			bubble.theme_type_variation = &"ToastPanel"
			bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bubble.add_child(text)
			box.add_child(_indented(bubble, true))
		"reply":
			var card := PanelContainer.new()
			card.theme_type_variation = &"CardPanel"
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var inner := VBoxContainer.new()
			inner.add_theme_constant_override("separation", 4)
			inner.add_child(text)
			if not (rec["sources"] as Array).is_empty():
				var src := _wrapped(W.label(tr("Sources: %s") % "; ".join(PackedStringArray(rec["sources"])),
						&"MutedLabel"))
				W.content(src)
				src.add_theme_font_size_override(&"font_size", PaneStyle.font_size(&"label"))
				inner.add_child(src)
			card.add_child(inner)
			box.add_child(_indented(card, false))
		_:
			box.add_child(text)
	if kind == "remark":
		var good := _small_button("Good one", "good")
		var shush := _small_button("Shush", "shush")
		good.toggle_mode = true
		shush.toggle_mode = true
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", PaneStyle.constant(&"gap"))
		row.add_child(good)
		row.add_child(shush)
		# Kept in the layout and hidden by its alpha: showing the buttons moves nothing under the laser.
		row.modulate.a = 0.0
		box.add_child(row)
		rec["buttons"] = {"good": good, "shush": shush}
		rec["row"] = row
	return box


func _indented(c: Control, from_left: bool) -> HBoxContainer:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(maxf(viewport.size.x - 2 * PAD_PX, 0) * INDENT_SHARE, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	if from_left:
		row.add_child(gap)
		row.add_child(c)
	else:
		row.add_child(c)
		row.add_child(gap)
	row.set_meta(&"indent", gap)
	return row


## The time of the newest item in the accent while it is new; the rest in the caps' own muted.
func _mark_new() -> void:
	var now := Time.get_ticks_msec()
	for rec: Dictionary in items:
		var l: Label = rec["time"]
		var on := int(rec["new_until"]) > now
		if on != l.has_theme_color_override(&"font_color"):
			if on:
				l.add_theme_color_override(&"font_color", PaneStyle.color(&"accent"))
			else:
				l.remove_theme_color_override(&"font_color")
			_dirty = 2


# --- Showing and placing -----------------------------------------------------------------------------------------------

func can_show() -> bool:
	if screen == null or not is_instance_valid(screen) or (spherical.is_valid() and bool(spherical.call())):
		return false
	if screen.has_method("is_shown") and not bool(screen.call("is_shown")):
		return false
	var flat: Vector2 = screen.call("get_flat_size") if screen.has_method("get_flat_size") else Vector2.ZERO
	return flat.x > 0.0 and flat.y > 0.0


func is_showing() -> bool:
	return visible and active


func _process(delta: float) -> void:
	# The flash runs down whether or not the panel shows: none is left over for when it next does.
	if flash_left > 0.0:
		flash_left = maxf(flash_left - delta, 0.0)
		var k := flash_left / FLASH_SECONDS
		_flash.color = Color(PaneStyle.color(&"accent"), FLASH_ALPHA * k * k)
		_flash.visible = flash_left > 0.0
		_dirty = maxi(_dirty, 1)
	var want := active and can_show()
	if want:
		visible = true
		place()
	var step := delta / maxf(PaneStyle.constant(&"fade_ms") / 1000.0, 0.001)
	var was := _opacity
	_opacity = move_toward(_opacity, 1.0 if want else 0.0, step)
	if _opacity != was:
		_mat.set_shader_parameter("opacity", _opacity)
	if not want and _opacity <= 0.0:
		visible = false
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_mark_new()
	_keep_bottom()
	if _dirty > 0:
		_dirty -= 1
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Puts it beside the picture (see the header), and flows it again when the view of it changed enough.
func place() -> void:
	var pic: Vector2 = screen.call("get_flat_size")
	var d := _distance(_transform(pic, _share))
	if _flowed_distance < 0.0 or absf(d - _flowed_distance) > _flowed_distance * REFLOW_CHANGE \
			or absf(pic.x - _flowed_size.x) > _flowed_size.x * RESIZE_CHANGE \
			or absf(pic.y - _flowed_size.y) > _flowed_size.y * RESIZE_CHANGE:
		_flow(pic)
	global_transform = _transform(pic, _share)


func _distance(t: Transform3D) -> float:
	var eye := head.global_position if head != null and is_instance_valid(head) else Vector3.ZERO
	return maxf(eye.distance_to(t.origin), 0.05)


## The panel's transform for a picture of `pic` and a width of `share` of it: beside the left edge, in the plane (or
## along the curve's tangent there), facing as the screen faces.
func _transform(pic: Vector2, share: float) -> Transform3D:
	var w := pic.x * share
	var gap := pic.x * GAP_SHARE
	var r: Variant = screen.get("curve_radius")
	var radius := float(r) if r != null else 0.0
	var local := Transform3D(Basis(), Vector3(-(pic.x * 0.5 + gap + w * 0.5), 0.0, 0.0))
	if radius > 0.0:
		var phi := pic.x * 0.5 / radius
		var edge := Vector3(-radius * sin(phi), 0.0, radius * (1.0 - cos(phi)))
		var left := Vector3(-cos(phi), 0.0, sin(phi))
		var basis := Basis(Vector3(cos(phi), 0.0, -sin(phi)), Vector3.UP, Vector3(sin(phi), 0.0, cos(phi)))
		local = Transform3D(basis, edge + left * (gap + w * 0.5))
	var g := screen.global_transform
	return Transform3D(g.basis.orthonormalized(), g.origin) * local


## Sizes the texture by angle (see the header) and the quad to the panel.
func _flow(pic: Vector2) -> void:
	_share = WIDTH_SHARE
	_text_scale = 1.0
	var d := _distance(_transform(pic, _share))
	var tall_deg := rad_to_deg(2.0 * atan(pic.y * 0.5 / d))
	var vh := clampf(tall_deg * PX_PER_DEGREE, MIN_VIEW_PX, MAX_VIEW_PX)
	# (A pixel over, so the count of whole characters that fit is not one short by rounding.)
	var need := MIN_CHARS * _char_px + 2.0 * PAD_PX + 1.0
	var vw := vh * pic.x * _share / pic.y
	if vw < need:
		_share = minf(MAX_WIDTH_SHARE, need * pic.y / (vh * pic.x))
		vw = vh * pic.x * _share / pic.y
	if vw < need:
		# Smaller text in angle: more texture pixels over the same panel.
		_text_scale = maxf(MIN_TEXT_SCALE, vw / need)
		vh = minf(vh / _text_scale, MAX_VIEW_PX)
		vw = vh * pic.x * _share / pic.y
	_density = vh / tall_deg if tall_deg > 0.0 else PX_PER_DEGREE
	var size := Vector2i(clampi(roundi(vw), MIN_VIEW_PX, MAX_VIEW_PX), roundi(vh))
	viewport.size = size
	_root.position = Vector2.ZERO
	_root.size = Vector2(size)
	size_m = Vector2(pic.x * _share, pic.y)
	(_mesh.mesh as QuadMesh).size = size_m
	for rec: Dictionary in items:
		_reindent(rec["node"])
	_flowed_distance = _distance(_transform(pic, _share))
	_flowed_size = pic
	_dirty = 2


func _reindent(n: Node) -> void:
	if n.has_meta(&"indent"):
		(n.get_meta(&"indent") as Control).custom_minimum_size.x = maxf(viewport.size.x - 2 * PAD_PX, 0) * INDENT_SHARE
	for c in n.get_children():
		_reindent(c)


## {width_share, text_scale, px_per_degree, chars, distance, size_m, viewport}: what the last flow chose.
func metrics() -> Dictionary:
	return {"width_share": _share, "text_scale": _text_scale, "px_per_degree": _density,
		"chars": int(floor((viewport.size.x - 2.0 * PAD_PX) / _char_px)), "distance": _flowed_distance,
		"size_m": size_m, "viewport": viewport.size, "line_degrees": PaneStyle.theme().default_font_size / _density}


# --- Scrolling -------------------------------------------------------------------------------------------------------

func _bottom() -> float:
	var bar := _scroll.get_v_scroll_bar()
	return maxf(bar.max_value - bar.page, 0.0)


func at_bottom() -> bool:
	return _scroll.scroll_vertical >= _bottom() - BOTTOM_SLACK_PX


## The view stays at the bottom while following (the list grows a frame after an item comes: the layout).
func _keep_bottom() -> void:
	if not _follow:
		return
	var b := _bottom()
	if absf(_scroll.scroll_vertical - b) > 0.5:
		_scroll.scroll_vertical = ceili(b)
		_dirty = 2
	_pos = _scroll.scroll_vertical


## Positive: up (towards older items). Reaching the bottom follows again and clears New.
func scroll_by(pixels: float) -> void:
	if absf(_pos - _scroll.scroll_vertical) > 1.0:
		_pos = _scroll.scroll_vertical
	_pos = clampf(_pos - pixels, 0.0, _bottom())
	_scroll.scroll_vertical = roundi(_pos)
	_follow = _pos >= _bottom() - BOTTOM_SLACK_PX
	if _follow:
		unseen = false
		_new_button.visible = false
	_dirty = 2


## The stick while the laser is on the panel: up scrolls up. True: taken.
func scroll_stick(axis: float, delta: float) -> bool:
	if not is_showing():
		return false
	var push := clampf((absf(axis) - STICK_DEAD) / (1.0 - STICK_DEAD), 0.0, 1.0)
	if push > 0.0:
		scroll_by(signf(axis) * pow(push, STICK_CURVE) * STICK_PAGES_PER_SECOND * _scroll.size.y * delta)
	return true


func _to_bottom() -> void:
	_follow = true
	unseen = false
	_new_button.visible = false
	_keep_bottom()
	_dirty = 2


# --- The laser ---------------------------------------------------------------------------------------------------------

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


## Whether a world point (a ray_hit point) lies on the panel.
func contains(point: Vector3) -> bool:
	if not is_showing():
		return false
	var p := global_transform.affine_inverse() * point
	return absf(p.z) < 0.01 and absf(p.x) <= size_m.x * 0.5 + 1e-4 and absf(p.y) <= size_m.y * 0.5 + 1e-4


func _pixel(point: Vector3) -> Vector2:
	var p := global_transform.affine_inverse() * point
	return Vector2((p.x / size_m.x + 0.5) * viewport.size.x, (0.5 - p.y / size_m.y) * viewport.size.y)


func _world(px: Vector2) -> Vector3:
	return global_transform * Vector3((px.x / viewport.size.x - 0.5) * size_m.x, (0.5 - px.y / viewport.size.y) * size_m.y,
			0.0)


func _item_at(px: Vector2) -> Dictionary:
	if not _scroll.get_global_rect().has_point(px):
		return {}
	for rec: Dictionary in items:
		if (rec["node"] as Control).get_global_rect().has_point(px):
			return rec
	return {}


func _button_at(px: Vector2) -> Button:
	for b: Button in [_new_button, _hide_button]:
		if b.visible and b.get_global_rect().grow(4.0).has_point(px):
			return b
	if _gate.visible:
		for b: Button in _gate_buttons.values():
			if b.visible and b.get_global_rect().grow(4.0).has_point(px):
				return b
	var rec := _item_at(px)
	if rec.has("buttons") and str(rec["id"]) == _hover_id:
		for b: Button in (rec["buttons"] as Dictionary).values():
			if b.get_global_rect().grow(2.0).has_point(px):
				return b
	return null


## The laser over the panel (a ray_hit point), or null when it left: the remark under it shows its buttons, and the
## button under it its hover look.
func hover(point: Variant) -> void:
	var px := _pixel(point) if point is Vector3 and is_showing() else Vector2(-1.0, -1.0)
	var rec := _item_at(px) if point is Vector3 else {}
	var id := str(rec.get("id", "")) if rec.has("buttons") else ""
	if id != _hover_id:
		for r: Dictionary in items:
			if r.has("row"):
				(r["row"] as Control).modulate.a = 1.0 if str(r["id"]) == id else 0.0
		_hover_id = id
		_dirty = 2
	var b := _button_at(px) if point is Vector3 else null
	if b != _hover_button:
		if _hover_button != null and is_instance_valid(_hover_button):
			_hover_button.remove_theme_stylebox_override(&"normal")
		if b != null:
			b.add_theme_stylebox_override(&"normal", b.get_theme_stylebox(&"hover"))
		_hover_button = b
		_dirty = 2


## The trigger on the panel at `point`: the button there ("good", "shush", "hide", "bottom"), or "".
func click(point: Vector3) -> String:
	if not is_showing():
		return ""
	var px := _pixel(point)
	# The trigger can come before the hover of this frame: the item under it is the pointed one.
	var rec := _item_at(px)
	if rec.has("buttons") and str(rec["id"]) != _hover_id:
		hover(point)
	var b := _button_at(px)
	if b == null:
		return ""
	var action := str(b.get_meta(&"action"))
	match action:
		"hide":
			hide_requested.emit()
		"start", "skip":
			gate_pressed.emit(action)
		"bottom":
			_to_bottom()
		"good", "shush":
			press(str(rec["id"]), action)
	_dirty = 2
	return action


## Good one or Shush on a remark, as the trigger on its button does (and companion_feedback on the newest).
func press(id: String, kind: String) -> void:
	for rec: Dictionary in items:
		if str(rec["id"]) == id and rec.has("buttons"):
			rec["feedback"] = kind
			for k: String in (rec["buttons"] as Dictionary):
				((rec["buttons"] as Dictionary)[k] as Button).set_pressed_no_signal(k == kind)
			feedback.emit(id, kind)
			_dirty = 2
			return


## The newest item of a kind (or of any kind for ""), or {}.
func newest(kind := "") -> Dictionary:
	for i in range(items.size() - 1, -1, -1):
		if kind == "" or str(items[i]["kind"]) == kind:
			return items[i]
	return {}


## A world point on an item's button ("good", "shush"), or null.
func button_point(id: String, action: String) -> Variant:
	for rec: Dictionary in items:
		if str(rec["id"]) == id and rec.has("buttons"):
			var b: Button = (rec["buttons"] as Dictionary).get(action)
			return _world(b.get_global_rect().get_center()) if b != null else null
	return null


## A world point in the middle of an item's text, or null.
func item_point(id: String) -> Variant:
	for rec: Dictionary in items:
		if str(rec["id"]) == id:
			return _world((rec["node"] as Control).get_global_rect().get_center())
	return null


## The getting-ready line: its text (the caller translated it) and its buttons, in the order Start, Skip.
func set_gate(text: String, actions: Array) -> void:
	var on := text != ""
	var sig := "%s|%s" % [text, actions]
	if _gate.get_meta(&"sig", "") == sig:
		return
	_gate.set_meta(&"sig", sig)
	_gate.visible = on
	_gate_label.text = text
	for a: String in _gate_buttons:
		(_gate_buttons[a] as Button).visible = on and a in actions
	_dirty = 2


func gate_shown() -> bool:
	return _gate.visible


## A world point on a getting-ready button ("start", "skip"), or null when it is not shown.
func gate_point(action: String) -> Variant:
	var b: Button = _gate_buttons.get(action)
	if b == null or not b.visible or not _gate.visible:
		return null
	return _world(b.get_global_rect().get_center())


## A world point on a header button ("hide", "bottom"), or null when it is not shown.
func header_point(action: String) -> Variant:
	for b: Button in [_new_button, _hide_button]:
		if b.visible and str(b.get_meta(&"action")) == action:
			return _world(b.get_global_rect().get_center())
	return null


## The language changed: the "You" by the viewer's lines is built again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for rec: Dictionary in items:
			if str(rec["kind"]) == "transcript":
				(rec["time"] as Label).text = tr("You") + "  ·  " + W.clock(float(rec["at"]))
