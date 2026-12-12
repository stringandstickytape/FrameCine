extends SceneTree

## tools/test_folder_preferences.py supplies multilingual MKVs and isolated storage.
## Without fixtures, replay the open notification on the multilingual test pattern.
const Modes := preload("res://scripts/play/folder_modes.gd")
const Settings := preload("res://scripts/app_settings.gd")
var main: Node3D
var prefs: Node
var checks := 0
var failures := 0
var library := OS.get_environment("PREFERENCE_LIBRARY")
var real := not library.is_empty()


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _open(path: String) -> void:
	if real:
		main.open_path(path)
	else:
		main.current_path = path
		main._publish_file()
	for i in 5:
		await process_frame


func _run() -> void:
	await process_frame
	var f: Node = main.features
	prefs = f.folder_preferences
	check("no test, live, signed URL or embedded credential rules", not Modes.can_save("stub://flat_mono")
			and not Modes.can_save("https://host/video?a=b") and not Modes.can_save("udp://host:123")
			and not Modes.can_save("smb://user:secret@nas/share/name.mp4") and not Modes.can_save(""))
	main.current_path = "smb://nas/media/parent.mkv"
	f.speed.set_speed(1.25)
	prefs.save_current("speed", false)
	check("SMB subfolders", prefs.rule_for("smb://nas/media/kids/one.mkv", "speed").value == 1.25)
	check("folder boundary", prefs.rule_for("smb://nas/media2/kids/one.mkv", "speed").is_empty())
	prefs.clear_current("speed", false)
	main.current_path = "C:\\Series\\film.mkv"
	prefs.save_current("speed", false)
	check("backslash path", prefs.rule_for("C:/Series/one.mkv", "speed").value == 1.25)
	prefs.clear_current("speed", false)
	if not real:
		library = "/videos/Library"
		main.open_path("stub://flat_mono")
	var parent := library.path_join("parent.mkv")
	var one := library.path_join("Series/one.mkv")
	var two := library.path_join("Series/two.mkv")
	var outside := library.get_base_dir().path_join("outside.mkv")
	main.set_environment("dim_room")
	await _open(parent)
	main.player.select_audio_track(1)
	f.subtitles.select_track(1)
	f.queue.set_continuous(true)
	f.picture.set_value("brightness", 0.12)
	f.picture.set_steady(false)
	f.hdr.set_value("target_nits", 300.0)
	for group: String in prefs.GROUPS:
		check("save folder " + group, prefs.save_current(group, false))
	f.folder_modes.set_rule(library, "flat_sbs")
	f.picture.reset()
	f.picture.set_steady(true)
	f.hdr.reset()
	main.set_environment("void")
	f.queue.set_continuous(false)
	f.languages.forget()
	f.subtitles.set_enabled(false)
	f.speed.set_speed(0.75)
	var defaults: String = main.settings._cfg.encode_to_text()
	await _open(one)
	check("inherited speed on player", f.speed.speed == 1.25 and main.player.speed == 1.25)
	check("both tracks selected by language", main.player.source.get_audio_track() == 1 and f.subtitles.track == 1
			and f.languages.audio_language == "ja" and f.languages.subtitle_language == "fr")
	check("inherited room and queue", main.env_id == "dim_room" and f.queue.continuous)
	check("room before picture", is_equal_approx(f.picture.values.brightness, 0.12) and not f.picture.steady
			and f.hdr.values.target_nits == 300.0)
	if real:
		check("projection coexists", main.mode_source == "folder" and main.mode.to_id() == "flat_sbs")
		check("continuous play advances", f.queue.on_ended() and f.up_next.active and f.up_next.next_path == two)
		f.up_next.cancel()
	var disk := ConfigFile.new()
	disk.parse(main.settings._cfg.encode_to_text())
	var original := ConfigFile.new()
	original.parse(defaults)
	for pair: Array in [["view", "environment"], ["language", "audio"], ["queue", "continuous"],
			["subtitles", "enabled"], ["picture_dim_room", "brightness"], ["hdr", "tone_map"]]:
		check("default unchanged " + pair[1], disk.get_value(pair[0], pair[1], "absent")
				== original.get_value(pair[0], pair[1], "absent"))

	f.speed.set_speed(1.5)
	prefs.save_current("speed", false)
	f.speed.set_speed(2.0)
	f.queue.set_continuous(false)
	prefs.save_current("speed", true)
	prefs.save_current("continuous", true)
	f.picture.set_value("brightness", -0.1)
	prefs.save_current("picture", true)
	main.player.select_audio_track(0)
	f.subtitles.set_enabled(false)
	prefs.save_current("languages", true)
	main.set_environment("void")
	prefs.save_current("room", true)
	if real:
		main.settings.set_file_mode(one, "flat_mono")
		var saved := Settings.new()
		saved._store.path = library.path_join("rules.cfg")
		saved._cfg = main.settings._cfg
		saved._dirty = true
		saved.save_if_dirty()
		var fresh := Settings.new()
		fresh._store.path = saved._store.path
		fresh.load_file()
		main.settings._cfg = fresh._cfg
		check("file rule on disk", prefs.rule_for(one, "speed").value == 2.0)
	await _open(two)
	check("sibling gets deepest speed", f.speed.speed == 1.5 and prefs.active.speed.folder == library + "/Series/")
	check("other groups still inherited", f.queue.continuous and main.env_id == "dim_room" and f.subtitles.track == 1
			and main.player.source.get_audio_track() == 1 and is_equal_approx(f.picture.values.brightness, 0.12))
	await _open(one)
	check("file speed and stop win", prefs.active.speed.file and f.speed.speed == 2.0 and not f.queue.continuous
			and not f.queue.on_ended())
	check("file room and picture win", main.env_id == "void" and is_equal_approx(f.picture.values.brightness, -0.1))
	check("file languages win", main.player.source.get_audio_track() == 0 and not f.subtitles.enabled)
	if real:
		check("file projection wins", main.mode_source == "file" and main.mode.to_id() == "flat_mono")
		await _panel()
	for group: String in prefs.GROUPS:
		prefs.clear_current(group, true)
	await _open(one)
	check("clear file falls back", f.speed.speed == 1.5 and f.queue.continuous and f.subtitles.track == 1)
	prefs.clear_current("speed", false)
	check("clear child reveals parent", prefs.rule_for(one, "speed").value == 1.25)
	await _open(outside)
	check("session speed, queue and usual room back", f.speed.speed == 0.75 and not f.queue.continuous
			and main.env_id == "void")
	check("usual picture and HDR back", f.picture.steady and f.picture.values.brightness == 0.0
			and f.hdr.values.target_nits == 203.0)
	check("usual languages back", f.languages.audio_languages.is_empty() and not f.subtitles.enabled)
	var bad := {library + "/": 8.0}
	main.settings.set_value(prefs.SECTION, "speed", bad)
	main.settings.set_value(prefs.SECTION, "room", {library + "/": "missing_room"})
	await _open(parent)
	check("invalid speed and missing room ignored", f.speed.speed == 0.75 and main.env_id == "void"
			and prefs.unavailable_room == "missing_room" and f.queue.continuous)
	main.close_media()
	check("stop clears temporary rules", prefs.active.is_empty() and not f.queue.continuous and f.picture.steady)
	print("test_folder_preferences: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _panel() -> void:
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.PICTURE)
	pane.show_section("Folder preferences")
	for i in 7:
		await process_frame
	var card: Control = pane.picture.preferences
	check("file winner and folder visible", card.summary.is_visible_in_tree() and card.summary.text.contains("this file")
			and card.folder.text.contains("Series/") and card.clear_file.visible and card.clear_folder.visible)
	if OS.has_environment("PREFERENCE_SHOT"):
		await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.resize(1000, roundi(1000.0 * shot.get_height() / shot.get_width()), Image.INTERPOLATE_LANCZOS)
		shot.save_png(OS.get_environment("PREFERENCE_SHOT"))
