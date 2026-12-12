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
	var S := preload("res://scripts/env/period_screenings.gd")
	var room := preload("res://scripts/env/env_room.gd")
	var path := OS.get_user_data_dir().path_join("Period S01E03 (1965).mkv")
	check(S.programme(path).year == 1965, "filename year")
	var file := FileAccess.open(path.get_basename() + ".nfo", FileAccess.WRITE)
	file.store_string("<episodedetails><aired>1966-12-12</aired><title>Test</title></episodedetails>")
	file.close()
	check(S.programme(path) == {"episode": true, "year": 1966}, "broadcast date beats filename")
	check(S.programme("smb://server/share/Test (1937)/Film.mkv").year == 1937, "network folder without probing")
	check(S.programme("https://example.org/1962.mp4?year=1987").year == 0, "ignore web identifiers")
	check(S.programme("/films/No date 2160p.mp4").year == 0, "no guess")
	main.set_environment("void")
	main.open_path("stub://flat_sbs")
	for i in 6:
		await process_frame
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.ROOM)
	pane.show_section("Period screenings")
	for i in 4:
		await process_frame
	var panel: Node = pane.room.screenings
	var r: RefCounted = panel.rooms
	check(panel.is_visible_in_tree() and panel.options.get_child_count() == 2, "period panel")
	check(r.suggestions(1966, true)[0] == "tv_1966", "period living room for television")
	check(r.suggestions(1928, false)[0] == "atmospheric_1928", "picture palace")
	check(r.suggestions(1993, true).has("pillow_fort_1993"), "alternate domestic screening")
	if OS.get_environment("OUTPUT_SHOT") != "":
		await RenderingServer.frame_post_draw
		main.ui.panel.viewport.get_texture().get_image().save_png(OS.get_environment("OUTPUT_SHOT"))
	check(main.env_id == "void" and not r.choose("not-installed"), "no automatic switch")
	check(r.choose("tv_1966"), "rent set")
	var p: Node = main.env.host.system("presentation")
	p.tick(0.1)
	check(not p.picture_on() and not p.attached and p.speaker_now == "none", "modern picture and audio")
	r.picture(2)
	check(p.picture_on() and p.attached and p.speaker_now == "telly", "full television")
	var snow: float = p.value("snow")
	var ratio: float = p.value("tube")
	r.picture(1)
	check(p.value("tube") == ratio and p.value("aspect_mode") == "letterbox", "preserve set dimensions")
	check(p.attached and p.speaker_now == "none" and is_equal_approx(p.value("snow"), 0.25 * snow), "light treatment")
	r.picture(0)
	check(not p.attached and main.screen.get_node("Flat").material_override == main.screen.material, "restore original material")
	r.picture(2)
	check(r.choose("atmospheric_1928"), "picture palace with projection")
	p = main.env.host.system("presentation")
	p.tick(0.01)
	check(p.value("source") == "film" and p.attached, "film print")
	check(room.load_doc(main.env.document).systems.size() + 1 == main.env.doc.systems.size(), "shared room untouched")
	main.set_environment("void")
	await process_frame
	print("test_period_screenings: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
