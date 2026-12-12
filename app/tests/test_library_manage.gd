extends SceneTree

const Manage := preload("res://scripts/library/library_manage.gd")
const Index := preload("res://scripts/library/library_index.gd")
const Copy := preload("res://scripts/library/library_copy.gd")
const Hosts := preload("res://scripts/net/network_hosts.gd")
const Fetch := preload("res://scripts/assistant/assistant_fetch.gd")
var main: Node3D
var count := 0
var failed := 0
var events: Array[Dictionary] = []


class Share:
	extends RefCounted
	var content := "episode".to_utf8_buffer()
	func open_read(_p: String) -> int:
		return content.size()
	func close_read() -> void:
		pass
	func read_next(_n: int) -> PackedByteArray:
		return content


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


func write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func wait_for(copy: Node) -> void:
	var end := Time.get_ticks_msec() + 15000
	while copy.busy() and Time.get_ticks_msec() < end:
		await process_frame


func _run() -> void:
	await process_frame
	var folder := OS.get_user_data_dir().path_join("manage-%d" % Time.get_ticks_usec())
	Index.root_override = folder.path_join("Library")
	Index.ensure_root()
	Fetch.free_space_override = 100 * 1024 * 1024 * 1024
	var video := folder.path_join("The River (2011).mkv")
	write(video, "film data")
	write(video.get_basename() + ".en.forced.srt", "English")
	write(video.get_basename() + "-poster.jpg", "cover")
	write(folder.path_join("fanart.png"), "art")
	write(folder.path_join("Different.en.srt"), "other film")
	var copy := Copy.ensure(self)
	copy.event.connect(func(e: Dictionary) -> void: events.append(e))
	main.set_environment("void")
	main.ui.show_panel()
	var files: Node = main.ui.ui.files
	files.open_folder(folder)
	for i in 500:
		await process_frame
		if not files._busy and files.row_button(video.get_file()) != null:
			break
	files._history_button.button_pressed = true
	files.row_button(video.get_file()).pressed.emit()
	check(files._manage_button.visible and not main.player.has_source(), "manage local file without opening")
	files._manage_button.pressed.emit()
	var form: Node = files._library_form
	check(files.is_form_open() and form.data.title == "The River" and form.data.year == "2011", "film title and year %s" % form.data)
	form._fields.plot.pressed.emit()
	check(form._keyboard.visible and not form._body.visible, "keyboard opens for plot")
	form._keyboard.get_field().text = "Wind & water <upstream>"
	form._keyboard._search()
	check(form._body.visible and form.data.plot.ends_with(">"), "plot accepted")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	var film := Index.root().path_join(Manage.destination(form.data))
	form._confirm.pressed.emit()
	await wait_for(copy)
	check(not files.is_form_open() and events.size() > 1 and events[-1].state == "done", "import completed " + str(events) + " " + form._note.text)
	check(FileAccess.get_file_as_string(film) == "film data" and FileAccess.file_exists(video), "source retained")
	var info := Index.details_for(film)
	check(info.get("title") == "The River" and info.get("plot") == "Wind & water <upstream>", "XML escaped metadata")
	check(FileAccess.get_file_as_string(film.get_basename() + ".en.forced.srt") == "English"
			and not FileAccess.file_exists(film.get_base_dir().path_join("Different.en.srt")), "only matching subtitles")
	check(FileAccess.get_file_as_string(film.get_base_dir().path_join("poster.jpg")) == "cover"
			and FileAccess.get_file_as_string(film.get_base_dir().path_join("fanart.png")) == "art", "artwork")
	check(not copy.import_video(Manage.defaults(video)).ok, "existing film protected")
	var changes := Manage.defaults(film)
	var nfo := FileAccess.get_file_as_string(film.get_basename() + ".nfo")
	main.features.resume.mark_watched(film)
	main.settings.set_file_mode(film, "flat_sbs")
	changes.title = "The River Restored"
	changes.year = "2014"
	changes.stem = "../bad"
	check(Manage.edit(main, changes) != "", "refuse traversal")
	changes.stem = "Occupied"
	write(film.get_base_dir().path_join("Occupied.mkv"), "keep")
	check(Manage.edit(main, changes) != "" and FileAccess.file_exists(film), "name collision")
	changes.stem = "Restored"
	var error := Manage.edit(main, changes)
	var renamed: String = changes.source
	check(error == "" and not FileAccess.file_exists(film) and FileAccess.file_exists(renamed), "rename " + error)
	check(Index.title_for(renamed) == "The River Restored (2014)", "corrected film title")
	check(main.features.resume.entry_for(renamed).get("title") == "The River Restored (2014)", "history title follows")
	check(FileAccess.file_exists(renamed.get_basename() + ".en.forced.srt")
			and FileAccess.get_file_as_string(renamed.get_basename() + ".nfo") == nfo, "captions follow, NFO preserved")
	check(main.features.resume.entry_for(renamed).get("watched", false) and main.settings.get_file_mode(renamed) == "flat_sbs",
			"history and settings follow")
	Hosts.hosts.append({"host": "nas", "user": "", "password": "", "domain": "", "share": "", "label": ""})
	Copy.reader_override = func() -> Object: return Share.new()
	var ep := Manage.defaults("smb://nas/tv/Low Tide - S02E03 - The Lighthouse.mkv")
	check(ep.tv and ep.show == "Low Tide" and ep.title == "The Lighthouse", "episode detected")
	var to := Manage.destination(ep)
	var nearby := Manage.companions(ep, to, {"entries": [
			{"name": "Low Tide - S02E03 - The Lighthouse.zh.srt"}, {"name": "unrelated.srt"},
			{"name": "Low Tide - S02E03 - The Lighthouse-thumb.png"}, {"name": "../poster.png"}]})
	check(nearby.size() == 2 and nearby[0]["from"].begins_with("smb://nas/tv/") and nearby[1].to.ends_with("-thumb.png"), "share sidecars")
	ep.nearby = false
	var result: Dictionary = copy.import_video(ep)
	await wait_for(copy)
	var episode := Index.root().path_join(to)
	check(result.ok and FileAccess.get_file_as_string(episode) == "episode", "saved NAS video %s %s" % [result, events])
	check(Index.title_for(episode) == "Low Tide S02E03: The Lighthouse", "episode and show metadata")
	var correction := Manage.defaults(episode)
	correction.episode = "4"
	correction.plot = "A foggy crossing."
	check(Manage.edit(main, correction) == "" and Index.title_for(episode).contains("S02E04")
			and Index.details_for(episode).plot == correction.plot, "episode correction")
	ep.source = "smb://unknown/tv/a.mkv"
	check(not copy.import_video(ep).ok, "unsaved share refused")
	Copy.reader_override = Callable()
	Hosts.hosts.pop_back()
	Index.root_override = ""
	print("test_library_manage: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
