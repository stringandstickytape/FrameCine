extends Node

## Opt-in --compare-refresh[=seconds] run. See docs/refresh-comparison.md.
## Draw timestamps describe the app. Only SteamVR counters describe presents.
const DisplayRate := preload("res://scripts/play/display_rate.gd")
const Worker := preload("res://scripts/dev/worker_task.gd")
const Sysfs := preload("res://scripts/dev/sysfs.gd")
const CARDS := ["24", "23976", "25", "30", "2997", "50", "60", "5994"]
const COUNTERS := ["frame_presents", "frame_submits", "reprojected_frames", "dropped_frames",
		"frame_presents_timed_out", "frame_presents_loading"]

var main: Node
var desktop := false
var seconds := 12.0
var path := ""
var command: Callable = _command
var report := {"rows": [], "switches": [], "complete": false}
var _key := ""
var _initial := 0
var _requested := false
var _write := Mutex.new()
var _closing := false
var _error := ""
var _watch := false
var _ticks := []
var _lost_focus := false


static func attach(app: Node, args: Dictionary) -> void:
	var node: Node = (load("res://scripts/dev/refresh_comparison.gd") as GDScript).new()
	node.main = app
	node.desktop = args.has("desktop-caps")
	var duration: Variant = args["compare-refresh"]
	if duration is String:
		node.seconds = clampf(duration.to_float(), 1.0 if node.desktop else 5.0, 120.0)
	# Suppress automatic requests, including the deferred one on startup.
	app.features.display_rate.runner = func(_hz: int) -> void: pass
	app.add_child(node)
	node.run.call_deferred()


static func app_key(stats: Array, app_id: String) -> String:
	# Never touch another app's preference, even if its counters are still listed.
	var keys: Array[String] = []
	for item: Variant in stats:
		if not item is Dictionary or item.get("operation") != "compositor_stats":
			continue
		var key := str(item.get("key", ""))
		if app_id != "" and key == "steam.app." + app_id:
			return key
		if app_id == "" and key.to_lower().begins_with("system.generated.openxr.framecine."):
			keys.append(key)
	return keys[0] if keys.size() == 1 else ""


static func _command(args: Array) -> Dictionary:
	var out: Array = []
	var start := Time.get_ticks_usec()
	var code := OS.execute(DisplayRate.VRCMD, args, out)
	var finish := Time.get_ticks_usec()
	return {"code": code, "output": "".join(out), "us": (start + finish) >> 1, "duration_us": finish - start}


func _stats() -> Dictionary:
	if desktop:
		return {}
	var job := await Worker.run(get_tree(), command.bind(["--stats"]), 8.0)
	if not job.done or job.result.code != 0:
		_error = "SteamVR statistics unavailable"
		return {}
	var data: Variant = JSON.parse_string(job.result.output)
	if data is Array:
		if _key == "":
			_key = app_key(data, OS.get_environment("SteamAppId"))
		for item: Variant in data:
			if not item is Dictionary or _key == "" or item.get("key", "") != _key \
					or item.get("operation") != "compositor_stats":
				continue
			var stats := {"us": job.result.us, "duration_us": job.result.duration_us}
			for k: String in COUNTERS:
				if item.has(k):
					stats[k] = int(item[k])
			if stats.has("frame_presents"):
				return stats
	_error = "No unambiguous FrameCine SteamVR counters"
	return {}


func _hz() -> int:
	if desktop:
		return Engine.max_fps
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized() and "display_refresh_rate" in xr:
		return roundi(float(xr.get("display_refresh_rate")))
	return 0


func _draw() -> void:
	if not _watch:
		return
	var src: Object = main.player.source
	if src == null or not src.has_method("content_frame"):
		_error = "Test card closed"
		return
	_ticks.append([Time.get_ticks_usec(), src.content_frame()])
	if not main.session_focused or not main.player.is_playing():
		_lost_focus = true


func _begin() -> void:
	_ticks = []
	_lost_focus = false
	_watch = true


func _switch(target: int, restoring := false) -> void:
	var before := _hz()
	if before == target and not restoring:
		return
	print("Refresh comparison: ", before, " -> ", target)
	var prior := await _stats() if not restoring else {}
	if _error != "" and not restoring:
		return
	_begin()
	var start := Time.get_ticks_usec()
	var ok := true
	if desktop:
		Engine.max_fps = target
	else:
		_requested = true
		var job := await Worker.run(get_tree(), _request.bind(target))
		ok = job.done and job.result.code == 0
		if restoring and ok:
			_requested = false
	var stable := 0
	var now := Time.get_ticks_usec()
	while ok and now - start < 15000000:
		if _hz() == target and main.session_focused and main.player.is_playing():
			if stable == 0:
				stable = now
			elif now - stable >= 500000:
				break
		else:
			stable = 0
		await get_tree().process_frame
		now = Time.get_ticks_usec()
	_watch = false
	var reached := ok and stable > 0 and now - stable >= 500000
	report.switches.append({"from": before, "to": target, "start_us": start,
			"reached_us": stable if reached else null, "end_us": now, "restoring": restoring,
			"focus_or_play_lost": _lost_focus, "ticks": _ticks, "prior": prior, "after": await _stats() if reached else {}})
	if not reached:
		_error = "Could not confirm %d Hz with focused playback" % target


## Serialize the exit request with an in-flight SteamVR command. A worker
## still queued at shutdown must not switch the rate back afterwards.
func _request(target: int, closing := false) -> Dictionary:
	_write.lock()
	var result := {"code": -1}
	if not _closing:
		_closing = closing
		result = command.call(["--set-settings-float", _key + ".preferredRefreshRate", str(target)])
	_write.unlock()
	return result


func _exit_tree() -> void:
	if _requested and _initial > 0 and _key != "":
		_request(_initial, true)


func _sample(id: String, target: int) -> void:
	var card := "lab://judder_" + id
	if main.current_path != card:
		main.open_path(card)
	main.player.play()
	await get_tree().create_timer(0.35 if desktop else 2.0).timeout
	var prior := await _stats()
	if not _error.is_empty():
		return
	var battery := []
	var start := Time.get_ticks_usec()
	var sample_at := start
	var hz_ok := true
	_begin()
	while Time.get_ticks_usec() - start < seconds * 1000000.0 and _error == "":
		if _hz() != target:
			hz_ok = false
		if not desktop and Time.get_ticks_usec() >= sample_at:
			var b := Sysfs.battery()
			b["us"] = Time.get_ticks_usec()
			battery.append(b)
			sample_at = b.us + 1000000
		await get_tree().process_frame
	_watch = false
	var after := await _stats()
	if _lost_focus or not hz_ok or _ticks.size() < 3 or main.current_path != card:
		_error = "Rate, focus or playback changed during sample"
	elif not desktop and not after.is_empty() and after.frame_presents <= prior.frame_presents:
		_error = "SteamVR counter stopped or reset"
	if _error != "":
		return
	report.rows.append({"card": id, "hz": target, "ticks": _ticks, "battery": battery,
			"prior": prior, "after": after})
	print("Refresh comparison: ", id, " at ", target, " (", _ticks.size(), " draws)")
	_save()


func _save() -> void:
	report["error"] = _error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_error = "Could not save comparison"
		return
	file.store_string(JSON.stringify(report))
	file.close()


func run() -> void:
	report["desktop"] = desktop
	report["room"] = main.env_id
	report["seconds"] = seconds
	report["date_utc"] = Time.get_datetime_string_from_system(true)
	path = "user://refresh-comparison-%s.json" % report.date_utc.replace(":", "-")
	if DisplayServer.get_name() == "headless" or (desktop and main.use_xr) or (not desktop and not main.use_xr):
		_error = "Need a rendered OpenXR session or explicit --desktop-caps in a desktop window"
	elif not desktop and not FileAccess.file_exists(DisplayRate.VRCMD):
		_error = "SteamVR vrcmd unavailable"
	else:
		RenderingServer.frame_post_draw.connect(_draw)
		main.open_path("lab://judder_24")
		await get_tree().create_timer(1.0).timeout
		var deadline := Time.get_ticks_msec() + 30000
		while not main.session_focused and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		main.player.play()
		_initial = _hz()
		report["initial"] = _initial
		if not desktop and (not main.session_focused or _initial not in [72, 90, 120]):
			_error = "Need focus and an observed OpenXR refresh rate"
		for target: int in [72, 120]:
			if _error != "":
				break
			await _switch(target)
			var order := CARDS.duplicate()
			if target == 120:
				order.reverse()
			for id: String in order:
				if _error != "":
					break
				await _sample(id, target)
		if _requested:
			await _switch(_initial, true)
		RenderingServer.frame_post_draw.disconnect(_draw)
		main.close_media()
		await get_tree().process_frame
		await get_tree().process_frame
	report.complete = _error == "" and report.rows.size() == CARDS.size() * 2
	_save()
	print("Refresh comparison: ", "finished" if _error == "" else _error, " ", ProjectSettings.globalize_path(path))
	get_tree().quit(0 if _error == "" else 1)
