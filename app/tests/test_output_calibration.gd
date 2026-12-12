extends SceneTree

## With OUTPUT_CLIP set, run against a film with audio on the playback fork under a real display.
const PCAudio := preload("res://scripts/dev/pc_audio.gd")
var main: Node3D
var count := 0
var failed := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	main.settings.set_value("spatial", "output", "speakers")
	main.settings.set_value("audio", "volume", 0.6)
	main.settings.set_value("audio", "av_offset_90", 0.015)
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func _run() -> void:
	main.set_environment("void")
	var clip := OS.get_environment("OUTPUT_CLIP")
	main.open_path(clip if clip != "" else "stub://flat_mono")
	var p: Node = main.player
	var sp: Node = main.features.speakers
	var lat: Node = main.features.latency
	for i in 120:
		await process_frame
		if p.is_playing() and p.audio.playing:
			break
	var src: Object = p.source
	var start: float = p.get_position()
	check(p.is_playing() and (clip == "" or p.audio.playing), "playing with an audio track")
	lat.rate_override = 90
	lat._check()
	check(is_equal_approx(main.volume, 0.6) and is_equal_approx(lat.base_offset, 0.015), "legacy defaults")
	var effects := AudioServer.get_bus_effect_count(0)
	main.set_volume(0.4)
	main.set_av_offset(0.035)
	lat.set_bass(-3.0)
	sp.set_output("headphones")
	check(is_equal_approx(main.volume, 0.4) and is_zero_approx(lat.bass), "new output starts quietly and flat")
	check(AudioServer.get_bus_effect_count(0) == effects, "flat bypass")
	main.set_volume(0.3)
	lat.set_treble(2.0)
	sp.set_profile_tuning({"itd_scale": 1.1})
	sp.set_profile_eq([{"type": "peak", "freq": 1000.0, "gain_db": 1.0, "q": 1.0}])
	main.set_av_offset(-0.025)
	await process_frame
	sp.set_output("bluetooth")
	check(sp.profile_settings().tuning.is_empty() and sp.profile_settings().eq.is_empty(), "separate wireless tuning")
	main.set_volume(0.2)
	main.set_av_offset(-0.145)
	lat.rate_override = 72
	main.set_av_offset(-0.12)
	sp.set_output("speakers")
	check(is_equal_approx(main.volume, 0.4) and is_equal_approx(lat.bass, -3.0)
			and is_equal_approx(p.av_offset, 0.035), "speakers at a new rate")
	sp.set_output("auto")
	sp._detected("bluetooth")
	sp._detected("")
	check(is_equal_approx(main.volume, 0.2) and is_equal_approx(p.av_offset, -0.12), "wireless at 72 Hz")
	lat.rate_override = 90
	lat._check()
	check(is_equal_approx(p.av_offset, -0.145), "wireless at 90 Hz")
	sp.set_output("headphones")
	check(is_equal_approx(p.av_offset, -0.025) and is_equal_approx(main.volume, 0.3), "wired at 90 Hz")
	check(is_equal_approx(lat._eq.get_band_gain_db(5), 2.0) and is_zero_approx(lat.bass)
			and AudioServer.get_bus_effect_count(0) == effects + 1, "one EQ, wired treble")
	check(is_equal_approx(sp.profile_settings().tuning.itd_scale, 1.1) and sp.profile_settings().eq.size() == 1,
			"wired spatial settings")
	var pc := PCAudio.start(main, "127.0.0.1:1", false, "capture")
	await process_frame
	await process_frame
	check(sp.profile() == "pc" and sp.output == "headphones", "PC override preserves selection")
	main.set_volume(0.25)
	pc._delay = 0.1
	main.set_av_offset(0.02)
	check(is_equal_approx(pc._base_offset, 0.02) and is_equal_approx(p.av_offset, -0.08), "delay stays separate")
	var samples := PackedVector2Array()
	samples.resize(512)
	samples.fill(Vector2(0.5, -0.5))
	var pcm: PackedByteArray = pc._encode_frames(samples)
	check(pcm.decode_s16(0) == 4095 and pcm.decode_s16(2) == -4095, "PC stereo volume")
	lat.set_bass(6.0)
	pcm = pc._encode_frames(samples)
	check(pcm.decode_s16(2044) > 8000, "PC bass gain")
	PCAudio.stop()
	check(sp.profile() == "headphones" and is_equal_approx(p.av_offset, -0.025), "restore after disconnect")
	sp.set_output("pc")
	check(is_equal_approx(p.av_offset, 0.02) and is_equal_approx(main.volume, 0.25)
			and is_equal_approx(lat.bass, 6.0), "PC calibration excludes network correction")
	sp.set_output("bluetooth")
	await create_timer(0.6).timeout
	check(p.source == src and p.is_playing(), "switching keeps the film open and playing")
	if clip != "":
		check(p.get_position() > start and p.audio.playing, "film clock and sound continue")
	p.pause()
	sp.set_output("headphones")
	await process_frame
	check(not p.is_playing() and src == p.source, "switch while paused")
	if OS.get_environment("OUTPUT_SHOT") != "":
		main.ui.show_panel()
		var pane: Node = main.ui.ui
		pane.show_tab(pane.Tab.SOUND)
		pane.show_section("Level and timing")
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	print("test_output_calibration: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
