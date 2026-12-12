extends RefCounted

## One programme's companion session (docs/companion.md; design 4 to 9, 12, 13): the piece the player owns. No user
## interface and no player calls: the owner feeds it the playback position and shows the toasts it emits.
##
##   var s := preload("res://scripts/companion/companion_session.gd").new({
##       provider, subtitles, system_text (filled in; a String or an Array of blocks, most stable first),
##       settings: {model ("" = the provider's default), effort (passed to the provider as it is; "low" when
##                  absent), chattiness: "quiet" | "talkative" | "chatty", english: "British", credit (monthly
##                  dollars, 0 = no limit), month_spent (dollars already spent this month)},
##       clock: Callable -> milliseconds,
##   The provider is built by the caller for the companion job (any vendor; this script does not read settings or
##   assume one). Model and effort are fixed for the life of the session: changing either mid-thread would throw the
##   cache away, so a change applies from the next programme. Chattiness can change at any time.
##       optional: ledger, log_dir, session_id, unix_clock: Callable -> Unix seconds,
##                 programme_info: {show_key, show_title, title, episode_key, series, episode, programme (the
##                 programme details text as given to the model), duration, whole_programme (the model was given
##                 the whole script first)}, copied into the log as it is})
##   s.tick(position_s, playing)      every frame or so (also polls the provider; a jump of more than SEEK_DETECT
##                                    from where the clock says the film should be counts as a seek)
##   s.seek(position_s)
##   s.viewer_said(text, position_s)  a question call at once on the same thread (after the call in flight, if any)
##   s.feedback(remark_id, "good" | "shush"), s.lookup_answer(question, answer) ("" = could not find out),
##   s.memory_saved(file, id, text), s.set_chattiness(c), s.dismiss(toast_id)
##   s.stop() -> the raw session log (also written to user://companion/sessions/<id>.json)
##   s.stats() -> Dictionary, s.thread() (the committed turns), s.active, s.session_id
## After the programme (docs/companion.md, "After the programme"; settings.after_programme, default true):
##   The end is reached once the last spoken line has been heard (the film played through its start or end, not
##   jumped past it) and then either the player ended (s.player_ended(position) -> true) or, while playing, the
##   position passed the credits point: with a prepared script, the first music_start heard with or after the last
##   spoken line (CREDITS_AFTER_MUSIC after it, and never before that line's end); else the end of the last cue plus
##   CREDITS_AFTER_LAST. A seek past the last line, or a stop, never ends it. Once per session, signal
##   programme_over(at) is emitted and no more subtitle turns are sent; the owner then hands over the <watch_next>
##   text with s.programme_ended(at, watch_next_text), and one turn goes with <programme_ended at="HH:MM:SS"/> and
##   <watch_next>: its replies are the closing piece (toast kind "reply" with closing and stays, log event
##   "closing"). Quiet: that turn waits until the viewer speaks, and then goes just before their words with
##   viewer_waiting="true" (the prompt says to answer it with none). Talk afterwards is as before (no film to
##   pause); its log events carry after: true. s.is_over(), s.after_idle_ms() (since the end or the viewer's last
##   words after it; the owner closes the session after its limit).
##   play_next: a {"type":"play_next"} line is accepted only in the response to a turn holding <viewer_said>, and only
##   after the end: signal play_next_wanted.
## The log (one JSON file per session, user://companion/sessions/<id>.json, rewritten after every response, every
## viewer event and at stop; the memory code reads it and sets wrapped_up):
##   {id, started, ended (0 until a clean stop), wrapped_up: false, show_key, show_title, title, episode_key, series,
##    episode, programme, duration, whole_programme (from programme_info; false when not given), position (furthest
##    film seconds), provider, model, effort, stats, events: [{type, at (film seconds), ...}]}
##   events: remark {id, text, shown (false when dropped: why says spoiler, quiet, late, duplicate, overlap,
##   crowded, seek, dismissed, withdrawn or over), shown_at}; viewer {text}; reply {text}; lookup {question};
##   lookup_answer {question, answer}; feedback {kind, id, text}; memory_saved {file, id, text}; programme_ended {};
##   closing {text} (the closing piece); viewer and reply after the end carry after: true; play_next {}; and, for
##   the record, memory_op {op}, dropped {what, reason, line}, error {error, message}, off {reason}.
## Signals:
##   toast_show(toast) / toast_hide(id)   toast as companion_scheduler.gd
##   lookup_wanted(question)              gated: only from the response to a turn holding <viewer_said>
##   memory_op(op)                        gated likewise; {op, file, id?, text?}. Validating and applying it is the
##                                        memory code's; it reports back with memory_saved().
##   off(reason)                          "auth" (key refused), "credits" (month's credit used, or the API says the
##                                        balance is too low), "bad_request" (MAX_BAD_REQUESTS in a row); a notice
##                                        toast says why and the session stops calling
##   programme_over(at)                   the end was reached (above), once
##   play_next_wanted                     gated (above)
##   stats_changed
##
## The thread is append-only (design 5.2). A user turn and the response to it are added together, only once the
## response has finished and the provider can replay it; a call that fails leaves the thread as it was, and its
## blocks go again in the next turn (subtitles through the planner's roll-back). A refusal's blocks are not sent
## again (they would be refused again); remarks of a response that did not complete are withdrawn.
##
## One call in flight at a time. A question does not overtake a trigger call in flight: it waits for that response to
## finish streaming and goes next, ahead of any trigger. This keeps the thread a strict alternation of turns with no
## edits, at the cost of the rest of that response's streaming time (a few seconds at low effort) before the question
## is sent. Cancelling the trigger instead would throw away remarks already streamed and scheduled, which would then
## be on screen but missing from the thread.
##
## A turn holding <viewer_said> carries no subtitles and no lookup answers, so nothing untrusted shares a turn with
## the viewer's words: the gate (design 9.5) can trust that the response to such a turn answers the viewer.

const Lines := preload("res://scripts/companion/companion_lines.gd")
const Planner := preload("res://scripts/companion/companion_planner.gd")
const Scheduler := preload("res://scripts/companion/companion_scheduler.gd")
const Ledger := preload("res://scripts/companion/companion_ledger.gd")
const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")

signal toast_show(toast: Dictionary)
signal toast_hide(id: String)
signal lookup_wanted(question: String)
signal memory_op(op: Dictionary)
signal off(reason: String)
signal programme_over(at: float)
signal play_next_wanted
signal stats_changed

const LOG_DIR := "user://companion/sessions/"
const MAX_TOKENS := 8000
const CHATTINESS: Array[String] = ["quiet", "talkative", "chatty"]
const SEEK_DETECT := 3.0
## A remark may be timed this long after the end of the last cue sent (just after the line it reacts to).
const REMARK_GRACE := 1.5
const MAX_LOOKUPS_PER_TURN := 2
## A failed question goes again after this long (or the retry-after time), once; then a notice says so.
const QUESTION_RETRY_MS := 5000
const QUESTION_TRIES := 2
const MAX_BAD_REQUESTS := 3
const LOG_SAVE_MS := 10000
const MAX_DROPPED_LOGGED := 200
## Plain subtitles: the credits are taken to roll this long after the last cue ends (the player's own end comes first
## when the film is shorter than that).
const CREDITS_AFTER_LAST := 15.0
## A prepared script: this long after the music that starts with or after the last spoken line.
const CREDITS_AFTER_MUSIC := 3.0
## A failed ended turn goes again once.
const ENDED_TRIES := 2

var active := true
var provider: RefCounted
var subtitles: RefCounted
var planner: RefCounted
var speed := 1.0
var scheduler: RefCounted
var ledger: RefCounted
var settings := {"model": "", "effort": "low", "chattiness": "talkative", "english": "British", "credit": 0.0,
	"month_spent": 0.0, "after_programme": true}
var session_id := ""
var log_dir := LOG_DIR
var system_blocks: Array[String] = []
var clock: Callable
var unix_clock: Callable

var _thread: Array[Dictionary] = []
var _inflight := {}
var _app_blocks: Array[String] = []
var _untrusted: Array[String] = []
var _questions: Array[Dictionary] = []
var _urgent := false
var _question_hold_ms := 0
var _last_cue_end := -1.0
var _position := 0.0
var _playing := false
var _last_tick_ms := -1
var _calls := 0
var _bad_requests := 0
var _records := {}
var _session_records: Array = []
var _remark_call := {}
var _queued := {}
var _shown := {}
var _log := {}
var _log_dirty := false
var _log_saved_ms := 0
var _dropped_logged := 0
var _stats := {"calls": 0, "failed": 0, "remarks": 0, "spoiler": 0, "quiet": 0, "late": 0, "duplicate": 0,
	"overlap": 0, "malformed": 0, "gate_dropped": 0, "lookups": 0, "memory_ops": 0, "refusals": 0}
## The end (see the header): the last spoken line {start, end} ({} with no cues), the credits point, whether the last
## line has been heard, whether the programme is over and where, the ended turn waiting {at, watch_next}, and when
## the viewer last spoke (or the end came).
var _last_line := {}
var _credits_at := INF
var _heard_last := false
var _over := false
var _over_at := 0.0
var _ended := {}
var _ended_sent := false
var _ended_tries := 0
var _after_ms := 0


func _init(opts: Dictionary) -> void:
	provider = opts["provider"]
	subtitles = opts.get("subtitles", null)
	if subtitles == null:
		subtitles = Subtitles.new()
	var st: Variant = opts.get("system_text", "")
	if typeof(st) == TYPE_ARRAY:
		for b: Variant in st:
			system_blocks.append(str(b))
	else:
		system_blocks.append(str(st))
	var given: Dictionary = opts.get("settings", {})
	for k: String in given:
		settings[k] = given[k]
	if not CHATTINESS.has(str(settings["chattiness"])):
		settings["chattiness"] = "talkative"
	clock = opts.get("clock", func() -> int: return Time.get_ticks_msec())
	unix_clock = opts.get("unix_clock", func() -> float: return Time.get_unix_time_from_system())
	ledger = opts.get("ledger", null)
	if ledger == null:
		ledger = Ledger.new()
	log_dir = str(opts.get("log_dir", LOG_DIR))
	session_id = str(opts.get("session_id", ""))
	if session_id == "":
		var u := float(unix_clock.call())
		session_id = Time.get_datetime_string_from_unix_time(int(u)).replace("-", "").replace(":", "").replace(
				"T", "-") + "-%04d" % (randi() % 10000)
	planner = Planner.new(subtitles)
	planner.seen_only = bool(settings.get("seen_only", false))
	scheduler = Scheduler.new(subtitles)
	scheduler.strict = bool(settings.get("strict_silence", false))
	scheduler.set_chattiness(settings["chattiness"])
	scheduler.show.connect(_on_show)
	scheduler.hide.connect(_on_hide)
	scheduler.remark_done.connect(_on_remark_done)
	provider.line.connect(_on_line)
	provider.finished.connect(_on_finished)
	_app_blocks.append(_settings_block())
	var info: Dictionary = opts.get("programme_info", {})
	_log = {"id": session_id, "started": float(unix_clock.call()), "ended": 0.0, "wrapped_up": false,
		"show_key": "", "show_title": "", "title": "", "episode_key": "", "series": -1, "episode": -1,
		"programme": "", "position": 0.0, "duration": 0.0, "whole_programme": false}
	for k: String in info:
		_log[k] = info[k]
	_log["position"] = 0.0
	if planner.seen_only:
		_log["wrapped_up"] = true
	_log["provider"] = provider.provider_name()
	_log["model"] = str(settings["model"])
	_log["effort"] = str(settings["effort"])
	_log["events"] = []
	_log["stats"] = {}
	_log_dirty = true
	var ep: Dictionary = subtitles.end_point()
	if not ep.is_empty():
		_last_line = {"start": float(ep["start"]), "end": float(ep["end"])}
		var music := float(ep.get("music", INF))
		_credits_at = maxf(music + CREDITS_AFTER_MUSIC, _last_line["end"] + 1.0) if music < INF \
				else _last_line["end"] + CREDITS_AFTER_LAST


func tick(position_s: float, playing: bool, rate := 1.0) -> void:
	var now := int(clock.call())
	var jumped := false
	if _last_tick_ms >= 0:
		var expected := _position + ((now - _last_tick_ms) / 1000.0 * speed if _playing else 0.0)
		if absf(position_s - expected) > SEEK_DETECT:
			seek(position_s)
			jumped = true
	speed = clampf(rate, 0.1, 8.0)
	planner.speed = speed
	scheduler.speed = speed
	# The last spoken line is heard when the film plays through it (not when a seek lands beyond it).
	if not _heard_last and not _last_line.is_empty() and playing and not jumped and _last_tick_ms >= 0 \
			and position_s >= float(_last_line["start"]) and _position <= float(_last_line["end"]):
		_heard_last = true
	_position = position_s
	_playing = playing
	_last_tick_ms = now
	if position_s > float(_log["position"]):
		_log["position"] = position_s
	scheduler.tick(position_s, playing, now / 1000.0)
	if not active:
		return
	if not _over and _heard_last and playing and position_s >= _credits_at and bool(settings["after_programme"]):
		_mark_over(position_s)
	provider.poll()
	_maybe_send(now)
	if _log_dirty and now - _log_saved_ms >= LOG_SAVE_MS:
		_save_log(now)


func seek(position_s: float) -> void:
	if planner.seen_only:
		# Clear the conversation as well as the cue cursor. A late reply after a rewind
		# must not reveal material from the old timeline.
		if not _inflight.is_empty():
			var old := _inflight
			_inflight = {}
			provider.cancel(old.id)
			_records[old.call].finished = true
			_records[old.call].error = "seek"
			_write_record(old.call)
		scheduler.discard(_queued.keys())
		scheduler.clear_for_seek()
		_thread.clear()
		_questions.clear()
		_app_blocks.clear()
		_app_blocks.append(_settings_block())
		_last_cue_end = -1.0
	_position = position_s
	planner.seek(position_s)
	scheduler.seek(position_s)


func viewer_said(text: String, position_s: float) -> void:
	var t := text.strip_edges()
	if t == "" or not active:
		return
	var e := {"type": "viewer", "at": position_s, "text": t}
	if _over:
		e["after"] = true
		_after_ms = int(clock.call())
	_event(e)
	scheduler.add_toast("transcript", t)
	_questions.append({"text": t, "at": position_s, "tries": 0})
	_save_log(int(clock.call()))
	_maybe_send(int(clock.call()))


func feedback(remark_id: String, kind: String) -> void:
	if not _shown.has(remark_id) or not (kind == "good" or kind == "shush"):
		return
	var text: String = _shown[remark_id]
	_app_blocks.append("<feedback kind=\"%s\" id=\"%s\">%s</feedback>" % [kind, _attr(remark_id), _esc(text)])
	_event({"type": "feedback", "kind": kind, "id": remark_id, "text": text, "at": _position})
	if kind == "shush":
		scheduler.shush(_position)
		scheduler.dismiss(remark_id)


func lookup_answer(question: String, answer: String) -> void:
	var a := answer.strip_edges()
	_event({"type": "lookup_answer", "at": _position, "question": question, "answer": a})
	if a == "":
		scheduler.add_toast("notice", tr("Couldn't find that out."))
		return
	_untrusted.append("<lookup_answer question=\"%s\">%s</lookup_answer>" % [_attr(question), _esc(a)])
	_urgent = true
	_maybe_send(int(clock.call()))


func memory_saved(file: String, id: String, text: String) -> void:
	_app_blocks.append("<memory_saved file=\"%s\" id=\"%s\">%s</memory_saved>" % [_attr(file), _attr(id),
		_esc(text)])
	_event({"type": "memory_saved", "file": file, "id": id, "text": text, "at": _position})


func set_chattiness(c: String) -> void:
	if not CHATTINESS.has(c) or c == settings["chattiness"]:
		return
	settings["chattiness"] = c
	scheduler.set_chattiness(c)
	for b in _app_blocks.duplicate():
		if b.begins_with("<settings "):
			_app_blocks.erase(b)
	_app_blocks.append(_settings_block())


func dismiss(toast_id: String) -> void:
	scheduler.dismiss(toast_id)


## The player reached the end of the file. true: the programme is over (its last line was heard) and the session
## stays open for the talk afterwards; false: it was not (a seek past the last line, or after_programme off).
func player_ended(position_s: float) -> bool:
	if _over:
		return true
	if not active or not bool(settings["after_programme"]) or not _heard_last:
		return false
	_mark_over(maxf(position_s, _position))
	return true


## The <watch_next> text for the ended turn (the owner builds it once programme_over has come). Sent at once, or in
## quiet only when the viewer speaks.
func programme_ended(at_s: float, watch_next_text: String) -> void:
	if not _over or _ended_sent or not active:
		return
	_ended = {"at": at_s, "watch_next": watch_next_text}
	_maybe_send(int(clock.call()))


func is_over() -> bool:
	return _over


## Milliseconds since the end, or since the viewer last spoke after it; -1 before the end.
func after_idle_ms() -> int:
	return int(clock.call()) - _after_ms if _over else -1


func _mark_over(at_s: float) -> void:
	_over = true
	_over_at = at_s
	_after_ms = int(clock.call())
	_event({"type": "programme_ended", "at": at_s})
	_save_log(_after_ms)
	programme_over.emit(at_s)


func stop() -> Dictionary:
	if not _inflight.is_empty():
		provider.cancel(_inflight["id"])
		var rec: Dictionary = _records.get(_inflight["call"], {})
		if not rec.is_empty():
			rec["error"] = "stopped"
		_inflight = {}
	active = false
	for call: int in _records.keys():
		_write_record(call)
	_log["ended"] = float(unix_clock.call())
	_save_log(int(clock.call()))
	return _log.duplicate(true)


func stats() -> Dictionary:
	var s := _stats.duplicate()
	s["scheduler"] = scheduler.stats.duplicate()
	s["planner"] = planner.state()
	s["usage"] = Ledger.totals(_session_records)
	s["in_flight"] = not _inflight.is_empty()
	return s


func thread() -> Array[Dictionary]:
	return _thread


func _maybe_send(now: int) -> void:
	if not active or not _inflight.is_empty():
		return
	var credit := float(settings.get("credit", 0.0))
	if credit > 0.0 and float(settings.get("month_spent", 0.0)) + _session_cost() >= credit:
		_switch_off("credits")
		return
	if _over and not _ended.is_empty() and not _ended_sent and now >= _question_hold_ms:
		# The ended turn: at once, or in quiet only once the viewer has spoken (then just before their words).
		var quiet := str(settings["chattiness"]) == "quiet"
		if not quiet or not _questions.is_empty():
			_send_ended(now, quiet)
			return
	if not _questions.is_empty() and now >= _question_hold_ms:
		_send_question(now)
		return
	if _over:
		# No more subtitles after the end: only a lookup answer still to pass on.
		if _urgent and now >= _question_hold_ms:
			_send_turn("question", [], [], now, {})
		return
	var trig: Dictionary = planner.tick(_position, _playing, false, now)
	if not trig.is_empty():
		_send_trigger(trig, now)
	elif _urgent and now >= _question_hold_ms:
		_send_turn("question", [], [], now, {})


func _send_trigger(trig: Dictionary, now: int) -> void:
	var subs: Array[String] = []
	var last_end := -1.0
	if float(trig["skipped_to"]) > float(trig["skipped_from"]):
		var cues: Array = subtitles.cues_between(trig["skipped_from"], trig["skipped_to"])
		if not cues.is_empty():
			subs.append("<subtitles skipped=\"true\">\n%s\n</subtitles>" % _esc(
					subtitles.chunk(trig["skipped_from"], trig["skipped_to"])))
			for c: Dictionary in cues:
				last_end = maxf(last_end, c["end"])
	var fresh: Array = subtitles.cues_between(trig["from"], trig["to"])
	if not fresh.is_empty():
		subs.append("<subtitles>\n%s\n</subtitles>" % _esc(subtitles.chunk(trig["from"], trig["to"])))
		for c: Dictionary in fresh:
			last_end = maxf(last_end, c["end"])
	_send_turn("companion", subs, [], now, trig, last_end)


func _send_question(now: int) -> void:
	var qs := _questions.duplicate()
	_questions.clear()
	var blocks: Array[String] = []
	for q: Dictionary in qs:
		blocks.append("<viewer_said at=\"%s\">%s</viewer_said>" % [Subtitles.format_clock(q["at"]), _esc(q["text"])])
	_send_turn("question", blocks, qs, now, {})


## The one turn after the end: <programme_ended/> and the <watch_next> text (the library's titles: material, escaped
## like any; no viewer words share it, so the gate is shut for its response).
func _send_ended(now: int, viewer_waiting: bool) -> void:
	_ended_sent = true
	var tag := "<programme_ended at=\"%s\"%s/>" % [Subtitles.format_clock(float(_ended["at"])),
		" viewer_waiting=\"true\"" if viewer_waiting else ""]
	var blocks: Array[String] = [tag, "<watch_next>\n%s\n</watch_next>" % _esc(str(_ended["watch_next"]).strip_edges())]
	_send_turn("ended", blocks, [], now, {})


## Builds the user turn: <settings> when changed, <now>, app blocks (feedback, memory_saved), then either the
## untrusted blocks (lookup answers, subtitles) or the viewer's words, never both.
func _send_turn(kind: String, blocks: Array[String], questions: Array, now: int, trig: Dictionary,
		last_end := -1.0) -> void:
	var parts: Array[String] = []
	var app := _app_blocks.duplicate()
	_app_blocks.clear()
	var untrusted: Array[String] = []
	if questions.is_empty():
		untrusted = _untrusted.duplicate()
		_untrusted.clear()
		_urgent = false
	parts.append_array(app.filter(func(b: String) -> bool: return b.begins_with("<settings ")))
	parts.append("<now>%s</now>" % Subtitles.format_clock(_position))
	parts.append_array(app.filter(func(b: String) -> bool: return not b.begins_with("<settings ")))
	parts.append_array(untrusted)
	parts.append_array(blocks)
	var text := "\n".join(parts)
	_calls += 1
	var turns: Array = _thread.duplicate()
	turns.append({"role": "user", "text": text})
	var request := {"model": str(settings["model"]), "system": system_blocks.duplicate(), "turns": turns,
		"max_tokens": MAX_TOKENS, "effort": str(settings["effort"])}
	var limit := maxf(_last_cue_end, last_end) + REMARK_GRACE
	_inflight = {"id": -1, "kind": kind, "call": _calls, "text": text, "sent_ms": now, "now_s": _position,
		"limit": limit, "last_end": last_end, "app": app, "untrusted": untrusted, "questions": questions,
		"trigger": trig, "gate": not questions.is_empty(), "lookups": 0, "raw": PackedStringArray(),
		"returned": 0, "late": 0, "min_slack": INF, "queued": []}
	_records[_calls] = {"session": session_id, "programme": _programme_name(), "film_s": _position,
		"provider": provider.provider_name(), "model": str(settings["model"]),
		"effort": str(settings["effort"]), "call_type": kind,
		"latency_ms": -1, "total_ms": 0, "returned": 0, "shown": 0, "dropped_late": 0, "dropped": 0,
		"ok": false, "error": "", "pending": 0, "finished": false}
	_stats["calls"] += 1
	_inflight["id"] = provider.stream(request)


func _on_line(id: int, text: String) -> void:
	if _inflight.is_empty() or id != int(_inflight["id"]):
		return
	(_inflight["raw"] as PackedStringArray).append(text)
	var p := Lines.parse(text)
	if p["kind"] == "blank":
		return
	if p["kind"] == "malformed":
		_stats["malformed"] += 1
		_dropped("malformed", p["error"], text)
		return
	var item: Dictionary = p["item"]
	match str(item["type"]):
		"remark":
			if _over:
				# Nothing is timed to the film after its end.
				_remark_event(str(item["id"]), float(item["at"]), item["text"], false, "over")
			else:
				_take_remark(item)
		"reply":
			if str(_inflight["kind"]) == "ended":
				# The closing piece: a reply that stays (the panel keeps every item; a toast holds it until dismissed).
				scheduler.add_reply(item["text"], {"closing": true, "stays": true})
				_event({"type": "closing", "at": _position, "text": item["text"]})
			else:
				scheduler.add_reply(item["text"])
				var e := {"type": "reply", "at": _position, "text": item["text"]}
				if _over:
					e["after"] = true
				_event(e)
		"play_next":
			if not _inflight["gate"]:
				_gate_drop(item, text)
			elif not _over:
				_dropped("play_next", "not after the end", text)
			else:
				_event({"type": "play_next", "at": _position})
				play_next_wanted.emit()
		"lookup":
			if planner.seen_only or not _inflight["gate"]:
				_gate_drop(item, text)
			elif int(_inflight["lookups"]) < MAX_LOOKUPS_PER_TURN:
				_inflight["lookups"] = int(_inflight["lookups"]) + 1
				_stats["lookups"] += 1
				_event({"type": "lookup", "at": _position, "question": item["question"]})
				scheduler.add_toast("lookup_pending", tr("Looking that up…"))
				lookup_wanted.emit(item["question"])
		"memory":
			if planner.seen_only or not _inflight["gate"]:
				_gate_drop(item, text)
			else:
				var op := item.duplicate()
				op.erase("type")
				_stats["memory_ops"] += 1
				_event({"type": "memory_op", "at": _position, "op": op})
				memory_op.emit(op)


func _take_remark(item: Dictionary) -> void:
	_inflight["returned"] = int(_inflight["returned"]) + 1
	_stats["remarks"] += 1
	var rec: Dictionary = _records[_inflight["call"]]
	rec["returned"] += 1
	var at := float(item["at"])
	if planner.seen_only:
		# No future cues were supplied. React to the completed scene at delivery.
		at = _position
		item["at"] = at
	elif at <= float(_inflight["now_s"]) or at > float(_inflight["limit"]):
		_stats["spoiler"] += 1
		rec["dropped"] += 1
		_remark_event(item["id"], at, item["text"], false, "spoiler")
		return
	if settings["chattiness"] == "quiet" and int(item["priority"]) < 3:
		_stats["quiet"] += 1
		rec["dropped"] += 1
		_remark_event(item["id"], at, item["text"], false, "quiet")
		return
	_inflight["min_slack"] = minf(_inflight["min_slack"], at - _position)
	var r: Dictionary = scheduler.add_remark(item, _position)
	if r["outcome"] != "queued":
		_remark_event(r["id"], at, item["text"], false, r["outcome"])
	match str(r["outcome"]):
		"queued":
			_queued[r["id"]] = {"at": at, "text": item["text"]}
			_remark_call[r["id"]] = _inflight["call"]
			(_inflight["queued"] as Array).append(r["id"])
			rec["pending"] += 1
		"late":
			_inflight["late"] = int(_inflight["late"]) + 1
			_stats["late"] += 1
			rec["dropped_late"] += 1
		"duplicate":
			_stats["duplicate"] += 1
			rec["dropped"] += 1
		_:
			_stats["overlap"] += 1
			rec["dropped"] += 1


func _on_finished(id: int, result: Dictionary) -> void:
	if _inflight.is_empty() or id != int(_inflight["id"]):
		return
	var inf := _inflight
	_inflight = {}
	var now := int(clock.call())
	var rec: Dictionary = _records[inf["call"]]
	var usage: Dictionary = result.get("usage", {})
	for k: String in usage:
		rec[k] = int(usage[k])
	if str(result.get("model", "")) != "":
		rec["model"] = str(result["model"])
	rec["latency_ms"] = int(result.get("latency_first_line_ms", -1))
	rec["total_ms"] = int(result.get("total_ms", 0))
	rec["ok"] = bool(result.get("ok", false))
	rec["error"] = str(result.get("error", ""))
	rec["cost"] = Ledger.cost(str(rec["model"]), rec)
	rec["finished"] = true
	var trig: Dictionary = inf["trigger"]
	if rec["ok"]:
		_bad_requests = 0
		if result.get("replayable", false):
			_thread.append({"role": "user", "text": inf["text"]})
			_thread.append({"role": "assistant", "id": id, "text": "\n".join(inf["raw"])})
			_last_cue_end = maxf(_last_cue_end, inf["last_end"])
		if not trig.is_empty():
			planner.record(rec["latency_ms"], inf["returned"], inf["late"], inf["min_slack"])
	else:
		_stats["failed"] += 1
		scheduler.discard(inf["queued"])
		var error := str(result.get("error", ""))
		_event({"type": "error", "at": _position, "error": error, "message": str(result.get("message", ""))})
		match error:
			"auth":
				_switch_off("auth")
			"refusal":
				_stats["refusals"] += 1
				if not trig.is_empty():
					planner.record(rec["latency_ms"], 0, 0, INF)
			_:
				_requeue(inf, result, now)
				if error == "bad_request":
					_bad_requests += 1
					if str(result.get("message", "")).to_lower().contains("credit balance"):
						_switch_off("credits")
					elif _bad_requests >= MAX_BAD_REQUESTS:
						_switch_off("bad_request")
	_write_record(inf["call"])
	_save_log(now)
	stats_changed.emit()
	_maybe_send(now)


func _requeue(inf: Dictionary, result: Dictionary, now: int) -> void:
	var retry := float(result.get("retry_after", -1.0))
	var app: Array[String] = []
	app.assign(inf["app"])
	app.append_array(_app_blocks)
	_app_blocks = app
	var untrusted: Array[String] = []
	untrusted.assign(inf["untrusted"])
	untrusted.append_array(_untrusted)
	_untrusted = untrusted
	if not untrusted.is_empty():
		_urgent = true
	var qs: Array[Dictionary] = []
	for q: Dictionary in inf["questions"]:
		q["tries"] = int(q["tries"]) + 1
		if int(q["tries"]) < QUESTION_TRIES:
			qs.append(q)
		else:
			scheduler.add_toast("notice", tr("The companion couldn't answer just now."))
	qs.append_array(_questions)
	_questions = qs
	_question_hold_ms = now + maxi(QUESTION_RETRY_MS, int(retry * 1000.0))
	var trig: Dictionary = inf["trigger"]
	if not trig.is_empty():
		planner.failed(trig, retry, now)
	if str(inf["kind"]) == "ended":
		_ended_tries += 1
		_ended_sent = _ended_tries >= ENDED_TRIES


func _on_hide(id: String) -> void:
	toast_hide.emit(id)


func _on_show(toast: Dictionary) -> void:
	if toast["kind"] == "remark":
		_shown[toast["id"]] = toast["text"]
		_remark_event(toast["id"], toast["at"], toast["text"], true, "")
	toast_show.emit(toast)


func _on_remark_done(id: String, outcome: String) -> void:
	var q: Dictionary = _queued.get(id, {})
	_queued.erase(id)
	if outcome != "shown" and not q.is_empty():
		_remark_event(id, q["at"], q["text"], false, outcome)
	if not _remark_call.has(id):
		return
	var call: int = _remark_call[id]
	_remark_call.erase(id)
	var rec: Dictionary = _records.get(call, {})
	if rec.is_empty():
		return
	rec["pending"] -= 1
	if outcome == "shown":
		rec["shown"] += 1
	else:
		rec["dropped"] += 1
	_write_record(call)


## Writes a call's ledger record once its response has finished and its remarks are all shown or dropped (or at
## stop()), so the record holds how many were shown.
func _write_record(call: int) -> void:
	var rec: Dictionary = _records.get(call, {})
	if rec.is_empty() or (active and (not rec["finished"] or int(rec["pending"]) > 0)):
		return
	_records.erase(call)
	rec.erase("pending")
	rec.erase("finished")
	rec["t"] = float(unix_clock.call())
	_session_records.append(ledger.append(rec))


## The ledger's programme name: the episode key when known (a stable id), else the title.
func _programme_name() -> String:
	for k in ["episode_key", "title", "show_title"]:
		if str(_log.get(k, "")) != "":
			return str(_log[k])
	return ""


func _session_cost() -> float:
	var c := 0.0
	for record: Dictionary in _records.values():
		c += float(record.get("cost", 0.0))
	for r: Dictionary in _session_records:
		c += float(r.get("cost", 0.0))
	return c


func estimate() -> Dictionary:
	var partial := false
	for r: Dictionary in _session_records:
		partial = partial or not r.get("priced", true)
	for r: Dictionary in _records.values():
		partial = partial or (r.finished and not Ledger.is_priced(r.model))
	return {"cost": _session_cost(), "partial": partial}


func _switch_off(reason: String) -> void:
	if not active:
		return
	active = false
	if not _inflight.is_empty():
		provider.cancel(_inflight["id"])
		_inflight = {}
	var text := tr("The companion is off: the service stopped accepting its requests.")
	match reason:
		"auth":
			text = tr("The companion is off: the API key was refused.")
		"credits":
			text = tr("The companion is off: this month's credit is used up.")
	scheduler.add_toast("notice", text)
	_event({"type": "off", "at": _position, "reason": reason})
	off.emit(reason)
	_save_log(int(clock.call()))


## A remark in the log: shown, or not (with why: spoiler, quiet, late, duplicate, overlap, crowded, seek,
## dismissed, withdrawn). shown_at is the film position when it appeared.
func _remark_event(id: String, at: float, text: String, shown: bool, why: String) -> void:
	var e := {"type": "remark", "id": id, "at": at, "text": text, "shown": shown}
	if shown:
		e["shown_at"] = _position
	else:
		e["why"] = why
	_event(e)


func _gate_drop(item: Dictionary, line_text: String) -> void:
	_stats["gate_dropped"] += 1
	_dropped(str(item["type"]), "no viewer_said in the turn", line_text)


func _dropped(type: String, reason: String, text: String) -> void:
	if _dropped_logged >= MAX_DROPPED_LOGGED:
		return
	_dropped_logged += 1
	_event({"type": "dropped", "at": _position, "what": type, "reason": reason, "line": text.substr(0, 500)})


func _event(e: Dictionary) -> void:
	(_log["events"] as Array).append(e)
	_log_dirty = true


func _settings_block() -> String:
	return "<settings chattiness=\"%s\" english=\"%s\"/>" % [_attr(settings["chattiness"]),
		_attr(settings["english"])]


func _save_log(now: int) -> void:
	_log_saved_ms = now
	_log_dirty = false
	_log["stats"] = _stats.duplicate()
	_log["model"] = str(settings["model"])
	DirAccess.make_dir_recursive_absolute(log_dir)
	var path := log_dir.path_join(session_id + ".json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify(_log, "\t"))
	f.close()


## Text inside a block: no "<" or ">" of its own, so a subtitle or an answer cannot open or close a block.
static func _esc(s: String) -> String:
	return s.replace("<", "&lt;").replace(">", "&gt;")


static func _attr(s: Variant) -> String:
	return _esc(str(s)).replace("\"", "&quot;")
