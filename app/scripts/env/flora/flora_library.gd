extends RefCounted

## The flora library (docs/environments/flora.md): British roadside plants from the owner's own plant library,
## exported by tools/flora/export_flora.py into res://environments/flora (flora.json, meshes/*.fmesh, textures/*.mtex,
## impostors/*.mtex). Read lazily, each mesh, texture and material made once and shared. Static; preload to use:
##   const FloraLibrary := preload("res://scripts/env/flora/flora_library.gd")
##
## Plants (ids such as "oak_a", "hedge_hawthorn_a", "verge_grass_a", "cow_parsley", "crop_ripe"):
##   FloraLibrary.ids()                       every id, in the manifest's order
##   FloraLibrary.species(kind)               ids of one kind: "tree", "shrub", "hedge", "scrub", "herb", "grass",
##                                            "flower", "crop", "litter" ("" = all)
##   FloraLibrary.info(id)                    the manifest record (a copy): name, kind, wind, size [x, y, z] metres,
##                                            base_y, slots, lods, impostor, season, origin, wet_ground; {} if unknown
##   FloraLibrary.lod_count(id)               mesh LODs (4); LOD index lod_count(id) means the impostor
##   FloraLibrary.mesh(id, lod)               ArrayMesh with its materials on its surfaces (null if unknown); the
##                                            plant's origin is its base on the ground, +Y up, metres, any yaw
##   FloraLibrary.triangles(id, lod)          triangles of a mesh LOD (2 for the impostor)
##   FloraLibrary.lod_distances(id)           PackedFloat32Array: the far end, metres, of each mesh LOD, then of the
##                                            impostor (trees and hedges: 3000; low plants give way to the ground)
##   FloraLibrary.lod_for_distance(id, d)     the LOD for a distance; lod_count(id) + 1 = beyond the impostor (cull)
##   FloraLibrary.impostor(id)                {mesh: QuadMesh, material: ShaderMaterial, size, center_y, mode, frames,
##                                            frame_pixels} or {} when the plant has none
##   FloraLibrary.make_multimesh(id, lod, transforms: Array[Transform3D], custom: PackedColorArray)
##                                            -> MultiMeshInstance3D drawing every transform with that LOD (lod =
##                                            lod_count(id): the impostor); custom may be empty or one Color a
##                                            transform. A transform's origin is the plant's base; scale it (uniform)
##                                            for size variety and turn it about +Y for variety
##   FloraLibrary.set_custom_aabb(mmi)        a MultiMeshInstance3D's culling box again from its transforms, after
##                                            changing them (make_multimesh() sets it)
##
## Per-instance data (the MultiMesh's custom data, INSTANCE_CUSTOM in both shaders; zeros are neutral):
##   r  random seed 0..1        wind phase, leaf drop and autumn colour salt
##   g  brightness offset       albedo times 1 + g (-0.3..0.3 looks natural)
##   b  season offset, years    this plant's year runs that much later (+-0.03: a week or so)
##   a  fade 0..1               dithered away (0 drawn, 1 gone): cross-fade two LODs over a band by drawing both
##
## The world, set once a frame (global shader uniforms, made here on first use):
##   FloraLibrary.set_wind(direction: Vector2 (world X, Z), strength 0..1, delta)   advances the sway clock too
##   FloraLibrary.set_season(year_phase)      0..1, 0 = 1 January (0.5 = early July); leaves come, turn and fall
##                                            from each species' own calendar (the library's phenology)
##   FloraLibrary.set_wet(amount)             0..1, darker and glossier after rain
## Lit by the scene's own lights and ambient (shaders/env_flora.gdshader, env_flora_impostor.gdshader): put the
## plants under the room's DirectionalLight3D and WorldEnvironment; there is no sun of their own.
##
##   FloraLibrary.memory()                    {meshes, textures, texture_bytes (on the headset: ASTC blocks)}
##   FloraLibrary.clear_cache()               forgets everything loaded (tests)

const DIR := "res://environments/flora"
const SHADER_PATH := "res://shaders/env_flora.gdshader"
const IMPOSTOR_SHADER_PATH := "res://shaders/env_flora_impostor.gdshader"
const KINDS: Array[String] = ["tree", "shrub", "hedge", "scrub", "herb", "grass", "flower", "crop", "litter"]
const MTEX_HEADER := 32
const FMESH_HEADER := 44
## Sway at full wind for a vertex of wind weight 1, as a share of the plant's height; and a card's flutter, metres.
const WIND_SWAY := {"tree": 0.012, "shrub": 0.03, "herb": 0.08, "grass": 0.1, "none": 0.0}
const WIND_FLUTTER := {"tree": 0.04, "shrub": 0.03, "herb": 0.02, "grass": 0.015, "none": 0.0}
## Global uniforms the shaders read: name -> [type, default].
const GLOBALS := {
	"flora_wind": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(1.0, 0.0, 0.0, 0.0)],
	"flora_season": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.5],
	"flora_wet": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
}

static var dir := DIR
static var _manifest := {}
static var _by_id := {}
static var _meshes := {}
static var _textures := {}
static var _texture_bytes := {}
static var _materials := {}
static var _impostors := {}
static var _shader: Shader
static var _shader_opaque: Shader
static var _impostor_shader: Shader
static var _wind_time := 0.0
## True once the global uniforms exist.
static var globals_made := false
static var _astc := -1


## The manifest (flora.json), read once; {} when it is missing or bad.
static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var path := dir.path_join("flora.json")
		var text := FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		if parsed is Dictionary:
			_manifest = parsed
			for s: Dictionary in _manifest.get("species", []):
				_by_id[str(s["id"])] = s
		else:
			push_warning("flora: %s is missing or not JSON" % path)
	return _manifest


static func ids() -> Array[String]:
	var out: Array[String] = []
	for s: Dictionary in manifest().get("species", []):
		out.append(str(s["id"]))
	return out


## The ids of one kind ("" = all), in the manifest's order.
static func species(kind := "") -> Array:
	var out: Array = []
	for s: Dictionary in manifest().get("species", []):
		if kind.is_empty() or str(s.get("kind", "")) == kind:
			out.append(str(s["id"]))
	return out


static func has(id: String) -> bool:
	manifest()
	return _by_id.has(id)


## The manifest record of a plant (a copy), {} when unknown.
static func info(id: String) -> Dictionary:
	manifest()
	return (_by_id.get(id, {}) as Dictionary).duplicate(true)


static func lod_count(id: String) -> int:
	manifest()
	return (_by_id.get(id, {}) as Dictionary).get("lods", []).size()


static func triangles(id: String, lod: int) -> int:
	var lods: Array = info(id).get("lods", [])
	if lod >= 0 and lod < lods.size():
		return int(lods[lod]["triangles"])
	return 2 if lod == lods.size() and not info(id).get("impostor", null) == null else 0


## The far end of each mesh LOD, then of the impostor (when there is one), metres.
static func lod_distances(id: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rec := info(id)
	for l: Dictionary in rec.get("lods", []):
		out.append(float(l["max_distance"]))
	var imp: Variant = rec.get("impostor", null)
	if imp is Dictionary:
		out.append(float(imp["max_distance"]))
	return out


## The LOD to draw at a distance: 0.. mesh LODs, lod_count(id) the impostor, lod_count(id) + 1 nothing.
static func lod_for_distance(id: String, distance: float) -> int:
	var d := lod_distances(id)
	for i in d.size():
		if distance <= d[i]:
			return i
	return d.size() if d.size() > lod_count(id) else lod_count(id) + 1


## A mesh LOD with its materials, shared (null when unknown or bad). lod == lod_count(id): the impostor's quad.
static func mesh(id: String, lod: int) -> Mesh:
	var rec: Dictionary = (_by_id.get(id, {}) as Dictionary) if has(id) else {}
	if rec.is_empty():
		return null
	var lods: Array = rec.get("lods", [])
	if lod == lods.size():
		var imp := impostor(id)
		return imp.get("mesh", null)
	if lod < 0 or lod >= lods.size():
		return null
	var key := "%s:%d" % [id, lod]
	if _meshes.has(key):
		return _meshes[key]
	var m := _read_fmesh(dir.path_join(str(lods[lod]["mesh"])))
	if m == null:
		return null
	for s in m.get_surface_count():
		var slot := int(m.surface_get_name(s))
		m.surface_set_material(s, material(id, slot))
	m.resource_name = key
	_meshes[key] = m
	return m


## The shared material of one of a plant's slots (bark, twigs, leaf, flower), null when unknown.
static func material(id: String, slot: int) -> ShaderMaterial:
	var key := "%s#%d" % [id, slot]
	if _materials.has(key):
		return _materials[key]
	var rec := info(id)
	var slots: Array = rec.get("slots", [])
	if slot < 0 or slot >= slots.size():
		return null
	_ensure_shaders()
	var sd: Dictionary = slots[slot]
	var mat := ShaderMaterial.new()
	var cut := bool(sd.get("cutout", true))
	mat.shader = _shader if cut else _shader_opaque
	var role := str(sd.get("role", "leaf"))
	mat.set_shader_parameter("role", 0 if role in ["bark", "twigs"] else (2 if role == "flower" else 1))
	if sd.has("texture"):
		var tex := _load_mtex(dir.path_join(str(sd["texture"])))
		mat.set_shader_parameter("albedo_tex", tex)
		mat.set_shader_parameter("use_texture", tex != null)
		if tex != null:
			mat.set_shader_parameter("texture_size", Vector2(tex.get_width(), tex.get_height()))
	else:
		mat.set_shader_parameter("use_texture", false)
		mat.set_shader_parameter("colour", Color.from_string(str(sd.get("colour", "#808080")), Color.GRAY))
	var wind := str(rec.get("wind", "none"))
	var height := float((rec.get("size", [1, 1, 1]) as Array)[1])
	var leafy := role in ["leaf", "flower", "twigs"]
	mat.set_shader_parameter("wind_sway", float(WIND_SWAY.get(wind, 0.0)) * height)
	mat.set_shader_parameter("wind_flutter", float(WIND_FLUTTER.get(wind, 0.0)) if leafy else 0.0)
	# Petals pass less light than leaves; white ones glowed at dusk with the leaves' translucency.
	mat.set_shader_parameter("translucency", 0.12 if role == "flower" else 0.3)
	if sd.has("dead_tint"):
		mat.set_shader_parameter("dead_tint", _rgb(str(sd["dead_tint"])))
	_season_params(mat, rec, role == "leaf")
	mat.resource_name = key
	_materials[key] = mat
	return mat


## The plant's impostor: {mesh, material, size, center_y, mode, frames, frame_pixels}, {} when it has none.
static func impostor(id: String) -> Dictionary:
	if _impostors.has(id):
		return _impostors[id]
	var rec := info(id)
	var imp: Variant = rec.get("impostor", null)
	if not imp is Dictionary:
		return {}
	_ensure_shaders()
	var d: Dictionary = imp
	var size := float(d["size"])
	var cy := float(d["center_y"])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	# The quad turns to the eye about the plant's centre: its culling box is the whole capture square's sphere.
	var r := size * 0.75
	quad.custom_aabb = AABB(Vector3(-r, cy - r, -r), Vector3(2.0 * r, 2.0 * r, 2.0 * r))
	var mat := ShaderMaterial.new()
	mat.shader = _impostor_shader
	var albedo := _load_mtex(dir.path_join(str(d["albedo"])))
	mat.set_shader_parameter("albedo_atlas", albedo)
	if d.has("normal"):
		mat.set_shader_parameter("normal_atlas", _load_mtex(dir.path_join(str(d["normal"]))))
	mat.set_shader_parameter("use_normal", d.has("normal"))
	mat.set_shader_parameter("mode", 0 if str(d.get("mode", "hemi_octa")) == "hemi_octa" else 1)
	mat.set_shader_parameter("frames", float(d.get("frames", 5)))
	mat.set_shader_parameter("capture_size", size)
	mat.set_shader_parameter("center_y", cy)
	mat.set_shader_parameter("atlas_pixels", float(albedo.get_width()) if albedo != null else 1024.0)
	var wind := str(rec.get("wind", "none"))
	mat.set_shader_parameter("wind_sway", float(WIND_SWAY.get(wind, 0.0)) * float((rec["size"] as Array)[1]) * 0.5)
	_season_params(mat, rec, true)
	mat.resource_name = "%s#impostor" % id
	quad.material = mat
	var out := {"mesh": quad, "material": mat, "size": size, "center_y": cy, "mode": str(d.get("mode", "")),
			"frames": int(d.get("frames", 5)), "frame_pixels": int(d.get("frame_pixels", 128))}
	_impostors[id] = out
	return out


## Every transform drawn with one LOD of a plant (lod = lod_count(id): the impostor) as one MultiMeshInstance3D.
## custom: one Color a transform (INSTANCE_CUSTOM; see the header), or empty for neutral. null when unknown.
static func make_multimesh(id: String, lod: int, transforms: Array[Transform3D],
		custom := PackedColorArray()) -> MultiMeshInstance3D:
	var m := mesh(id, lod)
	if m == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, custom[i] if i < custom.size() else Color(0, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "%s_lod%d" % [id, lod]
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm.custom_aabb = _box(_local_box(m), transforms)
	return mmi


## The MultiMesh's culling box from its transforms and the plant's size (an impostor quad's own box is too small).
static func set_custom_aabb(mmi: MultiMeshInstance3D) -> void:
	var mm := mmi.multimesh
	if mm == null or mm.mesh == null or mm.instance_count == 0:
		return
	var ts: Array[Transform3D] = []
	for i in mm.instance_count:
		ts.append(mm.get_instance_transform(i))
	mm.custom_aabb = _box(_local_box(mm.mesh), ts)


## A mesh's box; an impostor quad's is its custom box (the turned quad's reach), not the flat quad's.
static func _local_box(m: Mesh) -> AABB:
	if m is PrimitiveMesh and (m as PrimitiveMesh).custom_aabb.has_volume():
		return (m as PrimitiveMesh).custom_aabb
	return m.get_aabb()


static func _box(local: AABB, transforms: Array[Transform3D]) -> AABB:
	var box := AABB()
	for i in transforms.size():
		var b := transforms[i] * local
		box = b if i == 0 else box.merge(b)
	return box


## Wind for every plant: direction in world X, Z (normalised here), strength 0..1, the frame's delta (seconds).
static func set_wind(direction: Vector2, strength: float, delta: float) -> void:
	_ensure_globals()
	_wind_time = fmod(_wind_time + delta, 3600.0)
	var d := direction.normalized() if direction.length() > 0.0001 else Vector2(1, 0)
	RenderingServer.global_shader_parameter_set("flora_wind", Vector4(d.x, d.y, clampf(strength, 0.0, 1.0),
			_wind_time))


## The time of year, 0..1 from 1 January.
static func set_season(year_phase: float) -> void:
	_ensure_globals()
	RenderingServer.global_shader_parameter_set("flora_season", fposmod(year_phase, 1.0))


static func set_wet(amount: float) -> void:
	_ensure_globals()
	RenderingServer.global_shader_parameter_set("flora_wet", clampf(amount, 0.0, 1.0))


static func memory() -> Dictionary:
	var bytes := 0
	for p: String in _texture_bytes:
		bytes += int(_texture_bytes[p])
	return {"meshes": _meshes.size(), "textures": _textures.size(), "texture_bytes": bytes}


static func clear_cache() -> void:
	_manifest = {}
	_by_id.clear()
	_meshes.clear()
	_textures.clear()
	_texture_bytes.clear()
	_materials.clear()
	_impostors.clear()


# --- inside -----------------------------------------------------------------------------------------------------------

## The shaders read global uniforms: made once a run, before the shaders are loaded, unless the project declares them
## (project.godot [shader_globals]). Outside the editor the engine cannot list the ones it has.
static func _ensure_globals() -> void:
	if globals_made:
		return
	for name: String in GLOBALS:
		if not ProjectSettings.has_setting("shader_globals/" + name):
			RenderingServer.global_shader_parameter_add(name, GLOBALS[name][0], GLOBALS[name][1])
	globals_made = true


static func _ensure_shaders() -> void:
	if _shader != null:
		return
	_ensure_globals()
	_shader = load(SHADER_PATH)
	_shader_opaque = Shader.new()
	_shader_opaque.code = _shader.code.replace("render_mode cull_disabled,", "render_mode cull_back,").replace(
			"//#define FLORA_OPAQUE", "#define FLORA_OPAQUE")
	_impostor_shader = load(IMPOSTOR_SHADER_PATH)


static func _season_params(mat: ShaderMaterial, rec: Dictionary, leafy: bool) -> void:
	var s: Variant = rec.get("season", null)
	var deciduous := s is Dictionary and str((s as Dictionary).get("habit", "")) == "deciduous" \
			and (s as Dictionary).has("bud_burst")
	mat.set_shader_parameter("seasonal", leafy and deciduous)
	if not deciduous:
		return
	var sd: Dictionary = s
	mat.set_shader_parameter("season_times", Vector4(float(sd["bud_burst"]), float(sd["full_leaf"]),
			float(sd["autumn_start"]), float(sd["leaf_fall_start"])))
	mat.set_shader_parameter("season_bare", float(sd["bare"]))
	mat.set_shader_parameter("season_jitter", float(sd.get("jitter_days", 0)) * 2.0 / 365.0)
	mat.set_shader_parameter("spring_tint", _rgb(str(sd.get("spring_tint", "#97ae4f"))))
	var ramp: Array = sd.get("autumn_ramp", [])
	if ramp.size() >= 3:
		mat.set_shader_parameter("autumn_c0", _rgb(str(ramp[0][1])))
		mat.set_shader_parameter("autumn_c1", _rgb(str(ramp[1][1])))
		mat.set_shader_parameter("autumn_c2", _rgb(str(ramp[2][1])))
		mat.set_shader_parameter("autumn_t1", float(ramp[1][0]))


## A colour as the Vector3 a vec3 uniform wants (a Color is reset when a material's properties are listed).
static func _rgb(hex: String) -> Vector3:
	var c := Color.from_string(hex, Color.GRAY)
	return Vector3(c.r, c.g, c.b)


## A .fmesh (tools/flora/export_flora.py) as an ArrayMesh, each surface named by its slot index. null if bad.
static func _read_fmesh(path: String) -> ArrayMesh:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < FMESH_HEADER or bytes.slice(0, 4).get_string_from_ascii() != "FMSH" or bytes.decode_u32(4) != 1:
		push_warning("flora: %s is not a flora mesh" % path)
		return null
	var count := bytes.decode_u32(8)
	var raw_size := bytes.decode_u32(12)
	var packed := bytes.decode_u32(16)
	if bytes.size() != FMESH_HEADER + packed:
		push_warning("flora: %s is cut short" % path)
		return null
	var data := bytes.slice(FMESH_HEADER).decompress(raw_size, FileAccess.COMPRESSION_DEFLATE)
	if data.size() != raw_size:
		push_warning("flora: %s does not unpack" % path)
		return null
	var m := ArrayMesh.new()
	var at := 0
	var flags := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	for i in count:
		var slot := data.decode_u32(at)
		var vc := data.decode_u32(at + 4)
		var ic := data.decode_u32(at + 8)
		at += 12
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = data.slice(at, at + vc * 12).to_vector3_array()
		at += vc * 12
		arrays[Mesh.ARRAY_NORMAL] = data.slice(at, at + vc * 12).to_vector3_array()
		at += vc * 12
		arrays[Mesh.ARRAY_TEX_UV] = data.slice(at, at + vc * 8).to_vector2_array()
		at += vc * 8
		arrays[Mesh.ARRAY_CUSTOM0] = data.slice(at, at + vc * 4)
		at += vc * 4
		arrays[Mesh.ARRAY_INDEX] = data.slice(at, at + ic * 4).to_int32_array()
		at += ic * 4
		if vc == 0 or ic == 0:
			continue
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		m.surface_set_name(m.get_surface_count() - 1, str(slot))
	return m


## A .mtex (ASTC 4 x 4 or 8 x 8 with every mip level) as a texture, cached by path; null if bad. A GPU without ASTC
## (a PC) gets the blocks decompressed by the engine.
static func _load_mtex(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < MTEX_HEADER or bytes.slice(0, 4).get_string_from_ascii() != "MTEX" or bytes.decode_u32(4) != 1:
		push_warning("flora: %s is not a texture" % path)
		return null
	var block := bytes.decode_u32(8) & 0xFFFF
	var w := bytes.decode_u32(12)
	var h := bytes.decode_u32(16)
	var size := bytes.decode_u32(28)
	var fmt := Image.FORMAT_ASTC_4x4 if block == 4 else Image.FORMAT_ASTC_8x8
	if (block != 4 and block != 8) or bytes.size() != MTEX_HEADER + size or size != _astc_size(w, h, block):
		push_warning("flora: %s has a bad size" % path)
		return null
	var img: Image
	if _gpu_has_astc(block):
		img = Image.create_from_data(w, h, true, fmt, bytes.slice(MTEX_HEADER))
	else:
		# A PC: the engine's decompressor stops at a mip level of odd size (an impostor's 1280 halves to 5, 2, 1),
		# so the top level is decompressed and the mipmaps made again.
		var top := ceili(float(w) / block) * ceili(float(h) / block) * 16
		img = Image.create_from_data(w, h, false, fmt, bytes.slice(MTEX_HEADER, MTEX_HEADER + top))
		img.decompress()
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	# What it takes on the headset (its ASTC blocks), for env_checks.gd measure(), as the material library's maps.
	tex.set_meta("frame_bytes", size)
	_textures[path] = tex
	_texture_bytes[path] = size
	return tex


static func _astc_size(w: int, h: int, block: int) -> int:
	var total := 0
	while true:
		total += ceili(float(w) / block) * ceili(float(h) / block) * 16
		if w == 1 and h == 1:
			break
		w = maxi(1, w >> 1)
		h = maxi(1, h >> 1)
	return total


## Whether the GPU samples ASTC of this block size, sRGB and linear (asked once).
static func _gpu_has_astc(block: int) -> bool:
	if _astc == -1:
		var rd := RenderingServer.get_rendering_device()
		var usage := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
		_astc = 0
		if rd == null:
			_astc = 3
		else:
			if rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK, usage) 					and rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_SRGB_BLOCK, usage):
				_astc |= 1
			if rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_8x8_UNORM_BLOCK, usage) 					and rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_8x8_SRGB_BLOCK, usage):
				_astc |= 2
	return (_astc & (1 if block == 4 else 2)) != 0
