extends "res://tests/env_builder_harness.gd"

## Enchanted Forest (as Kirkstone Pass) (app/environments/enchanted_forest.env.json; scripts/env/systems/hillroad.gd): the
## document's checks, the budget with the hill road's allowance, the room hidden from the viewer's list, the route
## read (its length, its climb), the car driven the whole way at the settings' speed (it stays on the road's line,
## slows for bends to the cornering limit, turns round at the end), what the drive asks of the viewer (the turning
## and pitching rates, printed for the comfort trial), and the settings.
## godot --headless --xr-mode off --path app --script res://tests/test_room_enchanted_forest.gd

const DOC := "res://environments/enchanted_forest.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")


func run_tests() -> void:
	test_name = "test_room_enchanted_forest"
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
	check("the room is in the viewer\'s list", not EnvLibrary.is_hidden("enchanted_forest"))
	var length := float(hr.road_length())
	check("the road is 20 to 23 km (%.2f km)" % (length / 1000.0), length > 20000.0 and length < 23000.0)
	var top := 0.0
	var steepest := 0.0
	var tightest := 1e9
	for i in range(1, int(length / 5.0) - 1):
		var at: Dictionary = hr.road_at(i * 5.0)
		steepest = maxf(steepest, absf(float(at["grade"])))
		tightest = minf(tightest, absf(float(at["radius"])))
	print("  the road: steepest %.0f %%, tightest bend %.0f m" % [steepest * 100.0, tightest])
	check("a road with steep pitches (10 to 30 %%: %.0f)" % (steepest * 100.0), steepest > 0.10 and steepest < 0.30)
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
	check("the road stays under 160 m (%.0f)" % top, top > 100.0 and top < 160.0)
	check("the car slows for bends (slowest %.0f mph)" % slowest, slowest < 30.0 and slowest > 3.0)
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
	done(room)
