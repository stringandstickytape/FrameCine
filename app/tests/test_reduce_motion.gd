extends SceneTree

const RoomReact := preload("res://scripts/assistant/room_react.gd")
const Music := preload("res://scripts/play/music_source.gd")
var main: Node3D
var count := 0
var failed := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	main.settings.set_value("accessibility", "reduce_motion", true)
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var f: Node = main.features
	var access: Node = f.access
	main.set_environment("coach_trip_1988")
	var clip := OS.get_environment("OUTPUT_CLIP")
	main.open_path(clip if clip != "" else "stub://flat_mono")
	await frames(5)
	var host: Node = main.env.host
	host.auto = false
	host.set_setting("motion", 0.75)
	host.set_setting("flicker", true)
	host.set_setting("weather", "storm")
	var road: Node = host.system("motorway")
	var weather: Node = host.system("weather")
	var tv: Node = host.system("presentation")
	host.step(0.1)
	check(is_zero_approx(road.travel) and is_zero_approx(road.params.speed), "saved setting starts stationary")
	check(not weather.params.lightning and host.settings.flicker, "storm disabled, preference kept")
	access.set_value("reduce_motion", false)
	for i in 40:
		host.step(0.1)
	check(road.speed_now > 0.0 and road.travel > 0.0, "coach moves")
	check(is_equal_approx(road.params.speed, 4.5) and weather.params.lightning, "room settings restored")
	weather._storm_clock = 0.2
	weather._storm_next = 10.0
	weather.params.storm = true
	weather._storm(0.05)
	check(weather.lightning > 0.1, "storm lights up before override")
	tv.change_channel()
	access.set_value("reduce_motion", true)
	var stopped: float = road.travel
	for i in 20:
		host.step(0.1)
	check(is_equal_approx(road.travel, stopped) and is_zero_approx(road.speed_now), "no coasting")
	check(is_zero_approx(weather.lightning) and not weather.params.lightning, "lightning stops")
	check(is_zero_approx(tv._channel), "channel change settles")
	tv.change_channel()
	check(is_zero_approx(tv._channel), "no channel dip")
	host.signals.fake("film.bass", 0.8)
	host.signals.fake("film.colour", Color.WHITE)
	check(is_zero_approx(host.channel("film.bass")) and host.channel("film.colour") == Color.BLACK, "steady room signals")
	host.set_setting("motion", 0.5)
	host.step(0.1)
	check(is_zero_approx(road.params.speed) and is_equal_approx(host.settings.motion, 0.5), "edit while still")
	access.set_value("reduce_motion", false)
	host.step(0.1)
	check(road.travel > stopped and is_equal_approx(road.params.speed, 3.0), "resume with edited speed")
	main.set_environment("drive_in")
	await frames(3)
	f.react.set_enabled(true)
	f.bias.set_enabled(true)
	for i in 300:
		f.react.feed(-60.0, -40.0, 0.016)
	f.react.feed(-60.0, -5.0, 0.016)
	check(f.room_light.get_factor("film_flash") > 1.0, "flash before reducing")
	access.set_value("reduce_motion", true)
	var flashes: int = f.react.flashes
	for i in 300:
		f.react.feed(-60.0, -40.0, 0.016)
	f.react.feed(-60.0, -5.0, 0.016)
	check(f.react.flashes == flashes and is_equal_approx(f.room_light.get_factor("film_flash"), 1.0),
			"clears an existing flash and suppresses new ones")
	var glow := RoomReact.new()
	glow.step(0.8, 0.2)
	var held := glow.level
	glow._process(0.5)
	check(held > 0.0 and is_equal_approx(glow.level, held), "hold custom room glow")
	glow.free()
	main.set_environment("void")
	main.ui.hide_panel()
	f.pose.set_follow(true)
	main._look = Vector2(65.0, 0.0)
	main._apply_look()
	var before: float = f.pose.yaw
	f.set_visualiser("bars")
	f.screen_vis.set_on(true)
	var music := Music.new()
	music.attach(main)
	music.open_card("test", "Music", "", 20.0, null, 1.0)
	music.update(0.1, 1.0)
	await frames(5)
	check(f.pose.follow and is_equal_approx(before, f.pose.yaw), "screen stays in place")
	check(f.bias.enabled and not f.bias.active() and f.react.enabled, "lighting preferences kept")
	check(f.screen_vis.is_on() and not f.screen_vis._showing and not music._vis_rect.visible,
			"both visualisers hidden")
	var t: float = main.player.get_position()
	await create_timer(0.4).timeout
	check(main.player.is_playing() and (clip == "" or main.player.get_position() > t), "film continues")
	access.set_value("reduce_motion", false)
	music.update(0.1, 1.1)
	await frames(6)
	check(f.screen_vis._showing and music._vis_rect.visible, "visualisers return")
	check(not is_equal_approx(before, f.pose.yaw), "follow resumes")
	check(not main.settings.has_value("accessibility", "reduce_motion"), "default restored")
	music.close()
	if OS.get_environment("OUTPUT_SHOT") != "":
		access.set_value("reduce_motion", true)
		main.ui.show_panel()
		var pane: Node = main.ui.ui
		pane.show_tab(pane.Tab.SYSTEM)
		pane.show_section("Accessibility")
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	print("test_reduce_motion: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
