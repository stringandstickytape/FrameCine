extends RefCounted

## One main-screen transport. The controller alone binds sources and advances the clocks.
## An opening is an attempt, even for the same path. Deferred work must carry its generation.
const VideoSource := preload("res://scripts/video/video_source.gd")
enum Phase { CLOSED, OPENING, BUFFERING, PLAYING, PAUSED, SEEKING, RECOVERING, ENDED, FAILED }

var generation := 0
var path := ""
var source: VideoSource
var want_playing := false
var started := false
var target := -1.0
var ended := false
var failed := false
var recovery := {}


func begin(requested: String, retry := {}) -> void:
	generation += 1
	path = requested
	source = null
	recovery = retry.duplicate()
	want_playing = requested != "" and bool(recovery.get("playing", true))
	started = false
	target = -1.0
	ended = false
	failed = false


func bind_source(video: VideoSource) -> void:
	source = video
	failed = video.is_placeholder
	if failed:
		want_playing = false


func opened_successfully() -> bool:
	return source != null and not source.is_placeholder


func actual_position() -> float:
	return source.get_position() if opened_successfully() else 0.0


func desired_position() -> float:
	if target >= 0.0:
		return target
	if not recovery.is_empty() and not failed:
		return float(recovery.position)
	return actual_position()


func phase() -> Phase:
	if failed:
		return Phase.FAILED
	if ended:
		return Phase.ENDED
	if not recovery.is_empty():
		return Phase.RECOVERING
	if source == null:
		return Phase.CLOSED if path == "" else Phase.OPENING
	if target >= 0.0:
		return Phase.SEEKING
	if not want_playing:
		return Phase.PAUSED
	return Phase.PLAYING if started else Phase.BUFFERING
