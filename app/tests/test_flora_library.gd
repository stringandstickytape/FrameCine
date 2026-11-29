extends SceneTree

## The flora library (scripts/env/flora/flora_library.gd; docs/environments/flora.md): every plant in
## environments/flora/flora.json loads; a tree is its impostor alone (no mesh LODs, no slots), every other plant has
## four mesh LODs; every mesh LOD has the manifest's triangles, its surfaces carry materials and
## its bounds are the manifest's; LODs get cheaper and further; every impostor and texture loads; species(kind)
## covers every plant; make_multimesh() draws the transforms with custom data and a culling box around them; the
## global uniforms exist; the folder keeps to the repository's budget (150 MB in all, no file over 50 MB). No main
## scene.
## godot --headless --xr-mode off --path app --script res://tests/test_flora_library.gd

const FloraLibrary := preload("res://scripts/env/flora/flora_library.gd")

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)


func _run() -> void:
	var m := FloraLibrary.manifest()
	check("the manifest loads", not m.is_empty())
	var all := FloraLibrary.ids()
	check("at least 40 plants", all.size() >= 40)
	var by_kind := 0
	for k in FloraLibrary.KINDS:
		by_kind += FloraLibrary.species(k).size()
	check("species(kind) covers every plant once", by_kind == all.size())
	check("species('') is every plant", FloraLibrary.species("").size() == all.size())
	for k in ["tree", "hedge", "scrub", "grass", "flower", "crop"]:
		check("there are plants of kind " + k, FloraLibrary.species(k).size() > 0)
	check("about a dozen trees", FloraLibrary.species("tree").size() >= 12)
	check("eight or more flowers", FloraLibrary.species("flower").size() >= 8)
	check("five crops", FloraLibrary.species("crop").size() >= 5)
	check("an unknown id is empty", FloraLibrary.info("no_such_plant").is_empty()
			and FloraLibrary.mesh("no_such_plant", 0) == null)
	for id in all:
		_check_plant(id)
	# A MultiMesh of three hedges with custom data, and one of oak impostors.
	var ts: Array[Transform3D] = [Transform3D(Basis(), Vector3(0, 0, 0)),
			Transform3D(Basis(Vector3.UP, 1.0).scaled(Vector3.ONE * 0.8), Vector3(30, 0, 5)),
			Transform3D(Basis(Vector3.UP, 2.0), Vector3(-20, 0, 40))]
	var custom := PackedColorArray([Color(0.1, 0.0, 0.0, 0.0), Color(0.5, 0.1, 0.02, 0.0), Color(0.9, -0.1, 0.0, 0.5)])
	var mmi := FloraLibrary.make_multimesh("hedge_hawthorn_a", 1, ts, custom)
	check("make_multimesh gives an instance", mmi != null and mmi.multimesh.instance_count == 3)
	if mmi != null:
		check("custom data is on", mmi.multimesh.use_custom_data)
		if DisplayServer.get_name() != "headless":
			check("custom data is kept", mmi.multimesh.get_instance_custom_data(1).is_equal_approx(custom[1]))
		var box := mmi.multimesh.custom_aabb
		check("the culling box holds every plant", box.has_point(Vector3(30, 1, 5)) and box.has_point(Vector3(-20, 1, 40))
				and box.has_point(Vector3(0, 1, 0)))
		mmi.free()
	var imp := FloraLibrary.make_multimesh("oak_a", FloraLibrary.lod_count("oak_a"), ts)
	check("an impostor MultiMesh", imp != null and imp.multimesh.mesh is QuadMesh)
	if imp != null:
		check("the impostors' culling box holds the crowns", imp.multimesh.custom_aabb.has_point(Vector3(30, 18, 5)))
		imp.free()
	# Globals and the world's setters.
	FloraLibrary.set_wind(Vector2(3, 4), 0.6, 0.5)
	FloraLibrary.set_season(1.25)
	FloraLibrary.set_wet(2.0)
	check("the global uniforms were made", FloraLibrary.globals_made)
	check("lod_for_distance walks the chain", FloraLibrary.lod_for_distance("hedge_hawthorn_a", 1.0) == 0
			and FloraLibrary.lod_for_distance("hedge_hawthorn_a", 30.0) == 3
			and FloraLibrary.lod_for_distance("hedge_hawthorn_a", 500.0) == 4
			and FloraLibrary.lod_for_distance("hedge_hawthorn_a", 5000.0) == 5)
	check("a tree is its impostor at any distance in its reach", FloraLibrary.lod_for_distance("oak_a", 1.0) == 0
			and FloraLibrary.lod_for_distance("oak_a", 500.0) == 0 and FloraLibrary.lod_for_distance("oak_a", 5000.0) == 1
			and FloraLibrary.mesh("oak_a", 0) is QuadMesh)
	var mem := FloraLibrary.memory()
	check("textures were loaded", int(mem["textures"]) > 40 and int(mem["texture_bytes"]) > 1000000)
	_check_budget()
	print("flora: %d plants, %d meshes, %d textures, %.1f MB of texture on the headset" % [all.size(),
			int(mem["meshes"]), int(mem["textures"]), float(mem["texture_bytes"]) / 1e6])
	if _failures == 0:
		print("test_flora_library: %d checks, all passed" % _checks)
	else:
		print("test_flora_library: %d checks, %d FAILED" % [_checks, _failures])
	quit(_failures)


func _check_plant(id: String) -> void:
	var rec := FloraLibrary.info(id)
	check(id + " has a kind", str(rec.get("kind", "")) in FloraLibrary.KINDS)
	check(id + " has an origin", (rec.get("origin", {}) as Dictionary).has("textures"))
	var size: Array = rec.get("size", [])
	check(id + " has a size", size.size() == 3 and float(size[1]) > 0.0)
	var lods: Array = rec.get("lods", [])
	if str(rec.get("kind", "")) == "tree":
		check(id + " is its impostor alone", lods.is_empty() and FloraLibrary.lod_count(id) == 0
				and (rec.get("slots", []) as Array).is_empty() and rec.get("impostor", null) is Dictionary)
	else:
		check(id + " has four LODs", lods.size() == 4 and FloraLibrary.lod_count(id) == 4)
	var last_tris := 1 << 30
	var last_far := 0.0
	for i in lods.size():
		var l: Dictionary = lods[i]
		var mesh := FloraLibrary.mesh(id, i)
		check("%s lod%d loads" % [id, i], mesh != null)
		if mesh == null:
			continue
		var tris := 0
		for s in mesh.get_surface_count():
			tris += (mesh as ArrayMesh).surface_get_array_index_len(s) / 3
			check("%s lod%d surface %d has a material" % [id, i, s], mesh.surface_get_material(s) is ShaderMaterial)
		check("%s lod%d: %d triangles as the manifest" % [id, i, tris], tris == int(l["triangles"]))
		check("%s lod%d is shared" % [id, i], FloraLibrary.mesh(id, i) == mesh)
		var box: Array = l["aabb"]
		var want := AABB(Vector3(box[0][0], box[0][1], box[0][2]),
				Vector3(box[1][0], box[1][1], box[1][2]) - Vector3(box[0][0], box[0][1], box[0][2]))
		var got := mesh.get_aabb()
		check("%s lod%d bounds as the manifest" % [id, i], got.position.distance_to(want.position) < 0.01
				and got.size.distance_to(want.size) < 0.01)
		# A patch's lower LODs draw fewer, larger cards (the library's own LOD scale): a little taller.
		check("%s lod%d within the plant's size" % [id, i], got.size.y <= float(size[1]) * 1.3 + 0.05)
		check("%s lod%d no dearer than the one before" % [id, i], tris <= last_tris)
		# A leafless LOD (the exporter closes its range) reaches no further; every other one does.
		if bool(l.get("leafless", false)):
			check("%s lod%d leafless is never chosen" % [id, i], is_equal_approx(float(l["max_distance"]), last_far))
		else:
			check("%s lod%d reaches further" % [id, i], float(l["max_distance"]) > last_far)
		last_tris = tris
		last_far = float(l["max_distance"])
	var d := FloraLibrary.lod_distances(id)
	var imp_rec: Variant = rec.get("impostor", null)
	if imp_rec is Dictionary:
		var imp := FloraLibrary.impostor(id)
		check(id + " impostor loads", not imp.is_empty() and imp["mesh"] is QuadMesh)
		var mat: ShaderMaterial = imp.get("material", null)
		check(id + " impostor has its atlas", mat != null and mat.get_shader_parameter("albedo_atlas") is Texture2D)
		check(id + " impostor has its normals", mat != null and mat.get_shader_parameter("normal_atlas") is Texture2D)
		check(id + " impostor is the last LOD", FloraLibrary.mesh(id, lods.size()) == imp["mesh"])
		check(id + " impostor size covers the plant", float(imp["size"]) >= float(size[1]) * 0.99)
		check(id + " impostor reaches past the meshes", d.size() == lods.size() + 1
				and (lods.is_empty() or d[lods.size()] > d[lods.size() - 1]))


func _check_budget() -> void:
	var total := 0
	var biggest := 0
	for sub in ["", "meshes", "textures", "impostors"]:
		var path := FloraLibrary.DIR.path_join(sub)
		var da := DirAccess.open(path)
		if da == null:
			continue
		for f in da.get_files():
			var n := FileAccess.get_file_as_bytes(path.path_join(f)).size()
			total += n
			biggest = maxi(biggest, n)
	print("flora folder: %.1f MB, biggest file %.1f MB" % [total / 1e6, biggest / 1e6])
	check("the folder is at most 150 MB", total <= 150 * 1000 * 1000)
	check("no file is over 50 MB", biggest <= 50 * 1000 * 1000)
