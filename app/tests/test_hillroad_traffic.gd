extends "res://tests/env_builder_harness.gd"

## A hill road's oncoming traffic (scripts/env/systems/hillroad_traffic.gd): vehicles come the other way only, in
## their own lane, no faster than a hill road allows, slower through bends; none at Traffic 0; a turn at the road's
## end leaves none going the car's way.
##
## godot --headless --xr-mode off --path app --script res://tests/test_hillroad_traffic.gd


func run_tests() -> void:
	test_name = "test_hillroad_traffic"
	var r := EnvDoc.load_file("res://environments/snake_pass.env.json")
	check("the room reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	await process_frame
	room.host.auto = false
	var hr: Node = room.host.system("motorway")
	var tr: Node = hr.call("traffic")
	check("the hill road has traffic", tr != null)
	if tr == null:
		return
	room.host.set_setting("traffic", 1.0)
	room.host.step(0.1)
	check("vehicles are on the road at full Traffic (%d)" % int(tr.call("count")), int(tr.call("count")) >= 2)
	var worst_way := 0
	var fastest := 0.0
	var nearest := INF
	var seen := {}
	var most := 0
	for i in 2400:
		room.host.step(0.25)
		var fwd := bool(hr.call("going_forward"))
		var car_s := float(hr.call("current_km")) * 1000.0
		most = maxi(most, int(tr.call("count")))
		for v: Dictionary in tr.call("vehicles"):
			seen[int(v["id"])] = true
			if (float(v["dir"]) > 0.0) == fwd:
				worst_way += 1
			fastest = maxf(fastest, float(v["v"]))
			nearest = minf(nearest, absf(float(v["s"]) - car_s))
	check("every vehicle comes the other way (%d that did not)" % worst_way, worst_way == 0)
	check("none over 45 mph (%.1f)" % (fastest / 0.44704), fastest <= 45.0 * 0.44704 + 0.01)
	check("vehicles pass the car (%d seen in ten minutes, nearest %.0f m along the road)" % [seen.size(), nearest],
			seen.size() >= 8 and nearest < 30.0)
	check("never more than the cap (%d)" % most, most <= 14)
	check("each keeps to its own side of the middle (%.2f m from it)" % float(hr.call("lane_offset")),
			float(hr.call("lane_offset")) > 1.0)
	room.host.set_setting("traffic", 0.0)
	room.host.step(0.1)
	check("an empty road at Traffic 0", int(tr.call("count")) == 0)
	room.queue_free()
	await process_frame
