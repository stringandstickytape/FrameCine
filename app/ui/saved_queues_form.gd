extends VBoxContainer

signal closed
const W := preload("res://ui/pane_widgets.gd")
const SearchForm := preload("res://ui/search_form.gd")
const Saved := preload("res://scripts/play/saved_queues.gd")

var queue: Node
var _body: VBoxContainer
var _lists: VBoxContainer
var _keyboard: SearchForm
var _note: Label
var _save: Button
var _previous: Button
var _confirm := ""


func _ready() -> void:
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	_save = W.button("Save queue", func() -> void:
		_body.visible = false
		_keyboard.visible = true
		_keyboard.set_texts(tr("Queue name"), tr("Save queue"), tr("Queue name"))
		_keyboard.edit(""))
	_previous = W.button("Restore previous session", func() -> void: _restore(queue.previous_session))
	_body.add_child(W.flow([W.button("Back", func() -> void: closed.emit()), _save, _previous]))
	_note = W.label("", &"MutedLabel")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_note)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	_lists = VBoxContainer.new()
	_lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_lists)
	_keyboard = SearchForm.new()
	_keyboard.cancelled.connect(func() -> void: _draw())
	_keyboard.search_requested.connect(_save_as)
	add_child(_keyboard)


func open(q: Node) -> void:
	queue = q
	visible = true
	_confirm = ""
	_draw()


func _draw(message := "") -> void:
	_keyboard.visible = false
	_body.visible = true
	_previous.visible = not queue.previous_session.is_empty()
	_save.disabled = queue.snapshot().is_empty()
	_note.text = tr("Select a queue to play from its saved selection.")
	if _save.disabled:
		_note.text = tr("Save up to 2000 local files, saved share files or test patterns.")
	if message != "":
		_note.text = message
	for c in _lists.get_children():
		_lists.remove_child(c)
		c.queue_free()
	var lists := Saved.read(queue.main.settings)
	for key: Variant in lists:
		if not key is String:
			continue
		var row := W.hbox()
		var play := W.button("", _restore.bind(lists[key]))
		play.clip_text = true
		play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		play.alignment = HORIZONTAL_ALIGNMENT_LEFT
		W.content(play)
		play.text = key
		row.add_child(play)
		if _confirm == key:
			row.add_child(W.button("Confirm removal", _remove.bind(key)))
			row.add_child(W.button("Cancel", _ask.bind("")))
		else:
			row.add_child(W.button("Remove", _ask.bind(key)))
		_lists.add_child(row)


func _ask(key: String) -> void:
	_confirm = key
	_draw()


func _save_as(key: String) -> void:
	_confirm = ""
	if Saved.save(queue.main.settings, key, queue.snapshot()):
		_draw(tr("Queue saved."))
	else:
		_draw(tr("Use a new name up to 64 characters. You can save 32 queues."))


func _remove(key: String) -> void:
	Saved.remove(queue.main.settings, key)
	_ask("")


func _restore(value: Variant) -> void:
	if queue.restore(value):
		closed.emit()
	else:
		_draw(tr("Check the selected file and saved shares. The queue was not changed."))
