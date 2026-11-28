extends RefCounted

## Where things grow along a chunk of road (docs/environments/roadway.md), as plain data for whoever draws plants:
## for now roadway/planting_placeholder.gd draws grey-green shapes; the flora library will draw the same plan with
## real plants (FloraLibrary.make_multimesh(id, lod, transforms, custom)). Nothing here is a plant model.
##
## The plan of a chunk: {kind: {"xf": Array[Transform3D], "custom": PackedColorArray}} in the chunk's own frame (its
## origin, unrotated: x east, y up, z south). A transform's basis carries the plant's size: x and z its spread
## (metres), y its height (metres); for a hedge, z is the length of the run it stands for. custom: r a seed in
## [0, 1), g a variety (0..1: which species in the kind's mix, by the land), b the density (0..1), a the age (0
## young .. 1 mature).
## Kinds:
##   verge_grass    a patch of rough grass on a verge or a slope (spread: the patch)
##   tall_herb      cow parsley, hogweed, willowherb: a clump at the back of a verge, on banks
##   flowers        a drift of wild flowers on a cutting's or a bank's face
##   hedge          a run of field or boundary hedge (hawthorn, blackthorn, hazel)
##   scrub          a shrub of the planted motorway banks (hawthorn, dogwood, blackthorn, field maple)
##   tree           a single tree (hedgerow oak and ash; birch and ash on the banks)
##   wood           a tree inside a wood block (near); a wood block as a whole further out (lod 2: the
##                  transform spans the block, custom.b 1)
##   reserve_shrub  a shrub in a planted central reserve
## Fields: the land is divided into fields by a grid (field_at()), the same that env_roadway_land.gdshader draws:
## hedges run on the fields' edges, so the plan and the land agree.
##
##   static plan_chunk(ctx) -> Dictionary
##   static field_at(X, Z) -> Vector4i  the field's (column, row) and whether its edges have hedges (x: west edge,
##   ...) as [col, row, hedge_west, hedge_north]
##   static FIELD_* constants (the shader has the same numbers)

const Route := preload("res://scripts/env/systems/roadway/route_data.gd")
const XS := preload("res://scripts/env/systems/roadway/cross_section.gd")

const KINDS: Array[String] = ["verge_grass", "tall_herb", "flowers", "hedge", "scrub", "tree", "wood",
		"reserve_shrub"]
## The field grid, turned FIELD_ANGLE from the compass: columns FIELD_W wide (+- FIELD_WJ), rows in each column
## FIELD_H long (+- FIELD_HJ). env_roadway_land.gdshader has the same.
const FIELD_ANGLE := 0.42
const FIELD_W := 260.0
const FIELD_WJ := 110.0
const FIELD_H := 210.0
const FIELD_HJ := 120.0
## Share of field edges with a hedge, of hedges with a tree every so often.
const HEDGE_SHARE := 0.78
## How far from the road the plan reaches, by the chunk's level of detail (metres): fine things (verges), trees and
## hedges, wood blocks as wholes.
const REACH_FINE := [70.0, 0.0, 0.0]
const REACH_TREES := [420.0, 280.0, 0.0]
const REACH_BLOCKS := [1400.0, 1600.0, 1800.0]


static func _empty() -> Dictionary:
	var out := {}
	for k in KINDS:
		out[k] = {"xf": [], "custom": []}
	return out


static func _add(plan: Dictionary, kind: String, xf: Transform3D, custom: Color) -> void:
	(plan[kind]["xf"] as Array).append(xf)
	(plan[kind]["custom"] as Array).append(custom)


## The rotated field frame: [u, v] of an absolute (X, Z).
static func field_uv(x: float, z: float) -> Vector2:
	var c := cos(FIELD_ANGLE)
	var s := sin(FIELD_ANGLE)
	return Vector2(x * c + z * s, -x * s + z * c)


static func uv_to_xz(u: float, v: float) -> Vector2:
	var c := cos(FIELD_ANGLE)
	var s := sin(FIELD_ANGLE)
	return Vector2(u * c - v * s, u * s + v * c)


## A column's west edge (u) and a row's north edge (v) within column i.
static func col_edge(i: int) -> float:
	return i * FIELD_W + (Route.hash2(i, 7) - 0.5) * FIELD_WJ


static func row_edge(i: int, j: int) -> float:
	return j * FIELD_H + (Route.hash2(i * 31 + 5, j) - 0.5) * FIELD_HJ


static func field_col(u: float) -> int:
	var i := floori(u / FIELD_W)
	if u < col_edge(i):
		return i - 1
	if u >= col_edge(i + 1):
		return i + 1
	return i


static func field_row(i: int, v: float) -> int:
	var j := floori(v / FIELD_H)
	if v < row_edge(i, j):
		return j - 1
	if v >= row_edge(i, j + 1):
		return j + 1
	return j


static func hedge_on_col(i: int, j: int) -> bool:
	return Route.hash2(i * 13 + 1, j * 7 + 3) < HEDGE_SHARE


static func hedge_on_row(i: int, j: int) -> bool:
	return Route.hash2(i * 17 + 9, j * 5 + 1) < HEDGE_SHARE


## The plan for a chunk. ctx: {route, xs, s0, s1, lod, origin (PackedFloat64Array X, Y, Z), height (Callable s, x ->
## absolute y), fence (Callable s, side -> |x| of the boundary fence), reserve_planted (Callable s -> bool),
## nearest (Callable X, Z -> [s, x] on the centreline near the chunk)}.
static func plan_chunk(ctx: Dictionary) -> Dictionary:
	var plan := _empty()
	var route: Route = ctx["route"]
	var s0: float = ctx["s0"]
	var s1: float = ctx["s1"]
	var lod: int = ctx["lod"]
	var o: PackedFloat64Array = ctx["origin"]
	var height: Callable = ctx["height"]
	var fence: Callable = ctx["fence"]
	var seed_base := int(s0)
	_verges(plan, ctx, route, s0, s1, lod, o, height, fence, seed_base)
	_fields(plan, ctx, route, s0, s1, lod, o, height, fence)
	for kind: String in plan:
		plan[kind]["custom"] = PackedColorArray(plan[kind]["custom"])
	return plan


static func _local(route: Route, o: PackedFloat64Array, s: float, x: float, y: float) -> Vector3:
	var p: PackedFloat64Array = route.point(s, x)
	return Vector3(p[0] - o[0], y - o[1], p[1] - o[2])


## Verges, banks and the central reserve.
static func _verges(plan: Dictionary, ctx: Dictionary, route: Route, s0: float, s1: float, lod: int,
		o: PackedFloat64Array, height: Callable, fence: Callable, seed_base: int) -> void:
	var xs: XS = ctx["xs"]
	var planted: Callable = ctx["reserve_planted"]
	var fine := float(REACH_FINE[lod]) > 0.0
	var step := 6.0 if lod == 0 else 14.0
	var s := ceilf(s0 / step) * step
	while s < s1:
		var cell := int(s / step)
		if planted.call(s):
			_add(plan, "reserve_shrub", Transform3D(Basis().scaled_local(Vector3(1.1, 1.2, 2.6 + Route.hash1(cell + 5) * 2.0)),
					_local(route, o, s, 0.0, float(height.call(s, 0.0)) - 0.05)),
					Color(Route.hash1(cell), 0.5, 0.9, 0.8))
		for side: int in [-1, 1]:
			var sec: Dictionary = xs.section(s, side)
			var edge := float(sec["paved"]) + 0.5
			var f := float(fence.call(s, side))
			var h1 := Route.hash2(cell, side + 11)
			var h2 := Route.hash2(cell * 3 + 1, side + 7)
			var h3 := Route.hash2(cell * 7 + 2, side + 3)
			# The bank between the verge and the fence: how high it is decides what grows on it.
			var mid := lerpf(edge + 3.0, f, 0.5)
			var bank := absf(float(height.call(s, side * mid)) - float(route.road_level(s)))
			if fine:
				var gx := edge + 1.2 + h1 * 2.5
				_add(plan, "verge_grass", _xf(route, o, s, side * gx, float(height.call(s, side * gx)),
						2.0 + h2 * 1.5, 0.18 + h3 * 0.12, h1), Color(h1, h2, 0.8, 0.5))
				if h2 < 0.55:
					var tx := edge + 3.0 + h3 * maxf(f - edge - 4.0, 1.0)
					_add(plan, "tall_herb", _xf(route, o, s + h1 * step, side * tx, float(height.call(s, side * tx)),
							1.4, 1.0 + h1 * 0.8, h2), Color(h2, h3, 0.7, 0.7))
				if bank > 1.5 and h3 < 0.45:
					var fx := lerpf(edge + 4.0, f - 2.0, h1)
					_add(plan, "flowers", _xf(route, o, s, side * fx, float(height.call(s, side * fx)), 3.5, 0.45, h3),
							Color(h3, h1, 0.6, 0.5))
			# Planted banks: scrub and young trees on any bank over two metres, thicker the higher it is.
			if bank > 2.0 and float(REACH_TREES[lod]) > 0.0:
				var n := 1 + int(bank / 4.0)
				for k in mini(n, 3):
					var hk := Route.hash2(cell * 11 + k, side * 5 + 17)
					var bx := lerpf(edge + 4.5, f - 1.5, Route.hash2(cell * 13 + k, side + 23))
					var by := float(height.call(s, side * bx))
					if hk < 0.7:
						_add(plan, "scrub", _xf(route, o, s + hk * step, side * bx, by, 3.0 + hk * 2.5, 2.5 + hk * 2.5, hk),
								Color(hk, Route.hash1(cell + k), 0.8, 0.6))
					elif hk < 0.9:
						_add(plan, "tree", _xf(route, o, s + hk * step, side * bx, by, 4.0 + hk * 3.0, 8.0 + hk * 6.0, hk),
								Color(hk, 0.2 + 0.3 * Route.hash1(cell * 5 + k), 0.8, 0.45))
		s += step


static func _xf(route: Route, o: PackedFloat64Array, s: float, x: float, y: float, spread: float,
		h: float, turn: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn * TAU).scaled_local(Vector3(spread, h, spread)), _local(route, o, s, x, y))


## The fields beyond the fences: hedges on their edges with trees in them, and woods where the land is wooded.
static func _fields(plan: Dictionary, ctx: Dictionary, route: Route, s0: float, s1: float, lod: int,
		o: PackedFloat64Array, height: Callable, fence: Callable) -> void:
	var nearest: Callable = ctx["nearest"]
	var reach_t := float(REACH_TREES[lod])
	var reach_b := float(REACH_BLOCKS[lod])
	var reach := maxf(reach_t, reach_b)
	# The chunk's land in the field frame: the box round its corners out to `reach`.
	var umin := INF
	var umax := -INF
	var vmin := INF
	var vmax := -INF
	for s: float in [s0, (s0 + s1) * 0.5, s1]:
		for x: float in [-reach, 0.0, reach]:
			var p: PackedFloat64Array = route.point(s, x)
			var uv := field_uv(p[0], p[1])
			umin = minf(umin, uv.x)
			umax = maxf(umax, uv.x)
			vmin = minf(vmin, uv.y)
			vmax = maxf(vmax, uv.y)
	var i0 := field_col(umin)
	var i1 := field_col(umax)
	for i in range(i0, i1 + 1):
		var ua := col_edge(i)
		var ub := col_edge(i + 1)
		var j0 := field_row(i, vmin)
		var j1 := field_row(i, vmax)
		for j in range(j0, j1 + 1):
			var va := row_edge(i, j)
			var vb := row_edge(i, j + 1)
			var centre := uv_to_xz((ua + ub) * 0.5, (va + vb) * 0.5)
			var near: Array = nearest.call(centre.x, centre.y)
			if near.is_empty():
				continue
			var cs := float(near[0])
			var cx := float(near[1])
			var owned := cs >= s0 and cs < s1
			var side := -1 if cx < 0.0 else 1
			var wood := float(route.wood_at(cs, side)) / 15.0
			var urban := float(route.urban_at(cs))
			var is_wood := Route.hash2(i * 3 + 101, j * 11 + 7) < wood * 0.85
			# A wood block as a whole, further out.
			if owned and is_wood and absf(cx) > reach_t and absf(cx) < reach_b \
					and _clear_of_road(nearest, fence, side, [Vector2(ua, va), Vector2(ub, va), Vector2(ub, vb), Vector2(ua, vb)]):
				var a := uv_to_xz(ua, va)
				var b := uv_to_xz(ub, vb)
				var cy := float(height.call(cs, cx))
				var size := Vector3(ub - ua, 14.0 + Route.hash2(i, j) * 6.0, vb - va) * 0.92
				var basis := Basis(Vector3.UP, -FIELD_ANGLE).scaled_local(size)
				_add(plan, "wood", Transform3D(basis, Vector3((a.x + b.x) * 0.5 - o[0], cy - o[1],
						(a.y + b.y) * 0.5 - o[2])), Color(Route.hash2(j, i), wood, 1.0, 1.0))
				continue
			# Further out, a hedge is one long run per field edge (still a hedge: the flora library may draw it as an
			# impostor strip).
			if owned and not is_wood and absf(cx) > reach_t and absf(cx) < reach_b and urban < 0.6:
				var hh := 2.4 + Route.hash1(i * 7 + j) * 1.2
				for e: Array in [[hedge_on_col(i, j), Vector2(ua, va), Vector2(ua, vb)],
						[hedge_on_row(i, j), Vector2(ua, va), Vector2(ub, va)]]:
					if not bool(e[0]):
						continue
					var pa: Vector2 = e[1]
					var pb: Vector2 = e[2]
					var mid := uv_to_xz((pa.x + pb.x) * 0.5, (pa.y + pb.y) * 0.5)
					var nm: Array = nearest.call(mid.x, mid.y)
					var ea := uv_to_xz(pa.x, pa.y)
					var eb := uv_to_xz(pb.x, pb.y)
					var na: Array = nearest.call(ea.x, ea.y)
					var nb: Array = nearest.call(eb.x, eb.y)
					if nm.is_empty() or na.is_empty() or nb.is_empty():
						continue
					# Never across the motorway: both ends beyond the fence on the same side.
					var fa := float(fence.call(float(na[0]), side)) + 3.0
					if float(na[1]) * side < fa or float(nb[1]) * side < fa:
						continue
					var dxz := uv_to_xz(pb.x - pa.x, pb.y - pa.y)
					var yaw := atan2(dxz.x, dxz.y)
					var my := float(height.call(float(nm[0]), float(nm[1])))
					_add(plan, "hedge", Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(2.2, hh, pa.distance_to(pb))),
							Vector3(mid.x - o[0], my - o[1], mid.y - o[2])), Color(Route.hash1(j), urban, 0.9, 0.8))
				continue
			if reach_t <= 0.0:
				continue
			# The field's west edge and its north edge are its own (each edge is drawn once).
			var edges: Array = []
			if hedge_on_col(i, j):
				edges.append([Vector2(ua, va), Vector2(ua, vb)])
			if hedge_on_row(i, j):
				edges.append([Vector2(ua, va), Vector2(ub, va)])
			for e: Array in edges:
				_hedge_run(plan, route, o, e[0], e[1], s0, s1, reach_t, height, fence, nearest, i * 7 + j, urban)
			# Trees inside a wood near the road, on a jittered grid.
			if is_wood:
				var pitch := 7.5 if lod == 0 else 12.0
				var nu := int((ub - ua) / pitch)
				var nv := int((vb - va) / pitch)
				for a in nu:
					for b in nv:
						var hu := Route.hash2(i * 1000 + a, j * 1000 + b)
						var hv := Route.hash2(j * 1000 + b + 3, i * 1000 + a + 5)
						var p := uv_to_xz(ua + (a + 0.2 + 0.6 * hu) * pitch, va + (b + 0.2 + 0.6 * hv) * pitch)
						var sx: Array = nearest.call(p.x, p.y)
						if sx.is_empty() or float(sx[0]) < s0 or float(sx[0]) >= s1:
							continue
						var px := float(sx[1])
						if absf(px) > reach_t or absf(px) < float(fence.call(float(sx[0]), -1 if px < 0.0 else 1)) + 2.0:
							continue
						var py := float(height.call(float(sx[0]), px))
						var th := 13.0 + hu * 9.0
						_add(plan, "wood", Transform3D(Basis(Vector3.UP, hv * TAU).scaled_local(Vector3(th * 0.55, th,
								th * 0.55)), Vector3(p.x - o[0], py - o[1], p.y - o[2])), Color(hu, hv, 0.9, 0.9))


## Whether every point (field frame) lies beyond the fence on `side`.
static func _clear_of_road(nearest: Callable, fence: Callable, side: int, pts: Array) -> bool:
	for p: Vector2 in pts:
		var xz := uv_to_xz(p.x, p.y)
		var n: Array = nearest.call(xz.x, xz.y)
		if n.is_empty() or float(n[1]) * side < float(fence.call(float(n[0]), side)) + 3.0:
			return false
	return true


## A hedge from a to b (field frame), in runs of 4 m; a tree in it every so often.
static func _hedge_run(plan: Dictionary, route: Route, o: PackedFloat64Array, a: Vector2, b: Vector2,
		s0: float, s1: float, reach: float, height: Callable, fence: Callable, nearest: Callable, salt: int,
		urban: float) -> void:
	var length := a.distance_to(b)
	var runs := int(length / 4.0)
	var dir := (b - a) / maxf(length, 0.001)
	var yaw := atan2(-(uv_to_xz(dir.x, dir.y).x), -(uv_to_xz(dir.x, dir.y).y))
	var h_hedge := 2.2 + Route.hash1(salt) * 1.6
	for r in runs:
		var t := (r + 0.5) * 4.0
		var p := uv_to_xz(a.x + dir.x * t, a.y + dir.y * t)
		var sx: Array = nearest.call(p.x, p.y)
		if sx.is_empty():
			continue
		var cs := float(sx[0])
		var cx := float(sx[1])
		if cs < s0 or cs >= s1 or absf(cx) > reach:
			continue
		if absf(cx) < float(fence.call(cs, -1 if cx < 0.0 else 1)) + 1.0:
			continue
		# Gaps: a gateway now and then.
		var hg := Route.hash2(salt * 97 + r, 41)
		if hg < 0.04:
			continue
		var py := float(height.call(cs, cx))
		var pos := Vector3(p.x - o[0], py - o[1], p.y - o[2])
		_add(plan, "hedge", Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(2.0, h_hedge, 4.3)), pos),
				Color(hg, urban, 0.9, 0.8))
		if Route.hash2(salt * 31 + r, 17) < 0.07:
			var th := 12.0 + Route.hash2(r, salt) * 9.0
			_add(plan, "tree", Transform3D(Basis(Vector3.UP, hg * TAU).scaled_local(Vector3(th * 0.7, th, th * 0.7)), pos),
					Color(hg, 0.1, 0.9, 1.0))
