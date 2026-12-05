extends SceneTree

## Tests for the decoder recovery (scripts/play/decoder_recovery.gd) in the real main scene on a test pattern: a source
## that reports a decoder fault is opened again at the position the film was at, playing or paused as it was; a file
## that keeps failing is left alone after MAX_TRIES.
## Run: godot --headless --xr-mode off --path app --script res://tests/test_decoder_recovery.gd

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
	var rec: Node = main.features.decoder_recovery
	_check("the feature is there", rec != null)
	var got := []
	rec.recovered.connect(func(path: String, pos: float) -> void: got.append([path, pos]))
	main.open_path("stub://flat_mono")
	await _frames(5)
	main.player.play()
	main.player.seek(120.0)
	await create_timer(1.5).timeout
	var was := float(main.player.get_position())
	_check("playing near 120 s (%.1f)" % was, was >= 119.0 and main.player.is_playing())
	_check("nothing recovered while the decoder is well", rec.recoveries == 0)
	var old: Object = main.player.source
	old.test_fault = true
	await create_timer(1.5).timeout
	_check("the file was opened again (a new source)", rec.recoveries == 1 and main.player.source != old
			and str(main.current_path) == "stub://flat_mono")
	_check("at the position it was at (%s)" % [got], got.size() == 1 and absf(float(got[0][1]) - was) < 3.0
			and float(main.player.get_position()) >= was - 3.0)
	_check("and playing", main.player.is_playing())
	# Paused when it failed: paused after.
	main.player.pause()
	await create_timer(1.0).timeout
	main.player.source.test_fault = true
	await create_timer(1.5).timeout
	_check("a paused film comes back paused", rec.recoveries == 2 and not main.player.is_playing()
			and float(main.player.get_position()) >= was - 3.0)
	# A file that keeps failing is left alone.
	for i in 4:
		main.player.source.test_fault = true
		await create_timer(1.5).timeout
	_check("no more than MAX_TRIES for one file (%d)" % rec.recoveries, rec.recoveries == rec.MAX_TRIES)
	_check("and the viewer was told once that it gave up (%s)" % rec.gave_up, rec.gave_up == "stub://flat_mono")
	print("test_decoder_recovery: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: " + what)
