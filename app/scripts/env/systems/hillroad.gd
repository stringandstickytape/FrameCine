extends "res://scripts/env/systems/env_system.gd"

## A hill road in world space, the car travelling along it: a trial for judging comfort on a steep, twisting road
## before anything else is built for one (2026-11-29). Kirkstone Pass: Ambleside up Kirkstone Road to the top, then
## the A592 down to Ullswater. The route is one baked file (tools/hill_route): the road's line every 5 m, the land
## at two grains (10 m near the road, 60 m beyond), the land's colour and the lakes.
##
## What is here: the land to 11 km, a 5.5 m road with its verges, dry-stone walls beside it below the open fell,
## the lakes as flat water, the car on the left of the road; plants of the flora library (docs/environments/flora.md)
## drawn by the roadway's planter: trees in the map's woods and here and there by the road and in the fields,
## bracken, rough grass, gorse and bramble near the road, grasses and flowers on the verge. The land's colour is
## the baked one, deepened by the map's land cover (woods dark, fell brown-green, meadow green, rock grey).
## What is not: buildings, traffic, signs, weather, times of day.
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
const CARD_SHADER := preload("res://shaders/env_hillroad_card.gdshader")
const Planter := preload("res://scripts/env/systems/roadway/planter.gd")
const FloraLibrary := preload("res://scripts/env/flora/flora_library.gd")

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
## Land cover classes (tools/hill_route Cover).
const MEADOW := 1
const HEATH := 2
const ROCK := 3
const SCRUB := 4
const BUILT := 5
const WOOD := 6
## How far from the car a chunk of trees, and of low plants, is handed to the planter (and taken back a little later).
const TREE_REACH := 3000.0
const LOW_REACH := 420.0
## Trees in woods stand about this far apart; woods are planted this far from the road.
const WOOD_GRID := 13.0
const WOOD_FROM_ROAD := 900.0
const WIND_ABS := Vector3(0.62, 0.0, -0.78)
## Ground cover is drawn as cards: one picture of the plant (made by an image model, with its own transparency;
## tools/flora/generate_card.py) on two crossed quads, one quad facing the eye from a few metres off. None of it is
## the flora library's (the owner, 2026-11-29: the library's low-plant impostors are too coarse beside these).
## Each: [width, height] of the card, metres. A picture is square and as wide as the card; a card lower than it is
## wide (a drift of heather or grass seen from the side, a bramble mound) uses the picture's lower part.
## Small plants are not worth a card each (the owner): grass and heather are drifts.
const CARD_DIR := "res://environments/flora/cards/"
const CARDS := {"bracken": [1.5, 1.5], "bracken_b": [1.0, 1.0], "bracken_c": [1.45, 1.45], "rushes": [1.0, 1.0],
		"foxglove": [1.6, 1.6], "cow_parsley": [1.25, 1.25], "nettle": [1.15, 1.15], "dock": [1.15, 1.15],
		"thistle": [1.25, 1.25], "meadowsweet": [1.35, 1.35], "gorse": [1.7, 1.7], "bramble": [2.8, 1.85],
		"heather_drift": [2.4, 0.86], "grass_drift": [2.6, 1.1]}
## A chunk's cards are drawn while the car is within this of its middle.
const CARD_REACH := 760.0
## Ground cover is planted out to this far from the road, in this many tries a road point and side.
const FIELD_TO := 340.0
const FIELD_SLOTS := 340
const TREES_LOW := [["oak_a", 0.2], ["oak_b", 0.2], ["ash", 0.18], ["sycamore", 0.14], ["birch_a", 0.1], ["alder", 0.1],
		["wild_cherry", 0.08]]
const TREES_HIGH := [["birch_a", 0.25], ["birch_b", 0.2], ["oak_b", 0.2], ["hawthorn", 0.15], ["scots_pine", 0.2]]
const TREES_ROADSIDE := [["hawthorn", 0.35], ["ash", 0.2], ["sycamore", 0.2], ["oak_b", 0.15], ["birch_a", 0.1]]
## Ground cover (every one a card, CARDS): on the verge, on the fell, in pasture.
const VERGE := [["cow_parsley", 0.22], ["nettle", 0.16], ["dock", 0.14], ["foxglove", 0.14], ["thistle", 0.12],
		["meadowsweet", 0.12], ["bracken_b", 0.1]]
const FELL := [["bracken", 0.28], ["bracken_b", 0.12], ["bracken_c", 0.1], ["heather_drift", 0.2],
		["grass_drift", 0.15], ["rushes", 0.1], ["gorse", 0.05]]
const PASTURE := [["grass_drift", 0.35], ["rushes", 0.2], ["bracken_b", 0.1], ["dock", 0.1], ["thistle", 0.1],
		["nettle", 0.08], ["bramble", 0.07]]

var _root: Node3D
var _world: Node3D
var _chunks: Array = []
var _mat_land: ShaderMaterial
var _mat_road: ShaderMaterial
var _mat_water: ShaderMaterial
var _mat_wall: ShaderMaterial
var _planter: Planter
var _card_mats := {}
var _card_mesh := {}
var card_count := 0
var _strip_queue: Array = []
var _strip_task_id := -1
var _strip_done: Array = []
var _strip_mutex := Mutex.new()
var strips_planted := 0
var _far_h := PackedFloat32Array()
var _near_h := {}
var _edge := PackedFloat32Array()
var _cover := PackedByteArray()
var _road_cells := {}
## [k, origin, flora, centre x, centre z, reach, shown]
var _plant_chunks: Array = []
var _stream_in := 0.0
var plant_count := 0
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
		# The stretches still to plant, nearest the new place first.
		var here := int(_s / _step)
		_strip_queue.sort_custom(func(x: int, y: int) -> bool: return absi(x - here) < absi(y - here))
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
	_edge = edge
	var cw := int(_head["colour_w"])
	var ch := int(_head["colour_h"])
	_cover = raw.slice(int(off["cover"]), int(off["cover"]) + cw * ch) if off.has("cover") else PackedByteArray()
	for i in _n:
		var key := Vector2i(floori(_px[i] / 50.0), floori(_pz[i] / 50.0))
		# Taken out, added to and put back: a packed array in a dictionary is not changed in place.
		var cell: PackedInt32Array = _road_cells.get(key, PackedInt32Array())
		cell.append(i)
		_road_cells[key] = cell
	_make_materials(raw, off)
	_build_far(raw, off)
	_build_near(raw, off)
	_build_strip(edge)
	_build_lakes(raw, off)
	_build_plants()
	return true


func _make_materials(raw: PackedByteArray, off: Dictionary) -> void:
	var cw := int(_head["colour_w"])
	var ch := int(_head["colour_h"])
	var img := Image.create_from_data(cw, ch, false, Image.FORMAT_RGB8,
			_deepen(raw.slice(int(off["colour"]), int(off["colour"]) + cw * ch * 3)))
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


## The baked colour is a pale grey-green everywhere: more of its own colour, and the map's land cover over it.
func _deepen(rgb: PackedByteArray) -> PackedByteArray:
	var tints := {MEADOW: [Vector3(0.30, 0.42, 0.18), 0.45], HEATH: [Vector3(0.36, 0.33, 0.20), 0.5],
			ROCK: [Vector3(0.42, 0.42, 0.41), 0.6], SCRUB: [Vector3(0.24, 0.30, 0.15), 0.6],
			BUILT: [Vector3(0.40, 0.38, 0.35), 0.5], WOOD: [Vector3(0.13, 0.21, 0.10), 0.8]}
	var has_cover := _cover.size() * 3 == rgb.size()
	for i in rgb.size() / 3:
		var c := Vector3(rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]) / 255.0
		var luma := c.x * 0.3 + c.y * 0.59 + c.z * 0.11
		c = (Vector3(luma, luma, luma) + (c - Vector3(luma, luma, luma)) * 1.8) * 0.85
		if has_cover and _cover[i] != 0:
			var t: Array = tints[int(_cover[i])]
			c = c.lerp(t[0], float(t[1]))
		rgb[i * 3] = int(clampf(c.x, 0.0, 1.0) * 255.0)
		rgb[i * 3 + 1] = int(clampf(c.y, 0.0, 1.0) * 255.0)
		rgb[i * 3 + 2] = int(clampf(c.z, 0.0, 1.0) * 255.0)
	return rgb


func _add(mesh: ArrayMesh, ox: float, oz: float, name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The land is no part of the cabin's lightmap bake (room_bake.gd takes every mesh that does not say so).
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_world.add_child(mi)
	mi.position = Vector3(ox - _rebase_x, 0.0, oz - _rebase_z)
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
	_far_h = h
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
		_near_h[tiles[t]] = h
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


# --- Plants -------------------------------------------------------------------------------------------------------------

## The land's height at a place: the near grid where there is one, else the far grid.
func ground(x: float, z: float) -> float:
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var cells := int(_head["tile_cells"])
	var fine := float(_head["fine_cell"])
	var tile := cells * fine
	var t := Vector2i(floori((x - x0) / tile), floori((z - z0) / tile))
	if _near_h.has(t):
		var h: PackedFloat32Array = _near_h[t]
		var fx := clampf((x - x0 - t.x * tile) / fine, 0.0, cells - 0.001)
		var fz := clampf((z - z0 - t.y * tile) / fine, 0.0, cells - 0.001)
		var i := int(fx)
		var j := int(fz)
		var w := cells + 1
		return lerpf(lerpf(h[j * w + i], h[j * w + i + 1], fx - i), lerpf(h[(j + 1) * w + i], h[(j + 1) * w + i + 1], fx - i), fz - j)
	var cell := float(_head["far_cell"])
	var fw := int(_head["far_w"])
	var fh := int(_head["far_h"])
	var gx := clampf((x - x0) / cell, 0.0, fw - 0.001)
	var gz := clampf((z - z0) / cell, 0.0, fh - 0.001)
	var gi := int(gx)
	var gj := int(gz)
	var fw1 := fw + 1
	return lerpf(lerpf(_far_h[gj * fw1 + gi], _far_h[gj * fw1 + gi + 1], gx - gi),
			lerpf(_far_h[(gj + 1) * fw1 + gi], _far_h[(gj + 1) * fw1 + gi + 1], gx - gi), gz - gj)


## The map's land cover at a place (0 where it says nothing).
func cover_at(x: float, z: float) -> int:
	if _cover.is_empty():
		return 0
	var cw := int(_head["colour_w"])
	var cell := float(_head["colour_cell"])
	var i := clampi(int((x - float(_head["x0"])) / cell), 0, cw - 1)
	var j := clampi(int((z - float(_head["z0"])) / cell), 0, int(_head["colour_h"]) - 1)
	return int(_cover[j * cw + i])


## Metres to the nearest point of the road's line (1e9 when none is within about 50 m), leaving out the points
## within `but` of the index `own` (the stretch a roadside plant belongs to).
func road_distance(x: float, z: float, own := -1000, but := 0) -> float:
	var cx := floori(x / 50.0)
	var cz := floori(z / 50.0)
	var best := 1e18
	for a in range(cx - 1, cx + 2):
		for b in range(cz - 1, cz + 2):
			var cell: Variant = _road_cells.get(Vector2i(a, b))
			if cell == null:
				continue
			for i: int in cell:
				if absi(i - own) <= but:
					continue
				var d := (_px[i] - x) * (_px[i] - x) + (_pz[i] - z) * (_pz[i] - z)
				if d < best:
					best = d
	return sqrt(best) if best < 1e17 else 1e9


static func _rand(a: int, b: int, salt: int) -> float:
	return float(hash(Vector3i(a, b, salt)) & 0xFFFFFF) / 16777216.0


static func _pick(table: Array, r: float) -> String:
	var acc := 0.0
	for e: Array in table:
		acc += float(e[1])
		if r < acc:
			return str(e[0])
	return str(table[table.size() - 1][0])


## One plant into a chunk's plan (plan: key -> [buffer, lowest corner, highest corner]; places are metres from the
## chunk's origin), with a yaw, a size and the library's per-plant data from its seed.
func _put(plan: Dictionary, key: String, x: float, y: float, z: float, seed: float, size_from := 0.8, size_to := 1.2) -> void:
	if not plan.has(key):
		plan[key] = [PackedFloat32Array(), Vector3.INF, -Vector3.INF]
	var e: Array = plan[key]
	var a := seed * TAU * 7.0
	var sc := lerpf(size_from, size_to, fposmod(seed * 13.7, 1.0))
	var c := cos(a) * sc
	var sn := sin(a) * sc
	var buf: PackedFloat32Array = e[0]
	buf.append_array(PackedFloat32Array([c, 0.0, sn, x, 0.0, sc, 0.0, y, -sn, 0.0, c, z,
			seed, (fposmod(seed * 31.3, 1.0) - 0.5) * 0.3, (fposmod(seed * 57.1, 1.0) - 0.5) * 0.06, 0.0]))
	e[0] = buf
	var p := Vector3(x, y, z)
	e[1] = (e[1] as Vector3).min(p)
	e[2] = (e[2] as Vector3).max(p)
	plant_count += 1


## A card plant's material and mesh (two quads crossed at its foot), made once.
func _card(key: String) -> ArrayMesh:
	if _card_mesh.has(key):
		return _card_mesh[key]
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(CARD_DIR + key + ".png")) != OK:
		push_warning("hillroad: the card %s did not load" % key)
		_card_mesh[key] = null
		return null
	img.generate_mipmaps()
	var mat := ShaderMaterial.new()
	mat.shader = CARD_SHADER
	mat.set_shader_parameter("card", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("width", float(CARDS[key][0]))
	mat.set_shader_parameter("height", float(CARDS[key][1]))
	_light_material(mat)
	_card_mats[key] = mat
	var wd := float(CARDS[key][0])
	var h := float(CARDS[key][1])
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for q in 2:
		var across := Vector3(0.5 * wd, 0.0, 0.0) if q == 0 else Vector3(0.0, 0.0, 0.5 * wd)
		var b := verts.size()
		verts.append_array(PackedVector3Array([-across, across, across + Vector3(0, h, 0), -across + Vector3(0, h, 0)]))
		uvs.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		# Which quad (the shader turns the first to the eye and narrows the second away, beyond a few metres).
		uv2s.append_array(PackedVector2Array([Vector2(q, 0), Vector2(q, 0), Vector2(q, 0), Vector2(q, 0)]))
		norms.append_array(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]))
		idx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	_card_mesh[key] = mesh
	return mesh


## The sun, sky and haze every material of this system is lit by.
func _light_material(m: ShaderMaterial) -> void:
	var haze := Color(0.56, 0.68, 0.80).srgb_to_linear()
	m.set_shader_parameter("haze_colour", Vector3(haze.r, haze.g, haze.b))
	m.set_shader_parameter("sun_dir", SUN_ABS.normalized())
	m.set_shader_parameter("sun_colour", Vector3(0.80, 0.74, 0.62))
	m.set_shader_parameter("sky_colour", Vector3(0.27, 0.32, 0.39))
	m.set_shader_parameter("haze_far", HAZE_FAR)


## A chunk's plants of one card kind as one MultiMesh, drawn while the car is near.
func _add_cards(key: String, e: Array, ox: float, oz: float) -> void:
	var mesh := _card(key)
	if mesh == null:
		return
	var buf: PackedFloat32Array = e[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var lo: Vector3 = e[1]
	var hi: Vector3 = e[2]
	mm.custom_aabb = AABB(lo, hi - lo).grow(2.5)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Cards_%s_%d" % [key, _chunks.size()]
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = CARD_REACH
	_world.add_child(mmi)
	# Put where it stands now: a stretch planted later comes after the land's origin has moved.
	mmi.position = Vector3(ox - _rebase_x, 0.0, oz - _rebase_z)
	_chunks.append([mmi, ox, oz])
	card_count += mm.instance_count
	triangles += mm.instance_count * 4


func _keep(plan: Dictionary, k: int, ox: float, oz: float, cx: float, cz: float, reach: float) -> void:
	for key: String in CARDS:
		if plan.has(key):
			_add_cards(key, plan[key], ox, oz)
			plan.erase(key)
	if plan.is_empty():
		return
	var flora := {}
	for key: String in plan:
		var e: Array = plan[key]
		flora[key] = [e[0], AABB(e[1], (e[2] as Vector3) - (e[1] as Vector3))]
	_plant_chunks.append([k, PackedFloat64Array([ox, 0.0, oz]), flora, cx, cz, reach, false])


## The road's own strip's height `o` metres out from the road's middle at point i on a side (-1 left, 1 right), o
## up to 16.
func _verge_y(i: int, sd: float, o: float) -> float:
	var road_y := float(_py[i])
	var land := _edge[i * 2] if sd < 0.0 else _edge[i * 2 + 1]
	var outer := land + (road_y - 1.2 - land) * 0.552 - 0.4
	var y9 := lerpf(road_y, outer, 0.5)
	if o > 9.0:
		return lerpf(y9, outer, clampf((o - 9.0) / 7.0, 0.0, 1.0))
	return lerpf(road_y, y9, clampf((o - ROAD_HALF) / (9.0 - ROAD_HALF), 0.0, 1.0))


func _build_plants() -> void:
	if _cover.is_empty():
		return
	_planter = Planter.new()
	_planter.name = "Plants"
	_world.add_child(_planter)
	# Impostors alone, and about five times the ground cover a mesh planting would have (the owner, 2026-11-29).
	_planter.impostor_only = true
	_planter.setup("medium")
	var keys: Array = []
	for table: Array in [TREES_LOW, TREES_HIGH, TREES_ROADSIDE, VERGE, FELL, PASTURE]:
		for e: Array in table:
			if FloraLibrary.has(str(e[0])) and not keys.has(str(e[0])):
				keys.append(str(e[0]))
	_planter.preload_plants(keys)
	FloraLibrary.set_season(0.55)
	FloraLibrary.set_wet(0.0)
	# By the road (the verge, the bank beyond the wall, the ground out to FIELD_TO, a tree here and there): planned
	# a stretch at a time on a worker thread, nearest the car first; the stretch the car stands on, now.
	var first := int(_s / _step) / STRIP_CHUNK * STRIP_CHUNK
	_keep_strip(_plan_strip(first))
	for c0 in range(0, _n - 1, STRIP_CHUNK):
		if c0 != first:
			_strip_queue.append(c0)
	_strip_queue.sort_custom(func(x: int, y: int) -> bool: return absi(x - first) < absi(y - first))
	# The map's woods within WOOD_FROM_ROAD of the road, and a tree here and there in the fields: 300 m tiles.
	var tile := 300.0
	var tiles := {}
	var span := int(ceilf(WOOD_FROM_ROAD / tile))
	for i in range(0, _n, 20):
		var t := Vector2i(floori(_px[i] / tile), floori(_pz[i] / tile))
		for a in range(-span, span + 1):
			for b in range(-span, span + 1):
				tiles[t + Vector2i(a, b)] = true
	var per := int(tile / WOOD_GRID)
	for t: Vector2i in tiles:
		var ox := t.x * tile
		var oz := t.y * tile
		var plan := {}
		for b in per:
			for a in per:
				var gx := t.x * per + a
				var gz := t.y * per + b
				var x := ox + (a + _rand(gx, gz, 200)) * WOOD_GRID
				var z := oz + (b + _rand(gx, gz, 201)) * WOOD_GRID
				var cov := cover_at(x, z)
				var wood := cov == WOOD
				# In the open: one place in about 150 below 300 m (a field tree), none on rock or in a village.
				if not wood and (cov == ROCK or cov == BUILT or cov == HEATH or _rand(gx, gz, 202) > 0.0065):
					continue
				if road_distance(x, z) < 26.0:
					continue
				var y := ground(x, z)
				if not wood and y > 300.0:
					continue
				_put(plan, _pick(TREES_HIGH if y > 220.0 else TREES_LOW, _rand(gx, gz, 203)), x - ox, y - 0.2, z - oz,
						_rand(gx, gz, 204), 0.75, 1.2)
		_keep(plan, 20000 + _plant_chunks.size(), ox, oz, ox + tile * 0.5, oz + tile * 0.5, TREE_REACH)


## One stretch of road's plants (the points c0 to c0 + STRIP_CHUNK): [c0, low plants' plan, trees' plan]. Reads
## only what setup made, so it may run on a worker thread.
func _plan_strip(c0: int) -> Array:
	var c1 := mini(c0 + STRIP_CHUNK, _n - 1)
	var ox := float(_px[c0])
	var oz := float(_pz[c0])
	var low := {}
	var trees := {}
	for i in range(c0, c1):
		if absf(_kappa[i]) > 1.0 / 14.0:
			continue
		var hd := _heading[i]
		var right := Vector3(cos(hd), 0.0, sin(hd))
		var alt := float(_py[i])
		for side in 2:
			var sd := -1.0 if side == 0 else 1.0
			var walled := alt <= WALL_BELOW
			# The verge between the paving and the wall (or the open fell's edge).
			for n in 5:
				if _rand(i, side, 1 + n * 200) > 0.9:
					continue
				var o := lerpf(2.95, 3.25, _rand(i, side, 2 + n * 200)) if walled else lerpf(3.0, 4.4, _rand(i, side, 2 + n * 200))
				var along := (_rand(i, side, 3 + n * 200) - 0.5) * _step
				var x := _px[i] + right.x * sd * o - right.z * along
				var z := _pz[i] + right.z * sd * o + right.x * along
				if road_distance(x, z, i, 14) > 5.0:
					_put(low, _pick(VERGE, _rand(i, side, 4 + n * 200)), x - ox, _verge_y(i, sd, o), z - oz,
							_rand(i, side, 5 + n * 200), 0.6, 1.0)
			# Beyond the wall, on the verge's bank: thick.
			for n in 16:
				if _rand(i, side, 6000 + n) > 0.85:
					continue
				var o := lerpf(4.4, 9.0, _rand(i, side, 6100 + n))
				var along := (_rand(i, side, 6200 + n) - 0.5) * _step
				var x := _px[i] + right.x * sd * o - right.z * along
				var z := _pz[i] + right.z * sd * o + right.x * along
				if road_distance(x, z, i, 14) < 9.0:
					continue
				var table: Array = FELL if (alt > 230.0 or cover_at(x, z) == HEATH) else PASTURE
				_put(low, _pick(table, _rand(i, side, 6300 + n)), x - ox, _verge_y(i, sd, o), z - oz, _rand(i, side, 6400 + n))
			# A tree by the road, more of them through a wood.
			var o_tree := lerpf(5.6, 8.6, _rand(i, side, 50))
			var tx := _px[i] + right.x * sd * o_tree
			var tz := _pz[i] + right.z * sd * o_tree
			var chance := 0.3 if cover_at(tx, tz) == WOOD else (0.035 if alt < 300.0 else 0.0)
			if _rand(i, side, 51) < chance and road_distance(tx, tz, i, 14) > 10.0:
				_put(trees, _pick(TREES_ROADSIDE if alt > 200.0 else TREES_LOW, _rand(i, side, 52)), tx - ox,
						_verge_y(i, sd, o_tree) - 0.15, tz - oz, _rand(i, side, 53), 0.7, 1.05)
			# The ground from the bank to FIELD_TO with no gap, thickest near the road: bracken, moor grass,
			# rushes and heather on the fell; tufts, rushes and weeds in pasture. Out to 16 m the road's own strip
			# may be what shows, so a plant there stands on the higher of it and the land.
			for n in FIELD_SLOTS:
				var r := _rand(i, side, 1000 + n)
				var o := 9.0 + (FIELD_TO - 9.0) * pow(r, 1.6)
				# Thinner towards the far edge, so the cover ends in scattered plants and not along a line.
				if _rand(i, side, 7000 + n) < smoothstep(0.55, 1.0, o / FIELD_TO):
					continue
				# Scattered along the road's way by more the further out it is: the lines straight out from the road's
				# points fan apart on a bend, and plants kept to them stand in rows.
				var along := (_rand(i, side, 2000 + n) - 0.5) * (_step + o * 0.5)
				var x := _px[i] + right.x * sd * o - right.z * along
				var z := _pz[i] + right.z * sd * o + right.x * along
				var cov := cover_at(x, z)
				var fell := cov == HEATH or cov == SCRUB or (cov == 0 and alt > 250.0)
				if cov == WOOD or cov == BUILT or cov == ROCK or _rand(i, side, 3000 + n) > (0.6 if fell else 0.3):
					continue
				# No nearer any stretch of the road than it is to its own (a bend's other leg).
				if road_distance(x, z) < minf(o, 24.0) - 1.5:
					continue
				var y := ground(x, z)
				if o < 16.0:
					y = maxf(y, _verge_y(i, sd, o))
				# Further out the plants are fewer and each stands for more: larger.
				var big := 1.0 + o / 260.0
				_put(low, _pick(FELL if fell else PASTURE, _rand(i, side, 4000 + n)), x - ox, y - 0.05, z - oz,
						_rand(i, side, 5000 + n), 0.8 * big, 1.2 * big)
	return [c0, low, trees]


func _keep_strip(r: Array) -> void:
	var c0 := int(r[0])
	var mid := mini(c0 + STRIP_CHUNK / 2, _n - 1)
	_keep(r[1], c0 / STRIP_CHUNK, _px[c0], _pz[c0], _px[mid], _pz[mid], LOW_REACH)
	_keep(r[2], 10000 + c0 / STRIP_CHUNK, _px[c0], _pz[c0], _px[mid], _pz[mid], TREE_REACH)
	strips_planted += 1


func _strip_task(c0: int) -> void:
	var r := _plan_strip(c0)
	_strip_mutex.lock()
	_strip_done = r
	_strip_mutex.unlock()


## One stretch is planned at a time; a finished one is taken in and the next begun.
func _plant_more() -> void:
	if _strip_task_id >= 0:
		if not WorkerThreadPool.is_task_completed(_strip_task_id):
			return
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
		_strip_mutex.lock()
		var r := _strip_done
		_strip_done = []
		_strip_mutex.unlock()
		if not r.is_empty():
			_keep_strip(r)
	if not _strip_queue.is_empty():
		var c0: int = _strip_queue.pop_front()
		_strip_task_id = WorkerThreadPool.add_task(_strip_task.bind(c0), false, "hill road plants")


## Every stretch planted now, on this thread (tests).
func plant_all_now() -> void:
	if _strip_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
		if not _strip_done.is_empty():
			_keep_strip(_strip_done)
			_strip_done = []
	while not _strip_queue.is_empty():
		_keep_strip(_plan_strip(int(_strip_queue.pop_front())))


## Chunks of plants come to the planter as the car nears them and go back when it has left.
func _stream_plants(car_x: float, car_z: float) -> void:
	for c: Array in _plant_chunks:
		var d := Vector2(float(c[3]) - car_x, float(c[4]) - car_z).length()
		if not c[6] and d < float(c[5]):
			_planter.add_chunk(int(c[0]), c[1], c[2])
			c[6] = true
		elif c[6] and d > float(c[5]) * 1.12 + 60.0:
			_planter.remove_chunk(int(c[0]))
			c[6] = false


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
	if _planter != null:
		_plant_more()
		_stream_in -= dt
		if _stream_in <= 0.0:
			_stream_in = 0.5
			_stream_plants(_car_xf.origin.x + _rebase_x, _car_xf.origin.z + _rebase_z)
		var wg := _world.global_transform.basis * WIND_ABS if _world.is_inside_tree() else WIND_ABS
		FloraLibrary.set_wind(Vector2(wg.x, wg.z), 0.3, dt)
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
		if _planter != null:
			_planter.rebased(PackedFloat64Array([_rebase_x, 0.0, _rebase_z]))
	var basis := Basis(Vector3.UP, -_yaw) * Basis(Vector3.RIGHT, _pitch)
	var road_pt := Vector3(x - _rebase_x, p.y, z - _rebase_z)
	_car_xf = Transform3D(basis, road_pt + basis * Vector3(0.0, SEAT_OVER_ROAD, 0.0))


func _place() -> void:
	if _world == null:
		return
	_world.transform = _car_xf.affine_inverse()
	_ensure_far()
	_follow_sky()
	if _planter != null:
		var rebase := PackedFloat64Array([_rebase_x, 0.0, _rebase_z])
		_planter.update(_car_xf.origin, rebase)
		# The plants' own light (their shaders take it from global uniforms, in the scene's frame: every frame, for
		# the land turns under the car), and the same haze as the land's.
		_planter.set_light(SUN_ABS, Color(1.0, 0.95, 0.86), 1.5, Color(0.72, 0.82, 1.0), 0.85)
		var haze := Color(0.56, 0.68, 0.80).srgb_to_linear()
		RenderingServer.global_shader_parameter_set("env_air_fog", Vector4(haze.r, haze.g, haze.b, 3.912 / 16000.0))


func _ensure_far() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and cam.far < CAMERA_FAR:
		_camera_far_was[cam.get_instance_id()] = cam.far
		cam.far = CAMERA_FAR


func _exit_tree() -> void:
	_strip_queue.clear()
	if _strip_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
	# The air back to clear for the next room's plants and vehicles.
	RenderingServer.global_shader_parameter_set("env_air_fog", Vector4(0.6, 0.65, 0.7, 0.0))
	for id: int in _camera_far_was:
		var cam := instance_from_id(id) as Camera3D
		if cam != null:
			cam.far = float(_camera_far_was[id])
	_camera_far_was.clear()


## The sky stays where it is in the world; the car turns under it (as roadway.gd).
func _follow_sky() -> void:
	var sky_sys: Node = host.system("sky") if host != null else null
	if sky_sys == null:
		return
	var facing := float(sky_sys.get("params").get("facing", 15.0)) if sky_sys.get("params") is Dictionary else 15.0
	# The sky's own frame has the room's front facing `facing`; turned to the compass, then by the car, the whole
	# sky (clouds and stars too) stays where it is in the world while the car turns under it.
	sky_sys.call("set_turn", _car_xf.basis.inverse() * Basis(Vector3.UP, -deg_to_rad(facing)))
	var b := fposmod(rad_to_deg(atan2(SUN_ABS.x, -SUN_ABS.z)), 360.0)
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
