extends SceneTree

## Local edits on the real tablet, including mirrors and room-specific settings.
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
	for i in 5:
		await process_frame
	main.open_path("stub://flat_mono")
	main.set_environment("void")
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	var edits = pane.edits
	var quick: Node = pane.quick
	pane.show_tab(pane.Tab.QUICK)
	pane.hide_toast()
	check("no startup edits", quick.undo.disabled)
	var volume: float = main.volume
	_drag(quick.volume, [25, 30, 40, 42])
	check("drag is live and has one step", is_equal_approx(main.volume, 0.42) and edits._stack.size() == 1)
	check("footer offers undo", pane.toast_button() != null and pane.toast_text() == "Volume")
	if pane.toast_button() != null:
		pane.toast_button().pressed.emit()
	check("undo restores volume and slider", main.volume == volume and quick.undo.disabled
			and W.slider_of(pane.sound._volume).value == round(volume * 100))
	_drag(quick.volume, [30, 35, volume * 100])
	check("returning to start cancels a drag", quick.undo.disabled)
	quick.show_page(1)
	var id := "Sound/Level and timing/Volume"
	quick.pins.pin(id)
	_drag(quick.pins.controls[id], [30, 35, 40])
	_drag(quick.pins.controls[id], [43, 47])
	pane.hide_toast()
	check("separate drags survive a dismissed toast", edits._stack.size() == 2 and "Volume" in quick.undo.text)
	quick.undo.pressed.emit()
	check("one drag on a pin", W.slider_of(quick.pins.controls[id]).value == 40)
	edits.undo()
	check("both pins restore", main.volume == volume and quick.undo.disabled)
	var lamp := "Room/Effects/Room light"
	quick.pins.pin(lamp)
	var lamp_start: float = main.room_light
	check("hidden room slider available", quick.pins.controls.has(lamp) and not pane.room._light.is_inside_tree())
	if quick.pins.controls.has(lamp):
		_drag(quick.pins.controls[lamp], [0.85, 0.75, 0.45])
		check("detached slider affects room in one step", is_equal_approx(main.room_light, 0.45) and edits._stack.size() == 1)
		edits.undo()
		check("undo restores detached slider", main.room_light == lamp_start and quick.undo.disabled)
	quick.show_page(0)
	pane.show_choice("Other action", "Keep", func(): pass, "Undo", func(): pass)
	W.slider_of(pane.sound._offset).value = 145
	check("offset changed", is_equal_approx(main.player.av_offset, 0.145))
	check("another prompt retains both buttons", pane.toast_text() == "Other action" and pane._toast_button2.visible)
	edits.undo()
	check("offset restored in seconds", is_zero_approx(main.player.av_offset))
	pane.hide_toast()
	W.slider_of(quick.volume).value = 55
	main.set_volume(0.23)
	edits.undo()
	check("later remote change wins", is_equal_approx(main.volume, 0.23) and quick.undo.disabled)
	var slider := W.slider_of(quick.volume)
	slider.drag_started.emit()
	slider.value = 40
	main.set_volume(0.66)
	slider.value = 56
	slider.drag_ended.emit(true)
	edits.undo()
	check("remote update during a drag survives undo", is_equal_approx(main.volume, 0.66) and quick.undo.disabled)
	var speed: float = main.features.speed.speed
	quick.speed.get_child(4).pressed.emit()
	check("speed choice recorded", not quick.undo.disabled and main.features.speed.speed == 1.5)
	edits.undo()
	check("speed restored", main.features.speed.speed == speed)
	var width: float = main.screen_width
	var distance: float = main.screen_distance
	_drag(pane.picture._rows.width, [6, 7, 8])
	_drag(pane.picture._rows.distance, [5, 6])
	edits.undo()
	check("distance undone separately", main.screen_distance == distance and main.screen_width == 8.0)
	edits.undo()
	check("width restored", main.screen_width == width)
	pane.show_tab(pane.Tab.PICTURE)
	pane.show_section("Screen")
	pane.picture._presets.get_child(pane.picture._preset_ids.find("in_bed")).pressed.emit()
	check("preset adjusts pose and distance", main.features.pose.lying and main.screen_distance == 2.4)
	edits.undo()
	check("one step restores pose, size and distance", not main.features.pose.lying and main.screen_width == width
			and main.screen_distance == distance and quick.undo.disabled)
	var zoom: Node = main.features.zoom
	zoom.set_zoom(2.0)
	zoom.set_pan(Vector2(0.15, -0.1))
	_drag(pane.picture._rows.zoom, [1.5, 1.0])
	check("zoom out clamps pan", zoom.pan == Vector2.ZERO)
	edits.undo()
	check("undo restores zoom and pan", zoom.zoom == 2.0 and zoom.pan == Vector2(0.15, -0.1))
	pane.show_section("Picture")
	var pc: Node = main.features.picture
	var before: Dictionary = pc.values.duplicate()
	W.slider_of(pane.picture._rows.pc_contrast).value = 1.3
	W.slider_of(pane.picture._rows.pc_sharpen).value = 0.65
	var tweaked: Dictionary = pc.values.duplicate()
	var reset := _button(pane.picture, "Reset picture")
	check("picture reset available", reset != null)
	if reset != null:
		reset.pressed.emit()
		check("reset returns to defaults", pc.values == before)
		edits.undo()
		check("reset restores all channels together", pc.values == tweaked)
	edits.undo()
	check("one channel restored", pc.values.sharpen == before.sharpen and pc.values.contrast == tweaked.contrast)
	edits.undo()
	check("all channels restored", pc.values == before and quick.undo.disabled)
	var light: float = main.room_light
	pane.show_tab(pane.Tab.ROOM)
	pane.show_section("Effects")
	W.slider_of(pane.room._light).value = 0.35
	check("room light in %s recorded at %s from %s" % [main.env_id, main.room_light, light],
			is_equal_approx(main.room_light, 0.35) and edits._stack.size() == 1)
	pane.show_section("Environment")
	pane.room._env_rows[pane.room._env_ids.find("cinema")].pressed.emit()
	check("room %s recorded above light (%d)" % [main.env_id, edits._stack.size()],
			main.env_id == "cinema" and edits._stack.size() == 2)
	var dim: bool = main.features.light_follow.enabled
	pane.room._follow.button_pressed = not dim
	edits.undo()
	check("toggle undone in new room", pane.room._follow.button_pressed == dim and main.features.light_follow.enabled == dim)
	edits.undo()
	check("room restored with edits (%s, %s)" % [main.env_id, main.room_light],
			main.env_id == "void" and is_equal_approx(main.room_light, 0.35))
	edits.undo()
	check("light restored in original room", main.room_light == light and W.slider_of(pane.room._light).value == light)
	for i in 30:
		W.slider_of(pane.sound._volume).value = 10 + i
	check("history is bounded", edits._stack.size() == edits.LIMIT)
	main.set_environment("cinema")
	check("outside room change invalidates history", quick.undo.disabled)
	pane.show_section("Effects")
	W.slider_of(pane.room._light).value = 0.55
	check("light changed before file change", not quick.undo.disabled)
	main.open_path("stub://flat_sbs")
	check("new file clears stack and local toast", quick.undo.disabled and pane.toast_text() != "Room light")
	var end := Time.get_ticks_msec() + 3000
	while main.features.speakers._detect_task >= 0 and Time.get_ticks_msec() < end:
		await process_frame
	print("test_edit_history: %d checks, %s" % [checks, "all passed" if failures == 0 else "%d FAILED" % failures])
	quit(failures)


func _drag(row: Control, values: Array) -> void:
	var slider := W.slider_of(row)
	slider.drag_started.emit()
	for v in values:
		slider.value = v
	slider.drag_ended.emit(true)


func _button(node: Node, title: String) -> Button:
	if node is Button and node.text == title:
		return node
	for child in node.get_children():
		var result := _button(child, title)
		if result != null:
			return result
	return null


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)
