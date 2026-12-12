extends RefCounted

## A railway on the hill road's land (scripts/env/systems/hillroad.gd; a route whose file has a "rail" header,
## tools/hill_route): the line is a double track on ballast, and with it its tunnels (a brick bore, a stone mouth
## either end), its bridges (a viaduct's piers and arches where it is long and high, a walled deck where not), its
## stations (a platform either side, a shelter, lamps, the name on boards), the roads that cross over it (a stone
## arch and its ramps) and a dry-stone wall each side. The train stops at every station.
##
## The baked line is our track; `other` is the side the second track is on. Heights are from the rail's top (the
## line's level): the ballast 0.2 under it, the formation 0.6 under it. From the formation's edge out to 27 m the
## cutting's side or the bank's is this strip's too (the file's "sides": the land's 10 m grid is too coarse to stand
## that near a train, and lies under it there; tools/hill_route Height()).
##
##   setup(road)              reads the header; the land's cells to leave out at the tunnels' mouths (holes)
##   build()                  makes the meshes (after the land's)
##   kind_at(i) -> int        0 open, 1 tunnel, 2 bridge
##   want_speed(...)          the speed the stops allow; step(dt, ...) runs the stops; see hillroad.gd tick()

const TRACK_SHADER := preload("res://shaders/env_hillroad_track.gdshader")
const TUNNEL_SHADER := preload("res://shaders/env_hillroad_tunnel.gdshader")
const WALL_SHADER := preload("res://shaders/env_hillroad_wall.gdshader")
const WIRE_SHADER := preload("res://shaders/env_hillroad_wire.gdshader")
const SHADOW_SHADER := preload("res://shaders/env_hillroad_shadow.gdshader")

var GAUGE := 1.435
## The second track's middle from ours.
var APART := 3.4
## Half the ballast's top, from a track's middle.
var BALLAST := 2.3
## A double-track bore: half its width, its springing and its crown over the rail.
var BORE := 4.9
var SPRING := 3.2
var CROWN := 6.6
const ARCH_STEPS := 10
## A tunnel's bore and mouth begin this many points before the map's tunnel does.
const MOUTH := 3
const PLATFORM := 0.92
## The stone material's height: a face's UV.y is its height over this.
const STONE := 12.0
## The train: its braking and its pull (m/s2), the seconds it stands at a station, at the line's end.
const BRAKE := 0.55
const ACCEL := 0.42
const DWELL := 26.0
const END_DWELL := 40.0
const CHUNK := 240
const WIRE_CHUNK := 320
## The wheels' knock: a joint in the rails every so far, a bogie's two axles this far apart, a carriage's two
## bogies this far apart. Each axle knocks as it crosses a joint, so the beat is the train's speed.
const RAIL_LENGTH := 18.29
## Pacing by the film: the cruise speeds (m/s) the line's running time is worked out for (between them, by line).
const PACE_SPEEDS := [7.0, 10.0, 13.0, 16.0, 20.0, 24.0, 28.0, 32.0, 36.0, 41.0]
const AXLES := 2.6
const BOGIES := 16.0
## Speed range (mph) over which the regular 18.29 m joint beat fades into welded-rail running, by track kind.
const JOINT_FADE_MPH := {"welded": Vector2(35.0, 55.0), "mixed": Vector2(50.0, 75.0), "jointed": Vector2(65.0, 85.0)}
## Metres between occasional irregular knocks (a weld or points) once the regular joint beat has faded.
const WELD_EVERY := Vector2(120.0, 340.0)
## Extra dB on the `running` bed to carry the sense of speed once the joint beat fades out.
const RUNNING_BOOST_DB := 3.0
## The overhead wires: a mast every so many points, the contact wire's height over the rail, the beam's.
const MAST_EVERY := 10
const WIRE_HIGH := 4.9
const WIRE_BEAM := 6.3
## Distance culling ranges (metres) for rail chunk meshes.
const VIS_TRACK := 3200.0
const VIS_LINESIDE := 1400.0
## Where the file's sides stand, metres out from the line (tools/hill_route sideAt), and the land's reach to them.
const SIDE_AT: Array[float] = [12.0, 17.0, 22.0, 27.0]
## What the track shader draws, by a vertex's colour (red x 10).
const C_BALLAST := 0
const C_RAIL := 1
const C_RAIL_SIDE := 2
const C_CESS := 3
const C_PLATFORM := 4
const C_BRICK := 5
const C_LAMP := 6
const C_METAL := 7
const C_TARMAC := 8
const C_EARTH := 9
const C_PAINT := 10
## Extra sub-kinds sent in vertex colour blue (x 10) via `Surf.more`.
const M_WIN_COACH := 6.0
const M_RED_PAINT := 7.0
const M_NAVY_BOARD := 8.0
const M_LAMP_GLOW := 9.0
const M_DETAIL := 10.0
## A train on the other track: its carriages, a carriage's length, its speed (m/s), the seconds between two.
const PASS_CARS := 4
const PASS_CAR := 23.0
const PASS_SPEED := 24.0
const PASS_EVERY := Vector2(240.0, 520.0)
## Visible own-train carriages ahead (+1, +2) and behind (-1, -2) our viewer's carriage on curves.
const OWN_SLOTS: Array[int] = [-2, -1, 1, 2]
## Spatial ramp across each tunnel portal for distance-locked tunnel darkness (metres).
const TUNNEL_PORTAL_RAMP := 25.0

## A single line (the profile's "rail_single"): no second track, no train on it, a platform on our side only, a
## bore for one track. The figures above are then one narrow track's (setup()).
var single := false
## Whether a wall stands each side of the line (the profile's "rail_walls": false for a line with none).
var lineside_walls := true
var road: Node
var other := -1.0
var kind := PackedByteArray()
var spans: Array = []
var stations: Array = []
var over: Array = []
## The near land's cells left out at the tunnels' mouths: Vector2i on the fine grid, from the land's corner.
var holes := {}
## The sides' heights (8 a point: left then right, at SIDE_AT; not a number where there is none), and the daylight
## that reaches each point (0 deep in a tunnel).
var sides := PackedFloat32Array()
var day := PackedFloat32Array()
var triangles := 0
var station_labels := 0
## Deduplicated OSM level crossings rendered along the route (tests / audio).
var crossings_count := 0

var _mat_track: ShaderMaterial
var _mat_tunnel: ShaderMaterial
var _mat_stone: ShaderMaterial
var _mat_brick: ShaderMaterial
var _mat_wire: ShaderMaterial
var _mat_shadow: ShaderMaterial
## The stops: the seconds left to stand, the station stood at (or -1), the last one left.
var dwell := 0.0
## Pacing by the film (pace_speed()): the runs of the line still to make, this one counted (0: none chosen).
var pace_runs := 0
## The signals ([point, way, what it shows]; _place_signals()); how many, and the mileposts built (tests).
var signal_list: Array = []
var signals := 0
var mileposts := 0
## The stations' footbridges, benches and buildings that were built (tests).
var footbridges := 0
var benches := 0
var buildings := 0
var _pace_times: Array = []
var _pace_bend := -1.0
## The knocks to sound now, each its level (dB against the bed's own); those to come, [seconds from now, level];
## the joint the train is on; how many have sounded (tests).
var knocks: Array[float] = []
var knock_count := 0
var _knock_due: Array = []
var _joint := -1000000
var _fade_lo := 50.0 * 0.44704
var _fade_hi := 75.0 * 0.44704
var _knock_rng := RandomNumberGenerator.new()
var _weld_left := 180.0
var _running_boost := 0.0
## The other tracks beside ours and the formation's extra width (read_beside()).
var beside := PackedByteArray()
var wider := PackedFloat32Array()
## How many metres of track there are besides our two (tests).
var extra_track_m := 0.0
## The wires' masts and the large stations' other platforms that were built (tests).
var masts := 0
var platforms_more := 0
## The stations the train calls at, by name (none: every one). The line's first and last are always called at.
var calls := {}
var at_station := -1
var _left := -1
var _tunnel_now := 0.0
var _bridge_now := 0.0
## Cached tunnel spans in metres ([a_m, b_m]) for fast continuous distance-locked daylight.
var _tunnel_spans: Array = []
## Deduplicated open-line level crossing point indices, and bell trigger state.
var _crossings: Array[int] = []
var _crossing_bell := false
## The crossings already rung for as the train passes them (index: true); one is forgotten once the train is
## BELL_FORGET metres from it, so it rings again next time by. Every one, not just the last: two crossings
## closer than twice the bell's reach would otherwise take turns, ringing every frame.
var _bell_rung := {}
const BELL_REACH := 20.0
const BELL_FORGET := 45.0
## Dynamic signal aspect MultiMesh (`SignalAspects`, 1 draw call) and cached aspect per signal.
var _sig_mm: MultiMesh
var _sig_aspects := PackedByteArray()
var _sig_dir := 0.0
## Last known train state for route_summary() and passing_pos_room().
var _last_s := 0.0
var _last_dir := 1.0
var _last_speed := 0.0
## What has just happened that a room may sound (hillroad.gd plays the sound bed of that id, where the room has
## one): "train_horn" 350 m before a tunnel's mouth, "train_doors" 7 s before the train leaves a station.
var events: Array[String] = []
var _horn_for := -1
var horns := 0
var door_calls := 0
var _doors_done := false
## Shared vehicle container (rebased automatically via road._chunks) and shared coach meshes.
var _veh_root: Node3D
var _veh_chunk: Array = []
var _veh_ox := 0.0
var _veh_oz := 0.0
var _mesh_lead: ArrayMesh
var _mesh_mid: ArrayMesh
var _mesh_mid_panto: ArrayMesh
var _mesh_rear: ArrayMesh
## Visible own-train exterior carriages (slots OWN_SLOTS).
var _own_cars: Array[MeshInstance3D] = []
## The train on the other track: its carriages, where its front is (metres along; it runs against the points when
## `_pass_dir` is -1), the seconds to the next one, how near it is now (0..1, for its sound).
var _pass_cars: Array[MeshInstance3D] = []
var _pass_s := 0.0
var _pass_dir := -1.0
var _pass_on := false
var _pass_in := 150.0
var _pass_near := 0.0
var passes := 0


class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	## What the faces added next are besides their code (the colour's blue x 10; the track's shader): 1 to 3 a
	## signal's face showing green, yellow, red; 4 yellow paint; 5 white paint; 6 coach windows; 7 red paint;
	## 8 navy station board; 9 glowing vehicle/crossing lamp; 10 bridge steel / crossing planks / silver livery.
	var more := 0.0

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2,
			code := 0.0, light := 1.0, keep_down := false) -> void:
		var k := v.size()
		var nn := (b - a).cross(d - a)
		nn = nn.normalized() if nn.length_squared() > 1e-12 else Vector3.UP
		# A face is drawn from both sides; its normal is the one that looks up unless keep_down preserves soffits.
		if not keep_down and nn.y < -0.01:
			nn = -nn
		v.append_array(PackedVector3Array([a, b, cc, d]))
		n.append_array(PackedVector3Array([nn, nn, nn, nn]))
		uv.append_array(PackedVector2Array([ua, ub, uc, ud]))
		var col := Color(code / 10.0, light, more / 10.0, 1.0)
		c.append_array(PackedColorArray([col, col, col, col]))
		idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))

	## A wire centreline segment for env_hillroad_wire.gdshader: VERTEX = centreline, NORMAL = unit tangent,
	## UV = (ribbon side +/-1, nominal half-width metres), COLOR = weathered dark wire tint.
	func wire_seg(p0: Vector3, p1: Vector3, half_w := 0.015, col := Color(0.14, 0.15, 0.17, 1.0)) -> void:
		var d := p1 - p0
		if d.length_squared() < 1e-10:
			return
		var t := d.normalized()
		var k := v.size()
		v.append_array(PackedVector3Array([p0, p1, p1, p0]))
		n.append_array(PackedVector3Array([t, t, t, t]))
		uv.append_array(PackedVector2Array([
			Vector2(-1.0, half_w), Vector2(-1.0, half_w), Vector2(1.0, half_w), Vector2(1.0, half_w)
		]))
		c.append_array(PackedColorArray([col, col, col, col]))
		idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))

	## A box from its middle, half sizes along three axes (the faces' UVs in metres, with UV.y vertical on walls).
	func box(mid: Vector3, ax: Vector3, ay: Vector3, az: Vector3, code: float) -> void:
		for s: float in [-1.0, 1.0]:
			for f: Array in [[ax, az, ay], [ay, az, ax], [az, ax, ay]]:
				var o: Vector3 = mid + (f[0] as Vector3) * s
				var p: Vector3 = f[1]
				var q: Vector3 = f[2]
				quad(o - p - q, o + p - q, o + p + q, o - p + q, Vector2(0, 0), Vector2(p.length() * 2.0, 0),
						Vector2(p.length() * 2.0, q.length() * 2.0), Vector2(0, q.length() * 2.0), code)

	func commit(mesh: Plan, mat: Material) -> int:
		if idx.is_empty():
			return 0
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.surfs.append([arrays, mat])
		return idx.size() / 3

	## Straight into a mesh (the coaches: made once, on the main thread).
	func commit_mesh(mesh: ArrayMesh, mat: Material) -> void:
		var plan := Plan.new()
		if commit(plan, mat) > 0:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, plan.surfs[0][0])
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


## A mesh to be: its surfaces' arrays and materials. A stretch of the line is worked out on a worker thread
## (build()); the mesh itself is made from this on the main thread (_realise()).
class Plan:
	var surfs: Array = []

	func get_surface_count() -> int:
		return surfs.size()


func setup(p_road: Node) -> void:
	road = p_road
	var head: Dictionary = road._head["rail"]
	spans = head.get("spans", [])
	stations = head.get("stations", [])
	# A line that never was writes its own names on the real line's stations (the profile's "station_names").
	var prof: Dictionary = road.profile()
	var renamed: Dictionary = prof.get("station_names", {})
	for st: Array in stations:
		st[0] = renamed.get(str(st[0]), st[0])
	single = bool(prof.get("rail_single", false))
	lineside_walls = bool(prof.get("rail_walls", true))
	if single:
		APART = 0.0
		BALLAST = 1.7
		BORE = 2.6
		SPRING = 2.9
		CROWN = 5.7
	GAUGE = float(prof.get("rail_gauge", GAUGE))
	var track_kind := str(prof.get("rail_track", "mixed"))
	var fade_mph: Vector2 = JOINT_FADE_MPH.get(track_kind, JOINT_FADE_MPH["mixed"])
	_fade_lo = fade_mph.x * 0.44704
	_fade_hi = fade_mph.y * 0.44704
	_knock_rng.seed = 1959
	_weld_left = _knock_rng.randf_range(WELD_EVERY.x, WELD_EVERY.y)
	over = head.get("over", [])
	var n: int = road._n
	var step: float = road._step
	kind.resize(n)
	kind.fill(0)
	for sp: Array in spans:
		for i in range(int(sp[1]), mini(int(sp[2]), n - 1) + 1):
			kind[i] = int(sp[0])
	day.resize(n)
	day.fill(1.0)
	_tunnel_spans.clear()
	for sp: Array in spans:
		if int(sp[0]) != 1:
			continue
		var a := maxi(int(sp[1]) - MOUTH, 1)
		var b := mini(int(sp[2]) + MOUTH, n - 2)
		_tunnel_spans.append([float(a) * step, float(b) * step])
		for i in range(a, b + 1):
			day[i] = clampf(1.0 - mini(i - a, b - i) * step / 45.0, 0.0, 1.0)
	# Deduplicate baked OSM level crossings (double-track OSM nodes often sit 0-2 points apart).
	_crossings.clear()
	var raw_cx: Array[int] = []
	for cx: Variant in head.get("crossings", []):
		raw_cx.append(int(cx))
	raw_cx.sort()
	for ci: int in raw_cx:
		if ci < 3 or ci >= n - 3 or not _lineside_clear(ci):
			continue
		if not _crossings.is_empty() and ci - _crossings[_crossings.size() - 1] <= 4:
			continue
		_crossings.append(ci)
	# The second track is on the side away from our platform.
	if not stations.is_empty():
		other = -signf(float(stations[0][2]))
	# The land's cells at each mouth of each tunnel, where the hill's face would stand in the bore.
	var x0 := float(road._head["x0"])
	var z0 := float(road._head["z0"])
	var fine := float(road._head["fine_cell"])
	for sp: Array in spans:
		if int(sp[0]) != 1:
			continue
		for e in 2:
			var from := (int(sp[1]) - MOUTH) if e == 0 else (int(sp[2]) - 6)
			for i in range(maxi(from, 0), mini(from + MOUTH + 7, n)):
				var p := _pt(float(i), centre(), 0.0, 0.0, 0.0)
				for a in range(floori((p.x - 16.0 - x0) / fine), floori((p.x + 16.0 - x0) / fine) + 1):
					for b in range(floori((p.z - 16.0 - z0) / fine), floori((p.z + 16.0 - z0) / fine) + 1):
						var mid := Vector2(x0 + (a + 0.5) * fine, z0 + (b + 0.5) * fine)
						if mid.distance_to(Vector2(p.x, p.z)) < 11.5:
							holes[Vector2i(a, b)] = true


## Continuous spatial daylight (1.0 in open air, 0.0 deep inside a tunnel), ramping smoothly over ~25 m at each portal.
func smooth_day_at(s: float) -> float:
	var best := 1.0
	for sp: Array in _tunnel_spans:
		var a_m := float(sp[0])
		var b_m := float(sp[1])
		if s < a_m or s > b_m:
			continue
		var inside := minf(s - a_m, b_m - s)
		best = minf(best, 1.0 - smoothstep(0.0, TUNNEL_PORTAL_RAMP, inside))
	return best


## Registers a rail mesh chunk with optional distance culling (hard cut, no dither fade).
## On the main thread the mesh is made at once; on the worker the plan waits for take_pending().
func _add_mesh(plan: Plan, ox: float, oz: float, mesh_name: String, vis_end := 0.0) -> void:
	if plan.surfs.is_empty():
		return
	var e := [plan, ox, oz, mesh_name, vis_end]
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_realise(e)
		return
	_pending_mutex.lock()
	_pending.append(e)
	_pending_mutex.unlock()


func _realise(e: Array) -> void:
	var plan: Plan = e[0]
	var mesh := ArrayMesh.new()
	for sf: Array in plan.surfs:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sf[0])
		mesh.surface_set_material(mesh.get_surface_count() - 1, sf[1])
	var mi: MeshInstance3D = road._add(mesh, float(e[1]), float(e[2]), str(e[3]))
	if float(e[4]) > 0.0:
		mi.visibility_range_end = float(e[4])
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


# --- The line built a stretch at a time ---------------------------------------------------------------------------------
#
# A long line is some thousands of quads a kilometre, and a hundred kilometres of it held the main thread for seconds
# before the first frame (4.9 s for Durham to Berwick on the desktop, 2026-12-02; the build budget is about a quarter
# of a second there). So build() makes only what is within BUILD_NOW of the train; the rest is a list of jobs, done
# nearest the train first on the road's worker thread (hillroad.gd RAIL), and the meshes made from their plans on
# the main thread, a few a frame. A job the train comes within BUILD_NEED of before the worker reached it is done at
# once (a jump along the line; a slow worker): never a gap in the track under the train.

## Metres along the line: what is built before the first frame, and what must be there before the train is.
const BUILD_NOW := 700.0
const BUILD_NEED := 450.0
## The jobs a worker's turn does, and the meshes made a frame.
const BUILD_BATCH := 4
const TAKE_A_FRAME := 2
## A station is built before the first frame within this of the train (it is drawn to VIS_TRACK); the others a frame
## each after it.
const STATION_NOW := 3400.0
var _stations_later: Array[int] = []
## The stretches still to build: [metres along from, to, the work].
var _jobs: Array = []
var _pending: Array = []
var _pending_mutex := Mutex.new()
var _jobs_mutex := Mutex.new()
var _tris_given := 0


func _job(from_i: int, to_i: int, work: Callable) -> void:
	var step: float = road._step
	_jobs.append([float(from_i) * step, float(to_i) * step, work])


static func _job_off(j: Array, s: float) -> float:
	return 0.0 if (s >= float(j[0]) and s <= float(j[1])) else minf(absf(s - float(j[0])), absf(s - float(j[1])))


func jobs_left() -> bool:
	return not _jobs.is_empty()


## The jobs within `within` metres of `s` done now, on this thread (the main thread, the worker idle).
func build_near(s: float, within := BUILD_NOW) -> void:
	var rest: Array = []
	for j: Array in _jobs:
		if _job_off(j, s) <= within:
			(j[2] as Callable).call()
		else:
			rest.append(j)
	_jobs = rest
	# The stations (their boards are nodes: the main thread's work) as far as one can be seen from.
	var later: Array[int] = []
	for k in _stations_later:
		if absf(float(int(stations[k][1])) * float(road._step) - s) <= maxf(within, STATION_NOW):
			_build_station(k)
		else:
			later.append(k)
	_stations_later = later
	take_pending(-1)


## The whole line built now (tests that count what stands along it; a picture of all of it).
func build_all() -> void:
	road._rail_here(true)


## The worker's turn: the BUILD_BATCH jobs nearest `s`. Their plans wait in _pending.
func build_batch(s: float) -> void:
	_jobs_mutex.lock()
	_jobs.sort_custom(func(x: Array, y: Array) -> bool: return _job_off(x, s) < _job_off(y, s))
	var turn: Array = []
	for k in mini(BUILD_BATCH, _jobs.size()):
		turn.append(_jobs.pop_front())
	_jobs_mutex.unlock()
	for j: Array in turn:
		(j[2] as Callable).call()


## Whether a job lies within BUILD_NEED of `s` (asked a few times a second).
func needs_now(s: float) -> bool:
	var need := false
	_jobs_mutex.lock()
	for j: Array in _jobs:
		if _job_off(j, s) <= BUILD_NEED:
			need = true
			break
	_jobs_mutex.unlock()
	for k in _stations_later:
		if absf(float(int(stations[k][1])) * float(road._step) - s) <= STATION_NOW:
			need = true
	return need


## The plans the worker finished made into meshes: `count` of them (-1: all).
func take_pending(count := TAKE_A_FRAME) -> void:
	while count != 0:
		_pending_mutex.lock()
		var e: Array = _pending.pop_front() if not _pending.is_empty() else []
		_pending_mutex.unlock()
		if e.is_empty():
			break
		_realise(e)
		count -= 1
	# A station a frame, the nearest first, till the line has them all (the first frames, the train standing).
	if count >= 0 and not _stations_later.is_empty():
		var s_now := float(road._s)
		var best := 0
		for q in _stations_later.size():
			if absf(float(int(stations[_stations_later[q]][1])) * float(road._step) - s_now) 					< absf(float(int(stations[_stations_later[best]][1])) * float(road._step) - s_now):
				best = q
		var k: int = _stations_later[best]
		_stations_later.remove_at(best)
		_build_station(k)
	road.triangles += triangles - _tris_given
	_tris_given = triangles


## Reads the file's other tracks and its formation's extra width (hillroad.gd _load()): a city's approaches, a
## junction, a station's loops. `beside`: eight a point, metres right of ours in quarters, signed (0: none);
## `wider`: left then right, metres.
func read_beside(raw: PackedByteArray, at_beside: int, at_wider: int) -> void:
	var n := int(road._n)
	beside = raw.slice(at_beside, at_beside + n * 8)
	var w := raw.slice(at_wider, at_wider + n * 2)
	wider.resize(n * 2)
	for i in n * 2:
		wider[i] = w[i] * 0.25


## How much wider than a two-track line's the formation (or a bridge's deck) is at a point, on a side (-1 left, 1
## right), metres.
func wide(i: int, sd: float) -> float:
	if wider.is_empty():
		return 0.0
	return wider[clampi(i, 0, int(road._n) - 1) * 2 + (0 if sd < 0.0 else 1)]


func wide_at(f: float, sd: float) -> float:
	var i := int(floorf(f))
	return lerpf(wide(i, sd), wide(i + 1, sd), f - i)


## The tracks at a point besides our two: metres right of ours. None in a tunnel.
func tracks_at(i: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if beside.is_empty() or i < 0 or i >= int(road._n) or kind_at(i) == 1:
		return out
	for k in 8:
		var b := int(beside[i * 8 + k])
		if b == 0:
			break
		var off := (b - 256 if b > 127 else b) * 0.25
		if absf(off - other * APART) < 2.2 or absf(off) < 2.2:
			continue
		out.append(off)
	return out


## Reads the file's sides (hillroad.gd _load()).
func read_sides(raw: PackedByteArray, at: int) -> void:
	sides = raw.slice(at, at + int(road._n) * 8 * 4).to_float32_array()


## The height of the cutting's side or the bank's at the point `i`, `o` metres out on the side `sd` (-1 left, 1
## right; 9.3 to 27 m), or the land's where there is no side there.
func side_y(i: int, sd: float, o: float, x: float, z: float) -> float:
	var at := i * 8 + (0 if sd < 0.0 else 4)
	o -= wide(i, sd)
	if sides.size() < at + 4 or is_nan(sides[at]) or o >= SIDE_AT[3]:
		return float(road.ground(x, z))
	var inner := float(road._py[i]) - 0.62
	if o <= SIDE_AT[0]:
		return lerpf(inner, sides[at], clampf((o - 9.3) / (SIDE_AT[0] - 9.3), 0.0, 1.0))
	for k in 3:
		if o <= SIDE_AT[k + 1]:
			return lerpf(sides[at + k], sides[at + k + 1], (o - SIDE_AT[k]) / (SIDE_AT[k + 1] - SIDE_AT[k]))
	return sides[at + 3]


## The middle of the two tracks, from ours.
func centre() -> float:
	return other * APART * 0.5


func kind_at(i: int) -> int:
	return int(kind[clampi(i, 0, kind.size() - 1)])


## A place by the line: at the point `f` (points, with a fraction), `off` metres to the right of the way the points
## run, `y` over the rail; from (ox, oz).
func _pt(f: float, off: float, y: float, ox: float, oz: float) -> Vector3:
	var n: int = road._n
	f = clampf(f, 0.0, n - 1.001)
	var i := int(f)
	var t := f - i
	var hd := lerp_angle(road._heading[i], road._heading[i + 1], t)
	return Vector3(lerpf(road._px[i], road._px[i + 1], t) + cos(hd) * off - ox,
			lerpf(road._py[i], road._py[i + 1], t) + y, lerpf(road._pz[i], road._pz[i + 1], t) + sin(hd) * off - oz)


## The land's height under a place by the line, against the rail there (negative: below it).
func _ground_rel(f: float, off: float) -> float:
	var p := _pt(f, off, 0.0, 0.0, 0.0)
	return float(road.ground(p.x, p.z)) - p.y


func build() -> void:
	_mat_track = ShaderMaterial.new()
	_mat_track.shader = TRACK_SHADER
	_mat_track.set_shader_parameter("other_at", other * APART)
	_mat_track.set_shader_parameter("cess_grass", 1.0 if single else 0.0)
	_mat_track.set_shader_parameter("sleeper_half", 1.25 * GAUGE / 1.435 + (0.12 if GAUGE < 1.4 else 0.0))
	_mat_tunnel = ShaderMaterial.new()
	_mat_tunnel.shader = TUNNEL_SHADER
	_mat_stone = ShaderMaterial.new()
	_mat_stone.shader = WALL_SHADER
	_mat_stone.set_shader_parameter("height", STONE)
	_mat_stone.set_shader_parameter("stone_dark", Vector3(0.20, 0.20, 0.19))
	_mat_stone.set_shader_parameter("stone_light", Vector3(0.47, 0.45, 0.41))
	# A town's bridges and viaducts are brick.
	_mat_brick = ShaderMaterial.new()
	_mat_brick.shader = WALL_SHADER
	_mat_brick.set_shader_parameter("height", STONE)
	_mat_brick.set_shader_parameter("stone_dark", Vector3(0.24, 0.12, 0.09))
	_mat_brick.set_shader_parameter("stone_light", Vector3(0.45, 0.24, 0.18))
	_mat_wire = ShaderMaterial.new()
	_mat_wire.shader = WIRE_SHADER
	_mat_shadow = ShaderMaterial.new()
	_mat_shadow.shader = SHADOW_SHADER
	# A line built of one stone throughout (the profile's "rail_masonry": [dark r, g, b, light r, g, b]): its
	# viaducts in a town too, its tunnels' linings, its platforms' faces.
	var masonry: Array = road.profile().get("rail_masonry", [])
	if masonry.size() == 6:
		var m_dark := Vector3(float(masonry[0]), float(masonry[1]), float(masonry[2]))
		var m_light := Vector3(float(masonry[3]), float(masonry[4]), float(masonry[5]))
		for m: ShaderMaterial in [_mat_stone, _mat_brick]:
			m.set_shader_parameter("stone_dark", m_dark)
			m.set_shader_parameter("stone_light", m_light)
		for m: ShaderMaterial in [_mat_tunnel, _mat_track]:
			m.set_shader_parameter("brick_dark", m_dark)
			m.set_shader_parameter("brick_light", m_light)
			m.set_shader_parameter("brick_size", Vector2(0.52, 0.26))
	for m: ShaderMaterial in [_mat_track, _mat_tunnel, _mat_stone, _mat_brick, _mat_wire, _mat_shadow]:
		road._light_material(m)
	var n: int = road._n
	_jobs.clear()
	for c0 in range(0, n - 1, CHUNK):
		var c1 := mini(c0 + CHUNK, n - 1)
		_job(c0, c1, _build_track.bind(c0, c1))
		_job(c0, c1, _build_lineside.bind(c0, c1))
	for sp: Array in spans:
		if int(sp[0]) == 1:
			_job(int(sp[1]) - MOUTH, int(sp[2]) + MOUTH, _build_tunnel.bind(int(sp[1]), int(sp[2])))
		else:
			_job(int(sp[1]), int(sp[2]), _build_bridge.bind(int(sp[1]), int(sp[2])))
	for w: Array in road._head["rail"].get("wires", []):
		for c0 in range(int(w[0]), int(w[1]), WIRE_CHUNK):
			var c1 := mini(c0 + WIRE_CHUNK, int(w[1]))
			_job(c0, c1, _build_wires.bind(c0, c1, c1 == int(w[1])))
	_build_overs()
	_stations_later.clear()
	for k in stations.size():
		_stations_later.append(k)
	_place_signals()
	_build_signals_multimesh()
	_build_passer()
	# Where the train begins (hillroad.gd setup(): the first station, or the last going south).
	var e := ends()
	build_near(e.y if str(road.params.get("direction", "north")) == "south" else e.x)


func _open(i: int) -> bool:
	return kind_at(i) == 0


## Whether a lineside wall stands at a point: in the open, away from platforms, mouths, road bridges & level crossings.
func _walled(i: int) -> bool:
	for d: int in [-MOUTH - 1, 0, MOUTH + 1]:
		if not _open(i + d):
			return false
	for st: Array in stations:
		if i >= int(st[3]) - 3 and i <= int(st[4]) + 3:
			return false
	for o: Array in over:
		if absi(i - int(o[0])) <= 2:
			return false
	for ci: int in _crossings:
		if absi(i - ci) <= 2:
			return false
	return true


func _build_track(c0: int, c1: int) -> void:
	var ox := float(road._px[c0])
	var oz := float(road._pz[c0])
	var step: float = road._step
	var lo := minf(other * APART, 0.0)
	var hi := maxf(other * APART, 0.0)
	var c := centre()
	var s := Surf.new()
	var walls := Surf.new()
	var land := Surf.new()
	var prev: Array = []
	var prev_rails: Array = []
	var prev_side: Array = []
	var prev_extra := PackedFloat32Array()
	var have_sides: bool = sides.size() >= int(road._n) * 8
	for i in range(c0, c1 + 1):
		var open := _open(i)
		var wl := wide(i, -1.0)
		var wr := wide(i, 1.0)
		var offs := [-9.3 - wl, -9.3 - wl, lo - BALLAST - 0.9, lo - BALLAST, hi + BALLAST, hi + BALLAST + 0.9, 9.3 + wr, 9.3 + wr]
		var ys := [-0.62, -0.62, -0.6, -0.2, -0.2, -0.6, -0.62, -0.62]
		if not open:
			# In a bore or on a deck: the bed from wall to wall, no more.
			offs = [c - BORE - wl, c - BORE - wl, c - BORE - wl, lo - BALLAST, hi + BALLAST, c + BORE + wr, c + BORE + wr, c + BORE + wr]
			ys = [-0.45, -0.45, -0.45, -0.2, -0.2, -0.45, -0.45, -0.45]
		var row: Array = []
		for r in 8:
			row.append(_pt(float(i), offs[r], ys[r], ox, oz))
		# The cutting's side or the bank's, each side: from the formation's edge out to the land.
		var side: Array = []
		if have_sides and open and not is_nan(sides[i * 8]):
			var rail_y := float(road._py[i])
			for sd: float in [-1.0, 1.0]:
				var w := wide(i, sd)
				var col: Array = [_pt(float(i), sd * (9.3 + w), -0.62, ox, oz)]
				for k in 4:
					col.append(_pt(float(i), sd * (SIDE_AT[k] + w), sides[i * 8 + (0 if sd < 0.0 else 4) + k] - rail_y, ox, oz))
				side.append(col)
		if not prev_side.is_empty() and not side.is_empty():
			for e in 2:
				var a: Array = prev_side[e]
				var b: Array = side[e]
				for k in 4:
					_land_quad(land, a[k], b[k], b[k + 1], a[k + 1], ox, oz)
		prev_side = side
		var rails: Array = []
		for tc: float in own_tracks():
			for sd: float in [-1.0, 1.0]:
				var x := tc + sd * GAUGE * 0.5
				rails.append([_pt(float(i), x - 0.05, -0.17, ox, oz), _pt(float(i), x - 0.035, 0.0, ox, oz),
						_pt(float(i), x + 0.035, 0.0, ox, oz), _pt(float(i), x + 0.05, -0.17, ox, oz)])
		var extra := tracks_at(i)
		if not prev.is_empty():
			var v0 := (i - 1) * step
			var v1 := i * step
			var lit := (day[i - 1] + day[i]) * 0.5
			# The other tracks: each from where it was at the point before.
			for off: float in extra:
				for was: float in prev_extra:
					if absf(was - off) < 1.3:
						_extra_track(s, i - 1, was, i, off, v0, v1, lit, ox, oz)
						extra_track_m += step
						break
			var p_offs: Array = prev[1]
			var p_row: Array = prev[0]
			for r in 7:
				var code := C_BALLAST if (r >= 2 and r <= 4) else C_CESS
				if p_row[r].distance_squared_to(p_row[r + 1]) < 1e-6 and row[r].distance_squared_to(row[r + 1]) < 1e-6:
					continue
				s.quad(p_row[r], row[r], row[r + 1], p_row[r + 1], Vector2(p_offs[r], v0), Vector2(offs[r], v1),
						Vector2(offs[r + 1], v1), Vector2(p_offs[r + 1], v0), code, lit)
			for k in rails.size():
				var a: Array = prev_rails[k]
				var b: Array = rails[k]
				for f in 3:
					s.quad(a[f], b[f], b[f + 1], a[f + 1], Vector2(0, v0), Vector2(0, v1), Vector2(1, v1), Vector2(1, v0),
							C_RAIL if f == 1 else C_RAIL_SIDE, lit)
			# A dry-stone wall each side, at the formation's edge.
			if lineside_walls and _walled(i) and _walled(i - 1):
				for sd: float in [-1.0, 1.0]:
					# No wall between the line and the sea beside it.
					if float(road._sea) > -500.0:
						var out := _pt(float(i), sd * (45.0 + wide(i, sd)), 0.0, 0.0, 0.0)
						if float(road.ground(out.x, out.z)) < float(road._sea) + 0.2:
							continue
					var a0 := _pt(float(i - 1), sd * (8.7 + wide(i - 1, sd)), -0.8, ox, oz)
					var a1 := _pt(float(i), sd * (8.7 + wide(i, sd)), -0.8, ox, oz)
					var b0 := _pt(float(i - 1), sd * (9.1 + wide(i - 1, sd)), -0.8, ox, oz)
					var b1 := _pt(float(i), sd * (9.1 + wide(i, sd)), -0.8, ox, oz)
					# In a town a brick wall, higher: no dry stone there.
					if road.cover_at(a1.x + ox, a1.z + oz) == road.BUILT:
						var high := Vector3(0.0, 2.1, 0.0)
						s.quad(a0, a1, a1 + high, a0 + high, Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 2.1), Vector2(v0, 2.1), C_BRICK)
						s.quad(a0 + high, a1 + high, b1 + high, b0 + high, Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 0.4), Vector2(v0, 0.4), C_BRICK)
						s.quad(b0, b1, b1 + high, b0 + high, Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 2.1), Vector2(v0, 2.1), C_BRICK)
						continue
					var up := Vector3(0.0, 1.35, 0.0)
					walls.quad(a0, a1, a1 + up, a0 + up, Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), Vector2(v0, 1))
					walls.quad(a0 + up, a1 + up, b1 + up, b0 + up, Vector2(v0, 1), Vector2(v1, 1), Vector2(v1, 1), Vector2(v0, 1))
					walls.quad(b0, b1, b1 + up, b0 + up, Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), Vector2(v0, 1))
		prev = [row, offs]
		prev_rails = rails
		prev_extra = extra
	var mesh := Plan.new()
	triangles += s.commit(mesh, _mat_track)
	triangles += walls.commit(mesh, road._mat_wall)
	triangles += land.commit(mesh, road._mat_land)
	_add_mesh(mesh, ox, oz, "Track_%d" % c0, VIS_TRACK)


## A track besides our two, from the point i0 (`off0` metres right of ours) to i1 (`off1`): its ballast, a little
## proud of the cess, and its rails.
func _extra_track(s: Surf, i0: int, off0: float, i1: int, off1: float, v0: float, v1: float, lit: float, ox: float, oz: float) -> void:
	var across := [-BALLAST - 0.9, -BALLAST, BALLAST, BALLAST + 0.9]
	var high := [-0.6, -0.2, -0.2, -0.6]
	for r in 3:
		s.quad(_pt(float(i0), off0 + across[r], high[r], ox, oz), _pt(float(i1), off1 + across[r], high[r], ox, oz),
				_pt(float(i1), off1 + across[r + 1], high[r + 1], ox, oz), _pt(float(i0), off0 + across[r + 1], high[r + 1], ox, oz),
				Vector2(across[r], v0), Vector2(across[r], v1), Vector2(across[r + 1], v1), Vector2(across[r + 1], v0),
				C_BALLAST if r == 1 else C_CESS, lit)
	for sd: float in [-1.0, 1.0]:
		var x := sd * GAUGE * 0.5
		var a := [_pt(float(i0), off0 + x - 0.05, -0.17, ox, oz), _pt(float(i0), off0 + x - 0.035, 0.0, ox, oz),
				_pt(float(i0), off0 + x + 0.035, 0.0, ox, oz), _pt(float(i0), off0 + x + 0.05, -0.17, ox, oz)]
		var b := [_pt(float(i1), off1 + x - 0.05, -0.17, ox, oz), _pt(float(i1), off1 + x - 0.035, 0.0, ox, oz),
				_pt(float(i1), off1 + x + 0.035, 0.0, ox, oz), _pt(float(i1), off1 + x + 0.05, -0.17, ox, oz)]
		for f in 3:
			s.quad(a[f], b[f], b[f + 1], a[f + 1], Vector2(0, v0), Vector2(0, v1), Vector2(1, v1), Vector2(1, v0),
					C_RAIL if f == 1 else C_RAIL_SIDE, lit)


## A piece of the land's own surface (its material: the land's colour by its place, seen from above).
func _land_quad(s: Surf, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ox: float, oz: float) -> void:
	# The land's material shows a face wound clockwise from above.
	if (b - a).cross(c - a).y > 0.0:
		var t := b
		b = d
		d = t
	s.quad(a, b, c, d, road._uv(a.x + ox, a.z + oz), road._uv(b.x + ox, b.z + oz), road._uv(c.x + ox, c.z + oz),
			road._uv(d.x + ox, d.z + oz))


## An arch's outline about the tracks' middle: up the left wall, over, down the right. [x from the middle, y].
func _arch(half: float, spring: float, crown: float, foot: float) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(-half, foot), Vector2(-half, spring)])
	for k in range(1, ARCH_STEPS):
		var a := PI - k * PI / ARCH_STEPS
		out.append(Vector2(half * cos(a), spring + (crown - spring) * sin(a)))
	out.append(Vector2(half, spring))
	out.append(Vector2(half, foot))
	return out


## A wall across the line with an arch through it: the arch `arch` in a face `out_half` wide either side of the
## middle, from `bot` to `top`.
func _arch_face(s: Surf, f: float, arch: PackedVector2Array, out_half: float, top: float, bot: float, ox: float, oz: float) -> void:
	var c := centre()
	var outer := PackedVector2Array()
	var spring := arch[1].y
	for k in arch.size():
		var p := arch[k]
		if k == 0:
			outer.append(Vector2(-out_half, bot))
		elif k == arch.size() - 1:
			outer.append(Vector2(out_half, bot))
		elif k == 1:
			outer.append(Vector2(-out_half, spring))
		elif k == arch.size() - 2:
			outer.append(Vector2(out_half, spring))
		else:
			# Out from the arch's springing line through the point, to the face's edge.
			var d := (p - Vector2(0.0, spring)).normalized()
			var t := minf(out_half / maxf(absf(d.x), 1e-4), (top - spring) / maxf(d.y, 1e-4))
			outer.append(Vector2(0.0, spring) + d * t)
	for k in arch.size() - 1:
		var a := arch[k]
		var b := arch[k + 1]
		var oa := outer[k]
		var ob := outer[k + 1]
		s.quad(_pt(f, c + a.x, a.y, ox, oz), _pt(f, c + b.x, b.y, ox, oz), _pt(f, c + ob.x, ob.y, ox, oz),
				_pt(f, c + oa.x, oa.y, ox, oz), Vector2(a.x, (a.y - bot) / STONE), Vector2(b.x, (b.y - bot) / STONE),
				Vector2(ob.x, (ob.y - bot) / STONE), Vector2(oa.x, (oa.y - bot) / STONE))
	# The corners over the arch's haunches, up to the top.
	for sd: float in [-1.0, 1.0]:
		s.quad(_pt(f, c + sd * out_half, spring, ox, oz), _pt(f, c + sd * out_half, top, ox, oz),
				_pt(f, c, top, ox, oz), _pt(f, c, top, ox, oz), Vector2(sd * out_half, (spring - bot) / STONE),
				Vector2(sd * out_half, (top - bot) / STONE), Vector2(0, (top - bot) / STONE), Vector2(0, (top - bot) / STONE))


## An arch swept along the line from the point a to b (its inside): `light` gives the daylight at a point.
func _barrel(s: Surf, a: float, b: float, arch: PackedVector2Array, ox: float, oz: float, light: Callable) -> void:
	var c := centre()
	var step: float = road._step
	var around := PackedFloat32Array([0.0])
	for k in range(1, arch.size()):
		around.append(around[k - 1] + arch[k].distance_to(arch[k - 1]))
	var f := a
	while f < b - 1e-4:
		var g := minf(f + 1.0, b)
		var l0: float = light.call(f)
		var l1: float = light.call(g)
		for k in arch.size() - 1:
			var p := arch[k]
			var q := arch[k + 1]
			s.quad(_pt(f, c + p.x, p.y, ox, oz), _pt(g, c + p.x, p.y, ox, oz), _pt(g, c + q.x, q.y, ox, oz),
					_pt(f, c + q.x, q.y, ox, oz), Vector2(around[k], f * step), Vector2(around[k], g * step),
					Vector2(around[k + 1], g * step), Vector2(around[k + 1], f * step), 0.0, (l0 + l1) * 0.5)
		f = g


func _build_tunnel(i0: int, i1: int) -> void:
	var n: int = road._n
	var a := maxi(i0 - MOUTH, 1)
	var b := mini(i1 + MOUTH, n - 2)
	var arch := _arch(BORE, SPRING, CROWN, -0.6)
	var c := centre()
	var step: float = road._step
	var light := func(f: float) -> float:
		return day[clampi(int(roundf(f)), 0, day.size() - 1)]
	for c0 in range(a, b, CHUNK):
		var c1 := mini(c0 + CHUNK, b)
		var ox := float(road._px[c0])
		var oz := float(road._pz[c0])
		var bore := Surf.new()
		_barrel(bore, float(c0), float(c1), arch, ox, oz, light)
		var mesh := Plan.new()
		triangles += bore.commit(mesh, _mat_tunnel)
		var stone := Surf.new()
		var earth := Surf.new()
		for e in 2:
			var at := a if e == 0 else b
			if at < c0 or at > c1 or (e == 1 and at == c0 and c0 != a):
				continue
			_arch_face(stone, float(at), arch, 14.0, 11.5, -1.6, ox, oz)
			# The hill's face over the mouth, back to the land.
			var back := float(at + 8) if e == 0 else float(at - 8)
			earth.quad(_pt(float(at), c - 14.0, 11.5, ox, oz), _pt(float(at), c + 14.0, 11.5, ox, oz),
					_pt(back, c + 14.0, 9.4, ox, oz), _pt(back, c - 14.0, 9.4, ox, oz), Vector2(-14, 0), Vector2(14, 0),
					Vector2(14, 40), Vector2(-14, 40), C_EARTH)
		triangles += stone.commit(mesh, _mat_stone)
		triangles += earth.commit(mesh, _mat_track)
		_add_mesh(mesh, ox, oz, "Tunnel_%d" % c0)


## A rectangular steel beam from `a` to `b` of half-width `half_w`, committed into `s`.
func _beam(s: Surf, a: Vector3, b: Vector3, half_w: float, code: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 1e-4:
		return
	var dir := d / length
	var ref := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var u := dir.cross(ref).normalized() * half_w
	var v := u.cross(dir).normalized() * half_w
	var corners: Array[Vector3] = [-u - v, u - v, u + v, -u + v]
	for k in 4:
		var c0 := corners[k]
		var c1 := corners[(k + 1) % 4]
		s.quad(a + c0, b + c0, b + c1, a + c1, Vector2(0.0, 0.0), Vector2(length, 0.0),
				Vector2(length, half_w * 2.0), Vector2(0.0, half_w * 2.0), code)


## Major river / estuary steel girder & open Warren truss bridge: riveted plate-girder sides, downward-normal deck
## underside, open Warren truss main spans (full span on high river crossings, central navigation span or pony truss
## on estuary bridges), overhead portal cross-bracing clear of trains/wires, and braced steel trestle piers.
func _build_steel_bridge(i0: int, i1: int, high_truss: bool) -> void:
	var n: int = road._n
	var step: float = road._step
	var c := centre()
	var a := maxi(i0 - 1, 1)
	var b := mini(i1 + 1, n - 2)
	var ox := float(road._px[a])
	var oz := float(road._pz[a])
	var face := BORE + 0.45
	var length := (i1 - i0) * step
	var has_sea := float(road._sea) > -500.0
	var s := Surf.new()
	s.more = M_DETAIL
	# Deck underside (downward normal!) and riveted lower plate-girder side beams.
	for i in range(a, b):
		var v0 := i * step
		var v1 := (i + 1) * step
		var f0 := float(i)
		var f1 := float(i + 1)
		var l0 := c - (face + wide(i, -1.0))
		var l1 := c - (face + wide(i + 1, -1.0))
		var r0 := c + (face + wide(i, 1.0))
		var r1 := c + (face + wide(i + 1, 1.0))
		var w0 := r0 - l0
		var w1 := r1 - l1
		# Deck underside: (b - a) x (d - a) = F x R = -UP, preserved by keep_down = true.
		s.quad(_pt(f0, l0, -1.35, ox, oz), _pt(f1, l1, -1.35, ox, oz), _pt(f1, r1, -1.35, ox, oz), _pt(f0, r0, -1.35, ox, oz),
				Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, w1), Vector2(v0, w0), C_METAL, 1.0, true)
		for sd: float in [-1.0, 1.0]:
			var in0 := c + sd * (BORE + wide(i, sd))
			var in1 := c + sd * (BORE + wide(i + 1, sd))
			var out0 := in0 + sd * 0.45
			var out1 := in1 + sd * 0.45
			var top_g := 1.35
			# Inner web, top flange, outer web down to -1.35 m.
			s.quad(_pt(f0, in0, -0.45, ox, oz), _pt(f1, in1, -0.45, ox, oz), _pt(f1, in1, top_g, ox, oz), _pt(f0, in0, top_g, ox, oz),
					Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, top_g + 0.45), Vector2(v0, top_g + 0.45), C_METAL)
			s.quad(_pt(f0, in0, top_g, ox, oz), _pt(f1, in1, top_g, ox, oz), _pt(f1, out1, top_g, ox, oz), _pt(f0, out0, top_g, ox, oz),
					Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, 0.45), Vector2(v0, 0.45), C_METAL)
			s.quad(_pt(f0, out0, -1.35, ox, oz), _pt(f1, out1, -1.35, ox, oz), _pt(f1, out1, top_g, ox, oz), _pt(f0, out0, top_g, ox, oz),
					Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, top_g + 1.35), Vector2(v0, top_g + 1.35), C_METAL)
			# Vertical web stiffener rib every 10 m (2 points).
			if (i - i0) % 2 == 0 and i >= i0 and i <= i1:
				var p_rib := _pt(f0, out0 + sd * 0.08, 0.0, ox, oz)
				var along := (_pt(f0 + 0.2, out0, 0.0, ox, oz) - _pt(f0, out0, 0.0, ox, oz)).normalized()
				var across := Vector3(-along.z, 0.0, along.x)
				s.box(p_rib, along * 0.09, Vector3(0.0, 1.32, 0.0), across * 0.09, C_METAL)
	# Open Warren truss side frames (full length on high river crossings; central channel span or pony truss on estuaries).
	var wired_here := _wired((i0 + i1) / 2)
	var t0 := i0
	var t1 := i1
	var truss_h := (7.0 if wired_here else 5.4) if high_truss else ((6.9 if wired_here else 5.1) if length >= 200.0 else 3.2)
	if not high_truss and length >= 200.0:
		t0 = i0 + int((i1 - i0) * 0.35)
		t1 = i0 + int((i1 - i0) * 0.65)
	elif not high_truss:
		t0 = mini(i0 + 2, i1)
		t1 = maxi(i1 - 2, t0)
	var panel := 2
	if t1 - t0 >= panel:
		# Snap span length to an even number of panels.
		t1 = t0 + ((t1 - t0) / panel) * panel
		var chord_r := 0.22 if high_truss else 0.17
		var strut_r := 0.14 if high_truss else 0.11
		var p := t0
		while p < t1:
			var fp0 := float(p)
			var fpm := float(p) + panel * 0.5
			var fp1 := float(p + panel)
			for sd: float in [-1.0, 1.0]:
				var x0 := c + sd * (BORE + 0.22 + wide(p, sd))
				var xm := c + sd * (BORE + 0.22 + wide_at(fpm, sd))
				var x1 := c + sd * (BORE + 0.22 + wide(p + panel, sd))
				var bot0 := _pt(fp0, x0, 1.25, ox, oz)
				var topm := _pt(fpm, xm, truss_h, ox, oz)
				var bot1 := _pt(fp1, x1, 1.25, ox, oz)
				var top0 := _pt(fp0, x0, truss_h, ox, oz)
				var top1 := _pt(fp1, x1, truss_h, ox, oz)
				# Top chord & Warren V-diagonals.
				_beam(s, top0, top1, chord_r, C_METAL)
				_beam(s, bot0, topm, strut_r, C_METAL)
				_beam(s, topm, bot1, strut_r, C_METAL)
				# Vertical end posts and intermediate pier posts.
				if p == t0 or (high_truss and (p - t0) % 8 == 0):
					_beam(s, bot0, top0, chord_r, C_METAL)
				if p + panel == t1:
					_beam(s, bot1, top1, chord_r, C_METAL)
			# Overhead portal cross-bracing between top chords (clear of trains and OHLE wires).
			if truss_h >= 5.0 and ((p - t0) % (panel * 2) == 0 or p + panel == t1):
				var fx := fp1 if p + panel == t1 else fp0
				var lx := c - (BORE + 0.22 + wide_at(fx, -1.0))
				var rx := c + (BORE + 0.22 + wide_at(fx, 1.0))
				_beam(s, _pt(fx, lx, truss_h, ox, oz), _pt(fx, rx, truss_h, ox, oz), 0.16, C_METAL)
			p += panel
	# Braced steel trestle piers down into the riverbed / ground.
	var pier_step := 8 if high_truss else 4
	var first_pier := i0 + maxi(pier_step / 2, 2)
	for pi in range(first_pier, i1 - 1, pier_step):
		var fp := float(pi)
		var g_y := minf(_ground_rel(fp, c), -1.8) - 2.0
		if has_sea:
			g_y = minf(g_y, float(road._sea) - float(road._py[pi]) - 2.5)
		var top_y := -1.35
		var pier_h := top_y - g_y
		if pier_h < 0.8:
			continue
		var lx := c - (face - 0.6 + wide(pi, -1.0))
		var rx := c + (face - 0.6 + wide(pi, 1.0))
		var cols: Array[float] = [lx, rx]
		if rx - lx > 14.0:
			cols.append((lx + rx) * 0.5)
		var along := (_pt(fp + 0.2, c, 0.0, ox, oz) - _pt(fp, c, 0.0, ox, oz)).normalized()
		var across := Vector3(-along.z, 0.0, along.x)
		var leg_r := 0.48 if high_truss else 0.34
		for cx: float in cols:
			s.box(_pt(fp, cx, (g_y + top_y) * 0.5, ox, oz), along * leg_r, Vector3(0.0, pier_h * 0.5, 0.0), across * leg_r, C_METAL)
		# Horizontal transom cap under deck.
		_beam(s, _pt(fp, lx - 0.5, top_y - 0.25, ox, oz), _pt(fp, rx + 0.5, top_y - 0.25, ox, oz), 0.28, C_METAL)
		# Diagonal cross-bracing between pier legs when tall enough.
		if pier_h > 4.0:
			var bays := clampi(int(roundf(pier_h / 9.0)), 1, 4)
			for bj in bays:
				var y0 := lerpf(g_y + 1.0, top_y - 0.4, float(bj) / bays)
				var y1 := lerpf(g_y + 1.0, top_y - 0.4, float(bj + 1) / bays)
				_beam(s, _pt(fp, lx, y0, ox, oz), _pt(fp, rx, y1, ox, oz), 0.14, C_METAL)
				_beam(s, _pt(fp, rx, y0, ox, oz), _pt(fp, lx, y1, ox, oz), 0.14, C_METAL)
				_beam(s, _pt(fp, lx, y0, ox, oz), _pt(fp, rx, y0, ox, oz), 0.16, C_METAL)
	s.more = 0.0
	var mesh := Plan.new()
	triangles += s.commit(mesh, _mat_track)
	_add_mesh(mesh, ox, oz, "Bridge_%d" % i0)


func _build_bridge(i0: int, i1: int) -> void:
	var n: int = road._n
	var step: float = road._step
	var c := centre()
	var length := (i1 - i0) * step
	var deep := 0.0
	var min_deck := INF
	var min_ground := INF
	var max_wide := 0.0
	for i in range(i0, i1 + 1):
		var gr := _ground_rel(float(i), c)
		deep = maxf(deep, -gr)
		var y_here := float(road._py[i])
		min_deck = minf(min_deck, y_here)
		min_ground = minf(min_ground, y_here + gr)
		max_wide = maxf(max_wide, maxf(wide(i, -1.0), wide(i, 1.0)))
	var has_sea := float(road._sea) > -500.0
	var over_water := has_sea and (min_deck - float(road._sea) <= 15.0)
	var steel_estuary := length >= 100.0 and over_water
	var steel_high := length >= 220.0 and deep >= 22.0 and has_sea and (min_ground <= float(road._sea) + 3.0) and max_wide >= 6.0
	if steel_estuary or steel_high:
		_build_steel_bridge(i0, i1, steel_high)
		return
	var a := maxi(i0 - 1, 1)
	var b := mini(i1 + 1, n - 2)
	var ox := float(road._px[a])
	var oz := float(road._pz[a])
	var s := Surf.new()
	# The parapets: the face to the track, the cap, the face outward down to the deck's foot.
	for i in range(a, b):
		var v0 := i * step
		var v1 := (i + 1) * step
		for sd: float in [-1.0, 1.0]:
			var in0 := c + sd * (BORE + wide(i, sd))
			var in1 := c + sd * (BORE + wide(i + 1, sd))
			var out0 := in0 + sd * 0.45
			var out1 := in1 + sd * 0.45
			var f0 := float(i)
			var f1 := float(i + 1)
			s.quad(_pt(f0, in0, -0.45, ox, oz), _pt(f1, in1, -0.45, ox, oz), _pt(f1, in1, 1.1, ox, oz), _pt(f0, in0, 1.1, ox, oz),
					Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, 1.55 / STONE), Vector2(v0, 1.55 / STONE))
			s.quad(_pt(f0, in0, 1.1, ox, oz), _pt(f1, in1, 1.1, ox, oz), _pt(f1, out1, 1.1, ox, oz), _pt(f0, out0, 1.1, ox, oz),
					Vector2(v0, 1.0), Vector2(v1, 1.0), Vector2(v1, 1.0), Vector2(v0, 1.0))
			s.quad(_pt(f0, out0, -1.7, ox, oz), _pt(f1, out1, -1.7, ox, oz), _pt(f1, out1, 1.1, ox, oz), _pt(f0, out0, 1.1, ox, oz),
					Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, 2.8 / STONE), Vector2(v0, 2.8 / STONE))
	var face := BORE + 0.45
	if length >= 40.0 and deep >= 6.0:
		# A classic stone/brick masonry viaduct: piers and round arches of about 14 m.
		var count := maxi(int(roundf(length / 14.0)), 1)
		var span := float(i1 - i0) / count
		var pier := 1.1 / step
		var radius := (span - 2.0 * pier) * 0.5 * step
		var spring := -1.7 - 0.5 - radius
		for j in count:
			var f0 := i0 + j * span
			var f1 := f0 + span
			var mid := (f0 + f1) * 0.5
			var g0 := minf(_ground_rel(f0, c), spring) - 1.5
			var g1 := minf(_ground_rel(f1, c), spring) - 1.5
			# This arch's faces stand at the deck's width at its middle.
			var face_l := face + wide_at(mid, -1.0)
			var face_r := face + wide_at(mid, 1.0)
			for sd: float in [-1.0, 1.0]:
				var x := c + sd * (face_l if sd < 0.0 else face_r)
				# The piers' halves either end of this arch, from the deck to the ground.
				s.quad(_pt(f0, x, g0, ox, oz), _pt(f0 + pier, x, g0, ox, oz), _pt(f0 + pier, x, -1.7, ox, oz), _pt(f0, x, -1.7, ox, oz),
						Vector2(f0 * step, g0 / STONE), Vector2((f0 + pier) * step, g0 / STONE), Vector2((f0 + pier) * step, 0.0), Vector2(f0 * step, 0.0))
				s.quad(_pt(f1 - pier, x, g1, ox, oz), _pt(f1, x, g1, ox, oz), _pt(f1, x, -1.7, ox, oz), _pt(f1 - pier, x, -1.7, ox, oz),
						Vector2((f1 - pier) * step, g1 / STONE), Vector2(f1 * step, g1 / STONE), Vector2(f1 * step, 0.0), Vector2((f1 - pier) * step, 0.0))
				# The spandrel over the arch.
				for m in ARCH_STEPS:
					var u0 := -1.0 + 2.0 * m / ARCH_STEPS
					var u1 := -1.0 + 2.0 * (m + 1) / ARCH_STEPS
					var y0 := spring + radius * sqrt(maxf(1.0 - u0 * u0, 0.0))
					var y1 := spring + radius * sqrt(maxf(1.0 - u1 * u1, 0.0))
					var fa := mid + u0 * radius / step
					var fb := mid + u1 * radius / step
					s.quad(_pt(fa, x, y0, ox, oz), _pt(fb, x, y1, ox, oz), _pt(fb, x, -1.7, ox, oz), _pt(fa, x, -1.7, ox, oz),
							Vector2(fa * step, y0 / STONE), Vector2(fb * step, y1 / STONE), Vector2(fb * step, 0.0), Vector2(fa * step, 0.0))
			# Under the arch (soffit normals preserved pointing downward into the arch, UV.y <= 0 so snow never caps it).
			var w_span := face_l + face_r
			for m in ARCH_STEPS:
				var u0 := -1.0 + 2.0 * m / ARCH_STEPS
				var u1 := -1.0 + 2.0 * (m + 1) / ARCH_STEPS
				var y0 := spring + radius * sqrt(maxf(1.0 - u0 * u0, 0.0))
				var y1 := spring + radius * sqrt(maxf(1.0 - u1 * u1, 0.0))
				var fa := mid + u0 * radius / step
				var fb := mid + u1 * radius / step
				var arc0 := (float(m) / ARCH_STEPS) * PI * radius
				var arc1 := (float(m + 1) / ARCH_STEPS) * PI * radius
				s.quad(_pt(fa, c - face_l, y0, ox, oz), _pt(fb, c - face_l, y1, ox, oz), _pt(fb, c + face_r, y1, ox, oz), _pt(fa, c + face_r, y0, ox, oz),
						Vector2(arc0, -w_span / STONE), Vector2(arc1, -w_span / STONE), Vector2(arc1, 0.0),
						Vector2(arc0, 0.0), 0.0, 1.0, true)
			for e: Array in [[f0 + pier, g0], [f1 - pier, g1]]:
				var fp: float = e[0]
				var gp: float = e[1]
				s.quad(_pt(fp, c - face_l, gp, ox, oz), _pt(fp, c + face_r, gp, ox, oz), _pt(fp, c + face_r, spring, ox, oz), _pt(fp, c - face_l, spring, ox, oz),
						Vector2(0.0, gp / STONE), Vector2(face_l + face_r, gp / STONE), Vector2(face_l + face_r, spring / STONE), Vector2(0.0, spring / STONE))
	else:
		# A short bridge: a wall down to the ground either side, plus a downward-facing deck underside.
		for i in range(i0, i1):
			var fl := c - (face + wide(i, -1.0))
			var fl1 := c - (face + wide(i + 1, -1.0))
			var fr := c + (face + wide(i, 1.0))
			var fr1 := c + (face + wide(i + 1, 1.0))
			s.quad(_pt(float(i), fl, -1.7, ox, oz), _pt(float(i + 1), fl1, -1.7, ox, oz),
					_pt(float(i + 1), fr1, -1.7, ox, oz), _pt(float(i), fr, -1.7, ox, oz),
					Vector2(i * step, -(fr - fl) / STONE), Vector2((i + 1) * step, -(fr1 - fl1) / STONE),
					Vector2((i + 1) * step, 0.0), Vector2(i * step, 0.0), 0.0, 1.0, true)
			for sd: float in [-1.0, 1.0]:
				var x := c + sd * (face + wide(i, sd))
				var xb := c + sd * (face + wide(i + 1, sd))
				var g0 := minf(_ground_rel(float(i), x), -1.7) - 1.0
				var g1 := minf(_ground_rel(float(i + 1), xb), -1.7) - 1.0
				s.quad(_pt(float(i), x, g0, ox, oz), _pt(float(i + 1), xb, g1, ox, oz), _pt(float(i + 1), xb, -1.7, ox, oz),
						_pt(float(i), x, -1.7, ox, oz), Vector2(i * step, g0 / STONE), Vector2((i + 1) * step, g1 / STONE),
						Vector2((i + 1) * step, 0.0), Vector2(i * step, 0.0))
	var mesh := Plan.new()
	var mid_p := _pt(float((i0 + i1) / 2), 0.0, 0.0, 0.0, 0.0)
	triangles += s.commit(mesh, _mat_brick if road.cover_at(mid_p.x, mid_p.z) == road.BUILT else _mat_stone)
	_add_mesh(mesh, ox, oz, "Bridge_%d" % i0)


## Where the signals stand, for a train each way along our track: one 250 m before each station, one at each
## platform's far end, one 80 m before each tunnel, and between those one every mile or so. Each is
## [point, way (1 with the points, -1 against), what it shows (1 green, 2 yellow)]: yellow is the last before the
## end of the line.
func _place_signals() -> void:
	signal_list = []
	var step: float = road._step
	var e := ends()
	for way: float in [1.0, -1.0]:
		var at: Array[float] = []
		var last := stations.size() - 1
		for k in stations.size():
			var st: Array = stations[k]
			var near := float(int(st[3]) if way > 0.0 else int(st[4])) * step
			var far := float(int(st[4]) if way > 0.0 else int(st[3])) * step
			at.append(near - way * 250.0)
			if not ((k == last and way > 0.0) or (k == 0 and way < 0.0)):
				at.append(far + way * 12.0)
		for sp: Array in spans:
			if int(sp[0]) == 1:
				at.append(float(int(sp[1]) if way > 0.0 else int(sp[2])) * step - way * 80.0)
		at.sort()
		var all: Array[float] = []
		for j in at.size():
			all.append(at[j])
			if j + 1 < at.size() and at[j + 1] - at[j] > 2400.0:
				var parts := int(ceilf((at[j + 1] - at[j]) / 1700.0))
				for q in range(1, parts):
					all.append(lerpf(at[j], at[j + 1], float(q) / parts))
		var home := (float(int(stations[last][3])) * step - 250.0) if way > 0.0 else (float(int(stations[0][4])) * step + 250.0)
		for m: float in all:
			if m < e.x - 300.0 or m > e.y + 300.0 or m < 20.0 or m > road._length - 20.0:
				continue
			var i := int(m / step)
			if not _lineside_clear(i):
				continue
			signal_list.append([m / step, way, 2 if (not stations.is_empty() and absf(m - home) < 1.0) else 1])
	signals = signal_list.size()


## Builds the single shared `SignalAspects` MultiMeshInstance3D (1 draw call) for all dynamic colour-light signal faces.
func _build_signals_multimesh() -> void:
	if signal_list.is_empty():
		return
	var mid_i := int(road._n) / 2
	var ox := float(road._px[mid_i])
	var oz := float(road._pz[mid_i])
	var quad_mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.19, -0.57, 0.0), Vector3(0.19, -0.57, 0.0),
		Vector3(0.19, 0.57, 0.0), Vector3(-0.19, 0.57, 0.0),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 3), Vector2(0, 3)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	quad_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	quad_mesh.surface_set_material(0, _mat_track)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad_mesh
	mm.instance_count = signal_list.size()
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var side := -other
	_sig_aspects.resize(signal_list.size())
	for idx in signal_list.size():
		var sg: Array = signal_list[idx]
		var f: float = sg[0]
		var way: float = sg[1]
		var x := side * (2.55 + wide(int(f), side))
		var foot := _pt(f, x, -0.3, ox, oz)
		var along := (_pt(f + 0.2, x, -0.3, ox, oz) - foot).normalized()
		var face := (-along * way).normalized()
		var bx := Vector3.UP.cross(face)
		bx = bx.normalized() if bx.length_squared() > 1e-8 else Vector3.RIGHT
		var c := foot + Vector3(0.0, 4.95, 0.0) + face * 0.155
		mm.set_instance_transform(idx, Transform3D(Basis(bx, Vector3.UP, face), c))
		var aspect := int(sg[2])
		_sig_aspects[idx] = aspect
		mm.set_instance_color(idx, Color(C_METAL / 10.0, 1.0, float(aspect) / 10.0, 1.0))
		lo = lo.min(c)
		hi = hi.max(c)
	mm.custom_aabb = AABB(lo, hi - lo).grow(2.0)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SignalAspects"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.add_to_group("env_outside")
	road._world.add_child(mmi)
	mmi.position = Vector3(ox - road._rebase_x, 0.0, oz - road._rebase_z)
	road._chunks.append([mmi, ox, oz])
	triangles += signal_list.size() * 2
	_sig_mm = mm
	_sig_dir = 0.0


## Updates dynamic colour-light signal aspects based on the train's current position and direction:
## ahead = green, switching to amber within 1500 m of a calling stop or red beyond a terminus;
## behind = red for 2500 m after the train passes, resetting cleanly on terminus turnaround.
func _update_signals(s: float, dir: float) -> void:
	if _sig_mm == null or signal_list.is_empty():
		return
	var step: float = road._step
	var e := ends()
	var nk := next_station(s, dir)
	var next_stop_s := float(int(stations[nk][1])) * step if nk >= 0 else -1e9
	var force := not is_equal_approx(_sig_dir, dir)
	_sig_dir = dir
	for idx in signal_list.size():
		var sg: Array = signal_list[idx]
		var sig_s := float(sg[0]) * step
		var sig_way := float(sg[1])
		var want := int(sg[2])
		if sig_way * dir > 0.0:
			var ahead := (sig_s - s) * dir
			if ahead < 0.0 and ahead > -2500.0:
				# Train has just passed this signal: protect the block behind with red.
				want = 3
			elif ahead >= 0.0:
				var past_end := (dir > 0.0 and sig_s > e.y - 20.0) or (dir < 0.0 and sig_s < e.x + 20.0)
				if past_end:
					want = 3
				elif nk >= 0:
					var to_stop := (next_stop_s - sig_s) * dir
					want = 2 if (to_stop > -20.0 and to_stop <= 1500.0) else 1
				else:
					want = 1
			else:
				want = 1
		if force or int(_sig_aspects[idx]) != want:
			_sig_aspects[idx] = want
			_sig_mm.set_instance_color(idx, Color(C_METAL / 10.0, 1.0, float(want) / 10.0, 1.0))


## Whether a post can stand beside the line at a point: in the open and not at a platform.
func _lineside_clear(i: int) -> bool:
	if not _open(i) or not _open(i + 1):
		return false
	for st: Array in stations:
		if i >= int(st[3]) - 1 and i <= int(st[4]) + 1:
			return false
	return true


## Builds a single OSM level crossing at point `ci` into `s`: flush timber/concrete deck planks across all tracks,
## ~14 m tarmac road stubs either side, lowered red-and-white striped half-barrier gates, and twin warning-light posts.
func _add_level_crossing(s: Surf, ci: int, ox: float, oz: float) -> void:
	var lo_t := minf(0.0, other * APART)
	var hi_t := maxf(0.0, other * APART)
	for off: float in tracks_at(ci):
		lo_t = minf(lo_t, off)
		hi_t = maxf(hi_t, off)
	var deck_l := lo_t - 1.65
	var deck_r := hi_t + 1.65
	var f0 := float(ci) - 0.55
	var f1 := float(ci) + 0.55
	var road_w := (f1 - f0) * float(road._step)
	# Flush timber/concrete deck planks across all tracks.
	s.more = M_DETAIL
	s.quad(_pt(f0, deck_l, -0.02, ox, oz), _pt(f1, deck_l, -0.02, ox, oz),
			_pt(f1, deck_r, -0.02, ox, oz), _pt(f0, deck_r, -0.02, ox, oz),
			Vector2(0.0, 0.0), Vector2(0.0, road_w), Vector2(deck_r - deck_l, road_w), Vector2(deck_r - deck_l, 0.0), C_TARMAC)
	# Sloped plank aprons down to ballast either side along track.
	s.quad(_pt(f0 - 0.18, deck_l, -0.22, ox, oz), _pt(f0, deck_l, -0.02, ox, oz),
			_pt(f0, deck_r, -0.02, ox, oz), _pt(f0 - 0.18, deck_r, -0.22, ox, oz),
			Vector2(0.0, 0.0), Vector2(0.0, 0.9), Vector2(deck_r - deck_l, 0.9), Vector2(deck_r - deck_l, 0.0), C_TARMAC)
	s.quad(_pt(f1, deck_l, -0.02, ox, oz), _pt(f1 + 0.18, deck_l, -0.22, ox, oz),
			_pt(f1 + 0.18, deck_r, -0.22, ox, oz), _pt(f1, deck_r, -0.02, ox, oz),
			Vector2(0.0, 0.0), Vector2(0.0, 0.9), Vector2(deck_r - deck_l, 0.9), Vector2(deck_r - deck_l, 0.0), C_TARMAC)
	s.more = 0.0
	var p_mid := _pt(float(ci), 0.0, 0.0, ox, oz)
	var along := (_pt(float(ci) + 0.2, 0.0, 0.0, ox, oz) - p_mid).normalized()
	var across := Vector3(-along.z, 0.0, along.x)
	# Both road approaches: ~14 m tarmac stub meeting the ground, red-and-white barrier, twin warning-light posts.
	for sd: float in [-1.0, 1.0]:
		var edge := deck_l if sd < 0.0 else deck_r
		var mid_off := edge + sd * 5.0
		var far_off := edge + sd * 14.0
		var y_mid := clampf(lerpf(-0.35, _ground_rel(float(ci), mid_off) + 0.06, 0.55), -1.6, 1.0)
		var y_far := clampf(_ground_rel(float(ci), far_off) + 0.05, -2.5, 2.0)
		s.quad(_pt(f0, edge, -0.03, ox, oz), _pt(f1, edge, -0.03, ox, oz),
				_pt(f1, mid_off, y_mid, ox, oz), _pt(f0, mid_off, y_mid, ox, oz),
				Vector2(0.0, 0.0), Vector2(road_w, 0.0), Vector2(road_w, 5.0), Vector2(0.0, 5.0), C_TARMAC)
		s.quad(_pt(f0, mid_off, y_mid, ox, oz), _pt(f1, mid_off, y_mid, ox, oz),
				_pt(f1, far_off, y_far, ox, oz), _pt(f0, far_off, y_far, ox, oz),
				Vector2(0.0, 5.0), Vector2(road_w, 5.0), Vector2(road_w, 14.0), Vector2(0.0, 14.0), C_TARMAC)
		# White painted stop line across road approach.
		var sl0 := edge + sd * 2.1
		var sl1 := edge + sd * 2.45
		var y_sl := lerpf(-0.02, y_mid, 0.44) + 0.02
		s.more = 5.0
		s.quad(_pt(f0 + 0.05, sl0, y_sl, ox, oz), _pt(f1 - 0.05, sl0, y_sl, ox, oz),
				_pt(f1 - 0.05, sl1, y_sl, ox, oz), _pt(f0 + 0.05, sl1, y_sl, ox, oz),
				Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), C_METAL)
		s.more = 0.0
		# Lowered red-and-white striped half-barrier gate across the road approach.
		var bar_off := edge + sd * 1.45
		var bar_base := _pt(f0 - 0.08, bar_off, -0.18, ox, oz)
		s.box(bar_base + Vector3(0.0, 0.62, 0.0), along * 0.14, Vector3(0.0, 0.62, 0.0), across * 0.14, C_METAL)
		var boom_start := _pt(f0 - 0.05, bar_off, 0.98, ox, oz)
		var boom_end := _pt(f1 + 0.02, bar_off, 0.98, ox, oz)
		var segs := 6
		for bi in segs:
			var b0 := boom_start.lerp(boom_end, float(bi) / segs)
			var b1 := boom_start.lerp(boom_end, float(bi + 1) / segs)
			var bmid := (b0 + b1) * 0.5
			var bhalf := b0.distance_to(b1) * 0.5
			s.more = M_RED_PAINT if bi % 2 == 0 else 5.0
			s.box(bmid, along * bhalf, Vector3(0.0, 0.055, 0.0), across * 0.035, C_PAINT if bi % 2 == 0 else C_METAL)
		s.more = 0.0
		# Twin warning-light posts (both sides of the road approach) with amber & twin red lenses.
		for pf: float in [f0 - 0.15, f1 + 0.15]:
			var wp := _pt(pf, edge + sd * 1.85, -0.22, ox, oz)
			s.box(wp + Vector3(0.0, 1.45, 0.0), along * 0.055, Vector3(0.0, 1.45, 0.0), across * 0.055, C_METAL)
			var board_c := wp + Vector3(0.0, 2.25, 0.0)
			s.box(board_c, along * 0.34, Vector3(0.0, 0.42, 0.0), across * 0.04, C_METAL)
			# Twin red warning lenses (top) + amber lens (bottom), visible from both road & train angles.
			s.more = M_LAMP_GLOW
			for lx: float in [-0.15, 0.15]:
				s.box(board_c + along * lx + Vector3(0.0, 0.16, 0.0), along * 0.075, Vector3(0.0, 0.075, 0.0), across * 0.06, C_BRICK)
			s.box(board_c + Vector3(0.0, -0.15, 0.0), along * 0.075, Vector3(0.0, 0.075, 0.0), across * 0.06, C_PLATFORM)
			# St Andrew's white cross above the warning head.
			s.more = 5.0
			var xc := wp + Vector3(0.0, 2.92, 0.0)
			_beam(s, xc - along * 0.28 - Vector3(0, 0.18, 0), xc + along * 0.28 + Vector3(0, 0.18, 0), 0.035, C_METAL)
			_beam(s, xc - along * 0.28 + Vector3(0, 0.18, 0), xc + along * 0.28 - Vector3(0, 0.18, 0), 0.035, C_METAL)
			s.more = 0.0
	crossings_count += 1


## The line's furniture from the point c0 to c1: signal posts/heads (their glowing faces live in `SignalAspects`),
## quarter-mile yellow mileposts, and baked OSM level crossings.
func _build_lineside(c0: int, c1: int) -> void:
	var ox := float(road._px[c0])
	var oz := float(road._pz[c0])
	var step: float = road._step
	var s := Surf.new()
	var side := -other
	for sg: Array in signal_list:
		var f: float = sg[0]
		if f < float(c0) or f >= float(c1):
			continue
		var way: float = sg[1]
		var x := side * (2.55 + wide(int(f), side))
		var foot := _pt(f, x, -0.3, ox, oz)
		var along := (_pt(f + 0.2, x, -0.3, ox, oz) - foot).normalized()
		var across := Vector3(-along.z, 0.0, along.x)
		# The face looks at the train that comes to it (dynamic glowing face rendered via SignalAspects MultiMesh).
		var face := -along * way
		s.box(foot + Vector3(0, 2.2, 0), along * 0.07, Vector3(0, 2.2, 0), across * 0.07, C_METAL)
		var head := foot + Vector3(0, 4.95, 0)
		s.box(head, along * 0.13, Vector3(0, 0.62, 0), across * 0.21, C_METAL)
		# A backboard a little wider, and a hood's lip over the face.
		s.box(head - face * 0.14, along * 0.01, Vector3(0, 0.74, 0), across * 0.33, C_METAL)
	var every := 402.336 / step
	for q in range(int(ceilf(float(c0) / every)), int(ceilf(float(c1) / every))):
		var f := q * every
		if q == 0 or not _lineside_clear(int(f)):
			continue
		var x := side * (2.3 + wide(int(f), side))
		var foot := _pt(f, x, -0.35, ox, oz)
		var along := (_pt(f + 0.2, x, -0.35, ox, oz) - foot).normalized()
		var across := Vector3(-along.z, 0.0, along.x)
		s.more = 4.0
		s.box(foot + Vector3(0, 0.6, 0), along * 0.05, Vector3(0, 0.6, 0), across * 0.05, C_METAL)
		s.box(foot + Vector3(0, 1.3, 0), along * 0.17, Vector3(0, 0.13, 0), across * 0.02, C_METAL)
		s.more = 0.0
		mileposts += 1
	for ci: int in _crossings:
		if ci >= c0 and ci < c1:
			_add_level_crossing(s, ci, ox, oz)
	if s.idx.is_empty():
		return
	var mesh := Plan.new()
	triangles += s.commit(mesh, _mat_track)
	_add_mesh(mesh, ox, oz, "Lineside_%d" % c0, VIS_LINESIDE)


## The overhead wires from the point c0 to c1: a mast each side every MAST_EVERY points with a beam between them
## (none in a tunnel) on `_mat_track`, and camera-facing anti-shimmer contact & catenary wires on `_mat_wire`. A mast
## at c1 belongs to the next chunk, unless this one ends the wired run (`ends_run`): then one stands at c1, on
## the step or not, so the wires never end in mid-air.
func _build_wires(c0: int, c1: int, ends_run := false) -> void:
	var ox := float(road._px[c0])
	var oz := float(road._pz[c0])
	var s := Surf.new()
	var w := Surf.new()
	var lo := minf(other * APART, 0.0)
	var hi := maxf(other * APART, 0.0)
	var first := int(ceilf(float(c0) / MAST_EVERY)) * MAST_EVERY
	var mast_at: Array = range(first, c1, MAST_EVERY)
	if ends_run:
		mast_at.append(c1)
	for i: int in mast_at:
		if kind_at(i) == 1:
			continue
		var xl := lo - 3.1 - wide(i, -1.0)
		var xr := hi + 3.1 + wide(i, 1.0)
		var along := (_pt(float(i) + 0.2, 0.0, 0.0, ox, oz) - _pt(float(i), 0.0, 0.0, ox, oz)).normalized()
		var across := Vector3(-along.z, 0.0, along.x)
		for x: float in [xl, xr]:
			s.box(_pt(float(i), x, 3.0, ox, oz), along * 0.1, Vector3(0, 3.6, 0), across * 0.1, C_METAL)
		var mid := (_pt(float(i), xl, WIRE_BEAM, ox, oz) + _pt(float(i), xr, WIRE_BEAM, ox, oz)) * 0.5
		s.box(mid, along * 0.07, Vector3(0, 0.12, 0), across * ((xr - xl) * 0.5), C_METAL)
		masts += 1
	# Contact & sagging catenary wires emitted as centreline ribbons for env_hillroad_wire.gdshader.
	var wire_col := Color(0.14, 0.15, 0.17, 1.0)
	for i in range(c0, c1):
		# Each track from this point to the next: [metres right here, there].
		var runs: Array = []
		for tc: float in own_tracks():
			runs.append([tc, tc])
		var next := tracks_at(i + 1)
		for off: float in tracks_at(i):
			for o2: float in next:
				if absf(o2 - off) < 1.3:
					runs.append([off, o2])
					break
		for run: Array in runs:
			var a_off: float = run[0]
			var b_off: float = run[1]
			var p0 := _pt(float(i), a_off, WIRE_HIGH, ox, oz)
			var p1 := _pt(float(i + 1), b_off, WIRE_HIGH, ox, oz)
			w.wire_seg(p0, p1, 0.015, wire_col)
			if kind_at(i) != 1:
				var t0 := fposmod(float(i), MAST_EVERY) / MAST_EVERY
				var t1 := t0 + 1.0 / MAST_EVERY
				var sag0 := 1.1 * (1.0 - 4.0 * t0 * (1.0 - t0) * 0.75)
				var sag1 := 1.1 * (1.0 - 4.0 * t1 * (1.0 - t1) * 0.75)
				var q0 := p0 + Vector3(0.0, sag0, 0.0)
				var q1 := p1 + Vector3(0.0, sag1, 0.0)
				w.wire_seg(q0, q1, 0.015, wire_col)
	var mesh := Plan.new()
	triangles += s.commit(mesh, _mat_track)
	triangles += w.commit(mesh, _mat_wire)
	if mesh.get_surface_count() > 0:
		_add_mesh(mesh, ox, oz, "Wires_%d" % c0, VIS_LINESIDE)


## Every track at a point, metres right of ours: ours, the second, the others.
func all_tracks(i: int) -> PackedFloat32Array:
	var out := own_tracks()
	out.append_array(tracks_at(i))
	return out


## Our track and the second (a single line: ours alone), metres right of ours.
func own_tracks() -> PackedFloat32Array:
	return PackedFloat32Array([0.0]) if single else PackedFloat32Array([0.0, other * APART])


## A large station's platforms from the file's own list: each a slab in the gap between the tracks either side of
## it (its edges 1.45 m from their middles, wherever they run), lamps down its middle, the name on boards and, at
## a station of four platforms or more, a canopy over its middle part. Returns whether one stands beside our track.
func _build_more_platforms(k: int, s: Surf, group: Node3D, ox: float, oz: float) -> bool:
	var st: Array = stations[k]
	var step: float = road._step
	var all: Array = st[5]
	var beside_ours := false
	var done: Array = []
	# The footbridge: across every platform it finds 30 m past the station's middle, a lift tower on each.
	var over_at := int(st[1]) + 6
	var over_x: Array[float] = []
	for pf: Array in all:
		var off := float(pf[0]) * 0.1
		var hw := clampf(float(pf[3]) * 0.1, 1.5, 8.0)
		var p0 := int(pf[1])
		var p1 := int(pf[2])
		if kind_at((p0 + p1) / 2) == 1 or p1 - p0 < 6:
			continue
		# Its edges at each point: against the track on each side where one runs within reach, the map's own
		# width where none does.
		var lefts := PackedFloat32Array()
		var rights := PackedFloat32Array()
		var by_ours := 0
		for i in range(p0, p1 + 1):
			var lo_e := off - hw
			var hi_e := off + hw
			var ta := -1e9
			var tb := 1e9
			for t: float in all_tracks(i):
				if t <= off:
					ta = maxf(ta, t)
				else:
					tb = minf(tb, t)
			if off - ta < hw + 3.2:
				lo_e = ta + 1.45
				if absf(ta) < 0.01:
					by_ours += 1
			if tb - off < hw + 3.2:
				hi_e = tb - 1.45
				if absf(tb) < 0.01:
					by_ours += 1
			lefts.append(lo_e)
			rights.append(hi_e)
		var m := lefts.size() / 2
		var centre := (lefts[m] + rights[m]) * 0.5
		var clash := rights[m] - lefts[m] < 1.8
		for d: float in done:
			if absf(d - centre) < 2.5:
				clash = true
		if clash:
			continue
		done.append(centre)
		platforms_more += 1
		if by_ours > lefts.size() / 2:
			beside_ours = true
		var count := lefts.size()
		if over_at > p0 + 2 and over_at < p1 - 2 and rights[over_at - p0] - lefts[over_at - p0] > 3.2:
			over_x.append((lefts[over_at - p0] + rights[over_at - p0]) * 0.5)
		for j in count - 1:
			if rights[j] - lefts[j] < 1.2 or rights[j + 1] - lefts[j + 1] < 1.2:
				continue
			var f0 := float(p0 + j)
			var f1 := f0 + 1.0
			# A ramp down at each end.
			var h0 := PLATFORM if j > 0 else -0.5
			var h1 := PLATFORM if j + 1 < count - 1 else -0.5
			var v0 := f0 * step
			var v1 := f1 * step
			var c0 := (lefts[j] + rights[j]) * 0.5
			var c1 := (lefts[j + 1] + rights[j + 1]) * 0.5
			for e: Array in [[lefts[j], lefts[j + 1]], [rights[j], rights[j + 1]]]:
				var e0: float = e[0]
				var e1: float = e[1]
				# From each edge to the middle, so each edge has its white line.
				s.quad(_pt(f0, e0, h0, ox, oz), _pt(f1, e1, h1, ox, oz), _pt(f1, c1, h1, ox, oz), _pt(f0, c0, h0, ox, oz),
						Vector2(0.0, v0), Vector2(0.0, v1), Vector2(absf(c1 - e1), v1), Vector2(absf(c0 - e0), v0), C_PLATFORM)
				s.quad(_pt(f0, e0, -0.62, ox, oz), _pt(f1, e1, -0.62, ox, oz), _pt(f1, e1, h1, ox, oz), _pt(f0, e0, h0, ox, oz),
						Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, h1 + 0.62), Vector2(v0, h0 + 0.62), C_BRICK)
		var covered := all.size() >= 4
		var j0 := int(count * 0.2)
		var j1 := count - 1 - int(count * 0.2)
		for j in range(2, count - 2, 4):
			if rights[j] - lefts[j] < 2.4:
				continue
			var c := (lefts[j] + rights[j]) * 0.5
			var foot := _pt(float(p0 + j), c, PLATFORM, ox, oz)
			var along := (_pt(float(p0 + j) + 0.2, c, PLATFORM, ox, oz) - foot).normalized()
			var across := Vector3(-along.z, 0.0, along.x)
			if covered and j >= j0 and j <= j1:
				# A canopy's post, and a lamp under it.
				s.box(foot + Vector3(0, 1.8, 0), along * 0.09, Vector3(0, 1.8, 0), across * 0.09, C_METAL)
				s.box(foot + Vector3(0, 3.45, 0), along * 0.5, Vector3(0, 0.04, 0), across * 0.12, C_LAMP)
			else:
				s.box(foot + Vector3(0, 2.1, 0), along * 0.05, Vector3(0, 2.1, 0), across * 0.05, C_METAL)
				s.box(foot + Vector3(0, 4.2, 0), along * 0.12, Vector3(0, 0.05, 0), across * 0.5, C_LAMP)
		if covered:
			# The canopy: a shallow valley roof a little narrower than the platform, a fascia at each edge.
			for j in range(j0, j1):
				if rights[j] - lefts[j] < 2.4 or rights[j + 1] - lefts[j + 1] < 2.4:
					continue
				var f0 := float(p0 + j)
				var f1 := f0 + 1.0
				var c0 := (lefts[j] + rights[j]) * 0.5
				var c1 := (lefts[j + 1] + rights[j + 1]) * 0.5
				for e: Array in [[lefts[j] + 0.5, lefts[j + 1] + 0.5], [rights[j] - 0.5, rights[j + 1] - 0.5]]:
					var e0: float = e[0]
					var e1: float = e[1]
					s.quad(_pt(f0, c0, PLATFORM + 3.6, ox, oz), _pt(f1, c1, PLATFORM + 3.6, ox, oz), _pt(f1, e1, PLATFORM + 3.95, ox, oz),
							_pt(f0, e0, PLATFORM + 3.95, ox, oz), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), C_PAINT)
					s.quad(_pt(f0, e0, PLATFORM + 3.6, ox, oz), _pt(f1, e1, PLATFORM + 3.6, ox, oz), _pt(f1, e1, PLATFORM + 3.95, ox, oz),
							_pt(f0, e0, PLATFORM + 3.95, ox, oz), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), C_METAL)
		# The name, facing our train.
		if absf(centre) < 14.0 and absf(centre) > 0.5:
			for share: float in [0.3, 0.7]:
				var j := int(count * share)
				_name_board(s, group, str(st[0]), float(p0 + j), (lefts[j] + rights[j]) * 0.5, -signf(centre), ox, oz)
	if over_x.size() >= 2:
		over_x.sort()
		_footbridge(s, float(over_at), over_x, false, 1.0, ox, oz)
	return beside_ours


## Whether the wires hang over a point.
func _wired(i: int) -> bool:
	for w: Array in road._head["rail"].get("wires", []):
		if i >= int(w[0]) and i <= int(w[1]):
			return true
	return false


## A footbridge across the line at the point `f`, from the first of `at` (metres right of our track) to the last,
## clear of the wires where they hang. `stairs`: an open deck, and at each of `at` a flight of stairs down to the
## platform, towards `to` along the line; without, a covered deck with lit windows and a lift tower at each.
func _footbridge(s: Surf, f: float, at: Array[float], stairs: bool, to: float, ox: float, oz: float) -> void:
	var step: float = road._step
	var high := 6.9 if _wired(int(f)) else 5.3
	var x0: float = at[0]
	var x1: float = at[at.size() - 1]
	var a := _pt(f, x0, high, ox, oz)
	var b := _pt(f, x1, high, ox, oz)
	var across := (b - a).normalized()
	var along := Vector3(across.z, 0.0, -across.x)
	var mid := (a + b) * 0.5
	var half := a.distance_to(b) * 0.5 + 1.1
	var up := Vector3.UP
	s.box(mid, along * 1.1, up * 0.1, across * half, C_METAL)
	if stairs:
		for sd: float in [-1.0, 1.0]:
			s.box(mid + along * sd * 1.1 + up * 0.65, along * 0.04, up * 0.65, across * half, C_PAINT)
	else:
		# Covered: walls with a band of windows, a roof.
		for sd: float in [-1.0, 1.0]:
			var w := mid + along * sd * 1.1
			s.box(w + up * 0.55, along * 0.05, up * 0.55, across * half, C_PAINT)
			s.box(w + up * 1.55, along * 0.04, up * 0.45, across * half, C_LAMP)
			s.box(w + up * 2.25, along * 0.05, up * 0.25, across * half, C_PAINT)
		s.box(mid + up * 2.56, along * 1.25, up * 0.06, across * (half + 0.1), C_METAL)
	for x: float in at:
		var rise := high - PLATFORM
		if not stairs:
			s.box(_pt(f, x, PLATFORM + (rise + 2.6) * 0.5, ox, oz), along * 1.2, up * ((rise + 2.6) * 0.5), across * 1.2, C_BRICK)
			continue
		for d: float in [-0.9, 0.9]:
			s.box(_pt(f, x, PLATFORM + rise * 0.5, ox, oz) + along * d * -to, along * 0.08, up * (rise * 0.5), across * 0.08, C_METAL)
		# The flight: its treads as one slope, a panel each side, a post under its landing.
		var run := rise * 1.9
		var top := _pt(f + to * 1.1 / step, x, high, ox, oz)
		var foot := _pt(f + to * (1.1 + run) / step, x, PLATFORM, ox, oz)
		var w := across * 0.8
		s.quad(top - w, top + w, foot + w, foot - w, Vector2(0, 0), Vector2(1.6, 0), Vector2(1.6, run), Vector2(0, run), 8.0)
		for sd: float in [-1.0, 1.0]:
			var e := w * sd
			s.quad(top + e - up * 0.15, foot + e - up * 0.15, foot + e + up * 1.1, top + e + up * 1.1, Vector2(0, 0), Vector2(run, 0),
					Vector2(run, 1.25), Vector2(0, 1.25), C_PAINT)
		var half_way := (top + foot) * 0.5
		s.box(half_way - up * (rise * 0.25 + 0.1), along * 0.07, up * (rise * 0.25), across * 0.07, C_METAL)
	footbridges += 1


## A station: a platform outside each track, a stone shelter on each, lamps along the back, the name on boards.
func _build_station(k: int) -> void:
	var st: Array = stations[k]
	var i0 := int(st[3])
	var i1 := int(st[4])
	var mid := int(st[1])
	var step: float = road._step
	var ox := float(road._px[i0])
	var oz := float(road._pz[i0])
	var s := Surf.new()
	var group := Node3D.new()
	group.name = "Station_%d" % k
	road._world.add_child(group)
	group.position = Vector3(ox - road._rebase_x, 0.0, oz - road._rebase_z)
	road._chunks.append([group, ox, oz])
	# [the edge by the track, the back], from our track's middle.
	var plats := [[-other * 1.45, -other * 5.2], [other * (APART + 1.45), other * (APART + 1.45 + 5.4)]]
	# A large station is built from the map's own platforms; our own (outside our track) only if none of those
	# stands beside our track.
	var large := st.size() > 5 and (st[5] as Array).size() >= 3
	if large:
		plats = [] if _build_more_platforms(k, s, group, ox, oz) else [plats[0]]
	elif single:
		plats = [plats[0]]
	for pl: Array in plats:
		var edge: float = pl[0]
		var back: float = pl[1]
		var out := signf(back - edge)
		for i in range(i0 - 1, i1 + 1):
			var f0 := float(i)
			var f1 := float(i + 1)
			# A ramp down at each end.
			var h0 := PLATFORM if (i >= i0 and i <= i1) else -0.5
			var h1 := PLATFORM if (i + 1 >= i0 and i + 1 <= i1) else -0.5
			var v0 := i * step
			var v1 := (i + 1) * step
			var depth := absf(back - edge)
			s.quad(_pt(f0, edge, h0, ox, oz), _pt(f1, edge, h1, ox, oz), _pt(f1, back, h1, ox, oz), _pt(f0, back, h0, ox, oz),
					Vector2(0.0, v0), Vector2(0.0, v1), Vector2(depth, v1), Vector2(depth, v0), C_PLATFORM)
			s.quad(_pt(f0, edge, -0.62, ox, oz), _pt(f1, edge, -0.62, ox, oz), _pt(f1, edge, h1, ox, oz), _pt(f0, edge, h0, ox, oz),
					Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, h1 + 0.62), Vector2(v0, h0 + 0.62), C_BRICK)
			s.quad(_pt(f0, back, -3.0, ox, oz), _pt(f1, back, -3.0, ox, oz), _pt(f1, back, h1, ox, oz), _pt(f0, back, h0, ox, oz),
					Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, h1 + 3.0), Vector2(v0, h0 + 3.0), C_BRICK)
		# Lamps along the back, every 20 m: a post, an arm towards the track, the lamp.
		for i in range(i0 + 2, i1 - 1, 4):
			var foot := _pt(float(i), back - out * 0.45, PLATFORM, ox, oz)
			var along := (_pt(float(i) + 0.2, back, PLATFORM, ox, oz) - _pt(float(i), back, PLATFORM, ox, oz)).normalized()
			var across := (_pt(float(i), edge, PLATFORM, ox, oz) - _pt(float(i), back, PLATFORM, ox, oz)).normalized()
			s.box(foot + Vector3(0, 2.1, 0), along * 0.05, Vector3(0, 2.1, 0), across * 0.05, C_METAL)
			s.box(foot + Vector3(0, 4.15, 0) + across * 0.45, along * 0.04, Vector3(0, 0.03, 0), across * 0.45, C_METAL)
			s.box(foot + Vector3(0, 4.07, 0) + across * 0.8, along * 0.2, Vector3(0, 0.05, 0), across * 0.11, C_LAMP)
		# A white fence along the back: two rails and a post at each point.
		s.more = 5.0
		for i in range(i0, i1):
			for y: float in [0.5, 1.0]:
				var r0 := _pt(float(i), back, PLATFORM + y, ox, oz)
				var r1 := _pt(float(i + 1), back, PLATFORM + y, ox, oz)
				s.quad(r0, r1, r1 + Vector3(0, 0.09, 0), r0 + Vector3(0, 0.09, 0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), C_METAL)
			var fp := _pt(float(i), back, PLATFORM + 0.56, ox, oz)
			s.quad(fp + Vector3(0, -0.56, 0), _pt(float(i) + 0.02, back, PLATFORM, ox, oz), _pt(float(i) + 0.02, back, PLATFORM + 1.12, ox, oz),
					fp + Vector3(0, 0.56, 0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), C_METAL)
		s.more = 0.0
		# Benches against the fence: a seat and a back.
		for bf: float in [float(mid) - 7.5, float(mid) + 7.5, float(i1) - 5.5]:
			if bf < float(i0) + 5.0 or bf > float(i1) - 1.5:
				continue
			var bp := _pt(bf, back - out * 0.55, PLATFORM, ox, oz)
			var b_along := (_pt(bf + 0.2, back - out * 0.55, PLATFORM, ox, oz) - bp).normalized()
			var b_across := (_pt(bf, edge, PLATFORM, ox, oz) - _pt(bf, back, PLATFORM, ox, oz)).normalized()
			s.box(bp + Vector3(0, 0.45, 0), b_along * 0.9, Vector3(0, 0.03, 0), b_across * 0.22, C_PAINT)
			s.box(bp + Vector3(0, 0.7, 0) - b_across * 0.22, b_along * 0.9, Vector3(0, 0.2, 0), b_across * 0.025, C_PAINT)
			for leg: float in [-0.75, 0.75]:
				s.box(bp + Vector3(0, 0.21, 0) + b_along * leg, b_along * 0.03, Vector3(0, 0.21, 0), b_across * 0.2, C_METAL)
			benches += 1
		# A stone shelter at the middle, its long side to the track.
		var at := _pt(float(mid), back - out * 2.2, 0.0, 0.0, 0.0)
		if not large:
			road._add_house([at.x, at.z, 5.0, 1.7, road._heading[mid], at.y + PLATFORM])
			# The station's building behind our own platform, where the land is near the platform's level.
			var bf2 := float(mid) + 5.0
			var rel := _ground_rel(bf2, back + out * 3.6)
			if pl == plats[0] and rel > -1.4 and rel < 1.2:
				var bat := _pt(bf2, back + out * 3.6, 0.0, 0.0, 0.0)
				road._add_house([bat.x, bat.z, 8.5, 2.7, road._heading[mini(mid + 5, road._n - 1)], at.y + PLATFORM - 0.1])
				buildings += 1
		# The name: a board near each end and one by the shelter, facing the track.
		for f: float in [float(i0) + 2.5, float(mid) - 3.5, float(i1) - 2.5]:
			_name_board(s, group, str(st[0]), f, back - out * 0.3, -out, ox, oz)
	# A footbridge near the station's first end, stairs down each platform towards its middle.
	if not large and i1 - i0 >= 14:
		var fx: Array[float] = [-other * 4.3, other * (APART + 4.3)]
		fx.sort()
		_footbridge(s, float(i0) + 2.6, fx, true, 1.0, ox, oz)
	var mesh := Plan.new()
	triangles += s.commit(mesh, _mat_track)
	_add_mesh(mesh, ox, oz, "Platforms_%d" % k, VIS_TRACK)


## Station name board: navy backing board & posts merged straight into the station Surf (zero extra draws),
## with only the crisp Label3D text node on `group`.
func _name_board(s: Surf, group: Node3D, text: String, f: float, off: float, face: float, ox: float, oz: float) -> void:
	var p := _pt(f, off, PLATFORM + 2.0, ox, oz)
	var q := _pt(f + 0.2, off, PLATFORM + 2.0, ox, oz)
	var along := (q - p).normalized()
	# The board looks across the line: towards `face` (-1 left, 1 right of the way the points run).
	var look := Vector3(-along.z, 0.0, along.x) * face
	var width := maxf(2.2, text.length() * 0.2 + 0.6)
	var basis := Basis.looking_at(-look, Vector3.UP)
	var prev_more := s.more
	s.more = M_NAVY_BOARD
	s.box(p, basis.x * (width * 0.5), Vector3(0.0, 0.26, 0.0), look * 0.025, C_PAINT)
	for sd: float in [-1.0, 1.0]:
		var post_mid := p + basis.x * (sd * (width * 0.5 - 0.15)) + Vector3(0.0, -1.15, 0.0)
		s.box(post_mid, basis.x * 0.035, Vector3(0.0, 1.15, 0.0), look * 0.035, C_PAINT)
	s.more = prev_more
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.0033
	label.modulate = Color(0.95, 0.95, 0.92)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	label.visibility_range_end = 800.0
	label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	group.add_child(label)
	label.transform = Transform3D(basis, p + look * 0.03)
	station_labels += 1


## Roads over the line batched by stretch (320 points = 1.6 km per mesh): stone arch 7 m through, its deck, and walled
## ramps down to the land either side.
func _build_overs() -> void:
	var groups := {}
	for o: Array in over:
		var i := int(o[0])
		if not _open(i) or not _open(i - 2) or not _open(i + 2):
			continue
		var gk := i / WIRE_CHUNK
		if not groups.has(gk):
			groups[gk] = []
		(groups[gk] as Array).append(i)
	for gk: int in groups:
		var list: Array = groups[gk]
		_job(int(list[0]), int(list[list.size() - 1]), _build_over_group.bind(list))


func _build_over_group(list: Array) -> void:
	var c := centre()
	var first := int(list[0])
	var ox := float(road._px[first])
	var oz := float(road._pz[first])
	var stone := Surf.new()
	var inside := Surf.new()
	var deckt := Surf.new()
	for i_v: Variant in list:
		var i := int(i_v)
		# Wide enough for every track there.
		var more := maxf(wide(i, -1.0), wide(i, 1.0))
		var arch := _arch(5.3 + more, 3.0, 5.6 + minf(more * 0.15, 1.2), -0.7)
		var half := 15.0 + more
		var top := 7.7
		var deck := 6.6
		var f0 := float(i) - 0.7
		var f1 := float(i) + 0.7
		_arch_face(stone, f0, arch, half, top, -1.6, ox, oz)
		_arch_face(stone, f1, arch, half, top, -1.6, ox, oz)
		_barrel(inside, f0, f1, arch, ox, oz, func(_f: float) -> float: return 0.55)
		deckt.quad(_pt(f0, c - half, deck, ox, oz), _pt(f1, c - half, deck, ox, oz), _pt(f1, c + half, deck, ox, oz),
				_pt(f0, c + half, deck, ox, oz), Vector2(0, 0), Vector2(7, 0), Vector2(7, 30), Vector2(0, 30), C_TARMAC)
		# The ramps: from the bridge's end down (or up) to the land 45 m out.
		for sd: float in [-1.0, 1.0]:
			var x0 := c + sd * half
			var x1 := c + sd * (half + 45.0)
			var g := maxf(_ground_rel(float(i), x1), -8.0)
			for f: float in [f0, f1]:
				stone.quad(_pt(f, x0, -1.6, ox, oz), _pt(f, x0, top, ox, oz), _pt(f, x1, g + 1.1, ox, oz), _pt(f, x1, minf(g, -1.6) - 1.0, ox, oz),
						Vector2(0.0, 0.0), Vector2(0.0, (top + 1.6) / STONE), Vector2(45.0, (g + 2.7) / STONE), Vector2(45.0, 0.0))
			deckt.quad(_pt(f0, x0, deck, ox, oz), _pt(f1, x0, deck, ox, oz), _pt(f1, x1, g + 0.05, ox, oz), _pt(f0, x1, g + 0.05, ox, oz),
					Vector2(0, 0), Vector2(7, 0), Vector2(7, 45), Vector2(0, 45), C_TARMAC)
	var mesh := Plan.new()
	triangles += stone.commit(mesh, _mat_stone)
	triangles += inside.commit(mesh, _mat_tunnel)
	triangles += deckt.commit(mesh, _mat_track)
	_add_mesh(mesh, ox, oz, "Over_%d" % first, VIS_TRACK)


# --- Passing train & visible own-train carriages -----------------------------------------------------------------------

func _basis_along(fwd: Vector3) -> Basis:
	if fwd.length_squared() < 1e-8:
		return Basis.IDENTITY
	var f := fwd.normalized()
	if absf(f.y) > 0.99:
		return Basis.IDENTITY
	return Basis.looking_at(f, Vector3.UP)


## Adds an aerodynamic British passenger cab nose at `end_sign` (-1 front / -Z, +1 rear / +Z),
## with sloped windscreen, yellow UK warning panel, underframe skirt, and optional LED headlights or red tail lights.
func _add_cab_nose(s: Surf, end_sign: float, headlights: bool, taillights: bool) -> void:
	var z0 := end_sign * 8.4
	var z1 := end_sign * 9.25
	var z2 := end_sign * 10.75
	# Dark coupler / underframe nose fairing.
	s.box(Vector3(0.0, 0.72, (z0 + z2) * 0.5), Vector3(1.12, 0.0, 0.0), Vector3(0.0, 0.22, 0.0),
			Vector3(0.0, 0.0, absf(z2 - z0) * 0.48), C_METAL)
	s.box(Vector3(0.0, 0.68, z2 + end_sign * 0.04), Vector3(0.92, 0.0, 0.0), Vector3(0.0, 0.18, 0.0),
			Vector3(0.0, 0.0, 0.08), C_METAL)
	# Tapered side nose cheeks & crimson waist stripe continuing from bodyside.
	for sd: float in [-1.0, 1.0]:
		# Lower cheek (body blue)
		s.quad(Vector3(sd * 1.37, 0.94, z0), Vector3(sd * 1.12, 0.94, z2),
				Vector3(sd * 1.12, 1.72, z2), Vector3(sd * 1.37, 1.72, z0),
				Vector2(0, 0), Vector2(2.35, 0), Vector2(2.35, 0.78), Vector2(0, 0.78), C_PAINT)
		# Crimson waist stripe tapering into nose
		s.more = M_RED_PAINT
		s.quad(Vector3(sd * 1.385, 1.72, z0), Vector3(sd * 1.135, 1.72, z2),
				Vector3(sd * 1.135, 1.92, z2), Vector3(sd * 1.385, 1.92, z0),
				Vector2(0, 0), Vector2(2.35, 0), Vector2(2.35, 0.20), Vector2(0, 0.20), C_PAINT)
		s.more = 0.0
		# Upper sloped side cheek from waist up to cab roofline.
		s.quad(Vector3(sd * 1.37, 1.92, z0), Vector3(sd * 1.12, 1.92, z2),
				Vector3(sd * 1.24, 3.36, z1), Vector3(sd * 1.37, 3.42, z0),
				Vector2(0, 0), Vector2(2.35, 0), Vector2(0.9, 1.44), Vector2(0, 1.50), C_PAINT)
		# Small cab side window inset.
		s.more = M_WIN_COACH
		s.quad(Vector3(sd * 1.33, 2.04, z0 + end_sign * 0.15), Vector3(sd * 1.24, 2.04, z1 + end_sign * 0.25),
				Vector3(sd * 1.26, 2.86, z1), Vector3(sd * 1.35, 2.86, z0 + end_sign * 0.15),
				Vector2(0, 0), Vector2(1.0, 0), Vector2(1.0, 1.0), Vector2(0, 1.0), C_PAINT)
		s.more = 0.0
		# Tapered roof shoulder fairing into cab roof.
		s.quad(Vector3(sd * 1.37, 3.42, z0), Vector3(sd * 1.24, 3.36, z1),
				Vector3(sd * 1.02, 3.60, z1), Vector3(sd * 1.14, 3.68, z0),
				Vector2(0, 0), Vector2(0.85, 0), Vector2(0.85, 0.35), Vector2(0, 0.35), C_METAL)
	# Front lower yellow UK warning panel.
	s.more = 4.0
	s.quad(Vector3(-1.12, 0.92, z2), Vector3(1.12, 0.92, z2),
			Vector3(1.12, 1.72, z2), Vector3(-1.12, 1.72, z2),
			Vector2(0, 0), Vector2(2.24, 0), Vector2(2.24, 0.8), Vector2(0, 0.8), C_METAL)
	s.more = 0.0
	# Sloped front nose cowl & tinted wrap-around cab windscreen.
	var z_ws_bot := z2 - end_sign * 0.15
	var z_ws_top := z1 + end_sign * 0.08
	s.quad(Vector3(-1.12, 1.72, z2), Vector3(1.12, 1.72, z2),
			Vector3(1.14, 1.94, z_ws_bot), Vector3(-1.14, 1.94, z_ws_bot),
			Vector2(0, 0), Vector2(2.24, 0), Vector2(2.24, 0.28), Vector2(0, 0.28), C_PAINT)
	s.more = M_WIN_COACH
	s.quad(Vector3(-1.12, 1.94, z_ws_bot), Vector3(1.12, 1.94, z_ws_bot),
			Vector3(1.18, 3.06, z_ws_top), Vector3(-1.18, 3.06, z_ws_top),
			Vector2(0, 0), Vector2(2.24, 0), Vector2(2.24, 1.0), Vector2(0, 1.0), C_PAINT)
	s.more = 0.0
	# Brow above windscreen & tapered roof crown cap.
	s.quad(Vector3(-1.18, 3.06, z_ws_top), Vector3(1.18, 3.06, z_ws_top),
			Vector3(1.24, 3.36, z1), Vector3(-1.24, 3.36, z1),
			Vector2(0, 0), Vector2(2.36, 0), Vector2(2.36, 0.34), Vector2(0, 0.34), C_PAINT)
	s.quad(Vector3(-1.02, 3.60, z1), Vector3(1.02, 3.60, z1),
			Vector3(1.14, 3.68, z0), Vector3(-1.14, 3.68, z0),
			Vector2(0, 0), Vector2(2.1, 0), Vector2(2.1, 0.9), Vector2(0, 0.9), C_METAL)
	s.quad(Vector3(-1.24, 3.36, z1), Vector3(1.24, 3.36, z1),
			Vector3(1.02, 3.60, z1), Vector3(-1.02, 3.60, z1),
			Vector2(0, 0), Vector2(2.2, 0), Vector2(2.2, 0.35), Vector2(0, 0.35), C_METAL)
	# Glowing LED headlights (lead cab) or crisp red tail lights (rear cab).
	if headlights:
		s.more = M_LAMP_GLOW
		for lx: float in [-0.66, 0.66]:
			s.box(Vector3(lx, 1.26, z2 + end_sign * 0.03), Vector3(0.14, 0.0, 0.0), Vector3(0.0, 0.07, 0.0),
					Vector3(0.0, 0.0, 0.035), C_LAMP)
		# Upper central marker LED on brow.
		s.box(Vector3(0.0, 3.20, z1 + end_sign * 0.06), Vector3(0.11, 0.0, 0.0), Vector3(0.0, 0.055, 0.0),
				Vector3(0.0, 0.0, 0.035), C_LAMP)
		s.more = 0.0
	if taillights:
		s.more = M_LAMP_GLOW
		for lx: float in [-0.68, 0.68]:
			s.box(Vector3(lx, 1.26, z2 + end_sign * 0.03), Vector3(0.12, 0.0, 0.0), Vector3(0.0, 0.07, 0.0),
					Vector3(0.0, 0.0, 0.035), C_BRICK)
		s.more = 0.0


## Adds a roof-mounted OHLE pantograph reaching WIRE_HIGH = 4.9 m (used on routes with overhead wires).
func _add_pantograph(s: Surf, z_at: float) -> void:
	# Insulator well & base frame on roof.
	s.box(Vector3(0.0, 3.84, z_at), Vector3(0.55, 0.0, 0.0), Vector3(0.0, 0.06, 0.0), Vector3(0.0, 0.0, 0.62), C_METAL)
	# Lower crimson arm rising from base to elbow.
	s.more = M_RED_PAINT
	for sx: float in [-0.30, 0.30]:
		_beam(s, Vector3(sx, 3.90, z_at + 0.50), Vector3(sx * 0.85, 4.44, z_at - 0.52), 0.032, C_PAINT)
	_beam(s, Vector3(-0.28, 4.44, z_at - 0.52), Vector3(0.28, 4.44, z_at - 0.52), 0.032, C_PAINT)
	s.more = 0.0
	# Upper steel arm rising from elbow to collector pan at contact wire height (4.88 m).
	for sx: float in [-0.26, 0.26]:
		_beam(s, Vector3(sx, 4.44, z_at - 0.52), Vector3(sx * 1.2, 4.86, z_at + 0.34), 0.025, C_METAL)
	for dz: float in [0.24, 0.44]:
		_beam(s, Vector3(-0.82, 4.88, z_at + dz), Vector3(0.82, 4.88, z_at + dz), 0.022, C_METAL)
		_beam(s, Vector3(-0.82, 4.88, z_at + dz), Vector3(-0.96, 4.76, z_at + dz), 0.018, C_METAL)
		_beam(s, Vector3(0.82, 4.88, z_at + dz), Vector3(0.96, 4.76, z_at + dz), 0.018, C_METAL)


## Builds a detailed British passenger coach mesh (origin at rail top, travelling along -Z):
## recessed underframe bogies & wheels, livery stripes, recessed day-tinted/night-lit window band, contoured roof,
## corridor gangways or aerodynamic sloped cab noses with LED headlights / red tail lights, optional roof pantograph,
## and a soft dark ground contact shadow quad underneath (`_mat_shadow`).
func _make_coach_mesh(cab_front: bool, cab_rear: bool, with_panto: bool, head_front: bool, tail_rear: bool) -> ArrayMesh:
	var s := Surf.new()
	var z_f := -8.4 if cab_front else -10.6
	var z_r := 8.4 if cab_rear else 10.6
	var z_mid := (z_f + z_r) * 0.5
	var z_half := (z_r - z_f) * 0.5
	# Dark recessed underframe equipment raft between the bogies.
	s.box(Vector3(0.0, 0.78, 0.0), Vector3(1.12, 0.0, 0.0), Vector3(0.0, 0.26, 0.0), Vector3(0.0, 0.0, 5.4), C_METAL)
	# Twin bogies at +/-7.2 m (authentic 14.4 m bogie centres): side frames & steel wheelsets.
	for bz: float in [-7.2, 7.2]:
		for sx: float in [-1.06, 1.06]:
			s.box(Vector3(sx, 0.52, bz), Vector3(0.11, 0.0, 0.0), Vector3(0.0, 0.17, 0.0), Vector3(0.0, 0.0, 1.48), C_METAL)
		s.box(Vector3(0.0, 0.58, bz), Vector3(1.02, 0.0, 0.0), Vector3(0.0, 0.12, 0.0), Vector3(0.0, 0.0, 0.45), C_METAL)
		for ax: float in [-1.12, 1.12]:
			for wx: float in [-0.74, 0.74]:
				s.box(Vector3(wx, 0.44, bz + ax), Vector3(0.06, 0.0, 0.0), Vector3(0.0, 0.41, 0.0), Vector3(0.0, 0.0, 0.36), C_METAL)
	# Lower bodyside (rail slate-blue) & crisp crimson + silver livery waist stripes.
	s.box(Vector3(0.0, 1.38, z_mid), Vector3(1.37, 0.0, 0.0), Vector3(0.0, 0.36, 0.0), Vector3(0.0, 0.0, z_half), C_PAINT)
	s.more = M_RED_PAINT
	s.box(Vector3(0.0, 1.82, z_mid), Vector3(1.385, 0.0, 0.0), Vector3(0.0, 0.10, 0.0), Vector3(0.0, 0.0, z_half), C_PAINT)
	s.more = M_DETAIL
	s.box(Vector3(0.0, 1.95, z_mid), Vector3(1.385, 0.0, 0.0), Vector3(0.0, 0.035, 0.0), Vector3(0.0, 0.0, z_half), C_PAINT)
	s.more = 0.0
	# Recessed tinted window band (dark sky-reflecting by day, warm glowing compartments at night & in tunnels).
	s.more = M_WIN_COACH
	for sd: float in [-1.0, 1.0]:
		var wx := sd * 1.335
		s.quad(Vector3(wx, 2.00, z_f + 0.15), Vector3(wx, 2.00, z_r - 0.15),
				Vector3(wx, 2.94, z_r - 0.15), Vector3(wx, 2.94, z_f + 0.15),
				Vector2(0.0, 0.0), Vector2((z_r - z_f - 0.3), 0.0),
				Vector2((z_r - z_f - 0.3), 1.0), Vector2(0.0, 1.0), C_PAINT)
	s.more = 0.0
	# Flush window pillars & contrasting vestibule doors near each coach end.
	var pz := z_f + 0.55
	while pz < z_r - 0.35:
		s.box(Vector3(0.0, 2.47, pz), Vector3(1.375, 0.0, 0.0), Vector3(0.0, 0.49, 0.0), Vector3(0.0, 0.0, 0.16), C_PAINT)
		pz += 1.95
	s.more = M_DETAIL
	for dz: float in [z_f + 1.05, z_r - 1.05]:
		if absf(dz) > 6.0:
			s.box(Vector3(0.0, 2.12, dz), Vector3(1.382, 0.0, 0.0), Vector3(0.0, 1.02, 0.0), Vector3(0.0, 0.0, 0.44), C_PAINT)
	s.more = 0.0
	# Upper cantrail fascia above windows.
	s.box(Vector3(0.0, 3.18, z_mid), Vector3(1.37, 0.0, 0.0), Vector3(0.0, 0.24, 0.0), Vector3(0.0, 0.0, z_half), C_PAINT)
	# Contoured arched roof (beveled shoulders + crown + HVAC pods).
	for sd: float in [-1.0, 1.0]:
		s.quad(Vector3(sd * 1.37, 3.42, z_f), Vector3(sd * 1.37, 3.42, z_r),
				Vector3(sd * 1.14, 3.68, z_r), Vector3(sd * 1.14, 3.68, z_f),
				Vector2(0, 0), Vector2(z_r - z_f, 0), Vector2(z_r - z_f, 0.38), Vector2(0, 0.38), C_METAL)
		s.quad(Vector3(sd * 1.14, 3.68, z_f), Vector3(sd * 1.14, 3.68, z_r),
				Vector3(sd * 0.55, 3.78, z_r), Vector3(sd * 0.55, 3.78, z_f),
				Vector2(0, 0), Vector2(z_r - z_f, 0), Vector2(z_r - z_f, 0.6), Vector2(0, 0.6), C_METAL)
	s.quad(Vector3(-0.55, 3.78, z_f), Vector3(-0.55, 3.78, z_r),
			Vector3(0.55, 3.78, z_r), Vector3(0.55, 3.78, z_f),
			Vector2(0, 0), Vector2(z_r - z_f, 0), Vector2(z_r - z_f, 1.1), Vector2(0, 1.1), C_METAL)
	# Roof HVAC pods (clear of pantograph zone).
	for hz: float in [-2.0, 3.5]:
		if hz > z_f + 1.5 and hz < z_r - 1.5:
			s.box(Vector3(0.0, 3.84, hz), Vector3(0.72, 0.0, 0.0), Vector3(0.0, 0.09, 0.0), Vector3(0.0, 0.0, 1.15), C_METAL)
	# End caps: sloped driving cab nose or rubber corridor gangway bellows.
	if cab_front:
		_add_cab_nose(s, -1.0, head_front, false)
	else:
		s.box(Vector3(0.0, 2.25, z_f), Vector3(1.36, 0.0, 0.0), Vector3(0.0, 1.25, 0.0), Vector3(0.0, 0.0, 0.06), C_METAL)
		s.box(Vector3(0.0, 2.20, z_f - 0.18), Vector3(0.84, 0.0, 0.0), Vector3(0.0, 1.12, 0.0), Vector3(0.0, 0.0, 0.18), C_METAL)
	if cab_rear:
		_add_cab_nose(s, 1.0, false, tail_rear)
	else:
		s.box(Vector3(0.0, 2.25, z_r), Vector3(1.36, 0.0, 0.0), Vector3(0.0, 1.25, 0.0), Vector3(0.0, 0.0, 0.06), C_METAL)
		s.box(Vector3(0.0, 2.20, z_r + 0.18), Vector3(0.84, 0.0, 0.0), Vector3(0.0, 1.12, 0.0), Vector3(0.0, 0.0, 0.18), C_METAL)
	if with_panto:
		_add_pantograph(s, -5.2)
	var mesh := ArrayMesh.new()
	s.commit_mesh(mesh, _mat_track)
	# Soft dark ground contact shadow quad underneath the carriage (`_mat_shadow`).
	var sh := Surf.new()
	sh.more = 10.0
	sh.quad(Vector3(-1.75, 0.03, -11.1), Vector3(1.75, 0.03, -11.1),
			Vector3(1.75, 0.03, 11.1), Vector3(-1.75, 0.03, 11.1),
			Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), 10.0, 1.0)
	sh.commit_mesh(mesh, _mat_shadow)
	return mesh


func _mesh_tri_count(mesh: ArrayMesh) -> int:
	var total := 0
	for si in mesh.get_surface_count():
		var idx: PackedInt32Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX]
		total += idx.size() / 3
	return total


## Builds the passing train on the adjacent track and our own train's 4 visible exterior carriages ahead & behind.
func _build_passer() -> void:
	_veh_root = Node3D.new()
	_veh_root.name = "RailVehicles"
	road._world.add_child(_veh_root)
	_veh_ox = float(road._px[0])
	_veh_oz = float(road._pz[0])
	_veh_root.position = Vector3(_veh_ox - road._rebase_x, 0.0, _veh_oz - road._rebase_z)
	_veh_chunk = [_veh_root, _veh_ox, _veh_oz]
	road._chunks.append(_veh_chunk)
	var has_wires := not (road._head["rail"].get("wires", []) as Array).is_empty() or masts > 0
	_mesh_lead = _make_coach_mesh(true, false, false, true, false)
	_mesh_mid = _make_coach_mesh(false, false, false, false, false)
	_mesh_mid_panto = _make_coach_mesh(false, false, has_wires, false, false)
	_mesh_rear = _make_coach_mesh(false, true, false, false, true)
	var pass_meshes: Array[ArrayMesh] = [_mesh_lead, _mesh_mid_panto, _mesh_mid, _mesh_rear]
	for i in PASS_CARS:
		var mi := MeshInstance3D.new()
		mi.name = "Passing_%d" % i
		mi.mesh = pass_meshes[i % pass_meshes.size()]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visible = false
		mi.add_to_group("env_outside")
		_veh_root.add_child(mi)
		_pass_cars.append(mi)
		triangles += _mesh_tri_count(mi.mesh)
	# Own-train exterior carriages: 2 ahead (+1, +2) and 2 behind (-1, -2) our viewer's carriage.
	var own_meshes: Array[ArrayMesh] = [_mesh_rear, _mesh_mid, _mesh_mid_panto, _mesh_lead]
	for idx in OWN_SLOTS.size():
		var mi := MeshInstance3D.new()
		mi.name = "OwnCar_%d" % idx
		mi.mesh = own_meshes[idx]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visible = false
		mi.add_to_group("env_outside")
		_veh_root.add_child(mi)
		_own_cars.append(mi)
		triangles += _mesh_tri_count(mi.mesh)


## Keeps `_veh_root` anchored near our train so local carriage coordinates retain sub-millimetre float precision
## and automatically follow `hillroad.gd` rebases with zero 1-frame pop.
func _ensure_veh_anchor(s: float) -> void:
	if _veh_root == null:
		return
	var p := _pt(s / float(road._step), 0.0, 0.0, 0.0, 0.0)
	if absf(p.x - _veh_ox) > 600.0 or absf(p.z - _veh_oz) > 600.0:
		var delta := Vector3(_veh_ox - p.x, 0.0, _veh_oz - p.z)
		_veh_ox = p.x
		_veh_oz = p.z
		_veh_chunk[1] = _veh_ox
		_veh_chunk[2] = _veh_oz
		_veh_root.position = Vector3(_veh_ox - road._rebase_x, 0.0, _veh_oz - road._rebase_z)
		for child: Node in _veh_root.get_children():
			if child is Node3D:
				(child as Node3D).position += delta


## Places the 4 visible own-train carriages along the real track curve at +/-1, +/-2 coach lengths from `s`,
## strictly outside [-12 m, +12 m] around the viewer's carriage, with exact local heading, pitch & tunnel daylight.
func _update_own_train(s: float, dir: float) -> void:
	if _own_cars.is_empty():
		return
	_ensure_veh_anchor(s)
	var step: float = road._step
	for idx in OWN_SLOTS.size():
		var k := OWN_SLOTS[idx]
		var at := s + float(k) * PASS_CAR * dir
		var mi := _own_cars[idx]
		if at < 15.0 or at > road._length - 15.0:
			mi.visible = false
			continue
		var p_front := _pt((at + 7.2 * dir) / step, 0.0, 0.0, _veh_ox, _veh_oz)
		var p_rear := _pt((at - 7.2 * dir) / step, 0.0, 0.0, _veh_ox, _veh_oz)
		var mid := (p_front + p_rear) * 0.5
		mi.visible = true
		mi.transform = Transform3D(_basis_along(p_front - p_rear), mid)
		mi.set_instance_shader_parameter("car_daylight", smooth_day_at(at))
		mi.set_instance_shader_parameter("car_elev", mid.y)


## Runs the train on the other track: now and then one comes the other way and goes by. `s`, `dir`: where our train
## is and which way it goes; `moving`: whether time runs.
func step_passer(dt: float, s: float, dir: float, moving: bool) -> void:
	_last_s = s
	_last_dir = dir
	if _pass_cars.is_empty() or single:
		return
	var step: float = road._step
	if not _pass_on:
		_pass_near = move_toward(_pass_near, 0.0, dt)
		if moving:
			_pass_in -= dt
		if _pass_in > 0.0:
			return
		# It starts 900 m ahead in the open and comes towards us.
		_pass_dir = -dir
		_pass_s = s + dir * 900.0
		_pass_in = lerpf(PASS_EVERY.x, PASS_EVERY.y, randf())
		if _pass_s < 200.0 or _pass_s > road._length - 200.0:
			return
		_pass_on = true
		passes += 1
	elif moving:
		_pass_s += _pass_dir * PASS_SPEED * dt
	# Gone when its last carriage is 500 m behind us, or off the line.
	var behind := (s - _pass_s) * dir
	if behind > 500.0 + PASS_CARS * PASS_CAR or _pass_s < 30.0 or _pass_s > road._length - 30.0:
		_pass_on = false
		for mi: MeshInstance3D in _pass_cars:
			mi.visible = false
		return
	_ensure_veh_anchor(s)
	var nearest := 1e9
	for i in PASS_CARS:
		var at := _pass_s - _pass_dir * (i + 0.5) * PASS_CAR
		var mi := _pass_cars[i]
		if at < 15.0 or at > road._length - 15.0:
			mi.visible = false
			continue
		var p_front := _pt((at + 7.2 * _pass_dir) / step, other * APART, 0.0, _veh_ox, _veh_oz)
		var p_rear := _pt((at - 7.2 * _pass_dir) / step, other * APART, 0.0, _veh_ox, _veh_oz)
		var mid := (p_front + p_rear) * 0.5
		mi.visible = true
		mi.transform = Transform3D(_basis_along(p_front - p_rear), mid)
		mi.set_instance_shader_parameter("car_daylight", smooth_day_at(at))
		mi.set_instance_shader_parameter("car_elev", mid.y)
		nearest = minf(nearest, absf(at - s))
	_pass_near = clampf(1.0 - (nearest - PASS_CAR * 0.5) / 60.0, 0.0, 1.0)


func passing_level() -> float:
	return _pass_near


## Room-space position of the passing train relative to the viewer's seat for spatialised pass-by audio:
## `x` is lateral offset (< 0 left of seat, > 0 right of seat), `z` is longitudinal offset (< 0 ahead, > 0 behind).
func passing_pos_room() -> Dictionary:
	if not _pass_on:
		return {"active": false, "x": 0.0, "z": 0.0, "level": 0.0}
	var seat_left := float(road.params.get("seat_left", 0.93)) if road != null else 0.93
	var x := other * _last_dir * APART + seat_left
	var mid_s := _pass_s - _pass_dir * (PASS_CARS * PASS_CAR * 0.5)
	var z := -(mid_s - _last_s) * _last_dir
	return {"active": true, "x": x, "z": z, "level": _pass_near}


# --- The stops --------------------------------------------------------------------------------------------------------

## The station to stop at next going `dir` from `s` (metres along): its index, or -1.
func next_station(s: float, dir: float) -> int:
	var step: float = road._step
	var best := -1
	var best_d := 1e18
	for k in stations.size():
		if k == _left or not calls_at(k):
			continue
		var d := (int(stations[k][1]) * step - s) * dir
		if d > -3.0 and d < best_d:
			best_d = d
			best = k
	return best


## The train stops at station k.
func calls_at(k: int) -> bool:
	return calls.is_empty() or k == 0 or k == stations.size() - 1 or calls.has(str(stations[k][0]))


## The first and last stations' places (metres along): the train runs between them.
func ends() -> Vector2:
	var step: float = road._step
	if stations.is_empty():
		return Vector2(40.0, road._length - 40.0)
	return Vector2(int(stations[0][1]) * step, int(stations[stations.size() - 1][1]) * step)


## The train stands at an end of the line.
func at_end() -> bool:
	return dwell > 0.0 and (at_station == 0 or at_station == stations.size() - 1)


## The speed the next stop allows at `s` going `dir` (and no more than `want`): braking in time to stand at it.
func want_speed(want: float, s: float, dir: float) -> float:
	if dwell > 0.0:
		return 0.0
	var k := next_station(s, dir)
	if k < 0:
		return want
	var d := maxf((int(stations[k][1]) * road._step - s) * dir, 0.0)
	return minf(want, sqrt(2.0 * BRAKE * 0.85 * d) + (0.25 if d > 0.4 else 0.0))


## The cruising speed that brings the train into a terminus as `remaining` seconds run out: the line run once, or
## there and back, or more, whichever number of runs asks a speed nearest `line` (and within `lo` to `hi`); `line`
## when none does. A run's time is its length at the speed (less where a bend holds the train back: `bend`, the
## road's bend_g), the standing at each station called at and at each end, and what each stop costs in braking and
## pulling away. The number of runs once chosen is kept while its speed stays within the limits, so the speed does
## not jump between two that suit as well.
func pace_speed(line: float, s: float, dir: float, remaining: float, lo: float, hi: float, bend: float) -> float:
	var e := ends()
	var length := e.y - e.x
	if length < 100.0 or remaining < 20.0 or hi <= lo:
		return line
	if _pace_times.is_empty() or not is_equal_approx(bend, _pace_bend):
		_pace_build(bend)
	var step: float = road._step
	var per_run := 0
	var ahead := 0
	for k in range(1, stations.size() - 1):
		if not calls_at(k):
			continue
		per_run += 1
		if (int(stations[k][1]) * step - s) * dir > 3.0:
			ahead += 1
	var lost := 0.5 * (1.0 / (BRAKE * 0.85) + 1.0 / ACCEL)
	var from := minf(s, e.y) if dir > 0.0 else e.x
	var to := e.y if dir > 0.0 else maxf(s, e.x)
	var speeds := {}
	for n in range(1, 17):
		var stops := ahead + (n - 1) * per_run
		var fixed := stops * DWELL + (n - 1) * END_DWELL + maxf(dwell, 0.0) - remaining
		# The time over is less the faster the train: the speed that leaves none, by halving.
		if fixed + _pace_run(from, to, e, n, lo) + (stops + n) * lost * lo < 0.0:
			continue
		if fixed + _pace_run(from, to, e, n, hi) + (stops + n) * lost * hi > 0.0:
			continue
		var v0 := lo
		var v1 := hi
		for _i in 12:
			var v := (v0 + v1) * 0.5
			if fixed + _pace_run(from, to, e, n, v) + (stops + n) * lost * v > 0.0:
				v0 = v
			else:
				v1 = v
		speeds[n] = (v0 + v1) * 0.5
	if speeds.has(pace_runs):
		return speeds[pace_runs]
	var best := line
	var off := 1e9
	pace_runs = 0
	for n: int in speeds:
		if absf(float(speeds[n]) - line) < off:
			off = absf(float(speeds[n]) - line)
			best = speeds[n]
			pace_runs = n
	return best


## The seconds moving for the rest of this run (`from` to `to`) and `n - 1` whole runs more, cruising at `v`.
func _pace_run(from: float, to: float, e: Vector2, n: int, v: float) -> float:
	return _pace_time(from, to, v) + (n - 1) * _pace_time(e.x, e.y, v)


## The seconds from `a` to `b` along the line (a < b) cruising at `v`, the bends allowed for.
func _pace_time(a: float, b: float, v: float) -> float:
	var top := PACE_SPEEDS.size() - 1
	var j := 0
	while j < top - 1 and float(PACE_SPEEDS[j + 1]) < v:
		j += 1
	var n: int = (_pace_times[0] as PackedFloat32Array).size() - 1
	var ia := clampi(int(a / float(road._step)), 0, n)
	var ib := clampi(int(b / float(road._step)), 0, n)
	var t0: float = _pace_times[j][ib] - _pace_times[j][ia]
	var t1: float = _pace_times[j + 1][ib] - _pace_times[j + 1][ia]
	return lerpf(t0, t1, clampf((v - float(PACE_SPEEDS[j])) / (float(PACE_SPEEDS[j + 1]) - float(PACE_SPEEDS[j])), 0.0, 1.0))


## For each of PACE_SPEEDS, the seconds from the route's start to each of its points at that cruise.
func _pace_build(bend: float) -> void:
	_pace_bend = bend
	_pace_times = []
	var n: int = road._n
	var step: float = road._step
	for v: float in PACE_SPEEDS:
		var times := PackedFloat32Array()
		times.resize(n + 1)
		var t := 0.0
		for i in n:
			var kap := absf(float(road._kappa[i]))
			t += step / (minf(v, sqrt(bend / kap)) if kap > 0.0005 else v)
			times[i + 1] = t
		_pace_times.append(times)


func _queue_knock(speed: float, loud: float, rear_chance := 1.0) -> void:
	_knock_due.append([0.0, loud + _knock_rng.randf_range(-1.6, 1.6)])
	_knock_due.append([AXLES / speed, loud - 1.0 + _knock_rng.randf_range(-1.6, 1.6)])
	if speed > 4.0 and (rear_chance >= 1.0 or _knock_rng.randf() < rear_chance):
		_knock_due.append([BOGIES / speed, loud - 6.0 + _knock_rng.randf_range(-1.6, 1.6)])
		_knock_due.append([(BOGIES + AXLES) / speed, loud - 7.0 + _knock_rng.randf_range(-1.6, 1.6)])


## Runs the stops (the film playing, or the pre-show). Returns 1 when the train, having stood at an end of the
## line, turns back.
func step(dt: float, s: float, dir: float, speed: float, running: bool, schedule := {}) -> int:
	_last_s = s
	_last_dir = dir
	_last_speed = speed
	var step_m: float = road._step
	var i := clampi(int(s / step_m), 0, kind.size() - 1)
	# The wheels over the joints: the regular 18.29 m beat fades out at high speed (welded rail) while the running
	# sound rises to carry the speed, leaving only occasional irregular knocks (welds, points) at random distances.
	var beat_fade := clampf((speed - _fade_lo) / maxf(_fade_hi - _fade_lo, 0.1), 0.0, 1.0)
	_running_boost = move_toward(_running_boost, beat_fade * RUNNING_BOOST_DB, dt * 1.5)
	var joint := floori(s / RAIL_LENGTH)
	if joint != _joint:
		if _joint != -1000000 and speed > 0.6 and beat_fade < 0.99:
			var loud := lerpf(-10.0, 0.0, clampf(speed / 24.0, 0.0, 1.0)) - 18.0 * beat_fade * beat_fade
			_queue_knock(speed, loud)
		_joint = joint
	if speed > 0.6 and beat_fade >= 0.5:
		_weld_left -= speed * dt
		if _weld_left <= 0.0:
			_weld_left = _knock_rng.randf_range(WELD_EVERY.x, WELD_EVERY.y)
			var weld_db := lerpf(-5.5, -1.5, _knock_rng.randf())
			_queue_knock(speed, weld_db, 0.5)
	for k in range(_knock_due.size() - 1, -1, -1):
		_knock_due[k][0] = float(_knock_due[k][0]) - dt
		if float(_knock_due[k][0]) <= 0.0:
			knocks.append(float(_knock_due[k][1]))
			knock_count += 1
			_knock_due.remove_at(k)
	# Distance-locked tunnel transition over ~25 m across each portal, safety-capped <= 1/0.18 s^-1 for teleports.
	var target_tunnel := 1.0 - smooth_day_at(s)
	_tunnel_now = move_toward(_tunnel_now, target_tunnel, dt / 0.18)
	_bridge_now = move_toward(_bridge_now, 1.0 if kind[i] == 2 else 0.0, dt / 0.5)
	# The horn before a tunnel: once for each, as its mouth comes within 350 m.
	for k in spans.size():
		if int(spans[k][0]) != 1 or k == _horn_for:
			continue
		var mouth := (int(spans[k][1]) if dir > 0.0 else int(spans[k][2])) * step_m
		var ahead := (mouth - s) * dir
		if ahead > 250.0 and ahead < 350.0 and speed > 8.0:
			_horn_for = k
			horns += 1
			events.append("train_horn")
	# Level crossing bell trigger: fires once when passing within 20 m of a crossing at > 3 m/s (separate from events).
	if speed > 3.0:
		for cx_i in _crossings.size():
			if _bell_rung.has(cx_i):
				continue
			if absf(s - float(_crossings[cx_i]) * step_m) < BELL_REACH:
				_bell_rung[cx_i] = true
				_crossing_bell = true
				break
	for cx_i: int in _bell_rung.keys():
		if absf(s - float(_crossings[cx_i]) * step_m) > BELL_FORGET:
			_bell_rung.erase(cx_i)
	_update_own_train(s, dir)
	_update_signals(s, dir)
	if not schedule.is_empty():
		calls = schedule.calls
		if at_station != schedule.station:
			_doors_done = false
		at_station = schedule.station
		dwell = schedule.dwell
		_left = -1
		if dwell <= 0.0:
			return 0
		running = false
	if dwell > 0.0:
		if running:
			dwell -= dt
		if dwell < 7.0 and not _doors_done:
			_doors_done = true
			door_calls += 1
			events.append("train_doors")
		if dwell <= 0.0:
			dwell = 0.0
			_left = at_station
			var was := at_station
			at_station = -1
			if was == 0 or was == stations.size() - 1:
				var e := ends()
				if (was == 0 and dir < 0.0) or (was == stations.size() - 1 and dir > 0.0) or is_equal_approx(e.x, e.y):
					pace_runs = maxi(pace_runs - 1, 0)
					_bell_rung.clear()
					_sig_dir = 0.0
					_last_dir = -dir
					_update_own_train(s, -dir)
					_update_signals(s, -dir)
					return 1
		return 0
	var k := next_station(s, dir)
	if k >= 0 and speed < 0.35 and absf(int(stations[k][1]) * step_m - s) < 2.5:
		at_station = k
		dwell = END_DWELL if (k == 0 or k == stations.size() - 1) else DWELL
		_doors_done = false
	return 0


## The knocks since the last call (and none are kept).
func take_knocks() -> Array[float]:
	var out := knocks
	knocks = []
	return out


## The events since the last call (and none are kept).
func take_events() -> Array[String]:
	var out := events
	events = []
	return out


## Returns true once when the train passes within 20 m of a level crossing while moving > 3 m/s.
func take_crossing_bell() -> bool:
	var out := _crossing_bell
	_crossing_bell = false
	return out


## Starts standing at the station nearest `s` (the journey's beginning, a jump along the line).
func stand_at(s: float, seconds: float) -> void:
	_left = -1
	at_station = -1
	dwell = 0.0
	_bell_rung.clear()
	_crossing_bell = false
	_sig_dir = 0.0
	_last_s = s
	_last_dir = float(road._dir) if road != null else 1.0
	_last_speed = 0.0
	_tunnel_now = 1.0 - smooth_day_at(s)
	for k in stations.size():
		if absf(int(stations[k][1]) * road._step - s) < 3.0:
			at_station = k
			dwell = seconds
			_doors_done = seconds < 7.0
	_update_own_train(_last_s, _last_dir)
	_update_signals(_last_s, _last_dir)


func tunnel_level() -> float:
	return _tunnel_now


func bridge_level() -> float:
	return _bridge_now


## Extra dB for the carriage's running bed where the regular rail-joint beat has faded out at speed.
func running_boost_db() -> float:
	return _running_boost


## Railway route summary for the route map (`route_map.gd`): stations with calling status,
## bridge/viaduct (kind 0) and tunnel (kind 1) spans in metres, and live next-stop distance/ETA/dwell state.
func route_summary() -> Dictionary:
	var step_m: float = float(road._step) if road != null else 5.0
	var st_out: Array = []
	for k in stations.size():
		var st: Array = stations[k]
		st_out.append({
			"name": str(st[0]),
			"s": float(int(st[1])) * step_m,
			"calls": calls_at(k),
		})
	var sp_out: Array = []
	for sp: Array in spans:
		sp_out.append({
			"kind": 1 if int(sp[0]) == 1 else 0,
			"s0": float(int(sp[1])) * step_m,
			"s1": float(int(sp[2])) * step_m,
		})
	var next_stop := {
		"name": "",
		"s": 0.0,
		"dist_m": 0.0,
		"eta_s": 0.0,
		"dwelling": false,
		"dwell_left": 0.0,
	}
	if at_station >= 0 and dwell > 0.0 and at_station < stations.size():
		next_stop = {
			"name": str(stations[at_station][0]),
			"s": float(int(stations[at_station][1])) * step_m,
			"dist_m": 0.0,
			"eta_s": 0.0,
			"dwelling": true,
			"dwell_left": maxf(dwell, 0.0),
		}
	elif not stations.is_empty():
		var nk := next_station(_last_s, _last_dir)
		var eff_dir := _last_dir
		if nk < 0:
			nk = next_station(_last_s, -_last_dir)
			eff_dir = -_last_dir
		if nk >= 0:
			var stop_s := float(int(stations[nk][1])) * step_m
			var dist_m := maxf((stop_s - _last_s) * eff_dir, 0.0)
			var cruise := float(road.params.get("cruise_mph", 60.0)) * 0.44704 if road != null else 26.8
			if road != null and float(road.paced_mph) > 1.0:
				cruise = float(road.paced_mph) * 0.44704
			var eta_s := 0.0
			if dist_m > 1.0:
				var brake_d := _last_speed * _last_speed / (2.0 * BRAKE * 0.85)
				if dist_m < brake_d + 10.0 and _last_speed > 0.5:
					eta_s = 2.0 * dist_m / maxf(_last_speed, 0.5)
				else:
					var v_est := minf(maxf(_last_speed, cruise * 0.75), maxf(cruise, 5.0))
					eta_s = dist_m / maxf(v_est, 1.0) + 0.5 * v_est / (BRAKE * 0.85)
			next_stop = {
				"name": str(stations[nk][0]),
				"s": stop_s,
				"dist_m": dist_m,
				"eta_s": eta_s,
				"dwelling": false,
				"dwell_left": 0.0,
			}
	return {
		"stations": st_out,
		"spans": sp_out,
		"next_stop": next_stop,
	}
