extends SceneTree

## Real room and player with deterministic timing windows. QUALITY_CLIP adds a
## second run using measured viewport times under a deliberately tight budget.
const EnvRoom := preload("res://scripts/env/env_room.gd")
const BUSY := {"frames": 60, "fps": 60.0, "gpu_ms": 15.0, "cpu_ms": 1.0}
const CPU := {"frames": 60, "fps": 60.0, "gpu_ms": 3.0, "cpu_ms": 16.0}
const CLEAR := {"frames": 90, "fps": 90.0, "gpu_ms": 6.0, "cpu_ms": 1.0}
const EASY := {"frames": 90, "fps": 90.0, "gpu_ms": 3.0, "cpu_ms": 1.0}
const CAPPED := {"frames": 30, "fps": 30.0, "gpu_ms": 2.0, "cpu_ms": 2.0}

var main: Node3D
var q: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _room() -> Node3D:
	var room := EnvRoom.new()
	room.doc = EnvRoom.load_doc("res://environments/cinema.env.json").duplicate(true)
	room.doc.room.merge({"reflection_floor": -3.0, "reflection": true})
	room.doc.systems.append({"system": "weather", "params": {"mode": "heavy",
			"areas": [{"min": [-8.0, 0.0, -8.0], "max": [8.0, 6.0, 0.0]}],
			"particles": 1000, "puddle": true, "puddle_center": [0.0, -3.0, -11.5]}})
	room.doc.systems.append({"system": "atmosphere", "params": {"beam_haze": 0.65, "breath": 0.5,
			"fog": 0.4, "fog_center": [0.0, -3.0, -11.0], "fog_size": [18.0, 5.0]}})
	main.use_environment(room, "quality_test")
	return room


func feed(sample: Dictionary, seconds: int, hz := 90) -> void:
	for i in seconds:
		q.observe(sample, hz, 1.0)


func _timing() -> void:
	feed(BUSY, 4)
	check("room start and two busy seconds do not cause a change", q.level == 0)
	q.observe({}, 90, 1.0)
	feed(BUSY, 2)
	check("missing samples break a pressure streak", q.level == 0)
	feed(CAPPED, 15)
	check("low frame rate alone leaves the room intact", q.level == 0)
	for i in 18:
		feed(CLEAR if i % 2 else BUSY, 1)
	check("alternating samples stay at full detail", q.level == 0)
	feed(BUSY, 3)
	check("sustained GPU pressure sheds effects first", q.level == 1)
	feed(CPU, 4)
	check("second reduction waits for the first to settle", q.level == 1)
	feed(CPU, 1)
	check("CPU render pressure can reduce detail", q.level == 2)
	feed(CLEAR, 13)
	check("short recovery holds", q.level == 2)
	feed(CLEAR, 1)
	check("recovery brings back detail first", q.level == 1)
	feed(BUSY, 5)
	check("failed recovery returns to reduced detail", q.level == 2)
	feed(CLEAR, 80)
	check("the same margin cannot trigger repeated oscillation", q.level == 2)
	feed(EASY, 12)
	check("larger headroom retries detail", q.level == 1)
	feed(EASY, 14)
	check("another clear interval restores all effects", q.level == 0)
	q.reset()
	feed({"frames": 72, "fps": 72, "cpu_ms": 12.0}, 10, 72)
	check("12 ms fits the 72 Hz budget", q.level == 0)
	feed(BUSY, 10, 0)
	check("unknown refresh is never guessed", q.level == 0)


func _run() -> void:
	await frames(6)
	q = main.features.room_quality
	check("adaptive by default", q.enabled and q.is_processing())
	var room := _room()
	var clip := OS.get_environment("QUALITY_CLIP")
	main.open_path(clip if clip != "" else "stub://flat_mono")
	main.ui.hide_panel()
	var f: Node = main.features
	f.projector.set_beam(true)
	f.reflection.set_enabled(true)
	var sub: Node = f.subtitles
	if clip == "":
		sub.select_track(0)
		sub.add_event(0.0, 80.0, "A legible subtitle")
	else:
		check("fixture includes a subtitle track", not sub.tracks.is_empty())
		if not sub.tracks.is_empty():
			sub.select_track(sub.tracks[0].index)
	await frames(8)
	if clip != "":
		var logger: Node = main.get_node_or_null("LongFrames")
		check("long-frame logging enabled in the rendering test", logger != null)
		f.latency.rate_override = 1000
		var end := Time.get_ticks_msec() + 16000
		while q.level == 0 and Time.get_ticks_msec() < end:
			await process_frame
		check("live timing loop reduces the room under a 1 ms test budget", q.level > 0 and q._perf != null)
		check("H.264 and AAC continue", main.player.source.has_frame() and main.player.get_position() > 0.3
				and main.player.audio.playing and not main.player.audio.stream_paused)
		f.latency.rate_override = 0
	q.set_process(false)
	q.reset()
	_timing()
	q.reset()
	await frames(4)
	var weather: Node = room.host.system("weather")
	var haze: Node = room.host.system("atmosphere")
	var drops: GPUParticles3D = weather._areas[0][0]
	var rain := drops.amount_ratio
	var before: float = main.player.get_position()
	var source: Object = main.player.source
	var stream: AudioStream = main.player.audio.stream
	var screen: Node = main.screen
	var camera: Node = main.camera
	var panel: Node = main.ui.panel
	var hand: Node = main.ui.pointer_hand
	var scale: float = root.scaling_3d_scale
	var canvas: Vector2i = sub.display.get_canvas_size()
	check("subtitle visible before reducing detail (%s, track %d, %d events)" % [sub.text, sub.track, sub.event_count()],
			sub.display.is_showing() and sub.text.contains("A legible subtitle"))
	check("film, reflection, projector, rain and haze present", main.screen.is_shown() and f.reflection.is_showing()
			and f.projector.motes.emitting and rain > 0.0 and haze.fog_node().visible and weather._puddle.visible)
	feed(BUSY, 5)
	await frames(4)
	check("reflection and beam disappear with settings preserved", f.reflection.enabled and f.projector.beam
			and not f.reflection.is_showing() and not f.projector.motes.emitting and not haze.beam().visible)
	check("the room's own beam stays off too", not room.host.system("screen_frame")._beam_root.visible)
	check("lighter rain without changing weather", is_equal_approx(drops.amount_ratio, rain * 0.4)
			and is_equal_approx(weather.falling_amount(), rain) and not weather._puddle.visible and haze.fog_node().visible)
	feed(BUSY, 5)
	await frames(5)
	check("second stage cuts fog and precipitation", room.host.quality_step == 2 and not drops.emitting
			and not haze.fog_node().visible and not haze.breath_node().visible)
	check("video clock advances on the same source and sound stream", main.player.source == source
			and main.player.is_playing() and main.player.get_position() > before and main.player.audio.stream == stream)
	check("camera, hand, panel and screen stay in place", main.camera == camera and main.ui.pointer_hand == hand
			and main.ui.panel == panel and main.screen == screen and main.screen.is_shown())
	check("subtitle still visible (%s, track %d, %d events)" % [sub.text, sub.track, sub.event_count()],
			sub.display.is_showing() and sub.text.contains("A legible subtitle"))
	check("subtitle canvas and eye scale unchanged", sub.display.get_canvas_size() == canvas
			and canvas.x > 0 and root.scaling_3d_scale == scale)
	main.player.pause()
	check("pause holds detail level and releases timing", q.level == 2 and q._perf == null)
	f.projector.set_beam(false)
	main.player.play()
	feed(CLEAR, 14)
	await frames(3)
	check("recovery restores only detail", q.level == 1 and drops.emitting and haze.fog_node().visible
			and not f.reflection.is_showing())
	feed(CLEAR, 14)
	await frames(3)
	check("recovery honours changes made under load", q.level == 0 and not f.projector.beam_mesh.visible
			and f.reflection.is_showing() and weather._puddle.visible and is_equal_approx(drops.amount_ratio, rain))
	feed(BUSY, 5)
	q.set_enabled(false)
	await frames(3)
	if clip != "":
		var timing: Node = q.RoomPerf.ensure(self)
		check("shared viewport measurements survive switching off", timing.measuring()
				and not timing._holds.has(q.get_instance_id()))
	check("switch off restores immediately", not q.is_processing() and room.host.quality_step == 0
			and f.reflection.is_showing() and not main.settings.get_value("rendering", "adaptive_room", true))
	q.set_enabled(true)
	feed(BUSY, 10)
	var other := EnvRoom.new()
	var base := EnvRoom.new()
	base.name = "Base"
	other.add_child(base)
	var old: Node = main.use_environment(other, "other", false, true)
	check("switch rooms restores the detached room too", old == room and old.host.quality_step == 0 and q.level == 0)
	old.queue_free()
	feed(BUSY, 10)
	check("a personal room and its base adapt together", other.host.quality_step == 2 and base.host.quality_step == 2)
	main.close_media()
	check("closing the film restores all detail", q.level == 0 and not f.reflection.reduced and not f.projector.reduced
			and other.host.quality_step == 0 and base.host.quality_step == 0)
	print("test_room_quality: %d checks, %d failures" % [checks, failures])
	quit(failures)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)
