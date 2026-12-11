extends SceneTree

## Regression cases for docs/improvement-plan.md 1, 3–9. The player is real, the decoder
## deliberately stays behind the requested time. Run with the playback fork, --headless --xr-mode off.
const Source := preload("res://scripts/video/video_source.gd")
const Playback := preload("res://scripts/playback_controller.gd")
const Resume := preload("res://scripts/play/resume.gd")
const Settings := preload("res://scripts/app_settings.gd")
const Sleep := preload("res://scripts/comfort/sleep_timer.gd")
const Subtitles := preload("res://scripts/play/subtitles.gd")
const Stub := preload("res://scripts/video/stub_video_source.gd")
const FILM := "smb://example/fixtures/film.mkv"

class Delayed extends Source:
	var position := 0.0
	var duration := 5400.0
	var targets: Array[float] = []

	func get_position() -> float:
		return position

	func get_duration() -> float:
		return duration

	func can_seek() -> bool:
		return true

	func seek(seconds: float) -> void:
		targets.append(seconds)

	func is_settling() -> bool:
		return true


class Fixture extends Node3D:
	signal file_opened(path: String)
	var settings := Settings.new()
	var player := Playback.new()
	var current_path := ""
	var auto_advance := false
	var features := self
	var room_light := self
	var screen := self
	var material := self
	var resume := Resume.new()
	var timer := Sleep.new()
	var light := 1.0

	func _ready() -> void:
		settings.read_only = true
		add_child(player)
		player.opened.connect(func() -> void: file_opened.emit(current_path))
		resume.main = self
		add_child(resume)
		timer.main = self
		add_child(timer)
		timer.set_process(false) # Test ticks are explicit.

	func open(p: String, src: Object) -> void:
		current_path = p
		player.adopt(src)

	func display_title() -> String:
		return current_path.get_file()

	func remaining() -> float:
		return player.get_duration() - player.get_position()

	func remaining_real() -> float:
		return remaining() / player.speed

	func set_factor(_key: String, level: float, _seconds := 0.0) -> void:
		light = level

	func set_shader_parameter(_key: String, _level: float) -> void:
		pass


var checks := 0
var failed := 0
var app := Fixture.new()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)


func _initialize() -> void:
	await process_frame
	root.add_child(app)
	await _history()
	_skips()
	_sleep()
	_subtitles()
	app.player.close()
	app.queue_free()
	await process_frame
	print("test_playback_repairs: %d checks, %d failures" % [checks, failed])
	quit(failed)


func _history() -> void:
	var r := app.resume
	var original := Delayed.new()
	original.position = 2000.0
	app.open(FILM, original)
	r._process(5.0)
	var before := r.entry_for(FILM)
	check("saved a real bookmark", before.get("position") == 2000.0)
	var stand_in := Stub.new()
	stand_in.attach(app.player)
	stand_in.open_placeholder(FILM, "simulated failure")
	app.open(FILM, stand_in)
	await process_frame
	check("failed open does not resume", not app.player.is_settling() and r.pending_position < 0.0)
	stand_in.seek(85.0)
	r._process(6.0)
	app.player.pause()
	r.save_now()
	check("pause, autosave and sleep cannot finish the film", r.entry_for(FILM) == before)
	var retry := Delayed.new()
	app.open(FILM, retry)
	await process_frame
	check("successful retry resumes with rewind", retry.targets == [1997.0])
	r.mode = "ask"
	var chosen := Delayed.new()
	app.open(FILM, chosen)
	var requested := r.pending_position
	r.accept_current_opening()
	await process_frame
	check("Continue watching explicitly accepts the saved position", requested > 0.0
			and chosen.targets == [requested - Resume.REWIND])
	app.open(FILM, Delayed.new())
	check("a normal opening still asks", r.pending_position > 0.0)
	r.mode = "auto"

	# Discard pending seeks even when a retry reuses the same path.
	var other := Delayed.new()
	app.open(FILM, Delayed.new())
	app.open("stub://different", other)
	await process_frame
	check("open twice, no cross-file seek", other.targets.is_empty())
	var same := Delayed.new()
	var target := r.position_for(FILM) - Resume.REWIND
	app.open(FILM, Delayed.new())
	app.open(FILM, same)
	await process_frame
	check("only the last opening of the same path resumes", same.targets == [target])
	var closed := Delayed.new()
	app.open(FILM, closed)
	app.player.close()
	await process_frame
	check("close cancels pending resume", closed.targets.is_empty() and not app.player.is_settling())
	var swap := Delayed.new()
	swap.position = 300.0
	app.open(FILM, swap)
	await process_frame
	check("already playing picture in picture keeps position", swap.targets.is_empty())

	var clip := Delayed.new()
	clip.duration = 45.0
	clip.position = 5.0
	app.open("clip.mp4", clip)
	r._process(5.0)
	check("five seconds is not watched", r.entry_for("clip.mp4").is_empty())
	clip.position = 35.0
	r._process(5.0)
	check("short clip still in progress", r.position_for("clip.mp4") == 35.0)
	clip.position = 41.0
	r._process(5.0)
	check("last tenth of clip", r.entry_for("clip.mp4")["finished"])
	clip.duration = 12.0
	clip.position = 1.0
	app.open("tiny.mp4", clip)
	r._process(0.1)
	app.player.ended.emit()
	check("natural end marks very short clip", r.entry_for("tiny.mp4")["finished"])


func _skips() -> void:
	var p := app.player
	var slow := Delayed.new()
	slow.position = 10.0
	slow.duration = 45.0
	app.open("slow.mp4", slow)
	for step: float in [10.0, 10.0, -10.0, 60.0, -60.0]:
		p.seek_relative(step)
	check("pending target, reverse and clamp", slow.targets == [20.0, 30.0, 20.0, 45.0, 0.0])
	p.seek(32.0)
	p._process(0.01)
	p.close()
	check("closed source dropped its hold", not p.is_settling())
	p._use_source(Delayed.new())
	check("fresh clock", p.get_position() == 0.0 and not p.is_settling())
	p.seek(20.0)
	app.open("adopted.mp4", Delayed.new())
	check("adoption also resets", p.get_position() == 0.0 and not p.is_settling())


func _sleep() -> void:
	var src := Delayed.new()
	app.open("sleep.mp4", src)
	var sl := app.timer
	for rate: float in [0.5, 1.0, 2.0]:
		app.player.speed = rate
		src.position = src.duration - 60.0 * rate
		app.player.play()
		sl.start_end_of_file()
		check("60 real seconds at %s" % rate, sl.remaining() == 60.0)
		sl._process(0.1)
		src.position += 30.0 * rate
		sl._process(30.0)
		var midway := app.light
		sl._process(90.0)
		check("stall holds the fade at %s" % rate, sl.active and sl.fading and app.player.is_playing()
				and midway == app.light and midway < 1.0)
		app.player.pause()
		check("pause restores levels", sl.active and not sl.fading and app.light == 1.0)
		app.player.play()
		sl._process(0.1)
		src.position = src.duration
		sl._process(0.1)
		check("sleep at film end", not sl.active and not app.player.is_playing())
	src.position = src.duration - 45.0
	app.player.play()
	sl.start_end_of_file()
	sl._process(0.1)
	app.player.speed = 0.5
	sl._process(0.1)
	check("slowing down is not a loop", sl.active and not sl.fading and app.player.is_playing())
	sl.cancel()


func _subtitles() -> void:
	var cues := Subtitles.EventList.new()
	cues.add([0.0, 90.0, "sign", {}, 1])
	cues.add([60.0, 63.0, "line", {}, 2])
	check("two active cues at 61 seconds", cues.active(61.0).size() == 2)
	check("explicit end is exclusive", cues.active(89.9).size() == 1 and cues.active(90.0).is_empty())
	cues.add([1.0, 100.0, "", {"bitmap": true, "images": [1]}, 4])
	check("long bitmap inserted out of order", cues.active(98.0).size() == 1)
	cues.add([100.0, -1.0, "open", {}, 3])
	check("unknown end remains bounded", cues.active(109.0).is_empty())
	cues.clear()
	for i in Subtitles.MAX_EVENTS + 1:
		cues.add([float(i), float(i + 1), "line", {}, i])
	check("bounded event and duplicate caches", cues.events.size() == Subtitles.MAX_EVENTS
			and cues.seen.size() == Subtitles.MAX_EVENTS)
	var first := [0.0, 1.0, "line", {}, 0]
	check("seek back accepts evicted cue", cues.add(first))
	check("cue remains visible and deduplicated", cues.active(0.5).size() == 1 and not cues.add(first))
	check("both caches still bounded", cues.seen.size() == Subtitles.MAX_EVENTS
			and cues.events.size() == Subtitles.MAX_EVENTS)
