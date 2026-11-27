extends SceneTree

## The companion's toast scheduler (scripts/companion/companion_scheduler.gd; docs/companion.md): a remark held until
## its time; late ones dropped; display time from length; never two at once and the spacing between remarks, scaled
## by chattiness and by a shush; overlap settled by moving a little later or by priority, a tie keeping the first;
## short remarks nudged into a nearby silence, long ones waiting for a silence with room or shown at their own time
## past the limit; a seek discarding what is outside the new position; remark ids (a duplicate only when id and text
## match; a reused id renumbered); replies and other toasts bypassing the gaps; dismiss and discard.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_scheduler.gd

const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Scheduler := preload("res://scripts/companion/companion_scheduler.gd")

var _failures := 0
var _checks := 0
var _shown: Array = []
var _hidden: Array = []
var _done: Array = []


func _init() -> void:
	_run.call_deferred()


func _make(subs: RefCounted = null) -> RefCounted:
	var s := Scheduler.new(subs)
	_shown.clear()
	_hidden.clear()
	_done.clear()
	s.show.connect(func(t: Dictionary) -> void: _shown.append(t))
	s.hide.connect(func(id: String) -> void: _hidden.append(id))
	s.remark_done.connect(func(id: String, o: String) -> void: _done.append([id, o]))
	return s


## Plays from `from` to `to` (wall clock = film clock), returning the shown toasts' [id, position].
func _play(s: RefCounted, from: float, to: float) -> Array:
	var out := []
	for k in int(round((to - from) * 10.0)) + 1:
		var t := snappedf(from + k * 0.1, 0.1)
		var n := _shown.size()
		s.tick(t, true, t)
		for i in range(n, _shown.size()):
			out.append([_shown[i]["id"], t])
	return out


static func _r(id: String, at: float, text := "A remark.", priority := 2) -> Dictionary:
	return {"id": id, "at": at, "text": text, "priority": priority}


func _run() -> void:
	# Held, shown, hidden.
	var s := _make()
	_check("queued", s.add_remark(_r("r0001", 10.0), 0.0)["outcome"] == "queued")
	var got := _play(s, 0.0, 9.9)
	_check("held until its time", got.is_empty())
	got = _play(s, 10.0, 10.0)
	_check("shown at its time", got == [["r0001", 10.0]] and _shown[0]["kind"] == "remark"
			and _shown[0]["dismissible"] and _shown[0]["seconds"] == Scheduler.MIN_SECONDS)
	_play(s, 10.1, 15.0)
	_check("hidden after its display time", _hidden == ["r0001"] and s.current().is_empty())
	_check("shown reported", _done == [["r0001", "shown"]])
	# Length.
	_check("display time: minimum for a short line", Scheduler.display_seconds("Short.") == Scheduler.MIN_SECONDS)
	var long_text := "x".repeat(280)
	_check("display time: lead + characters / rate", is_equal_approx(Scheduler.display_seconds(long_text),
			Scheduler.READING_LEAD + 280.0 / Scheduler.READING_CPS))
	_check("display time: capped", Scheduler.display_seconds("x".repeat(5000)) == Scheduler.MAX_SECONDS)
	# Late.
	s = _make()
	_check("more than 3 s late: dropped", s.add_remark(_r("r0001", 15.0), 20.0)["outcome"] == "late"
			and s.stats["late"] == 1)
	_check("2 s late: queued", s.add_remark(_r("r0002", 18.0), 20.0)["outcome"] == "queued")
	_check("and shown at once", _play(s, 20.0, 20.0) == [["r0002", 20.0]])
	# Overlap and spacing.
	s = _make()
	s.add_remark(_r("a", 30.0), 0.0)
	_check("too close and too far to move: the lower priority loses",
			s.add_remark(_r("b", 33.0, "B", 1), 0.0)["outcome"] == "overlap")
	_check("an equal priority loses to the one already planned",
			s.add_remark(_r("c", 32.5, "C", 2), 0.0)["outcome"] == "overlap")
	_check("close enough to move up to 4 s later: kept", s.add_remark(_r("d", 34.5, "D", 1), 0.0)["outcome"]
			== "queued")
	_check("a higher priority displaces the planned one it overlaps", s.add_remark(_r("e", 29.0, "E", 3), 0.0)
			["outcome"] == "queued" and _done.has(["a", "overlap"]) and s.pending_count() == 2)
	got = _play(s, 28.0, 60.0)
	_check("never two at once, at least 8 s apart (%s)" % [got], got == [["e", 29.0], ["d", 38.0]])
	s = _make()
	s.add_remark(_r("a", 30.0), 0.0)
	s.add_remark(_r("b", 38.0, "B", 1), 0.0)
	s.add_remark(_r("c", 31.0, "C", 3), 0.0)
	_check("a winner overlapping two planned ones drops both", s.pending_count() == 1 and _done.has(["a", "overlap"])
			and _done.has(["b", "overlap"]))
	s = _make()
	s.set_chattiness("chatty")
	s.add_remark(_r("a", 30.0), 0.0)
	_check("chatty: spacing 4.8 s", s.add_remark(_r("b", 35.0, "B", 1), 0.0)["outcome"] == "queued"
			and is_equal_approx(s.spacing(), 4.8))
	s.set_chattiness("quiet")
	_check("quiet: spacing 12 s", is_equal_approx(s.spacing(), 12.0))
	s.set_chattiness("talkative")
	s.shush(0.0)
	_check("shush doubles it for a while", is_equal_approx(s.spacing(), 16.0))
	s.tick(200.0, true, 200.0)
	_check("and wears off", is_equal_approx(s.spacing(), 8.0))
	s = _make()
	s.add_remark(_r("a", 10.0, "A long remark that stays up. ".repeat(4)), 0.0)
	s.add_remark(_r("b", 30.0), 0.0)
	got = _play(s, 9.0, 40.0)
	_check("a long remark's display time keeps the next one off (%s)" % [got], got.size() == 2
			and got[1][1] == 30.0 and _hidden[0] == "a")
	# Gaps.
	var subs := Subtitles.new()
	subs.parse("1\n00:00:00,000 --> 00:00:05,000\nA\n\n2\n00:00:05,500 --> 00:00:10,000\nB\n\n"
			+ "3\n00:00:11,000 --> 00:00:20,000\nC\n\n4\n00:00:30,000 --> 00:00:40,000\nD\n\n"
			+ "5\n00:00:40,500 --> 00:01:20,000\nE\n\n6\n00:01:21,000 --> 00:01:30,000\nF\n")
	s = _make(subs)
	s.add_remark(_r("g1", 10.2, "In a gap."), 0.0)
	s.add_remark(_r("g2", 18.0, "Near a gap."), 0.0)
	s.add_remark(_r("g3", 45.0, "Mid-speech, no gap near."), 0.0)
	got = _play(s, 0.0, 60.0)
	_check("a remark in a silence stays; one 2 s before a silence moves into it; one in long speech stays (%s)"
			% [got], str(got) == str([["g1", 10.2], ["g2", 20.3], ["g3", 45.0]]))
	s = _make(subs)
	var para := "A short paragraph that needs a quiet stretch to be read in, so it waits for one. ".repeat(2)
	s.add_remark(_r("l1", 12.0, para), 0.0)
	got = _play(s, 0.0, 25.0)
	_check("a long remark waits for the next silence with room (%s)" % [got], str(got) == str([["l1", 20.3]]))
	s = _make(subs)
	s.add_remark(_r("l2", 42.0, para), 0.0)
	got = _play(s, 40.0, 50.0)
	_check("with no such silence within 25 s it is shown at its own time (%s)" % [got], got == [["l2", 42.0]])
	# Seek.
	s = _make()
	s.add_remark(_r("s1", 100.0), 0.0)
	s.add_remark(_r("s2", 200.0), 0.0)
	s.add_remark(_r("s3", 300.0), 0.0)
	s.seek(150.0)
	_check("seek: before the position and far ahead discarded", s.pending_count() == 1
			and _done.has(["s1", "seek"]) and _done.has(["s3", "seek"]))
	got = _play(s, 150.0, 200.0)
	_check("the one in range still shows", got == [["s2", 200.0]])
	s.seek(190.0)
	_check("a remark on screen is hidden by a seek", _hidden.has("s2"))
	_check("and never shown twice", s.add_remark(_r("s2", 200.0), 190.0)["outcome"] == "duplicate"
			and _play(s, 190.0, 210.0).is_empty())
	# Ids.
	s = _make()
	s.add_remark(_r("r0007", 10.0, "One."), 0.0)
	_check("same id and text: a duplicate", s.add_remark(_r("r0007", 50.0, "One."), 0.0)["outcome"] == "duplicate")
	var re: Dictionary = s.add_remark(_r("r0007", 50.0, "Two."), 0.0)
	_check("same id, new text: the next free number (%s)" % re["id"], re["outcome"] == "queued"
			and re["id"] == "r0008" and s.stats["renumbered"] == 1)
	_check("and sent again, that is a duplicate", s.add_remark(_r("r0007", 90.0, "Two."), 0.0)["outcome"]
			== "duplicate")
	_check("no id: numbered", s.add_remark(_r("", 120.0, "Three."), 0.0)["id"] == "r0009")
	_check("a model id ahead is respected", s.add_remark(_r("r0020", 140.0, "Four."), 0.0)["id"] == "r0020"
			and s.add_remark(_r("r0020", 160.0, "Five."), 0.0)["id"] == "r0021")
	# Replies and other toasts.
	s = _make()
	s.add_remark(_r("a", 10.0, "x".repeat(140)), 0.0)
	s.add_remark(_r("b", 21.0), 0.0)
	_play(s, 10.0, 11.0)
	var tid: String = s.add_toast("transcript", "Who is that?")
	_check("a transcript replaces the remark on screen at once", _hidden.has("a") and s.current()["id"] == tid)
	var rid: String = s.add_reply("That's Des, the neighbour.")
	_check("a reply replaces the transcript", s.current()["id"] == rid and s.current()["kind"] == "reply")
	s.add_toast("lookup_pending", "Looking that up…")
	_check("a reply is not replaced by another toast", s.current()["id"] == rid)
	_play(s, 11.1, 15.5)
	_check("the waiting toast follows when the reply ends", s.current().get("kind", "") == "lookup_pending")
	s.dismiss(s.current()["id"])
	_check("dismiss hides it", s.current().is_empty())
	s = _make()
	s.add_remark(_r("w", 20.0), 0.0)
	s.tick(19.0, true, 19.0)
	s.add_reply("x".repeat(200))
	got = _play(s, 19.0, 30.0)
	_check("a remark whose slot is taken past 3 s is dropped, crowded (%s)" % [got], got.is_empty()
			and _done.has(["w", "crowded"]))
	s = _make()
	s.add_remark(_r("p", 20.0), 0.0)
	s.add_remark(_r("q", 40.0), 0.0)
	s.dismiss("p")
	s.discard(["q"])
	_check("dismiss and discard pending remarks", s.pending_count() == 0 and _done.has(["p", "dismissed"])
			and _done.has(["q", "withdrawn"]))
	print("test_companion_scheduler: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
