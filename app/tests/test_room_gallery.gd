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
		await RenderingServer.frame_post_draw
		var view: Image = main.ui.panel.viewport.get_texture().get_image()
		view.resize(960, roundi(960.0 * view.get_height() / view.get_width()), Image.INTERPOLATE_LANCZOS)
		check("save the gallery view", view.save_png(shot) == OK)
	if gallery.buttons.has("cinema"):
		var button: Button = gallery.buttons["cinema"]
		check("card fits room tab", button.get_global_rect().end.x <= pane.room.get_global_rect().end.x)
		button.pressed.emit()
		await _frames(4)
		check("picking a card changes room and keeps film", main.env_id == "cinema" and main.player.source == original)
		I18n.set_language("zh_CN")
		await _frames(2)
		check("translated caption", button.get_node("Title").text == "影院")
		I18n.set_language("en")
	pane.room.scroll_vertical = gallery._stride * (gallery.ids.find("passthrough") / gallery._columns)
	await _frames(6)
	check("passthrough has no camera capture", gallery.buttons.has("passthrough") and not _loaded(gallery, "passthrough"))
	pane.room.scroll_vertical = 100000
	await _frames(8)
	check("last row reachable", gallery.buttons.has(gallery.ids[-1]) and not gallery.buttons.has("cinema"))
	check("bounded cache", gallery.images._textures.size() <= Gallery.CACHE_LIMIT)
	pane.show_section("Environment")
	await _frames(3)
	check("leaving releases the visible window", gallery.buttons.is_empty())
	pane.show_section("Gallery")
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
		check("all shipped thumbnails load (%d rooms): %s" % [gallery.ids.size(), str(missing)], missing.is_empty())
	print("test_room_gallery: %d checks, %s" % [checks, "all passed" if failures == 0 else "%d FAILED" % failures])
	quit(failures)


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
