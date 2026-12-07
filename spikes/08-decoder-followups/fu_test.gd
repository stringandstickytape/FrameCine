extends SceneTree

## Spike 08: the engine's decoder follow-ups, on the headset, through HWVideoTexture. Run with the player's engine in
## a window, in a project folder that holds this script (spikes/03-player/demux-test's project.godot will do):
##   engine --path <folder> --display-driver x11 --xr-mode off --script res://fu_test.gd -- --dir=<clips> test...
## Tests: interlaced, damaged, vp9retry, vp9stop (run with HWVIDEO_VP9_STOP_AT=20), open, limits.
## <clips> holds fu/ (make-clips.sh of this spike) and vp9/ (spike 06: make-vp9-clips.sh and the damaged clip).
## Prints PASS/FAIL lines and RESULT; exits 0 when all pass.

var failures: PackedStringArray = []
var dir := ""
var _last_tick := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		failures.append(what)


func _step(tex: HWVideoTexture) -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	tex.update(clampf((now - _last_tick) / 1e6, 0.0, 0.1) if _last_tick > 0 else 1.0 / 60.0)
	_last_tick = now


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Opens a clip. [source, texture], or [] when it does not open.
func _open(path: String) -> Array:
	var source := MediaSource.new()
	var err := source.open(path)
	if err != OK:
		_check(false, "%s opens (%s)" % [path.get_file(), source.get_last_error()])
		return []
	source.select_audio_track(-1)
	var tex := HWVideoTexture.new()
	err = tex.open_source(source)
	if err != OK:
		_check(false, "%s plays (%s)" % [path.get_file(), tex.get_last_error()])
		source.close()
		return []
	_last_tick = 0
	return [source, tex]


## Plays until the position is `seconds` or the state is the error state. The newest picture time seen.
func _play_until(tex: HWVideoTexture, seconds: float, timeout_s: float) -> float:
	var t0 := Time.get_ticks_msec()
	var newest := -1.0
	while tex.get_position() < seconds and Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		await _step(tex)
		newest = maxf(newest, tex.get_frame_time())
		if str(tex.get_stats().get("state_name", "")) == "error":
			break
	return newest


func _close(pair: Array) -> void:
	pair[1].close()
	pair[0].close()
	await _frames(10)


func _run() -> void:
	var tests: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			dir = arg.trim_prefix("--dir=")
		else:
			tests.append(arg)
	for t in tests:
		print("== %s" % t)
		match t:
			"interlaced": await _interlaced()
			"damaged": await _damaged()
			"vp9retry": await _vp9_retry()
			"vp9stop": await _vp9_stop()
			"open": await _open_times()
			"limits": await _limits()
			_: _check(false, "no test named %s" % t)
	print("RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d): %s" % [failures.size(), "; ".join(failures)]))
	quit(0 if failures.is_empty() else 1)


## H.264 that allows field pictures goes to the software decoder, and plays.
func _interlaced() -> void:
	for clip: String in ["i_1920x1080_mbaff", "i_1920x1080_mbaff60", "i_720x576_mbaff", "i_1920x1080_fake"]:
		var pair := _open("%s/fu/%s.mkv" % [dir, clip])
		if pair.is_empty():
			continue
		var source: MediaSource = pair[0]
		var tex: HWVideoTexture = pair[1]
		var v := source.get_video_info()
		_check(not bool(v.get("hw_decodable")) and str(v.get("hw_unsupported_reason")).contains("Interlaced"),
				"%s: not for the hardware (\"%s\"; field order %s)" % [clip, v.get("hw_unsupported_reason"), v.get("field_order")])
		tex.play()
		var duration := source.get_duration()
		var newest := await _play_until(tex, duration - 0.3, duration + 10.0)
		var s: Dictionary = tex.get_stats()
		var want := int((duration - 0.5) * float(v.get("fps", 25.0)))
		_check(tex.get_decode_path() == "software" and tex.get_last_error() == "" and newest > duration - 1.0 and int(s.get("frames_shown", 0)) >= want * 9 / 10,
				"%s: plays in software to the end (%s; picture %.2f of %.2f s; %d shown of about %d; the decoder's field order %s; %s)"
				% [clip, tex.get_decode_path(), newest, duration, s.get("frames_shown", 0), want, s.get("software_field_order", "?"), tex.get_last_error()])
		await _close(pair)


## Damaged H.264 and HEVC stay in the hardware: errors for the damaged stretch, pictures again after it ("mid"; in
## "tail" the damage goes to the end, and HEVC still gives a picture now and then), no error state.
func _damaged() -> void:
	for clip: String in ["d_h264_mid", "d_hevc_mid", "d_h264_tail", "d_hevc_tail"]:
		var pair := _open("%s/fu/%s.ts" % [dir, clip])
		if pair.is_empty():
			continue
		var source: MediaSource = pair[0]
		var tex: HWVideoTexture = pair[1]
		tex.play()
		var duration := source.get_duration()
		var newest := await _play_until(tex, duration - 0.3, duration + 10.0)
		var s: Dictionary = tex.get_stats()
		var mid := clip.ends_with("_mid")
		_check(tex.get_decode_path() == "hardware" and str(s.get("state_name")) != "error" and tex.get_last_error() == ""
				and int(s.get("frames_error", 0)) >= 30 and (newest > duration - 1.0 or not mid),
				"%s: the hardware session goes on (%s, state %s; %d pictures, %d error buffers; the newest picture %.2f of %.2f s; %s)"
				% [clip, tex.get_decode_path(), s.get("state_name"), s.get("frames_decoded", 0), s.get("frames_error", 0), newest, duration, tex.get_last_error()])
		await _close(pair)


## The stats' state after the run, and the reason hardware VP9 is off ("" when it is not).
func _vp9_fault_run(clip: String, seconds: float) -> Dictionary:
	var pair := _open("%s/vp9/%s.webm" % [dir, clip])
	if pair.is_empty():
		return {}
	var tex: HWVideoTexture = pair[1]
	var path_at_start := tex.get_decode_path()
	tex.play()
	var newest := await _play_until(tex, seconds, seconds + 10.0)
	var s: Dictionary = tex.get_stats()
	var out := {"start": path_at_start, "end": tex.get_decode_path(), "state": str(s.get("state_name")), "newest": newest, "error": tex.get_last_error(),
			"off": str(V4L2Decoder.get_vp9_disabled_reason())}
	await _close(pair)
	return out


## A run of error buffers on VP9 (a damaged clip) ends that session only: the next VP9 video is in the hardware again.
func _vp9_retry() -> void:
	for i in 3:
		var bad := await _vp9_fault_run("v8_3840x2160_bad", 6.0)
		_check(bad.get("start") == "hardware" and bad.get("off") == "" and (bad.get("state") == "error" or bad.get("end") == "software"),
				"the damaged 4K VP9 clip, time %d: starts in the hardware, the session ends, hardware VP9 stays on (%s)" % [i + 1, bad])
		var good := await _vp9_fault_run("v8_3840x2160_good", 2.5)
		_check(good.get("start") == "hardware" and good.get("end") == "hardware" and good.get("state") != "error" and float(good.get("newest", -1.0)) > 1.5,
				"then a good 4K VP9 clip plays in the hardware (%s)" % [good])


## With HWVIDEO_VP9_STOP_AT=20: a decoder that stopped answering. One more try, then hardware VP9 is off for the run.
func _vp9_stop() -> void:
	var first := await _vp9_fault_run("v8_1920x1080_good", 3.0)
	_check(first.get("start") == "hardware" and first.get("end") == "software" and first.get("off") == "" and float(first.get("newest", -1.0)) > 2.0,
			"the first stop: the film goes on in software, hardware VP9 stays on (%s)" % [first])
	var second := await _vp9_fault_run("v8_1920x1080_good", 3.0)
	_check(second.get("start") == "hardware" and second.get("end") == "software" and second.get("off") != "",
			"the second stop: hardware VP9 is off for the run (%s)" % [second])
	var third := await _vp9_fault_run("v8_1920x1080_good", 3.0)
	_check(third.get("start") == "software" and float(third.get("newest", -1.0)) > 2.0, "after that VP9 starts in software (%s)" % [third])


## A film opened right after another closed: open_source() does not wait for the decoder device, and a close right
## after an open does not wait either.
func _open_times() -> void:
	var a := _open("%s/fu/d_h264_good.mp4" % dir)
	if a.is_empty():
		return
	a[1].play()
	await _play_until(a[1], 1.0, 10.0)
	a[1].close()
	a[0].close()
	var t0 := Time.get_ticks_usec()
	var b := _open("%s/fu/d_hevc_good.mp4" % dir)
	var open_ms := (Time.get_ticks_usec() - t0) / 1000.0
	if b.is_empty():
		return
	_check(open_ms < 100.0, "a film opened right after a close: open took %.0f ms" % open_ms)
	t0 = Time.get_ticks_usec()
	b[1].close()
	var close_ms := (Time.get_ticks_usec() - t0) / 1000.0
	b[0].close()
	_check(close_ms < 100.0, "closed at once, while the worker waits to open the device: close took %.0f ms" % close_ms)
	t0 = Time.get_ticks_usec()
	var c := _open("%s/fu/d_h264_good.mp4" % dir)
	open_ms = (Time.get_ticks_usec() - t0) / 1000.0
	if c.is_empty():
		return
	c[1].play()
	var t1 := Time.get_ticks_msec()
	while c[1].get_frame_time() < 0.0 and Time.get_ticks_msec() - t1 < 5000:
		await _step(c[1])
	var first_ms := Time.get_ticks_msec() - t1
	var newest := await _play_until(c[1], 2.0, 10.0)
	_check(open_ms < 100.0 and c[1].get_decode_path() == "hardware" and newest > 1.5 and first_ms < 2500,
			"opened again: open took %.0f ms, the first picture came after %d ms, and it plays in the hardware (picture %.2f s; %s)"
			% [open_ms, first_ms, newest, c[1].get_last_error()])
	await _close(c)


## The software decoder's size limits, on the speed clips of sw_test.gd: up to 4K at 30 fps and 2560x1440 at 60; for
## pictures that go through swscale (the 4:2:2 clips) up to 2560x1440 at 30 fps and 1080p at 60.
func _limits() -> void:
	for kind: String in ["h264", "h264hi10", "hevc422", "hevc", "vp9"]:
		for size: String in ["1920x1080", "2560x1440", "3840x2160"]:
			for fps: int in [30, 60]:
				var clip := "sw_%s_%s_%d" % [kind, size, fps]
				var path := "%s/fu/%s.mkv" % [dir, clip]
				if not FileAccess.file_exists(path):
					continue
				var rate := int(size.get_slice("x", 0)) * int(size.get_slice("x", 1)) * fps
				var fits := rate <= (1920 * 1088 * 60 if kind == "hevc422" else 3840 * 2160 * 30)
				var source := MediaSource.new()
				if source.open(path) != OK:
					_check(false, "%s opens" % clip)
					continue
				source.select_audio_track(-1)
				var v := source.get_video_info()
				var info_fits := int(v.get("width", 0)) * int(v.get("height", 0)) <= int(v.get("software_max_pixels", 0))
				var text := "info %s" % ("fits" if info_fits else "too much")
				var ok := info_fits == fits
				if not bool(v.get("hw_decodable")):
					# Not for the hardware: the texture takes it in software, or says why not.
					var tex := HWVideoTexture.new()
					var err := tex.open_source(source)
					ok = ok and ((err == OK and tex.get_decode_path() == "software") if fits
							else (err != OK and tex.get_last_error().contains("too much to decode in software")))
					text += "; open_source: %s, %s %s" % [error_string(err), tex.get_decode_path(), tex.get_last_error()]
					tex.close()
				_check(ok, "%s: %s (%s)" % [clip, "software takes it" if fits else "too much for software", text])
				source.close()
				await _frames(3)
