extends SceneTree

## Spike 08: does the software decoder keep up with a clip? Each clip plays once in real time through HWVideoTexture
## with the size limit lifted (software_max_pixels). Run with the player's engine in a window, in a project folder
## that holds this script (spikes/03-player/demux-test's project.godot will do):
##   HWVIDEO_FORCE_SW=1 engine --path <folder> --display-driver x11 --xr-mode off --script res://sw_test.gd -- \
##       [--threads=N] clip.mkv...
## One line a clip: the pictures decoded and shown, those dropped or skipped as late, how far the picture on screen
## was behind the clock (mean and worst), and the CPU seconds the whole process used for a second of video.

var _last_tick := 0


func _initialize() -> void:
	_run.call_deferred()


func _step(tex: HWVideoTexture) -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	tex.update(clampf((now - _last_tick) / 1e6, 0.0, 0.1) if _last_tick > 0 else 1.0 / 60.0)
	_last_tick = now


func _run() -> void:
	var threads := 0
	var clips: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--threads="):
			threads = int(arg.trim_prefix("--threads="))
		else:
			clips.append(arg)
	print("clip | size fps | path | first picture ms | decoded/of | shown | dropped | skipped | behind mean ms | behind worst ms | convert ms a picture | cpu s per s | verdict")
	for path in clips:
		await _one(path, threads)
	quit(0)


func _one(path: String, threads: int) -> void:
	var source := MediaSource.new()
	if source.open(path) != OK:
		print("%s | cannot open: %s" % [path.get_file(), source.get_last_error()])
		return
	var v := source.get_video_info()
	source.select_audio_track(-1)
	var tex := HWVideoTexture.new()
	tex.software_max_pixels = 16384 * 8192
	if threads > 0:
		tex.software_threads = threads
	var err := tex.open_source(source)
	if err != OK:
		print("%s | cannot play: %s" % [path.get_file(), tex.get_last_error()])
		source.close()
		return
	var duration := source.get_duration()
	var fps := float(v.get("fps", 30.0))
	_last_tick = 0
	tex.play()
	# The first picture, then the clock: the start is not what is measured.
	var t0 := Time.get_ticks_msec()
	while tex.get_frame_time() < 0.0 and Time.get_ticks_msec() - t0 < 10000:
		await _step(tex)
	var first_ms := Time.get_ticks_msec() - t0
	var s0: Dictionary = tex.get_stats()
	var p0 := tex.get_position()
	var behind_sum := 0.0
	var behind_max := 0.0
	var samples := 0
	t0 = Time.get_ticks_msec()
	while tex.get_position() < duration - 0.5 and Time.get_ticks_msec() - t0 < (duration + 5.0) * 1000.0:
		await _step(tex)
		var behind := maxf(tex.get_position() - tex.get_frame_time() - 1.0 / fps, 0.0)
		behind_sum += behind
		behind_max = maxf(behind_max, behind)
		samples += 1
	var s1: Dictionary = tex.get_stats()
	var played := tex.get_position() - p0
	var want := int(round(played * fps))
	var decoded := int(s1.get("software_frames_decoded", s1.get("frames_decoded", 0))) - int(s0.get("software_frames_decoded", s0.get("frames_decoded", 0)))
	var dropped := int(s1.get("frames_dropped", 0)) - int(s0.get("frames_dropped", 0))
	var skipped := int(s1.get("frames_skipped", 0)) - int(s0.get("frames_skipped", 0))
	var shown := int(s1.get("frames_shown", 0)) - int(s0.get("frames_shown", 0))
	var cpu := (float(s1.get("process_cpu_seconds", 0.0)) - float(s0.get("process_cpu_seconds", 0.0))) / maxf(played, 0.001)
	var mean_ms := behind_sum / maxi(samples, 1) * 1000.0
	var convert_ms := (float(s1.get("software_convert_seconds", 0.0)) - float(s0.get("software_convert_seconds", 0.0))) / maxi(decoded, 1) * 1000.0
	var ok := want > 0 and first_ms < 1500 and decoded >= want - 3 and dropped + skipped <= want / 100 and behind_max < 0.25
	print("%s | %dx%d %.0f | %s | %d | %d/%d | %d | %d | %d | %.0f | %.0f | %.1f | %.2f | %s" % [path.get_file(), v.get("width"), v.get("height"), fps,
			tex.get_decode_path_text(), first_ms, decoded, want, shown, dropped, skipped, mean_ms, behind_max * 1000.0, convert_ms, cpu,
			"keeps up" if ok else "TOO SLOW"])
	tex.close()
	source.close()
	for i in 20:
		await process_frame
