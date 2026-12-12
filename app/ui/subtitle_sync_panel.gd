extends VBoxContainer

## Calibrate the current track without changing its saved timing until Save.
const W := preload("res://ui/pane_widgets.gd")
const Sync := preload("res://scripts/play/subtitle_sync.gd")

var app: Node
var timing: Node
var session := Sync.new()
var held := {}
var _toggle: Button
var _summary: Label
var _body: VBoxContainer
var _target: Label
var _status: Label
var _mark: Button
var _hold: Button
var _release: Button
var _back: Button
var _undo: Button
var _drift: Button
var _preview: Button
var _restore: Button
var _save: Button


func bind(player_app: Node) -> void:
	app = player_app
	timing = app.features.sub_delay
	_toggle = W.toggle("Sync subtitles", _open)
	add_child(W.flow([_toggle]))
	_summary = _readout(self)
	_body = W.vbox()
	add_child(_body)
	_body.add_child(W.help("If subtitles arrive late, hold the line and replay it before tapping."))
	# Keep the trigger in the same place as long and short lines alternate.
	_target = W.ellipsis(_readout(_body))
	_target.autowrap_mode = TextServer.AUTOWRAP_OFF
	_mark = W.button("Spoken now", _spoken)
	_mark.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_hold = W.button("Hold line", _hold_line)
	_release = W.button("Release line", _release_line)
	_back = W.button("Replay line", _replay)
	_body.add_child(W.flow([_mark, _hold, _release, _back]))
	_status = _readout(_body)
	_undo = W.button("Undo last mark", _undo_mark)
	_drift = W.toggle("Correct drift", func(_on: bool) -> void: _refresh())
	_body.add_child(W.flow([_undo, _drift]))
	_preview = W.button("Preview timing", _try_timing)
	_restore = W.button("Undo preview", _restore_timing)
	_save = W.button("Save timing", func() -> void: timing.save_preview())
	_body.add_child(W.flow([_preview, _restore, _save, W.button("Cancel sync", func() -> void: _open(false))]))
	timing.changed.connect(func(_d: float) -> void: _open(false))
	_open(false)


func _readout(parent: Node) -> Label:
	var label := W.label("")
	W.content(label)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _open(on: bool) -> void:
	if not timing.preview.is_empty():
		timing.cancel_preview()
	W.set_on(_toggle, on)
	_body.visible = on
	session.marks.clear()
	held = {}
	W.set_on(_drift, false)
	_refresh()


func _line() -> Dictionary:
	return held if not held.is_empty() else app.features.subtitles.current_line()


func _hold_line() -> void:
	held = _line()
	_refresh()


func _release_line() -> void:
	held = {}
	_refresh()


func _replay() -> void:
	if not held.is_empty() and app.player.can_seek():
		app.player.seek(maxf(0.0, float(held.start) + timing.delay - 5.0))
		app.player.play()


func _spoken() -> void:
	var now: float = app.player.get_position()
	var line := _line()
	if line.is_empty():
		return
	if not session.mark(line.start, now):
		_refresh(tr("Pick a different line within 30 seconds of its speech."))
		return
	_release_line()


func _undo_mark() -> void:
	session.marks.pop_back()
	_refresh()


func _try_timing() -> void:
	if timing.start_preview(session.estimate(_drift.button_pressed)):
		held = {}
		_refresh()
	else:
		_refresh(tr("Check the selected track and mark lines farther apart."))


func _restore_timing() -> void:
	timing.cancel_preview()
	_refresh()


func _describe(fit: Dictionary) -> String:
	if fit.start == fit.end:
		return tr("Delay %+.2f s") % fit.delay
	return tr("Delay from %+.2f to %+.2f s") % [fit.delay, fit.last]


func _refresh(message := "") -> void:
	_summary.visible = (not timing.drift.is_empty() or absf(timing.delay) > 5.0) and not _body.visible
	if _summary.visible:
		_summary.text = _describe(timing.drift) if not timing.drift.is_empty() else tr("Delay %+.2f s") % timing.delay
	if not _body.visible:
		return
	var trying: bool = not timing.preview.is_empty()
	var fit := session.estimate(_drift.button_pressed)
	var count := session.marks.size()
	var status := tr("Lines marked: %d") % count
	if not fit.is_empty():
		status += "  ·  " + _describe(fit)
	elif _drift.button_pressed:
		status += "  ·  " + tr("For drift, mark lines near both ends, at least a minute apart.")
	elif count >= 3:
		status += "  ·  " + tr("Check the selected track and mark lines farther apart.")
	else:
		status += "  ·  " + tr("Tap Spoken now at the first word of three or more different lines.")
	if trying:
		status = tr("Preview only. Save to keep this timing.") + "  " + status
	_status.text = status if message.is_empty() else status + "\n" + message
	_undo.disabled = trying or count == 0
	_drift.disabled = trying
	_preview.disabled = fit.is_empty()
	_preview.visible = not trying
	_restore.visible = trying
	_save.visible = trying
	_back.visible = not held.is_empty() and app.player.can_seek()
	_release.visible = not held.is_empty()
	_hold.visible = held.is_empty()
	tick()


func tick() -> void:
	if not _body.visible:
		return
	var line := _line()
	var disabled: bool = line.is_empty() or not timing.preview.is_empty() or session.marks.size() >= Sync.MAX_MARKS
	_mark.disabled = disabled
	_hold.disabled = disabled
	if line.is_empty():
		_target.text = tr("Select a subtitle track and wait for a line.")
	else:
		var words := str(line.text).replace("\n", " ").left(100)
		if words.is_empty():
			words = tr("Picture subtitle")
		_target.text = tr("%.1f s · %s") % [line.start, words]
