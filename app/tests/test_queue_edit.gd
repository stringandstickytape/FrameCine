extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Saved := preload("res://scripts/play/saved_queues.gd")
const Queue := preload("res://scripts/play/play_queue.gd")
const Store := preload("res://scripts/config_store.gd")
const Settings := preload("res://scripts/app_settings.gd")
const Factory := preload("res://scripts/video/video_source_factory.gd")

var main: Node3D
var count := 0
var failed := 0


func _init() -> void:
	main = Main.instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func selected(path: String) -> bool:
	return main.current_path == path and main.playlist_index >= 0 and main.playlist[main.playlist_index] == path


func _run() -> void:
	await process_frame
	main.set_environment("void")
	var q: Node = main.features.queue
	var files: Node = main.ui.ui.files
	var all := Factory.list_videos("stub://")
	var initial: Array[String] = all.slice(0, 6)
	var playing := initial[2]
	main.open_path(playing, true, initial)
	await process_frame
	main.ui.show_panel()
	files.open_folder("stub://")
	files._history_mode(true)
	files._select_history({"path": all[6], "text": "Another"})
	files._append_button.pressed.emit()
	check(main.playlist.back() == all[6] and selected(playing), "append via Manage")
	files._history_mode(true)
	files._select_history({"path": all[0], "text": "First"})
	files._next_button.pressed.emit()
	check(selected(playing) and main.playlist[main.playlist_index + 1] == all[0] and main.playlist.size() == 7, "next from before current")
	q.seed_shuffle(17)
	q.set_shuffle(true)
	q.move(main.playlist_index, 0)
	check(selected(playing) and main.playlist_index == 0, "move current while shuffled")
	q.remove(0)
	check(selected(playing) and main.playlist.size() == 7, "remove current blocked")
	q.remove(main.playlist.find(all[3]))
	q.append(all[7])
	q.play_next(all[5])
	check(main.playlist[1] == all[5] and selected(playing), "play next while shuffled")
	var shuffled: Array[String] = main.playlist.duplicate()
	q.jump(1)
	check(main.playlist == shuffled and selected(all[5]), "no reshuffle on jump after edits")
	files.open_folder("queue://")
	files._edit_button.button_pressed = true
	for i in 5:
		await process_frame
	check(files._rows[1].button.has_meta("queue_drag"), "edit controls")
	check(files._rows[1].button.get_parent().get_global_rect().end.x <= main.ui.panel.resolution.x, "all edit buttons in reach")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 5:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	var data: Dictionary = q.snapshot()
	check(Saved.save(main.settings, "Weekend", data), "save named queue")
	check(not Saved.save(main.settings, "Weekend", data), "no silent overwrite")
	var disk := Store.new(OS.get_user_data_dir().path_join("queue-%d.cfg" % Time.get_ticks_usec()))
	check(disk.save(main.settings._cfg) == OK, "write settings fixture")
	var reopened := Settings.new()
	disk.load_into(reopened._cfg)
	var old: Dictionary = reopened.get_value("queue", "session", {})
	check(old == data and Saved.read(reopened).Weekend == data, "snapshot roundtrip")
	q.set_shuffle(false)
	check(selected(all[5]) and not all[3] in main.playlist and all[7] in main.playlist and main.playlist[main.playlist.find(playing) + 1] == all[5], "unshuffle retains edits")
	var plain: Array[String] = main.playlist.duplicate()
	main.open_path(all[8])
	# Recreate the queue node against the freshly loaded settings as at startup.
	main.settings._cfg = reopened._cfg
	var next_run := Queue.new()
	next_run.main = main
	root.add_child(next_run)
	check(next_run.previous_session == old and selected(all[8]), "startup reads queue without autoplay")
	q.previous_session = next_run.previous_session
	next_run.free()
	files._saved_button.pressed.emit()
	files._saved_queues._previous.pressed.emit()
	check(main.playlist == shuffled and q.shuffle and selected(all[5]), "restart restores exact selection and order")
	q.set_shuffle(false)
	check(main.playlist == plain and selected(all[5]), "restart keeps original order too")
	main.open_path(all[9])
	files._saved_button.pressed.emit()
	files._saved_queues._lists.get_child(0).get_child(0).pressed.emit()
	check(main.playlist == shuffled and selected(all[5]), "restore named queue")
	Saved.remove(main.settings, "Weekend")
	check(Saved.read(main.settings).is_empty() and main.playlist == shuffled, "remove save only")
	for p in ["https://host/file.mp4?secret=hidden", "pcwindow://1", "smb://user:pass@host/video.mp4", "/tmp/folder/../outside.mp4"]:
		check(not Saved.allowed(p), "private or invalid path not saved")
	var broken := data.duplicate(true)
	broken.selected = "stub://absent"
	check(not q.restore(broken) and selected(all[5]), "refuse malformed snapshot without mutation")
	q.clear_upcoming()
	check(q.snapshot().paths.size() == main.playlist_index + 1 and selected(all[5]), "clear during shuffle")
	main.close_media()
	main.queue_free()
	for i in 4:
		await process_frame
	print("test_queue_edit: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
