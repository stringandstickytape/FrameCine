extends RefCounted

## The motorway's furniture as low-poly models (docs/environments/roadway.md), each built once in code with real
## proportions and placed many times into a chunk's structure mesh (MeshKit.append): one draw for all of a chunk's
## furniture. Built on the main thread at setup (models()); the chunk builder only reads them.
##
## A model's frame: y up from its foot, x across the road towards the carriageway it serves, -z the way its traffic
## comes from (a face looks along +z... see each). Lamp heads' positions are given so the builder can bake their
## light and place their halos.
##
##   static models() -> Dictionary     name -> MeshKit
##     lamp_twin      a central-reserve column, 12 m, two arms 2.6 m each way, a lantern at each end
##     lamp_single    a verge column, 12 m, one arm 2.6 m towards +x
##     marker_post    a 1.1 m marker post, a red reflector on its face (+z)
##     marker_amber   the same with an amber reflector (the central reserve)
##     phone          an emergency telephone's orange cabinet on its post
##     pylon          a 46 m lattice tower with three crossarms (scaled for other heights)
##     mast           a 45 m lattice mast with a top platform and a red lamp
##     cooling_tower  a 114 m hyperbolic cooling tower
##     chimney        a 199 m chimney with a red lamp
##     turbine        a wind turbine, 80 m to the hub, three blades
##     fence_post     a timber fence post, 1.2 m
##     barrier_post   a steel barrier's post
##   LAMP_HEADS: name -> [Vector3] the lanterns' places in the model's frame
##   static extrude(kit, rails, profile, closed) — a profile swept along a path (barriers, parapets, kerbs)

const MeshKit := preload("res://scripts/env/systems/roadway/mesh_kit.gd")

const STEEL := Color(0.56, 0.58, 0.60)
const GALV := Color(0.62, 0.64, 0.65)
const DARK_STEEL := Color(0.28, 0.30, 0.32)
const CONCRETE := Color(0.62, 0.61, 0.58)
const TIMBER := Color(0.42, 0.33, 0.22)
const LAMP_SOX := Color(1.0, 0.45, 0.06)
const LAMP_SON := Color(1.0, 0.72, 0.34)
const LAMP_LED := Color(0.88, 0.93, 1.0)

const LAMP_HEADS := {
	"lamp_twin": [Vector3(-2.75, 11.85, 0.0), Vector3(2.75, 11.85, 0.0)],
	"lamp_single": [Vector3(2.75, 11.85, 0.0)],
}

static var _models := {}


static func models() -> Dictionary:
	if _models.is_empty():
		_models = {
			"lamp_twin": _lamp(true),
			"lamp_single": _lamp(false),
			"marker_post": _marker(Color(0.85, 0.08, 0.06)),
			"marker_amber": _marker(Color(1.0, 0.55, 0.05)),
			"phone": _phone(),
			"pylon": _pylon(),
			"mast": _mast(),
			"cooling_tower": _cooling_tower(),
			"chimney": _chimney(),
			"turbine": _turbine(),
			"fence_post": _fence_post(),
			"barrier_post": _barrier_post(),
		}
	return _models


static func _kit(c: Color, kind := MeshKit.KIND_MATTE, gloss := 0.0) -> MeshKit:
	var k := MeshKit.new()
	k.color = c
	k.kind = kind
	k.gloss = gloss
	return k


static func _set(k: MeshKit, c: Color, kind := MeshKit.KIND_MATTE, gloss := 0.0) -> void:
	k.color = c
	k.kind = kind
	k.gloss = gloss


## A lighting column: a tapered octagonal shaft on a flange plate, a gently rising arm, a flat lantern.
static func _lamp(twin: bool) -> MeshKit:
	var k := _kit(GALV, MeshKit.KIND_METAL, 0.35)
	k.box(Transform3D(Basis(), Vector3(0.0, 0.03, 0.0)), Vector3(0.42, 0.06, 0.42))
	k.cyl(Transform3D(), 0.105, 0.065, 11.7, 8, false)
	var sides: Array = [-1.0, 1.0] if twin else [1.0]
	for sd: float in sides:
		# The arm: from the shaft's top out 2.6 m, rising 0.25 m (a 5-degree tilt), in two pieces.
		var a0 := Vector3(0.0, 11.62, 0.0)
		var a1 := Vector3(sd * 1.3, 11.78, 0.0)
		var a2 := Vector3(sd * 2.45, 11.86, 0.0)
		for seg: Array in [[a0, a1], [a1, a2]]:
			var p: Vector3 = seg[0]
			var q: Vector3 = seg[1]
			var mid := (p + q) * 0.5
			var dir := (q - p)
			var b := Basis(Vector3.BACK, atan2(dir.y, dir.x))
			k.box(Transform3D(b, mid), Vector3(dir.length() + 0.06, 0.09, 0.09))
		# The lantern: a flat housing, its glass bowl (the lamp) underneath.
		_set(k, Color(0.30, 0.32, 0.34), MeshKit.KIND_METAL, 0.3)
		k.box(Transform3D(Basis(), Vector3(sd * 2.78, 11.92, 0.0)), Vector3(0.82, 0.14, 0.34))
		_set(k, Color(1.0, 0.9, 0.7), MeshKit.KIND_LAMP, 0.6)
		k.box(Transform3D(Basis(), Vector3(sd * 2.8, 11.83, 0.0)), Vector3(0.62, 0.05, 0.24), true)
		_set(k, GALV, MeshKit.KIND_METAL, 0.35)
	return k


static func _marker(reflector: Color) -> MeshKit:
	var k := _kit(Color(0.92, 0.92, 0.90), MeshKit.KIND_MATTE, 0.2)
	k.box(Transform3D(Basis(), Vector3(0.0, 0.55, 0.0)), Vector3(0.11, 1.1, 0.06))
	_set(k, reflector, MeshKit.KIND_RETRO, 0.5)
	k.box(Transform3D(Basis(), Vector3(0.0, 0.92, 0.032)), Vector3(0.07, 0.11, 0.008))
	_set(k, Color(0.12, 0.12, 0.12))
	k.box(Transform3D(Basis(), Vector3(0.0, 0.70, 0.032)), Vector3(0.08, 0.10, 0.008))
	return k


static func _phone() -> MeshKit:
	var k := _kit(Color(0.38, 0.40, 0.42), MeshKit.KIND_METAL, 0.2)
	k.box(Transform3D(Basis(), Vector3(0.0, 0.5, 0.0)), Vector3(0.12, 1.0, 0.12))
	_set(k, Color(0.94, 0.42, 0.04), MeshKit.KIND_MATTE, 0.3)
	k.box(Transform3D(Basis(), Vector3(0.0, 1.25, 0.0)), Vector3(0.42, 0.62, 0.30))
	_set(k, Color(0.95, 0.95, 0.95), MeshKit.KIND_RETRO, 0.4)
	k.box(Transform3D(Basis(), Vector3(0.0, 1.48, 0.152)), Vector3(0.30, 0.10, 0.004))
	return k


## A lattice pylon: four legs leaning in, horizontal bracing, three crossarms either side, insulator strings.
static func _pylon() -> MeshKit:
	var k := _kit(Color(0.50, 0.53, 0.55), MeshKit.KIND_METAL, 0.2)
	var h := 46.0
	var base := 4.2
	var top := 1.0
	var waist := 0.62
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			var p0 := Vector3(cx * base, 0.0, cz * base)
			var p1 := Vector3(cx * top, h * waist, cz * top)
			var p2 := Vector3(cx * top * 0.7, h, cz * top * 0.7)
			_strut(k, p0, p1, 0.32)
			_strut(k, p1, p2, 0.22)
	# Bracing: rings of horizontal members, and diagonals on two faces.
	var rings := 7
	for r in rings:
		var y := h * waist * r / rings
		var half := lerpf(base, top, float(r) / rings)
		for e: Array in [[Vector3(-half, y, -half), Vector3(half, y, -half)], [Vector3(-half, y, half), Vector3(half, y, half)],
				[Vector3(-half, y, -half), Vector3(-half, y, half)], [Vector3(half, y, -half), Vector3(half, y, half)]]:
			_strut(k, e[0], e[1], 0.12)
		if r < rings - 1:
			var y2 := h * waist * (r + 1) / rings
			var half2 := lerpf(base, top, float(r + 1) / rings)
			_strut(k, Vector3(-half, y, -half), Vector3(half2, y2, -half2), 0.1)
			_strut(k, Vector3(half, y, half), Vector3(-half2, y2, half2), 0.1)
	# Crossarms: three each side, the middle one widest; insulators hanging under their tips.
	for arm: Array in [[h * 0.66, 6.2], [h * 0.80, 7.2], [h * 0.94, 5.8]]:
		var y: float = arm[0]
		var reach: float = arm[1]
		_strut(k, Vector3(-reach, y, 0.0), Vector3(reach, y, 0.0), 0.35)
		for sd: float in [-1.0, 1.0]:
			_strut(k, Vector3(sd * top, y - 2.0, 0.0), Vector3(sd * reach, y, 0.0), 0.12)
			_set(k, Color(0.72, 0.74, 0.78), MeshKit.KIND_MATTE, 0.5)
			k.cyl(Transform3D(Basis(), Vector3(sd * (reach - 0.3), y - 3.2, 0.0)), 0.14, 0.14, 3.0, 5, false)
			_set(k, Color(0.50, 0.53, 0.55), MeshKit.KIND_METAL, 0.2)
	return k


## A slim member from a to b, square in section.
static func _strut(k: MeshKit, a: Vector3, b: Vector3, w: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var y := d / l
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	k.box(Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(w, l, w))


static func _mast() -> MeshKit:
	var k := _kit(Color(0.60, 0.62, 0.64), MeshKit.KIND_METAL, 0.2)
	var h := 45.0
	var r := 0.9
	for i in 3:
		var a := TAU * i / 3.0
		_strut(k, Vector3(cos(a) * r, 0.0, sin(a) * r), Vector3(cos(a) * r * 0.7, h, sin(a) * r * 0.7), 0.16)
	for seg in 9:
		var y := h * seg / 9.0
		for i in 3:
			var a0 := TAU * i / 3.0
			var a1 := TAU * (i + 1) / 3.0
			var rr := lerpf(r, r * 0.7, float(seg) / 9.0)
			_strut(k, Vector3(cos(a0) * rr, y, sin(a0) * rr), Vector3(cos(a1) * rr, y + h / 9.0, sin(a1) * rr), 0.07)
	_set(k, Color(0.78, 0.79, 0.80))
	k.box(Transform3D(Basis(), Vector3(0.0, h * 0.86, 0.0)), Vector3(2.6, 0.25, 2.6))
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		k.cyl(Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, a),
				Vector3(cos(a) * 1.2, h * 0.8, sin(a) * 1.2)), 0.55, 0.55, 0.3, 8)
	_set(k, Color(1.0, 0.1, 0.06), MeshKit.KIND_BEACON, 0.5)
	k.box(Transform3D(Basis(), Vector3(0.0, h + 0.3, 0.0)), Vector3(0.5, 0.5, 0.5))
	return k


## A hyperbolic cooling tower: its radius against height (base 44 m across the foot, the throat at 0.78 of the
## height), a ring of legs at the foot.
static func _cooling_tower() -> MeshKit:
	var k := _kit(Color(0.66, 0.65, 0.62), MeshKit.KIND_MATTE, 0.05)
	var h := 114.0
	var prof: Array = [[6.0, 44.0], [20.0, 38.0], [45.0, 31.0], [70.0, 27.0], [89.0, 26.0], [102.0, 27.0], [114.0, 29.0]]
	for i in prof.size() - 1:
		var y0: float = prof[i][0]
		var y1: float = prof[i + 1][0]
		k.cyl(Transform3D(Basis(), Vector3(0.0, y0, 0.0)), float(prof[i][1]), float(prof[i + 1][1]), y1 - y0, 24,
				false)
	_set(k, Color(0.40, 0.40, 0.39))
	k.cyl(Transform3D(), 44.5, 44.0, 6.0, 24, false)
	return k


static func _chimney() -> MeshKit:
	var k := _kit(Color(0.52, 0.50, 0.48), MeshKit.KIND_MATTE, 0.05)
	k.cyl(Transform3D(), 8.0, 4.6, 199.0, 12, true)
	_set(k, Color(0.22, 0.21, 0.20))
	k.cyl(Transform3D(Basis(), Vector3(0.0, 192.0, 0.0)), 4.75, 4.6, 7.0, 12, true)
	_set(k, Color(1.0, 0.1, 0.06), MeshKit.KIND_BEACON, 0.5)
	k.box(Transform3D(Basis(), Vector3(4.8, 196.0, 0.0)), Vector3(0.8, 0.8, 0.8))
	k.box(Transform3D(Basis(), Vector3(-4.8, 196.0, 0.0)), Vector3(0.8, 0.8, 0.8))
	return k


static func _turbine() -> MeshKit:
	var k := _kit(Color(0.86, 0.88, 0.89), MeshKit.KIND_MATTE, 0.3)
	k.cyl(Transform3D(), 2.1, 1.3, 80.0, 10, false)
	k.box(Transform3D(Basis(), Vector3(0.0, 81.0, -1.5)), Vector3(2.8, 2.6, 9.0))
	for b in 3:
		var a := TAU * b / 3.0 + 0.3
		var dir := Vector3(sin(a), cos(a), 0.0)
		var hub := Vector3(0.0, 81.0, 3.2)
		k.box(Transform3D(Basis(Vector3.BACK, -a), hub + dir * 21.0), Vector3(1.8, 40.0, 0.35))
	return k


static func _fence_post() -> MeshKit:
	var k := _kit(TIMBER, MeshKit.KIND_MATTE, 0.0)
	k.box(Transform3D(Basis(), Vector3(0.0, 0.6, 0.0)), Vector3(0.1, 1.2, 0.1))
	return k


static func _barrier_post() -> MeshKit:
	var k := _kit(GALV, MeshKit.KIND_METAL, 0.3)
	k.box(Transform3D(Basis(), Vector3(0.0, 0.36, 0.0)), Vector3(0.1, 0.72, 0.06))
	return k


## A profile swept along a path: rails is one Array of points per profile vertex (each the same length, the path's
## samples); consecutive rails are joined by quads. closed: the last rail joins the first.
static func extrude(k: MeshKit, rails: Array, closed := false) -> void:
	var m := rails.size()
	if m < 2:
		return
	var steps := (rails[0] as Array).size()
	for r in (m if closed else m - 1):
		var a: Array = rails[r]
		var b: Array = rails[(r + 1) % m]
		for i in steps - 1:
			k.quad(a[i], a[i + 1], b[i + 1], b[i])
