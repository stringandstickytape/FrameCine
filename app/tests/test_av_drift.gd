extends SceneTree

## Continuous presentation with one unbroken audio clock. The synthetic fixture is
## 24 fps. Compare 10 s windows to reduce frame quantisation and audio mix jitter.
const WARMUP := 15.0
const WINDOW := 10.0
const LIMIT_MS := 42.0
var main: Node3D


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _fail(problem: String) -> void:
	print("FAIL ", problem)
	quit(1)


func _run() -> void:
	await process_frame
	main.set_environment("void")
	main.features.resume.mode = "off"
	var path := OS.get_environment("PLAYER_FILM")
	var seconds := OS.get_environment("PLAYER_DURATION").to_float()
	if seconds <= 0.0:
		seconds = 7200.0
	main.open_path(path)
	var p: Node = main.player
	var generation: int = p.opening_id()
	if not p.session.opened_successfully() or p.get_duration() < seconds + WARMUP + 2.0:
		_fail("provide one continuous film with audio longer than the test")
		return
	var start := Time.get_ticks_msec()
	var first := 0.0
	var previous := 0.0
	var buckets := 0
	var total := 0.0
	var count := 0
	var worst := 0.0
	var next := 0.1
	var startup_drops := -1
	var startup_peak := 0.0
	var window_end := WARMUP + WINDOW
	var last_frame := -1.0
	var last_progress := start
	while true:
		await process_frame
		var now := Time.get_ticks_msec()
		if p.opening_id() != generation or not p.is_playing() or now - last_progress > 15000:
			_fail("playback interrupted or stalled")
			return
		var pos: float = p.get_position()
		if pos < next:
			continue
		next = (floorf(pos * 10.0) + 1.0) / 10.0
		var stats: Dictionary = p.source.get_stats()
		var frame := float(stats.get("frame_time", -1))
		if not p.audio.playing or frame < 0.0 or frame < last_frame:
			_fail("missing audio or non-monotonic picture clock")
			return
		if frame > last_frame:
			last_progress = now
		last_frame = frame
		var offset: float = (p._audio_clock() - frame) * 1000.0
		if pos < WARMUP:
			startup_peak = maxf(startup_peak, absf(offset))
			continue
		if startup_drops < 0:
			startup_drops = int(stats.get("frames_dropped", 0))
			print("Startup first 15s peak offset %.2fms dropped %d" % [startup_peak, startup_drops])
		total += offset
		count += 1
		if pos < window_end:
			continue
		if count < 50:
			_fail("insufficient samples in sync window")
			return
		window_end += WINDOW
		previous = total / count
		if buckets == 0:
			first = previous
		worst = maxf(worst, absf(previous - first))
		buckets += 1
		if buckets % 6 == 0 or buckets == 1:
			print("AV window %.1fs wall %.1fs offset %.2fms drift %.2fms dropped %d" % [
					pos, (now - start) / 1000.0, previous, previous - first, stats.get("frames_dropped", -1)])
		count = 0
		total = 0.0
		if buckets * WINDOW >= seconds:
			print("AV drift %s" % JSON.stringify({"media_s": pos, "wall_s": (now - start) / 1000.0,
					"windows": buckets, "first_ms": first, "last_ms": previous, "worst_change_ms": worst,
					"startup_drops": startup_drops, "startup_peak_ms": startup_peak,
					"dropped": int(stats.get("frames_dropped", 0)) - startup_drops}))
			if worst > LIMIT_MS or absf(first) > 2.0 * LIMIT_MS:
				_fail("clock change exceeds a frame or initial offset exceeds two frames")
				return
			print("test_av_drift: %d checks, all passed" % buckets)
			quit()
			return
