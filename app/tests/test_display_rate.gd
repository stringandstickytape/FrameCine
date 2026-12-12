extends SceneTree

## Tests for the refresh rate that fits the video (scripts/play/display_rate.gd): the rate for each frame rate, the
## modes, and when the rate is asked for. vrcmd is not run: the feature's `runner` takes the rate instead. Settings
## are read-only.
## Run: godot --xr-mode off --path app --script res://tests/test_display_rate.gd

const DisplayRate := preload("res://scripts/play/display_rate.gd")

var _failures := 0
var _checks := 0
var main: Node3D
var _asked: Array[int] = []


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	main.settings.read_only = true
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	_rates()
	await _modes()
	await _cards()
	print("test_display_rate: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _rates() -> void:
	for fps: float in [24.0, 24000.0 / 1001.0, 12.0, 36.0, 72.0, 8.0]:
		_check("%.3f fps: 72 Hz (a whole number of refreshes)" % fps, DisplayRate.rate_for(fps) == 72)
	for fps: float in [30.0, 30000.0 / 1001.0, 60.0, 60000.0 / 1001.0, 120.0, 15.0, 20.0, 10.0]:
		_check("%.3f fps: 120 Hz" % fps, DisplayRate.rate_for(fps) == 120)
	for fps: float in [25.0, 50.0, 24.959, 48.0, 90.0, 144.0, 29.0]:
		_check("%.3f fps fits neither: 72 Hz" % fps, DisplayRate.rate_for(fps) == 72)
	_check("no frame rate: no rate", DisplayRate.rate_for(0.0) == 0 and DisplayRate.rate_for(-1.0) == 0)
	_check("fits", DisplayRate.fits(72.0, 24.0) and not DisplayRate.fits(72.0, 30.0) and DisplayRate.fits(60.0, 30.0)
			and not DisplayRate.fits(60.0, 120.0) and not DisplayRate.fits(72.0, 0.0))


func _modes() -> void:
	var d: Node = main.features.display_rate
	_check("match by default", d.mode == "match")
	_check("not available in a window, and nothing asked", not d.available() and d.asked == 0)
	d.set_mode("120")
	_check("not available: a mode asks for nothing", d.asked == 0)
	d.set_mode("match")
	d.runner = func(hz: int) -> void: _asked.append(hz)
	d.idle_seconds = 0.0
	_check("available with a runner", d.available())
	_check("match with nothing open: 72 Hz", d.wanted() == 72)

	main.open_path("lab://judder_30")
	await _frames(10)
	_check("a 30 fps video: 120 Hz asked for (%s)" % str(_asked), d.wanted() == 120 and _asked == [120])
	main.open_path("lab://judder_60")
	await _frames(10)
	_check("a 60 fps video after it: nothing more to ask (%s)" % str(_asked), _asked == [120])
	main.open_path("lab://judder_24")
	await _frames(10)
	_check("a 24 fps video: 72 Hz asked for (%s)" % str(_asked), d.wanted() == 72 and _asked == [120, 72])
	main.open_path("stub://flat_sbs")
	await _frames(10)
	_check("the test pattern: 72 Hz, which it is (%s)" % str(_asked), d.wanted() == 72 and _asked == [120, 72])

	# Back to 72 Hz when the video that wanted more closes, is stopped or ends; not when it pauses.
	main.open_path("lab://judder_30")
	await _frames(10)
	main.player.pause()
	await _frames(5)
	_check("a pause leaves the rate (%s)" % str(_asked), d.wanted() == 120 and _asked == [120, 72, 120])
	main.player.play()
	await _frames(5)
	_check("and so does play after it", _asked == [120, 72, 120])
	main.close_media()
	await _frames(5)
	_check("the video is stopped: back to 72 Hz (%s)" % str(_asked), d.wanted() == 72 and _asked == [120, 72, 120, 72])
	main.open_path("lab://judder_60")
	await _frames(10)
	main.playback_ended.emit()
	await _frames(5)
	_check("the video ended with nothing after it: back to 72 Hz (%s)" % str(_asked), d.wanted() == 72 and _asked == [120, 72, 120, 72, 120, 72])
	main.player.playing_changed.emit(true)
	await _frames(5)
	_check("it plays again: 120 Hz (%s)" % str(_asked), d.wanted() == 120 and _asked == [120, 72, 120, 72, 120, 72, 120])
	main.open_path("lab://judder_24")
	await _frames(10)
	_asked.clear()
	d.idle_seconds = 0.3
	main.open_path("lab://judder_30")
	await _frames(10)
	main.close_media()
	main.open_path("lab://judder_60")
	await create_timer(0.6).timeout
	_check("closed and another 60 fps video opened at once: the rate stays (%s)" % str(_asked), _asked == [120])
	main.close_media()
	await _frames(3)
	_check("closed: not at once", _asked == [120])
	await create_timer(0.6).timeout
	_check("closed: 72 Hz after the wait (%s)" % str(_asked), _asked == [120, 72])
	d.idle_seconds = 0.0
	_asked.clear()

	d.set_mode("120")
	_check("mode 120 with nothing open: asked for at once (%s)" % str(_asked), d.wanted() == 120 and _asked == [120])
	d.set_mode("120")
	_check("the same mode again: not asked twice", _asked == [120])
	main.open_path("lab://judder_24")
	await _frames(10)
	main.close_media()
	await _frames(5)
	_check("mode 120: a 24 fps video and its close change nothing", _asked == [120])
	d.set_mode("72")
	_check("mode 72 (%s)" % str(_asked), _asked == [120, 72])
	d.set_mode("nonsense")
	_check("an unknown mode is match; nothing open is 72 Hz already", d.mode == "match" and _asked == [120, 72])
	main.open_path("lab://judder_30")
	await _frames(10)
	_check("match again with a 30 fps video (%s)" % str(_asked), _asked == [120, 72, 120])


func _cards() -> void:
	var d: Node = main.features.display_rate
	for sample: Array in [["23976", 24000.0 / 1001.0, 72], ["25", 25.0, 72], ["50", 50.0, 72],
			["2997", 30000.0 / 1001.0, 120], ["5994", 60000.0 / 1001.0, 120]]:
		var path := "lab://judder_" + str(sample[0])
		main.open_path(path)
		await _frames(5)
		var src: Object = main.player.source
		_check(path + " exact fps", absf(src.get_video_info().fps - sample[1]) < 0.000001)
		_check(path + " content frame", src.content_frame() == floori(src.get_position() * sample[1]))
		_check(path + " match", d.wanted() == sample[2])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", what)
