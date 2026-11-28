extends RefCounted

## A mesh being built as plain arrays (docs/environments/roadway.md): what the chunk builder writes into on a worker
## thread and the main thread turns into a surface (commit()). Every vertex has a position, a normal, a colour, UV,
## UV2 and CUSTOM0 (four floats). What they mean is the shader's: for the roadway's structure shader COLOR is the
## albedo, UV2.x the material kind (KIND_*), UV2.y how glossy, CUSTOM0.rgb the street lamps' light baked there.
##
##   tri(a, b, c), quad(a, b, c, d)                      with the current colour, kind, gloss and uv
##   box(xf, size), prism(xf, points, height), cyl(xf, r_bottom, r_top, height, segments, caps)
##   append(other, xf)                                   another kit's triangles placed by xf (a model, instanced)
##   light: Callable(Vector3 local) -> Color             the lamps' light at a vertex, or none
##   count() -> int, is_empty() -> bool, commit(mesh, material) -> void, arrays() -> Array

const KIND_MATTE := 0.0
const KIND_METAL := 1.0
const KIND_RETRO := 2.0
const KIND_LAMP := 3.0
const KIND_BEACON := 4.0
const KIND_WINDOW := 5.0
const KIND_WATER := 6.0
const KIND_GRASS := 7.0
const KIND_PAINT := 8.0
const KIND_SIGN_BACK := 9.0

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var custom := PackedFloat32Array()
var indices := PackedInt32Array()
## The current attributes for what is added next.
var color := Color(0.5, 0.5, 0.5)
var kind := KIND_MATTE
var gloss := 0.0
var uv := Vector2.ZERO
var extra := Color(0, 0, 0, 0)
var light := Callable()
## Smooth: shared vertices along a strip (land, road) are written by their own code; the shapes here are faceted.


func count() -> int:
	return verts.size()


func is_empty() -> bool:
	return indices.is_empty()


## One vertex with the current attributes (and the lamps' light where it stands); returns its index.
func vertex(p: Vector3, nrm: Vector3, p_uv := Vector2.INF) -> int:
	verts.append(p)
	normals.append(nrm)
	colors.append(color)
	uvs.append(uv if p_uv == Vector2.INF else p_uv)
	uv2s.append(Vector2(kind, gloss))
	var c := extra
	if light.is_valid():
		var l: Color = light.call(p)
		c = Color(l.r, l.g, l.b, extra.a)
	custom.append(c.r)
	custom.append(c.g)
	custom.append(c.b)
	custom.append(c.a)
	return verts.size() - 1


func tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	nrm = nrm.normalized() if nrm.length_squared() > 1e-12 else Vector3.UP
	var i := vertex(a, nrm)
	vertex(b, nrm)
	vertex(c, nrm)
	indices.append(i)
	indices.append(i + 1)
	indices.append(i + 2)


## A quad a b c d, wound so that its front is towards (b - a) x (d - a).
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var nrm := (b - a).cross(d - a)
	nrm = nrm.normalized() if nrm.length_squared() > 1e-12 else Vector3.UP
	var i := vertex(a, nrm)
	vertex(b, nrm)
	vertex(c, nrm)
	vertex(d, nrm)
	indices.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


## A box of `size` centred on xf's origin (xf may turn and stretch it). bottom: draw its bottom face too.
func box(xf: Transform3D, size: Vector3, bottom := false) -> void:
	var h := size * 0.5
	var p := [
		xf * Vector3(-h.x, -h.y, -h.z), xf * Vector3(h.x, -h.y, -h.z), xf * Vector3(h.x, -h.y, h.z),
		xf * Vector3(-h.x, -h.y, h.z), xf * Vector3(-h.x, h.y, -h.z), xf * Vector3(h.x, h.y, -h.z),
		xf * Vector3(h.x, h.y, h.z), xf * Vector3(-h.x, h.y, h.z),
	]
	quad(p[4], p[7], p[6], p[5])   # top
	quad(p[3], p[2], p[6], p[7])   # +z
	quad(p[1], p[0], p[4], p[5])   # -z
	quad(p[2], p[1], p[5], p[6])   # +x
	quad(p[0], p[3], p[7], p[4])   # -x
	if bottom:
		quad(p[0], p[1], p[2], p[3])


## A prism: the outline `points` (Vector2 in xf's x-z plane, counter-clockwise seen from above) raised `height`.
func prism(xf: Transform3D, points: PackedVector2Array, height: float, top := true) -> void:
	var m := points.size()
	for i in m:
		var a := points[i]
		var b := points[(i + 1) % m]
		quad(xf * Vector3(a.x, 0.0, a.y), xf * Vector3(b.x, 0.0, b.y), xf * Vector3(b.x, height, b.y),
				xf * Vector3(a.x, height, a.y))
	if top:
		for i in range(1, m - 1):
			tri(xf * Vector3(points[0].x, height, points[0].y), xf * Vector3(points[i + 1].x, height, points[i + 1].y),
					xf * Vector3(points[i].x, height, points[i].y))


## A cylinder or cone along xf's y from 0 to height, smooth-sided.
func cyl(xf: Transform3D, r0: float, r1: float, height: float, segments := 8, caps := true) -> void:
	var base := verts.size()
	var slope := (r0 - r1) / maxf(height, 0.001)
	for i in segments + 1:
		var a := TAU * i / segments
		var dir := Vector3(cos(a), 0.0, sin(a))
		var nrm := (xf.basis * (dir + Vector3(0.0, slope, 0.0))).normalized()
		vertex(xf * (dir * r0), nrm)
		vertex(xf * (dir * r1 + Vector3(0.0, height, 0.0)), nrm)
	for i in segments:
		var k := base + i * 2
		indices.append_array([k, k + 3, k + 2, k, k + 1, k + 3])
	if caps and r1 > 0.001:
		var top := xf * Vector3(0.0, height, 0.0)
		for i in segments:
			var a0 := TAU * i / segments
			var a1 := TAU * (i + 1) / segments
			tri(top, xf * Vector3(cos(a1) * r1, height, sin(a1) * r1), xf * Vector3(cos(a0) * r1, height, sin(a0) * r1))


## Indices written by the caller's own code (a strip, a grid), counter-clockwise about the face's normal.
func idx3(a: int, b: int, c: int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)


func idx4(a: int, b: int, c: int, d: int) -> void:
	indices.append_array([a, b, c, a, c, d])


func add_indices(more: PackedInt32Array) -> void:
	indices.append_array(more)


## Another kit's triangles placed by xf, with their own attributes (a model built once and placed many times).
## tint: multiplies their colour; the lamps' light is worked out here, where they stand.
func append(other: RefCounted, xf: Transform3D, tint := Color(1, 1, 1, 1)) -> void:
	var base := verts.size()
	var o_verts: PackedVector3Array = other.get("verts")
	var o_norms: PackedVector3Array = other.get("normals")
	var o_cols: PackedColorArray = other.get("colors")
	var o_uvs: PackedVector2Array = other.get("uvs")
	var o_uv2: PackedVector2Array = other.get("uv2s")
	var o_cus: PackedFloat32Array = other.get("custom")
	var nb := xf.basis.inverse().transposed()
	for i in o_verts.size():
		var p := xf * o_verts[i]
		verts.append(p)
		normals.append((nb * o_norms[i]).normalized())
		colors.append(o_cols[i] * tint)
		uvs.append(o_uvs[i])
		uv2s.append(o_uv2[i])
		if light.is_valid():
			var l: Color = light.call(p)
			custom.append_array([l.r, l.g, l.b, o_cus[i * 4 + 3]])
		else:
			custom.append_array([o_cus[i * 4], o_cus[i * 4 + 1], o_cus[i * 4 + 2], o_cus[i * 4 + 3]])
	for idx: int in other.get("indices"):
		indices.append(base + idx)


func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_COLOR] = colors
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_CUSTOM0] = custom
	# Everything here is wound counter-clockwise about its normal; Godot's front faces are clockwise.
	var flipped := indices.duplicate()
	for t in range(0, flipped.size(), 3):
		flipped[t + 1] = indices[t + 2]
		flipped[t + 2] = indices[t + 1]
	a[Mesh.ARRAY_INDEX] = flipped
	return a


const FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT


## Adds the triangles to `mesh` as one surface with `material` (main thread).
func commit(mesh: ArrayMesh, material: Material) -> void:
	if is_empty():
		return
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays(), [], {}, FORMAT)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
