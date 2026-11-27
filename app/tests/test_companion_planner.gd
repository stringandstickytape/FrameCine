extends SceneTree

## The companion's trigger planner (scripts/companion/companion_planner.gd; docs/companion.md) over a scripted
## play / pause / seek timeline: the first call at the start, about one call per chunk of film, chunks that join up
## with no cue sent twice, nothing while paused or busy, a seek forward sending the skipped cues once marked as
## skipped, a seek back sending nothing new, a resumed start counted as a skip, a silent stretch passed over, a
## failure rolled back and retried at the next trigger (or after retry-after), adaptive lookahead (up at once, down
## gently, raised by lateness, within bounds) and chunk size (smaller in dense dialogue).
## godot --headless --xr-mode off --path app --script res://tests/test_companion_planner.gd

const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Planner := preload("res://scripts/companion/companion_planner.gd")

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


## A cue every `every` seconds lasting `length`, from `from` to `to`.
static func _subs(from: float, to: float, every: float, length: float) -> RefCounted:
	var text := ""
	var n := 1
	var t := from
	while t < to:
		text += "%d\n%s --> %s\nLine %d\n\n" % [n, _srt(t), _srt(t + length), n]
		n += 1
		t += every
	var s := Subtitles.new()
	s.parse(text)
	return s


static func _srt(s: float) -> String:
	return Subtitles.format_time(s).replace(".", ",") + "00"


## Plays from `from` to `to` in steps; returns the triggers.
func _drive(p: RefCounted, from: float, to: float, playing := true, busy := false) -> Array:
	var out := []
	var t := from
	while t <= to + 0.0001:
		var trig: Dictionary = p.tick(t, playing, busy, int(t * 1000.0))
		if not trig.is_empty():
			out.append(trig)
		t += 0.5
	return out


func _run() -> void:
	var subs := _subs(0.0, 600.0, 5.0, 3.0)
	var p := Planner.new(subs)
	var first: Dictionary = p.tick(0.0, true, false, 0)
	_check("the first call at once: 0 to now + 30", not first.is_empty() and first["from"] == 0.0
			and first["to"] == 30.0 and first["skipped_to"] == -1.0)
	_check("chunk size from dense dialogue (60%% speech): %.1f s" % p.chunk_seconds, p.chunk_seconds > 28.0
			and p.chunk_seconds < 35.0)
	var trigs := _drive(p, 0.5, 120.0)
	_check("about one call per chunk over two minutes (%d)" % trigs.size(), trigs.size() == 3)
	var prev_to := 30.0
	var joined := true
	for t: Dictionary in trigs:
		joined = joined and is_equal_approx(t["from"], prev_to) and t["to"] > t["from"]
		prev_to = t["to"]
	_check("each chunk starts where the last ended", joined)
	_check("each call sends up to now + lookahead", is_equal_approx(trigs[0]["to"], trigs[0]["now"] + 30.0))
	_check("no calls while paused", _drive(p, 120.0, 200.0, false).is_empty() and p.sent_to == prev_to)
	_check("no calls while busy", _drive(p, 120.0, 160.0, true, true).is_empty())
	# Seek forward from 160 to 300.
	var before: float = p.sent_to
	p.seek(300.0)
	var sk: Dictionary = p.tick(300.0, true, false, 300000)
	_check("seek forward: a call at once with the skipped cues (%s)" % [sk], not sk.is_empty()
			and is_equal_approx(sk["skipped_from"], before) and sk["skipped_to"] == 300.0 and sk["from"] == 300.0
			and sk["to"] == 330.0)
	_check("the skipped stretch is not sent again", _drive(p, 300.5, 310.0).is_empty())
	# Seek back to 250: nothing new until the position catches up.
	p.seek(250.0)
	var back := _drive(p, 250.0, 300.0)
	_check("seek back: nothing new for a while", back.is_empty())
	var caught := _drive(p, 300.5, 340.0)
	_check("calls resume once past what was sent, from where it ended (%s)" % [caught], caught.size() == 1
			and caught[0]["from"] == 330.0 and caught[0]["skipped_to"] == -1.0)
	# A silent stretch: no cues after 600.
	var quiet := Planner.new(_subs(0.0, 40.0, 5.0, 3.0))
	quiet.tick(0.0, true, false, 0)
	var q := _drive(quiet, 0.5, 300.0)
	_check("a stretch with no cues makes no calls (%d)" % q.size(), q.size() == 1)
	_check("chunk size larger in a quiet stretch (%.1f s)" % quiet.chunk_seconds, quiet.chunk_seconds > 40.0)
	# A resumed start.
	var r := Planner.new(subs)
	var rs: Dictionary = r.tick(200.0, true, false, 0)
	_check("a start at 200 s: the cues before it as skipped", rs["skipped_from"] == 0.0 and rs["skipped_to"] == 200.0
			and rs["from"] == 200.0)
	# Failure.
	var f := Planner.new(subs)
	var t1: Dictionary = f.tick(0.0, true, false, 0)
	f.failed(t1, -1.0, 1000)
	_check("after a failure, nothing until the next trigger", _drive(f, 1.0, 30.5).is_empty())
	var again := _drive(f, 31.0, 40.0)
	_check("then the failed cues go again (%s)" % [again], again.size() == 1 and again[0]["from"] == 0.0)
	var t2: Dictionary = again[0]
	f.failed(t2, 120.0, 40000)
	_check("retry-after holds it longer than the next trigger", _drive(f, 80.0, 159.0).is_empty()
			and _drive(f, 160.0, 161.0).size() == 1)
	var sf := Planner.new(subs)
	sf.tick(0.0, true, false, 0)
	sf.seek(100.0)
	var st: Dictionary = sf.tick(100.0, true, false, 100000)
	sf.failed(st, -1.0, 100000)
	var st2 := _drive(sf, 100.0, 140.0)
	_check("a failed skip goes again, still marked as skipped", st2.size() == 1 and st2[0]["skipped_from"] == 30.0
			and st2[0]["skipped_to"] == 100.0)
	# Adaptive lookahead.
	var a := Planner.new(subs)
	a.record(2000, 3, 0, 20.0)
	_check("the first measured call sets it to a chunk + latency + margin: 35 + 2 + 6 (%.1f)" % a.lookahead,
			is_equal_approx(a.lookahead, 43.0))
	for i in 10:
		a.record(2000, 3, 0, 20.0)
	_check("steady while latency is steady (%.1f)" % a.lookahead, is_equal_approx(a.lookahead, 43.0))
	a.record(30000, 3, 0, 20.0)
	_check("a slow reply raises it at once (%.1f)" % a.lookahead, is_equal_approx(a.lookahead, 71.0))
	a.record(2000, 3, 2, 1.0)
	_check("late remarks raise it further (%.1f)" % a.lookahead, is_equal_approx(a.lookahead, 77.0))
	var stepped := true
	var last: float = a.lookahead
	for i in 30:
		a.record(2000, 3, 0, 60.0)
		stepped = stepped and last - a.lookahead <= Planner.STEP_DOWN + 0.001
		last = a.lookahead
	_check("fast replies with time to spare bring it back down gently (%.1f)" % a.lookahead, stepped
			and is_equal_approx(a.lookahead, 43.0))
	for i in 20:
		a.record(200000, 3, 3, 0.0)
	_check("never above the maximum", a.lookahead == Planner.MAX_LOOKAHEAD)
	var b := Planner.new(subs)
	for i in 30:
		b.record(100, 3, 0, 40.0)
	_check("never below a chunk + margin (%.1f)" % b.lookahead, is_equal_approx(b.lookahead, 41.1))
	_check("state()", b.state().has("lookahead") and b.state().has("chunk_seconds"))
	print("test_companion_planner: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
