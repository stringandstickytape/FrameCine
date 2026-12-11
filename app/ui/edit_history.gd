extends RefCounted

## Only explicit tablet actions go through here. Read the model on both sides of the
## action so units, clamping and compound controls survive a round trip. Store no
## widgets or environments in history (both can disappear during a room change).
const LIMIT := 24

var pane: Node
var _stack: Array[Dictionary] = []
var _switching := false
var _generation := 0


func bind(ui: Node) -> void:
	pane = ui
	pane.app.file_opened.connect(func(_path: String) -> void: clear())
	pane.app.environment_changed.connect(func(_room: String, _light: float) -> void:
		if not _switching:
			clear())


func clear() -> void:
	_generation += 1
	_stack.clear()
	_refresh()


func watch(control: Control, read: Callable, restore: Callable, title := "") -> void:
	var edit := {"read": read, "restore": restore, "title": title if title != "" else str(control.get_meta("setting"))}
	control.set_meta("edit", _apply.bind(edit))
	if control.has_meta("slider"):
		control.set_meta("gesture", edit)
		connect_drag(control, control)


func watch_field(control: Control, target: Object, field: String, restore: Callable, title := "") -> void:
	watch(control, target.get.bind(field), restore, title)


func watch_reset(button: Button, target: Node) -> void:
	watch(button, func(): return target.values.duplicate(), func(values: Dictionary) -> void:
		for key in values:
			target.set_value(key, values[key]), button.text)


## A pin forwards its values to the original control. Both sliders delimit the same edit.
func connect_drag(row: Control, original: Control) -> void:
	if not original.has_meta("gesture"):
		return
	var edit: Dictionary = original.get_meta("gesture")
	var slider: HSlider = row.get_meta("slider")
	slider.drag_started.connect(func() -> void: edit["dragging"] = true)
	slider.drag_ended.connect(func(_changed: bool) -> void: _finish(edit))
	slider.tree_exiting.connect(func() -> void: _finish(edit))


func _finish(edit: Dictionary) -> void:
	edit.erase("dragging")
	if edit.has("pending"):
		var entry: Dictionary = edit["pending"]
		edit.erase("pending")
		_record(entry)


func _apply(action: Callable, edit: Dictionary) -> void:
	var entry := {"title": edit.title, "read": edit.read, "restore": edit.restore,
			"generation": _generation, "before": edit.read.call()}
	action.call()
	entry["room"] = pane.app.env_id
	entry["after"] = edit.read.call()
	if edit.has("dragging"):
		# A remote change mid-drag breaks continuity. Undo only our part.
		var previous: Dictionary = edit.get("pending", {})
		if previous.get("generation") == _generation and previous.after == entry.before:
			entry.before = previous.before
		edit["pending"] = entry
	else:
		_record(entry)


func _record(entry: Dictionary) -> void:
	if entry.generation != _generation or entry.before == entry.after:
		return
	_stack.push_back(entry)
	if _stack.size() > LIMIT:
		_stack.pop_front()
	_refresh()


func refresh_caption() -> void:
	var button: Button = pane.quick.undo
	button.disabled = _stack.is_empty()
	var caption := tr("Undo")
	if not _stack.is_empty():
		caption += "  ·  " + tr(_stack.back().title)
	button.text = caption


func _refresh() -> void:
	refresh_caption()
	# Keep remote Undo, assistant choices and other notices intact.
	if pane._toast_action == undo:
		pane.hide_toast()
	if not _stack.is_empty() and not pane._toast.visible:
		pane.show_toast(tr(_stack.back().title), tr("Undo"), undo)


func undo() -> void:
	if _stack.is_empty():
		return
	var entry: Dictionary = _stack.pop_back()
	# Never roll back a later change from another input or apply a stale edit.
	if entry.room == pane.app.env_id and entry.read.call() == entry.after:
		entry.restore.call(entry.before)
		pane.room.sync()
		pane.quick.sync()
		pane.quick.pins.tick()
	_refresh()


func choose_room(id: String) -> void:
	var app: Node = pane.app
	if app.env_id.begins_with("assistant:"):
		app.set_environment(id)
		return
	_apply(_switch.bind(id), {"title": "Room", "read": app.get.bind("env_id"), "restore": _switch})


func _switch(id: String) -> void:
	for room: Array in pane.app.all_environments():
		if room[0] == id:
			_switching = true
			pane.app.set_environment(id)
			_switching = false
			return


func watch_screen(control: Control, title := "") -> void:
	watch(control, _screen, _restore_screen, title)


func _screen() -> Array:
	var app: Node = pane.app
	return [app.screen_width, app.screen_distance, app.screen_height_offset, app.screen_yaw,
			app.screen.sphere_yaw, app.features.pose.lying]


func _restore_screen(state: Array) -> void:
	var app: Node = pane.app
	app.features.pose.set_lying(state[5])
	if not app.screen_fixed():
		app.screen_yaw = state[3]
		app.screen.sphere_yaw = state[4]
		app.set_screen(state[0], state[1], state[2])
