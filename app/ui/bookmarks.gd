extends VBoxContainer

const W := preload("res://ui/pane_widgets.gd")
const Keyboard := preload("res://ui/onscreen_keyboard.gd")
const Bookmarks := preload("res://scripts/play/scene_bookmarks.gd")
const PAGE_SIZE := 5

var add: Button
var rows := W.vbox()
var field: LineEdit
var editor: VBoxContainer
var _list := W.vbox()
var _status := W.label("", &"MutedLabel")
var _pages := W.hbox()
var _page_label := W.label("")
var _previous: Button
var _next: Button
var _page := 0
var _editing := {}
var _marks: Bookmarks
var _quick: ScrollContainer
var _ready_for_video := false
var _opening := -1


func bind(quick: ScrollContainer, marks: Bookmarks) -> void:
	_quick = quick
	_marks = marks
	add = W.button("Bookmark here", _add)
	add_child(_list)
	W.content(_status)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(add)
	_list.add_child(_status)
	_list.add_child(rows)
	_list.add_child(_pages)
	_previous = W.button("Previous", _turn.bind(-1))
	_next = W.button("Next", _turn.bind(1))
	_pages.add_child(_previous)
	_pages.add_child(_page_label)
	_pages.add_child(_next)
	_marks.changed.connect(_changed)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_refresh()
		else:
			_close_editor())


func _changed() -> void:
	_close_editor()
	if _opening != _marks.main.player.opening_id():
		_opening = _marks.main.player.opening_id()
		_page = 0
	_clear_rows()
	if is_visible_in_tree():
		_refresh()


func _clear_rows() -> void:
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()


func tick() -> void:
	if not is_visible_in_tree():
		return
	if _ready_for_video != _marks.available():
		_refresh()
	else:
		add.disabled = not _marks.can_add()


func _turn(delta: int) -> void:
	_page += delta
	_quick.scroll_vertical = 0
	_refresh()


func _refresh() -> void:
	_ready_for_video = _marks.available()
	add.disabled = not _marks.can_add()
	var entries := _marks.entries()
	_status.visible = entries.is_empty()
	_status.text = tr("Bookmark a moment to return to it later.") if _ready_for_video else tr("Open a seekable video to add bookmarks.")
	var last := maxi(0, ceili(float(entries.size()) / PAGE_SIZE) - 1)
	_page = clampi(_page, 0, last)
	_previous.disabled = _page == 0
	_next.disabled = _page == last
	_pages.visible = last > 0
	_page_label.text = "%d / %d" % [_page + 1, last + 1]
	_clear_rows()
	for mark: Dictionary in entries.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE):
		var image := TextureButton.new()
		image.custom_minimum_size = Vector2(128, 72)
		image.ignore_texture_size = true
		image.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_normal = Bookmarks.thumbnail(mark)
		image.visible = image.texture_normal != null
		image.focus_mode = Control.FOCUS_NONE
		image.pressed.connect(_marks.jump.bind(mark))
		var jump := W.button(tr("Go to %s") % W.clock(mark.time), _marks.jump.bind(mark))
		jump.alignment = HORIZONTAL_ALIGNMENT_LEFT
		W.content(jump)
		var info := W.vbox()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(jump)
		if mark.note != "":
			var note := W.label(mark.note)
			W.content(note)
			note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(note)
		var edit := W.button("Note", _edit.bind(mark))
		var remove := W.button("Delete", Callable())
		remove.pressed.connect(_confirm.bind(mark, remove))
		rows.add_child(W.hbox([image, info, edit, remove]))


func _add() -> void:
	add.disabled = true
	var t: float = _marks.main.player.get_position()
	if await _marks.add() and is_visible_in_tree():
		var i := 0
		for m: Dictionary in _marks.entries():
			if m.time <= t:
				i += 1
		var page := floori(maxi(0, i - 1) / float(PAGE_SIZE))
		if page != _page:
			_page = page
			_refresh()
		if i > 0:
			_quick.ensure_control_visible.call_deferred(rows.get_child((i - 1) % PAGE_SIZE))
	tick()


func _confirm(mark: Dictionary, button: Button) -> void:
	if button.get_meta("confirm", false):
		_marks.remove(mark)
		return
	button.set_meta("confirm", true)
	button.text = "Delete?"
	await get_tree().create_timer(4.0).timeout
	if is_instance_valid(button):
		button.set_meta("confirm", false)
		button.text = "Delete"


func _edit(mark: Dictionary) -> void:
	if editor == null:
		editor = W.vbox()
		field = LineEdit.new()
		add_child(editor)
		field.virtual_keyboard_enabled = false
		field.max_length = Bookmarks.NOTE_LIMIT
		field.placeholder_text = "Optional note"
		field.text_submitted.connect(func(_text: String) -> void: _save())
		editor.add_child(field)
		editor.add_child(W.hbox([W.button("Save", _save), W.button("Cancel", _close_editor)]))
		var keyboard := Keyboard.new()
		keyboard.target = field
		keyboard.done.connect(_save)
		editor.add_child(keyboard)
	_editing = mark
	_marks.main.ui.ui.set_form_mode(true)
	_quick.scroll_vertical = 0
	_list.visible = false
	editor.visible = true
	field.text = mark.note
	field.grab_focus.call_deferred()
	field.caret_column = field.text.length()


func _save() -> void:
	if not _editing.is_empty():
		_marks.edit(_editing, field.text)


func _close_editor() -> void:
	if _editing.is_empty():
		return
	_editing = {}
	field.release_focus()
	field.text = ""
	editor.visible = false
	_list.visible = true
	_marks.main.ui.ui.set_form_mode(false)
