extends Node3D

## A hill road's oncoming traffic (scripts/env/systems/hillroad.gd; docs/environments/hillroad.md): cars and vans of
## the vehicle library (docs/environments/vehicles.md) coming the other way in their own lane, each at its own
## speed, slowing for the bends ahead of it as the viewer's car does; lamps at dusk, at night, in rain and fog.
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

const CLASSES: Array[String] = ["car", "van"]
const MPH := 0.44704
## Vehicles a kilometre of road at full Traffic.
const DENSITY := 3.2
const SPAWN_FROM := 1250.0
const SPAWN_TO := 1700.0
const GONE_BEHIND := 420.0
## No two nearer than this when made, metres.
const GAP := 45.0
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
	var lods := PackedFloat32Array()
	var body := Color.WHITE
	var body2 := Color.WHITE
	var phase := 0.0
	var odo := 0.0
	var braking := false

var road: Node
var density := 0.5
var _vehicles: Array = []
var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _kinds: Array = []      # [model id, z_c, length, lods, palette, palette2, slowest, fastest] a kind
var _pools := {}
var _lamps := 0.0
var _glow := 0.0
var _spawn_in := 0.0


func setup(p_road: Node) -> void:
	road = p_road
	_rng.seed = 1961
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
			var sp: Array = VehicleLibrary.info(id).get("speed_mph", [60, 70])
			for n in maxi(int(roundf(VehicleLibrary.variant_share(c, vr) * VehicleLibrary.class_share(c) * 40.0)), 1):
				_kinds.append([id, (front + back) * 0.5, back - front, VehicleLibrary.lod_distances(id),
						str(vm.get("palette", "car")), str(vm.get("palette2", "car")), float(sp[0]), float(sp[1])])
	VehicleLibrary.material()
	VehicleLibrary.halo_material()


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
	for i in range(_vehicles.size() - 1, -1, -1):
		var v: Veh = _vehicles[i]
		var want := minf(v.want, _bend_speed(v.s, v.dir, v.v))
		v.braking = want < v.v - 0.3
		v.v = move_toward(v.v, want, (BRAKE if want < v.v else ACC) * t)
		v.s += v.dir * v.v * t
		v.odo += v.v * t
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
	_glow = glow
	var m := VehicleLibrary.material()
	m.set_shader_parameter("night", night)
	m.set_shader_parameter("lamp_gain", 1.0)
	VehicleLibrary.halo_material().set_shader_parameter("glow", glow)
	RenderingServer.global_shader_parameter_set(VehicleLibrary.WET_GLOBAL, wet)


## Every vehicle where it is, in the road world's frame (absolute less the rebase); car_world: the viewer's car there.
func draw(rebase_x: float, rebase_z: float, car_world: Vector3) -> void:
	var batches := {}
	var glow_on := _glow > 0.02
	for v: Veh in _vehicles:
		# In its own lane: left of its own way.
		var s0 := v.s + v.dir * v.z_c
		var at: Dictionary = road.call("road_at", s0)
		var h := float(at["heading"]) + (PI if v.dir < 0.0 else 0.0)
		var left := -Vector3(cos(h), 0.0, sin(h))
		var lane := float(road.call("lane_offset"))
		var p: Vector3 = at["position"]
		var pos := Vector3(p.x + left.x * lane - rebase_x, p.y, p.z + left.z * lane - rebase_z)
		var pitch := atan(float(at["grade"]) * v.dir)
		var xf := Transform3D(Basis(Vector3.UP, -h) * Basis(Vector3.RIGHT, pitch), pos)
		var bits := VehicleLibrary.LAMP_RUNNING
		if _lamps > 0.3:
			bits |= VehicleLibrary.LAMP_LIGHTS
		if v.braking:
			bits |= VehicleLibrary.LAMP_BRAKE
		var custom := VehicleLibrary.pack_custom(v.body, bits, v.odo, v.body2, v.phase)
		var dist := pos.distance_to(car_world)
		var lod := 0 if dist < v.lods[0] else (1 if dist < v.lods[1] else (2 if dist < v.lods[2] else 3))
		if lod > 2:
			continue
		var pk := "%s|%d" % [v.model, lod]
		if not batches.has(pk):
			batches[pk] = []
		(batches[pk] as Array).append([xf, custom])
		if glow_on:
			var hk := "%s|halo" % v.model
			if not batches.has(hk):
				batches[hk] = []
			(batches[hk] as Array).append([xf, custom])
	for pk: String in _pools:
		if not batches.has(pk):
			var idle: MultiMeshInstance3D = _pools[pk]
			idle.multimesh.visible_instance_count = 0
			idle.visible = false
	for pk: String in batches:
		var list: Array = batches[pk]
		var mmi := _pool(pk)
		if mmi == null:
			continue
		var mm := mmi.multimesh
		if mm.instance_count < list.size():
			mm.instance_count = list.size() + 4
		var buf := PackedFloat32Array()
		buf.resize(mm.instance_count * 16)
		for n in list.size():
			var t: Transform3D = list[n][0]
			var c: Color = list[n][1]
			var b := n * 16
			buf[b] = t.basis.x.x
			buf[b + 1] = t.basis.y.x
			buf[b + 2] = t.basis.z.x
			buf[b + 3] = t.origin.x
			buf[b + 4] = t.basis.x.y
			buf[b + 5] = t.basis.y.y
			buf[b + 6] = t.basis.z.y
			buf[b + 7] = t.origin.y
			buf[b + 8] = t.basis.x.z
			buf[b + 9] = t.basis.y.z
			buf[b + 10] = t.basis.z.z
			buf[b + 11] = t.origin.z
			buf[b + 12] = c.r
			buf[b + 13] = c.g
			buf[b + 14] = c.b
			buf[b + 15] = c.a
		mm.buffer = buf
		mm.visible_instance_count = list.size()
		mmi.visible = true


func _pool(pk: String) -> MultiMeshInstance3D:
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
	# Scenery outside the car that goes by: no ray check reads it (env_checks.gd OUTSIDE).
	mmi.add_to_group("env_outside")
	add_child(mmi)
	_pools[pk] = mmi
	return mmi


func count() -> int:
	return _vehicles.size()


func vehicles() -> Array:
	var out: Array = []
	for v: Veh in _vehicles:
		out.append({"id": v.id, "s": v.s, "dir": v.dir, "v": v.v, "model": v.model})
	return out
