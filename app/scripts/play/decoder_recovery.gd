extends Node

## Picks the film up again when the hardware decoder stops (seen in the headset, 2026-11-27: "HANG: the decoder made
## no progress for 5.0 s" a moment after a pause and play; the decoder's session closes and the film sat paused,
## and would not play until the file was opened again). When the source's state is the decoder's error state, the
## same file is opened again at the last position the film was known to be at, playing or paused as it was, with a
## short note. At most MAX_TRIES times in WINDOW_SECONDS for one file: a file the decoder cannot play is left alone.
##
##   recoveries        how many times it has reopened a file this run
##   signal recovered(path, position)
## No setting: nothing here runs while the decoder is well.

signal recovered(path: String, position: float)

const CHECK_SECONDS := 0.5
const MAX_TRIES := 3
const WINDOW_SECONDS := 120.0

var main: Node3D
var recoveries := 0
var _timer := 0.0
var _path := ""
var _good_pos := 0.0
var _wanted_playing := false
var _tries: Array[float] = []
## Waiting for the reopened file: {path, position, playing}.
var _pending := {}


func _ready() -> void:
	if main != null and main.has_signal("file_opened"):
		main.file_opened.connect(_on_file_opened)


func _process(delta: float) -> void:
	_timer += delta
	if _timer < CHECK_SECONDS or main == null:
		return
	_timer = 0.0
	var player: Node = main.player
	if player == null or not player.has_source() or not _pending.is_empty():
		return
	var path := str(main.current_path)
	if path != _path:
		_path = path
		_good_pos = 0.0
		_tries.clear()
	if _faulted(player.source):
		_recover(path)
		return
	_good_pos = float(player.get_position())
	_wanted_playing = bool(player.is_playing())


## True when the source's decoder has stopped with an error of its own (not the end of the file, not a file that
## never opened: those have no position worth going back to).
func _faulted(source: Object) -> bool:
	if source == null or not source.has_method("get_stats"):
		return false
	var stats: Dictionary = source.get_stats()
	if not stats.has("state") or not ClassDB.class_has_integer_constant("V4L2Decoder", "STATE_ERROR"):
		return bool(stats.get("decoder_fault", false))
	return int(stats["state"]) == ClassDB.class_get_integer_constant("V4L2Decoder", "STATE_ERROR") \
			and (bool(stats.get("decoder_fault", false)) or _good_pos > 0.0)


func _recover(path: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_tries = _tries.filter(func(t: float) -> bool: return now - t < WINDOW_SECONDS)
	if path == "" or _tries.size() >= MAX_TRIES:
		return
	_tries.append(now)
	recoveries += 1
	_pending = {"path": path, "position": _good_pos, "playing": _wanted_playing}
	print("Decoder recovery: the decoder stopped at %.1f s; opening %s again (%d)" % [_good_pos, path.get_file(),
			_tries.size()])
	if main.get("ui") != null and main.ui.has_method("notify"):
		main.ui.notify(tr("The video decoder stopped. Picking up where it was."))
	main.open_path(path, false)


func _on_file_opened(path: String) -> void:
	if _pending.is_empty():
		return
	var p := _pending
	_pending = {}
	if path != str(p["path"]):
		return
	# Next frame, after the resume feature's own seek for this file: this position is the newer one.
	_seek.call_deferred(float(p["position"]), bool(p["playing"]))


func _seek(position: float, playing: bool) -> void:
	var player: Node = main.player
	if player == null or not player.has_source():
		return
	_good_pos = position
	if position > 0.0 and player.can_seek():
		player.seek(position)
	if playing:
		player.play()
	else:
		player.pause()
	recovered.emit(str(main.current_path), position)
