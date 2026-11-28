extends RefCounted

## The traffic fleet's models (docs/environments/vehicles.md): generic, unbranded British road vehicles of the 2010s
## and 2020s, built in code in Blender (tools/vehicles_blender), one glTF a body in res://environments/vehicles/ with
## three levels of detail and a mesh of lamp glows, described by vehicles.json beside them. Static; preload by path.
##
## Every model draws with one shared material (material(); shaders/env_vehicle.gdshader): opaque, vertex colours,
## the body colour, lamps and wheel turn per instance in INSTANCE_CUSTOM (pack_custom()). A MultiMesh of one model
## at one level is one draw (make_multimesh()); its lamps' glow is one more (make_halo_multimesh(), additive).
##
## Public surface:
##   vehicle_mesh(cls, variant) -> Dictionary   THE BINDING POINT for a traffic system (below)
##   classes() -> Array[String]                 "car", "van", "rigid", "artic", "coach", "towing"
##   variants(cls) -> Array[String]             a class's bodies ("hatch_small" ..) or trains ("curtain" ..)
##   ids() -> Array[String]                     every model
##   mesh(id, lod) -> Mesh                      lod 0 nearest .. 2 farthest
##   halo_mesh(id) -> Mesh                      the lamps' glow quads
##   size(id) -> Vector3                        the model's bounding box (m; x width, y height, z length)
##   lod_distances(id) -> PackedFloat32Array    [0 to 1, 1 to 2, beyond which not drawn] (m)
##   wheels(id) -> Array                        [{axle: Vector2(z, y), radius, x_outer, width}]
##   point(id, name) -> Vector3                 a named point ("tow_ball", "fifth_wheel", "kingpin", "hitch")
##   info(id) -> Dictionary                     the model's whole manifest entry
##   material() -> ShaderMaterial               the one material for every vehicle
##   halo_material() -> ShaderMaterial          the one material for every glow
##   make_multimesh(id, lod, transforms, custom) -> MultiMesh
##   make_halo_multimesh(id, transforms, custom) -> MultiMesh
##   pack_custom(body, lamps, travelled, body2, phase) -> Color   one instance's INSTANCE_CUSTOM
##   custom_vec4(Color) -> Vector4              the same for a lone MeshInstance3D's `vehicle_custom`
##   palette(name) -> Array    [{name, colour: Color, share}];  pick_colour(name, u 0..1) -> Color
##   class_share(cls) -> float;  variant_share(cls, variant) -> float
##   LAMP_* bits, WET_GLOBAL (the global shader parameter for the wet, registered here if the project lacks it)
##
## vehicle_mesh(cls, variant) returns {"parts": [{"id", "lods": [Mesh, Mesh, Mesh], "halo": Mesh,
## "offset": Vector3, "pivot": Vector3}], "length": float, "lod_distances": PackedFloat32Array, "palette": String,
## "palette2": String}. A vehicle is one part; an articulated lorry is its tractor and a trailer, a car towing a
## caravan the car and the caravan. Each part's origin sits at `offset` from the vehicle's origin when the train is
## straight; a trailer turns about its `pivot` (in its own model space: the kingpin or the hitch), which sits on the
## part before it at `offset + pivot`. "palette" colours the body (pack_custom's body), "palette2" the second colour
## (curtains, boxes, tanks, stripes). {} for an unknown class or variant.

const MANIFEST := "res://environments/vehicles/vehicles.json"
const DIR := "res://environments/vehicles/"
const SHADER_PATH := "res://shaders/env_vehicle.gdshader"
const HALO_SHADER_PATH := "res://shaders/env_vehicle_halo.gdshader"
const WET_GLOBAL := "env_wet"

const LAMP_RUNNING := 1
const LAMP_LIGHTS := 2
const LAMP_MAIN := 4
const LAMP_BRAKE := 8
const LAMP_LEFT := 16
const LAMP_RIGHT := 32

static var _manifest: Dictionary = {}
static var _meshes: Dictionary = {}
static var _material: ShaderMaterial
static var _halo_material: ShaderMaterial
static var _wet_added := false


## The parsed vehicles.json ({} when missing).
static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var text := FileAccess.get_file_as_string(MANIFEST)
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			_manifest = parsed
		else:
			push_error("vehicle_library: cannot read %s" % MANIFEST)
	return _manifest


static func classes() -> Array[String]:
	var out: Array[String] = []
	for k: String in (manifest().get("classes", {}) as Dictionary).keys():
		out.append(k)
	return out


static func variants(cls: String) -> Array[String]:
	var out: Array[String] = []
	for v: Variant in (manifest().get("classes", {}) as Dictionary).get(cls, []):
		out.append(str(v))
	return out


static func ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in (manifest().get("vehicles", {}) as Dictionary).keys():
		out.append(k)
	out.sort()
	return out


static func info(id: String) -> Dictionary:
	return (manifest().get("vehicles", {}) as Dictionary).get(id, {})


static func size(id: String) -> Vector3:
	var s: Array = info(id).get("size", [0.0, 0.0, 0.0])
	return Vector3(float(s[0]), float(s[1]), float(s[2]))


static func lod_distances(id: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for d: Variant in info(id).get("lod_distances", []):
		out.append(float(d))
	return out


static func wheels(id: String) -> Array:
	var out: Array = []
	for w: Dictionary in info(id).get("wheels", []):
		out.append({"axle": Vector2(float(w["axle"][0]), float(w["axle"][1])), "radius": float(w["radius"]),
				"x_outer": float(w["x_outer"]), "width": float(w["width"])})
	return out


static func point(id: String, name: String) -> Vector3:
	var p: Array = (info(id).get("points", {}) as Dictionary).get(name, [0.0, 0.0, 0.0])
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


## The model's meshes [lod0, lod1, lod2, halo], read once from its glb.
static func _load(id: String) -> Array:
	if _meshes.has(id):
		return _meshes[id]
	var entry := info(id)
	var out: Array = [null, null, null, null]
	if entry.is_empty():
		push_error("vehicle_library: no vehicle %s" % id)
		return out
	var bytes := FileAccess.get_file_as_bytes(DIR + str(entry["file"]))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if bytes.is_empty() or doc.append_from_buffer(bytes, "", state) != OK:
		push_error("vehicle_library: cannot read %s" % entry["file"])
		_meshes[id] = out
		return out
	var scene := doc.generate_scene(state)
	var names: Array = []
	for l: Dictionary in entry.get("lods", []):
		names.append(str(l["mesh"]))
	names.append(str(entry.get("halo", "")))
	for child: Node in scene.get_children():
		if child is MeshInstance3D:
			var k := names.find(str(child.name))
			if k >= 0:
				out[k] = (child as MeshInstance3D).mesh
	scene.free()
	# The glow quads are drawn spread by their shader: give their mesh the model's bounds.
	if out[3] != null:
		var a: Array = entry.get("aabb", [[-1, 0, -3], [1, 2, 3]])
		var lo := Vector3(float(a[0][0]), float(a[0][1]), float(a[0][2])) - Vector3.ONE
		var hi := Vector3(float(a[1][0]), float(a[1][1]), float(a[1][2])) + Vector3.ONE
		(out[3] as Mesh).custom_aabb = AABB(lo, hi - lo)
	_meshes[id] = out
	return out


static func mesh(id: String, lod: int) -> Mesh:
	return _load(id)[clampi(lod, 0, 2)]


static func halo_mesh(id: String) -> Mesh:
	return _load(id)[3]


## The global the wet is read from: the project's own if it has one, else added here before the shader compiles.
static func _ensure_wet_global() -> void:
	if _wet_added or ProjectSettings.has_setting("shader_globals/" + WET_GLOBAL):
		return
	RenderingServer.global_shader_parameter_add(WET_GLOBAL, RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	_wet_added = true


static func material() -> ShaderMaterial:
	if _material == null:
		_ensure_wet_global()
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH)
	return _material


static func halo_material() -> ShaderMaterial:
	if _halo_material == null:
		_halo_material = ShaderMaterial.new()
		_halo_material.shader = load(HALO_SHADER_PATH)
	return _halo_material


## One instance's INSTANCE_CUSTOM: body colour, lamp bits (LAMP_*), metres travelled, second colour, phase (0..1).
static func pack_custom(body: Color, lamps: int, travelled: float, body2 := Color.WHITE, phase := 0.0) -> Color:
	var r := clampi(roundi(body.r * 255.0), 0, 255)
	var g := clampi(roundi(body.g * 255.0), 0, 255)
	var b := clampi(roundi(body.b * 255.0), 0, 255)
	var c565 := (clampi(roundi(body2.r * 31.0), 0, 31) << 11) | (clampi(roundi(body2.g * 63.0), 0, 63) << 5) \
			| clampi(roundi(body2.b * 31.0), 0, 31)
	return Color(1.0 + float(r * 65536 + g * 256 + b), float((lamps & 63) + 64 * c565), travelled, phase)


## The same as a Vector4, for `vehicle_custom` on a lone MeshInstance3D (set_instance_shader_parameter): a Color
## there would be converted to linear on the way and the packed numbers lost.
static func custom_vec4(c: Color) -> Vector4:
	return Vector4(c.r, c.g, c.b, c.a)


static func _multimesh(m: Mesh, transforms: Array[Transform3D], custom: PackedColorArray) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, custom[i] if i < custom.size() else pack_custom(Color.GRAY, 1, 0.0))
	return mm


## A MultiMesh of one model at one level; draw it with material(). custom: pack_custom() per instance.
static func make_multimesh(id: String, lod: int, transforms: Array[Transform3D],
		custom: PackedColorArray) -> MultiMesh:
	return _multimesh(mesh(id, lod), transforms, custom)


## The same instances' lamp glows; draw with halo_material().
static func make_halo_multimesh(id: String, transforms: Array[Transform3D], custom: PackedColorArray) -> MultiMesh:
	return _multimesh(halo_mesh(id), transforms, custom)


static func palette(name: String) -> Array:
	var out: Array = []
	for p: Dictionary in (manifest().get("palettes", {}) as Dictionary).get(name, []):
		var c: Array = p["srgb"]
		out.append({"name": str(p["name"]), "colour": Color(float(c[0]), float(c[1]), float(c[2])),
				"share": float(p["share"])})
	return out


## A colour from a palette by its shares: u in 0..1 (a vehicle's own random number).
static func pick_colour(name: String, u: float) -> Color:
	var pal := palette(name)
	var acc := 0.0
	for p: Dictionary in pal:
		acc += float(p["share"])
		if u <= acc:
			return p["colour"]
	return pal[-1]["colour"] if not pal.is_empty() else Color.GRAY


static func class_share(cls: String) -> float:
	return float((manifest().get("class_shares", {}) as Dictionary).get(cls, 0.0))


static func variant_share(cls: String, variant: String) -> float:
	var trains: Dictionary = (manifest().get("train_shares", {}) as Dictionary).get(cls, {})
	if not trains.is_empty():
		return float(trains.get(variant, 0.0))
	return float(info(variant).get("share", 0.0))


## The binding point for a traffic system: a class and variant as parts to place (header).
static func vehicle_mesh(cls: String, variant: String) -> Dictionary:
	if not variants(cls).has(variant):
		return {}
	var spec: Array = []
	var trains: Dictionary = (manifest().get("trains", {}) as Dictionary).get(cls, {})
	if trains.has(variant):
		spec = trains[variant]
	else:
		spec = [{"id": variant}]
	var parts: Array = []
	var offset := Vector3.ZERO
	var prev := ""
	var front := 0.0
	var back := 0.0
	for p: Dictionary in spec:
		var id := str(p["id"])
		var pivot := Vector3.ZERO
		if p.has("hitch") and prev != "":
			var on_prev := point(prev, str(p["hitch"][0]))
			pivot = point(id, str(p["hitch"][1]))
			offset = offset + on_prev - pivot
		var aabb: Array = info(id).get("aabb", [[0, 0, 0], [0, 0, 0]])
		front = minf(front, offset.z + float(aabb[0][2]))
		back = maxf(back, offset.z + float(aabb[1][2]))
		parts.append({"id": id, "lods": [mesh(id, 0), mesh(id, 1), mesh(id, 2)], "halo": halo_mesh(id),
				"offset": offset, "pivot": pivot})
		prev = id
	var first := str(spec[0]["id"])
	var last := str(spec[-1]["id"])
	var lead := info(first)
	var dists := lod_distances(first)
	if last != first:
		dists = lod_distances(last)
	return {"parts": parts, "length": back - front, "lod_distances": dists,
			"palette": str(lead.get("palette", "car")),
			"palette2": str(info(last).get("palette2", lead.get("palette2", lead.get("palette", "car"))))}
