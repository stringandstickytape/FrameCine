extends Control

## A window onto the list in Room. Build only the visible rows and one row either side for
## scrolling and stick focus. The worker lives on the tab since cards leave the tree when hidden.
const W := preload("res://ui/pane_widgets.gd")
const PaneStyle := preload("res://ui/pane_style.gd")
const Images := preload("res://scripts/library/library_images.gd")
const Icons := preload("res://ui/icons.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")
const Preview := preload("res://ui/room_preview.gd")
const TAGS := ["Cosy", "Immersive", "Dark", "Moving", "Historical", "Outdoors", "Music", "Reclining"] # i18n
const SIZE := Vector2i(384, 216)
const FOLDER := "res://ui/room_cards"
const CACHE_LIMIT := 18
## Lead with four different settings, then keep the browser's order.
const FEATURED := ["cinema", "bookshop_loft", "bernina_line", "bathysphere"]

var tab: ScrollContainer
var images := Images.new()
var ids: Array[String] = []
var _source_ids: Array[String] = []
var _order: Array[String] = []
var _tags := {}
var filters := W.vbox()
var preview := Preview.new()
var _saved_scroll := 0
var _options := W.vbox()
var _choices := {}
var _power: Button
var _limit: VBoxContainer
var _summary: Label
var _clear: Button
var _titles := {}
var buttons := {}
var _range := Rect2i()
var _requests: Array[String] = []
var _columns := 2
var _stride := 0
var _card_width := 0
var _caption := 0
var _gap := 0


func bind(room_tab: ScrollContainer) -> void:
	tab = room_tab
	images.prepared = true
	images.texture_limit = CACHE_LIMIT
	tab.add_child(images)
	preview.bind(tab)
	preview.closed.connect(_close_preview)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(_on_visibility_changed)
	var expand := W.button("Filters", func() -> void: _options.visible = not _options.visible)
	expand.toggle_mode = true
	_clear = W.button("Clear", _reset)
	_summary = W.label("", &"MutedLabel")
	W.content(_summary)
	filters.add_child(W.flow([expand, _clear, _summary]))
	filters.add_child(_options)
	_options.hide()
	var choices := W.flow()
	_options.add_child(choices)
	for tag: String in TAGS:
		_choices[tag] = _filter_button(tag)
		choices.add_child(_choices[tag])
	_power = _filter_button("Measured power") # i18n
	choices.add_child(_power)
	_limit = W.slider_row("Maximum draw", 1.0, 30.0, 0.5, func(v: float) -> String: return "%.1f W" % v,
			func(_v: float) -> void: _apply_filters())
	_limit.remove_meta("setting")
	W.set_slider(_limit, 12.0)
	var power := W.vbox()
	power.add_child(_limit)
	power.add_child(W.help("Whole device during video playback on battery. Only rooms with three gauge readings appear."))
	_options.add_child(power)
	power.hide()
	_power.toggled.connect(power.set_visible)
	tab.app.features.battery.room_power_changed.connect(_on_power_changed)


func _filter_button(key: String) -> Button:
	var b := W.button(key, Callable())
	b.toggle_mode = true
	b.toggled.connect(func(_on: bool) -> void: _apply_filters())
	return b


func _reset() -> void:
	for b: Button in _choices.values():
		W.set_on(b, false)
	_power.button_pressed = false
	W.set_slider(_limit, 12.0)
	_apply_filters()


func _on_power_changed(_id: String) -> void:
	if _power.button_pressed:
		_apply_filters()


func _apply_filters() -> void:
	var selected: Array[String] = []
	for tag: String in _choices:
		if _choices[tag].button_pressed:
			selected.append(tag)
	var matches: Array[String] = []
	for id in _order:
		if not selected.all(func(tag: String) -> bool: return _tags[id].has(tag)):
			continue
		if _power.button_pressed:
			var draw: float = tab.app.features.battery.room_watts(id)
			if draw <= 0.0 or draw > W.slider_of(_limit).value:
				continue
		matches.append(id)
	if ids != matches:
		_discard()
		ids = matches
		if ids.is_empty():
			custom_minimum_size.y = 0
	else:
		for id: String in buttons:
			_mark(id)
	_clear.visible = not selected.is_empty() or _power.button_pressed
	_update_summary()


func _update_summary() -> void:
	_summary.text = tr("No rooms match") if ids.is_empty() else tr("%d of %d rooms") % [ids.size(), _order.size()]


func set_rooms(room_ids: Array[String], rows: Array[Button]) -> void:
	var changed := room_ids != _source_ids
	if changed:
		_source_ids = room_ids.duplicate()
		_order.clear()
		_tags.clear()
		for id: String in FEATURED:
			if room_ids.has(id):
				_order.append(id)
		for id in room_ids:
			_tags[id] = [] if tab.is_yours(id) else EnvLibrary.experiences(id)
			if id not in FEATURED:
				_order.append(id)
		_titles.clear()
	for i in room_ids.size():
		var id := room_ids[i]
		_titles[id] = rows[i].atr(rows[i].text)
		if not changed and buttons.has(id):
			_mark(id)
	if changed:
		_apply_filters()
	else:
		_update_summary()
	if preview.id != "":
		if not _titles.has(preview.id):
			preview.close()
		else:
			preview.refresh(_titles[preview.id], tab.is_yours(preview.id))


func _mark(id: String) -> void:
	var b: Button = buttons[id]
	var selected := id == str(tab.app.env_id)
	b.set_pressed_no_signal(selected)
	var label: Label = b.get_node("Title")
	label.text = _titles[id]
	if _power.button_pressed:
		label.text += "  ·  %.1f W" % tab.app.features.battery.room_watts(id)
	label.theme_type_variation = &"AccentLabel" if selected else &""


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_discard()


func _exit_tree() -> void:
	# The sections column detaches whole cards without first hiding them.
	_on_visibility_changed.call_deferred()


func _discard() -> void:
	if is_instance_valid(images):
		images.forget_waiting()
	_requests.clear()
	_range = Rect2i()
	for b: Button in buttons.values():
		remove_child(b)
		b.queue_free()
	buttons.clear()


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not tab.app.ui.is_open() or size.x < 1.0 or ids.is_empty():
		return
	var width := int(size.x)
	var gap := PaneStyle.constant(&"gap")
	var caption := maxi(PaneStyle.constant(&"row_height"), get_theme_font_size(&"font_size", &"Label") * 2 + 8)
	_columns = maxi(1, width / 215)
	var card_width := (width - (_columns - 1) * gap) / _columns
	if card_width != _card_width or gap != _gap or caption != _caption:
		_discard()
		_caption = caption
		_gap = gap
		_card_width = card_width
		_stride = roundi(card_width * 9.0 / 16.0) + caption + gap
	var rows := ceili(float(ids.size()) / _columns)
	custom_minimum_size.y = rows * _stride - gap
	var top := tab.global_position.y - global_position.y
	var start := maxi(0, floori(top / _stride) - 1)
	var end := clampi(ceili((top + tab.size.y) / _stride) + 1, 0, rows)
	var visible_rows := Rect2i(0, start, _columns, end - start)
	if _range != visible_rows:
		_range = visible_rows
		_show_range(start * _columns, mini(ids.size(), end * _columns))
	# A warm cache can answer immediately. Limit even those requests to one per frame.
	while not _requests.is_empty():
		var id: String = _requests.pop_front()
		if buttons.has(id):
			images.request(path_for(id), SIZE, _loaded.bind(id))
			break


func _show_range(start: int, end: int) -> void:
	var keep := {}
	for i in range(start, end):
		var id := ids[i]
		keep[id] = true
		if not buttons.has(id):
			_card(i, id)
	for id: String in buttons.keys():
		if not keep.has(id):
			var b: Button = buttons[id]
			remove_child(b)
			b.queue_free()
			buttons.erase(id)
			_requests.erase(id)


static func path_for(id: String) -> String:
	return FOLDER.path_join(id.replace(":", "_") + ".jpg")


func _open_preview(id: String) -> void:
	_saved_scroll = tab.scroll_vertical
	preview.open(id, _titles[id], tab.is_yours(id))
	filters.hide()
	hide()
	tab.scroll_vertical = 0


func _close_preview(enter_id: String) -> void:
	filters.show()
	show()
	if enter_id != "" and enter_id in _source_ids and enter_id != tab.app.env_id:
		tab.app.ui.ui.edits.choose_room(enter_id)
	# Wait for the card's minimum height before restoring a scrolled gallery.
	if is_inside_tree():
		await get_tree().process_frame
		if is_visible_in_tree():
			tab.scroll_vertical = _saved_scroll


func _card(index: int, id: String) -> void:
	var b := W.button("", _open_preview.bind(id), &"RowButton")
	b.toggle_mode = true
	b.position = Vector2((index % _columns) * (_card_width + _gap), (index / _columns) * _stride)
	b.size = Vector2(_card_width, _stride - _gap)
	var art := TextureRect.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	art.texture = Icons.texture("room", 48, PaneStyle.color(&"muted"))
	art.position = Vector2(3, 3)
	art.size = Vector2(_card_width - 6, b.size.y - _caption - 3)
	b.add_child(art)
	var title := W.ellipsis(W.label(""))
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(4, b.size.y - _caption)
	title.size = Vector2(_card_width - 8, _caption)
	W.content(title)
	b.add_child(title)
	buttons[id] = b
	_mark(id)
	add_child(b)
	if id != "passthrough" and not tab.is_yours(id):
		_requests.append(id)


func _loaded(tex: Texture2D, id: String) -> void:
	if buttons.has(id):
		var art: TextureRect = buttons[id].get_node("Art")
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.texture = tex
