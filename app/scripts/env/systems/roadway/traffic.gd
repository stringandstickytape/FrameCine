extends Node3D

## The roadway's traffic (docs/environments/roadway.md): vehicles as agents on the lanes of both carriageways,
## drawn as one MultiMesh per class. Each has a speed it wants and keeps its distance (the Intelligent Driver Model),
## overtakes on the right and moves back to the left (UK practice), lorries held to 56 mph and kept out of the
## offside lane, coaches to 62 mph; some leave at the slip roads and stop at the give-way line, some join from them.
## Their lamps come on at dusk, in rain and fog; brake lamps when they slow.
##
## Time: the traffic runs in the car's time. The viewer's car is one of the vehicles, always at CRUISE in that time;
## the clock runs at (the car's real speed / CRUISE). A paused film holds the whole road, the Motion setting slows
## everything alike, and the relations between vehicles are the same at any speed.
## Never: a vehicle touching the viewer's car or another (the car's lane ahead of it is kept for vehicles faster
## than it), a vehicle appearing or vanishing nearer than `spawn_ahead` ahead or SPAWN_BEHIND behind.
##
##   setup(route, xs) ; reset(car_s, car_side, car_lane, density) ; step(sim_dt, car_s) ; draw(rebase, lamps)
##   vehicle_mesh(cls, variant) -> Mesh     the stand-in shape of a class (the lead rebinds it to the vehicle models)
##   vehicles() -> Array[Dictionary]        {side, s, x, length, width, cls} (tests)
##   CLASSES, DIMENSIONS

const Route := preload("res://scripts/env/systems/roadway/route_data.gd")
const XS := preload("res://scripts/env/systems/roadway/cross_section.gd")
const MeshKit := preload("res://scripts/env/systems/roadway/mesh_kit.gd")
const VEHICLE_SHADER := preload("res://shaders/env_roadway_vehicle.gdshader")
const HALO_SHADER := preload("res://shaders/env_roadway_halo.gdshader")

const CLASSES: Array[String] = ["car", "van", "rigid", "artic", "coach"]
## Length, width, height (m) of each class.
const DIMENSIONS: Array[Vector3] = [Vector3(4.5, 1.82, 1.46), Vector3(5.6, 2.0, 2.4), Vector3(9.0, 2.5, 3.5),
		Vector3(16.5, 2.55, 4.0), Vector3(12.8, 2.55, 3.6)]
## The share of each class in the traffic (UK motorway flows: cars about three quarters).
const SHARE: Array[float] = [0.70, 0.12, 0.06, 0.09, 0.03]
## The speed each class wants (m/s): cars about 70 mph (some faster), lorries 56 mph (their limiters), coaches 62.
const WANT: Array[float] = [31.5, 30.0, 25.0, 25.0, 27.7]
const CRUISE := 31.2928
## IDM: time headway (s), jam distance (m), comfortable acceleration and braking (m/s2).
const HEADWAY := 1.6
const JAM := 4.0
const ACC := 1.2
const BRAKE := 2.0
## Vehicles are made and taken away only this far from the car (m): behind it, and ahead (spawn_ahead, from the
## view distance).
const SPAWN_BEHIND := 950.0
## Vehicles per kilometre per lane at full Traffic.
const DENSITY := 14.0
const LANE_CHANGE_S := 4.5
const CAP := 220
const CAR_LENGTH := 4.8

class Veh:
	var id := 0
	var side := -1
	var s := 0.0
	var lane := 1
	var from_lane := 1
	var lc := 1.0            # lane change progress 0..1 (1: settled)
	var v := 30.0
	var want := 30.0
	var cls := 0
	var variant := 0
	var length := 4.5
	var exit_nose := INF     # a way off it will take (its nose's chainage), INF none
	var slip := 0            # 0 the main road, 1 leaving (on a way off), 2 joining (on a way on)
	var nose := 0.0          # the slip road's nose (chainage) while on one
	var brake := 0.0
	var think := 0.0
	var pushed := false      # kept ahead of the car this step: no braking
	var merging := false     # moving from the auxiliary lane into the nearside lane
	var paint := Color.WHITE
	var x := 0.0             # last drawn: signed x
	var y := 0.0

var route: Route
var xs: XS
var spawn_ahead := 2600.0
var density := 0.7
var car_side := -1
var car_lane := 1
var car_s := 0.0
var _vehicles: Array = []
var _rng := RandomNumberGenerator.new()
var _mms: Array[MultiMesh] = []
var _glow_mm: MultiMesh
var _mat: ShaderMaterial
var _glow_mat: ShaderMaterial
var _spawn_timer := 0.0
var _next_id := 1


func setup(p_route: Route, p_xs: XS) -> void:
	route = p_route
	xs = p_xs
	_rng.seed = 1959
	_mat = ShaderMaterial.new()
	_mat.shader = VEHICLE_SHADER
	for c in CLASSES.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = vehicle_mesh(c, 0)
		mm.instance_count = CAP
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Traffic_" + CLASSES[c]
		mmi.multimesh = mm
		mmi.material_override = _mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 1000, 8000))
		mmi.set_meta("instances", 0)
		# No check that casts rays reads these (env_checks.gd sight_line(): an empty list of places).
		mmi.set_meta("env_placed", [])
		add_child(mmi)
		_mms.append(mm)
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = HALO_SHADER
	_glow_mm = MultiMesh.new()
	_glow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_glow_mm.use_colors = true
	_glow_mm.use_custom_data = true
	_glow_mm.mesh = q
	_glow_mm.instance_count = CAP * 2
	_glow_mm.visible_instance_count = 0
	var gi := MultiMeshInstance3D.new()
	gi.name = "TrafficGlow"
	gi.multimesh = _glow_mm
	gi.material_override = _glow_mat
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 1000, 8000))
	gi.set_meta("instances", 0)
	gi.set_meta("env_placed", [])
	add_child(gi)


## The stand-in shape of a vehicle class: a body box the size of the class (a cab and a box for lorries, a
## glasshouse for cars and vans), its lamps, wheels and rear reflectors as parts the shader knows (UV2.x). Front at
## -z, its foot at y 0. One per class (variant unused for now). The lead rebinds this to the vehicle models.
func vehicle_mesh(cls: int, _variant: int) -> Mesh:
	var d: Vector3 = DIMENSIONS[cls]
	var k := MeshKit.new()
	var l := d.x
	var w := d.y
	var h := d.z
	k.color = Color.WHITE
	k.kind = 0.0
	match cls:
		0:
			k.box(Transform3D(Basis(), Vector3(0, 0.55, 0)), Vector3(w, 0.62, l), true)
			k.box(Transform3D(Basis(), Vector3(0, 1.08, 0.25)), Vector3(w * 0.86, 0.45, l * 0.52))
			k.kind = 3.0
			k.box(Transform3D(Basis(Vector3.RIGHT, -0.6), Vector3(0, 1.06, -0.92)), Vector3(w * 0.84, 0.5, 0.05))
			k.box(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, 1.06, 1.42)), Vector3(w * 0.84, 0.45, 0.05))
		1:
			k.box(Transform3D(Basis(), Vector3(0, h * 0.5 + 0.15, 0.3)), Vector3(w, h - 0.3, l - 0.6), true)
			k.box(Transform3D(Basis(), Vector3(0, 0.75, -l * 0.5 + 0.35)), Vector3(w * 0.96, 0.9, 0.7))
			k.kind = 3.0
			k.box(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 1.55, -l * 0.5 + 0.55)), Vector3(w * 0.9, 0.7, 0.05))
		_:
			# A cab at the front, the body (box van, trailer or a coach's long saloon) behind.
			var cab := 2.3
			if cls == 4:
				k.box(Transform3D(Basis(), Vector3(0, h * 0.5 + 0.2, 0)), Vector3(w, h - 0.4, l), true)
				k.kind = 3.0
				k.box(Transform3D(Basis(), Vector3(w * 0.5 + 0.01, h * 0.62, 0.4)), Vector3(0.04, 1.1, l - 2.0))
				k.box(Transform3D(Basis(), Vector3(-w * 0.5 - 0.01, h * 0.62, 0.4)), Vector3(0.04, 1.1, l - 2.0))
				k.box(Transform3D(Basis(), Vector3(0, h * 0.55, -l * 0.5 - 0.01)), Vector3(w * 0.9, 1.5, 0.04))
			else:
				k.box(Transform3D(Basis(), Vector3(0, 1.5, -l * 0.5 + cab * 0.5)), Vector3(w, 2.4, cab), true)
				k.box(Transform3D(Basis(), Vector3(0, h * 0.5 + 0.55, cab * 0.5 + 0.15)), Vector3(w, h - 1.1, l - cab - 0.3),
						true)
				k.kind = 3.0
				k.box(Transform3D(Basis(), Vector3(0, 2.0, -l * 0.5 - 0.01)), Vector3(w * 0.9, 0.9, 0.04))
				k.kind = 5.0
				k.box(Transform3D(Basis(), Vector3(0, 0.6, l * 0.5 + 0.02)), Vector3(w * 0.9, 0.12, 0.03))
	# Wheels (dark), lamps.
	k.kind = 4.0
	var axles: Array = [-l * 0.32, l * 0.32] if cls < 2 else [-l * 0.38, l * 0.05, l * 0.38]
	for az: float in axles:
		for sx: float in [-1.0, 1.0]:
			k.box(Transform3D(Basis(), Vector3(sx * (w * 0.5 - 0.12), 0.36, az)), Vector3(0.28, 0.72, 0.72))
	var ly := 0.62 if cls < 2 else 0.75
	for sx: float in [-1.0, 1.0]:
		k.kind = 1.0
		k.box(Transform3D(Basis(), Vector3(sx * (w * 0.5 - 0.3), ly, -l * 0.5 - 0.01)), Vector3(0.36, 0.16, 0.04))
		k.kind = 2.0
		k.box(Transform3D(Basis(), Vector3(sx * (w * 0.5 - 0.22), ly + (0.25 if cls >= 2 else 0.2), l * 0.5 + 0.01)),
				Vector3(0.26, 0.2, 0.04))
	var mesh := ArrayMesh.new()
	k.commit(mesh, null)
	return mesh


## The traffic set up afresh round the car (a start, a jump): every lane filled at the density, the car's own lane
## clear for 120 m ahead of it.
func reset(p_car_s: float, p_car_side: int, p_car_lane: int, p_density: float) -> void:
	car_s = p_car_s
	car_side = p_car_side
	car_lane = p_car_lane
	density = p_density
	_vehicles.clear()
	if density <= 0.02:
		return
	for side: int in [-1, 1]:
		var d := float(-side)
		var n := xs.lanes_n(car_s)
		for lane in n:
			var gap := 1000.0 / maxf(DENSITY * density * _lane_weight(lane, n), 0.5)
			var p := -SPAWN_BEHIND + _rng.randf() * gap
			while p < spawn_ahead:
				var s := car_s + d * p
				if lane < xs.lanes_n(s) and not _blocked_for_car(side, lane, s, 30.0):
					_spawn(side, lane, s)
				p += gap * _rng.randf_range(0.6, 1.4)


## How busy a lane is: the nearside lanes busiest, the offside lane less.
static func _lane_weight(lane: int, n: int) -> float:
	if lane == 0:
		return 0.55
	if lane == n - 1:
		return 1.15
	return 1.0


func _blocked_for_car(side: int, lane: int, s: float, margin: float) -> bool:
	if side != car_side or lane != car_lane:
		return false
	var ahead := (s - car_s) * float(-side)
	return ahead > -margin and ahead < 120.0 + margin


func _spawn(side: int, lane: int, s: float, slip := 0) -> Veh:
	if _vehicles.size() >= CAP * 3:
		return null
	var v := Veh.new()
	v.side = side
	v.s = s
	var n := xs.lanes_n(s)
	# The class: lorries and coaches never in the offside lane of a road of three lanes or more.
	var pick := _rng.randf()
	var cls := 0
	var acc := 0.0
	for c in SHARE.size():
		acc += SHARE[c]
		if pick < acc:
			cls = c
			break
	if cls >= 2 and lane == 0 and n >= 3:
		cls = 0
	# The car's own lane: only vehicles faster than the car (the car never brakes for traffic).
	if side == car_side and lane == car_lane and slip == 0:
		cls = mini(cls, 1)
	v.cls = cls
	v.length = DIMENSIONS[cls].x
	v.lane = lane
	v.from_lane = lane
	v.want = WANT[cls] * (1.0 if cls >= 2 else _rng.randf_range(0.9, 1.12))
	if side == car_side and lane == car_lane and cls < 2:
		v.want = maxf(v.want, CRUISE + 2.5)
	if lane == 0 and cls < 2:
		v.want = maxf(v.want, CRUISE + 1.5)
	v.v = v.want * _rng.randf_range(0.92, 1.0)
	v.slip = slip
	v.variant = _rng.randi() % 8
	v.paint = _paint(cls, v.variant)
	v.think = _rng.randf()
	# One in eight in the nearside lane will leave at the next way off.
	if slip == 0 and lane == n - 1 and _rng.randf() < 0.12:
		v.exit_nose = _next_off(side, s)
	v.id = _next_id
	_next_id += 1
	_vehicles.append(v)
	return v


static func _paint(cls: int, variant: int) -> Color:
	var cars: Array[Color] = [Color(0.85, 0.86, 0.87), Color(0.12, 0.13, 0.15), Color(0.45, 0.47, 0.50),
			Color(0.62, 0.64, 0.66), Color(0.16, 0.24, 0.42), Color(0.48, 0.10, 0.10), Color(0.92, 0.92, 0.9),
			Color(0.22, 0.30, 0.24)]
	if cls == 0:
		return cars[variant % cars.size()]
	if cls == 1:
		return [Color(0.92, 0.92, 0.92), Color(0.85, 0.86, 0.88), Color(0.2, 0.25, 0.4)][variant % 3]
	return [Color(0.9, 0.9, 0.9), Color(0.75, 0.76, 0.78), Color(0.18, 0.28, 0.45), Color(0.5, 0.14, 0.12),
			Color(0.2, 0.32, 0.22)][variant % 5]


func _next_off(side: int, s: float) -> float:
	var way := "northbound" if side < 0 else "southbound"
	var offs: PackedFloat64Array = route.offs.get(way, PackedFloat64Array())
	var d := float(-side)
	var best := INF
	var best_ahead := INF
	for a: float in offs:
		var ahead := (a - s) * d
		if ahead > 400.0 and ahead < 4000.0 and ahead < best_ahead:
			best = a
			best_ahead = ahead
	return best


## A vehicle's lateral place (signed x) and its rise over the road.
func _place_of(v: Veh) -> Vector2:
	var t := smoothstep(0.0, 1.0, v.lc)
	if v.slip != 0:
		var q := _slip_q(v)
		var x := xs.outer_lanes(v.s) + XS.LANE * 0.5 + xs.gore_width(maxf(q, -XS.GORE_LEN))
		var y := xs.slip_rise(q)
		if v.slip == 1 and v.lc < 1.0:
			x = lerpf(XS.INNER + XS.LANE * (v.from_lane + 0.5), x, t)
		return Vector2(float(v.side) * x, y)
	var lane_f := lerpf(float(v.from_lane), float(v.lane), t)
	return Vector2(float(v.side) * (XS.INNER + XS.LANE * (lane_f + 0.5)), 0.0)


# --- Stepping -----------------------------------------------------------------------------------------------------------

## The road moves on by sim_dt of the car's time; the car is at car_s now.
func step(sim_dt: float, p_car_s: float) -> void:
	car_s = p_car_s
	if sim_dt <= 0.0:
		return
	var dt := minf(sim_dt, 0.25)
	# Lanes: per carriageway and lane the vehicles in order along their travel.
	var lanes := {}
	for v: Veh in _vehicles:
		var key := v.side * 100 + v.lane + (50 if v.slip != 0 else 0)
		if not lanes.has(key):
			lanes[key] = []
		(lanes[key] as Array).append(v)
		# While it changes lane it is in both: the vehicles behind it in the lane it leaves see it too.
		if v.lc < 1.0 and (v.from_lane != v.lane and v.slip == 0 or v.slip == 1):
			var k2 := v.side * 100 + v.from_lane
			if not lanes.has(k2):
				lanes[k2] = []
			(lanes[k2] as Array).append(v)
	for key: int in lanes:
		var list: Array = lanes[key]
		var d := 1.0 if key < 0 else -1.0
		list.sort_custom(func(a: Veh, b: Veh) -> bool: return a.s * d < b.s * d)
	# Accelerations.
	for v: Veh in _vehicles:
		var d := float(-v.side)
		var lead := _leader(v, lanes, v.lane)
		var acc := _idm(v, lead[0], lead[1])
		if v.lc < 1.0 and v.from_lane != v.lane:
			var lead2 := _leader(v, lanes, v.from_lane)
			acc = minf(acc, _idm(v, lead2[0], lead2[1]))
		if v.slip == 1:
			# Leaving: down to the slip road's speed, to a stop at its give-way line.
			var q := _slip_q(v)
			var to_line := XS.SLIP_END - 4.0 - q
			if q > -60.0:
				var want := clampf(to_line * 0.3, 0.0, 22.0)
				acc = minf(acc, (want - v.v) * 0.8)
			if to_line <= 0.3:
				acc = -v.v / maxf(dt, 0.01)
		elif v.slip == 2:
			# Joining: no further than the auxiliary lane's end without a gap to go into.
			var to_end := _slip_q(v) + XS.AUX_LEN - 35.0
			acc = minf(acc, (clampf(to_end * 0.3, 0.0, 30.0) - v.v) * 0.8)
			if to_end <= 0.3:
				acc = -v.v / maxf(dt, 0.01)
		if v.pushed:
			acc = maxf(acc, 0.0)
		v.brake = clampf(-acc / 2.5, 0.0, 1.0)
		v.v = maxf(v.v + acc * dt, 0.0)
		v.s += d * v.v * dt
		if v.lc < 1.0:
			v.lc = minf(v.lc + dt / LANE_CHANGE_S, 1.0)
		elif v.merging:
			v.merging = false
	_keep_car_lane_clear(lanes)
	# Decisions, now and then.
	for v: Veh in _vehicles:
		v.think -= dt
		if v.think <= 0.0:
			v.think = 1.0 + _rng.randf() * 0.6
			_decide(v, lanes)
	_spawn_timer -= dt
	if _spawn_timer <= 0.0:
		_spawn_timer = 0.5
		_cull_and_spawn()


## The vehicle ahead in a lane: [gap (m, bumper to bumper), its speed] (INF, want when none). The viewer's car
## counts on its own carriageway and lane.
func _leader(v: Veh, lanes: Dictionary, lane: int) -> Array:
	var d := float(-v.side)
	var gap := INF
	var lv := v.want
	var key := v.side * 100 + lane + (50 if v.slip != 0 else 0)
	# A joiner moving across: the lane it leaves is the auxiliary lane, with the joiners still on it.
	if v.merging and lane == v.from_lane:
		key = v.side * 100 + v.lane + 50
	var list: Array = lanes.get(key, [])
	for o: Veh in list:
		if o == v:
			continue
		var ahead := (o.s - v.s) * d
		if ahead > 0.0:
			var g := ahead - (o.length + v.length) * 0.5
			if g < gap:
				gap = g
				lv = o.v
	if v.side == car_side and lane == car_lane and v.slip == 0:
		var ahead := (car_s - v.s) * d
		if ahead > 0.0:
			var g := ahead - (CAR_LENGTH + v.length) * 0.5
			if g < gap:
				gap = g
				lv = CRUISE
	return [gap, lv]


func _idm(v: Veh, gap: float, lead_v: float) -> float:
	var free := 1.0 - pow(v.v / maxf(v.want, 1.0), 4.0)
	if gap == INF:
		return ACC * free
	var dv := v.v - lead_v
	var s_star := JAM + v.v * HEADWAY + v.v * dv / (2.0 * sqrt(ACC * BRAKE))
	var a := ACC * (free - pow(maxf(s_star, 0.0) / maxf(gap, 0.5), 2.0))
	return maxf(a, -8.0)


func _slip_q(v: Veh) -> float:
	var d := float(-v.side)
	return (v.s - v.nose) * d if v.slip == 1 else (v.nose - v.s) * d


## The car's own lane ahead of it is for vehicles faster than it: one slower there, or near it, moves on faster or
## out of the lane (a vehicle never touches the car: the car keeps its speed whatever is in front).
func _keep_car_lane_clear(lanes: Dictionary) -> void:
	var d := float(-car_side)
	var ahead_list: Array = []
	for v: Veh in _vehicles:
		v.pushed = false
		if v.side != car_side or v.slip != 0:
			continue
		var in_lane := v.lane == car_lane or (v.lc < 1.0 and v.from_lane == car_lane)
		if not in_lane:
			continue
		var ahead := (v.s - car_s) * d - (v.length + CAR_LENGTH) * 0.5
		if ahead > -0.5 and ahead < 400.0:
			v.want = maxf(v.want, CRUISE + 2.0)
			ahead_list.append([ahead, v])
			# Held up in front of the car: out of its lane, to either side, where there is room.
			if ahead < 150.0 and v.v < CRUISE + 0.5 and v.lc >= 1.0 and v.lane == car_lane:
				var n := xs.lanes_n(v.s)
				for target: int in [car_lane + 1, car_lane - 1]:
					if target >= 0 and target < n and _gap_ok(v, lanes, target, 4.0):
						_change(v, target, lanes)
						break
	# Close in front of the car: kept faster than it, and so is whatever close in front of those.
	ahead_list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var reach := 25.0
	for e: Array in ahead_list:
		var v: Veh = e[1]
		if float(e[0]) > reach:
			break
		v.v = maxf(v.v, CRUISE + 0.3)
		v.pushed = true
		reach = float(e[0]) + v.length + 25.0


## Lane changes (overtake on the right, return to the left), joining from a way on, leaving at a way off.
func _decide(v: Veh, lanes: Dictionary) -> void:
	if v.lc < 1.0:
		return
	var n := xs.lanes_n(v.s)
	var d := float(-v.side)
	if v.slip == 2:
		# Joining: into the nearside lane when there is room.
		var q := _slip_q(v)
		if q < -40.0 and _gap_ok(v, lanes, n - 1, 18.0):
			v.slip = 0
			v.from_lane = n
			v.lane = n - 1
			v.lc = 0.0
			v.merging = true
		return
	if v.slip == 1:
		return
	# A lane that ends ahead (all-lane running to a hard shoulder): out of it in time.
	var n_ahead := mini(n, mini(xs.lanes_n(v.s + d * 200.0), xs.lanes_n(v.s + d * 400.0)))
	if v.lane > n_ahead - 1:
		if _gap_ok(v, lanes, v.lane - 1, 6.0) and _car_allows(v, v.lane - 1):
			_change(v, v.lane - 1, lanes)
		elif v.lane > n - 1:
			v.v = maxf(v.v - 3.0, 0.0)
		return
	if v.exit_nose != INF:
		var to_nose := (v.exit_nose - v.s) * d
		if to_nose < 0.0:
			v.exit_nose = INF
		elif to_nose < 230.0 and v.lane == n - 1:
			var sl := xs.slip_at(v.s, v.side)
			if not sl.is_empty() and bool(sl[1]) and float(sl[0]) > -XS.AUX_LEN + XS.TAPER \
					and _slip_clear(v, lanes):
				v.slip = 1
				v.nose = v.exit_nose
				v.from_lane = v.lane
				v.lc = 0.0
				return
		elif to_nose < 900.0 and v.lane < n - 1 and _gap_ok(v, lanes, v.lane + 1, 14.0):
			_change(v, v.lane + 1, lanes)
			return
	var lead := _leader(v, lanes, v.lane)
	var heavy := v.cls >= 2
	# Overtake: slower leader near, the lane to the right free (lorries never into the offside lane of 3+).
	if v.lane > 0 and float(lead[0]) < 70.0 and float(lead[1]) < v.want - 1.5:
		var target := v.lane - 1
		if not (heavy and target == 0 and n >= 3) and _gap_ok(v, lanes, target, 16.0) and _car_allows(v, target):
			_change(v, target, lanes)
			return
	# Back to the left when there is room for a while.
	if v.lane < n - 1 and v.exit_nose == INF:
		var left := _leader(v, lanes, v.lane + 1)
		if float(left[0]) > 120.0 or float(left[1]) >= v.want - 0.5:
			if _gap_ok(v, lanes, v.lane + 1, 25.0) and _car_allows(v, v.lane + 1):
				_change(v, v.lane + 1, lanes)


## Room on the slip lane beside a vehicle about to move onto it.
func _slip_clear(v: Veh, lanes: Dictionary) -> bool:
	for o: Veh in lanes.get(v.side * 100 + v.lane + 50, []):
		if absf(o.s - v.s) - (o.length + v.length) * 0.5 < 12.0:
			return false
	return true


func _change(v: Veh, lane: int, lanes: Dictionary) -> void:
	v.from_lane = v.lane
	v.lane = lane
	v.lc = 0.0
	# Seen at once in the lane it moves into: no two vehicles take the same gap in one round of decisions.
	var key := v.side * 100 + lane
	if not lanes.has(key):
		lanes[key] = []
	(lanes[key] as Array).append(v)


## Room in a lane beside: a gap ahead and behind the vehicle, more behind when the follower is faster.
func _gap_ok(v: Veh, lanes: Dictionary, lane: int, need: float) -> bool:
	var d := float(-v.side)
	for o: Veh in lanes.get(v.side * 100 + lane, []):
		if o == v:
			continue
		var ahead := (o.s - v.s) * d
		var g := absf(ahead) - (o.length + v.length) * 0.5
		if ahead >= 0.0 and g < need + maxf(v.v - o.v, 0.0) * 2.0:
			return false
		if ahead < 0.0 and g < need + maxf(o.v - v.v, 0.0) * 3.0:
			return false
	if v.side == car_side and lane == car_lane:
		var ahead := (car_s - v.s) * d
		var g := absf(ahead) - (CAR_LENGTH + v.length) * 0.5
		if g < need + 10.0:
			return false
	return true


## Into the car's lane ahead of it only when faster than the car by a margin.
func _car_allows(v: Veh, lane: int) -> bool:
	if v.side != car_side or lane != car_lane:
		return true
	var ahead := (v.s - car_s) * float(-car_side)
	if ahead > -40.0:
		return v.cls < 2 and v.want > CRUISE + 2.0 and (ahead > 400.0 or (v.v > CRUISE + 0.5 and ahead > 25.0))
	return true


## Vehicles far behind or ahead are taken away; lanes thin at the edges of the window are filled there (out of
## sight: behind SPAWN_BEHIND, ahead past spawn_ahead).
func _cull_and_spawn() -> void:
	var keep: Array = []
	for v: Veh in _vehicles:
		var rel := (v.s - car_s) * float(-car_side)
		var lo := -SPAWN_BEHIND - 80.0
		var hi := spawn_ahead + 150.0
		if rel > lo and rel < hi and v.s > 200.0 and v.s < route.length - 200.0:
			keep.append(v)
	_vehicles = keep
	if density <= 0.02:
		return
	for side: int in [-1, 1]:
		var d := float(-side)
		var n := xs.lanes_n(car_s)
		for lane in n:
			var per_km := DENSITY * density * _lane_weight(lane, n)
			var band := 320.0
			var expected := per_km * band / 1000.0
			# Ahead (the car's direction): new vehicles there for the slow lanes and the other carriageway.
			for edge: float in [spawn_ahead - band * 0.5, -SPAWN_BEHIND + band * 0.5]:
				var centre := car_s + float(-car_side) * edge
				var count := 0
				for v: Veh in _vehicles:
					if v.side == side and v.lane == lane and absf(v.s - centre) < band * 0.5:
						count += 1
				if count < floori(expected) or (count == floori(expected) and _rng.randf() < expected - floorf(expected)):
					var s := centre + d * _rng.randf_range(-band * 0.4, band * 0.4)
					if _clear_at(side, lane, s, 45.0) and not _blocked_for_car(side, lane, s, 30.0):
						_spawn(side, lane, s)
	_join_from_slips()


## A vehicle now and then at the top of a way on, out of sight, to come down it and join.
func _join_from_slips() -> void:
	for side: int in [-1, 1]:
		var way := "northbound" if side < 0 else "southbound"
		var ons: PackedFloat64Array = route.ons.get(way, PackedFloat64Array())
		var d := float(-side)
		for m: float in ons:
			var nose := m - d * XS.MERGE_LEN
			var top := nose - d * (XS.SLIP_END - 10.0)
			var rel := (top - car_s) * float(-car_side)
			if not ((rel > spawn_ahead * 0.6 and rel < spawn_ahead) or (rel < -500.0 and rel > -SPAWN_BEHIND)):
				continue
			if _rng.randf() > density * 0.12:
				continue
			var busy := false
			for v: Veh in _vehicles:
				if v.slip == 2 and v.side == side and absf(v.s - top) < 60.0:
					busy = true
			if not busy:
				var nv := _spawn(side, xs.lanes_n(top) - 1, top, 2)
				if nv != null:
					nv.v = 18.0
					nv.nose = nose


func _clear_at(side: int, lane: int, s: float, need: float) -> bool:
	for v: Veh in _vehicles:
		if v.side == side and (v.lane == lane or v.from_lane == lane) and absf(v.s - s) < need + v.length:
			return false
	return true


# --- Drawing ------------------------------------------------------------------------------------------------------------

## Every vehicle where it is, in the road world's frame (absolute less `rebase`); lamps 0..1.
func draw(rebase: PackedFloat64Array, lamps: float, halo_level: float) -> void:
	var counts: Array[int] = [0, 0, 0, 0, 0]
	var glow := 0
	for v: Veh in _vehicles:
		var place := _place_of(v)
		v.x = place.x
		var p := route.pose(v.s)
		var ch := cos(p[3])
		var sh := sin(p[3])
		var X := p[0] + ch * place.x
		var Z := p[2] + sh * place.x
		var Y := xs.surface_y(v.s, absf(place.x)) + place.y
		v.y = Y
		var h := p[3] + (PI if v.side > 0 else 0.0)
		# Its yaw: the road's, turned by its own sideways motion while it changes lane or follows a slip road.
		var lat_rate := 0.0
		if v.lc < 1.0 and v.slip == 0:
			lat_rate = (float(v.lane) - float(v.from_lane)) * XS.LANE / (LANE_CHANGE_S * maxf(v.v, 1.0)) \
					* 6.0 * v.lc * (1.0 - v.lc) * float(v.side)
		var basis := Basis(Vector3.UP, -h - lat_rate)
		var pos := Vector3(X - rebase[0], Y - rebase[1], Z - rebase[2])
		var c := v.cls
		if counts[c] >= CAP:
			continue
		_mms[c].set_instance_transform(counts[c], Transform3D(basis, pos))
		_mms[c].set_instance_color(counts[c], v.paint)
		_mms[c].set_instance_custom_data(counts[c], Color(lamps, maxf(v.brake, 0.0), 0.0, 0.0))
		counts[c] += 1
		# The glow of its lamps after dark: its head lamps' towards the car's front, its tail lamps'.
		if halo_level > 0.08 and glow < _glow_mm.instance_count - 2:
			var l := DIMENSIONS[c].x * 0.5
			var ly := 0.62 if c < 2 else 0.75
			var fwd := basis * Vector3.FORWARD
			_glow_mm.set_instance_transform(glow, Transform3D(Basis(), pos + fwd * (l + 0.3) + Vector3.UP * ly))
			_glow_mm.set_instance_color(glow, Color(1.0, 0.95, 0.85) * 0.9)
			_glow_mm.set_instance_custom_data(glow, Color(1.3, 0.0, 0.0, 0.0))
			glow += 1
			_glow_mm.set_instance_transform(glow, Transform3D(Basis(), pos - fwd * (l + 0.3) + Vector3.UP * (ly + 0.2)))
			_glow_mm.set_instance_color(glow, Color(1.0, 0.08, 0.04) * (0.6 + 1.2 * v.brake))
			_glow_mm.set_instance_custom_data(glow, Color(0.9, 0.0, 0.0, 0.0))
			glow += 1
	for c in _mms.size():
		_mms[c].visible_instance_count = counts[c]
		(get_child(c) as Node).set_meta("instances", counts[c])
	_glow_mm.visible_instance_count = glow
	get_node("TrafficGlow").set_meta("instances", glow)
	_glow_mat.set_shader_parameter("halo_level", halo_level)


func materials() -> Array:
	return [_mat]


func glow_material() -> ShaderMaterial:
	return _glow_mat


## The vehicles as they were last stepped: [{side, s, x, length, width, cls, lane, slip, v}] (tests).
func vehicles() -> Array:
	var out: Array = []
	for v: Veh in _vehicles:
		var place := _place_of(v)
		out.append({"id": v.id, "side": v.side, "s": v.s, "x": place.x, "length": v.length, "width": DIMENSIONS[v.cls].y,
				"cls": v.cls, "lane": v.lane, "slip": v.slip, "v": v.v})
	return out


func count() -> int:
	return _vehicles.size()
