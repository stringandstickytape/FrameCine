extends RefCounted

## The companion's trigger planner (docs/companion.md; design 6 and 8): decides when to call the model and which
## subtitles to send. Driven by the playback position it is given each tick, never by a response finishing.
##
## Each call sends the cues from the end of the last chunk up to now + lookahead. A call is due when that would bring
## at least `chunk_seconds` of new film (so about one call per chunk_seconds of film, 35 s to start). Paused: nothing.
## Seek forward past what was sent: the skipped cues go in the next call (at once) as one chunk marked as skipped.
## Seek back: nothing new; calls resume when the position catches up. A stretch with no cues at all is passed over
## without a call. A failed call is rolled back (its cues go again with the next one) and the planner waits for the
## next trigger, chunk_seconds of film later, or the retry-after time if that is longer.
##
## Adaptive (design 8): a call sends from sent_to, which at that moment is only lookahead - chunk_seconds ahead of the
## position, so for the earliest cue of a chunk to arrive in time, lookahead must cover a chunk plus the latency. The
## target is chunk_seconds + the recent worst first-line latency + LATENCY_MARGIN, plus a bias raised while remarks
## arrive late and eased back when they arrive with lots to spare; it rises at once and falls at most STEP_DOWN per
## call, within MIN_LOOKAHEAD..MAX_LOOKAHEAD. (The design's starting values, lookahead 30 s with a 35 s chunk, leave
## the first 5 s of each chunk already heard; START_LOOKAHEAD keeps 30 s for the first call only, and the first
## measured call corrects it.) chunk_seconds is smaller in dense dialogue and larger in quiet stretches.
##
##   var planner := preload("res://scripts/companion/companion_planner.gd").new(subtitles)
##   planner.tick(position_s, playing, busy, now_ms) -> {} or a trigger:
##       {from, to, skipped_from, skipped_to (both -1 when nothing was skipped), now}
##     The trigger counts as sent at once; on failure call failed(trigger, retry_after_s, now_ms).
##   planner.seek(position_s), planner.record(latency_ms, returned, late, min_slack_s)
##   planner.lookahead, planner.chunk_seconds, planner.sent_to (-1 before the first call), planner.state()

const BASELINE_SECONDS := 35.0
const START_LOOKAHEAD := 30.0
const MIN_LOOKAHEAD := 30.0
const MAX_LOOKAHEAD := 100.0
## Added to a chunk and the worst recent latency.
const LATENCY_MARGIN := 6.0
const LATENCY_SAMPLES := 6
## Added to the lookahead target each call that had a late remark (and taken off 2 s at a time after calls with
## plenty to spare), up to LATE_BIAS_MAX.
const LATE_RAISE := 6.0
const LATE_EASE := 2.0
const LATE_BIAS_MAX := 30.0
const STEP_DOWN := 3.0
## Chunk size from how much of the coming stretch is dialogue: DENSE_FRACTION or more -> MIN_CHUNK,
## QUIET_FRACTION or less -> MAX_CHUNK.
const MIN_CHUNK := 28.0
const MAX_CHUNK := 42.0
const DENSE_FRACTION := 0.7
const QUIET_FRACTION := 0.2
## Before the first call, a start this far in counts as a skip (a resumed programme).
const START_SKIP_SECONDS := 5.0

var subtitles: RefCounted
var lookahead := START_LOOKAHEAD
var chunk_seconds := BASELINE_SECONDS
var sent_to := -1.0
var speed := 1.0
var seen_only := false
var calls := 0
var _force := false
var _skip_from := -1.0
var _skip_to := -1.0
var _retry_position := -INF
var _hold_until_ms := 0
var _late_bias := 0.0
var _latencies: Array[float] = []


func _init(subs: RefCounted) -> void:
	subtitles = subs


func tick(position_s: float, playing: bool, busy: bool, now_ms: int) -> Dictionary:
	if not playing or busy or now_ms < _hold_until_ms or position_s < _retry_position:
		return {}
	if seen_only:
		return _seen(position_s)
	if sent_to < 0.0:
		if position_s > START_SKIP_SECONDS:
			_skip_from = 0.0
			_skip_to = position_s
		sent_to = position_s if position_s > START_SKIP_SECONDS else 0.0
		_force = true
	var to := position_s + lookahead * speed
	if not _force and to - sent_to < chunk_seconds * speed:
		return {}
	var t := {"from": sent_to, "to": maxf(to, sent_to), "skipped_from": _skip_from, "skipped_to": _skip_to,
		"now": position_s}
	var skipped: bool = _skip_to > _skip_from and not subtitles.cues_between(_skip_from, _skip_to).is_empty()
	var fresh: bool = not subtitles.cues_between(t["from"], t["to"]).is_empty()
	_force = false
	_skip_from = -1.0
	_skip_to = -1.0
	sent_to = t["to"]
	_update_chunk(position_s)
	if not skipped and not fresh:
		return {}
	if not skipped:
		t["skipped_from"] = -1.0
		t["skipped_to"] = -1.0
	calls += 1
	return t


## Stop before the first unfinished line, even if shorter lines overlap it.
func _seen(position: float) -> Dictionary:
	# Start at the first observed frame. Never backfill the part before a resume or seek.
	if sent_to < 0.0:
		sent_to = position
	if position - sent_to < 8.0 * speed:
		return {}
	var start := sent_to
	var end := position
	var found := false
	for cue: Dictionary in subtitles.cues_between(start, position):
		if cue.end > position:
			end = cue.start
			break
		found = true
	sent_to = end
	if not found or end <= start:
		return {}
	calls += 1
	return {"from": start, "to": end, "skipped_from": -1.0, "skipped_to": -1.0, "now": position}


## A call failed: its cues go again with the next one, at the next trigger (or after retry_after_s).
func failed(trigger: Dictionary, retry_after_s: float, now_ms: int) -> void:
	sent_to = minf(sent_to, trigger["from"])
	if float(trigger["skipped_to"]) > float(trigger["skipped_from"]):
		_skip_from = trigger["skipped_from"] if _skip_from < 0.0 else minf(_skip_from, trigger["skipped_from"])
		_skip_to = maxf(_skip_to, trigger["skipped_to"])
		sent_to = minf(sent_to, _skip_to)
	_retry_position = float(trigger["now"]) + chunk_seconds * speed
	if retry_after_s > 0.0:
		_hold_until_ms = now_ms + int(retry_after_s * 1000.0)
	_force = true


func seek(position_s: float) -> void:
	_retry_position = -INF
	if seen_only:
		sent_to = position_s
		return
	if sent_to < 0.0:
		return
	if position_s > sent_to:
		_skip_from = sent_to if _skip_from < 0.0 else minf(_skip_from, sent_to)
		_skip_to = position_s
		sent_to = position_s
		_force = true


## What a finished call measured: first-line latency (-1 with no line), remarks returned, how many were late, and
## the least time to spare among them (seconds between arrival and their time; INF with none).
func record(latency_ms: int, returned: int, late: int, min_slack_s: float) -> void:
	if latency_ms >= 0:
		_latencies.append(latency_ms / 1000.0)
		while _latencies.size() > LATENCY_SAMPLES:
			_latencies.pop_front()
	if late > 0:
		_late_bias = minf(_late_bias + LATE_RAISE, LATE_BIAS_MAX)
	elif returned > 0 and min_slack_s > (lookahead - chunk_seconds) * 0.5 + 5.0:
		_late_bias = maxf(0.0, _late_bias - LATE_EASE)
	if _latencies.is_empty():
		return
	var worst: float = _latencies.max()
	var target := clampf(chunk_seconds + worst + LATENCY_MARGIN + _late_bias, MIN_LOOKAHEAD, MAX_LOOKAHEAD)
	lookahead = target if target > lookahead else maxf(target, lookahead - STEP_DOWN)


func state() -> Dictionary:
	return {"lookahead": lookahead, "chunk_seconds": chunk_seconds, "sent_to": sent_to, "calls": calls,
		"late_bias": _late_bias}


func _update_chunk(position_s: float) -> void:
	var f: float = subtitles.speech_fraction(position_s, position_s + (lookahead + BASELINE_SECONDS) * speed)
	var k := clampf((f - QUIET_FRACTION) / (DENSE_FRACTION - QUIET_FRACTION), 0.0, 1.0)
	chunk_seconds = lerpf(MAX_CHUNK, MIN_CHUNK, k)
