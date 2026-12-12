extends Node

## Subtitle delay per track (ideas #61): shifts the selected subtitle track's timing, remembered with the file and the
## track, so a badly timed track stays fixed next time. Positive: the lines come later.
##
##   delay                 seconds in effect for the selected track (also Subtitles.delay)
##   set_delay(s), nudge(step), reset()
##   signal changed(delay)
## A negative delay needs lines before the demuxer would read them (about 1 s ahead): the source is told to read the
## video that much further ahead (MediaSource.subtitle_read_ahead, up to about 20 s at 24 fps).
## Desktop keys (menu hidden): ; and ' move it by STEP.
## Settings: [subtitle_delay_files] <file key>_<track index> = seconds, optional _drift suffix for the curve.

const FileKey := preload("res://scripts/play/file_key.gd")
const Sync := preload("res://scripts/play/subtitle_sync.gd")

signal changed(delay: float)

const MAX := Sync.MAX_DELAY
const STEP := 0.1

var main: Node3D
var delay := 0.0
var drift: Dictionary = {}
var preview: Dictionary = {}
var _file := ""


func _ready() -> void:
	main.file_opened.connect(func(path: String) -> void:
		_file = FileKey.key(path) if path != "" else ""
		_load())
	main.features.subtitles.track_changed.connect(func(_i: int, _on: bool) -> void: _load())


func _key() -> String:
	var track: int = main.features.subtitles.track
	return "%s_%d" % [_file, track] if _file != "" and track >= 0 else ""


func _load() -> void:
	var k := _key()
	var value: Variant = main.settings.get_value("subtitle_delay_files", k, 0.0) if k != "" else 0.0
	delay = 0.0
	if (value is float or value is int) and is_finite(float(value)):
		delay = clampf(float(value), -MAX, MAX)
	var curve: Variant = main.settings.get_value("subtitle_delay_files", k + "_drift", {}) if k != "" else {}
	drift = curve if curve is Dictionary and Sync.valid(curve) and is_equal_approx(curve.delay, delay) else {}
	cancel_preview()
	changed.emit(delay)


func set_delay(s: float) -> void:
	delay = clampf(snappedf(s, 0.01), -MAX, MAX)
	drift = {}
	_store()


func _store() -> void:
	var k := _key()
	if k != "":
		var value: Variant = delay if not is_zero_approx(delay) else null
		main.settings.set_value("subtitle_delay_files", k, value)
		main.settings.set_value("subtitle_delay_files", k + "_drift", drift if not drift.is_empty() else null)
	cancel_preview()
	changed.emit(delay)


func start_preview(fit: Dictionary) -> bool:
	if _key() == "" or not Sync.valid(fit):
		return false
	preview = fit.duplicate()
	_apply(preview.delay, preview)
	return true


func cancel_preview() -> void:
	preview = {}
	_apply(delay, drift)


func save_preview() -> bool:
	if preview.is_empty() or _key() == "":
		return false
	delay = preview.delay
	drift = preview if preview.end > preview.start else {}
	_store()
	return true


## Assistant undo needs the whole curve, including a zero-delay first point.
func snapshot() -> Dictionary:
	return {"key": _key(), "delay": delay, "drift": drift}


func restore(saved: Dictionary) -> void:
	if saved.key != _key():
		return
	delay = saved.delay
	drift = saved.drift
	_store()


func nudge(step: float) -> void:
	set_delay(delay + step)


func reset() -> void:
	set_delay(0.0)


func _apply(base: float, fit: Dictionary) -> void:
	main.features.subtitles.delay = base
	main.features.subtitles.drift = fit
	if main.player.has_source():
		main.player.source.set_subtitle_read_ahead(maxf(-minf(base, fit.get("last", base)), 0.0))


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or main.menu_shown or main.window_pointer.is_active():
		return
	match key.keycode:
		KEY_SEMICOLON:
			nudge(-STEP)
		KEY_APOSTROPHE:
			nudge(STEP)
		_:
			return
	print("Subtitle delay %+.1f s" % delay)
