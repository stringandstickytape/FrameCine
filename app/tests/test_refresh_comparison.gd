extends SceneTree

## Exercise the worker calls, counter selection and two rate changes without
## touching SteamVR. The desktop cap run covers rendering and card playback.
const Comparison := preload("res://scripts/dev/refresh_comparison.gd")
const KEY := "system.generated.openxr.framecine.framecine"

class Probe extends Comparison:
	var hz := 72
	var reject := false
	var calls := []

	func _hz() -> int:
		return hz

	func simulate(args: Array) -> Dictionary:
		if args[0] == "--stats":
			var result := [{"operation": "compositor_stats", "key": "steam.app.123", "frame_presents": 50},
					{"operation": "compositor_stats", "key": KEY, "frame_presents": 612,
					"reprojected_frames": 5, "unrelated": 66}]
			return {"code": 0, "output": JSON.stringify(result), "us": 10, "duration_us": 4}
		calls.append(args)
		if reject:
			return {"code": 1}
		hz = int(args[2])
		return {"code": 0}


class Player extends Node:
	var player := self
	var session_focused := true

	func is_playing() -> bool:
		return true


var checks := 0
var failures := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data := [{"operation": "compositor_stats", "key": "steam.app.123"},
			{"operation": "compositor_stats", "key": "system.generated.openxr.other.other"}]
	check("no other app", Comparison.app_key(data, "") == "" and Comparison.app_key(data, "456") == "")
	check("Steam launch key", Comparison.app_key(data, "123") == "steam.app.123")
	data.append({"operation": "compositor_stats", "key": KEY})
	check("standalone launch key", Comparison.app_key(data, "") == KEY)
	data.append({"operation": "compositor_stats", "key": KEY + "2"})
	check("ambiguous key", Comparison.app_key(data, "") == "")
	var probe := Probe.new()
	probe.main = Player.new()
	root.add_child(probe.main)
	root.add_child(probe)
	probe._key = KEY
	probe._initial = 72
	probe.command = probe.simulate
	var result := await probe._stats()
	check("exact counters", result.frame_presents == 612 and result.reprojected_frames == 5
			and not result.has("unrelated"))
	await probe._switch(72)
	check("unchanged rate", probe.calls.is_empty())
	await probe._switch(120)
	check("requested 120 for this app", probe.calls[0] == ["--set-settings-float", KEY + ".preferredRefreshRate", "120"])
	check("confirmed request", probe.report.switches[0].reached_us != null and probe._error == "")
	await probe._switch(72, true)
	check("restored 72", probe.hz == 72 and probe.report.switches[1].restoring)
	probe.reject = true
	await probe._switch(120)
	check("request failure visible", probe._error != "" and probe.report.switches[2].reached_us == null)
	probe.reject = false
	probe.hz = 120
	root.remove_child(probe)
	check("early exit requests initial rate", probe.hz == 72)
	check("late worker cannot undo restoration", probe._request(120).code != 0 and probe.hz == 72)
	probe.free()
	print("test_refresh_comparison: %d checks, %d failures" % [checks, failures])
	quit(failures)
