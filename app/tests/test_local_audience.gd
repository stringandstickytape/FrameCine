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
	var a: Node = f.audience
	main.set_environment("cinema")
	main.ui.hide_panel()
	check(a.mode == 0 and a.heads == null, "empty by default")
	check(a.available(), "auditorium")
	a.select(1)
	if a.heads == null:
		check(false, "build batches")
		quit(1)
		return
	check(a.places.size() > 2 and a.places.size() <= 16, "bounded count")
	var tris := 0
	for batch: MultiMeshInstance3D in [a.bodies, a.heads]:
		var mesh: Mesh = batch.multimesh.mesh
		check(mesh.get_surface_count() == 1, "one surface")
		tris += mesh.surface_get_array_index_len(0) / 3
	print("Owl geometry %d x %d triangles" % [a.places.size(), tris])
	check(tris < 1600, "geometry")
	var safe := true
	for place: Transform3D in a.places:
		safe = safe and place.origin.length() > 1.8 and absf(place.origin.x) > 0.85 + maxf(-place.origin.z, 0.0) * 6.0 / 13.8
	check(safe, "screen sight lines")
	a.pose(1.0, 6900, 1)
	check(a.moving > 0, "settling")
	var quiet := _measure(a, 1)
	var concert := _measure(a, 2)
	check(quiet > 0.01 and quiet < 0.12 and concert > 3.0 * quiet and concert < 0.7, "relative motion")
	a.pose(90, 6900, 0)
	check(a.moving == 0, "reduced motion")
	a.pose(6928, 6900, 1)
	var n: int = a.heads.multimesh.visible_instance_count
	check(n > 0 and n < a.places.size(), "leaving")
	a.pose(6960, 6900, 1)
	check(a.bodies.multimesh.visible_instance_count == 0, "empty by end")
	a.pose(120, 6900, 1)
	check(a.heads.multimesh.visible_instance_count == a.places.size(), "seek back")
	if OS.get_environment("OUTPUT_SHOT") != "":
		var cam := Camera3D.new()
		main.env.add_child(cam)
		var at: Transform3D = a.places[2]
		cam.position = at * Vector3(0.8, 1.24, -1.48)
		cam.look_at(at * Vector3(0, 0.96, 0))
		cam.make_current()
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("OUTPUT_SHOT"))
		cam.position = Vector3(0, 1.3, 0)
		cam.look_at(Vector3(3.5, 0.8, -5.0))
		for m in [0, 1, 2]:
			a.select(m)
			a.set_process(false)
			var times := []
			for frame in 24:
				var start := Time.get_ticks_usec()
				if m > 0:
					a.pose(74.0 + frame / 24.0, 6900, 1)
				await RenderingServer.frame_post_draw
				if frame > 3:
					times.append((Time.get_ticks_usec() - start) / 1000.0)
			times.sort()
			print("Owl frame mode %d median %.3f ms p95 %.3f ms" % [m, times[10], times[18]])
	a.select(1)
	var old: Vector3 = a.places[0].origin
	f.seat.choose_seat(f.seat.seats().find(old))
	var clear := true
	for place: Transform3D in a.places:
		clear = clear and place.origin.distance_to(old) >= 1.8
	check(clear, "free viewer seat")
	main.set_environment("void")
	check(a.heads == null and not a.is_processing(), "no audience elsewhere")
	main.set_environment("cinema")
	check(a.heads != null, "back in the cinema")
	a.select(0)
	check(a.heads == null and not a.is_processing(), "immediate off")
	main.set_environment("void")
	await process_frame
	print("test_local_audience: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))


func _measure(a: Node, mode: int) -> float:
	a.select(mode)
	var active := 0
	var start := Time.get_ticks_usec()
	for step in 2880:
		a.pose(60.0 + step / 24.0, 6900.0, 1.0)
		active += a.moving
	var fraction: float = float(active) / (2880 * a.places.size())
	print("Owl mode %d active %.3f average %.2f us" % [mode, fraction, (Time.get_ticks_usec() - start) / 2880.0])
	return fraction
