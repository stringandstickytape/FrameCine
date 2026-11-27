extends "res://scripts/env/systems/env_system.gd"

## A real motorway that comes to a car that sits still (docs/environments/motorway.md): the road, the land either
## side, trees, signs, lamps, bridges, landmarks and traffic of a route baked offline from open geographic data
## (OpenStreetMap, GEDTM30 elevation, ESA WorldCover land cover) and a sheet of UK road signs. The viewer never moves.
##
## How it is drawn (seven draws):
##   - the road and the land are two meshes bent by the road's profile; the land reads its height and colour from the
##     route's data in the vertex shader (shaders/env_motorway_terrain.gdshader);
##   - everything else is five MultiMeshes. Their instances are written once every REPLACE_M metres, where they stand
##     then, and the shaders bring them to the car (shaders/env_motorway_place.gdshaderinc): no instance is written
##     in a frame in which nothing is placed. A frame costs the profile and a dozen uniforms. The trees are placed
##     in a frame of their own, half way between the placings of the rest, so no frame carries both.
##   - what is further than the land reaches (bridges ahead, pylons, masts, cooling towers) is placed where it truly
##     is, up to FAR_AHEAD, and the shader draws it inside the camera's far plane along the eye's own ray.
##
## Speed: 70 mph while the film plays, PRESHOW_FACTOR of it before and after, none while it is paused; the room's
## Motion setting scales it, and under EnvChecks.FLOW_MOTION_FLOOR it does not go at all.
## This system goes faster and nearer than the limits env_checks.gd sets for scenery that goes by (FLOW_MAX_DEG,
## FLOW_NEAREST, FLOW_ACCEL): a motorway at its own speed is what it is for (comfort_for() has the note).

const EnvChecks := preload("res://scripts/env/env_checks.gd")
const ROAD_SHADER := preload("res://shaders/env_motorway_road.gdshader")
const TERRAIN_SHADER := preload("res://shaders/env_motorway_terrain.gdshader")
const TREES_SHADER := preload("res://shaders/env_motorway_trees.gdshader")
const SIGNS_SHADER := preload("res://shaders/env_motorway_signs.gdshader")
const PROPS_SHADER := preload("res://shaders/env_motorway_props.gdshader")
const HALO_SHADER := preload("res://shaders/env_motorway_halo.gdshader")

## 70 mph.
const CRUISE_MPS := 31.2928
## Before the film and after it the car goes at this much of its speed.
const PRESHOW_FACTOR := 0.78
## How fast the speed changes, m/s2: a car's unhurried braking (70 mph to rest in 21 s). Until 2026-11-26 it was
## 7.5, an emergency stop at every pause.
const ACCEL := 1.5
## The road's profile (shaders/env_motorway_common.gdshaderinc has the same numbers).
const CURVE_SLOTS := 32
const Z_BACK := 32.0
const Z_FRONT := -182.0
const Z_SPAN := Z_BACK - Z_FRONT
const FAR_SLOTS := 40
const FAR_STEP := 100.0
## The route's curvature is drawn this much stronger (a motorway's real bends hardly show in 180 m), and no tighter
## than CURVE_MAX; the rise and fall relative to the car's own no steeper than GRADE_MAX.
const CURVE_GAIN := 1.35
const CURVE_MAX := 0.0028
const GRADE_MAX := 0.035
## The instances are placed again when the car has gone this far.
const REPLACE_M := 10.0
## How far behind the car things are kept, how far ahead the near things are placed (the land ends at -Z_FRONT), how
## far ahead bridges and the skyline are.
const BEHIND := 26.0
const NEAR_AHEAD := -Z_FRONT + REPLACE_M + 2.0
const BRIDGE_AHEAD := 1500.0
const FAR_AHEAD := 4000.0
## The route's ends are not driven: the car turns up at the other end.
const END_MARGIN := 400.0
## A start is this far before its junction, so the junction's own signs come up.
const START_LEAD := 1750.0
## The land's columns: where the mesh's vertices are across the road (m) and which of the route's 11 columns each
## reads (4.5 and 5.5: tucked under the road's edge). The route's own columns are 600 m either side; they are
## drawn in to 170 m, which the land's far edge can show.
const LAND_LEFT_X: Array[float] = [-168.0, -118.0, -72.0, -38.0, -16.0, -9.8]
const LAND_LEFT_COL: Array[float] = [0.0, 1.0, 2.0, 3.0, 4.0, 4.5]
const LAND_RIGHT_X: Array[float] = [23.6, 29.0, 52.0, 86.0, 128.0, 174.0]
const LAND_RIGHT_COL: Array[float] = [5.5, 6.0, 7.0, 8.0, 9.0, 10.0]
const LAND_Y := -0.34
## Street lighting (lamp_plan()): the length of road that is dark or lit as one, and the share of the lit road's
## lengths that are dark all the same.
const LAMP_BLOCK := 600.0
const LAMP_DARK := 0.2
## Slip roads. A way off: a lane beside lane 1 from SLIP_LANE_FROM before the junction's nose, which leaves the
## road from SLIP_LEAVES before it, bending away to a steady SLIP_SLOPE over SLIP_BEND metres, and is drawn until
## it is SLIP_OUT from the road (the trees have it by then). A way on is the same the other way round, joining
## SLIP_ON_AFTER past the junction. The lane's middle is at SLIP_X; it is SLIP_WIDTH wide.
const SLIP_LANE_FROM := 250.0
const SLIP_LEAVES := 100.0
const SLIP_BEND := 100.0
const SLIP_SLOPE := 0.1
const SLIP_OUT := 42.0
const SLIP_ON_AFTER := 650.0
const SLIP_X := -8.8
const SLIP_WIDTH := 7.2
## The route's land colours are an average of what a satellite saw in each cell, and nearly grey (most are within
## a few steps of 130, 132, 118): their colour is drawn this much further from grey, so pasture, crop, wood and town
## can be told apart.
const LAND_CHROMA := 2.6
const STRIP_RECORD_BYTES := 76
const COLUMNS := 11
## The road shader's s_wrap (S_WRAP there).
const S_WRAP := 1260.0

## The routes that ship. A room names one; it never names a file (env_system.gd: a system loads no file a document
## names).
const ROUTES := {
	"m1": {
		"bin": "res://environments/routes/m1_route.bin",
		"meta": "res://environments/routes/m1_route_meta.json",
		"sign_atlas": "res://environments/routes/m1_signs_atlas.png",
		"sign_meta": "res://environments/routes/m1_signs_atlas.json",
		"sign_plan": "res://environments/routes/m1_sign_plan.json",
		"tree_atlas": "res://environments/routes/uk_trees_impostors.png",
	},
}
## Where a drive may start: the junction's number in the route's data.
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
const WEATHER_MODES: Array[String] = ["mixed", "clear", "overcast", "fog", "rain", "storm"]
const BRIDGE_ROAD := 0
const BRIDGE_RAIL := 1
const BRIDGE_FOOT := 2
const SKY_PYLON := 0
const SKY_MAST := 1
const SKY_TURBINE := 2
const SKY_CHIMNEY := 3

## A route's data, read once: route id -> {arrays, textures, signs}.
static var _route_cache := {}
static var _tex_cache := {}


static func spec() -> Dictionary:
	return {
		"kind": "journey",
		"moves_viewer": false,
		"description": "A real motorway streaming past a car that sits still: the M1 from London to Leeds, 310 km, from "
				+ "open data (the road's line, the land's height and cover, bridges, pylons, masts) with UK road signs "
				+ "at its real junctions. 70 mph while the film plays (scaled by Motion, held on pause), lamps on the "
				+ "stretches that are lit, traffic, landmarks seen from miles off, time of day, weather, and rain that "
				+ "stops under a bridge.",
		"params": {
			"route": {"type": "enum", "values": ROUTES.keys(), "default": "m1",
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
					"description": "how much traffic: slower vehicles in lane 1, the odd faster car in lane 3, the "
					+ "other carriageway"},
			"speed_scale": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "the speed's part of 70 mph (bind it to comfort.motion)"},
			"flicker_allowed": {"type": "bool", "default": true, "live": true,
					"description": "whether a thunderstorm's sheet lightning shows (a slow swell, never a flash)"},
			"headlights": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "how bright the car's own beams are when dusk, night, fog or rain calls for them"},
		},
		"actions": {
			"jump_km": "goes to a place on the route (args: km)",
		},
		"cost": {"draws": 7, "triangles": 16000, "lights": 0, "particles": 0, "texture_mb": 14},
	}


## The limits for scenery that goes by (env_checks.gd FLOW_MAX_DEG, FLOW_NEAREST, FLOW_ACCEL) are for a window
## beside a film. This system is a windscreen at 70 mph and keeps none of them but the Motion setting: nothing is
## reported here, so the comfort check passes a room that uses it without having judged it. Whether that is right is
## for the headset and for whoever owns the limits; it is written in docs/environments/motorway.md.
static func comfort_for(_p: Dictionary) -> Array:
	return []


# --- The route's data ---------------------------------------------------------------------------------------------------

var _r := {}                          # the route's cache entry
var _n := 0
var _step := 100.0
var _length := 310000.0
var _curv := PackedFloat32Array()
var _elev := PackedFloat32Array()
var _grade := PackedFloat32Array()
var _dh := PackedFloat32Array()       # _n * 11: metres over the road
var _flags := PackedInt32Array()
var _vmist := PackedByteArray()
var _ob_s := PackedFloat64Array()     # overbridges, by chainage
var _ob_w := PackedFloat32Array()
var _ob_skew := PackedFloat32Array()
var _ob_kind := PackedByteArray()
var _sky_s := PackedFloat64Array()    # the skyline, by chainage
var _sky_lat := PackedFloat32Array()
var _sky_h := PackedFloat32Array()
var _sky_kind := PackedByteArray()
var _landmarks: Array = []            # [{s, lat, kind}]
var _atlas := {}                      # sign key -> {uv: Vector4, w, h, kind}

# --- Nodes and materials ------------------------------------------------------------------------------------------------

var _root: Node3D
var _road_mat: ShaderMaterial
var _terrain_mat: ShaderMaterial
var _trees_mat: ShaderMaterial
var _signs_mat: ShaderMaterial
var _props_mat: ShaderMaterial
var _halo_mat: ShaderMaterial
var _placed_mats: Array[ShaderMaterial] = []
var _curved_mats: Array[ShaderMaterial] = []
var _trees_mm: MultiMesh
var _signs_mm: MultiMesh
var _boxes_mm: MultiMesh
var _cyls_mm: MultiMesh
var _halos_mm: MultiMesh
var _curve_prof: Array[Vector4] = []
var _far_prof: Array[Vector4] = []
var _room_xf_sent := Transform3D(Basis(), Vector3(INF, 0.0, 0.0))

# --- The drive ----------------------------------------------------------------------------------------------------------

var _s_now := 37400.0
var _odom := 0.0
var _dir := 1.0
var _speed_mps := 0.0
var _drive_time := 0.0
var _started := false
var _start_key := ""
var _dir_key := ""
## The odometer when the trees were last placed, and when the rest was; how far the trees go before their next
## placing (half REPLACE_M after everything was placed together, so the two fall in different frames from then on);
## whether everything must be placed again.
var _trees_odom := -1e9
var _rest_odom := -1e9
var _trees_every := REPLACE_M
var _place_due := true
var _lamps_lit := false
var _placed_matrix := false
## How many instances the last placing wrote, by MultiMesh; how many times it placed (tests).
var _box_i := 0
var _cyl_i := 0
var _sign_i := 0
var _tree_i := 0
var _halo_i := 0
var placings := 0

# --- Time of day and weather -------------------------------------------------------------------------------------------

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
## Seconds since the last swell began (it starts past a swell's end: no lightning the moment a storm is chosen).
var _lightning_timer := 2.0
var _next_lightning := 9.0
var _thunder_delay := -1.0
var _nearest_sign := ""
var _rng := RandomNumberGenerator.new()
## What the look was last sent with (the sky's parameters and the shaders' uniforms are sent when it has changed).
var _sent := {"rain": -1.0, "wet": -1.0, "fog": -1.0, "lightning": -1.0, "dusk": -1.0, "age": 0.0}
var _look_due := true
var looks_sent := 0


func setup() -> void:
	_rng.seed = 20040101
	_load_route()
	_root = Node3D.new()
	_root.name = "MotorwayCorridor"
	own(_root)
	_curve_prof.resize(CURVE_SLOTS)
	_far_prof.resize(FAR_SLOTS)
	_build_road_mesh()
	_build_terrain_mesh()
	_build_trees_multimesh()
	_build_signs_multimesh()
	_build_props_multimeshes()
	_placed_mats = [_trees_mat, _signs_mat, _props_mat, _halo_mat]
	_curved_mats = [_road_mat, _terrain_mat, _trees_mat, _signs_mat, _props_mat, _halo_mat]
	_apply_start(true)
	_step_weather(0.0)
	_send_frame()
	_place()


func _apply_start(force := false) -> void:
	var sk := str(params.get("start_at", "chilterns_j10"))
	var dk := str(params.get("direction", "northbound"))
	if not force and sk == _start_key and dk == _dir_key:
		return
	_start_key = sk
	_dir_key = dk
	_dir = -1.0 if dk == "southbound" else 1.0
	var junctions: Dictionary = _r.get("junctions", {})
	var at := float(junctions.get(str(START_JUNCTIONS.get(sk, "10")), 38873.0))
	_go_to(at - _dir * START_LEAD)


## The car at a chainage: everything that follows the road is placed again.
func _go_to(s_m: float) -> void:
	_s_now = clampf(s_m, END_MARGIN, _length - END_MARGIN)
	_last_bridge = -1
	_place_due = true
	_look_due = true


func _param_changed(param: String, _value: Variant) -> void:
	if _root == null:
		return
	match param:
		"start_at", "direction":
			_apply_start(false)
			_send_frame()
			_place()
		"time_mode", "weather_mode":
			_look_due = true
			_step_weather(0.0)
			_place()
		"traffic":
			_place_due = true
		"headlights", "flicker_allowed":
			_look_due = true


func act(action: String, args: Dictionary) -> void:
	if action == "jump_km":
		_go_to(float(args.get("km", 37.4)) * 1000.0)
		_step_weather(0.0)
		_send_frame()
		_place()


func tick(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.2)
	_drive_time += dt
	# The speed: the host has already put the room's Motion setting into speed_scale when the room binds it there
	# (until 2026-11-26 it was multiplied in here again, and half Motion gave a quarter of the speed).
	var motion := clampf(float(params.get("speed_scale", 1.0)), 0.0, 1.0)
	if motion < EnvChecks.FLOW_MOTION_FLOOR:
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
		_speed_mps = want
		_started = true
	else:
		_speed_mps = move_toward(_speed_mps, want, ACCEL * dt)

	_s_now += _dir * _speed_mps * dt
	_odom += _speed_mps * dt
	if _s_now > _length - END_MARGIN:
		_go_to(END_MARGIN + 200.0)
	elif _s_now < END_MARGIN:
		_go_to(_length - END_MARGIN - 200.0)

	_step_weather(dt)
	_step_bridges(dt)
	if _place_due or _lamps_now() != _lamps_lit or _matrix_active != _placed_matrix:
		_place()
	elif _odom - _rest_odom >= REPLACE_M:
		_place_rest()
	elif _odom - _trees_odom >= _trees_every:
		_place_trees()
		_trees_every = REPLACE_M
	_send_frame()

	if host != null and host.signals != null:
		var vals: Dictionary = host.signals.values
		vals["journey.speed"] = clampf(_speed_mps / CRUISE_MPS, 0.0, 1.0)
		vals["journey.progress"] = clampf(_s_now / maxf(_length, 1.0), 0.0, 1.0)
		if host.system("weather") == null:
			# A room with no weather system: the channels its sound beds follow are still there.
			vals["weather.rain"] = _rain_level
			vals["weather.wet"] = _wet_level


# --- What the cabin and the tests read ---------------------------------------------------------------------------------

func current_km() -> float:
	return _s_now * 0.001


func speed_mph() -> float:
	return _speed_mps * 2.236936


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
	return _ob_s.size()


## The chainage of a bridge over the road, km (tests).
func overbridge_km(index: int) -> float:
	return _ob_s[index] * 0.001


## The junctions' chainages by number, metres (tests).
func junctions() -> Dictionary:
	return _r.get("junctions", {})


## The signs of a direction, by chainage: [{s, x, y, w, h, key, gantry}] (tests).
func sign_schedule(direction: String) -> Array:
	return _r.get("signs_sb" if direction == "southbound" else "signs_nb", [])


## How many instances the last placing wrote (tests).
func placed_counts() -> Dictionary:
	return {"boxes": _box_i, "cylinders": _cyl_i, "signs": _sign_i, "trees": _tree_i, "halos": _halo_i}


## Where the moving scenery is, as boxes in the room's frame (env_checks.gd flow_clear()). These two are the verges
## beside the cabin only, where it crosses the eye fastest, and the room's test holds the cabin to hiding them from
## the picture's edges. The road ahead is not in them, though it shows round the picture through the windscreen:
## with it the check could not pass (comfort_for() has the note).
func flow_volumes() -> Array:
	return [
		AABB(Vector3(-52.0, -0.5, -12.0), Vector3(42.0, 14.0, 26.0)),
		AABB(Vector3(11.0, -0.5, -12.0), Vector3(44.0, 14.0, 26.0)),
	]


# --- Reading the route --------------------------------------------------------------------------------------------------

func _load_route() -> void:
	var route_id := str(params.get("route", "m1"))
	if not ROUTES.has(route_id):
		route_id = "m1"
	if not _route_cache.has(route_id):
		_route_cache[route_id] = _read_route(ROUTES[route_id])
	_r = _route_cache[route_id]
	_n = _r["n"]
	_step = _r["step"]
	_length = _r["length"]
	_curv = _r["curv"]
	_elev = _r["elev"]
	_grade = _r["grade"]
	_dh = _r["dh"]
	_flags = _r["flags"]
	_vmist = _r["vmist"]
	_ob_s = _r["ob_s"]
	_ob_w = _r["ob_w"]
	_ob_skew = _r["ob_skew"]
	_ob_kind = _r["ob_kind"]
	_sky_s = _r["sky_s"]
	_sky_lat = _r["sky_lat"]
	_sky_h = _r["sky_h"]
	_sky_kind = _r["sky_kind"]
	_landmarks = _r["landmarks"]
	_atlas = _r["atlas"]


static func _read_route(files: Dictionary) -> Dictionary:
	var out := _read_strip(str(files["bin"]))
	_read_meta(out, str(files["meta"]))
	out["atlas"] = _read_atlas(str(files["sign_meta"]))
	_plan_signs(out, str(files["sign_plan"]))
	out["sign_tex"] = _load_png_tex(str(files["sign_atlas"]))
	out["tree_tex"] = _load_png_tex(str(files["tree_atlas"]))
	return out


## The strip: a header (magic, version, samples, step, length) and one record a sample.
static func _read_strip(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var n := 0
	var step := 100.0
	var length := 0.0
	var spb := StreamPeerBuffer.new()
	spb.big_endian = false
	if bytes.size() >= 16:
		spb.data_array = bytes
		spb.seek(6)
		n = spb.get_u16()
		step = spb.get_float()
		length = spb.get_float()
	if n < 2 or step <= 0.0 or bytes.size() < 16 + n * STRIP_RECORD_BYTES:
		push_warning("motorway: %s is missing or short; a flat road instead" % path)
		n = 64
		step = 100.0
		length = (n - 1) * step
		spb = null
	var curv := PackedFloat32Array()
	var elev := PackedFloat32Array()
	var grade := PackedFloat32Array()
	var dh := PackedFloat32Array()
	var flags := PackedInt32Array()
	var vmist := PackedByteArray()
	curv.resize(n)
	elev.resize(n)
	grade.resize(n)
	dh.resize(n * COLUMNS)
	flags.resize(n)
	vmist.resize(n)
	# The land's two textures: a column for each distance across, a row for each sample.
	var land := Image.create_empty(COLUMNS, n, false, Image.FORMAT_RGBAH)
	var colour := Image.create_empty(COLUMNS, n, false, Image.FORMAT_RGB8)
	for i in n:
		var rgb := PackedByteArray()
		var urban := 0.0
		if spb != null:
			spb.get_float()  # the heading: the curvature is what is drawn
			curv[i] = spb.get_float()
			elev[i] = spb.get_float()
			grade[i] = spb.get_float()
			for k in COLUMNS:
				dh[i * COLUMNS + k] = float(spb.get_16()) * 0.1
			rgb = spb.get_data(COLUMNS * 3)[1]
			flags[i] = spb.get_u16()
			spb.get_u8()  # lanes: three are drawn everywhere
			urban = float(spb.get_u8()) / 255.0
			vmist[i] = spb.get_u8()
		else:
			flags[i] = 3
		var chalk := 1.0 if ((flags[i] >> 6) & 1) != 0 else 0.0
		for k in COLUMNS:
			land.set_pixel(k, i, Color(dh[i * COLUMNS + k], chalk, float(vmist[i]) / 255.0, urban))
			var c := Color(56.0 / 255.0, 84.0 / 255.0, 44.0 / 255.0)
			if rgb.size() == COLUMNS * 3:
				c = Color(rgb[k * 3] / 255.0, rgb[k * 3 + 1] / 255.0, rgb[k * 3 + 2] / 255.0)
			# The land cover's colours are dull as they come; a little richer, and never black or white.
			var grey := (c.r + c.g + c.b) / 3.0
			c = Color(grey + (c.r - grey) * LAND_CHROMA, grey + (c.g - grey) * LAND_CHROMA,
					grey + (c.b - grey) * LAND_CHROMA)
			colour.set_pixel(k, i, Color(clampf(c.r * 1.15, 0.04, 0.85), clampf(c.g * 1.18, 0.06, 0.88),
					clampf(c.b * 1.08, 0.04, 0.78)))
	return {"n": n, "step": step, "length": length, "curv": curv, "elev": elev, "grade": grade, "dh": dh,
			"flags": flags, "vmist": vmist, "land_tex": ImageTexture.create_from_image(land),
			"colour_tex": ImageTexture.create_from_image(colour)}


static func _read_meta(out: Dictionary, path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var meta: Dictionary = parsed if parsed is Dictionary else {}
	var ob_s := PackedFloat64Array()
	var ob_w := PackedFloat32Array()
	var ob_skew := PackedFloat32Array()
	var ob_kind := PackedByteArray()
	var bridges: Array = meta.get("overbridges", [])
	bridges.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["SMetres"]) < float(b["SMetres"]))
	for ob: Dictionary in bridges:
		ob_s.append(float(ob.get("SMetres", 0.0)))
		ob_w.append(float(ob.get("WidthM", 12.0)))
		ob_skew.append(deg_to_rad(float(ob.get("SkewDeg", 0.0))))
		ob_kind.append({"rail": BRIDGE_RAIL, "foot": BRIDGE_FOOT}.get(str(ob.get("Kind", "road")), BRIDGE_ROAD))
	var sky_s := PackedFloat64Array()
	var sky_lat := PackedFloat32Array()
	var sky_h := PackedFloat32Array()
	var sky_kind := PackedByteArray()
	var skyline: Array = meta.get("skyline", [])
	skyline.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["SMetres"]) < float(b["SMetres"]))
	for sk: Dictionary in skyline:
		sky_s.append(float(sk.get("SMetres", 0.0)))
		sky_lat.append(float(sk.get("LateralM", 120.0)))
		sky_h.append(float(sk.get("HeightM", 46.0)))
		sky_kind.append({"mast": SKY_MAST, "turbine": SKY_TURBINE, "chimney": SKY_CHIMNEY}.get(
				str(sk.get("Kind", "pylon")), SKY_PYLON))
	var landmarks: Array = []
	for lm: Dictionary in meta.get("landmarks", []):
		landmarks.append({"s": float(lm.get("SMetres", 0.0)), "lat": float(lm.get("LateralM", 200.0)),
				"kind": str(lm.get("Kind", ""))})
	var junctions := {}
	for j: Dictionary in meta.get("junctions", []):
		junctions[str(j.get("Ref", ""))] = float(j.get("SMetres", 0.0))
	var services := {}
	for sv: Dictionary in meta.get("services", []):
		services[str(sv.get("Name", ""))] = float(sv.get("SMetres", 0.0))
	out.merge({"ob_s": ob_s, "ob_w": ob_w, "ob_skew": ob_skew, "ob_kind": ob_kind, "sky_s": sky_s, "sky_lat": sky_lat,
			"sky_h": sky_h, "sky_kind": sky_kind, "landmarks": landmarks, "junctions": junctions,
			"services": services})


## The sign sheet: each face's place on it and its real size (the sheet's own millimetres).
static func _read_atlas(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out := {}
	if not (parsed is Dictionary):
		return out
	var signs: Dictionary = parsed.get("signs", {})
	for key: String in signs:
		var e: Dictionary = signs[key]
		var u0 := float(e.get("U0", 0.0))
		var v0 := float(e.get("V0", 0.0))
		out[key] = {"uv": Vector4(u0, v0, float(e.get("U1", 1.0)) - u0, float(e.get("V1", 1.0)) - v0),
				"w": float(e.get("WidthMm", 3000.0)) * 0.001, "h": float(e.get("HeightMm", 2000.0)) * 0.001,
				"kind": str(e.get("Kind", "ads"))}
	return out


## The signs of both directions, by chainage. Where: the route's own junctions and service areas. Which face: the
## sign plan. A junction the plan does not name has its countdown markers only.
static func _plan_signs(out: Dictionary, path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var plan: Dictionary = parsed if parsed is Dictionary else {}
	var atlas: Dictionary = out["atlas"]
	var junctions: Dictionary = out["junctions"]
	var services: Dictionary = out["services"]
	for d: Array in [["northbound", 1.0, "signs_nb"], ["southbound", -1.0, "signs_sb"]]:
		var dir_s: float = d[1]
		var faces: Dictionary = plan.get("junctions", {}).get(d[0], {})
		var no_exit: Array = plan.get("no_exit", {}).get(d[0], [])
		var list: Array = []
		for ref: String in junctions:
			var s_j := float(junctions[ref])
			var f: Dictionary = faces.get(ref, {})
			# A mile before: the advance direction sign. Half a mile before: the gantry, where there is one.
			_verge_sign(list, atlas, s_j - dir_s * 1609.0, str(f.get("ads", "")))
			_gantry_sign(list, atlas, s_j - dir_s * 805.0, str(f.get("gantry", "")))
			if not no_exit.has(ref):
				_verge_sign(list, atlas, s_j - dir_s * 274.0, "cd_3")
				_verge_sign(list, atlas, s_j - dir_s * 183.0, "cd_2")
				_verge_sign(list, atlas, s_j - dir_s * 91.0, "cd_1")
			_verge_sign(list, atlas, s_j - dir_s * 18.0, str(f.get("exit", "")))
		# A service area's own sign as far before it as its face says, and the plan's sign before every one.
		var named: Dictionary = plan.get("services", {})
		var before: Dictionary = plan.get("before_services", {})
		for sv_name: String in services:
			var s_sv := float(services[sv_name])
			if named.get(sv_name) is Dictionary:
				_verge_sign(list, atlas, s_sv - dir_s * float(named[sv_name].get("miles", 1.0)) * 1609.0,
						str(named[sv_name].get("face", "")))
			_verge_sign(list, atlas, s_sv - dir_s * float(before.get("metres", 2600.0)), str(before.get("face", "")))
		# A river's or a canal's name just before the road crosses it (the plan has where, from OpenStreetMap), not
		# where another sign already is.
		var rivers: Dictionary = plan.get("rivers", {})
		var river_clear := float(rivers.get("clear_m", 120.0))
		for rv: Variant in rivers.get("list", []):
			if not (rv is Dictionary):
				continue
			var s_r := float(rv.get("s_m", -1.0)) - dir_s * float(rivers.get("before_m", 40.0))
			if s_r > 0.0 and s_r < float(out["length"]) \
					and not list.any(func(sg: Dictionary) -> bool: return absf(float(sg["s"]) - s_r) < river_clear):
				_verge_sign(list, atlas, s_r, str(rv.get("face", "")))
		# The route confirmed past every junction: a face for each (conf_nb_j10), baked with the miles from where it
		# stands (tools/m1_signs has the same distance). Not where another sign already is.
		var confirm: Dictionary = plan.get("confirmatory", {})
		var after := float(confirm.get("after_m", 1200.0))
		var clear := float(confirm.get("clear_m", 200.0))
		var others: Array = list.duplicate()
		for ref: String in junctions:
			var s_c := float(junctions[ref]) + dir_s * after
			if not others.any(func(sg: Dictionary) -> bool: return absf(float(sg["s"]) - s_c) < clear):
				_verge_sign(list, atlas, s_c, "conf_%s_j%s" % ["nb" if dir_s > 0.0 else "sb", ref.to_lower()])
		# Lane signals over the road all the way, clear of the gantries that carry a sign.
		var signals: Dictionary = plan.get("signal_gantries", {})
		var every := float(signals.get("every_m", 0.0))
		if every > 50.0:
			var keep_off := float(signals.get("clear_of_sign_gantry_m", 300.0))
			var taken: Array = list.filter(func(sg: Dictionary) -> bool: return bool(sg["gantry"]))
			var s_g := every * 0.5
			while s_g < float(out["length"]):
				if not taken.any(func(sg: Dictionary) -> bool: return absf(float(sg["s"]) - s_g) < keep_off):
					list.append({"s": s_g, "x": 0.0, "y": 6.65, "w": 0.0, "h": 0.0, "key": "", "gantry": true})
				s_g += every
		# The slip roads: a way off wherever the junction has one this way; a way on wherever it has a way off the
		# other way (a junction with half its slip roads has the matching halves).
		var other: Array = plan.get("no_exit", {}).get("southbound" if dir_s > 0.0 else "northbound", [])
		var offs: Array = []
		var ons: Array = []
		for ref: String in junctions:
			if not no_exit.has(ref):
				offs.append(float(junctions[ref]))
			if not other.has(ref):
				ons.append(float(junctions[ref]) + dir_s * SLIP_ON_AFTER)
		offs.sort()
		ons.sort()
		out[str(d[2]).replace("signs", "offs")] = PackedFloat64Array(offs)
		out[str(d[2]).replace("signs", "ons")] = PackedFloat64Array(ons)
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"]))
		# Never longer than max_gap_m without a sign: a lane-signal gantry in the middle of any longer length.
		var max_gap := float(signals.get("max_gap_m", 0.0))
		if max_gap > 100.0:
			var extra: Array = []
			for i in range(1, list.size()):
				var from_s := float(list[i - 1]["s"])
				var parts := ceili((float(list[i]["s"]) - from_s) / max_gap)
				for k in range(1, parts):
					extra.append({"s": lerpf(from_s, float(list[i]["s"]), float(k) / parts), "x": 0.0, "y": 6.65, "w": 0.0,
							"h": 0.0, "key": "", "gantry": true})
			list.append_array(extra)
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"]))
		var at := PackedFloat64Array()
		for sg: Dictionary in list:
			at.append(float(sg["s"]))
		out[d[2]] = list
		out[str(d[2]) + "_s"] = at


static func _verge_sign(list: Array, atlas: Dictionary, s_m: float, key: String) -> void:
	if not atlas.has(key):
		return
	var info: Dictionary = atlas[key]
	var w := float(info["w"])
	var h := float(info["h"])
	var countdown := str(info["kind"]) == "countdown"
	# On the nearside verge, its edge 1 m clear of the hard shoulder, its foot 1.95 m up (a marker: lower, nearer).
	list.append({"s": s_m, "x": -9.6 if countdown else -(9.4 + w * 0.5), "y": 1.45 if countdown else 1.95 + h * 0.5,
			"w": w, "h": h, "key": key, "gantry": false})


static func _gantry_sign(list: Array, atlas: Dictionary, s_m: float, key: String) -> void:
	if not atlas.has(key):
		return
	var info: Dictionary = atlas[key]
	list.append({"s": s_m, "x": 0.0, "y": 6.65, "w": float(info["w"]), "h": float(info["h"]), "key": key,
			"gantry": true})


## A bundled PNG as a texture with mipmaps (read as bytes: the app also runs from a folder with nothing imported).
static func _load_png_tex(res_path: String) -> ImageTexture:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var bytes := FileAccess.get_file_as_bytes(res_path)
	var img := Image.new()
	if bytes.is_empty() or img.load_png_from_buffer(bytes) != OK:
		push_warning("motorway: no picture %s" % res_path)
		img = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.2, 0.4, 0.2, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[res_path] = tex
	return tex


# --- Meshes -------------------------------------------------------------------------------------------------------------

func _build_road_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 64
	var x0 := -10.2
	var x1 := 24.0
	for i in segs:
		var z0 := lerpf(Z_BACK, Z_FRONT, float(i) / segs)
		var z1 := lerpf(Z_BACK, Z_FRONT, float(i + 1) / segs)
		var a := Vector3(x0, -0.32, z0)
		var b := Vector3(x1, -0.32, z0)
		var c := Vector3(x1, -0.32, z1)
		var d := Vector3(x0, -0.32, z1)
		st.set_normal(Vector3.UP)
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(c)
	var mi := MeshInstance3D.new()
	mi.name = "MotorwayRoad"
	mi.mesh = st.commit()
	mi.custom_aabb = AABB(Vector3(-190.0, -40.0, -195.0), Vector3(380.0, 90.0, 240.0))
	mi.add_to_group(EnvChecks.PLACED_IN_SHADER)
	_road_mat = ShaderMaterial.new()
	_road_mat.shader = ROAD_SHADER
	mi.material_override = _road_mat
	_root.add_child(mi)


func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs_z := 63
	for side: Array in [[LAND_LEFT_X, LAND_LEFT_COL], [LAND_RIGHT_X, LAND_RIGHT_COL]]:
		var xs: Array[float] = side[0]
		var cols: Array[float] = side[1]
		for iz in segs_z:
			var z0 := lerpf(Z_BACK, Z_FRONT, float(iz) / float(segs_z))
			var z1 := lerpf(Z_BACK, Z_FRONT, float(iz + 1) / float(segs_z))
			for ix in xs.size() - 1:
				var xa := xs[ix]
				var xb := xs[ix + 1]
				var ua := Vector2(cols[ix], 0.0)
				var ub := Vector2(cols[ix + 1], 0.0)
				st.set_normal(Vector3.UP)
				st.set_uv(ua)
				st.add_vertex(Vector3(xa, LAND_Y, z0))
				st.set_uv(ub)
				st.add_vertex(Vector3(xb, LAND_Y, z1))
				st.set_uv(ub)
				st.add_vertex(Vector3(xb, LAND_Y, z0))
				st.set_uv(ua)
				st.add_vertex(Vector3(xa, LAND_Y, z0))
				st.set_uv(ua)
				st.add_vertex(Vector3(xa, LAND_Y, z1))
				st.set_uv(ub)
				st.add_vertex(Vector3(xb, LAND_Y, z1))
	var mi := MeshInstance3D.new()
	mi.name = "MotorwayTerrain"
	mi.mesh = st.commit()
	mi.custom_aabb = AABB(Vector3(-220.0, -90.0, -210.0), Vector3(440.0, 220.0, 260.0))
	mi.add_to_group(EnvChecks.PLACED_IN_SHADER)
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = TERRAIN_SHADER
	_terrain_mat.set_shader_parameter("route_tex", _r["land_tex"])
	_terrain_mat.set_shader_parameter("colour_tex", _r["colour_tex"])
	_terrain_mat.set_shader_parameter("n_rows", _n)
	_terrain_mat.set_shader_parameter("rows_per_m", 1.0 / _step)
	mi.material_override = _terrain_mat
	_root.add_child(mi)


## A MultiMesh the shaders place: nothing of it is where its instances say, and it is drawn wherever the road goes.
func _placed_multimesh(node_name: String, mesh: Mesh, count: int, colours: bool, custom: bool,
		material: ShaderMaterial) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colours
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	# No check that casts rays reads these (env_checks.gd): an empty list of places, and the group.
	mmi.set_meta("env_placed", [])
	mmi.add_to_group(EnvChecks.PLACED_IN_SHADER)
	mmi.custom_aabb = AABB(Vector3(-4200.0, -200.0, -4200.0), Vector3(8400.0, 600.0, 8400.0))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.material_override = material
	_root.add_child(mmi)
	return mm


func _build_trees_multimesh() -> void:
	# Two crossed cards, the foot at y 0, one metre high and wide.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang: float in [0.0, PI * 0.5]:
		var ca := cos(ang) * 0.5
		var sa := sin(ang) * 0.5
		var p0 := Vector3(-ca, 0.0, -sa)
		var p1 := Vector3(ca, 0.0, sa)
		var p2 := Vector3(ca, 1.0, sa)
		var p3 := Vector3(-ca, 1.0, -sa)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(p0)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(p2)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(p1)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(p0)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(p3)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(p2)
	_trees_mat = ShaderMaterial.new()
	_trees_mat.shader = TREES_SHADER
	_trees_mat.set_shader_parameter("tree_atlas", _r["tree_tex"])
	_trees_mm = _placed_multimesh("MotorwayTrees", st.commit(), 520, false, true, _trees_mat)


func _build_signs_multimesh() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_signs_mat = ShaderMaterial.new()
	_signs_mat.shader = SIGNS_SHADER
	_signs_mat.set_shader_parameter("sign_atlas", _r["sign_tex"])
	_signs_mm = _placed_multimesh("MotorwaySigns", q, 40, true, true, _signs_mat)


func _build_props_multimeshes() -> void:
	_props_mat = ShaderMaterial.new()
	_props_mat.shader = PROPS_SHADER
	var box_m := BoxMesh.new()
	box_m.size = Vector3.ONE
	_boxes_mm = _placed_multimesh("MotorwayHardware", box_m, 768, true, true, _props_mat)
	# A unit cylinder with rings up its side: the shader draws a cooling tower's waist into it.
	var cyl_m := CylinderMesh.new()
	cyl_m.top_radius = 0.5
	cyl_m.bottom_radius = 0.5
	cyl_m.height = 1.0
	cyl_m.radial_segments = 16
	cyl_m.rings = 6
	_cyls_mm = _placed_multimesh("MotorwayTowers", cyl_m, 40, true, true, _props_mat)
	var hq := QuadMesh.new()
	hq.size = Vector2(1.0, 1.0)
	_halo_mat = ShaderMaterial.new()
	_halo_mat.shader = HALO_SHADER
	_halos_mm = _placed_multimesh("MotorwayHalos", hq, 112, true, true, _halo_mat)


# --- Sampling the route -------------------------------------------------------------------------------------------------

func _sample_idx(s_m: float) -> int:
	return clampi(int(round(s_m / _step)), 0, _n - 1)


func _sample(values: PackedFloat32Array, s_m: float) -> float:
	var f := clampf(s_m / _step, 0.0, float(_n - 1) - 0.001)
	var i0 := int(f)
	return lerpf(values[i0], values[i0 + 1], f - i0)


func _sample_flags(s_m: float) -> int:
	return _flags[_sample_idx(s_m)]


## The road's bend ahead of the car at a chainage, as it is drawn (per metre; positive: to the right).
func _bend(s_m: float) -> float:
	return clampf(_sample(_curv, s_m) * _dir * CURVE_GAIN, -CURVE_MAX, CURVE_MAX)


## The land's height over the road at a chainage, in one of the route's columns (0..10, as the car sees them).
func _land_dh(s_m: float, column: float) -> float:
	var f := clampf(s_m / _step, 0.0, float(_n - 1) - 0.001)
	var i0 := int(f)
	var along := f - i0
	var cf := clampf(column, 0.0, 10.0)
	var c0 := int(cf)
	var c1 := mini(c0 + 1, COLUMNS - 1)
	var across := cf - c0
	if _dir < 0.0:
		c0 = COLUMNS - 1 - c0
		c1 = COLUMNS - 1 - c1
	var here := lerpf(_dh[i0 * COLUMNS + c0], _dh[i0 * COLUMNS + c1], across)
	var next := lerpf(_dh[(i0 + 1) * COLUMNS + c0], _dh[(i0 + 1) * COLUMNS + c1], across)
	return lerpf(here, next, along)


## The land's height at a place by the road, before the road's own rise there (the shader adds that): what
## env_motorway_terrain.gdshader draws, so a tree stands on the ground and not in it or over it. x: metres across,
## in the room's frame with the road straight.
func ground_y(s_m: float, x: float) -> float:
	var xs := LAND_LEFT_X
	var cols := LAND_LEFT_COL
	if x > xs[xs.size() - 1]:
		xs = LAND_RIGHT_X
		cols = LAND_RIGHT_COL
		if x < xs[0]:
			return LAND_Y
	var xc := clampf(x, xs[0], xs[xs.size() - 1])
	var j := 0
	while j < xs.size() - 2 and xc > xs[j + 1]:
		j += 1
	var ya := _land_dh(s_m, cols[j]) * smoothstep(0.0, 18.0, absf(xs[j] - 6.8) - 16.0)
	var yb := _land_dh(s_m, cols[j + 1]) * smoothstep(0.0, 18.0, absf(xs[j + 1] - 6.8) - 16.0)
	return LAND_Y + lerpf(ya, yb, (xc - xs[j]) / (xs[j + 1] - xs[j]))


## Where a thing `width` wide stands with none of its foot in the air: the lowest ground under it across the slope
## (a cut-out tree's foot is level, and on a cutting's side one end of it hung over the grass).
func _foot(s_m: float, x: float, width: float) -> float:
	var half := width * 0.4
	return minf(ground_y(s_m, x), minf(ground_y(s_m, x - half), ground_y(s_m, x + half)))


## The road's profile now: its bend and rise at every slot, near and far, as the shaders read them.
func _rebuild_profile() -> void:
	var step_z := Z_SPAN / float(CURVE_SLOTS - 1)
	var g0 := _sample(_grade, _s_now) * _dir
	# Ahead of the car, from where it is.
	var ang := 0.0
	var x := 0.0
	var y := 0.0
	var prev := 0.0
	var first_ahead := int(ceil(Z_BACK / step_z))
	for i in range(first_ahead, CURVE_SLOTS):
		var ahead := i * step_z - Z_BACK
		var d := ahead - prev
		var s_mid := _s_now + _dir * (prev + d * 0.5)
		ang += _bend(s_mid) * d
		x += sin(ang) * d
		y += clampf(_sample(_grade, s_mid) * _dir - g0, -GRADE_MAX, GRADE_MAX) * d
		prev = ahead
		_curve_prof[i] = Vector4(x, y, 0.0, 0.0)
	# On, every FAR_STEP, for what is seen from afar. Its height is the route's own (the horizon stays level; the
	# car's pitch is not in it).
	var e0 := _sample(_elev, _s_now + _dir * prev)
	_far_prof[0] = Vector4(x, y, -atan(sin(ang)), 0.0)
	for j in range(1, FAR_SLOTS):
		var s_mid := _s_now + _dir * (prev + FAR_STEP * 0.5)
		ang += _bend(s_mid) * FAR_STEP
		x += sin(ang) * FAR_STEP
		prev += FAR_STEP
		_far_prof[j] = Vector4(x, y + _sample(_elev, _s_now + _dir * prev) - e0, -atan(sin(ang)), 0.0)
	# Behind it.
	ang = 0.0
	x = 0.0
	y = 0.0
	prev = 0.0
	for i in range(first_ahead - 1, -1, -1):
		var behind := Z_BACK - i * step_z
		var d := behind - prev
		var s_mid := _s_now - _dir * (prev + d * 0.5)
		ang -= _bend(s_mid) * d
		x -= sin(ang) * d
		y -= clampf(_sample(_grade, s_mid) * _dir - g0, -GRADE_MAX, GRADE_MAX) * d
		prev = behind
		_curve_prof[i] = Vector4(x, y, 0.0, 0.0)
	# Whether each slot's stretch is lit, and by which lamps.
	for i in CURVE_SLOTS:
		var plan := lamp_plan(_s_now + _dir * (i * step_z - Z_BACK))
		_curve_prof[i].z = 1.0 if plan.x > 0 else 0.0
		_curve_prof[i].w = float(plan.x)


## What changes every frame: the profile, how far the placed things have come, where the car is on the route.
func _send_frame() -> void:
	_rebuild_profile()
	for m in _curved_mats:
		m.set_shader_parameter("curve_prof", _curve_prof)
		m.set_shader_parameter("far_prof", _far_prof)
	_trees_mat.set_shader_parameter("scroll", _odom - _trees_odom)
	for m: ShaderMaterial in [_signs_mat, _props_mat, _halo_mat]:
		m.set_shader_parameter("scroll", _odom - _rest_odom)
	var xf := _root.global_transform if _root.is_inside_tree() else Transform3D()
	if not xf.is_equal_approx(_room_xf_sent):
		_room_xf_sent = xf
		for m in _placed_mats:
			m.set_shader_parameter("room_xf", xf)
			m.set_shader_parameter("room_inv", xf.affine_inverse())
	var rows := _s_now / _step
	_terrain_mat.set_shader_parameter("row_base", int(floor(rows)))
	_terrain_mat.set_shader_parameter("row_frac", rows - floor(rows))
	_terrain_mat.set_shader_parameter("s_travel", _s_now)
	_road_mat.set_shader_parameter("s_wrap", fposmod(_s_now, S_WRAP))
	_props_mat.set_shader_parameter("s_wrap", fposmod(_s_now, S_WRAP))
	_trees_mat.set_shader_parameter("s_wrap", fposmod(_s_now, S_WRAP))
	_road_mat.set_shader_parameter("time_sec", _drive_time)
	_props_mat.set_shader_parameter("time_sec", _drive_time)


# --- Time of day, weather, lightning -----------------------------------------------------------------------------------

## The weather and the light this frame; the sky and the shaders hear of it when it has changed (_send_look()).
func _step_weather(dt: float) -> void:
	var tm := str(params.get("time_mode", "golden"))
	var film_prog := 0.0
	if host != null and host.signals != null:
		film_prog = float(host.signals.values.get("film.progress", 0.0))
	var hour := 18.6
	var dusk := 0.42
	match tm:
		"morning":
			hour = 8.4
			dusk = 0.04
		"afternoon":
			hour = 14.2
			dusk = 0.0
		"golden":
			hour = 18.7
			dusk = 0.36
		"dusk":
			hour = 20.6
			dusk = 0.84
		"night":
			hour = 22.8
			dusk = 1.0
		"progress":
			# Golden hour to night across the film; with no film, across twenty minutes of driving and back again.
			var p := film_prog
			if p <= 0.005:
				p = pingpong(_drive_time / 1200.0, 1.0)
			hour = lerpf(17.8, 22.8, p)
			dusk = smoothstep(0.08, 0.78, p)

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
		"storm":
			target_rain = 1.0
			target_wet = 1.0
			target_fog = 0.28
			clouds = 0.96
			is_storm = true
		"mixed":
			# It changes along the miles (dry and bright at J10), with mist where the route's valleys hold it.
			var w_phase := sin(_s_now * 0.00018 + 3.4) * 0.5 + 0.5
			var v_mist_here := float(_vmist[_sample_idx(_s_now)]) / 255.0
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

	# The amber 50 on the gantries: in fog and in a storm.
	_matrix_active = wm == "fog" or wm == "storm" or _fog_density > 0.34 or _rain_level > 0.88

	if _rain_level > 0.08 and dt > 0.0:
		_wiper_phase = fposmod(_wiper_phase + dt * lerpf(0.55, 0.95, _rain_level), 1.0)
	elif _rain_level <= 0.08:
		_wiper_phase = move_toward(_wiper_phase, 0.0, dt * 0.8)

	# Sheet lightning in a storm: a swell of 1.15 s (0.25 s up, 0.9 s down), never a flash; thunder a few seconds
	# after each. Off with the room's Flickering lights setting.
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

	# The weather system's rain outside the side windows follows this one's (weather.gd lead()).
	var w_sys: Node = host.system("weather") if host != null else null
	if w_sys != null and w_sys.has_method("lead"):
		w_sys.call("lead", _rain_level, _wet_level)

	_sent["age"] = float(_sent["age"]) + dt
	if _look_due or absf(_rain_level - float(_sent["rain"])) > 0.004 or absf(_wet_level - float(_sent["wet"])) > 0.004 \
			or absf(_fog_density - float(_sent["fog"])) > 0.003 or absf(_lightning - float(_sent["lightning"])) > 0.002 \
			or absf(dusk - float(_sent["dusk"])) > 0.002 or float(_sent["age"]) > 0.5:
		_sent = {"rain": _rain_level, "wet": _wet_level, "fog": _fog_density, "lightning": _lightning, "dusk": dusk,
				"age": 0.0}
		_look_due = false
		_send_look(tm, hour, dusk, clouds, storm_dim)


## The sky's parameters and the shaders' light and air.
func _send_look(tm: String, hour: float, dusk: float, clouds: float, storm_dim: float) -> void:
	looks_sent += 1
	var sky_top := Color(0.14, 0.34, 0.64).lerp(Color(0.05, 0.07, 0.13), dusk)
	var sky_low := Color(0.56, 0.68, 0.80).lerp(Color(0.12, 0.13, 0.17), dusk)
	var sun_col := Color(1.0, 0.95, 0.86)
	var sun_dir := Vector3(0.32, 0.68, -0.66).normalized()
	if tm == "golden" or (tm == "progress" and dusk > 0.15 and dusk < 0.72):
		sky_top = Color(0.14, 0.24, 0.48).lerp(Color(0.07, 0.09, 0.18), dusk)
		sky_low = Color(0.92, 0.56, 0.30).lerp(Color(0.22, 0.16, 0.18), dusk)
		sun_col = Color(1.0, 0.68, 0.36)
		sun_dir = Vector3(-0.52, 0.24, -0.82).normalized()
	elif tm == "dusk":
		sky_top = Color(0.06, 0.09, 0.20)
		sky_low = Color(0.32, 0.22, 0.24)
		sun_col = Color(0.86, 0.44, 0.24)
		sun_dir = Vector3(-0.60, 0.12, -0.78).normalized()
	elif tm == "night":
		sky_top = Color(0.03, 0.04, 0.09)
		sky_low = Color(0.09, 0.095, 0.13)
		sun_col = Color(0.24, 0.28, 0.42)
		sun_dir = Vector3(0.25, 0.45, -0.85).normalized()
	# Grey and cool under cloud, fog and rain.
	var grey_sky := Color(0.46, 0.50, 0.54).lerp(Color(0.10, 0.11, 0.14), dusk) * storm_dim
	var overcast := clampf(clouds * 0.55 + _fog_density * 0.85 + _rain_level * 0.35, 0.0, 0.85)
	sky_top = sky_top.lerp(grey_sky * 0.72, overcast)
	sky_low = sky_low.lerp(grey_sky * 1.05, overcast)
	# After dark the sky is nearly black, and blacker under cloud: what shows outside is what a lamp lights (the
	# shaders' mw_light() does the same to the road, the land and all that stands on it).
	var night_dim := lerpf(0.3, 1.0, smoothstep(0.06, 0.5, _day_level))
	night_dim *= lerpf(1.0, lerpf(0.5, 1.0, smoothstep(0.06, 0.5, _day_level)), overcast)
	sky_top *= night_dim
	sky_low *= night_dim
	if _lightning > 0.01:
		sky_top = sky_top.lerp(Color(0.55, 0.64, 0.84), _lightning * 0.65)
		sky_low = sky_low.lerp(Color(0.62, 0.68, 0.80), _lightning * 0.55)
	# The air's own colour: the sky's at the horizon, greyer in fog; after dark as dark as the sky (until 2026-11-27
	# its grey was not darkened with the sky, and trees a little way off stood grey against a black sky).
	var fog_col := sky_low.lerp(Color(0.56, 0.59, 0.62) * (0.20 + 0.80 * _day_level) * night_dim, _fog_density * 0.65)

	var sky_sys: Node = host.system("sky") if host != null else null
	if sky_sys != null:
		# How much of the sky is open: stars and the Moon show after dark through what cloud and fog leave (until
		# 2026-11-26 they showed at golden hour and through fog).
		var open_sky := clampf(1.0 - overcast * 1.25, 0.0, 1.0)
		var dark := smoothstep(0.55, 0.95, dusk)
		# The sunset's glow on the clouds goes grey under an overcast; lightning lights them blue-white, not orange.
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
			"ground": _rgb(fog_col * 0.78),
		}
		if sky_sys.has_method("set_params"):
			sky_sys.call("set_params", sets)
		else:
			for k: String in sets:
				sky_sys.call("set_param", k, sets[k])

	for mat: ShaderMaterial in [_road_mat, _terrain_mat, _trees_mat, _signs_mat, _props_mat]:
		mat.set_shader_parameter("day_level", _day_level)
		mat.set_shader_parameter("fog_density", _fog_density)
		mat.set_shader_parameter("lightning", _lightning)
		mat.set_shader_parameter("sky_top", Vector3(sky_top.r, sky_top.g, sky_top.b))
		mat.set_shader_parameter("sky_low", Vector3(sky_low.r, sky_low.g, sky_low.b))
		mat.set_shader_parameter("sun_col", Vector3(sun_col.r, sun_col.g, sun_col.b))
		mat.set_shader_parameter("fog_col", Vector3(fog_col.r, fog_col.g, fog_col.b))
	for mat: ShaderMaterial in [_road_mat, _terrain_mat, _props_mat]:
		mat.set_shader_parameter("sun_dir", sun_dir)
	_trees_mat.set_shader_parameter("dir_sign", _dir)
	for mat: ShaderMaterial in [_road_mat, _props_mat]:
		mat.set_shader_parameter("dir_sign", _dir)
		mat.set_shader_parameter("wet", _wet_level)
	_road_mat.set_shader_parameter("headlight_level", _headlight_now)
	_terrain_mat.set_shader_parameter("dir_sign", _dir)
	_terrain_mat.set_shader_parameter("wet", _wet_level)
	_signs_mat.set_shader_parameter("headlight_level", _headlight_now)
	_props_mat.set_shader_parameter("headlight_level", _headlight_now)
	_halo_mat.set_shader_parameter("halo_strength", clampf((1.0 - _day_level) * 0.92 + _fog_density * 0.95, 0.0, 1.25))
	_halo_mat.set_shader_parameter("fog_density", _fog_density)


static func _rgb(c: Color) -> Array:
	return [c.r, c.g, c.b]


## Lamps are lit (street lamps, vehicles' lamps and their glow): with a little slack, so they do not chatter at dusk.
func _lamps_now() -> bool:
	return _lamp_on > (0.10 if _lamps_lit else 0.16)


# --- Bridges overhead: the sound -----------------------------------------------------------------------------------------

## Under a bridge the rain on the roof and the glass stops (sound_bed.gd external_gain) and the air goes by with a
## whoosh. A footbridge is a whoosh and no shelter.
func _step_bridges(dt: float) -> void:
	var hit := -1
	var at := _ob_s.bsearch(_s_now)
	for i: int in [at - 1, at]:
		if i < 0 or i >= _ob_s.size():
			continue
		var half := 2.5 if _ob_kind[i] == BRIDGE_FOOT else maxf(_ob_w[i] * 0.65, 8.5)
		if absf(_ob_s[i] - _s_now) <= half:
			hit = i
	var sheltered := hit >= 0 and _ob_kind[hit] != BRIDGE_FOOT
	_under_bridge = hit >= 0
	if hit >= 0 and hit != _last_bridge and _speed_mps > 8.0:
		_play("bridge_whoosh")
	_last_bridge = hit
	var want := 0.18 if sheltered else 1.0
	_bridge_shelter = move_toward(_bridge_shelter, want, dt * 6.5) if dt > 0.0 else want
	if host != null:
		for bed_id: String in ["rain_roof", "rain_windscreen", "rain_glass", "rain_drops"]:
			var sb: Node = host.system(bed_id)
			if sb != null:
				sb.set("external_gain", _bridge_shelter)


func _play(bed_id: String) -> void:
	var sb: Node = host.system(bed_id) if host != null else null
	if sb != null:
		sb.call("act", "play", {})


# --- Placing the instances ----------------------------------------------------------------------------------------------
# Every place below is in the room's frame with the road straight, as the car stands now: x across (the car's lane is
# 0, the nearside verge negative), z = -(metres ahead). The shaders bend it with the road and bring it on.

## A box. glow: above 0 it is a lamp. speed: 1 stands by the road. afar: seen from further than the land reaches.
## spin: a turbine's blade (radians a second); roll: where the blade is in its turn.
func _box(x: float, y: float, z: float, sx: float, sy: float, sz: float, col: Color, yaw := 0.0, glow := 0.0,
		speed := 1.0, afar := false, spin := 0.0, roll := 0.0, surface := false) -> void:
	if _box_i >= _boxes_mm.instance_count:
		return
	var b := Basis(Vector3.UP, yaw)
	if roll != 0.0:
		b = b * Basis(Vector3.BACK, roll)
	var c := col if glow > 0.05 else col.srgb_to_linear()
	c.a = 0.0 if afar else 1.0
	_boxes_mm.set_instance_transform(_box_i, Transform3D(b.scaled_local(Vector3(sx, sy, sz)), Vector3(x, y, z)))
	_boxes_mm.set_instance_color(_box_i, c)
	# w below 0: a road's surface, lit as the carriageway is (env_motorway_props.gdshader).
	_boxes_mm.set_instance_custom_data(_box_i, Color(glow, speed, spin, -1.0 if surface else 0.0))
	_box_i += 1


## A cylinder, its middle at y. d: its diameter. tower: a cooling tower's shape.
func _cyl(x: float, y: float, z: float, d: float, h: float, col: Color, tower := false) -> void:
	if _cyl_i >= _cyls_mm.instance_count:
		return
	var c := col.srgb_to_linear()
	c.a = 0.0
	_cyls_mm.set_instance_transform(_cyl_i, Transform3D(Basis().scaled_local(Vector3(d, h, d)), Vector3(x, y, z)))
	_cyls_mm.set_instance_color(_cyl_i, c)
	_cyls_mm.set_instance_custom_data(_cyl_i, Color(0.0, 1.0, 0.0, 1.0 if tower else 0.0))
	_cyl_i += 1


func _halo(x: float, y: float, z: float, radius: float, col: Color, speed := 1.0) -> void:
	if _halo_i >= _halos_mm.instance_count or not _lamps_lit:
		return
	_halos_mm.set_instance_transform(_halo_i, Transform3D(Basis().scaled_local(Vector3(radius, radius, 1.0)),
			Vector3(x, y, z)))
	_halos_mm.set_instance_color(_halo_i, col)
	_halos_mm.set_instance_custom_data(_halo_i, Color(speed, 0.0, 0.0, 0.0))
	_halo_i += 1


func _sign(x: float, y: float, z: float, w: float, h: float, key: String, lit := false) -> void:
	if _sign_i >= _signs_mm.instance_count or not _atlas.has(key):
		return
	var uv: Vector4 = _atlas[key]["uv"]
	_signs_mm.set_instance_transform(_sign_i, Transform3D(Basis().scaled_local(Vector3(w, h, 1.0)), Vector3(x, y, z)))
	_signs_mm.set_instance_color(_sign_i, Color(1.0 if lit else 0.0, 0.0, 0.0, 1.0))
	_signs_mm.set_instance_custom_data(_sign_i, Color(uv.x, uv.y, uv.z, uv.w))
	_sign_i += 1


func _tree(x: float, y: float, z: float, w: float, h: float, slot: int, yaw: float, tint: float) -> void:
	if _tree_i >= _trees_mm.instance_count:
		return
	_trees_mm.set_instance_transform(_tree_i, Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(w, h, w)),
			Vector3(x, y, z)))
	_trees_mm.set_instance_custom_data(_tree_i, Color(float(slot % 4), float(slot / 4), tint, 0.0))
	_tree_i += 1


## The whole numbers i for which i * pitch is on the route between `behind` metres behind the car and `ahead` ahead.
func _cells(pitch: float, behind: float, ahead: float) -> Array:
	var a := _s_now - _dir * behind
	var b := _s_now + _dir * ahead
	var lo := clampf(minf(a, b), 0.0, _length)
	var hi := clampf(maxf(a, b), 0.0, _length)
	return range(int(ceil(lo / pitch)), int(floor(hi / pitch)) + 1)


## The entries of a list by chainage between `behind` and `ahead` of the car: [first, one past the last].
func _window(at: PackedFloat64Array, behind: float, ahead: float) -> Vector2i:
	var a := _s_now - _dir * behind
	var b := _s_now + _dir * ahead
	return Vector2i(at.bsearch(minf(a, b)), at.bsearch(maxf(a, b), false))


## Everything by the road, placed where it stands now (a start, a jump, the lamps coming on).
func _place() -> void:
	_place_due = false
	_place_rest()
	_place_trees()
	_trees_every = REPLACE_M * 0.5


## Everything but the trees.
func _place_rest() -> void:
	placings += 1
	_rest_odom = _odom
	_lamps_lit = _lamps_now()
	_placed_matrix = _matrix_active
	_box_i = 0
	_cyl_i = 0
	_sign_i = 0
	_halo_i = 0
	_place_signs()
	_place_barriers()
	_place_lamps()
	_place_bridges()
	_place_traffic()
	_place_slips()
	_place_landmarks()
	_place_skyline()
	_boxes_mm.visible_instance_count = _box_i
	_cyls_mm.visible_instance_count = _cyl_i
	_signs_mm.visible_instance_count = _sign_i
	_halos_mm.visible_instance_count = _halo_i
	for m: ShaderMaterial in [_signs_mat, _props_mat, _halo_mat]:
		m.set_shader_parameter("scroll", 0.0)


## The central reservation's barrier, a length every 14 m, in the style the route gives there; a guard rail at each
## verge where the road is on a viaduct or a bank.
func _place_barriers() -> void:
	for i: int in _cells(14.0, BEHIND, NEAR_AHEAD):
		var s_b := i * 14.0
		var z := -(s_b - _s_now) * _dir
		var fl := _sample_flags(s_b)
		var style := (fl >> 3) & 3
		if style == 1:
			_box(7.3, 0.22, z, 0.75, 1.08, 14.2, Color(0.56, 0.56, 0.54))
		else:
			_box(6.55, 0.28, z, 0.14, 0.36, 14.2, Color(0.58, 0.61, 0.64))
			_box(8.05, 0.28, z, 0.14, 0.36, 14.2, Color(0.58, 0.61, 0.64))
			_box(7.3, -0.05, z, 0.12, 0.58, 0.12, Color(0.42, 0.44, 0.46))
		if ((fl >> 5) & 1) != 0:
			_box(-9.0, 0.38, z, 0.25, 1.35, 14.2, Color(0.52, 0.55, 0.58))
			_box(22.4, 0.38, z, 0.25, 1.35, 14.2, Color(0.52, 0.55, 0.58))
	# At the back of the hard shoulder: a marker post every 100 m (white, a red reflector), and an emergency
	# telephone's orange box every mile.
	for i: int in _cells(100.0, BEHIND, NEAR_AHEAD):
		var z := -(i * 100.0 - _s_now) * _dir
		_box(-9.25, 0.2, z, 0.1, 1.05, 0.05, Color(0.86, 0.86, 0.84))
		_box(-9.25, 0.6, z + 0.03, 0.08, 0.12, 0.02, Color(0.85, 0.08, 0.06), 0.0, 0.5)
		if i % 16 == 0:
			_box(-9.7, 0.45, z - 3.0, 0.42, 1.25, 0.34, Color(0.92, 0.42, 0.05))


## Street lamps on the stretches the route says are lit: a column with two arms in the central reservation every
## 42 m, at the multiples of 42 m (the road shader puts their light on the road there).
## The street lighting at a chainage: Vector2i(style, metres between columns), style 0 where it is dark.
##   1  low-pressure sodium (deep orange), twin arms on a column in the central reservation, every 42 m
##   2  high-pressure sodium (golden), the same
##   3  white LED on single-arm columns on both verges, every 36 m (the newer stretches, with a concrete barrier
##      and no room for columns in the middle)
##   4  high-pressure sodium in the middle, every 63 m: dark between the pools
## Where the route's data says the road is lit, a fifth of it (in lengths of LAMP_BLOCK) is dark all the same, and
## the kind of lighting changes only across such a dark length. env_motorway_road.gdshader draws the pools of light
## from the same styles and spacings (all divide S_WRAP).
func lamp_plan(s_m: float) -> Vector2i:
	var fl := _sample_flags(s_m)
	if (fl & 1) == 0:
		return Vector2i.ZERO
	var block := int(floor(s_m / LAMP_BLOCK))
	if _hash_u(block * 37 + 11) < LAMP_DARK:
		return Vector2i.ZERO
	var first := block
	var n := 0
	while n < 40 and _hash_u((first - 1) * 37 + 11) >= LAMP_DARK:
		first -= 1
		n += 1
	var h := _hash_u(first * 101 + 7)
	if h < 0.45:
		return Vector2i(2 if ((fl >> 1) & 3) == 2 else 1, 42)
	return Vector2i(3, 36) if h < 0.72 else Vector2i(4, 63)


func _place_lamps() -> void:
	var pole := Color(0.46, 0.49, 0.52)
	for pitch: int in [42, 36, 63]:
		for i: int in _cells(float(pitch), BEHIND, NEAR_AHEAD):
			var s_l := float(i * pitch)
			var plan := lamp_plan(s_l)
			if plan.x == 0 or plan.y != pitch:
				continue
			var z := -(s_l - _s_now) * _dir
			# Low-pressure sodium is a deep orange, high-pressure golden, LED white.
			var lamp := Color(1.0, 0.48, 0.08)
			if plan.x == 3:
				lamp = Color(0.86, 0.92, 1.0)
			elif plan.x != 1:
				lamp = Color(1.0, 0.76, 0.34)
			var head := lamp if _lamps_lit else Color(0.75, 0.76, 0.78)
			var glow := 3.0 if _lamps_lit else 0.0
			if plan.x == 3:
				# A column on each verge, its arm over the hard shoulder (none where a slip road is in its place).
				for side: Array in [[-12.6, 1.0], [25.4, -1.0]]:
					var cx: float = side[0]
					var inward: float = side[1]
					if inward > 0.0 and slip_at(s_l).x != INF:
						continue
					var foot := ground_y(s_l, cx) if inward > 0.0 else LAND_Y
					_box(cx, foot + 6.0, z, 0.2, 12.0, 0.2, pole)
					_box(cx + inward * 1.4, foot + 11.9, z, 2.8, 0.14, 0.16, pole)
					_box(cx + inward * 2.6, foot + 11.8, z, 0.9, 0.16, 0.4, head, 0.0, glow)
					_halo(cx + inward * 2.6, foot + 11.7, z, 5.4, lamp * 0.85)
				continue
			_box(7.3, 5.4, z, 0.22, 11.4, 0.22, pole)
			_box(7.3, 10.95, z, 5.2, 0.16, 0.18, pole)
			_box(4.8, 10.82, z, 1.25, 0.28, 0.44, head, 0.0, glow)
			_box(9.8, 10.82, z, 1.25, 0.28, 0.44, head, 0.0, glow)
			_halo(4.8, 10.72, z, 6.2, lamp * 0.9)
			_halo(9.8, 10.72, z, 6.2, lamp * 0.9)


## The signs in view, their posts and gantries.
func _place_signs() -> void:
	var southbound := _dir < 0.0
	var schedule: Array = _r["signs_sb" if southbound else "signs_nb"]
	var win := _window(_r["signs_sb_s" if southbound else "signs_nb_s"], BEHIND, NEAR_AHEAD)
	_nearest_sign = ""
	var nearest := 1e9
	for i in range(win.x, win.y):
		var sg: Dictionary = schedule[i]
		var ahead := (float(sg["s"]) - _s_now) * _dir
		var z := -ahead
		var key := str(sg["key"])
		var sx := float(sg["x"])
		var sy := float(sg["y"])
		var sw := float(sg["w"])
		var sh := float(sg["h"])
		if ahead > 0.0 and ahead < nearest:
			nearest = ahead
			_nearest_sign = key
		if bool(sg["gantry"]):
			# A portal over the carriageway and a matrix signal over each lane; the sign over them, where it has one
			# (a portal with signals alone is lower: it has nothing to carry).
			var steel := Color(0.40, 0.43, 0.46)
			var top := 9.25 if key != "" else 5.6
			_sign(sx, sy, z, sw, sh, key)
			_box(-9.5, top * 0.5 - 0.15, z - 0.55, 0.65, top + 0.75, 0.65, steel)
			_box(6.9, top * 0.5 - 0.15, z - 0.55, 0.65, top + 0.75, 0.65, steel)
			_box(-1.3, top, z - 0.55, 17.2, 0.72, 0.65, steel)
			_box(-1.3, 4.45, z - 0.55, 17.2, 0.36, 0.42, steel)
			for lx: float in [-3.6, 0.0, 3.6]:
				_sign(lx, 4.02, z + 0.06, 1.18, 1.18, "matrix_50" if _matrix_active else "matrix_blank", _matrix_active)
				if _matrix_active:
					_halo(lx, 4.02, z + 0.18, 3.4, Color(1.0, 0.68, 0.12))
		else:
			# A grey back and its posts: two under a wide sign, one under a marker.
			_sign(sx, sy, z, sw, sh, key)
			var post := Color(0.45, 0.47, 0.49)
			_box(sx, sy, z - 0.07, sw + 0.06, sh + 0.06, 0.08, Color(0.32, 0.34, 0.36))
			var post_h := sy + sh * 0.35
			if sw > 1.8:
				_box(sx - sw * 0.32, post_h * 0.5 - 0.32, z - 0.14, 0.14, post_h, 0.14, post)
				_box(sx + sw * 0.32, post_h * 0.5 - 0.32, z - 0.14, 0.14, post_h, 0.14, post)
			else:
				_box(sx, post_h * 0.5 - 0.32, z - 0.14, 0.11, post_h, 0.11, post)


## Where the nearside verge is kept clear of hedge and tree so a sign on it shows: [chainage, how far from the road
## that is (3 m past the sign's far edge)].
func _sign_clearances() -> Array:
	var southbound := _dir < 0.0
	var schedule: Array = _r["signs_sb" if southbound else "signs_nb"]
	var win := _window(_r["signs_sb_s" if southbound else "signs_nb_s"], BEHIND + 10.0, NEAR_AHEAD + 90.0)
	var clear: Array = []
	for i in range(win.x, win.y):
		var sg: Dictionary = schedule[i]
		if not bool(sg["gantry"]):
			clear.append(Vector2(float(sg["s"]), float(sg["w"]) * 0.5 - float(sg["x"]) + 3.0))
	return clear


## The bridges over the road, from where they first show in the haze.
func _place_bridges() -> void:
	var win := _window(_ob_s, BEHIND + 30.0, BRIDGE_AHEAD)
	for i in range(win.x, win.y):
		var z := -(_ob_s[i] - _s_now) * _dir
		# A bridge's angle to the road is the same from either direction (the road turned about is the same line).
		var skew := _ob_skew[i]
		var along := Vector3(sin(skew), 0.0, cos(skew))
		if _ob_kind[i] == BRIDGE_FOOT:
			# A footbridge: a slim deck, open rails, a pier in the central reservation.
			var steel := Color(0.36, 0.42, 0.46)
			_box(6.8, 6.1, z, 40.0, 0.5, 3.0, steel, skew, 0.0, 1.0, true)
			for side: float in [-1.0, 1.0]:
				_box(6.8 + along.x * 1.45 * side, 6.95, z + along.z * 1.45 * side, 40.0, 1.2, 0.08, steel * 0.85, skew,
						0.0, 1.0, true)
			_box(7.3, 2.75, z, 0.7, 6.2, 0.9, Color(0.48, 0.47, 0.45), skew, 0.0, 1.0, true)
			_box(-12.4, 2.75, z, 0.7, 6.2, 0.9, Color(0.48, 0.47, 0.45), skew, 0.0, 1.0, true)
			_box(26.0, 2.75, z, 0.7, 6.2, 0.9, Color(0.48, 0.47, 0.45), skew, 0.0, 1.0, true)
			continue
		var bw := clampf(_ob_w[i], 5.5, 24.0)
		var deck := Color(0.34, 0.37, 0.41) if _ob_kind[i] == BRIDGE_RAIL else Color(0.54, 0.53, 0.50)
		var pier := Color(0.48, 0.47, 0.45)
		_box(6.8, 6.15, z, 42.0, 1.35, bw, deck, skew, 0.0, 1.0, true)
		for side: float in [-1.0, 1.0]:
			_box(6.8 + along.x * bw * 0.48 * side, 7.25, z + along.z * bw * 0.48 * side, 42.0, 0.95, 0.38, deck * 0.85,
					skew, 0.0, 1.0, true)
		_box(7.3, 2.7, z, 1.1, 6.2, minf(bw * 0.72, 9.0), pier, skew, 0.0, 1.0, true)
		_box(-11.2, 2.7, z, 2.6, 6.2, bw * 0.95, pier, skew, 0.0, 1.0, true)
		_box(24.8, 2.7, z, 2.6, 6.2, bw * 0.95, pier, skew, 0.0, 1.0, true)


## The route's landmarks, where and as big as they are.
func _place_landmarks() -> void:
	for lm: Dictionary in _landmarks:
		var ahead := (float(lm["s"]) - _s_now) * _dir
		if ahead < -(BEHIND + 420.0) or ahead > FAR_AHEAD:
			continue
		var z := -ahead
		var lat := float(lm["lat"]) * _dir
		match str(lm["kind"]):
			"bridge_cafe":
				# A services' restaurant in a bridge over the road, its windows lit.
				if ahead > BRIDGE_AHEAD:
					continue
				_box(6.8, 7.4, z, 44.0, 4.2, 16.5, Color(0.52, 0.50, 0.47), 0.0, 0.0, 1.0, true)
				var glow := 1.85 if _lamps_lit else 0.55
				_box(6.8, 7.5, z + 8.32, 36.0, 2.1, 0.18, Color(1.0, 0.84, 0.56), 0.0, glow, 1.0, true)
				_box(6.8, 7.5, z - 8.32, 36.0, 2.1, 0.18, Color(1.0, 0.84, 0.56), 0.0, glow, 1.0, true)
				_box(-13.5, 3.0, z, 4.8, 6.8, 16.0, Color(0.46, 0.44, 0.42), 0.0, 0.0, 1.0, true)
				_box(27.0, 3.0, z, 4.8, 6.8, 16.0, Color(0.46, 0.44, 0.42), 0.0, 0.0, 1.0, true)
			"cooling_towers_8":
				# A power station: eight cooling towers 114 m high in two rows of four, and its 199 m chimney.
				var side := signf(lat) if lat != 0.0 else 1.0
				var foot := ground_y(float(lm["s"]), 174.0 * side)
				var concrete := Color(0.58, 0.57, 0.55)
				for row in 2:
					for col in 4:
						var tz := z + (float(col) - 1.5) * 108.0
						_cyl(lat + side * row * 115.0, foot + 57.0, tz, 88.0, 114.0,
								concrete * (0.94 + 0.04 * ((row + col) % 2)), true)
				_cyl(lat + side * 250.0, foot + 99.5, z - 60.0, 14.0, 199.0, Color(0.50, 0.48, 0.46))
				_box(lat + side * 250.0, foot + 199.5, z - 60.0, 3.0, 3.0, 3.0, Color(1.0, 0.14, 0.10), 0.0, 2.8, 1.0, true)
			"emley_mast":
				# A concrete television tower 330 m high, a red lamp at its top.
				var foot := ground_y(float(lm["s"]), clampf(lat, -168.0, 174.0))
				_cyl(lat, foot + 137.5, z, 22.0, 275.0, Color(0.62, 0.62, 0.60))
				_cyl(lat, foot + 302.0, z, 5.0, 56.0, Color(0.68, 0.68, 0.68))
				_box(lat, foot + 271.0, z, 20.0, 9.0, 20.0, Color(0.44, 0.46, 0.49), 0.0, 0.0, 1.0, true)
				_box(lat, foot + 331.0, z, 3.0, 3.0, 3.0, Color(1.0, 0.12, 0.08), 0.0, 3.0, 1.0, true)
			"viaduct":
				# A viaduct's piers under the road, where the land falls away.
				if ahead > NEAR_AHEAD + 90.0:
					continue
				for pi in range(-3, 4):
					_box(-9.6, -12.0, z + pi * 28.0, 1.8, 24.0, 1.8, Color(0.36, 0.38, 0.40))
					_box(23.0, -12.0, z + pi * 28.0, 1.8, 24.0, 1.8, Color(0.36, 0.38, 0.40))


## The skyline: pylons, masts, chimneys and turbines where the route's data has them, at their own distance from
## the road and their own height.
func _place_skyline() -> void:
	var win := _window(_sky_s, BEHIND, FAR_AHEAD)
	var steel := Color(0.46, 0.49, 0.51)
	for i in range(win.x, win.y):
		var z := -(_sky_s[i] - _s_now) * _dir
		var x := _sky_lat[i] * _dir
		# Never in the carriageways or on the verge.
		if x > -30.0 and x < 44.0:
			x = -30.0 if x < 7.0 else 44.0
		var foot := ground_y(_sky_s[i], clampf(x, -168.0, 174.0))
		var h := maxf(_sky_h[i], 8.0)
		match _sky_kind[i]:
			SKY_PYLON:
				# A lattice pylon: a tapering body and three crossarms.
				_box(x, foot + h * 0.3, z, h * 0.11, h * 0.6, h * 0.11, steel, 0.0, 0.0, 1.0, true)
				_box(x, foot + h * 0.8, z, h * 0.05, h * 0.4, h * 0.05, steel, 0.0, 0.0, 1.0, true)
				_box(x, foot + h * 0.62, z, h * 0.42, 0.65, 0.65, steel, 0.0, 0.0, 1.0, true)
				_box(x, foot + h * 0.76, z, h * 0.48, 0.65, 0.65, steel, 0.0, 0.0, 1.0, true)
				_box(x, foot + h * 0.90, z, h * 0.32, 0.60, 0.60, steel, 0.0, 0.0, 1.0, true)
			SKY_MAST:
				# A lattice mast (radio, telephone): slim, a red lamp at its top after dark.
				_box(x, foot + h * 0.5, z, 1.1, h, 1.1, Color(0.52, 0.54, 0.56), 0.0, 0.0, 1.0, true)
				_box(x, foot + h * 0.86, z, 2.4, h * 0.16, 2.4, Color(0.70, 0.71, 0.72), 0.0, 0.0, 1.0, true)
				if _lamps_lit:
					_box(x, foot + h + 0.4, z, 0.9, 0.9, 0.9, Color(1.0, 0.12, 0.08), 0.0, 2.6, 1.0, true)
			SKY_CHIMNEY:
				_cyl(x, foot + h * 0.5, z, 5.2, h, Color(0.46, 0.28, 0.22))
			SKY_TURBINE:
				# A wind turbine: its tower and three blades turning in the plane that faces the road.
				_cyl(x, foot + h * 0.5, z, 2.8, h, Color(0.82, 0.84, 0.86))
				for blade in 3:
					_box(x, foot + h, z + 1.8, h * 0.42, 1.3, 0.45, Color(0.85, 0.87, 0.89), 0.0, 0.0, 1.0, true, 0.9,
							TAU * blade / 3.0 + float(i))


## Where a slip road's middle is beside the road at a chainage: Vector2(x, how fast it leaves the road, per metre
## travelled: negative when it is coming in), or Vector2(INF, 0) where there is none.
func slip_at(s_m: float) -> Vector2:
	var southbound := _dir < 0.0
	for way in 2:
		var key := ("offs" if way == 0 else "ons") + ("_sb" if southbound else "_nb")
		var at: PackedFloat64Array = _r.get(key, PackedFloat64Array())
		var i := at.bsearch(s_m)
		for k: int in [i - 1, i]:
			if k < 0 or k >= at.size():
				continue
			# How far past where it begins to leave (a way off), or short of where it has joined (a way on).
			var t := (s_m - at[k]) * _dir + SLIP_LEAVES
			if way == 1:
				t = (at[k] - s_m) * _dir - (SLIP_LANE_FROM - SLIP_LEAVES)
			if t < -(SLIP_LANE_FROM - SLIP_LEAVES):
				continue
			var out := 0.0
			var slope := 0.0
			if t > SLIP_BEND:
				out = SLIP_SLOPE * SLIP_BEND * 0.5 + SLIP_SLOPE * (t - SLIP_BEND)
				slope = SLIP_SLOPE
			elif t > 0.0:
				out = SLIP_SLOPE * t * t / (2.0 * SLIP_BEND)
				slope = SLIP_SLOPE * t / SLIP_BEND
			if out <= SLIP_OUT:
				return Vector2(SLIP_X - out, slope if way == 0 else -slope)
	return Vector2(INF, 0.0)


## The slip roads in view: lengths of tarmac 10 m long with a white line at each edge, on the land where they leave
## the road's own level.
func _place_slips() -> void:
	var tarmac := Color(0.20, 0.20, 0.21)
	var paint := Color(0.86, 0.87, 0.85)
	for i: int in _cells(10.0, BEHIND, NEAR_AHEAD):
		var s_c := i * 10.0
		var slip := slip_at(s_c)
		if slip.x == INF:
			continue
		var z := -(s_c - _s_now) * _dir
		var yaw := atan(slip.y)
		# 6 cm over the road beside it, or on the land where the land is higher.
		var top := maxf(maxf(ground_y(s_c, slip.x), ground_y(s_c, slip.x - SLIP_WIDTH * 0.5)), LAND_Y) + 0.06
		var inner := slip.x + SLIP_WIDTH * 0.5
		_box(slip.x, top - 0.3, z, SLIP_WIDTH, 0.6, 10.4, tarmac, yaw, 0.0, 1.0, false, 0.0, 0.0, true)
		_box(slip.x - SLIP_WIDTH * 0.5 + 0.3, top + 0.005, z, 0.15, 0.02, 10.4, paint, yaw, 0.0, 1.0, false, 0.0, 0.0, true)
		if slip.y == 0.0:
			# Beside lane 1: the short wide marks of a lane that leaves or joins.
			for k in 3:
				_box(inner - 0.2, top + 0.005, z + (k - 1) * 3.3, 0.2, 0.02, 1.4, paint, 0.0, 0.0, 1.0, false, 0.0, 0.0, true)
			continue
		_box(inner - 0.3, top + 0.005, z, 0.15, 0.02, 10.4, paint, yaw, 0.0, 1.0, false, 0.0, 0.0, true)
		# The nose: tarmac between the two roads while they are less than 9 m apart, with white chevrons on it.
		var road_edge := SLIP_X + SLIP_WIDTH * 0.5
		var gap := road_edge - inner
		if gap > 0.6 and gap < 9.0:
			_box(road_edge - gap * 0.5, top - 0.31, z, gap + 0.4, 0.6, 10.4, tarmac, 0.0, 0.0, 1.0, false, 0.0, 0.0, true)
			for k in 2:
				_box(road_edge - gap * 0.5, top + 0.005, z + (k - 0.5) * 5.0, 0.5, 0.02, gap * 1.25, paint,
						(PI * 0.25) * (1.0 if slip.y > 0.0 else -1.0) * _dir, 0.0, 1.0, false, 0.0, 0.0, true)


## Trees and hedges on the banks, in cells of 7.5 m along the road: a hedge at the fence, a belt of trees behind it,
## woods behind those where the route's data has woodland; shrubs in the central reservation where the route has
## them.
func _place_trees() -> void:
	_trees_odom = _odom
	_tree_i = 0
	for i: int in _cells(28.0, BEHIND, NEAR_AHEAD):
		if ((_sample_flags(i * 28.0) >> 3) & 3) == 2:
			_tree(7.3, -0.32, -(i * 28.0 - _s_now) * _dir, 2.3, 1.55, 8 + (i % 4), float(i) * 1.1, 0.88)
	var clear := _sign_clearances()
	for cell: int in _cells(7.5, BEHIND, NEAR_AHEAD):
		var s_t := cell * 7.5
		var z := -(s_t - _s_now) * _dir
		var fl := _sample_flags(s_t)
		var wood_left := (fl >> 8) & 15
		var wood_right := (fl >> 12) & 15
		if _dir < 0.0:
			var swap := wood_left
			wood_left = wood_right
			wood_right = swap
		# Belts of trees and open stretches, each a few hundred metres, thicker where the data has woodland.
		var belt_left := clampf(0.62 + 0.34 * sin(s_t * 0.0085 + 0.4) + wood_left * 0.045, 0.28, 1.0)
		var belt_right := clampf(0.62 + 0.34 * cos(s_t * 0.0078 - 0.6) + wood_right * 0.045, 0.28, 1.0)
		# Open on the side of a landmark that stands by the road, for a mile before it: it is there to be seen.
		for lm: Dictionary in _landmarks:
			if str(lm["kind"]) != "cooling_towers_8":
				continue
			var before := (float(lm["s"]) - s_t) * _dir
			if before > -400.0 and before < 1700.0:
				if float(lm["lat"]) * _dir > 0.0:
					belt_right = 0.22
				else:
					belt_left = 0.22
		# The nearside verge is kept clear from 80 m before a sign to just past it, as far out as the sign reaches.
		var keep_clear := 0.0
		for c: Vector2 in clear:
			var before := (c.x - s_t) * _dir
			if before > -6.0 and before < 80.0:
				keep_clear = maxf(keep_clear, c.y)
		# Nothing grows on a slip road, or for 2 m either side of it.
		var slip := slip_at(s_t)
		if slip.x != INF:
			keep_clear = maxf(keep_clear, SLIP_WIDTH * 0.5 + 2.0 - slip.x)
		for side in 2:
			var belt := belt_left if side == 0 else belt_right
			var wood := wood_left if side == 0 else wood_right
			var h1 := _hash_u(cell * 17 + side * 31)
			var h2 := _hash_u(cell * 53 + side * 97)
			var h3 := _hash_u(cell * 89 + side * 41)
			# The hedge at the fence line (hawthorn, blackthorn, bramble).
			if h1 < clampf(0.76 + belt * 0.22, 0.0, 0.98):
				var hx := (-14.8 - h2 * 3.8) if side == 0 else (25.4 + h2 * 4.2)
				if side == 1 or -hx > keep_clear:
					_tree(hx, _foot(s_t, hx, 5.8 + h2 * 3.0) - 0.12, z + (h1 - 0.5) * 5.5, 5.8 + h2 * 3.0, 3.6 + h3 * 2.2,
							8 + (absi(cell * 7 + side * 3) % 8), h1 * TAU, 0.78 + h2 * 0.26)
			# The belt on the bank (oak, ash, beech, birch, sycamore, pine).
			for fi in (2 if belt > 0.68 else 1):
				var hf := _hash_u(cell * 131 + side * 71 + fi * 23)
				var hf2 := _hash_u(cell * 197 + side * 59 + fi * 37)
				if hf > 0.35 + belt * 0.63:
					continue
				var out := 17.2 + hf * 8.5 + fi * 4.5
				var tx := -out if side == 0 else 14.0 + out
				if side == 0 and out <= keep_clear:
					continue
				var slot := absi(cell * 11 + fi * 5 + side * 3) % 8
				var th := 8.8 + hf2 * 7.8
				_tree(tx, _foot(s_t, tx, th * 0.5) - 0.2, z + (hf - 0.5) * 6.8, th * (0.58 if slot == 7 else 0.88), th, slot,
						hf2 * TAU, 0.76 + hf * 0.28)
			# The woods behind.
			for bi in (2 if (belt > 0.58 or wood >= 4) else 1) + (1 if wood >= 8 else 0):
				var hb := _hash_u(cell * 223 + side * 83 + bi * 29)
				var hb2 := _hash_u(cell * 269 + side * 47 + bi * 13)
				if hb > 0.28 + belt * 0.64 + wood * 0.03:
					continue
				var out := 27.5 + hb * 36.0 + bi * 14.0
				var bx := -out if side == 0 else 14.0 + out
				if side == 0 and out <= keep_clear:
					continue
				var slot := absi(cell * 13 + bi * 7 + side * 5) % 8
				var bh := 10.5 + hb2 * 9.0
				_tree(bx, _foot(s_t, bx, bh * 0.5) - 0.25, z + (hb - 0.5) * 7.5, bh * (0.58 if slot == 7 else 0.90), bh, slot,
						hb2 * TAU, 0.72 + hb * 0.28)
	_trees_mm.visible_instance_count = _tree_i
	_trees_mat.set_shader_parameter("scroll", 0.0)


## Traffic: each lane is a line of vehicles at its own speed, so many metres apart. A vehicle's place in its line is
## from the odometer, so the lines stand still when the car does (a pause holds the whole road).
##   lane 1 (x -3.6): slower than the car, which passes them;
##   lane 3 (x +3.6): the odd faster car, which passes the car;
##   the other carriageway: its lane 1 furthest from the car (lorries keep to it), its lane 3 nearest.
func _place_traffic() -> void:
	var traffic := clampf(float(params.get("traffic", 0.72)), 0.0, 1.0)
	if traffic <= 0.05:
		return
	_lane(-3.6, 0.22, lerpf(125.0, 58.0, traffic), 38.0, 0.38, 0.24, false, 11)
	_lane(3.6, -0.10, lerpf(1500.0, 520.0, traffic), 260.0, 0.0, 0.0, false, 23)
	_lane(18.2, 1.80, lerpf(150.0, 62.0, traffic), 42.0, 0.42, 0.20, true, 37)
	_lane(14.6, 1.95, lerpf(170.0, 74.0, traffic), 97.0, 0.0, 0.22, true, 41)
	_lane(11.0, 2.08, lerpf(420.0, 150.0, traffic), 151.0, 0.0, 0.0, true, 53)


## A lane's vehicles. speed: how fast they come towards the car, as a part of the car's own (the shader's speed).
## lorries, vans: their share of the lane. oncoming: they face the car.
func _lane(x: float, speed: float, spacing: float, phase: float, lorries: float, vans: float, oncoming: bool,
		salt: int) -> void:
	var rel := _odom * speed + phase
	var first := int(floor((rel - 26.0) / spacing))
	var reach := -Z_FRONT + 4.0 + absf(speed) * REPLACE_M
	for slot in range(first, first + int(ceil((reach + 26.0) / spacing)) + 2):
		var z := -(slot * spacing - rel)
		if z > 26.0 or z < -reach:
			continue
		var pick := _hash_u(slot * 43 + salt)
		var kind := 2 if pick < lorries else (1 if pick < lorries + vans else 0)
		_vehicle(x, z, kind, slot + salt, speed, oncoming)


## A vehicle of boxes: 0 a car, 1 a van, 2 an articulated lorry. Its lamps towards the car: red if it goes the
## car's way, white if it comes the other way.
func _vehicle(x: float, z: float, kind: int, id: int, speed: float, oncoming: bool) -> void:
	# Its nose is ahead of it: further from the car going the same way, nearer coming the other way.
	var nose := 1.0 if oncoming else -1.0
	var lamp := Color(1.0, 0.96, 0.86) if oncoming else Color(1.0, 0.10, 0.06)
	var glow := (2.8 if _lamps_lit else 0.95) if oncoming else (2.3 if _lamps_lit else 1.1)
	var halo := 2.8 if oncoming else 1.9
	var half := 2.2
	var lamp_y := 0.54
	var lamp_x := 0.66
	match kind:
		2:
			var trailer: Color = [Color(0.76, 0.78, 0.80), Color(0.16, 0.28, 0.48), Color(0.56, 0.16, 0.16)][absi(id) % 3]
			_box(x, 1.85, z, 2.48, 3.25, 11.8, trailer, 0.0, 0.0, speed)
			_box(x, 1.55, z + nose * 7.1, 2.42, 2.75, 2.4, Color(0.84, 0.85, 0.86), 0.0, 0.0, speed)
			half = 8.32 if oncoming else 5.95
			lamp_y = 0.85 if oncoming else 0.65
			lamp_x = 0.98
			if not oncoming:
				# The marker lamps at the trailer's top corners.
				_box(x - 1.14, 3.35, z + 5.92, 0.16, 0.16, 0.12, Color(1.0, 0.16, 0.08), 0.0, glow, speed)
				_box(x + 1.14, 3.35, z + 5.92, 0.16, 0.16, 0.12, Color(1.0, 0.16, 0.08), 0.0, glow, speed)
		1:
			_box(x, 0.88, z, 2.02, 1.98, 5.2, Color(0.84, 0.85, 0.86), 0.0, 0.0, speed)
			half = 2.64
			lamp_y = 0.72
			lamp_x = 0.75
		_:
			var paint: Color = [Color(0.16, 0.18, 0.22), Color(0.56, 0.58, 0.62), Color(0.14, 0.22, 0.36),
					Color(0.44, 0.14, 0.15)][absi(id) % 4]
			_box(x, 0.42, z, 1.82, 0.78, 4.4, paint, 0.0, 0.0, speed)
			_box(x, 0.96, z - nose * 0.15, 1.48, 0.52, 2.2, paint * 0.78, 0.0, 0.0, speed)
	# The end towards the car is at +z either way: a tail going its way, a nose coming the other.
	for side: float in [-1.0, 1.0]:
		_box(x + side * lamp_x, lamp_y, z + half, 0.32, 0.18, 0.12, lamp, 0.0, glow, speed)
		_halo(x + side * lamp_x, lamp_y, z + half + 0.08, halo, lamp, speed)


static func _hash_u(n: int) -> float:
	var x := sin(float(n) * 12.9898 + 78.233) * 43758.5453
	return x - floorf(x)
