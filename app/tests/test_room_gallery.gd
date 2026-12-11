extends SceneTree

## Launch on the Linux playback fork. GALLERY_CLIP points to a local video for timings.
## Without a clip, the test pattern exercises the same tablet even on a headless build.
const I18n := preload("res://scripts/i18n.gd")
const Gallery := preload("res://ui/room_gallery.gd")
const W := preload("res://ui/pane_widgets.gd")

var main: Node3D
var checks := 0
var failures := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	var box := W.vbox()
	box.add_child(W.section("A"))
	box.add_child(W.label("First"))
	box.add_child(W.section("B"))
	box.add_child(W.label("Other"))
	W.card_layout(box, true)
	W.refresh_cards(box, 500.0, "A")
	var detached: Control = W.cards(box)[1]
	box.free()
	check("detached card released with its tab", not is_instance_valid(detached))
	await _frames(5)
	main.set_environment("void")
	var clip := OS.get_environment("GALLERY_CLIP")
	main.open_path("stub://flat_mono" if clip == "" else clip)
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	var gallery: Gallery = pane.room.gallery
	await _frames(12)
	check("viewer has a playing source", main.player.is_playing() and not main.player.source.is_placeholder
			and (clip == "" or main.player.source.get_kind() != "stub"))
	check("no hidden requests", gallery.images.decoded == 0 and gallery.buttons.is_empty())
	var original: Object = main.player.source
	var before := float(main.player.get_position())
	var started := Time.get_ticks_usec()
	pane.show_tab(pane.Tab.ROOM)
	var room_opened := Time.get_ticks_usec()
	pane.show_section("Gallery")
	var opened := Time.get_ticks_usec()
	var first := -1
	var slowest := 0
	var previous := opened
	var frames := 0
	while frames < 90:
		await process_frame
		var now := Time.get_ticks_usec()
		slowest = maxi(slowest, now - previous)
		previous = now
		frames += 1
		if first < 0 and _loaded(gallery, "cinema"):
			first = now - started
		if first > 0 and frames >= 20:
			break
	var advanced := float(main.player.get_position()) - before
	print("Gallery timing (%s, %s): Room %.2f ms, Gallery %.2f ms, cinema ready %.2f ms, max frame %.2f ms over %d frames, playback +%.3f s, %d decodes" % [
			DisplayServer.get_name(), original.get_kind(), (room_opened - started) / 1000.0,
			(opened - room_opened) / 1000.0, first / 1000.0,
			slowest / 1000.0, frames, advanced, gallery.images.decoded])
	check("gallery opens during playback", main.player.is_playing() and main.player.source == original and advanced > 0.0)
	check("cinema image arrived", first > 0)
	check("windowed rows, no full scan", gallery.buttons.size() < 18 and gallery.images.decoded < 18 and gallery.ids.size() > 90)
	check("gallery includes every room once", gallery.ids.size() == pane.room._env_ids.size()
			and pane.room._env_ids.all(func(id: String) -> bool: return gallery.ids.has(id)))
	check("default seat selected", gallery.buttons.has("void") and gallery.buttons["void"].button_pressed)
	var shot := OS.get_environment("GALLERY_SHOT")
	if shot != "" and DisplayServer.get_name() != "headless":
		await _save_view(shot)
	if gallery.buttons.has("bathysphere"):
		gallery.buttons["bathysphere"].pressed.emit()
		gallery.preview._cancel.pressed.emit()
		await _frames(8)
		check("cancel before first image ignores late replies", gallery.preview._view.texture == null
				and not gallery.preview.visible and main.env_id == "void")
	if gallery.buttons.has("cinema"):
		var button: Button = gallery.buttons["cinema"]
		check("card fits room tab", button.get_global_rect().end.x <= pane.room.get_global_rect().end.x)
		var room: Node = main.env
		main.set_volume(0.45)
		main.features.seat.nudge_by(0, 0.04)
		var nudge: Vector3 = main.features.seat.nudge
		var recent: Variant = main.settings.get_value("view", "recent_rooms", [])
		var preview := gallery.preview
		var position := float(main.player.get_position())
		button.pressed.emit()
		for i in 120:
			await process_frame
			if preview._view.texture != null:
				break
		await _frames(4)
		check("panorama loaded", preview.id == "cinema" and preview._view.texture != null and preview._turn.visible)
		if shot != "" and DisplayServer.get_name() != "headless":
			await _save_view(shot.get_basename() + "-preview.png")
		W.slider_of(preview._turn).value = -60
		await _frames(3)
		check("look around", is_equal_approx(float(preview._material.get_shader_parameter("yaw")), deg_to_rad(-60.0)))
		if shot != "" and DisplayServer.get_name() != "headless":
			await _save_view(shot.get_basename() + "-turned.png")
		I18n.set_language("zh_CN")
		await _frames(2)
		check("translated preview", preview._name.text == "影院")
		preview._cancel.pressed.emit()
		await _frames(6)
		check("cancel keeps room, seat and history", main.env == room and nudge != Vector3.ZERO
				and main.features.seat.nudge == nudge and main.settings.get_value("view", "recent_rooms", []) == recent)
		check("cancel keeps film and volume", main.player.source == original and main.player.is_playing()
				and main.player.get_position() > position and is_equal_approx(main.volume, 0.45))
		check("translated caption", gallery.buttons.has("cinema") and gallery.buttons["cinema"].get_node("Title").text == "影院")
		I18n.set_language("en")
		if gallery.buttons.has("cinema"):
			gallery.buttons["cinema"].pressed.emit()
			check("cached panorama starts facing forward", preview._view.texture != null and W.slider_of(preview._turn).value == 0)
			preview._enter.pressed.emit()
			await _frames(6)
		check("enter changes room and keeps film", main.env_id == "cinema" and main.player.source == original)
	pane.room.scroll_vertical = gallery._stride * (gallery.ids.find("passthrough") / gallery._columns)
	await _frames(6)
	check("passthrough has no camera capture", gallery.buttons.has("passthrough") and not _loaded(gallery, "passthrough"))
	if gallery.buttons.has("passthrough"):
		var scroll: int = pane.room.scroll_vertical
		gallery.buttons["passthrough"].pressed.emit()
		await _frames(4)
		check("private preview has no panorama", gallery.preview._view.texture == null and gallery.preview._missing.visible)
		gallery.preview._cancel.pressed.emit()
		await _frames(6)
		check("cancel restores scroll", pane.room.scroll_vertical == scroll and gallery.buttons.has("passthrough"))
	pane.room.scroll_vertical = 100000
	await _frames(8)
	check("last row reachable", gallery.buttons.has(gallery.ids[-1]) and not gallery.buttons.has("cinema"))
	check("bounded cache", gallery.images._textures.size() <= Gallery.CACHE_LIMIT)
	pane.show_section("Environment")
	await _frames(3)
	check("leaving releases the visible window", gallery.buttons.is_empty())
	pane.show_section("Gallery")
	await _frames(10)
	check("reopening restores last row", gallery.buttons.has(gallery.ids[-1]))
	pane.room.scroll_vertical = 0
	await _frames(10)
	check("can reopen from memory", _loaded(gallery, "cinema"))
	if OS.get_environment("GALLERY_AUDIT") == "1":
		var missing: Array[String] = []
		for id in gallery.ids:
			if id == "passthrough" or pane.room.is_yours(id):
				continue
			var img := Image.new()
			var path := Gallery.path_for(id)
			if not FileAccess.file_exists(path) or img.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path)) != OK \
					or img.get_size() != Gallery.SIZE:
				missing.append(id)
			path = Gallery.Preview.path_for(id)
			if not FileAccess.file_exists(path) or img.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path)) != OK \
					or img.get_size() != Gallery.Preview.SIZE:
				missing.append("panorama " + id)
		check("all shipped views load (%d rooms): %s" % [gallery.ids.size(), str(missing)], missing.is_empty())
	await _test_filters(gallery, original, clip != "")
	print("test_room_gallery: %d checks, %s" % [checks, "all passed" if failures == 0 else "%d FAILED" % failures])
	quit(failures)


func _save_view(path: String) -> void:
	await RenderingServer.frame_post_draw
	var view: Image = main.ui.panel.viewport.get_texture().get_image()
	view.resize(960, roundi(960.0 * view.get_height() / view.get_width()), Image.INTERPOLATE_LANCZOS)
	check("save " + path.get_file(), view.save_png(path) == OK)


func _test_filters(gallery: Gallery, original: Object, video: bool) -> void:
	var count := gallery.ids.size()
	var battery: Node = main.features.battery
	var tab: Node = gallery.tab
	check("credit in room details", tab._author.visible and tab._author.text == tr("Built by %s") % "Opus 5.5 High")
	var expected := {"Dark": "void", "Moving": "bernina_line", "Historical": "tv_1930", "Outdoors": "rooftop_athens",
		"Music": "airship_1931", "Reclining": "flagship", "Cosy": "bookshop_loft", "Immersive": "bathysphere"}
	gallery._options.show()
	for key: String in expected:
		gallery._choices[key].button_pressed = true
		check(key, gallery.ids.has(expected[key]) and gallery.ids.size() < count)
		gallery._choices[key].button_pressed = false
	gallery._choices["Moving"].button_pressed = true
	gallery._choices["Music"].button_pressed = true
	await _frames(5)
	check("moving and music", gallery.ids.has("airship_1931") and not gallery.ids.has("bernina_line")
			and not gallery.ids.has("shopfront_1906") and gallery.buttons.has("airship_1931"))
	I18n.set_language("zh_CN")
	await _frames(3)
	check("translated filter results", gallery._summary.text.contains("房间") and gallery.ids.has("airship_1931"))
	I18n.set_language("en")
	gallery._power.button_pressed = true
	await _frames(3)
	check("no estimates or unknown draw", gallery.ids.is_empty() and gallery.buttons.is_empty()
			and gallery._summary.text == "No rooms match")
	main.settings.set_value("env_airship_1931", "playback_watts", 9.5)
	battery.room_power_changed.emit("airship_1931")
	await _frames(6)
	check("power combines with both tags and displays watts", gallery.ids == ["airship_1931"]
			and gallery.buttons.has("airship_1931") and gallery.buttons["airship_1931"].get_node("Title").text.ends_with("9.5 W"))
	W.slider_of(gallery._limit).value = 9.0
	check("above threshold hidden", gallery.ids.is_empty())
	W.slider_of(gallery._limit).value = 9.5
	check("threshold inclusive", gallery.ids == ["airship_1931"])
	gallery._clear.pressed.emit()
	await _frames(4)
	check("clear restores cards", gallery.ids.size() == count and gallery.buttons.has("cinema")
			and not gallery._clear.visible and not gallery._limit.get_parent().visible)
	check("filters leave film and room alone", main.player.source == original and main.env_id == "cinema")
	if video:
		var gauge := {"discharging": true, "watts_now": 8.0}
		battery._sample_room(gauge)
		battery._sample_room({"discharging": false, "watts_now": 20.0})
		battery._sample_room(gauge)
		battery._sample_room(gauge)
		check("charging broke the sample window", battery.room_watts("cinema") == 0.0)
		battery._sample_room({"discharging": true, "watts_now": 11.0})
		check("three playback samples averaged", battery.room_watts("cinema") == 9.0)


func _loaded(gallery: Gallery, id: String) -> bool:
	return gallery.buttons.has(id) and gallery.buttons[id].get_node("Art").texture.get_size() == Vector2(Gallery.SIZE)


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
