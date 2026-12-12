extends Node

## Shed only work owned by the room. Never resize the viewport shared with
## the film, controllers and subtitles, or change the viewer's room settings.
const RoomPerf := preload("res://scripts/assistant/room_perf.gd")
const FULL := 0
const EFFECTS := 1
const DETAIL := 2
const SAMPLE_SECONDS := 1.0
const BUSY_SECONDS := 3.0
const CLEAR_SECONDS := 12.0
const SETTLE_SECONDS := 2.0

var main: Node
var enabled := true
var level := FULL
var _perf: Node
var _hosts: Array[Node] = []
var _since := 0.0
var _next := 0.0
var _rate := 0
var _busy := 0.0
var _clear := 0.0
var _settle := SETTLE_SECONDS
var _last_recovery := INF
var _recovered_load := 0.0
# If adding a particular layer back immediately overloaded the display, next
# time require more headroom before attempting that transition again.
var _limits := [0.0, 0.72, 0.72]


func _ready() -> void:
	enabled = bool(main.settings.get_value("rendering", "adaptive_room", true))
	main.environment_changed.connect(func(_id: String, _light: float) -> void: reset())
	main.file_opened.connect(func(_path: String) -> void: reset())
	main.player.connecting.connect(func(_path: String) -> void: reset())
	main.player.ended.connect(reset)
	main.player.interrupted.connect(func(_playing: bool) -> void: reset())
	main.player.playing_changed.connect(func(_playing: bool) -> void: _suspend())
	main.player.seeked.connect(func(_at: float) -> void: _suspend())
	set_process(enabled)


func set_enabled(on: bool) -> void:
	enabled = on
	main.settings.set_value("rendering", "adaptive_room", null if on else false)
	set_process(on)
	reset()


func reset() -> void:
	_suspend()
	_set_level(FULL)
	_limits = [0.0, 0.72, 0.72]
	_rate = 0


func _suspend() -> void:
	if is_instance_valid(_perf):
		_perf.hold(self, false)
	_perf = null
	_next = 0.0
	_clear = 0.0
	_busy = 0.0
	_last_recovery = INF
	_settle = SETTLE_SECONDS


func _exit_tree() -> void:
	reset()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec() / 1e6
	if now < _next:
		return
	var p: Node = main.player
	var src: Object = p.source
	if src == null or src.get_kind() != "hw" or src.is_placeholder or not p.is_playing() \
			or p.is_settling() or not src.has_frame() or src.get_video_info().get("still_card", false):
		if _perf != null:
			_suspend()
		_next = now + 0.5
		return
	var hz: int = main.features.latency.refresh_rate()
	if hz != _rate:
		reset()
		_rate = hz
	_next = now + SAMPLE_SECONDS
	if hz <= 0:
		return
	if _perf == null:
		_perf = RoomPerf.ensure(get_tree())
		_perf.hold(self, true)
		_since = now
		return
	var window: Dictionary = _perf.window(_since, now)
	observe(window, hz, now - _since)
	_since = now


## Use real elapsed time and measured viewport cost. Low frame rate alone can
## come from a paused runtime, a frame cap or a blocked read.
func observe(window: Dictionary, hz: int, elapsed: float) -> void:
	var cost := maxf(float(window.get("gpu_ms", 0)), float(window.get("cpu_ms", 0)))
	if hz <= 0 or cost <= 0.0 or int(window.get("frames", 0)) < 2 or elapsed <= 0.0 or elapsed > 3.0:
		_busy = 0.0
		_clear = 0.0
		return
	_last_recovery += elapsed
	if _settle > 0.0:
		_settle -= elapsed
		return
	var fraction := cost * hz / 1000.0
	var held := float(window.get("fps", 0)) >= hz * RoomPerf.HELD
	_busy = _busy + elapsed if fraction > 1.0 or (fraction > 0.95 and not held) else 0.0
	_clear = _clear + elapsed if held and fraction < float(_limits[level]) else 0.0
	if _busy >= BUSY_SECONDS and level < DETAIL:
		if _last_recovery <= 10.0:
			_limits[level + 1] = minf(float(_limits[level + 1]), _recovered_load * 0.8)
		_last_recovery = INF
		_set_level(level + 1)
	elif _clear >= CLEAR_SECONDS and level > FULL:
		_last_recovery = 0.0
		_recovered_load = fraction
		_set_level(level - 1)


func _set_level(next: int) -> void:
	if level == next:
		return
	_busy = 0.0
	_clear = 0.0
	_settle = SETTLE_SECONDS
	level = next
	for old in _hosts:
		if is_instance_valid(old):
			old.quality_step = FULL
	_hosts.clear()
	if level != FULL and is_instance_valid(main.env):
		# Personal rooms may have both their own systems and a stock base.
		for path in [^"Systems", ^"Base/Systems"]:
			var host: Node = main.env.get_node_or_null(path)
			if host != null and "quality_step" in host:
				_hosts.append(host)
				host.quality_step = level
	if is_instance_valid(main.features.projector):
		main.features.projector.reduced = level >= EFFECTS
	if is_instance_valid(main.features.reflection):
		main.features.reflection.reduced = level >= EFFECTS
	RenderingServer.global_shader_parameter_set("room_quality_step", level)


func status() -> String:
	if not enabled:
		return tr("Room detail stays fixed.")
	match level:
		DETAIL:
			return tr("Simpler room surfaces and scenery. Detail returns gradually when rendering catches up.")
		EFFECTS:
			return tr("Fewer decorative effects while the room is busy.")
	return tr("Full detail. During video playback, reduce room effects first if rendering falls behind.")
