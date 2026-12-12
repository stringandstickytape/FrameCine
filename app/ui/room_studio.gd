extends VBoxContainer

const PaneStyle := preload("res://ui/pane_style.gd")
const W := preload("res://ui/pane_widgets.gd")
const Exchange := preload("res://scripts/env/room_package.gd")
const Objects := preload("res://scripts/assistant/object_library.gd")
const Schema := preload("res://scripts/assistant/room_schema.gd")
const Form := preload("res://ui/search_form.gd")
const FINISHES := ["walnut_veneer", "brown_leather", "cream_carpet"]
var exchange := Exchange.new()
var app: Node
var body := W.vbox()
var form: Form
var info := W.label("", &"AccentLabel")
var note := W.label("", &"MutedLabel")
var map := Control.new()
var edit := W.vbox()
var turn: Button
var undo: Button
var add: Button
var import_button: Button
var preview: Button
var ambience: HFlowContainer
var points := []
var _dots := []
var selected := 0
var _index := -1
var _package := {}
var _before := {}
var _after: Node
var _busy := false


func bind(main: Node) -> void:
	app = main
	add_child(body)
	for label in [info, note]:
		W.content(label)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(label)
	map.custom_minimum_size.y = 184
	map.clip_contents = true
	map.draw.connect(_draw_plan)
	map.gui_input.connect(_pick)
	body.add_child(map)
	var actions := W.flow([W.button("New copy", _name), W.button("Export room", _export)])
	body.add_child(actions)
	preview = W.button("Browse packages", _browse)
	import_button = W.button("Import copy", _import)
	body.add_child(W.flow([preview, import_button, W.button("Show current", _current)]))
	body.add_child(edit)
	add = W.button("Add plinth", _add)
	turn = W.button("Turn 15°", _change.bind("turn"))
	undo = W.button("Undo edit", _undo)
	edit.add_child(W.flow([add, undo, W.button("Next object", _next)]))
	edit.add_child(W.flow([W.button("Left", _change.bind("left")), W.button("Right", _change.bind("right")),
			W.button("Nearer", _change.bind("near")), W.button("Further", _change.bind("far"))]))
	edit.add_child(W.flow([turn, W.button("Change finish", _change.bind("finish"))]))
	edit.add_child(W.label("Extra room sound"))
	ambience = W.choices(["None", "Rain", "Crickets", "Fire"], _sound)
	edit.add_child(ambience)
	body.add_child(W.help("Create a named copy. Select an object on the plan or use the Built-in objects section to place more."))
	var folder := W.label("", &"MutedLabel")
	folder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	W.content(folder)
	folder.text = ProjectSettings.globalize_path(Exchange.DIR)
	body.add_child(folder)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_current()
		else:
			_close())


func _name() -> void:
	if form == null:
		form = Form.new()
		form.set_texts("New copy", "Save", "Room name") # i18n
		form.cancelled.connect(_close)
		form.search_requested.connect(_copy)
		add_child(form)
		form.get_field().max_length = 34
	body.visible = false
	form.visible = true
	app.ui.ui.set_form_mode(true)
	app.ui.ui.objects.scroll_vertical = 0
	form.edit("")


func _close() -> void:
	if form != null and form.visible:
		form.visible = false
		body.visible = true
		app.ui.ui.set_form_mode(false)


func _doc() -> Dictionary:
	return Objects.editor_for(get_tree()).current_doc()


func _current() -> void:
	_package = {}
	_index = -1
	if exchange.main == null:
		exchange.discover(app)
	_show(_doc())


func _show(d: Dictionary) -> void:
	points = Exchange.plan(d)
	selected = clampi(selected, 0, maxi(0, points.size() - 1))
	map.queue_redraw()
	var label := str(d.get("name", d.get("base", "")))
	if points.size() > 0:
		label += " · " + str(points[selected][0])
	info.text = label
	var can_edit: bool = app.env_id.begins_with("recipe:") and app.env_id == "recipe:" + str(d.get("name", ""))
	edit.visible = _package.is_empty() and can_edit
	undo.disabled = _before.is_empty() or not is_instance_valid(_after) or _after != app.env
	import_button.visible = not _package.is_empty()
	if import_button.visible:
		var stats: Dictionary = _package.performance
		note.text = tr("%s · %d objects · %d triangles · %.1f MB · %d credits") % [d.base, points.size(),
				stats.triangles, stats.texture_mb, _package.credits.size()]
	else:
		note.text = tr("Select a point to adjust it in 25 cm steps.") if can_edit else tr("Start with a copy of this room.")
	var sound := 0
	for i in Exchange.BEDS.size():
		if d.get("systems", []) == Exchange.ambience(Exchange.BEDS[i]):
			sound = i + 1
	W.set_choice(ambience, sound)


func _copy(label: String) -> void:
	_close()
	if _busy:
		return
	var d := _doc()
	d.name = Exchange.unique(label)
	if d.name == "":
		note.text = tr("Choose another room name.")
		return
	await _open({"room": d})


func _open(data: Dictionary) -> void:
	if _busy:
		return
	_busy = true
	var result := await exchange.install(data)
	_busy = false
	if result.ok:
		_before = {}
		_current()
	else:
		note.text = str(result.error)


func _apply(d: Dictionary, remember := true) -> void:
	if _busy or not edit.visible or not _package.is_empty():
		return
	d.schema = Schema.version_for(d)
	if exchange.inspect(d).is_empty():
		note.text = exchange.error
		return
	var prior := _doc()
	_busy = true
	var result: Dictionary = await Objects.editor_for(get_tree()).apply("new", d, "Studio")
	_busy = false
	if result.ok:
		_after = app.env
		_before = prior if remember else {}
		_current()
		if result.has("save_error"):
			note.text = result.save_error
	else:
		note.text = result.error


func _add() -> void:
	var d := _doc()
	var n: int = d.parts.size()
	var label := "Plinth %d" % (n + 1)
	while d.parts.any(func(p: Dictionary) -> bool: return p.name == label):
		n += 1
		label = "Plinth %d" % (n + 1)
	selected = d.parts.size()
	d.parts.append({"object": "box", "name": label, "position": [1.5 if n % 2 == 0 else -1.5, 0.35, -1.5 - floorf(n / 2.0)],
			"scale": [0.54, 0.7, 0.4], "rotation": [0, 0, 0], "material": {"library_material": FINISHES[0]}})
	await _apply(d)


func _undo() -> void:
	if not _before.is_empty() and is_instance_valid(_after) and _after == app.env:
		await _apply(_before, false)


func _next() -> void:
	if not points.is_empty():
		selected = (selected + 1) % points.size()
		_show(_doc())


func _change(action: String) -> void:
	var d := _doc()
	if selected >= d.parts.size():
		return
	var p: Dictionary = d.parts[selected]
	var pos: Array = p.get("position", [0, 0, 0])
	match action:
		"left": pos[0] -= 0.25
		"right": pos[0] += 0.25
		"near": pos[2] += 0.25
		"far": pos[2] -= 0.25
		"turn":
			var rot: Array = p.get("rotation", [0, 0, 0])
			rot[1] = fposmod(rot[1] + 15.0, 360.0)
			p.rotation = rot
		"finish":
			var mat: Dictionary = p.material if p.get("material") is Dictionary else {}
			p.material = {"library_material": FINISHES[(FINISHES.find(mat.get("library_material", "")) + 1) % FINISHES.size()]}
	p.position = pos
	await _apply(d)


func _sound(index: int) -> void:
	var d := _doc()
	d.systems = Exchange.ambience("" if index == 0 else Exchange.BEDS[index - 1])
	await _apply(d)


func _export() -> void:
	if _busy:
		return
	_current()
	var file := exchange.write(_doc())
	note.text = tr("Exported %s") % file if file != "" else exchange.error


func _browse() -> void:
	if _busy:
		return
	var files := exchange.files()
	if files.is_empty():
		note.text = tr("No room packages in the exchange folder.")
		return
	_index = (_index + 1) % files.size()
	_package = exchange.read(files[_index])
	if _package.is_empty():
		_show(_doc())
		note.text = files[_index] + " · " + exchange.error
	else:
		selected = 0
		_show(_package.room)
		info.text = "%d / %d · %s" % [_index + 1, files.size(), info.text]


func _import() -> void:
	if not _package.is_empty():
		await _open(_package)


func _draw_plan() -> void:
	_dots.clear()
	var centre := map.size * 0.5
	var extent := Vector2(3, 2)
	for p: Array in points:
		extent = extent.max(Vector2(p[2], p[3]).abs())
	var scale_m := minf((centre.x - 19) / extent.x, (centre.y - 19) / extent.y)
	map.draw_rect(Rect2(Vector2.ZERO, map.size), PaneStyle.color(&"surface"))
	for i in range(-8, 9):
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			var at: Vector2 = centre + axis * scale_m * i
			var span: Vector2 = axis.orthogonal().abs() * centre
			if Rect2(Vector2.ZERO, map.size).has_point(at):
				map.draw_line(at - span, at + span, PaneStyle.color(&"edge"), 1)
	map.draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -9), centre + Vector2(-7, 7), centre + Vector2(7, 7)]), PaneStyle.color(&"text"))
	for i in points.size():
		var p: Array = points[i]
		var dot := centre + Vector2(p[2], p[3]) * scale_m
		_dots.append(dot)
		var paint := PaneStyle.color(&"accent") if i == selected else PaneStyle.color(&"muted")
		var half := (Vector2(p[4], p[5]) * scale_m * 0.5).max(Vector2(10, 8))
		var angle := deg_to_rad(-float(p[6]))
		if p[1] in ["box", "plane"]:
			var rect := PackedVector2Array()
			for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				rect.append(dot + (half * v).rotated(angle))
			map.draw_colored_polygon(rect, PaneStyle.opacity(paint, 0.5))
			rect.append(rect[0])
			map.draw_polyline(rect, paint, 2.0, true)
		else:
			map.draw_circle(dot, 11, PaneStyle.opacity(paint, 0.6), true, -1, true)
		map.draw_line(dot, dot + Vector2(0, -15).rotated(angle), paint, 2, true)
		map.draw_circle(dot, 4, paint, true, -1, true)


func _pick(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var best := 24.0
		for i in _dots.size():
			var d: float = event.position.distance_to(_dots[i])
			if d < best:
				selected = i
				best = d
		_show(_doc() if _package.is_empty() else _package.room)
