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
	main.set_environment("void")
	f.resume.mode = "off"
	var p: Node = main.player
	var repeats := maxi(1, OS.get_environment("PLAYER_SWITCHES").to_int())
	var paths := ["stub://flat_mono", "stub://flat_sbs", "stub://360_mono"]
	var baseline := 0
	for i in repeats:
		var before: int = p.opening_id()
		var path: String = paths[i % paths.size()]
		main.open_path(path)
		var want := 20.0 + float(i % 100)
		p.seek(want)
		p.pause()
		for frame in 5:
			await process_frame
		check(p.opening_id() > before and main.current_path == path and p.source.path == path, "identity %d" % i)
		check(not p.is_settling() and not p.is_playing() and absf(p.get_position() - want) < 0.01, "seek %d" % i)
		p.play()
		await process_frame
		check(p.is_playing(), "restart %d" % i)
		main.close_media()
		for frame in 3:
			await process_frame
		check(not p.has_source() and main.current_path == "", "close %d" % i)
		if i == 5:
			baseline = get_node_count()
	if baseline > 0:
		check(get_node_count() <= baseline + 5, "bounded scene tree after warmup")
	print("switches=%d nodes=%d baseline=%d" % [repeats, get_node_count(), baseline])
	print("test_switches: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
