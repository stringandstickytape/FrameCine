extends VBoxContainer

## The System tab's "Companion" section (docs/companion.md; scripts/companion/companion.gd): on or off (marked
## experimental); the chattiness; Give it the whole script first ([companion] whole_programme: from the next
## programme, which the status line says when it is changed during one); for each job (remarks and replies, notes
## after a programme, looking things up) its provider, model and thinking level, from the provider's own lists; where it shows (a panel beside the screen or
## toasts) with Show the panel after the panel's Hide (a provider whose code is not in this build
## shows as unavailable); the key status per provider with Clear (keys are set from the PC companion app); this
## month's use per provider against its monthly credit; Notes: every notes file with its notes, a Delete on each note
## and file (a prepared script's row says when a copy sits beside its video: Delete file removes both), and Delete
## everything (asked first); Save the script beside the video ([companion] script_sidecars, shown with the
## preparation on); Talk it over when it ends ([companion] after_programme) with Tell it what is in my library, for
## suggestions ([companion] share_library_titles); and what is kept and sent where (design 14).
## Commands for every control: companion.gd _register_commands() (docs/dev/assistant-coverage/room-system.md).
## Languages (docs/i18n.md): fixed words translate themselves; model names, notes and titles are content.

const W := preload("res://ui/pane_widgets.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")

const CHATTINESS_WORDS := ["Quiet", "Talkative", "Chatty"] # i18n
## [companion] display, in companion.gd DISPLAYS' order.
const DISPLAY_WORDS := ["A panel beside the screen", "Toasts"] # i18n
const JOB_COMPANION := "Remarks and replies" # i18n
const JOB_NOTES := "Notes after a programme" # i18n
const JOB_LOOKUP := "Looking things up" # i18n
const JOB_PREPARE := "Getting ready: listening first" # i18n
const JOB_WORDS := {"companion": JOB_COMPANION, "notes": JOB_NOTES, "lookup": JOB_LOOKUP, "prepare": JOB_PREPARE}

var app: Node
var companion: Node
var _recipients: Label
var _strict: Button
var _seen: Button
var _dismiss: Button
var _programme: Label
var _toggle: Button
var _body: VBoxContainer
var _status: Label
var _chattiness: HFlowContainer
var _whole: Button
var _prepare: Button
var _ask_start: Button
var _sidecars: Button
var _sidecars_help: Label
var _after: Button
var _library_titles: Button
var _display: HFlowContainer
var _show_panel: Button
var _jobs_box: VBoxContainer
var _keys_box: VBoxContainer
var _usage: Label
var _credits := {}
var _notes_toggle: Button
var _notes_box: VBoxContainer
var _confirm_box: HBoxContainer
var _keys_revision := -1
var _jobs_drawn := ""


func _init() -> void:
	name = "CompanionRow"
	add_theme_constant_override("separation", 4)


func bind(p_app: Node) -> void:
	app = p_app
	companion = app.features.get("companion") if app.get("features") != null else null
	_toggle = W.toggle("Companion (experimental)", func(on: bool) -> void:
		if companion != null:
			companion.set_enabled(on)
		refresh.call_deferred())
	add_child(W.hbox([_toggle]))
	_recipients = W.label("", &"MutedLabel")
	_recipients.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	W.content(_recipients)
	add_child(_recipients)
	add_child(W.notice("Your providers receive subtitles, programme details, notes and questions. Voice is transcribed here. Suggestions can share library titles. API use can cost money."))
	_body = W.vbox()
	add_child(_body)
	_status = W.label("", &"MutedLabel")
	W.content(_status)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_status)
	_programme = W.label("", &"MutedLabel")
	W.content(_programme)
	_programme.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_programme)
	_dismiss = W.button("Dismiss for this programme", func() -> void: companion.dismiss_programme())
	_body.add_child(W.hbox([_dismiss]))
	_strict = W.toggle("Silent during dialogue", func(on: bool) -> void: companion.set_setting("strict_silence", on))
	_seen = W.toggle("Seen scenes only", func(on: bool) -> void: companion.set_setting("seen_only", on))
	_body.add_child(W.flow([_strict, _seen]))
	_body.add_child(W.notice("Silence follows subtitle timing. Seen scenes only restarts the conversation and excludes future and skipped lines, programme details, notes, preparation and lookups. Models can still guess."))
	_chattiness = W.choices(CHATTINESS_WORDS, func(i: int) -> void:
		if companion != null:
			companion.set_chattiness(companion.CHATTINESS[i]))
	_body.add_child(W.hbox([W.label("Chattiness"), _chattiness]))
	_whole = W.toggle("Give it the whole script first", func(on: bool) -> void:
		if companion != null:
			companion.set_setting("whole_programme", on))
	_body.add_child(W.hbox([_whole]))
	_body.add_child(W.notice("Sends the full subtitle text in advance, including later scenes. This can cost more."))
	_prepare = W.toggle("Listen to the programme first", func(on: bool) -> void:
		if companion != null:
			companion.set_setting("prepare", on))
	_body.add_child(W.hbox([_prepare]))
	_body.add_child(W.notice("Preparation sends programme audio and subtitles to Google Gemini before playback. Scripts are cached locally and can also be saved beside the video."))
	_ask_start = W.toggle("Wait for Start when ready", func(on: bool) -> void:
		if companion != null:
			companion.set_setting("ask_before_start", on))
	_body.add_child(W.hbox([_ask_start]))
	_sidecars = W.toggle("Save the script beside the video", func(on: bool) -> void:
		if companion != null:
			companion.set_setting("script_sidecars", on))
	_body.add_child(W.hbox([_sidecars]))
	_sidecars_help = W.help("The script is saved next to the video file, so it is never worked out twice, even after a "
			+ "reinstall. Not for files on a share.")
	_body.add_child(_sidecars_help)
	_after = W.toggle("Talk it over when it ends", func(on: bool) -> void:
		if companion != null:
			companion.set_setting("after_programme", on))
	_body.add_child(W.hbox([_after]))
	_body.add_child(W.help("When a programme ends it says a few words about it, and stays to talk about it and what to "
			+ "watch next. Hold B to talk."))
	_library_titles = W.toggle("Tell it what is in my library, for suggestions", func(on: bool) -> void:
		if companion != null:
			companion.set_setting("share_library_titles", on))
	_body.add_child(W.hbox([_library_titles]))
	_display = W.choices(DISPLAY_WORDS, func(i: int) -> void:
		if companion != null:
			companion.set_setting("display", companion.DISPLAYS[i]))
	_body.add_child(W.hbox([W.label("Shows in"), _display]))
	_show_panel = W.button("Show the panel", func() -> void:
		if companion != null:
			companion.show_panel())
	_body.add_child(W.hbox([_show_panel]))
	_jobs_box = W.vbox()
	_body.add_child(_jobs_box)
	_keys_box = W.vbox()
	_body.add_child(_keys_box)
	_body.add_child(W.help("API keys are set from the PC companion app, in its \"API keys\" group."))
	_usage = W.label("", &"MutedLabel")
	W.content(_usage)
	_usage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_usage)
	for p: String in Jobs.PROVIDERS:
		var provider := p
		var row := W.slider_row(tr("Monthly credit, %s") % Jobs.provider_label(p), 0.0, 500.0, 10.0,
				func(v: float) -> String: return "$%d" % int(v) if v > 0.0 else tr("not shown"),
				func(v: float) -> void:
					if companion != null:
						companion.set_setting("credit_" + provider, v))
		_credits[p] = row
		_body.add_child(row)
	_notes_toggle = W.toggle("Notes", func(on: bool) -> void:
		_notes_box.visible = on
		if on:
			_draw_notes())
	_body.add_child(W.hbox([_notes_toggle]))
	_notes_box = W.vbox()
	_notes_box.visible = false
	_body.add_child(_notes_box)
	# What is kept and sent where (design 14), a sentence a line.
	for line: Label in [W.label("Notes can hold personal things you asked the companion to remember.", &"MutedLabel"),
			W.label("They are kept in plain files on this headset, with logs of what you said to it.", &"MutedLabel"),
			W.label("Your notes, the subtitles and your questions go to the model provider you chose.", &"MutedLabel"),
			W.label("After preparation the player asks Google to delete uploaded audio. The request can fail.", &"MutedLabel"),
			W.label("With Tell it what is in my library on, the titles in your library go to the model provider at "
					+ "the end of a programme.", &"MutedLabel"),
			W.label("Deleting here does not recall what was already sent.", &"MutedLabel")]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(line)
	if companion != null:
		# Deferred: a choice's own press rebuilds the rows it is in.
		companion.changed.connect(refresh, CONNECT_DEFERRED)
	refresh()


## Called by the System tab a few times a second while it shows: the keys when they changed.
func tick() -> void:
	if companion != null and companion.enabled and is_visible_in_tree():
		_update_estimate()
	if companion != null and companion.enabled and Keys.revision != _keys_revision:
		_draw_keys()
		_draw_status()


func _update_estimate() -> void:
	var data: Dictionary = companion.programme_estimate()
	_programme.text = tr("This programme so far · about $%.4f") % data.cost
	if data.partial:
		_programme.text += "  ·  " + tr("estimate incomplete (a model without prices)")
	_dismiss.disabled = app.current_path == "" or companion.dismissed_path != ""


func refresh() -> void:
	_toggle.disabled = companion != null and companion.temporary()
	if companion != null:
		var names := PackedStringArray()
		for job: String in Jobs.JOBS:
			if job == "prepare" and not companion.setting("prepare") or job != "companion" and companion.setting("seen_only"):
				continue
			var label := Jobs.provider_label(companion.jobs.job(job).provider)
			if label not in names:
				names.append(label)
		_recipients.text = tr("Data recipients") + "  ·  " + ", ".join(names)
	var on: bool = companion != null and bool(companion.enabled)
	W.set_on(_toggle, on)
	_body.visible = on
	if not on:
		return
	W.set_choice(_chattiness, companion.CHATTINESS.find(companion.chattiness))
	_update_estimate()
	var seen := bool(companion.setting("seen_only"))
	W.set_on(_seen, seen)
	W.set_on(_strict, bool(companion.setting("strict_silence")))
	for toggle: Button in [_whole, _prepare, _after]:
		toggle.disabled = seen
	W.set_on(_whole, not seen and bool(companion.setting("whole_programme")))
	W.set_on(_prepare, not seen and bool(companion.setting("prepare")))
	W.set_on(_ask_start, bool(companion.setting("ask_before_start")))
	_ask_start.visible = not seen and bool(companion.setting("prepare"))
	W.set_on(_sidecars, bool(companion.setting("script_sidecars")))
	_sidecars.visible = _ask_start.visible
	_sidecars_help.visible = _sidecars.visible
	W.set_on(_after, not seen and bool(companion.setting("after_programme")))
	W.set_on(_library_titles, bool(companion.setting("share_library_titles")))
	_library_titles.visible = not seen and bool(companion.setting("after_programme"))
	W.set_choice(_display, companion.DISPLAYS.find(companion.display()))
	_show_panel.visible = companion.display() == "panel" and bool(companion.panel_hidden)
	_draw_status()
	_draw_jobs()
	_draw_keys()
	_draw_usage()
	for p: String in _credits:
		W.set_slider(_credits[p], companion.credit(p))
	if _notes_box.visible:
		_draw_notes()


func _draw_status() -> void:
	var words := {"idle": tr("Waiting for a programme with subtitles."), "starting": tr("Reading the subtitles..."),
		"running": tr("Watching with you."), "no_subtitles": tr("No subtitles it can read for this file."),
		"no_key": tr("No API key for the chosen provider."), "refused": tr("The API key was refused."),
		"unavailable": tr("The chosen provider isn't in this version."), "stopped": tr("Stopped for this programme."),
		"preparing": "", "ready_to_start": ""}
	_status.text = str(words.get(companion.status, ""))
	if companion.status in ["preparing", "ready_to_start"]:
		_status.text = companion.gate_text()
	if companion.whole_programme_pending():
		_status.text += " " + (tr("It gets the whole script from the next programme.")
				if bool(companion.setting("whole_programme")) else tr("It stops getting the whole script from the next "
				+ "programme."))


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _draw_jobs() -> void:
	var drawn := ""
	for j: String in Jobs.JOBS:
		drawn += str(companion.jobs.job(j))
	if drawn == _jobs_drawn:
		return
	_jobs_drawn = drawn
	_clear(_jobs_box)
	for j: String in Jobs.JOBS:
		var job_name := j
		var job: Dictionary = companion.jobs.job(j)
		var provider := str(job["provider"])
		_jobs_box.add_child(W.caps(JOB_WORDS[j]))
		var offered: Array = Jobs.providers_for(j)
		var labels: Array = offered.map(func(p: String) -> String: return Jobs.provider_label(p))
		var prow := W.choices(labels, func(i: int) -> void:
			companion.set_setting(job_name + "_provider", offered[i])
			companion.set_setting(job_name + "_model", "")
			companion.set_setting(job_name + "_effort", Jobs.default_effort(job_name)))
		W.content(prow)
		W.set_choice(prow, offered.find(provider))
		_jobs_box.add_child(W.hbox([W.label("Provider"), prow]))
		if not Jobs.implemented(provider, j):
			_jobs_box.add_child(W.help("Unavailable: this version has no code for this provider here."))
			continue
		var models: Array = Jobs.models(provider, j)
		var ids: Array = [""] + models.map(func(m: Dictionary) -> String: return str(m["id"]))
		var names: Array = [tr("Default")] + models.map(func(m: Dictionary) -> String: return str(m["name"]))
		var mrow := W.choices(names, func(i: int) -> void: companion.set_setting(job_name + "_model", ids[i]))
		W.content(mrow)
		W.set_choice(mrow, maxi(ids.find(str(job["model"])), 0))
		_jobs_box.add_child(W.hbox([W.label("Model"), mrow]))
		var efforts: Array = Jobs.efforts(provider, j)
		var erow := W.choices(efforts, func(i: int) -> void: companion.set_setting(job_name + "_effort", efforts[i]))
		W.content(erow)
		W.set_choice(erow, efforts.find(str(job["effort"])))
		_jobs_box.add_child(W.hbox([W.label("Thinking"), erow]))


func _draw_keys() -> void:
	_keys_revision = Keys.revision
	_clear(_keys_box)
	for p: String in Jobs.PROVIDERS:
		var provider := p
		var label := W.label("%s: %s" % [Jobs.provider_label(p), Keys.describe(p)])
		W.content(label)
		var clear: Button = W.button("Clear", func() -> void:
			Keys.clear(provider)
			_draw_keys())
		clear.visible = Keys.has_key(p)
		_keys_box.add_child(W.hbox([label, clear]))


func _draw_usage() -> void:
	var lines: PackedStringArray = []
	var u: Dictionary = companion.usage()
	for p: String in Jobs.PROVIDERS:
		var e: Dictionary = u.get(p, {})
		if e.is_empty():
			continue
		var line := tr("%s this month: %d calls, %d lookups, %d tokens, about $%.2f") % [Jobs.provider_label(p),
				int(e["calls"]), int(e["lookups"]), int(e["tokens"]), float(e["cost"])]
		if float(e["credit"]) > 0.0:
			line += "  ·  " + tr("%d %% of $%d") % [roundi(float(e["credit_share"]) * 100.0), int(e["credit"])]
		if int(e.get("unpriced_calls", 0)) > 0:
			line += "  ·  " + tr("estimate incomplete (a model without prices)")
		lines.append(line)
	_usage.text = "\n".join(lines)


func _draw_notes() -> void:
	_clear(_notes_box)
	var mem: Object = companion.memory_store()
	var files: Array = mem.list_files()
	if files.is_empty():
		_notes_box.add_child(W.label("No notes yet.", &"MutedLabel"))
	for f: Dictionary in files:
		var kind := str(f["kind"])
		var key := str(f["key"])
		var title := W.ellipsis(W.caps(str(f.get("title", key))))
		W.content(title)
		_notes_box.add_child(W.hbox([title, W.button("Delete file", func() -> void:
			mem.delete_file(kind, key)
			_draw_notes())]))
		if kind == "script" and bool(f.get("sidecar", false)):
			_notes_box.add_child(W.help("A copy is saved beside the video. Delete file removes both."))
		for n: Dictionary in f.get("notes", []):
			var id := str(n["id"])
			var text := W.label(str(n["text"]))
			W.content(text)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_notes_box.add_child(W.hbox([text, W.button("Delete", func() -> void:
				mem.delete_note(kind, key, id)
				_draw_notes())]))
	_confirm_box = W.hbox([W.label("Delete every note, session log and prepared script, with the copies beside the "
			+ "videos?"), W.button("Delete everything",
			func() -> void:
				mem.delete_everything()
				_draw_notes()), W.button("Cancel", func() -> void:
				_confirm_box.visible = false)])
	_confirm_box.visible = false
	_notes_box.add_child(W.hbox([W.button("Delete everything", func() -> void: _confirm_box.visible = true)]))
	_notes_box.add_child(_confirm_box)


## The language changed: what was built from parts is built again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and app != null and _jobs_box != null:
		_jobs_drawn = ""
		refresh()
