extends Node

## The headset's refresh rate fits the video (docs/features.md, "Refresh rate that fits the video"). The Frame runs at
## 72 Hz unless a program asks for more. 24 fps film is even there (three refreshes a frame), 30 and 60 fps video is
## not (2.4 and 1.2). SteamVR changes the rate while the program runs when the program's own setting
## steam.app.<SteamAppId>.preferredRefreshRate is written with its vrcmd tool; the picture is black for a moment and
## SteamVR shows the new rate. So the rate is changed only when it must: up as a 30 or 60 fps video opens, and back
## to 72 Hz (less power) when that video closes, is stopped or ends, or another kind of thing opens. A pause changes
## nothing.
##
## 120 Hz and not 90 Hz for 30 fps: in a heavy room the player draws every second frame at 90 and at 120 Hz (SteamVR
## fills in the rest), which is 45 or 60 pictures a second. 30 and 60 fps fit 60 and 120; 30 fps does not fit 45.
##
##   mode                 "match" (the default), "72", "120" ([picture] refresh_rate)
##   set_mode(m)
##   static rate_for(fps) -> int   the rate for a video: BASE_HZ, FAST_HZ, or 0 when the frame rate is not known
##   wanted() -> int      the rate for the mode and for what plays now; BASE_HZ with no video playing
##   available() -> bool  XR, started by Steam (SteamAppId), and vrcmd is there; else nothing is ever asked
##   asked                the rate asked for last in this run (0: none)
##   idle_seconds         how long after a video closes or ends the rate goes back (another video may open at once)
##   runner               tests: called with the rate in place of vrcmd
##   signal changed(mode)

signal changed(mode: String)

const MODES := ["match", "72", "120"]
const BASE_HZ := 72
const FAST_HZ := 120
const VRCMD := "/opt/steamvr/bin/linuxarm64/vrcmd"
## How far a frame rate may be from a whole share of the refresh rate (23.976 for 24, 29.97 for 30).
const TOLERANCE := 0.005
## What is not a video with a frame rate of its own (the video info's codec); nor is the stand-in's test pattern.
const NOT_VIDEO := ["music", "image", "window", "pc"]
## After a rate is asked for, the display takes a moment to get there: the same rate is not asked for again so soon.
const SETTLE_MS := 10000

var main: Node3D
var mode := "match"
var runner := Callable()
var asked := 0
var idle_seconds := 2.0
var _asked_at := -SETTLE_MS
## The video played to its end and nothing followed it: as good as stopped, until it plays again.
var _ended := false


func _ready() -> void:
	mode = str(main.settings.get_value("picture", "refresh_rate", "match"))
	if not mode in MODES:
		mode = "match"
	main.file_opened.connect(_on_file_opened)
	main.playback_ended.connect(func() -> void:
		_ended = true
		_update_later())
	main.player.playing_changed.connect(func(playing: bool) -> void:
		if playing and _ended:
			_ended = false
			_update())
	_update.call_deferred()


func set_mode(m: String) -> void:
	mode = m if m in MODES else "match"
	main.settings.set_value("picture", "refresh_rate", null if mode == "match" else mode)
	_update()
	changed.emit(mode)


func available() -> bool:
	if runner.is_valid():
		return true
	return main.use_xr and OS.get_environment("SteamAppId") != "" and FileAccess.file_exists(VRCMD)


## True when [param fps] pictures a second each take the same whole number of refreshes at [param rate].
static func fits(rate: float, fps: float) -> bool:
	if fps <= 0.0:
		return false
	var n := rate / fps
	return n >= 1.0 - TOLERANCE and absf(n - roundf(n)) <= TOLERANCE * n


static func rate_for(fps: float) -> int:
	if fps <= 0.0:
		return 0
	if fits(BASE_HZ, fps):
		return BASE_HZ
	# 60 as well as 120: the video is then even also while the player draws every second frame.
	if fits(FAST_HZ * 0.5, fps) or fits(FAST_HZ, fps):
		return FAST_HZ
	return BASE_HZ


func wanted() -> int:
	match mode:
		"72":
			return BASE_HZ
		"120":
			return FAST_HZ
	var source: Variant = main.player.source
	if source == null or _ended:
		return BASE_HZ
	var info: Dictionary = source.get_video_info()
	var codec := str(info.get("codec", ""))
	if codec in NOT_VIDEO or codec.begins_with("test pattern"):
		return BASE_HZ
	var rate := rate_for(float(info.get("fps", 0.0)))
	return rate if rate > 0 else BASE_HZ


func _on_file_opened(path: String) -> void:
	_ended = false
	if path == "":
		_update_later()
	else:
		_update()


## For a video that closed or ended: the rate goes back after idle_seconds, if nothing that wants more opened.
func _update_later() -> void:
	if idle_seconds <= 0.0:
		_update()
	else:
		get_tree().create_timer(idle_seconds).timeout.connect(_update)


func _update() -> void:
	if not available():
		return
	var target := wanted()
	var now := Time.get_ticks_msec()
	if target == asked and now - _asked_at < SETTLE_MS:
		return
	var current: int = main.features.latency.refresh_rate() if main.use_xr else asked
	if target == current and (asked == 0 or asked == target or now - _asked_at >= SETTLE_MS):
		return
	asked = target
	_asked_at = now
	if runner.is_valid():
		runner.call(target)
		return
	var key := "steam.app.%s.preferredRefreshRate" % OS.get_environment("SteamAppId")
	print("Display rate: %d Hz asked for (it was %d Hz; mode %s)." % [target, current, mode])
	WorkerThreadPool.add_task(func() -> void:
		var out: Array = []
		var code := OS.execute(VRCMD, ["--set-settings-float", key, str(target)], out, true)
		if code != 0:
			print("Display rate: vrcmd failed (%d): %s" % [code, " ".join(out).strip_edges().left(200)]))
