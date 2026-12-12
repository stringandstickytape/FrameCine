extends VBoxContainer

## A separate draft prevents the act of choosing a series language from
## updating the viewer's usual track memory.
const W := preload("res://ui/pane_widgets.gd")
const Prefs := preload("res://scripts/play/folder_preferences.gd")
const Languages := preload("res://scripts/play/language_memory.gd")

var _app: Node
var _prefs: Prefs
var _path := ""
var _audio := ""
var _captions := "-"
var _status := W.label("")
var _editor := W.vbox()
var _audio_row := W.vbox()
var _caption_row := W.vbox()
var _save := W.button("Save for series", _store)
var _clear := W.button("Forget series languages", _forget)


func bind(app: Node) -> void:
	_app = app
	_prefs = app.features.folder_preferences
	add_child(_status)
	W.content(_status)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_editor)
	_editor.add_child(W.label("Audio"))
	_editor.add_child(_audio_row)
	_editor.add_child(W.label("Subtitles"))
	_editor.add_child(_caption_row)
	_editor.add_child(W.flow([_save, _clear]))
	_editor.add_child(W.help("Choose the original audio language and translated subtitles here. Other programmes keep their settings."))
	app.file_opened.connect(func(_p: String) -> void:
		_path = ""
		sync())
	_prefs.changed.connect(sync)


func sync() -> void:
	var path: String = _app.current_path
	var show := Prefs.programme(path)
	var src: Object = _app.player.source
	_editor.visible = not show.is_empty() and src != null and _app.player.connecting_path == ""
	if not _editor.visible:
		_status.text = tr("Open a numbered episode or a film in a season folder.")
		return
	var saved := _prefs.programme_value(path)
	var file: bool = _prefs.rule_for(path, "languages").get("file", false)
	if _path != path:
		_path = path
		var draft: Dictionary = saved if not saved.is_empty() else _prefs.capture("languages")
		_audio = draft.audio[0] if not draft.audio.is_empty() else ""
		_captions = draft.subtitles[0] if not draft.subtitles.is_empty() else ""
		if not draft.enabled:
			_captions = "-"
	_status.text = tr("Series · %s") % show.title
	if file:
		_status.text += "\n" + tr("This file has its own language setting.")
	elif not saved.is_empty():
		_status.text += "\n" + tr("Series languages saved")
	if _app.features.access.get_value("subtitles_always"):
		_status.text += "\n" + tr("Always-on subtitles take priority.")
	_clear.visible = not saved.is_empty()
	_choices(_audio_row, src.get_audio_tracks(), _audio, false)
	_choices(_caption_row, _app.features.subtitles.tracks, _captions, true)
	_update_save()


func _choices(container: VBoxContainer, tracks: Array, current: String, captions: bool) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	var values := ["-", ""] if captions else [""]
	var labels := ["Off", "Default"] if captions else ["Default"]
	for t: Dictionary in tracks:
		var code := Languages.normalize(str(t.get("language_code", t.get("language", ""))))
		if not code.is_empty() and code not in values:
			values.append(code)
			var title := str(t.get("title", "")).strip_edges()
			labels.append(code.to_upper() + (" · " + title.left(24) if title != "" else ""))
	if current not in values:
		values.append(current)
		labels.append(tr("%s (unavailable)") % current.to_upper())
	var row := W.choices(labels, func(i: int) -> void:
		if captions:
			_captions = values[i]
		else:
			_audio = values[i]
		_update_save())
	for i in values.size():
		if values[i] not in ["", "-"]:
			W.content(row.get_child(i))
	W.set_choice(row, values.find(current))
	container.add_child(row)


func _draft() -> Dictionary:
	return {"audio": PackedStringArray([_audio]) if _audio != "" else PackedStringArray(),
			"subtitles": PackedStringArray([_captions]) if _captions not in ["", "-"] else PackedStringArray(),
			"enabled": _captions != "-", "forced_auto": false}


func _update_save() -> void:
	_save.disabled = _prefs.programme_value(_path) == _draft()


func _store() -> void:
	_prefs.set_programme(_path, _draft())


func _forget() -> void:
	var path := _path
	_path = ""
	_prefs.set_programme(path, {})
