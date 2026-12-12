extends SceneTree

const Stub := preload("res://scripts/video/stub_video_source.gd")

class Ending extends Stub:
	func is_ended() -> bool:
		return true


var main: Node3D
var count := 0
var failed := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func _run() -> void:
	await process_frame
	var f: Node = main.features
	main.set_environment("void")
	main.close_media()
	var p: Node = main.player
	var s: RefCounted = p.session
	check(s.phase() == s.Phase.CLOSED and not p.is_playing(), "close clears intent")
	s.begin("smb://example/a")
	var prior: int = p.opening_id()
	check(s.phase() == s.Phase.OPENING and p.connecting_path == main.current_path, "opening identity")
	s.begin("smb://example/a")
	p._on_media_opened(prior, s.path, {})
	check(s.phase() == s.Phase.OPENING and not p.has_source(), "late same-path open ignored")
	main.open_path("stub://flat_sbs")
	check(s.phase() == s.Phase.BUFFERING and s.opened_successfully(), "waiting for first frame")
	for i in 5:
		await process_frame
	check(s.phase() == s.Phase.PLAYING, "clocks started")
	p.pause()
	check(s.phase() == s.Phase.PAUSED and not s.want_playing, "paused")
	p.seek(30.0)
	p.seek_relative(10.0)
	check(s.phase() == s.Phase.SEEKING and p.get_position() == 40.0, "seek target chains")
	for i in 5:
		await process_frame
	check(s.phase() == s.Phase.PAUSED and is_equal_approx(s.actual_position(), 40.0), "settled paused")
	var src := preload("res://scripts/video/stub_video_source.gd").new()
	src.attach(p)
	src.open("stub://flat_sbs")
	var old: Object = main.adopt_next("next", src, true)
	var formats := [0]
	p.format_changed.connect(func() -> void: formats[0] += 1)
	old.format_changed.emit()
	check(formats[0] == 0 and main.current_path == "next", "secondary format changes ignored")
	main.adopt_next("first", old)
	old.format_changed.emit()
	check(formats[0] == 1 and p.source == old, "swap back has exactly one listener")
	f.decoder_recovery.retry_at("stub://flat_mono", 34.0, false)
	check(s.phase() == s.Phase.RECOVERING and not p.is_playing() and s.desired_position() == 34.0, "retry intent")
	main.open_path("stub://flat_mono")
	for i in 5:
		await process_frame
	check(s.phase() == s.Phase.PLAYING and p.get_position() < 10.0, "stale retry ignored")
	var end := Ending.new()
	end.attach(p)
	end.open("stub://flat_mono")
	main.adopt_next("last", end)
	p._process(0.01)
	check(s.phase() == s.Phase.ENDED and not p.is_playing(), "clean end")
	main.open_path(OS.get_user_data_dir().path_join("missing.mp4"))
	check(s.phase() == s.Phase.FAILED and not s.opened_successfully() and not p.is_playing(), "failed attempt")
	main.close_media()
	check(s.path == "" and s.target < 0.0 and not s.failed, "clean slate")
	print("test_playback_session: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
