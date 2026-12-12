extends VBoxContainer

const W := preload("res://ui/pane_widgets.gd")
const Skips := preload("res://scripts/play/episode_skips.gd")

var action: Button
var toggle: Button
var editor := W.vbox()
var kinds: HFlowContainer
var status: Label
var save: Button
var reset: Button
var disable: Button
var scan: Button
var _skips: Skips
var _offer := {}
var _kind := "intro"
var _draft := {}
var _opening := -1


func bind(skips: Skips, cinema: Button) -> void:
	_skips = skips
	action = W.button("", func() -> void: skips.activate(_offer))
	W.content(action)
	toggle = W.toggle("Skip markers", _toggle)
	add_child(W.flow([cinema, action, toggle]))
	add_child(editor)
	editor.visible = false
	kinds = W.choices(["Intro", "Recap", "Credits"], _select)
	editor.add_child(kinds)
	status = W.label("")
	W.content(status)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	editor.add_child(status)
	save = W.button("Save", func() -> void: _apply(_draft))
	disable = W.button("Disable marker", func() -> void: _apply(false))
	reset = W.button("Reset", _reset)
	editor.add_child(W.flow([W.button("Set start here", _mark.bind("start")),
			W.button("Set end here", _mark.bind("end")), save, disable, reset]))
	scan = W.button("Compare local subtitles", skips.scan)
	editor.add_child(scan)
	skips.changed.connect(sync)
	_select(0)


func _toggle(on: bool) -> void:
	editor.visible = on
	_draft = {}
	sync()


func _select(index: int) -> void:
	W.set_choice(kinds, index)
	_kind = Skips.KINDS[index]
	_draft = {}
	sync()


func _apply(value: Variant) -> void:
	_draft = {}
	_skips.edit(_kind, value)


func _reset() -> void:
	if _draft.is_empty():
		_apply(null)
	else:
		_draft = {}
		sync()


func _mark(edge: String) -> void:
	if _draft.is_empty():
		_draft = _skips.marker(_kind).duplicate()
		if _draft.is_empty() and _kind == "credits":
			_draft.end = _skips.main.player.get_duration()
	_draft[edge] = _skips.main.player.get_position()
	sync()


func sync() -> void:
	var id: int = _skips.main.player.opening_id()
	if _opening != id:
		_opening = id
		_draft = {}
		editor.visible = false
		W.set_on(toggle, false)
	_offer = _skips.offer
	action.visible = not _offer.is_empty()
	action.text = _skips.label()
	toggle.visible = _skips.available()
	if not editor.visible or not toggle.visible:
		editor.visible = false
		W.set_on(toggle, false)
		return
	var origin := _skips.origin(_kind)
	var m := _skips.marker(_kind) if _draft.is_empty() else _draft
	var source := tr("Scrub to the start and end, then save.")
	match origin:
		"disabled": source = tr("Marker disabled")
		"chapter": source = tr("Chapter")
		"repeat": source = tr("Repeated subtitles")
		"saved": source = tr("Saved marker")
	if not _draft.is_empty():
		source = tr("Unsaved marker")
	save.disabled = _draft.is_empty() or not _skips.valid(_kind, m.get("start", -1.0), m.get("end", -1.0))
	if save.disabled and not _draft.is_empty() and m.has("start") and m.has("end"):
		source = tr("End must follow start and leave time to play.") if _kind != "credits" else tr("End must follow start.")
	reset.disabled = not origin in ["saved", "disabled"] and _draft.is_empty()
	disable.disabled = origin == "disabled" or origin == ""
	scan.visible = _kind == "intro" and origin == "" and _draft.is_empty() and _skips.neighbour() != ""
	scan.disabled = _skips.scanning
	if scan.visible and _skips.scanning:
		source = tr("Checking for repeated subtitles…")
	elif scan.visible and _skips.checked:
		source = tr("No repeated lines found in matching SRT or VTT files.")
	if not m.is_empty():
		source += "   " + (W.clock(m.start) if m.has("start") else "—") + " – " \
				+ (W.clock(m.end) if m.has("end") else "—")
	status.text = source
