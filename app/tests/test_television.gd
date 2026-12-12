extends SceneTree

const Index := preload("res://scripts/library/library_index.gd")
const Fixture := preload("res://tests/library_fixture.gd")
var main: Node3D
var files: Node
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


func listed() -> void:
	var end := Time.get_ticks_msec() + 10000
	for i in 3:
		await process_frame
	while files.is_busy() and Time.get_ticks_msec() < end:
		await process_frame


func _run() -> void:
	await process_frame
	Index.root_override = OS.get_user_data_dir().path_join("tv-%d" % Time.get_ticks_usec())
	Fixture.make(Index.root())
	var show := Index.root().path_join("TV Shows/Harbour Lights (2011)")
	var season := show.path_join("Season 01")
	var regular := Index.series(show, {})
	check(regular.size() == 6 and regular[-1].special and regular[-2].label == "S02E01-E02", "one file per entry, specials last")
	var special: String = regular[-1].path
	Fixture._text(show, "Specials/" + special.get_file().get_basename() + ".nfo",
			"<episodedetails><season>0</season><episode>1</episode><displayseason>1</displayseason><displayepisode>4</displayepisode></episodedetails>")
	var alternate := Index.series(show, {"display": true})
	check(alternate[3].path == special and alternate[4].label == "S01E10", "alternate special placement")
	var resume: Node = main.features.resume
	resume.mark_watched(regular[2].path)
	var history: Array[Dictionary] = resume.recent_entries()
	check(Index.next_episodes(history)[0].path == regular[3].path, "Home defaults to regular order")
	check(Index.next_episodes(history, 3, {"display": true, "specials": true})[0].path == special, "Home follows options")
	main.set_environment("void")
	main.ui.show_panel()
	files = main.ui.ui.files
	files.open_folder(season)
	await listed()
	var view: RefCounted = files._library_view
	check(view._remaining.text == "88 min remaining · 1 with unknown length", "unknown length " + view._remaining.text)
	resume._cfg.set_value(regular[1].key, "position", 600.0)
	resume._cfg.set_value(regular[1].key, "duration", 2700.0)
	resume._cfg.set_value(regular[1].key, "path", regular[1].path)
	resume.mark_watched(regular[0].path)
	view._set_series_option(true, "spoilers")
	await listed()
	check(view._remaining.text == "35 min remaining · 1 with unknown length", "subtract progress " + view._remaining.text)
	check(view._hidden[regular[1].key] and not view._hidden[regular[0].key], "hide only unwatched")
	check(view._next_path == regular[1].path and view._sleep_buttons[3].visible, "next available plus three-file timer")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 5:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	check(not view._episode_actions.visible, "compact controls")
	view._more.button_pressed = true
	check(view._episode_actions.visible, "show timers")
	var q: Node = main.features.queue
	q.set_shuffle(true)
	q.set_repeat("one")
	main.features.sleep.set_then("pause")
	view._sleep_buttons[2].pressed.emit()
	await listed()
	check(main.current_path == regular[1].path and main.playlist == [regular[1].path, regular[3].path, regular[4].path],
			"skip watched and cross seasons " + str(main.playlist))
	check(not q.shuffle and q.repeat == "off", "ordered series")
	check(main.features.sleep.files_left == 2 and main.auto_advance, "two episode sleep")
	main.next_file()
	await listed()
	check(main.current_path == regular[3].path and main.features.sleep.holds_auto_advance(), "hold advance on second file")
	main.features.sleep.cancel()
	main.next_file()
	await listed()
	check(main.current_path == regular[4].path, "next season double episode")
	main.open_path("stub://flat_sbs")
	check(q.shuffle and q.repeat == "one", "restore queue preferences")
	q.set_shuffle(false)
	q.set_repeat("off")
	files.open_folder(show)
	await listed()
	view._set_series_option(true, "display")
	await listed()
	view._set_series_option(true, "specials")
	await listed()
	check(files.series_options().specials and files.series_options().display, "options persist")
	view._sleep_buttons[0].pressed.emit()
	await listed()
	check(main.playlist.has(special) and main.playlist.find(special) < main.playlist.find(regular[3].path), "play in display order")
	files.open_folder(show.path_join("Specials"))
	await listed()
	view._set_series_option(false, "specials")
	await listed()
	check(view._next_path == special and not view._sleep_buttons[2].visible, "explicit special stays playable")
	view._sleep_buttons[0].pressed.emit()
	await listed()
	check(main.playlist == [special], "explicit specials stay separate")
	Index.root_override = ""
	print("test_television: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
