extends SceneTree

## tools/test_viewing_profiles.py also supplies an isolated settings directory
## and an H.264/AAC video to exercise the discrete audio reopen.
const Settings := preload("res://scripts/app_settings.gd")
var main: Node3D
var checks := 0
var failures := 0
var clip := OS.get_environment("PROFILE_CLIP")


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


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(3)
	var f: Node = main.features
	var profiles: Node = f.profiles
	main.set_environment("void")
	main.set_volume(0.42)
	main.screen.sphere_yaw = 0.45
	var before: Dictionary = profiles.capture()
	check("six starters", profiles.ids().size() == 6)
	for id: String in profiles.ids():
		check("preview " + id, profiles.read(id).room != "" and profiles.capture() == before)
	check("Film night", profiles.use("film") and main.screen_fixed() and f.speakers.enabled)
	check("spherical view preserved", is_equal_approx(main.screen.sphere_yaw, 0.45))
	check("TV", profiles.use("tv") and main.env_id == "dim_room" and is_equal_approx(main.screen_width, 1.9)
			and f.night.boost_db > 0.0)
	check("Bedtime", profiles.use("bed") and f.night.night and f.pose.lying and f.subtitles.enabled
			and f.picture.values.brightness < 0.0)
	check("Music", profiles.use("music") and not f.pose.lying and not f.night.night
			and is_equal_approx(main.screen_width, 1.3) and f.env_audio.environment_db <= -50.0)
	check("Documentary", profiles.use("documentary") and f.subtitles.enabled and f.subtitles.display.background > 0.0
			and f.picture.values.sharpen > 0.0 and f.night.boost_db >= 3.0)
	check("VR180", profiles.use("vr") and main.env_id == "void" and f.speakers.enabled and f.speakers.reverb == 0.0)
	check("starters preserve volume", is_equal_approx(main.volume, 0.42))
	check("restore Documentary once", profiles.restore() and main.env_id == "dim_room" and not profiles.restore())

	profiles.use("music")
	main.open_path("stub://flat_mono")
	await _frames(3)
	var original: String = profiles.save_as("Default tracks")
	main.player.select_audio_track(1)
	f.subtitles.select_track(1)
	main.set_screen(2.2, 3.3, 0.4)
	f.curve.set_amount(0.3)
	f.picture.set_value("contrast", 1.2)
	f.subtitles.display.set_scale_factor(1.3)
	main.set_volume(0.35)
	var key: String = profiles.save_as("  My room  ")
	check("named profile", profiles.title(key) == "My room" and profiles.ids().size() == 8)
	check("blank and duplicate names", profiles.save_as(" ") == "" and profiles.save_as("MY ROOM") == "")
	check("return to default audio", profiles.use(original) and main.player.source.get_audio_track() == 0
			and f.languages.audio_languages.is_empty())
	profiles.use("tv")
	if clip != "":
		var writer := Settings.new()
		writer._store.path = clip + ".test.cfg"
		writer.set_value(profiles.SECTION, key, main.settings.get_value(profiles.SECTION, key, null))
		writer.save_if_dirty()
		var fresh := Settings.new()
		fresh._store.path = writer._store.path
		fresh.load_file()
		var record: Variant = fresh.get_value(profiles.SECTION, key, null)
		check("profile on disk", record is Dictionary)
		main.settings.set_value(profiles.SECTION, key, record)
	check("load " + key, profiles.use(key))
	check("custom room and geometry", main.env_id == "void" and is_equal_approx(main.screen_width, 2.2)
			and is_equal_approx(main.screen_distance, 3.3) and is_equal_approx(main.screen_height_offset, 0.4)
			and is_equal_approx(f.curve.amount, 0.3))
	check("custom picture and volume", is_equal_approx(f.picture.values.contrast, 1.2) and is_equal_approx(main.volume, 0.35))
	check("custom tracks and subtitle scale", main.player.source.get_audio_track() == 1
			and f.subtitles.track == 1 and is_equal_approx(f.subtitles.display.scale_factor, 1.3))
	f.access.set_value("subtitles_always", true)
	check("accessibility wins", profiles.use("tv") and f.subtitles.enabled)
	f.access.set_value("subtitles_always", false)
	check("replace profile", profiles.update(key) and profiles.read(key).room == "dim_room")
	check("customise starter", profiles.update("music") and profiles.read("music").room == "dim_room")
	profiles.remove("music")
	check("reset starter", profiles.read("music").room == "void")
	before = profiles.capture()
	var broken := before.duplicate(true)
	broken.room = "missing"
	main.settings.set_value(profiles.SECTION, key, {"values": broken})
	check("missing room changes nothing", not profiles.use(key) and profiles.capture() == before)
	broken.erase("volume")
	main.settings.set_value(profiles.SECTION, key, {"values": broken})
	check("incomplete profile changes nothing", not profiles.use(key) and profiles.capture() == before)
	profiles.remove(key)
	profiles.remove(original)
	check("delete profiles", profiles.ids().size() == 6)
	if clip != "":
		await _playback()
	print("test_viewing_profiles: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _playback() -> void:
	main.features.speakers.set_enabled(false)
	main.open_path(clip)
	await _frames(6)
	main.player.pause()
	main.player.seek(10.0)
	await _settle()
	main.screen.sphere_yaw = 0.6
	var id: int = main.player.opening_id()
	check("starts with stereo mix", not main.player.source.has_discrete_channels())
	check("enable spatial sound", main.features.profiles.use("vr"))
	await _settle()
	check("file reopened with discrete audio", main.current_path == clip and main.player.opening_id() != id
			and main.player.source.has_discrete_channels())
	check("paused at same frame", not main.player.is_playing() and absf(main.player.get_position() - 10.0) < 0.15)
	check("view survives audio reopen", is_equal_approx(main.screen.sphere_yaw, 0.6))
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.ROOM)
	pane.show_section("Profiles")
	await _frames(7)
	check("profile choices visible", pane.room.profiles.choices.is_visible_in_tree())
	if OS.has_environment("PROFILE_SHOT"):
		await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.resize(1000, roundi(1000.0 * shot.get_height() / shot.get_width()), Image.INTERPOLATE_LANCZOS)
		shot.save_png(OS.get_environment("PROFILE_SHOT"))


func _settle() -> void:
	var end := Time.get_ticks_msec() + 8000
	while (main.player.is_settling() or not main.player.source.has_frame()) and Time.get_ticks_msec() < end:
		await process_frame
	await _frames(3)
