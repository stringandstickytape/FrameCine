extends ScrollContainer

const W := preload("res://ui/pane_widgets.gd")
const Catalogue := preload("res://ui/settings_catalogue.gd")
const SearchForm := preload("res://ui/search_form.gd")
const PushToTalk := preload("res://scripts/dev/push_to_talk.gd")
const Transcriber := preload("res://scripts/voice/transcriber.gd")

var pane: Node
var form := SearchForm.new()
var results := W.vbox()
var _again: Button
var _recorder: Node
var _job := -1
var _spoken_over := ""
var _query := ""


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := W.vbox()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	form.set_texts("Type a setting or hold B to speak", "Search", "Try sleep, rain or dialogue") # i18n
	box.add_child(form)
	form.search_requested.connect(search)
	form.cancelled.connect(close)
	form.get_field().text_changed.connect(func(_s: String) -> void: _job = -1)
	box.add_child(results)
	Transcriber.instance().connect("done", _transcribed)


func start(query := "") -> void:
	_job = -1
	visible = true
	scroll_vertical = 0
	results.visible = false
	form.visible = true
	form.edit(query)


func close() -> void:
	visible = false
	_job = -1
	if _recorder != null and _recorder.recording:
		_recorder.end()


func focus_start() -> Control:
	return form.get_field() if form.visible else _again


func search(query: String) -> void:
	_job = -1
	_query = query
	var hits := Catalogue.search(pane, query)
	if hits.size() == 1 or (hits.size() > 1 and hits[0]["rank"] > hits[1]["rank"]):
		open_setting(hits[0])
		return
	for c in results.get_children():
		results.remove_child(c)
		c.queue_free()
	form.visible = false
	results.visible = true
	scroll_vertical = 0
	_again = W.button("Search again", func() -> void: start(_query))
	results.add_child(W.hbox([_again, W.button("Cancel", close)]))
	if hits.is_empty():
		results.add_child(W.help("No matching settings. Try a shorter name."))
	for e in hits:
		var id := str(e["id"])
		var row := W.button(tr(pane.TABLET_TAB_NAMES[e["tab"]]) + "  /  " + tr(e["title"]), func() -> void:
			var current: Dictionary = Catalogue.entries(pane).get(id, {})
			if current.is_empty():
				search(_query)
			else:
				open_setting(current), &"RowButton")
		W.content(row)
		row.clip_text = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		results.add_child(row)


func open_setting(entry: Dictionary) -> void:
	close()
	var section := str(entry["section"])
	var tab := int(entry["tab"])
	var title := str(entry["title"])
	pane.show_tab(tab)
	var target: Control = entry["control"]
	var page: ScrollContainer = pane.tabs[tab]
	if not entry["shown"] or section not in W.shown_sections(page.get("box")):
		var why := tr("Unavailable for this room or source")
		match title:
			"Dialogue boost": why = tr("This player lacks dialogue boost")
			"VR video sharpness": why = tr("VR sharpness needs a headset")
			"Size", "Distance", "Height": why = tr("This room has a fixed screen")
		pane.show_toast(why)
		return
	pane.show_section(section)
	var notice := tr(title)
	if title == "Dialogue boost" and not pane.app.features.night.boost_applies():
		notice = tr("Dialogue boost needs centre-channel audio")
	elif title == "Environment sound" and (_query.to_lower().contains("rain") or _query.contains(tr("Rain"))):
		notice = tr("Rain needs a room with rainy weather")
	pane.show_toast(notice)
	_reveal.call_deferred(page, target, _query)


func _reveal(page: ScrollContainer, target: Control, query: String) -> void:
	await get_tree().process_frame
	if not is_instance_valid(target) or not target.is_visible_in_tree() or not page.is_ancestor_of(target):
		return
	var focus := target
	if target.has_meta("slider"):
		focus = W.slider_of(target)
	elif target.has_meta("choices"):
		var choices: Container = target.get_meta("choices")
		var terms: Array = target.get_meta("terms", [])
		focus = choices.get_child(0)
		for i in mini(terms.size(), choices.get_child_count()):
			if Catalogue._normal(query) in [Catalogue._normal(terms[i]), Catalogue._normal(tr(terms[i]))]:
				focus = choices.get_child(i)
				break
	elif target.focus_mode == Control.FOCUS_NONE:
		for c in target.find_children("*", "Control", true, false):
			if c.is_visible_in_tree() and c.focus_mode == Control.FOCUS_ALL:
				focus = c
				break
	if focus.focus_mode != Control.FOCUS_NONE:
		focus.grab_focus()
	page.ensure_control_visible(target)


## The recorder links only to this form. Never fall through to a paired assistant on failure.
func on_talk(held: bool) -> void:
	if not visible:
		return
	if not held:
		if _recorder != null and _recorder.recording:
			_recorder.end()
		return
	_job = -1
	if not Transcriber.available():
		var why := Transcriber.why_unavailable()
		pane.show_toast(tr(why) if why != "" else tr("Voice unavailable. Type a setting instead."))
		return
	if _recorder == null:
		_recorder = PushToTalk.new()
		_recorder.register_command = false
		_recorder.key_enabled = false
		_recorder.link = self
		add_child(_recorder)
	if not _recorder.begin():
		pane.show_toast(tr("Voice unavailable. Type a setting instead."))


func send_event(event: String, data: Variant = {}) -> void:
	if event == "voice_state":
		pane.set_listening(data["recording"])
	elif visible and event == "voice_clip":
		var wav := Marshalls.base64_to_raw(data["wav_b64"])
		_spoken_over = form.get_field().text
		_job = Transcriber.transcribe(wav.slice(44), true) if wav.size() > 44 else -1
		if _job < 0:
			pane.show_toast(tr("Voice unavailable. Type a setting instead."))


func _transcribed(id: int, text: String, final: bool) -> void:
	if not final or id != _job or not visible or form.get_field().text != _spoken_over:
		return
	_job = -1
	if text.strip_edges() == "":
		pane.show_toast(tr("Didn't catch that. Try again."))
	else:
		search(text.strip_edges())
