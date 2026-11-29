extends "res://scripts/env/systems/env_system.gd"

## A hill road in world space, the car travelling along it: a trial for judging comfort on a steep, twisting road
## before anything else is built for one (2026-11-29). Kirkstone Pass: Ambleside up Kirkstone Road to the top, then
## the A592 down to Ullswater. The route is one baked file (tools/hill_route): the road's line every 5 m, the land
## at two grains (10 m near the road, 60 m beyond), the land's colour and the lakes.
##
## What is here: the land to 11 km, a 5.5 m road with its verges, dry-stone walls beside it below the open fell,
## the lakes as flat water, the car on the left of the road.
## What is not: plants, buildings, traffic, signs, weather, times of day.
##
## The viewer's seat stays at the room's origin; the land moves and turns under the car (as roadway.gd). The car
## slows for bends (never more than `bend_g` across), its body follows the road's heading with a damped spring, and
## `tilt` is how much of the road's slope the car takes (1: all of it, 0: the cabin stays level).
##
## For the cabin kit (it asks for the system "motorway"): speed_mph(), rain_level(), wet_level(), wiper_phase(),
## day_level(). Signals: journey.speed, journey.progress. Also car_pose(), car_rates(), current_km(), road_length().

const EnvChecks := preload("res://scripts/env/env_checks.gd")
const LAND_SHADER := preload("res://shaders/env_hillroad_land.gdshader")
const ROAD_SHADER := preload("res://shaders/env_hillroad_road.gdshader")
const WALL_SHADER := preload("res://shaders/env_hillroad_wall.gdshader")

const ROUTES := {"kirkstone": "res://environments/routes/kirkstone.hill"}
const MPH := 0.44704
const ROAD_HALF := 2.75
## The car keeps left: its middle this far left of the road's.
const CAR_LEFT := 1.3
const SEAT_OVER_ROAD := 0.32
const ACCEL := 1.2
const BRAKE := 2.2
const BODY_YAW_OMEGA := 4.0
const BODY_PITCH_OMEGA := 2.2
const REBASE_M := 1200.0
const CAMERA_FAR := 12500.0
const HAZE_FAR := 11000.0
## Dry-stone walls either side of the road below this height above the sea (the open fell above has none).
const WALL_BELOW := 385.0
const WALL_IN := 3.4
const WALL_OUT := 3.9
const WALL_HEIGHT := 1.25
const FAR_CHUNK := 40
const STRIP_CHUNK := 80
const END_MARGIN := 40.0
const SUN_ABS := Vector3(-0.55, 0.62, 0.56)

var _root: Node3D
var _world: Node3D
var _chunks: Array = []
var _mat_land: ShaderMaterial
var _mat_road: ShaderMaterial
var _mat_water: ShaderMaterial
var _mat_wall: ShaderMaterial
var _head := {}
var _n := 0
var _step := 5.0
var _px := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _py := PackedFloat32Array()
var _heading := PackedFloat32Array()
var _kappa := PackedFloat32Array()
var _length := 0.0

var _s := 0.0
var _dir := 1.0
var _speed := 0.0
var _started := false
var _yaw := 0.0
var _yaw_v := 0.0
var _path_h := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _rates := Vector3.ZERO
var _body_reset := true
var _car_xf := Transform3D()
var _rebase_x := 0.0
var _rebase_z := 0.0
var _glow_bearing_sent := -999.0
var _camera_far_was := {}
var triangles := 0


static func spec() -> Dictionary:
	return {
		"kind": "journey",
		"moves_viewer": false,
		"description": "A hill road in world space, the car travelling along it: Kirkstone Pass from Ambleside to "
				+ "Ullswater, the bare land, road and lakes from open data. A trial for judging comfort on a steep, "
				+ "twisting road.",
		"params": {
			"route": {"type": "enum", "values": ROUTES.keys(), "default": "kirkstone", "description": "which bundled route"},
			"direction": {"type": "enum", "values": ["north", "south"], "default": "north", "live": true,
					"description": "which way along the route"},
			"cruise_mph": {"type": "float", "min": 5.0, "max": 60.0, "default": 30.0, "live": true,
					"description": "the speed on the straights"},
			"bend_g": {"type": "float", "min": 0.5, "max": 4.0, "default": 2.0, "live": true,
					"description": "the most sideways acceleration in a bend, m/s2: the car slows to keep to it"},
			"tilt": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "how much of the road's slope the car takes: 1 all of it, 0 the cabin stays level"},
			"speed_scale": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "the speed's part of the cruise (bind it to comfort.motion)"},
		},
		"actions": {"jump_km": "goes to a place on the route (args: km)"},
		"cost": {"draws": 260, "triangles": 700000, "lights": 0, "particles": 0, "texture_mb": 4},
	}


## A windscreen on a moving road: it keeps none of the limits for scenery that goes by but the Motion setting.
static func comfort_for(_p: Dictionary) -> Array:
	return []


func setup() -> void:
	_root = Node3D.new()
	_root.name = "HillRoad"
	own(_root)
	_world = Node3D.new()
	_world.name = "HillWorld"
	_root.add_child(_world)
	var path := str(ROUTES.get(str(params.get("route", "kirkstone")), ROUTES["kirkstone"]))
	if not _load(path):
		push_warning("hillroad: %s did not load" % path)
		return
	_dir = -1.0 if str(params.get("direction", "north")) == "south" else 1.0
	_s = END_MARGIN if _dir > 0.0 else _length - END_MARGIN
	_update_car(0.0)
	_place()


func _param_changed(param: String, _value: Variant) -> void:
	if param == "direction" and _n > 0:
		var d := -1.0 if str(params.get("direction", "north")) == "south" else 1.0
		if d != _dir:
			_dir = d
			_body_reset = true


func act(action: String, args: Dictionary) -> void:
	if action == "jump_km" and _n > 0:
		_s = clampf(float(args.get("km", 0.0)) * 1000.0, END_MARGIN, _length - END_MARGIN)
		_body_reset = true
		_update_car(0.0)
		_place()


# --- The file -----------------------------------------------------------------------------------------------------------

func _load(path: String) -> bool:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 16 or bytes.slice(0, 4).get_string_from_ascii() != "HILL":
		return false
	var json_len := bytes.decode_u32(8)
	var head: Variant = JSON.parse_string(bytes.slice(12, 12 + json_len).get_string_from_utf8())
	if not head is Dictionary:
		return false
	_head = head
	var raw_len := bytes.decode_u32(12 + json_len)
	var raw := bytes.slice(16 + json_len).decompress(raw_len, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != raw_len:
		return false
	var off: Dictionary = _head["offsets"]
	_n = int(_head["points"])
	_step = float(_head["step"])
	_length = (_n - 1) * _step
	var line := raw.slice(int(off["line"]), int(off["line"]) + _n * 12).to_float32_array()
	_px.resize(_n)
	_pz.resize(_n)
	_py.resize(_n)
	for i in _n:
		_px[i] = line[i * 3]
		_pz[i] = line[i * 3 + 1]
		_py[i] = line[i * 3 + 2]
	_heading.resize(_n)
	_kappa.resize(_n)
	for i in _n:
		var a := maxi(i - 1, 0)
		var b := mini(i + 1, _n - 1)
		_heading[i] = atan2(_px[b] - _px[a], -(_pz[b] - _pz[a]))
	for i in _n:
		var a := maxi(i - 2, 0)
		var b := mini(i + 2, _n - 1)
		_kappa[i] = wrapf(_heading[b] - _heading[a], -PI, PI) / maxf((b - a) * _step, 1.0)
	var edge := raw.slice(int(off["edge"]), int(off["edge"]) + _n * 8).to_float32_array()
	_make_materials(raw, off)
	_build_far(raw, off)
	_build_near(raw, off)
	_build_strip(edge)
	_build_lakes(raw, off)
	return true


func _make_materials(raw: PackedByteArray, off: Dictionary) -> void:
	var cw := int(_head["colour_w"])
	var ch := int(_head["colour_h"])
	var img := Image.create_from_data(cw, ch, false, Image.FORMAT_RGB8,
			raw.slice(int(off["colour"]), int(off["colour"]) + cw * ch * 3))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_mat_land = ShaderMaterial.new()
	_mat_land.shader = LAND_SHADER
	_mat_land.set_shader_parameter("land_tex", tex)
	_mat_road = ShaderMaterial.new()
	_mat_road.shader = ROAD_SHADER
	_mat_water = ShaderMaterial.new()
	_mat_water.shader = LAND_SHADER
	_mat_water.set_shader_parameter("flat_colour", Vector3(0.16, 0.26, 0.34))
	_mat_water.set_shader_parameter("flat_mix", 1.0)
	_mat_wall = ShaderMaterial.new()
	_mat_wall.shader = WALL_SHADER
	_mat_wall.set_shader_parameter("height", WALL_HEIGHT)
	var haze := Color(0.56, 0.68, 0.80).srgb_to_linear()
	for m: ShaderMaterial in [_mat_land, _mat_road, _mat_water, _mat_wall]:
		m.set_shader_parameter("haze_colour", Vector3(haze.r, haze.g, haze.b))
		m.set_shader_parameter("sun_dir", SUN_ABS.normalized())
		# An afternoon sun and a blue sky's fill: together about 1 on ground that faces the sun.
		m.set_shader_parameter("sun_colour", Vector3(0.80, 0.74, 0.62))
		m.set_shader_parameter("sky_colour", Vector3(0.27, 0.32, 0.39))
		m.set_shader_parameter("haze_far", HAZE_FAR)


func _add(mesh: ArrayMesh, ox: float, oz: float, name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The land is no part of the cabin's lightmap bake (room_bake.gd takes every mesh that does not say so).
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_world.add_child(mi)
	_chunks.append([mi, ox, oz])


func _uv(x: float, z: float) -> Vector2:
	return Vector2((x - float(_head["x0"])) / (float(_head["far_w"]) * float(_head["far_cell"])),
			(z - float(_head["z0"])) / (float(_head["far_h"]) * float(_head["far_cell"])))


## A square grid of heights as a mesh: `h` holds (nx + 1) rows of (nz + 1)... row-major, `stride` values a row,
## from (i0, j0); cells for which skip[cell] is set are left out. Vertices are metres from (ox, oz).
func _grid(h: PackedFloat32Array, stride: int, rows: int, i0: int, j0: int, nx: int, nz: int, cell: float, ox: float,
		oz: float, skip: Dictionary, per_tile: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var w := nx + 1
	verts.resize(w * (nz + 1))
	norms.resize(w * (nz + 1))
	uvs.resize(w * (nz + 1))
	for j in nz + 1:
		var gj := j0 + j
		for i in nx + 1:
			var gi := i0 + i
			var y := h[gj * stride + gi]
			var hl := h[gj * stride + maxi(gi - 1, 0)]
			var hr := h[gj * stride + mini(gi + 1, stride - 1)]
			var hu := h[maxi(gj - 1, 0) * stride + gi]
			var hd := h[mini(gj + 1, rows - 1) * stride + gi]
			var k := j * w + i
			verts[k] = Vector3(i * cell, y, j * cell)
			norms[k] = Vector3(hl - hr, 2.0 * cell, hu - hd).normalized()
			uvs[k] = _uv(ox + i * cell, oz + j * cell)
	for j in nz:
		for i in nx:
			if per_tile > 0 and skip.has(Vector2i((i0 + i) / per_tile, (j0 + j) / per_tile)):
				continue
			var a := j * w + i
			idx.append_array(PackedInt32Array([a, a + 1, a + w, a + 1, a + w + 1, a + w]))
	if idx.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mat_land)
	triangles += idx.size() / 3
	return mesh


func _heights(raw: PackedByteArray, at: int, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var unit := float(_head.get("height_unit", 0.1))
	for i in count:
		out[i] = raw.decode_u16(at + i * 2) * unit
	return out


func _near_set(raw: PackedByteArray, off: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t in int(_head["tiles"]):
		out.append(Vector2i(raw.decode_u16(int(off["near_index"]) + t * 4), raw.decode_u16(int(off["near_index"]) + t * 4 + 2)))
	return out


func _build_far(raw: PackedByteArray, off: Dictionary) -> void:
	var fw := int(_head["far_w"])
	var fh := int(_head["far_h"])
	var cell := float(_head["far_cell"])
	var per_tile := int(roundf(float(_head["tile_cells"]) * float(_head["fine_cell"]) / cell))
	var h := _heights(raw, int(off["far"]), (fw + 1) * (fh + 1))
	var skip := {}
	for t: Vector2i in _near_set(raw, off):
		skip[t] = true
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	for cj in range(0, fh, FAR_CHUNK):
		for ci in range(0, fw, FAR_CHUNK):
			var nx := mini(FAR_CHUNK, fw - ci)
			var nz := mini(FAR_CHUNK, fh - cj)
			var ox := x0 + ci * cell
			var oz := z0 + cj * cell
			var mesh := _grid(h, fw + 1, fh + 1, ci, cj, nx, nz, cell, ox, oz, skip, per_tile)
			if mesh != null:
				_add(mesh, ox, oz, "Far_%d_%d" % [ci, cj])


func _build_near(raw: PackedByteArray, off: Dictionary) -> void:
	var cells := int(_head["tile_cells"])
	var fine := float(_head["fine_cell"])
	var side := cells + 1
	var tile := cells * fine
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var tiles := _near_set(raw, off)
	for t in tiles.size():
		var h := _heights(raw, int(off["near"]) + t * side * side * 2, side * side)
		var ox := x0 + tiles[t].x * tile
		var oz := z0 + tiles[t].y * tile
		var mesh := _grid(h, side, side, 0, 0, cells, cells, fine, ox, oz, {}, 0)
		if mesh != null:
			_add(mesh, ox, oz, "Near_%d_%d" % [tiles[t].x, tiles[t].y])


## The road's own strip: the paving, and a verge either side down (or up) to the land 16 m out. Inside a tight bend
## the verge is drawn in so its rows never cross.
func _build_strip(edge: PackedFloat32Array) -> void:
	var offs := [-16.0, -9.0, -ROAD_HALF, ROAD_HALF, 9.0, 16.0]
	for c0 in range(0, _n - 1, STRIP_CHUNK):
		var c1 := mini(c0 + STRIP_CHUNK, _n - 1)
		var ox := float(_px[c0])
		var oz := float(_pz[c0])
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		for i in range(c0, c1 + 1):
			var hd := _heading[i]
			var right := Vector3(cos(hd), 0.0, sin(hd))
			var road_y := float(_py[i])
			var radius := 0.7 / maxf(absf(_kappa[i]), 0.0001)
			for r in 6:
				var o: float = offs[r]
				# The inside of the bend is the side the heading turns towards.
				if signf(o) == signf(_kappa[i]):
					o = signf(o) * minf(absf(o), maxf(radius, ROAD_HALF))
				var y := road_y
				if r == 0 or r == 1 or r == 4 or r == 5:
					var land := edge[i * 2] if r < 2 else edge[i * 2 + 1]
					# The land's own bench at 16 m (tools/hill_route Height()), a little under it.
					var outer := land + (road_y - 1.2 - land) * 0.552 - 0.4
					y = outer if (r == 0 or r == 5) else lerpf(road_y, outer, 0.5)
				var p := Vector3(_px[i] - ox, 0.0, _pz[i] - oz) + right * o
				verts.append(Vector3(p.x, y, p.z))
				norms.append(Vector3.UP)
				uvs.append(_uv(_px[i] + right.x * o, _pz[i] + right.z * o) if (r < 2 or r > 3)
						else Vector2(0.0 if r == 2 else 1.0, i * _step))
		var mesh := ArrayMesh.new()
		# Verges (rows 0-1-2 and 3-4-5), then the paving (rows 2-3) with its own UVs: the paving's rows are
		# written again so their UVs can differ from the verge's.
		var v_idx := PackedInt32Array()
		var count := c1 - c0
		for k in count:
			var a := k * 6
			for r: int in [0, 1, 3, 4]:
				# Front faces are clockwise from above: along the road first, then across it.
				v_idx.append_array(PackedInt32Array([a + r, a + 6 + r, a + r + 1, a + r + 1, a + 6 + r, a + 6 + r + 1]))
		var v_uvs := uvs.duplicate()
		for k in count + 1:
			for r: int in [2, 3]:
				var i := c0 + k
				var hd := _heading[i]
				v_uvs[k * 6 + r] = _uv(_px[i] + cos(hd) * offs[r], _pz[i] + sin(hd) * offs[r])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = v_uvs
		arrays[Mesh.ARRAY_INDEX] = v_idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _mat_land)
		var r_idx := PackedInt32Array()
		for k in count:
			var a := k * 6 + 2
			r_idx.append_array(PackedInt32Array([a, a + 6, a + 1, a + 1, a + 6, a + 7]))
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = r_idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(1, _mat_road)
		triangles += (v_idx.size() + r_idx.size()) / 3
		triangles += _add_walls(mesh, c0, c1, ox, oz, edge)
		_add(mesh, ox, oz, "Road_%d" % c0)


## Dry-stone walls on both verges for the points c0..c1, as one more surface of the strip's mesh (none where the
## road is on the open fell). Returns the triangles added.
func _add_walls(mesh: ArrayMesh, c0: int, c1: int, ox: float, oz: float, edge: PackedFloat32Array) -> int:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in range(c0, c1 + 1):
		var hd := _heading[i]
		var right := Vector3(cos(hd), 0.0, sin(hd))
		var road_y := float(_py[i])
		for sd: float in [-1.0, 1.0]:
			var land := edge[i * 2] if sd < 0.0 else edge[i * 2 + 1]
			var outer := land + (road_y - 1.2 - land) * 0.552 - 0.4
			var y9 := lerpf(road_y, outer, 0.5)
			var foot_in := lerpf(road_y, y9, (WALL_IN - ROAD_HALF) / (9.0 - ROAD_HALF)) - 0.3
			var foot_out := lerpf(road_y, y9, (WALL_OUT - ROAD_HALF) / (9.0 - ROAD_HALF)) - 0.3
			var top := maxf(foot_in, foot_out) + 0.3 + WALL_HEIGHT
			var p_in := Vector3(_px[i] - ox, 0.0, _pz[i] - oz) + right * (sd * WALL_IN)
			var p_out := Vector3(_px[i] - ox, 0.0, _pz[i] - oz) + right * (sd * WALL_OUT)
			var along := i * _step
			# The face to the road, the cap, the face to the land: two points each.
			verts.append_array(PackedVector3Array([Vector3(p_in.x, foot_in, p_in.z), Vector3(p_in.x, top, p_in.z),
					Vector3(p_in.x, top, p_in.z), Vector3(p_out.x, top, p_out.z),
					Vector3(p_out.x, top, p_out.z), Vector3(p_out.x, foot_out, p_out.z)]))
			norms.append_array(PackedVector3Array([right * -sd, right * -sd, Vector3.UP, Vector3.UP, right * sd, right * sd]))
			uvs.append_array(PackedVector2Array([Vector2(along, 0.0), Vector2(along, 1.0), Vector2(along, 1.0),
					Vector2(along, 1.0), Vector2(along, 1.0), Vector2(along, 0.0)]))
	for k in c1 - c0:
		if _py[c0 + k] > WALL_BELOW or _py[c0 + k + 1] > WALL_BELOW:
			continue
		for sd in 2:
			for f in 3:
				var a := k * 12 + sd * 6 + f * 2
				idx.append_array(PackedInt32Array([a, a + 1, a + 12, a + 1, a + 13, a + 12]))
	if idx.is_empty():
		return 0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _mat_wall)
	return idx.size() / 3


func _build_lakes(raw: PackedByteArray, off: Dictionary) -> void:
	var at := int(off["lakes"])
	for l in int(_head["lakes"]):
		var level := raw.decode_float(at)
		var count := raw.decode_u32(at + 4)
		var pts := raw.slice(at + 8, at + 8 + count * 8).to_float32_array()
		at += 8 + count * 8
		var ox := float(pts[0])
		var oz := float(pts[1])
		var ring := PackedVector2Array()
		for i in count:
			ring.append(Vector2(pts[i * 2] - ox, pts[i * 2 + 1] - oz))
		var tri := Geometry2D.triangulate_polygon(ring)
		if tri.is_empty():
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		for p: Vector2 in ring:
			verts.append(Vector3(p.x, level + 0.5, p.y))
			norms.append(Vector3.UP)
			uvs.append(Vector2.ZERO)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = tri
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _mat_water)
		triangles += tri.size() / 3
		_add(mesh, ox, oz, "Water_%d" % l)


# --- The drive ----------------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	if _n == 0:
		return
	var dt := clampf(delta, 0.0, 0.2)
	var motion := clampf(float(params.get("speed_scale", 1.0)), 0.0, 1.0)
	if motion < EnvChecks.FLOW_MOTION_FLOOR:
		motion = 0.0
	var state := "preshow"
	if host != null and host.get("timeline") != null:
		state = str(host.timeline.state)
	var cruise := float(params.get("cruise_mph", 30.0)) * MPH
	var want := 0.0 if state == "paused" else cruise * motion
	# Slow for the tightest bend in the next few seconds.
	var ahead := int(ceilf((_speed * 3.0 + 12.0) / _step))
	var i0 := clampi(int(_s / _step), 0, _n - 1)
	var k_max := 0.0
	for k in ahead + 1:
		k_max = maxf(k_max, absf(_kappa[clampi(i0 + int(_dir) * k, 0, _n - 1)]))
	want = minf(want, sqrt(float(params.get("bend_g", 2.0)) / maxf(k_max, 0.00001)))
	if not _started:
		_speed = want
		_started = true
	else:
		_speed = move_toward(_speed, want, (BRAKE if want < _speed else ACCEL) * dt)
	_s += _dir * _speed * dt
	# At an end the car is turned round (a cut, not a manoeuvre) and drives back.
	if _s > _length - END_MARGIN:
		_s = _length - END_MARGIN
		_dir = -1.0
		_body_reset = true
	elif _s < END_MARGIN:
		_s = END_MARGIN
		_dir = 1.0
		_body_reset = true
	_update_car(dt)
	_place()
	if host != null and host.signals != null:
		var vals: Dictionary = host.signals.values
		vals["journey.speed"] = clampf(_speed / maxf(cruise, 0.1), 0.0, 1.0)
		vals["journey.progress"] = clampf(_s / maxf(_length, 1.0), 0.0, 1.0)
		if host.system("weather") == null:
			vals["weather.rain"] = 0.0
			vals["weather.wet"] = 0.0


func _at(s: float) -> Vector3:
	var f := clampf(s / _step, 0.0, _n - 1.001)
	var i := int(f)
	var t := f - i
	return Vector3(lerpf(_px[i], _px[i + 1], t), lerpf(_py[i], _py[i + 1], t), lerpf(_pz[i], _pz[i + 1], t))


func _update_car(dt: float) -> void:
	var f := clampf(_s / _step, 0.0, _n - 1.001)
	var i := int(f)
	var h := lerp_angle(_heading[i], _heading[i + 1], f - i) + (PI if _dir < 0.0 else 0.0)
	var front := _at(_s + _dir * 1.4)
	var back := _at(_s - _dir * 1.4)
	var pitch := atan2(front.y - back.y, 2.8) * clampf(float(params.get("tilt", 1.0)), 0.0, 1.0)
	if _body_reset or dt <= 0.0:
		_yaw = h
		_path_h = h
		_pitch = pitch
		_yaw_v = 0.0
		_pitch_v = 0.0
		_body_reset = false
	else:
		var w := BODY_YAW_OMEGA
		var target_yaw := _yaw + wrapf(h - _yaw, -PI, PI)
		var path_rate := wrapf(h - _path_h, -PI, PI) / dt
		_path_h = h
		_yaw_v += (w * w * (target_yaw - _yaw) + 2.0 * w * (path_rate - _yaw_v)) * dt
		_yaw += _yaw_v * dt
		var wp := BODY_PITCH_OMEGA
		_pitch_v += (wp * wp * (pitch - _pitch) - 2.0 * wp * _pitch_v) * dt
		_pitch += _pitch_v * dt
	_rates = Vector3(rad_to_deg(_yaw_v), rad_to_deg(_pitch_v), 0.0)
	var p := _at(_s)
	# Left of the road's middle, looking along the way the car goes.
	var left := -Vector3(cos(h), 0.0, sin(h))
	var x := p.x + left.x * CAR_LEFT
	var z := p.z + left.z * CAR_LEFT
	if absf(x - _rebase_x) > REBASE_M or absf(z - _rebase_z) > REBASE_M:
		_rebase_x = x
		_rebase_z = z
		for c: Array in _chunks:
			(c[0] as Node3D).position = Vector3(float(c[1]) - _rebase_x, 0.0, float(c[2]) - _rebase_z)
	var basis := Basis(Vector3.UP, -_yaw) * Basis(Vector3.RIGHT, _pitch)
	var road_pt := Vector3(x - _rebase_x, p.y, z - _rebase_z)
	_car_xf = Transform3D(basis, road_pt + basis * Vector3(0.0, SEAT_OVER_ROAD, 0.0))


func _place() -> void:
	if _world == null:
		return
	if _chunks.size() > 0 and (_chunks[0][0] as Node3D).position == Vector3.ZERO and _rebase_x == 0.0 and _rebase_z == 0.0:
		for c: Array in _chunks:
			(c[0] as Node3D).position = Vector3(float(c[1]), 0.0, float(c[2]))
	_world.transform = _car_xf.affine_inverse()
	_ensure_far()
	_follow_sky()


func _ensure_far() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and cam.far < CAMERA_FAR:
		_camera_far_was[cam.get_instance_id()] = cam.far
		cam.far = CAMERA_FAR


func _exit_tree() -> void:
	for id: int in _camera_far_was:
		var cam := instance_from_id(id) as Camera3D
		if cam != null:
			cam.far = float(_camera_far_was[id])
	_camera_far_was.clear()


## The sky's glow stays where the sun is; the car turns under it (as roadway.gd).
func _follow_sky() -> void:
	var sky_sys: Node = host.system("sky") if host != null else null
	if sky_sys == null:
		return
	var facing := float(sky_sys.get("params").get("facing", 15.0)) if sky_sys.get("params") is Dictionary else 15.0
	var sun_bearing := rad_to_deg(atan2(SUN_ABS.x, -SUN_ABS.z))
	var b := fposmod(facing + sun_bearing - rad_to_deg(_yaw), 360.0)
	if absf(wrapf(b - _glow_bearing_sent, -180.0, 180.0)) > 0.5:
		_glow_bearing_sent = b
		sky_sys.call("set_param", "glow_bearing", b)


# --- For the cabin kit, the tests and the dev link ---------------------------------------------------------------------

func speed_mph() -> float:
	return _speed / MPH


func rain_level() -> float:
	return 0.0


func wet_level() -> float:
	return 0.0


func wiper_phase() -> float:
	return 0.0


func day_level() -> float:
	return 0.75


func current_km() -> float:
	return _s / 1000.0


func road_length() -> float:
	return _length


## {"s", "yaw", "pitch", "transform"}: the car in the land's frame (metres from the last rebase).
func car_pose() -> Dictionary:
	return {"s": _s, "yaw": _yaw, "pitch": _pitch, "transform": _car_xf}


## Degrees a second: yaw, pitch, roll.
func car_rates() -> Vector3:
	return _rates


## The road's gradient (rise over run) and bend radius (m, signed; huge when straight) at s.
func road_at(s: float) -> Dictionary:
	var i := clampi(int(s / _step), 1, _n - 2)
	return {"grade": (_py[i + 1] - _py[i - 1]) / (2.0 * _step), "radius": 1.0 / (_kappa[i] if absf(_kappa[i]) > 0.00001 else 0.00001)}
