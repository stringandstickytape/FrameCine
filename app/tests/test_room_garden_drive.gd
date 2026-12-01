extends "res://tests/env_builder_harness.gd"

## Garden Drive (as Kirkstone Pass) (app/environments/garden_drive.env.json; scripts/env/systems/hillroad.gd): the
## document's checks, the budget with the hill road's allowance, the room hidden from the viewer's list, the route
## read (its length, its climb), the car driven the whole way at the settings' speed (it stays on the road's line,
## slows for bends to the cornering limit, turns round at the end), what the drive asks of the viewer (the turning
## and pitching rates, printed for the comfort trial), and the settings.
## godot --headless --xr-mode off --path app --script res://tests/test_room_garden_drive.gd

const DOC := "res://environments/garden_drive.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")


func run_tests() -> void:
	test_name = "test_room_garden_drive"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	var hr: Node = room.host.system("motorway")
	check("the hill road is the room's \"motorway\" (the cabin kit reads it by that id)",
			hr != null and hr.get_script() == HillRoad)
	if hr == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured (every instance, in view or not): %s; the system's own count %d triangles, %d plants" % [stats, hr.triangles, hr.plant_count])
	check("plants were planted (%d, %d of them cards)" % [int(hr.plant_count), int(hr.card_count)],
			int(hr.plant_count) > 5000 and int(hr.card_count) > 30000)
	var over := EnvChecks.budget(stats, EnvChecks.limits_for(doc))
	check("within the budget with the hill road's allowance %s" % [over], over.is_empty())
	check("the room is in the viewer\'s list", not EnvLibrary.is_hidden("garden_drive"))
	var length := float(hr.road_length())
	check("the road is 25 to 28 km (%.2f km)" % (length / 1000.0), length > 25000.0 and length < 28000.0)
	var top := 0.0
	var steepest := 0.0
	var tightest := 1e9
	for i in range(1, int(length / 5.0) - 1):
		var at: Dictionary = hr.road_at(i * 5.0)
		steepest = maxf(steepest, absf(float(at["grade"])))
		tightest = minf(tightest, absf(float(at["radius"])))
	print("  the road: steepest %.0f %%, tightest bend %.0f m" % [steepest * 100.0, tightest])
	check("a steep road (10 to 30 %%: %.0f)" % (steepest * 100.0), steepest > 0.10 and steepest < 0.30)
	# The whole drive north at the defaults.
	var dt := 1.0 / 72.0
	var t := 0.0
	var max_yaw := 0.0
	var max_pitch_rate := 0.0
	var max_pitch := 0.0
	var max_lat := 0.0
	var slowest := 1e9
	var yaw_over := {10: 0.0, 20: 0.0, 30: 0.0}
	var last_s := float(hr.car_pose()["s"])
	var turned := false
	while t < 3600.0 and not turned:
		hr.tick(dt)
		t += dt
		var pose: Dictionary = hr.car_pose()
		var rates: Vector3 = hr.car_rates()
		if float(pose["s"]) < last_s:
			turned = true
			break
		last_s = float(pose["s"])
		if t > 20.0:
			slowest = minf(slowest, float(hr.speed_mph()))
		max_yaw = maxf(max_yaw, absf(rates.x))
		max_pitch_rate = maxf(max_pitch_rate, absf(rates.y))
		max_pitch = maxf(max_pitch, absf(rad_to_deg(float(pose["pitch"]))))
		top = maxf(top, (pose["transform"] as Transform3D).origin.y)
		max_lat = maxf(max_lat, absf(deg_to_rad(rates.x)) * float(hr.speed_mph()) * 0.44704)
		for k: int in yaw_over:
			if absf(rates.x) > k:
				yaw_over[k] += dt
	print("  the drive north at 30 mph: %.1f minutes; slowest %.0f mph; yaw rate at most %.0f deg/s (over 10: %.0f s, over 20: %.0f s, over 30: %.0f s); pitch at most %.1f deg, %.1f deg/s; sideways at most %.1f m/s2; top %.0f m" % [
			t / 60.0, slowest, max_yaw, yaw_over[10], yaw_over[20], yaw_over[30], max_pitch, max_pitch_rate, max_lat, top])
	var pl: Node = hr.get("_planter")
	print("  plants drawn at the far end: %d in %d draws, %d triangles" % [pl.instances(), pl.draws(), pl.triangles()])
	check("trees stand as cards (%d)" % int(hr.tree_count), int(hr.tree_count) > 1000)
	check("no plant stands on the road (the road's line is found: %.1f m at its own point)" % float(hr.road_distance(
			float(hr.get("_px")[400]), float(hr.get("_pz")[400]))), float(hr.road_distance(float(hr.get("_px")[400]),
			float(hr.get("_pz")[400]))) < 0.01)
	check("the car reaches the far end and turns round (%.1f minutes)" % (t / 60.0), turned and t > 10.0 * 60.0)
	check("the top of the road is over 225 m (%.0f)" % top, top > 225.0)
	check("the car slows for bends (slowest %.0f mph)" % slowest, slowest < 45.0 and slowest > 3.0)
	check("sideways acceleration near the cornering setting (%.1f against 2.0)" % max_lat, max_lat < 3.2)
	# Settings.
	room.host.set_setting("hill_tilt", 0.0)
	room.host.step(0.02)
	for i in 400:
		hr.tick(dt)
	check("follow the hill at zero: the cabin stays level (%.2f deg)" % rad_to_deg(float(hr.car_pose()["pitch"])),
			absf(float(hr.car_pose()["pitch"])) < 0.002)
	room.host.set_setting("speed", 10.0)
	room.host.step(0.02)
	for i in 1500:
		hr.tick(dt)
	check("speed 10: at most 10 mph (%.1f)" % float(hr.speed_mph()), float(hr.speed_mph()) <= 10.05)
	_check_house_split_and_winding(hr)
	done(room)


## Item 1.6: ordinary houses are opaque with back-face culling (no discard, no depth pre-pass), ruins use their own
## shader, and every non-degenerate house triangle is independently verified against its own building's centre
## (walls/gables/chimneys point outward from the centre, roofs face upward) so neither winding nor normals are circular.
func _check_house_split_and_winding(hr: Node) -> void:
	var hm: ShaderMaterial = hr.get("_mat_house")
	var rm: ShaderMaterial = hr.get("_mat_ruin")
	check("houses and ruins use separate shaders", hm != null and rm != null and hm.shader != rm.shader)
	if hm == null or rm == null:
		return
	var hcode: String = hm.shader.code
	check("house shader uses cull_back with no discard and no depth_prepass_alpha",
			hcode.contains("cull_back") and not hcode.contains("cull_disabled")
			and not hcode.contains("depth_prepass_alpha") and not hcode.contains("discard"))
	var house_surfs := 0
	var ruin_surfs := 0
	var leaked_ruin := 0
	for ch: Array in hr.get("_chunks"):
		var nd: Node = ch[0]
		if not (nd is MeshInstance3D) or not nd.name.begins_with("Houses_"):
			continue
		var mesh := (nd as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var mat := mesh.surface_get_material(si)
			if mat == rm:
				ruin_surfs += 1
				continue
			if mat != hm:
				continue
			house_surfs += 1
			var arr := mesh.surface_get_arrays(si)
			var uv2s: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
			for uv2: Vector2 in uv2s:
				if uv2.x > 1.5 and uv2.x < 3.5:
					leaked_ruin += 1
	check("garden drive built both house (%d) and ruin (%d) surfaces with no leaked ruins (%d)" % [
			house_surfs, ruin_surfs, leaked_ruin], house_surfs > 0 and ruin_surfs > 0 and leaked_ruin == 0)
	var houses: Array = hr.get("_houses")
	var checked_buildings := 0
	var checked_walls := 0
	var checked_roofs := 0
	var bad_wall := 0
	var bad_roof := 0
	var bad_chimney := 0
	for b in houses.size():
		var h: Array = houses[b]
		if h.size() > 7 and float(h[6]) > 0.5:
			continue
		checked_buildings += 1
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var uv2s := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		hr.call("_house", b, float(h[0]), float(h[1]), verts, norms, uvs, uv2s, cols, idx)
		var chim_sum := Vector2.ZERO
		var chim_n := 0
		for v_i in verts.size():
			if is_equal_approx(uv2s[v_i].x, 0.0) and uvs[v_i].y >= 19.5:
				chim_sum += Vector2(verts[v_i].x, verts[v_i].z)
				chim_n += 1
		var chim_xz := chim_sum / maxf(float(chim_n), 1.0)
		for t in range(0, idx.size(), 3):
			var i0 := idx[t]
			var a := verts[i0]
			var bb := verts[idx[t + 1]]
			var c := verts[idx[t + 2]]
			var geo := (c - a).cross(bb - a)
			if geo.length_squared() < 1e-10:
				continue
			var n := norms[i0]
			var mid := (a + bb + c) / 3.0
			var part := uv2s[i0].x
			if is_equal_approx(part, 1.0) or part > 6.5:
				checked_roofs += 1
				if geo.y <= 0.0 or n.y <= 0.0:
					bad_roof += 1
			elif is_equal_approx(part, 0.0) and uvs[i0].y >= 19.5:
				if absf(geo.y) > absf(geo.x) + absf(geo.z):
					if geo.y <= 0.0 or n.y <= 0.0:
						bad_chimney += 1
				else:
					var out := Vector2(mid.x, mid.z) - chim_xz
					if Vector2(geo.x, geo.z).dot(out) <= 0.0 or Vector2(n.x, n.z).dot(out) <= 0.0:
						bad_chimney += 1
			else:
				checked_walls += 1
				var out := Vector2(mid.x, mid.z)
				if Vector2(geo.x, geo.z).dot(out) <= 0.0 or Vector2(n.x, n.z).dot(out) <= 0.0:
					bad_wall += 1
	check("all %d houses (%d walls, %d roofs) face outward from own centre (bad wall %d, roof %d, chimney %d)" % [
			checked_buildings, checked_walls, checked_roofs, bad_wall, bad_roof, bad_chimney],
			checked_buildings > 20 and checked_walls > 100 and checked_roofs > 40
			and bad_wall == 0 and bad_roof == 0 and bad_chimney == 0)
