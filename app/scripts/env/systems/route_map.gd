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
const CASE_SHADER := preload("res://shaders/env_unlit.gdshader")
const SurfaceFrame := preload("res://ui/surface_frame.gd")
const Pointing := preload("res://scripts/pointing/pointing.gd")
const SECTION := "route_map"
## The map's looks (`skin`): the land low and high, what lies outside it, the sea deep and at its edge, inland
## water, how strongly the relief shades it; the line driven and ahead, the car's dot, the edge under the line, the
## places' dots; the words and their outline, the case behind the panel.
const SKINS := {
	"screen": {"low": Color(0.07, 0.11, 0.115), "high": Color(0.2, 0.22, 0.19), "out": Color(0.06, 0.085, 0.1),
			"out_sea": Color(0.05, 0.13, 0.22), "sea_deep": Color(0.06, 0.19, 0.31), "sea_edge": Color(0.18, 0.34, 0.46),
			"water": Color(0.1, 0.24, 0.38), "relief": 1.0,
			"done": Color(1.0, 0.62, 0.2), "ahead": Color(0.88, 0.87, 0.8), "dot": Color(1.0, 0.72, 0.25),
			"edge": Color(0.02, 0.03, 0.04), "place": Color(1.0, 0.98, 0.93),
			"words": Color(0.96, 0.95, 0.9), "outline": Color(0.03, 0.05, 0.07, 0.9), "case": Color(0.03, 0.03, 0.035)},
	"parchment": {"low": Color(0.60, 0.50, 0.33), "high": Color(0.42, 0.33, 0.20), "out": Color(0.52, 0.43, 0.28),
			"out_sea": Color(0.42, 0.44, 0.36), "sea_deep": Color(0.36, 0.42, 0.38), "sea_edge": Color(0.46, 0.50, 0.42),
			"water": Color(0.30, 0.40, 0.42), "relief": 0.7,
			"done": Color(0.60, 0.13, 0.06), "ahead": Color(0.17, 0.12, 0.08), "dot": Color(0.66, 0.12, 0.05),
			"edge": Color(0.70, 0.60, 0.42), "place": Color(0.14, 0.09, 0.06),
			"words": Color(0.15, 0.10, 0.06), "outline": Color(0.66, 0.56, 0.38, 0.85), "case": Color(0.10, 0.06, 0.035)},
	"night": {"low": Color(0.035, 0.05, 0.11), "high": Color(0.12, 0.15, 0.27), "out": Color(0.02, 0.03, 0.07),
			"out_sea": Color(0.015, 0.03, 0.08), "sea_deep": Color(0.02, 0.05, 0.13), "sea_edge": Color(0.10, 0.20, 0.36),
			"water": Color(0.08, 0.18, 0.36), "relief": 0.9,
			"done": Color(1.0, 0.80, 0.42), "ahead": Color(0.62, 0.70, 0.88), "dot": Color(1.0, 0.86, 0.5),
			"edge": Color(0.0, 0.01, 0.03), "place": Color(0.86, 0.92, 1.0),
			"words": Color(0.82, 0.88, 1.0), "outline": Color(0.01, 0.02, 0.06, 0.9), "case": Color(0.015, 0.02, 0.045)},
	"chart": {"low": Color(0.20, 0.27, 0.19), "high": Color(0.36, 0.38, 0.24), "out": Color(0.10, 0.17, 0.17),
			"out_sea": Color(0.08, 0.20, 0.22), "sea_deep": Color(0.09, 0.24, 0.27), "sea_edge": Color(0.26, 0.44, 0.42),
			"water": Color(0.14, 0.32, 0.36), "relief": 0.8,
			"done": Color(0.95, 0.42, 0.22), "ahead": Color(0.92, 0.9, 0.78), "dot": Color(1.0, 0.56, 0.3),
			"edge": Color(0.03, 0.06, 0.06), "place": Color(1.0, 0.97, 0.86),
			"words": Color(0.96, 0.94, 0.84), "outline": Color(0.03, 0.07, 0.07, 0.9), "case": Color(0.03, 0.045, 0.04)},
	"ember": {"low": Color(0.07, 0.055, 0.05), "high": Color(0.20, 0.13, 0.10), "out": Color(0.04, 0.03, 0.03),
			"out_sea": Color(0.16, 0.04, 0.01), "sea_deep": Color(0.42, 0.10, 0.02), "sea_edge": Color(0.9, 0.38, 0.06),
			"water": Color(0.8, 0.3, 0.05), "relief": 1.0,
			"done": Color(1.0, 0.7, 0.2), "ahead": Color(0.74, 0.66, 0.6), "dot": Color(1.0, 0.8, 0.3),
			"edge": Color(0.02, 0.01, 0.01), "place": Color(1.0, 0.9, 0.76),
			"words": Color(1.0, 0.88, 0.74), "outline": Color(0.04, 0.02, 0.01, 0.9), "case": Color(0.03, 0.02, 0.02)},
	"frost": {"low": Color(0.30, 0.38, 0.47), "high": Color(0.62, 0.68, 0.76), "out": Color(0.16, 0.22, 0.31),
			"out_sea": Color(0.10, 0.18, 0.30), "sea_deep": Color(0.10, 0.20, 0.33), "sea_edge": Color(0.34, 0.5, 0.62),
			"water": Color(0.42, 0.58, 0.7), "relief": 0.8,
			"done": Color(0.3, 0.86, 0.95), "ahead": Color(0.95, 0.97, 1.0), "dot": Color(0.4, 0.92, 1.0),
			"edge": Color(0.05, 0.09, 0.15), "place": Color(1.0, 1.0, 1.0),
			"words": Color(0.95, 0.98, 1.0), "outline": Color(0.04, 0.08, 0.14, 0.9), "case": Color(0.03, 0.04, 0.06)},
	"lumen": {"low": Color(0.03, 0.035, 0.10), "high": Color(0.10, 0.20, 0.34), "out": Color(0.02, 0.02, 0.06),
			"out_sea": Color(0.02, 0.08, 0.12), "sea_deep": Color(0.02, 0.16, 0.22), "sea_edge": Color(0.10, 0.62, 0.70),
			"water": Color(0.08, 0.56, 0.66), "relief": 1.0,
			"done": Color(0.72, 0.42, 1.0), "ahead": Color(0.30, 0.92, 1.0), "dot": Color(0.86, 0.62, 1.0),
			"edge": Color(0.0, 0.01, 0.03), "place": Color(0.70, 1.0, 0.96),
			"words": Color(0.74, 0.96, 1.0), "outline": Color(0.01, 0.02, 0.06, 0.9), "case": Color(0.02, 0.02, 0.05)},
	"blossom": {"low": Color(0.60, 0.50, 0.50), "high": Color(0.44, 0.36, 0.38), "out": Color(0.50, 0.42, 0.43),
			"out_sea": Color(0.36, 0.42, 0.44), "sea_deep": Color(0.30, 0.42, 0.44), "sea_edge": Color(0.42, 0.54, 0.52),
			"water": Color(0.30, 0.48, 0.46), "relief": 0.65,
			"done": Color(0.70, 0.16, 0.30), "ahead": Color(0.20, 0.14, 0.16), "dot": Color(0.76, 0.16, 0.32),
			"edge": Color(0.70, 0.60, 0.60), "place": Color(0.17, 0.10, 0.12),
			"words": Color(0.17, 0.10, 0.12), "outline": Color(0.68, 0.58, 0.58, 0.85), "case": Color(0.09, 0.05, 0.06)},
}
## A small window: its bar is a larger share of it than a big window's, to be hit with a laser.
const BAR_SHARE := 0.12
const STICK_DEAD := 0.2
const RESIZE_RATE := 0.8
const SCALE_MIN := 0.5
const SCALE_MAX := 5.0
## The picture: this many texels across; its height follows the panel's shape.
const TEX_W := 768
## Fast first-visit preview width while the worker draws the full-resolution map.
const PREVIEW_W := 48
## On railways, clicking within this UV distance of a station snaps the jump to that station: a little more than its
## dot (4.5 texels of TEX_W), so a laser on the dot gets the platform. Wider than that (it was 0.045, ~35 texels) and
## the stations' discs covered most of a line, so nearly every jump stood at a platform.
const STATION_SNAP_UV := 10.0 / TEX_W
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
var _is_rail := false
var _service_seen := ""
## Railways: [[name, metres along, x, z, calls], ...].
var _rail_stations: Array = []
var _readout: Label3D
var _status: Label3D
var _unit := 0.2
var _readout_in := 0.0
var _level := 1.0
var _level_to := 1.0
# Background full-resolution draw on cache misses.
var _cache_key := ""
var _draw_task := -1
var _draw_job := {}
var _draw_result: Array[Image] = []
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
			"skin": {"type": "enum", "values": ["screen", "parchment", "night", "chart", "ember", "frost", "blossom", "lumen"],
					"default": "screen",
					"description": "the map's look: screen (a lit display, the real roads'), or a journey's own: "
					+ "parchment (sepia ink on old paper), night (silver on deep blue), chart (a sea chart's greens), "
					+ "ember (red gold on basalt), frost (white on ice blue), blossom (rose ink on pale paper)"},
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
	var rail_obj: Variant = _road.call("rail") if _road.has_method("rail") else null
	_is_rail = rail_obj != null
	_service_seen = str((_road.get("params") as Dictionary).get("service", "all")) if _is_rail and _road.get("params") is Dictionary else ""
	_rail_stations = _collect_rail_stations() if _is_rail else []
	_mat = ShaderMaterial.new()
	_mat.shader = MAP_SHADER
	_mat.set_shader_parameter("aspect", _aspect)
	_load_or_draw(_snapshot_job())
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.name = "RouteMapPanel"
	mi.mesh = quad
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_root.add_child(mi)
	# A dark unshaded case behind it, a little larger (reads global env_light, zero PBR cost).
	var case_mesh := BoxMesh.new()
	case_mesh.size = Vector3(size.x + 0.016, size.y + 0.016, 0.012)
	var case_mat := ShaderMaterial.new()
	case_mat.shader = CASE_SHADER
	case_mat.set_shader_parameter("albedo", _skin()["case"])
	for sk: String in ["done", "ahead", "dot", "edge", "place"]:
		_mat.set_shader_parameter(sk + "_colour", _skin()[sk])
	case_mat.set_shader_parameter("spill", 0.35)
	case_mat.set_shader_parameter("floor_darkening", 0.15)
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
	if _is_rail:
		_status = _label("", Vector3(-size.x * 0.5 + 0.012, -size.y * 0.5 + FOOT * size.y * 0.72, 0.002), _unit * 0.056,
				_skin()["words"].lerp(_skin()["done"], 0.35), HORIZONTAL_ALIGNMENT_LEFT)
		_status.name = "RouteMapStatus"
		_readout = _label("", Vector3(-size.x * 0.5 + 0.012, -size.y * 0.5 + FOOT * size.y * 0.28, 0.002), _unit * 0.052,
				_skin()["words"], HORIZONTAL_ALIGNMENT_LEFT)
	else:
		_readout = _label("", Vector3(-size.x * 0.5 + 0.012, -size.y * 0.5 + FOOT * size.y * 0.5, 0.002), _unit * 0.062,
				_skin()["words"], HORIZONTAL_ALIGNMENT_LEFT)
	var title := str(params.get("title", ""))
	if title != "":
		_label(tr(title), Vector3(-size.x * 0.5 + 0.012, size.y * 0.5 - _unit * 0.06, 0.002), _unit * 0.058,
				_skin()["words"].lerp(_skin()["ahead"], 0.4), HORIZONTAL_ALIGNMENT_LEFT)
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
	if _draw_task >= 0:
		_finish_draw_task(false)
	var main := main_node()
	if main != null and main.get("pointing") is Pointing:
		(main.get("pointing") as Pointing).remove(self)


func _param_changed(param: String, _value: Variant) -> void:
	if param in ["on", "brightness", "dim_playing"]:
		_level_to = _target_level()


func on_state(_state: String, _previous: String) -> void:
	_level_to = _target_level()


func tick(delta: float) -> void:
	if _draw_task >= 0 and WorkerThreadPool.is_task_completed(_draw_task):
		_finish_draw_task(true)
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
	# The way the car or train is going: the next place is the next one that way.
	var forward := true
	if _road.has_method("going_forward"):
		forward = bool(_road.call("going_forward"))
	var done := s if forward else _length - s
	if _is_rail:
		var cur_svc := str((_road.get("params") as Dictionary).get("service", "all")) if _road.get("params") is Dictionary else ""
		if cur_svc != _service_seen:
			_service_seen = cur_svc
			_rail_stations = _collect_rail_stations()
			_load_or_draw(_snapshot_job())
		var st_text := _rail_status_text(s, forward)
		if _status != null and _status.text != st_text:
			_status.text = st_text
			_anchor(_status)
		var rtext := "%.1f / %.1f mi" % [done / MILE, _length / MILE]
		if _readout.text != rtext:
			_readout.text = rtext
			_anchor(_readout)
		return
	var next_name := ""
	var next_m := INF
	for p: Array in _places:
		var d := (float(p[1]) - s) * (1.0 if forward else -1.0)
		if d > 150.0 and d < next_m:
			next_m = d
			next_name = str(p[0])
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
			# There: on railways, clicking near a station snaps to it and stands at its platform; otherwise set down
			# on the road/track nearest the laser. Off the road, the press is still the map's.
			var uv := aim["uv"] as Vector2
			if _is_rail:
				var st_s := _station_near(uv)
				if st_s >= 0.0:
					_road.call("act", "jump_km", {"km": st_s / 1000.0})
					var rail_obj: Variant = _road.call("rail") if _road.has_method("rail") else null
					if rail_obj != null and rail_obj.has_method("stand_at"):
						rail_obj.call("stand_at", st_s, 10.0)
					_readout_in = 0.0
					if hand.has_method("pulse"):
						hand.call("pulse")
					return true
			var s := road_near(uv)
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

func _load_or_draw(job: Dictionary) -> void:
	if _draw_task >= 0:
		_finish_draw_task(false)
	var route_id := str((_road.get("params") as Dictionary).get("route", "")) if _road.get("params") is Dictionary else ""
	var svc_tag := _service_seen if _is_rail else ""
	_cache_key = "route_map.gd:map3:%s:%d:%d:%.3f:%s:%s:%d" % [route_id, _points.size(), int(_length), _aspect, svc_tag,
			str(params.get("skin", "screen")), hash(job["named"])]
	if _pictures.has(_cache_key):
		_apply_pictures(_pictures[_cache_key] as Array)
		return
	if ProcCache.enabled and ProcCache.stamp() != "" and FileAccess.file_exists(ProcCache.path_of(_cache_key)):
		var loaded: Array = ProcCache.images(_cache_key, func() -> Array: return _draw_from_job(job, TEX_W))
		_pictures[_cache_key] = loaded
		_apply_pictures(loaded)
		return
	# Cache miss: show a fast low-res preview now (< 1 ms) and render full resolution on a worker thread.
	_apply_pictures(_draw_from_job(job, PREVIEW_W))
	_draw_result = []
	_draw_job = job
	_draw_task = WorkerThreadPool.add_task(_run_draw_task, false, "route_map draw")


func _run_draw_task() -> void:
	_draw_result = _draw_from_job(_draw_job, TEX_W)


func _finish_draw_task(upload: bool) -> void:
	if _draw_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_draw_task)
	_draw_task = -1
	var res := _draw_result
	_draw_result = []
	_draw_job = {}
	if res.size() >= 2:
		var saved: Array = ProcCache.images(_cache_key, func() -> Array: return res)
		_pictures[_cache_key] = saved
		if upload:
			_apply_pictures(saved)


func _apply_pictures(pics: Array) -> void:
	if _mat == null or pics.size() < 2:
		return
	_mat.set_shader_parameter("land", ImageTexture.create_from_image(pics[0]))
	_mat.set_shader_parameter("road", ImageTexture.create_from_image(pics[1]))


## Pure-value snapshot of everything needed to render the map off the main thread (never touches Nodes).
func _snapshot_job() -> Dictionary:
	var sea := -1000.0
	if _road.has_method("sea_level"):
		sea = float(_road.call("sea_level"))
	else:
		var raw_sea: Variant = _road.get("_sea")
		if raw_sea is float or raw_sea is int:
			sea = float(raw_sea)
	var has_ground := _road.has_method("ground")
	var box: Rect2 = _road.call("land_box") if _road.has_method("land_box") else Rect2(-1.0e9, -1.0e9, 2.0e9, 2.0e9)
	var ground_data := {}
	if has_ground:
		var head: Variant = _road.get("_head")
		var far_arr: Variant = _road.get("_far_h")
		var near_dict: Variant = _road.get("_near_h")
		if head is Dictionary and far_arr is PackedFloat32Array and not (far_arr as PackedFloat32Array).is_empty() \
				and near_dict is Dictionary:
			var hd := head as Dictionary
			ground_data = {
				"x0": float(hd["x0"]),
				"z0": float(hd["z0"]),
				"tile_cells": int(hd["tile_cells"]),
				"fine_cell": float(hd["fine_cell"]),
				"far_cell": float(hd["far_cell"]),
				"far_w": int(hd["far_w"]),
				"far_h": int(hd["far_h"]),
				"far_h_arr": (far_arr as PackedFloat32Array).duplicate(),
				"near_h": (near_dict as Dictionary).duplicate(),
			}
		else:
			# Fallback for any custom road system that exposes ground() without hillroad's grids.
			var lw := maxi(TEX_W / 4, 4)
			var lh := maxi(int(roundf(TEX_W / _aspect)) / 4, 4)
			var texel := _span / float(TEX_W)
			var fallback_h := PackedFloat32Array()
			fallback_h.resize(lw * lh)
			for j in lh:
				for i in lw:
					fallback_h[j * lw + i] = float(_road.call("ground",
							_origin.x + (i + 0.5) * texel * 4.0, _origin.y + (j + 0.5) * texel * 4.0))
			ground_data = {"pre_w": lw, "pre_h": lh, "pre_arr": fallback_h}
	var waters_copy: Array = []
	if _road.has_method("waters"):
		for ring: PackedVector2Array in _road.call("waters"):
			waters_copy.append(ring.duplicate())
	return {
		"origin": _origin,
		"span": _span,
		"aspect": _aspect,
		"points": _points.duplicate(),
		"length": _length,
		"sea": sea,
		"has_ground": has_ground,
		"land_box": box,
		"ground_data": ground_data,
		"waters": waters_copy,
		"named": _named(),
		"is_rail": _is_rail,
		"rail_spans": _collect_rail_spans() if _is_rail else [],
		"rail_stations": _rail_stations.duplicate(true),
		"skin": _skin(),
	}


static func _sample_ground(gd: Dictionary, x: float, z: float) -> float:
	var x0 := float(gd["x0"])
	var z0 := float(gd["z0"])
	var cells := int(gd["tile_cells"])
	var fine := float(gd["fine_cell"])
	var tile := cells * fine
	var t := Vector2i(floori((x - x0) / tile), floori((z - z0) / tile))
	var near_h: Dictionary = gd["near_h"]
	if near_h.has(t):
		var h: PackedFloat32Array = near_h[t]
		var fx := clampf((x - x0 - t.x * tile) / fine, 0.0, cells - 0.001)
		var fz := clampf((z - z0 - t.y * tile) / fine, 0.0, cells - 0.001)
		var i := int(fx)
		var j := int(fz)
		var w := cells + 1
		return lerpf(lerpf(h[j * w + i], h[j * w + i + 1], fx - i),
				lerpf(h[(j + 1) * w + i], h[(j + 1) * w + i + 1], fx - i), fz - j)
	var cell := float(gd["far_cell"])
	var fw := int(gd["far_w"])
	var fh := int(gd["far_h"])
	var far_h: PackedFloat32Array = gd["far_h_arr"]
	var gx := clampf((x - x0) / cell, 0.0, fw - 0.001)
	var gz := clampf((z - z0) / cell, 0.0, fh - 0.001)
	var gi := int(gx)
	var gj := int(gz)
	var fw1 := fw + 1
	return lerpf(lerpf(far_h[gj * fw1 + gi], far_h[gj * fw1 + gi + 1], gx - gi),
			lerpf(far_h[(gj + 1) * fw1 + gi], far_h[(gj + 1) * fw1 + gi + 1], gx - gi), gz - gj)


## [the land (relief, coastal sea and lakes, RGB), the road (RGBA: R line/dashes, G progress, B stations/places, A bridges)].
static func _draw_from_job(job: Dictionary, w: int) -> Array[Image]:
	var origin: Vector2 = job["origin"]
	var span: float = float(job["span"])
	var aspect: float = float(job["aspect"])
	var points: PackedVector2Array = job["points"]
	var length: float = maxf(float(job["length"]), 1.0)
	var sea: float = float(job["sea"])
	var has_sea := sea > -500.0
	var has_ground: bool = bool(job["has_ground"])
	var box: Rect2 = job["land_box"]
	var gd: Dictionary = job["ground_data"]
	var h := maxi(int(roundf(float(w) / aspect)), 8)
	var texel := span / float(w)
	var scale := float(w) / float(TEX_W)
	# The land's relief at a quarter of the size, light from the north-west.
	var lw := maxi(w / 4, 4)
	var lh := maxi(h / 4, 4)
	var step_x := span / float(lw)
	var step_y := (span / aspect) / float(lh)
	var heights := PackedFloat32Array()
	heights.resize(lw * lh)
	if has_ground:
		if gd.has("far_h_arr"):
			for j in lh:
				var wz := origin.y + (j + 0.5) * step_y
				for i in lw:
					heights[j * lw + i] = _sample_ground(gd, origin.x + (i + 0.5) * step_x, wz)
		elif gd.has("pre_arr"):
			var pw := int(gd["pre_w"])
			var ph := int(gd["pre_h"])
			var parr: PackedFloat32Array = gd["pre_arr"]
			for j in lh:
				var pj := clampi(int(float(j) * ph / lh), 0, ph - 1)
				for i in lw:
					var pi := clampi(int(float(i) * pw / lw), 0, pw - 1)
					heights[j * lw + i] = parr[pj * pw + pi]
	var lo := INF
	var hi := -INF
	for v: float in heights:
		if has_sea and v <= sea + 0.15:
			continue
		lo = minf(lo, v)
		hi = maxf(hi, v)
	if lo == INF:
		lo = sea if has_sea else 0.0
		hi = lo + 1.0
	var sk: Dictionary = job.get("skin", SKINS["screen"])
	var sea_deep: Color = sk["sea_deep"]
	var sea_edge: Color = sk["sea_edge"]
	var out_col: Color = sk["out_sea"] if has_sea else sk["out"]
	var relief := float(sk["relief"])
	var land := Image.create_empty(lw, lh, false, Image.FORMAT_RGB8)
	for j in lh:
		var wz := origin.y + (j + 0.5) * step_y
		for i in lw:
			var wx := origin.x + (i + 0.5) * step_x
			var c := out_col
			if has_ground and box.has_point(Vector2(wx, wz)):
				var here := heights[j * lw + i]
				var west := heights[j * lw + maxi(i - 1, 0)]
				var east := heights[j * lw + mini(i + 1, lw - 1)]
				var north := heights[maxi(j - 1, 0) * lw + i]
				var south := heights[mini(j + 1, lh - 1) * lw + i]
				if has_sea and here <= sea + 0.15:
					var coast := west > sea + 0.15 or east > sea + 0.15 or north > sea + 0.15 or south > sea + 0.15
					c = sea_edge if coast else sea_deep
				else:
					var slope := clampf(((here - west) + (here - north)) / maxf(step_x, 1.0) * 1.6, -1.0, 1.0)
					var up := clampf((here - lo) / maxf(hi - lo, 1.0), 0.0, 1.0)
					c = (sk["low"] as Color).lerp(sk["high"], up)
					c = c.lightened(maxf(-slope, 0.0) * 0.28 * relief).darkened(maxf(slope, 0.0) * 0.4 * relief)
					if has_sea and (west <= sea + 0.15 or east <= sea + 0.15 or north <= sea + 0.15 or south <= sea + 0.15):
						c = c.lerp(sea_edge, 0.32)
			land.set_pixel(i, j, c)
	land.resize(w, h, Image.INTERPOLATE_CUBIC)
	# Inland water (lakes) over it.
	var water: Color = sk["water"]
	for ring: PackedVector2Array in job["waters"]:
		if ring.is_empty():
			continue
		var px := PackedVector2Array()
		var rlo := Vector2(INF, INF)
		var rhi := Vector2(-INF, -INF)
		for p: Vector2 in ring:
			var q := (p - origin) / texel
			px.append(q)
			rlo = rlo.min(q)
			rhi = rhi.max(q)
		if rhi.x < 0.0 or rhi.y < 0.0 or rlo.x > w or rlo.y > h or (rhi - rlo).length() < 2.0:
			continue
		for j in range(maxi(int(rlo.y), 0), mini(int(rhi.y) + 1, h)):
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
	# The road/track: RGBA8 (R: line/tunnel dashes, G: progress, B: places/stations, A: bridge/viaduct highlight).
	var road := PackedByteArray()
	road.resize(w * h * 4)
	var thick := maxf(2.3 * scale, 1.0)
	var bridge_thick := thick + maxf(1.5 * scale, 0.7)
	var reach := int(ceilf(bridge_thick + 1.0))
	var count := points.size()
	var rail_spans: Array = job["rail_spans"]
	var is_rail: bool = bool(job["is_rail"])
	var px_dist := 0.0
	var dash_period := maxf(12.0 * scale, 3.0)
	var dash_on := maxf(6.5 * scale, 1.7)
	var tunnel_slate := Color(0.10, 0.13, 0.18)
	for k in count - 1:
		var a := (points[k] - origin) / texel
		var b := (points[k + 1] - origin) / texel
		var seg_len := a.distance_to(b)
		var steps := maxi(int(ceilf(seg_len * 2.0)), 1)
		var s_seg0 := float(k) / float(count - 1) * length
		var s_seg1 := float(k + 1) / float(count - 1) * length
		var active_spans: Array = []
		if is_rail and not rail_spans.is_empty():
			for sp: Array in rail_spans:
				if float(sp[2]) >= s_seg0 and float(sp[1]) <= s_seg1:
					active_spans.append(sp)
		var step_px := seg_len / float(steps)
		for t in steps:
			var f := float(t) / float(steps)
			var p := a.lerp(b, f)
			var frac := clampf((float(k) + f) / float(count - 1), 0.0, 1.0)
			var along := int(frac * 255.0)
			var span_kind := 0
			if not active_spans.is_empty():
				var s_now := frac * length
				for sp: Array in active_spans:
					if s_now >= float(sp[1]) and s_now <= float(sp[2]):
						span_kind = int(sp[0])
						break
			var draw_line := true
			if span_kind == 1:
				draw_line = fposmod(px_dist, dash_period) < dash_on
			px_dist += step_px
			var r_here := reach if span_kind == 2 else int(ceilf(thick + 1.2))
			for j in range(maxi(int(p.y) - r_here, 0), mini(int(p.y) + r_here + 1, h)):
				for i in range(maxi(int(p.x) - r_here, 0), mini(int(p.x) + r_here + 1, w)):
					var d := Vector2(i + 0.5, j + 0.5).distance_to(p)
					var o := (j * w + i) * 4
					if span_kind == 1 and d < thick * 1.4:
						var tf := clampf(thick * 1.4 - d, 0.0, 1.0) * 0.65
						land.set_pixel(i, j, land.get_pixel(i, j).lerp(tunnel_slate, tf))
					if draw_line:
						var cover := int(clampf(thick + 0.5 - d, 0.0, 1.0) * 255.0)
						if cover > road[o]:
							road[o] = cover
							road[o + 1] = along
					if span_kind == 2:
						var bcover := int(clampf(bridge_thick + 0.5 - d, 0.0, 1.0) * 255.0)
						if bcover > road[o + 3]:
							road[o + 3] = bcover
	# Stations (railways: filled calling dots, hollow passing rings) or named places (roads).
	if is_rail:
		var r_call := maxf(4.5 * scale, 1.6)
		var r_out := maxf(4.3 * scale, 1.6)
		var r_in := maxf(2.1 * scale, 0.75)
		for st: Array in job["rail_stations"]:
			var p := (Vector2(float(st[2]), float(st[3])) - origin) / texel
			var calls := bool(st[4])
			var r := r_call if calls else r_out
			for j in range(maxi(int(p.y - r) - 1, 0), mini(int(p.y + r) + 2, h)):
				for i in range(maxi(int(p.x - r) - 1, 0), mini(int(p.x + r) + 2, w)):
					var d := Vector2(i + 0.5, j + 0.5).distance_to(p)
					var o := (j * w + i) * 4
					if calls:
						road[o + 2] = maxi(road[o + 2], int(clampf(r + 0.5 - d, 0.0, 1.0) * 255.0))
					else:
						var outer := clampf(r_out + 0.5 - d, 0.0, 1.0)
						var inner := clampf(d - (r_in - 0.5), 0.0, 1.0)
						road[o + 2] = maxi(road[o + 2], int(outer * inner * 225.0))
						if d < r_in - 0.25:
							road[o] = mini(road[o], 40)
	else:
		var r_pl := maxf(4.2 * scale, 1.5)
		for pl: Array in job["named"]:
			var p := (Vector2(float(pl[2]), float(pl[3])) - origin) / texel
			for j in range(maxi(int(p.y - r_pl) - 1, 0), mini(int(p.y + r_pl) + 2, h)):
				for i in range(maxi(int(p.x - r_pl) - 1, 0), mini(int(p.x + r_pl) + 2, w)):
					var d := Vector2(i + 0.5, j + 0.5).distance_to(p)
					var o := (j * w + i) * 4
					road[o + 2] = maxi(road[o + 2], int(clampf(r_pl + 0.5 - d, 0.0, 1.0) * 255.0))
	var out: Array[Image] = [land, Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, road)]
	return out


# --- Railway data & status --------------------------------------------------------------------------------------------

func _point_at_s(s: float) -> Vector2:
	var f := clampf(s / maxf(_length, 1.0), 0.0, 1.0)
	var k := f * float(_points.size() - 1)
	var i := mini(int(k), _points.size() - 2)
	return _points[i].lerp(_points[i + 1], k - float(i))


## Collects [[name, metres along, x, z, calls], ...] for a railway, querying route_summary() when present.
func _collect_rail_stations() -> Array:
	var out: Array = []
	var rail_obj: Variant = _road.call("rail") if _road.has_method("rail") else null
	if rail_obj == null:
		return out
	var summary: Variant = null
	if rail_obj.has_method("route_summary"):
		summary = rail_obj.call("route_summary")
	elif _road.has_method("route_summary"):
		summary = _road.call("route_summary")
	if summary is Dictionary and (summary as Dictionary).has("stations"):
		for item: Variant in (summary as Dictionary)["stations"]:
			if item is Dictionary:
				var d := item as Dictionary
				var nm := str(d.get("name", ""))
				var s := float(d.get("s", float(d.get("km", 0.0)) * 1000.0))
				var pt := _point_at_s(s)
				var calls := bool(d.get("calls", d.get("calling", true)))
				out.append([nm, clampf(s, 0.0, _length), pt.x, pt.y, calls])
		if not out.is_empty():
			return out
	var sts: Variant = rail_obj.get("stations")
	var step := float(_road.get("_step")) if _road.get("_step") != null else 5.0
	if sts is Array:
		for k in (sts as Array).size():
			var st: Array = (sts as Array)[k]
			if st.size() < 2:
				continue
			var s := clampf(float(int(st[1])) * step, 0.0, _length)
			var pt := _point_at_s(s)
			var calls := bool(rail_obj.call("calls_at", k)) if rail_obj.has_method("calls_at") else true
			out.append([str(st[0]), s, pt.x, pt.y, calls])
	return out


## Collects [[kind (1=tunnel, 2=bridge), s0, s1], ...] for a railway.
func _collect_rail_spans() -> Array:
	var out: Array = []
	var rail_obj: Variant = _road.call("rail") if _road.has_method("rail") else null
	if rail_obj == null:
		return out
	var summary: Variant = null
	if rail_obj.has_method("route_summary"):
		summary = rail_obj.call("route_summary")
	elif _road.has_method("route_summary"):
		summary = _road.call("route_summary")
	if summary is Dictionary and (summary as Dictionary).has("spans"):
		for item: Variant in (summary as Dictionary)["spans"]:
			if item is Dictionary:
				var d := item as Dictionary
				# route_summary() reports 1 for tunnel and 0 (or 2) for bridge/viaduct.
				var raw_k := int(d.get("kind", 0))
				var k := 1 if raw_k == 1 else 2
				var s0 := float(d.get("s0", float(d.get("from_km", 0.0)) * 1000.0))
				var s1 := float(d.get("s1", float(d.get("to_km", 0.0)) * 1000.0))
				out.append([k, minf(s0, s1), maxf(s0, s1)])
		if not out.is_empty():
			return out
	var sps: Variant = rail_obj.get("spans")
	var step := float(_road.get("_step")) if _road.get("_step") != null else 5.0
	if sps is Array:
		for sp: Variant in sps:
			if sp is Array and (sp as Array).size() >= 3:
				var k := int((sp as Array)[0])
				if k == 1 or k == 2:
					var s0 := float(int((sp as Array)[1])) * step
					var s1 := float(int((sp as Array)[2])) * step
					out.append([k, minf(s0, s1), maxf(s0, s1)])
	return out


## Returns the exact metres-along `s` of the nearest station within STATION_SNAP_UV of `uv`, or -1.0.
func _station_near(uv: Vector2) -> float:
	var best_s := -1.0
	var best_d := STATION_SNAP_UV
	for st: Array in _rail_stations:
		var st_uv := _to_uv(Vector2(float(st[2]), float(st[3])))
		var d := uv.distance_to(st_uv)
		if d <= best_d:
			best_d = d
			best_s = float(st[1])
	return best_s


func _rail_status_text(s: float, forward: bool) -> String:
	var rail_obj: Variant = _road.call("rail") if _road.has_method("rail") else null
	if rail_obj == null:
		return ""
	if rail_obj.has_method("route_summary"):
		var summary: Variant = rail_obj.call("route_summary")
		if summary is Dictionary and (summary as Dictionary).get("next_stop") is Dictionary:
			var ns: Dictionary = (summary as Dictionary)["next_stop"]
			var nm := str(ns.get("name", ""))
			if nm != "":
				if bool(ns.get("dwelling", false)):
					return "At %s · %d s" % [nm, maxi(ceili(float(ns.get("dwell_left", 0.0))), 1)]
				return "Next: %s · %d min" % [nm, maxi(int(roundf(float(ns.get("eta_s", 0.0)) / 60.0)), 1)]
	var at_st := int(rail_obj.get("at_station"))
	var dwell := float(rail_obj.get("dwell"))
	if at_st >= 0 and dwell > 0.0:
		var sts: Array = rail_obj.get("stations") as Array
		if sts != null and at_st < sts.size():
			return "At %s · %d s" % [str(sts[at_st][0]), maxi(ceili(dwell), 1)]
	var next_name := ""
	var next_d := INF
	if rail_obj.has_method("next_station"):
		var nk := int(rail_obj.call("next_station", s, 1.0 if forward else -1.0))
		if nk >= 0 and nk < _rail_stations.size():
			next_name = str(_rail_stations[nk][0])
			next_d = maxf((float(_rail_stations[nk][1]) - s) * (1.0 if forward else -1.0), 0.0)
	if next_name == "":
		for st: Array in _rail_stations:
			if not bool(st[4]):
				continue
			var d := (float(st[1]) - s) * (1.0 if forward else -1.0)
			if d > 5.0 and d < next_d:
				next_d = d
				next_name = str(st[0])
	if next_name == "":
		return ""
	var cur_mps := float(_road.call("speed_mph")) * 0.44704 if _road.has_method("speed_mph") else 0.0
	var cruise_mps := float((_road.get("params") as Dictionary).get("cruise_mph", 60.0)) * 0.44704 \
			if _road.get("params") is Dictionary else 26.8
	var eta_mps := maxf(cur_mps, maxf(cruise_mps * 0.65, 8.0))
	var mins := maxi(int(roundf(next_d / eta_mps / 60.0)), 1)
	return "Next: %s · %d min" % [next_name, mins]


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
		_label(str(p[0]), at, _unit * 0.052, _skin()["words"],
				HORIZONTAL_ALIGNMENT_LEFT if right else HORIZONTAL_ALIGNMENT_RIGHT)


## The map's look (`skin`).
func _skin() -> Dictionary:
	return SKINS.get(str(params.get("skin", "screen")), SKINS["screen"])


## A line of words on the panel, `high` metres tall.
func _label(text: String, at: Vector3, high: float, colour: Color, align: HorizontalAlignment) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.outline_size = 10
	l.outline_modulate = _skin()["outline"]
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
