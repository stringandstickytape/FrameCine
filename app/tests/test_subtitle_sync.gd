extends SceneTree

const Sync := preload("res://scripts/play/subtitle_sync.gd")
var main: Node3D
var checks := 0
var failures := 0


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


func _frames() -> void:
	for i in 3:
		await process_frame


func _run() -> void:
	var s := Sync.new()
	check("two marks", s.mark(10, 11) and s.mark(20, 21) and s.estimate(false).is_empty())
	check("reject duplicate or implausible", not s.mark(10, 12) and not s.mark(40, 71) and not s.mark(NAN, 0))
	s.mark(30, 38)
	check("median rejects a late tap", is_equal_approx(s.estimate(false).delay, 1.0))
	check("need separated marks for drift", s.estimate(true).is_empty())
	s.marks.clear()
	for t: float in [500, 100, 700, 300]:
		s.mark(t - (t - 400) * 0.01, t)
	var fit := s.estimate(true)
	check("out of order marks", Sync.valid(fit) and fit.start == 100 and fit.end == 700)
	check("both ends", is_equal_approx(fit.delay, -3.0) and is_equal_approx(fit.last, 3.0))
	check("interpolation", is_equal_approx(Sync.at(500, fit.delay, fit), 1.0))
	check("before and after", Sync.at(0, fit.delay, fit) == -3 and Sync.at(800, fit.delay, fit) == 3)
	check("corrupt record refused", not Sync.valid({}) and not Sync.valid({"start": 1, "end": 300, "delay": NAN, "last": 0}))
	main.set_environment("void")
	main.open_path("stub://flat_mono")
	await _frames()
	main.player.pause()
	var subs: Node = main.features.subtitles
	var timing: Node = main.features.sub_delay
	subs.select_track(0)
	timing.set_delay(0.5)
	var k: String = timing._key()
	subs.add_event(499.0, 499.5, "At five hundred")
	main.player.seek(500.1)
	await _frames()
	check("prior delay applied", subs.text == "")
	check("preview", timing.start_preview(fit))
	await _frames()
	check("preview renders corrected line", subs.text == "At five hundred")
	check("original cue retained", subs.current_line().get("start") == 499.0)
	check("preview leaves stored timing alone", main.settings.get_value("subtitle_delay_files", k, null) == 0.5)
	check("assistant uses same clock", subs.lines_before(499.3, 1).is_empty())
	timing.cancel_preview()
	await _frames()
	check("undo restores prior delay", subs.text == "" and subs.delay == 0.5 and subs.drift.is_empty())
	check("undo cannot be saved", not timing.save_preview())
	check("save drift", timing.start_preview(fit) and timing.save_preview())
	check("saved per track", main.settings.get_value("subtitle_delay_files", k, null) == -3.0
			and main.settings.get_value("subtitle_delay_files", k + "_drift", {}) == fit)
	subs.select_track(1)
	check("second selection unaffected", subs.drift.is_empty() and subs.delay == 0.0)
	subs.select_track(0)
	check("return to corrected track", subs.drift == fit and is_equal_approx(subs.cue_time(500), 499.0))
	var flat := s.estimate(false)
	check("preview fixed timing", timing.start_preview(flat) and is_equal_approx(subs.cue_time(500), 500.0))
	timing.cancel_preview()
	check("undo restores drift", subs.drift == fit)
	timing.start_preview(flat)
	subs.select_track(1)
	check("track change discards preview", timing.preview.is_empty() and not timing.save_preview())
	subs.select_track(0)
	timing.start_preview(flat)
	main.open_path("stub://360_mono")
	await _frames()
	check("file change discards preview", timing.preview.is_empty() and subs.drift.is_empty())
	main.open_path("stub://flat_mono")
	await _frames()
	main.player.pause()
	subs.select_track(0)
	check("reopen keeps timing", subs.drift == fit)
	timing.reset()
	check("reset clears saved drift", not main.settings.has_value("subtitle_delay_files", k)
			and not main.settings.has_value("subtitle_delay_files", k + "_drift") and subs.drift.is_empty())
	var panel: Node = main.ui.ui.subtitles._sync_panel
	panel._open(true)
	check("first step explained even with hints hidden", panel._status.text.contains("Spoken now"))
	for t in [101, 201, 301]:
		subs.add_event(t, t + 4, "Sample " + str(t))
		main.player.seek(t + 1.25)
		await _frames()
		panel.tick()
		panel._spoken()
	check("three marks in panel", panel.session.marks.size() == 3 and not panel._preview.disabled)
	panel._undo_mark()
	check("undo last mark", panel.session.marks.size() == 2 and panel._preview.disabled)
	panel._drift.button_pressed = true
	check("drift guidance", panel._status.text.contains("minute apart"))
	panel._drift.button_pressed = false
	panel._hold_line()
	panel._replay()
	check("replay with held line", panel.held.get("start") == 301 and main.player.is_playing() and main.player.get_position() < 301)
	main.player.pause()
	main.player.seek(302.25)
	await _frames()
	panel._spoken()
	panel._try_timing()
	check("panel preview", panel._save.visible and is_equal_approx(subs.delay, 1.25))
	if DisplayServer.get_name() != "headless":
		main.ui.show_panel()
		var pane: Node = main.ui.ui
		pane.show_tab(pane.Tab.SUBTITLES)
		pane.show_section("Look and timing")
		await _frames()
		pane.subtitles.scroll_vertical = 10000
		await _frames()
		await RenderingServer.frame_post_draw
		var viewport: SubViewport = main.ui.panel.viewport
		var bounds := Rect2(Vector2.ZERO, Vector2(main.ui.panel.resolution))
		check("preview controls fit", panel._save.is_visible_in_tree() and bounds.encloses(panel._save.get_global_rect())
				and bounds.encloses(panel._restore.get_global_rect()))
		if OS.has_environment("SYNC_SHOT"):
			viewport.get_texture().get_image().save_png(OS.get_environment("SYNC_SHOT"))
		main.ui.hide_panel()
	panel._restore_timing()
	check("panel undo", not panel._save.visible and subs.delay == 0.0)
	panel._try_timing()
	panel._save.pressed.emit()
	check("panel save", not panel._body.visible and is_equal_approx(timing.delay, 1.25))
	panel._open(true)
	panel._spoken()
	subs.select_track(1)
	check("no stale marks", panel.session.marks.is_empty() and not panel._body.visible)
	print("test_subtitle_sync: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
