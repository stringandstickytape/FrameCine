extends Node3D

## Draws the planting plan (roadway/planting_plan.gd) with the flora library (docs/environments/flora.md), for the
## roadway (docs/environments/roadway.md). Every chunk hands over its plants packed as MultiMesh buffers
## (chunk_builder.gd pack_plan()); the planter pools them across chunks, one MultiMeshInstance3D per plant and level of detail, so a
## plant costs its few levels' draws however many chunks it grows in. Which level an instance is drawn at goes by its
## distance from the car, with the library's distances (scaled by the room's detail); across the end of a level it is
## drawn in both, cross-faded by the library's dithered fade (INSTANCE_CUSTOM.a). Woods' trees ("<id>@wood") give way
## to their impostors sooner. The pools are put together on a worker thread (assemble()) and handed to the GPU whole.
##
## Light: the library's shaders light themselves (shaders/env_outdoor.gdshaderinc) from global uniforms the planter
## sets in set_light(): the sun, and the sky's light as two fills (from high up away from the sun, and low from the
## other side of the sky, so a side in the shade is not black). No engine lights: three directional ones cost about
## 3.5 ms of GPU a frame on the headset (2026-11-28). roadway.gd gives the values from its one light model, with
## the fog (shaders/env_air.gdshaderinc), the wind, the season and the wet. The street lamps' light (baked into the
## road's
## and the land's vertices) reaches the plants through their brightness: each plant carries the lamps' light where it
## stands (chunk_builder.gd pack_plan(), in the custom colour's alpha until it is drawn) and, while the lamps are on,
## the fills are raised to a lit verge's level and each plant is made as bright as its own light says (lamp_scale).
##
##   setup(detail) ; set_detail(name) ; add_chunk(k, origin, flora) ; remove_chunk(k) ; clear()
##   update(car_world: Vector3, rebase: PackedFloat64Array)   once a frame: a new assembly when due, a done one shown
##   rebased(rebase)                                           the road world moved its origin
##   set_light(sun_dir_abs, sun_colour, sun_energy, sky_colour, sky_energy, lamps)
##   draws() -> int ; triangles() -> int ; instances() -> int ; pools() -> Dictionary {key: [id, lod, count]}
##   bands(key) -> Array [[lod, far end m]]                    the levels a plant is drawn at with this detail
##   static OUTDOOR_LAYER

const FloraLibrary := preload("res://scripts/env/flora/flora_library.gd")

## The visual layer of what the outdoor lights reach (the plants, the traffic): nothing else in a room is on it.
const OUTDOOR_LAYER := 1 << 19
## The room's detail: plants' density (the builder's), how far their levels reach, how far low plants are drawn.
const DETAIL := {
	"low": {"density": 0.6, "reach": 0.7, "low_reach": 0.7},
	"medium": {"density": 1.0, "reach": 1.0, "low_reach": 1.0},
	"high": {"density": 1.3, "reach": 1.3, "low_reach": 1.2},
}
## A new assembly when the car has gone this far since the last one (metres), or a chunk came or went.
const MOVE_M := 15.0
## A lit verge's street light, as a plant's own lamp light reads (chunk_builder.gd _lamp_light()).
const LAMP_REF := 0.55
## The cross-fade across a level's far end: this share of the distance.
const FADE_SHARE := 0.12

var detail := "medium"
## Every plant that has an impostor is drawn as its impostor alone, from the first metre (the hill road's trial,
## 2026-11-29: the owner would sooner have five times the ground cover as impostors than a fifth of it as meshes).
var impostor_only := false
## key -> {id, bands: [[lod, far end]]}
var _cfg := {}
## k -> [origin PackedFloat64Array, flora Dictionary]
var _chunks := {}
## "id|lod" -> MultiMeshInstance3D
var _pools := {}
var _pool_root: Node3D
## The street lamps' part in the plants' light: [the sky's share of the fills, the lamps' per unit of a plant's own
## light]; [1, 0] by day.
var _lamp := Vector2(1.0, 0.0)
var _task := -1
var _mutex := Mutex.new()
var _result: Variant = null
var _dirty := true
var _last_car := Vector3(INF, INF, INF)
var _applied_rebase := PackedFloat64Array([0.0, 0.0, 0.0])
var _rebase := PackedFloat64Array([0.0, 0.0, 0.0])
var assemblies := 0
var last_assembly_ms := 0.0


func setup(p_detail: String) -> void:
	_pool_root = Node3D.new()
	_pool_root.name = "Pools"
	add_child(_pool_root)
	set_detail(p_detail)


## The levels each plant is drawn at with a detail, from the library's own distances.
func set_detail(p_detail: String) -> void:
	detail = p_detail if DETAIL.has(p_detail) else "medium"
	_cfg.clear()
	_dirty = true


func bands(key: String) -> Array:
	if not _cfg.has(key):
		_cfg[key] = _bands_for(key)
	return _cfg[key]


func _bands_for(key: String) -> Array:
	var id := key.trim_suffix("@wood")
	if not FloraLibrary.has(id):
		return []
	var d := FloraLibrary.lod_distances(id)
	var n := FloraLibrary.lod_count(id)
	var kind := str(FloraLibrary.info(id).get("kind", ""))
	var dt: Dictionary = DETAIL[detail]
	var reach := float(dt["reach"])
	var lods: Array = []
	match kind:
		"tree":
			# A tree is the library's octahedral impostor from the first metre, at every detail: the library holds
			# no tree meshes (the owner, 2026-11-29: the impostors are more than good enough in the headset).
			lods = []
		"hedge":
			lods = [[1, d[1]], [2, d[2]], [3, d[3]]] if detail == "high" else [[2, d[2]], [3, d[3]]]
		"shrub", "scrub":
			lods = [[1, d[1]], [3, d[3]]]
		_:
			lods = [[0, d[0]], [1, d[1]], [3, d[3]]] if detail == "high" else [[1, d[1]], [3, d[3]]]
	if detail == "low" and not lods.is_empty():
		lods = [lods[lods.size() - 1]]
	if impostor_only and d.size() > n:
		lods = []
	var out: Array = []
	for e: Array in lods:
		out.append([int(e[0]), float(e[1]) * reach])
	if d.size() > n:
		var imp_end := d[n]
		if kind != "tree" and kind != "hedge":
			imp_end *= float(dt["low_reach"])
		var last_end := float(out[out.size() - 1][1]) if not out.is_empty() else 0.0
		out.append([n, maxf(imp_end, last_end + 1.0)])
	return out


## Everything the plants need, loaded now (the room's load) and not when they first come into view.
func preload_plants(keys: Array) -> void:
	for key: String in keys:
		var id := key.trim_suffix("@wood")
		for b: Array in bands(key):
			FloraLibrary.mesh(id, int(b[0]))


func add_chunk(k: int, origin: PackedFloat64Array, flora: Dictionary) -> void:
	_chunks[k] = [origin, flora]
	_dirty = true


func remove_chunk(k: int) -> void:
	if _chunks.erase(k):
		_dirty = true


func clear() -> void:
	_chunks.clear()
	_dirty = true


func rebased(rebase: PackedFloat64Array) -> void:
	_rebase = rebase.duplicate()
	if _pool_root != null:
		_pool_root.position = Vector3(_applied_rebase[0] - _rebase[0], _applied_rebase[1] - _rebase[1],
				_applied_rebase[2] - _rebase[2])


## Once a frame: show a finished assembly; start another when the car has moved on or the chunks changed.
func update(car_world: Vector3, rebase: PackedFloat64Array) -> void:
	_rebase = rebase.duplicate()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_mutex.lock()
		var r: Variant = _result
		_result = null
		_mutex.unlock()
		if r != null:
			_apply(r)
	if _task < 0 and (_dirty or car_world.distance_to(_last_car) > MOVE_M):
		_dirty = false
		_last_car = car_world
		var job := _job(car_world)
		_task = WorkerThreadPool.add_task(_assemble_task.bind(job), false, "roadway planter")


## The same on this thread when due (tests, pictures: everything there in the frame it is wanted).
func update_now(car_world: Vector3, rebase: PackedFloat64Array, force := false) -> void:
	_rebase = rebase.duplicate()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_mutex.lock()
		_result = null
		_mutex.unlock()
	if not force and not _dirty and car_world.distance_to(_last_car) <= MOVE_M:
		rebased(_rebase)
		return
	_dirty = false
	_last_car = car_world
	_apply(assemble(_job(car_world)))


func _job(car_world: Vector3) -> Dictionary:
	var entries: Array = []
	for k: int in _chunks:
		var c: Array = _chunks[k]
		var o: PackedFloat64Array = c[0]
		entries.append([Vector3(o[0] - _rebase[0], o[1] - _rebase[1], o[2] - _rebase[2]), c[1]])
	var cfg := {}
	for e: Array in entries:
		for key: String in (e[1] as Dictionary):
			if not cfg.has(key):
				cfg[key] = bands(key)
	return {"entries": entries, "car": car_world, "rebase": _rebase.duplicate(), "cfg": cfg, "lamp": _lamp}


func _assemble_task(job: Dictionary) -> void:
	var r := assemble(job)
	_mutex.lock()
	_result = r
	_mutex.unlock()


## The pools for a car place: {rebase, ms, pools: {"id|lod": [PackedFloat32Array buffer, count, AABB]}}. Safe on a
## worker thread (plain data only).
static func assemble(job: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var car: Vector3 = job["car"]
	var cfg: Dictionary = job["cfg"]
	var lamp: Vector2 = job["lamp"]
	var lit := lamp.y > 0.0001 or absf(lamp.x - 1.0) > 0.0001
	var entries: Array = job["entries"]
	# The keys by plant: an impostor or a level shared by a plant's own trees and its woods' goes in one pool.
	var by_pool := {}
	for key: String in cfg:
		var id := key.trim_suffix("@wood")
		var bl: Array = cfg[key]
		for bi in bl.size():
			var pk := "%s|%d" % [id, int(bl[bi][0])]
			if not by_pool.has(pk):
				by_pool[pk] = []
			(by_pool[pk] as Array).append([key, bi])
	var pools := {}
	for pk: String in by_pool:
		var buf := PackedFloat32Array()
		var box := AABB()
		var has_box := false
		for kb: Array in by_pool[pk]:
			var key: String = kb[0]
			var bi: int = kb[1]
			var bl: Array = cfg[key]
			var near := 0.0 if bi == 0 else float(bl[bi - 1][1])
			var far := float(bl[bi][1])
			var w_near := near * FADE_SHARE * 0.5
			var w_far := far * FADE_SHARE * 0.5
			# Drawn in this band from near - w_near to far + w_far; faded in over the near band, out over the far.
			var lo := maxf(near - w_near, 0.0) if bi > 0 else -1.0
			var hi := far + w_far if bi < bl.size() - 1 else far
			for e: Array in entries:
				var fl: Dictionary = e[1]
				if not fl.has(key):
					continue
				var off: Vector3 = e[0]
				var grp: Array = fl[key]
				var src: PackedFloat32Array = grp[0]
				var gb: AABB = grp[1]
				var wb := AABB(gb.position + off, gb.size)
				var dmin := _box_distance(wb, car)
				var dmax := car.distance_to(wb.get_center()) + wb.size.length() * 0.5
				if dmin > hi or dmax < lo:
					continue
				var count := src.size() / 16
				var base := buf.size()
				if dmin >= near + w_near and dmax <= far - w_far:
					# All of the group in this band's middle: as it is, moved into the road world.
					buf.append_array(src)
					for n in count:
						var b := base + n * 16
						buf[b + 3] += off.x
						buf[b + 7] += off.y
						buf[b + 11] += off.z
						if lit:
							buf[b + 13] = (1.0 + buf[b + 13]) * (lamp.x + lamp.y * buf[b + 15]) - 1.0
						buf[b + 15] = 0.0
				else:
					for n in count:
						var a := n * 16
						var p := Vector3(src[a + 3] + off.x, src[a + 7] + off.y, src[a + 11] + off.z)
						var d := car.distance_to(p)
						if d < lo or d > hi:
							continue
						var fade := 0.0
						if bi > 0 and d < near + w_near:
							fade = 1.0 - smoothstep(near - w_near, near + w_near, d)
						if bi < bl.size() - 1 and d > far - w_far:
							fade = maxf(fade, smoothstep(far - w_far, far + w_far, d))
						var b := buf.size()
						buf.append_array(src.slice(a, a + 16))
						buf[b + 3] = p.x
						buf[b + 7] = p.y
						buf[b + 11] = p.z
						if lit:
							buf[b + 13] = (1.0 + buf[b + 13]) * (lamp.x + lamp.y * buf[b + 15]) - 1.0
						buf[b + 15] = fade
				if buf.size() > base:
					box = wb if not has_box else box.merge(wb)
					has_box = true
		if not buf.is_empty():
			# Padded to a round capacity: the pool's storage then changes size only when a plant's count crosses a
			# power of two, not at every assembly (see _apply()).
			var count := buf.size() / 16
			buf.resize(maxi(64, nearest_po2(count)) * 16)
			pools[pk] = [buf, count, box]
	return {"rebase": job["rebase"], "pools": pools, "ms": (Time.get_ticks_usec() - t0) / 1000.0}


static func _box_distance(b: AABB, p: Vector3) -> float:
	var q := p.clamp(b.position, b.end)
	return q.distance_to(p)


## A finished assembly into the pools (made the first time a plant and level are wanted).
func _apply(r: Dictionary) -> void:
	assemblies += 1
	last_assembly_ms = float(r["ms"])
	var pools: Dictionary = r["pools"]
	for pk: String in _pools:
		if not pools.has(pk):
			var mmi: MultiMeshInstance3D = _pools[pk]
			mmi.multimesh.visible_instance_count = 0
			mmi.visible = false
			mmi.set_meta("instances", 0)
	for pk: String in pools:
		var mmi: MultiMeshInstance3D = _pools.get(pk, null)
		if mmi == null:
			mmi = _make_pool(pk)
			if mmi == null:
				continue
		var e: Array = pools[pk]
		var mm := mmi.multimesh
		# The storage is made anew only when the capacity changes: setting instance_count at every assembly (six a
		# second at 70 mph) held the headset at half its frame rate while the car moved (measured 2026-11-28: 72
		# frames a second standing still, 36 moving, the same picture).
		var buf: PackedFloat32Array = e[0]
		var capacity := buf.size() / 16
		if mm.instance_count != capacity:
			mm.instance_count = capacity
		mm.buffer = buf
		mm.visible_instance_count = int(e[1])
		var box: AABB = e[2]
		mm.custom_aabb = box.grow(mmi.get_meta("radius", 20.0))
		mmi.visible = true
		mmi.set_meta("instances", int(e[1]))
	_applied_rebase = (r["rebase"] as PackedFloat64Array).duplicate()
	rebased(_rebase)


func _make_pool(pk: String) -> MultiMeshInstance3D:
	var parts := pk.split("|")
	var id := parts[0]
	var lod := int(parts[1])
	var mesh := FloraLibrary.mesh(id, lod)
	if mesh == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "%s_lod%d" % [id, lod]
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = 1 | OUTDOOR_LAYER
	var size: Array = FloraLibrary.info(id).get("size", [10.0, 10.0, 10.0])
	mmi.set_meta("radius", Vector3(float(size[0]), float(size[1]), float(size[2])).length() * 0.8)
	mmi.set_meta("flora_id", id)
	mmi.set_meta("lod", lod)
	# Scenery outside the car that goes by: no ray check reads it (env_checks.gd OUTSIDE).
	mmi.add_to_group("env_outside")
	_pool_root.add_child(mmi)
	_pools[pk] = mmi
	return mmi


## The outdoor light, to the shaders: the sun (towards it, in the road world's absolute frame) and the sky's light as
## two fills. Colours sRGB, energies as roadway.gd's light model.
## lamps: the street lamps' light where they are on (the land shader's rw_lamps times its 1.15), 0 by day.
func set_light(sun_dir_abs: Vector3, sun_colour: Color, sun_energy: float, sky_colour: Color, sky_energy: float,
		lamps := 0.0) -> void:
	if not is_inside_tree():
		return
	var d := sun_dir_abs.normalized()
	# The sky's two fills: high up from the side away from the sun, and low from the other side of the sky.
	var away := Vector3(-d.x, 0.0, -d.z)
	away = away.normalized() if away.length() > 0.01 else Vector3(0.0, 0.0, 1.0)
	var high := (Vector3.UP * 0.85 + away * 0.5).normalized()
	var low := (Vector3.UP * 0.3 - away * 0.95).normalized()
	# Under lit street lamps the fills rise to a lit verge's level; each plant is then dimmed or kept by its own light.
	var fill := sky_energy + lamps * LAMP_REF
	_lamp = Vector2(sky_energy / maxf(fill, 0.0001), lamps / maxf(fill, 0.0001))
	var lamp_share: float = clampf(lamps * LAMP_REF / maxf(fill, 0.0001), 0.0, 1.0)
	var fill_lin := sky_colour.lerp(Color(1.0, 0.82, 0.55), lamp_share * 0.6).srgb_to_linear()
	var sun_lin := sun_colour.srgb_to_linear()
	# The shaders light themselves from these (shaders/env_outdoor.gdshaderinc): directions in the scene's own space
	# (this node turns with the road world, the sun does not).
	var turn := global_transform.basis.orthonormalized()
	var ds := turn * d
	var dh := turn * high
	var dl := turn * low
	var e_sun := sun_energy if sun_energy > 0.001 else 0.0
	RenderingServer.global_shader_parameter_set("env_out_sun_dir", Vector4(ds.x, ds.y, ds.z, 0.0))
	RenderingServer.global_shader_parameter_set("env_out_sun",
			Vector4(sun_lin.r * e_sun, sun_lin.g * e_sun, sun_lin.b * e_sun, 0.0))
	RenderingServer.global_shader_parameter_set("env_out_high_dir", Vector4(dh.x, dh.y, dh.z, 0.7))
	RenderingServer.global_shader_parameter_set("env_out_low_dir", Vector4(dl.x, dl.y, dl.z, 0.45))
	RenderingServer.global_shader_parameter_set("env_out_fill",
			Vector4(fill_lin.r * fill, fill_lin.g * fill, fill_lin.b * fill, 0.0))
	if absf(_lamp.y - float(get_meta("lamp_sent", -1.0))) > 0.02:
		set_meta("lamp_sent", _lamp.y)
		_dirty = true


func draws() -> int:
	var n := 0
	for pk: String in _pools:
		var mmi: MultiMeshInstance3D = _pools[pk]
		if mmi.visible and int(mmi.get_meta("instances", 0)) > 0:
			n += mmi.multimesh.mesh.get_surface_count()
	return n


func triangles() -> int:
	var n := 0
	for pk: String in _pools:
		var mmi: MultiMeshInstance3D = _pools[pk]
		if mmi.visible and int(mmi.get_meta("instances", 0)) > 0:
			n += FloraLibrary.triangles(str(mmi.get_meta("flora_id")), int(mmi.get_meta("lod"))) \
					* int(mmi.get_meta("instances", 0))
	return n


func instances() -> int:
	var n := 0
	for pk: String in _pools:
		var mmi: MultiMeshInstance3D = _pools[pk]
		if mmi.visible:
			n += int(mmi.get_meta("instances", 0))
	return n


func pools() -> Dictionary:
	var out := {}
	for pk: String in _pools:
		var mmi: MultiMeshInstance3D = _pools[pk]
		out[pk] = [str(mmi.get_meta("flora_id")), int(mmi.get_meta("lod")), int(mmi.get_meta("instances", 0)) if mmi.visible
				else 0]
	return out


## Every pool, for the tests: [MultiMeshInstance3D].
func pool_nodes() -> Array:
	return _pools.values()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
