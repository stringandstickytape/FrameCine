extends VBoxContainer

## A local summary, never a live request to a provider. Never include keys, URLs,
## window titles, pairing codes or file names in the display.
const W := preload("res://ui/pane_widgets.gd")
const Assistant := preload("res://scripts/assistant/assistant.gd")
const Clients := preload("res://scripts/assistant/assistant_clients.gd")
const Pc := preload("res://scripts/pc/pc_service.gd")
const Remote := preload("res://scripts/remote/remote.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const CompanionRow := preload("res://ui/companion_row.gd")
const DevHost := preload("res://scripts/dev/dev_host.gd")
const Updates := preload("res://scripts/update/update_core.gd")

var app: Node
var providers: Label
var devices: Label
var services: Label
var _offline := {}


func bind(owner_app: Node) -> void:
	app = owner_app
	add_child(W.caps("Data recipients"))
	services = _line()
	add_child(W.caps("Paired devices"))
	devices = _line()
	add_child(W.caps("Companion providers"))
	providers = _line()
	var note := W.notice("Speech recognition runs here. Companion requests can include subtitle text, transcripts, notes and selected library titles. Listening first also sends programme sound to Google Gemini.")
	note.max_lines_visible = -1
	add_child(note)
	visibility_changed.connect(func() -> void:
		_offline.clear()
		refresh())
	refresh()


func _line() -> Label:
	var label := W.label("")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	W.content(label)
	add_child(label)
	return label


func _state(on: bool) -> String:
	return tr("On") if on else tr("Off")


func _paired(service: Node, path: String) -> Array:
	if service != null:
		_offline.erase(path)
		return service.paired()
	if not _offline.has(path):
		var clients := Clients.new()
		clients.path = path
		clients.load_file()
		_offline[path] = clients.public_list()
	return _offline[path]


func names(pairs: Array) -> String:
	var items := PackedStringArray()
	for item: Dictionary in pairs:
		var label := str(item.get("name", "")).replace("\n", " ").replace("\r", " ").left(64)
		if item.get("connected", false):
			label += " (" + tr("connected") + ")"
		items.append(label)
	return ", ".join(items) if not items.is_empty() else tr("None yet.")


func routes(comp: Node) -> String:
	var rows := PackedStringArray()
	for job: String in Jobs.JOBS:
		var provider := str(comp.jobs.job(job).provider)
		var state := tr("Off")
		if comp.enabled and (job == "companion" or not comp.setting("seen_only")) and (job != "prepare" or comp.prepare_wanted()):
			match comp.jobs.why_not(job):
				"no_key": state = tr("No API key")
				"no_implementation": state = tr("Unavailable")
				_: state = tr("On")
		rows.append("%s  ·  %s  ·  %s" % [tr(CompanionRow.JOB_WORDS[job]), Jobs.provider_label(provider), state])
	if comp.enabled:
		rows.append(tr("Library titles for suggestions") + "  ·  " + _state(not comp.setting("seen_only") and bool(comp.setting("after_programme"))
				and bool(comp.setting("share_library_titles"))))
	return "\n".join(rows)


func refresh() -> void:
	if not is_visible_in_tree() or app == null:
		return
	var f: Node = app.features
	var pc: Node = f.pc_windows.service
	var assistant := Assistant.instance()
	var remote := Remote.instance()
	if remote != null and remote.is_queued_for_deletion():
		remote = null
	var share := remote != null and bool(remote.share_enabled)
	var phone := remote != null and bool(remote.remote_enabled)
	var update: Node = f.update
	var target := "GitHub" if update.base_url == Updates.DEFAULT_BASE_URL else tr("Custom update server")
	services.text = "\n".join([
		tr("Share files") + "  ·  " + _state(share) + "     " + tr("Phone remote") + "  ·  " + _state(phone),
		tr("PC windows") + "  ·  " + _state(pc != null) + "     " + tr("Assistant") + "  ·  " + _state(assistant != null),
		tr("Dev tools") + "  ·  " + _state(DevHost.instance() != null),
		tr("Automatic updates") + "  ·  " + target + "  ·  " + _state(update.auto and update.enabled)])
	devices.text = tr("PC windows") + "  ·  " + names(_paired(pc, Pc.CLIENTS_PATH)) + "\n" \
			+ tr("Assistant") + "  ·  " + names(_paired(assistant, Clients.PATH))
	providers.text = routes(f.companion)
