extends SceneTree

## tools/test_privacy.py launches these phases with a disposable user directory.
const OWNER := "stub://180_mono"
const TEMP := "stub://flat_sbs"
var main: Node3D
var count := 0
var failed := 0
var phase := OS.get_environment("PRIVACY_PHASE")


func _initialize() -> void:
	var folder := OS.get_environment("PRIVACY_PROFILE")
	if folder.is_empty() or not OS.get_user_data_dir().begins_with(folder + "/"):
		print("FAIL run via tools/test_privacy.py with a fresh profile")
		quit(1)
		return
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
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
	var settings: RefCounted = main.settings
	if phase == "seed":
		main.open_path(OWNER)
		settings.set_value("browser", "last_folder", "owner-folder")
		f.resume.mark_watched(OWNER)
		f.resume.save_now()
		f.bookmarks.entries()
		check(f.bookmarks._commit([{"time": 1.0, "note": "owner"}]), "seed bookmark")
		settings.save_if_dirty()
		check(not settings.read_only and FileAccess.file_exists("user://watched.cfg"), "real storage")
	elif phase == "verify":
		check(settings.privacy == "" and not settings.read_only, "ordinary restart")
		check(settings.get_value("player", "last_file", "") == OWNER, "owner last file unchanged")
		check(settings.get_value("browser", "last_folder", "") == "owner-folder", "owner folder")
		check(f.resume.entry_for(OWNER).get("watched", false), "owner completion")
		check(f.resume.entry_for(TEMP).is_empty(), "no temporary history")
		main.open_path(TEMP)
		check(f.bookmarks.entries().is_empty(), "no temporary bookmarks")
		main.open_path(OWNER)
		var entries: Array = f.bookmarks.entries()
		check(entries.size() == 1 and entries[0].note == "owner", "owner bookmark preserved")
	else:
		if phase == "switch":
			main.open_path(OWNER)
			check(f.bookmarks.entries().size() == 1, "initial bookmark available")
			main.begin_temporary("guest")
			check(main.current_path.is_empty() and main.playlist.is_empty(), "guest clears film")
		check(settings.privacy == ("guest" if phase == "switch" else phase), "temporary")
		check(settings.read_only and f.resume.recent_entries().is_empty(), "no history")
		if settings.privacy == "guest":
			check(f.queue.previous_session.is_empty() and not settings.has_value("browser", "last_folder"), "guest recents")
		main.open_path(OWNER)
		check(f.bookmarks.entries().is_empty(), "no owner bookmark")
		main.open_path(TEMP)
		await process_frame
		f.companion.set_enabled(true)
		check(not f.companion.enabled and f.companion.session == null, "no companion")
		f.companion._on_memory_op({"op": "add", "file": "viewer", "text": "temporary-canary"})
		check(f.bookmarks._commit([{"time": 2.0, "note": "temporary-canary"}]), "temporary bookmark")
		check(f.bookmarks.entries().size() == 1, "bookmark usable")
		settings.set_value("browser", "last_folder", "temporary-canary")
		main.player.seek(45.0)
		await process_frame
		f.resume.mark_watched(TEMP)
		f.resume.save_now()
		check(f.resume.entry_for(TEMP).is_empty(), "no new history")
		settings.save_if_dirty()
	print("test_privacy: %s %d checks, %d failed" % [phase, count, failed])
	quit(failed)
