extends "res://tests/env_builder_harness.gd"

## The Settle and Carlisle line (app/environments/settle_carlisle.env.json; scripts/env/systems/hillroad.gd with a
## railway's route, scripts/env/systems/hillroad_rail.gd): the document's checks, the budget, the line read (its
## length, its gradient, its tunnels, viaducts and stations), the journey north (the train begins standing at
## Settle, stops at every station, is in the dark in Blea Moor tunnel and on Ribblehead viaduct by its signals,
## brakes and pulls away gently, stands at Garsdale and comes back), and the settings.
## godot --headless --xr-mode off --path app --script res://tests/test_room_settle_carlisle.gd

const DOC := "res://environments/settle_carlisle.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Rail := preload("res://scripts/env/systems/hillroad_rail.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")


func run_tests() -> void:
	test_name = "test_room_settle_carlisle"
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
	check("the line is the room's \"motorway\" (the cabin kit and the map read it by that id)",
			hr != null and hr.get_script() == HillRoad)
	if hr == null:
		return
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	check("the route is a railway", rail != null and rail.get_script() == Rail)
	if rail == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured (every instance, in view or not): %s; the system's own count %d triangles (%d the railway's), %d plants" % [
			stats, hr.triangles, rail.triangles, hr.plant_count])
	var over := EnvChecks.budget(stats, EnvChecks.limits_for(doc))
	check("within the budget with the hill road's allowance %s" % [over], over.is_empty())
	check("the room is in the viewer's list", not EnvLibrary.is_hidden("settle_carlisle"))
	var length := float(hr.road_length())
	check("the line is 32 to 35 km (%.2f km)" % (length / 1000.0), length > 32000.0 and length < 35000.0)
	var steepest := 0.0
	var tightest := 1e9
	for i in range(1, int(length / 5.0) - 1):
		var at: Dictionary = hr.road_at(i * 5.0)
		steepest = maxf(steepest, absf(float(at["grade"])))
		tightest = minf(tightest, absf(float(at["radius"])))
	print("  the line: steepest 1 in %.0f, tightest curve %.0f m" % [1.0 / maxf(steepest, 1e-6), tightest])
	check("a railway's gradient (no steeper than 1 in 50: 1 in %.0f)" % (1.0 / maxf(steepest, 1e-6)), steepest < 0.02)
	check("a railway's curves (none under 300 m: %.0f m)" % tightest, tightest > 300.0)
	var names: Array = (rail.stations as Array).map(func(st: Array) -> String: return str(st[0]))
	check("five stations %s" % [names], names == ["Settle", "Horton-in-Ribblesdale", "Ribblehead", "Dent", "Garsdale"])
	var tunnels := 0
	var long_tunnel := 0.0
	var viaducts := 0
	for sp: Array in rail.spans:
		var metres := (int(sp[2]) - int(sp[1])) * 5.0
		if int(sp[0]) == 1:
			tunnels += 1
			long_tunnel = maxf(long_tunnel, metres)
		elif metres >= 150.0:
			viaducts += 1
	check("three tunnels, Blea Moor the longest (%d; %.0f m)" % [tunnels, long_tunnel], tunnels == 3 and long_tunnel > 2200.0)
	check("three viaducts of 150 m and more (%d)" % viaducts, viaducts == 3)
	check("the land is cut out at the tunnels' mouths (%d cells)" % (rail.holes as Dictionary).size(), (rail.holes as Dictionary).size() >= 30)
	check("the stations' names are on boards (%d)" % int(rail.station_labels), int(rail.station_labels) == 30)
	check("roads cross over the line (%d)" % (rail.over as Array).size(), (rail.over as Array).size() >= 15)
	# The journey north at the default speed.
	var dt := 0.05
	var t := 0.0
	var stops: Array = []
	var at_was := -1
	var fastest := 0.0
	var hardest_brake := 0.0
	var hardest_pull := 0.0
	var max_yaw := 0.0
	var max_pitch := 0.0
	var tunnel_seen := 0.0
	var bridge_seen := 0.0
	var tunnel_s := 0.0
	var last_speed := 0.0
	var last_s := float(hr.car_pose()["s"])
	var turned := false
	check("the train begins standing at Settle (%.2f km, %.1f mph)" % [last_s / 1000.0, float(hr.speed_mph())],
			absf(last_s - int(rail.stations[0][1]) * 5.0) < 1.0)
	var vals: Dictionary = room.host.signals.values
	while t < 3.0 * 3600.0 and not turned:
		hr.tick(dt)
		t += dt
		var pose: Dictionary = hr.car_pose()
		var mph := float(hr.speed_mph())
		var v := mph * 0.44704
		if t > 1.0:
			hardest_brake = maxf(hardest_brake, (last_speed - v) / dt)
			hardest_pull = maxf(hardest_pull, (v - last_speed) / dt)
		last_speed = v
		fastest = maxf(fastest, mph)
		if int(rail.at_station) != at_was:
			at_was = int(rail.at_station)
			if at_was >= 0 and t > 2.0:
				stops.append([names[at_was], t / 60.0, float(pose["s"]) - int(rail.stations[at_was][1]) * 5.0])
		if float(pose["s"]) < last_s - 0.001:
			turned = true
			break
		last_s = float(pose["s"])
		var rates: Vector3 = hr.car_rates()
		max_yaw = maxf(max_yaw, absf(rates.x))
		max_pitch = maxf(max_pitch, absf(rad_to_deg(float(pose["pitch"]))))
		tunnel_seen = maxf(tunnel_seen, float(vals.get("journey.tunnel", 0.0)))
		bridge_seen = maxf(bridge_seen, float(vals.get("journey.bridge", 0.0)))
		if float(vals.get("journey.tunnel", 0.0)) > 0.5:
			tunnel_s += dt
	print("  the journey north: %.1f minutes; stops %s; fastest %.1f mph; braking at most %.2f m/s2, pulling away %.2f; yaw at most %.1f deg/s; pitch at most %.2f deg; %.0f s in tunnels" % [
			t / 60.0, stops, fastest, hardest_brake, hardest_pull, max_yaw, max_pitch, tunnel_s])
	check("the train stops at each station on the way and at the end (%s)" % [stops.map(func(e: Array) -> String: return str(e[0]))],
			stops.map(func(e: Array) -> String: return str(e[0])) == ["Horton-in-Ribblesdale", "Ribblehead", "Dent", "Garsdale"])
	var worst := 0.0
	for e: Array in stops:
		worst = maxf(worst, absf(float(e[2])))
	check("it stands at the platform's middle (within 3 m: %.1f)" % worst, worst < 3.0)
	check("it keeps to the line speed (60 mph: %.1f)" % fastest, fastest > 58.0 and fastest < 60.5)
	check("it brakes and pulls away gently (under 0.8 and 0.5 m/s2: %.2f, %.2f)" % [hardest_brake, hardest_pull],
			hardest_brake < 0.8 and hardest_pull < 0.5)
	check("the turning is slight (under 5 deg/s: %.1f)" % max_yaw, max_yaw < 5.0)
	check("the tunnel's signal comes on (%.2f) and the bridge's (%.2f)" % [tunnel_seen, bridge_seen], tunnel_seen > 0.99 and bridge_seen > 0.99)
	check("minutes in the dark (2 to 4: %.1f)" % (tunnel_s / 60.0), tunnel_s > 120.0 and tunnel_s < 240.0)
	check("trains pass on the other track (%d)" % int(rail.passes), int(rail.passes) >= 2)
	# Four knocks a joint (two bogies of two axles) at speed, a joint every 18.29 m.
	var joints := float(last_s - int(rail.stations[0][1]) * 5.0) / 18.29
	check("the wheels knock over the joints by the distance run (%d knocks over %.0f joints)" % [int(rail.knock_count), joints],
			float(rail.knock_count) > joints * 3.2 and float(rail.knock_count) < joints * 4.05)
	check("the horn sounds before each tunnel (%d) and the doors before each start (%d)" % [int(rail.horns), int(rail.door_calls)],
			int(rail.horns) == 3 and int(rail.door_calls) == 5)
	for id: String in ["running", "joints", "idle", "tunnel", "passing", "train_horn", "train_doors"]:
		check("the room has the sound bed %s" % id, room.host.system(id) != null)
	check("having stood at Garsdale it comes back (%.1f minutes)" % (t / 60.0), turned and t > 25.0 * 60.0 and t < 50.0 * 60.0)
	# The way back: the next stop is Dent.
	for i in 6000:
		hr.tick(dt)
		if int(rail.at_station) >= 0:
			break
	check("going back the next stop is Dent (%s)" % [names[int(rail.at_station)] if int(rail.at_station) >= 0 else "none"],
			int(rail.at_station) == 3)
	# Settings.
	room.host.set_setting("speed", 30.0)
	room.host.step(0.02)
	fastest = 0.0
	for i in 4000:
		hr.tick(dt)
		if i > 1200:
			fastest = maxf(fastest, float(hr.speed_mph()))
	check("speed 30: at most 30 mph (%.1f)" % fastest, fastest <= 30.05 and fastest > 25.0)
	# The other carriage: the sleeping car, its bed right of the carriage's middle, its screen in the cabinet.
	var saloon_tris: int = EnvChecks.measure(room)["triangles"]
	room.host.set_setting("carriage", "rail_sleeper")
	for i in 4:
		room.host.step(0.05)
		await process_frame
	hr = room.host.system("motorway")
	var at: Vector3 = room.screen_anchor.transform.origin
	check("the sleeping car: the screen in its cabinet (%s, %.2f m wide)" % [at, room.default_screen_width],
			at.distance_to(Vector3(-0.125, 1.35, -2.8)) < 0.03 and is_equal_approx(room.default_screen_width, 1.6))
	check("its bed is right of the carriage's middle (seat_left %.3f)" % float(hr.params["seat_left"]),
			is_equal_approx(float(hr.params["seat_left"]), -0.625))
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats2 := EnvChecks.measure(room)
	var over2 := EnvChecks.budget(stats2, EnvChecks.limits_for(doc))
	print("  the sleeping car: %d triangles more than the saloon" % (int(stats2["triangles"]) - saloon_tris))
	check("the sleeping car is within the budget too %s" % [over2], over2.is_empty())
	done(room)
