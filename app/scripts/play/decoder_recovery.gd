extends Node

## Picks the film up again when the hardware decoder stops (seen in the headset, 2026-11-27: "HANG: the decoder made
## no progress for 5.0 s" a moment after a pause and play; the decoder's session closes and the film sat paused,
## and would not play until the file was opened again). When the source's state is the decoder's error state, the
## same file is opened again at the last position the film was known to be at, playing or paused as it was, with a
## short note. At most MAX_TRIES times in WINDOW_SECONDS for one file: a file the decoder cannot play is left alone,
## and the viewer is told once what to do (gave_up: restart the headset if other videos stop too; the decoder's
## firmware can fail in a way that only a restart clears).
##
## A decoder fault on VP9: a film that software can take (up to 4K at 30 fps, 2560x1440 at 60) goes on in software
## inside the engine and never gets here. A larger one does, and is opened again as any other: the engine tries the
## hardware again. After the decoder stopped answering on VP9 twice in a run, hardware VP9 is off for the run
## (scripts/play/hw_video.gd, which tells the viewer): the larger film is still opened again, which ends in the
## stand-in with the reason, but without the "picking up" note, as it cannot.
##
##   recoveries        how many times it has reopened a file this run
##   signal recovered(path, position)
## No setting: nothing here runs while the decoder is well.

signal recovered(path: String, position: float)
signal exhausted(position: float, playing: bool)

const CHECK_SECONDS := 0.5
const MAX_TRIES := 3
const WINDOW_SECONDS := 120.0

var main: Node3D
var recoveries := 0
## The file the recovery last gave up on ("" when none): the notice for it has been shown.
var gave_up := ""
var _timer := 0.0
var _path := ""
var _good_pos := 0.0
var _wanted_playing := false
var _tries: Array[float] = []
## Waiting for the reopened file: {path, position, playing}.
var _pending := {}
## If reopening itself fails, the failure screen can still offer the original position.
var failed_retry := {}


func _ready() -> void:
	if main != null and main.has_signal("file_opened"):
		main.file_opened.connect(_on_file_opened)


func _process(delta: float) -> void:
	_timer += delta
	if _timer < CHECK_SECONDS or main == null:
		return
	_timer = 0.0
	var player: Node = main.player
	if player == null or not player.has_source() or player.source.is_placeholder or not _pending.is_empty():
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
		if path != "" and gave_up != path:
			gave_up = path
			exhausted.emit(_good_pos, _wanted_playing)
			print("Decoder recovery: %s keeps stopping the decoder; left alone" % path.get_file())
			if exhausted.get_connections().is_empty() and main.get("ui") != null and main.ui.has_method("notify"):
				main.ui.notify(tr("The video decoder keeps stopping on this video.") + "\n"
						+ tr("This can be a headset firmware bug.") + "\n"
						+ tr("If other videos stop too, restart the headset."), 15.0, true)
		return
	_tries.append(now)
	recoveries += 1
	print("Decoder recovery: the decoder stopped at %.1f s; opening %s again (%d)" % [_good_pos, path.get_file(),
			_tries.size()])
	if main.get("ui") != null and main.ui.has_method("notify") and not _vp9_is_off(main.player.source):
		main.ui.notify(tr("The video decoder stopped. Picking up where it was."), 0.0, true)
	_reopen(path, _good_pos, _wanted_playing)


## An explicit retry gets a fresh recovery budget. A local copy can also pick up
## where the network stream stopped without altering the original's resume point.
func retry_at(path: String, position: float, playing: bool) -> void:
	_tries.clear()
	gave_up = ""
	_reopen(path, position, playing)


func _reopen(path: String, position: float, playing: bool) -> void:
	_pending = {"path": path, "position": position, "playing": playing}
	main.open_path(path, path != main.current_path)
	if not _pending.is_empty():
		_pending["opening"] = main.player.opening_id()


## True for a VP9 film after a decoder fault on VP9 in this run: hardware VP9 is off, so it cannot be picked up.
func _vp9_is_off(source: Object) -> bool:
	var hw: Variant = main.features.get("hwvideo") if main.get("features") != null else null
	if hw == null or not hw.has_method("vp9_off_reason") or str(hw.vp9_off_reason()) == "":
		return false
	if source == null or not source.has_method("get_video_info"):
		return false
	return str(source.get_video_info().get("codec", "")) == "vp9"


func _on_file_opened(path: String) -> void:
	failed_retry = {}
	var p := _pending
	_pending = {}
	var same_attempt: bool = p.get("path") == path and p.get("opening", main.player.opening_id()) == main.player.opening_id()
	if not same_attempt:
		_tries.clear()
		gave_up = ""
		_good_pos = 0.0
		_wanted_playing = true
		_path = path
		return
	if main.player.source.is_placeholder:
		failed_retry = p
		return
	if float(p.position) > 0.0:
		main.features.resume.pending_position = -1.0
	# Next frame, after the resume feature's own seek for this file: this position is the newer one.
	_seek.call_deferred(float(p["position"]), bool(p["playing"]), main.player.opening_id())


func _seek(position: float, playing: bool, opening: int) -> void:
	var player: Node = main.player
	if player == null or player.opening_id() != opening or not player.has_source() or player.source.is_placeholder:
		return
	_good_pos = position
	if position > 0.0 and player.can_seek():
		player.seek(position)
	if playing:
		player.play()
	else:
		player.pause()
	recovered.emit(str(main.current_path), position)
