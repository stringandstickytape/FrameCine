extends RefCounted

## Builds one chunk of the road world as plain arrays (docs/environments/roadway.md): safe on a worker thread (it
## reads the route, the cross-section and the furniture's models, and touches no node or resource). The main thread
## turns the result into meshes (roadway.gd _adopt()).
##
## A chunk is CHUNK metres of route [s0, s1) with everything that stands on it: both carriageways, their markings
## and studs, the slip roads, the central reserve and its barrier, verges, earthworks and the land out to
## FAR_LAND either side, lamps, signs and gantries, bridges, the skyline's pylons and masts, the landmarks, farms far
## off, and the planting plan (planting_plan.gd) packed for the planter (planter.gd). Its vertices are in the chunk's
## own frame: metres from the centreline's point at s0, unrotated (x east, y up, z south), so they stay small.
##
##   build(k, lod) -> Dictionary
##     {k, lod, s0, s1, origin: PackedFloat64Array [X, Y, Z], road, land, struct, signs (MeshKit each),
##      flora: {key: [PackedFloat32Array (16 floats an instance: the MultiMesh buffer's 12 of a transform in the
##      chunk's frame, then INSTANCE_CUSTOM), AABB of the feet]}, halos: [[Vector3 local, Color, size]], ms}
##   surface_height(s, x) -> float   the land mesh's own surface (absolute y): plants stand on it, not on the
##                                   land's function between the mesh's columns
## Levels of detail: 0 everything (to NEAR m), 1 no small furniture, studs or fine planting (to MID m), 2 the
## carriageway ribbon, bridges, gantries, signs, big landmarks and the land, wood blocks (beyond).

const Route := preload("res://scripts/env/systems/roadway/route_data.gd")
const XS := preload("res://scripts/env/systems/roadway/cross_section.gd")
const MeshKit := preload("res://scripts/env/systems/roadway/mesh_kit.gd")
const Furniture := preload("res://scripts/env/systems/roadway/furniture.gd")
const Plan := preload("res://scripts/env/systems/roadway/planting_plan.gd")

const CHUNK := 250.0
## Rows along the road, metres, by level of detail: the paving and the land.
const ROAD_DS := [5.0, 12.5, 25.0]
const LAND_DS := [10.0, 25.0, 50.0]
## The land's columns: near the road, metres out from the platform's edge; then metres from the centreline.
const LAND_NEAR := [2.5, 6.0, 10.0, 15.0, 21.0, 29.0, 39.0]
const LAND_FAR := [60.0, 80.0, 105.0, 135.0, 175.0, 225.0, 290.0, 370.0, 470.0, 600.0, 760.0, 960.0, 1220.0,
		1550.0, 1980.0, 2600.0]
## Earthworks: a cutting's side rises 1 in CUT, an embankment's falls 1 in FILL.
const CUT := 2.2
const FILL := 2.0
## Headroom under a bridge (UK: 5.03 m, new ones 5.3) to the deck's soffit.
const HEADROOM := 5.3
const STUD_EVERY := 18.0
## Street lighting (lamp_plan()): lengths of LAMP_BLOCK lit or dark as one.
const LAMP_BLOCK := 600.0
const LAMP_DARK := 0.2
## Lamps' light baked into the vertices: how far a lamp reaches (m).
const LAMP_REACH := 46.0

const ASPHALT := Color(0.22, 0.22, 0.23)
const CONCRETE := Color(0.58, 0.57, 0.54)
const GRASS := Color(0.27, 0.36, 0.17)
const PAINT := Color(0.93, 0.93, 0.90)
const SAFETY_STEEL := Color(0.60, 0.62, 0.63)

var route: Route
var xs: XS
var models: Dictionary
## The chunk being built (one at a time per builder): its range, origin, lamps and rivers.
var _s_lo := 0.0
var _s_hi := 0.0
var _rivers_near: Array = []
var _o := PackedFloat64Array()
var _lamps: Array = []
## The land mesh's rows by side (-1, +1): [[s, PackedFloat32Array |x| of its columns, PackedFloat32Array heights]].
var _land_rows := {}
## The room's settings that the planting reads: the season (0 spring .. 3 winter) and the plants' density.
var season := 1
var density := 1.0
## Whether to plan the chunk's plants (a chunk built at once at a start is built without, then again with them).
var plants := true


func _init(p_route: Route, p_xs: XS) -> void:
	route = p_route
	xs = p_xs
	models = Furniture.models()


func build(k: int, lod: int) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var length: float = route.length
	var s0 := k * CHUNK
	var s1 := minf(s0 + CHUNK, length)
	var p := route.pose(s0) as PackedFloat64Array
	_o = PackedFloat64Array([p[0], p[1], p[2]])
	_s_lo = s0
	_s_hi = s1
	_rivers_near = (route.rivers as Array).filter(
			func(rv: Dictionary) -> bool: return float(rv["s"]) > s0 - 3000.0 and float(rv["s"]) < s1 + 3000.0)
	_lamps = _lamp_heads(s0 - LAMP_REACH - 10.0, s1 + LAMP_REACH + 10.0)
	var out := {"k": k, "lod": lod, "s0": s0, "s1": s1, "origin": _o.duplicate(), "halos": []}
	var light := Callable(self, "_lamp_light") if not _lamps.is_empty() and lod < 2 else Callable()
	var road := MeshKit.new()
	road.light = light
	var land := MeshKit.new()
	land.light = light
	var st := MeshKit.new()
	st.light = light
	var signs := MeshKit.new()
	signs.light = light
	_build_road(road, st, s0, s1, lod)
	_build_land(land, s0, s1, lod)
	_build_reserve(st, s0, s1, lod)
	if lod < 2:
		_build_verges(st, s0, s1, lod)
	_build_lamps(st, out["halos"], s0, s1, lod)
	_build_signs(st, signs, s0, s1, lod)
	_build_bridges(st, s0, s1, lod)
	_build_rivers(st, s0, s1, lod)
	_build_skyline(st, out["halos"], s0, s1, lod)
	_build_farms(st, s0, s1, lod)
	# Planting: the plan, packed as MultiMesh buffers for the planter.
	var plan := {}
	if plants:
		plan = Plan.plan_chunk({"route": route, "xs": xs, "s0": s0, "s1": s1, "lod": lod, "origin": _o,
				"height": Callable(self, "surface_height"), "fence": Callable(self, "fence_x"),
				"reserve_planted": Callable(self, "_reserve_planted"), "nearest": Callable(self, "nearest"),
				"signs": _sign_zones(s0 - 20.0, s1 + Plan.SIGN_CLEAR_LEN + 20.0), "bridges": _bridges_near(s0, s1),
				"season": season, "density": density, "green": Callable(self, "_greenness")})
	out["planted"] = plants
	out["road"] = road
	out["land"] = land
	out["struct"] = st
	out["signs"] = signs
	out["flora"] = pack_plan(plan)
	out["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return out


# --- Frames ------------------------------------------------------------------------------------------------------------

## A point of the route as a vector in the chunk's frame.
func local(s: float, x: float, y_abs: float) -> Vector3:
	var p := route.point(s, x) as PackedFloat64Array
	return Vector3(p[0] - _o[0], y_abs - _o[1], p[1] - _o[2])


## The road's axes at s: [forward (along +s), right (+x)].
func axes(s: float) -> Array:
	var h := float(route.heading_at(s))
	return [Vector3(sin(h), 0.0, -cos(h)), Vector3(cos(h), 0.0, sin(h))]


## A frame standing on the road at s, x: its x towards the reserve when `facing` is a side (-1, +1: a verge's thing,
## its +z towards the side's oncoming traffic), or the route's right with +z along -s when facing is 0.
func frame(s: float, x: float, y_abs: float, facing: int) -> Transform3D:
	var ax := axes(s)
	var f: Vector3 = ax[0]
	var r: Vector3 = ax[1]
	if facing == 0:
		return Transform3D(Basis(r, Vector3.UP, -f), local(s, x, y_abs))
	return Transform3D(Basis(-r * facing, Vector3.UP, f * facing), local(s, x, y_abs))


## The route's point square to an absolute (X, Z) near this chunk: [s, x] ([] when it is far off the chunk).
## Found by stepping along the route's own frame (three steps settle it on a motorway's gentle bends).
func nearest(px: float, pz: float) -> Array:
	var s := (_s_lo + _s_hi) * 0.5
	var across := 0.0
	for it in 6:
		var p := route.pose(s)
		var dx := px - p[0]
		var dz := pz - p[2]
		var along := dx * sin(p[3]) - dz * cos(p[3])
		across = dx * cos(p[3]) + dz * sin(p[3])
		s += along
		if absf(along) < 0.02:
			break
	if s < _s_lo - 600.0 or s > _s_hi + 600.0:
		return []
	return [s, across]


# --- The land's height --------------------------------------------------------------------------------------------------

## The platform's edge on a side: the main paving's edge and its channel.
func platform_edge(s: float, side: int) -> float:
	return float((xs.section(s, side) as Dictionary)["paved"]) + 0.5


## The land's height (absolute) at s, x: the natural land, cut and filled to meet the road's platform and any slip
## road beside it, carved where a river passes under the road.
func land_height(s: float, x: float) -> float:
	var side := -1 if x < 0.0 else 1
	var ax := absf(x)
	var sec: Dictionary = xs.section(s, side)
	var e := float(sec["paved"]) + 0.5
	var road_y := float(xs.surface_y(s, e)) - 0.08
	var g := float(route.ground(s, x))
	var lo := -INF
	var hi := INF
	# The main platform.
	var d := maxf(ax - e, 0.0)
	if ax <= e + 3.0:
		lo = road_y - 0.12 - d * 0.04
		hi = road_y - 0.08
	else:
		lo = road_y - 0.25 - (d - 3.0) / FILL
		hi = road_y - 0.2 + (d - 3.0) / CUT
	var slip: Dictionary = sec["slip"]
	if not slip.is_empty() and float(slip["q"]) > -XS.GORE_LEN:
		var a := float(slip["xin"]) - 0.6
		var b := float(slip["xout"]) + 0.6
		var sy := float(xs.surface_y(s, a)) + float(slip["dy"]) - 0.1
		var ds := maxf(maxf(a - ax, ax - b), 0.0)
		var slo := sy - 0.15 - ds / FILL
		var shi := sy - 0.1 + ds / CUT
		if ds <= 0.0:
			slo = sy - 0.25
			shi = sy - 0.12
		lo = maxf(lo, slo)
		hi = minf(hi, shi)
	var h := g
	if lo > hi:
		h = (lo + hi) * 0.5
	else:
		h = clampf(g, lo, hi)
	# A river under the road.
	for rv: Dictionary in route.rivers:
		var dr := absf(s - float(rv["s"]))
		if dr < 40.0:
			var water := minf(float(route.ground(float(rv["s"]), 60.0)) - 2.5,
					float(route.road_level(float(rv["s"]))) - 6.5)
			var bank := smoothstep(5.0, 26.0, dr)
			h = minf(h, lerpf(water - 1.2, h, bank))
	return h


## The highway's boundary on a side: where the earthworks meet the natural land, and 3 m more (|x|).
func fence_x(s: float, side: int) -> float:
	var e := platform_edge(s, side)
	var road_y := float(xs.surface_y(s, e))
	var g := float(route.ground(s, side * (e + 12.0)))
	var diff := g - road_y
	var w := diff * CUT if diff > 0.0 else -diff * FILL
	var f := e + 4.0 + clampf(w, 0.0, 70.0) + 3.0
	# Beyond a slip road and its earthworks where one has parted from the main road.
	var slip: Dictionary = (xs.section(s, side) as Dictionary)["slip"]
	if not slip.is_empty():
		var lift := absf(float(slip["dy"]))
		f = maxf(f, float(slip["xout"]) + 4.0 + lift * FILL + 3.0)
	return f


# --- The road ------------------------------------------------------------------------------------------------------------

## The paving's strips across a carriageway at s: [[|x| inner, |x| outer, surface kind]] (always the same number,
## a lane that is not there is a strip of no width).
func _strips(s: float, sec: Dictionary) -> Array:
	var o := float(sec["o"])
	var paved := float(sec["paved"])
	var concrete := ((int(route.flags_at(s)) >> 3) & 3) == 1
	var out: Array = [[0.0, XS.RESERVE, 2.0 if concrete else 3.0], [XS.RESERVE, XS.INNER, 0.0]]
	for k in 5:
		var a := minf(XS.INNER + XS.LANE * k, o)
		var b := minf(XS.INNER + XS.LANE * (k + 1), o)
		out.append([a, b, 0.0])
	out.append([o, maxf(paved, o), 1.0])
	out.append([maxf(paved, o), maxf(paved, o) + 0.5, 2.0])
	return out


func _surface_colour(kind: float, age: float) -> Color:
	match int(kind):
		0, 1:
			return ASPHALT.lerp(Color(0.33, 0.33, 0.33), age * 0.8)
		2:
			return CONCRETE
		_:
			return GRASS


## Both carriageways' paving, their markings and studs, and the slip roads.
func _build_road(road: MeshKit, st: MeshKit, s0: float, s1: float, lod: int) -> void:
	var ds: float = ROAD_DS[lod]
	var rows := maxi(int(ceil((s1 - s0) / ds)), 1)
	var s_base := floorf(s0 / 1000.0) * 1000.0
	for side: int in [-1, 1]:
		var prev: Array = []      # the last row's vertex indices per strip [[a, b]]
		var prev_lines := {}
		var prev_slip: Array = []
		var prev_s := s0
		for i in rows + 1:
			var s := minf(s0 + i * ds, s1)
			var sec: Dictionary = xs.section(s, side)
			var ax := axes(s)
			var r: Vector3 = ax[1]
			var nrm := (Vector3.UP + r * (side * XS.CROSSFALL)).normalized()
			var age := _surface_age(s)
			var strips := _strips(s, sec)
			var row: Array = []
			var cy := float(xs.surface_y(s, 0.0))
			for st_i in strips.size():
				var e: Array = strips[st_i]
				var kind := float(e[2])
				road.color = _surface_colour(kind, age)
				road.kind = kind
				road.gloss = age
				road.extra = Color(0, 0, 0, float(sec["o"]))
				var xa := float(e[0])
				var xb := float(e[1])
				var ya := cy - XS.CROSSFALL * maxf(xa - XS.RESERVE, 0.0)
				var yb := cy - XS.CROSSFALL * maxf(xb - XS.RESERVE, 0.0)
				if kind == 3.0:
					ya = cy - 0.06
					yb = cy - 0.06
				var ia: int = road.vertex(local(s, side * xa, ya), nrm, Vector2(xa, s - s_base))
				var ib: int = road.vertex(local(s, side * xb, yb), nrm, Vector2(xb, s - s_base))
				row.append([ia, ib])
			if i > 0:
				for st_i in row.size():
					var a: Array = prev[st_i]
					var b: Array = row[st_i]
					_quad_idx(road, a[0], a[1], b[1], b[0], side)
			prev = row
			# Markings between this row and the last.
			var lines := _line_set(sec)
			if i > 0 and lod < 2:
				for id: String in lines:
					if prev_lines.has(id) and str(prev_lines[id][1]) == str(lines[id][1]):
						_paint_line(road, side, prev_s, s, float(prev_lines[id][0]), float(lines[id][0]),
								str(lines[id][1]))
				if lod == 0:
					_studs(st, side, prev_s, s, prev_lines, lines)
				_gore(road, side, prev_s, s, sec)
			elif i > 0:
				# Far: the edge lines only, as a pale trace.
				for id: String in ["edge", "near"]:
					if prev_lines.has(id) and lines.has(id):
						_paint_line(road, side, prev_s, s, float(prev_lines[id][0]), float(lines[id][0]), "edge")
			prev_lines = lines
			# The slip road beside or off the road.
			var slip: Dictionary = sec["slip"]
			if not slip.is_empty():
				var srow := _slip_row(road, side, s, slip, s_base)
				if not prev_slip.is_empty():
					for k in srow.size():
						_quad_idx(road, prev_slip[k][0], prev_slip[k][1], srow[k][1], srow[k][0], side)
					if lod < 2:
						var pq := float(xs.slip_at(prev_s, side)[0]) if not xs.slip_at(prev_s, side).is_empty() \
								else float(slip["q"])
						_slip_lines(road, side, prev_s, s, pq, float(slip["q"]))
				prev_slip = srow
			else:
				prev_slip = []
			prev_s = s


## Two triangles between four vertex indices of a strip (a, b this side's previous row; c, d this row), wound up.
func _quad_idx(k: MeshKit, a: int, b: int, c: int, d: int, side: int) -> void:
	# Across the strip is outward (|x| growing): on side +1 that is +x, on side -1 it is -x; along is +s.
	if side > 0:
		k.idx4(a, b, c, d)
	else:
		k.idx4(a, d, c, b)


## The surface's age along the route: new and old lengths, varied by a seeded noise over kilometres.
func _surface_age(s: float) -> float:
	var n := Route._value_noise(s / 2300.0, 3.7) * 0.5 + 0.5
	var steps := floorf(n * 4.0) / 4.0
	return clampf(steps + Route._value_noise(s / 600.0, 9.1) * 0.08, 0.0, 1.0)


## The lines across a carriageway at s by identity: id -> [|x|, kind].
func _line_set(sec: Dictionary) -> Dictionary:
	var out := {}
	var o := float(sec["o"])
	out["edge"] = [XS.INNER + 0.12, "edge"]
	for k in range(1, 5):
		var x := XS.INNER + XS.LANE * k
		if x < o - 1.0:
			out["lane%d" % k] = [x, "lane"]
	var aux := float(sec["aux"])
	if aux > 0.6:
		out["aux"] = [o, "aux"]
		out["near"] = [o + aux - 0.12, "near"]
	else:
		out["near"] = [o - 0.12, "near"]
	return out


const LINE_WIDTH := {"edge": 0.2, "near": 0.2, "lane": 0.15, "aux": 0.3, "slip": 0.2, "giveway": 0.3}


## A line's paint between s_a and s_b (|x| from xa to xb), solid or broken as its kind is.
func _paint_line(k: MeshKit, side: int, s_a: float, s_b: float, xa: float, xb: float, kind: String) -> void:
	var w := float(LINE_WIDTH.get(kind, 0.15)) * 0.5
	k.color = PAINT
	k.kind = 4.0
	k.gloss = 0.0
	var marks: Array = []
	match kind:
		"lane":
			marks = _dashes(s_a, s_b, 9.0, 2.0)
		"aux":
			marks = _dashes(s_a, s_b, 3.0, 1.5)
		_:
			marks = [[s_a, s_b]]
	for m: Array in marks:
		var ma := float(m[0])
		var mb := float(m[1])
		var ta := (ma - s_a) / maxf(s_b - s_a, 0.001)
		var tb := (mb - s_a) / maxf(s_b - s_a, 0.001)
		var x0 := lerpf(xa, xb, ta)
		var x1 := lerpf(xa, xb, tb)
		_paint_quad(k, side, ma, mb, x0 - w, x0 + w, x1 - w, x1 + w, 0.012)


## The marks of a broken line between s_a and s_b: every `period` metres a mark `mark` long (from the route's start).
func _dashes(s_a: float, s_b: float, period: float, mark: float) -> Array:
	var out: Array = []
	var lo := minf(s_a, s_b)
	var hi := maxf(s_a, s_b)
	var m := floorf(lo / period) * period
	while m < hi:
		var a := maxf(m, lo)
		var b := minf(m + mark, hi)
		if b > a + 0.05:
			out.append([a, b])
		m += period
	return out


## A painted quad on the paving from s_a to s_b, its edges at |x| a0..a1 then b0..b1, lifted `lift` metres.
func _paint_quad(k: MeshKit, side: int, s_a: float, s_b: float, a0: float, a1: float, b0: float, b1: float,
		lift: float, dy_a := 0.0, dy_b := 0.0) -> void:
	var s_base := floorf(s_a / 1000.0) * 1000.0
	var pa0 := local(s_a, side * a0, float(xs.surface_y(s_a, a0)) + lift + dy_a)
	var pa1 := local(s_a, side * a1, float(xs.surface_y(s_a, a1)) + lift + dy_a)
	var pb0 := local(s_b, side * b0, float(xs.surface_y(s_b, b0)) + lift + dy_b)
	var pb1 := local(s_b, side * b1, float(xs.surface_y(s_b, b1)) + lift + dy_b)
	var nrm := Vector3.UP
	var i0: int = k.vertex(pa0, nrm, Vector2(a0, s_a - s_base))
	var i1: int = k.vertex(pa1, nrm, Vector2(a1, s_a - s_base))
	var i2: int = k.vertex(pb1, nrm, Vector2(b1, s_b - s_base))
	var i3: int = k.vertex(pb0, nrm, Vector2(b0, s_b - s_base))
	_quad_idx(k, i0, i1, i2, i3, side)


## Road studs every STUD_EVERY metres: white on the lane lines, red at the nearside edge, amber at the offside edge,
## green across a slip road's mouth (the aux line).
func _studs(st: MeshKit, side: int, s_a: float, s_b: float, la: Dictionary, lb: Dictionary) -> void:
	var m := ceilf(minf(s_a, s_b) / STUD_EVERY) * STUD_EVERY
	while m < maxf(s_a, s_b):
		var t := (m - s_a) / maxf(s_b - s_a, 0.001)
		for id: String in lb:
			if not la.has(id):
				continue
			var x := lerpf(float(la[id][0]), float(lb[id][0]), t)
			var c := Color(0.95, 0.95, 0.92)
			match str(lb[id][1]):
				"near":
					c = Color(0.9, 0.06, 0.04)
				"edge":
					c = Color(1.0, 0.55, 0.04)
				"aux":
					c = Color(0.1, 0.85, 0.25)
			# Lane-line studs sit in the gaps of the broken line: 4 m on from a mark's start (marks 2 m, gaps 7 m).
			var sm := m + (4.0 if str(lb[id][1]) == "lane" else 0.0)
			st.color = c
			st.kind = MeshKit.KIND_RETRO
			st.gloss = 0.6
			var xf := frame(sm, side * x, float(xs.surface_y(sm, x)) + 0.012, -side)
			st.box(xf, Vector3(0.1, 0.025, 0.14))
		m += STUD_EVERY


## A diverging or merging gore's chevrons between s_a and s_b.
func _gore(k: MeshKit, side: int, s_a: float, s_b: float, sec: Dictionary) -> void:
	var g := float(sec["gore"])
	if g < 1.2:
		return
	var o := float(sec["o"])
	var period := 9.0
	var m := ceilf(minf(s_a, s_b) / period) * period
	var d := float(-side)
	while m < maxf(s_a, s_b):
		var gm := float(xs.section(m, side)["gore"])
		if gm > 1.2:
			# A chevron's stripe: across the gore, leaning with the traffic; 0.6 m wide.
			var lean := minf(gm * 0.7, 4.0) * d
			_paint_quad(k, side, m, m + lean, o + 0.25, o + 0.25, o + gm - 0.25, o + gm - 0.25, 0.013)
			_paint_quad(k, side, m + 0.7 * d, m + lean + 0.7 * d, o + 0.25, o + 0.25, o + gm - 0.25, o + gm - 0.25, 0.013)
		m += period


## A slip road's row of vertices at s: [[a, b]] per strip (the lane, its hard strip, a skirt each side).
func _slip_row(road: MeshKit, side: int, s: float, slip: Dictionary, s_base: float) -> Array:
	var xin := float(slip["xin"])
	var xout := float(slip["xout"])
	var dy := float(slip["dy"])
	var base := float(xs.surface_y(s, xin)) + dy
	var row: Array = []
	# Across the main road the slip road is wider than it is (it crosses at an angle): its lane in proportion.
	var lane_w := XS.LANE * (xout - xin) / XS.SLIP_WIDTH
	var strips: Array = [[xin - 1.6, xin - 0.02, 3.0, -1.1, 0.0], [xin, xin + lane_w, 0.0, 0.0, 0.0],
			[xin + lane_w, xout, 1.0, 0.0, 0.0], [xout + 0.02, xout + 1.8, 3.0, 0.0, -1.2]]
	for e: Array in strips:
		var kind := float(e[2])
		road.color = _surface_colour(kind, 0.3)
		road.kind = kind
		road.gloss = 0.3
		road.extra = Color(0, 0, 0, 0)
		var xa := float(e[0])
		var xb := float(e[1])
		var ya := base - XS.CROSSFALL * (xa - xin) + float(e[3])
		var yb := base - XS.CROSSFALL * (xb - xin) + float(e[4])
		var ia: int = road.vertex(local(s, side * xa, ya), Vector3.UP, Vector2(xa, s - s_base))
		var ib: int = road.vertex(local(s, side * xb, yb), Vector3.UP, Vector2(xb, s - s_base))
		row.append([ia, ib])
	return row


## A slip road's edge lines between s_a and s_b, and its give-way line at its end.
func _slip_lines(k: MeshKit, side: int, s_a: float, s_b: float, qa: float, qb: float) -> void:
	var sa: Dictionary = xs.section(s_a, side)["slip"]
	var sb: Dictionary = xs.section(s_b, side)["slip"]
	if sa.is_empty() or sb.is_empty():
		return
	var ka := (float(sa["xout"]) - float(sa["xin"])) / XS.SLIP_WIDTH
	var kb := (float(sb["xout"]) - float(sb["xin"])) / XS.SLIP_WIDTH
	for off: float in [0.15, XS.LANE - 0.1]:
		var xa := float(sa["xin"]) + off * ka
		var xb := float(sb["xin"]) + off * kb
		var w := 0.1
		k.color = PAINT
		k.kind = 4.0
		# The slip's paving is the main road's crossfall continued, raised by its rise.
		_paint_quad(k, side, s_a, s_b, xa - w, xa + w, xb - w, xb + w, 0.014, float(sa["dy"]), float(sb["dy"]))
	# The give-way line where a way off ends (and where a way on begins).
	if (qa - XS.SLIP_END + 3.0) * (qb - XS.SLIP_END + 3.0) <= 0.0:
		var x0 := float(sb["xin"])
		for m: float in [0.0, 0.6]:
			var sm := s_b + m
			for dash in 6:
				var a := x0 + 0.3 + dash * 0.6
				_paint_quad(k, side, sm, sm + 0.3, a, a + 0.3, a, a + 0.3, 0.014, float(sb["dy"]), float(sb["dy"]))


# --- The land ------------------------------------------------------------------------------------------------------------

func _build_land(land: MeshKit, s0: float, s1: float, lod: int) -> void:
	var ds: float = LAND_DS[lod]
	var rows := maxi(int(ceil((s1 - s0) / ds)), 1)
	# The inside of a bend: no further out than its radius allows (the land's rows would fold over each other).
	var kappa := 0.0
	var s := s0 - 600.0
	while s <= s1 + 600.0:
		var c := float(route.curvature_at(s))
		if absf(c) > absf(kappa):
			kappa = c
		s += 100.0
	for side: int in [-1, 1]:
		var cap := 1e9
		if kappa * side > 0.0:
			cap = 0.55 / absf(kappa)
		var grid: Array = []      # rows of [Vector3 local, |x|, kind, earth, colour, abs X, abs Z]
		for i in rows + 1:
			var sr := minf(s0 + i * ds, s1)
			var e := platform_edge(sr, side)
			var cols: Array[float] = [e]
			for off: float in LAND_NEAR:
				cols.append(e + off)
			for fx: float in LAND_FAR:
				cols.append(maxf(fx, cols[cols.size() - 1] + 3.0))
			var row: Array = []
			var fl := int(route.flags_at(sr))
			var chalk := ((fl >> 6) & 1) != 0
			var urban := float(route.urban_at(sr))
			for ci in cols.size():
				var ax := minf(cols[ci], cap + ci * 0.5)
				var x := side * ax
				var h := land_height(sr, x)
				var g := float(route.ground(sr, x))
				var earth := clampf(absf(h - g) / 1.2, 0.0, 1.0)
				var kind := 0.0
				if ci <= 1:
					kind = 1.0
					earth = 1.0
				elif earth > 0.05:
					kind = 2.0 if chalk and h < g - 0.5 else 1.0
				var col := _land_colour(sr, x)
				# Alpha carries the mown-strip share beside the paving edge (1 at the channel, 0 at the +2.5 m column).
				col.a = clampf(1.0 - maxf(ax - e, 0.0) / 2.5, 0.0, 1.0)
				var p := route.point(sr, x) as PackedFloat64Array
				row.append([Vector3(p[0] - _o[0], h - _o[1], p[1] - _o[2]), ax, kind, earth, col, p[0], p[1], urban])
			grid.append(row)
		# The rows as the planting reads them (surface_height()).
		var rows_out: Array = []
		for gi in grid.size():
			var axs := PackedFloat32Array()
			var hs := PackedFloat32Array()
			for c: Array in grid[gi]:
				axs.append(float(c[1]))
				hs.append((c[0] as Vector3).y + _o[1])
			rows_out.append([minf(s0 + gi * ds, s1), axs, hs])
		_land_rows[side] = rows_out
		# Vertices with normals from their neighbours, then the quads.
		var base: int = land.count()
		var nr := grid.size()
		var nc := (grid[0] as Array).size()
		for i in nr:
			for j in nc:
				var c: Array = grid[i][j]
				var pa: Vector3 = grid[maxi(i - 1, 0)][j][0]
				var pb: Vector3 = grid[mini(i + 1, nr - 1)][j][0]
				var pc: Vector3 = grid[i][maxi(j - 1, 0)][0]
				var pd: Vector3 = grid[i][mini(j + 1, nc - 1)][0]
				var nrm := (pb - pa).cross(pd - pc)
				if nrm.y < 0.0:
					nrm = -nrm
				nrm = nrm.normalized() if nrm.length_squared() > 1e-9 else Vector3.UP
				land.color = c[4]
				land.kind = float(c[2])
				land.gloss = float(c[3])
				land.extra = Color(0, 0, 0, float(c[1]))
				if float(c[1]) > LAMP_REACH + 40.0:
					var keep: Callable = land.light
					land.light = Callable()
					land.vertex(c[0], nrm, Vector2(float(c[5]), -float(c[6])))
					land.light = keep
				else:
					land.vertex(c[0], nrm, Vector2(float(c[5]), -float(c[6])))
		var idx := PackedInt32Array()
		var verts: PackedVector3Array = land.verts
		for i in nr - 1:
			for j in nc - 1:
				var a := base + i * nc + j
				var b := a + 1
				var c2 := a + nc + 1
				var d := a + nc
				var nrm := (verts[b] - verts[a]).cross(verts[d] - verts[a])
				if nrm.y >= 0.0:
					idx.append_array([a, b, c2, a, c2, d])
				else:
					idx.append_array([a, c2, b, a, d, c2])
		land.add_indices(idx)


## The land mesh's own surface at s, x (absolute y): the same triangles it is drawn with (each quad of rows i, i + 1
## and columns j, j + 1 split along its diagonal), so a plant's foot is on the ground it is seen on.
func surface_height(s: float, x: float) -> float:
	var side := -1 if x < 0.0 else 1
	var rows: Array = _land_rows.get(side, [])
	if rows.size() < 2:
		return land_height(s, x)
	var ax := absf(x)
	var ds := float(rows[1][0]) - float(rows[0][0])
	var i := clampi(int(floor((s - float(rows[0][0])) / maxf(ds, 0.01))), 0, rows.size() - 2)
	var ra: Array = rows[i]
	var rb: Array = rows[i + 1]
	var span := float(rb[0]) - float(ra[0])
	var ts := clampf((s - float(ra[0])) / maxf(span, 0.01), 0.0, 1.0)
	var cols_a: PackedFloat32Array = ra[1]
	var cols_b: PackedFloat32Array = rb[1]
	if ax <= cols_a[0] or ax <= cols_b[0]:
		return land_height(s, x)
	var j := clampi(cols_a.bsearch(ax) - 1, 0, cols_a.size() - 2)
	var fa := clampf((ax - cols_a[j]) / maxf(cols_a[j + 1] - cols_a[j], 0.01), 0.0, 1.0)
	var fb := clampf((ax - cols_b[j]) / maxf(cols_b[j + 1] - cols_b[j], 0.01), 0.0, 1.0)
	var tx := (fa + fb) * 0.5
	var ha: PackedFloat32Array = ra[2]
	var hb: PackedFloat32Array = rb[2]
	var a := ha[j]
	var b := ha[j + 1]
	var c := hb[j + 1]
	var d := hb[j]
	if tx >= ts:
		return a + tx * (b - a) + ts * (c - b)
	return a + ts * (d - a) + tx * (c - d)


## How green the land cover is at s, x (0..1, as the land shader reads it).
func _greenness(s: float, x: float) -> float:
	var c := _land_colour(s, x)
	return clampf((c.g - (c.r + c.b) * 0.5) * 9.0 + 0.45, 0.0, 1.0)


## The plan as MultiMesh buffers: {key: [PackedFloat32Array 16 floats an instance (3 x 4 of the transform, then the
## custom colour), AABB of the instances' feet]}.
func pack_plan(plan: Dictionary) -> Dictionary:
	var out := {}
	for key: String in plan:
		var xfs: Array = plan[key]["xf"]
		var cus: Array = plan[key]["custom"]
		var buf := PackedFloat32Array()
		buf.resize(xfs.size() * 16)
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for n in xfs.size():
			var t: Transform3D = xfs[n]
			var c: Color = cus[n]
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
			# The street lamps' light where it stands (the planter turns it into its brightness, then its fade).
			var lamp := _lamp_light(t.origin) if not _lamps.is_empty() else Color(0, 0, 0)
			buf[b + 15] = (lamp.r + lamp.g + lamp.b) / 3.0
			lo = lo.min(t.origin)
			hi = hi.max(t.origin)
		if not xfs.is_empty():
			out[key] = [buf, AABB(lo, hi - lo)]
	return out


## The verge signs' clear zones between s_a and s_b: [[s_lo, s_hi, side, |x| of the sign's far edge]] (upstream of
## each sign by planting_plan.gd SIGN_CLEAR_LEN, from the paving to beyond the sign).
func _sign_zones(s_a: float, s_b: float) -> Array:
	var out: Array = []
	for way: String in ["northbound", "southbound"]:
		var side := -1 if way == "northbound" else 1
		var d := float(-side)
		var list: Array = route.signs[way]
		var at: PackedFloat64Array = route.signs_s[way]
		for i in range(at.bsearch(s_a - Plan.SIGN_CLEAR_LEN), at.bsearch(s_b + Plan.SIGN_CLEAR_LEN)):
			var sg: Dictionary = list[i]
			if bool(sg["gantry"]):
				continue
			var s := float(sg["s"])
			var far := platform_edge(s, side) + 1.6 + float(sg["w"]) + 2.0
			var up := s - d * Plan.SIGN_CLEAR_LEN
			out.append([minf(s, up) - 2.0, maxf(s, up) + 2.0, side, far])
	return out


## The overbridges' chainages near a chunk.
func _bridges_near(s_a: float, s_b: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var ob_s: PackedFloat64Array = route.ob_s
	for i in range(ob_s.bsearch(s_a - 100.0), ob_s.bsearch(s_b + 100.0)):
		out.append(ob_s[i])
	return out


## Farms far off: a barn or two and a house at a corner of a few fields, 250 m to 2.3 km from the road.
func _build_farms(st: MeshKit, s0: float, s1: float, lod: int) -> void:
	var reach := 2300.0
	var umin := INF
	var umax := -INF
	var vmin := INF
	var vmax := -INF
	for s: float in [s0, s1]:
		for x: float in [-reach, reach]:
			var p := route.point(s, x) as PackedFloat64Array
			var uv := Plan.field_uv(p[0], p[1])
			umin = minf(umin, uv.x)
			umax = maxf(umax, uv.x)
			vmin = minf(vmin, uv.y)
			vmax = maxf(vmax, uv.y)
	for i in range(Plan.field_col(umin - Plan.WARP), Plan.field_col(umax + Plan.WARP) + 1):
		for j in range(Plan.field_row(i, vmin - Plan.WARP), Plan.field_row(i, vmax + Plan.WARP) + 1):
			if Route.hash2(i * 53 + 17, j * 29 + 3) > 0.05:
				continue
			var w := Plan.unwarp(Vector2(Plan.col_edge(i) + 22.0, Plan.row_edge(i, j) + 22.0))
			var xz := Plan.uv_to_xz(w.x, w.y)
			var near := nearest(xz.x, xz.y)
			if near.is_empty() or float(near[0]) < s0 or float(near[0]) >= s1:
				continue
			var ax := absf(float(near[1]))
			if ax < 250.0 or ax > reach:
				continue
			var y := land_height(float(near[0]), float(near[1]))
			var base := Vector3(xz.x - _o[0], y - _o[1], xz.y - _o[2])
			var yaw := -Plan.FIELD_ANGLE + (PI * 0.5 if Route.hash2(i, j) < 0.5 else 0.0)
			var basis := Basis(Vector3.UP, yaw)
			var wall := Color(0.52, 0.48, 0.42) if Route.hash2(j, i) < 0.6 else Color(0.36, 0.38, 0.35)
			var roof := Color(0.30, 0.31, 0.32) if Route.hash2(j, i + 1) < 0.5 else Color(0.42, 0.26, 0.20)
			_barn(st, Transform3D(basis, base), 14.0, 30.0, 6.0, wall, roof)
			if lod < 2 or ax < 1400.0:
				_barn(st, Transform3D(basis, base + basis * Vector3(24.0, 0.0, 6.0)), 10.0, 18.0, 4.5, wall * 1.05, roof)
				# The farmhouse: brick, a steeper roof.
				_barn(st, Transform3D(basis, base + basis * Vector3(-8.0, 0.0, 30.0)), 7.0, 10.0, 5.5,
						Color(0.50, 0.32, 0.25), Color(0.26, 0.24, 0.24), 0.6)


## A barn: walls w by l, h to the eaves, a pitched roof (rise: the ridge's height over the eaves per half width).
func _barn(st: MeshKit, xf: Transform3D, w: float, l: float, h: float, wall: Color, roof: Color, rise := 0.4) -> void:
	st.kind = MeshKit.KIND_MATTE
	st.gloss = 0.05
	st.color = wall
	st.box(Transform3D(xf.basis, xf * Vector3(0.0, h * 0.5 - 0.5, 0.0)), Vector3(w, h + 1.0, l))
	var r := w * 0.5 * rise
	var e := w * 0.5 + 0.4
	var hl := l * 0.5 + 0.3
	st.color = roof
	var ridge_a := xf * Vector3(0.0, h + r, -hl)
	var ridge_b := xf * Vector3(0.0, h + r, hl)
	st.quad(xf * Vector3(-e, h - 0.1, hl), xf * Vector3(-e, h - 0.1, -hl), ridge_a, ridge_b)
	st.quad(xf * Vector3(e, h - 0.1, -hl), xf * Vector3(e, h - 0.1, hl), ridge_b, ridge_a)
	st.color = wall
	st.tri(xf * Vector3(-w * 0.5, h, l * 0.5), xf * Vector3(w * 0.5, h, l * 0.5), xf * Vector3(0.0, h + r, l * 0.5))
	st.tri(xf * Vector3(w * 0.5, h, -l * 0.5), xf * Vector3(-w * 0.5, h, -l * 0.5), xf * Vector3(0.0, h + r, -l * 0.5))


## The land cover's colour, a little richer than the satellite's average (most cells are near grey).
func _land_colour(s: float, x: float) -> Color:
	var c: Color = route.land_colour(s, x)
	var grey := (c.r + c.g + c.b) / 3.0
	var k := 2.2
	return Color(clampf(grey + (c.r - grey) * k, 0.03, 0.9), clampf(grey + (c.g - grey) * k, 0.03, 0.9),
			clampf(grey + (c.b - grey) * k, 0.03, 0.9), 1.0)


# --- The central reserve and the verges ----------------------------------------------------------------------------------

## The barrier style at s: 0 steel both ways, 1 concrete step barrier, 2 planted with a steel barrier each side.
func reserve_style(s: float) -> int:
	var st := (int(route.flags_at(s)) >> 3) & 3
	return st if st <= 2 else 0


func _reserve_planted(s: float) -> bool:
	return reserve_style(s) == 2


## Runs of s over [s0, s1] sampled every ds where pred(s) is the same: [[s_a, s_b, value]].
func _runs(s0: float, s1: float, ds: float, pred: Callable) -> Array:
	var out: Array = []
	var s := s0
	var cur: Variant = pred.call(s0)
	var start := s0
	while s < s1:
		var nxt := minf(s + ds, s1)
		var v: Variant = pred.call(nxt)
		if v != cur or nxt >= s1:
			out.append([start, nxt, cur])
			start = nxt
			cur = v
		s = nxt
	return out


func _samples(s_a: float, s_b: float, ds: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var n := maxi(int(ceil((s_b - s_a) / ds)), 1)
	for i in n + 1:
		out.append(lerpf(s_a, s_b, float(i) / n))
	return out


func _build_reserve(st: MeshKit, s0: float, s1: float, lod: int) -> void:
	var ds: float = ROAD_DS[lod] * (1.0 if lod == 0 else 2.0)
	for run: Array in _runs(s0, s1, ds, Callable(self, "reserve_style")):
		var sa := float(run[0])
		var sb := float(run[1])
		var style := int(run[2])
		var ss := _samples(sa, sb, ds)
		if style == 1:
			# The concrete step barrier: 0.9 m high, 0.54 at its foot (the profile of the UK's in-situ barrier).
			st.color = Color(0.66, 0.65, 0.62)
			st.kind = MeshKit.KIND_MATTE
			st.gloss = 0.1
			var prof: Array = [Vector2(-0.27, 0.0), Vector2(-0.27, 0.08), Vector2(-0.19, 0.26), Vector2(-0.09, 0.9),
					Vector2(0.09, 0.9), Vector2(0.19, 0.26), Vector2(0.27, 0.08), Vector2(0.27, 0.0)]
			_sweep(st, ss, 0.0, prof, -0.02)
		elif lod < 2:
			# A tensioned corrugated beam on posts: both ways in the middle, or one each side of a planted reserve.
			var faces: Array = [[0.0, 0]] if style == 0 else [[-0.95, -1], [0.95, 1]]
			for f: Array in faces:
				_steel_barrier(st, ss, float(f[0]), int(f[1]), lod)


## A profile (Vector2 across, up) swept along the samples at |x| offset x (signed), its foot `drop` under the
## paving there.
func _sweep(st: MeshKit, ss: PackedFloat64Array, x: float, prof: Array, drop: float) -> void:
	var rails: Array = []
	for pi in prof.size():
		rails.append([])
	for s: float in ss:
		var ax := axes(s)
		var r: Vector3 = ax[1]
		var base := local(s, x, float(xs.surface_y(s, absf(x))) + drop)
		for pi in prof.size():
			var pv: Vector2 = prof[pi]
			(rails[pi] as Array).append(base + r * pv.x + Vector3.UP * pv.y)
	Furniture.extrude(st, rails)


## A steel safety barrier at x (signed) along the samples: a corrugated beam 0.31 m deep at 0.6 m on posts every
## 2.4 m. toward: the direction across (-1, +1: along the route's right) its traffic is on; 0: a beam on both sides
## (a central reserve's double-sided barrier).
func _steel_barrier(st: MeshKit, ss: PackedFloat64Array, x: float, toward: int, lod: int) -> void:
	st.color = SAFETY_STEEL
	st.kind = MeshKit.KIND_METAL
	st.gloss = 0.45
	var dirs: Array = [-1.0, 1.0] if toward == 0 else [float(toward)]
	for t: float in dirs:
		var o := 0.12 * t
		var b := 0.075 * t
		var prof: Array = [Vector2(o, 0.455), Vector2(o + b, 0.53), Vector2(o, 0.61), Vector2(o + b, 0.69),
				Vector2(o, 0.765)]
		_sweep(st, ss, x, prof, 0.0)
	if lod == 0:
		var post: MeshKit = models["barrier_post"]
		var m := ceilf(ss[0] / 2.4) * 2.4
		while m < ss[ss.size() - 1]:
			st.append(post, frame(m, x, float(xs.surface_y(m, absf(x))), 0))
			m += 2.4


func _build_verges(st: MeshKit, s0: float, s1: float, lod: int) -> void:
	var ds: float = ROAD_DS[lod] * 2.0
	for side: int in [-1, 1]:
		# A verge barrier where the road is on a viaduct or a high bank, and by gantry legs and bridge piers.
		var need := func(s: float) -> bool:
			var fl := int(route.flags_at(s))
			if ((fl >> 5) & 1) != 0:
				return true
			var e := platform_edge(s, side)
			var drop := float(xs.surface_y(s, e)) - land_height(s, side * (e + 8.0))
			if drop > 3.5:
				return true
			var ob_s: PackedFloat64Array = route.ob_s
			var bi := ob_s.bsearch(s - 40.0)
			return bi < ob_s.size() and ob_s[bi] < s + 40.0
		for run: Array in _runs(s0, s1, ds, need):
			if not bool(run[2]):
				continue
			var ss := _samples(float(run[0]), float(run[1]), ds)
			var x := side * (float(xs.section((float(run[0]) + float(run[1])) * 0.5, side)["paved"]) + 0.7)
			_steel_barrier(st, ss, x, -side, lod)
		# Noise barriers by towns: timber panels 3 m high at the back of the verge.
		for run: Array in _runs(s0, s1, ds * 2.0, func(s: float) -> bool: return float(route.urban_at(s)) > 0.62):
			if not bool(run[2]):
				continue
			var ss := _samples(float(run[0]), float(run[1]), ds)
			var x := side * (platform_edge((float(run[0]) + float(run[1])) * 0.5, side) + 3.2)
			st.color = Color(0.40, 0.31, 0.21)
			st.kind = MeshKit.KIND_MATTE
			st.gloss = 0.05
			var rails: Array = [[], [], []]
			for s: float in ss:
				var y := land_height(s, x)
				var r: Vector3 = axes(s)[1]
				var b := local(s, x, y - 0.2)
				rails[0].append(b)
				rails[1].append(b + Vector3.UP * 3.2)
				rails[2].append(b + Vector3.UP * 3.2 + r * side * 0.15)
			Furniture.extrude(st, rails)
		if lod > 0:
			continue
		# Marker posts every 100 m at the back of the hard shoulder; an emergency telephone every kilometre on roads
		# with a hard shoulder.
		var m := ceilf(s0 / 100.0) * 100.0
		while m < s1:
			var e := platform_edge(m, side) + 0.6
			var y := land_height(m, side * e)
			st.append(models["marker_post"], frame(m, side * e, y, side))
			if int(roundf(m / 100.0)) % 10 == 0 and XS.has_hs(int(xs.lanes_n(m))):
				st.append(models["phone"], frame(m + 3.0 * -side, side * (e + 0.5), y, side))
			m += 100.0
		# The boundary fence: timber posts every 3 m, three wires.
		var posts := _samples(s0, s1, 3.0)
		var wires: Array = [[], [], [], []]
		for ps: float in posts:
			var fx := side * fence_x(ps, side)
			var fy := land_height(ps, fx)
			st.append(models["fence_post"], frame(ps, fx, fy - 0.05, 0))
			var bp := local(ps, fx, fy)
			for wi in 2:
				(wires[wi * 2] as Array).append(bp + Vector3.UP * (0.55 + wi * 0.45))
				(wires[wi * 2 + 1] as Array).append(bp + Vector3.UP * (0.58 + wi * 0.45))
		st.color = Color(0.48, 0.48, 0.46)
		st.kind = MeshKit.KIND_METAL
		Furniture.extrude(st, [wires[0], wires[1]])
		Furniture.extrude(st, [wires[2], wires[3]])


# --- Lamps -------------------------------------------------------------------------------------------------------------

## The street lighting at s: Vector2i(style, metres between columns), 0 where it is dark:
##   1 low-pressure sodium, twin arms on a central column every 42 m; 2 high-pressure sodium, the same;
##   3 white LED on single-arm columns on both verges every 36 m; 4 high-pressure sodium centrally every 63 m.
func lamp_plan(s: float) -> Vector2i:
	var fl := int(route.flags_at(s))
	if (fl & 1) == 0:
		return Vector2i.ZERO
	var block := int(floor(s / LAMP_BLOCK))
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


static func _hash_u(n: int) -> float:
	var x := sin(float(n) * 12.9898 + 78.233) * 43758.5453
	return x - floorf(x)


static func lamp_colour(style: int) -> Color:
	match style:
		1:
			return Furniture.LAMP_SOX
		3:
			return Furniture.LAMP_LED
		_:
			return Furniture.LAMP_SON


## The columns between s_a and s_b: [{s, x (signed), model, facing, colour, heads: [Vector3 local]}].
func _columns(s_a: float, s_b: float) -> Array:
	var out: Array = []
	for pitch: int in [42, 36, 63]:
		var i := int(ceil(s_a / pitch))
		while i * pitch < s_b:
			var s := float(i * pitch)
			i += 1
			var plan := lamp_plan(s)
			if plan.x == 0 or plan.y != pitch:
				continue
			var col := lamp_colour(plan.x)
			if plan.x == 3:
				for side: int in [-1, 1]:
					var x := side * (platform_edge(s, side) + 1.6)
					var sec: Dictionary = xs.section(s, side)
					var sl: Dictionary = sec["slip"]
					# Beside a slip road that has not yet parted far: the column stands beyond the slip road.
					if not sl.is_empty() and float(sl["xin"]) - float(sec["paved"]) < 14.0:
						x = side * (float(sl["xout"]) + 2.0)
					var xf := frame(s, x, land_height(s, x), side)
					var heads: Array = []
					for hp: Vector3 in Furniture.LAMP_HEADS["lamp_single"]:
						heads.append(xf * hp)
					out.append({"s": s, "model": "lamp_single", "xf": xf, "colour": col, "heads": heads})
			else:
				var xf := frame(s, 0.0, float(xs.surface_y(s, 0.0)) - 0.02, 0)
				var heads: Array = []
				for hp: Vector3 in Furniture.LAMP_HEADS["lamp_twin"]:
					heads.append(xf * hp)
				out.append({"s": s, "model": "lamp_twin", "xf": xf, "colour": col, "heads": heads})
	return out


func _lamp_heads(s_a: float, s_b: float) -> Array:
	var out: Array = []
	for c: Dictionary in _columns(s_a, s_b):
		for h: Vector3 in c["heads"]:
			out.append([h, c["colour"]])
	return out


## The street lamps' light at a point of the chunk (a baked pool: no live light). A luminaire's spread is wide
## and flat (a motorway's lighting is even to about 0.4): the falloff is softer than a bare point's.
func _lamp_light(p: Vector3) -> Color:
	var sum := Color(0, 0, 0)
	for l: Array in _lamps:
		var lp: Vector3 = l[0]
		var dx := p.x - lp.x
		var dz := p.z - lp.z
		var r2 := dx * dx + dz * dz
		if r2 > LAMP_REACH * LAMP_REACH:
			continue
		var h := maxf(lp.y - p.y, 1.0)
		var e := h * h * h / pow(h * h + 0.32 * r2, 1.5)
		e *= 1.0 - smoothstep(LAMP_REACH * 0.7, LAMP_REACH, sqrt(r2))
		var c: Color = l[1]
		sum += c * e
	return sum


func _build_lamps(st: MeshKit, halos: Array, s0: float, s1: float, lod: int) -> void:
	for c: Dictionary in _columns(s0, s1):
		if lod < 2:
			st.append(models[str(c["model"])], c["xf"])
		for h: Vector3 in c["heads"]:
			halos.append([h + Vector3(0.0, -0.1, 0.0), c["colour"], 1.0])


# --- Signs and gantries --------------------------------------------------------------------------------------------------

func _build_signs(st: MeshKit, signs: MeshKit, s0: float, s1: float, lod: int) -> void:
	var atlas: Dictionary = route.atlas
	for way: String in ["northbound", "southbound"]:
		var side := -1 if way == "northbound" else 1
		var list: Array = route.signs[way]
		var at: PackedFloat64Array = route.signs_s[way]
		for i in range(at.bsearch(s0), at.bsearch(s1)):
			var sg: Dictionary = list[i]
			var s := float(sg["s"])
			if bool(sg["gantry"]):
				_gantry(st, signs, atlas, sg, s, side, lod)
			else:
				_verge_sign(st, signs, atlas, sg, s, side, lod)


## A face of the sheet as a quad standing in `xf` (its middle at the origin, facing +z), w by h.
func _face(signs: MeshKit, atlas: Dictionary, key: String, xf: Transform3D, w: float, h: float,
		matrix_key := "") -> void:
	if not atlas.has(key):
		return
	var uv: Vector4 = atlas[key]["uv"]
	var lit := uv
	if matrix_key != "" and atlas.has(matrix_key):
		lit = atlas[matrix_key]["uv"]
	signs.color = Color(1, 1, 1, 1.0 if matrix_key != "" else 0.0)
	signs.kind = lit.x
	signs.gloss = lit.y
	var nrm := (xf.basis * Vector3.BACK).normalized()
	var corners := [Vector3(-w * 0.5, -h * 0.5, 0.0), Vector3(w * 0.5, -h * 0.5, 0.0), Vector3(w * 0.5, h * 0.5, 0.0),
			Vector3(-w * 0.5, h * 0.5, 0.0)]
	var uvs := [Vector2(uv.x, uv.y + uv.w), Vector2(uv.x + uv.z, uv.y + uv.w), Vector2(uv.x + uv.z, uv.y),
			Vector2(uv.x, uv.y)]
	var luv := [Vector2(lit.x, lit.y + lit.w), Vector2(lit.x + lit.z, lit.y + lit.w), Vector2(lit.x + lit.z, lit.y),
			Vector2(lit.x, lit.y)]
	var base: int = signs.count()
	for c in 4:
		signs.kind = (luv[c] as Vector2).x
		signs.gloss = (luv[c] as Vector2).y
		signs.vertex(xf * (corners[c] as Vector3), nrm, uvs[c])
	signs.idx4(base, base + 1, base + 2, base + 3)


func _verge_sign(st: MeshKit, signs: MeshKit, atlas: Dictionary, sg: Dictionary, s: float, side: int,
		lod: int) -> void:
	var w := float(sg["w"])
	var h := float(sg["h"])
	var countdown := str(sg["kind"]) == "countdown"
	var e := platform_edge(s, side)
	var cx := e + (1.0 if countdown else 1.6 + w * 0.5)
	var ground := land_height(s, side * cx)
	var bottom := 0.25 if countdown else 1.5
	var xf := frame(s, side * cx, ground, side)
	# A slight turn towards the road (signs are set a few degrees off square to the traffic).
	xf.basis = xf.basis * Basis(Vector3.UP, deg_to_rad(4.0))
	var face_xf := Transform3D(xf.basis, xf * Vector3(0.0, bottom + h * 0.5, 0.0))
	_face(signs, atlas, str(sg["key"]), face_xf, w, h)
	# Its back, its frame and its posts.
	st.color = Color(0.36, 0.38, 0.40)
	st.kind = MeshKit.KIND_SIGN_BACK
	st.gloss = 0.2
	st.box(Transform3D(xf.basis, xf * Vector3(0.0, bottom + h * 0.5, -0.05)), Vector3(w + 0.04, h + 0.04, 0.08))
	if lod == 2:
		return
	st.color = Furniture.GALV
	st.kind = MeshKit.KIND_METAL
	var top := bottom + h * 0.8
	if countdown:
		st.box(Transform3D(xf.basis, xf * Vector3(0.0, bottom * 0.5, -0.06)), Vector3(0.12, bottom + 0.1, 0.08))
		return
	var n_posts := 1 if w < 1.6 else (2 if w < 4.5 else 3)
	for pi in n_posts:
		var px := 0.0 if n_posts == 1 else lerpf(-w * 0.32, w * 0.32, float(pi) / (n_posts - 1))
		st.box(Transform3D(xf.basis, xf * Vector3(px, top * 0.5 - 0.2, -0.16)), Vector3(0.16, top + 0.4, 0.16))


func _gantry(st: MeshKit, signs: MeshKit, atlas: Dictionary, sg: Dictionary, s: float, side: int,
		lod: int) -> void:
	var sec: Dictionary = xs.section(s, side)
	var n := int(sec["n"])
	var paved := float(sec["paved"])
	var key := str(sg["key"])
	var signals := key == ""
	var cantilever := signals and n <= 3
	var ground := float(xs.surface_y(s, paved))
	var outer := paved + 1.7
	var inner := 0.75
	var beam_y := 7.3 if not signals else 6.8
	var xf := frame(s, 0.0, float(xs.surface_y(s, 0.0)), side)
	# xf: x towards the reserve, +z towards oncoming traffic. Positions across are -|x| (x toward the reserve).
	var steel := Color(0.50, 0.53, 0.55)
	st.color = steel
	st.kind = MeshKit.KIND_METAL
	st.gloss = 0.3
	var leg_h := beam_y + 0.6
	var dy := ground - float(xs.surface_y(s, 0.0))
	# Legs: a pair of square hollow sections on a plinth at the verge, and in the reserve for a portal.
	var legs: Array[float] = [outer]
	if not cantilever:
		legs.append(inner)
	for lx: float in legs:
		var ly := dy if lx > 1.0 else 0.0
		st.color = Color(0.6, 0.6, 0.57)
		st.kind = MeshKit.KIND_MATTE
		st.box(Transform3D(xf.basis, xf * Vector3(-lx, ly + 0.25, 0.0)), Vector3(1.2, 0.5, 1.6))
		st.color = steel
		st.kind = MeshKit.KIND_METAL
		for dz: float in [-0.5, 0.5]:
			st.box(Transform3D(xf.basis, xf * Vector3(-lx, ly + leg_h * 0.5, dz)), Vector3(0.36, leg_h, 0.36))
	# The beam: a truss of two chords and posts, as boxes.
	var b_in := inner - 0.4 if not cantilever else XS.INNER + 0.4
	var b_out := outer + 0.3
	var span := b_out - b_in
	var mid := -(b_in + b_out) * 0.5
	for cy: float in [beam_y, beam_y + 1.1]:
		for dz: float in [-0.5, 0.5]:
			st.box(Transform3D(xf.basis, xf * Vector3(mid, cy, dz)), Vector3(span, 0.18, 0.18))
	if lod < 2:
		var k := 0
		var bx := b_in
		while bx <= b_out:
			st.box(Transform3D(xf.basis, xf * Vector3(-bx, beam_y + 0.55, 0.0)), Vector3(0.12, 1.1, 1.0))
			bx += 2.0
			k += 1
	# What it carries.
	if signals:
		var lanes_shown := mini(n, 5)
		for ln in lanes_shown:
			var lx := XS.INNER + XS.LANE * (ln + 0.5)
			var fxf := Transform3D(xf.basis, xf * Vector3(-lx, beam_y - 0.75, 0.62))
			st.color = Color(0.12, 0.12, 0.13)
			st.kind = MeshKit.KIND_SIGN_BACK
			st.box(Transform3D(xf.basis, xf * Vector3(-lx, beam_y - 0.75, 0.5)), Vector3(1.35, 1.35, 0.3))
			_face(signs, atlas, "matrix_blank", fxf, 1.2, 1.2, "matrix_50")
	else:
		var w := float(sg["w"])
		var h := float(sg["h"])
		var cx := XS.INNER + XS.LANE * n * 0.5
		var fy := beam_y + 0.55
		var fxf := Transform3D(xf.basis, xf * Vector3(-cx, fy, 0.7))
		st.color = Color(0.36, 0.38, 0.40)
		st.kind = MeshKit.KIND_SIGN_BACK
		st.box(Transform3D(xf.basis, xf * Vector3(-cx, fy, 0.62)), Vector3(w + 0.06, h + 0.06, 0.1))
		_face(signs, atlas, key, fxf, w, h)


# --- Bridges -----------------------------------------------------------------------------------------------------------

func _build_bridges(st: MeshKit, s0: float, s1: float, lod: int) -> void:
	var obs: Array = route.overbridges
	var at: PackedFloat64Array = route.ob_s
	for i in range(at.bsearch(s0), at.bsearch(s1)):
		_overbridge(st, obs[i], i, lod)
	# A services' restaurant on a bridge over the road.
	for lm: Dictionary in route.landmarks:
		var s := float(lm["s"])
		if s >= s0 and s < s1 and str(lm["kind"]) == "bridge_cafe":
			_overbridge(st, {"s": s, "w": 16.0, "skew": 0.0, "kind": Route.BRIDGE_ROAD}, 7, lod, true)


## A bridge over the motorway. Families (by its number): A, the M1's own 1959 design: four spans, slim piers in the
## reserve and at each verge, bank seats on the cutting's slopes; B, two spans, a central pier of round columns and
## solid abutments at the verges; rail: steel girders, two spans; foot: a slim steel deck on three columns.
func _overbridge(st: MeshKit, ob: Dictionary, index: int, lod: int, cafe := false) -> void:
	var s := float(ob["s"])
	var skew := clampf(float(ob["skew"]), deg_to_rad(-45.0), deg_to_rad(45.0))
	var kind := int(ob["kind"])
	var w := clampf(float(ob["w"]), 4.0, 26.0)
	var e_l := platform_edge(s, -1)
	var e_r := platform_edge(s, 1)
	var road_y := float(xs.surface_y(s, 0.0))
	var foot := kind == Route.BRIDGE_FOOT
	var depth := 0.8 if foot else (1.6 if kind == Route.BRIDGE_RAIL else 1.15)
	var soffit := road_y + HEADROOM + (0.4 if foot else 0.0)
	var deck_y := soffit + depth
	var family := index % 2
	var ax := axes(s)
	var f: Vector3 = ax[0]
	var r: Vector3 = ax[1]
	# The deck's own axes: across the motorway turned by its skew.
	var across := (r * cos(skew) + f * sin(skew)).normalized()
	var along := Vector3.UP.cross(across).normalized()
	var basis := Basis(across, Vector3.UP, along)
	var centre := local(s, 0.0, 0.0)
	centre.y = 0.0
	var half := maxf(e_l, e_r) + (12.0 if family == 0 and not foot else 5.0)
	half /= maxf(cos(skew), 0.5)
	var concrete := Color(0.60, 0.59, 0.56) if kind != Route.BRIDGE_RAIL else Color(0.30, 0.32, 0.35)
	if cafe:
		concrete = Color(0.55, 0.53, 0.50)
	var at := func(u: float, y_abs: float, v := 0.0) -> Vector3:
		return centre + across * u + along * v + Vector3.UP * (y_abs - _o[1])
	# The deck: a beam of depth `depth`, its edge beams darker, and its parapets.
	st.color = concrete
	st.kind = MeshKit.KIND_METAL if kind == Route.BRIDGE_RAIL else MeshKit.KIND_MATTE
	st.gloss = 0.15
	st.box(Transform3D(basis, at.call(0.0, soffit + depth * 0.5)), Vector3(half * 2.0, depth, w), true)
	st.color = concrete * 0.86
	for sd: float in [-1.0, 1.0]:
		st.box(Transform3D(basis, at.call(0.0, deck_y + 0.55, sd * (w * 0.5 - 0.2))),
				Vector3(half * 2.0, 1.1 if not foot else 1.3, 0.35 if not foot else 0.08))
	if cafe:
		# The restaurant: a glazed box on the deck, its windows lit after dark.
		st.color = Color(0.52, 0.50, 0.47)
		st.box(Transform3D(basis, at.call(0.0, deck_y + 2.4)), Vector3(half * 1.6, 4.6, w - 1.0))
		st.color = Color(1.0, 0.86, 0.6)
		st.kind = MeshKit.KIND_WINDOW
		for sd: float in [-1.0, 1.0]:
			st.box(Transform3D(basis, at.call(0.0, deck_y + 2.6, sd * (w * 0.5 - 0.45))),
					Vector3(half * 1.5, 2.0, 0.1))
		st.kind = MeshKit.KIND_MATTE
	# Its road surface (dark) and kerbs.
	if not foot:
		st.color = ASPHALT
		st.box(Transform3D(basis, at.call(0.0, deck_y + 0.03)), Vector3(half * 2.0, 0.06, w - 1.2))
	# Piers and abutments.
	st.color = Color(0.63, 0.62, 0.59)
	st.kind = MeshKit.KIND_MATTE
	var pier_h := soffit - road_y
	var pier_at := func(u: float) -> float:
		# The ground under a point along the deck's axis (u from the motorway's middle).
		var x := u * cos(skew)
		if absf(x) < XS.RESERVE + 0.5:
			return road_y - 0.05
		return land_height(s + u * sin(skew), x)
	var piers: Array[float] = [0.0]
	if foot:
		piers = [0.0, -(e_l + 1.5), e_r + 1.5]
	elif kind == Route.BRIDGE_RAIL or family == 1:
		piers = [0.0]
	else:
		piers = [0.0, -(e_l + 2.6), e_r + 2.6]
	for pu: float in piers:
		var u := pu / maxf(cos(skew), 0.5)
		var gy: float = pier_at.call(u)
		var h := soffit - gy
		if h < 0.3:
			continue
		if foot:
			st.box(Transform3D(basis, at.call(u, gy + h * 0.5)), Vector3(0.5, h, 0.5))
		elif family == 1 and pu == 0.0:
			for cz: float in [-w * 0.32, 0.0, w * 0.32]:
				st.cyl(Transform3D(basis, at.call(u, gy, cz)), 0.45, 0.45, h, 8, false)
			st.box(Transform3D(basis, at.call(u, soffit - 0.4)), Vector3(1.4, 0.8, w * 0.9))
		else:
			# A slim wall pier with rounded ends, as the 1959 bridges have.
			st.box(Transform3D(basis, at.call(u, gy + h * 0.5)), Vector3(0.9, h, minf(w * 0.75, 9.0)))
	# Abutments: a bank seat high on the slope (A) or a solid wall at the verge (B, rail).
	for sd: float in [-1.0, 1.0]:
		var e := e_l if sd < 0.0 else e_r
		var u := sd * (half - 1.0)
		var gy: float = pier_at.call(u)
		if family == 1 or kind == Route.BRIDGE_RAIL:
			u = sd * (e + 3.2) / maxf(cos(skew), 0.5)
			gy = road_y - 0.1
			st.box(Transform3D(basis, at.call(u, gy + (soffit - gy) * 0.5)), Vector3(1.4, soffit - gy, w + 3.0))
			# Wing walls.
			for wz: float in [-1.0, 1.0]:
				st.box(Transform3D(basis, at.call(u + sd * 2.5, gy + (soffit - gy) * 0.45, wz * (w * 0.5 + 1.5))),
						Vector3(5.0, (soffit - gy) * 0.9, 0.5))
		else:
			var hh := maxf(soffit - gy, 0.5)
			st.box(Transform3D(basis, at.call(u, gy + hh * 0.5 - 0.3)), Vector3(2.4, hh + 0.6, w + 1.0))
		if foot or lod == 2:
			continue
		# The road over it leads off onto the land: an approach on a bank down to the ground, then on the land.
		_approach(st, s, skew, sd, half, w, deck_y, centre, across, along)


## The crossing road beyond a bridge's end: down a bank at 1 in 25 to the land, then on along the land 120 m.
func _approach(st: MeshKit, s: float, skew: float, sd: float, half: float, w: float, deck_y: float,
		centre: Vector3, across: Vector3, along: Vector3) -> void:
	var pts: Array = []
	var y := deck_y
	var u := half
	var on_land := 0.0
	while on_land < 120.0 and u < half + 400.0:
		var x := sd * u * cos(skew)
		var gs := s + sd * u * sin(skew)
		var g := land_height(gs, x) if absf(x) < 2500.0 else y
		if y > g + 0.3:
			y = maxf(y - 0.04 * 10.0, g + 0.15)
		else:
			y = g + 0.15
			on_land += 10.0
		pts.append([u, y, g])
		u += 10.0
	for i in pts.size() - 1:
		var a: Array = pts[i]
		var b: Array = pts[i + 1]
		var pa := centre + across * (sd * float(a[0])) + Vector3.UP * (float(a[1]) - _o[1])
		var pb := centre + across * (sd * float(b[0])) + Vector3.UP * (float(b[1]) - _o[1])
		var hw := along * (w * 0.5 - 0.6)
		st.color = ASPHALT
		st.kind = MeshKit.KIND_MATTE
		st.quad(pa - hw, pb - hw, pb + hw, pa + hw)
		# The bank under it, where it stands above the land.
		var ga := float(a[2])
		var gb := float(b[2])
		if float(a[1]) > ga + 0.5 or float(b[1]) > gb + 0.5:
			st.color = GRASS
			st.kind = MeshKit.KIND_GRASS
			for sz: float in [-1.0, 1.0]:
				var ea := pa + hw * sz
				var eb := pb + hw * sz
				var spread_a := maxf(float(a[1]) - ga, 0.0) * 1.6 + 0.5
				var spread_b := maxf(float(b[1]) - gb, 0.0) * 1.6 + 0.5
				var fa := ea + along.normalized() * sz * spread_a
				var fb := eb + along.normalized() * sz * spread_b
				fa.y = ga - 0.4 - _o[1]
				fb.y = gb - 0.4 - _o[1]
				st.quad(ea, fa, fb, eb)


# --- Rivers ----------------------------------------------------------------------------------------------------------------

## Where a river passes under the road: water in its channel, the road's deck edges and parapets over it.
func _build_rivers(st: MeshKit, s0: float, s1: float, lod: int) -> void:
	for rv: Dictionary in route.rivers:
		var s := float(rv["s"])
		if s < s0 or s >= s1:
			continue
		var water := minf(float(route.ground(s, 60.0)) - 2.5, float(route.road_level(s)) - 6.5)
		var ax := axes(s)
		var f: Vector3 = ax[0]
		var r: Vector3 = ax[1]
		var c := local(s, 0.0, water)
		st.color = Color(0.18, 0.22, 0.24)
		st.kind = MeshKit.KIND_WATER
		st.gloss = 0.9
		st.quad(c - r * 600.0 - f * 7.0, c + r * 600.0 - f * 7.0, c + r * 600.0 + f * 7.0, c - r * 600.0 + f * 7.0)
		if lod == 2:
			continue
		# The deck's fascia and parapets on both outer edges, over the channel's width and its banks.
		st.color = Color(0.64, 0.63, 0.60)
		st.kind = MeshKit.KIND_MATTE
		st.gloss = 0.1
		for side: int in [-1, 1]:
			var ss := _samples(s - 22.0, s + 22.0, 5.0)
			var e := platform_edge(s, side)
			var prof: Array = [Vector2(-0.25 * side, -1.4), Vector2(0.0, -1.4), Vector2(0.0, 1.0),
					Vector2(-0.3 * side, 1.0), Vector2(-0.3 * side, 0.0)]
			var rails: Array = []
			for pv in prof.size():
				rails.append([])
			for sm: float in ss:
				var rr: Vector3 = axes(sm)[1]
				var b := local(sm, side * e, float(xs.surface_y(sm, e)))
				for pv in prof.size():
					var v2: Vector2 = prof[pv]
					(rails[pv] as Array).append(b + rr * (side * v2.x * -1.0) + Vector3.UP * v2.y)
			Furniture.extrude(st, rails)
			# Abutments at the banks.
			for bank: float in [-1.0, 1.0]:
				var bs := s + bank * 13.0
				var by := land_height(bs, side * (e - 2.0))
				var top := float(xs.surface_y(bs, e)) - 1.4
				if top - by > 0.3:
					st.box(Transform3D(Basis(r, Vector3.UP, -f), local(bs, side * e * 0.5, (top + by) * 0.5)),
							Vector3(e + 1.0, top - by, 1.2))


# --- The skyline and the landmarks ----------------------------------------------------------------------------------------

func _build_skyline(st: MeshKit, halos: Array, s0: float, s1: float, lod: int) -> void:
	var sky: Array = route.skyline
	var at: PackedFloat64Array = route.sky_s
	for i in range(at.bsearch(s0), at.bsearch(s1)):
		var sk: Dictionary = sky[i]
		var s := float(sk["s"])
		var x := float(sk["lat"])
		# Never on the road: things the data puts within the platform stand beyond it.
		var e := platform_edge(s, -1 if x < 0.0 else 1) + 12.0
		if absf(x) < e:
			x = signf(x if x != 0.0 else 1.0) * e
		var g := land_height(s, x)
		var h := maxf(float(sk["h"]), 8.0)
		var xf := Transform3D(Basis(Vector3.UP, float(i) * 0.7), local(s, x, g - 0.3))
		match int(sk["kind"]):
			Route.SKY_PYLON:
				# Pylons stand square to their line; the line runs roughly across the road here.
				var b := axes(s)
				var bf: Vector3 = b[0]
				var br: Vector3 = b[1]
				xf.basis = Basis(br, Vector3.UP, -bf).scaled_local(Vector3.ONE * (h / 46.0))
				st.append(models["pylon"], xf)
			Route.SKY_MAST:
				xf.basis = xf.basis.scaled_local(Vector3.ONE * (h / 45.0))
				st.append(models["mast"], xf)
				halos.append([xf * Vector3(0.0, 45.3, 0.0), Color(1.0, 0.1, 0.06), 0.6])
			Route.SKY_CHIMNEY:
				xf.basis = xf.basis.scaled_local(Vector3(1.0, h / 199.0, 1.0) * clampf(h / 120.0, 0.25, 1.0))
				st.append(models["chimney"], xf)
			Route.SKY_TURBINE:
				xf.basis = xf.basis.scaled_local(Vector3.ONE * (h / 120.0))
				st.append(models["turbine"], xf)
	for lm: Dictionary in route.landmarks:
		var s := float(lm["s"])
		if s < s0 or s >= s1:
			continue
		var x := float(lm["lat"])
		match str(lm["kind"]):
			"cooling_towers_8":
				# A power station: eight towers in two rows of four, and its chimney.
				var side := signf(x) if x != 0.0 else 1.0
				for row in 2:
					for col in 4:
						var ts := s + (col - 1.5) * 108.0
						var tx := x + side * row * 115.0
						var g := land_height(ts, tx)
						st.append(models["cooling_tower"], Transform3D(Basis(), local(ts, tx, g - 0.5)))
				var cs := s - 60.0
				var cxp := x + side * 250.0
				var cxf := Transform3D(Basis(), local(cs, cxp, land_height(cs, cxp) - 0.5))
				st.append(models["chimney"], cxf)
				halos.append([cxf * Vector3(0.0, 196.0, 0.0), Color(1.0, 0.1, 0.06), 1.2])
			"emley_mast":
				var g := land_height(s, x)
				var mxf := Transform3D(Basis(), local(s, x, g - 0.5))
				st.color = Color(0.64, 0.64, 0.62)
				st.kind = MeshKit.KIND_MATTE
				st.cyl(mxf, 12.0, 7.0, 275.0, 12, true)
				st.box(Transform3D(Basis(), mxf * Vector3(0.0, 271.0, 0.0)), Vector3(20.0, 9.0, 20.0))
				st.color = Color(0.75, 0.75, 0.75)
				st.cyl(Transform3D(Basis(), mxf * Vector3(0.0, 275.0, 0.0)), 2.5, 1.0, 55.0, 6, true)
				halos.append([mxf * Vector3(0.0, 330.5, 0.0), Color(1.0, 0.1, 0.06), 1.4])
