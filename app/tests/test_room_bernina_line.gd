extends "res://tests/env_builder_harness.gd"

## The Bernina line (app/environments/bernina_line.env.json; scripts/env/systems/hillroad.gd with a railway's route
## outside Britain, scripts/env/systems/hillroad_rail.gd as a single metre-gauge track): the document's checks, the
## budget, the line read (its length, its heights, its gradient and curves, its stations from St. Moritz to Tirano),
## the single line (one track, no train on a second, no lineside walls, its own stone), the profile's cards, the
## year's snow line, and the start of the journey south (the train begins standing at St. Moritz, keeps the line
## speed, stops at the first stations).
## godot --headless --xr-mode off --path app --script res://tests/test_room_bernina_line.gd

const DOC := "res://environments/bernina_line.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Rail := preload("res://scripts/env/systems/hillroad_rail.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")


func run_tests() -> void:
	test_name = "test_room_bernina_line"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	# The profile: every card it names is in the app, with a size.
	var prof: Dictionary = Profiles.ALL["bernina"]
	var missing: Array = []
	for table: String in ["fell", "pasture", "bank", "wood_floor", "trees_low", "trees_high", "trees_roadside"]:
		for e: Array in prof[table]:
			var card := str(e[0])
			if not FileAccess.file_exists("res://environments/flora/cards/%s.mtex" % card) \
					or not (HillRoad.CARDS.has(card) or HillRoad.TREE_CARDS.has(card)):
				missing.append(card)
	check("every card of the profile is in the app and has a size %s" % [missing], missing.is_empty())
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
	rail.build_near(0.0, 3000.0)
	hr.plant_near_now(15)
	room.host.step(0.05)
	await process_frame
	check("the room is in the viewer's list", not EnvLibrary.is_hidden("bernina_line"))
	var length := float(hr.road_length())
	check("the line is 60 to 63 km (%.2f km)" % (length / 1000.0), length > 60000.0 and length < 63000.0)
	var steepest := 0.0
	var tightest := 1e9
	var lowest := 1e9
	var highest := -1e9
	for i in range(20, int(length / 5.0) - 20):
		var at: Dictionary = hr.road_at(i * 5.0)
		steepest = maxf(steepest, absf(float(at["grade"])))
		tightest = minf(tightest, absf(float(at["radius"])))
		lowest = minf(lowest, (at["position"] as Vector3).y)
		highest = maxf(highest, (at["position"] as Vector3).y)
	print("  the line: %.0f to %.0f m, steepest 1 in %.0f, tightest curve %.0f m" % [lowest, highest,
			1.0 / maxf(steepest, 1e-6), tightest])
	check("from the Valtellina to the pass (under 460 m to over 2200 m: %.0f, %.0f)" % [lowest, highest],
			lowest < 460.0 and highest > 2200.0 and highest < 2300.0)
	check("an adhesion line's gradient (1 in 20 to 1 in 13: 1 in %.0f)" % (1.0 / maxf(steepest, 1e-6)),
			steepest > 0.05 and steepest < 0.077)
	check("a mountain line's curves (the tightest 30 to 80 m: %.0f m)" % tightest, tightest > 30.0 and tightest < 80.0)
	var names: Array = (rail.stations as Array).map(func(st: Array) -> String: return str(st[0]))
	check("21 stations from St. Moritz to Tirano %s" % [names], names.size() == 21 and names[0] == "St. Moritz"
			and names[3] == "Pontresina" and names[9] == "Ospizio Bernina" and names[20] == "Tirano")
	var services: Dictionary = prof["services"]
	var unknown: Array = []
	for kind: String in services:
		for st: String in services[kind]:
			if not names.has(st):
				unknown.append(st)
	check("the services call at stations of the line %s" % [unknown], unknown.is_empty())
	var tunnels := 0
	var viaducts := 0
	for sp: Array in rail.spans:
		var metres := (int(sp[2]) - int(sp[1])) * 5.0
		if int(sp[0]) == 1:
			tunnels += 1
		elif metres >= 100.0:
			viaducts += 1
	check("its tunnels (12 to 22: %d) and the spiral viaduct at Brusio (bridges of 100 m and more: %d)" % [tunnels, viaducts],
			tunnels >= 12 and tunnels <= 22 and viaducts >= 1)
	# A single metre-gauge line.
	check("one track (%s), a metre apart (%.3f)" % [rail.own_tracks(), float(rail.GAUGE)],
			bool(rail.single) and (rail.own_tracks() as PackedFloat32Array).size() == 1 and is_equal_approx(float(rail.GAUGE), 1.0))
	check("a bore for one track (%.1f m across)" % (float(rail.BORE) * 2.0), float(rail.BORE) < 3.0)
	check("no wall beside the line", not bool(rail.lineside_walls))
	check("the year's snow line is the land's (%.0f m)" % float(hr._mat_land.get_shader_parameter("snow_above")),
			is_equal_approx(float(hr._mat_land.get_shader_parameter("snow_above")), 2800.0))
	# The start of the journey south at the default speed.
	var dt := 0.05
	var t := 0.0
	var stops: Array = []
	var at_was := -1
	var fastest := 0.0
	var max_yaw := 0.0
	var last_s := float(hr.car_pose()["s"])
	check("the train begins standing at St. Moritz (%.2f km)" % (last_s / 1000.0),
			absf(last_s - int(rail.stations[0][1]) * 5.0) < 1.0)
	while t < 40.0 * 60.0 and stops.size() < 3:
		hr.tick(dt)
		t += dt
		var mph := float(hr.speed_mph())
		fastest = maxf(fastest, mph)
		if int(rail.at_station) != at_was:
			at_was = int(rail.at_station)
			if at_was >= 0 and t > 2.0:
				stops.append(names[at_was])
		var rates: Vector3 = hr.car_rates()
		max_yaw = maxf(max_yaw, absf(rates.x))
	print("  the first %.1f minutes: stops %s; fastest %.1f mph; yaw at most %.1f deg/s" % [t / 60.0, stops, fastest, max_yaw])
	check("it stops at the first three stations %s" % [stops], stops == ["Celerina Staz", "Punt Muragl Staz", "Pontresina"])
	check("it keeps to the line speed (35 mph: %.1f)" % fastest, fastest > 30.0 and fastest < 35.5)
	check("the turning is a mountain line's, and no more (under 14 deg/s: %.1f)" % max_yaw, max_yaw < 14.0)
	check("no train passes on a second track (%d)" % int(rail.passes), int(rail.passes) == 0)
	done(room)
