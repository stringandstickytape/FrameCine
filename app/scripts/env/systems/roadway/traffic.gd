extends Node3D

## The roadway's traffic (docs/environments/roadway.md): vehicles as agents on the lanes of both carriageways, drawn
## with the vehicle library's models (docs/environments/vehicles.md). Each has a speed it wants and keeps its distance
## (the Intelligent Driver Model), signals, then overtakes on the right and moves back to the left (UK practice);
## lorries held to their limiters and kept out of the offside lane of three or more, as are coaches and caravans;
## some leave at the slip roads (signalling, then queueing at the give-way line), some join from them. Articulated
## lorries are a tractor and a trailer, the trailer turning about its kingpin and following the road through bends;
## now and then a car tows a caravan the same way. Body colours by the library's palettes and shares; running lamps,
## head and tail lamps at dusk, at night and in rain and fog, brake lamps when a vehicle brakes, indicators before a
## lane change and at the slips; wheels turn by the distance travelled.
##
## Time: the traffic runs in the car's time. The viewer's car is one of the vehicles, always at CRUISE in that time;
## the clock runs at (the car's real speed / CRUISE). A paused film holds the whole road, the Motion setting slows
## everything alike, and the relations between vehicles are the same at any speed.
## Never: a vehicle touching the viewer's car or another, a vehicle ahead of the car changing speed in a step (the
## car's lane ahead of it holds only vehicles faster than the car: those placed there are, nothing slower moves in,
## and one held up moves over in good time), a vehicle appearing or vanishing nearer than `spawn_ahead` ahead or
## SPAWN_BEHIND behind.
##
##   setup(route, xs) ; reset(car_s, car_side, car_lane, density) ; step(sim_dt, car_s)
##   draw(rebase, car_world) ; set_look(night, lamps, glow, wet)
##   vehicle_mesh(cls, variant) -> Dictionary   the library's parts for a class and variant (vehicle_library.gd)
##   vehicles() -> Array[Dictionary]            {id, side, s, x, length, width, cls, lane, slip, v} (tests)
##   parts(id) -> Array[[model id, Transform3D, hitch point on it or null, pivot or null]]  as last drawn (tests)
##   draws() -> int ; triangles() -> int
##   CLASSES

const Route := preload("res://scripts/env/systems/roadway/route_data.gd")
const XS := preload("res://scripts/env/systems/roadway/cross_section.gd")
const VehicleLibrary := preload("res://scripts/env/vehicles/vehicle_library.gd")
const Planter := preload("res://scripts/env/systems/roadway/planter.gd")

## The library's classes (vehicle_library.gd classes()).
const CLASSES: Array[String] = ["car", "van", "rigid", "artic", "coach", "towing"]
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
## A vehicle signals this long before it moves over (s).
const SIGNAL_S := 1.2
const CAP := 220
const CAR_LENGTH := 4.8
const MPH := 0.44704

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
	var variant := ""
	var length := 4.5
	var width := 2.0
	var exit_nose := INF     # a way off it will take (its nose's chainage), INF none
	var slip := 0            # 0 the main road, 1 leaving (on a way off), 2 joining (on a way on)
	var nose := 0.0          # the slip road's nose (chainage) while on one
	var acc := 0.0           # its acceleration as last worked out (m/s2)
	var brake := 0.0
	var think := 0.0
	var pushed := false      # close ahead of the car: it does not brake this step
	var merging := false     # moving from the auxiliary lane into the nearside lane
	var signal_lane := -1    # the lane it is signalling for (-1 none)
	var signal_t := 0.0
	var body := Color.WHITE
	var body2 := Color.WHITE
	var phase := 0.0
	var odo := 0.0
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
var _spawn_timer := 0.0
## step(): the fleet's decisions are shared over this many calls, unless a call's time is WHOLE_STEP_S or more.
const SLICES := 6
const WHOLE_STEP_S := 0.03
var _slice := 0
var _lanes := {}
var _cycle_dt := 0.0
var _next_id := 1
## The trains by "cls|variant": {parts, z_c (the middle in the lead's model space), length, width, speed [lo, hi]}.
var _trains := {}
## The pools: "model|lod" -> MultiMeshInstance3D; "model|halo" the glows.
var _pools := {}
var _shares: Array[float] = []
var _night := 0.0
var _lamps := 0.0
var _glow := 0.0
## The parts as last drawn, by vehicle id (tests).
var _parts := {}


func setup(p_route: Route, p_xs: XS) -> void:
	route = p_route
	xs = p_xs
	_rng.seed = 1959
	var total := 0.0
	for c: String in CLASSES:
		total += VehicleLibrary.class_share(c)
	for c: String in CLASSES:
		_shares.append(VehicleLibrary.class_share(c) / maxf(total, 0.0001))
	# Every model now (the room's load), not when it first comes into view.
	for c: String in CLASSES:
		for vr: String in VehicleLibrary.variants(c):
			_train(CLASSES.find(c), vr)
	VehicleLibrary.material()
	VehicleLibrary.halo_material()


## The library's parts for a class and variant (THE binding point; vehicle_library.gd vehicle_mesh()).
func vehicle_mesh(cls: String, variant: String) -> Dictionary:
	return VehicleLibrary.vehicle_mesh(cls, variant)


func _train(cls: int, variant: String) -> Dictionary:
	var key := "%d|%s" % [cls, variant]
	if _trains.has(key):
		return _trains[key]
	var vm := vehicle_mesh(CLASSES[cls], variant)
	var front := INF
	var back := -INF
	var width := 0.0
	var parts: Array = []
	for p: Dictionary in vm.get("parts", []):
		var id := str(p["id"])
		var aabb: Array = VehicleLibrary.info(id).get("aabb", [[-1, 0, -2], [1, 1.5, 2]])
		var off: Vector3 = p["offset"]
		front = minf(front, off.z + float(aabb[0][2]))
		back = maxf(back, off.z + float(aabb[1][2]))
		width = maxf(width, VehicleLibrary.size(id).x)
		var axle := 0.0
		var wl: Array = VehicleLibrary.wheels(id)
		for w: Dictionary in wl:
			axle += (w["axle"] as Vector2).x
		axle = axle / maxf(wl.size(), 1)
		parts.append({"id": id, "offset": off, "pivot": p["pivot"], "axle_z": axle,
				"lods": VehicleLibrary.lod_distances(id)})
	var lead: Dictionary = VehicleLibrary.info(str(parts[0]["id"])) if not parts.is_empty() else {}
	var sp: Array = lead.get("speed_mph", [60, 70])
	var out := {"parts": parts, "z_c": (front + back) * 0.5, "length": back - front, "width": width,
			"speed": [float(sp[0]) * MPH, float(sp[1]) * MPH], "palette": str(vm.get("palette", "car")),
			"palette2": str(vm.get("palette2", "car"))}
	_trains[key] = out
	return out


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
				if lane < xs.lanes_n(s) and not _blocked_for_car(side, lane, s, 30.0) and _clear_at(side, lane, s, 12.0):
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
	var pick := _rng.randf()
	var cls := 0
	var acc := 0.0
	for c in _shares.size():
		acc += _shares[c]
		if pick < acc:
			cls = c
			break
	# Lorries, coaches and caravans never in the offside lane of a road of three lanes or more.
	if cls >= 2 and lane == 0 and n >= 3:
		cls = 0
	# The car's own lane, and any lane of the car's carriageway where it is only two lanes wide: only cars and vans
	# faster than the car (the car never brakes for traffic; nothing in front of it may be slower).
	var car_way := side == car_side and slip == 0
	if car_way and (lane == car_lane or n <= 2):
		cls = mini(cls, 1)
	v.cls = cls
	v.variant = _pick_variant(CLASSES[cls])
	var tr := _train(cls, v.variant)
	v.length = float(tr["length"])
	v.width = float(tr["width"])
	v.lane = lane
	v.from_lane = lane
	var sp: Array = tr["speed"]
	v.want = _rng.randf_range(float(sp[0]), float(sp[1]))
	if car_way and lane == car_lane:
		v.want = maxf(v.want, CRUISE + 2.5)
	if lane == 0 and cls < 2:
		v.want = maxf(v.want, CRUISE + 1.5)
	v.v = v.want * _rng.randf_range(0.92, 1.0)
	if car_way and lane == car_lane:
		v.v = maxf(v.v, CRUISE + 1.0)
	v.slip = slip
	v.body = VehicleLibrary.pick_colour(str(tr["palette"]), _rng.randf())
	v.body2 = VehicleLibrary.pick_colour(str(tr["palette2"]), _rng.randf())
	v.phase = _rng.randf()
	v.odo = _rng.randf() * 100.0
	v.think = _rng.randf()
	# One in eight in the nearside lane will leave at the next way off.
	if slip == 0 and lane == n - 1 and _rng.randf() < 0.12:
		v.exit_nose = _next_off(side, s)
	v.id = _next_id
	_next_id += 1
	_vehicles.append(v)
	return v


func _pick_variant(cls: String) -> String:
	var vs := VehicleLibrary.variants(cls)
	var total := 0.0
	for vr: String in vs:
		total += maxf(VehicleLibrary.variant_share(cls, vr), 0.0)
	var u := _rng.randf() * total
	var acc := 0.0
	for vr: String in vs:
		acc += maxf(VehicleLibrary.variant_share(cls, vr), 0.0)
		if u <= acc:
			return vr
	return vs[0]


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
		var qc := maxf(q, -XS.GORE_LEN)
		var x := xs.outer_lanes(v.s) + xs.gore_width(qc) + xs.slip_span(qc) * 0.5
		var y := xs.slip_rise(q)
		if v.slip == 1 and v.lc < 1.0:
			x = lerpf(XS.INNER + XS.LANE * (v.from_lane + 0.5), x, t)
		return Vector2(float(v.side) * x, y)
	var lane_f := lerpf(float(v.from_lane), float(v.lane), t)
	return Vector2(float(v.side) * (XS.INNER + XS.LANE * (lane_f + 0.5)), 0.0)


## Where a lane ends ahead of a vehicle (metres; INF when it goes on for 400 m).
func _lane_end(v: Veh) -> float:
	var d := float(-v.side)
	var k := 1
	while k <= 16:
		if v.lane >= xs.lanes_n(v.s + d * k * 25.0):
			return k * 25.0 - 25.0
		k += 1
	return INF


# --- Stepping -----------------------------------------------------------------------------------------------------------

## The road moves on by sim_dt of the car's time; the car is at car_s now.
##
## Every vehicle moves on every call. What it decides (its acceleration from the vehicle ahead, lane changes, who
## comes and goes) is worked out for a share of the fleet at a time when the calls come at a frame's pace: the
## whole fleet at once took 9 ms of the headset's 13.9 ms frame (212 vehicles, measured 2026-11-28) and held the
## room at
## half its frame rate. A long step (a test's, a hitch's) still works the whole fleet out at once.
func step(sim_dt: float, p_car_s: float) -> void:
	car_s = p_car_s
	if sim_dt <= 0.0:
		return
	var dt := minf(sim_dt, 0.25)
	var whole := dt >= WHOLE_STEP_S
	if whole:
		_slice = 0
	if _slice == 0 or _lanes.is_empty():
		_lanes = _lanes_now()
		_mark_pushed()
	var lanes := _lanes
	_cycle_dt += dt
	for v: Veh in _vehicles:
		if whole or v.id % SLICES == _slice:
			v.acc = _acceleration(v, lanes)
			v.brake = clampf(-v.acc / 2.0, 0.0, 1.0)
		v.v = maxf(v.v + v.acc * dt, 0.0)
		v.s += float(-v.side) * v.v * dt
		v.odo = fposmod(v.odo + v.v * dt, 4096.0)
		if v.lc < 1.0:
			v.lc = minf(v.lc + dt / LANE_CHANGE_S, 1.0)
		elif v.merging:
			v.merging = false
		if v.signal_lane >= 0:
			v.signal_t += dt
	if not whole:
		_slice = (_slice + 1) % SLICES
		if _slice != 0:
			return
	var cdt := _cycle_dt
	_cycle_dt = 0.0
	_keep_car_lane_clear(lanes)
	# Decisions, now and then.
	for v: Veh in _vehicles:
		v.think -= cdt
		if v.think <= 0.0:
			v.think = 1.0 + _rng.randf() * 0.6
			_decide(v, lanes)
	_spawn_timer -= cdt
	if _spawn_timer <= 0.0:
		_spawn_timer = 0.5
		_cull_and_spawn()
	# Lanes changed, vehicles came and went: the next call sorts them anew.
	_lanes = {}


## Per carriageway and lane the vehicles in order along their travel.
func _lanes_now() -> Dictionary:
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
	return lanes


## What a vehicle does about what is ahead of it (m/s2).
func _acceleration(v: Veh, lanes: Dictionary) -> float:
	var lead := _leader(v, lanes, v.lane)
	var acc := _idm(v, lead[0], lead[1])
	if v.lc < 1.0 and v.from_lane != v.lane:
		var lead2 := _leader(v, lanes, v.from_lane)
		acc = minf(acc, _idm(v, lead2[0], lead2[1]))
	if v.slip == 0:
		# The end of its lane ahead is a stopped vehicle to it (it waits there for a gap to move over).
		var end := _lane_end(v)
		if end != INF:
			acc = minf(acc, _idm(v, end - v.length * 0.5, 0.0))
	elif v.slip == 1:
		# Leaving: down to the slip road's speed, to a stop at its give-way line.
		var q := _slip_q(v)
		var to_line := XS.SLIP_END - 4.0 - q
		if q > -60.0:
			var want := clampf(to_line * 0.3, 0.0, 22.0)
			acc = minf(acc, (want - v.v) * 0.8)
		acc = minf(acc, _idm(v, to_line + 0.5, 0.0))
	elif v.slip == 2:
		# Joining: no further than the auxiliary lane's end without a gap to go into.
		var to_end := _slip_q(v) + XS.AUX_LEN - 35.0
		acc = minf(acc, (clampf(to_end * 0.3, 0.0, 30.0) - v.v) * 0.8)
		acc = minf(acc, _idm(v, to_end + 0.5, 0.0))
	if v.pushed:
		acc = maxf(acc, 0.0)
	return clampf(acc, -8.0, ACC * 1.5)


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


## Close in front of the car in its lane (and whatever close in front of those): no braking this step. They are all
## faster than the car by the rules below, so this only keeps a moment's dip in a leader's speed from closing the gap.
func _mark_pushed() -> void:
	var d := float(-car_side)
	var ahead_list: Array = []
	for v: Veh in _vehicles:
		v.pushed = false
		if v.side != car_side or v.slip != 0:
			continue
		if not (v.lane == car_lane or (v.lc < 1.0 and v.from_lane == car_lane)):
			continue
		var ahead := (v.s - car_s) * d - (v.length + CAR_LENGTH) * 0.5
		if ahead > -0.5 and ahead < 200.0:
			ahead_list.append([ahead, v])
	ahead_list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var reach := 40.0
	for e: Array in ahead_list:
		var v: Veh = e[1]
		if float(e[0]) > reach:
			break
		v.pushed = true
		reach = float(e[0]) + v.length + 40.0


## The car's own lane ahead of it is for vehicles faster than it: one there wants more than the car's speed, and one
## held up (its leader slower than the car) moves over in good time, to either side, without waiting to signal long.
func _keep_car_lane_clear(lanes: Dictionary) -> void:
	var d := float(-car_side)
	for v: Veh in _vehicles:
		if v.side != car_side or v.slip != 0 or v.lane != car_lane or v.lc < 1.0:
			continue
		var ahead := (v.s - car_s) * d - (v.length + CAR_LENGTH) * 0.5
		if ahead < -0.5 or ahead > spawn_ahead:
			continue
		v.want = maxf(v.want, CRUISE + 2.0)
		var lead := _leader(v, lanes, car_lane)
		var held := float(lead[1]) < CRUISE + 1.0 and float(lead[0]) < 150.0
		if (held or v.v < CRUISE + 0.8) and ahead < 600.0:
			var n := xs.lanes_n(v.s)
			for target: int in [car_lane + 1, car_lane - 1]:
				if target >= 0 and target < n and _gap_ok(v, lanes, target, 6.0):
					v.signal_lane = target
					v.signal_t = SIGNAL_S
					_change(v, target, lanes)
					break


## Lane changes (overtake on the right, return to the left), joining from a way on, leaving at a way off: the lane it
## wants, signalled SIGNAL_S before it moves (the gap checked again then).
func _decide(v: Veh, lanes: Dictionary) -> void:
	if v.lc < 1.0:
		return
	var n := xs.lanes_n(v.s)
	var d := float(-v.side)
	if v.slip == 2:
		# Joining: into the nearside lane when there is room (it has signalled since it came down the slip road).
		var q := _slip_q(v)
		if q < -40.0 and _gap_ok(v, lanes, n - 1, 18.0) and _car_allows(v, n - 1):
			v.slip = 0
			v.from_lane = n
			v.lane = n - 1
			v.lc = 0.0
			v.merging = true
		return
	if v.slip == 1:
		return
	var target := -1
	# A lane that ends ahead (all-lane running to a hard shoulder): out of it in time.
	var n_ahead := mini(n, mini(xs.lanes_n(v.s + d * 200.0), xs.lanes_n(v.s + d * 400.0)))
	if v.lane > n_ahead - 1:
		if _gap_ok(v, lanes, v.lane - 1, 6.0) and _car_allows(v, v.lane - 1):
			target = v.lane - 1
	elif v.exit_nose != INF:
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
			target = v.lane + 1
	if target < 0 and v.exit_nose == INF:
		var lead := _leader(v, lanes, v.lane)
		var heavy := v.cls >= 2
		# Overtake: slower leader near, the lane to the right free (no lorry, coach or caravan into the offside lane
		# of 3+).
		if v.lane > 0 and float(lead[0]) < 70.0 and float(lead[1]) < v.want - 1.5:
			var t := v.lane - 1
			if not (heavy and t == 0 and n >= 3) and _gap_ok(v, lanes, t, 16.0) and _car_allows(v, t):
				target = t
		# Back to the left when there is room for a while.
		if target < 0 and v.lane < n - 1:
			var left := _leader(v, lanes, v.lane + 1)
			if float(left[0]) > 120.0 or float(left[1]) >= v.want - 0.5:
				if _gap_ok(v, lanes, v.lane + 1, 25.0) and _car_allows(v, v.lane + 1):
					target = v.lane + 1
	if target < 0:
		v.signal_lane = -1
		return
	if v.signal_lane == target and v.signal_t >= SIGNAL_S:
		_change(v, target, lanes)
	elif v.signal_lane != target:
		v.signal_lane = target
		v.signal_t = 0.0
		v.think = SIGNAL_S + 0.05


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


## Into the car's lane anywhere ahead of it (or close behind) only a car or van faster than the car by a margin, with
## nothing slower in front of it there.
func _car_allows(v: Veh, lane: int) -> bool:
	if v.side != car_side or lane != car_lane:
		return true
	var ahead := (v.s - car_s) * float(-car_side)
	if ahead > -40.0:
		if v.cls >= 2 or v.want < CRUISE + 2.0 or v.v < CRUISE + 0.8:
			return false
		# What it would follow in the car's lane.
		var d := float(-v.side)
		for o: Veh in _vehicles:
			if o.side == v.side and o.slip == 0 and (o.lane == lane or o.from_lane == lane):
				var oa := (o.s - v.s) * d
				if oa > 0.0 and oa < 250.0 and o.v < CRUISE + 1.0:
					return false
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
			for edge: float in [spawn_ahead - band * 0.5, -SPAWN_BEHIND + band * 0.5]:
				var centre := car_s + float(-car_side) * edge
				var count := 0
				for v: Veh in _vehicles:
					if v.side == side and v.lane == lane and absf(v.s - centre) < band * 0.5:
						count += 1
				if count < floori(expected) or (count == floori(expected) and _rng.randf() < expected - floorf(expected)):
					var s := centre + d * _rng.randf_range(-band * 0.4, band * 0.4)
					if lane < xs.lanes_n(s) and _clear_at(side, lane, s, 45.0) and not _blocked_for_car(side, lane, s, 30.0):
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

## The look the room sets: night (0..1: retroreflectors and glass), lamps (0..1: head and tail lamps on over 0.3),
## glow (the lamps' halo), wet (0..1).
func set_look(night: float, lamps: float, glow: float, wet: float) -> void:
	_night = night
	_lamps = lamps
	_glow = glow
	var m := VehicleLibrary.material()
	m.set_shader_parameter("night", night)
	m.set_shader_parameter("lamp_gain", 1.0)
	VehicleLibrary.halo_material().set_shader_parameter("glow", glow)
	RenderingServer.global_shader_parameter_set(VehicleLibrary.WET_GLOBAL, wet)


## A vehicle's lamps now (vehicle_library.gd LAMP_* bits).
func _lamp_bits(v: Veh) -> int:
	var bits := VehicleLibrary.LAMP_RUNNING
	if _lamps > 0.3:
		bits |= VehicleLibrary.LAMP_LIGHTS
	if v.brake > 0.12:
		bits |= VehicleLibrary.LAMP_BRAKE
	var dir := 0
	if v.slip == 2:
		dir = -1
	elif v.slip == 1:
		dir = 1 if _slip_q(v) < 60.0 else 0
	elif v.lc < 0.8 and v.lane != v.from_lane:
		dir = 1 if v.lane > v.from_lane else -1
	elif v.signal_lane >= 0:
		dir = 1 if v.signal_lane > v.lane else -1
	elif v.exit_nose != INF:
		var to_nose := (v.exit_nose - v.s) * float(-v.side)
		if to_nose > 0.0 and to_nose < 300.0:
			dir = 1
	# Towards the nearside (a higher lane number) is to the left: traffic keeps left.
	if dir > 0:
		bits |= VehicleLibrary.LAMP_LEFT
	elif dir < 0:
		bits |= VehicleLibrary.LAMP_RIGHT
	return bits


## Every vehicle where it is, in the road world's frame (absolute less `rebase`); car_world: the viewer's car there.
func draw(rebase: PackedFloat64Array, car_world: Vector3, quality_step := 0) -> void:
	var batches := {}
	var glow_on := _glow > 0.02 and quality_step == 0
	_parts.clear()
	for v: Veh in _vehicles:
		var tr: Dictionary = _trains["%d|%s" % [v.cls, v.variant]]
		var place := _place_of(v)
		v.x = place.x
		var d := float(-v.side)
		var parts: Array = tr["parts"]
		var lat := 0.0
		if v.lc < 1.0 and v.slip == 0:
			lat = (float(v.lane) - float(v.from_lane)) * XS.LANE / (LANE_CHANGE_S * maxf(v.v, 1.0)) \
					* 6.0 * v.lc * (1.0 - v.lc) * float(v.side)
		elif v.slip != 0:
			var q := _slip_q(v)
			var k := atan(xs.slip_slope(maxf(q, -XS.GORE_LEN)))
			lat = k * float(v.side) * (1.0 if v.slip == 1 else -1.0)
		var custom := VehicleLibrary.pack_custom(v.body, _lamp_bits(v), v.odo, v.body2, v.phase)
		var recs: Array = []
		var prev_xf := Transform3D()
		for pi in parts.size():
			var part: Dictionary = parts[pi]
			var xf: Transform3D
			if pi == 0:
				var s0 := v.s + d * float(tr["z_c"])
				var pos := _road_point(s0, place, rebase)
				var h := float(route.heading_at(s0)) + (PI if v.side > 0 else 0.0)
				var pitch := atan(float(route.grade_at(s0)) * d)
				xf = Transform3D(Basis(Vector3.UP, -h - lat) * Basis(Vector3.RIGHT, pitch), pos)
			else:
				# The trailer: its kingpin (or hitch) on the part before, its axle following the road behind it.
				var prev: Dictionary = parts[pi - 1]
				var on_prev: Vector3 = (part["offset"] as Vector3) + (part["pivot"] as Vector3) - (prev["offset"] as Vector3)
				var king := prev_xf * on_prev
				var king_s := v.s + d * float(tr["z_c"]) - d * ((part["offset"] as Vector3).z + (part["pivot"] as Vector3).z)
				var tail := float(part["axle_z"]) - (part["pivot"] as Vector3).z
				var axle := _road_point(king_s - d * tail, place, rebase)
				axle.y += (part["pivot"] as Vector3).y
				var dir := king - axle
				var flat := Vector2(dir.x, dir.z)
				var yaw := atan2(dir.x, -dir.z)
				var pitch := atan2(dir.y, maxf(flat.length(), 0.01))
				var basis := Basis(Vector3.UP, -yaw) * Basis(Vector3.RIGHT, pitch)
				xf = Transform3D(basis, king - basis * (part["pivot"] as Vector3))
			prev_xf = xf
			var id := str(part["id"])
			var dist := xf.origin.distance_to(car_world)
			var ld: PackedFloat32Array = part["lods"]
			var lod := 0 if dist < ld[0] else (1 if dist < ld[1] else (2 if dist < ld[2] else 3))
			if quality_step >= 2 and lod < 2:
				lod += 1
			if lod <= 2:
				var pk := "%s|%d" % [id, lod]
				if not batches.has(pk):
					batches[pk] = []
				(batches[pk] as Array).append([xf, custom])
				if glow_on:
					var hk := "%s|halo" % id
					if not batches.has(hk):
						batches[hk] = []
					(batches[hk] as Array).append([xf, custom])
			recs.append([id, xf])
		_parts[v.id] = recs
	for pk: String in _pools:
		if not batches.has(pk):
			var mmi: MultiMeshInstance3D = _pools[pk]
			mmi.multimesh.visible_instance_count = 0
			mmi.visible = false
			mmi.set_meta("instances", 0)
	for pk: String in batches:
		var list: Array = batches[pk]
		var mmi := _pool(pk)
		if mmi == null:
			continue
		var mm := mmi.multimesh
		if mm.instance_count < list.size():
			mm.instance_count = maxi(list.size() + 8, int(mm.instance_count * 1.5))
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
		mmi.set_meta("instances", list.size())


## A point on the road at s with a vehicle's lateral place, in the road world's frame.
func _road_point(s: float, place: Vector2, rebase: PackedFloat64Array) -> Vector3:
	var p := route.pose(s)
	var X := p[0] + cos(p[3]) * place.x
	var Z := p[2] + sin(p[3]) * place.x
	var Y := xs.surface_y(s, absf(place.x)) + place.y
	return Vector3(X - rebase[0], Y - rebase[1], Z - rebase[2])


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
	mm.instance_count = 8
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Traffic_" + pk.replace("|", "_")
	mmi.multimesh = mm
	mmi.material_override = VehicleLibrary.halo_material() if halo else VehicleLibrary.material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = 1 | Planter.OUTDOOR_LAYER
	mmi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 1000, 8000))
	mmi.set_meta("instances", 0)
	mmi.set_meta("model", parts[0])
	mmi.set_meta("lod", -1 if halo else int(parts[1]))
	mmi.add_to_group("env_outside")
	add_child(mmi)
	_pools[pk] = mmi
	return mmi


func draws() -> int:
	var n := 0
	for pk: String in _pools:
		var mmi: MultiMeshInstance3D = _pools[pk]
		if mmi.visible and mmi.multimesh.visible_instance_count > 0:
			n += mmi.multimesh.mesh.get_surface_count()
	return n


func triangles() -> int:
	var n := 0
	for pk: String in _pools:
		var mmi: MultiMeshInstance3D = _pools[pk]
		var lod := int(mmi.get_meta("lod"))
		if lod < 0 or not mmi.visible:
			continue
		var tris: Array = VehicleLibrary.info(str(mmi.get_meta("model"))).get("lods", [])
		if lod < tris.size():
			n += int(tris[lod]["triangles"]) * mmi.multimesh.visible_instance_count
	return n


## The vehicles as they were last stepped: [{id, side, s, x, length, width, cls, lane, slip, v}] (tests).
func vehicles() -> Array:
	var out: Array = []
	for v: Veh in _vehicles:
		var place := _place_of(v)
		out.append({"id": v.id, "side": v.side, "s": v.s, "x": place.x, "length": v.length, "width": v.width,
				"cls": v.cls, "lane": v.lane, "slip": v.slip, "v": v.v, "variant": v.variant})
	return out


## A vehicle's parts as last drawn: [[model id, Transform3D]] (tests: a trailer's kingpin stays on its tractor).
func parts(id: int) -> Array:
	return _parts.get(id, [])


## The train of a class and variant as the traffic uses it (tests).
func train(cls: int, variant: String) -> Dictionary:
	return _train(cls, variant)


func count() -> int:
	return _vehicles.size()
