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
## The preparation pass (docs/companion-prepare.md; [companion] prepare, off by default): with it on, the film is held
## when it opens while a model listens to it (or the cached script is found); gate {state, stage, fraction, lump,
## lumps, prepared, why}, gate_text(), gate_start(), gate_skip(); the play button while getting ready is Skip, while
## ready Start; session_prepared; script_store(); prepare_wanted(). Off, none of it runs.
## The prepared script beside the video ([companion] script_sidecars, default true; companion_script_store.gd): a
## complete script is also written next to a local video ("<name>.companion.json") and a fitting one found there is
## used (and copied into the store) before anything is prepared; nothing is written or read on a share.
##
## After the programme (docs/companion.md, "After the programme"; [companion] after_programme, default true): the
## session says when the programme is over (companion_session.gd: the player's end or the credits, once the last line
## was heard); the <watch_next> text is built off the main thread (companion_watch_next.gd; the library's titles only
## with [companion] share_library_titles, default true) and handed to it for the closing piece. The session stays open
## while the same file is loaded (ended, or paused at the end) for talk afterwards, and closes when another file opens,
## the file is closed, the companion is switched off, or after AFTER_MINUTES without the viewer speaking; the
## wrap-up then runs as ever. play_next (gated in the session): main.next_file() after PLAY_NEXT_DELAY_MS, the
## "next" command's own action.
##
##   enabled, set_enabled(on), chattiness, set_chattiness(c), setting(key) / set_setting(key, value) ([companion])
##   whole_programme_pending() -> bool, fill_prompt(template, parts, info, whole) and
##       whole_programme_text(intro, subs) (static)
##   session (the running one or null), status: "off" | "idle" | "starting" | "preparing" | "ready_to_start" |
##       "running" | "no_subtitles" | "no_key" | "unavailable" | "refused" | "stopped"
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
## sessions_dir, scripts_dir, tmp_dir, after_limit_ms, play_next_delay_ms.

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
## prepare: the preparation pass before a programme (docs/companion-prepare.md); off by default until the owner has
## read its prompt (2026-11-28). ask_before_start: when ready, wait for Start (off: the film starts by itself).
const DEFAULTS := {"enabled": false, "chattiness": "talkative", "display": "panel", "whole_programme": false,
	"strict_silence": false, "seen_only": false,
	"companion_provider": "anthropic", "companion_model": "", "companion_effort": "low",
	"notes_provider": "anthropic", "notes_model": "", "notes_effort": "low",
	"lookup_provider": "openai", "lookup_model": "", "lookup_effort": "low",
	"prepare": false, "prepare_provider": "google", "prepare_model": "", "prepare_effort": "high",
	"ask_before_start": true, "script_sidecars": true, "after_programme": true, "share_library_titles": true,
	"credit_anthropic": 0.0, "credit_openai": 0.0, "credit_google": 0.0}
## The [companion] settings that are on or off.
const BOOL_SETTINGS: Array[String] = ["whole_programme", "strict_silence", "seen_only", "prepare", "ask_before_start", "script_sidecars",
	"after_programme", "share_library_titles"]
## After the programme, the session closes after this long without the viewer speaking.
const AFTER_MINUTES := 20
## play_next: the film opens this long after the confirming reply, so it can be read first.
const PLAY_NEXT_DELAY_MS := 4000
const WatchNext := preload("res://scripts/companion/companion_watch_next.gd")
## The ledger's provider names (provider_name()) -> the key store's.
const LEDGER_PROVIDER := {"claude": "anthropic", "anthropic": "anthropic", "openai": "openai", "google": "google"}
const Store := preload("res://scripts/companion/companion_script_store.gd")
const Prepare := preload("res://scripts/companion/companion_prepare.gd")
## The getting-ready stages in plain words (the panel's line and the toasts).
const STAGE_WORDS := {"reading": "reading the subtitles", "extracting": "taking the sound from the film", # i18n
	"uploading": "sending the sound", "listening": "listening to the programme", # i18n
	"checking": "checking the script"} # i18n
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
var cinema_quiet := false
var jobs: Jobs
## Tests.
var position_source: Callable
var recorder: Object = null
var memory_root := Memory.DEFAULT_ROOT
var sessions_dir := Memory.DEFAULT_SESSIONS
var ledger_dir := Ledger.DIR
var scripts_dir := Store.DIR
var tmp_dir := Prepare.TMP_DIR
var after_limit_ms := AFTER_MINUTES * 60 * 1000
var play_next_delay_ms := PLAY_NEXT_DELAY_MS
## The file being prepared (its sidecar is written when the script is complete).
var _prep_path := ""
## The getting-ready gate before a programme (docs/companion-prepare.md): {} when none, else {state: "preparing" |
## "ready", stage, fraction, lump, lumps, prepared (the script is in), why (a failure's line, or "")}.
var gate := {}
## The running session was given a prepared script.
var session_prepared := false
var _prep: Object = null
## Preparers replaced while a cancelled pass of theirs still ran (polled until done).
var _prep_retired: Array = []
var _prep_id := -1
var _prep_lumps := {}
var _prep_meta := {}
var _prep_key := ""
var _prep_script := {}
## Our own pause and play of the held film (not the viewer's): playing_changed from them is ignored.
var _own_play := false
var _toast_stage := ""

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
var dismissed_path := ""
var _cost_path := ""
var _cost_session := ""
var _programme_cost := 0.0
var _unpriced := false
var _caught_up := false
var _notes: Object = null
var _notes_key := ""
var _notes_calls := {}
var _lookup: Object = null
var _lookup_key := ""
var _lookups := {}
var _sources := {}
var _talk := {}
## The gate's shown progress (see _gate_shown_fraction()).
const GATE_CREEP_SECONDS := 150.0
var _gate_key := ""
var _gate_since := 0
var _gate_shown := 0.0
var _gate_floor := 0.0
var _gate_drawn := 0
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
		main.player.ended.connect(_on_player_ended)
		main.player.seeked.connect(func(s: float) -> void:
			if session != null:
				if session.planner.seen_only:
					if panel != null:
						panel.clear()
					if toast != null:
						toast.clear_now()
				session.seek(s))
		main.player.playing_changed.connect(_on_playing_changed)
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
	if key in BOOL_SETTINGS:
		value = bool(value)
	main.settings.set_value("companion", key, null if value == DEFAULTS[key] else value)
	if key == "strict_silence" and session != null:
		session.scheduler.strict = value
	if key == "seen_only" and enabled and main.current_path != "" and dismissed_path == "":
		if value:
			_cancel_notes_calls()
		gate_skip()
		_on_file_opened(main.current_path)
	if key.begins_with("notes_"):
		_notes = null
	if key.begins_with("lookup_"):
		_lookup = null
	if key == "prepare" and not bool(value) and not gate.is_empty():
		# Off is off: a preparation under way stops, and the film starts on the plain subtitles.
		gate_skip()
	changed.emit()


func temporary() -> bool:
	return main != null and main.settings.get("privacy") in ["private", "guest"]


func set_enabled(on: bool) -> void:
	if on and temporary():
		changed.emit()
		return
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
		# A film held while the companion got ready starts as it would have without it.
		gate_skip()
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
	return session != null and not bool(setting("seen_only")) and bool(setting("whole_programme")) != _session_whole


func credit(provider: String) -> float:
	return float(setting("credit_" + provider)) if DEFAULTS.has("credit_" + provider) else 0.0


# --- The stores (made on first use, never while off) --------------------------------------------------------------

func memory_store() -> Memory:
	if _memory == null:
		# The scripts folder as the store's (the same place unless a test moves it).
		_memory = Memory.new(memory_root, sessions_dir, scripts_dir)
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

func dismiss_programme() -> void:
	if main.current_path == "":
		return
	dismissed_path = main.current_path
	gate_skip()
	_finish()
	if panel != null:
		panel.clear()
		panel.active = false
		panel.visible = false
	if toast != null:
		toast.clear_now()
	status = "stopped"
	changed.emit()


func _add_cost(record: Dictionary) -> void:
	_programme_cost += float(record.get("cost", 0.0))
	_unpriced = _unpriced or not bool(record.get("priced", true))


func programme_estimate() -> Dictionary:
	var current: Dictionary = session.estimate() if session != null else {}
	return {"cost": _programme_cost + float(current.get("cost", 0.0)),
			"partial": _unpriced or bool(current.get("partial", false))}


func _on_file_opened(path: String) -> void:
	_finish()
	if toast != null:
		toast.clear_now()
	if path != _cost_path:
		_cost_path = path
		_programme_cost = 0.0
		_unpriced = false
		_cost_session = ""
	if dismissed_path != "" and path != dismissed_path:
		dismissed_path = ""
	# A new programme: a new list, and the panel back after a Hide.
	if panel != null:
		panel.clear()
	panel_hidden = false
	if not enabled or path == "" or path == dismissed_path or path.begins_with("stub://") or path.begins_with("lab://") \
			or path.begins_with("pcwindow://"):
		return
	var src: Object = main.player.source
	if src != null and src.has_method("get_kind") and str(src.get_kind()) == "window":
		return
	_open_id += 1
	_start(path, _open_id)


# --- The getting-ready gate (docs/companion-prepare.md) -------------------------------------------------------------

## The preparation pass runs for this programme: the companion and its prepare setting on. Off, nothing below runs.
func prepare_wanted() -> bool:
	return enabled and not bool(setting("seen_only")) and bool(setting("prepare"))


func script_store() -> Store:
	return Store.new(scripts_dir)


## Holds the film (paused where it opened: its start or its resume position) while the companion gets ready.
func _hold() -> void:
	gate = {"state": "preparing", "stage": "reading", "fraction": 0.0, "lump": 0, "lumps": 0, "prepared": false,
		"why": ""}
	_toast_stage = ""
	_own_play = true
	main.player.pause()
	_own_play = false
	status = "preparing"
	_show_gate()
	changed.emit()


## The gate's line in plain words.
func gate_text() -> String:
	if gate.is_empty():
		return ""
	if str(gate["state"]) == "ready":
		var head := str(gate.get("why", ""))
		var ready := tr("Ready: press Start, or play.") if bool(setting("ask_before_start")) else tr("Ready.")
		return (head + " " + ready).strip_edges() if head != "" else ready
	var words := tr(str(STAGE_WORDS.get(str(gate["stage"]), STAGE_WORDS["reading"])))
	if int(gate.get("lumps", 0)) > 1:
		words += " " + tr("(part %d of %d)") % [int(gate["lump"]), int(gate["lumps"])]
	if str(gate["stage"]) == "reading":
		return tr("Getting ready: %s") % words
	return tr("Getting ready: %s, %d %%") % [words, roundi(_gate_shown_fraction() * 100.0)]


## The fraction to show: the pass's own, and while the model listens (one long call with no news of its own) a slow
## creep towards the end of that stage, so the line is seen to be alive (the viewer, 2026-11-28: "stuck on 35 %").
## Never goes back.
func _gate_shown_fraction() -> float:
	var f := float(gate.get("fraction", 0.0))
	var key := "%s|%s|%s" % [gate.get("stage", ""), gate.get("lump", 0), snappedf(f, 0.001)]
	var now := Time.get_ticks_msec()
	if key != _gate_key:
		_gate_key = key
		_gate_since = now
	if str(gate.get("stage", "")) == "listening":
		var room := 0.5 / maxf(float(gate.get("lumps", 1)), 1.0)
		f += room * (1.0 - exp(-float(now - _gate_since) / (GATE_CREEP_SECONDS * 1000.0)))
	_gate_shown = maxf(_gate_shown, f) if f >= _gate_floor else f
	_gate_floor = _gate_shown
	return _gate_shown


## While the model listens, the line is drawn again each second for the creep.
func _gate_tick() -> void:
	if gate.is_empty() or str(gate.get("state", "")) == "ready" or str(gate.get("stage", "")) != "listening":
		if gate.is_empty():
			_gate_shown = 0.0
			_gate_floor = 0.0
			_gate_key = ""
		return
	var now := Time.get_ticks_msec()
	if now - _gate_drawn >= 1000 and display() == "panel":
		_gate_drawn = now
		_show_gate()


## The gate on the panel (Start and Skip), else as toasts at each new stage and when ready.
func _show_gate() -> void:
	var text := gate_text()
	if display() == "panel":
		_ensure_panel()
		panel.set_gate(text, [] if gate.is_empty() else (["start"] if str(gate["state"]) == "ready" else ["skip"]))
		if not panel_hidden and panel.can_show():
			return
	if gate.is_empty():
		return
	var key := "%s|%s|%s" % [gate["state"], gate["stage"], gate.get("lump", 0)]
	if key != _toast_stage:
		_toast_stage = key
		_ensure_toast().show_toast({"id": "gate%d" % Time.get_ticks_msec(), "kind": "notice", "text": text,
			"seconds": NOTICE_SECONDS})


## Start (the panel's button, the command, or play while ready): the film plays.
func gate_start() -> void:
	if gate.is_empty():
		return
	if str(gate["state"]) != "ready":
		gate_skip()
		return
	_end_gate(true)


## Skip: the film starts at once on the plain subtitles; the preparation stops and is not run in the background.
func gate_skip() -> void:
	if gate.is_empty():
		return
	if _prep != null and _prep_id >= 0:
		_prep.cancel(_prep_id)
	_prep_id = -1
	_prep_script = {}
	gate["prepared"] = false
	gate["state"] = "ready"
	gate["skipped"] = true
	_end_gate(true)


func _end_gate(play: bool) -> void:
	var was := gate
	gate = {}
	_show_gate()
	if play and main != null and main.player.has_source() and not main.player.is_playing():
		_own_play = true
		main.player.play()
		_own_play = false
	if status in ["preparing", "ready_to_start"]:
		status = "starting" if session == null else "running"
	if not was.is_empty():
		changed.emit()


func _on_playing_changed(playing: bool) -> void:
	if _own_play or gate.is_empty() or not playing:
		return
	# The viewer pressed play: while ready it is Start; while still getting ready it is Skip.
	if str(gate["state"]) == "ready":
		_end_gate(false)
	else:
		gate_skip()


## The preparation's progress, from its signals.
func _on_prep_progress(id: int, stage: String, fraction: float) -> void:
	if id != _prep_id or gate.is_empty():
		return
	var info: Dictionary = _prep.progress_info(id) if _prep != null else {}
	gate["stage"] = stage
	gate["fraction"] = fraction
	gate["lump"] = int(info.get("lump", 1))
	gate["lumps"] = int(info.get("lumps", 1))
	_show_gate()
	changed.emit()


func _on_prep_lump(id: int, lump: Dictionary) -> void:
	if id != _prep_id:
		return
	_prep_lumps[int(lump["index"])] = lump
	# Cached as each lump finishes, so an interrupted preparation resumes (store.done_lumps).
	var lines: Array = _prep_meta.get("lines", [])
	var partial := Prepare.assemble(lines, _prep_meta.get("lumps", []), _prep_lumps, _prep_meta.get("info", {}))
	script_store().save(_prep_key, partial, _prep_meta.get("store_meta", {}), _prep_lumps)


func _on_prep_called(id: int, call: Dictionary) -> void:
	if id != _prep_id and _prep_id >= 0:
		return
	var u: Dictionary = call.get("usage", {})
	var record := ledger().append({"session": "", "programme": str(_prep_meta.get("store_meta", {}).get("show_title", "")),
		"provider": "google", "model": str(call.get("model", "")), "effort": str(call.get("effort", "")),
		"call_type": "prepare", "input": int(u.get("input", 0)), "cache_read": int(u.get("cache_read", 0)),
		"output": int(u.get("output", 0)), "audio": int(u.get("audio", 0)), "thinking": int(u.get("thinking", 0)),
		"latency_ms": -1, "total_ms": int(call.get("total_ms", 0)), "ok": bool(call.get("ok", false)),
		"error": str(call.get("error", ""))})
	if _prep_path == _cost_path and id == _prep_id:
		_add_cost(record)


func _on_prep_finished(id: int, result: Dictionary) -> void:
	if id != _prep_id:
		return
	_prep_id = -1
	var script: Dictionary = result.get("script", {})
	if not script.is_empty() and not (script.get("lumps", []) as Array).is_empty():
		script_store().save(_prep_key, script, _prep_meta.get("store_meta", {}),
				{} if bool(script.get("complete", false)) else _prep_lumps)
		if bool(script.get("complete", false)):
			_write_sidecar(_prep_path, _prep_key)
	if gate.is_empty():
		return
	if bool(result.get("ok", false)):
		_prep_script = script
		gate["prepared"] = true
		var blocked := (script.get("lumps", []) as Array).filter(func(l: Dictionary) -> bool:
			return str(l.get("status", "")) == "blocked").size()
		if blocked > 0:
			gate["why"] = tr("Part of the programme was refused by the provider: those lines are as the subtitles have "
					+ "them.")
	else:
		_prep_script = {}
		gate["why"] = _failure_line(str(result.get("error", "")))
		print("Companion: preparation not done: %s %s" % [result.get("error", ""), result.get("message", "")])
	_ready_gate()


func _failure_line(error: String) -> String:
	match error:
		"auth":
			return tr("Getting ready failed: the Google Gemini API key was refused. Using the plain subtitles.")
		"credits":
			return tr("Getting ready failed: the Google account has no credit left. Using the plain subtitles.")
		"network", "busy":
			return tr("Getting ready failed: Google could not be reached. Using the plain subtitles.")
		"no_audio":
			return tr("Getting ready failed: the sound could not be taken from this file. Using the plain subtitles.")
		"nothing_prepared":
			return tr("Getting ready failed: the provider refused this programme. Using the plain subtitles.")
	return tr("Getting ready failed. Using the plain subtitles.")


## Prepared (or not): ready. Asked first: Start waits; else the film starts by itself.
func _ready_gate() -> void:
	if gate.is_empty():
		return
	gate["state"] = "ready"
	if bool(setting("ask_before_start")):
		status = "ready_to_start"
		_show_gate()
		changed.emit()
	else:
		if str(gate.get("why", "")) != "":
			notice(str(gate["why"]))
		_end_gate(true)


## The lines for the preparation: [{n, start, end, text, colour}] from the cues (the colour label as a hint).
static func prepare_lines(subs: Subtitles) -> Array:
	var out: Array = []
	for i in subs.cues.size():
		var c: Dictionary = subs.cues[i]
		var colour := ""
		if not subs.labels.is_empty():
			var segs: Array = c.get("segs", [{"colour": ""}])
			var names := PackedStringArray()
			for s: Dictionary in segs:
				var label := str(subs.labels.get(s["colour"], "white"))
				if not names.has(label):
					names.append(label)
			colour = ", ".join(names)
		out.append({"n": i + 1, "start": float(c["start"]), "end": float(c["end"]), "text": str(c["text"]),
			"colour": colour})
	return out


## The audio track the viewer is listening to, as a position among the file's audio tracks (ffmpeg's 0:a:N).
func _audio_track_position() -> int:
	var src: Object = main.player.source
	if src == null or not src.has_method("get_audio_tracks") or not src.has_method("get_audio_track"):
		return 0
	var tracks: Array = src.get_audio_tracks()
	var cur := int(src.get_audio_track())
	for i in tracks.size():
		if int((tracks[i] as Dictionary).get("index", i)) == cur:
			return i
	return clampi(cur, 0, maxi(tracks.size() - 1, 0))


## The cached script when there is one (this file's, or a re-encode's of the same episode: instant), else the
## preparation pass, resumed from this file's cached lumps when an earlier one was interrupted. -> the script or {}.
func _prepare_or_cached(path: String, id: int, subs: Subtitles, info: Dictionary, found: Dictionary,
		own: Dictionary) -> Dictionary:
	var key := str(info["episode_key"])
	var meta := {"show_key": str(info.get("show_key", "")), "show_title": str(info.get("show_title", "")),
		"title": str(info.get("title", "")), "series": int(info.get("series", -1)),
		"episode": int(info.get("episode", -1)), "source": path}
	var cached: Dictionary = found.get("script", {})
	if not cached.is_empty() and bool(cached.get("complete", false)):
		if bool(found.get("reencode", false)) or bool(found.get("sidecar", false)) \
				or (Store.sidecar_path(path) != "" and str(cached.get("source", "")) != path):
			# Kept under this file's key too (a re-encode's, or the one beside the video): found at once next time;
			# and the store's copy knows its video, so that deleting it removes the sidecar too.
			script_store().save(key, cached, meta)
		_write_sidecar(path, key)
		_prep_script = cached
		gate["prepared"] = true
		_ready_gate()
		return cached
	var why := jobs.why_not("prepare")
	if why != "":
		_prep_script = {}
		gate["why"] = tr("Getting ready needs a Google Gemini API key: set one in the PC companion app, in its \"API "
				+ "keys\" group. Using the plain subtitles.") if why == "no_key" else tr("Getting ready can't use this "
				+ "provider in this version of the app. Using the plain subtitles.")
		_ready_gate()
		return {}
	var p: Object = jobs.provider_for("prepare")
	if p == null or not p.has_method("prepare"):
		_prep_script = {}
		gate["why"] = _failure_line("")
		_ready_gate()
		return {}
	if p != _prep:
		# A cancelled pass's worker may still be running: its object is kept and polled until it is done.
		if _prep != null and _prep.has_method("busy") and bool(_prep.busy()):
			_prep_retired.append(_prep)
		_prep = p
		_prep.progress.connect(_on_prep_progress)
		_prep.lump_done.connect(_on_prep_lump)
		_prep.called.connect(_on_prep_called)
		_prep.finished.connect(_on_prep_finished)
	var lines := prepare_lines(subs)
	var duration := float(main.player.get_duration()) if main.player.has_source() else 0.0
	var lumps: Array = []
	var done := {}
	if not own.is_empty() and not bool(own.get("complete", false)) and Store.matches(own, subs.cues):
		done = script_store().done_lumps(own)
		for row: Dictionary in own.get("lumps", []):
			lumps.append({"index": int(row["index"]), "from": float(row["from"]), "to": float(row["to"]),
				"first": int(row["first"]), "last": int(row["last"])})
	if lumps.is_empty():
		lumps = Prepare.plan_lumps(lines, duration)
		done = {}
	var job: Dictionary = jobs.job("prepare")
	var models: Array = _prep.models()
	var model_id := str(job["model"]) if str(job["model"]) != "" or models.is_empty() else str(models[0]["id"])
	_prep_key = key
	_prep_path = path
	_prep_lumps = done.duplicate()
	_prep_meta = {"lines": lines, "lumps": lumps, "store_meta": meta,
		"info": {"model": model_id, "effort": job["effort"], "provider": str(_prep.provider_name())}}
	_prep_id = _prep.prepare({"lines": lines, "media_path": path, "audio_track": _audio_track_position(),
		"duration": duration, "programme": str(info.get("programme", "")), "english": "British",
		"model": model_id, "effort": job["effort"], "done_lumps": done, "lumps": lumps})
	print("Companion: preparing (%d lines, %d lumps, %d cached)" % [ lines.size(), lumps.size(),
			done.size()])
	return await _await_gate(id)


## The store's complete script for `key` written beside the local video ([companion] script_sidecars), when nothing is
## there yet: a file already there (ours or not, fitting or not) is left alone. A share, or a folder that cannot be
## written to: nothing, and nothing said (the store's copy serves).
func _write_sidecar(path: String, key: String) -> void:
	if not bool(setting("script_sidecars")) or Store.sidecar_path(path) == "" \
			or FileAccess.file_exists(Store.sidecar_path(path)):
		return
	var file := script_store().read(key)
	if not file.is_empty() and bool(file.get("complete", false)) and Store.write_sidecar(path, file):
		print("Companion: the prepared script is saved beside the video")


## Waits while the gate is getting ready (or until another file opens). -> the prepared script, or {}.
func _await_gate(id: int) -> Dictionary:
	while not gate.is_empty() and str(gate["state"]) == "preparing" and id == _open_id:
		await get_tree().process_frame
	return _prep_script if id == _open_id else {}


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
	var preparing := prepare_wanted()
	var seen := bool(setting("seen_only"))
	if preparing:
		_hold()
	await _wait_for_subtitle_files(path, id)
	if id != _open_id:
		return
	var idx: Dictionary = await Director.index(main)
	if id != _open_id:
		return
	var subs := Subtitles.new()
	subs.parse(lines_to_srt(idx.get("lines", [])))
	if subs.cues.is_empty():
		# Nothing to prepare without subtitles: the film starts as it always did.
		if not gate.is_empty():
			_end_gate(true)
		status = "no_subtitles"
		notice(tr("The companion needs subtitles it can read: none found for this file"))
		changed.emit()
		return
	var job: Dictionary = jobs.job("companion")
	var mem := memory_store()
	var led := ledger()
	var store := script_store()
	var month := Ledger.month_of(Time.get_unix_time_from_system())
	var cue_texts: Array = subs.cues.map(func(c: Dictionary) -> Dictionary: return {"text": c["text"]})
	var r: Dictionary = await WorkerTask.run(get_tree(), func() -> Variant:
		var info := Programme.describe(path)
		info["episode_key"] = Memory.episode_key(path)
		var parts := {} if seen else mem.prompt_parts(str(info["show_key"]), str(info["episode_key"]),
				int(info["series"]), int(info["episode"]))
		var spent := 0.0
		for rec: Dictionary in led.read_month(month):
			if str(LEDGER_PROVIDER.get(str(rec.get("provider", "")), "")) == str(job["provider"]):
				spent += float(rec.get("cost", 0.0))
		var found := {}
		var own := {}
		if preparing:
			found = store.find(str(info["episode_key"]), info, cue_texts)
			own = store.read(str(info["episode_key"]))
			if found.is_empty() or not bool((found["script"] as Dictionary).get("complete", false)):
				# The script beside the video (a reinstall, a reset, another headset): used when it fits this file.
				var side := Store.read_sidecar(path)
				if Store.sidecar_fits(side, str(info["episode_key"]), cue_texts):
					found = {"script": side, "key": str(info["episode_key"]), "reencode": false, "sidecar": true}
		return {"info": info, "parts": parts, "spent": spent, "found": found, "own": own})
	if id != _open_id or not (r.get("result") is Dictionary):
		return
	var info: Dictionary = r["result"]["info"]
	var parts: Dictionary = r["result"]["parts"]
	session_prepared = false
	if preparing and not gate.is_empty() and str(gate["state"]) == "preparing":
		var script: Dictionary = await _prepare_or_cached(path, id, subs, info, r["result"]["found"],
				r["result"]["own"])
		if id != _open_id:
			return
		if not script.is_empty() and subs.apply_script(script):
			session_prepared = true
	var provider: Object = jobs.provider_for("companion") if enabled else null
	if provider == null:
		status = "unavailable"
		changed.emit()
		return
	info["duration"] = float(main.player.get_duration()) if main.player.has_source() else 0.0
	_info = info
	_path = path
	mem.set_show(str(info["show_key"]), str(info["show_title"]))
	_session_whole = not seen and bool(setting("whole_programme"))
	var whole := whole_programme_text(_whole_intro(), subs) if _session_whole else WHOLE_PROGRAMME_OFF
	var prompt := fill_prompt(_template(), parts, {} if seen else info, whole)
	if seen:
		prompt += "\nOnly discuss the completed lines supplied so far. Never infer later events, identify the programme, use outside knowledge or request lookups. React to past lines at the current time."
	session = Session.new({
		"provider": provider, "subtitles": subs, "system_text": prompt,
		"settings": {"model": job["model"], "effort": job["effort"], "chattiness": chattiness,
			"english": "British", "credit": credit(str(job["provider"])), "month_spent": r["result"]["spent"],
			"strict_silence": bool(setting("strict_silence")), "seen_only": seen,
			"after_programme": not seen and bool(setting("after_programme"))},
		"ledger": led, "log_dir": sessions_dir,
		"programme_info": {"show_key": info["show_key"], "show_title": info["show_title"], "title": info["title"],
			"episode_key": info["episode_key"], "series": info["series"], "episode": info["episode"],
			"programme": info["programme"], "duration": info["duration"], "whole_programme": _session_whole,
			"prepared_script": session_prepared}})
	_cost_session = session.session_id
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
	session.programme_over.connect(_on_programme_over)
	session.play_next_wanted.connect(_on_play_next)
	status = "running" if gate.is_empty() else ("ready_to_start" if str(gate["state"]) == "ready" else "preparing")
	print("Companion: started (%d cues, %s)" % [ subs.cues.size(), info["known"]])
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
		panel.active = enabled and display() == "panel" and not panel_hidden and (not cinema_quiet or not gate.is_empty()) \
				and (session != null or not panel.items.is_empty() or not gate.is_empty())
	if session != null and str(main.current_path) != _path:
		# A pending network open can change the path before file_opened starts its session.
		_finish()
	if session != null:
		var at: Array = position_source.call() if position_source.is_valid() \
				else [main.player.get_position(), main.player.is_playing()]
		session.tick(float(at[0]), bool(at[1]), main.player.speed)
		if session != null and session.scheduler.blocked:
			if panel != null:
				panel.active = false
				panel.visible = false
			if toast != null and toast.current.get("kind", "") in ["remark", "reply"]:
				toast.clear_now()
		if session != null and bool(session.is_over()) and _talk.is_empty() \
				and int(session.after_idle_ms()) > after_limit_ms:
			# After the programme, AFTER_MINUTES without a word from the viewer: the talk is over.
			_finish()
	if _notes != null and not _notes_calls.is_empty():
		_notes.poll()
	if _lookup != null and not _lookups.is_empty():
		_lookup.poll()
	if _prep != null:
		# Also after a cancel, so that its worker is joined.
		_prep.poll()
	for old: Object in _prep_retired.duplicate():
		old.poll()
		if not bool(old.busy()):
			_prep_retired.erase(old)
	_talk_step()
	_gate_tick()


## Stops the running session (or the one starting) and wraps it up in the background.
func _finish() -> void:
	_open_id += 1
	if _prep != null and _prep_id >= 0:
		_prep.cancel(_prep_id)
	_prep_id = -1
	if not gate.is_empty():
		# Another file, a stop or the switch: the gate goes, and nothing is played here.
		gate = {}
		_show_gate()
	session_prepared = false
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
	var estimate: Dictionary = s.estimate()
	_programme_cost += estimate.cost
	_unpriced = _unpriced or estimate.partial
	status = "stopped" if enabled else "off"
	changed.emit()
	if not s.planner.seen_only and dismissed_path == "":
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
	if _caught_up or not enabled or bool(setting("seen_only")):
		return
	_caught_up = true
	# Temporary audio left by a preparation that never finished (a crash, a quit mid-upload).
	if DirAccess.dir_exists_absolute(tmp_dir) and _prep_id < 0:
		for f in DirAccess.get_files_at(tmp_dir):
			DirAccess.remove_absolute(tmp_dir.path_join(f))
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
		if not enabled or bool(setting("seen_only")):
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
	var record := ledger().append({"session": c["session"], "programme": c["programme"], "provider": p.provider_name(),
		"model": str(result.get("model", c["job"]["model"])), "effort": c["job"]["effort"], "call_type": c["type"],
		"input": int(usage.get("input", 0)), "cache_write": int(usage.get("cache_write", 0)),
		"cache_write_1h": int(usage.get("cache_write_1h", 0)), "cache_read": int(usage.get("cache_read", 0)),
		"output": int(usage.get("output", 0)), "latency_ms": int(result.get("latency_first_line_ms", -1)),
		"total_ms": int(result.get("total_ms", 0)), "ok": bool(result.get("ok", false)),
		"error": str(result.get("error", ""))})
	if _cost_session != "" and c.session == _cost_session:
		_add_cost(record)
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
		if not cinema_quiet and ((not panel_hidden and panel.can_show()) or (panel_hidden and kind == "remark")):
			return
	if cinema_quiet and kind == "remark":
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
	if temporary():
		return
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
	var record := ledger().record_lookup_result(str(s.session_id) if s != null else "", str(_info.get("show_title", "")), provider,
			str(jobs.job("lookup")["effort"]), result)
	if s == session:
		_add_cost(record)


func _on_off(reason: String) -> void:
	if reason == "auth":
		var p := str(jobs.job("companion")["provider"])
		main.settings.set_value("companion", "refused_key", _key_mark(p))
	# The session already showed its notice. Stopped for this programme; the next one tries again.
	_finish()
	status = "refused" if reason == "auth" else "stopped"
	changed.emit()


## The player reached the end of the file: after a programme heard to its last line the session stays open for the
## talk afterwards (it builds the closing piece itself, programme_over); otherwise it stops as ever.
func _on_player_ended() -> void:
	if session != null and enabled and bool(setting("after_programme")) and bool(session.active) \
			and session.player_ended(_film_position()):
		return
	_finish()


## The programme is over (the session's own rule): what to watch next, from the queue, the resume data and the
## library (off the main thread), then the ended turn.
func _on_programme_over(at: float) -> void:
	var s: RefCounted = session
	if s == null or not enabled:
		return
	print("Companion: the programme is over at %s" % Subtitles.format_clock(at))
	var share := bool(setting("share_library_titles"))
	var current := _path
	var queue_next := ""
	if main != null and main.playlist_index >= 0 and main.playlist_index + 1 < main.playlist.size():
		queue_next = str(main.playlist[main.playlist_index + 1])
	var cont: Array = []
	var resume: Node = main.features.get("resume") if main != null else null
	if share and resume != null:
		for e: Dictionary in resume.continue_watching(WatchNext.MAX_CONTINUE + 1):
			cont.append({"path": e["path"], "position": e["position"], "duration": e["duration"]})
	var r: Dictionary = await WorkerTask.run(get_tree(), func() -> Variant:
		return WatchNext.read(current, queue_next, cont, share))
	# Off is off: switched off (or another file) while the library was read, nothing goes.
	if session != s or not enabled or not (r.get("result") is Dictionary):
		return
	var watched := func(key: String) -> int:
		if resume == null:
			return 0
		var e: Dictionary = resume.entry_by_key(key)
		return int(e.get("updated", 0))
	s.programme_ended(at, WatchNext.text(r["result"], share, watched))


## {"type":"play_next"} from the model, at the viewer's word after the programme (the session's gate): the next item
## of the queue opens once the confirming reply has been on show a moment (main.next_file(), the "next" command's
## action). Nothing next: a notice.
func _on_play_next() -> void:
	var s: RefCounted = session
	if s == null or not enabled or main == null:
		return
	if main.playlist_index < 0 or main.playlist_index + 1 >= main.playlist.size():
		notice(tr("Nothing is next in the queue: choose something in the library."))
		return
	var path: String = _path
	get_tree().create_timer(play_next_delay_ms / 1000.0).timeout.connect(func() -> void:
		if session == s and enabled and str(main.current_path) == path:
			main.next_file())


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
		panel.gate_pressed.connect(func(action: String) -> void:
			if action == "start":
				gate_start()
			else:
				gate_skip())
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
	# A preparation's worker is stopped and joined (an interrupted pass resumes from its cached lumps next time).
	for p: Object in _prep_retired + ([_prep] if _prep != null else []):
		if p.has_method("shutdown"):
			p.shutdown()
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
	var credits := {}
	for p: String in Jobs.PROVIDERS:
		credits[p] = credit(p)
	var g := {}
	if not gate.is_empty():
		g = {"state": gate["state"], "stage": gate["stage"], "fraction": gate["fraction"], "lump": gate["lump"],
			"lumps": gate["lumps"], "prepared": gate["prepared"], "text": gate_text()}
	return {"enabled": enabled, "chattiness": chattiness, "status": status, "running": session != null,
		"whole_programme": bool(setting("whole_programme")), "whole_programme_pending": whole_programme_pending(),
		"display": display(), "display_in_use": display_in_use(), "panel_items": panel.items.size() if panel != null
		else 0, "jobs": js, "keys_set": keys, "credit": credits,
		"prepare": bool(setting("prepare")), "ask_before_start": bool(setting("ask_before_start")), "gate": g,
		"prepared_script": session_prepared, "script_sidecars": bool(setting("script_sidecars")),
		"after_programme": bool(setting("after_programme")),
		"share_library_titles": bool(setting("share_library_titles")),
		"programme_over": session != null and bool(session.is_over()), "usage": usage() if enabled else {}}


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
		job_params.append({"name": j + "_provider", "type": "string", "enum": Jobs.providers_for(j),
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
				"lookup_models": Jobs.models(p, "lookup"), "lookup_efforts": Jobs.efforts(p, "lookup"),
				"prepare_models": Jobs.models(p, "prepare"), "prepare_efforts": Jobs.efforts(p, "prepare")}
		s["choices"] = lists
		return s, {
		"description": "The watch-along companion: on or off, its chattiness, where it shows (display: panel or "
				+ "toasts; display_in_use: panel, toasts, hidden or off) and how many items the panel holds (never "
				+ "their text), each job's provider, model and thinking level, whether a key is set per provider "
				+ "(never the key), and this month's use per provider. whole_programme: it is given the whole script "
				+ "first; whole_programme_pending: that setting was changed during this programme and applies from "
				+ "the next. prepare: the preparation pass that listens to the programme before it starts (sends its "
				+ "audio and subtitles to the provider); gate: what it is doing before the film starts (state "
				+ "preparing or ready, stage, fraction, lump n of lumps, and its line); prepared_script: the running "
				+ "session has the prepared script; script_sidecars: a prepared script is also saved beside a local "
				+ "video; after_programme: it says a closing piece and stays to talk when a programme ends; "
				+ "share_library_titles: the library's titles go to the model provider then, for suggestions; "
				+ "programme_over: the running session is in the talk after its programme.",
		"returns": "{enabled, chattiness, status, running, whole_programme, whole_programme_pending, display, "
				+ "display_in_use, panel_items, jobs, keys_set, credit, prepare, ask_before_start, gate, "
				+ "prepared_script, script_sidecars, after_programme, share_library_titles, programme_over, usage, "
				+ "choices}",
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
				"description": "Monthly credit in dollars for OpenAI, for the usage totals; 0 shows none."},
				{"name": "credit_google", "type": "float",
				"description": "Monthly credit in dollars for Google Gemini, for the usage totals; 0 shows none."},
				{"name": "prepare", "type": "bool",
				"description": "true: before a programme starts, its audio and subtitles go to the preparation "
						+ "provider (Google Gemini), which listens and works out who says what; the film waits "
						+ "until it is ready. false: no preparation (the default)."},
				{"name": "ask_before_start", "type": "bool",
				"description": "true: when the preparation is ready the film waits for Start; false: it starts by "
						+ "itself."},
				{"name": "script_sidecars", "type": "bool",
				"description": "true (the default): a prepared script is also saved beside a local video "
						+ "(<name>.companion.json), so it is never worked out twice; false: only on the headset."},
				{"name": "after_programme", "type": "bool",
				"description": "true (the default): when a programme ends it says a closing piece and stays to talk "
						+ "it over (what to watch next); false: it stops at the end as before."},
				{"name": "share_library_titles", "type": "bool",
				"description": "true (the default): at the end of a programme the titles in the library, the queue's "
						+ "next item and the continue-watching titles go to the model provider, for suggestions; "
						+ "false: only the next episode of the same series."}],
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
				"description": "anthropic, openai or google."}],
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
		if not str(a["kind"]) in ["viewer", "show", "episode", "broken", "script"]:
			return ctx.fail("kind must be viewer, show, episode, broken or script")
		if not memory_store().delete_file(str(a["kind"]), str(a["file"])):
			return ctx.fail("no such file (companion_notes lists them)")
		ctx.summary = "companion: a notes file deleted"
		changed.emit()
		return {"deleted": true}, {
		"description": "Deletes one of the companion's notes files with its backups (as the settings' Delete file).",
		"params": [{"name": "kind", "type": "string", "required": true,
				"enum": ["viewer", "show", "episode", "broken", "script"],
				"description": "The file's kind, as companion_notes gives it (script: a prepared script)."},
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
		"description": "Deletes all the companion's memory: every note, every episode record, every prepared script "
				+ "(with its copy beside the video), and every session log (as the settings' Delete everything). "
				+ "The usage ledger stays.",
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
	R.register("companion_start", func(a: Dictionary, ctx: DevCommands.Call) -> Variant:
		if gate.is_empty():
			return ctx.fail("the companion is not getting ready for a programme")
		var action := str(a["action"])
		if action == "start" and str(gate["state"]) != "ready":
			return ctx.fail("not ready yet (%s): skip starts the film now without the preparation" % gate_text())
		if action == "start":
			gate_start()
		else:
			gate_skip()
		ctx.summary = "companion: %s" % action
		return {"action": action}, {
		"description": "Before a prepared programme starts: Start (the film plays once the companion is ready) or "
				+ "Skip (the film plays now on the plain subtitles; the preparation stops), as the panel's buttons.",
		"params": [{"name": "action", "type": "string", "required": true, "enum": ["start", "skip"],
				"description": "start (only when ready) or skip."}],
		"level": "control", "returns": "{action}", "assistant": "control"})
	R.register("companion_scripts", func(_a: Dictionary, _c: DevCommands.Call) -> Variant:
		return {"scripts": script_store().list()}, {
		"description": "The prepared scripts kept on the headset (one per programme file): key, title, how many lines "
				+ "and speakers, the model and the date, whether complete, and sidecar: whether a copy is saved "
				+ "beside the video. Never their text and never a path, as the notes.",
		"returns": "{scripts: [{key, title, lines, speakers, model, date, complete, sidecar}]}", "assistant": "read"})
	R.register("companion_script_delete", func(a: Dictionary, ctx: DevCommands.Call) -> Variant:
		if not script_store().delete(str(a["script"])):
			return ctx.fail("no prepared script %s (companion_scripts lists them)" % a["script"])
		ctx.summary = "companion: a prepared script deleted"
		changed.emit()
		return {"deleted": a["script"]}, {
		"description": "Deletes one prepared script, and its copy beside the video when there is one (it is made "
				+ "again the next time that programme is played with the preparation on).",
		"params": [{"name": "script", "type": "string", "required": true,
				"description": "The script's episode key, as companion_scripts lists it."}],
		"level": "change", "returns": "{deleted}", "assistant": "settings", "destructive": true})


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
		if k.ends_with("_provider") and not str(given[k]) in Jobs.providers_for(k.trim_suffix("_provider")):
			return ctx.fail("%s must be one of %s" % [k, Jobs.providers_for(k.trim_suffix("_provider"))])
	for j: String in Jobs.JOBS:
		var p := str(given.get(j + "_provider", jobs.job(j)["provider"]))
		if given.has(j + "_model") and str(given[j + "_model"]) != "":
			var ids: Array = Jobs.models(p, j).map(func(m: Dictionary) -> String: return str(m["id"]))
			if not str(given[j + "_model"]) in ids:
				return ctx.fail("%s: %s offers %s" % [j + "_model", p, ids])
		if given.has(j + "_effort") and not str(given[j + "_effort"]) in Jobs.efforts(p, j):
			return ctx.fail("%s: %s offers %s" % [j + "_effort", p, Jobs.efforts(p, j)])
	for k: String in ["credit_anthropic", "credit_openai", "credit_google"]:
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
