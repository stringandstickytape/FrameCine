extends SceneTree

const Media := preload("res://scripts/play/moved_media.gd")
const FileKey := preload("res://scripts/play/file_key.gd")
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


func data(path: String, change := false) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	var bytes := PackedByteArray()
	bytes.resize(1024 * 1024)
	bytes.fill(17)
	if change:
		bytes[524288] = 89
	f.store_buffer(bytes)
	f.close()


func select(path: String) -> void:
	files.open_folder(path.get_base_dir())
	for i in 300:
		await process_frame
		if not files._busy and files.row_button(path.get_file()) != null:
			break
	files._history_button.button_pressed = true
	var row: Button = files.row_button(path.get_file())
	if row:
		row.pressed.emit()
	check(files._move_button.visible and files._history_path == path, "selected " + path.get_file())


func probe() -> void:
	files._move_button.pressed.emit()
	for i in 300:
		await process_frame
		if not files._move_button.disabled:
			break


func _run() -> void:
	await process_frame
	main.set_environment("void")
	main.ui.show_panel()
	files = main.ui.ui.files
	var settings: RefCounted = main.settings
	var r: Node = main.features.resume
	var folder := OS.get_user_data_dir().path_join("moves-%d" % Time.get_ticks_usec())
	var old := folder.path_join("Episode One.mkv")
	var new_path := folder.path_join("season/Renamed.mkv")
	var copy := folder.path_join("Copy.mkv")
	DirAccess.make_dir_recursive_absolute(new_path.get_base_dir())
	data(old)
	data(copy)
	for path in ["smb://nas/f.mkv", "https://example.invalid/a.mp4", "//nas/share/f.mkv", "\\\\nas\\share\\file", "relative.mp4", "stub://flat_mono"]:
		check(Media.probe(path, {}).state == "unreadable", "reject " + path)
	var original := Media.probe(old, {})
	var key: String = original.key
	var target := FileKey.key_for_size(new_path, 1024 * 1024)
	var records := {key: original.record}
	check(Media.probe(copy, records).state == "copy", "a copy cannot take over an existing file")
	var duplicate := Media.probe(copy, {})
	records[duplicate.key] = duplicate.record
	check(Media.snapshot(settings).is_empty(), "no background index")
	r.mark_watched(old)
	r._cfg.set_value(key, "path", old)
	r._cfg.set_value(key, "position", 234.0)
	r._cfg.set_value(key, "duration", 700.0)
	settings.set_file_mode(old, "flat_sbs")
	settings.set_value("zoom_files", key, [1.5, 0.1, 0.0])
	settings.set_value("subtitle_delay_files", key + "_1_drift", {"delay": 0.2})
	settings.set_value("folder_preferences", key, {"speed": 1.5})
	settings.set_value("resume", "last_episode", old)
	main.features.bookmarks._memory[key] = [{"time": 102.0, "note": "Cave"}]
	await select(old)
	files._move_button.pressed.emit()
	files._history_mode(false)
	await process_frame
	check(files._proposal.is_empty() and Media.snapshot(settings).is_empty(), "cancel ignores a late result")
	await select(old)
	await probe()
	check(files._proposal.get("state") == "new" and Media.snapshot(settings).is_empty(), "first check only proposes")
	await probe()
	check(Media.snapshot(settings).has(key), "remember confirmed")
	check(DirAccess.rename_absolute(old, new_path) == OK, "renamed in fixture")
	check(Media.probe(new_path, records).state == "ambiguous", "duplicate remembered fingerprints refused")
	var match_result := Media.probe(new_path, Media.snapshot(settings))
	check(match_result.state == "match", "unique missing original")
	settings.set_value("horizon_files", target, [2.0, 1.0])
	check(Media.apply(main, match_result) == "conflict" and r.entry_by_key(key).watched, "keep conflicting preferences")
	settings.set_value("horizon_files", target, null)
	r.mark_watched(new_path)
	check(Media.apply(main, match_result) == "conflict" and r.entry_by_key(key).watched, "keep conflicting history")
	r.mark_watched(new_path, false)
	main.features.bookmarks._memory[target] = [{"time": 1.0}]
	check(Media.apply(main, match_result) == "bookmarks", "keep other bookmarks")
	main.features.bookmarks._memory.erase(target)
	await select(new_path)
	await probe()
	data(new_path, true)
	await probe()
	check(r.entry_by_key(key).watched and r.entry_by_key(target).is_empty(), "same size, changed middle before confirmation")
	data(new_path)
	await select(new_path)
	await probe()
	check(files._proposal.get("state") == "match", "confirmation shows missing original")
	check(files._move_note.text.get_slice("\n", 0).contains(old.get_file()), "old filename before the long path")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	await probe()
	check(not files._history_panel.visible and r.entry_by_key(key).is_empty(), "confirmation closes and removes old cache key")
	check(r.entry_for(new_path).watched and r.position_for(new_path) == 234.0 and r.entry_for(new_path).path == new_path, "completion and replay")
	check(settings.get_file_mode(new_path) == "flat_sbs" and settings.get_file_mode(old) == "", "viewing mode")
	check(settings.get_value("zoom_files", target, []) == [1.5, 0.1, 0.0]
			and settings.get_value("subtitle_delay_files", target + "_1_drift", {}) == {"delay": 0.2}, "zoom and subtitle drift")
	check(settings.get_value("folder_preferences", target, {}) == {"speed": 1.5}, "file exception")
	check(main.features.bookmarks._memory.get(target, []) == [{"time": 102.0, "note": "Cave"}], "scene bookmarks")
	check(settings.get_value("resume", "last_episode", "") == new_path and Media.snapshot(settings).keys() == [target], "shortcut and next move")
	await select(new_path)
	await probe()
	await probe()
	check(Media.snapshot(settings).is_empty() and r.position_for(new_path) == 234.0, "forget fingerprint only")
	check(main.features.bookmarks.copy_for_move(target, key), "identical bookmarks allow a return move")
	print("test_moved_media: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
