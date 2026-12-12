extends RefCounted
## Small carved owls, in two batches so the heads can turn independently.
const MeshBuilder := preload("res://scripts/env/room_mesh.gd")
const Shapes := preload("res://scripts/env/systems/kit/shapes.gd")


static func _round(b: MeshBuilder, pos: Vector3, size: Vector3, paint: String, sides := 8, tilt := 0.0) -> void:
	b.colour = Color(paint).srgb_to_linear()
	Shapes.lathe(b, [Vector2(0, -1), Vector2(0.79, -0.68), Vector2(1, 0),
			Vector2(0.79, 0.68), Vector2(0, 1)], pos, sides,
			Basis(Vector3.BACK, tilt) * Basis.from_scale(size))


static func make(head: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b.surface(mat)
	if head:
		_round(b, Vector3.ZERO, Vector3(0.19, 0.17, 0.16), "95694f", 12)
		for side: float in [-1.0, 1.0]:
			b.colour = Color("694534").srgb_to_linear()
			Shapes.lathe(b, [Vector2(0.067, 0), Vector2(0, 0.17)], Vector3(side * 0.11, 0.075, 0.0),
					7, Basis(Vector3.BACK, -side * 0.46))
			_round(b, Vector3(side * 0.076, -0.012, -0.122), Vector3(0.092, 0.1, 0.045), "edcb90")
			_round(b, Vector3(side * 0.076, 0, -0.155), Vector3(0.05, 0.053, 0.018), "30211d")
			_round(b, Vector3(side * 0.076 - 0.012, 0.013, -0.172), Vector3.ONE * 0.011, "fff3c7", 5)
		b.colour = Color("d49446").srgb_to_linear()
		Shapes.lathe(b, [Vector2(0, -0.07), Vector2(0.037, 0), Vector2(0, 0.02)], Vector3(0, -0.02, -0.17), 5)
	else:
		_round(b, Vector3(0, 0.30, 0), Vector3(0.184, 0.30, 0.15), "88624f", 10)
		_round(b, Vector3(0, 0.29, -0.09), Vector3(0.145, 0.21, 0.075), "ddb487")
		for side: float in [-1.0, 1.0]:
			_round(b, Vector3(side * 0.16, 0.32, 0), Vector3(0.056, 0.19, 0.126), "594034", 8, side * 0.12)
			_round(b, Vector3(side * 0.085, 0.025, -0.10), Vector3(0.057, 0.034, 0.093), "bc8248", 6)
		_round(b, Vector3(0, 0.50, 0), Vector3(0.17, 0.08, 0.16), "42716e", 10)
		_round(b, Vector3(-0.1, 0.42, -0.14), Vector3(0.046, 0.13, 0.027), "42716e", 6, -0.3)
	# Bake a soft overhead key and a little light from the screen into each carving.
	b.shade(func(_pos: Vector3, n: Vector3) -> float:
		return 0.34 + 0.6 * maxf(0.0, n.dot(Vector3(-0.36, 0.72, -0.59))) + 0.18 * maxf(n.z, 0.0))
	return b.commit(false)
