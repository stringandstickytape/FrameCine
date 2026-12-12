extends VBoxContainer

## One selected video. A field opens the same VR keyboard used in Search.
signal closed(saved: bool)
const Fetch := preload("res://scripts/assistant/assistant_fetch.gd")
const W := preload("res://ui/pane_widgets.gd")
const SearchForm := preload("res://ui/search_form.gd")
const Manage := preload("res://scripts/library/library_manage.gd")
const Copy := preload("res://scripts/library/library_copy.gd")
const Index := preload("res://scripts/library/library_index.gd")

var app: Node
var data := {}
var editing := false
var _fields := {}
var _names := {}
var _body: VBoxContainer
var _type: HFlowContainer
var _nearby: Button
var _confirm: Button
var _note: Label
var _keyboard: SearchForm
var _field := ""


func _ready() -> void:
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	_type = W.choices(["Film", "Episode"], func(i: int) -> void:
		data.tv = i == 1
		_sync())
	_body.add_child(_type)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(fields)
	_names = {"title": tr("Title"), "show": tr("Show name"), "year": tr("Year"),
			"season": tr("Season"), "episode": tr("Episode"), "plot": tr("Plot"),
			"stem": tr("Filename without extension")}
	for key: String in _names:
		var b := W.button("", func() -> void: _edit(key), &"RowButton")
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		W.content(b)
		fields.add_child(b)
		_fields[key] = b
	_nearby = W.toggle("Include artwork and subtitles", func(on: bool) -> void: data.nearby = on)
	fields.add_child(_nearby)
	_note = W.label("", &"MutedLabel")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.max_lines_visible = 4
	W.content(_note)
	_body.add_child(_note)
	_confirm = W.button("Add to Library", _save)
	_body.add_child(W.flow([_confirm, W.button("Cancel", func() -> void: closed.emit(false))]))
	_keyboard = SearchForm.new()
	_keyboard.visible = false
	_keyboard.cancelled.connect(_return_to_form)
	_keyboard.search_requested.connect(func(text: String) -> void:
		data[_field] = text
		_return_to_form())
	add_child(_keyboard)


func open(main: Node, path: String, estimate := 0) -> void:
	app = main
	data = Manage.defaults(path)
	data.estimate = estimate
	editing = Index.is_inside(path)
	visible = true
	_return_to_form()


func _edit(key: String) -> void:
	_field = key
	_body.visible = false
	_keyboard.visible = true
	_keyboard.allow_empty = key in ["plot", "year"]
	_keyboard.set_texts(_names[key], tr("Apply"), _names[key])
	_keyboard.edit(str(data[key]))


func _return_to_form() -> void:
	_keyboard.visible = false
	_body.visible = true
	_sync()


func _sync() -> void:
	_type.visible = not editing
	W.set_choice(_type, int(data.tv))
	for key: String in _fields:
		var b: Button = _fields[key]
		b.visible = key in ["plot", "title"] or (key == "year" and not data.tv) \
				or (key == "show" and data.tv and not editing) or (key in ["season", "episode"] and data.tv) \
				or (key == "stem" and editing)
		b.text = "%s    %s" % [_names[key], str(data[key]) if data[key] != "" else "—"]
	_nearby.visible = not editing
	W.set_on(_nearby, bool(data.nearby))
	_confirm.text = tr("Save details") if editing else tr("Add to Library")
	_note.text = str(data.source).get_file() if editing else Manage.destination(data)
	if not editing:
		var folder := Index.root()
		while not DirAccess.dir_exists_absolute(folder) and folder.get_base_dir() != folder:
			folder = folder.get_base_dir()
		var left := Fetch.space_left(folder)
		var unknown := tr("Unknown")
		_note.text = tr("Video %s · %s free · 2 GiB reserved") % [
				String.humanize_size(data.estimate) if data.estimate > 0 else unknown,
				String.humanize_size(left) if left >= 0 else unknown] + "\n" + _note.text


func _save() -> void:
	if editing:
		var reason := Manage.edit(app, data)
		if reason != "":
			_note.text = tr(reason)
			return
	else:
		var result: Dictionary = Copy.ensure(get_tree()).import_video(data)
		if not result.ok:
			_note.text = tr(result.error)
			return
	closed.emit(true)
