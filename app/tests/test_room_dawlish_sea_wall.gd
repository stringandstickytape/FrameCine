extends "res://tests/env_builder_harness.gd"

## The Dawlish sea wall (app/environments/dawlish_sea_wall.env.json; a railway's route, scripts/env/systems/
## hillroad.gd and hillroad_rail.gd): the document's checks, the line read (its length, the five tunnels through the
## cliffs, its stations), the sea beside it, the services and the journey west by the stopping service.
## godot --headless --xr-mode off --path app --script res://tests/test_room_dawlish_sea_wall.gd

const DOC := "res://environments/dawlish_sea_wall.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Rail := preload("res://scripts/env/systems/hillroad_rail.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")


func run_tests() -> void:
	test_name = "test_room_dawlish_sea_wall"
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
	check("the room is in the viewer's list, with the real train rides", not EnvLibrary.is_hidden("dawlish_sea_wall")
			and str(doc["room"]["category"]) == "train")
	var length := float(hr.road_length())
	var step := float(hr._step)
	check("the line is 32 to 34.5 km (%.2f km)" % (length / 1000.0), length > 32000.0 and length < 34500.0)
	var tunnels: Array = []
	for sp: Array in rail.spans:
		if int(sp[0]) == 1:
			tunnels.append(roundi((int(sp[2]) - int(sp[1])) * step))
	check("five tunnels through the cliffs between Dawlish and Teignmouth (%s m)" % [tunnels], tunnels.size() == 5
			and int(tunnels.max()) > 400 and int(tunnels.max()) < 700)
	var names: Array = (rail.stations as Array).map(func(st: Array) -> String: return str(st[0]))
	check("from Exeter St Davids to Newton Abbot (%s)" % [names], names.size() == 8 and names[0] == "Exeter St Davids"
			and names[7] == "Newton Abbot" and names.has("Dawlish") and names.has("Teignmouth") and names.has("Starcross"))
	# The sea: at the wall the line stands a little over it, and it lies within 60 m on one side.
	check("the route has a sea (%.1f m)" % float(hr._sea), float(hr._sea) > -1.0 and float(hr._sea) < 2.0)
	var wet := 0
	var low := 1e9
	for i in range(int(18500.0 / step), int(20000.0 / step), 10):
		low = minf(low, float(hr._py[i]) - float(hr._sea))
		for off: float in [-60.0, 60.0]:
			var hd := float(hr._heading[i])
			if float(hr.ground(float(hr._px[i]) + cos(hd) * off, float(hr._pz[i]) + sin(hd) * off)) < float(hr._sea):
				wet += 1
				break
	check("along the wall from Dawlish Warren to Dawlish the sea is beside the line (%d of 30 places), the rails above it (%.1f m at the least)" % [wet, low],
			wet >= 20 and low > 0.5)
	check("signals (%d), mileposts (%d), footbridges (%d)" % [int(rail.signals), int(rail.mileposts), int(rail.footbridges)],
			int(rail.signals) > 30 and int(rail.mileposts) > 50 and int(rail.footbridges) >= 5)
	check("the stopping service by default (%s)" % [rail.calls.keys()], rail.calls.has("Dawlish") and rail.calls.has("Starcross")
			and not rail.calls.has("Marsh Barton"))
	# The journey west.
	var dt := 0.05
	var t := 0.0
	var stops: Array = []
	var at_was := -1
	var last_s := float(hr.car_pose()["s"])
	var turned := false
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
	print("  the journey west, stopping: %.1f minutes; stops %s" % [t / 60.0, stops])
	check("it calls at Starcross, Dawlish Warren, Dawlish, Teignmouth and Newton Abbot (%s)" % [stops],
			stops == ["Starcross", "Dawlish Warren", "Dawlish", "Teignmouth", "Newton Abbot"])
	check("having stood at Newton Abbot it comes back (%.1f minutes)" % (t / 60.0), turned and t > 25.0 * 60.0 and t < 50.0 * 60.0)
	room.queue_free()
