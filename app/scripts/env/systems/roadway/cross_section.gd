extends RefCounted

## The motorway's cross-section at a chainage, one carriageway at a time (docs/environments/roadway.md): what is
## where across the road, from UK practice and the route's lane count. Distances are |x|, metres from the central
## reserve's middle; a carriageway is side -1 (negative x, the northbound one: traffic keeps left) or +1.
##
##   central reserve 0 .. RESERVE (grass, or paved under a concrete barrier), hard strip .. INNER, the lanes (LANE
##   wide, counted from the reserve: lane 0 is the offside lane), then a hard shoulder HARD_SHOULDER wide where the
##   road has three lanes or fewer, else all-lane running (a hard strip only), then the verge.
##   Slip roads: a way off leaves at a junction's nose (route_data offs), a way on joins SLIP_ON_AFTER past it
##   (ons). For both, q is metres from the nose along the slip road's own direction of travel away from the main
##   road (a way off: downstream; a way on: upstream). UK practice for a parallel diverge or merge: beside the main
##   road from q = -AUX_LEN an auxiliary lane (tapered over TAPER), from q = -GORE_LEN the slip lane parts from it over
##   a hatched gore (GORE_AT_NOSE wide at the nose, q 0), then curves away (radius DIVERGE_RADIUS) and rises SLIP_RISE
##   towards its junction's roundabout or bridge, ending at SLIP_END some 80 m out from the main road.
##
##   section(s, side) -> {n, hs, o, aux, gore, paved, lines: [[|x|, kind]], slip: {} or {q, xin, xout, dy, way}}
##   lane_x(s, side, lane) -> float       x (signed) of a lane's middle, lane 0 the offside one
##   slip_lane(s, side) -> {} or {x, y}   the slip lane's middle and its rise, where one is beside or off the road
##   surface_y(s, x) -> float             the paving's height (absolute) across the road at s
## Line kinds: edge (offside, solid), near (nearside edge, solid), lane (broken 2 m / 7 m), aux (wide broken, a lane
## that leaves or joins), slip (a slip road's edge).

const Route := preload("res://scripts/env/systems/roadway/route_data.gd")

const RESERVE := 1.1
const INNER := 1.8
const LANE := 3.65
const HARD_SHOULDER := 3.3
const HARD_STRIP := 0.3
## The fall across a carriageway towards its verge.
const CROSSFALL := 0.025
const AUX_LEN := 200.0
const TAPER := 75.0
const GORE_LEN := 80.0
## The gore's width at the nose; the slip lane parts by GORE_AT_NOSE * ((q + GORE_LEN) / GORE_LEN)^2 up to it.
const GORE_AT_NOSE := 3.5
## Past the nose the slip road curves away at this radius (on top of the gore's own slope).
const DIVERGE_RADIUS := 600.0
const SLIP_RISE := 6.0
const SLIP_RISE_LEN := 220.0
const SLIP_END := 260.0
const SLIP_WIDTH := LANE + 1.0
const SLIP_ON_AFTER := 650.0
## A way on's nose is this far before the place it has joined (route_data ons).
const MERGE_LEN := AUX_LEN

var route: Route
## By side (-1, +1): the slip roads' noses by chainage, and which are ways off.
var _noses := {}
var _is_off := {}


func _init(p_route: Route) -> void:
	route = p_route
	for side: int in [-1, 1]:
		var way := "northbound" if side < 0 else "southbound"
		var d := float(-side)
		var list: Array = []
		var o_list: PackedFloat64Array = route.offs.get(way, PackedFloat64Array())
		var i_list: PackedFloat64Array = route.ons.get(way, PackedFloat64Array())
		for a: float in o_list:
			list.append([a, true])
		for m: float in i_list:
			list.append([m - d * MERGE_LEN, false])
		# Service areas: a way off before, a way on after (both sides where the area serves both; "west": the
		# left of the route's direction, the northbound side).
		for sv: Dictionary in route.services:
			var serves := str(sv["side"])
			if serves == "west" and side > 0 or serves == "east" and side < 0:
				continue
			var s_sv := float(sv["s"])
			list.append([s_sv - d * 320.0, true])
			list.append([s_sv + d * 320.0, false])
		list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		var noses := PackedFloat64Array()
		var offs := []
		for e: Array in list:
			noses.append(float(e[0]))
			offs.append(bool(e[1]))
		_noses[side] = noses
		_is_off[side] = offs


func lanes_n(s: float) -> int:
	return int(route.lanes_at(s))


static func has_hs(n: int) -> bool:
	return n <= 3


## The outer edge of the lanes, tapered between records where the count changes.
func outer_lanes(s: float) -> float:
	var step: float = route.step
	var f := s / step
	var i0 := floorf(f)
	var a := INNER + LANE * float(route.lanes_at(i0 * step))
	var b := INNER + LANE * float(route.lanes_at((i0 + 1.0) * step))
	return lerpf(a, b, smoothstep(0.0, 1.0, f - i0))


func _base_paved(s: float, n: int) -> float:
	var step: float = route.step
	var f := s / step
	var i0 := floorf(f)
	var na := int(route.lanes_at(i0 * step))
	var nb := int(route.lanes_at((i0 + 1.0) * step))
	var a := INNER + LANE * na + (HARD_SHOULDER if has_hs(na) else HARD_STRIP)
	var b := INNER + LANE * nb + (HARD_SHOULDER if has_hs(nb) else HARD_STRIP)
	return lerpf(a, b, smoothstep(0.0, 1.0, f - i0)) if n >= 0 else a


## The slip road nearest s on a side within reach: [q, is_off] or [] (q as the header says).
func slip_at(s: float, side: int) -> Array:
	var noses: PackedFloat64Array = _noses[side]
	var offs: Array = _is_off[side]
	var d := float(-side)
	var i := noses.bsearch(s)
	var best: Array = []
	for k: int in [i - 1, i]:
		if k < 0 or k >= noses.size():
			continue
		var q := (s - noses[k]) * d if bool(offs[k]) else (noses[k] - s) * d
		if q >= -AUX_LEN and q <= SLIP_END:
			if best.is_empty() or absf(q) < absf(float(best[0])):
				best = [q, bool(offs[k])]
	return best


func aux_width(q: float) -> float:
	if q < -AUX_LEN or q > 0.0:
		return 0.0
	return LANE * smoothstep(-AUX_LEN, -AUX_LEN + TAPER, q)


## How far the slip lane's inner edge has parted from the main road's lanes at q (metres, across the main road).
func gore_width(q: float) -> float:
	if q < -GORE_LEN:
		return 0.0
	if q <= 0.0:
		var t := (q + GORE_LEN) / GORE_LEN
		return GORE_AT_NOSE * t * t
	return GORE_AT_NOSE + 2.0 * GORE_AT_NOSE / GORE_LEN * q + q * q / (2.0 * DIVERGE_RADIUS)


## The slip road's slope away from the main road's line at q (d gore_width / dq).
func slip_slope(q: float) -> float:
	if q < -GORE_LEN:
		return 0.0
	if q <= 0.0:
		return 2.0 * GORE_AT_NOSE * (q + GORE_LEN) / (GORE_LEN * GORE_LEN)
	return 2.0 * GORE_AT_NOSE / GORE_LEN + q / DIVERGE_RADIUS


## The slip road's width measured across the main road (it crosses at an angle: wider than SLIP_WIDTH).
func slip_span(q: float) -> float:
	var k := slip_slope(q)
	return SLIP_WIDTH * sqrt(1.0 + k * k)


func slip_rise(q: float) -> float:
	return SLIP_RISE * smoothstep(0.0, SLIP_RISE_LEN, q)


func section(s: float, side: int) -> Dictionary:
	var n := lanes_n(s)
	var hs := has_hs(n)
	var o := outer_lanes(s)
	var lines: Array = [[INNER, "edge"]]
	for k in range(1, n):
		lines.append([INNER + LANE * k, "lane"])
	var paved := _base_paved(s, 0)
	var out := {"n": n, "hs": hs, "o": o, "aux": 0.0, "gore": 0.0, "paved": paved, "lines": lines, "slip": {}}
	var sl := slip_at(s, side)
	if sl.is_empty():
		lines.append([o, "near"])
		return out
	var q := float(sl[0])
	var a := aux_width(q)
	if q < -GORE_LEN:
		# The auxiliary lane beside lane 1: a wide broken line, the edge line beyond it.
		lines.append([o, "aux" if a > 0.6 else "near"])
		lines.append([o + a, "near"])
		out["aux"] = a
		out["paved"] = maxf(paved, o + a + HARD_STRIP)
	elif q <= 0.0:
		# The gore: hatched paving between lane 1's edge and the slip lane, which is drawn on its own.
		var g := gore_width(q)
		lines.append([o, "near"])
		out["gore"] = g
		out["paved"] = o + g
	else:
		lines.append([o, "near"])
	if q >= -GORE_LEN:
		var xin := o + gore_width(q)
		out["slip"] = {"q": q, "xin": xin, "xout": xin + slip_span(q), "dy": slip_rise(q), "off": bool(sl[1])}
	return out


## The middle of a lane (lane 0 the offside one), signed x.
static func lane_x(side: int, lane: int) -> float:
	return float(side) * (INNER + LANE * (lane + 0.5))


## The slip lane's middle (signed x) and its rise over the main road's level where one is beside the road or off
## it ({} where none): the auxiliary lane, then the slip road. Traffic follows it.
func slip_lane(s: float, side: int) -> Dictionary:
	var sl := slip_at(s, side)
	if sl.is_empty():
		return {}
	var q := float(sl[0])
	var o := outer_lanes(s)
	if q < -AUX_LEN + TAPER * 0.5:
		return {}
	var x := o + slip_span(q) * 0.5 + gore_width(q)
	return {"x": float(side) * x, "y": slip_rise(q), "q": q, "off": bool(sl[1])}


## The paving's height (absolute) across the road at s: the road's level at the reserve, falling CROSSFALL to the
## verge on each carriageway.
func surface_y(s: float, x: float) -> float:
	return float(route.road_level(s)) - CROSSFALL * maxf(absf(x) - RESERVE, 0.0)
