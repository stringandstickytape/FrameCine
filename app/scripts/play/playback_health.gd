extends Node

## Session-only monitor for System → Views. Leave it on with the tablet put away,
## then pause to inspect the last 30 s. No filenames or samples go to disk.
const RoomPerf := preload("res://scripts/assistant/room_perf.gd")
const INTERVAL := 1.0
const RECENT := 30.0
const COUNTERS := ["frames_decoded", "frames_dropped", "frames_error", "audio_underruns",
		"net_stalls", "net_waits", "net_wait_seconds", "net_reconnects"]

var main: Node
var enabled := false
var latest := {}
var recent := {}
var _perf: Node
var _last := {}
var _next := 0.0
var _state := "idle"


func _ready() -> void:
	set_process(false)
	main.file_opened.connect(func(_path: String) -> void: reset())
	main.player.seeked.connect(func(_at: float) -> void: reset())
	main.player.audio_track_selected.connect(func(_index: int) -> void: reset())
	main.player.playing_changed.connect(func(_playing: bool) -> void: _restart())


func set_enabled(on: bool) -> void:
	enabled = on
	set_process(on)
	reset()
	if on:
		_process(0.0)


func reset() -> void:
	recent.clear()
	_restart()


func _restart() -> void:
	_next = 0.0
	_last = {}
	latest = {}
	_state = "idle"
	if is_instance_valid(_perf):
		_perf.hold(self, false)
	_perf = null


func _exit_tree() -> void:
	_restart()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec() / 1e6
	if now < _next:
		return
	var p: Node = main.player
	var src: Object = p.source
	var state := "playing"
	if src == null or src.is_placeholder or src.get_kind() != "hw" or src.get_video_info().get("still_card", false):
		state = "idle"
	elif not p.is_playing():
		state = "paused"
	elif p.is_settling() or not src.has_frame() or (src.has_method("get_trick_play_speed") and src.get_trick_play_speed() != 0.0):
		state = "waiting"
	if state != "playing":
		if _state != state:
			_restart()
			_state = state
		_next = now + 0.25
		return
	if _perf == null:
		_perf = RoomPerf.ensure(get_tree())
		_perf.hold(self, true)
	_state = state
	_next = now + INTERVAL
	var s: Dictionary = src.get_stats()
	var m: Dictionary = src.get_media_stats() if src.has_method("get_media_stats") else {}
	for k in ["video_queue", "audio_buffered", "audio_underruns", "audio_finished", "eof", "serial"]:
		if m.has(k):
			s[k] = m[k]
	s["time"] = now
	s["opening"] = p.opening_id()
	s["speed"] = p.speed
	s["target"] = float(src.get_video_info().get("fps", 0.0)) * p.speed
	s["audio"] = src.get_audio_stream() != null and not p.audio_external
	s["hz"] = main.features.latency.refresh_rate()
	if not _last.is_empty():
		var render: Dictionary = _perf.window(_last.time, now)
		if int(render.frames) >= 2:
			s["render_ms"] = maxf(render.cpu_ms, render.gpu_ms)
	observe(s)


## Compare counters only within uninterrupted playback. Keep a positive finding
## briefly so a viewer can put the tablet down while reproducing a problem.
func observe(s: Dictionary) -> void:
	var before := _last
	_last = s
	if before.is_empty():
		return
	var elapsed := float(s.time) - float(before.time)
	for k in ["opening", "serial", "speed", "target", "hz", "decode_path", "audio"]:
		if s.get(k) != before.get(k):
			recent.clear()
			latest = {}
			return
	if elapsed <= 0.0 or elapsed > 4.0 or s.get("settling", false) or before.get("settling", false):
		latest = {}
		return
	var change := {}
	for k in COUNTERS:
		if s.has(k) and before.has(k):
			if s[k] < before[k]:
				latest = {}
				return
			change[k] = s[k] - before[k]
	var fps := float(change.get("frames_decoded", -1)) / elapsed
	var target := float(s.get("target", 0))
	var slow := fps >= 0.0 and target > 0.0 and fps < 0.8 * target
	var ready := int(s.get("frames_ready", -1))
	var queue := int(s.get("video_queue", -1))
	var dropped := int(change.get("frames_dropped", 0))
	var errors := int(change.get("frames_error", 0))
	var audio := bool(s.get("audio", false)) and not bool(s.get("audio_finished", false))
	var underruns := int(change.get("audio_underruns", 0)) if audio else 0
	var empty_audio := audio and float(s.get("audio_buffered", INF)) < 0.025 and not bool(s.get("eof", false))
	var starving := empty_audio and bool(latest.get("empty_audio", false))
	var hz := float(s.get("hz", 0))
	var budget := 1000.0 / hz if hz > 0.0 else 0.0
	var render_ms := float(s.get("render_ms", 0))
	var expensive := budget > 0.0 and render_ms > budget
	var room := expensive and bool(latest.get("expensive", false))
	# SMB counts stalls. HTTP reports waits only once the blocked read finishes,
	# so also check for two samples with no bytes reaching an empty demux queue.
	var drained := bool(s.get("network", false)) and not bool(s.get("eof", false)) and queue == 0 \
			and int(s.get("net_buffered_bytes", -1)) == 0
	var blocked := float(change.get("net_wait_seconds", 0.0)) >= 0.2 or int(change.get("net_reconnects", 0)) > 0 \
			or int(change.get("net_waits", 0)) > 0 or bool(latest.get("drained", false))
	# A fresh audio underrun with both input queues empty already proves the
	# player ran out of data, even if the first HTTP read is still blocked.
	var stalled := bool(s.get("network", false)) and (int(change.get("net_stalls", 0)) > 0 \
			or (drained and (underruns > 0 or starving or (blocked and slow and ready == 0))))
	var supplied := queue > 0 or int(s.get("output_in_driver", 0)) > 0
	var lag := slow and ready == 0 and supplied and not (expensive or stalled or starving or underruns > 0 or errors > 0)
	var issues: Array[String] = []
	if stalled:
		issues.append("network")
	if errors > 0:
		issues.append("damage")
	if room:
		issues.append("room")
	if not stalled and (underruns > 0 or starving):
		issues.append("audio")
	if lag and latest.get("lag", false):
		issues.append("decoder")
	if issues.is_empty() and dropped > 0:
		issues.append("drops")
	latest = {"issues": issues, "lag": lag, "expensive": expensive, "empty_audio": empty_audio,
			"drained": drained, "fps": fps, "target": target, "dropped": dropped, "errors": errors,
			"underruns": underruns, "render_ms": render_ms, "budget": budget}
	for issue in issues:
		recent[issue] = s.time


func summary(now := Time.get_ticks_usec() / 1e6) -> String:
	var lines := PackedStringArray()
	match _state:
		"idle":
			return tr("Play a video to check playback health.")
		"paused":
			lines.append(tr("Paused"))
		"waiting":
			lines.append(tr("Waiting for normal playback"))
		"playing":
			if latest.is_empty() or (latest.fps < 0.0 and latest.issues.is_empty()):
				lines.append(tr("Measuring playback…"))
			elif latest.issues.is_empty():
				lines.append(tr("No current playback problems detected"))
			else:
				for issue in latest.issues:
					lines.append(_advice(issue))
	var past := PackedStringArray()
	for key: String in recent:
		if now - float(recent[key]) <= RECENT and not key in latest.get("issues", []):
			past.append(_name_of(key))
	if not past.is_empty():
		lines.append(tr("Last 30 s · %s") % ", ".join(past))
	if not latest.is_empty() and latest.fps >= 0.0:
		var numbers := PackedStringArray()
		if latest.target > 0.0:
			numbers.append(tr("Decode %.1f / %.1f fps") % [latest.fps, latest.target])
		if latest.render_ms > 0.0 and latest.budget > 0.0:
			numbers.append(tr("Room %.1f / %.1f ms") % [latest.render_ms, latest.budget])
		numbers.append(tr("%d dropped · %d frame errors · %d audio underruns") % [
				latest.dropped, latest.errors, latest.underruns])
		lines.append("  ·  ".join(numbers))
	return "\n".join(lines)


func _name_of(issue: String) -> String:
	match issue:
		"network": return tr("Network starvation")
		"decoder": return tr("Decoder overload")
		"room": return tr("Room rendering")
		"audio": return tr("Audio buffering")
		"damage": return tr("Damaged frames")
	return tr("Dropped frames")


func _advice(issue: String) -> String:
	var tip := ""
	match issue:
		"network": tip = tr("Try a local copy or a faster connection.")
		"decoder": tip = tr("Reduce playback speed or try a smaller video.")
		"room": tip = tr("Try a simpler room or close other windows.")
		"audio": tip = tr("Try another audio track.")
		"damage": tip = tr("Check whether another copy plays through this point.")
		"drops": tip = tr("The cause is unclear. Check Stats for more detail.")
	return _name_of(issue) + " · " + tip
