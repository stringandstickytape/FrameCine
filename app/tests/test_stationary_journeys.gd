extends "res://tests/env_builder_harness.gd"

const Comfort := preload("res://scripts/comfort/accessibility.gd")


func run_tests() -> void:
	test_name = "test_stationary_journeys"
	for id in ["garden_drive", "m1_grand_tour"]:
		var result := EnvDoc.load_file("res://environments/%s.env.json" % id)
		var room: Node3D = EnvRoom.new()
		room.doc = result.doc
		root.add_child(room)
		await process_frame
		var host: Node = room.host
		host.auto = false
		var road: Node = host.system("motorway")
		host.snapshot_override = {"open": true, "playing": true, "position": 40.0, "duration": 2700.0}
		for i in 30:
			host.step(0.1)
		check(id + " is moving", road.speed_mph() > 0.1)
		var distance: float = road._s
		road._lightning = 0.8
		Comfort.reduced = true
		for i in 10:
			host.step(0.1)
		check(id + " stays at the same point", road._s == distance and is_zero_approx(road.speed_mph()))
		check(id + " lightning cleared", is_zero_approx(road._lightning))
		Comfort.reduced = false
		for i in 10:
			host.step(0.1)
		check(id + " resumes", road.speed_mph() > 0.1 and road._s != distance)
		room.queue_free()
		await process_frame
