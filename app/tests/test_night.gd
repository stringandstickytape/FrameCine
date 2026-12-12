extends SceneTree

## Tests for scripts/play/night_mode.gd (ideas #26) in the real main scene: settings, and the values reaching the
## engine's MediaSource when a file opens and on a change. Needs an engine with MediaSource.night_mode and the 5.1 file
## app-features/vp9_51side.mkv (docs/features.md, #21, says how it was made); without them only the settings checks
## run. Settings are read-only.
## Run: godot --headless --xr-mode off --path app --script res://tests/test_night.gd

const NightMode := preload("res://scripts/play/night_mode.gd")
var FILE := OS.get_environment("HOME").path_join("media-tests/app-features/vp9_51side.mkv")

var _failures := 0
var _checks := 0
var main: Node3D


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	main.settings.read_only = true
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	if OS.has_environment("DIALOGUE_DIR"):
		FILE = OS.get_environment("DIALOGUE_DIR").path_join("mix.mkv")
	var n: Node = main.features.night
	_check("off by default, strength 1, no boost", not n.night and is_equal_approx(n.strength, 1.0)
			and is_zero_approx(n.boost_db))
	main.open_path("stub://flat_mono")
	await _frames(3)
	n.set_night(true)
	_check("a test pattern: no error, nothing to apply", n.stats().is_empty())
	_check("remembered", main.settings.get_value("sound", "night_mode", false) == true)
	n.set_dialogue_boost(20.0)
	_check("boost clamped to 12 dB", is_equal_approx(n.boost_db, 12.0))
	n.set_dialogue_boost(6.2)
	_check("boost in half-dB steps", is_equal_approx(n.boost_db, 6.0))
	n.set_strength(0.5)
	var sp: Node = main.features.speakers
	var before: float = main.volume
	sp.set_reverb(1.25)
	var flat: float = sp._room(false).wet
	var sphere: float = sp._room(true).wet
	n.set_dialogue_boost(8.0)
	n.set_dialogue_mode(true)
	_check("dialogue keeps stronger boost and levelling", n.effective_boost() == 8.0 and is_equal_approx(n.effective_strength(), 0.5))
	_check("room and sphere echo", is_equal_approx(sp._room(false).wet, flat * 0.3)
			and is_equal_approx(sp._room(true).wet, sphere * 0.3))
	_check("saved dialogue toggle", main.settings.get_value("sound", "dialogue_mode", false))
	n.set_dialogue_mode(false)
	_check("restores base sound and spatial settings", n.strength == 0.5 and n.boost_db == 8.0
			and sp.reverb == 1.25 and is_equal_approx(sp._room(true).wet, sphere) and main.volume == before)
	n.set_dialogue_boost(6.0)
	_check("off clears setting", not main.settings.has_value("sound", "dialogue_mode"))
	sp.set_reverb(1.0)
	if not NightMode.available() or not FileAccess.file_exists(FILE):
		print("SKIP engine checks (no night mode in this engine, or no %s)" % FILE)
	else:
		main.open_path(FILE)
		await _until(func() -> bool: return main.current_path == FILE and main.player.source.has_method("get_media_stats"),
				10.0)
		await _frames(5)
		var media: Object = main.player.source._media
		_check("applied when the file opens", media.night_mode and is_equal_approx(media.night_mode_strength, 0.5)
				and is_equal_approx(media.dialogue_boost, 6.0))
		n.set_night(false)
		n.set_dialogue_boost(0.0)
		_check("a change reaches it at once", not media.night_mode and is_zero_approx(media.dialogue_boost))
		await _frames(30)
		print("  stats: %s" % n.stats())
		_check("5.1: the boost applies (centre channel)", n.boost_applies())
		n.set_dialogue_mode(true)
		_check("same decoder, dialogue settings", main.player.source._media == media and media.night_mode
				and is_equal_approx(media.night_mode_strength, 0.35) and is_equal_approx(media.dialogue_boost, 7.5))
		n.set_dialogue_mode(false)
		_check("restore original decoder settings", not media.night_mode and media.dialogue_boost == 0.0)
		if OS.has_environment("DIALOGUE_DIR"):
			n.set_dialogue_mode(true)
			main.open_path(FILE.get_base_dir().path_join("stereo.mkv"))
			await _frames(30)
			_check("stereo gets levelling without centre gain", main.player.source._media.night_mode and not n.boost_applies())
			main.open_path("stub://flat_mono")
			await _frames(2)
			await _capture(n, false)
			await _capture(n, true)
			n.set_dialogue_mode(false)
			if OS.has_environment("DIALOGUE_SWEEP"):
				for level: float in [0.35, 0.5, 0.65]:
					for centre: float in [4.5, 6.0, 7.5, 9.0]:
						n.set_night(true)
						n.set_strength(level)
						n.set_dialogue_boost(centre)
						await _capture(n, false, "level%.2f-centre%.1f.f32" % [level, centre])
	n.set_night(false)
	n.set_strength(1.0)
	n.set_dialogue_boost(0.0)
	_check("defaults erase the settings", not main.settings.has_value("sound", "night_mode")
			and not main.settings.has_value("sound", "night_strength")
			and not main.settings.has_value("sound", "dialogue_boost_db"))
	main.open_path("stub://flat_mono")
	await _frames(3)
	print("test_night: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


## Read the engine's actual stereo downmix before playback volume or device EQ.
func _capture(n: Node, dialogue: bool, output_name := "") -> void:
	n.set_dialogue_mode(dialogue)
	var media: Object = ClassDB.instantiate("MediaSource")
	media.night_mode = n.night or n.dialogue_mode
	media.night_mode_strength = n.effective_strength()
	media.dialogue_boost = n.effective_boost()
	if media.open(FILE) != OK:
		_check("open audio fixture", false)
		return
	var rate: int = media.get_output_rate()
	var samples := PackedVector2Array()
	var deadline := Time.get_ticks_msec() + 15000
	while samples.size() < rate * 12 and Time.get_ticks_msec() < deadline:
		# read_audio_frames pads a short read with silence. Wait for decoded data.
		var count := mini(2205, rate * 12 - samples.size())
		if roundi(float(media.get_stats().get("audio_buffered", 0.0)) * rate) < count:
			await process_frame
			continue
		samples.append_array(media.read_audio_frames(count))
	_check("12 seconds of engine audio (%d frames at %d Hz)" % [samples.size(), rate], rate > 0 and samples.size() == rate * 12)
	_check("no silence padding", media.get_stats().get("audio_underruns", 0) == 0)
	var name := "dialogue.f32" if dialogue else "normal.f32"
	if output_name != "":
		name = output_name
	var output := FileAccess.open(FILE.get_base_dir().path_join(name), FileAccess.WRITE)
	output.store_buffer(samples.to_byte_array())


func _until(cond: Callable, seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", what)
	else:
		print("PASS ", what)
