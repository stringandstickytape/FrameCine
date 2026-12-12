extends VBoxContainer

const W := preload("res://ui/pane_widgets.gd")
const SearchForm := preload("res://ui/search_form.gd")
var room: ScrollContainer
var rooms: Node
var save: Button
var update: Button
var original: Button
var choices := W.vbox()
var status := W.label("", &"AccentLabel")
var form: SearchForm
var _body := W.vbox()
var _confirm := ""


func bind(tab: ScrollContainer, feature: Node) -> void:
	room = tab
	rooms = feature
	add_child(_body)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	W.content(status)
	_body.add_child(status)
	save = W.button("Save room as", _name)
	update = W.button("Update copy", _update)
	original = W.button("Open original", rooms.original)
	_body.add_child(W.flow([save, update, original]))
	_body.add_child(W.help("Save a copy before making changes. Update it to keep your edits. Opening another room discards unsaved changes."))
	var note := W.label("Copies include mixed reality windows. Check that your surroundings still match before opening one.", &"MutedLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(note)
	_body.add_child(choices)
	rooms.changed.connect(sync)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			sync()
		else:
			_close())


func sync() -> void:
	if not is_visible_in_tree():
		return
	_confirm = ""
	status.text = tr("Editing copy · %s") % rooms.active if rooms.active != "" else tr("Original room")
	update.visible = rooms.active != ""
	original.visible = update.visible
	for node in choices.get_children():
		choices.remove_child(node)
		node.queue_free()
	for label: String in rooms.names():
		var open := W.button("", _open.bind(label))
		W.content(open)
		open.text = label
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		open.clip_text = true
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var remove := W.button("Delete", Callable())
		remove.pressed.connect(_ask.bind(label, remove))
		choices.add_child(W.hbox([open, remove]))


func _name() -> void:
	if form == null:
		form = SearchForm.new()
		form.set_texts("Save personal room", "Save", "Room name") # i18n
		form.cancelled.connect(_close)
		form.search_requested.connect(_save)
		add_child(form)
		form.get_field().max_length = 40
	room.app.ui.ui.set_form_mode(true)
	room.scroll_vertical = 0
	_body.visible = false
	form.visible = true
	form.edit("")


func _close() -> void:
	if form == null or not form.visible:
		return
	form.visible = false
	_body.visible = true
	room.app.ui.ui.set_form_mode(false)


func _save(label: String) -> void:
	if rooms.save_as(label):
		_close()
		sync()
	else:
		room.app.ui.notify(rooms.error)


func _update() -> void:
	if rooms.save_as(rooms.active, true):
		room.app.ui.notify(tr("Room updated"))
	else:
		room.app.ui.notify(rooms.error)


func _open(label: String) -> void:
	if rooms.use(label):
		room.sync()
	else:
		room.app.ui.notify(rooms.error)


func _ask(label: String, button: Button) -> void:
	if _confirm == label:
		if not rooms.remove(label):
			room.app.ui.notify(rooms.error)
		return
	for line in choices.get_children():
		line.get_child(1).text = "Delete"
	_confirm = label
	button.text = "Delete?"
