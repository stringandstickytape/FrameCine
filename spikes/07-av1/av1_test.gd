extends SceneTree

## AV1 through HWVideoTexture on the headset: the hardware path, seeks (no flush: the keyframe resets the decoder), and
## the end of the file. Run with the player's engine in a window, in a project folder that holds this script
## (spikes/03-player/demux-test's project.godot will do):
##   engine --path <folder> --display-driver x11 --xr-mode off --script res://av1_test.gd -- --file=clip.mkv
## The clip: 12 s with a keyframe every second (make-clips.sh makes av8_3840x2160_seek.mkv and the 10-bit one).
## HWVIDEO_AV1_FAIL_AT=N in the environment makes picture N of the session "fail" (the engine's test hook), to see the
## recovery in the middle of all this.
## Prints PASS/FAIL lines and RESULT; exits 0 when all pass.

var failures: PackedStringArray = []
var verbose := false
var targets: Array[float] = [8.0, 2.5, 10.3, 0.0, 6.7, 6.8, 3.33]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		failures.append(what)


var _last_tick := 0


## One frame of the test: the texture's clock goes on by the real time since the last one.
func _step(tex: HWVideoTexture) -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	tex.update(clampf((now - _last_tick) / 1e6, 0.0, 0.1) if _last_tick > 0 else 1.0 / 60.0)
	_last_tick = now


func _play_until(tex: HWVideoTexture, seconds: float, timeout_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while tex.get_position() < seconds and Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		await _step(tex)
	return tex.get_position() >= seconds


## Seeks and waits for the first picture of the new place (at the target, or up to a second after it: the clock goes
## on while the decoder gets there). The milliseconds it took, or -1 after 3 s.
func _seek(tex: HWVideoTexture, source: MediaSource, target: float) -> int:
	source.seek(target)
	var t0 := Time.get_ticks_msec()
	var told := 0
	while (tex.get_frame_time() < target - 0.05 or tex.get_frame_time() > target + 1.0) and Time.get_ticks_msec() - t0 < 3000:
		await _step(tex)
		if verbose and (Time.get_ticks_msec() - t0) / 250 > told:
			told = (Time.get_ticks_msec() - t0) / 250
			var s: Dictionary = tex.get_stats()
			print("    %4d ms: position %.3f, frame %.3f, state %s, shown %s, skipped %s, decoded %s" % [Time.get_ticks_msec() - t0, tex.get_position(),
					tex.get_frame_time(), s.get("state_name"), s.get("frames_shown"), s.get("frames_skipped"), s.get("frames_decoded")])
	return Time.get_ticks_msec() - t0 if tex.get_frame_time() >= target - 0.05 and tex.get_frame_time() <= target + 1.0 else -1


func _run() -> void:
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--file="):
			path = arg.trim_prefix("--file=")
		elif arg == "--verbose":
			verbose = true
		elif arg.begins_with("--seeks="):
			targets.clear()
			for t in arg.trim_prefix("--seeks=").split(",", false):
				targets.append(float(t))
	print("== %s" % path.get_file())
	var source := MediaSource.new()
	var err := source.open(path)
	_check(err == OK, "opens (%s)" % error_string(err))
	if err != OK:
		_finish()
		return
	var v := source.get_video_info()
	print("  video: %s %s %dx%d %d-bit; hw_decodable %s (\"%s\")" % [v.get("codec"), v.get("profile"), v.get("width"),
			v.get("height"), v.get("bit_depth"), v.get("hw_decodable"), v.get("hw_unsupported_reason")])
	_check(bool(v.get("hw_decodable")), "the hardware takes it")
	source.select_audio_track(-1)
	var tex := HWVideoTexture.new()
	err = tex.open_source(source)
	_check(err == OK and tex.get_decode_path() == "hardware", "plays in hardware (%s; %s)" % [tex.get_decode_path(), tex.get_last_error()])
	tex.play()
	_check(await _play_until(tex, 1.5, 20.0), "plays to 1.5 s (frame %.3f)" % tex.get_frame_time())
	for target: float in targets:
		var ms := await _seek(tex, source, target)
		var at := tex.get_frame_time()
		var went_on := await _play_until(tex, target + 0.4, 10.0)
		_check(ms >= 0 and ms <= 500 and went_on and tex.get_frame_time() > at, "a seek to %.2f s: the first picture after %d ms (frame %.3f), then it plays on (frame %.3f)"
				% [target, ms, at, tex.get_frame_time()])
	# Seeks faster than they settle, as when the bar is dragged.
	for i in 12:
		source.seek(1.0 + i * 0.8)
		for f in 4:
			await _step(tex)
	var ms_last := await _seek(tex, source, 4.0)
	_check(ms_last >= 0, "twelve seeks a few frames apart, then one to 4 s: the first picture after %d ms (frame %.3f)" % [ms_last, tex.get_frame_time()])
	var duration := source.get_duration()
	_check(await _play_until(tex, duration - 0.3, 30.0), "plays on to the end (position %.3f of %.3f, frame %.3f)" % [tex.get_position(), duration, tex.get_frame_time()])
	var stats: Dictionary = tex.get_stats()
	print("  stats: %s" % {"state": stats.get("state_name"), "shown": stats.get("frames_shown"), "skipped": stats.get("frames_skipped"), "path": tex.get_decode_path(),
			"error": tex.get_last_error()})
	_check(tex.get_decode_path() == "hardware" and tex.get_last_error() == "", "still the hardware at the end, no error")
	tex.close()
	source.close()
	_finish()


func _finish() -> void:
	print("RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d): %s" % [failures.size(), "; ".join(failures)]))
	quit(0 if failures.is_empty() else 1)
