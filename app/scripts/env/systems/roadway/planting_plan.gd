extends RefCounted

## Where things grow along a chunk of road (docs/environments/roadway.md), as plain data: which plant of the flora
## library (docs/environments/flora.md) stands where. Runs on the chunk builder's worker thread (it reads the route
## and the chunk's own callables, never a node or a resource); roadway/planter.gd draws it with the library.
##
## Motorway planting, not a meadow. Verges: rough_grass and wildflower_grass with verge_grass_a/b in small drifts;
## tall herbs and the flowers in sparse seeded drifts whose character changes every few hundred metres (cow parsley
## and ox-eye near junctions and in cuttings, willowherb and ragwort on rough embankments, poppies at field edges,
## gorse and bramble patches on embankments and round bridges, buddleia at structures); belts of young trees on the
## banks; hawthorn and blackthorn hedges on the field boundaries with hedgerow trees; woods from the land cover
## (broadleaf, or Scots pine plantations); alder near the rivers the sign plan marks; crops in the fields by a seeded
## choice per field and the season. Kept off: the carriageways, hard shoulders and slip roads (everything stands
## beyond the barrier line and outside any slip road's footprint), the faces of verge signs as seen from the lane
## (only low grass in front of them), the land under bridges. The weak plants close up (thin beech, maple and willow
## crowns, the gorse shrub, the bramble's leafless far LODs) are planted only far from the road or not at all.
##
## The plan of a chunk: {key: {"xf": Array[Transform3D], "custom": Array[Color]}} in the chunk's own frame (its origin,
## unrotated: x east, y up, z south). key is a flora id, or "<id>@wood" for a tree in a wood (planter.gd gives those
## their impostor sooner). A transform's origin is the plant's foot on the land mesh's own surface (height_at, the
## same triangles the land is drawn with), its basis a turn about +Y and a uniform scale. custom: r a seed, g a
## brightness offset, b a season offset (years), a 0 (the planter's cross-fade).
##
## Fields: the land is divided into fields by a grid turned FIELD_ANGLE off the compass and bent by a slow warp (so the
## hedge lines curve), columns and rows of varied sizes, some fields split in two, a few columns' edges carrying a
## lane; env_roadway_land.gdshader draws the same fields with the same numbers and hashes.
##
##   static plan_chunk(ctx) -> Dictionary
##   static field_at(X, Z) -> Dictionary   {i, j, k, u0, u1, v0, v1, u, v, lane_d}: the field at an absolute point
##   static warp(uv) / unwarp(uv)          the field frame's bend and its inverse
##   static crop_for(i, j, k, green, season) -> String   the crop of a field ("" for grass or bare earth)

const Route := preload("res://scripts/env/systems/roadway/route_data.gd")
const XS := preload("res://scripts/env/systems/roadway/cross_section.gd")

## The field grid (env_roadway_land.gdshader has the same numbers): turned FIELD_ANGLE from the compass, columns
## FIELD_W wide (+- FIELD_WJ / 2), rows FIELD_H long (+- FIELD_HJ / 2), the frame bent by up to WARP metres over
## WARP_SCALE; a share of fields split across their columns; a share of column edges with a lane on them.
const FIELD_ANGLE := 0.42
const FIELD_W := 260.0
const FIELD_WJ := 170.0
const FIELD_H := 210.0
const FIELD_HJ := 160.0
const WARP := 70.0
const WARP_SCALE := 640.0
const SPLIT_SHARE := 0.35
const LANE_SHARE := 0.1
const LANE_HALF := 2.3
## Lanes show from this far from the road's middle (the shader fades them in over the 20 m before).
const LANE_FROM_ROAD := 90.0
const HEDGE_SHARE := 0.8
## How far from the road (metres, |x|) things are planted, by the chunk's level of detail: verges, trees and hedges
## as plants, woods and far hedges.
const REACH_FINE := [1.0, 0.0, 0.0]
const REACH_TREES := [460.0, 320.0, 0.0]
const REACH_FAR := [1500.0, 1800.0, 2000.0]
## Crops are planted in the fields this far beyond the fence (near chunks only; the land's colour carries them on).
const CROP_REACH := 45.0
## Seasons (the room's `season`): 0 spring, 1 summer, 2 autumn, 3 winter.
const SPRING := 0
const SUMMER := 1
const AUTUMN := 2
const WINTER := 3

## The trees of the banks' belts and the hedgerows, and their shares (near the road: the strong crowns only).
const BELT_TREES := [["ash", 0.22], ["birch_a", 0.12], ["birch_b", 0.1], ["hawthorn", 0.2], ["wild_cherry", 0.12],
		["oak_b", 0.12], ["sycamore", 0.07], ["scots_pine", 0.05]]
const HEDGEROW_TREES := [["oak_a", 0.34], ["oak_b", 0.22], ["ash", 0.28], ["sycamore", 0.1], ["wild_cherry", 0.06]]
## Further out (over FAR_ONLY metres from the road) the thin crowns join them.
const FAR_ONLY := 150.0
const FAR_TREES := [["beech", 0.3], ["maple", 0.25], ["willow", 0.15], ["oak_a", 0.3]]
const WOOD_BROADLEAF := [["oak_a", 0.24], ["oak_b", 0.16], ["ash", 0.2], ["birch_a", 0.1], ["birch_b", 0.08],
		["sycamore", 0.12], ["wild_cherry", 0.1]]
const WOOD_FAR_EXTRA := [["beech", 0.5], ["maple", 0.3], ["oak_a", 0.2]]
const HEDGES := [["hedge_hawthorn_a", 0.4], ["hedge_hawthorn_b", 0.35], ["hedge_blackthorn", 0.25]]
## The verge's characters, a few hundred metres each: their flowers and shares.
const CHARACTERS := {
	"junction": [["cow_parsley", 0.4], ["oxeye_daisy", 0.35], ["buttercup", 0.15], ["dandelion", 0.1]],
	"cutting": [["cow_parsley", 0.3], ["oxeye_daisy", 0.3], ["knapweed", 0.25], ["cowslip", 0.15]],
	"embankment": [["rosebay_willowherb", 0.35], ["ragwort", 0.3], ["thistle", 0.2], ["knapweed", 0.15]],
	"plain": [["buttercup", 0.3], ["dandelion", 0.2], ["dock", 0.2], ["nettle", 0.15], ["thistle", 0.15]],
}
## Flowers by season: those that show (others are left out of a drift).
const IN_SEASON := {
	SPRING: ["cow_parsley", "buttercup", "dandelion", "cowslip", "nettle", "dock", "oxeye_daisy"],
	SUMMER: ["oxeye_daisy", "knapweed", "rosebay_willowherb", "ragwort", "thistle", "poppy", "dock", "nettle",
			"buttercup", "cow_parsley"],
	AUTUMN: ["ragwort", "thistle", "dock", "nettle", "knapweed", "rosebay_willowherb"],
	WINTER: ["dock", "thistle"],
}
## Plants taller than this (metres, scaled) never stand in front of a verge sign.
const SIGN_CLEAR_H := 0.8
## A sign is kept clear this far upstream of it.
const SIGN_CLEAR_LEN := 160.0

## Heights of the plants (flora.json sizes), for the sign rule.
const HEIGHTS := {"rough_grass": 1.0, "wildflower_grass": 0.7, "verge_grass_a": 1.2, "verge_grass_b": 1.2}


# --- The fields ------------------------------------------------------------------------------------------------------

## The rotated field frame: [u, v] of an absolute (X, Z) (before the warp).
static func field_uv(x: float, z: float) -> Vector2:
	var c := cos(FIELD_ANGLE)
	var s := sin(FIELD_ANGLE)
	return Vector2(x * c + z * s, -x * s + z * c)


static func uv_to_xz(u: float, v: float) -> Vector2:
	var c := cos(FIELD_ANGLE)
	var s := sin(FIELD_ANGLE)
	return Vector2(u * c - v * s, u * s + v * c)


## Value noise on the integer lattice (hash2's bits, so the shader's is the same), 0..1.
static func value_noise(x: float, y: float, salt: int) -> float:
	var ix := floori(x)
	var iy := floori(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := Route.hash2(ix + salt, iy)
	var b := Route.hash2(ix + 1 + salt, iy)
	var c := Route.hash2(ix + salt, iy + 1)
	var d := Route.hash2(ix + 1 + salt, iy + 1)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


## The bend of the field frame at a point (before the warp).
static func warp_offset(uv: Vector2) -> Vector2:
	var p := uv / WARP_SCALE
	return Vector2(value_noise(p.x, p.y, 17) - 0.5, value_noise(p.x, p.y, 4099) - 0.5) * (2.0 * WARP)


static func warp(uv: Vector2) -> Vector2:
	return uv + warp_offset(uv)


## The point before the warp that the warp takes to `w` (a few fixed-point steps: the warp is gentle).
static func unwarp(w: Vector2) -> Vector2:
	var p := w
	for it in 4:
		p = w - warp_offset(p)
	return p


## A column's west edge (u) and a row's north edge (v) within column i, in the warped frame.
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


## Where a field is split across its column (u in the warped frame), or INF when it is whole.
static func split_u(i: int, j: int) -> float:
	var h := Route.hash2(i * 19 + 3, j * 23 + 7)
	if h >= SPLIT_SHARE:
		return INF
	var u0 := col_edge(i)
	var u1 := col_edge(i + 1)
	return u0 + (0.3 + 0.4 * h / SPLIT_SHARE) * (u1 - u0)


## Whether a column's west edge carries a lane.
static func is_lane(i: int) -> bool:
	return Route.hash2(i * 3 + 1, 91) < LANE_SHARE


static func hedge_on_col(i: int, j: int) -> bool:
	return Route.hash2(i * 13 + 1, j * 7 + 3) < HEDGE_SHARE


static func hedge_on_row(i: int, j: int) -> bool:
	return Route.hash2(i * 17 + 9, j * 5 + 1) < HEDGE_SHARE


static func hedge_on_split(i: int, j: int) -> bool:
	return Route.hash2(i * 29 + 4, j * 11 + 2) < 0.7


## The field at an absolute point: {i, j, k (0 or 1: which half of a split field), u0, u1, v0, v1, u, v (the point,
## warped frame), lane_d (metres to the nearest lane's middle, INF without one)}.
static func field_at(x: float, z: float) -> Dictionary:
	var w := warp(field_uv(x, z))
	var i := field_col(w.x)
	var j := field_row(i, w.y)
	var u0 := col_edge(i)
	var u1 := col_edge(i + 1)
	var k := 0
	var su := split_u(i, j)
	if su != INF:
		if w.x >= su:
			k = 1
			u0 = su
		else:
			u1 = su
	var lane_d := INF
	if is_lane(i):
		lane_d = absf(w.x - col_edge(i))
	if is_lane(i + 1):
		lane_d = minf(lane_d, absf(col_edge(i + 1) - w.x))
	return {"i": i, "j": j, "k": k, "u0": u0, "u1": u1, "v0": row_edge(i, j), "v1": row_edge(i, j + 1), "u": w.x,
			"v": w.y, "lane_d": lane_d}


## The field's use, as the land shader colours it: 0 pasture, 1 rough grass, 2 stubble, 3 ploughed, 4 drilled.
static func field_use(i: int, j: int, k: int, green: float) -> int:
	var h := Route.hash2(i * 7 + 3 + k * 101, j * 13 + 5)
	if h < 0.25 + green * 0.4:
		return 0
	if h < 0.4 + green * 0.4:
		return 1
	if h < 0.62 + green * 0.25:
		return 2
	if h < 0.85:
		return 3
	return 4


## The crop standing in a field in a season ("" for grass or bare earth): the arable fields by their use and a seeded
## choice (some in oilseed rape, some in a grass ley).
static func crop_for(i: int, j: int, k: int, green: float, season: int) -> String:
	var use := field_use(i, j, k, green)
	if use <= 1:
		return ""
	var h := Route.hash2(i * 41 + 7 + k * 13, j * 37 + 11)
	if h < 0.12:
		return "ley_grass"
	var rape := h < 0.32
	match season:
		SPRING:
			return "rape_flowering" if rape else ("crop_young" if use != 3 else "")
		SUMMER:
			return "crop_ripe" if use != 3 or rape else "crop_young"
		AUTUMN:
			return "stubble" if use == 2 else ("crop_young" if use == 4 else "")
		_:
			return "crop_young" if use == 4 or rape else ("stubble" if use == 2 else "")


# --- The plan ----------------------------------------------------------------------------------------------------------

## The plan for a chunk. ctx: {route, xs, s0, s1, lod, origin (PackedFloat64Array X, Y, Z), height (Callable s, x ->
## absolute y of the land mesh's surface), fence (Callable s, side -> |x| of the boundary fence), reserve_planted
## (Callable s -> bool), nearest (Callable X, Z -> [s, x] on the centreline near the chunk), signs ([[s_lo, s_hi, side,
## x_far]]: verge signs' clear zones), bridges (PackedFloat64Array: overbridges' chainages near), season (0..3),
## density (0.4..1.5: the room's detail), green (Callable s, x -> 0..1 how green the land cover is)}.
static func plan_chunk(ctx: Dictionary) -> Dictionary:
	var plan := {}
	var lod: int = ctx["lod"]
	if float(REACH_FINE[lod]) > 0.0:
		_verges(plan, ctx)
	if float(REACH_TREES[lod]) > 0.0:
		_boundary(plan, ctx)
		_banks(plan, ctx)
		_rivers(plan, ctx)
	if lod == 0:
		_crops(plan, ctx)
	_fields(plan, ctx)
	return plan


static func _add(plan: Dictionary, key: String, xf: Transform3D, custom: Color) -> void:
	if not plan.has(key):
		plan[key] = {"xf": [], "custom": []}
	(plan[key]["xf"] as Array).append(xf)
	(plan[key]["custom"] as Array).append(custom)


static func _pick(mix: Array, u: float) -> String:
	var acc := 0.0
	for e: Array in mix:
		acc += float(e[1])
		if u <= acc:
			return str(e[0])
	return str(mix[mix.size() - 1][0])


static func _xf(pos: Vector3, yaw: float, scale: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale)), pos)


static func _custom(seed: float) -> Color:
	return Color(seed, (Route.hash2(int(seed * 9973.0), 5) - 0.5) * 0.3, (Route.hash2(int(seed * 7919.0), 9) - 0.5) * 0.06,
			0.0)


## A point of the route in the chunk's frame, on the land mesh.
static func _at(ctx: Dictionary, s: float, x: float) -> Vector3:
	var route: Route = ctx["route"]
	var o: PackedFloat64Array = ctx["origin"]
	var p: PackedFloat64Array = route.point(s, x)
	var y := float((ctx["height"] as Callable).call(s, x))
	return Vector3(p[0] - o[0], y - o[1], p[1] - o[2])


## Whether a plant of height h may stand at s, x: off the paving, any slip road, the land under bridges and the faces
## of verge signs. lo: the least |x| (the barrier line).
static func _free(ctx: Dictionary, s: float, x: float, h: float) -> bool:
	var xs: XS = ctx["xs"]
	var side := -1 if x < 0.0 else 1
	var ax := absf(x)
	var sec: Dictionary = xs.section(s, side)
	if ax < float(sec["paved"]) + 2.6:
		return false
	var slip: Dictionary = sec["slip"]
	if not slip.is_empty() and ax > float(slip["xin"]) - 2.8 and ax < float(slip["xout"]) + 2.8:
		return false
	var bridges: PackedFloat64Array = ctx["bridges"]
	for b: float in bridges:
		if absf(s - b) < 14.0 and ax < 45.0:
			return false
	if h > SIGN_CLEAR_H and _at_sign(ctx, s, x):
		return false
	return true


## Whether s, x lies in a verge sign's clear zone (upstream of its face, out to beyond it).
static func _at_sign(ctx: Dictionary, s: float, x: float) -> bool:
	var side := -1 if x < 0.0 else 1
	for z: Array in ctx["signs"]:
		if int(z[2]) == side and s >= float(z[0]) and s <= float(z[1]) and absf(x) <= float(z[3]):
			return true
	return false


## Verges, banks and the central reserve: grass, drifts of flowers, tall herbs, scrub patches and buddleia.
static func _verges(plan: Dictionary, ctx: Dictionary) -> void:
	var route: Route = ctx["route"]
	var xs: XS = ctx["xs"]
	var s0: float = ctx["s0"]
	var s1: float = ctx["s1"]
	var fence: Callable = ctx["fence"]
	var height: Callable = ctx["height"]
	var season: int = ctx["season"]
	var dens: float = ctx["density"]
	var bridges: PackedFloat64Array = ctx["bridges"]
	var planted: Callable = ctx["reserve_planted"]
	var step := 3.2 / dens
	var s := ceilf(s0 / step) * step
	while s < s1:
		var cell := int(roundf(s / step))
		# A planted central reserve: low shrubs and grass.
		if planted.call(s) and Route.hash2(cell, 3) < 0.6:
			# On the reserve's own grass (the road's surface there, not the land's).
			var p := _at(ctx, s, 0.0)
			p.y = float(xs.surface_y(s, 0.0)) - float((ctx["origin"] as PackedFloat64Array)[1])
			_add(plan, "bramble_patch" if Route.hash2(cell, 4) < 0.5 else "gorse_patch", _xf(p, Route.hash2(cell, 5) * TAU,
					0.7 + 0.3 * Route.hash2(cell, 6)), _custom(Route.hash2(cell, 7)))
		for side: int in [-1, 1]:
			var sec: Dictionary = xs.section(s, side)
			var edge := float(sec["paved"]) + 2.6
			var f := float(fence.call(s, side)) - 0.8
			var far := minf(f, edge + 30.0)
			var x := edge + Route.hash2(cell, side + 40) * 1.2
			var row := 0
			while x < far:
				var hc := Route.hash2(cell * 7 + row, side * 3 + 11)
				var sx := s + (Route.hash2(cell * 5 + row, side + 13) - 0.5) * step
				# Drifts: a slow noise along the verge picks the grass.
				var dn := value_noise(sx / 38.0, float(side * 50 + row) * 0.37, 311)
				var key := "rough_grass"
				if dn < 0.2:
					key = "verge_grass_a" if value_noise(sx / 90.0, float(side), 523) < 0.5 else "verge_grass_b"
				elif dn < 0.55:
					key = "wildflower_grass"
				var sc := 0.9 + 0.5 * hc
				if _free(ctx, sx, side * x, float(HEIGHTS[key]) * sc):
					_add(plan, key, _xf(_at(ctx, sx, side * x), hc * TAU, sc), _custom(hc))
				elif _free(ctx, sx, side * x, 0.5):
					_add(plan, "wildflower_grass", _xf(_at(ctx, sx, side * x), hc * TAU, 0.7), _custom(hc))
				x += (2.6 + Route.hash2(cell * 3 + row, side + 17) * 1.2) / sqrt(dens)
				row += 1
		s += step
	# Drifts of flowers, tall herbs, scrub patches and buddleia, every DRIFT metres a chance.
	var drift := 11.0 / dens
	s = ceilf(s0 / drift) * drift
	while s < s1:
		var cell := int(roundf(s / drift))
		for side: int in [-1, 1]:
			var hs := Route.hash2(cell, side * 7 + 101)
			var sec: Dictionary = xs.section(s, side)
			var edge := float(sec["paved"]) + 2.6
			var f := float(fence.call(s, side)) - 0.8
			if f <= edge + 1.0:
				continue
			var mid := lerpf(edge, f, 0.5)
			var bank := float(height.call(s, side * mid)) - float(route.road_level(s))
			var near_bridge := false
			for b: float in bridges:
				if absf(s - b) < 80.0:
					near_bridge = true
			var character := _character(ctx, s, side, bank)
			# A drift of the character's flowers.
			if hs < 0.42:
				var mix: Array = CHARACTERS[character]
				var name := _pick(mix, Route.hash2(cell, side * 5 + 131))
				if (IN_SEASON[season] as Array).has(name):
					var n := 3 + int(Route.hash2(cell, side + 151) * 5.0)
					var cx := lerpf(edge + 1.0, minf(f, edge + 26.0), Route.hash2(cell, side + 171))
					for k in n:
						var a := Route.hash2(cell * 11 + k, side + 191) * TAU
						var r := Route.hash2(cell * 13 + k, side + 211) * 2.8
						var px := cx + cos(a) * r
						var ps := s + sin(a) * r
						var sc := 0.8 + 0.4 * Route.hash2(cell * 17 + k, side + 231)
						if px > edge and px < f and _free(ctx, ps, side * px, 1.0 * sc):
							_add(plan, name, _xf(_at(ctx, ps, side * px), a * 3.0, sc), _custom(Route.hash2(cell, k + 7)))
			# Poppies at the field edge, by the fence (summer, late spring).
			if character == "plain" and season <= SUMMER and Route.hash2(cell, side + 251) < 0.25:
				for k in 4:
					var px := f - 0.5 - Route.hash2(cell * 3 + k, side + 271) * 2.5
					var ps := s + (Route.hash2(cell * 5 + k, side + 291) - 0.5) * drift
					if _free(ctx, ps, side * px, 0.6):
						_add(plan, "poppy", _xf(_at(ctx, ps, side * px), k * 1.7, 0.9), _custom(Route.hash2(cell, k + 3)))
			# Tall herbs at the back of the verge.
			if Route.hash2(cell, side + 311) < 0.3:
				var px := f - 1.0 - Route.hash2(cell, side + 331) * 4.0
				var ps := s + (Route.hash2(cell, side + 351) - 0.5) * drift
				var name := "tall_herb" if Route.hash2(cell, side + 361) < 0.75 else "nettle"
				if px > edge and _free(ctx, ps, side * px, 1.4):
					_add(plan, name, _xf(_at(ctx, ps, side * px), Route.hash2(cell, 1) * TAU, 0.9), _custom(hs))
			# Gorse and bramble on embankments and round bridges, in patches here and there.
			if (bank < -2.0 or near_bridge) and Route.hash2(cell, side + 371) < 0.2 \
					and value_noise(s / 70.0, float(side) * 3.0, 733) > 0.45:
				var px := lerpf(edge + 2.0, minf(f, edge + 24.0), 0.25 + 0.6 * Route.hash2(cell, side + 391))
				var ps := s + (Route.hash2(cell, side + 411) - 0.5) * drift
				var name := "gorse_patch" if Route.hash2(cell, side + 431) < 0.5 else "bramble_patch"
				if _free(ctx, ps, side * px, 1.3):
					_add(plan, name, _xf(_at(ctx, ps, side * px), Route.hash2(cell, 2) * TAU, 0.8 + 0.5 * hs),
							_custom(hs))
			# Buddleia at the bridges' abutments.
			if near_bridge and Route.hash2(cell, side + 451) < 0.3:
				var px := edge + 3.0 + Route.hash2(cell, side + 471) * 6.0
				var ps := s + (Route.hash2(cell, side + 491) - 0.5) * drift
				if _free(ctx, ps, side * px, 3.6):
					_add(plan, "buddleia", _xf(_at(ctx, ps, side * px), hs * TAU, 0.8 + 0.3 * hs), _custom(hs))
		s += drift


## The verge's character at s on a side: a seeded choice every few hundred metres, led by the place (near a junction,
## a cutting, an embankment).
static func _character(ctx: Dictionary, s: float, side: int, bank: float) -> String:
	var route: Route = ctx["route"]
	var seg := int(floor(s / 320.0))
	var h := Route.hash2(seg * 7 + side, 613)
	var way := "northbound" if side < 0 else "southbound"
	for list: PackedFloat64Array in [route.offs.get(way, PackedFloat64Array()), route.ons.get(way, PackedFloat64Array())]:
		var i := list.bsearch(s)
		for k: int in [i - 1, i]:
			if k >= 0 and k < list.size() and absf(list[k] - s) < 600.0 and h < 0.75:
				return "junction"
	if bank > 1.5 and h < 0.8:
		return "cutting"
	if bank < -1.5 and h < 0.8:
		return "embankment"
	return "plain" if h < 0.6 else ("cutting" if h < 0.8 else "embankment")


## The highway's boundary hedge just beyond the fence (hawthorn and blackthorn), in long runs with gaps, a tree in it
## now and then.
static func _boundary(plan: Dictionary, ctx: Dictionary) -> void:
	var s0: float = ctx["s0"]
	var s1: float = ctx["s1"]
	var fence: Callable = ctx["fence"]
	var dens: float = ctx["density"]
	var bridges: PackedFloat64Array = ctx["bridges"]
	var step := 2.3 / sqrt(dens)
	var s := ceilf(s0 / step) * step
	while s < s1:
		var cell := int(roundf(s / step))
		for side: int in [-1, 1]:
			# Long runs, and gaps between them.
			if value_noise(s / 90.0, float(side) * 7.0, 977) < 0.3:
				continue
			var h := Route.hash2(cell, side + 911)
			if h < 0.06:
				continue
			var near_bridge := false
			for b: float in bridges:
				if absf(s - b) < 30.0:
					near_bridge = true
			if near_bridge:
				continue
			var x := float(fence.call(s, side)) + 1.3 + (h - 0.5) * 0.6
			if _at_sign(ctx, s, side * x):
				continue
			var pos := _at(ctx, s, side * x)
			_add(plan, _pick(HEDGES, Route.hash2(cell, side + 931)), _xf(pos, h * TAU, 0.9 + 0.3 * h), _custom(h))
			if Route.hash2(cell, side + 951) < 0.025:
				_add(plan, _pick(HEDGEROW_TREES, Route.hash2(cell, side + 971)), _xf(pos, h * 5.0,
						0.6 + 0.4 * Route.hash2(side, cell)), _custom(h))
		s += step


## Belts of young trees on the cuttings' and embankments' banks, thicker the higher the bank.
static func _banks(plan: Dictionary, ctx: Dictionary) -> void:
	var route: Route = ctx["route"]
	var xs: XS = ctx["xs"]
	var s0: float = ctx["s0"]
	var s1: float = ctx["s1"]
	var fence: Callable = ctx["fence"]
	var height: Callable = ctx["height"]
	var step := 7.0
	var s := ceilf(s0 / step) * step
	while s < s1:
		var cell := int(roundf(s / step))
		for side: int in [-1, 1]:
			var edge := float((xs.section(s, side) as Dictionary)["paved"]) + 6.0
			var f := float(fence.call(s, side)) - 1.5
			if f < edge + 4.0:
				continue
			var bank := absf(float(height.call(s, side * lerpf(edge, f, 0.6))) - float(route.road_level(s)))
			if bank < 2.5:
				# A low verge: a lone tree now and then.
				if Route.hash2(cell, side + 701) > 0.06:
					continue
			var rows := 1 if bank < 5.0 else 2
			for r in rows:
				var hr := Route.hash2(cell * 3 + r, side + 721)
				if hr < 0.18:
					continue
				var px := lerpf(edge, f, (0.62 if r == 0 else 0.88) + (hr - 0.5) * 0.12)
				var ps := s + (Route.hash2(cell * 5 + r, side + 741) - 0.5) * step * 0.8
				var name := _pick(BELT_TREES, Route.hash2(cell * 7 + r, side + 761))
				var sc := 0.45 + 0.4 * Route.hash2(cell * 11 + r, side + 781)
				if _free(ctx, ps, side * px, 99.0):
					_add(plan, name, _xf(_at(ctx, ps, side * px), hr * TAU, sc), _custom(hr))
		s += step


## Alder along the rivers the sign plan marks (willow further out), square to the road on both banks.
static func _rivers(plan: Dictionary, ctx: Dictionary) -> void:
	var route: Route = ctx["route"]
	var s0: float = ctx["s0"]
	var s1: float = ctx["s1"]
	var lod: int = ctx["lod"]
	var fence: Callable = ctx["fence"]
	for rv: Dictionary in route.rivers:
		var rs := float(rv["s"])
		for bank_side: float in [-1.0, 1.0]:
			var s := rs + bank_side * (14.0 + Route.hash1(int(rs)) * 6.0)
			if s < s0 or s >= s1:
				continue
			for side: int in [-1, 1]:
				var x := float(fence.call(s, side)) + 3.0
				var k := 0
				while x < float(REACH_TREES[lod]):
					var h := Route.hash2(int(rs) + k, side * 3 + int(bank_side) + 801)
					var name := "alder" if x < FAR_ONLY or h < 0.5 else "willow"
					var ps := s + bank_side * h * 6.0
					if h > 0.15 and _free(ctx, ps, side * x, 99.0):
						_add(plan, name, _xf(_at(ctx, ps, side * x), h * TAU, 0.7 + 0.35 * h), _custom(h))
					x += 9.0 + h * 6.0
					k += 1


## The fields beyond the fences: hedges on their edges with trees in them, woods where the land is wooded, crops.
static func _fields(plan: Dictionary, ctx: Dictionary) -> void:
	var route: Route = ctx["route"]
	var s0: float = ctx["s0"]
	var s1: float = ctx["s1"]
	var lod: int = ctx["lod"]
	var nearest: Callable = ctx["nearest"]
	var reach_t := float(REACH_TREES[lod])
	var reach := float(REACH_FAR[lod])
	# The chunk's land in the warped field frame: the box round its corners out to `reach`, and the warp's reach.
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
	umin -= WARP
	umax += WARP
	vmin -= WARP
	vmax += WARP
	for i in range(field_col(umin), field_col(umax) + 1):
		var ua := col_edge(i)
		var ub := col_edge(i + 1)
		var lane_w := is_lane(i)
		for j in range(field_row(i, vmin), field_row(i, vmax) + 1):
			var va := row_edge(i, j)
			var vb := row_edge(i, j + 1)
			var su := split_u(i, j)
			var parts: Array = [[ua, ub, 0]] if su == INF else [[ua, su, 0], [su, ub, 1]]
			for part: Array in parts:
				var pa := float(part[0])
				var pb := float(part[1])
				var k := int(part[2])
				var centre := _to_xz((pa + pb) * 0.5, (va + vb) * 0.5)
				var near: Array = nearest.call(centre.x, centre.y)
				if near.is_empty():
					continue
				var cs := float(near[0])
				var cx := float(near[1])
				# Only the fields that reach into this chunk's stretch and its reach.
				var diag := 0.5 * Vector2(pb - pa, vb - va).length() + WARP
				if cs < s0 - diag or cs >= s1 + diag or absf(cx) - diag > reach:
					continue
				var side := -1 if cx < 0.0 else 1
				var wood_share := float(route.wood_at(cs, side)) / 15.0
				var is_wood := Route.hash2(i * 3 + 101 + k * 7, j * 11 + 7) < wood_share * 0.85
				# Edges: the part's west edge (a column's edge, a lane's two sides, or the split line) and the north
				# edge are its own, so each edge is planted once.
				var west_hedge := hedge_on_col(i, j) if k == 0 else hedge_on_split(i, j)
				var lane_here := k == 0 and lane_w
				if lane_here:
					for off: float in [-LANE_HALF - 0.9, LANE_HALF + 0.9]:
						_hedge(plan, ctx, Vector2(pa + off, va), Vector2(pa + off, vb), i * 7 + j * 3 + int(off), reach_t,
								reach)
				elif west_hedge:
					_hedge(plan, ctx, Vector2(pa, va), Vector2(pa, vb), i * 7 + j * 3 + k, reach_t, reach)
				if hedge_on_row(i, j):
					_hedge(plan, ctx, Vector2(pa, va), Vector2(pb, va), i * 5 + j * 11 + k + 1, reach_t, reach)
				if is_wood:
					_wood(plan, ctx, pa, pb, va, vb, i * 97 + j * 13 + k, reach_t, reach)


## A point of the warped field frame as absolute (X, Z).
static func _to_xz(u: float, v: float) -> Vector2:
	var p := unwarp(Vector2(u, v))
	return uv_to_xz(p.x, p.y)


## Beyond the fence on its own side, within reach: the route's [s, x] of an absolute point, or [] when not.
static func _beyond_fence(ctx: Dictionary, p: Vector2, lo: float, hi: float, margin: float) -> Array:
	var sx: Array = (ctx["nearest"] as Callable).call(p.x, p.y)
	if sx.is_empty():
		return []
	var cs := float(sx[0])
	var cx := float(sx[1])
	if cs < float(ctx["s0"]) or cs >= float(ctx["s1"]) or absf(cx) < lo or absf(cx) > hi:
		return []
	if absf(cx) < float((ctx["fence"] as Callable).call(cs, -1 if cx < 0.0 else 1)) + margin:
		return []
	if _at_sign(ctx, cs, cx):
		return []
	return sx


## A hedge from a to b (warped field frame): hedge plants every couple of metres near the road, bigger and sparser far
## off; a gateway now and then; a hedgerow tree every so often.
static func _hedge(plan: Dictionary, ctx: Dictionary, a: Vector2, b: Vector2, salt: int, reach_t: float,
		reach: float) -> void:
	var length := a.distance_to(b)
	var t := 0.0
	var n := 0
	var dens: float = ctx["density"]
	while t < length:
		var w := a.lerp(b, t / length)
		var p := _to_xz(w.x, w.y)
		var sx := _beyond_fence(ctx, p, 0.0, reach, 1.5)
		var hg := Route.hash2(salt * 97 + n, 41)
		var near := false
		if not sx.is_empty():
			var ax := absf(float(sx[1]))
			near = ax < reach_t
			var lane_d: float = field_at(p.x, p.y)["lane_d"]
			if hg >= 0.03 and lane_d > LANE_HALF + 0.3:
				var pos := _at(ctx, float(sx[0]), float(sx[1]))
				var name := _pick(HEDGES, Route.hash2(salt, n + 3))
				var sc := (0.9 + 0.25 * hg) * (1.0 if near else 1.35)
				_add(plan, name, _xf(pos, hg * TAU, sc), _custom(hg))
				var tree_p := 0.06 if near else 0.08
				if Route.hash2(salt * 31 + n, 17) < tree_p:
					var tree := _pick(HEDGEROW_TREES if ax < FAR_ONLY else FAR_TREES, Route.hash2(salt, n + 5))
					var key := tree if near else tree + "@wood"
					_add(plan, key, _xf(pos, hg * 5.0, 0.7 + 0.45 * Route.hash2(n, salt)), _custom(hg))
		t += (2.2 / sqrt(dens)) if near else 4.2 / sqrt(dens)
		n += 1


## A wood in a field: near the road its trees on a jittered grid; further out its edge and a sparse middle, the trees
## bigger (the impostors carry it). A share of woods are Scots pine plantations.
static func _wood(plan: Dictionary, ctx: Dictionary, ua: float, ub: float, va: float, vb: float, salt: int,
		reach_t: float, reach: float) -> void:
	var dens: float = ctx["density"]
	var pine := Route.hash2(salt, 909) < 0.22
	var pitch_near := 8.0 / sqrt(dens)
	var pitch_far := 17.0 / sqrt(dens)
	var edge_pitch := 9.0 / sqrt(dens)
	var pts: Array = []
	# The edge: all round.
	for e: Array in [[Vector2(ua, va), Vector2(ub, va)], [Vector2(ub, va), Vector2(ub, vb)], [Vector2(ub, vb),
			Vector2(ua, vb)], [Vector2(ua, vb), Vector2(ua, va)]]:
		var pa: Vector2 = e[0]
		var pb: Vector2 = e[1]
		var len := pa.distance_to(pb)
		var t := 3.0
		while t < len - 3.0:
			pts.append([pa.lerp(pb, t / len) + (pb - pa).orthogonal().normalized() * 3.0, true])
			t += edge_pitch
	# The middle: a grid, near and far pitches.
	var u := ua + pitch_near
	while u < ub - 4.0:
		var v := va + pitch_near
		while v < vb - 4.0:
			pts.append([Vector2(u, v), false])
			v += pitch_near
		u += pitch_near
	var n := 0
	for e: Array in pts:
		n += 1
		var w: Vector2 = e[0]
		var h := Route.hash2(salt * 1000 + n, 77)
		var jitter := Vector2(Route.hash2(n, salt) - 0.5, Route.hash2(salt, n) - 0.5) * pitch_near * 0.6
		var p := _to_xz(w.x + jitter.x, w.y + jitter.y)
		var sx := _beyond_fence(ctx, p, 0.0, reach, 2.0)
		if sx.is_empty():
			continue
		var ax := absf(float(sx[1]))
		var near := ax < reach_t
		# Far off, the middle thins to the far pitch.
		if not near and not bool(e[1]) and Route.hash2(n * 3 + 1, salt) > (pitch_near * pitch_near) / (pitch_far * pitch_far):
			continue
		var name := "scots_pine" if pine else _pick(WOOD_BROADLEAF, h)
		if not pine and ax > FAR_ONLY and Route.hash2(n, salt + 3) < 0.3:
			name = _pick(WOOD_FAR_EXTRA, h)
		var sc := (0.75 + 0.4 * Route.hash2(n * 7, salt)) * (1.0 if near else 1.15)
		_add(plan, name + "@wood", _xf(_at(ctx, float(sx[0]), float(sx[1])), h * TAU, sc), _custom(h))


## The fields' crops near the fence (near chunks): patches on a jittered grid along the road out to CROP_REACH beyond
## the fence, each the crop of the field it falls in (none in a wood, on a lane or in grass).
static func _crops(plan: Dictionary, ctx: Dictionary) -> void:
	var route: Route = ctx["route"]
	var s0: float = ctx["s0"]
	var s1: float = ctx["s1"]
	var dens: float = ctx["density"]
	var fence: Callable = ctx["fence"]
	var season: int = ctx["season"]
	var pitch := 3.0 / sqrt(dens)
	var s := ceilf(s0 / pitch) * pitch
	while s < s1:
		var cell := int(roundf(s / pitch))
		for side: int in [-1, 1]:
			var f := float(fence.call(s, side))
			var x := f + 2.5 + Route.hash2(cell, side + 5) * pitch
			var n := 0
			while x < f + CROP_REACH:
				n += 1
				var h := Route.hash2(cell * 37 + n, side + 13)
				var ps := s + (h - 0.5) * pitch * 0.7
				var pt: PackedFloat64Array = route.point(ps, side * x)
				var fld := field_at(pt[0], pt[1])
				var wood_share := float(route.wood_at(ps, side)) / 15.0
				var i := int(fld["i"])
				var j := int(fld["j"])
				var k := int(fld["k"])
				var edge_d := minf(minf(float(fld["u"]) - float(fld["u0"]), float(fld["u1"]) - float(fld["u"])),
						minf(float(fld["v"]) - float(fld["v0"]), float(fld["v1"]) - float(fld["v"])))
				if edge_d > 3.0 and float(fld["lane_d"]) > LANE_HALF + 2.0 						and Route.hash2(i * 3 + 101 + k * 7, j * 11 + 7) >= wood_share * 0.85:
					var green := float((ctx["green"] as Callable).call(ps, side * x))
					var crop := crop_for(i, j, k, green, season)
					if crop != "" and not _at_sign(ctx, ps, side * x):
						_add(plan, crop, _xf(_at(ctx, ps, side * x), h * TAU, 0.9 + 0.25 * h), _custom(h))
				x += pitch * (0.85 + 0.3 * Route.hash2(n, cell))
		s += pitch
