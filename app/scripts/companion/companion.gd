extends Node

## The companion in the player (docs/companion.md, "In the player"; design 2, 3, 9, 13, 14): the feature node that
## runs a companion session while a programme with subtitles plays. Made by scripts/play/features.gd as
## main.features.companion. Off by default ([companion] enabled); off, it makes no objects, reads no files and
## touches no network (it only registers its commands, which costs a dictionary entry each).
##
## On a file opening while on: the subtitle text of the whole programme (scripts/director/director.gd index(): the
## engine's whole-track dump, MediaSource.get_subtitle_lines, else subtitle files next to the video; local files and
## shares), the programme details (companion_programme.gd: the library's identification, else the file name), the
## episode key and the notes (companion_memory.gd prompt_parts), all off the main thread; then the system prompt's
## five placeholders filled, the companion job's provider (companion_jobs.gd) and a session (companion_session.gd).
## The last, THE WHOLE PROGRAMME, holds every cue when [companion] whole_programme is on ("Give it the whole script
## first"; from the next programme: whole_programme_pending()), else one line saying it is not given.
## The session is ticked from the playback position every frame and told of seeks. On stop, end or another file:
## stop(), then the wrap-up (companion_wrapup.gd) through the notes job's provider, then tidying (companion_tidy.gd)
## of a notes file over its cap. Once a run, at the first moment the feature is on, the catch-up wraps up sessions
## left without one. Nothing here waits on a model call: closing a file or quitting never waits (an unfinished
## wrap-up is what the catch-up is for).
##
## Voice (ui_layer.gd voice_route() "companion"): on_talk(held). Held: recording starts at once; the film pauses once
## the press is longer than a tap (TALK_TAP_MSEC: a tap of B is the keyboard, main.gd), and only if it was playing.
## Released: speech to text on the headset (scripts/voice/transcriber.gd), the transcript to the session
## (viewer_said(), which shows it as a toast), and the film plays again if it was playing.
##
##   enabled, set_enabled(on), chattiness, set_chattiness(c), setting(key) / set_setting(key, value) ([companion])
##   whole_programme_pending() -> bool, fill_prompt(template, parts, info, whole) and
##       whole_programme_text(intro, subs) (static)
##   session (the running one or null), status: "off" | "idle" | "starting" | "running" | "no_subtitles" |
##       "no_key" | "unavailable" | "refused" | "stopped"
##   wants_talk() -> bool, on_talk(held) -> bool, toast (ui/companion_toast.gd, made with the first toast)
##   panel (ui/companion_panel.gd, made with the first item in panel mode), panel_hidden (the viewer's Hide, until the
##       next programme or show_panel()), display() -> "panel" | "toasts" ([companion] display),
##       display_in_use() -> "panel" | "toasts" | "hidden", show_panel()
##   toast_hit(origin, dir) / toast_click(point) / toast_hover(point or null) / panel_scroll(point, axis, delta)
##       for ui_layer.gd's laser and stick: the panel first, then the toast
##   usage() -> {provider: {calls, tokens, cost, credit, credit_share}} this month (the ledger)
##   memory_store() -> companion_memory.gd (made on first use)
##   signal changed        settings or state changed (the System tab's section redraws)
## Tests: position_source (Callable -> [seconds, playing]), recorder (an object with begin() -> bool and end() ->
## seconds, which calls send_event("voice_clip", {wav_b64}) like push_to_talk.gd), memory_root, ledger_dir,
## sessions_dir.

const DevCommands := preload("res://scripts/dev/dev_commands.gd")
const WorkerTask := preload("res://scripts/dev/worker_task.gd")
const Director := preload("res://scripts/director/director.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")
const Programme := preload("res://scripts/companion/companion_programme.gd")
const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Session := preload("res://scripts/companion/companion_session.gd")
const Memory := preload("res://scripts/companion/companion_memory.gd")
const Ledger := preload("res://scripts/companion/companion_ledger.gd")
const Wrapup := preload("res://scripts/companion/companion_wrapup.gd")
const Tidy := preload("res://scripts/companion/companion_tidy.gd")
const Transcriber := preload("res://scripts/voice/transcriber.gd")
const PushToTalk := preload("res://scripts/dev/push_to_talk.gd")
const CompanionToast := preload("res://ui/companion_toast.gd")
const CompanionPanel := preload("res://ui/companion_panel.gd")

signal changed

const SYSTEM_PROMPT := "res://companion/system_prompt.txt"
## "Knows the whole programme" ([companion] whole_programme): the paragraph before the script, in the prompt's last
## section; with the mode off the section holds WHOLE_PROGRAMME_OFF.
const WHOLE_PROGRAMME_PROMPT := "res://companion/whole_programme.txt"
const WHOLE_PROGRAMME_OFF := "Not given: you see the script only as its subtitles are sent to you."
const CHATTINESS: Array[String] = ["quiet", "talkative", "chatty"]
## Where the companion's words show: the chat panel beside the screen, or the toasts (as before 2026-11-27).
const DISPLAYS: Array[String] = ["panel", "toasts"]
const DEFAULTS := {"enabled": false, "chattiness": "talkative", "display": "panel", "whole_programme": false,
	"companion_provider": "anthropic", "companion_model": "", "companion_effort": "low",
	"notes_provider": "anthropic", "notes_model": "", "notes_effort": "low",
	"lookup_provider": "openai", "lookup_model": "", "lookup_effort": "low",
	"credit_anthropic": 0.0, "credit_openai": 0.0}
## The ledger's provider names (provider_name()) -> the key store's.
const LEDGER_PROVIDER := {"claude": "anthropic", "anthropic": "anthropic", "openai": "openai"}
## main.gd's: a shorter press of B is a tap (the keyboard), not talking.
const TALK_TAP_MSEC := 300
## The film plays again by then even if the speech to text never answers.
const TALK_ANSWER_MSEC := 20000
## How long to wait for subtitle files on a share to be loaded as tracks (external_subtitles.gd) before reading.
const SUB_FILES_WAIT_MSEC := 15000
## The notes job's call (wrap-up, tidying): its output is a few memory lines.
const NOTES_MAX_TOKENS := 4000
## Sources from a lookup go under the reply that follows it, if it comes this soon.
const SOURCES_MSEC := 90000
const NOTICE_SECONDS := 10.0

## scripts/main.gd (untyped: main preloads the features).
var main: Node3D
var enabled := false
var chattiness := "talkative"
var session: RefCounted = null
var status := "off"
var toast: CompanionToast
var panel: CompanionPanel
## The viewer pressed Hide on the panel: hidden until the next programme or show_panel().
var panel_hidden := false
var jobs: Jobs
## Tests.
var position_source: Callable
var recorder: Object = null
var memory_root := Memory.DEFAULT_ROOT
var sessions_dir := Memory.DEFAULT_SESSIONS
var ledger_dir := Ledger.DIR

var _memory: Memory
var _ledger: Ledger
var _wrapup: Wrapup
var _tidy: Tidy
var _open_id := 0
var _info := {}
## The file the running session is for.
var _path := ""
## Whether the running session was given the whole programme (the setting applies from the next programme).
var _session_whole := false
var _caught_up := false
var _notes: Object = null
var _notes_key := ""
var _notes_calls := {}
var _lookup: Object = null
var _lookup_key := ""
var _lookups := {}
var _sources := {}
var _talk := {}
var _talk_job := -1
var _ptt: Node = null
var _transcriber_connected := false


func _ready() -> void:
	enabled = bool(setting("enabled"))
	chattiness = str(setting("chattiness"))
	if not chattiness in CHATTINESS:
		chattiness = "talkative"
	jobs = Jobs.new(main.settings if main != null else null)
	if main != null:
		main.file_opened.connect(_on_file_opened)
		main.player.ended.connect(func() -> void: _finish())
		main.player.seeked.connect(func(s: float) -> void:
			if session != null:
				session.seek(s))
	_register_commands()
	status = "idle" if enabled else "off"
	if enabled:
		_catch_up.call_deferred()


# --- Settings -------------------------------------------------------------------------------------------------------

func setting(key: String) -> Variant:
	var d: Variant = DEFAULTS.get(key)
	return main.settings.get_value("companion", key, d) if main != null else d


## A [companion] value; the default is not stored. Model, effort and whole_programme changes apply from the next
## programme (a new system text mid-thread would throw the cached thread away).
func set_setting(key: String, value: Variant) -> void:
	if not DEFAULTS.has(key) or main == null:
		return
	match key:
		"enabled":
			set_enabled(bool(value))
			return
		"chattiness":
			set_chattiness(str(value))
			return
		"display":
			if not str(value) in DISPLAYS:
				return
			# Choosing the panel shows it again after a Hide.
			panel_hidden = false
	if key == "whole_programme":
		value = bool(value)
	main.settings.set_value("companion", key, null if value == DEFAULTS[key] else value)
	if key.begins_with("notes_"):
		_notes = null
	if key.begins_with("lookup_"):
		_lookup = null
	changed.emit()


func set_enabled(on: bool) -> void:
	if on == enabled:
		return
	enabled = on
	main.settings.set_value("companion", "enabled", true if on else null)
	if on:
		status = "idle"
		# Switching it on is choosing it for the voice, as opening an agent is (local_agents.gd): a dev link or an
		# assistant that is only listening took every press otherwise (the user, in the headset, 2026-11-27).
		# "Voice goes to" changes it back.
		main.settings.set_value("assistant", "voice_to", "companion")
		_catch_up()
		# The file open now gets its companion.
		if str(main.current_path) != "":
			_on_file_opened(str(main.current_path))
	else:
		_finish()
		_cancel_notes_calls()
		# Logs left unwrapped by switching off are wrapped up when it is next switched on.
		_caught_up = false
		status = "off"
		if panel != null:
			panel.clear()
			panel.active = false
	changed.emit()


func set_chattiness(c: String) -> void:
	if not c in CHATTINESS:
		return
	chattiness = c
	main.settings.set_value("companion", "chattiness", null if c == DEFAULTS["chattiness"] else c)
	if session != null:
		session.set_chattiness(c)
	changed.emit()


## The whole-programme setting differs from what the running session was given: it applies from the next programme.
func whole_programme_pending() -> bool:
	return session != null and bool(setting("whole_programme")) != _session_whole


func credit(provider: String) -> float:
	return float(setting("credit_" + provider)) if DEFAULTS.has("credit_" + provider) else 0.0


# --- The stores (made on first use, never while off) --------------------------------------------------------------

func memory_store() -> Memory:
	if _memory == null:
		_memory = Memory.new(memory_root, sessions_dir)
	return _memory


func ledger() -> Ledger:
	if _ledger == null:
		_ledger = Ledger.new(ledger_dir)
	return _ledger


func _wrapper() -> Wrapup:
	if _wrapup == null:
		_wrapup = Wrapup.new(memory_store(), sessions_dir)
	return _wrapup


func _tidier() -> Tidy:
	if _tidy == null:
		_tidy = Tidy.new(memory_store())
	return _tidy


## This month's use per provider (the key store's names): {calls, tokens, cost, credit, credit_share, lookups}.
func usage() -> Dictionary:
	var out := {}
	var records: Array = ledger().read_month(Ledger.month_of(Time.get_unix_time_from_system()))
	for p: String in Jobs.PROVIDERS:
		var mine := records.filter(func(r: Dictionary) -> bool:
			return str(LEDGER_PROVIDER.get(str(r.get("provider", "")), r.get("provider", ""))) == p)
		var t := Ledger.totals(mine)
		var c := credit(p)
		out[p] = {"calls": int(t["calls"]), "tokens": int(t["tokens"]), "cost": float(t["cost"]), "credit": c,
			"credit_share": float(t["cost"]) / c if c > 0.0 else 0.0, "lookups": int(t["lookups"]),
			"searches": int(t.get("searches", 0)), "unpriced_calls": int(t.get("unpriced_calls", 0))}
	return out


# --- A programme ----------------------------------------------------------------------------------------------------

func _on_file_opened(path: String) -> void:
	_finish()
	# A new programme: a new list, and the panel back after a Hide.
	if panel != null:
		panel.clear()
	panel_hidden = false
	if not enabled or path == "" or path.begins_with("stub://") or path.begins_with("lab://") \
			or path.begins_with("pcwindow://"):
		return
	var src: Object = main.player.source
	if src != null and src.has_method("get_kind") and str(src.get_kind()) == "window":
		return
	_open_id += 1
	_start(path, _open_id)


func _start(path: String, id: int) -> void:
	var why := jobs.why_not("companion")
	var provider_name := str(jobs.job("companion")["provider"])
	var label := Jobs.provider_label(provider_name)
	if why == "no_key":
		status = "no_key"
		notice(tr("The companion needs an API key for %s. Set one in the PC companion app, in its \"API keys\" "
				+ "group.") % label)
		changed.emit()
		return
	if why != "":
		status = "unavailable"
		notice(tr("The companion can't use %s in this version of the app.") % label)
		changed.emit()
		return
	if _key_refused(provider_name):
		status = "refused"
		notice(tr("The companion is off: the %s API key was refused. Set a new one in the PC companion app, in its "
				+ "\"API keys\" group.") % label)
		changed.emit()
		return
	status = "starting"
	changed.emit()
	await _wait_for_subtitle_files(path, id)
	if id != _open_id:
		return
	var idx: Dictionary = await Director.index(main)
	if id != _open_id:
		return
	var subs := Subtitles.new()
	subs.parse(lines_to_srt(idx.get("lines", [])))
	if subs.cues.is_empty():
		status = "no_subtitles"
		notice(tr("The companion needs subtitles it can read: none found for this file"))
		changed.emit()
		return
	var job: Dictionary = jobs.job("companion")
	var mem := memory_store()
	var led := ledger()
	var month := Ledger.month_of(Time.get_unix_time_from_system())
	var r: Dictionary = await WorkerTask.run(get_tree(), func() -> Variant:
		var info := Programme.describe(path)
		info["episode_key"] = Memory.episode_key(path)
		var parts := mem.prompt_parts(str(info["show_key"]), str(info["episode_key"]), int(info["series"]),
				int(info["episode"]))
		var spent := 0.0
		for rec: Dictionary in led.read_month(month):
			if str(LEDGER_PROVIDER.get(str(rec.get("provider", "")), "")) == str(job["provider"]):
				spent += float(rec.get("cost", 0.0))
		return {"info": info, "parts": parts, "spent": spent})
	if id != _open_id or not (r.get("result") is Dictionary):
		return
	var info: Dictionary = r["result"]["info"]
	var parts: Dictionary = r["result"]["parts"]
	var provider: Object = jobs.provider_for("companion") if enabled else null
	if provider == null:
		status = "unavailable"
		changed.emit()
		return
	info["duration"] = float(main.player.get_duration()) if main.player.has_source() else 0.0
	_info = info
	_path = path
	mem.set_show(str(info["show_key"]), str(info["show_title"]))
	_session_whole = bool(setting("whole_programme"))
	var whole := whole_programme_text(_whole_intro(), subs) if _session_whole else WHOLE_PROGRAMME_OFF
	session = Session.new({
		"provider": provider, "subtitles": subs, "system_text": fill_prompt(_template(), parts, info, whole),
		"settings": {"model": job["model"], "effort": job["effort"], "chattiness": chattiness,
			"english": "British", "credit": credit(str(job["provider"])), "month_spent": r["result"]["spent"]},
		"ledger": led, "log_dir": sessions_dir,
		"programme_info": {"show_key": info["show_key"], "show_title": info["show_title"], "title": info["title"],
			"episode_key": info["episode_key"], "series": info["series"], "episode": info["episode"],
			"programme": info["programme"], "duration": info["duration"], "whole_programme": _session_whole}})
	session.toast_show.connect(_on_toast_show)
	# The panel keeps everything: a hide reaches only a toast (the toasts display, or one standing in).
	session.toast_hide.connect(func(tid: String) -> void:
		if toast != null:
			toast.hide_toast(tid))
	if display() == "panel":
		_ensure_panel()
	session.lookup_wanted.connect(_on_lookup_wanted)
	session.memory_op.connect(_on_memory_op)
	session.off.connect(_on_off)
	status = "running"
	print("Companion: started on %s (%d cues, %s)" % [path.get_file(), subs.cues.size(), info["known"]])
	changed.emit()


## Subtitle files on a share are loaded as engine tracks by external_subtitles.gd on a worker thread: their lines
## can be read only once they are there.
func _wait_for_subtitle_files(path: String, id: int) -> void:
	var sub_files: Node = main.features.get("sub_files")
	var src: Object = main.player.source
	if sub_files == null or not sub_files.enabled or src == null or not src.has_method("supports_external_subtitles") \
			or not src.supports_external_subtitles() or not sub_files.available() or path.get_file() == "":
		return
	var until := Time.get_ticks_msec() + SUB_FILES_WAIT_MSEC
	var done := [false]
	var on_loaded := func(_l: Array) -> void: done[0] = true
	sub_files.loaded_changed.connect(on_loaded, CONNECT_ONE_SHOT)
	while not done[0] and Time.get_ticks_msec() < until and id == _open_id:
		await get_tree().process_frame
	if sub_files.loaded_changed.is_connected(on_loaded):
		sub_files.loaded_changed.disconnect(on_loaded)


## The director's lines [{start, end, text, markup?}] as an SRT document, which the companion's reader takes. A line's
## "markup" (its speakers' colours as font tags) is written in place of its text when it holds the same words, so the
## reader sees the colours and every cue's text is what it was without them.
static func lines_to_srt(lines: Array) -> String:
	var out: PackedStringArray = []
	var n := 0
	for l: Dictionary in lines:
		var text := str(l.get("text", "")).strip_edges()
		if text == "":
			continue
		var markup := str(l.get("markup", "")).strip_edges()
		if markup != "" and Subtitles.clean(markup) == Subtitles.clean(text):
			text = markup
		n += 1
		var s := float(l.get("start", 0.0))
		var e := maxf(float(l.get("end", s)), s + 0.5)
		out.append("%d\n%s --> %s\n%s\n" % [n, _srt_time(s), _srt_time(e), text])
	return "\n".join(out)


static func _srt_time(t: float) -> String:
	var ms := int(round(t * 1000.0))
	return "%02d:%02d:%02d,%03d" % [ms / 3600000, (ms / 60000) % 60, (ms / 1000) % 60, ms % 1000]


func _template() -> String:
	return FileAccess.get_file_as_string(SYSTEM_PROMPT)


func _whole_intro() -> String:
	return FileAccess.get_file_as_string(WHOLE_PROGRAMME_PROMPT).strip_edges()


## The system prompt with its placeholders filled. `whole`: the last section, THE WHOLE PROGRAMME
## (whole_programme_text(), or WHOLE_PROGRAMME_OFF). It is last so that everything before it is the same in both
## modes; the memory parts come first, and the provider caches the whole system text.
static func fill_prompt(template: String, parts: Dictionary, info: Dictionary,
		whole := WHOLE_PROGRAMME_OFF) -> String:
	return template.replace("{{viewer_memory}}", str(parts.get("viewer_memory", ""))) \
			.replace("{{show_memory}}", str(parts.get("show_memory", ""))) \
			.replace("{{programme_details}}", str(info.get("programme", ""))) \
			.replace("{{episode_digest}}", str(parts.get("episode_digest", ""))) \
			.replace("{{whole_programme}}", whole)


## The whole programme for the system prompt: the paragraph, then every cue in chunk() format (with the speaker
## labels), "<" and ">" escaped as in the session's subtitle blocks.
static func whole_programme_text(intro: String, subs: Subtitles) -> String:
	return intro + "\n\n" + subs.chunk(-INF, INF).replace("<", "&lt;").replace(">", "&gt;")


func _process(_delta: float) -> void:
	if panel != null:
		panel.active = enabled and display() == "panel" and not panel_hidden \
				and (session != null or not panel.items.is_empty())
	if session != null and str(main.current_path) != _path:
		# Another file is opening (file_opened follows and starts the next session), or a gapless change took over
		# (gapless.gd adopt_next, no file_opened: that file plays without the companion).
		_finish()
	if session != null:
		var at: Array = position_source.call() if position_source.is_valid() \
				else [main.player.get_position(), main.player.is_playing()]
		session.tick(float(at[0]), bool(at[1]))
	if _notes != null and not _notes_calls.is_empty():
		_notes.poll()
	if _lookup != null and not _lookups.is_empty():
		_lookup.poll()
	_talk_step()


## Stops the running session (or the one starting) and wraps it up in the background.
func _finish() -> void:
	_open_id += 1
	for lid: int in _lookups:
		if _lookup != null:
			_lookup.cancel(lid)
	_lookups.clear()
	if not _talk.is_empty():
		_talk_end_now()
	if session == null:
		if status in ["starting", "running"]:
			status = "idle" if enabled else "off"
		return
	var s: RefCounted = session
	session = null
	var log: Dictionary = s.stop()
	status = "stopped" if enabled else "off"
	changed.emit()
	_wrap_up(log)


func _wrap_up(log: Dictionary) -> void:
	var show := str(log.get("show_key", ""))
	_wrapper().run(log, _complete_for("wrapup", log), func(r: Dictionary) -> void:
		print("Companion: wrap-up %s (%d applied, %d refused)" % ["done" if r.get("ok") else "not done: "
				+ str(r.get("error", "")), (r.get("applied", []) as Array).size(),
				(r.get("refused", []) as Array).size()])
		if r.get("ok"):
			_tidy_next(["viewer", "show"], show, log))


func _tidy_next(kinds: Array, show: String, log: Dictionary) -> void:
	if kinds.is_empty():
		return
	var kind: String = kinds[0]
	var rest := kinds.slice(1)
	if (kind == "show" and show == "") or not _tidier().over_cap(kind, show if kind == "show" else ""):
		_tidy_next(rest, show, log)
		return
	_tidier().run(kind, show if kind == "show" else "", _complete_for("tidy", log), func(_r: Dictionary) -> void:
		_tidy_next(rest, show, log))


func _catch_up() -> void:
	if _caught_up or not enabled:
		return
	_caught_up = true
	_wrapper().catch_up(_complete_for("wrapup", {}), func(r: Dictionary) -> void:
		if int(r.get("wrapped", 0)) + int(r.get("recorded_only", 0)) + int(r.get("failed", 0)) > 0:
			print("Companion: catch-up %s" % [r]),
		session.session_id if session != null else "")


## A `complete` for the wrap-up and tidying: one call through the notes job's provider, its lines collected and
## handed back as text; recorded in the ledger as call_type.
func _complete_for(call_type: String, log: Dictionary) -> Callable:
	return func(system_text: String, user_text: String, done_call: Callable) -> void:
		# Off is off: no call of any kind goes out (a session stopped by the switch leaves its log for the catch-up
		# the next time it is on; the viewing itself is recorded without a model).
		if not enabled:
			done_call.call({"ok": false, "text": "", "error": "off"})
			return
		var p := _notes_provider()
		if p == null:
			done_call.call({"ok": false, "text": "", "error": jobs.why_not("notes")})
			return
		var job: Dictionary = jobs.job("notes")
		var id: int = p.stream({"model": job["model"], "system": [system_text], "turns": [{"role": "user",
			"text": user_text}], "max_tokens": NOTES_MAX_TOKENS, "effort": job["effort"]})
		_notes_calls[id] = {"lines": [], "done": done_call, "type": call_type, "job": job,
			"session": str(log.get("id", "")), "programme": str(log.get("show_title", ""))}


## Abandons the wrap-up, tidy and catch-up calls in flight (the switch went off): each is answered as failed, so its
## log stays unmarked for the next catch-up.
func _cancel_notes_calls() -> void:
	var calls := _notes_calls
	_notes_calls = {}
	for id: int in calls:
		if _notes != null:
			_notes.cancel(id)
		(calls[id]["done"] as Callable).call({"ok": false, "text": "", "error": "off"})


func _notes_provider() -> Object:
	var job: Dictionary = jobs.job("notes")
	var key := "%s|%d" % [job["provider"], Keys.revision]
	if _notes != null and key == _notes_key:
		return _notes
	_notes = jobs.provider_for("notes")
	_notes_key = key
	if _notes != null and not _notes.line.is_connected(_on_notes_line):
		_notes.line.connect(_on_notes_line)
		_notes.finished.connect(_on_notes_finished.bind(_notes))
	return _notes


func _on_notes_line(id: int, text: String) -> void:
	if _notes_calls.has(id):
		(_notes_calls[id]["lines"] as Array).append(text)


func _on_notes_finished(id: int, result: Dictionary, p: Object) -> void:
	if not _notes_calls.has(id):
		return
	var c: Dictionary = _notes_calls[id]
	_notes_calls.erase(id)
	var usage: Dictionary = result.get("usage", {})
	ledger().append({"session": c["session"], "programme": c["programme"], "provider": p.provider_name(),
		"model": str(result.get("model", c["job"]["model"])), "effort": c["job"]["effort"], "call_type": c["type"],
		"input": int(usage.get("input", 0)), "cache_write": int(usage.get("cache_write", 0)),
		"cache_write_1h": int(usage.get("cache_write_1h", 0)), "cache_read": int(usage.get("cache_read", 0)),
		"output": int(usage.get("output", 0)), "latency_ms": int(result.get("latency_first_line_ms", -1)),
		"total_ms": int(result.get("total_ms", 0)), "ok": bool(result.get("ok", false)),
		"error": str(result.get("error", ""))})
	(c["done"] as Callable).call({"ok": bool(result.get("ok", false)), "text": "\n".join(PackedStringArray(c["lines"])),
		"error": str(result.get("error", ""))})


# --- The session's signals ------------------------------------------------------------------------------------------

func _on_toast_show(t: Dictionary) -> void:
	var shown := t.duplicate()
	if str(t.get("kind", "")) == "reply" and not _sources.is_empty():
		if Time.get_ticks_msec() - int(_sources["at"]) <= SOURCES_MSEC:
			shown["sources"] = (_sources["titles"] as Array).duplicate()
		_sources = {}
	_display(shown)


## One item to the display: the panel keeps every item (in panel mode), shown there when it can be; a toast shows it
## in the toasts display, when the panel cannot be placed (a picture all around, no screen shown), and, while the
## viewer has hidden the panel, for everything but remarks (what they asked, and what they need to know).
func _display(t: Dictionary) -> void:
	var kind := str(t.get("kind", ""))
	if display() == "panel":
		var at := float(t["at"]) if kind == "remark" and t.has("at") else _film_position()
		_ensure_panel().add_item(t, at)
		if (not panel_hidden and panel.can_show()) or (panel_hidden and kind == "remark"):
			return
	var shown := t.duplicate()
	if shown.has("sources"):
		shown["text"] = str(t["text"]) + "\n\n" + tr("Sources: %s") % "; ".join(PackedStringArray(t["sources"]))
	_ensure_toast().show_toast(shown)


func _film_position() -> float:
	if position_source.is_valid():
		return float(position_source.call()[0])
	return float(main.player.get_position()) if main != null and main.player.has_source() else 0.0


func _on_memory_op(op: Dictionary) -> void:
	var r := memory_store().apply(op, str(_info.get("show_key", "")))
	if bool(r.get("ok", false)) and session != null:
		session.memory_saved(str(r["file"]), str(r["id"]), str(r["text"]))


func _on_lookup_wanted(question: String) -> void:
	if not enabled:
		return
	var l := _lookup_service()
	if l == null or session == null:
		if session != null:
			session.lookup_answer(question, "Lookups are unavailable: no lookup service is set up on the headset "
					+ "(the companion's settings), so this could not be looked up.")
		return
	var job: Dictionary = jobs.job("lookup")
	var id: int = l.ask(question, {"programme": str(_info.get("programme", "")), "english": "British"},
			str(job["model"]), str(job["effort"]))
	_lookups[id] = {"question": question, "started": Time.get_ticks_msec(), "session": session}


func _lookup_service() -> Object:
	var job: Dictionary = jobs.job("lookup")
	var key := "%s|%d" % [job["provider"], Keys.revision]
	if _lookup != null and key == _lookup_key:
		return _lookup
	_lookup = jobs.lookup_for()
	_lookup_key = key
	if _lookup != null and not _lookup.answered.is_connected(_on_answered):
		_lookup.answered.connect(_on_answered)
	return _lookup


func _on_answered(id: int, result: Dictionary) -> void:
	if not _lookups.has(id):
		return
	var l: Dictionary = _lookups[id]
	_lookups.erase(id)
	var seconds := (Time.get_ticks_msec() - int(l["started"])) / 1000.0
	var s: RefCounted = l["session"]
	_record_lookup(s, seconds, result)
	if s != session or session == null:
		return
	var ok := bool(result.get("ok", false))
	var titles: Array[String] = []
	for src: Variant in result.get("sources", []):
		if src is Dictionary and str(src.get("title", "")) != "":
			titles.append(str(src["title"]))
	if ok and not titles.is_empty():
		_sources = {"titles": titles.slice(0, 3), "at": Time.get_ticks_msec()}
	session.lookup_answer(str(l["question"]), str(result.get("answer", "")) if ok else "")


## One lookup in the ledger (its tokens and searches costed there).
func _record_lookup(s: RefCounted, _seconds: float, result: Dictionary) -> void:
	var provider := str(_lookup.provider_name()) if _lookup != null else str(jobs.job("lookup")["provider"])
	ledger().record_lookup_result(str(s.session_id) if s != null else "", str(_info.get("show_title", "")), provider,
			str(jobs.job("lookup")["effort"]), result)


func _on_off(reason: String) -> void:
	if reason == "auth":
		var p := str(jobs.job("companion")["provider"])
		main.settings.set_value("companion", "refused_key", _key_mark(p))
	# The session already showed its notice. Stopped for this programme; the next one tries again.
	_finish()
	status = "refused" if reason == "auth" else "stopped"
	changed.emit()


## A mark of the key now set for a provider (a hash of "provider|set, ends in ...abcd"; never the key): a refused key
## is not tried again until another is set.
static func _key_mark(provider: String) -> String:
	return (provider + "|" + Keys.describe(provider, false)).sha256_text().left(16)


func _key_refused(provider: String) -> bool:
	var mark := str(main.settings.get_value("companion", "refused_key", ""))
	if mark == "":
		return false
	if mark == _key_mark(provider):
		return true
	main.settings.set_value("companion", "refused_key", null)
	return false


# --- Notices and the toast ------------------------------------------------------------------------------------------

## A plain notice on the companion's display (the caller translates it).
func notice(text: String) -> void:
	print("Companion: " + text)
	_display({"id": "notice%d" % Time.get_ticks_msec(), "kind": "notice", "text": text, "seconds": NOTICE_SECONDS})


## [companion] display: "panel" or "toasts".
func display() -> String:
	var d := str(setting("display"))
	return d if d in DISPLAYS else "panel"


## What shows the companion now: "panel", "toasts" (chosen, or standing in for a panel that cannot be placed),
## "hidden" (the viewer's Hide) or "off".
func display_in_use() -> String:
	if not enabled:
		return "off"
	if display() == "toasts":
		return "toasts"
	if panel_hidden:
		return "hidden"
	return "panel" if _ensure_panel().can_show() else "toasts"


## The panel again after the viewer's Hide (the settings' Show the panel).
func show_panel() -> void:
	if panel_hidden:
		panel_hidden = false
		changed.emit()


func _ensure_panel() -> CompanionPanel:
	if panel == null:
		panel = CompanionPanel.new()
		panel.name = "CompanionPanel"
		panel.head = main.camera if main != null else null
		panel.screen = main.screen if main != null else null
		panel.spherical = func() -> bool: return main != null and main.mode.is_spherical()
		add_child(panel)
		panel.feedback.connect(func(id: String, kind: String) -> void:
			if session != null:
				session.feedback(id, kind))
		panel.hide_requested.connect(func() -> void:
			panel_hidden = true
			changed.emit())
	return panel


func _ensure_toast() -> CompanionToast:
	if toast == null:
		toast = CompanionToast.new()
		toast.name = "CompanionToast"
		toast.head = main.camera if main != null else null
		toast.screen = main.screen if main != null else null
		toast.spherical = func() -> bool: return main != null and main.mode.is_spherical()
		add_child(toast)
		toast.feedback.connect(func(id: String, kind: String) -> void:
			if session != null:
				session.feedback(id, kind))
		toast.dismissed.connect(func(id: String) -> void:
			if session != null:
				session.dismiss(id))
	return toast


## The laser on the panel, else on the toast: {distance, point} or {}.
func toast_hit(origin: Vector3, direction: Vector3) -> Dictionary:
	var h: Dictionary = panel.ray_hit(origin, direction) if panel != null else {}
	if h.is_empty() and toast != null:
		h = toast.ray_hit(origin, direction)
	return h


func toast_click(point: Vector3) -> String:
	if panel != null and panel.contains(point):
		return panel.click(point)
	return toast.click(point) if toast != null else ""


## Where the laser is on the companion's things each frame (a toast_hit point), or null: the panel's hover.
func toast_hover(point: Variant) -> void:
	if panel != null:
		panel.hover(point if point is Vector3 and panel.contains(point) else null)


## The stick while the laser is at `point` (ui_layer.gd on_stick): scrolls the panel. False: not on the panel.
func panel_scroll(point: Vector3, axis: float, delta: float) -> bool:
	return panel != null and panel.contains(point) and panel.scroll_stick(axis, delta)


# --- Voice ----------------------------------------------------------------------------------------------------------

## The companion takes the talk button now: on, with a session running.
func wants_talk() -> bool:
	return enabled and session != null and bool(session.active)


func on_talk(held: bool) -> bool:
	if held:
		if not wants_talk():
			return false
		var rec := _recorder()
		_talk = {"start": Time.get_ticks_msec(), "was_playing": main.player.is_playing(), "paused": false,
			"position": float(position_source.call()[0]) if position_source.is_valid() else main.player.get_position(),
			"recording": rec != null and bool(rec.call("begin")), "released": false, "listening": false}
		return true
	if _talk.is_empty() or bool(_talk["released"]):
		return not _talk.is_empty()
	_talk["released"] = true
	var held_ms := Time.get_ticks_msec() - int(_talk["start"])
	var secs := 0.0
	if bool(_talk["recording"]) and _recorder() != null:
		secs = float(_recorder().call("end"))
	if secs <= 0.0 and _talk_job < 0:
		if held_ms >= TALK_TAP_MSEC:
			notice(tr("The companion didn't hear anything: hold B and speak."))
		_talk_end_now()
	return true


func _recorder() -> Object:
	if recorder != null:
		return recorder
	if _ptt == null:
		_ptt = PushToTalk.new()
		_ptt.name = "CompanionPushToTalk"
		_ptt.register_command = false
		_ptt.key_enabled = false
		_ptt.link = self
		add_child(_ptt)
		if DisplayServer.get_name() != "headless":
			preload("res://scripts/voice/whisper_backend.gd").ensure(get_tree())
	return _ptt


## The recorder's link (push_to_talk.gd): the finished clip goes to the speech to text on the headset; nothing
## leaves it.
func send_event(event_name: String, data: Variant = {}) -> void:
	if event_name != "voice_clip" or not (data is Dictionary) or _talk.is_empty():
		return
	var wav := Marshalls.base64_to_raw(str(data.get("wav_b64", "")))
	if wav.size() <= 44:
		return
	if not _transcriber_connected:
		Transcriber.instance().connect("done", _on_transcribed)
		_transcriber_connected = true
	_talk_job = Transcriber.transcribe(wav.slice(44), true) if Transcriber.available() else -1
	if _talk_job < 0:
		var why := Transcriber.why_unavailable()
		notice(tr("Speech to text isn't working on the headset, so the companion heard nothing") if why == ""
				else tr(why))
		_talk_end_now()
	else:
		_talk["asked"] = Time.get_ticks_msec()


func _on_transcribed(id: int, text: String, final: bool) -> void:
	if id != _talk_job or not final:
		return
	_talk_job = -1
	var t := text.strip_edges()
	if t == "":
		notice(tr("The companion couldn't make out what you said."))
	elif session != null and not _talk.is_empty():
		session.viewer_said(t, float(_talk["position"]))
	_talk_end_now()


## Pauses the film once the press is longer than a tap; plays it again if speech to text never answers.
func _talk_step() -> void:
	if _talk.is_empty():
		return
	var now := Time.get_ticks_msec()
	if not bool(_talk["released"]) and not bool(_talk["paused"]) and bool(_talk["was_playing"]) \
			and now - int(_talk["start"]) >= TALK_TAP_MSEC:
		_talk["paused"] = true
		main.player.pause()
	if not bool(_talk["released"]) and not bool(_talk["listening"]) and now - int(_talk["start"]) >= TALK_TAP_MSEC:
		_talk["listening"] = true
		_listening_on()
	if _talk.has("asked") and now - int(_talk["asked"]) > TALK_ANSWER_MSEC:
		_talk_job = -1
		_talk_end_now()


## Talking (past a tap), in the panel: the listening line; and a reply on show lets go of the session's one slot.
## A reply holds it until it is dismissed or its time is up, so what the viewer says would wait behind it; in the
## panel nothing is dismissed, so speaking again moves on.
func _listening_on() -> void:
	if display_in_use() != "panel" or session == null:
		return
	panel.set_listening(true)
	var cur: Dictionary = session.scheduler.current()
	if str(cur.get("kind", "")) == "reply":
		session.dismiss(str(cur["id"]))


func _talk_end_now() -> void:
	if panel != null:
		panel.set_listening(false)
	if not _talk.is_empty() and bool(_talk["paused"]) and bool(_talk["was_playing"]) and main.player.has_source():
		main.player.play()
	if not _talk.is_empty() and not bool(_talk["released"]) and bool(_talk["recording"]) and _recorder() != null:
		_recorder().call("end")
	_talk = {}


func _exit_tree() -> void:
	# Never waits on a model: the session's log is written, the wrap-up waits for the next start's catch-up.
	if session != null:
		session.stop()
		session = null


# --- Commands (docs/dev/assistant-coverage/room-system.md, "Companion") --------------------------------------------

func status_info() -> Dictionary:
	var js := {}
	for j: String in Jobs.JOBS:
		var job: Dictionary = jobs.job(j)
		job["why_not"] = jobs.why_not(j)
		job["available"] = Jobs.implemented(str(job["provider"]), j)
		js[j] = job
	var keys := {}
	for p: String in Jobs.PROVIDERS:
		keys[p] = Keys.has_key(p)
	# The panel's count only, never its items' text (what the viewer said, lookups: as the notes).
	return {"enabled": enabled, "chattiness": chattiness, "status": status, "running": session != null,
		"whole_programme": bool(setting("whole_programme")), "whole_programme_pending": whole_programme_pending(),
		"display": display(), "display_in_use": display_in_use(), "panel_items": panel.items.size() if panel != null
		else 0, "jobs": js, "keys_set": keys, "credit": {"anthropic": credit("anthropic"), "openai": credit("openai")},
		"usage": usage() if enabled else {}}


## Every notes file, without the notes' text (it can be personal; it never leaves the headset by a command).
func notes_overview() -> Array:
	var out: Array = []
	for f: Dictionary in memory_store().list_files():
		var notes: Array = []
		for n: Dictionary in f.get("notes", []):
			notes.append({"id": n["id"], "length": str(n.get("text", "")).length()})
		out.append({"kind": f["kind"], "key": f["key"], "title": f.get("title", ""), "notes": notes,
			"viewings": int(f.get("viewings", 0))})
	return out


func _register_commands() -> void:
	var R := DevCommands
	var job_params: Array = []
	for j: String in Jobs.JOBS:
		job_params.append({"name": j + "_provider", "type": "string", "enum": Jobs.PROVIDERS,
			"description": "Which model provider the %s job uses (its API key comes with it)." % j})
		job_params.append({"name": j + "_model", "type": "string",
			"description": "The %s job's model: one of companion_status's lists, or empty for the provider's default."
					% j})
		job_params.append({"name": j + "_effort", "type": "string",
			"description": "The %s job's thinking level, one the provider offers (low first)." % j})
	R.register("companion_status", func(_a: Dictionary, _c: DevCommands.Call) -> Variant:
		var s := status_info()
		var lists := {}
		for p: String in Jobs.PROVIDERS:
			lists[p] = {"models": Jobs.models(p, "companion"), "efforts": Jobs.efforts(p, "companion"),
				"lookup_models": Jobs.models(p, "lookup"), "lookup_efforts": Jobs.efforts(p, "lookup")}
		s["choices"] = lists
		return s, {
		"description": "The watch-along companion: on or off, its chattiness, where it shows (display: panel or "
				+ "toasts; display_in_use: panel, toasts, hidden or off) and how many items the panel holds (never "
				+ "their text), each job's provider, model and thinking level, whether a key is set per provider "
				+ "(never the key), and this month's use per provider. whole_programme: it is given the whole script "
				+ "first; whole_programme_pending: that setting was changed during this programme and applies from "
				+ "the next.",
		"returns": "{enabled, chattiness, status, running, whole_programme, whole_programme_pending, display, "
				+ "display_in_use, panel_items, jobs, keys_set, credit, usage, choices}",
		"assistant": "read"})
	R.register("companion_settings", _cmd_settings, {
		"description": "Changes the companion's settings: on or off, chattiness, where it shows (the panel or toasts; "
				+ "the panel shown again after a Hide), each job's provider, model and thinking level, and the monthly "
				+ "credit per provider. Model and whole_programme changes apply from the next programme.",
		"params": [{"name": "enabled", "type": "bool", "description": "The companion on (true) or off (false)."},
				{"name": "chattiness", "type": "string", "enum": CHATTINESS,
				"description": "quiet (only when spoken to), talkative or chatty."},
				{"name": "whole_programme", "type": "bool",
				"description": "true gives the model the whole script first (it knows what is coming, as a viewer "
						+ "who knows the programme does; uses more credit); false: only the subtitles a little "
						+ "ahead. Applies from the next programme."},
				{"name": "display", "type": "string", "enum": DISPLAYS,
				"description": "panel (a chat panel beside the screen, the default) or toasts (one note at a time)."},
				{"name": "panel_shown", "type": "bool",
				"description": "true shows the panel again after the viewer's Hide; false hides it until the next "
						+ "programme (as its Hide)."}] + job_params + [
				{"name": "credit_anthropic", "type": "float",
				"description": "Monthly credit in dollars for Anthropic, for the usage totals; 0 shows none."},
				{"name": "credit_openai", "type": "float",
				"description": "Monthly credit in dollars for OpenAI, for the usage totals; 0 shows none."}],
		"level": "change", "returns": "companion_status", "assistant": "settings"})
	R.register("companion_key_clear", func(a: Dictionary, ctx: DevCommands.Call) -> Variant:
		if not str(a["provider"]) in Jobs.PROVIDERS:
			return ctx.fail("provider must be one of %s" % [Jobs.PROVIDERS])
		Keys.clear(str(a["provider"]))
		ctx.summary = "companion: %s key cleared" % a["provider"]
		changed.emit()
		return {"provider": a["provider"], "set": Keys.has_key(str(a["provider"]))}, {
		"description": "Removes the companion's API key for a provider from the headset (as the settings' Clear). "
				+ "A key can only be set from the PC companion app; this never takes or returns one.",
		"params": [{"name": "provider", "type": "string", "required": true, "enum": Jobs.PROVIDERS,
				"description": "anthropic or openai."}],
		"level": "change", "returns": "{provider, set}", "assistant": "settings", "destructive": true})
	R.register("companion_notes", func(_a: Dictionary, _c: DevCommands.Call) -> Variant:
		return {"files": notes_overview()}, {
		"description": "The companion's notes files: the viewer file, each show's file, each episode record, with "
				+ "each note's id and length. Never the notes' text: it can be personal and stays on the headset.",
		"returns": "{files: [{kind, key, title, notes: [{id, length}], viewings}]}", "assistant": "read"})
	R.register("companion_note_delete", func(a: Dictionary, ctx: DevCommands.Call) -> Variant:
		var kind := str(a["kind"])
		var key := str(a["show"]) if kind == "show" else ""
		var mem := memory_store()
		var before: Variant = mem.load_doc(kind, key)
		if not mem.delete_note(kind, key, str(a["id"])):
			return ctx.fail("no note %s in that file (companion_notes lists them)" % a["id"])
		ctx.summary = "companion: note %s deleted" % a["id"]
		ctx.undo = func() -> void:
			mem.save_doc(kind, key, before)
			changed.emit()
		changed.emit()
		return {"deleted": a["id"]}, {
		"description": "Deletes one of the companion's notes (as the settings' Delete beside it).",
		"params": [{"name": "kind", "type": "string", "required": true, "enum": ["viewer", "show"],
				"description": "viewer (the viewer file) or show (a show's file)."},
				{"name": "show", "type": "string", "default": "",
				"description": "The show (its key in companion_notes), for kind show."},
				{"name": "id", "type": "string", "required": true, "description": "The note's id, e.g. m004."}],
		"level": "change", "returns": "{deleted}", "assistant": "settings", "destructive": true})
	R.register("companion_notes_file_delete", func(a: Dictionary, ctx: DevCommands.Call) -> Variant:
		if not str(a["kind"]) in ["viewer", "show", "episode", "broken"]:
			return ctx.fail("kind must be viewer, show, episode or broken")
		if not memory_store().delete_file(str(a["kind"]), str(a["file"])):
			return ctx.fail("no such file (companion_notes lists them)")
		ctx.summary = "companion: a notes file deleted"
		changed.emit()
		return {"deleted": true}, {
		"description": "Deletes one of the companion's notes files with its backups (as the settings' Delete file).",
		"params": [{"name": "kind", "type": "string", "required": true, "enum": ["viewer", "show", "episode", "broken"],
				"description": "The file's kind, as companion_notes gives it."},
				{"name": "file", "type": "string", "default": "",
				"description": "The file (its key in companion_notes)."}],
		"level": "change", "returns": "{deleted}", "assistant": "settings", "destructive": true})
	R.register("companion_notes_delete_everything", func(a: Dictionary, ctx: DevCommands.Call) -> Variant:
		if not bool(a["confirm"]):
			return ctx.fail("confirm must be true: this deletes every note and session log")
		memory_store().delete_everything()
		ctx.summary = "companion: every note deleted"
		changed.emit()
		return {"deleted": true}, {
		"description": "Deletes all the companion's memory: every note, every episode record and every session log "
				+ "(as the settings' Delete everything). The usage ledger stays.",
		"params": [{"name": "confirm", "type": "bool", "required": true, "description": "Must be true."}],
		"level": "change", "returns": "{deleted}", "assistant": "settings", "destructive": true})
	R.register("companion_feedback", func(a: Dictionary, ctx: DevCommands.Call) -> Variant:
		var kind := str(a["kind"])
		if display_in_use() == "panel" and not (toast != null and toast.is_showing()):
			# The panel: the newest remark (it keeps everything, so there is nothing to dismiss).
			if kind == "dismiss":
				return ctx.fail("the companion's panel keeps everything: nothing to dismiss")
			var rec: Dictionary = panel.newest("remark")
			if rec.is_empty():
				return ctx.fail("no remark in the companion's panel")
			panel.press(str(rec["id"]), kind)
			ctx.summary = "companion: %s" % kind
			return {"kind": kind}
		if toast == null or not toast.is_showing():
			return ctx.fail("no companion toast is showing")
		if kind != "dismiss" and str(toast.current.get("kind", "")) != "remark":
			return ctx.fail("good and shush are for a remark; the toast showing is a %s" % toast.current.get("kind"))
		toast.press(kind)
		ctx.summary = "companion: %s" % kind
		return {"kind": kind}, {
		"description": "The companion's Good one or Shush: on the remark on the toast, or the newest remark in the "
				+ "panel; or the toast's Dismiss (the panel has none).",
		"params": [{"name": "kind", "type": "string", "required": true, "enum": ["good", "shush", "dismiss"],
				"description": "good (Good one), shush (it backs off for a while) or dismiss (a toast only)."}],
		"level": "control", "returns": "{kind}", "assistant": "control"})


func _cmd_settings(a: Dictionary, ctx: DevCommands.Call) -> Variant:
	var given := {}
	for k: String in DEFAULTS:
		if a.has(k) and a[k] != null:
			given[k] = a[k]
	var shown: Variant = a.get("panel_shown")
	if given.is_empty() and shown == null:
		return ctx.fail("nothing to change")
	if given.has("display") and not str(given["display"]) in DISPLAYS:
		return ctx.fail("display must be one of %s" % [DISPLAYS])
	for k: String in given:
		if k.ends_with("_provider") and not str(given[k]) in Jobs.PROVIDERS:
			return ctx.fail("%s must be one of %s" % [k, Jobs.PROVIDERS])
	for j: String in Jobs.JOBS:
		var p := str(given.get(j + "_provider", jobs.job(j)["provider"]))
		if given.has(j + "_model") and str(given[j + "_model"]) != "":
			var ids: Array = Jobs.models(p, j).map(func(m: Dictionary) -> String: return str(m["id"]))
			if not str(given[j + "_model"]) in ids:
				return ctx.fail("%s: %s offers %s" % [j + "_model", p, ids])
		if given.has(j + "_effort") and not str(given[j + "_effort"]) in Jobs.efforts(p, j):
			return ctx.fail("%s: %s offers %s" % [j + "_effort", p, Jobs.efforts(p, j)])
	for k: String in ["credit_anthropic", "credit_openai"]:
		if given.has(k):
			given[k] = clampf(float(given[k]), 0.0, 100000.0)
	var old := {}
	for k: String in given:
		old[k] = setting(k)
	var was_hidden := panel_hidden
	for k: String in given:
		set_setting(k, given[k])
	if shown != null:
		panel_hidden = not bool(shown)
		changed.emit()
	var names: Array = given.keys() + (["panel_shown"] if shown != null else [])
	ctx.summary = "companion: %s" % ", ".join(names)
	ctx.undo = func() -> void:
		for k: String in old:
			set_setting(k, old[k])
		panel_hidden = was_hidden
		changed.emit()
	return status_info()
