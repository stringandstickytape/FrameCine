extends Node

## One film at a time. Keep temporary overrides separate from the room, sound and
## controller preferences. Menus remain available even with both controllers idle.
signal changed

var layer: Node
var app: Node
var active := false
var light := 0.15
var normal_speed := true
var mute_room := false
var _path := ""
var _previous_speed := -1.0
var _panel := false
var _keyboard := false
var _tablet_pose := Transform3D.IDENTITY
var _agent := ""
var _agent_visible := false
var _gaze := false
var _pc_visible := false
var _focused: WeakRef


func setup(ui: Node) -> void:
	layer = ui
	app = ui.app
	light = clampf(float(app.settings.get_value("cinema", "light", light)), 0.0, 1.0)
	normal_speed = bool(app.settings.get_value("cinema", "normal_speed", normal_speed))
	mute_room = bool(app.settings.get_value("cinema", "mute_room", mute_room))
	app.file_opened.connect(_file_changed)
	set_process(false)


func available() -> bool:
	return app.player.has_source() and not app.player.source.is_placeholder \
			and app.player.source.get_kind() in ["hw", "lab", "stub"]


func set_light(value: float) -> void:
	light = clampf(value, 0.0, 1.0)
	app.settings.set_value("cinema", "light", light)
	if active:
		app.features.light_follow.cinema_level = light


func set_normal_speed(on: bool) -> void:
	normal_speed = on
	app.settings.set_value("cinema", "normal_speed", on)
	_apply_speed()


func set_mute_room(on: bool) -> void:
	mute_room = on
	app.settings.set_value("cinema", "mute_room", on)
	if active:
		app.features.env_audio.cinema_muted = mute_room


func _apply_speed() -> void:
	var speed: Node = app.features.speed
	if active and normal_speed:
		if _previous_speed < 0.0:
			_previous_speed = speed.speed
			speed.reset()
	elif _previous_speed >= 0.0:
		# Keep a deliberate speed change made during the film.
		if is_equal_approx(speed.speed, 1.0):
			speed.set_speed(_previous_speed)
		_previous_speed = -1.0


func set_active(on: bool) -> void:
	if active == on or (on and not available()):
		return
	active = on
	set_process(on)
	var f: Node = app.features
	f.light_follow.cinema_level = light if on else -1.0
	f.preshow.cinema_lighting(on)
	f.env_audio.cinema_muted = on and mute_room
	f.companion.cinema_quiet = on
	f.pip.set_cinema_hidden(on)
	layer.card.cinema_quiet = on
	_apply_speed()
	if on:
		_path = app.current_path
		_panel = layer.is_open()
		_tablet_pose = layer.tablet.global_transform
		_keyboard = layer.keyboard.visible
		_agent = app.local_agents.active
		_agent_visible = app.local_agents.pane_shown()
		_gaze = f.gaze.pip
		if _gaze:
			f.gaze.set_pip(false)
		var toast: Node = f.companion.toast
		if toast != null and toast.current.get("kind") == "remark":
			toast.hide_toast(str(toast.current.get("id", "")))
		_pc_visible = f.pc_windows.visible
		_focused = weakref(f.pc_windows.focused) if f.pc_windows.focused != null else null
		f.pc_windows.hide_for_film()
		if _agent_visible:
			app.local_agents.hide_pane()
		if _keyboard:
			layer.keyboard.set_shown(false)
		layer.hide_panel()
		if not app.player.is_playing() and f.companion.gate.is_empty():
			app.player.play()
	else:
		for hand in app.hands:
			hand.update_idle(0.0, false)
		if _pc_visible:
			f.pc_windows.show_after_film()
		if _gaze:
			f.gaze.set_pip(true)
		if _agent_visible and _agent == app.local_agents.active and not app.local_agents.pane_shown():
			app.local_agents.toggle_pane()
		if _focused != null and _focused.get_ref() in f.pc_windows.panes:
			f.pc_windows.set_focus(_focused.get_ref())
		_focused = null
		if _panel and not layer.is_open():
			layer.show_panel()
			layer.tablet.global_transform = _tablet_pose
			layer.panel.global_transform = layer.tablet.panel_transform()
		if _keyboard and not layer.keyboard.visible:
			layer.keyboard.set_shown(true)
	app._update_overlay_visibility()
	changed.emit()


func _file_changed(path: String) -> void:
	if active and (path != _path or not available()):
		set_active(false)


func _process(delta: float) -> void:
	# Gapless transitions and failed opens need not emit file_opened.
	if app.current_path != _path or not app.player.has_source():
		set_active(false)
		return
	var idle_allowed: bool = app.player.is_playing() and not layer.is_open() and not layer.keyboard.visible \
			and not layer.is_picking_seat() and not layer.is_marking_window() and not layer.is_placing_object()
	for hand in app.hands:
		hand.update_idle(delta, idle_allowed)
