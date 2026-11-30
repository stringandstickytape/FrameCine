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
