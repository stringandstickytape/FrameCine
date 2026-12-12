extends SceneTree

## Distinct artwork for each eye makes both duplicated and swapped captions detectable.
const VM := preload("res://scripts/video_mode.gd")
var main: Node3D
var display: Node3D
var mat: ShaderMaterial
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


func _tile(rect: Rect2i, color: Color) -> Dictionary:
	var image := Image.create_empty(20, 10, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return {"rect": rect, "image": image}


func _event(tiles: Array) -> Array:
	return [{"bitmap": true, "canvas_size": Vector2i(400, 200), "images": tiles}]


func _run() -> void:
	main.ui.hide_panel()
	main.set_environment("void")
	main.open_path("stub://flat_mono")
	for i in 6:
		await process_frame
	main.player.pause()
	main.set_screen(2.8, 2.5, 0.0)
	main.features.subtitles.set_process(false)
	display = main.features.subtitles.display
	mat = main.screen.material
	var signs := _event([_tile(Rect2i(60, 35, 40, 30), Color.RED), _tile(Rect2i(240, 140, 80, 20), Color.GREEN)])
	var line := [{"text": "Second track"}]
	display.show_events(signs)
	check("default band", display.get_node("Quad").visible and not display.original_bitmaps)
	display.set_original_bitmaps(true)
	check("original bitmap only", display.is_showing() and not display.get_node("Quad").visible
			and display.get_band_size() == Vector2.ZERO and main.settings.get_value("subtitles", "original_bitmaps", false))
	var tex: Texture2D = mat.get_shader_parameter("subtitle_tex")
	check("only occupied bounds uploaded", tex != null and tex.get_size() == Vector2(260, 125))
	display.show_events(signs, line)
	check("second line keeps its band", display.get_node("Quad").visible and display._canvas.get_child_count() == 1)
	display.set_scale_factor(1.4)
	display.set_offset(0.0)
	check("same artwork after text and scale change", tex == mat.get_shader_parameter("subtitle_tex"))
	main.set_video_mode(VM.from_id("360_mono"), false)
	check("sphere uses band for both", display._canvas.get_child_count() == 3 and mat.get_shader_parameter("subtitle_tex") == null)
	main.set_video_mode(VM.from_id("flat_mono"), false)
	check("switch back with same cues", display._canvas.get_child_count() == 1 and mat.get_shader_parameter("subtitle_tex") != null)
	if DisplayServer.get_name() != "headless":
		await _render(signs, line)
	display.show_events([], line)
	check("bitmap clears independently", mat.get_shader_parameter("subtitle_tex") == null and display.is_showing())
	display.show_events(_event([]))
	check("empty bitmap clears all", not display.is_showing())
	display.show_events(_event([_tile(Rect2i(-10, 20, 20, 10), Color.RED)]))
	var clipped: Texture2D = mat.get_shader_parameter("subtitle_tex")
	check("clip partial rectangle", clipped != null and clipped.get_size() == Vector2(10, 10))
	display.show_events(_event([_tile(Rect2i(401, 20, 20, 10), Color.RED)]))
	check("outside canvas", not display.is_showing())
	var profiles: Node = main.features.profiles
	var key: String = profiles.save_as("Signs")
	display.set_original_bitmaps(false)
	check("default setting removed", not main.settings.has_value("subtitles", "original_bitmaps"))
	check("profile restores original artwork", profiles.use(key) and display.original_bitmaps)
	var old: Dictionary = main.settings.get_value(profiles.SECTION, key, {}).duplicate(true)
	old.values.erase("original_bitmaps")
	main.settings.set_value(profiles.SECTION, key, old)
	check("old profile restores band", profiles.use(key) and not display.original_bitmaps)
	print("test_bitmap_positions: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _sample(shot: Image, uv: Vector2) -> Color:
	var p: Vector2 = (uv - Vector2(0.5, 0.5)) * main.screen.get_flat_size()
	var pixel: Vector2 = main.camera.unproject_position(main.screen._flat.to_global(Vector3(p.x, -p.y, 0)))
	return shot.get_pixelv(Vector2i(pixel))


func _frame(eye := 0) -> Image:
	main.screen.set_force_eye(eye)
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _render(signs: Array, line: Array) -> void:
	var blank := Image.create_empty(400, 200, false, Image.FORMAT_RGBA8)
	blank.fill(Color(0.05, 0.1, 0.15))
	main.screen.set_rgb_texture(ImageTexture.create_from_image(blank))
	main.screen.set_visible_rect(Rect2(0.08, 0.04, 0.8, 0.9))
	var shot := await _frame()
	if OS.has_environment("BITMAP_SHOT"):
		shot.save_png(OS.get_environment("BITMAP_SHOT"))
	check("top sign and bottom caption ignore codec padding", _sample(shot, Vector2(0.2, 0.25)).r > 0.8
			and _sample(shot, Vector2(0.7, 0.75)).g > 0.8 and _sample(shot, Vector2(0.5, 0.5)).g < 0.3)
	var quad: MeshInstance3D = display.get_node("Quad")
	var center: Vector2i = Vector2i(main.camera.unproject_position(quad.global_position))
	var lit := 0
	for x in range(center.x - 80, center.x + 80):
		for y in range(center.y - 8, center.y + 8):
			if shot.get_pixel(x, y).r > 0.7:
				lit += 1
	check("second track pixels below film", lit > 10)
	var crop: Node = main.features.auto_crop
	crop.crop = Rect2(0, 0.2, 1, 0.6)
	crop._apply()
	shot = await _frame()
	check("cropped sign follows picture", _sample(shot, Vector2(0.2, 0.08)).r > 0.8 and _sample(shot, Vector2(0.2, 0.25)).r < 0.3)
	crop.crop = Rect2(0, 0, 1, 1)
	crop._apply()
	mat.set_shader_parameter("zoom", 2.0)
	mat.set_shader_parameter("pan", Vector2(0.1, 0.1))
	shot = await _frame()
	check("pan and zoom", _sample(shot, Vector2(0.7, 0.8)).g > 0.8 and _sample(shot, Vector2(0.2, 0.25)).r < 0.3)
	mat.set_shader_parameter("zoom", 1.0)
	mat.set_shader_parameter("pan", Vector2.ZERO)
	for layout in ["flat_sbs_half", "flat_tb_half"]:
		main.set_video_mode(VM.from_id(layout), false)
		display.show_events(signs, line)
		var left := Vector2(0.4, 0.25) if "sbs" in layout else Vector2(0.2, 0.5)
		var right := Vector2(0.4, 0.75) if "sbs" in layout else Vector2(0.7, 0.5)
		shot = await _frame(0)
		check(layout + " left eye only", _sample(shot, left).r > 0.8 and _sample(shot, right).g < 0.3)
		shot = await _frame(1)
		check(layout + " right eye only", _sample(shot, right).g > 0.8 and _sample(shot, left).r < 0.3)
		main.set_video_mode(VM.from_id(layout + "_swap"), false)
		shot = await _frame(0)
		check(layout + " swap", _sample(shot, right).g > 0.8 and _sample(shot, left).r < 0.3)
	main.set_video_mode(VM.from_id("flat_mono"), false)
