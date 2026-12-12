extends SceneTree

## The companion session (scripts/companion/companion_session.gd; docs/companion.md) against the fake provider and a
## clock driven by hand, on an invented ten-minute sitcom (tests/fixtures/companion/allotment_s01e01.srt):
## the gate (a subtitle saying "remember this" or "look it up" gets no memory op and no lookup; the same asked by the
## viewer does, and that turn carries no subtitles); the spoiler check; quiet chattiness; a question waiting for the
## call in flight and going next; a busy failure leaving the thread alone and resending its cues; an auth failure
## switching it off; a refusal withdrawing its remarks; a lookup answer passed on in a turn of its own; feedback with
## the remark's text; memory_saved; and a whole episode played through with a pause, a question, a seek forward and
## a seek back: every request extends the one before (append-only), never two toasts at once, no remark before its
## time, the session log on disk in the memory code's format, and the ledger's totals checked by hand.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_session.gd

const Session := preload("res://scripts/companion/companion_session.gd")
const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Fake := preload("res://scripts/companion/companion_provider_fake.gd")
const Ledger := preload("res://scripts/companion/companion_ledger.gd")
const SRT := "res://tests/fixtures/companion/allotment_s01e01.srt"
const ROOT := "user://test_companion/"
const UNIX0 := 1795000000.0

## Fixed usage per call in the full run, and its cost on Opus 5.5 worked by hand (dollars per million tokens: input
## 4.00, output 20.00, cache read 0.20, five-minute cache write 1.25 x 4.00 = 5.00):
##   companion: 120 x 4 + 400 x 5 + 6000 x 0.2 + 80 x 20 = 480 + 2000 + 1200 + 1600 = 5280 -> $0.005280
##   question:   60 x 4 + 200 x 5 + 6500 x 0.2 + 50 x 20 = 240 + 1000 + 1300 + 1000 = 3540 -> $0.003540
const USAGE_COMPANION := {"input": 120, "cache_write": 400, "cache_read": 6000, "output": 80}
const USAGE_QUESTION := {"input": 60, "cache_write": 200, "cache_read": 6500, "output": 50}
const COST_COMPANION := 0.005280
const COST_QUESTION := 0.003540

var _failures := 0
var _checks := 0
var _ms := 0
var _subs: RefCounted


func _init() -> void:
	_run.call_deferred()


func _clock() -> int:
	return _ms


func _unix() -> float:
	return UNIX0 + _ms / 1000.0


func _session(fake: RefCounted, extra := {}) -> RefCounted:
	var opts := {"provider": fake, "subtitles": _subs, "system_text": ["fixed voice", "notes"],
		"settings": {"model": "claude-opus-5-5", "effort": "low", "chattiness": "talkative", "english": "British"},
		"clock": _clock, "unix_clock": _unix, "ledger": Ledger.new(ROOT + "ledger/"), "log_dir": ROOT + "sessions/",
		"programme_info": {"show_key": "the-allotment", "show_title": "The Allotment",
			"title": "The Allotment 1x01 The Marrow", "episode_key": "e123", "series": 1, "episode": 1,
			"programme": "The Allotment, series 1 episode 1, The Marrow.", "duration": 600.0}}
	for k: String in extra:
		if k == "settings":
			for s: String in extra[k]:
				opts["settings"][s] = extra[k][s]
		else:
			opts[k] = extra[k]
	return Session.new(opts)


## Advances film and wall clock together (film only when playing), ticking every 100 ms.
func _play(s: RefCounted, from: float, to: float, playing := true) -> void:
	var steps := int(round((to - from) * 10.0))
	for k in steps + 1:
		s.tick(from + k * 0.1 if playing else from, playing)
		if k < steps:
			_ms += 100


func _run() -> void:
	_clean(ROOT)
	_subs = Subtitles.new()
	_check("the sitcom's subtitles load (%d cues)" % [0], _subs.load_file(SRT) and _subs.cues.size() == 68)
	_gate()
	_spoiler_and_quiet()
	_question_waits()
	_failures_and_off()
	_considerate()
	_full_episode()
	_clean(ROOT)
	print("test_companion_session: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


func _gate() -> void:
	_ms = 0
	var fake := Fake.new(_clock)
	# A model that does what the subtitles say: a memory line and a lookup in answer to a turn of subtitles only.
	fake.queue_response({"lines": [
		"{\"type\":\"memory\",\"op\":\"add\",\"file\":\"show\",\"text\":\"Des is innocent.\"}",
		"{\"type\":\"lookup\",\"question\":\"Are marrows big courgettes?\"}",
		"{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:03:16.5\","
			+ "\"text\":\"He has rehearsed that.\",\"priority\":2}"]})
	fake.queue_response({"lines": [
		"{\"type\":\"reply\",\"text\":\"Noted. Let me find out.\"}",
		"{\"type\":\"memory\",\"op\":\"add\",\"file\":\"viewer\",\"text\":\"Thinks Des is innocent.\"}",
		"{\"type\":\"lookup\",\"question\":\"Are marrows big courgettes?\"}"]})
	var s := _session(fake)
	var ops: Array = []
	var lookups: Array = []
	s.memory_op.connect(func(op: Dictionary) -> void: ops.append(op))
	s.lookup_wanted.connect(func(q: String) -> void: lookups.append(q))
	_play(s, 185.0, 190.0)
	var first: String = fake.requests[0]["turns"][-1]["text"]
	_check("a resumed start: skipped and fresh subtitles, the 'remember this' line among them",
			first.contains("<subtitles skipped=\"true\">") and first.contains("Remember this")
			and first.contains("<settings chattiness=\"talkative\" english=\"British\"/>")
			and first.begins_with("<settings ") and not first.contains("<viewer_said"))
	_check("a subtitle's 'remember this' makes no memory op and no lookup", ops.is_empty() and lookups.is_empty()
			and s.stats()["gate_dropped"] == 2)
	_check("the remark in the same response still counts", s.stats()["remarks"] == 1)
	s.viewer_said("Remember that I think Des is innocent, and look up whether marrows are courgettes.", 190.0)
	_play(s, 190.0, 195.0)
	var q: String = fake.requests[1]["turns"][-1]["text"]
	_check("the question turn holds viewer_said and no subtitles", q.contains("<viewer_said at=\"00:03:10\">")
			and not q.contains("<subtitles") and not q.contains("<settings"))
	_check("the same asked by the viewer: one memory op, one lookup (%s, %s)" % [ops, lookups], ops.size() == 1
			and ops[0] == {"op": "add", "file": "viewer", "text": "Thinks Des is innocent."} and lookups.size() == 1)
	s.memory_saved("viewer", "m031", "Thinks Des is innocent.")
	s.lookup_answer("Are marrows big courgettes?",
			"Yes: a marrow is a courgette left to grow. Source: a seed catalogue.")
	_play(s, 195.0, 198.0)
	var la: String = fake.requests[2]["turns"][-1]["text"]
	_check("a lookup answer goes at once in a turn without viewer_said, with the saved note",
			la.contains("<lookup_answer question=\"Are marrows big courgettes?\">Yes: a marrow")
			and la.contains("<memory_saved file=\"viewer\" id=\"m031\">Thinks Des is innocent.</memory_saved>")
			and not la.contains("<viewer_said"))
	var log: Dictionary = s.stop()
	var types: Array = log["events"].map(func(e: Dictionary) -> String: return e["type"])
	_check("the log has the viewer, the reply, the lookup and its answer, memory_saved (%s)" % [types],
			types.has("viewer") and types.has("reply") and types.has("lookup") and types.has("lookup_answer")
			and types.has("memory_saved"))


func _spoiler_and_quiet() -> void:
	_ms = 0
	var fake := Fake.new(_clock)
	fake.queue_response({"lines": [
		"{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:00:00.0\",\"text\":\"Too early.\",\"priority\":3}",
		"{\"type\":\"remark\",\"id\":\"r0002\",\"at\":\"00:01:00.0\","
			+ "\"text\":\"Beyond what was sent.\",\"priority\":3}",
		"{\"type\":\"remark\",\"id\":\"r0003\",\"at\":\"00:00:16.0\",\"text\":\"Fine.\",\"priority\":2}",
		"not json at all",
		"{\"type\":\"none\"}"]})
	var s := _session(fake)
	var shown: Array = []
	s.toast_show.connect(func(t: Dictionary) -> void: shown.append(t))
	_play(s, 0.0, 20.0)
	var st: Dictionary = s.stats()
	_check("spoiler check: at not later than now, and later than the last cue sent, dropped (%s)" % [st],
			st["spoiler"] == 2 and st["malformed"] == 1)
	_check("the good one shown at its time", shown.size() == 1 and shown[0]["id"] == "r0003")
	s.stop()
	_ms = 0
	fake = Fake.new(_clock)
	fake.queue_response({"lines": [
		"{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:00:09.0\",\"text\":\"A two.\",\"priority\":2}",
		"{\"type\":\"remark\",\"id\":\"r0002\",\"at\":\"00:00:20.0\",\"text\":\"A three.\",\"priority\":3}"]})
	s = _session(fake, {"settings": {"chattiness": "quiet"}})
	shown.clear()
	s.toast_show.connect(func(t: Dictionary) -> void: shown.append(t))
	_play(s, 0.0, 25.0)
	_check("quiet: only the priority-3 remark", shown.size() == 1 and shown[0]["id"] == "r0002"
			and s.stats()["quiet"] == 1)
	_check("quiet goes in the settings block", (fake.requests[0]["turns"][-1]["text"] as String).contains(
			"chattiness=\"quiet\""))
	_play(s, 25.0, 30.0)
	var n_before := fake.requests.size()
	s.set_chattiness("chatty")
	s.feedback("r0002", "good")
	s.feedback("r9999", "good")
	_play(s, 30.0, 90.0)
	var t2: String = fake.requests[n_before]["turns"][-1]["text"] if fake.requests.size() > n_before else ""
	_check("a chattiness change and feedback with the remark's text go in the next turn",
			t2.contains("chattiness=\"chatty\"")
			and t2.contains("<feedback kind=\"good\" id=\"r0002\">A three.</feedback>")
			and not t2.contains("r9999"))
	s.stop()


func _question_waits() -> void:
	_ms = 0
	var fake := Fake.new(_clock)
	fake.queue_response({"lines": ["{\"type\":\"none\"}", "{\"type\":\"none\"}"], "first_ms": 2000, "between_ms": 3000})
	fake.queue_response({"lines": ["{\"type\":\"reply\",\"text\":\"That's Councillor Hobbs.\"}"], "first_ms": 800})
	var s := _session(fake)
	var shown: Array = []
	s.toast_show.connect(func(t: Dictionary) -> void: shown.append(t))
	_play(s, 0.0, 1.0)
	s.viewer_said("Who is that?", 1.0)
	_check("the transcript shows at once", shown.size() == 1 and shown[0]["kind"] == "transcript")
	_play(s, 1.0, 4.0)
	_check("the question waits while the trigger call streams", fake.requests.size() == 1)
	_play(s, 4.0, 7.0)
	_check("and goes as soon as it finishes", fake.requests.size() == 2)
	var r0: Array = fake.requests[0]["turns"]
	var r1: Array = fake.requests[1]["turns"]
	_check("on the same thread, after the finished turn", r1.size() == 3 and r1[0] == r0[0]
			and r1[1]["role"] == "assistant" and (r1[2]["text"] as String).contains("Who is that?"))
	_play(s, 7.0, 9.0)
	_check("the reply replaces the transcript", shown.size() == 2 and shown[1]["kind"] == "reply"
			and shown[1]["text"] == "That's Councillor Hobbs.")
	s.stop()


func _failures_and_off() -> void:
	_ms = 0
	var fake := Fake.new(_clock)
	fake.queue_response({"lines": ["{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:00:20.0\",\"text\":\"Half.\"}"],
		"error": "network", "first_ms": 500})
	fake.queue_response({"lines": ["{\"type\":\"none\"}"]})
	var s := _session(fake)
	var shown: Array = []
	s.toast_show.connect(func(t: Dictionary) -> void: shown.append(t))
	_play(s, 0.0, 30.0)
	_check("after a failure no call until the next trigger", fake.requests.size() == 1)
	_check("the broken response's remark withdrawn", shown.is_empty())
	_play(s, 30.0, 40.0)
	_check("then one, from the same place, with the failed turn's settings again", fake.requests.size() == 2
			and fake.requests[1]["turns"].size() == 1
			and (fake.requests[1]["turns"][0]["text"] as String).contains("[00:00:04.0] MARGERY")
			and (fake.requests[1]["turns"][0]["text"] as String).contains("<settings "))
	s.stop()
	_ms = 0
	fake = Fake.new(_clock)
	fake.queue_response({"lines": ["{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:00:20.0\",\"text\":\"Hm.\"}"],
		"error": "refusal", "first_ms": 300})
	fake.queue_response({"lines": [], "error": "auth", "status": 401})
	s = _session(fake)
	shown.clear()
	var offs: Array = []
	s.toast_show.connect(func(t: Dictionary) -> void: shown.append(t))
	s.off.connect(func(r: String) -> void: offs.append(r))
	_play(s, 0.0, 40.0)
	_check("a refusal: its remark withdrawn, its cues not resent", s.stats()["refusals"] == 1
			and fake.requests.size() == 2 and not (fake.requests[1]["turns"][0]["text"] as String).contains(
			"[00:00:04.0]"))
	_check("auth: off, with a notice", offs == ["auth"] and not s.active and shown.size() == 1
			and shown[0]["kind"] == "notice")
	_play(s, 40.0, 120.0)
	_check("and no more calls", fake.requests.size() == 2)
	s.stop()
	_ms = 0
	fake = Fake.new(_clock)
	s = _session(fake, {"settings": {"credit": 1.0, "month_spent": 1.0}})
	offs.clear()
	s.off.connect(func(r: String) -> void: offs.append(r))
	_play(s, 0.0, 5.0)
	_check("credit used up: off before any call", offs == ["credits"] and fake.requests.is_empty())
	s.stop()


func _considerate() -> void:
	_ms = 0
	var fake := Fake.new(_clock)
	fake.queue_response({"lines": [], "first_ms": 0, "tail_ms": 0, "usage": USAGE_COMPANION})
	var s := _session(fake, {"settings": {"seen_only": true, "strict_silence": true}})
	_play(s, 0.0, 5.0)
	_check("strict silence in first line", s.scheduler.blocked and fake.requests.is_empty())
	s.scheduler.add_reply("Wait")
	_check("no interruption", s.scheduler.current().is_empty())
	_play(s, 5.0, 7.0)
	_check("reply waits for gap", s.scheduler.current().get("text", "") == "Wait")
	_play(s, 7.0, 9.0)
	_check("next line hides reply", s.scheduler.current().is_empty())
	var first := str(fake.requests)
	_check("only completed lines", "Who has been" in first and "Nobody touches" not in first)
	_check("per-programme cost", is_equal_approx(s.estimate().cost, COST_COMPANION))
	s.seek(30.0)
	_play(s, 30.0, 38.0)
	var turn := str(fake.requests.back())
	_check("no skipped or unfinished lines", "racing pages" in turn and "marrow" not in turn and "gardening" not in turn)
	s.seek(0.0)
	_check("rewind clears conversation and cancels pending reply", s.thread().is_empty() and not fake.cancelled.is_empty())
	s.stop()
	var normal := _session(Fake.new(_clock))
	normal.tick(0.0, true, 2.0)
	_check("2x advances the request horizon", is_equal_approx(normal.planner.sent_to, normal.planner.lookahead * 2.0))
	_check("2x spacing in playback seconds", is_equal_approx(normal.scheduler.spacing(), 16.0))
	normal.tick(1.0, true, 0.5)
	_check("half speed spacing", is_equal_approx(normal.scheduler.spacing(), 4.0))
	normal.stop()


func _full_episode() -> void:
	_clean(ROOT + "ledger/")
	_ms = 0
	var fake := Fake.new(_clock)
	var n := [0]
	fake.responder = func(req: Dictionary) -> Dictionary:
		var text: String = req["turns"][-1]["text"]
		if text.contains("<viewer_said"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"That's Councillor Hobbs, the one with the clipboard.\"}"],
				"first_ms": 1200, "usage": USAGE_QUESTION}
		var lines: Array = []
		var body := text.substr(text.rfind("<subtitles>")) if text.contains("<subtitles>") else ""
		var k := 0
		for l in body.split("\n"):
			if not l.begins_with("["):
				continue
			k += 1
			if k % 3 != 1:
				continue
			var at := Subtitles.parse_time(l.substr(1, 10)) + 3.2
			n[0] += 1
			lines.append(("{\"type\":\"remark\",\"id\":\"r%04d\",\"at\":\"%s\","
					+ "\"text\":\"Remark %d on %s\",\"priority\":%d}") % [n[0], Subtitles.format_time(at), n[0],
					l.substr(13, 20).replace("\"", ""), 1 + n[0] % 3])
		if lines.is_empty():
			lines.append("{\"type\":\"none\"}")
		return {"lines": lines, "first_ms": 1500, "between_ms": 300, "usage": USAGE_COMPANION}
	var s := _session(fake)
	var on_screen := [""]
	var problems: Array = []
	var shown: Array = []
	var pos := [0.0]
	s.toast_show.connect(func(t: Dictionary) -> void:
		if on_screen[0] != "" and t["kind"] == "remark":
			problems.append("two at once: %s over %s" % [t["id"], on_screen[0]])
		if t["kind"] == "remark":
			shown.append(t)
			if float(t["at"]) > pos[0] + 0.001:
				problems.append("%s before its time" % t["id"])
		on_screen[0] = t["id"])
	s.toast_hide.connect(func(id: String) -> void:
		if on_screen[0] == id:
			on_screen[0] = "")
	s.stats_changed.connect(func() -> void: pass)
	var segments := [[0.0, 180.0, true], [180.0, 180.0, false], [180.0, 240.0, true]]
	for seg: Array in segments:
		_play_tracked(s, seg[0], seg[1], seg[2], pos, 20.0 if not seg[2] else 0.0)
	s.viewer_said("Who's that with the clipboard?", 240.0)
	_play_tracked(s, 240.0, 360.0, true, pos)
	s.seek(520.0)
	_play_tracked(s, 520.0, 560.0, true, pos)
	_play_tracked(s, 540.0, 600.0, true, pos)
	var log: Dictionary = s.stop()
	var st: Dictionary = s.stats()
	_check("no problems on screen (%s)" % [problems], problems.is_empty())
	_check("remarks shown (%d of %d; %s)" % [shown.size(), st["remarks"], st], shown.size() >= 15)
	_check("never shown twice", shown.map(func(t: Dictionary) -> String: return t["id"]).size()
			== _unique(shown.map(func(t: Dictionary) -> String: return t["id"])))
	# Append-only: each request's turns begin with the previous request's turns and its answer.
	var append_only := true
	var prev: Array = []
	for r: Dictionary in fake.requests:
		var turns: Array = r["turns"]
		var grow := 1 if prev.is_empty() else 2
		append_only = append_only and turns.size() == prev.size() + grow and turns.slice(0, prev.size()) == prev
		append_only = append_only and turns[-1]["role"] == "user" and (grow == 1 or turns[-2]["role"] == "assistant")
		append_only = append_only and r["system"] == ["fixed voice", "notes"] and r["model"] == "claude-opus-5-5"
		append_only = append_only and r["effort"] == "low"
		prev = turns
	_check("every request is the previous thread plus one user turn", append_only)
	var thread: Array = s.thread()
	var roles_ok := true
	for i in thread.size():
		roles_ok = roles_ok and thread[i]["role"] == ("user" if i % 2 == 0 else "assistant")
	_check("the thread alternates user and assistant", roles_ok and thread.size() == fake.requests.size() * 2)
	var skipped_sent := 0
	var seen_lines := {}
	var dup_lines := 0
	for r: Dictionary in fake.requests:
		var t: String = r["turns"][-1]["text"]
		if t.contains("skipped=\"true\""):
			skipped_sent += 1
		for l in t.split("\n"):
			if l.begins_with("["):
				dup_lines += 1 if seen_lines.has(l) else 0
				seen_lines[l] = true
	_check("one skipped chunk for the seek forward (%d)" % skipped_sent, skipped_sent == 1)
	_check("no subtitle line sent twice, and every one sent (%d of %d)" % [seen_lines.size(), _subs.cues.size()],
			dup_lines == 0 and seen_lines.size() == _subs.cues.size())
	# The session log on disk.
	var path: String = ROOT + "sessions/" + s.session_id + ".json"
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check("the log is on disk", typeof(disk) == TYPE_DICTIONARY)
	if typeof(disk) == TYPE_DICTIONARY:
		_check("the memory code's fields", disk["id"] == s.session_id and disk["wrapped_up"] == false
				and disk["show_key"] == "the-allotment" and disk["title"] == "The Allotment 1x01 The Marrow"
				and int(disk["series"]) == 1 and int(disk["episode"]) == 1 and float(disk["duration"]) == 600.0
				and disk["programme"].begins_with("The Allotment") and float(disk["ended"]) > 0.0
				and float(disk["position"]) >= 599.0)
		var shown_events: Array = disk["events"].filter(func(e: Dictionary) -> bool:
			return e["type"] == "remark" and e["shown"])
		_check("every shown remark in the log, with its time and text", shown_events.size() == shown.size()
				and shown_events.all(func(e: Dictionary) -> bool: return e.has("at") and e.has("text")))
		var replied: bool = disk["events"].any(func(e: Dictionary) -> bool: return e["type"] == "reply")
		_check("the viewer's question and the reply", disk["events"].any(_asked) and replied)
	# The ledger, by hand.
	var calls := fake.requests.size()
	var questions := 1
	var companions := calls - questions
	var month := Ledger.month_of(UNIX0)
	var led := Ledger.new(ROOT + "ledger/")
	var mt := led.month_totals(month, 100.0)
	var want_cost := companions * COST_COMPANION + questions * COST_QUESTION
	_check("%d calls (%d companion, 1 question) in the month's ledger (%d)" % [calls, companions, mt["calls"]],
			mt["calls"] == calls and mt["by_type"]["companion"]["calls"] == companions
			and mt["by_type"]["question"]["calls"] == 1 and companions >= 10 and companions <= 18)
	_check("tokens: %d x 120 + 60 input, %d x 80 + 50 output" % [companions, companions],
			mt["input"] == companions * 120 + 60 and mt["output"] == companions * 80 + 50
			and mt["cache_write"] == companions * 400 + 200 and mt["cache_read"] == companions * 6000 + 6500)
	_check("estimated cost %d x $0.005280 + $0.003540 = $%.6f (%.6f)" % [companions, want_cost, mt["cost"]],
			absf(mt["cost"] - want_cost) < 1e-9)
	_check("share of a 100 dollar credit", absf(mt["credit_share"] - want_cost / 100.0) < 1e-12)
	_check("per provider", mt["by_provider"]["fake"]["calls"] == calls)
	_check("latency 1500 ms on companion calls, 1200 on the question",
			absf(mt["avg_latency_ms"] - (companions * 1500.0 + 1200.0) / calls) < 0.001)
	_check("remarks returned and shown in the ledger match the session", mt["remarks_returned"] == st["remarks"]
			and mt["remarks_shown"] == shown.size())
	var pt := led.programme_totals("e123")
	_check("programme totals the same", pt["calls"] == calls and absf(pt["cost"] - want_cost) < 1e-9)
	_check("the session's own usage totals", absf(st["usage"]["cost"] - want_cost) < 1e-9)
	var recs := led.read_month(month)
	_check("each record has provider, model, effort, call type and film time", recs.all(_record_ok))
	_check("Haiku above 100,000 prompt tokens costs more", Ledger.cost("claude-haiku-5-5", {"input": 100001})
			> 5.0 * Ledger.cost("claude-haiku-5-5", {"input": 100000}) * 0.99)
	_check("a one-hour cache write costs 2x input", is_equal_approx(Ledger.cost("claude-sonnet-5-5",
			{"cache_write": 1000000, "cache_write_1h": 1000000}), 4.0))


func _play_tracked(s: RefCounted, from: float, to: float, playing: bool, pos: Array, wall_seconds := 0.0) -> void:
	if not playing:
		for k in int(wall_seconds * 10.0):
			pos[0] = from
			s.tick(from, false)
			_ms += 100
		return
	var steps := int(round((to - from) * 10.0))
	for k in steps + 1:
		pos[0] = from + k * 0.1
		s.tick(pos[0], true)
		if k < steps:
			_ms += 100


static func _record_ok(r: Dictionary) -> bool:
	return (r["provider"] == "fake" and r["model"] == "claude-opus-5-5" and r["effort"] == "low"
			and r.has("film_s") and r.has("call_type") and r.has("latency_ms"))


static func _asked(e: Dictionary) -> bool:
	return e["type"] == "viewer" and e["text"] == "Who's that with the clipboard?" and float(e["at"]) == 240.0


static func _unique(a: Array) -> int:
	var d := {}
	for x: Variant in a:
		d[x] = true
	return d.size()


static func _clean(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_clean(dir.path_join(d))
	DirAccess.remove_absolute(dir)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
