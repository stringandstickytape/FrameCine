extends RefCounted

## A baked route read once and turned into a road in world space (docs/environments/roadway.md): the strip of
## records every 100 m (m1_route.bin), the junctions, service areas, bridges, skyline and landmarks
## (m1_route_meta.json), the sign sheet and the sign plan. Read on the main thread; afterwards only read, so the chunk
## builder may read it from a worker thread.
##
## The world frame ("absolute"): X east, Y up (metres above sea level), Z south, metres. The route's own frame: s,
## metres along it from its first record; x, metres across it, positive to the right looking along +s (the
## northbound carriageway is at negative x, the southbound at positive x: traffic keeps left). Absolute coordinates
## are hundreds of kilometres: they are plain floats (64-bit in GDScript) here, and only differences go into vectors.
##
##   static get_route(route_id) -> this                          cached; null for an unknown route
##   n, step, length, lateral (the 11 columns' offsets), signs, offs, ons, overbridges, skyline, landmarks, rivers,
##   junctions, services, atlas, sign_tex
##   pose(s) -> PackedFloat64Array [X, Y, Z, heading]           the centreline at road level (Y: the road's level)
##   point(s, x) -> PackedFloat64Array [X, Z]                   a point across the road (no height)
##   heading_at(s), road_level(s), grade_at(s), ground(s, x), land_colour(s, x), lanes_at(s), flags_at(s),
##   urban_at(s), mist_at(s), wood_at(s, side), curvature_at(s)

const STRIP_RECORD_BYTES := 76
const COLUMNS := 11
## The centreline is integrated every FINE metres from the records' headings.
const FINE := 5.0
## The road is engineered: its level is the land's under it smoothed over this many metres (a Gaussian's sigma) and
## no steeper than MAX_GRADE.
const LEVEL_SIGMA := 260.0
const MAX_GRADE := 0.04
## The lane count from the data is noisy at 100 m: a run shorter than this is the count either side of it.
const LANE_MIN_RUN := 1200.0
## How far the land beyond the baked columns is continued (the bake holds 600 m either side).
const FAR_LAND := 2600.0

const ROUTES := {
	"m1": {
		"bin": "res://environments/routes/m1_route.bin",
		"meta": "res://environments/routes/m1_route_meta.json",
		"sign_atlas": "res://environments/routes/m1_signs_atlas.png",
		"sign_meta": "res://environments/routes/m1_signs_atlas.json",
		"sign_plan": "res://environments/routes/m1_sign_plan.json",
	},
}
const BRIDGE_ROAD := 0
const BRIDGE_RAIL := 1
const BRIDGE_FOOT := 2
const SKY_PYLON := 0
const SKY_MAST := 1
const SKY_TURBINE := 2
const SKY_CHIMNEY := 3
## Slip roads (as motorway.gd placed them): a way on joins this far past its junction.
const SLIP_ON_AFTER := 650.0

static var _cache := {}

var n := 0
var step := 100.0
var length := 0.0
var lateral: Array[float] = [-600.0, -350.0, -180.0, -85.0, -32.0, 0.0, 32.0, 85.0, 180.0, 350.0, 600.0]
var heading := PackedFloat32Array()
var curv := PackedFloat32Array()
var elev := PackedFloat32Array()
var grade := PackedFloat32Array()
var dh := PackedFloat32Array()        # n * 11: the land over the route's own level, metres
var rgb := PackedByteArray()          # n * 33
var flags := PackedInt32Array()
var lanes := PackedByteArray()        # smoothed
var urban := PackedByteArray()
var vmist := PackedByteArray()
var level := PackedFloat32Array()     # the road's engineered level at each record
var regional := PackedFloat32Array()  # the land's mean height across the corridor, smoothed over 3 km
# The centreline every FINE metres.
var nf := 0
var fx := PackedFloat64Array()
var fz := PackedFloat64Array()
var fh := PackedFloat64Array()
# Meta.
var junctions := {}                   # ref -> s
var services: Array = []              # [{name, s, side, cafe}]
var overbridges: Array = []           # [{s, w, skew (rad), kind}] by s
var ob_s := PackedFloat64Array()
var skyline: Array = []               # [{s, lat, h, kind}] by s
var sky_s := PackedFloat64Array()
var landmarks: Array = []             # [{s, lat, kind}]
var rivers: Array = []                # [{s, face}]
var atlas := {}                       # key -> {uv: Vector4, w, h, kind}
var sign_tex: Texture2D
## By direction ("northbound", "southbound"): the signs [{s, key, w, h, gantry, kind}] by s, their chainages, and
## the slip roads' noses (offs: a way off's nose; ons: where a way on has joined).
var signs := {}
var signs_s := {}
var offs := {}
var ons := {}


static func get_route(route_id: String) -> RefCounted:
	if not ROUTES.has(route_id):
		return null
	if not _cache.has(route_id):
		var r: RefCounted = (load("res://scripts/env/systems/roadway/route_data.gd") as GDScript).new()
		r.call("_read", ROUTES[route_id])
		_cache[route_id] = r
	return _cache[route_id]


func _read(files: Dictionary) -> void:
	_read_strip(str(files["bin"]))
	_engineer()
	_integrate()
	_read_meta(str(files["meta"]))
	_read_atlas(str(files["sign_meta"]))
	_plan_signs(str(files["sign_plan"]))
	sign_tex = _load_png(str(files["sign_atlas"]))


# --- Reading -----------------------------------------------------------------------------------------------------------

func _read_strip(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var spb := StreamPeerBuffer.new()
	spb.big_endian = false
	if bytes.size() >= 16:
		spb.data_array = bytes
		spb.seek(6)
		n = spb.get_u16()
		step = spb.get_float()
		length = spb.get_float()
	var ok := n >= 2 and step > 0.0 and bytes.size() >= 16 + n * STRIP_RECORD_BYTES
	if not ok:
		push_warning("roadway: %s is missing or short; a straight flat road instead" % path)
		n = 200
		step = 100.0
		length = (n - 1) * step
	heading.resize(n)
	curv.resize(n)
	elev.resize(n)
	grade.resize(n)
	dh.resize(n * COLUMNS)
	rgb.resize(n * COLUMNS * 3)
	flags.resize(n)
	lanes.resize(n)
	urban.resize(n)
	vmist.resize(n)
	for i in n:
		if not ok:
			heading[i] = 0.0
			elev[i] = 80.0
			flags[i] = 0
			lanes[i] = 3
			for k in COLUMNS * 3:
				rgb[i * COLUMNS * 3 + k] = 110
			continue
		heading[i] = spb.get_float()
		curv[i] = spb.get_float()
		elev[i] = spb.get_float()
		grade[i] = spb.get_float()
		for k in COLUMNS:
			dh[i * COLUMNS + k] = float(spb.get_16()) * 0.1
		var c: PackedByteArray = spb.get_data(COLUMNS * 3)[1]
		for k in COLUMNS * 3:
			rgb[i * COLUMNS * 3 + k] = c[k]
		flags[i] = spb.get_u16()
		lanes[i] = spb.get_u8()
		urban[i] = spb.get_u8()
		vmist[i] = spb.get_u8()
	# Headings without the jump at +-PI (none on the M1, but a route may have one).
	for i in range(1, n):
		var d := heading[i] - heading[i - 1]
		if d > PI:
			heading[i] -= TAU
		elif d < -PI:
			heading[i] += TAU


## The road's level, the land's regional height and the lane count, smoothed.
func _engineer() -> void:
	level = _gauss(elev, LEVEL_SIGMA / step)
	# No steeper than MAX_GRADE: a forward and a backward pass.
	var dmax := MAX_GRADE * step
	for i in range(1, n):
		level[i] = clampf(level[i], level[i - 1] - dmax, level[i - 1] + dmax)
	for i in range(n - 2, -1, -1):
		level[i] = clampf(level[i], level[i + 1] - dmax, level[i + 1] + dmax)
	var mean := PackedFloat32Array()
	mean.resize(n)
	for i in n:
		var sum := 0.0
		for k in COLUMNS:
			sum += dh[i * COLUMNS + k]
		mean[i] = elev[i] + sum / COLUMNS
	regional = _gauss(mean, 1500.0 / step)
	# Lanes: the commonest count over a kilometre, then no run shorter than LANE_MIN_RUN.
	var raw := lanes.duplicate()
	for i in n:
		var counts := {}
		for k in range(maxi(i - 5, 0), mini(i + 6, n)):
			var v := clampi(raw[k], 2, 5)
			counts[v] = int(counts.get(v, 0)) + 1
		var best := 3
		for v: int in counts:
			if int(counts[v]) > int(counts.get(best, 0)):
				best = v
		lanes[i] = best
	var min_run := int(LANE_MIN_RUN / step)
	var i0 := 0
	while i0 < n:
		var i1 := i0
		while i1 < n and lanes[i1] == lanes[i0]:
			i1 += 1
		if i1 - i0 < min_run and i0 > 0:
			var fill := lanes[i0 - 1]
			for k in range(i0, i1):
				lanes[k] = fill
		i0 = i1


static func _gauss(src: PackedFloat32Array, sigma: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(src.size())
	var r := int(ceil(sigma * 3.0))
	var w := PackedFloat32Array()
	for k in range(-r, r + 1):
		w.append(exp(-0.5 * k * k / (sigma * sigma)))
	for i in src.size():
		var sum := 0.0
		var ws := 0.0
		for k in range(-r, r + 1):
			var j := i + k
			if j < 0 or j >= src.size():
				continue
			sum += src[j] * w[k + r]
			ws += w[k + r]
		out[i] = sum / ws
	return out


## The centreline: the headings between records interpolated and integrated every FINE metres from (0, 0).
func _integrate() -> void:
	nf = int(floor(length / FINE)) + 2
	fx.resize(nf)
	fz.resize(nf)
	fh.resize(nf)
	var x := 0.0
	var z := 0.0
	for i in nf:
		var s := i * FINE
		var h := _heading_raw(s)
		fx[i] = x
		fz[i] = z
		fh[i] = h
		var hm := _heading_raw(s + FINE * 0.5)
		x += sin(hm) * FINE
		z -= cos(hm) * FINE


func _heading_raw(s: float) -> float:
	var f := clampf(s / step, 0.0, float(n - 1) - 0.0001)
	var i0 := int(f)
	return lerpf(heading[i0], heading[i0 + 1], f - i0)


func _read_meta(path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var meta: Dictionary = parsed if parsed is Dictionary else {}
	var lat: Array = meta.get("lateral_offsets_m", [])
	if lat.size() == COLUMNS:
		lateral.clear()
		for v: Variant in lat:
			lateral.append(float(v))
	for j: Dictionary in meta.get("junctions", []):
		junctions[str(j.get("Ref", ""))] = float(j.get("SMetres", 0.0))
	for sv: Dictionary in meta.get("services", []):
		services.append({"name": str(sv.get("Name", "")), "s": float(sv.get("SMetres", 0.0)),
				"side": str(sv.get("Side", "both")), "cafe": bool(sv.get("BridgeCafe", false))})
	for ob: Dictionary in meta.get("overbridges", []):
		overbridges.append({"s": float(ob.get("SMetres", 0.0)), "w": float(ob.get("WidthM", 12.0)),
				"skew": deg_to_rad(float(ob.get("SkewDeg", 0.0))),
				"kind": {"rail": BRIDGE_RAIL, "foot": BRIDGE_FOOT}.get(str(ob.get("Kind", "road")), BRIDGE_ROAD)})
	overbridges.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"]))
	for ob: Dictionary in overbridges:
		ob_s.append(float(ob["s"]))
	for sk: Dictionary in meta.get("skyline", []):
		skyline.append({"s": float(sk.get("SMetres", 0.0)), "lat": float(sk.get("LateralM", 120.0)),
				"h": float(sk.get("HeightM", 46.0)),
				"kind": {"mast": SKY_MAST, "turbine": SKY_TURBINE, "chimney": SKY_CHIMNEY}.get(
						str(sk.get("Kind", "pylon")), SKY_PYLON)})
	skyline.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"]))
	for sk: Dictionary in skyline:
		sky_s.append(float(sk["s"]))
	for lm: Dictionary in meta.get("landmarks", []):
		landmarks.append({"s": float(lm.get("SMetres", 0.0)), "lat": float(lm.get("LateralM", 200.0)),
				"kind": str(lm.get("Kind", ""))})


func _read_atlas(path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return
	var sheet: Dictionary = parsed.get("signs", {})
	for key: String in sheet:
		var e: Dictionary = sheet[key]
		var u0 := float(e.get("U0", 0.0))
		var v0 := float(e.get("V0", 0.0))
		atlas[key] = {"uv": Vector4(u0, v0, float(e.get("U1", 1.0)) - u0, float(e.get("V1", 1.0)) - v0),
				"w": float(e.get("WidthMm", 3000.0)) * 0.001, "h": float(e.get("HeightMm", 2000.0)) * 0.001,
				"kind": str(e.get("Kind", "ads"))}


## The signs of both directions, by chainage: where and which face as motorway.gd _plan_signs() has them (the same
## plan, the same rules), without its frame: a sign here is a chainage, a face and whether it hangs on a gantry;
## the chunk builder stands it by the road.
func _plan_signs(path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var plan: Dictionary = parsed if parsed is Dictionary else {}
	for river: Variant in plan.get("rivers", {}).get("list", []):
		if river is Dictionary:
			rivers.append({"s": float(river.get("s_m", -1.0)), "face": str(river.get("face", ""))})
	for d: Array in [["northbound", 1.0], ["southbound", -1.0]]:
		var way: String = d[0]
		var dir_s: float = d[1]
		var faces: Dictionary = plan.get("junctions", {}).get(way, {})
		var no_exit: Array = plan.get("no_exit", {}).get(way, [])
		var list: Array = []
		for ref: String in junctions:
			var s_j := float(junctions[ref])
			var f: Dictionary = faces.get(ref, {})
			_add_sign(list, s_j - dir_s * 1609.0, str(f.get("ads", "")), false)
			_add_sign(list, s_j - dir_s * 805.0, str(f.get("gantry", "")), true)
			if not no_exit.has(ref):
				_add_sign(list, s_j - dir_s * 274.0, "cd_3", false)
				_add_sign(list, s_j - dir_s * 183.0, "cd_2", false)
				_add_sign(list, s_j - dir_s * 91.0, "cd_1", false)
			_add_sign(list, s_j - dir_s * 18.0, str(f.get("exit", "")), false)
		var named: Dictionary = plan.get("services", {})
		var before: Dictionary = plan.get("before_services", {})
		for sv: Dictionary in services:
			var s_sv := float(sv["s"])
			var nm := str(sv["name"])
			if named.get(nm) is Dictionary:
				_add_sign(list, s_sv - dir_s * float(named[nm].get("miles", 1.0)) * 1609.0,
						str(named[nm].get("face", "")), false)
			_add_sign(list, s_sv - dir_s * float(before.get("metres", 2600.0)), str(before.get("face", "")), false)
		var rv_plan: Dictionary = plan.get("rivers", {})
		var river_clear := float(rv_plan.get("clear_m", 120.0))
		for rv: Dictionary in rivers:
			var s_r := float(rv["s"]) - dir_s * float(rv_plan.get("before_m", 40.0))
			if s_r > 0.0 and s_r < length \
					and not list.any(func(sg: Dictionary) -> bool: return absf(float(sg["s"]) - s_r) < river_clear):
				_add_sign(list, s_r, str(rv["face"]), false)
		var confirm: Dictionary = plan.get("confirmatory", {})
		var after := float(confirm.get("after_m", 1200.0))
		var clear := float(confirm.get("clear_m", 200.0))
		var others: Array = list.duplicate()
		for ref: String in junctions:
			var s_c := float(junctions[ref]) + dir_s * after
			if not others.any(func(sg: Dictionary) -> bool: return absf(float(sg["s"]) - s_c) < clear):
				_add_sign(list, s_c, "conf_%s_j%s" % ["nb" if dir_s > 0.0 else "sb", ref.to_lower()], false)
		var sig: Dictionary = plan.get("signal_gantries", {})
		var every := float(sig.get("every_m", 0.0))
		if every > 50.0:
			var keep_off := float(sig.get("clear_of_sign_gantry_m", 300.0))
			var taken: Array = list.filter(func(sg: Dictionary) -> bool: return bool(sg["gantry"]))
			var s_g := every * 0.5
			while s_g < length:
				if not taken.any(func(sg: Dictionary) -> bool: return absf(float(sg["s"]) - s_g) < keep_off):
					list.append({"s": s_g, "key": "", "w": 0.0, "h": 0.0, "gantry": true, "kind": "signals"})
				s_g += every
		var other: Array = plan.get("no_exit", {}).get("southbound" if dir_s > 0.0 else "northbound", [])
		var o_list: Array = []
		var i_list: Array = []
		for ref: String in junctions:
			if not no_exit.has(ref):
				o_list.append(float(junctions[ref]))
			if not other.has(ref):
				i_list.append(float(junctions[ref]) + dir_s * SLIP_ON_AFTER)
		o_list.sort()
		i_list.sort()
		offs[way] = PackedFloat64Array(o_list)
		ons[way] = PackedFloat64Array(i_list)
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"]))
		var max_gap := float(sig.get("max_gap_m", 0.0))
		if max_gap > 100.0:
			var extra: Array = []
			for i in range(1, list.size()):
				var from_s := float(list[i - 1]["s"])
				var parts := ceili((float(list[i]["s"]) - from_s) / max_gap)
				for k in range(1, parts):
					extra.append({"s": lerpf(from_s, float(list[i]["s"]), float(k) / parts), "key": "", "w": 0.0,
							"h": 0.0, "gantry": true, "kind": "signals"})
			list.append_array(extra)
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"]))
		var at := PackedFloat64Array()
		for sg: Dictionary in list:
			at.append(float(sg["s"]))
		signs[way] = list
		signs_s[way] = at


func _add_sign(list: Array, s_m: float, key: String, gantry: bool) -> void:
	if not atlas.has(key):
		return
	var info: Dictionary = atlas[key]
	list.append({"s": s_m, "key": key, "w": float(info["w"]), "h": float(info["h"]), "gantry": gantry,
			"kind": str(info["kind"])})


static func _load_png(res_path: String) -> Texture2D:
	var bytes := FileAccess.get_file_as_bytes(res_path)
	var img := Image.new()
	if bytes.is_empty() or img.load_png_from_buffer(bytes) != OK:
		push_warning("roadway: no picture %s" % res_path)
		img = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.1, 0.3, 0.6, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# --- Sampling ----------------------------------------------------------------------------------------------------------

func _rec(s: float) -> float:
	return clampf(s / step, 0.0, float(n - 1) - 0.0001)


func _lerp_rec(values: PackedFloat32Array, s: float) -> float:
	var f := _rec(s)
	var i0 := int(f)
	return lerpf(values[i0], values[i0 + 1], f - i0)


## The centreline at road level: [X, Y, Z, heading].
func pose(s: float) -> PackedFloat64Array:
	var f := clampf(s / FINE, 0.0, float(nf - 1) - 0.0001)
	var i0 := int(f)
	var t := f - i0
	var h0 := fh[i0]
	var h1 := fh[i0 + 1]
	# Between two fine points the line is an arc: the chord's point plus its sagitta is under a millimetre; the chord.
	return PackedFloat64Array([lerpf(fx[i0], fx[i0 + 1], t), road_level(s), lerpf(fz[i0], fz[i0 + 1], t),
			lerpf(h0, h1, t)])


func heading_at(s: float) -> float:
	var f := clampf(s / FINE, 0.0, float(nf - 1) - 0.0001)
	var i0 := int(f)
	return lerpf(fh[i0], fh[i0 + 1], f - i0)


## A point across the road at s: [X, Z].
func point(s: float, x: float) -> PackedFloat64Array:
	var p := pose(s)
	return PackedFloat64Array([p[0] + cos(p[3]) * x, p[2] + sin(p[3]) * x])


## The road's engineered level at the centreline (a Catmull-Rom curve through the records' smoothed levels).
func road_level(s: float) -> float:
	var f := _rec(s)
	var i1 := int(f)
	var t := f - i1
	var p0 := level[maxi(i1 - 1, 0)]
	var p1 := level[i1]
	var p2 := level[mini(i1 + 1, n - 1)]
	var p3 := level[mini(i1 + 2, n - 1)]
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)


func grade_at(s: float) -> float:
	return (road_level(s + 2.0) - road_level(s - 2.0)) / 4.0


func curvature_at(s: float) -> float:
	return (heading_at(s + 25.0) - heading_at(s - 25.0)) / 50.0


## The natural land's height (absolute) at s, x: the bake's columns to 600 m, and beyond them a continuation that
## settles on the corridor's regional height with a gentle swell (the bake holds nothing further out).
func ground(s: float, x: float) -> float:
	var f := _rec(s)
	var i0 := int(f)
	var along := f - i0
	var ax := absf(x)
	var base := lerpf(elev[i0], elev[i0 + 1], along)
	if ax <= 600.0:
		return base + _dh_at(i0, along, x)
	var edge := base + _dh_at(i0, along, signf(x) * 600.0)
	var reg := lerpf(regional[i0], regional[i0 + 1], along)
	var k := smoothstep(600.0, 1800.0, ax)
	var p := point(s, x)
	var swell := _value_noise(p[0] / 900.0, p[1] / 900.0) * 18.0 + _value_noise(p[0] / 320.0 + 7.1, p[1] / 320.0) * 5.0
	return lerpf(edge, reg + swell, k)


func _dh_at(i0: int, along: float, x: float) -> float:
	var c := 0
	while c < COLUMNS - 2 and x > lateral[c + 1]:
		c += 1
	var t := clampf((x - lateral[c]) / (lateral[c + 1] - lateral[c]), 0.0, 1.0)
	# Smooth across the columns (a column every 32 to 250 m: straight lines between them show as creases).
	t = t * t * (3.0 - 2.0 * t)
	var a := lerpf(dh[i0 * COLUMNS + c], dh[i0 * COLUMNS + c + 1], t)
	var b := lerpf(dh[(i0 + 1) * COLUMNS + c], dh[(i0 + 1) * COLUMNS + c + 1], t)
	return lerpf(a, b, along)


## The land cover's colour (the satellite's average, 0..1) at s, x.
func land_colour(s: float, x: float) -> Color:
	var f := _rec(s)
	var i0 := int(f)
	var along := f - i0
	var xc := clampf(x, lateral[0], lateral[COLUMNS - 1])
	var c := 0
	while c < COLUMNS - 2 and xc > lateral[c + 1]:
		c += 1
	var t := clampf((xc - lateral[c]) / (lateral[c + 1] - lateral[c]), 0.0, 1.0)
	var out := Color(0, 0, 0)
	for k in 3:
		var a := lerpf(rgb[(i0 * COLUMNS + c) * 3 + k], rgb[(i0 * COLUMNS + c + 1) * 3 + k], t)
		var b := lerpf(rgb[((i0 + 1) * COLUMNS + c) * 3 + k], rgb[((i0 + 1) * COLUMNS + c + 1) * 3 + k], t)
		out[k] = lerpf(a, b, along) / 255.0
	return out


func lanes_at(s: float) -> int:
	return lanes[int(round(_rec(s)))]


func flags_at(s: float) -> int:
	return flags[int(round(_rec(s)))]


func urban_at(s: float) -> float:
	return urban[int(round(_rec(s)))] / 255.0


func mist_at(s: float) -> float:
	return vmist[int(round(_rec(s)))] / 255.0


## How wooded the land is beside the road at s (0..15), on the left (side -1, negative x) or the right (+1).
func wood_at(s: float, side: int) -> int:
	var fl := flags_at(s)
	return (fl >> 8) & 15 if side < 0 else (fl >> 12) & 15


## A smooth value noise in [-1, 1] (the same everywhere it is asked: the land agrees across chunks).
static func _value_noise(x: float, y: float) -> float:
	var ix := floori(x)
	var iy := floori(y)
	var fx_ := x - ix
	var fy_ := y - iy
	var u := fx_ * fx_ * (3.0 - 2.0 * fx_)
	var v := fy_ * fy_ * (3.0 - 2.0 * fy_)
	var a := hash2(ix, iy)
	var b := hash2(ix + 1, iy)
	var c := hash2(ix, iy + 1)
	var d := hash2(ix + 1, iy + 1)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v) * 2.0 - 1.0


## An integer hash in [0, 1) of two integers. The land shader has the same one (env_roadway_land.gdshader), so the
## fields it draws and the hedges planted on their edges agree.
static func hash2(ix: int, iy: int) -> float:
	var h := (ix * 374761393 + iy * 668265263) & 0xffffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
	h = h ^ (h >> 16)
	return float(h & 0xffffff) / 16777216.0


static func hash1(i: int) -> float:
	return hash2(i, 977)
