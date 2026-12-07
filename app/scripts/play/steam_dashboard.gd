extends Node

## Steam's dashboard at the start (docs/features.md, "Steam's dashboard at the start"). The player is started from
## the dashboard. When the dashboard stays open over the player, the session is visible but not focused: the
## controllers are the dashboard's and a film will not play (main.gd pauses while the session is not focused). SteamVR
## closes the dashboard when its vrcmd tool is run with --hidedashboard (tried on the headset on 2026-12-07: both
## --hidedashboard and --showdashboard answer). So, once in a run and only soon after the start: when the session is
## visible and has not become focused a moment later, the dashboard is closed. Where the session becomes focused by
## itself, nothing is done; the log says which it was.
##
## Not done: showing the dashboard as the player ends. The player has no Quit of its own: it is ended from the
## dashboard, which is open then.
##
##   available() -> bool  XR, started by Steam (SteamAppId), and vrcmd is there
##   on_state(state)      the session's state ("session_visible", "session_focussed", ...); the XR interface's
##                        signals call it, and the tests
##   hidden               the dashboard was closed by this in this run
##   runner               tests: called in place of vrcmd
##   wait_seconds, start_window_seconds

const VRCMD := "/opt/steamvr/bin/linuxarm64/vrcmd"

var main: Node3D
var runner := Callable()
var hidden := false
## How long the session may be visible without focus before the dashboard is closed.
var wait_seconds := 1.5
## Only this soon after the player started: later, an open dashboard is the viewer's own.
var start_window_seconds := 90.0
var _done := false
var _waiting := false


func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr == null or not available():
		return
	for state: String in ["session_visible", "session_focussed"]:
		if xr.has_signal(state):
			xr.connect(state, on_state.bind(state))


func available() -> bool:
	if runner.is_valid():
		return true
	return main.use_xr and OS.get_environment("SteamAppId") != "" and FileAccess.file_exists(VRCMD)


func on_state(state: String) -> void:
	if _done or not available():
		return
	if state == "session_focussed":
		_done = true
		if not hidden:
			print("Steam dashboard: the session got focus by itself; nothing to close")
	elif state == "session_visible" and not _waiting:
		if Time.get_ticks_msec() / 1000.0 > start_window_seconds:
			_done = true
			return
		_waiting = true
		get_tree().create_timer(wait_seconds).timeout.connect(_hide_if_still_open)


func _hide_if_still_open() -> void:
	_waiting = false
	if _done:
		return
	_done = true
	hidden = true
	print("Steam dashboard: the session is visible without focus %.1f s after it showed; closing the dashboard" % wait_seconds)
	if runner.is_valid():
		runner.call()
		return
	WorkerThreadPool.add_task(func() -> void:
		var out: Array = []
		var code := OS.execute(VRCMD, ["--hidedashboard"], out, true)
		if code != 0:
			print("Steam dashboard: vrcmd failed (%d): %s" % [code, " ".join(out).strip_edges().left(200)]))
