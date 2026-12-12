extends SceneTree

## Run directly for counter and UI checks. tools/test_playback_health.py adds
## real H.264/AAC playback and a loopback server that stops delivering bytes.
const Health := preload("res://scripts/play/playback_health.gd")
const I18n := preload("res://scripts/i18n.gd")

var main: Node3D
var checks := 0
var failures := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func sample(t: float, overrides := {}) -> Dictionary:
	var s := {"time": t, "opening": 1, "target": 24.0, "frames_decoded": roundi(24 * t),
			"frames_ready": 3, "video_queue": 20, "frames_error": 0, "frames_dropped": 0,
			"audio": true, "audio_underruns": 0, "audio_buffered": 0.6, "network": true,
			"net_stalls": 0, "net_waits": 2, "net_buffered_bytes": 50000, "hz": 90, "render_ms": 6.0}
	s.merge(overrides, true)
	return s


func _counters() -> void:
	var h := Health.new()
	h._state = "playing"
	h.observe(sample(0))
	check("no diagnosis from an initial snapshot", h.latest.is_empty())
	h.observe(sample(1))
	check("full queues and normal decode", h.latest.issues.is_empty())
	h.observe(sample(1.5, {"render_ms": 18.0, "frames_dropped": 3}))
	check("drops acknowledged while rendering evidence builds", h.latest.issues == ["drops"])
	h.reset()
	h._state = "playing"
	h.observe(sample(1))
	h.observe(sample(2, {"net_waits": 6}))
	check("ordinary reads are not starvation", h.latest.issues.is_empty())
	h.observe(sample(3, {"net_waits": 6, "net_stalls": 1, "audio_underruns": 1}))
	check("NAS stall explains simultaneous underrun", h.latest.issues == ["network"])
	h.observe(sample(4, {"net_waits": 6, "net_stalls": 1, "audio_underruns": 1}))
	check("old stalls no longer active", h.latest.issues.is_empty() and h.summary(4).contains("Last 30 s"))
	check("old stalls expire", not h.summary(34).contains("Network starvation"))
	h.reset()
	h.observe(sample(0))
	var dry := {"frames_ready": 0, "net_buffered_bytes": 0, "frames_decoded": 4, "video_queue": 0}
	h.observe(sample(1, dry))
	check("one low sample inconclusive", h.latest.issues.is_empty())
	h.observe(sample(2, dry))
	check("HTTP wait with no SMB counters", h.latest.issues == ["network"])
	h.observe(sample(3, {"frames_ready": 0, "net_buffered_bytes": 0, "frames_decoded": 6,
			"video_queue": 0, "eof": true, "audio_buffered": 0.0}))
	check("drained at end of file", h.latest.issues.is_empty())
	h.reset()
	h.observe(sample(0))
	h.observe(sample(1, {"video_queue": 0, "net_buffered_bytes": 0, "audio_underruns": 1}))
	check("drained stream explains an underrun before HTTP wait accounting", h.latest.issues == ["network"])
	h.reset()
	h.observe(sample(0))
	h.observe(sample(1, {"frames_ready": 0, "frames_decoded": 10}))
	check("a single slow interval is inconclusive", h.latest.issues.is_empty())
	h.observe(sample(2, {"frames_ready": 0, "frames_decoded": 20}))
	check("backlog and slow decoder", h.latest.issues == ["decoder"])
	h.observe(sample(3, {"frames_error": 2, "frames_dropped": 3}))
	check("error frames have direct evidence", h.latest.issues == ["damage"])
	h.observe(sample(4, {"frames_error": 2, "frames_dropped": 4}))
	check("drops alone have no presumed cause", h.latest.issues == ["drops"])
	h.observe(sample(5))
	check("reset counters do not produce negative rates", h.latest.is_empty())
	h.observe(sample(6, {"audio_underruns": 1}))
	check("new audio underrun", h.latest.issues == ["audio"])
	h.observe(sample(7, {"audio_underruns": 1, "audio_buffered": 0.0}))
	h.observe(sample(8, {"audio_underruns": 1, "audio_buffered": 0.0}))
	check("persistent empty sound buffer", h.latest.issues == ["audio"])
	h.reset()
	for i in 3:
		h.observe(sample(i, {"audio": false, "audio_buffered": 0.0, "render_ms": 13.0,
				"frames_ready": 0, "frames_decoded": i * 8}))
	check("room over budget at 90 Hz without claiming decoder overload or missing audio", h.latest.issues == ["room"])
	h.observe(sample(3, {"hz": 72, "render_ms": 13.0}))
	h.observe(sample(4, {"hz": 72, "render_ms": 13.0}))
	check("13 ms fits a 72 Hz display", h.latest.issues.is_empty() and h.recent.is_empty())
	h.observe(sample(5, {"opening": 2, "frames_error": 23}))
	check("new opening has a fresh baseline", h.latest.is_empty())
	h.reset()
	for i in 3:
		h.observe(sample(i, {"target": 12.0, "frames_ready": 0, "frames_decoded": i * 12}))
	check("half speed uses its own target", h.latest.issues.is_empty())
	h.observe(sample(8, {"target": 12.0, "frames_error": 1}))
	check("gap in observation discarded", h.latest.is_empty())
	h.reset()
	h._state = "playing"
	h.observe({"time": 1.0})
	h.observe({"time": 2.0})
	check("unknown counters avoid a clean bill of health", h.summary().contains("Measuring"))
	h.observe({"time": 3.0, "frames_error": 1})
	h.observe({"time": 4.0, "frames_error": 2})
	check("errors still reported without decode rate", h.summary().contains("Damaged frames"))
	h.free()


func _run() -> void:
	await frames(6)
	_counters()
	var ui: Node = main.ui.ui
	var tab: Node = ui.system
	var h: Node = main.features.playback_health
	main.set_environment("void")
	main.ui.show_panel()
	ui.show_tab(ui.Tab.SYSTEM)
	ui.show_section("Views")
	await frames(4)
	check("monitor off at startup", not h.is_processing() and not tab._health_label.visible)
	tab._health_toggle.button_pressed = true
	check("health view explains an idle source", h.enabled and tab._health_label.is_visible_in_tree()
			and tab._health_label.text.contains("Play a video"))
	I18n.set_language("zh_CN")
	await frames(3)
	tab.tick()
	var toggle: Button = tab._health_toggle
	check("translated health view", toggle.can_auto_translate() and toggle.tr(toggle.text) == "播放状况"
			and tab._health_label.text.contains("播放"))
	I18n.set_language("en")
	main.ui.hide_panel()
	var local := OS.get_environment("HEALTH_CLIP")
	if local != "":
		main.features.latency.rate_override = 72
		main.open_path(local)
		await until(func(): return not h.latest.is_empty() and main.player.get_position() >= 3.0, 15)
		print("HEALTH local ", h.latest)
		check("real video runs with the tablet away", not main.ui.is_open() and not h.latest.is_empty()
				and h.latest.fps > 0 and h.latest.target == 24 and main.player.source.has_frame())
		check("local film supplies audio and rendering counters", h._last.has("audio_underruns")
				and h._last.get("audio", false) and h._last.get("render_ms", 0) > 0.0)
		check("local video has no network starvation", not h.recent.has("network"))
		main.player.seek(10.0)
		check("seek clears stale rates", h.latest.is_empty() and h.recent.is_empty())
	var url := OS.get_environment("HEALTH_URL")
	if url != "":
		main.open_path(url)
		await until(func(): return h.recent.has("network"), 23)
		print("HEALTH network ", h.latest, " bytes ", h._last.get("net_buffered_bytes"), " packets ", h._last.get("video_queue"))
		check("real HTTP starvation detected", h.recent.has("network") and main.player.source.has_frame()
				and main.player.get_position() > 0.3 and not h.recent.has("decoder"))
		await until(func(): return main.player.get_position() > 11.0 and not "network" in h.latest.get("issues", []), 22)
		check("delivery resumes and active alert clears", main.player.get_position() > 11.0
				and not h.latest.is_empty() and not "network" in h.latest.issues)
		main.player.pause()
		main.ui.show_panel()
		await frames(5)
		tab.tick()
		check("pause preserves a recent diagnosis", tab._health_label.text.contains("Last 30 s")
				and tab._health_label.text.contains("Network starvation"))
		check("starvation does not suggest changing tracks", not h.recent.has("audio"))
		check("recent findings visible on the tablet", tab._health_label.is_visible_in_tree()
				and tab._health_label.size.x <= ui.size.x and tab._health_label.size.y <= ui.size.y)
		var screenshot := OS.get_environment("HEALTH_SCREENSHOT")
		if screenshot != "":
			await RenderingServer.frame_post_draw
			var shot: Image = main.ui.panel.viewport.get_texture().get_image()
			shot.resize(960, roundi(960.0 * shot.get_height() / shot.get_width()), Image.INTERPOLATE_LANCZOS)
			shot.save_png(screenshot)
		main.close_media()
		check("close clears recent diagnoses", h.recent.is_empty())
	tab._health_toggle.button_pressed = false
	check("off stops sampling", not h.is_processing() and not tab._health_label.visible and h._perf == null)
	print("test_playback_health: %d checks, %d failures" % [checks, failures])
	quit(failures)


func until(condition: Callable, seconds: int) -> void:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not condition.call() and Time.get_ticks_msec() < end:
		await process_frame


func frames(count: int) -> void:
	for i in count:
		await process_frame


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)
