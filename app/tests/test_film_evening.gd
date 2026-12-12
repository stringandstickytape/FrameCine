extends SceneTree

var main: Node3D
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


func _run() -> void:
	await process_frame
	var f: Node = main.features
	main.set_environment("snowed_in_cabin")
	var host: Node = main.env.host
	host.auto = false
	var hall: Object = host.system("chalet")._ctx.halls[0]
	var sky: Node = host.system("sky")
	var weather: Node = host.system("weather")
	var sound: Node = host.system("hearth")
	_set_time(host, 0.9)
	check(not hall.evening.enabled and sound.external_gain == 1.0, "off by default")
	check(f.room_settings.set_value("film_evening", true) == "", "enable from room settings")
	_set_time(host, 0.0)
	check(sky.params.dusk < 0.1 and sky.params.sun_altitude > 0, "starting twilight")
	check(hall.evening.fire == 1.0 and not hall.ledge_mi.visible, "lit fire and bare sills")
	check(hall.glass != null and hall.glass.get_shader_parameter("condensation") == 0.0, "clear panes")
	var low: float = weather.params.intensity
	_set_time(host, 0.4)
	check(weather.params.intensity > low and hall.ledge_mi.visible, "snow builds")
	var middle: float = hall.ledge_mi.position.y
	var level: float = sound.external_gain
	check(hall.evening.mist > 0 and hall.evening.village > 0 and level < 1.0, "mist, lights, fire")
	host.snapshot_override = {"open": true, "playing": false, "position": 2880.0, "duration": 7200.0}
	for i in 10:
		host.step(0.2)
	check(hall.ledge_mi.position.y == middle and sound.external_gain == level, "paused")
	_set_time(host, 1.0)
	check(sky.params.dusk > 0.9 and sky.params.sun_altitude < 0, "night")
	check(hall.ledge_mi.position.y > middle and is_equal_approx(weather.params.intensity, low), "snow settles")
	check(sound.external_gain < 0.2 and hall.fire_level < 0.25, "fire dies down")
	check(hall.glass.get_shader_parameter("condensation") > 0.5 and hall.outside_m.get_shader_parameter("glow") > 1.0, "window mist, village lit")
	_set_time(host, 0.4)
	check(hall.ledge_mi.position.y == middle and sound.external_gain == level, "seek back precisely")
	host.set_setting("snowfall", "clear")
	_set_time(host, 0.7)
	check(not hall.ledge_mi.visible, "clear override")
	host.set_setting("film_evening", false)
	host.step(0.02)
	check(sound.external_gain == 1.0 and sky.params.dusk == 0.96 and is_equal_approx(weather.params.intensity, 0.92), "restore")
	main.set_environment("night_sleeper_1929")
	host = main.env.host
	host.auto = false
	host.set_setting("film_evening", true)
	var corridor: Object = host.system("fittings")._ctx.halls[0]
	_set_time(host, 0.44)
	check(corridor.pane.visible and is_equal_approx(corridor.mat.get_shader_parameter("centre"), 0.5), "corridor passenger")
	if OS.get_environment("OUTPUT_SHOT") != "":
		var camera := Camera3D.new()
		main.env.add_child(camera)
		camera.position = Vector3(0, 1.35, -0.65)
		camera.look_at(corridor.centre)
		camera.make_current()
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("OUTPUT_SHOT"))
	_set_time(host, 0.45)
	check(not corridor.pane.visible, "no repeated event after seek")
	host.set_setting("motion", 0.0)
	_set_time(host, 0.44)
	check(not corridor.pane.visible, "motion off")
	main.set_environment("void")
	await process_frame
	print("test_film_evening: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))


func _set_time(host: Node, t: float) -> void:
	host.signals.fake("film.progress", t)
	host.signals.fake("film.minutes", t * 120.0)
	host.step(0.02)
