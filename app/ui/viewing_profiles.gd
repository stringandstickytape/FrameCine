extends VBoxContainer

## Room → Profiles. Selecting a name only shows a preview. Applying, updating
## and deleting are separate actions, so a viewer can inspect a setup first.
const W := preload("res://ui/pane_widgets.gd")
const SearchForm := preload("res://ui/search_form.gd")
const Profiles := preload("res://scripts/play/viewing_profiles.gd")

var selected := "film"
var choices := W.flow()
var details := W.label("")
var apply: Button
var save: Button
var update: Button
var remove: Button
var restore: Button
var form: SearchForm
var _body := W.vbox()
var _room: ScrollContainer
var _profiles: Profiles
var _pending := ""


func bind(room: ScrollContainer, profiles: Profiles) -> void:
	_room = room
	_profiles = profiles
	add_child(_body)
	save = W.button("Save as new profile", _name_profile)
	restore = W.button("Restore previous setup", _restore)
	_body.add_child(W.flow([save, restore]))
	_body.add_child(choices)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	W.content(details)
	_body.add_child(details)
	apply = W.button("Use profile", _use)
	update = W.button("Update from current", _confirm.bind("update"))
	remove = W.button("Delete", _confirm.bind("remove"))
	_body.add_child(W.flow([apply, update, remove]))
	_body.add_child(W.help("Profiles change the room, screen, subtitles, sound and picture. Select a name to preview it."))
	profiles.changed.connect(sync)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			sync()
		else:
			_close_form()
			_pending = "")


func sync() -> void:
	if not is_visible_in_tree():
		return
	for b in choices.get_children():
		choices.remove_child(b)
		b.queue_free()
	var ids := _profiles.ids()
	if selected not in ids:
		selected = ids[0]
	for id: String in ids:
		var b := W.button(_profiles.title(id), _select.bind(id))
		W.content(b)
		b.toggle_mode = true
		b.set_meta("profile", id)
		choices.add_child(b)
		if b.get_combined_minimum_size().x > 300.0:
			b.clip_text = true
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.custom_minimum_size.x = 300.0
	_select(selected)


func _select(id: String) -> void:
	selected = id
	for b: Button in choices.get_children():
		W.set_on(b, b.get_meta("profile") == id)
	_pending = ""
	update.text = "Update from current"
	remove.visible = _profiles.customised(id)
	remove.text = "Reset profile" if id in Profiles.STARTERS else "Delete" # i18n
	restore.visible = not _profiles.previous.is_empty()
	var p := _profiles.read(id)
	apply.disabled = p.is_empty()
	if p.is_empty():
		details.text = tr("This profile is incomplete.")
		return
	var room := _profiles.room_name(p.room)
	if room.is_empty():
		apply.disabled = true
		details.text = tr("This profile's room is unavailable.")
		return
	if not _room.is_yours(p.room):
		room = tr(room)
	var screen := tr("Room screen") if p.fixed else tr("%.1f m wide, %.1f m away") % [p.width, p.distance]
	var labels := PackedStringArray([room, screen])
	if p.lying:
		labels.append(tr("Lying down"))
	if p.captions:
		labels.append(tr("Subtitles"))
	if p.night:
		labels.append(tr("Night mode"))
	if p.spatial:
		labels.append(tr("Spatial sound"))
	if p.boost > 0.0:
		labels.append(tr("Dialogue +%.1f dB") % p.boost)
	labels.append(tr("Volume %d%%") % roundi(p.volume * 100.0))
	details.text = "  ·  ".join(labels)


func _name_profile() -> void:
	if form == null:
		form = SearchForm.new()
		form.set_texts("Save viewing profile", "Save", "Profile name") # i18n
		form.cancelled.connect(_close_form)
		form.search_requested.connect(_save)
		add_child(form)
		form.get_field().max_length = Profiles.NAME_LIMIT
	_pending = ""
	_room.app.ui.ui.set_form_mode(true)
	_room.scroll_vertical = 0
	_body.visible = false
	form.visible = true
	form.edit("")


func _close_form() -> void:
	if form == null or not form.visible:
		return
	form.visible = false
	_body.visible = true
	_room.app.ui.ui.set_form_mode(false)


func _save(label: String) -> void:
	var key := _profiles.save_as(label)
	if key == "":
		_room.app.ui.notify(_profiles.error)
		return
	_close_form()
	_select(key)
	_room.app.ui.notify(tr("Profile saved"))


func _confirm(action: String) -> void:
	if _pending != action:
		_select(selected)
		_pending = action
		if action == "update":
			update.text = "Replace profile?"
		else:
			remove.text = "Reset?" if selected in Profiles.STARTERS else "Delete?" # i18n
		return
	_pending = ""
	if action == "update":
		if _profiles.update(selected):
			_room.app.ui.notify(tr("Profile saved"))
		else:
			_room.app.ui.notify(_profiles.error)
	else:
		_profiles.remove(selected)


func _use() -> void:
	var title := _profiles.title(selected)
	if _profiles.use(selected):
		_applied(tr("Applied %s") % title)
	else:
		_room.app.ui.notify(_profiles.error)


func _restore() -> void:
	if _profiles.restore():
		_applied(tr("Previous setup restored"))
	else:
		_room.app.ui.notify(_profiles.error)


func _applied(message: String) -> void:
	var pane: Node = _room.app.ui.ui
	pane.edits.clear()
	pane.room.sync()
	pane.sound.sync()
	pane.picture.sync()
	pane.quick.sync()
	_room.app.ui.notify(message)
