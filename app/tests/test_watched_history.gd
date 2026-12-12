extends SceneTree

const Resume := preload("res://scripts/play/resume.gd")
const FileKey := preload("res://scripts/play/file_key.gd")
const Library := preload("res://scripts/library/library_index.gd")
const Fixture := preload("res://tests/library_fixture.gd")
const Store := preload("res://scripts/config_store.gd")
var main: Node3D
var count := 0
var failed := 0
var folder := ""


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


func _reader() -> Resume:
	var reader := Resume.new()
	reader.main = main
	reader._store = Store.new(folder.path_join("resume.cfg"))
	reader._watched_store = Store.new(folder.path_join("watched.cfg"))
	reader._load_history()
	return reader


func _run() -> void:
	folder = OS.get_user_data_dir().path_join("history-%d" % Time.get_ticks_usec())
	Library.root_override = folder
	Fixture.make(folder)
	var season := folder.path_join("TV Shows/Harbour Lights (2011)/Season 01")
	var first := season.path_join("Harbour Lights - S01E01 - The Long Tide.mkv")
	var key := FileKey.key(first)
	var legacy := ConfigFile.new()
	legacy.set_value(key, "path", first)
	legacy.set_value(key, "duration", 2700.0)
	legacy.set_value(key, "updated", 10)
	legacy.set_value(key, "finished", true)
	check(legacy.save(folder.path_join("resume.cfg")) == OK, "seed old cache")
	var r := _reader()
	check(r.entry_by_key(key).watched and not r._cfg.has_section(key), "migrated")
	# Exercise the real recording and pruning paths without refreshing the tablet for each file.
	main.open_path("stub://flat_mono")
	await process_frame
	for i in 501:
		r._path = "stub://other_%d" % i
		r._key = FileKey.key(r._path)
		r._last_pos = 70.0
		r._last_duration = 600.0
		r._record()
	check(r._cfg.get_sections().size() == 500, "resume positions bounded")
	r.save_if_dirty()
	r.free()
	r = _reader()
	check(r.entry_for(first).finished and r.entry_for(first).duration == 2700.0, "old completion survives reload")
	var next := Library.next_episodes(r.recent_entries())
	check(next.size() == 1 and next.front().path.contains("S01E02"), "next episode after 501 other files")
	r._key = key
	r._path = first
	r._last_duration = 2700.0
	r._last_pos = 200.0
	r._record()
	check(r.entry_for(first).watched and r.position_for(first) == 200.0, "rewatch keeps completion")
	r.remove_from_continue(first)
	r.save_now()
	check(r.position_for(first) == 200.0 and not r.continue_watching(501).any(func(e): return e.path == first),
			"hide survives autosave, keeps position")
	r.free()
	r = _reader()
	check(r.entry_for(first).hidden and r.entry_for(first).watched, "hidden and watched survive restart")
	r.mark_watched(first)
	check(r.position_for(first) == 0.0 and r.entry_for(first).finished, "manual completion")
	r.mark_watched(first, false)
	r.save_if_dirty()
	r.free()
	r = _reader()
	check(r.entry_for(first).is_empty(), "manual unwatch survives restart")
	r._key = key
	r._path = first
	r._last_duration = 2700.0
	r._last_pos = 2680.0
	r._record()
	check(r.entry_for(first).watched, "automatic completion")
	r.mark_watched(first, false)
	r.save_now()
	check(r.entry_for(first).is_empty(), "manual unwatch beats shutdown record")
	r.free()

	var live: Node = main.features.resume
	var files: Node = main.ui.ui.files
	live._cfg.set_value(key, "path", first)
	live._cfg.set_value(key, "title", "The Long Tide")
	live._cfg.set_value(key, "position", 200.0)
	main.settings.set_value("resume", "last_episode", first)
	main.ui.show_panel()
	files.open_home()
	await process_frame
	files._history_button.button_pressed = true
	files.row_button("").pressed.emit()
	check(files._remove_continue.visible and files._history_path == first, "Home offers removal")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	files._remove_continue.pressed.emit()
	check(not str(files.row_texts()).contains("The Long Tide") and files.row_button("Last episode: ") == null,
			"no fallback Home row after hiding")
	check(live.position_for(first) == 200.0 and main.current_path == "stub://flat_mono", "selection keeps playback")
	Library.root_override = ""
	print("test_watched_history: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
