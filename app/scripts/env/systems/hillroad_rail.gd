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

const GAUGE := 1.435
## The second track's middle from ours.
const APART := 3.4
## Half the ballast's top, from a track's middle.
const BALLAST := 2.3
## A double-track bore: half its width, its springing and its crown over the rail.
const BORE := 4.9
const SPRING := 3.2
const CROWN := 6.6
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
const CHUNK := 80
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
## A train on the other track: its carriages, a carriage's length, its speed (m/s), the seconds between two.
const PASS_CARS := 4
const PASS_CAR := 23.0
const PASS_SPEED := 24.0
const PASS_EVERY := Vector2(240.0, 520.0)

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

var _mat_track: ShaderMaterial
var _mat_tunnel: ShaderMaterial
var _mat_stone: ShaderMaterial
var _mat_brick: ShaderMaterial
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
## What has just happened that a room may sound (hillroad.gd plays the sound bed of that id, where the room has
## one): "train_horn" 350 m before a tunnel's mouth, "train_doors" 7 s before the train leaves a station.
var events: Array[String] = []
var _horn_for := -1
var horns := 0
var door_calls := 0
var _doors_done := false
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
	## signal's face showing green, yellow, red; 4 a milepost's yellow paint; 5 white paint.
	var more := 0.0

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2,
			code := 0.0, light := 1.0) -> void:
		var k := v.size()
		var nn := (b - a).cross(d - a)
		nn = nn.normalized() if nn.length_squared() > 1e-12 else Vector3.UP
		# A face is drawn from both sides; its normal is the one that looks up or, upright, as it was wound.
		if nn.y < -0.01:
			nn = -nn
		v.append_array(PackedVector3Array([a, b, cc, d]))
		n.append_array(PackedVector3Array([nn, nn, nn, nn]))
		uv.append_array(PackedVector2Array([ua, ub, uc, ud]))
		var col := Color(code / 10.0, light, more / 10.0, 1.0)
		c.append_array(PackedColorArray([col, col, col, col]))
		idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))

	## A box from its middle, half sizes along three axes (the faces' UVs in metres).
	func box(mid: Vector3, ax: Vector3, ay: Vector3, az: Vector3, code: float) -> void:
		for s: float in [-1.0, 1.0]:
			for f: Array in [[ax, ay, az], [ay, az, ax], [az, ax, ay]]:
				var o: Vector3 = mid + (f[0] as Vector3) * s
				var p: Vector3 = f[1]
				var q: Vector3 = f[2]
				quad(o - p - q, o + p - q, o + p + q, o - p + q, Vector2(0, 0), Vector2(p.length() * 2.0, 0),
						Vector2(p.length() * 2.0, q.length() * 2.0), Vector2(0, q.length() * 2.0), code)

	func commit(mesh: ArrayMesh, mat: Material) -> int:
		if idx.is_empty():
			return 0
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		return idx.size() / 3


func setup(p_road: Node) -> void:
	road = p_road
	var head: Dictionary = road._head["rail"]
	spans = head.get("spans", [])
	stations = head.get("stations", [])
	# A line that never was writes its own names on the real line's stations (the profile's "station_names").
	var prof: Dictionary = road.PROFILES.get(str(road.params.get("route", "")), {})
	var renamed: Dictionary = prof.get("station_names", {})
	for st: Array in stations:
		st[0] = renamed.get(str(st[0]), st[0])
	var track_kind := str(prof.get("rail_track", "mixed"))
	var fade_mph: Vector2 = JOINT_FADE_MPH.get(track_kind, JOINT_FADE_MPH["mixed"])
	_fade_lo = fade_mph.x * 0.44704
	_fade_hi = fade_mph.y * 0.44704
	_knock_rng.seed = 1959
	_weld_left = _knock_rng.randf_range(WELD_EVERY.x, WELD_EVERY.y)
	over = head.get("over", [])
	var n: int = road._n
	kind.resize(n)
	kind.fill(0)
	for sp: Array in spans:
		for i in range(int(sp[1]), mini(int(sp[2]), n - 1) + 1):
			kind[i] = int(sp[0])
	day.resize(n)
	day.fill(1.0)
	for sp: Array in spans:
		if int(sp[0]) != 1:
			continue
		var a := maxi(int(sp[1]) - MOUTH, 1)
		var b := mini(int(sp[2]) + MOUTH, n - 2)
		for i in range(a, b + 1):
			day[i] = clampf(1.0 - mini(i - a, b - i) * float(road._step) / 45.0, 0.0, 1.0)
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
	for m: ShaderMaterial in [_mat_track, _mat_tunnel, _mat_stone, _mat_brick]:
		road._light_material(m)
	var n: int = road._n
	for c0 in range(0, n - 1, CHUNK):
		_build_track(c0, mini(c0 + CHUNK, n - 1))
	for sp: Array in spans:
		if int(sp[0]) == 1:
			_build_tunnel(int(sp[1]), int(sp[2]))
		else:
			_build_bridge(int(sp[1]), int(sp[2]))
	for k in stations.size():
		_build_station(k)
	for o: Array in over:
		_build_over(int(o[0]))
	_place_signals()
	for c0 in range(0, n - 1, CHUNK):
		_build_lineside(c0, mini(c0 + CHUNK, n - 1))
	for w: Array in road._head["rail"].get("wires", []):
		for c0 in range(int(w[0]), int(w[1]), CHUNK):
			_build_wires(c0, mini(c0 + CHUNK, int(w[1])))
	_build_passer()
	road.triangles += triangles


func _open(i: int) -> bool:
	return kind_at(i) == 0


## Whether a lineside wall stands at a point: in the open, away from the platforms, the mouths and the road bridges.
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
		for tc: float in [0.0, other * APART]:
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
			if _walled(i) and _walled(i - 1):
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
	var mesh := ArrayMesh.new()
	triangles += s.commit(mesh, _mat_track)
	triangles += walls.commit(mesh, road._mat_wall)
	triangles += land.commit(mesh, road._mat_land)
	road._add(mesh, ox, oz, "Track_%d" % c0)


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
		var mesh := ArrayMesh.new()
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
		road._add(mesh, ox, oz, "Tunnel_%d" % c0)


func _build_bridge(i0: int, i1: int) -> void:
	var n: int = road._n
	var step: float = road._step
	var c := centre()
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
	var length := (i1 - i0) * step
	var deep := 0.0
	for i in range(i0, i1 + 1):
		deep = maxf(deep, -_ground_rel(float(i), c))
	var face := BORE + 0.45
	if length >= 40.0 and deep >= 6.0:
		# A viaduct: piers and round arches of about 14 m.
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
			# Under the arch, and the piers' faces along the line.
			for m in ARCH_STEPS:
				var u0 := -1.0 + 2.0 * m / ARCH_STEPS
				var u1 := -1.0 + 2.0 * (m + 1) / ARCH_STEPS
				var y0 := spring + radius * sqrt(maxf(1.0 - u0 * u0, 0.0))
				var y1 := spring + radius * sqrt(maxf(1.0 - u1 * u1, 0.0))
				var fa := mid + u0 * radius / step
				var fb := mid + u1 * radius / step
				s.quad(_pt(fa, c - face_l, y0, ox, oz), _pt(fb, c - face_l, y1, ox, oz), _pt(fb, c + face_r, y1, ox, oz), _pt(fa, c + face_r, y0, ox, oz),
						Vector2(0.0, fa * step / STONE), Vector2(0.0, fb * step / STONE), Vector2(face_l + face_r, fb * step / STONE),
						Vector2(face_l + face_r, fa * step / STONE))
			for e: Array in [[f0 + pier, g0], [f1 - pier, g1]]:
				var fp: float = e[0]
				var gp: float = e[1]
				s.quad(_pt(fp, c - face_l, gp, ox, oz), _pt(fp, c + face_r, gp, ox, oz), _pt(fp, c + face_r, spring, ox, oz), _pt(fp, c - face_l, spring, ox, oz),
						Vector2(0.0, gp / STONE), Vector2(face_l + face_r, gp / STONE), Vector2(face_l + face_r, spring / STONE), Vector2(0.0, spring / STONE))
	else:
		# A short bridge: a wall down to the ground either side.
		for i in range(i0, i1):
			for sd: float in [-1.0, 1.0]:
				var x := c + sd * (face + wide(i, sd))
				var xb := c + sd * (face + wide(i + 1, sd))
				var g0 := minf(_ground_rel(float(i), x), -1.7) - 1.0
				var g1 := minf(_ground_rel(float(i + 1), xb), -1.7) - 1.0
				s.quad(_pt(float(i), x, g0, ox, oz), _pt(float(i + 1), xb, g1, ox, oz), _pt(float(i + 1), xb, -1.7, ox, oz),
						_pt(float(i), x, -1.7, ox, oz), Vector2(i * step, g0 / STONE), Vector2((i + 1) * step, g1 / STONE),
						Vector2((i + 1) * step, 0.0), Vector2(i * step, 0.0))
	var mesh := ArrayMesh.new()
	var mid_p := _pt(float((i0 + i1) / 2), 0.0, 0.0, 0.0, 0.0)
	triangles += s.commit(mesh, _mat_brick if road.cover_at(mid_p.x, mid_p.z) == road.BUILT else _mat_stone)
	road._add(mesh, ox, oz, "Bridge_%d" % i0)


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


## Whether a post can stand beside the line at a point: in the open and not at a platform.
func _lineside_clear(i: int) -> bool:
	if not _open(i) or not _open(i + 1):
		return false
	for st: Array in stations:
		if i >= int(st[3]) - 1 and i <= int(st[4]) + 1:
			return false
	return true


## The line's furniture from the point c0 to c1, on the outside of our track: the signals (a post, a black head,
## its face with the three lamps, one lit) and a yellow milepost every quarter mile.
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
		# The face looks at the train that comes to it.
		var face := -along * way
		s.box(foot + Vector3(0, 2.2, 0), along * 0.07, Vector3(0, 2.2, 0), across * 0.07, C_METAL)
		var head := foot + Vector3(0, 4.95, 0)
		s.box(head, along * 0.13, Vector3(0, 0.62, 0), across * 0.21, C_METAL)
		# A backboard a little wider, and a hood's lip over the face.
		s.box(head - face * 0.14, along * 0.01, Vector3(0, 0.74, 0), across * 0.33, C_METAL)
		s.more = 3.0 if int(sg[2]) == 3 else float(sg[2])
		var c := head + face * 0.135
		var w := across * 0.19
		var h := Vector3(0, 0.57, 0)
		s.quad(c - w - h, c + w - h, c + w + h, c - w + h, Vector2(0, 0), Vector2(1, 0), Vector2(1, 3), Vector2(0, 3), C_METAL)
		s.more = 0.0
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
	if s.idx.is_empty():
		return
	var mesh := ArrayMesh.new()
	triangles += s.commit(mesh, _mat_track)
	road._add(mesh, ox, oz, "Lineside_%d" % c0)


## The overhead wires from the point c0 to c1: a mast each side every MAST_EVERY points with a beam between them
## (none in a tunnel), and over each track a contact wire with the wire it hangs from above it.
func _build_wires(c0: int, c1: int) -> void:
	var ox := float(road._px[c0])
	var oz := float(road._pz[c0])
	var s := Surf.new()
	var lo := minf(other * APART, 0.0)
	var hi := maxf(other * APART, 0.0)
	var first := int(ceilf(float(c0) / MAST_EVERY)) * MAST_EVERY
	for i in range(first, c1 + 1, MAST_EVERY):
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
	# The wires: a ribbon each, on edge. The upper one sags between the masts.
	for i in range(c0, c1):
		# Each track from this point to the next: [metres right here, there].
		var runs: Array = [[0.0, 0.0], [other * APART, other * APART]]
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
			var up := Vector3(0, 0.03, 0)
			s.quad(p0, p1, p1 + up, p0 + up, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), C_METAL)
			if kind_at(i) != 1:
				var t0 := fposmod(float(i), MAST_EVERY) / MAST_EVERY
				var t1 := t0 + 1.0 / MAST_EVERY
				var sag0 := 1.1 * (1.0 - 4.0 * t0 * (1.0 - t0) * 0.75)
				var sag1 := 1.1 * (1.0 - 4.0 * t1 * (1.0 - t1) * 0.75)
				var q0 := p0 + Vector3(0, sag0, 0)
				var q1 := p1 + Vector3(0, sag1, 0)
				s.quad(q0, q1, q1 + up, q0 + up, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), C_METAL)
	var mesh := ArrayMesh.new()
	triangles += s.commit(mesh, _mat_track)
	road._add(mesh, ox, oz, "Wires_%d" % c0)


## Every track at a point, metres right of ours: ours, the second, the others.
func all_tracks(i: int) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, other * APART])
	out.append_array(tracks_at(i))
	return out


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
				_name_board(group, str(st[0]), float(p0 + j), (lefts[j] + rights[j]) * 0.5, -signf(centre), ox, oz)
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
			_name_board(group, str(st[0]), f, back - out * 0.3, -out, ox, oz)
	# A footbridge near the station's first end, stairs down each platform towards its middle.
	if not large and i1 - i0 >= 14:
		var fx: Array[float] = [-other * 4.3, other * (APART + 4.3)]
		fx.sort()
		_footbridge(s, float(i0) + 2.6, fx, true, 1.0, ox, oz)
	var mesh := ArrayMesh.new()
	triangles += s.commit(mesh, _mat_track)
	road._add(mesh, ox, oz, "Platforms_%d" % k)


func _name_board(group: Node3D, text: String, f: float, off: float, face: float, ox: float, oz: float) -> void:
	var p := _pt(f, off, PLATFORM + 2.0, ox, oz)
	var q := _pt(f + 0.2, off, PLATFORM + 2.0, ox, oz)
	var along := (q - p).normalized()
	# The board looks across the line: towards `face` (-1 left, 1 right of the way the points run).
	var look := Vector3(-along.z, 0.0, along.x) * face
	var width := maxf(2.2, text.length() * 0.2 + 0.6)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 0.52, 0.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.04, 0.07, 0.13)
	bm.material = mat
	board.mesh = bm
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	group.add_child(board)
	board.transform = Transform3D(Basis.looking_at(-look, Vector3.UP), p)
	for sd: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.07, 2.3, 0.07)
		pm.material = mat
		post.mesh = pm
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		post.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		board.add_child(post)
		post.position = Vector3(sd * (width * 0.5 - 0.15), -1.15, 0.0)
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
	board.add_child(label)
	label.position = Vector3(0.0, 0.0, 0.03)
	station_labels += 1


## A road over the line: a stone arch 7 m through, its deck, and a walled ramp down to the land either side.
func _build_over(i: int) -> void:
	if not _open(i) or not _open(i - 2) or not _open(i + 2):
		return
	var c := centre()
	var ox := float(road._px[i])
	var oz := float(road._pz[i])
	# Wide enough for every track there.
	var more := maxf(wide(i, -1.0), wide(i, 1.0))
	var arch := _arch(5.3 + more, 3.0, 5.6 + minf(more * 0.15, 1.2), -0.7)
	var half := 15.0 + more
	var top := 7.7
	var deck := 6.6
	var f0 := float(i) - 0.7
	var f1 := float(i) + 0.7
	var stone := Surf.new()
	var inside := Surf.new()
	var deckt := Surf.new()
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
	var mesh := ArrayMesh.new()
	triangles += stone.commit(mesh, _mat_stone)
	triangles += inside.commit(mesh, _mat_tunnel)
	triangles += deckt.commit(mesh, _mat_track)
	road._add(mesh, ox, oz, "Over_%d" % i)


# --- The train that passes ---------------------------------------------------------------------------------------------

## A plain carriage, its middle at the origin, its length along -z: a painted body, a dark window band that is lit
## at night, a dark roof and underframe.
func _build_passer() -> void:
	var s := Surf.new()
	var half := PASS_CAR * 0.5 - 0.4
	var x := Vector3(1.37, 0, 0)
	var z := Vector3(0, 0, half)
	s.box(Vector3(0, 0.75, 0), Vector3(1.2, 0, 0), Vector3(0, 0.35, 0), z, C_METAL)
	s.box(Vector3(0, 1.55, 0), x, Vector3(0, 0.45, 0), z, C_PAINT)
	s.box(Vector3(0, 2.45, 0), x, Vector3(0, 0.45, 0), z * 0.97, C_LAMP)
	s.box(Vector3(0, 3.2, 0), x, Vector3(0, 0.3, 0), z, C_PAINT)
	s.box(Vector3(0, 3.62, 0), Vector3(1.2, 0, 0), Vector3(0, 0.12, 0), z, C_METAL)
	# The pillars between the windows, a bay every 1.9 m.
	var k := -half + 0.6
	while k < half:
		s.box(Vector3(0, 2.45, k), Vector3(1.375, 0, 0), Vector3(0, 0.46, 0), Vector3(0, 0, 0.16), C_PAINT)
		k += 1.9
	var mesh := ArrayMesh.new()
	triangles += s.commit(mesh, _mat_track) * PASS_CARS
	for i in PASS_CARS:
		var mi := MeshInstance3D.new()
		mi.name = "Passing_%d" % i
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visible = false
		road._world.add_child(mi)
		_pass_cars.append(mi)


## Runs the train on the other track: now and then one comes the other way and goes by. `s`, `dir`: where our train
## is and which way it goes; `moving`: whether time runs.
func step_passer(dt: float, s: float, dir: float, moving: bool) -> void:
	if _pass_cars.is_empty():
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
	var nearest := 1e9
	for i in PASS_CARS:
		var at := _pass_s - _pass_dir * (i + 0.5) * PASS_CAR
		var f := at / step
		var p := _pt(f, other * APART, 0.0, road._rebase_x, road._rebase_z)
		var q := _pt(f + _pass_dir * 0.4, other * APART, 0.0, road._rebase_x, road._rebase_z)
		var mi := _pass_cars[i]
		# Not in a tunnel (its paint would be sunlit there).
		mi.visible = day[clampi(int(f), 0, day.size() - 1)] > 0.3
		mi.transform = Transform3D(Basis.looking_at(q - p, Vector3.UP), p)
		nearest = minf(nearest, absf(at - s))
	_pass_near = clampf(1.0 - (nearest - PASS_CAR * 0.5) / 60.0, 0.0, 1.0)


func passing_level() -> float:
	return _pass_near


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
func step(dt: float, s: float, dir: float, speed: float, running: bool) -> int:
	var i := clampi(int(s / road._step), 0, kind.size() - 1)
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
	_tunnel_now = move_toward(_tunnel_now, 1.0 if kind[i] == 1 else 0.0, dt / 0.6)
	_bridge_now = move_toward(_bridge_now, 1.0 if kind[i] == 2 else 0.0, dt / 0.5)
	# The horn before a tunnel: once for each, as its mouth comes within 350 m.
	for k in spans.size():
		if int(spans[k][0]) != 1 or k == _horn_for:
			continue
		var mouth := (int(spans[k][1]) if dir > 0.0 else int(spans[k][2])) * float(road._step)
		var ahead := (mouth - s) * dir
		if ahead > 250.0 and ahead < 350.0 and speed > 8.0:
			_horn_for = k
			horns += 1
			events.append("train_horn")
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
					return 1
		return 0
	var k := next_station(s, dir)
	if k >= 0 and speed < 0.35 and absf(int(stations[k][1]) * road._step - s) < 2.5:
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


## Starts standing at the station nearest `s` (the journey's beginning, a jump along the line).
func stand_at(s: float, seconds: float) -> void:
	_left = -1
	at_station = -1
	dwell = 0.0
	for k in stations.size():
		if absf(int(stations[k][1]) * road._step - s) < 3.0:
			at_station = k
			dwell = seconds
			_doors_done = seconds < 7.0


func tunnel_level() -> float:
	return _tunnel_now


func bridge_level() -> float:
	return _bridge_now


## Extra dB for the carriage's running bed where the regular rail-joint beat has faded out at speed.
func running_boost_db() -> float:
	return _running_boost
