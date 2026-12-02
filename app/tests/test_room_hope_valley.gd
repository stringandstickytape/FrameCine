extends "res://tests/env_builder_harness.gd"

## The Hope Valley line (app/environments/hope_valley.env.json; scripts/env/systems/hillroad.gd with a railway's
## route, scripts/env/systems/hillroad_rail.gd): the document's checks, the budget, the line read (its length, its
## three long tunnels, its stations), what a city's approaches add (the other tracks beside ours, the wider
## formation, the overhead wires from Hazel Grove, the large stations' other platforms, the town's buildings), the
## services (stopping, fast, every station) and the journey west by the fast service.
## godot --headless --xr-mode off --path app --script res://tests/test_room_hope_valley.gd

const DOC := "res://environments/hope_valley.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Rail := preload("res://scripts/env/systems/hillroad_rail.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")


func run_tests() -> void:
	test_name = "test_room_hope_valley"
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
	check("the line is the room's \"motorway\"", hr != null and hr.get_script() == HillRoad)
	if hr == null:
		return
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	check("the route is a railway", rail != null and rail.get_script() == Rail)
	if rail == null:
		return
	room.host.step(0.05)
	await process_frame
	check("the room is in the viewer's list, with the real train rides", not EnvLibrary.is_hidden("hope_valley")
			and str(doc["room"]["category"]) == "train")
	var length := float(hr.road_length())
	check("the line is 69 to 72 km (%.2f km)" % (length / 1000.0), length > 69000.0 and length < 72000.0)
	var long_tunnels: Array = []
	for sp: Array in rail.spans:
		if int(sp[0]) == 1 and (int(sp[2]) - int(sp[1])) * 5.0 > 3000.0:
			long_tunnels.append(roundi((int(sp[2]) - int(sp[1])) * 5.0))
	check("three long tunnels: Totley, Cowburn, Disley (%s m)" % [long_tunnels], long_tunnels.size() == 3
			and int(long_tunnels[0]) > 5500)
	var names: Array = (rail.stations as Array).map(func(st: Array) -> String: return str(st[0]))
	check("from Sheffield to Manchester Oxford Road (%d stations)" % names.size(), names.size() == 17
			and names[0] == "Sheffield" and names[16] == "Manchester Oxford Road" and names.has("Edale")
			and names.has("Stockport") and names.has("Manchester Piccadilly"))
	# A city's approaches.
	check("other tracks beside ours (%.1f km of them)" % (float(rail.extra_track_m) / 1000.0), float(rail.extra_track_m) > 8000.0)
	var widest := 0.0
	var country := 0.0
	for i in int(length / 5.0):
		widest = maxf(widest, maxf(float(rail.wide(i, -1.0)), float(rail.wide(i, 1.0))))
		if i * 5.0 > 28500.0 and i * 5.0 < 31000.0:
			country = maxf(country, maxf(float(rail.wide(i, -1.0)), float(rail.wide(i, 1.0))))
	check("the formation is wider at the cities (%.1f m at most) and two tracks' in the Vale of Edale (%.1f)" % [widest, country],
			widest > 12.0 and country < 2.0)
	check("no other track in a tunnel", (rail.tracks_at(int(rail.spans.filter(func(sp: Array) -> bool: return int(sp[0]) == 1 and int(sp[2]) - int(sp[1]) > 600)[0][1]) + 200) as PackedFloat32Array).is_empty())
	check("wires and their masts from Hazel Grove to Manchester (%d masts)" % int(rail.masts), int(rail.masts) > 200 and int(rail.masts) < 420)
	var kms := ""
	for sg: Array in (rail.signal_list as Array).slice(0, 14):
		kms += " %.2f" % (float(sg[0]) * float(hr._step) / 1000.0)
	print("  signals at km", kms)
	check("the stations: footbridges (%d), benches (%d), buildings behind the platform (%d)" % [int(rail.footbridges),
			int(rail.benches), int(rail.buildings)], int(rail.footbridges) >= 10 and int(rail.footbridges) <= 17
			and int(rail.benches) > 30 and int(rail.buildings) >= 3)
	var where := ""
	for st: Array in rail.stations:
		where += " %s %.2f;" % [str(st[0]), int(st[1]) * float(hr._step) / 1000.0]
	print("  STATIONS", where)
	check("signals each way along the line (%d) and a milepost each quarter mile in the open (%d)" % [int(rail.signals),
			int(rail.mileposts)], int(rail.signals) > 60 and int(rail.signals) < 220 and int(rail.mileposts) > 90
			and int(rail.mileposts) < 176)
	check("the large stations' other platforms (%d)" % int(rail.platforms_more), int(rail.platforms_more) >= 8)
	var town := 0
	var tall := 0.0
	for h: Array in hr._houses:
		if h.size() > 9:
			town += 1
			tall = maxf(tall, float(h[8]))
	check("the map's heights and kinds on the town's buildings (%d of %d; the tallest %.0f m)" % [town, hr.house_count, tall],
			town > 1500 and tall > 40.0)
	_check_town_building_winding(hr)
	# The services.
	check("the stopping service by default: Hope Valley, Stockport, Manchester (%s)" % [rail.calls.keys()],
			rail.calls.has("Edale") and rail.calls.has("Stockport") and not rail.calls.has("Levenshulme"))
	room.host.set_setting("service", "all")
	room.host.step(0.05)
	check("every station: none left out", (rail.calls as Dictionary).is_empty() and rail.calls_at(13))
	room.host.set_setting("service", "fast")
	room.host.step(0.05)
	check("fast: Stockport and Piccadilly only on the way", rail.calls.size() == 2 and not rail.calls_at(6) and rail.calls_at(11)
			and rail.calls_at(0) and rail.calls_at(16))
	# The journey west by the fast service.
	var dt := 0.05
	var t := 0.0
	var stops: Array = []
	var at_was := -1
	var tunnel_s := 0.0
	var dark := 1.0
	var last_s := float(hr.car_pose()["s"])
	var turned := false
	var vals: Dictionary = room.host.signals.values
	check("the train begins standing at Sheffield (%.2f km)" % (last_s / 1000.0), absf(last_s - int(rail.stations[0][1]) * 5.0) < 1.0)
	while t < 3.0 * 3600.0 and not turned:
		hr.tick(dt)
		t += dt
		var pose: Dictionary = hr.car_pose()
		if int(rail.at_station) != at_was:
			at_was = int(rail.at_station)
			if at_was >= 0 and t > 2.0:
				stops.append(names[at_was])
		if float(pose["s"]) < last_s - 0.001:
			turned = true
			break
		last_s = float(pose["s"])
		if float(vals.get("journey.tunnel", 0.0)) > 0.5:
			tunnel_s += dt
			dark = minf(dark, float(vals.get("journey.daylight", 1.0)))
	print("  the journey west, fast: %.1f minutes; stops %s; %.1f minutes in tunnels" % [t / 60.0, stops, tunnel_s / 60.0])
	check("it calls at Stockport, Piccadilly and Oxford Road only (%s)" % [stops],
			stops == ["Stockport", "Manchester Piccadilly", "Manchester Oxford Road"])
	check("six to twelve minutes in the dark (%.1f), the carriage's daylight gone there (%.2f)" % [tunnel_s / 60.0, dark],
			tunnel_s > 360.0 and tunnel_s < 720.0 and dark < 0.02)
	check("having stood at Oxford Road it comes back (%.1f minutes)" % (t / 60.0), turned and t > 40.0 * 60.0 and t < 75.0 * 60.0)
	room.queue_free()


## Item 1.6: independently verify outward wall/roof winding and normals on town buildings (parts 4..8: brick blocks,
## works, office blocks, flat roofs and ribbed metal roofs) as well as cottages (0, 1).
func _check_town_building_winding(hr: Node) -> void:
	var houses: Array = hr.get("_houses")
	var seen_parts := {}
	var bad_wall := 0
	var bad_roof := 0
	var bad_chimney := 0
	var checked := 0
	for b in range(0, houses.size(), 5):
		var h: Array = houses[b]
		if h.size() > 7 and float(h[6]) > 0.5:
			continue
		checked += 1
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
			var kind_id := int(floorf(part + 0.001))
			seen_parts[kind_id] = int(seen_parts.get(kind_id, 0)) + 1
			if is_equal_approx(part, 1.0) or part > 6.5:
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
				var out := Vector2(mid.x, mid.z)
				if Vector2(geo.x, geo.z).dot(out) <= 0.0 or Vector2(n.x, n.z).dot(out) <= 0.0:
					bad_wall += 1
	var all_town := seen_parts.has(0) and seen_parts.has(1) and seen_parts.has(4) and seen_parts.has(5) \
			and seen_parts.has(6) and seen_parts.has(7) and seen_parts.has(8)
	check("hope_valley samples all house and town building parts 0,1,4..8 (%s)" % [seen_parts], all_town)
	check("all %d sampled hope_valley buildings face outward (bad wall %d, roof %d, chimney %d)" % [
			checked, bad_wall, bad_roof, bad_chimney],
			checked > 500 and bad_wall == 0 and bad_roof == 0 and bad_chimney == 0)
