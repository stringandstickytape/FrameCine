extends Node3D

## A hill road's oncoming traffic (scripts/env/systems/hillroad.gd; docs/environments/hillroad.md): cars and vans of
## the vehicle library (docs/environments/vehicles.md) coming the other way in their own lane, each at its own
## speed, slowing for the bends ahead of it as the viewer's car does and keeping a safe headway behind slower
## vehicles; lamps at dusk, at night, in rain and fog.
## Nothing travels the viewer's way (the car never has to follow or overtake), nothing crosses the middle of the
## road, and a vehicle comes and goes only far off: it is made SPAWN_FROM to SPAWN_TO ahead along the road and
## taken away GONE_BEHIND behind.
##
## Time: the traffic runs while the car does. A paused film holds it; the Motion setting slows it with the car.
##
##   setup(road) ; reset(car_s, car_dir, density) ; step(dt, car_s, car_dir, time_scale)
##   draw(rebase_x, rebase_z, car_world) ; set_look(night, lamps, glow, wet)
##   count() -> int ; vehicles() -> Array[Dictionary] {s, dir, v, id} (tests)

const VehicleLibrary := preload("res://scripts/env/vehicles/vehicle_library.gd")
const Planter := preload("res://scripts/env/systems/roadway/planter.gd")
const SHADOW_SHADER := preload("res://shaders/env_hillroad_shadow.gdshader")
const GLOW_SHADER := preload("res://shaders/env_hillroad_glow.gdshader")

const CLASSES: Array[String] = ["car", "van"]
const MPH := 0.44704
## Vehicles a kilometre of road at full Traffic.
const DENSITY := 3.2
const SPAWN_FROM := 1250.0
const SPAWN_TO := 1700.0
const GONE_BEHIND := 420.0
## No two nearer than this when made, metres.
const GAP := 45.0
## Minimum bumper-to-bumper following headway in the oncoming lane, metres.
const FOLLOW_GAP := 10.0
## A bend is taken at no more than this across (m/s2); speeding up and braking (m/s2).
const BEND := 2.2
const ACC := 1.3
const BRAKE := 2.4
const CAP := 14

class Veh:
	var id := 0
	var s := 0.0
	var dir := -1.0
	var v := 12.0
	var want := 13.0
	var model := ""
	var z_c := 0.0
	var length := 4.5
	var width := 1.9
	var lods := PackedFloat32Array()
	var body := Color.WHITE
	var body2 := Color.WHITE
	var phase := 0.0
	var odo := 0.0
	var braking := false

class PoolSlot:
	var mmi: MultiMeshInstance3D
	var buf := PackedFloat32Array()

var road: Node
var density := 0.5
var _vehicles: Array = []
var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _kinds: Array = []      # [model id, z_c, length, lods, palette, palette2, slowest, fastest, width] a kind
var _pools := {}            # pk -> PoolSlot
var _batches := {}
var _lamps := 0.0
var _head := 0.0
var _glow := 0.0
var _spawn_in := 0.0
var _shadow_mmi: MultiMeshInstance3D
var _shadow_buf := PackedFloat32Array()
var _head_pool_mmi: MultiMeshInstance3D
var _head_pool_mat: ShaderMaterial
var _head_pool_buf := PackedFloat32Array()


func setup(p_road: Node) -> void:
	road = p_road
	_rng.seed = 1961
	var seen_models := {}
	for c: String in CLASSES:
		for vr: String in VehicleLibrary.variants(c):
			var vm := VehicleLibrary.vehicle_mesh(c, vr)
			var parts: Array = vm.get("parts", [])
			# One piece only: nothing towed on a hill road.
			if parts.size() != 1:
				continue
			var id := str(parts[0]["id"])
			var aabb: Array = VehicleLibrary.info(id).get("aabb", [[-1, 0, -2], [1, 1.5, 2]])
			var off: Vector3 = parts[0]["offset"]
			var front := off.z + float(aabb[0][2])
			var back := off.z + float(aabb[1][2])
			var width := maxf(float(aabb[1][0]) - float(aabb[0][0]), 1.4)
			var sp: Array = VehicleLibrary.info(id).get("speed_mph", [60, 70])
			seen_models[id] = true
			for n in maxi(int(roundf(VehicleLibrary.variant_share(c, vr) * VehicleLibrary.class_share(c) * 40.0)), 1):
				_kinds.append([id, (front + back) * 0.5, back - front, VehicleLibrary.lod_distances(id),
						str(vm.get("palette", "car")), str(vm.get("palette2", "car")), float(sp[0]), float(sp[1]), width])
	VehicleLibrary.material()
	VehicleLibrary.halo_material()
	# Preload all vehicle LOD/halo meshes and pre-allocate MultiMesh pools & transform buffers to avoid mid-drive hitches.
	for id: String in seen_models:
		for lod in 3:
			VehicleLibrary.mesh(id, lod)
			_pool("%s|%d" % [id, lod])
		VehicleLibrary.halo_mesh(id)
		_pool("%s|halo" % id)
	_setup_overlays()


func _make_ground_quad(col: Color) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 0.0, -0.5),
		Vector3(0.5, 0.0, 0.5), Vector3(-0.5, 0.0, 0.5),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([col, col, col, col])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _setup_overlays() -> void:
	# Soft dark contact-shadow ellipse under each oncoming vehicle.
	var smat := ShaderMaterial.new()
	smat.shader = SHADOW_SHADER
	smat.set_shader_parameter("opacity", 0.52)
	var smesh := _make_ground_quad(Color.WHITE)
	smesh.surface_set_material(0, smat)
	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	smm.mesh = smesh
	smm.instance_count = CAP
	smm.visible_instance_count = 0
	_shadow_buf.resize(CAP * 12)
	_shadow_mmi = MultiMeshInstance3D.new()
	_shadow_mmi.name = "HillTrafficShadows"
	_shadow_mmi.multimesh = smm
	_shadow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_shadow_mmi.layers = 1 | Planter.OUTDOOR_LAYER
	_shadow_mmi.custom_aabb = AABB(Vector3(-4000, -1000, -4000), Vector3(8000, 2000, 8000))
	_shadow_mmi.visible = false
	_shadow_mmi.add_to_group("env_outside")
	add_child(_shadow_mmi)

	# Warm oncoming headlight ground-pool glow at night (hidden completely by day for zero cost).
	_head_pool_mat = ShaderMaterial.new()
	_head_pool_mat.shader = GLOW_SHADER
	_head_pool_mat.set_shader_parameter("intensity", 0.0)
	_head_pool_mat.set_shader_parameter("fade_near", 140.0)
	_head_pool_mat.set_shader_parameter("fade_far", 360.0)
	var hmesh := _make_ground_quad(Color(1.0, 0.94, 0.78, 0.55))
	hmesh.surface_set_material(0, _head_pool_mat)
	var hmm := MultiMesh.new()
	hmm.transform_format = MultiMesh.TRANSFORM_3D
	hmm.mesh = hmesh
	hmm.instance_count = CAP
	hmm.visible_instance_count = 0
	_head_pool_buf.resize(CAP * 12)
	_head_pool_mmi = MultiMeshInstance3D.new()
	_head_pool_mmi.name = "HillTrafficHeadPools"
	_head_pool_mmi.multimesh = hmm
	_head_pool_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head_pool_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_head_pool_mmi.layers = 1 | Planter.OUTDOOR_LAYER
	_head_pool_mmi.custom_aabb = AABB(Vector3(-4000, -1000, -4000), Vector3(8000, 2000, 8000))
	_head_pool_mmi.visible = false
	_head_pool_mmi.add_to_group("env_outside")
	add_child(_head_pool_mmi)


## The road filled afresh ahead of the car (a start, a jump, a turn at the road's end).
func reset(car_s: float, car_dir: float, p_density: float) -> void:
	density = p_density
	_vehicles.clear()
	if _kinds.is_empty() or density <= 0.0:
		return
	var length := float(road.call("road_length"))
	var want := int(roundf(density * DENSITY * SPAWN_TO / 1000.0))
	for n in mini(want, CAP):
		var ahead := _rng.randf_range(160.0, SPAWN_TO)
		var s := car_s + car_dir * ahead
		if s > 60.0 and s < length - 60.0 and _clear(s):
			_spawn(s, -car_dir)


func _clear(s: float) -> bool:
	for v: Veh in _vehicles:
		if absf(v.s - s) < GAP:
			return false
	return true


func _spawn(s: float, dir: float) -> void:
	var k: Array = _kinds[_rng.randi() % _kinds.size()]
	var v := Veh.new()
	v.id = _next_id
	_next_id += 1
	v.s = s
	v.dir = dir
	v.model = str(k[0])
	v.z_c = float(k[1])
	v.length = float(k[2])
	v.width = float(k[8])
	v.lods = k[3]
	v.body = VehicleLibrary.pick_colour(str(k[4]), _rng.randf())
	v.body2 = VehicleLibrary.pick_colour(str(k[5]), _rng.randf())
	v.phase = _rng.randf()
	# On a hill road: 30 to 45 mph where the road lets it, never over the model's own speed.
	v.want = minf(_rng.randf_range(30.0, 45.0), float(k[7])) * MPH
	v.v = minf(v.want, _bend_speed(v.s, v.dir, 0.0))
	_vehicles.append(v)


## The most a vehicle at s going dir may do now for the bends ahead of it (as hillroad.gd's own car).
func _bend_speed(s: float, dir: float, v_now: float) -> float:
	var reach := v_now * v_now / (2.0 * BRAKE) + 15.0
	var out := INF
	var d := 0.0
	while d <= reach:
		var kap := absf(float(road.call("curve_at", s + dir * d)))
		if kap > 0.0005:
			out = minf(out, sqrt(BEND / kap + 2.0 * BRAKE * 0.8 * maxf(d - 8.0, 0.0)))
		d += 10.0
	return out


func step(dt: float, car_s: float, car_dir: float, time_scale: float) -> void:
	if _kinds.is_empty():
		return
	var t := dt * clampf(time_scale, 0.0, 1.0)
	var length := float(road.call("road_length"))
	# Order leader-first along each vehicle's travel direction so followers react to the leader's updated speed and gap.
	_vehicles.sort_custom(func(a: Veh, b: Veh) -> bool:
		return a.s * a.dir > b.s * b.dir)
	for i in _vehicles.size():
		var v: Veh = _vehicles[i]
		var want := minf(v.want, _bend_speed(v.s, v.dir, v.v))
		# Nearest slower/closer vehicle ahead in the same lane.
		var leader: Veh = null
		var min_sep := 0.0
		for j in range(i - 1, -1, -1):
			var u: Veh = _vehicles[j]
			if u.dir == v.dir:
				leader = u
				min_sep = v.length * 0.5 + u.length * 0.5 + FOLLOW_GAP
				break
		if leader != null:
			var clear := (leader.s - v.s) * v.dir - min_sep
			if clear < 80.0:
				var follow_v := 0.0 if clear <= 0.0 else minf(
						sqrt(leader.v * leader.v + 2.0 * BRAKE * 0.85 * clear),
						leader.v + clear * 0.35)
				want = minf(want, follow_v)
		v.braking = want < v.v - 0.3
		v.v = move_toward(v.v, want, (BRAKE if want < v.v else ACC) * t)
		v.s += v.dir * v.v * t
		v.odo += v.v * t
		if leader != null:
			var max_s_dir := leader.s * v.dir - min_sep
			if v.s * v.dir > max_s_dir:
				v.s = max_s_dir * v.dir
				v.v = minf(v.v, leader.v)
				v.braking = true
	for i in range(_vehicles.size() - 1, -1, -1):
		var v: Veh = _vehicles[i]
		var rel := (v.s - car_s) * car_dir
		# Gone: well behind the car, off the road's end, or (after the car turned round) going the car's own way.
		if rel < -GONE_BEHIND or v.s < 30.0 or v.s > length - 30.0 or v.dir == car_dir or rel > SPAWN_TO + 400.0:
			_vehicles.remove_at(i)
	_spawn_in -= t
	if _spawn_in > 0.0 or density <= 0.0:
		return
	_spawn_in = 1.5
	var want_count := mini(int(roundf(density * DENSITY * SPAWN_TO / 1000.0)), CAP)
	if _vehicles.size() < want_count:
		var s := car_s + car_dir * _rng.randf_range(SPAWN_FROM, SPAWN_TO)
		if s > 60.0 and s < length - 60.0 and _clear(s):
			_spawn(s, -car_dir)


func set_look(night: float, lamps: float, glow: float, wet: float) -> void:
	_lamps = lamps
	_head = lamps * smoothstep(0.08, 0.30, lamps)
	_glow = glow
	var m := VehicleLibrary.material()
	m.set_shader_parameter("night", night)
	m.set_shader_parameter("lamp_gain", 1.0)
	VehicleLibrary.halo_material().set_shader_parameter("glow", glow)
	RenderingServer.global_shader_parameter_set(VehicleLibrary.WET_GLOBAL, wet)
	if _head_pool_mat != null:
		_head_pool_mat.set_shader_parameter("intensity", clampf(_head * 0.85, 0.0, 1.0))
	if _head <= 0.01 and _head_pool_mmi != null:
		_head_pool_mmi.visible = false
		_head_pool_mmi.multimesh.visible_instance_count = 0


## Every vehicle where it is, in the road world's frame (absolute less the rebase); car_world: the viewer's car there.
func draw(rebase_x: float, rebase_z: float, car_world: Vector3, quality_step := 0) -> void:
	for pk: String in _batches:
		(_batches[pk] as Array).clear()
	var glow_on := _glow > 0.02 and quality_step == 0
	var pools_on := _head > 0.01
	var lane := float(road.call("lane_offset"))
	var road_len := float(road.call("road_length"))
	var shadow_n := 0
	var pool_n := 0
	for v: Veh in _vehicles:
		# In its own lane: left of its own way.
		var s0 := v.s + v.dir * v.z_c
		var at: Dictionary = road.call("road_at", s0)
		var h := float(at["heading"]) + (PI if v.dir < 0.0 else 0.0)
		var left := -Vector3(cos(h), 0.0, sin(h))
		var p: Vector3 = at["position"]
		var pos := Vector3(p.x + left.x * lane - rebase_x, p.y, p.z + left.z * lane - rebase_z)
		var pitch := atan(float(at["grade"]) * v.dir)
		var basis := Basis(Vector3.UP, -h) * Basis(Vector3.RIGHT, pitch)
		var xf := Transform3D(basis, pos)
		var bits := VehicleLibrary.LAMP_RUNNING
		if _lamps > 0.3:
			bits |= VehicleLibrary.LAMP_LIGHTS
		if v.braking:
			bits |= VehicleLibrary.LAMP_BRAKE
		var custom := VehicleLibrary.pack_custom(v.body, bits, v.odo, v.body2, v.phase)
		var dist := pos.distance_to(car_world)
		var lod := 0 if dist < v.lods[0] else (1 if dist < v.lods[1] else (2 if dist < v.lods[2] else 3))
		if quality_step >= 2 and lod < 2:
			lod += 1
		if lod > 2:
			continue
		var pk := "%s|%d" % [v.model, lod]
		if not _batches.has(pk):
			_batches[pk] = []
		(_batches[pk] as Array).append([xf, custom])
		if glow_on:
			var hk := "%s|halo" % v.model
			if not _batches.has(hk):
				_batches[hk] = []
			(_batches[hk] as Array).append([xf, custom])
		if _shadow_mmi != null and shadow_n < CAP:
			var sb := basis * Basis.from_scale(Vector3(v.width * 1.18, 1.0, v.length * 1.12))
			var so := pos + basis.y * 0.03
			var k := shadow_n * 12
			_shadow_buf[k] = sb.x.x
			_shadow_buf[k + 1] = sb.y.x
			_shadow_buf[k + 2] = sb.z.x
			_shadow_buf[k + 3] = so.x
			_shadow_buf[k + 4] = sb.x.y
			_shadow_buf[k + 5] = sb.y.y
			_shadow_buf[k + 6] = sb.z.y
			_shadow_buf[k + 7] = so.y
			_shadow_buf[k + 8] = sb.x.z
			_shadow_buf[k + 9] = sb.y.z
			_shadow_buf[k + 10] = sb.z.z
			_shadow_buf[k + 11] = so.z
			shadow_n += 1
		if pools_on and _head_pool_mmi != null and pool_n < CAP:
			var s_pool := clampf(v.s + v.dir * (v.length * 0.5 + 6.0), 0.0, road_len)
			var at_p: Dictionary = road.call("road_at", s_pool)
			var hp := float(at_p["heading"]) + (PI if v.dir < 0.0 else 0.0)
			var left_p := -Vector3(cos(hp), 0.0, sin(hp))
			var pp: Vector3 = at_p["position"]
			var ppos := Vector3(pp.x + left_p.x * lane - rebase_x, pp.y, pp.z + left_p.z * lane - rebase_z)
			var ppitch := atan(float(at_p["grade"]) * v.dir)
			var pbasis := Basis(Vector3.UP, -hp) * Basis(Vector3.RIGHT, ppitch)
			var pb := pbasis * Basis.from_scale(Vector3(4.2, 1.0, 11.0))
			var po := ppos + pbasis.y * 0.05
			var kp := pool_n * 12
			_head_pool_buf[kp] = pb.x.x
			_head_pool_buf[kp + 1] = pb.y.x
			_head_pool_buf[kp + 2] = pb.z.x
			_head_pool_buf[kp + 3] = po.x
			_head_pool_buf[kp + 4] = pb.x.y
			_head_pool_buf[kp + 5] = pb.y.y
			_head_pool_buf[kp + 6] = pb.z.y
			_head_pool_buf[kp + 7] = po.y
			_head_pool_buf[kp + 8] = pb.x.z
			_head_pool_buf[kp + 9] = pb.y.z
			_head_pool_buf[kp + 10] = pb.z.z
			_head_pool_buf[kp + 11] = po.z
			pool_n += 1
	for pk: String in _pools:
		var list: Variant = _batches.get(pk)
		if list == null or (list as Array).is_empty():
			var idle: MultiMeshInstance3D = (_pools[pk] as PoolSlot).mmi
			if idle.visible:
				idle.multimesh.visible_instance_count = 0
				idle.visible = false
	for pk: String in _batches:
		var list: Array = _batches[pk]
		if list.is_empty():
			continue
		var slot := _pool(pk)
		if slot == null:
			continue
		var mmi := slot.mmi
		var mm := mmi.multimesh
		if mm.instance_count < list.size():
			mm.instance_count = list.size() + 4
		if slot.buf.size() != mm.instance_count * 16:
			slot.buf.resize(mm.instance_count * 16)
		for n in list.size():
			var t: Transform3D = list[n][0]
			var c: Color = list[n][1]
			var b := n * 16
			slot.buf[b] = t.basis.x.x
			slot.buf[b + 1] = t.basis.y.x
			slot.buf[b + 2] = t.basis.z.x
			slot.buf[b + 3] = t.origin.x
			slot.buf[b + 4] = t.basis.x.y
			slot.buf[b + 5] = t.basis.y.y
			slot.buf[b + 6] = t.basis.z.y
			slot.buf[b + 7] = t.origin.y
			slot.buf[b + 8] = t.basis.x.z
			slot.buf[b + 9] = t.basis.y.z
			slot.buf[b + 10] = t.basis.z.z
			slot.buf[b + 11] = t.origin.z
			slot.buf[b + 12] = c.r
			slot.buf[b + 13] = c.g
			slot.buf[b + 14] = c.b
			slot.buf[b + 15] = c.a
		mm.buffer = slot.buf
		mm.visible_instance_count = list.size()
		mmi.visible = true
	if _shadow_mmi != null:
		if shadow_n > 0:
			_shadow_mmi.multimesh.buffer = _shadow_buf
			_shadow_mmi.multimesh.visible_instance_count = shadow_n
			_shadow_mmi.visible = true
		elif _shadow_mmi.visible:
			_shadow_mmi.multimesh.visible_instance_count = 0
			_shadow_mmi.visible = false
	if _head_pool_mmi != null:
		if pools_on and pool_n > 0:
			_head_pool_mmi.multimesh.buffer = _head_pool_buf
			_head_pool_mmi.multimesh.visible_instance_count = pool_n
			_head_pool_mmi.visible = true
		elif _head_pool_mmi.visible:
			_head_pool_mmi.multimesh.visible_instance_count = 0
			_head_pool_mmi.visible = false


func _pool(pk: String) -> PoolSlot:
	if _pools.has(pk):
		return _pools[pk]
	var parts := pk.split("|")
	var halo := parts[1] == "halo"
	var mesh: Mesh = VehicleLibrary.halo_mesh(parts[0]) if halo else VehicleLibrary.mesh(parts[0], int(parts[1]))
	if mesh == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 4
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "HillTraffic_" + pk.replace("|", "_")
	mmi.multimesh = mm
	mmi.material_override = VehicleLibrary.halo_material() if halo else VehicleLibrary.material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.layers = 1 | Planter.OUTDOOR_LAYER
	mmi.custom_aabb = AABB(Vector3(-4000, -1000, -4000), Vector3(8000, 2000, 8000))
	mmi.visible = false
	# Scenery outside the car that goes by: no ray check reads it (env_checks.gd OUTSIDE).
	mmi.add_to_group("env_outside")
	add_child(mmi)
	var slot := PoolSlot.new()
	slot.mmi = mmi
	slot.buf.resize(mm.instance_count * 16)
	_pools[pk] = slot
	return slot


func count() -> int:
	return _vehicles.size()


func vehicles() -> Array:
	var out: Array = []
	for v: Veh in _vehicles:
		out.append({"id": v.id, "s": v.s, "dir": v.dir, "v": v.v, "model": v.model})
	return out
