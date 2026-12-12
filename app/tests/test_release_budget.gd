extends "res://tests/test_pc_windows.gd"

## Use the PC suite's loopback fixture and frame-aware waits. No user media or real PC.
const Sysfs := preload("res://scripts/dev/sysfs.gd")
var film := OS.get_environment("PLAYER_FILM")
var second := OS.get_environment("PLAYER_SECOND")
var rows := []
var p: Node
var f: Node


func _run() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	await _frames(4)
	main.set_environment("void")
	p = main.player
	f = main.features
	pc = f.pc_windows
	f.resume.mode = "off"
	if not FileAccess.file_exists(film) or not FileAccess.file_exists(second) or DisplayServer.get_name() == "headless":
		print("FAIL need two fixed clips and a renderer")
		quit(1)
		return
	var playlist: Array[String] = [film, second]
	var initial_builds := _pipelines()
	var start := Time.get_ticks_usec()
	main.open_path(film, true, playlist)
	if not await _first_frame():
		print("FAIL local film")
		quit(1)
		return
	var open_ms := elapsed(start)
	await RenderingServer.frame_post_draw
	var draw_ms := elapsed(start)
	var open_builds := _pipelines() - initial_builds
	await _sample("void_start", 3.0)
	var seeks := []
	for at in [12.0, 42.0, 8.0]:
		start = Time.get_ticks_usec()
		p.seek(at)
		_check("seek settled", await _wait(func() -> bool: return not p.is_settling() and absf(p.source.frame_key() - at) < 0.25, 10.0))
		await RenderingServer.frame_post_draw
		seeks.append(elapsed(start))
	for room in ["cinema", "dim_room", "void"]:
		await _sample(room, 3.0, room)
	f.thumbs.set_enabled(true)
	f.thumbs.request(18.0)
	_check("thumbnail ready", await _wait(func() -> bool: return f.thumbs.thumbnail_for(18.0) != null, 10.0))
	await _sample("thumbnail", 2.0)
	_check("start picture in picture", f.pip.open(second))
	_check("picture in picture playing", await _wait(func() -> bool: return f.pip.state == "playing", 10.0))
	f.thumbs.request(30.0)
	await _sample("pip_and_thumbnail", 2.0)
	_check("cached still survives", f.thumbs.thumbnail_for(18.0) != null)
	_check("no background decoder with PiP", f.thumbs.state == "idle" and rows.back().peak_requests == 2)
	if await _pc_fixture():
		var pane: Node = pc.open_window(pc.sessions()[0].client_id, "w:264")
		_check("PC stream decoded", pane != null and await _wait(func() -> bool: return pane.video.has_frame(), 15.0))
		p.seek(54.0)
		f.queue.set_continuous(true)
		f.gapless.set_enabled(true)
		f.thumbs.request(36.0)
		await _sample("pc_pip_gapless_thumbnail", 2.0)
		_check("explicit panes before gapless", f.gapless.state == "idle" and rows.back().peak_requests == 3)
		f.gapless.set_enabled(false)
		f.crossfade.set_video_seconds(3.0)
		f.thumbs.request(28.0)
		await _sample("pc_pip_fade_thumbnail", 2.0)
		_check("explicit panes before fades", not f.crossfade.active and rows.back().peak_requests == 3)
		f.crossfade.set_video_seconds(0.0)
		pc.close_all()
	else:
		_check("loopback PC fixture", false)
	for pid in _procs:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
	pc.set_enabled(false)
	f.pip.close()
	f.thumbs.set_enabled(false)
	f.queue.set_continuous(true)
	for kind in ["gapless", "fade"]:
		main.open_path(film, true, playlist)
		_check("reopened", await _first_frame())
		f.gapless.set_enabled(kind == "gapless")
		f.crossfade.set_video_seconds(3.0 if kind == "fade" else 0.0)
		p.seek(54.0)
		await _sample(kind, 6.8)
		_check("automatic handover " + kind, main.current_path == second and rows.back().peak_requests == 2)
	f.queue.set_continuous(false)
	f.crossfade.set_video_seconds(0.0)
	var recovery := await _network()
	await _check_pressure(playlist)
	print("RELEASE " + JSON.stringify({"engine": Engine.get_version_info().hash.left(10),
			"first_frame_ms": open_ms, "first_draw_ms": draw_ms, "open_builds": open_builds, "seek_ms": seeks,
			"retry_ms": recovery, "samples": rows}))
	main.close_media()
	print("test_release_budget: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _check_pressure(playlist: Array[String]) -> void:
	# Reverse the order too. Explicit viewing can displace preparation, and
	# the late result from opening the next item must be harmless.
	f.queue.set_continuous(true)
	for kind in ["gapless", "fade"]:
		main.open_path(film, true, playlist)
		_check("pressure film ready", await _first_frame())
		f.gapless.set_enabled(kind == "gapless")
		f.crossfade.set_video_seconds(3.0 if kind == "fade" else 0.0)
		p.seek(55.0)
		var prepared := await _wait(func() -> bool:
			return f.gapless.state == "ready" or f.crossfade.active, 3.0)
		_check("prepared " + kind, prepared)
		_check("open explicit view after " + kind, f.pip.open(second))
		_check("explicit view ready", await _wait(func() -> bool: return f.pip.state == "playing", 5.0))
		_check("released " + kind, f.gapless.state == "idle" and not f.crossfade.active
				and not f.up_next.following and p.source.get_chained() == null)
		p.seek(10.0)
		f.pip.close()
		_check("budget returned", f.can_prepare_video())


func _first_frame() -> bool:
	return await _wait(func() -> bool: return p.session.opened_successfully() and p.source.has_frame(), 15.0)


func elapsed(start: int) -> float:
	return snappedf((Time.get_ticks_usec() - start) / 1000.0, 0.01)


func _network() -> float:
	var url := OS.get_environment("PLAYER_LOOPBACK")
	if not url.begins_with("http://127.0.0.1:"):
		_check("local retry fixture", false)
		return -1.0
	main.open_path(url)
	_check("offline first", await _wait(func() -> bool: return p.session.failed, 30.0))
	var flag := FileAccess.open(OS.get_environment("PLAYER_ONLINE"), FileAccess.WRITE)
	flag.close()
	var start := Time.get_ticks_usec()
	f.decoder_recovery.retry_at(url, 12.0, true)
	_check("retry after outage", await _first_frame() and await _wait(func() -> bool:
			return not p.is_settling() and p.source.frame_key() >= 11.9, 10.0))
	return elapsed(start)


func _pc_fixture() -> bool:
	if not ClassDB.class_has_method("MediaSource", "open_stream"):
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_tool = ProjectSettings.globalize_path("res://").path_join("../tools/pc_windows_fake_pc.py").simplify_path()
	_log = ProjectSettings.globalize_path(OUT.path_join("fake_pc.jsonl"))
	_token_file = ProjectSettings.globalize_path(OUT.path_join("token"))
	pc.service_overrides = {"port": PORT, "bind_address": "127.0.0.1", "clients_path": OUT.path_join("clients.cfg"),
			"tls_key_path": OUT.path_join("tls.key"), "tls_cert_path": OUT.path_join("tls.crt")}
	pc.test_xr = true
	pc.set_enabled(true)
	pc.service.start_pairing()
	if not await _wait(func() -> bool: return pc.service.is_listening(), 30.0):
		return false
	_fake(["--code", pc.service.pairing_code(), "--token-file", _token_file, "--name", "FAKE-PC"], false)
	return await _wait(func() -> bool: return pc.connected() and pc.list_windows().size() >= 5, 15.0)


func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) +
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) +
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))


func _sample(label: String, seconds: float, room := "") -> void:
	var times: Array[float] = []
	var initial := _pipelines()
	var builds := initial
	var slowest_build := 0.0
	var opening: int = p.opening_id()
	var dropped := int(p.source.get_stats().get("frames_dropped", 0))
	var losses := 0
	var start := Time.get_ticks_usec()
	var prev := start
	var peak := 0
	if room != "":
		main.set_environment(room)
	while elapsed(start) < seconds * 1000.0 or times.size() < 10:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - prev) / 1000.0
		prev = now
		times.append(dt)
		var current := _pipelines()
		if current > builds:
			slowest_build = maxf(dt, slowest_build)
		builds = current
		if opening != p.opening_id():
			opening = p.opening_id()
			dropped = 0
		var n := int(p.source.get_stats().get("frames_dropped", 0))
		losses += maxi(0, n - dropped)
		dropped = n
		var decoders: int = 1 + int(f.pip.state != "") + int(f.thumbs.state not in ["off", "idle"]) + pc.panes.size()
		decoders += int(f.crossfade.active) + int(f.gapless.state != "idle")
		peak = maxi(peak, decoders)
	times.sort()
	var battery := Sysfs.battery()
	var row := {"case": label, "frames": times.size(), "dropped": losses, "peak_requests": peak,
			"worst_ms": times.back(), "p99_ms": times[ceili(0.99 * times.size()) - 1],
			"pipeline_builds": builds - initial, "build_frame_ms": slowest_build,
			"static_mib": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1),
			"power_w": battery.get("power_w") if battery.get("status") == "Discharging" else null}
	print("CASE ", JSON.stringify(row))
	rows.append(row)
