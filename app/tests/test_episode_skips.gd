extends SceneTree

const Skips := preload("res://scripts/play/episode_skips.gd")
const Matcher := preload("res://scripts/play/repeated_intro.gd")
const FileKey := preload("res://scripts/play/file_key.gd")

var main: Node3D
var s: Skips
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


func _run() -> void:
	for i in 6:
		await process_frame
	s = main.features.skips
	check("no markers without a file", not s.available() and s.offer.is_empty())
	check("chapter aliases", Skips.classify(" Opening Credits ") == "intro" and Skips.classify("前情回顾") == "recap"
			and Skips.classify("Previously on Example") == "recap" and Skips.classify("ED") == "credits")
	check("ordinary scenes", Skips.classify("Opening scene") == "" and Skips.classify("Credit score") == "")
	_matcher()
	var one := "stub://flat_mono"
	var two := "stub://flat_sbs"
	var queue: Array[String] = [one, two]
	main.open_path(one, true, queue)
	main.player.pause()
	main.player.seek(1.0)
	check("opening chapter offered", s.origin("intro") == "chapter" and s.label() == "Skip intro")
	var old := s.offer
	main.player.seek(121.0)
	s.activate(old)
	check("outdated offer ignored after seek", main.player.get_position() == 121.0 and s.offer.is_empty())
	s.edit("intro", {"start": 12.0, "end": 44.0})
	s.edit("recap", {"start": 0.0, "end": 12.0})
	s.edit("credits", {"start": 520.0, "end": 590.0})
	main.player.seek(0.0)
	check("recap starts at zero", s.label() == "Skip recap")
	s.activate(s.offer)
	check("adjacent intro at exclusive end", s.label() == "Skip intro" and main.player.get_position() == 12.0)
	s.activate(s.offer)
	check("correction followed, still paused", main.player.get_position() == 44.0 and not main.player.is_playing()
			and s.offer.is_empty())
	for bad in [[0.0, 600.0], [-1.0, 4.0], [15.0, 14.0], [0.0, INF], [0.0, NAN]]:
		s.edit("intro", {"start": bad[0], "end": bad[1]})
	check("bad times and skip to EOF rejected", s.marker("intro").end == 44.0)
	main.open_path(one, true, queue)
	main.player.pause()
	check("saved times survive reopen", s.origin("intro") == "saved" and s.marker("intro").end == 44.0)
	main.player.seek(590.0)
	check("post-credits scene has no prompt", s.offer.is_empty())
	main.player.seek(545.0)
	check("play next works with continuous play off", s.label() == "Play next" and not main.features.queue.continuous)
	old = s.offer
	main.features.queue.clear_upcoming()
	s.activate(old)
	check("removed queue entry cannot play", main.current_path == one and s.offer.is_empty())
	main.open_path(one, true, queue)
	main.player.seek(545.0)
	s.activate(old)
	check("same path, different opening", main.current_path == one)
	s.activate(s.offer)
	check("manual advance, edits scoped to file", main.current_path == two and s.origin("intro") == "chapter")
	s.edit("credits", {"start": 520.0, "end": 600.0})
	main.player.seek(560.0)
	check("no wrap at last episode", s.offer.is_empty())
	s.edit("intro", false)
	main.open_path(two, true, queue)
	check("suppression survives reopen", s.origin("intro") == "disabled")
	s.edit("intro", null)
	check("chapter restored", s.origin("intro") == "chapter")
	s.edit("recap", {"start": 0.0, "end": 7.0})
	main.player.seek(2.0)
	check("manual recap takes priority over an overlapping chapter", s.label() == "Skip recap")
	var controls: Node = main.ui.ui.quick.skips
	controls.toggle.button_pressed = true
	controls.kinds.get_child(1).pressed.emit()
	controls._mark("end")
	controls.reset.pressed.emit()
	check("discarding a draft preserves prior correction", s.marker("recap").get("end") == 7.0
			and controls.save.disabled)
	main.settings.set_value("episode_skips", FileKey.key(one), {"intro": {"start": "bad", "end": 1}})
	main.open_path(one, true, queue)
	check("malformed setting ignored", s.origin("intro") == "chapter")
	main.close_media()
	check("close clears action and editing", s.offer.is_empty() and not s.available())
	if OS.has_environment("SKIP_CLIP"):
		await _media(OS.get_environment("SKIP_CLIP"))
	print("test_episode_skips: %d checks, %d failures" % [checks, failures])
	quit(failures)


func _matcher() -> void:
	check("only nearby local episodes", Matcher.neighbours("/tv/Show S01E02.mp4", "/tv/Show S01E01.mp4")
			and not Matcher.neighbours("/tv/A S01E02.mp4", "/tv/B S01E03.mp4")
			and not Matcher.neighbours("/tv/S01E02.mp4", "/tv/S02E03.mp4")
			and not Matcher.neighbours("smb://share/S01E02.mp4", "smb://share/S01E03.mp4"))
	var a := []
	var b := []
	for i in 4:
		a.append({"start": 4 * i, "end": 4 * i + 3, "text": "line %d" % i})
		b.append({"start": 4 * i + 15, "end": 4 * i + 18, "text": "LINE %d" % i})
	check("consistent shifted block", Matcher.match_cues(a, b) == {"start": 0, "end": 15})
	b[2].start += 2
	check("timing disagreement", Matcher.match_cues(a, b).is_empty())
	for cue: Dictionary in a:
		cue.text = "[music]"
	check("repeated noise alone rejected", Matcher.match_cues(a, a).is_empty())


func _media(one: String) -> void:
	var two := one.replace("S01E01", "S01E02")
	var three := one.replace("S01E01", "S01E03")
	var queue: Array[String] = [one, two, three]
	main.open_path(one, true, queue)
	main.ui.hide_panel()
	for i in 10:
		await process_frame
	check("decoder read all chapter markers", s.origin("intro") == "chapter" and s.origin("recap") == "chapter"
			and s.origin("credits") == "chapter")
	main.player.seek(1.0)
	s.activate(s.offer)
	check("real recap leads to intro", s.label() == "Skip intro" and main.player.get_position() == 5.0)
	s.activate(s.offer)
	check("intro seeks to first scene", main.player.get_position() == 20.0)
	var deadline := Time.get_ticks_msec() + 8000
	while main.player.is_settling() and Time.get_ticks_msec() < deadline:
		await process_frame
	check("decoder settles on scene", main.player.source.has_frame() and not main.player.is_settling()
			and absf(main.player.get_position() - 20.0) < 1.0)
	main.player.seek(57.0)
	check("bonus scene after credits", s.offer.is_empty())
	main.player.seek(51.0)
	s.activate(s.offer)
	check("next episode from credits", main.current_path == two and s.origin("intro") == "")
	s.scan()
	check("local scan dispatched", s.scanning)
	deadline = Time.get_ticks_msec() + 5000
	while s.scanning and Time.get_ticks_msec() < deadline:
		await process_frame
	check("repeated local subtitle run", s.origin("intro") == "repeat"
			and s.marker("intro").start == 6.0 and s.marker("intro").end == 25.0)
	main.player.seek(7.0)
	check("match is optional", s.label() == "Skip intro" and main.player.get_position() == 7.0)
	s.edit("intro", {"start": 6.0, "end": 23.0})
	s.activate(s.offer)
	check("viewer overrides local result", main.player.get_position() == 23.0)
	main.open_path(three, true, queue)
	s.scan()
	main.open_path(one, true, queue)
	while s.scanning:
		await process_frame
	check("late result does not leak across episodes", not s.checked and s.origin("intro") == "chapter")
	main.close_media()
