extends VBoxContainer

## The originals stay in their tabs. Mirror their values without firing callbacks, and forward
## user changes to the originals so their normal validation, signals and persistence run once.
const W := preload("res://ui/pane_widgets.gd")
const Catalogue := preload("res://ui/settings_catalogue.gd")

var pane: Node
var ids := PackedStringArray()
var controls := {}
var _sources := {}
var _room_id := ""
var _editing := false
var _adding := false
var _category := 1


func bind(p_ui: Node) -> void:
	pane = p_ui
	var saved: Variant = pane.app.settings.get_value("pane", "pins", PackedStringArray())
	if saved is PackedStringArray or saved is Array:
		for key in saved:
			if key is String and key.count("/") >= 2 and not ids.has(key):
				ids.append(key)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			rebuild())


func _save() -> void:
	pane.app.settings.set_value("pane", "pins", ids.duplicate() if not ids.is_empty() else null)
	rebuild()


func _reveal(id: String) -> void:
	await get_tree().process_frame
	var index := ids.find(id)
	if index >= 0 and not _adding and index + 1 < get_child_count() and is_visible_in_tree():
		pane.quick.ensure_control_visible(get_child(index + 1))


func pin(id: String) -> void:
	var entry: Dictionary = Catalogue.entries(pane).get(id, {})
	if ids.has(id) or entry.is_empty() or not _can_pin(entry):
		return
	ids.append(id)
	_adding = false
	_save()
	_reveal.call_deferred(id)


func _move(index: int, delta: int) -> void:
	var other := index + delta
	if other < 0 or other >= ids.size():
		return
	var id := ids[index]
	ids[index] = ids[other]
	ids[other] = id
	_save()
	_reveal.call_deferred(id)


func _remove(index: int) -> void:
	ids.remove_at(index)
	_editing = not ids.is_empty()
	_save()


func _can_pin(e: Dictionary) -> bool:
	# Keep connection and sharing actions beside their access notices.
	if e["heading"] or not e["shown"] or e["section"] in ["Phone remote", "Share files", "Dev tools",
			"Development AI assistant", "PC windows", "Companion", "Privacy"]:
		return false
	var c: Control = e["control"]
	return c.has_meta("slider") or c is Button or c.has_meta("choices") or c.has_meta("choice_names")


func rebuild() -> void:
	_room_id = pane.app.env_id
	for c in get_children():
		remove_child(c)
		c.queue_free()
	controls.clear()
	_sources.clear()
	var catalogue := Catalogue.entries(pane)
	if _adding:
		_picker(catalogue)
		return
	var actions := W.flow()
	add_child(actions)
	if not _editing:
		actions.add_child(W.button("Add a setting", func() -> void:
			_adding = true
			rebuild()))
	if ids.is_empty():
		add_child(W.help("Pin a setting here to adjust it during playback."))
	else:
		actions.add_child(W.button("Done" if _editing else "Edit pins", func() -> void: # i18n
			_editing = not _editing
			rebuild()))
	for i in ids.size():
		var id := ids[i]
		var e: Dictionary = catalogue.get(id, {})
		var title := str(e.get("title", id.get_slice("/", 2)))
		if _editing:
			var up := W.button("Move up", _move.bind(i, -1))
			var down := W.button("Move down", _move.bind(i, 1))
			up.disabled = i == 0
			down.disabled = i == ids.size() - 1
			add_child(W.hbox([W.ellipsis(W.label(title)), up, down, W.button("Remove", _remove.bind(i))]))
		elif e.is_empty() or not _can_pin(e):
			if not e.is_empty() and not e["shown"]:
				_sources[id] = weakref(e["control"])
			var note := W.ellipsis(W.label(tr(title) + "  ·  " + tr("Unavailable for this room or source"), &"MutedLabel"))
			W.content(note)
			add_child(note)
		else:
			_make_control(id, title, e["control"])


func _picker(catalogue: Dictionary) -> void:
	var by_tab := {}
	for e: Dictionary in catalogue.values():
		if _can_pin(e) and not ids.has(e["id"]):
			if not by_tab.has(e["tab"]):
				by_tab[e["tab"]] = []
			by_tab[e["tab"]].append(e)
	add_child(W.hbox([W.button("Cancel", func() -> void:
		_adding = false
		rebuild()), W.ellipsis(W.label("Choose a setting to pin"))]))
	if by_tab.is_empty():
		add_child(W.help("All available controls are pinned."))
		return
	var tabs := by_tab.keys()
	if not tabs.has(_category):
		_category = tabs[0]
	var categories := W.choices(tabs.map(func(t: int) -> String: return pane.TABLET_TAB_NAMES[t]),
			func(i: int) -> void:
				_category = tabs[i]
				rebuild())
	W.set_choice(categories, tabs.find(_category))
	add_child(categories)
	for entry: Dictionary in by_tab[_category]:
		var text := tr(entry["title"])
		if entry["title"] != entry["section"]:
			text = tr(entry["section"]) + "  /  " + text
		var b := W.button(text, pin.bind(entry["id"]), &"RowButton")
		W.content(b)
		b.set_meta("pin_id", entry["id"])
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(b)


func _make_control(id: String, title: String, original: Control) -> void:
	var mirror: Control
	if original.has_meta("slider"):
		var slider := W.slider_of(original)
		mirror = W.slider_row(title, slider.min_value, slider.max_value, slider.step, original.get_meta("fmt"),
				func(value: float) -> void:
					var source := _source(id)
					if source == null:
						return
					var target := W.slider_of(source)
					if target.editable:
						var before := target.value
						var detached := not target.is_inside_tree()
						target.value = value
						# Godot Range suppresses value_changed on detached cards.
						if detached and target.value != before:
							target.value_changed.emit(target.value))
		pane.edits.connect_drag(mirror, original)
		add_child(mirror)
	elif original is Button:
		mirror = W.toggle(title, func(on: bool) -> void:
			var source := _source(id) as Button
			if source != null and not source.disabled:
				source.button_pressed = on)
		add_child(W.flow([mirror]))
	else:
		if original.has_meta("choices"):
			original = original.get_meta("choices")
		mirror = W.choices(original.get_meta("choice_names"), func(index: int) -> void:
			var source := _source(id)
			if source == null:
				return
			var button := source.get_child(index) as Button
			if not button.disabled:
				button.set_pressed_no_signal(true)
				button.pressed.emit())
		if original.has_meta("content"):
			W.content(mirror)
		add_child(W.hbox([W.ellipsis(W.label(title)), mirror]))
		mirror.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls[id] = mirror
	_sources[id] = weakref(original)
	_sync(id, original)


func _source(id: String) -> Control:
	if not _sources.has(id) or _room_id != pane.app.env_id:
		return null
	var source: Control = _sources[id].get_ref()
	var c := source
	# A different tab and its detached cards are expected. Hidden rows inside it aren't.
	while c != null and not pane.tabs.has(c):
		if not c.visible or c.is_queued_for_deletion():
			return null
		c = c.get_parent() as Control
	return source


func _sync(id: String, source: Control) -> void:
	var mirror: Control = controls[id]
	if source.has_meta("slider"):
		var s := W.slider_of(source)
		W.slider_of(mirror).editable = s.editable
		W.set_slider(mirror, s.value)
	elif source is Button:
		(mirror as Button).disabled = source.disabled
		W.set_on(mirror, source.button_pressed)
	else:
		for i in source.get_child_count():
			var b := source.get_child(i) as Button
			var other := mirror.get_child(i) as Button
			other.disabled = b.disabled
			other.set_pressed_no_signal(b.button_pressed)


func tick() -> void:
	if not is_visible_in_tree():
		return
	if _room_id != pane.app.env_id:
		rebuild()
		return
	for id: String in _sources:
		var source := _source(id)
		if (source != null) != controls.has(id):
			rebuild()
			return
		if source != null:
			_sync(id, source)
