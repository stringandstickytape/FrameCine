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
	main.set_environment("void")
	main.open_path("stub://flat_mono")
	main.player.pause()
	main.ui.show_panel()
	var ui: Node = main.ui.ui
	var out := OS.get_environment("PLAYER_SNAPSHOTS")
	var prior := {}
	for spec: Array in [["quick", ui.Tab.QUICK], ["picture", ui.Tab.PICTURE], ["privacy", ui.Tab.SYSTEM]]:
		ui.show_tab(spec[1])
		if spec[0] == "privacy":
			ui.show_section("Privacy")
		for frame in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		check(ui.current_tab == spec[1] and ui.tabs[spec[1]].is_visible_in_tree(), "active tab")
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		check(shot != null and shot.get_width() >= 500 and shot.get_height() >= 400, "resolution")
		if shot == null:
			continue
		var key := hash(shot.get_data())
		check(not prior.has(key), "distinct tab")
		prior[key] = true
		var low := 1.0
		var high := 0.0
		for y in range(0, shot.get_height(), 6):
			for x in range(0, shot.get_width(), 6):
				var value := shot.get_pixel(x, y).get_luminance()
				low = minf(low, value)
				high = maxf(high, value)
		check(high - low > 0.3, "nonblank " + spec[0])
		check(not out.is_empty() and shot.save_png(out.path_join(spec[0] + ".png")) == OK, "save " + spec[0])
	print("test_tablet_snapshots: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
