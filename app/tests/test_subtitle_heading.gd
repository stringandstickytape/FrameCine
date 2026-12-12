extends SceneTree

## Deterministic head turns through the real spherical subtitle renderer.
## With a rendering device, also verify the drawn pixels on both tracks.
const VM := preload("res://scripts/video_mode.gd")
const Heading := preload("res://scripts/play/subtitle_heading.gd")
var main: Node3D
var display: Node3D
var quad: MeshInstance3D
var checks := 0
var failures := 0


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


func _look(yaw: float, pitch := 0.0) -> void:
	main._look = Vector2(yaw, pitch)
	main._apply_look()


func _forward() -> Vector3:
	return -quad.global_basis.z.normalized()


func _lag() -> float:
	return rad_to_deg(_forward().angle_to(-main.camera.global_basis.z))


func _lines() -> void:
	display.show_events([{"text": "Across the horizon"}], [{"text": "A second line"}])


func _inside() -> bool:
	var band: Vector2 = display.get_band_size()
	for x: float in [-0.4, 0.4]:
		for y: float in [-0.5, 0.5]:
			if not main.camera.is_position_in_frustum(quad.to_global(Vector3(x * band.x, y * band.y, 0.0))):
				return false
	return true


func _turn(mode: String, hz: int, sign_yaw: float) -> void:
	_look(0.0)
	display.set_spherical_mode(mode)
	var first: Node = display._canvas.get_child(0)
	var worst := 0.0
	var speed := 0.0
	var visible := true
	var monotonic := true
	for i in range(1, 8 * hz + 1):
		var was := _forward()
		_look(sign_yaw * 45.0 * i / hz)
		display._process(1.0 / hz)
		var step := rad_to_deg(was.signed_angle_to(_forward(), Vector3.UP))
		monotonic = monotonic and step * sign_yaw <= 0.001
		speed = maxf(speed, absf(step) * hz)
		worst = maxf(worst, _lag())
		visible = visible and _inside()
	var label := "%s at %d Hz, sign %d" % [mode, hz, sign_yaw]
	print("Turn ", label, ": max lag %.2f deg, max speed %.2f deg/s" % [worst, speed])
	check(label + " no reverse motion crossing the seam", monotonic)
	check(label + " bounded velocity", speed <= 120.1)
	check(label + " text column stays in view", visible and worst < (10.0 if mode == "follow" else 28.0))
	check(label + " both lines keep the same canvas", display._canvas.get_child_count() == 2
			and display._canvas.get_child(0) == first)
	for i in hz:
		display._process(1.0 / hz)
	var settled := quad.global_transform
	for i in hz:
		display._process(1.0 / hz)
	check(label + " comes to rest", _lag() <= 1.01 and quad.global_transform == settled)


func _run() -> void:
	main.ui.hide_panel()
	main.set_environment("void")
	main.open_path("stub://360_mono")
	for i in 6:
		await process_frame
	main.player.pause()
	display = main.features.subtitles.display
	display.set_process(false)
	quad = display.get_node("Quad")
	display.set_background(0.72)
	display.set_scale_factor(1.35)
	_lines()
	print("Horizontal FOV ", main.camera.get_camera_projection().get_fov(), ", turn zone ",
			rad_to_deg(display._heading.turn_zone))
	var initial := quad.global_transform
	_look(178.0)
	display._process(0.1)
	check("original heading stays fixed", display.spherical_mode == "original" and initial == quad.global_transform)
	main.recenter_screen_to_gaze()
	display._process(0.01)
	check("original follows explicit recenter", _lag() < 0.01)
	var sphere: Basis = main.screen.sphere_basis()
	for hz: int in [72, 120]:
		for mode: String in ["follow", "turn"]:
			_turn(mode, hz, 1.0)
			_turn(mode, hz, -1.0)
	check("heading changes never rotate the video", sphere == main.screen.sphere_basis())
	_look(0.0)
	display.set_spherical_mode("follow")
	var start := quad.global_transform
	for i in 180:
		_look(3.0 * sin(i), 2.0 * cos(i))
		display._process(1.0 / 90.0)
	check("small movements ignored", quad.global_transform == start)
	_look(0.0)
	display.set_spherical_mode("turn")
	_look(35.0)
	for i in 10:
		display._process(0.01)
	_look(9.0)
	for i in 60:
		display._process(0.01)
	check("short glance and sustained small turn leave text in place", quad.global_transform == start)
	_look(65.0, 25.0)
	for i in 120:
		display._process(0.01)
	check("sustained turn follows pitch and yaw", _lag() < 1.01)
	main.camera.rotate_object_local(Vector3.BACK, 0.4)
	display._process(0.01)
	check("head roll leaves text level", absf(quad.global_basis.x.y) < 0.0001)
	var stable := quad.global_transform
	_lines()
	check("new cue maintains the settled heading", stable == quad.global_transform)
	display.set_text("")
	_look(-115.0, -15.0)
	_lines()
	check("new cue after silence appears in view", _lag() < 0.01 and _inside())
	var eye := Vector3(0.0, main.eye_height, 0.0)
	var before := quad.global_position - eye
	display.set_depth(0.75)
	var after := quad.global_position - eye
	check("depth keeps angular size", before.angle_to(after) < 0.0001 and is_equal_approx(
			quad.global_basis.x.length(), after.length() / before.length()))
	display.set_depth(0.0)
	_look(125.0, 89.0)
	for i in 180:
		display._process(1.0 / 90.0)
	check("pole has a stable basis", quad.global_basis.is_finite() and is_equal_approx(quad.global_basis.determinant(), 1.0))
	main.set_video_mode(VM.from_id("180_sbs"), false)
	_look(0.0)
	display.set_spherical_mode("follow")
	_look(55.0)
	for i in 90:
		display._process(1.0 / 90.0)
	check("VR180 also follows", _lag() < 1.01 and _inside())
	check("setting stored", main.settings.get_value("subtitles", "spherical_mode", "") == "follow")
	var profiles: Node = main.features.profiles
	var key: String = profiles.save_as("Headings")
	display.set_spherical_mode("turn")
	check("profile restores placement", profiles.use(key) and display.spherical_mode == "follow")
	var old: Dictionary = main.settings.get_value(profiles.SECTION, key, {}).duplicate(true)
	old["values"].erase("spherical_mode")
	main.settings.set_value(profiles.SECTION, key, old)
	check("old profile restores original", profiles.use(key) and display.spherical_mode == "original")
	main.set_video_mode(VM.from_id("flat_mono"), false)
	display.set_position_mode("inside")
	var flat := quad.global_transform
	display.set_spherical_mode("follow")
	_look(-50.0)
	display._process(0.05)
	check("flat placement is independent", flat == quad.global_transform and display.position_mode == "inside")
	display.set_spherical_mode("bad")
	check("unknown restores default", display.spherical_mode == "original"
			and not main.settings.has_value("subtitles", "spherical_mode"))
	if DisplayServer.get_name() != "headless":
		await _render_turn("follow")
		await _render_turn("turn")
	print("test_subtitle_heading: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _render_turn(mode: String) -> void:
	main.set_video_mode(VM.from_id("360_mono"), false)
	_look(0.0)
	display.set_spherical_mode(mode)
	_lines()
	for i in 6:
		await RenderingServer.frame_post_draw
	for i in range(1, 361):
		_look(i)
		display._process(1.0 / 45.0)
		await RenderingServer.frame_post_draw
		if i % 90 != 0:
			continue
		var rendered := root.get_texture().get_image()
		if OS.has_environment("HEADING_SHOT") and i == 180:
			rendered.save_png(OS.get_environment("HEADING_SHOT"))
		quad.visible = false
		await RenderingServer.frame_post_draw
		var bare := root.get_texture().get_image()
		quad.visible = true
		var lit := [0, 0]
		for j in 2:
			var line: Control = display._canvas.get_child(j)
			var uv: Vector2 = line.get_rect().get_center() / Vector2(display.get_canvas_size()) - Vector2(0.5, 0.5)
			var local: Vector2 = uv * display.get_band_size()
			var pixel: Vector2 = main.camera.unproject_position(quad.to_global(Vector3(local.x, -local.y, 0.0)))
			for x in range(maxi(int(pixel.x) - 100, 0), mini(int(pixel.x) + 100, rendered.get_width())):
				for y in range(maxi(int(pixel.y) - 5, 0), mini(int(pixel.y) + 5, rendered.get_height())):
					var c := rendered.get_pixel(x, y)
					if c.r > 0.7 and c.g > 0.55 and c.r - bare.get_pixel(x, y).r > 0.18:
						lit[j] += 1
		check("%s drawn text at %d degrees, lit pixels %s" % [mode, i, lit], lit[0] > 10 and lit[1] > 10)
