extends SceneTree

## Run twice on a virtual display with fresh XDG folders and a local FIRST_USE_CLIP.
## FIRST_USE_NETWORK is slow or offline. No network access outside loopback.
const Backend := preload("res://scripts/voice/whisper_backend.gd")
const Settings := preload("res://scripts/app_settings.gd")
const Intro := preload("res://ui/intro.gd")
const SIZE := 32 * 1024 * 1024
var server := -1
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var clip := OS.get_environment("FIRST_USE_CLIP")
	var mode := OS.get_environment("FIRST_USE_NETWORK")
	if not mode in ["slow", "offline"] or not FileAccess.file_exists(clip) or FileAccess.file_exists(Settings.PATH) \
			or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME") == "":
		push_error("Requires an empty profile, a display, FIRST_USE_NETWORK and FIRST_USE_CLIP")
		quit(1)
		return
	var port := Backend.free_port()
	var folder := OS.get_user_data_dir().path_join("first_use")
	DirAccess.make_dir_recursive_absolute(folder)
	# A local stand-in for the package's binary. The test stops before a model can finish.
	FileAccess.open(folder.path_join("whisper-server"), FileAccess.WRITE).store_string("test")
	if mode == "slow":
		var file := FileAccess.open(folder.path_join("model.bin"), FileAccess.WRITE)
		file.resize(SIZE)
		file.close()
		server = OS.create_process("python3", [ProjectSettings.globalize_path("res://tests/model_server.py"),
				"--dir", folder, "--port", str(port)])
		if server <= 0:
			quit(1)
			return
	# Intro finds this backend under the same name as a normal launch. Use the real HTTP worker.
	var voice := Backend.new()
	voice.name = Backend.NODE_NAME
	voice.whisper_dir = folder
	voice.model_size = SIZE
	voice.model_store = "user://first_use/models"
	voice.model_url = "http://127.0.0.1:%d/slow/model.bin" % port
	root.add_child(voice)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	var intro: Intro = main.ui.ui.intro
	check("first launch opens introduction", intro != null and intro.active and not main.settings.read_only)
	if intro == null:
		_finish(voice)
		return
	if intro.step() == "gaze":
		await create_timer(Intro.GUARD + 0.2).timeout
		intro._secondary.pressed.emit()
	await create_timer(Intro.GUARD + 0.2).timeout
	check("controls go straight to Start", intro.step() == "keys" and intro.next() and intro.step() == "start")
	await create_timer(Intro.GUARD + 0.2).timeout
	var progress := int(voice.model_status()["percent"])
	if mode == "slow":
		check("real download in progress", voice.download_state == "running" and progress > 0 and progress < 100)
	else:
		check("offline, Retry is optional", voice.download_offline and intro._retry.visible)
	check("Start enabled", not intro.primary().disabled and intro.primary().text == "Start")
	main.ui.on_intro_next(main.ui.pointer_hand)
	check("menu accessible", not main.ui.intro_pending() and main.ui.ui._open.visible and not voice.quiet)
	main.open_path(clip)
	await create_timer(1.5).timeout
	var position := float(main.player.get_position())
	check("local film playing at %.2f seconds" % position, main.player.is_playing() and position > 0.0
			and not main.player.source.is_placeholder and main.player.source.get_kind() != "stub")
	if mode == "slow":
		var now := int(voice.model_status()["percent"])
		check("worker continued during playback (%d to %d percent)" % [progress, now],
				voice.download_state == "running" and now > progress)
	else:
		check("offline playback does not force a retry", voice.download_state == "failed")
	main.settings.save_if_dirty()
	var reloaded := Settings.new()
	reloaded.load_file()
	check("next launch skips introduction", reloaded.get_value("intro", "done", false) and not Intro.wanted(reloaded, {}))
	_finish(voice)


func check(what: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + what)


func _finish(voice: Node) -> void:
	voice.stop()
	if server > 0 and OS.is_process_running(server):
		OS.kill(server)
	print("test_first_use %s: %d checks, %d failures" % [OS.get_environment("FIRST_USE_NETWORK"), checks, failures])
	quit(failures)
