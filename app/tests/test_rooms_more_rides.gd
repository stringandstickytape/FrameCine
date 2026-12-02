extends "res://tests/env_builder_harness.gd"

## Four more train rides (a railway's route each, scripts/env/systems/hillroad.gd and hillroad_rail.gd): the Cambrian
## Coast, the Conwy Valley, Durham to Berwick, and the Night Train to Evermere (a line that never was on the Heart
## of Wales line, its stations under invented names). For each: the document's checks, the line read (its length,
## its two ends, its stations), the line's furniture, the stopping service and the journey to the far end.
## godot --headless --xr-mode off --path app --script res://tests/test_rooms_more_rides.gd

const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Rail := preload("res://scripts/env/systems/hillroad_rail.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")

## [room, route, km at the least, km at the most, stations, first, last, a sea, minutes at the most]
const RIDES := [
	["cambrian_coast", "cambrian", 92.0, 96.0, 27, "Machynlleth", "Pwllheli", true, 190.0],
	["conwy_valley", "conwy", 48.0, 51.0, 13, "Llandudno", "Blaenau Ffestiniog", true, 110.0],
	["durham_berwick", "berwick", 129.0, 134.0, 12, "Durham", "Berwick-upon-Tweed", true, 130.0],
	["night_train_evermere", "heartwales", 44.0, 47.0, 9, "Lanternwick", "Evermere", false, 100.0],
]


func run_tests() -> void:
	test_name = "test_rooms_more_rides"
	for ride: Array in RIDES:
		await _ride(ride)


func _ride(ride: Array) -> void:
	var id := str(ride[0])
	var r := EnvDoc.load_file("res://environments/%s.env.json" % id)
	check("%s: the document reads (%s)" % [id, r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("%s: static check %s %s" % [id, k, s[k]], (s[k] as Array).is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	var hr: Node = room.host.system("motorway")
	check("%s: the line is the room's \"motorway\"" % id, hr != null and hr.get_script() == HillRoad)
	if hr == null:
		return
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	check("%s: the route is a railway" % id, rail != null and rail.get_script() == Rail)
	if rail == null:
		return
	room.host.step(0.05)
	await process_frame
	check("%s: in the viewer's list with the train rides" % id, not EnvLibrary.is_hidden(id) and str(doc["room"]["category"]) == "train")
	var length := float(hr.road_length())
	check("%s: the line is %.0f to %.0f km (%.2f km)" % [id, ride[2], ride[3], length / 1000.0],
			length > float(ride[2]) * 1000.0 and length < float(ride[3]) * 1000.0)
	var names: Array = (rail.stations as Array).map(func(st: Array) -> String: return str(st[0]))
	check("%s: %d stations from %s to %s (%s)" % [id, ride[4], ride[5], ride[6], names], names.size() == int(ride[4])
			and names[0] == str(ride[5]) and names[names.size() - 1] == str(ride[6]))
	if bool(ride[7]):
		check("%s: the route has a sea (%.1f m)" % [id, float(hr._sea)], float(hr._sea) > -1.0 and float(hr._sea) < 2.0)
	check("%s: signals (%d), mileposts (%d), footbridges (%d)" % [id, int(rail.signals), int(rail.mileposts), int(rail.footbridges)],
			int(rail.signals) > 20 and int(rail.mileposts) > 50 and int(rail.footbridges) >= 3)
	var want: Array = ((Profiles.ALL[str(ride[1])] as Dictionary)["services"] as Dictionary)["stopping"].duplicate()
	var known := true
	for nm: String in want:
		known = known and names.has(nm)
	check("%s: the stopping service's calling points are stations of the line (%s)" % [id, want], known)
	want.append(str(ride[6]))
	# The journey to the far end.
	var dt := 0.05
	var t := 0.0
	var stops: Array = []
	var at_was := -1
	var last_s := float(hr.car_pose()["s"])
	var start_s := last_s
	var max_boost := 0.0
	var turned := false
	while t < 4.0 * 3600.0 and not turned:
		hr.tick(dt)
		t += dt
		var pose: Dictionary = hr.car_pose()
		max_boost = maxf(max_boost, float(rail.running_boost_db()))
		if int(rail.at_station) != at_was:
			at_was = int(rail.at_station)
			if at_was >= 0 and t > 2.0:
				stops.append(names[at_was])
		if float(pose["s"]) < last_s - 0.001:
			turned = true
			break
		last_s = float(pose["s"])
	print("  %s: the journey out, stopping: %.1f minutes; stops %s" % [id, t / 60.0, stops])
	check("%s: it calls at the stopping service's stations and the far end (%s)" % [id, stops], stops == want)
	check("%s: having stood at %s it comes back (%.1f minutes)" % [id, ride[6], t / 60.0], turned and t > 20.0 * 60.0
			and t < float(ride[8]) * 60.0)
	var joints := (last_s - start_s) / Rail.RAIL_LENGTH
	if id == "durham_berwick":
		# Welded main line at 90 mph: regular 18.29 m beat fades out above 55 mph, leaving occasional irregular knocks
		# and lifting the running bed to carry the speed.
		check("%s: welded rail fades regular beat at speed (%d knocks over %.0f joints, boost %.1f dB)" % [
				id, int(rail.knock_count), joints, max_boost],
				int(rail.knock_count) > 100 and float(rail.knock_count) < joints * 1.2 and max_boost > 2.5)
	elif id == "conwy_valley":
		# Jointed branch line at 40 mph: keeps its regular wheel beat.
		check("%s: branch line keeps its wheel beat (%d knocks over %.0f joints)" % [id, int(rail.knock_count), joints],
				float(rail.knock_count) > joints * 3.0 and float(rail.knock_count) < joints * 4.1)
	room.queue_free()
	await process_frame
