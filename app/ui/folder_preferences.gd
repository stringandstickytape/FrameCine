extends VBoxContainer

## Each action saves or clears only the selected group. Keep the winning path
## visible, including the inherited folder underneath a file exception.
const W := preload("res://ui/pane_widgets.gd")
const Modes := preload("res://scripts/play/folder_modes.gd")
const Prefs := preload("res://scripts/play/folder_preferences.gd")
const NAMES := ["Speed", "Languages", "Room", "Play on", "Picture"] # i18n

var choices := W.choices(NAMES, _select)
var summary := W.label("")
var folder := W.label("", &"MutedLabel")
var save_folder := W.button("Save for folder", _save.bind(false))
var save_file := W.button("Save for file", _save.bind(true))
var clear_folder := W.button("Clear folder setting", _clear.bind(false))
var clear_file := W.button("Clear file setting", _clear.bind(true))
var _index := 0
var _app: Node
var _prefs: Prefs
var _confirm := ""


func bind(app: Node) -> void:
	_app = app
	_prefs = app.features.folder_preferences
	add_child(choices)
	for line: Label in [summary, folder]:
		W.content(line)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(line)
	add_child(W.flow([save_folder, save_file]))
	add_child(W.flow([clear_folder, clear_file]))
	add_child(W.help("Adjust the usual controls first. Save one setting here for the next open."))
	_prefs.changed.connect(sync)
	visibility_changed.connect(sync)


func _select(index: int) -> void:
	_index = index
	sync()


func sync() -> void:
	_confirm = ""
	if not is_visible_in_tree() or _prefs == null:
		return
	var path := str(_app.current_path)
	var group: String = Prefs.GROUPS[_index]
	W.set_choice(choices, _index)
	clear_folder.text = "Clear folder setting"
	clear_file.text = "Clear file setting"
	var available: bool = Modes.can_save(path) and _app.player.connecting_path == ""
	var rule := _prefs.rule_for(path, group) if available else {}
	var value: Variant = _prefs.capture(group) if available else null
	save_folder.disabled = value == null
	save_file.disabled = value == null
	clear_file.visible = rule.get("file", false)
	clear_folder.visible = rule.get("folder", "") != ""
	folder.visible = available
	if not available:
		summary.text = tr("Open a local or shared file to save folder preferences.")
		return
	var current: Dictionary = _prefs.active.get(group, {})
	var now := _source(current)
	if group == "room" and _prefs.unavailable_room != "":
		now = tr("Room unavailable")
	summary.text = tr("Opened with %s") % now
	if value != null:
		summary.text += "\n" + tr("Current · %s") % _describe(group, value)
	if rule != current or (not rule.is_empty() and value != rule.value):
		summary.text += "\n" + tr("Next open · %s") % _source(rule)
		if not rule.is_empty():
			summary.text += " · " + _describe(group, rule.value)
	var here := Modes.normalise(path.replace("\\", "/").get_base_dir())
	folder.visible = not (rule.get("folder", "") == here and not rule.get("file", false))
	folder.text = tr("Save to %s") % here
	if clear_folder.visible and rule.folder != here:
		folder.text += "\n" + tr("Inherited from %s") % rule.folder


func _source(rule: Dictionary) -> String:
	if rule.is_empty():
		return tr("usual settings")
	if rule.has("series"):
		return tr("series %s") % rule.series
	return tr("this file's setting") if rule.file else tr("folder %s") % rule.folder


func _describe(group: String, value: Variant) -> String:
	match group:
		"speed":
			return "%.2f×" % value
		"continuous":
			return tr("Play on") if value else tr("Stop after this file")
		"room":
			var name: String = _app.features.profiles.room_name(value)
			if name == "":
				return tr("Room unavailable")
			return name if _app.ui.ui.room.is_yours(value) else tr(name)
		"languages":
			var audio := ", ".join(value.audio) if not value.audio.is_empty() else tr("Default")
			var subs := ", ".join(value.subtitles) if not value.subtitles.is_empty() else tr("Default")
			return tr("Audio %s · Subtitles %s") % [audio, subs if value.enabled else tr("Off")]
		"picture":
			return tr("Brightness %+.2f · Contrast %.2f · HDR %d nits") % [
					value["values"].brightness, value["values"].contrast, roundi(value.hdr.target_nits)]
	return ""


func _save(file_only: bool) -> void:
	if _prefs.save_current(Prefs.GROUPS[_index], file_only):
		_app.ui.notify(tr("Setting saved for next open"))


func _clear(file_only: bool) -> void:
	var action := "file" if file_only else "folder"
	if _confirm != action:
		sync()
		_confirm = action
		var button := clear_file if file_only else clear_folder
		button.text = "Clear setting?" # i18n
		return
	_prefs.clear_current(Prefs.GROUPS[_index], file_only)
