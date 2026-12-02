extends "res://tests/env_builder_harness.gd"

## A railway paced by the film (scripts/env/systems/hillroad.gd `pace` "film", hillroad_rail.gd pace_speed()): for
## films of 45, 100 and 150 minutes on the Settle and Carlisle line the train stands at a terminus when the film
## ends, having kept between 0.4 and 1.5 times the line speed; with a film too short for the line it keeps the line
## speed; a jump in the film (a seek) is taken up.
## godot --headless --xr-mode off --path app --script res://tests/test_rail_pace.gd

const DOC := "res://environments/settle_carlisle.env.json"


func run_tests() -> void:
	test_name = "test_rail_pace"
	var r := EnvDoc.load_file(DOC)
	var doc: Dictionary = r["doc"]
	check("the document reads", not doc.is_empty())
	if doc.is_empty():
		return
	for minutes: float in [45.0, 100.0, 150.0]:
		await _film(doc, minutes, -1.0)
	# A seek: 40 minutes in, the film jumps on by 25.
	await _film(doc, 120.0, 40.0)
	# Too short for the line at any speed allowed: the line speed is kept.
	var room := await _room(doc)
	var hr: Node = room.host.system("motorway")
	var vals: Dictionary = room.host.signals.values
	var fastest := 0.0
	for i in 6000:
		vals["film.minutes"] = (1.0 + i * 0.1) / 60.0
		vals["film.progress"] = (1.0 + i * 0.1) / (8.0 * 60.0)
		hr.tick(0.1)
		fastest = maxf(fastest, float(hr.speed_mph()))
	check("an 8 minute film: the line speed (%.1f mph)" % fastest, fastest > 58.0 and fastest < 60.5)
	done(room)


func _room(doc: Dictionary) -> Node3D:
	var room: Node3D = EnvRoom.new()
	room.doc = doc.duplicate(true)
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.set_setting("pace", "film")
	room.host.step(0.05)
	return room


func _film(doc: Dictionary, minutes: float, seek_at: float) -> void:
	var room := await _room(doc)
	var hr: Node = room.host.system("motorway")
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	var vals: Dictionary = room.host.signals.values
	var total := minutes * 60.0
	var t := 1.0
	var dt := 0.1
	var slowest := 1e9
	var fastest := 0.0
	var turns := 0
	var last_s := float(hr.car_pose()["s"])
	var way := 1.0
	var sought := false
	var trace := ""
	while t < total:
		if seek_at > 0.0 and not sought and t > seek_at * 60.0:
			t += 25.0 * 60.0
			sought = true
		vals["film.minutes"] = t / 60.0
		vals["film.progress"] = t / total
		hr.tick(dt)
		t += dt
		var s := float(hr.car_pose()["s"])
		if (s - last_s) * way < -0.001:
			way = -way
			turns += 1
		last_s = s
		if int(t / 300.0) != int((t - dt) / 300.0):
			trace += " %.0f/%d" % [float(hr.paced_mph), int(rail.pace_runs)]
		if t > 30.0 and t < total - 120.0 and float(hr.paced_mph) > 0.0:
			slowest = minf(slowest, float(hr.paced_mph))
			fastest = maxf(fastest, float(hr.paced_mph))
	print("  TRACE", trace, " END")
	var at := int(rail.at_station)
	var ends := [0, (rail.stations as Array).size() - 1]
	print("  a %.0f minute film%s: %d runs of the line, cruising %.0f to %.0f mph; at the end %.1f mph at station %d" % [
			minutes, " with a seek" if seek_at > 0.0 else "", turns + 1, slowest, fastest, float(hr.speed_mph()), at])
	check("a %.0f minute film%s: the train stands at a terminus as it ends (station %d, %.1f mph)" % [minutes,
			" with a seek" if seek_at > 0.0 else "", at, float(hr.speed_mph())], at in ends and float(hr.speed_mph()) < 0.5)
	check("  and kept within 0.4 to 1.5 times the line speed (%.0f to %.0f mph of 60)" % [slowest, fastest],
			slowest >= 23.9 and fastest <= 90.1)
	room.queue_free()
	await process_frame
