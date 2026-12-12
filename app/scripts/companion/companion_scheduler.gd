extends RefCounted

## The companion's toast scheduler (docs/companion.md; design 7). One toast slot: never two toasts at once.
##
## Remarks wait for the film to reach them; everything else (replies, the transcript of what the viewer said, "looking
## that up", notices) is shown at once and bypasses the gap rule. The rules for remarks:
##   - Late: one that arrives more than LATE_SECONDS after its time is dropped and counted.
##   - Length: a toast stays up READING_LEAD + characters / READING_CPS seconds, MIN_SECONDS to MAX_SECONDS.
##   - Gaps: a short remark whose time falls in dialogue moves into a silence that starts within NUDGE_SECONDS after
##     it. A long one (display over LONG_SECONDS) waits for the next silence with room for BIG_ENOUGH of its display
##     time, or a scene break (a silence of SCENE_GAP), within LONG_WAIT; when there is none it is SHOWN ANYWAY at its
##     own time (the model timed it for that moment, and the viewer can dismiss it). Remarks only ever move later:
##     earlier would show it before what it refers to.
##   - Crowding: from one remark appearing to the next at least SPACING seconds, scaled by the chattiness
##     (SPACING_SCALE) and doubled for SHUSH_SECONDS of film after a "shush". A remark that would overlap another
##     first moves up to SHIFT_LIMIT later; if it still overlaps, the higher priority wins (a tie keeps the one already
##     planned) and the loser is dropped. Nothing is dropped for its priority alone. A toast on screen is never
##     displaced by a remark. A remark whose slot is taken by a reply when its time comes waits up to LATE_SECONDS,
##     then is dropped ("crowded").
##   - Seek: pending remarks before the new position or more than KEEP_AHEAD after it are dropped; a remark on screen
##     is hidden. A remark is never shown twice.
##   - Ids (design 5.3, "Remark ids"): a remark is a duplicate only when its id AND its text have been seen. A seen id
##     with new text, or no id, gets the next free number ("r%04d" after the highest seen).
## Display time runs on the wall clock (a toast stays readable while the film is paused); remark times are film time.
##
##   var s := preload("res://scripts/companion/companion_scheduler.gd").new(subtitles)   (null subtitles: no gaps)
##   s.add_remark({id, at, text, priority}, position_s) -> {id (as given or renumbered), outcome:
##       "queued" | "late" | "duplicate" | "overlap"}
##   s.add_reply(text, extra := {}) -> toast id; s.add_toast(kind, text, extra := {}) -> toast id  (transcript |
##       lookup_pending | notice); extra: more fields on the toast (closing, stays)
##   s.tick(position_s, playing, wall_s), s.seek(position_s), s.dismiss(id), s.discard(ids), s.shush(position_s),
##   s.set_chattiness("quiet" | "talkative" | "chatty"), s.current() -> the toast on screen or {}, s.pending_count()
##   signal show(toast)   toast: {id, kind: remark|reply|transcript|lookup_pending|notice, text, seconds,
##                        dismissible} (+ at and priority for a remark)
##   signal hide(id)
##   signal remark_done(id, outcome)  a queued remark's end: "shown", "overlap" (displaced by a higher priority),
##                        "crowded", "seek", "dismissed", "withdrawn" (discard())
##   stats: {received, shown, late, duplicate, renumbered, overlap, crowded, seek, dismissed}

signal show(toast: Dictionary)
signal hide(id: String)
signal remark_done(id: String, outcome: String)

const READING_CPS := 14.0
const READING_LEAD := 1.5
const MIN_SECONDS := 4.0
const MAX_SECONDS := 30.0
const SPACING := 8.0
const SPACING_SCALE := {"quiet": 1.5, "talkative": 1.0, "chatty": 0.6}
const LATE_SECONDS := 3.0
const MIN_GAP := 1.0
const NUDGE_SECONDS := 3.0
## Lead into a silence after the line before it ends.
const GAP_LEAD := 0.3
const LONG_SECONDS := 7.0
const BIG_ENOUGH := 0.6
const SCENE_GAP := 6.0
const LONG_WAIT := 25.0
const SHIFT_LIMIT := 4.0
const KEEP_AHEAD := 90.0
const SHUSH_SECONDS := 120.0
const SHUSH_SCALE := 2.0
const KINDS: Array[String] = ["remark", "reply", "transcript", "lookup_pending", "notice"]

var stats := {"received": 0, "shown": 0, "late": 0, "duplicate": 0, "renumbered": 0, "overlap": 0, "crowded": 0,
	"seek": 0, "dismissed": 0}
var chattiness := "talkative"
var _gaps: Array[Dictionary] = []
var _pending: Array[Dictionary] = []
var _urgent: Array[Dictionary] = []
var _current := {}
var _seen := {}
var _ids := {}
var _shown := {}
var _max_num := 0
var _last_remark_pos := -INF
var _shush_until := -INF
var _position := 0.0
var speed := 1.0
var strict := false
var blocked := false
var _wall := 0.0
var _seq := 0
static var _id_re: RegEx


func _init(subtitles: RefCounted = null) -> void:
	if subtitles != null:
		_gaps = subtitles.gaps(MIN_GAP)


static func display_seconds(text: String) -> float:
	return clampf(READING_LEAD + text.length() / READING_CPS, MIN_SECONDS, MAX_SECONDS)


func spacing() -> float:
	var s: float = speed * SPACING * float(SPACING_SCALE.get(chattiness, 1.0))
	return s * SHUSH_SCALE if _position < _shush_until else s


func set_chattiness(c: String) -> void:
	if SPACING_SCALE.has(c):
		chattiness = c


func shush(position_s: float) -> void:
	_shush_until = position_s + SHUSH_SECONDS


func current() -> Dictionary:
	return _current


func pending_count() -> int:
	return _pending.size()


func add_remark(r: Dictionary, position_s: float) -> Dictionary:
	_position = position_s
	stats["received"] += 1
	var text := str(r.get("text", "")).strip_edges()
	var id := str(r.get("id", "")).strip_edges()
	var key := id + "\n" + text
	if id != "" and _seen.has(key):
		stats["duplicate"] += 1
		return {"id": id, "outcome": "duplicate"}
	if id != "":
		_seen[key] = true
	if id == "" or _ids.has(id):
		if id != "":
			stats["renumbered"] += 1
		id = _next_id()
		_seen[id + "\n" + text] = true
	_note_id(id)
	var at := float(r.get("at", position_s))
	if at < position_s - LATE_SECONDS:
		stats["late"] += 1
		return {"id": id, "outcome": "late"}
	var seconds := display_seconds(text)
	var item := {"id": id, "kind": "remark", "at": at, "text": text, "seconds": seconds,
		"priority": int(r.get("priority", 2)), "start": _place(maxf(at, position_s), seconds)}
	return {"id": id, "outcome": _fit(item)}


## `extra`: more fields for the toast as shown (the closing piece's {closing: true, stays: true}).
func add_reply(text: String, extra := {}) -> String:
	return add_toast("reply", text, extra)


func add_toast(kind: String, text: String, extra := {}) -> String:
	_seq += 1
	var t := {"id": "t%d" % _seq, "kind": kind if KINDS.has(kind) else "notice", "text": text,
		"seconds": display_seconds(text), "dismissible": true}
	for k: String in extra:
		if not t.has(k):
			t[k] = extra[k]
	_urgent.append(t)
	_show_urgent()
	return t["id"]


func _in_gap(at: float, duration: float) -> bool:
	# This runs every frame. Find the first silence ending after the playhead.
	var low := 0
	var high := _gaps.size()
	while low < high:
		var mid := (low + high) >> 1
		if _gaps[mid].end <= at:
			low = mid + 1
		else:
			high = mid
	return low < _gaps.size() and _gaps[low].start <= at and _gaps[low].end >= at + duration


func tick(position_s: float, playing: bool, wall_s: float) -> void:
	_position = position_s
	_wall = wall_s
	blocked = strict and playing and not _in_gap(position_s, 0.0)
	if blocked:
		if not _current.is_empty():
			_hide_current()
		return
	if not _current.is_empty() and wall_s >= float(_current["ends"]):
		_hide_current()
	_show_urgent()
	while not _pending.is_empty():
		var p: Dictionary = _pending[0]
		if position_s < float(p["start"]):
			break
		var free := _current.is_empty() and _urgent.is_empty()
		var spaced := position_s >= _last_remark_pos + spacing() - 0.001 or _last_remark_pos > position_s
		if free and spaced and (not strict or _in_gap(position_s, float(p.seconds) * speed)):
			_pending.pop_front()
			_show_remark(p)
			break
		if position_s > float(p["start"]) + LATE_SECONDS:
			_pending.pop_front()
			stats["crowded"] += 1
			remark_done.emit(p["id"], "crowded")
			continue
		break


func seek(position_s: float) -> void:
	_position = position_s
	for p in _pending.duplicate():
		if float(p["at"]) < position_s or float(p["at"]) > position_s + KEEP_AHEAD:
			_pending.erase(p)
			stats["seek"] += 1
			remark_done.emit(p["id"], "seek")
	if not _current.is_empty() and _current["kind"] == "remark":
		_hide_current()
	_last_remark_pos = -INF


func clear_for_seek() -> void:
	_urgent.clear()
	if not _current.is_empty():
		_hide_current()


func dismiss(id: String) -> void:
	if not _current.is_empty() and _current["id"] == id:
		stats["dismissed"] += 1
		_hide_current()
		_show_urgent()
		return
	for p in _pending:
		if p["id"] == id:
			_pending.erase(p)
			stats["dismissed"] += 1
			remark_done.emit(id, "dismissed")
			return


## Drops pending remarks by id (a response that was refused or broke off).
func discard(ids: Array) -> void:
	for p in _pending.duplicate():
		if ids.has(p["id"]):
			_pending.erase(p)
			remark_done.emit(p["id"], "withdrawn")


## Where a remark goes: its own time, or a nearby silence (see the header).
func _place(at: float, seconds: float) -> float:
	seconds *= speed
	if strict:
		for gap in _gaps:
			var start := maxf(at, float(gap.start) + GAP_LEAD)
			if start > at + LONG_WAIT * speed:
				break
			if gap.end >= start + seconds:
				return start
		return at
	if seconds > LONG_SECONDS:
		for g in _gaps:
			if float(g["end"]) <= at:
				continue
			if float(g["start"]) > at + LONG_WAIT:
				break
			var s := maxf(float(g["start"]) + GAP_LEAD, at)
			if float(g["end"]) - s >= minf(seconds * BIG_ENOUGH, SCENE_GAP):
				return s
		return at
	for g in _gaps:
		if float(g["end"]) <= at:
			continue
		if float(g["start"]) <= at:
			return at
		if float(g["start"]) - at <= NUDGE_SECONDS:
			return float(g["start"]) + GAP_LEAD
		break
	return at


## Fits a remark among the planned ones: as it is, a little later, or by priority (see the header).
func _fit(item: Dictionary) -> String:
	var hits := _conflicts(item)
	if hits.is_empty():
		_insert(item)
		return "queued"
	var later := float(item["start"])
	for h in hits:
		later = maxf(later, float(h["start"]) + _occupy(h))
	if later - float(item["start"]) <= SHIFT_LIMIT:
		var moved := item.duplicate()
		moved["start"] = later
		if _conflicts(moved).is_empty():
			_insert(moved)
			return "queued"
	for h in hits:
		if h.get("on_screen", false) or int(h["priority"]) >= int(item["priority"]):
			stats["overlap"] += 1
			return "overlap"
	for h in hits:
		_pending.erase(h)
		stats["overlap"] += 1
		remark_done.emit(h["id"], "overlap")
	_insert(item)
	return "queued"


func _conflicts(item: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var a := float(item["start"])
	var a_end := a + _occupy(item)
	var others: Array[Dictionary] = _pending.duplicate()
	if not _current.is_empty() and _current["kind"] == "remark":
		var c := _current.duplicate()
		c["on_screen"] = true
		others.append(c)
	for o in others:
		var b := float(o["start"])
		if a < b + _occupy(o) and b < a_end:
			out.append(o)
	return out


func _occupy(item: Dictionary) -> float:
	return maxf(float(item["seconds"]) * speed, spacing())


func _insert(item: Dictionary) -> void:
	var i := 0
	while i < _pending.size() and float(_pending[i]["start"]) <= float(item["start"]):
		i += 1
	_pending.insert(i, item)


func _show_remark(p: Dictionary) -> void:
	if _shown.has(p["id"]):
		return
	_shown[p["id"]] = true
	stats["shown"] += 1
	_last_remark_pos = _position
	var t := {"id": p["id"], "kind": "remark", "text": p["text"], "seconds": p["seconds"], "dismissible": true,
		"at": p["at"], "priority": p["priority"]}
	_current = t.duplicate()
	_current["ends"] = _wall + float(p["seconds"])
	_current["start"] = _position
	show.emit(t)
	remark_done.emit(p["id"], "shown")


## Shows the next immediate toast unless a reply is up (a reply is replaced only by its end or a dismissal).
func _show_urgent() -> void:
	if blocked or _urgent.is_empty():
		return
	if not _current.is_empty() and _current["kind"] == "reply":
		return
	if not _current.is_empty():
		_hide_current()
	var t: Dictionary = _urgent.pop_front()
	_current = t.duplicate()
	_current["ends"] = _wall + float(t["seconds"])
	_current["start"] = _position
	_current["priority"] = 99
	show.emit(t)


func _hide_current() -> void:
	var id := str(_current["id"])
	_current = {}
	hide.emit(id)


func _next_id() -> String:
	var n := _max_num + 1
	while _ids.has("r%04d" % n):
		n += 1
	return "r%04d" % n


func _note_id(id: String) -> void:
	_ids[id] = true
	if _id_re == null:
		_id_re = RegEx.create_from_string("^r(\\d+)$")
	var m := _id_re.search(id)
	if m != null:
		_max_num = maxi(_max_num, int(m.get_string(1)))
