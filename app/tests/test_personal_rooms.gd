extends SceneTree

const Store := preload("res://scripts/config_store.gd")
const Editor := preload("res://scripts/assistant/room_editor.gd")
const Room := preload("res://scripts/assistant/assistant_room.gd")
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
	var rooms: Node = f.personal_rooms
	var rs: Node = f.room_settings
	rooms.store = Store.new(OS.get_user_data_dir().path_join("personal-%d.cfg" % Time.get_ticks_usec()))
	main.set_environment("bookshop_loft")
	check(main.env_id == "bookshop_loft", "open bookshop")
	rs.set_value("rain", "clear")
	main.set_room_light(0.8)
	var ambient: float = f.env_audio.environment_db
	var original_windows: Array = f.real_windows.windows.duplicate(true)
	check(rooms.save_as("Rainy reading"), "save stock copy " + rooms.error)
	check(not rooms.save_as(" rainy reading ") and not rooms.save_as("   "), "reject duplicate and blank")
	check(rs.set_value("rain", "drizzle") == "" and rs.set_value("lamps", "emerald_banker") == "", "weather and lamps")
	main.set_room_light(0.35)
	f.env_audio.set_environment_db(-22.0)
	f.env_audio.set_dip(0.25)
	f.time_of_day.set_mode("dusk")
	f.real_windows.restore({"id": "desk", "name": "Desk", "center": [0, 1, -2], "yaw": 0.0, "size": [1, 1, 1], "on": false})
	f.seat.set_nudge(Vector3(0.1, 0, 0.05))
	check(rooms.save_as("Rainy reading", true), "update personal room")
	check(rooms.save_as("Evening"), "save second variant")
	rs.set_value("rain", "steady")
	main.set_room_light(0.7)
	f.real_windows.remove("desk")
	check(rooms.save_as("Evening", true), "update separate copy")
	rooms.original()
	check(rooms.active == "" and main.settings.room_layer.is_empty(), "close overlay")
	check(rs.value("rain") == "clear" and rs.value("lamps") == "warm_amber" and is_equal_approx(main.room_light, 0.8), "original bookshop intact")
	check(is_equal_approx(f.env_audio.environment_db, ambient) and f.real_windows.windows == original_windows and f.time_of_day.mode == "night", "shared state restored")
	rooms._cfg.clear()
	rooms.store.load_into(rooms._cfg)
	check(rooms.names().size() == 2 and rooms.use("Rainy reading"), "reopen from disk " + rooms.error)
	check(rs.value("rain") == "drizzle" and rs.value("lamps") == "emerald_banker" and is_equal_approx(main.room_light, 0.35), "rain light and lamps")
	check(f.seat.nudge.is_equal_approx(Vector3(0.1, 0, 0.05)), "seat offsets restored")
	check(is_equal_approx(f.env_audio.environment_db, -22.0) and is_equal_approx(f.env_audio.dip, 0.25)
			and f.time_of_day.mode == "dusk" and f.real_windows.windows.size() == original_windows.size() + 1, "sound, time and windows")
	main.open_path("stub://flat_mono")
	check(rooms.active == "Rainy reading" and rs.value("rain") == "drizzle", "file change retains variant")
	check(rooms.use("Evening") and rs.value("rain") == "steady" and f.real_windows.windows == original_windows, "switch variants")
	main.set_environment("night_sleeper_1929")
	check(rooms.active.is_empty() and rooms.save_as("Midnight sleeper"), "switch to sleeper")
	check(rs.set_value("snowfall", "storm") == "" and rs.set_value("night_lamp", "off") == "", "sleeper edits")
	check(rooms.save_as(rooms.active, true), "save sleeper")
	main.set_environment("cinema")
	check(rooms.save_as("Back row"), "save cinema")
	var seat := mini(3, f.seat.seats().size() - 1)
	f.seat.choose_seat(seat)
	check(seat >= 0 and rooms.save_as("Back row", true), "save seat")
	check(rooms.use("Midnight sleeper") and rs.value("snowfall") == "storm" and rs.value("night_lamp") == "off", "sleeper restored")
	check(rooms.use("Back row") and f.seat.seat == seat, "cinema seat restored")
	main.set_environment("dim_room")
	check(rooms.save_as("Desk lamp"), "copy for a placement")
	var editor := Editor.new()
	editor.perf_after_change = false
	root.add_child(editor)
	var recipe := "user://recipes/Personal test.room.json"
	var existed := FileAccess.file_exists(recipe)
	var result := await editor.apply("patch", {"schema": 3, "name": "Personal test", "parts": [
			{"type": "box", "name": "Plinth", "size": [0.2, 0.3, 0.2], "position": [1.0, 0.8, -1.5]}]}, "place")
	check(result.ok and main.env.get_script() == Room and main.env_id == "dim_room", "object preview " + str(result.get("error", "")))
	check(FileAccess.file_exists(recipe) == existed and rooms.save_as(rooms.active, true), "no source recipe written")
	rooms.original()
	check(main.env.get_script() != Room, "original has no plinth")
	rooms._cfg.clear()
	rooms.store.load_into(rooms._cfg)
	check(rooms.use("Desk lamp") and main.env.get_script() == Room and main.env.doc.parts[0].name == "Plinth", "restore object placement " + rooms.error)
	check(not rooms.use("missing") and rooms.active == "Desk lamp", "invalid room does not switch")
	check(rooms.remove("Desk lamp") and rooms.active == "" and rooms.names().size() == 4, "remove active copy only")
	rooms.use("Rainy reading")
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.ROOM)
	pane.show_section("Personal rooms")
	for i in 6:
		await process_frame
	check(pane.room.personal.choices.is_visible_in_tree() and pane.room.personal.choices.get_child_count() == 4, "personal room controls")
	if OS.get_environment("OUTPUT_SHOT") != "":
		await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	result = await editor.apply("patch", {"schema": 3, "name": "Personal test", "parts": [
			{"type": "box", "name": "Book", "size": [0.1, 0.05, 0.2], "position": [1.0, 0.8, -1.5]}]}, "place book")
	check(result.ok and rs.value("rain") == "drizzle" and rooms.save_as("Rainy reading", true), "weather with object")
	check(rooms.use("Rainy reading") and rs.value("lamps") == "emerald_banker" and main.env.doc.parts[0].name == "Book",
			"reopen decorated bookshop")
	rooms.original()
	check(rs.value("rain") == "clear" and main.env.get_script() != Room, "original stays dry and undecorated")
	main.set_environment("void")
	check(f.real_windows.windows == original_windows and not f.real_windows.temporary_layout, "windows restored on exit")
	print("test_personal_rooms: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
