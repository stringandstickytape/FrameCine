extends SceneTree

## With BOOKMARK_FIXTURES set by tools/test_scene_bookmarks.py, use actual
## local video, rendered thumbnails and a fresh isolated user directory.
const Bookmarks := preload("res://scripts/play/scene_bookmarks.gd")
const VideoMode := preload("res://scripts/video_mode.gd")
const FileKey := preload("res://scripts/play/file_key.gd")
var main: Node3D
var marks: Bookmarks
var checks := 0
var failures := 0
var fixtures := OS.get_environment("BOOKMARK_FIXTURES")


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


func _at(time: float) -> void:
	main.player.seek(time)
	var end := Time.get_ticks_msec() + 8000
	while (main.player.is_settling() or not main.player.source.has_frame()) and Time.get_ticks_msec() < end:
		await process_frame
	await _frames(2)


func _open(path: String, t: float) -> void:
	main.open_path(path)
	await _frames(6)
	main.player.pause()
	await _at(t)


func _look(yaw: float, pitch: float) -> void:
	main._look = Vector2(yaw, pitch)
	main._apply_look()


func _direction() -> Vector3:
	return main.screen.sphere_basis().inverse() * -main.camera.global_basis.z


func _colour(m: Dictionary, channel: int) -> bool:
	var thumb := Bookmarks.thumbnail(m)
	if thumb == null or thumb.get_width() != 224:
		return false
	var img := thumb.get_image()
	var centre := img.get_pixel(img.get_width() >> 1, img.get_height() >> 1)
	print("Thumbnail centre ", centre)
	return centre[channel] > 0.6 and centre[(channel + 1) % 3] < 0.4 and centre[(channel + 2) % 3] < 0.4


func _tablet() -> void:
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.QUICK)
	pane.quick.show_page(2)
	await _frames(7)
	var card: Control = pane.quick.bookmarks
	check("two visible concert moments", card.is_visible_in_tree() and card.rows.get_child_count() == 2
			and card.rows.get_child(1).get_global_rect().end.y <= pane.quick.get_global_rect().end.y
			and pane.quick.box.get_combined_minimum_size().x <= pane.quick.size.x)
	var preview: TextureButton = card.rows.get_child(0).get_child(0)
	preview.pressed.emit()
	check("thumbnail seeks to first moment", preview.visible and absf(main.player.get_position() - 4.0) < 0.1)
	if OS.has_environment("BOOKMARK_SHOT"):
		await RenderingServer.frame_post_draw
		var image: Image = main.ui.panel.viewport.get_texture().get_image()
		image.resize(1000, roundi(1000.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
		image.save_png(OS.get_environment("BOOKMARK_SHOT"))
	pane.quick.show_page(0)
	main.ui.hide_panel()


func _run() -> void:
	await _frames(5)
	marks = main.features.bookmarks
	main.ui.hide_panel()
	check("no source", not marks.available() and not await marks.add())
	var decoded := Bookmarks.decode([1, {}, {"time": -1}, {"time": INF}, {"time": "oops"},
			{"time": 12.0, "direction": Vector3(NAN, 0, 0), "jpg": null}])
	check("damaged metadata does not hide other rows", decoded.size() == 1
			and decoded[0].direction == Vector3.ZERO and decoded[0].jpg == "")
	var real := fixtures != ""
	if real:
		main.settings.read_only = false
	var concert := fixtures.path_join("Concert.mp4") if real else "stub://flat_mono"
	var lesson := fixtures.path_join("Lesson.mp4") if real else "stub://flat_sbs"
	var vr := fixtures.path_join("Demo_360.mp4") if real else "stub://360_mono"
	await _open(concert, 12.5)
	check("concert moment saved", await marks.add())
	if marks.entries().is_empty():
		quit(1)
		return
	var solo: Dictionary = marks.entries()[0]
	check("note optional and exact time", solo.note == "" and absf(solo.time - 12.5) < 0.1
			and solo.direction == Vector3.ZERO)
	if real:
		check("concert spotlight thumbnail", _colour(solo, 0))
		check("mark written to isolated storage", FileAccess.file_exists(
				Bookmarks.FOLDER.path_join(FileKey.key(concert) + ".cfg")))
	check("note accepted", marks.edit(solo, "  Guitar solo 🎸  "))
	check("stale row cannot remove updated bookmark", not marks.remove(solo))
	await _at(4.0)
	check("earlier moment sorts first", await marks.add() and marks.entries()[0].time < 5.0)
	var previous: Dictionary = marks.entries()[1]
	await _open(lesson, 7.0)
	check("new lesson starts empty", marks.entries().is_empty() and not marks.jump(previous))
	main.player.seek(8.0)
	check("seek in progress cannot capture wrong picture", not await marks.add())
	await _at(9.0)
	check("lesson saved", await marks.add())
	var example: Dictionary = marks.entries()[0]
	if real:
		check("lesson slide thumbnail", _colour(example, 1))
	check("long note bounded", marks.edit(example, "x".repeat(125)) and marks.entries()[0].note.length() == 120)
	main.player.play()
	check("revisit lesson while playing", marks.jump(marks.entries()[0]) and main.player.is_playing()
			and absf(main.player.get_position() - 9.0) < 0.1)
	await _open(concert, 1.0)
	check("reopen concert with notes", marks.entries().size() == 2 and marks.entries()[1].note == "Guitar solo 🎸")
	check("earlier opening cannot delete saved note", not marks.remove(previous))
	solo = marks.entries()[1]
	check("revisit solo while paused", marks.jump(solo) and absf(main.player.get_position() - 12.5) < 0.1
			and not main.player.is_playing())
	if real:
		check("thumbnail survives reload", _colour(solo, 0))
		await _tablet()
	check("delete just one moment", marks.remove(marks.entries()[0]) and marks.entries().size() == 1)
	await _open(vr, 14.0)
	check("spherical demo detected", main.mode.is_spherical())
	main.features.horizon.set_trim(5.0, -2.0)
	main.screen.sphere_yaw = 0.2
	_look(68.0, 18.0)
	var direction := _direction()
	main.ui.show_panel()
	_look(30.0, -25.0)
	check("VR scene captured", await marks.add())
	var scene: Dictionary = marks.entries()[0]
	check("view from before looking at controls", direction.distance_to(scene.direction) < 0.0001)
	if real:
		check("spherical thumbnail shows blue side of demo", _colour(scene, 2))
	main.ui.hide_panel()
	await _open(concert, 3.0)
	check("deletion persisted", marks.entries().size() == 1 and marks.entries()[0].note == "Guitar solo 🎸")
	await _open(vr, 2.0)
	_look(-43.0, -8.0)
	main.screen.sphere_yaw = -0.7
	main.features.horizon.set_trim(1.0, 4.0)
	var pose: Transform3D = main.camera.global_transform
	var tilt: Vector2 = main.screen.sphere_tilt
	var original: Basis = main.screen.sphere_basis()
	scene = marks.entries()[0]
	check("revisit VR demonstration", marks.jump(scene) and absf(main.player.get_position() - 14.0) < 0.1)
	check("restored exact longitude and latitude", _direction().distance_to(direction) < 0.0001)
	if real:
		await _frames(8)
		var mesh: MeshInstance3D = main.screen.get_node("Sphere")
		var local: Vector3 = mesh.global_basis.inverse() * -main.camera.global_basis.z
		check("rendered sphere stays aligned after seek", mesh.visible and local.distance_to(direction) < 0.0001
				and absf(main.player.get_position() - 14.0) < 0.1)
	check("camera and trim unchanged", main.camera.global_transform == pose and main.screen.sphere_tilt == tilt)
	check("repeated jump has no drift", marks.jump(scene) and _direction().distance_to(direction) < 0.0001)
	main.screen.clear_scene_rotation()
	check("alignment temporary", main.screen.sphere_basis().is_equal_approx(original))
	main.set_video_mode(VideoMode.new(), false)
	check("flat playback ignores spherical orientation", marks.jump(scene) and main.screen.sphere_basis().is_equal_approx(original))
	if real:
		await _at(5.0)
		main.player.seek.call_deferred(8.0)
		check("seek cancels pending capture", not await marks.add() and marks.entries().size() == 1)
		await _at(6.0)
		main.open_path.call_deferred(lesson)
		check("file change cancels pending capture", not await marks.add() and main.current_path == lesson
				and marks.entries().size() == 1)
	main.close_media()
	check("close clears entries", marks.entries().is_empty() and not marks.jump(scene))
	print("test_scene_bookmarks: %d checks, %d failures" % [checks, failures])
	quit(failures)
