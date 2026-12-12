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


const Downloads := preload("res://scripts/library/offline_downloads.gd")
const FileKey := preload("res://scripts/play/file_key.gd")


class Share:
	extends RefCounted
	static var payload := PackedByteArray()
	static var fail_after := 0
	static var delay := 0
	static var reads := 0
	var at := 0
	func open_read(_p: String) -> int:
		return payload.size()
	func close_read() -> void:
		pass
	func get_last_error() -> String:
		return "Share disconnected"
	func read_next(n: int) -> PackedByteArray:
		reads += 1
		if delay > 0:
			OS.delay_msec(delay)
		if fail_after > 0 and at >= fail_after:
			return PackedByteArray()
		var part := payload.slice(at, at + mini(n, 16384))
		at += part.size()
		return part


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
	var folder := OS.get_user_data_dir().path_join("offline-%d" % Time.get_ticks_usec())
	Index.root_override = folder.path_join("Library")
	Index.ensure_root()
	Fetch.free_space_override = 100 * 1024 * 1024 * 1024
	Hosts.hosts.append({"host": "nas", "user": "", "password": "", "domain": "", "share": "", "label": ""})
	Copy.reader_override = func() -> Object: return Share.new()
	Share.payload = Crypto.new().generate_random_bytes(1024)
	for i in 11:
		Share.payload.append_array(Share.payload.duplicate())
	var copy := Copy.ensure(self)
	copy.event.connect(func(e: Dictionary) -> void: events.append(e))
	var d := Manage.defaults("smb://nas/tv/The River (2001).mkv")
	d.nearby = false
	d.estimate = Share.payload.size()
	var film := Index.root().path_join(Manage.destination(d))
	var id := Downloads.id_for(film)
	main.set_environment("void")
	main.ui.show_panel()
	var files: Node = main.ui.ui.files
	files.open_folder(Index.root())
	await process_frame
	files._library_form.open(main, d.source, d.estimate)
	check(files._library_form._note.text.contains(String.humanize_size(d.estimate)), "estimated size")
	files._hide_form()
	Fetch.free_space_override = Fetch.KEEP_FREE + d.estimate - 1
	check(copy.import_video(d).ok, "started")
	await wait_for(copy)
	check(events[-1].state == "failed" and Share.reads == 0 and not FileAccess.file_exists(film), "low space refused before reading")
	Fetch.free_space_override = Fetch.KEEP_FREE + 10000000
	Share.fail_after = 786432
	check(copy.retry(id).ok, "retry when space available")
	await wait_for(copy)
	var entry: Dictionary = copy.downloads.get_entry(id)
	var part := Downloads.partial(film, entry.token)
	check(Downloads.size_of(part) == Share.fail_after and not FileAccess.file_exists(film), "kept partial only")
	copy.downloads = Downloads.new(copy.downloads.store.path)
	check(copy.downloads.get_entry(id).get("reason") == "Share disconnected", "reload journal")
	check(not copy.import_video(d).ok, "duplicate start rejected")
	files._downloads_button.pressed.emit()
	var form: Node = files._downloads
	check(form.visible and files.is_form_open(), "open downloads")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	Share.fail_after = 0
	Share.payload[42] ^= 1
	form._resume(id)
	await wait_for(copy)
	check(events[-1].state == "failed" and events[-1].reason.contains("changed") and Downloads.size_of(part) == 786432, "changed source protected")
	Share.payload[42] ^= 1
	Share.delay = 8
	form._resume(id)
	check(form._bar.visible and form._cancel.visible, "active controls")
	var end := Time.get_ticks_msec() + 5000
	while copy.busy() and copy.status().verified == 0 and Time.get_ticks_msec() < end:
		await process_frame
	check(copy.busy() and copy.status().verified > 0, "checked prefix")
	form._cancel.pressed.emit()
	await wait_for(copy)
	check(events[-1].state == "cancelled" and not FileAccess.file_exists(part) and copy.downloads.entries().is_empty(), "cancel removes retained data")
	Share.delay = 0
	Share.fail_after = 32768
	copy.import_video(d)
	await wait_for(copy)
	entry = copy.downloads.get_entry(id)
	part = Downloads.partial(film, entry.token)
	write(film + ".part", "unrelated")
	form._discard(id)
	check(not FileAccess.file_exists(part) and FileAccess.file_exists(film + ".part"), "discard only owned partial")
	copy.import_video(d)
	await wait_for(copy)
	Share.fail_after = 0
	Fetch.free_space_override = Fetch.KEEP_FREE + d.estimate - 16384
	form._resume(id)
	await wait_for(copy)
	check(events[-1].state == "done" and FileAccess.get_file_as_bytes(film) == Share.payload, "only remaining space needed, identical content %s" % events[-1])
	entry = copy.downloads.get_entry(id)
	check(entry.digest == FileAccess.get_sha256(film), "full checksum")
	check(not Downloads.can_remove(main, entry), "unwatched protected")
	main.features.resume.mark_watched(film)
	main.current_path = film
	check(not Downloads.can_remove(main, entry), "active protected")
	main.current_path = ""
	check(Downloads.can_remove(main, entry), "watched eligible")
	var key := FileKey.key_for_size(film, d.estimate)
	var f := FileAccess.open(film, FileAccess.READ_WRITE)
	f.store_8(Share.payload[0] ^ 1)
	f.close()
	form._verify(entry)
	while form._task >= 0:
		await process_frame
	check(FileAccess.file_exists(film), "replacement protected")
	f = FileAccess.open(film, FileAccess.READ_WRITE)
	f.store_8(Share.payload[0])
	f.close()
	form._ask(id)
	check(FileAccess.file_exists(film) and form._confirm == id, "confirmation first")
	form._verify(entry)
	while form._task >= 0:
		await process_frame
	check(not FileAccess.file_exists(film) and copy.downloads.entries().is_empty(), "watched video removed")
	check(FileAccess.file_exists(film.get_basename() + ".nfo") and main.features.resume.entry_by_key(key).get("finished", false), "metadata and history retained")
	Fetch.free_space_override = Fetch.KEEP_FREE + d.estimate + 1000000
	Share.delay = 10
	check(copy.import_video(d).ok, "can redownload with retained metadata")
	end = Time.get_ticks_msec() + 5000
	while copy.busy() and copy.status().bytes == 0 and Time.get_ticks_msec() < end:
		await process_frame
	root.remove_child(copy)
	copy.downloads = Downloads.new(copy.downloads.store.path)
	entry = copy.downloads.get_entry(id)
	check(entry.state == "partial" and Downloads.size_of(Downloads.partial(film, entry.token)) > 0, "exit retains bytes")
	root.add_child(copy)
	Share.delay = 0
	check(copy.retry(id).ok, "restart interrupted download")
	await wait_for(copy)
	check(events[-1].state == "done" and FileAccess.get_file_as_bytes(film) == Share.payload, "restart completed")
	Copy.reader_override = Callable()
	Hosts.hosts.pop_back()
	Index.root_override = ""
	print("test_offline_downloads: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
