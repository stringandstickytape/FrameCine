extends SceneTree

## Provide CAPTION_CLIP and --whisper-dir / --whisper-model for the live test.
const Generation := preload("res://scripts/play/subtitle_generation.gd")
const Cues := preload("res://scripts/play/subtitle_file.gd")
var checks := 0
var failures := 0
var main: Node3D


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _run() -> void:
	var lines: Array[String] = []
	Generation.append_chunk(lines, [{"start": 0.0, "end": 1.5, "text": "hello"}], 0, 120)
	Generation.append_chunk(lines, [{"start": 0.75, "end": 8.0, "text": "world"},
			{"start": 6.0, "end": 7.0, "text": "beyond"}], 120, 5)
	var cues := Cues.parse("".join(lines), "srt")
	check("two cues", cues.size() == 2)
	check("second chunk timestamps", cues.size() == 2 and cues[1].start == 120.75 and cues[1].end == 125)
	check("numbering", lines[1].begins_with("2\n00:02:00,750"))
	check("hour transition", Generation._stamp(3599.9999) == "01:00:00,000")
	var job := Generation.new()
	check("no remote sources", job.generate("smb://nas/film", 0, 100.0, {}).error == "source")
	check("unknown duration", job.generate("/movie", 0, 0.0, {}).error == "source")
	main.set_environment("void")
	var gen: Node = main.features.generated
	gen.start()
	check("empty source rejected", gen.state == "source" and not gen.running())
	var clip := OS.get_environment("CAPTION_CLIP")
	if clip != "":
		await _live(clip, gen)
	print("test_subtitle_generation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _measure(gen: Node, seconds: float) -> void:
	var t0 := Time.get_ticks_msec()
	var start: float = main.player.get_position()
	var last := t0
	var gaps: Array[int] = []
	while Time.get_ticks_msec() - t0 < seconds * 1000.0 or gen.running():
		await process_frame
		var now := Time.get_ticks_msec()
		gaps.append(now - last)
		last = now
		if now - t0 > 90000:
			gen.cancel()
			break
	gaps.sort()
	var advanced: float = main.player.get_position() - start
	print("MEASURE state=%s elapsed_ms=%d frames=%d median_ms=%d p95_ms=%d max_ms=%d media_s=%.3f" %
			[gen.state, last - t0, gaps.size(), gaps[gaps.size() / 2], gaps[int(gaps.size() * 0.95)], gaps[-1], advanced])
	check("film advanced during " + str(gen.state), advanced > 0.2 and gaps.size() > 2)


func _live(clip: String, gen: Node) -> void:
	var cfg := Generation.config(self)
	check("offline tools present", cfg.cli != "" and cfg.ffmpeg != "" and cfg.model != "")
	var key := Generation.cache_path(clip, 0, cfg)
	check("separate audio cache", key != "" and key != Generation.cache_path(clip, 1, cfg))
	var other := cfg.duplicate()
	other.language = "fr"
	check("separate language cache", key != Generation.cache_path(clip, 0, other))
	other.model = ""
	check("missing model", Generation.new().generate(clip, 0, 1.0, other).get("error") == "setup")
	main.ui.hide_panel()
	main.open_path(clip)
	await create_timer(0.6).timeout
	check("real film", main.player.has_source() and main.player.source.supports_external_subtitles())
	await _measure(gen, 2.0)
	gen.start()
	check("worker started", gen.running())
	await create_timer(0.25).timeout
	gen.cancel()
	while gen.running():
		await process_frame
	check("cancel leaves no SRT", gen.state == "cancelled" and not FileAccess.file_exists(key))
	check("no temporary audio", DirAccess.get_files_at(key.get_base_dir()).is_empty())
	main.ui.ui.subtitles._generate.pressed.emit()
	await _measure(gen, 0.0)
	check("generated " + gen.state, gen.state == "ready")
	if gen.state != "ready":
		return
	var cues := Cues.load_file(key)
	check("timestamped speech", not cues.is_empty() and cues[0].start >= 0.0 and cues[-1].end <= main.player.get_duration() + 0.01)
	if main.player.get_duration() > Generation.CHUNK:
		check("speech after chunk boundary", cues.any(func(cue: Dictionary) -> bool: return cue.start >= Generation.CHUNK))
	var subs: Node = main.features.subtitles
	check("generated track selected", subs.track == gen.result.index and subs.enabled)
	check("available as a second language", subs._file_for(subs.track) == key)
	var count: int = subs.tracks.size()
	var index: int = subs.track
	gen.start()
	while gen.running():
		await process_frame
	check("cached, no duplicated track", gen.state == "cached" and subs.tracks.size() == count and subs.track == index)
	if not cues.is_empty():
		main.player.seek(cues[0].start + 0.25)
		await create_timer(0.5).timeout
		check("engine displays generated speech", subs.text != "")
	main.open_path(clip)
	await create_timer(0.3).timeout
	gen.start()
	while gen.running():
		await process_frame
	check("cache survives reopen", gen.state == "cached" and subs.enabled)
	gen.start()
	main.open_path("stub://flat_mono")
	while gen.running():
		await process_frame
	check("late result ignored", gen.state == "" and gen.result.is_empty())
