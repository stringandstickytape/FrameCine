extends SceneTree

## The traffic fleet (scripts/env/vehicles/vehicle_library.gd; docs/environments/vehicles.md): every vehicle and
## level of detail loads from its glb; triangle counts are within budget and as the manifest says; the meshes' sizes
## match the manifest's and are plausible for their kind; the surface codes a shader needs are in the vertices (body,
## glass, lamps, plates, wheels); the wheels' axles are where the manifest puts them; every class and variant gives
## parts through vehicle_mesh(), a trailer's pivot on its tractor's fifth wheel; pack_custom() round-trips.
## godot --headless --xr-mode off --path app --script res://tests/test_vehicle_library.gd

const Lib := preload("res://scripts/env/vehicles/vehicle_library.gd")

## Triangle budgets by level (the brief: about 6,000 to 10,000 nearest, about 1,500 middle, under 300 far; a
## trailer's or coach's long pleated or corrugated sides are allowed a little more at the nearest).
const BUDGET := [12500, 2500, 300]
const BUDGET_NEAR_MIN := 4000

## Plausible sizes (m) by class: [min, max] of width (mirrors included), height, length.
const SIZES := {
	"car": [[1.6, 2.3], [1.3, 1.95], [3.5, 5.2]],
	"van": [[1.7, 2.6], [1.6, 2.7], [4.0, 6.5]],
	"rigid": [[2.3, 3.15], [2.6, 4.1], [7.0, 11.0]],
	"artic": [[2.3, 3.15], [2.5, 4.1], [5.5, 14.2]],
	"coach": [[2.4, 3.0], [3.3, 4.0], [11.5, 13.8]],
	"towing": [[2.0, 2.6], [2.2, 2.8], [5.5, 7.5]],
}

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAILED: ", what)


func _triangles(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		n += idx.size() / 3 if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func _codes(m: Mesh) -> Dictionary:
	var out := {}
	var arr := m.surface_get_arrays(0)
	var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	for v in uv2:
		out[roundi(v.x)] = int(out.get(roundi(v.x), 0)) + 1
	return out


func _run() -> void:
	var man := Lib.manifest()
	check("the manifest loads", not man.is_empty())
	check("six classes", Lib.classes().size() == 6)
	var ids := Lib.ids()
	check("nineteen models", ids.size() == 19)
	for id in ids:
		var info := Lib.info(id)
		var cls := str(info.get("class", ""))
		var lods: Array = info.get("lods", [])
		check("%s: three levels in the manifest" % id, lods.size() == 3)
		for lod in 3:
			var m := Lib.mesh(id, lod)
			check("%s lod%d loads" % [id, lod], m != null)
			if m == null:
				continue
			var tris := _triangles(m)
			check("%s lod%d: %d triangles within %d" % [id, lod, tris, BUDGET[lod]], tris <= BUDGET[lod])
			check("%s lod%d: triangles as the manifest (%d, %d)" % [id, lod, tris, int(lods[lod]["triangles"])],
					absi(tris - int(lods[lod]["triangles"])) <= 2)
			if lod == 0:
				check("%s lod0: at least %d triangles" % [id, BUDGET_NEAR_MIN], tris >= BUDGET_NEAR_MIN)
			check("%s lod%d: has vertex colours and UV2" % [id, lod],
					m.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR != 0
					and m.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0)
		var m0 := Lib.mesh(id, 0)
		if m0 == null:
			continue
		# Sizes: the mesh's bounds as the manifest's, and plausible for the class.
		var box := m0.get_aabb()
		var sz := Lib.size(id)
		check("%s: mesh size %s as the manifest %s" % [id, box.size, sz], (box.size - sz).length() < 0.06)
		var r: Array = SIZES.get(cls, [[0, 99], [0, 99], [0, 99]])
		for a in 3:
			check("%s: size %s plausible on axis %d" % [id, sz, a],
					sz[a] >= float(r[a][0]) and sz[a] <= float(r[a][1]))
		check("%s: stands on the ground" % id, absf(box.position.y) < 0.03)
		check("%s: centred across" % id, absf(box.position.x + box.size.x * 0.5) < 0.05)
		check("%s: centred along" % id, absf(box.position.z + box.size.z * 0.5) < 0.2)
		# Markers.
		var codes := _codes(m0)
		var front := cls != "towing" and not id.begins_with("trailer")
		check("%s: body-colour surfaces" % id, codes.has(1) or codes.has(2))
		check("%s: wheels" % id, codes.has(12))
		check("%s: tail, brake and both indicators" % id, codes.has(5) and codes.has(6) and codes.has(7)
				and codes.has(8))
		check("%s: a plate or reflectors" % id, codes.has(10))
		if front:
			check("%s: head lamps" % id, codes.has(4))
			check("%s: glass" % id, codes.has(3))
		# Wheels where the manifest says, and spun about them: wheel vertices within the radius of an axle.
		var wl := Lib.wheels(id)
		check("%s: wheels on both sides" % id, wl.size() >= 2 and wl.size() % 2 == 0)
		var arr := m0.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		var off_axle := 0
		var n_wheel := 0
		for i in verts.size():
			if roundi(uv2[i].x) != 12:
				continue
			n_wheel += 1
			var d := Vector2(verts[i].z - uv[i].x, verts[i].y - uv[i].y).length()
			if d > uv[i].y + 0.02:
				off_axle += 1
		check("%s: every wheel vertex within its axle's radius" % id, n_wheel > 0 and off_axle == 0)
		for w: Dictionary in wl:
			var ax: Vector2 = w["axle"]
			check("%s: axle at rolling radius" % id, absf(ax.y - float(w["radius"])) < 0.02)
		# The glow quads: four corners a lamp.
		var hm := Lib.halo_mesh(id)
		check("%s: glow mesh" % id, hm != null)
		if hm != null:
			var hv: PackedVector3Array = hm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			check("%s: a glow quad a lamp" % id, hv.size() == int(info.get("halo_count", -1)) * 4)
		check("%s: LOD distances rise" % id, Lib.lod_distances(id).size() == 3
				and Lib.lod_distances(id)[0] < Lib.lod_distances(id)[1])
	# Classes, variants, trains.
	for cls in Lib.classes():
		check("%s: has variants" % cls, not Lib.variants(cls).is_empty())
		check("%s: has a share" % cls, Lib.class_share(cls) > 0.0)
		for v in Lib.variants(cls):
			var vm := Lib.vehicle_mesh(cls, v)
			check("%s/%s: parts" % [cls, v], not vm.is_empty() and not (vm["parts"] as Array).is_empty())
			if vm.is_empty():
				continue
			check("%s/%s: a share" % [cls, v], Lib.variant_share(cls, v) > 0.0)
			check("%s/%s: palette %s" % [cls, v, vm["palette"]], not Lib.palette(str(vm["palette"])).is_empty())
			for p: Dictionary in vm["parts"]:
				check("%s/%s: %s meshes" % [cls, v, p["id"]], p["lods"][0] != null and p["lods"][2] != null)
			var parts: Array = vm["parts"]
			if parts.size() == 2:
				var a: Dictionary = parts[0]
				var b: Dictionary = parts[1]
				var hitch: Array = ((Lib.manifest()["trains"] as Dictionary)[cls] as Dictionary)[v][1]["hitch"]
				var on_a := Lib.point(str(a["id"]), str(hitch[0])) + (a["offset"] as Vector3)
				var at_b := (b["offset"] as Vector3) + (b["pivot"] as Vector3)
				check("%s/%s: the trailer's pivot on the coupling" % [cls, v], on_a.distance_to(at_b) < 0.001)
				check("%s/%s: the trailer behind" % [cls, v], (b["offset"] as Vector3).z > 2.0)
				check("%s/%s: the coupling at a sensible height" % [cls, v], on_a.y > 0.3 and on_a.y < 1.4)
	check("an unknown variant gives nothing", Lib.vehicle_mesh("car", "nothing").is_empty())
	# Palettes add up; the car palette is mostly the greys, black, white, silver and blue.
	for name: String in (man.get("palettes", {}) as Dictionary).keys():
		var sum := 0.0
		for p: Dictionary in Lib.palette(name):
			sum += float(p["share"])
		check("palette %s sums to 1" % name, absf(sum - 1.0) < 0.01)
	var plain := 0.0
	for p: Dictionary in Lib.palette("car"):
		if str(p["name"]) in ["grey", "gunmetal", "light_grey", "black", "white", "pearl", "silver", "navy", "blue"]:
			plain += float(p["share"])
	check("cars mostly grey, black, white, silver, blue", plain > 0.8)
	check("pick_colour by share: the first colour first",
			Lib.pick_colour("car", 0.0) == Lib.palette("car")[0]["colour"])
	# pack_custom: the numbers the shader unpacks.
	var c := Lib.pack_custom(Color(12.0 / 255.0, 200.0 / 255.0, 1.0), Lib.LAMP_LIGHTS | Lib.LAMP_LEFT, 1234.5,
			Color(1.0, 0.0, 0.0), 0.25)
	var pc := int(c.r - 1.0 + 0.5)
	check("body colour packs", (pc >> 16) & 255 == 12 and (pc >> 8) & 255 == 200 and pc & 255 == 255)
	var py := int(c.g + 0.5)
	check("lamp bits pack", py & 63 == Lib.LAMP_LIGHTS | Lib.LAMP_LEFT)
	check("second colour packs", (py >> 6) == (31 << 11))
	check("distance and phase", is_equal_approx(c.b, 1234.5) and is_equal_approx(c.a, 0.25))
	check("custom_vec4 keeps the numbers", Lib.custom_vec4(c) == Vector4(c.r, c.g, c.b, c.a))
	var mm := Lib.make_multimesh("hatch_family", 1, [Transform3D.IDENTITY, Transform3D(Basis(), Vector3(0, 0, -8))]
			as Array[Transform3D], PackedColorArray([c, c]))
	check("a multimesh of two", mm.instance_count == 2 and mm.use_custom_data
			and mm.mesh == Lib.mesh("hatch_family", 1))
	check("the material", Lib.material() != null and Lib.material().shader != null)
	check("the glow material", Lib.halo_material() != null and Lib.halo_material().shader != null)
	if _failures == 0:
		print("test_vehicle_library: %d checks, all passed" % _checks)
	else:
		print("test_vehicle_library: %d checks, %d FAILED" % [_checks, _failures])
	quit(_failures)
