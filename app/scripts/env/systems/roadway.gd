extends "res://scripts/env/systems/env_system.gd"

const Comfort := preload("res://scripts/comfort/accessibility.gd")

## A real motorway in world space, the car travelling along it (docs/environments/roadway.md): the route baked from
## open data (route_data.gd) built as true geometry in chunks (roadway/chunk_builder.gd) on worker threads, kept
## from CHUNKS_BEHIND behind the car to the view distance ahead (2.5 km in clear air, less in fog) with three levels
## of detail, freed behind it. The viewer's seat stays at the room's origin as in every room: the WORLD moves past
## the car as one rigid transform each frame, from the car's place and attitude on its lane (rebased so the numbers
## near the car stay small). Traffic (roadway/traffic.gd, the vehicle library's models), the planting plan
## (roadway/planting_plan.gd) drawn with the flora library (roadway/planter.gd), one lighting model for all of it
## (shaders/env_roadway_light.gdshaderinc; the plants and vehicles, lit by the engine, get the same sun, sky and air
## through the planter's two outdoor lights and shaders/env_air.gdshaderinc).
##
## Speed and settings (the first motorway system's parameters, so the room's options kept working): 70 mph while
## the film plays, PRESHOW_FACTOR of it before and after, none while it is paused, scaled by Motion, eased at ACCEL.
## It goes faster and nearer than the limits env_checks.gd sets for scenery that goes by:
## comfort_for() reports nothing (the note is there and in the docs).
##
## Signals and calls the room's other systems use: journey.speed, journey.progress,
## weather.rain and weather.wet (through the weather system it leads); the rain beds' external_gain under a bridge,
## bridge_whoosh and thunder_roll played; for the cabin kit (it asks for the system "motorway"): speed_mph(),
## rain_level(), wet_level(), wiper_phase(), day_level(). Also current_km(), under_bridge(), bridge_shelter(),
## matrix_active(), lightning_glow(), nearest_sign_key(), overbridge_count(), overbridge_km(i), junctions(),
## sign_schedule(direction), flow_volumes(); and for tests and tools: car_pose(), car_rates(), chunk_info(),
## settled(), set_build_sync(on), traffic(), route(), view_distance(), world().

const EnvChecks := preload("res://scripts/env/env_checks.gd")
const Route := preload("res://scripts/env/systems/roadway/route_data.gd")
const XS := preload("res://scripts/env/systems/roadway/cross_section.gd")
const Builder := preload("res://scripts/env/systems/roadway/chunk_builder.gd")
const MeshKit := preload("res://scripts/env/systems/roadway/mesh_kit.gd")
const Furniture := preload("res://scripts/env/systems/roadway/furniture.gd")
const Traffic := preload("res://scripts/env/systems/roadway/traffic.gd")
const Planter := preload("res://scripts/env/systems/roadway/planter.gd")
const FloraLibrary := preload("res://scripts/env/flora/flora_library.gd")
const ROAD_SHADER := preload("res://shaders/env_roadway_road.gdshader")
const LAND_SHADER := preload("res://shaders/env_roadway_land.gdshader")
const STRUCT_SHADER := preload("res://shaders/env_roadway_struct.gdshader")
const SIGN_SHADER := preload("res://shaders/env_roadway_sign.gdshader")
const HALO_SHADER := preload("res://shaders/env_roadway_halo.gdshader")
const HORIZON_SHADER := preload("res://shaders/env_roadway_horizon.gdshader")

const CRUISE_MPS := 31.2928
const PRESHOW_FACTOR := 0.78
const ACCEL := 1.5
const START_LEAD := 1750.0
const END_MARGIN := 1500.0
const START_JUNCTIONS := {
	"london_j1": "1",
	"chilterns_j10": "10",
	"watford_gap_j16": "16",
	"leicester_j21": "21",
	"ratcliffe_j24": "24",
	"sheffield_j33": "33",
	"leeds_j47": "47",
}
const TIME_MODES: Array[String] = ["morning", "afternoon", "golden", "dusk", "night", "progress"]
const WEATHER_MODES: Array[String] = ["mixed", "clear", "overcast", "fog", "rain", "fog_rain", "storm"]
## The car's lane: the second from the central reserve (the middle lane of three, lane 3 of four).
const CAR_LANE := 1
## The room's origin (the viewer's seat floor) over the road under the car.
const SEAT_OVER_ROAD := 0.32
## How far the road is built: ahead in clear air, behind (detail to NEAR, simpler to MID, the ribbon and the land
## beyond).
const VIEW_MAX := 2500.0
const BEHIND := 1000.0
const NEAR := 300.0
const MID := 1000.0
## A chunk is built for its next level of detail this much before it is due.
const LOD_LEAD := 160.0
## At most this many chunks build at once on worker threads; at most ADOPT_MS of a frame goes to adding them.
const MAX_TASKS := 3
const ADOPT_MS := 3.0
## The world is rebased when the car is this far from its origin.
const REBASE_M := 1200.0
## The camera's far plane while this room shows (the app's is 200 m); the room's sky `far` that puts its dome (190 m
## times it) just inside that and beyond the land (2.6 km).
const CAMERA_FAR := 3300.0
const SKY_FAR := 16.3
## The car's body: how fast its heading and pitch follow the road (a critically damped spring, rad/s).
const BODY_OMEGA := 2.2
## The comfort limits the tests hold the car to (deg/s).
const MAX_YAW_RATE := 3.0
const MAX_PITCH_RATE := 1.0
const MAX_ROLL_RATE := 1.0
## The room's detail (low, medium, high): the view distance; the plants' density and reach are the planter's.
const DETAIL_VIEW := {"low": 1800.0, "medium": 2500.0, "high": 2500.0}
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
## The time of year each season shows (flora_library.gd set_season(): 0 = 1 January).
const SEASON_PHASE := {"spring": 0.31, "summer": 0.55, "autumn": 0.785, "winter": 0.04}
## The wind, absolute (from the south-west).
const WIND_ABS := Vector3(0.62, 0.0, -0.78)


static func spec() -> Dictionary:
	return {
		"kind": "journey",
		"moves_viewer": false,
		"description": "A real motorway in world space, the car travelling along it: the M1 from London to Leeds, "
				+ "310 km, built from open data in chunks as you drive (two carriageways of the real lane count, "
				+ "slip roads, bridges, gantries and signs, lamps, earthworks, fields and farms, verges, "
				+ "hedges and woods of real plants by the season), 2.5 km of road ahead in clear "
				+ "air, traffic of real vehicles that drives by the rules, one light for day, dusk, night and "
				+ "rain. 70 mph "
				+ "while the film plays (scaled by Motion, held on pause).",
		"params": {
			"route": {"type": "enum", "values": Route.ROUTES.keys(), "default": "m1",
					"description": "which bundled route"},
			"start_at": {"type": "enum", "values": START_JUNCTIONS.keys(), "default": "chilterns_j10", "live": true,
					"description": "the junction the drive starts before"},
			"direction": {"type": "enum", "values": ["northbound", "southbound"], "default": "northbound", "live": true,
					"description": "which way along the route"},
			"time_mode": {"type": "enum", "values": TIME_MODES, "default": "golden", "live": true,
					"description": "a fixed time of day, or progress: golden hour to night across the film"},
			"weather_mode": {"type": "enum", "values": WEATHER_MODES, "default": "mixed", "live": true,
					"description": "a fixed weather, or mixed: it changes along the miles"},
			"traffic": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.72, "live": true,
					"description": "how much traffic on both carriageways"},
			"speed_scale": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "the speed's part of 70 mph (bind it to comfort.motion)"},
			"flicker_allowed": {"type": "bool", "default": true, "live": true,
					"description": "whether a thunderstorm's sheet lightning shows (a slow swell, never a flash)"},
			"headlights": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "how bright the car's own beams are when dusk, night, fog or rain calls for them"},
			"ride_height": {"type": "float", "min": 0.1, "max": 2.5, "default": SEAT_OVER_ROAD, "live": true,
					"description": "the seat floor's height over the road, metres (0.32 for a car, 1.2 for a touring coach)"},
			"lamps_ahead": {"type": "float", "min": 1.0, "max": 12.0, "default": 2.3, "live": true,
					"description": "how far ahead of the seat the headlamps stand, metres (2.3 for a car, 8.2 for a touring coach)"},
			"season": {"type": "enum", "values": SEASONS, "default": "summer", "live": true,
					"description": "the time of year: the leaves, the flowers on the verges, the crops in the fields"},
			"detail": {"type": "enum", "values": ["low", "medium", "high"], "default": "medium", "live": true,
					"description": "how much is drawn: the plants' density, how far their detail reaches, the view's depth"},
		},
		"actions": {
			"jump_km": "goes to a place on the route (args: km)",
		},
		"cost": {"draws": 300, "triangles": 700000, "lights": 3, "particles": 0, "texture_mb": 115},
	}


## This system is a windscreen at 70 mph and keeps none of the limits for scenery that goes by but
## the Motion setting; nothing is reported here (docs/environments/roadway.md, "Comfort").
static func comfort_for(_p: Dictionary) -> Array:
	return []


# --- State --------------------------------------------------------------------------------------------------------------

var _route: Route
var _xs: XS
var _root: Node3D
var _world: Node3D
var _horizon: MeshInstance3D
var _traffic: Traffic
var _planter: Planter
var _mat_road: ShaderMaterial
var _mat_land: ShaderMaterial
var _mat_struct: ShaderMaterial
var _mat_sign: ShaderMaterial
var _mat_halo: ShaderMaterial
var _mat_horizon: ShaderMaterial
var _halo_mm: MultiMesh
var _halo_mmi: MultiMeshInstance3D
var _lit_mats: Array[ShaderMaterial] = []
## Chunks: k -> {node, lod, halos, s0, s1, origin}. Pending builds: k -> lod. Finished builds waiting to be added.
var _chunks := {}
var _pending := {}
var _tasks := {}
var _done: Array = []
var _mutex := Mutex.new()
var _sync := false
var _halos_due := true
var _rebase := PackedFloat64Array([0.0, 0.0, 0.0])
var built_count := 0
var freed_count := 0
# The drive.
var _s := 0.0
var _dir := 1.0
var _side := -1
var _speed := 0.0
var _started := false
var _drive_time := 0.0
var _start_key := ""
var _dir_key := ""
var _yaw := 0.0
var _yaw_v := 0.0
var _path_h := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _rates := Vector3.ZERO
var _body_reset := true
var _car_xf := Transform3D()
# Light and weather.
var _day_level := 0.65
var _wet_level := 0.0
var _rain_level := 0.0
var _fog_density := 0.06
var _headlight_now := 0.0
var _lamp_on := 0.0
var _wiper_phase := 0.0
var _under_bridge := false
var _bridge_shelter := 1.0
var _last_bridge := -1
var _matrix_active := false
var _lightning := 0.0
var _lightning_timer := 2.0
var _next_lightning := 9.0
var _thunder_delay := -1.0
var _nearest_sign := ""
var _rng := RandomNumberGenerator.new()
var _sent := {"rain": -1.0, "wet": -1.0, "fog": -1.0, "lightning": -1.0, "dusk": -1.0, "age": 0.0}
var _look_due := true
var _sun_abs := Vector3(0.3, 0.6, 0.7)
var _view := VIEW_MAX
var _glow_bearing_sent := -999.0
var _sun_alt_sent := -999.0
var _sun_disc_sent := -999.0
var _camera_far_was := {}
var looks_sent := 0


func setup() -> void:
	_rng.seed = 20040101
	_route = Route.get_route(str(params.get("route", "m1")))
	if _route == null:
		_route = Route.get_route("m1")
	_xs = XS.new(_route)
	Furniture.models()
	_root = Node3D.new()
	_root.name = "Roadway"
	own(_root)
	_world = Node3D.new()
	_world.name = "RoadWorld"
	_root.add_child(_world)
	_make_materials()
	_make_halos()
	_make_horizon()
	_traffic = Traffic.new()
	_traffic.name = "Traffic"
	_world.add_child(_traffic)
	_traffic.setup(_route, _xs)
	_planter = Planter.new()
	_planter.name = "Plants"
	_world.add_child(_planter)
	_planter.setup(_detail())
	# Every plant's levels and textures now, in the room's load, not when they first come into view.
	var keys: Array = []
	for id: String in FloraLibrary.ids():
		keys.append(id)
		if str(FloraLibrary.info(id).get("kind", "")) == "tree":
			keys.append(id + "@wood")
	_planter.preload_plants(keys)
	_apply_start(true)
	_step_weather(0.0)
	_update_car(0.0)
	# The chunks round the car now, so the first frame has a road (the rest come from the workers).
	_build_now(1)
	_update_world()


func _make_materials() -> void:
	_mat_road = ShaderMaterial.new()
	_mat_road.shader = ROAD_SHADER
	_mat_land = ShaderMaterial.new()
	_mat_land.shader = LAND_SHADER
	_mat_struct = ShaderMaterial.new()
	_mat_struct.shader = STRUCT_SHADER
	_mat_sign = ShaderMaterial.new()
	_mat_sign.shader = SIGN_SHADER
	_mat_sign.set_shader_parameter("sign_atlas", _route.sign_tex)
	_lit_mats = [_mat_road, _mat_land, _mat_struct, _mat_sign]


func _make_halos() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_mat_halo = ShaderMaterial.new()
	_mat_halo.shader = HALO_SHADER
	_halo_mm = MultiMesh.new()
	_halo_mm.transform_format = MultiMesh.TRANSFORM_3D
	_halo_mm.use_colors = true
	_halo_mm.use_custom_data = true
	_halo_mm.mesh = q
	_halo_mm.instance_count = 600
	_halo_mm.visible_instance_count = 0
	_halo_mmi = MultiMeshInstance3D.new()
	_halo_mmi.name = "RoadwayHalos"
	_halo_mmi.multimesh = _halo_mm
	_halo_mmi.material_override = _mat_halo
	_halo_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo_mmi.custom_aabb = AABB(Vector3(-5000, -800, -5000), Vector3(10000, 1600, 10000))
	_halo_mmi.set_meta("instances", 0)
	_halo_mmi.add_to_group("env_outside")
	_world.add_child(_halo_mmi)


## A ring round the car beyond the furthest land, the air's colour, from below the land up to the horizon's line.
func _make_horizon() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 2900.0
	var segs := 64
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0) * r, -400.0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, -400.0, sin(a1) * r)
		var q0 := Vector3(cos(a0) * r, 1.0, sin(a0) * r)
		var q1 := Vector3(cos(a1) * r, 1.0, sin(a1) * r)
		for v: Array in [[p0, 0.0], [q0, 1.0], [q1, 1.0], [p0, 0.0], [q1, 1.0], [p1, 0.0]]:
			st.set_uv(Vector2(0.0, float(v[1])))
			st.add_vertex(v[0])
	_mat_horizon = ShaderMaterial.new()
	_mat_horizon.shader = HORIZON_SHADER
	_horizon = MeshInstance3D.new()
	_horizon.name = "RoadwayHorizon"
	_horizon.mesh = st.commit()
	_horizon.material_override = _mat_horizon
	_horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# No check that casts rays reads it (it is a band 2.9 km round the seat, nothing in the room).
	_horizon.add_to_group(EnvChecks.PLACED_IN_SHADER)
	_root.add_child(_horizon)


# --- Settings -----------------------------------------------------------------------------------------------------------

func _apply_start(force := false) -> void:
	var sk := str(params.get("start_at", "chilterns_j10"))
	var dk := str(params.get("direction", "northbound"))
	if not force and sk == _start_key and dk == _dir_key:
		return
	_start_key = sk
	_dir_key = dk
	_dir = -1.0 if dk == "southbound" else 1.0
	_side = -1 if _dir > 0.0 else 1
	var at := float(_route.junctions.get(str(START_JUNCTIONS.get(sk, "10")), 38873.0))
	_go_to(at - _dir * START_LEAD)


## The car at a chainage: the road round it built afresh, the traffic set up again.
func _go_to(s_m: float) -> void:
	_s = clampf(s_m, END_MARGIN, _route.length - END_MARGIN)
	_last_bridge = -1
	_look_due = true
	_body_reset = true
	_clear_chunks()
	_planter.clear()
	_rebase = PackedFloat64Array([0.0, 0.0, 0.0])
	var p := _route.pose(_s)
	_rebase = PackedFloat64Array([p[0], p[1], p[2]])
	_traffic.spawn_ahead = _view + 100.0
	_traffic.reset(_s, _side, CAR_LANE, clampf(float(params.get("traffic", 0.72)), 0.0, 1.0))


func _param_changed(param: String, _value: Variant) -> void:
	if _root == null:
		return
	match param:
		"start_at", "direction":
			_apply_start(false)
			_update_car(0.0)
			_build_now(1)
			_update_world()
		"time_mode", "weather_mode":
			_look_due = true
			_step_weather(0.0)
		"traffic":
			_traffic.reset(_s, _side, CAR_LANE, clampf(float(params.get("traffic", 0.72)), 0.0, 1.0))
		"headlights", "flicker_allowed", "lamps_ahead":
			_look_due = true
			_step_weather(0.0)
		"ride_height":
			_look_due = true
			_update_car(0.0)
			_step_weather(0.0)
			_update_world()
		"season", "detail":
			_planter.set_detail(_detail())
			_clear_chunks()
			_look_due = true
			_step_weather(0.0)
			_build_now(1)
			_update_world()


func _detail() -> String:
	var d := str(params.get("detail", "medium"))
	return d if DETAIL_VIEW.has(d) else "medium"


func _season() -> String:
	var s := str(params.get("season", "summer"))
	return s if SEASON_PHASE.has(s) else "summer"


## A chunk builder with the room's planting settings.
func _builder() -> Builder:
	var b := Builder.new(_route, _xs)
	b.season = SEASONS.find(_season())
	b.density = float(Planter.DETAIL[_detail()]["density"])
	return b


func act(action: String, args: Dictionary) -> void:
	if action == "jump_km":
		_go_to(float(args.get("km", 37.4)) * 1000.0)
		_step_weather(0.0)
		_update_car(0.0)
		_build_now(1)
		_update_world()


# --- The frame ----------------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	if Comfort.reduced:
		delta = 0.0
		_speed = 0.0
	var dt := clampf(delta, 0.0, 0.2)
	_drive_time += dt
	var motion := clampf(float(params.get("speed_scale", 1.0)), 0.0, 1.0)
	if Comfort.reduced or motion < EnvChecks.FLOW_MOTION_FLOOR:
		motion = 0.0
	var state := "preshow"
	if host != null and host.get("timeline") != null:
		state = str(host.timeline.state)
	var want := 0.0
	if state in ["starting", "playing", "credits"]:
		want = CRUISE_MPS * motion
	elif state != "paused":
		want = CRUISE_MPS * PRESHOW_FACTOR * motion
	if not _started:
		_speed = want
		_started = true
	else:
		_speed = move_toward(_speed, want, ACCEL * dt)
	_s += _dir * _speed * dt
	if _s > _route.length - END_MARGIN:
		_go_to(END_MARGIN + 200.0)
	elif _s < END_MARGIN:
		_go_to(_route.length - END_MARGIN - 200.0)
	_step_weather(dt)
	_step_bridges(dt)
	_update_car(dt)
	# The wind on the plants: from the south-west, in the room's frame (the world turns under the car).
	if _world != null and _world.is_inside_tree():
		var wg := _world.global_transform.basis * WIND_ABS
		FloraLibrary.set_wind(Vector2(wg.x, wg.z), clampf(0.25 + _rain_level * 0.5 + _fog_density * 0.2, 0.0, 1.0), dt)
	# The traffic in the car's time.
	_traffic.spawn_ahead = _view + 100.0
	_traffic.step(dt * _speed / CRUISE_MPS, _s)
	_stream()
	_update_world()
	if host != null and host.signals != null:
		var vals: Dictionary = host.signals.values
		vals["journey.speed"] = clampf(_speed / CRUISE_MPS, 0.0, 1.0)
		vals["journey.progress"] = clampf(_s / maxf(_route.length, 1.0), 0.0, 1.0)
		vals["journey.daylight"] = smoothstep(0.03, 0.85, _day_level) * lerpf(0.65, 1.0, _bridge_shelter)
		if host.system("weather") == null:
			vals["weather.rain"] = _rain_level
			vals["weather.wet"] = _wet_level


## The car's place and attitude: on its lane's line at road level, its heading, pitch and roll following the road
## as a car's body does (a critically damped spring), never snapping.
func _update_car(dt: float) -> void:
	var x := XS.lane_x(_side, CAR_LANE)
	var h := _route.heading_at(_s) + (PI if _dir < 0.0 else 0.0)
	# Pitch from the road's rise over the car's wheelbase; roll from the crossfall (the nearside is lower).
	var y_front := _xs.surface_y(_s + _dir * 1.4, absf(x))
	var y_back := _xs.surface_y(_s - _dir * 1.4, absf(x))
	var pitch := atan2(y_front - y_back, 2.8)
	var roll := atan(XS.CROSSFALL)
	if _body_reset or dt <= 0.0:
		if _body_reset:
			_yaw = h
			_path_h = h
			_pitch = pitch
			_roll = roll
			_yaw_v = 0.0
			_pitch_v = 0.0
			_roll_v = 0.0
			_body_reset = false
	else:
		var w := BODY_OMEGA
		var target_yaw := _yaw + wrapf(h - _yaw, -PI, PI)
		var path_rate := wrapf(h - _path_h, -PI, PI) / dt
		_path_h = h
		var a := w * w * (target_yaw - _yaw) + 2.0 * w * (path_rate - _yaw_v)
		_yaw_v += a * dt
		_yaw += _yaw_v * dt
		var ap := w * w * (pitch - _pitch) - 2.0 * w * _pitch_v
		_pitch_v += ap * dt
		_pitch += _pitch_v * dt
		var ar := w * w * (roll - _roll) - 2.0 * w * _roll_v
		_roll_v += ar * dt
		_roll += _roll_v * dt
	_rates = Vector3(rad_to_deg(_yaw_v), rad_to_deg(_pitch_v), rad_to_deg(_roll_v))
	var pt := _route.point(_s, x)
	var y := _xs.surface_y(_s, absf(x))
	var basis := Basis(Vector3.UP, -_yaw) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)
	var road_pt := Vector3(pt[0] - _rebase[0], y - _rebase[1], pt[1] - _rebase[2])
	var ride_h := float(params.get("ride_height", SEAT_OVER_ROAD))
	_car_xf = Transform3D(basis, road_pt + basis * Vector3(0.0, ride_h, 0.0))
	if road_pt.length() > REBASE_M:
		_do_rebase(pt[0], y, pt[1])


func _do_rebase(x: float, y: float, z: float) -> void:
	var shift := Vector3(x - _rebase[0], y - _rebase[1], z - _rebase[2])
	_rebase = PackedFloat64Array([x, y, z])
	for k: int in _chunks:
		var c: Dictionary = _chunks[k]
		var o: PackedFloat64Array = c["origin"]
		(c["node"] as Node3D).position = Vector3(o[0] - x, o[1] - y, o[2] - z)
	_car_xf.origin -= shift
	_halos_due = true
	_planter.rebased(_rebase)


## The world under the car: one transform for all of it; the lights that follow the car's attitude.
func _update_world() -> void:
	if _world == null:
		return
	_world.transform = _car_xf.affine_inverse()
	_ensure_far()
	# Only change the live planter bands. Changing the document's detail here
	# would discard the road and rebuild its chunks while the viewer is moving.
	var step := quality_step()
	var plants := "low" if step >= 2 else _detail()
	if _planter.detail != plants:
		_planter.set_detail(plants)
	if _sync:
		_planter.update_now(_car_xf.origin, _rebase)
	else:
		_planter.update(_car_xf.origin, _rebase)
	if _halos_due:
		_rebuild_halos()
	_traffic.draw(_rebase, _car_xf.origin, step)
	# The sun stays where it is in the sky; the car turns under it.
	var room_xf := _root.global_transform if _root.is_inside_tree() else Transform3D()
	var sun_room := _car_xf.basis.inverse() * _sun_abs
	var sun_world := (room_xf.basis * sun_room).normalized()
	var inv := Projection(room_xf.affine_inverse())
	for m: ShaderMaterial in _lit_mats:
		m.set_shader_parameter("rw_sun_dir", sun_world)
		m.set_shader_parameter("rw_room_inv", inv)
	_follow_sky()


## The camera's far plane out to CAMERA_FAR while this room shows (put back when it goes). The room's sky is drawn
## beyond the land by its own `far` (sky.gd; the room document gives it SKY_FAR).
func _ensure_far() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and cam.far < CAMERA_FAR:
		_camera_far_was[cam.get_instance_id()] = cam.far
		cam.far = CAMERA_FAR


func _exit_tree() -> void:
	# The air back to clear for the next room's plants and vehicles.
	RenderingServer.global_shader_parameter_set("env_air_fog", Vector4(0.6, 0.65, 0.7, 0.0))
	for id: int in _camera_far_was:
		var cam := instance_from_id(id) as Camera3D
		if cam != null:
			cam.far = float(_camera_far_was[id])
	_camera_far_was.clear()
	for k: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(int(_tasks[k]))
	_tasks.clear()


# --- Chunks ---------------------------------------------------------------------------------------------------------------

## The level of detail a chunk wants with the car at s: 0 within NEAR, 1 within MID, 2 beyond (-1: not wanted).
func _wanted_lod(k: int) -> int:
	var s0 := k * Builder.CHUNK
	var s1 := s0 + Builder.CHUNK
	var ahead_near := (s0 - _s) * _dir
	var ahead_far := (s1 - _s) * _dir
	var lo := minf(ahead_near, ahead_far)
	var hi := maxf(ahead_near, ahead_far)
	if hi < -BEHIND or lo > _view + Builder.CHUNK * 0.5:
		return -1
	var dist := 0.0 if lo <= 0.0 and hi >= 0.0 else minf(absf(lo), absf(hi))
	if hi < 0.0:
		dist = absf(hi)
	if dist <= NEAR + LOD_LEAD:
		return 0
	if dist <= MID + LOD_LEAD:
		return 1
	return 2


func _wanted_range() -> Vector2i:
	var a := _s - _dir * BEHIND
	var b := _s + _dir * (_view + Builder.CHUNK * 0.5)
	var lo := clampi(int(floor(minf(a, b) / Builder.CHUNK)), 0, int(_route.length / Builder.CHUNK))
	var hi := clampi(int(floor(maxf(a, b) / Builder.CHUNK)), 0, int(_route.length / Builder.CHUNK))
	return Vector2i(lo, hi)


## Chunks built, upgraded and freed as the car goes; finished builds added within ADOPT_MS of the frame.
func _stream() -> void:
	var rng := _wanted_range()
	# Free what is out of range.
	for k: int in _chunks.keys():
		if k < rng.x - 1 or k > rng.y + 1:
			_free_chunk(k)
	if _sync:
		_build_now(0)
		return
	# Adopt finished builds.
	var t0 := Time.get_ticks_usec()
	while true:
		_mutex.lock()
		var res: Variant = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if res == null:
			break
		var r: Dictionary = res
		var k := int(r["k"])
		if _tasks.has(k):
			WorkerThreadPool.wait_for_task_completion(int(_tasks[k]))
			_tasks.erase(k)
		_pending.erase(k)
		if k >= rng.x - 1 and k <= rng.y + 1:
			_adopt(r)
		if (Time.get_ticks_usec() - t0) / 1000.0 > ADOPT_MS:
			break
	# Ask for what is wanted, nearest first.
	var order: Array = []
	for k in range(rng.x, rng.y + 1):
		var want := _wanted_lod(k)
		if want < 0:
			continue
		var have: int = (_chunks[k]["lod"] as int) if _chunks.has(k) else 99
		# A chunk built at once without its plants (a start, a jump) is built again with them.
		var bare := _chunks.has(k) and not bool(_chunks[k]["planted"])
		if (want < have or bare) and not _pending.has(k):
			order.append([absf((k + 0.5) * Builder.CHUNK - _s), k, mini(want, have)])
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for o: Array in order:
		if _tasks.size() >= MAX_TASKS:
			break
		var k: int = o[1]
		var lod: int = o[2]
		_pending[k] = lod
		_tasks[k] = WorkerThreadPool.add_task(_build_task.bind(k, lod, _builder()), false, "roadway chunk")


func _build_task(k: int, lod: int, b: Builder) -> void:
	var r := b.build(k, lod)
	_mutex.lock()
	_done.append(r)
	_mutex.unlock()


## Builds on this thread every chunk that is wanted and not there at its level (sync), or (at a start or a jump)
## just enough that the first frame has a road: the car's chunk at `lod_floor`, the others within NEAR at level 2,
## without their plants (the planting plan is most of a chunk's time); the workers bring the rest, and these again
## with their plants, within a second or so.
func _build_now(lod_floor: int) -> void:
	var rng := _wanted_range()
	var car_k := int(floor(_s / Builder.CHUNK))
	for k in range(rng.x, rng.y + 1):
		var want := _wanted_lod(k)
		if want < 0:
			continue
		if not _sync and absf((k + 0.5) * Builder.CHUNK - _s) > NEAR + Builder.CHUNK * 0.5:
			continue
		if not _sync:
			want = maxi(want, lod_floor if k == car_k else 2)
		var have: int = (_chunks[k]["lod"] as int) if _chunks.has(k) else 99
		if want < have and not _pending.has(k):
			var b := _builder()
			b.plants = _sync
			_adopt(b.build(k, want))


## A finished build into the world: its meshes, one node; the old version of the chunk freed.
func _adopt(r: Dictionary) -> void:
	var k := int(r["k"])
	if _chunks.has(k) and (int(_chunks[k]["lod"]) < int(r["lod"]) or int(_chunks[k]["lod"]) == int(r["lod"])
			and (bool(_chunks[k]["planted"]) or not bool(r["planted"]))):
		return
	var node := Node3D.new()
	node.name = "Chunk_%d" % k
	var o: PackedFloat64Array = r["origin"]
	node.position = Vector3(o[0] - _rebase[0], o[1] - _rebase[1], o[2] - _rebase[2])
	for part: Array in [["road", _mat_road], ["land", _mat_land], ["struct", _mat_struct], ["signs", _mat_sign]]:
		var kit: MeshKit = r[part[0]]
		if kit == null or kit.is_empty():
			continue
		var mesh := ArrayMesh.new()
		kit.commit(mesh, part[1])
		var mi := MeshInstance3D.new()
		mi.name = str(part[0]).capitalize()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	if _chunks.has(k):
		_free_chunk(k, false)
	_world.add_child(node)
	_planter.add_chunk(k, o, r["flora"])
	node.set_meta("flora", r["flora"])
	_chunks[k] = {"node": node, "lod": int(r["lod"]), "halos": r["halos"], "origin": o, "s0": float(r["s0"]),
			"s1": float(r["s1"]), "ms": float(r["ms"]), "planted": bool(r["planted"])}
	built_count += 1
	_halos_due = true


func _free_chunk(k: int, count := true) -> void:
	if not _chunks.has(k):
		return
	var n: Node = _chunks[k]["node"]
	n.get_parent().remove_child(n)
	n.free()
	_chunks.erase(k)
	_planter.remove_chunk(k)
	if count:
		freed_count += 1
	_halos_due = true


func _clear_chunks() -> void:
	for k: int in _chunks.keys():
		_free_chunk(k)
	_mutex.lock()
	_done.clear()
	_mutex.unlock()
	for k: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(int(_tasks[k]))
	_tasks.clear()
	_pending.clear()
	_mutex.lock()
	_done.clear()
	_mutex.unlock()


## The lamps' glows of every chunk, in the world's frame.
func _rebuild_halos() -> void:
	_halos_due = false
	var i := 0
	for k: int in _chunks:
		var c: Dictionary = _chunks[k]
		var base: Vector3 = (c["node"] as Node3D).position
		for h: Array in c["halos"]:
			if i >= _halo_mm.instance_count:
				break
			var col: Color = h[1]
			var beacon := col.g < 0.2 and col.r > 0.9
			_halo_mm.set_instance_transform(i, Transform3D(Basis(), base + (h[0] as Vector3)))
			_halo_mm.set_instance_color(i, col)
			_halo_mm.set_instance_custom_data(i, Color(float(h[2]) * (1.6 if not beacon else 2.0),
					0.0 if beacon else 1.0, 0.0, 0.0))
			i += 1
	_halo_mm.visible_instance_count = i
	_halo_mmi.set_meta("instances", i)


# --- Time of day, weather, the look --------------------------------------

func _step_weather(dt: float) -> void:
	var tm := str(params.get("time_mode", "golden"))
	var film_prog := 0.0
	if host != null and host.signals != null:
		film_prog = float(host.signals.values.get("film.progress", 0.0))
	var hour := 18.6
	var dusk := 0.42
	var sun_hour := 17.4
	match tm:
		"morning":
			hour = 8.4
			dusk = 0.04
			sun_hour = 8.4
		"afternoon":
			hour = 14.2
			dusk = 0.0
			sun_hour = 14.2
		"golden":
			hour = 18.7
			dusk = 0.36
			sun_hour = 17.45
		"dusk":
			hour = 20.6
			dusk = 0.84
			sun_hour = 18.4
		"night":
			hour = 22.8
			dusk = 1.0
			sun_hour = 23.0
		"progress":
			var p := film_prog
			if p <= 0.005:
				p = pingpong(_drive_time / 1200.0, 1.0)
			hour = lerpf(17.8, 22.8, p)
			dusk = smoothstep(0.08, 0.78, p)
			sun_hour = lerpf(17.0, 19.0, p)
	var wm := str(params.get("weather_mode", "mixed"))
	var target_rain := 0.0
	var target_wet := 0.0
	var target_fog := 0.04
	var clouds := 0.48
	var is_storm := false
	match wm:
		"clear":
			target_fog = 0.025
			clouds = 0.24
		"overcast":
			target_wet = 0.18
			target_fog = 0.085
			clouds = 0.78
		"fog":
			target_rain = 0.05
			target_wet = 0.35
			target_fog = 0.48
			clouds = 0.86
		"rain":
			target_rain = 0.72
			target_wet = 0.92
			target_fog = 0.19
			clouds = 0.88
		"fog_rain":
			target_rain = 0.72
			target_wet = 0.95
			target_fog = 0.42
			clouds = 0.92
		"storm":
			target_rain = 1.0
			target_wet = 1.0
			target_fog = 0.28
			clouds = 0.96
			is_storm = true
		"mixed":
			var w_phase := sin(_s * 0.00018 + 3.4) * 0.5 + 0.5
			var v_mist_here := _route.mist_at(_s)
			target_rain = smoothstep(0.58, 0.92, w_phase) * 0.78
			target_wet = smoothstep(0.45, 0.82, w_phase) * 0.88
			target_fog = 0.04 + v_mist_here * 0.14 + target_rain * 0.12
			clouds = 0.36 + w_phase * 0.52
	if dt > 0.0:
		_rain_level = move_toward(_rain_level, target_rain, dt * 0.35)
		_wet_level = move_toward(_wet_level, target_wet, dt * 0.25)
		_fog_density = move_toward(_fog_density, target_fog, dt * 0.25)
	else:
		_rain_level = target_rain
		_wet_level = target_wet
		_fog_density = target_fog
	_matrix_active = wm == "fog" or wm == "storm" or _fog_density > 0.34 or _rain_level > 0.88
	if _rain_level > 0.08 and dt > 0.0:
		_wiper_phase = fposmod(_wiper_phase + dt * lerpf(0.55, 0.95, _rain_level), 1.0)
	elif _rain_level <= 0.08:
		_wiper_phase = move_toward(_wiper_phase, 0.0, dt * 0.8)
	if is_storm and bool(params.get("flicker_allowed", true)) and dt > 0.0:
		_lightning_timer += dt
		if _lightning_timer >= _next_lightning:
			_lightning_timer = 0.0
			_next_lightning = _rng.randf_range(11.0, 18.0)
			_thunder_delay = _rng.randf_range(2.2, 3.8)
		_lightning = 0.0
		if _lightning_timer < 1.15:
			_lightning = smoothstep(0.0, 0.25, _lightning_timer) * (1.0 - smoothstep(0.28, 1.15, _lightning_timer))
		if _thunder_delay > 0.0:
			_thunder_delay -= dt
			if _thunder_delay <= 0.0:
				_play("thunder_roll")
	else:
		_lightning = move_toward(_lightning, 0.0, dt * 2.5) if dt > 0.0 else 0.0
	var storm_dim := 1.0 - (0.42 if is_storm else _rain_level * 0.26)
	_day_level = clampf((1.0 - dusk * 0.92) * storm_dim, 0.06, 1.0)
	_headlight_now = float(params.get("headlights", 1.0)) * clampf(
			smoothstep(0.55, 0.14, _day_level) + _fog_density * 1.4 + _rain_level * 0.65, 0.0, 1.0)
	_lamp_on = clampf(1.0 - smoothstep(0.16, 0.66, _day_level) + _fog_density * 0.85, 0.0, 1.0)
	var vis := visibility()
	_view = clampf(vis * 1.25 + 250.0, 600.0, float(DETAIL_VIEW[_detail()]))
	var w_sys: Node = host.system("weather") if host != null else null
	if w_sys != null and w_sys.has_method("lead"):
		# The rain is out of doors: lit by the day (weather.gd lead()).
		w_sys.call("lead", _rain_level, _wet_level, Vector3(0.72, 0.82, 1.0) * (0.12 + 0.75 * _day_level))
	_sent["age"] = float(_sent["age"]) + dt
	if _look_due or absf(_rain_level - float(_sent["rain"])) > 0.004 or absf(_wet_level - float(_sent["wet"])) > 0.004 \
			or absf(_fog_density - float(_sent["fog"])) > 0.003 or absf(_lightning - float(_sent["lightning"])) > 0.002 \
			or absf(dusk - float(_sent["dusk"])) > 0.002 or float(_sent["age"]) > 0.5:
		_sent = {"rain": _rain_level, "wet": _wet_level, "fog": _fog_density, "lightning": _lightning, "dusk": dusk,
				"age": 0.0}
		_look_due = false
		_send_look(tm, hour, dusk, clouds, storm_dim, sun_hour)


## How far one sees (m), from the weather's haze (Koschmieder's 3.9 / extinction): 25 km clear, 150 m in fog.
func visibility() -> float:
	var table: Array = [[0.025, 25000.0], [0.085, 8000.0], [0.19, 1800.0], [0.28, 900.0], [0.48, 150.0]]
	var f := _fog_density
	if f <= table[0][0]:
		return table[0][1]
	for i in table.size() - 1:
		var a: Array = table[i]
		var b: Array = table[i + 1]
		if f <= float(b[0]):
			var t := (f - float(a[0])) / (float(b[0]) - float(a[0]))
			return exp(lerpf(log(float(a[1])), log(float(b[1])), t))
	return table[table.size() - 1][1]


## The sun's direction in the world frame (x east, y up, z south) at a solar hour, for the route's latitude near
## the equinox (the room's sky has day 265).
static func sun_direction(sun_hour: float) -> Vector3:
	var lat := deg_to_rad(52.3)
	var decl := deg_to_rad(-0.6)
	var ha := deg_to_rad(15.0 * (sun_hour - 12.0))
	var alt := asin(sin(lat) * sin(decl) + cos(lat) * cos(decl) * cos(ha))
	var az := atan2(sin(ha), cos(ha) * sin(lat) - tan(decl) * cos(lat)) + PI
	return Vector3(sin(az) * cos(alt), sin(alt), -cos(az) * cos(alt)).normalized()


func _send_look(tm: String, hour: float, dusk: float, clouds: float, storm_dim: float, sun_hour: float) -> void:
	looks_sent += 1
	var sky_top := Color(0.14, 0.34, 0.64).lerp(Color(0.05, 0.07, 0.13), dusk)
	var sky_low := Color(0.56, 0.68, 0.80).lerp(Color(0.12, 0.13, 0.17), dusk)
	var sun_col := Color(1.0, 0.95, 0.86)
	if tm == "golden" or (tm == "progress" and dusk > 0.15 and dusk < 0.72):
		sky_top = Color(0.14, 0.24, 0.48).lerp(Color(0.07, 0.09, 0.18), dusk)
		sky_low = Color(0.92, 0.56, 0.30).lerp(Color(0.22, 0.16, 0.18), dusk)
		sun_col = Color(1.0, 0.68, 0.36)
	elif tm == "dusk":
		sky_top = Color(0.06, 0.09, 0.20)
		sky_low = Color(0.32, 0.22, 0.24)
		sun_col = Color(0.86, 0.44, 0.24)
	elif tm == "night":
		sky_top = Color(0.03, 0.04, 0.09)
		sky_low = Color(0.09, 0.095, 0.13)
		sun_col = Color(0.24, 0.28, 0.42)
	elif tm == "morning":
		sun_col = Color(1.0, 0.90, 0.76)
	var grey_sky := Color(0.46, 0.50, 0.54).lerp(Color(0.10, 0.11, 0.14), dusk) * storm_dim
	var overcast := clampf(clouds * 0.55 + _fog_density * 0.85 + _rain_level * 0.35, 0.0, 0.85)
	sky_top = sky_top.lerp(grey_sky * 0.72, overcast)
	sky_low = sky_low.lerp(grey_sky * 1.05, overcast)
	var night_dim := lerpf(0.3, 1.0, smoothstep(0.06, 0.5, _day_level))
	night_dim *= lerpf(1.0, lerpf(0.5, 1.0, smoothstep(0.06, 0.5, _day_level)), overcast)
	sky_top *= night_dim
	sky_low *= night_dim
	if _lightning > 0.01:
		sky_top = sky_top.lerp(Color(0.55, 0.64, 0.84), _lightning * 0.65)
		sky_low = sky_low.lerp(Color(0.62, 0.68, 0.80), _lightning * 0.55)
	var fog_col := sky_low.lerp(Color(0.56, 0.59, 0.62) * (0.20 + 0.80 * _day_level) * night_dim, _fog_density * 0.65)
	var sky_sys: Node = host.system("sky") if host != null else null
	if sky_sys != null:
		var open_sky := clampf(1.0 - overcast * 1.25, 0.0, 1.0)
		var dark := smoothstep(0.55, 0.95, dusk)
		var glow_level := (0.04 if tm == "night" else lerpf(0.0, 0.55, smoothstep(0.1, 0.6, dusk))) * (1.0 - overcast * 0.8)
		var cloud_glow := Color(1.0, 0.62, 0.32).lerp(Color(0.72, 0.80, 1.0), clampf(_lightning * 2.0, 0.0, 1.0))
		var sets := {
			"hour": hour, "dusk": dusk, "clouds": clouds,
			"stars": dark * open_sky, "milky_way": 0.08 * dark * open_sky, "moon": 0.38 * open_sky,
			"afterglow": 0.30 if tm in ["golden", "dusk"] else (0.2 * smoothstep(0.1, 0.5, dusk) if tm == "progress" else 0.0),
			"glow": [0.92, 0.54, 0.28] if tm in ["golden", "dusk", "progress"] else _rgb(sky_low),
			"twilight_zenith": _rgb(sky_top), "twilight_horizon": _rgb(sky_low),
			"night_zenith": _rgb(sky_top * 0.72), "night_horizon": _rgb(sky_low * 0.82),
			"cloud_colour": _rgb(grey_sky * 0.88), "cloud_glow": _rgb(cloud_glow),
			"cloud_glow_level": clampf(glow_level + _lightning * 0.85, 0.0, 1.0),
			"ground": _rgb(fog_col * 0.9),
		}
		if sky_sys.has_method("set_params"):
			sky_sys.call("set_params", sets)
		else:
			for k: String in sets:
				sky_sys.call("set_param", k, sets[k])
	# This system's light: the sun where the hour puts it (none below the horizon), the sky's hemisphere, the air.
	_sun_abs = sun_direction(sun_hour)
	var sun_up := smoothstep(-0.02, 0.12, _sun_abs.y)
	var sun_strength := 1.75 * sun_up * (1.0 - overcast * 0.92) * storm_dim
	if tm == "golden":
		sun_strength *= 0.8
	var sun_lin := sun_col.srgb_to_linear()
	var top_lin := sky_top.srgb_to_linear()
	var low_lin := sky_low.srgb_to_linear()
	var day := smoothstep(0.06, 0.9, _day_level)
	# The sky's light: the dome's colours, brighter by day (a blue sky lights the land at about a quarter of the
	# sun's strength, a grey one is most of the light); after dark a faint moonlit grey.
	var amb := lerpf(0.9, 2.1, overcast) * day
	var sky_up := Vector3(top_lin.r * 0.45 + low_lin.r * 0.55, top_lin.g * 0.45 + low_lin.g * 0.55,
			top_lin.b * 0.45 + low_lin.b * 0.55) * amb + Vector3(0.010, 0.012, 0.018)
	var sky_lo := Vector3(low_lin.r * 0.5 + 0.03, low_lin.g * 0.55 + 0.04, low_lin.b * 0.4 + 0.02) * amb * 0.6 \
			+ Vector3(0.005, 0.006, 0.008)
	var fog_lin := fog_col.srgb_to_linear()
	var fog_k := 3.912 / visibility()
	# The plants and the traffic (lit by the engine): the same sun and sky through the outdoor lights, the same air.
	var sky_fill := sky_up * 0.75 + sky_lo * 0.55
	var fill_e := maxf(maxf(sky_fill.x, sky_fill.y), maxf(sky_fill.z, 0.0001))
	var fill_col := Color(sky_fill.x / fill_e, sky_fill.y / fill_e, sky_fill.z / fill_e).linear_to_srgb()
	_planter.set_light(_sun_abs, sun_col, sun_strength, fill_col, fill_e, _lamp_on * 1.15)
	RenderingServer.global_shader_parameter_set("env_air_fog", Vector4(fog_lin.r, fog_lin.g, fog_lin.b, fog_k))
	RenderingServer.global_shader_parameter_set("env_wet", _wet_level)
	FloraLibrary.set_wet(_wet_level)
	FloraLibrary.set_season(float(SEASON_PHASE[_season()]))
	_traffic.set_look(clampf(1.0 - smoothstep(0.12, 0.55, _day_level), 0.0, 1.0), _headlight_now,
			clampf((1.0 - _day_level) * 1.1 + _fog_density * 0.9, 0.0, 1.2), _wet_level)
	var ride_h := float(params.get("ride_height", SEAT_OVER_ROAD))
	var lamps_ahead := float(params.get("lamps_ahead", 2.3))
	var half_w := 0.95 if lamps_ahead > 5.0 else 0.72
	# The lamps in the room's frame, whose origin is the seat (ride_height over the road): a car's 0.68 m over the
	# road, a higher cab's a third of its rise higher (a coach's about 1 m), less the seat's own rise.
	var rise := clampf(ride_h - SEAT_OVER_ROAD, 0.0, 1.5)
	var lamp_y := 0.36 + rise * 0.35 - rise
	var head_l := Vector3(-half_w, lamp_y, -lamps_ahead)
	var head_r := Vector3(half_w, lamp_y, -lamps_ahead)
	for m: ShaderMaterial in _lit_mats:
		m.set_shader_parameter("rw_sun_col", Vector3(sun_lin.r, sun_lin.g, sun_lin.b) * sun_strength)
		m.set_shader_parameter("rw_sky_up", sky_up)
		m.set_shader_parameter("rw_sky_low", sky_lo)
		m.set_shader_parameter("rw_fog_col", Vector3(fog_lin.r, fog_lin.g, fog_lin.b))
		m.set_shader_parameter("rw_fog_k", fog_k)
		m.set_shader_parameter("rw_lamps", _lamp_on)
		m.set_shader_parameter("rw_head", _headlight_now)
		m.set_shader_parameter("rw_head_l", head_l)
		m.set_shader_parameter("rw_head_r", head_r)
		m.set_shader_parameter("rw_wet", _wet_level * _bridge_dry())
		m.set_shader_parameter("rw_lightning", _lightning)
	var night := clampf(1.0 - smoothstep(0.12, 0.55, _day_level), 0.0, 1.0)
	_mat_struct.set_shader_parameter("night", night)
	_mat_sign.set_shader_parameter("signals_on", 1.0 if _matrix_active else 0.0)
	_mat_halo.set_shader_parameter("halo_level", clampf(night * 1.1 + _fog_density * 0.9, 0.0, 1.25))
	_mat_halo.set_shader_parameter("lamps_on", _lamp_on)
	_mat_halo.set_shader_parameter("fog_k", fog_k)
	_mat_horizon.set_shader_parameter("fog_col", Vector3(fog_lin.r, fog_lin.g, fog_lin.b))
	_mat_horizon.set_shader_parameter("sky_low", Vector3(low_lin.r, low_lin.g, low_lin.b))
	_glow_bearing_sent = -999.0
	_sun_alt_sent = -999.0
	_sun_disc_sent = -999.0


## The road under a bridge stays dry (not quite: the spray).
func _bridge_dry() -> float:
	return 1.0


static func _rgb(c: Color) -> Array:
	return [c.r, c.g, c.b]


## The sky stays where it is in the world (its glow where the sun is, its clouds and stars too) as the car turns.
func _follow_sky() -> void:
	var sky_sys: Node = host.system("sky") if host != null else null
	if sky_sys == null:
		return
	var facing := float(sky_sys.get("params").get("facing", 15.0)) if sky_sys.get("params") is Dictionary else 15.0
	# The sky's own frame has the room's front facing `facing`; turned to the compass, then by the car, the whole
	# sky (clouds and stars too) stays where it is in the world while the car turns under it.
	sky_sys.call("set_turn", _car_xf.basis.inverse() * Basis(Vector3.UP, -deg_to_rad(facing)))
	var b := fposmod(rad_to_deg(atan2(_sun_abs.x, -_sun_abs.z)), 360.0)
	var sun_alt := clampf(rad_to_deg(asin(clampf(_sun_abs.y, -1.0, 1.0))), -10.0, 45.0)
	var sun_disc := clampf(smoothstep(0.02, 0.35, _day_level) * (1.0 - _rain_level * 0.85)
			* (1.0 - clampf(_fog_density * 2.5, 0.0, 1.0)) * smoothstep(-0.10, 0.02, _sun_abs.y), 0.0, 1.0)
	if absf(wrapf(b - _glow_bearing_sent, -180.0, 180.0)) > 0.5 \
			or absf(sun_alt - _sun_alt_sent) > 0.25 or absf(sun_disc - _sun_disc_sent) > 0.01:
		_glow_bearing_sent = b
		_sun_alt_sent = sun_alt
		_sun_disc_sent = sun_disc
		var sun_sets := {"glow_bearing": b, "sun_altitude": sun_alt, "sun_disc": sun_disc}
		if sky_sys.has_method("set_params"):
			sky_sys.call("set_params", sun_sets)
		else:
			for k: String in sun_sets:
				sky_sys.call("set_param", k, sun_sets[k])


# --- Bridges overhead: the sound -----------------------------------------------------------------------

func _step_bridges(dt: float) -> void:
	var hit := -1
	var ob_s := _route.ob_s
	var at := ob_s.bsearch(_s)
	for i: int in [at - 1, at]:
		if i < 0 or i >= ob_s.size():
			continue
		var ob: Dictionary = _route.overbridges[i]
		var half := 2.5 if int(ob["kind"]) == Route.BRIDGE_FOOT else maxf(float(ob["w"]) * 0.65, 8.5)
		if absf(ob_s[i] - _s) <= half:
			hit = i
	var sheltered := hit >= 0 and int(_route.overbridges[hit]["kind"]) != Route.BRIDGE_FOOT
	_under_bridge = hit >= 0
	if hit >= 0 and hit != _last_bridge and _speed > 8.0:
		_play("bridge_whoosh")
	_last_bridge = hit
	var want := 0.18 if sheltered else 1.0
	_bridge_shelter = move_toward(_bridge_shelter, want, dt * 6.5) if dt > 0.0 else want
	if host != null:
		for bed_id: String in ["rain_roof", "rain_windscreen", "rain_glass", "rain_drops"]:
			var sb: Node = host.system(bed_id)
			if sb != null:
				sb.set("external_gain", _bridge_shelter)
	# The nearest sign ahead (tests, the cabin).
	var way := "southbound" if _dir < 0.0 else "northbound"
	var list: Array = _route.signs[way]
	var ats: PackedFloat64Array = _route.signs_s[way]
	var i0 := ats.bsearch(_s)
	_nearest_sign = ""
	if _dir > 0.0 and i0 < list.size():
		_nearest_sign = str(list[i0]["key"])
	elif _dir < 0.0 and i0 > 0:
		_nearest_sign = str(list[i0 - 1]["key"])


func _play(bed_id: String) -> void:
	var sb: Node = host.system(bed_id) if host != null else null
	if sb != null:
		sb.call("act", "play", {})


# --- What the cabin, the sound and the tests read --------------------------------------------------------------------------

func current_km() -> float:
	return _s * 0.001


func speed_mph() -> float:
	return _speed * 2.236936


func rain_level() -> float:
	return _rain_level


func wet_level() -> float:
	return _wet_level


func day_level() -> float:
	return _day_level


func wiper_phase() -> float:
	return _wiper_phase


func under_bridge() -> bool:
	return _under_bridge


func bridge_shelter() -> float:
	return _bridge_shelter


func matrix_active() -> bool:
	return _matrix_active


func lightning_glow() -> float:
	return _lightning


func nearest_sign_key() -> String:
	return _nearest_sign


func overbridge_count() -> int:
	return _route.ob_s.size()


func overbridge_km(index: int) -> float:
	return _route.ob_s[index] * 0.001


func overbridge_kind(index: int) -> int:
	return int(_route.overbridges[index]["kind"])


func junctions() -> Dictionary:
	return _route.junctions


## For the route map (scripts/env/systems/route_map.gd): the road's line (x east, z south, metres), its length,
## which way the car is going, and the places along it: London and Leeds at its ends, the service areas between.
func outline(most := 3000) -> PackedVector2Array:
	var out := PackedVector2Array()
	var every := maxi(_route.nf / maxi(most, 2), 1)
	for i in range(0, _route.nf, every):
		out.append(Vector2(_route.fx[i], _route.fz[i]))
	if _route.nf > 0:
		out.append(Vector2(_route.fx[_route.nf - 1], _route.fz[_route.nf - 1]))
	return out


func road_length() -> float:
	return _route.length


func going_forward() -> bool:
	return _dir >= 0.0


func places() -> Array:
	var out: Array = [["London", "city", 0.0, 0.0], ["Leeds", "city", _route.length, 0.0]]
	for sv: Dictionary in _route.services:
		var nm := str(sv.get("name", "")).trim_suffix(" Services")
		if nm != "":
			out.append([nm, "village", float(sv.get("s", 0.0)), 0.0])
	return out


## The signs of a direction, by chainage: [{s, key, w, h, gantry, kind}].
func sign_schedule(direction: String) -> Array:
	return _route.signs["southbound" if direction == "southbound" else "northbound"]


## The verges beside the cabin (env_checks.gd flow_clear()).
func flow_volumes() -> Array:
	return [
		AABB(Vector3(-52.0, -0.5, -12.0), Vector3(42.0, 14.0, 26.0)),
		AABB(Vector3(11.0, -0.5, -12.0), Vector3(44.0, 14.0, 26.0)),
	]


## The car now: {s, x, heading, pitch, roll, transform (the room in the road world)}.
func car_pose() -> Dictionary:
	return {"s": _s, "x": XS.lane_x(_side, CAR_LANE), "heading": _yaw, "pitch": _pitch, "roll": _roll,
			"transform": _car_xf, "side": _side, "speed": _speed}


## The car's body's turning rates now, degrees a second: (yaw, pitch, roll).
func car_rates() -> Vector3:
	return _rates


## The chunks there now: {k: lod}, how many built and freed, and how many are being built.
func chunk_info() -> Dictionary:
	var lods := {}
	for k: int in _chunks:
		lods[k] = int(_chunks[k]["lod"])
	return {"chunks": lods, "built": built_count, "freed": freed_count, "pending": _pending.size()}


## Nothing being built and every wanted chunk there at its level.
func settled() -> bool:
	if not _pending.is_empty():
		return false
	var rng := _wanted_range()
	for k in range(rng.x, rng.y + 1):
		var want := _wanted_lod(k)
		if want >= 0 and (not _chunks.has(k) or int(_chunks[k]["lod"]) > want or not bool(_chunks[k]["planted"])):
			return false
	return true


## Tests and tools: build every chunk on this thread in the frame it is wanted (no workers).
func set_build_sync(on: bool) -> void:
	_sync = on
	if on:
		_clear_chunks()
		_build_now(0)
		_update_world()


func traffic() -> Traffic:
	return _traffic


func route() -> Route:
	return _route


func view_distance() -> float:
	return _view


func world() -> Node3D:
	return _world


## The time of year the plants show now (flora_library.gd set_season()'s phase).
func season_phase() -> float:
	return float(SEASON_PHASE[_season()])


func planter() -> Planter:
	return _planter


## A chunk's node (tests): null when it is not there.
func chunk_node(k: int) -> Node3D:
	return _chunks[k]["node"] if _chunks.has(k) else null
