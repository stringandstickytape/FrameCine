extends SceneTree

var main: Node3D
var count := 0
var failed := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func _run() -> void:
	await process_frame
	var f: Node = main.features
	var j: Node = f.journeys
	main.set_environment("void")
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.ROOM)
	pane.show_section("Journey planner")
	for i in 5:
		await process_frame
	check(pane.room.planner.is_visible_in_tree(), "planner visible")
	if OS.get_environment("OUTPUT_SHOT") != "":
		await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	j.discover()
	check(j.lines.size() >= 15, "available lines %s" % [j.lines.keys()])
	if not j.lines.has("bernina_line"):
		quit(1)
		return
	var line: Dictionary = j.lines.bernina_line
	check(line.names[0] == "St. Moritz" and line.names[-1] == "Tirano", "map endpoints")
	check(j.lines.lantern_sea.names[0] == "Emberquay", "fictional stations")
	var leg := {"room": "bernina_line", "origin": "St. Moritz", "dest": "Tirano", "local": true}
	var back := {"room": "bernina_line", "origin": "Tirano", "dest": "St. Moritz", "local": false}
	var clock: RefCounted = j.schedule
	check(not clock.build(j.lines, [leg], 10), "no impossible speed")
	check(not clock.build(j.lines, [leg, leg], 14400), "no teleport between legs")
	check(clock.build(j.lines, [leg, back], 14400), "return timetable")
	check(clock.runs.size() == 21, "all stops and express back")
	check(clock.sample(0).speed == 0 and clock.sample(0).metres == line.metres.front(), "depart at rest")
	var first: Dictionary = clock.runs.front()
	check(clock.sample(first.travel + 8).station == 1, "stop")
	check(clock.sample(first.travel + 19).speed > 0, "doors closed")
	check(clock.sample(clock.runs.back().start).dir == -1, "second train reverses")
	check(clock.sample(14400).metres == line.metres.front(), "return to first station")
	for t in [1.0, 123.0, 10002.0, 14399.0]:
		var a: Dictionary = clock.sample(t)
		check(absf(clock.time_at(a.leg, a.metres) - t) < 0.001, "map inverse %s" % t)
	var plan := {"legs": [leg], "departure": 15, "arrival": 18, "weather": "rain", "seat": "rail_saloon",
			"film": false, "seconds": 7200.0}
	check(j.start(plan), "start journey " + j.error)
	if j.leg < 0:
		quit(1)
		return
	var hr: Node = main.env.host.system("motorway")
	hr.tick(0)
	check(hr.going_forward() and f.room_settings.value("carriage") == "rail_saloon", "left seat south")
	check(f.room_settings.value("weather") == "rain" and f.room_settings.value("route_map"), "weather and map")
	hr.act("jump_km", {"km": 25.1})
	hr.tick(0)
	check(absf(hr.current_km() - 25.1) < 0.001, "move from map")
	var when: float = j.elapsed
	j.finish(true)
	check(j.saved().elapsed == when and main.settings.room_layer.is_empty(), "saved without changing base")
	check(j.start(j.saved()), "return")
	hr = main.env.host.system("motorway")
	hr.tick(0)
	check(absf(hr.current_km() - 25.1) < 0.001, "same location")
	j.seek(7200)
	hr.tick(0)
	check(hr.rail().at_station == 20 and hr.timetable.hour == 18 and absf(hr._sun_abs.y) < 0.03, "Tirano sunset")
	check(j.saved().is_empty(), "clear finished journey")
	main.set_environment("void")
	check(j.leg == -1 and main.settings.room_layer.is_empty(), "leave by switching rooms")
	plan.legs.append(back)
	plan.seconds = 10800
	check(j.start(plan), "two legs")
	j.seek(10790)
	hr = main.env.host.system("motorway")
	hr.tick(0)
	check(j.leg == 1 and not hr.going_forward(), "connected train")
	main.set_environment("void")
	await process_frame
	main.open_path("stub://flat_sbs")
	for i in 6:
		await process_frame
	main.player.pause()
	main.player.seek(10.0)
	plan.legs = [leg.duplicate()]
	plan.legs[0].dest = line.names[1]
	plan.seconds = f.remaining()
	plan.film = true
	check(j.start(plan), "fit to remaining test film")
	if j.leg >= 0:
		j._process(1.0)
		check(is_zero_approx(j.elapsed), "film paused")
		main.player.seek(100.0)
		j._process(0)
		check(absf(j.elapsed - 90) < 0.1, "film seek forward")
		main.player.seek(40.0)
		j._process(0)
		check(absf(j.elapsed - 30) < 0.1, "film seek backward")
		main.playback_ended.emit()
		check(j.elapsed == plan.seconds, "arrive with film")
		main.set_environment("void")
	await process_frame
	print("test_journey_planner: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
