extends "res://scripts/env/systems/env_system.gd"

## A map of the road a journey room drives, with the car's place on it (the owner's idea, 2026-11-28: "a
## visualisation which shows the route and marks on it including our current location"): a small lit panel in the
## cabin, north at the top. The land's relief and the lakes are drawn once from the road system's own data; the road
## is a line over them, the part driven in amber and the part ahead pale; a ringed dot is the car; the towns and
## villages along the way are named; a line under the map says how far the car has come and what is next.
##
## It asks the road system (`of`, by id) for: outline() -> PackedVector2Array (x east, z south, metres),
## road_length() -> metres, current_km(), and, where it has them, places() -> [[name, kind, metres along, metres to
## the side, x, z], ...], waters() -> [ring, ...], ground(x, z) -> metres. scripts/env/systems/hillroad.gd has all of
## them; roadway.gd the first four.
##
## The panel dims while the film plays (`dim_playing`), so it does not pull the eye from the screen.
##
## It is a window as the others are (docs/dev/surfaces-design.md; the owner, in the headset, 2026-11-29): while the
## UI is shown (X) it wears a title bar (ui/surface_frame.gd), and the trigger on the bar takes hold of it: it goes
## where the laser goes and turns with the hand; the stick, held, makes it bigger or smaller (left and right) and
## brings it nearer or further (down and up). "Put back" beside it returns it to the room's own place. With the UI
## hidden it has no bar and stays where it is. Where it was left is kept for each room ([route_map] in the settings).
## It takes no typing, so it is never the selected surface.
## The trigger on the map itself goes there: the car is set down at the place on the road nearest the laser (the
## road system's `jump_km`), with the UI shown or hidden.

const ProcCache := preload("res://scripts/env/proc_cache.gd")
const MAP_SHADER := preload("res://shaders/env_route_map.gdshader")
const SurfaceFrame := preload("res://ui/surface_frame.gd")
const Pointing := preload("res://scripts/pointing/pointing.gd")
const SECTION := "route_map"
## A small window: its bar is a larger share of it than a big window's, to be hit with a laser.
const BAR_SHARE := 0.12
const STICK_DEAD := 0.2
const RESIZE_RATE := 0.8
const SCALE_MIN := 0.5
const SCALE_MAX := 5.0
## The picture: this many texels across; its height follows the panel's shape.
const TEX_W := 768
## The map keeps this much of the panel clear round the road's box, and this much at the foot for the words.
const MARGIN := 0.09
const FOOT := 0.17
const MILE := 1609.344

static var _pictures := {}
var _root: Node3D
var _mat: ShaderMaterial
var _road: Node
var _points := PackedVector2Array()
var _length := 0.0
# The map's frame: the land's place at the panel's top left, metres a panel-width, and the panel's shape.
var _origin := Vector2.ZERO
var _span := 1.0
var _aspect := 1.5
var _places: Array = []
var _readout: Label3D
var _unit := 0.2
var _readout_in := 0.0
var _level := 1.0
var _level_to := 1.0
# The window: its frame, its size (metres, before `_scale`), the room's own place for it, and the hands on it.
var _chrome: SurfaceFrame
var _size := Vector2(0.3, 0.2)
var _scale := 1.0
var _home := Transform3D()
var _aims := {}
var _holds := {}
var _lit := {}
## Tests: hands count as tracked without XR.
var test_xr := false


static func spec() -> Dictionary:
	return {
		"kind": "screen",
		"description": "A map of the road a journey room drives with the car's place on it: relief, lakes, the road "
				+ "(driven and ahead), the places along it, how far the car has come.",
		"params": {
			"of": {"type": "string", "default": "motorway", "description": "the id of the road system it draws"},
			"center": {"type": "vec3", "min": -20.0, "max": 20.0, "default": [0.0, 0.6, -0.5],
					"description": "the panel's middle, metres in the room"},
			"size": {"type": "vec2", "min": 0.05, "max": 2.0, "default": [0.3, 0.3],
					"description": "the most the panel may be, metres: it takes the road's shape within this (a road "
					+ "that runs north is drawn on a tall panel, one that runs east on a wide one)"},
			"tilt": {"type": "float", "min": -90.0, "max": 90.0, "default": 0.0,
					"description": "leaning back from upright, degrees (it faces +z upright)"},
			"turn": {"type": "float", "min": -180.0, "max": 180.0, "default": 0.0,
					"description": "turned about the upright, degrees"},
			"on": {"type": "bool", "default": true, "live": true, "description": "whether the panel is lit"},
			"brightness": {"type": "float", "min": 0.0, "max": 2.0, "default": 1.0, "live": true,
					"description": "the panel's own brightness"},
			"dim_playing": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.4, "live": true,
					"description": "its brightness while the film plays, as a part of `brightness`"},
			"title": {"type": "string", "default": "", "description": "a name over the map (none: no line)"},
		},
		"cost": {"draws": 20, "triangles": 80, "lights": 0, "particles": 0, "texture_mb": 4},
	}


func setup() -> void:
	_road = host.system(str(params.get("of", "motorway"))) if host != null else null
	if _road == null or not _road.has_method("outline") or not _road.has_method("road_length"):
		return
	_points = _road.call("outline")
	_length = float(_road.call("road_length"))
	if _points.size() < 2 or _length <= 0.0:
		return
	var most := _vec2(params.get("size", [0.3, 0.3]))
	# The panel's shape is the road's box's, no narrower than 2:3 and no wider than 3:2, as large as `size` lets it be.
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector2 in _points:
		lo = lo.min(p)
		hi = hi.max(p)
	_aspect = clampf((hi.x - lo.x) / maxf(hi.y - lo.y, 1.0), 0.667, 1.5)
	var size := Vector2(most.x, most.x / _aspect) if most.x / _aspect <= most.y else Vector2(most.y * _aspect, most.y)
	_frame()
	_root = Node3D.new()
	_root.name = "RouteMap"
	own(_root)
	_root.position = _vec3(params.get("center", [0.0, 0.6, -0.5]))
	_root.rotation = Vector3(-deg_to_rad(float(params.get("tilt", 0.0))), deg_to_rad(float(params.get("turn", 0.0))), 0.0)
	var key := "route_map.gd:map:%s:%d:%d:%.3f" % [str(_road.get("params").get("route", "")) if _road.get("params") is Dictionary
			else "", _points.size(), int(_length), _aspect]
	# In memory for this run under the disk's copy, as every generator keeps its pictures.
	if not _pictures.has(key):
		_pictures[key] = ProcCache.images(key, _draw)
	var pics: Array = _pictures[key]
	_mat = ShaderMaterial.new()
	_mat.shader = MAP_SHADER
	_mat.set_shader_parameter("land", ImageTexture.create_from_image(pics[0]))
	_mat.set_shader_parameter("road", ImageTexture.create_from_image(pics[1]))
	_mat.set_shader_parameter("aspect", _aspect)
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.name = "RouteMapPanel"
	mi.mesh = quad
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_root.add_child(mi)
	# A dark case behind it, a little larger.
	var case_mesh := BoxMesh.new()
	case_mesh.size = Vector3(size.x + 0.016, size.y + 0.016, 0.012)
	var case_mat := StandardMaterial3D.new()
	case_mat.albedo_color = Color(0.03, 0.03, 0.035)
	case_mat.roughness = 0.6
	var case_mi := MeshInstance3D.new()
	case_mi.name = "RouteMapCase"
	case_mi.mesh = case_mesh
	case_mi.material_override = case_mat
	case_mi.position = Vector3(0.0, 0.0, -0.0075)
	case_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	case_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_root.add_child(case_mi)
	# The words' size goes by the panel's narrower way, so a tall panel's lines still fit across it.
	_unit = minf(size.x / 1.5, size.y)
	_label_places(size)
	_readout = _label("", Vector3(-size.x * 0.5 + 0.012, -size.y * 0.5 + FOOT * size.y * 0.5, 0.002), _unit * 0.062,
			Color(0.93, 0.9, 0.82), HORIZONTAL_ALIGNMENT_LEFT)
	var title := str(params.get("title", ""))
	if title != "":
		_label(tr(title), Vector3(-size.x * 0.5 + 0.012, size.y * 0.5 - _unit * 0.06, 0.002), _unit * 0.058,
				Color(0.7, 0.76, 0.84), HORIZONTAL_ALIGNMENT_LEFT)
	_level = _target_level()
	_level_to = _level
	_show()
	_update(true)
	_size = size
	_home = _root.transform
	_chrome = SurfaceFrame.new()
	_chrome.name = "Frame"
	_chrome.has_close = false
	_root.add_child(_chrome)
	_chrome.bar_share = BAR_SHARE
	_chrome.set_content_size(size)
	_chrome.set_title(tr("Route map"))
	_chrome.set_buttons([{"id": "home", "text": tr("Put back")}])
	_restore()
	add_to_group(&"room_surfaces")
	# Moved between the eye and the film, it is drawn over the film (scripts/play/film_layer.gd).
	_root.add_to_group("env_in_front")
	var main := main_node()
	if main != null and main.get("pointing") is Pointing:
		(main.get("pointing") as Pointing).add(self)
	_step_window()


func _exit_tree() -> void:
	var main := main_node()
	if main != null and main.get("pointing") is Pointing:
		(main.get("pointing") as Pointing).remove(self)


func _param_changed(param: String, _value: Variant) -> void:
	if param in ["on", "brightness", "dim_playing"]:
		_level_to = _target_level()


func on_state(_state: String, _previous: String) -> void:
	_level_to = _target_level()


func tick(delta: float) -> void:
	if _mat == null:
		return
	if not is_equal_approx(_level, _level_to):
		_level = move_toward(_level, _level_to, delta * 0.6)
		_show()
	_readout_in -= delta
	_update(false)
	_step_window()


func _target_level() -> float:
	if not bool(params.get("on", true)):
		return 0.0
	var b := float(params.get("brightness", 1.0))
	var state := ""
	if host != null and host.get("timeline") != null:
		state = str(host.timeline.state)
	return b * (float(params.get("dim_playing", 0.4)) if state in ["playing", "starting"] else 1.0)


func _show() -> void:
	_mat.set_shader_parameter("level", _level)
	_root.visible = _level > 0.004
	for c: Node in _root.get_children():
		if c is Label3D:
			(c as Label3D).modulate.a = clampf(_level, 0.0, 1.0)


## The car's place and the driven part, every frame; the words about once a second.
func _update(now: bool) -> void:
	var s := clampf(float(_road.call("current_km")) * 1000.0, 0.0, _length)
	var f := s / _length
	_mat.set_shader_parameter("progress", f)
	var k := f * (_points.size() - 1)
	var i := mini(int(k), _points.size() - 2)
	_mat.set_shader_parameter("car", _to_uv(_points[i].lerp(_points[i + 1], k - i)))
	if not now and _readout_in > 0.0:
		return
	_readout_in = 1.0
	# The way the car is going: the next place is the next one that way.
	var forward := true
	if _road.has_method("going_forward"):
		forward = bool(_road.call("going_forward"))
	var next_name := ""
	var next_m := INF
	for p: Array in _places:
		var d := (float(p[1]) - s) * (1.0 if forward else -1.0)
		if d > 150.0 and d < next_m:
			next_m = d
			next_name = str(p[0])
	var done := s if forward else _length - s
	# Two lines: how far of how far, and what is next.
	var text := "%.1f / %.1f mi" % [done / MILE, _length / MILE]
	if next_name != "":
		text = "%s %.1f mi\n%s" % [next_name, next_m / MILE, text]
	if _readout.text != text:
		_readout.text = text
		_anchor(_readout)


# --- The window: its bar, lasers, holding --------------------------------------------------------------------------

func _live() -> bool:
	return _root != null and is_instance_valid(_root) and _root.visible and _chrome != null


func owns_laser(hand: Object) -> bool:
	return _holds.has(hand) or _aims.has(hand)


## The place on the road nearest a point of the map (its UV), metres along; -1 when the road is not near it (further
## than a tenth of the map's width).
func road_near(uv: Vector2) -> float:
	var p := _origin + Vector2(uv.x, uv.y / _aspect) * _span
	var best := -1
	var best_d := INF
	for k in _points.size():
		var d := _points[k].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = k
	if best < 0 or sqrt(best_d) > _span * 0.1:
		return -1.0
	return float(best) / float(_points.size() - 1) * _length


## For scripts/pointing/pointing.gd: what this hand's ray is on ({"part": "bar"}, {"part": "button", "id"} or, on the
## map itself, {"part": "map", "uv"}, with "distance"), else {}.
func point_hit(hand: Object, origin: Vector3, direction: Vector3) -> Dictionary:
	if not _live() or not (test_xr or bool(hand.call("get_is_active"))):
		return {}
	var xf := _root.global_transform
	var to_local := xf.affine_inverse()
	var o := to_local * origin
	var d := to_local.basis * direction
	if absf(d.z) < 1e-6:
		return {}
	var t := -o.z / d.z
	if t <= 0.0:
		return {}
	var p := o + d * t
	var part: Dictionary = _chrome.hit(Vector2(p.x, p.y))
	if part.is_empty():
		if absf(p.x) > _size.x * 0.5 or absf(p.y) > _size.y * 0.5:
			return {}
		part = {"part": "map", "uv": Vector2(p.x / _size.x + 0.5, 0.5 - p.y / _size.y)}
	part = part.duplicate()
	part["distance"] = origin.distance_to(xf * p)
	return part


func point_holds(hand: Object) -> bool:
	return _holds.has(hand)


func holding(hand: Object) -> bool:
	return _holds.has(hand)


func _step_window() -> void:
	if _chrome == null:
		return
	var main := main_node()
	var shown: bool = main == null or not (main.get("pointing") is Pointing) or (main.get("pointing") as Pointing).ui_shown
	if _chrome.shown != shown:
		_chrome.set_shown(shown)
	if main == null:
		return
	if not _live() or not _chrome.shown:
		_holds.clear()
	var hands: Array = main.get("hands") if main.get("hands") != null else []
	if not (test_xr or bool(main.get("use_xr"))):
		return
	var hover := ""
	for hand: Node in hands:
		if _holds.has(hand):
			_hold(hand)
			hover = "bar"
			continue
		var aim: Dictionary = Pointing.hit_for(main, self, hand) if _live() else {}
		if aim.has("held"):
			aim = {}
		if aim.is_empty():
			_aims.erase(hand)
		else:
			_aims[hand] = aim
			if str(aim.get("part", "")) != "map":
				hover = str(aim.get("id", aim.get("part", "")))
		var want := not aim.is_empty()
		if want:
			hand.call("set_laser", true, float(aim["distance"]), true)
		elif bool(_lit.get(hand, false)):
			var ui: Variant = main.get("ui")
			if not (ui is Node) or not (ui as Node).has_method("laser_in_use") or not bool((ui as Node).call("laser_in_use", hand)):
				hand.call("set_laser", false)
		_lit[hand] = want
	_chrome.hover = hover


## The trigger on the bar takes hold until it comes up; on "Put back" the window returns to the room's place.
func on_trigger(hand: Node, pressed: bool) -> bool:
	if not pressed:
		if _holds.has(hand):
			_holds.erase(hand)
			_save()
			return true
		return false
	var aim: Dictionary = _aims.get(hand, {})
	if aim.is_empty() or not _live():
		return false
	match str(aim.get("part", "")):
		"bar":
			var hb: Basis = (hand.get("global_basis") as Basis).orthonormalized()
			var rel := hb.inverse() * _root.global_basis.orthonormalized()
			var at: Vector3 = _root.global_transform.affine_inverse() \
					* ((hand.call("get_ray_origin") as Vector3) + (hand.call("get_ray_direction") as Vector3) * float(aim["distance"]))
			_holds[hand] = {"distance": float(aim["distance"]), "rel": rel, "at": at}
		"button":
			put_back()
		"map":
			# There: the car set down on the road nearest the laser. Off the road, the press is still the map's.
			var s := road_near(aim["uv"] as Vector2)
			if s < 0.0:
				return true
			_road.call("act", "jump_km", {"km": s / 1000.0})
			_readout_in = 0.0
		_:
			return false
	if hand.has_method("pulse"):
		hand.call("pulse")
	return true


func _hold(hand: Node) -> void:
	if not _live():
		_holds.erase(hand)
		return
	var hold: Dictionary = _holds[hand]
	var front: Vector3 = ((hand.get("global_basis") as Basis).orthonormalized() * (hold["rel"] as Basis)).z
	# Kept level (no roll); a front almost straight up or down is left as it was.
	if front.length() > 0.01 and absf(front.normalized().y) < 0.97:
		_root.global_basis = Basis.looking_at(-front.normalized(), Vector3.UP).scaled(Vector3.ONE * _scale)
	_root.global_position = (hand.call("get_ray_origin") as Vector3) \
			+ (hand.call("get_ray_direction") as Vector3) * float(hold["distance"]) - _root.global_basis * (hold["at"] as Vector3)
	hand.call("set_laser", true, float(hold["distance"]), true)


## The stick while the window is held: right bigger, left smaller; up further, down nearer (the stronger way only).
func on_stick(hand: Node, stick: Vector2, delta: float) -> bool:
	if not _holds.has(hand):
		return false
	if absf(stick.x) > STICK_DEAD and absf(stick.x) >= absf(stick.y):
		_scale = clampf(_scale * (1.0 + stick.x * RESIZE_RATE * delta), SCALE_MIN, SCALE_MAX)
		_root.scale = Vector3.ONE * _scale
	elif absf(stick.y) > STICK_DEAD:
		_holds[hand]["distance"] = clampf(float(_holds[hand]["distance"]) * (1.0 + stick.y * 1.5 * delta), 0.25, 8.0)
	return true


## Back to the room's own place and size; what was kept is forgotten.
func put_back() -> void:
	_holds.clear()
	_scale = 1.0
	_root.transform = _home
	var main := main_node()
	if main != null and main.get("settings") != null and _key() != "":
		main.get("settings").call("set_value", SECTION, _key(), null)


func window_scale() -> float:
	return _scale


## The room's id: where the window was left is kept for each room.
func _key() -> String:
	var doc: Variant = room.get("doc") if room != null else null
	return str((doc as Dictionary).get("id", "")) if doc is Dictionary else ""


func _save() -> void:
	var main := main_node()
	if main == null or main.get("settings") == null or _key() == "":
		return
	var p := _root.position
	var r := _root.basis.orthonormalized().get_euler()
	main.get("settings").call("set_value", SECTION, _key(), [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001),
			snappedf(r.x, 0.001), snappedf(r.y, 0.001), snappedf(r.z, 0.001), snappedf(_scale, 0.01)])


func _restore() -> void:
	var main := main_node()
	if main == null or main.get("settings") == null or _key() == "":
		return
	var v: Variant = main.get("settings").call("get_value", SECTION, _key(), null)
	if not (v is Array) or (v as Array).size() < 7:
		return
	_scale = clampf(float(v[6]), SCALE_MIN, SCALE_MAX)
	_root.transform = Transform3D(Basis.from_euler(Vector3(float(v[3]), float(v[4]), float(v[5]))).scaled(Vector3.ONE * _scale),
			Vector3(float(v[0]), float(v[1]), float(v[2])))


# --- The map's frame --------------------------------------------------------------------------------------------------

## The road's box set in the panel: north up, the same scale both ways, MARGIN clear all round and FOOT below.
func _frame() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector2 in _points:
		lo = lo.min(p)
		hi = hi.max(p)
	var box := hi - lo
	# In panel widths: the map's part is (1 - 2 MARGIN) wide and (1 - 2 MARGIN - FOOT) / aspect high.
	var w_part := 1.0 - 2.0 * MARGIN
	var h_part := (1.0 - 2.0 * MARGIN - FOOT) / _aspect
	_span = maxf(maxf(box.x / w_part, box.y / h_part), 1.0)
	var mid := (lo + hi) * 0.5
	var part_mid := Vector2(0.5, (MARGIN + (1.0 - 2.0 * MARGIN - FOOT) * 0.5) / _aspect)
	_origin = mid - part_mid * _span


## A place on the land as the panel's UV (0..1 both ways, v down).
func _to_uv(p: Vector2) -> Vector2:
	var q := (p - _origin) / _span
	return Vector2(q.x, q.y * _aspect)


# --- The picture ------------------------------------------------------------------------------------------------------

## [the land (relief and water, RGB), the road (R: the line, G: how far along it, B: the places' dots)].
func _draw() -> Array[Image]:
	var w := TEX_W
	var h := maxi(int(roundf(TEX_W / _aspect)), 8)
	var texel := _span / w
	# The land's relief at a quarter of the size, light from the north-west.
	var lw := w / 4
	var lh := h / 4
	var heights := PackedFloat32Array()
	heights.resize(lw * lh)
	var has_ground := _road.has_method("ground")
	var box: Rect2 = _road.call("land_box") if _road.has_method("land_box") else Rect2(-1.0e9, -1.0e9, 2.0e9, 2.0e9)
	if has_ground:
		for j in lh:
			for i in lw:
				heights[j * lw + i] = float(_road.call("ground", _origin.x + (i + 0.5) * texel * 4.0, _origin.y + (j + 0.5) * texel * 4.0))
	var lo := INF
	var hi := -INF
	for v: float in heights:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var land := Image.create_empty(lw, lh, false, Image.FORMAT_RGB8)
	for j in lh:
		for i in lw:
			var c := Color(0.06, 0.085, 0.1)
			if has_ground and box.has_point(Vector2(_origin.x + (i + 0.5) * texel * 4.0, _origin.y + (j + 0.5) * texel * 4.0)):
				var here := heights[j * lw + i]
				var west := heights[j * lw + maxi(i - 1, 0)]
				var north := heights[maxi(j - 1, 0) * lw + i]
				var slope := clampf(((here - west) + (here - north)) / (texel * 4.0) * 1.6, -1.0, 1.0)
				var up := (here - lo) / maxf(hi - lo, 1.0)
				c = Color(0.07, 0.11, 0.115).lerp(Color(0.2, 0.22, 0.19), up)
				c = c.lightened(maxf(-slope, 0.0) * 0.28).darkened(maxf(slope, 0.0) * 0.4)
			land.set_pixel(i, j, c)
	land.resize(w, h, Image.INTERPOLATE_CUBIC)
	# Water over it.
	if _road.has_method("waters"):
		var water := Color(0.1, 0.24, 0.38)
		for ring: PackedVector2Array in _road.call("waters"):
			var px := PackedVector2Array()
			var rlo := Vector2(INF, INF)
			var rhi := Vector2(-INF, -INF)
			for p: Vector2 in ring:
				var q := (p - _origin) / texel
				px.append(q)
				rlo = rlo.min(q)
				rhi = rhi.max(q)
			if rhi.x < 0.0 or rhi.y < 0.0 or rlo.x > w or rlo.y > h or (rhi - rlo).length() < 2.0:
				continue
			for j in range(maxi(int(rlo.y), 0), mini(int(rhi.y) + 1, h)):
				# The ring's crossings of this row.
				var cuts: Array[float] = []
				var y := j + 0.5
				for k in px.size():
					var a := px[k]
					var b := px[(k + 1) % px.size()]
					if (a.y <= y) != (b.y <= y):
						cuts.append(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y))
				cuts.sort()
				for k in range(0, cuts.size() - 1, 2):
					for i in range(maxi(int(ceilf(cuts[k] - 0.5)), 0), mini(int(floorf(cuts[k + 1] - 0.5)) + 1, w)):
						land.set_pixel(i, j, water)
	# The road: a line 2.3 texels thick, soft at its edge; where it is drawn, how far along the road that is.
	var road := PackedByteArray()
	road.resize(w * h * 3)
	var thick := 2.3
	var reach := int(ceilf(thick + 1.0))
	var count := _points.size()
	for k in count - 1:
		var a := (_points[k] - _origin) / texel
		var b := (_points[k + 1] - _origin) / texel
		var steps := maxi(int(ceilf(a.distance_to(b) * 2.0)), 1)
		for t in steps:
			var f := float(t) / steps
			var p := a.lerp(b, f)
			var along := int(clampf((k + f) / (count - 1), 0.0, 1.0) * 255.0)
			for j in range(maxi(int(p.y) - reach, 0), mini(int(p.y) + reach + 1, h)):
				for i in range(maxi(int(p.x) - reach, 0), mini(int(p.x) + reach + 1, w)):
					var d := Vector2(i + 0.5, j + 0.5).distance_to(p)
					var cover := int(clampf(thick + 0.5 - d, 0.0, 1.0) * 255.0)
					var o := (j * w + i) * 3
					if cover > road[o]:
						road[o] = cover
						road[o + 1] = along
	# The places: a dot each.
	for pl: Array in _named():
		var p := (Vector2(float(pl[2]), float(pl[3])) - _origin) / texel
		var r := 4.2
		for j in range(maxi(int(p.y - r) - 1, 0), mini(int(p.y + r) + 2, h)):
			for i in range(maxi(int(p.x - r) - 1, 0), mini(int(p.x + r) + 2, w)):
				var d := Vector2(i + 0.5, j + 0.5).distance_to(p)
				var o := (j * w + i) * 3
				road[o + 2] = maxi(road[o + 2], int(clampf(r + 0.5 - d, 0.0, 1.0) * 255.0))
	var out: Array[Image] = [land, Image.create_from_data(w, h, false, Image.FORMAT_RGB8, road)]
	return out


# --- The places -------------------------------------------------------------------------------------------------------

## The places worth a name on the map: [name, metres along, x, z] each, towns before villages, none that would be
## written over another. Each is set where the road passes it.
func _named() -> Array:
	var out: Array = []
	if not _road.has_method("places"):
		return out
	var all: Array = _road.call("places")
	for want: Array in [["city", "town"], ["village", "saddle"], ["hamlet"]]:
		for p: Variant in all:
			if not (p is Array) or (p as Array).size() < 4 or not want.has(str(p[1])):
				continue
			var s := clampf(float(p[2]), 0.0, _length)
			var k := s / _length * (_points.size() - 1)
			var i := mini(int(k), _points.size() - 2)
			var at := _points[i].lerp(_points[i + 1], k - i)
			var clear := true
			for q: Array in out:
				if absf(float(q[3]) - at.y) < _span * 0.075 / _aspect and absf(float(q[2]) - at.x) < _span * 0.28:
					clear = false
					break
			if clear and out.size() < 9:
				out.append([str(p[0]), s, at.x, at.y])
	return out


func _label_places(size: Vector2) -> void:
	_places = []
	for p: Array in _named():
		_places.append([p[0], p[1]])
		var uv := _to_uv(Vector2(float(p[2]), float(p[3])))
		# To the right of its dot, or to the left when the panel's edge is near.
		var right := uv.x < 0.62
		var at := Vector3((uv.x - 0.5) * size.x + (0.012 if right else -0.012), (0.5 - uv.y) * size.y, 0.002)
		_label(str(p[0]), at, _unit * 0.052, Color(0.96, 0.95, 0.9),
				HORIZONTAL_ALIGNMENT_LEFT if right else HORIZONTAL_ALIGNMENT_RIGHT)


## A line of words on the panel, `high` metres tall.
func _label(text: String, at: Vector3, high: float, colour: Color, align: HorizontalAlignment) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.outline_size = 10
	l.outline_modulate = Color(0.03, 0.05, 0.07, 0.9)
	l.pixel_size = high / 48.0
	l.modulate = colour
	l.shaded = false
	l.double_sided = false
	l.horizontal_alignment = align
	l.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.set_meta("anchor", at)
	l.set_meta("align", align)
	_root.add_child(l)
	_anchor(l)
	return l


## Label3D centres its words on its position: set half the words' width from its anchor, so they start or end there.
func _anchor(l: Label3D) -> void:
	var at: Vector3 = l.get_meta("anchor")
	var font := l.font if l.font != null else ThemeDB.fallback_font
	if font == null:
		l.position = at
		return
	var width := 0.0
	for line: String in l.text.split("\n"):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size)
	l.position = at + Vector3(width * 0.5 * (1.0 if int(l.get_meta("align")) == HORIZONTAL_ALIGNMENT_LEFT else -1.0), 0.0, 0.0)


static func _vec3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO


static func _vec2(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2(0.3, 0.2)
