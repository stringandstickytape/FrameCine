extends SceneTree

## Cinema mode with the tablet, live lighting and a simulated paired PC.
## CINEMA_CLIP optionally supplies a short local film to run to completion.
const Service := preload("res://scripts/pc/pc_service.gd")
const Session := preload("res://scripts/pc/pc_session.gd")
const W := preload("res://ui/pane_widgets.gd")

var main: Node3D
var checks := 0
var failures := 0
var ended := false


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	await frames(8)
	var ui: Node = main.ui
	var pane: Node = ui.ui
	var f: Node = main.features
	var cinema: Node = ui.cinema
	var button: Button = pane.quick.cinema
	pane.show_tab(pane.Tab.QUICK)
	check("disabled with no source", button.disabled)
	main.open_path("stub://flat_mono")
	ui.show_panel()
	pane.show_tab(pane.Tab.ROOM)
	pane.show_section("The showing")
	W.slider_of(pane.room._film_light).value = 0.2
	pane.room._mute_room.button_pressed = true
	check("dedicated preferences", is_equal_approx(main.settings.get_value("cinema", "light", -1), 0.2)
			and main.settings.get_value("cinema", "mute_room", false))
	f.light_follow.set_enabled(false)
	f.speed.set_speed(1.5)
	main.set_overlay(true)
	main.set_room_light(0.8)
	f.gaze.set_pip(true)
	pane.show_tab(pane.Tab.QUICK)
	main.player.pause()
	ui.keyboard.set_shown(true)
	main.local_agents._show_pane(true)
	var pc: Node = f.pc_windows
	var service := Service.new()
	service.clients = Service.AssistantClients.new()
	var session := Session.new()
	session.client_id = "paired-device"
	session.windows.assign([{"id": "w:1", "title": "test", "app": "player", "kind": "window"}])
	service._sessions[session.client_id] = session
	pc.service = service
	var window: Node3D = pc.open_window(session.client_id, "w:1")
	var window_pose := window.global_transform
	check("ready with both panes", not button.disabled and main.local_agents.pane_shown() and pc.focused == window)
	button.button_pressed = true
	check("one press plays, hides menu and keyboard", cinema.active and main.player.is_playing()
			and not ui.is_open() and not ui.keyboard.visible)
	check("idle panes hidden and focus released", not main.local_agents.pane_shown() and pc.focused == null
			and not window.is_visible_in_tree() and pc.pane_hit(Vector3.ZERO, Vector3.FORWARD).is_empty())
	check("hidden PC is silent", not session.sound_on)
	check("overlay and gaze suppressed", not main.overlay.visible and not f.gaze.pip)
	check("normal speed and muted room only", main.player.speed == 1.0 and f.env_audio.bus_volume_db() == -80.0
			and f.env_audio.environment_db == f.env_audio.DEFAULT_DB)
	f.light_follow._process(0.0)
	f.room_light._step(2.1)
	check("one dimming factor, no saved change", is_equal_approx(f.room_light.effective(), 0.16)
			and not f.light_follow.enabled and is_equal_approx(main.room_light, 0.8))
	var hand: Node3D = main.right_hand
	hand.set_laser(true, 2.0, true)
	hand.update_idle(0.0, false)
	cinema._process(2.1)
	check("idle model, laser and dot hidden", not hand.visual.visible and not hand._laser.visible and not hand._dot.visible)
	hand.set_laser(true, 3.0, true)
	hand.position.x += 0.001
	cinema._process(0.01)
	check("pose jitter and laser refresh stay hidden", not hand.visual.visible and not hand._laser.visible)
	hand.position.x += 0.04
	cinema._process(0.01)
	check("motion wakes the hand and its pointer", hand.visual.visible and hand._laser.visible and hand._dot.visible)
	cinema._process(2.1)
	hand.trigger_down = true
	cinema._process(0.01)
	check("trigger wakes a stationary controller", hand.visual.visible)
	hand.trigger_down = false
	ui.world_toast.hide_now()
	ui.notify("Downloading")
	check("routine notice quiet", not ui.world_toast.visible)
	ui.controller_battery.low.emit("left", 8)
	check("battery warning comes through", ui.world_toast.visible and "8" in ui.world_toast.text)
	ui.notify("Decoder stopped", 15.0, true)
	check("playback failure comes through", ui.world_toast.text == "Decoder stopped")
	ui.card.show_card({"text": "Comment"})
	check("passive card cannot take a click", not ui.card.is_showing())
	ui.card.show_card({"text": "Question", "actions": [{"id": "yes"}]})
	check("action still available", ui.card.is_showing())
	ui.card.dismiss()
	main.player.pause()
	check("pause lifts lights", f.light_follow.wanted() == 1.0)
	main.player.play()
	ui.show_panel()
	check("menu still reachable", button.button_pressed and cinema.active and f.light_follow.wanted() == 1.0)
	button.button_pressed = false
	check("manual exit restores sound and speed", not cinema.active and f.speed.speed == 1.5
			and f.env_audio.bus_volume_db() > -80.0)
	check("keyboard and terminal restored", ui.keyboard.visible and main.local_agents.pane_shown())
	check("same PC stream, placement and focus", window.is_visible_in_tree() and pc.focused == window
			and window.global_transform.is_equal_approx(window_pose))
	check("PC audio restored", session.sound_on)
	check("gaze restored", f.gaze.pip)
	ui.keyboard.set_shown(false)
	main.local_agents.hide_pane()
	button.button_pressed = true
	service._sessions.clear()
	pc._on_sessions_changed()
	pc.service = null
	service.free()
	f.speed.set_speed(1.25)
	main.open_path("stub://flat_sbs")
	check("another film restores scene without reviving a disconnected window",
			not cinema.active and pc.visible and pc.panes.is_empty() and ui.is_open())
	check("explicit speed change retained", f.speed.speed == 1.25)
	cinema.set_normal_speed(false)
	button.button_pressed = true
	check("speed override optional", f.speed.speed == 1.25)
	main.close_media()
	check("stop exits and disables cinema mode", not cinema.active and button.disabled and ui.is_open())
	var clip := OS.get_environment("CINEMA_CLIP")
	main.open_path(clip if clip != "" else "stub://flat_mono")
	main.playback_ended.connect(func() -> void: ended = true)
	if clip != "":
		main.player.pause()
		check("second film opening", f.pip.open(clip))
	cinema.set_normal_speed(true)
	var pose: Transform3D = ui.tablet.global_transform
	button.button_pressed = true
	check("final film started in cinema mode", cinema.active and not ui.is_open())
	if clip != "":
		var until := Time.get_ticks_msec() + 45000
		while f.pip.state == "opening" and Time.get_ticks_msec() < until:
			await process_frame
		check("late corner film stays hidden", f.pip.state == "playing" and not f.pip.quad.visible)
		while not ended and Time.get_ticks_msec() < until:
			await process_frame
		check("local film reached EOF", ended and main.player.get_position() > 0.5 and main.player.source.last_error == "")
		check("corner film restored at its place", f.pip.quad.visible and f.pip.source.get_position() < 0.5)
		f.pip.close()
	else:
		main.player.pause()
		main.player.ended.emit()
	check("end restores scene and controller", ended and not cinema.active and ui.is_open()
			and ui.tablet.global_transform.is_equal_approx(pose) and not button.button_pressed and hand.visual.visible)
	f.light_follow._process(0.0)
	f.room_light._step(1.0)
	check("restored brightness %s after end" % f.room_light.effective(), is_equal_approx(f.room_light.effective(), 0.8))
	check("restored speed %s and ambience after end" % f.speed.speed, f.speed.speed == 1.25 and not f.env_audio.cinema_muted)
	ui.hide_panel()
	check("saved overlay visible again", main.overlay.visible)
	await frames(3)
	print("test_cinema_mode: %d checks, %s" % [checks, "all passed" if failures == 0 else "%d FAILED" % failures])
	quit(failures)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)
