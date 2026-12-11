extends SceneTree

## Failure actions on the real tablet. FAILURE_CLIP supplies a local H.264 video,
## FAILURE_URL the same file from a temporary loopback server.
const Issue := preload("res://scripts/play/media_issue.gd")
const Stub := preload("res://scripts/video/stub_video_source.gd")
const I18n := preload("res://scripts/i18n.gd")
const NAS := "smb://storage.invalid/Films/Movie.mp4"


class SlowSource extends Stub:
	var stalls := 0
	var ended := false

	func get_kind() -> String:
		return "hw"

	func get_stats() -> Dictionary:
		return {"network": true, "net_stalls": stalls, "net_average_mbps": 2.0}

	func is_ended() -> bool:
		return ended


class Reader extends RefCounted:
	static var content: PackedByteArray
	var offset := 0

	func open_read(p: String) -> int:
		return content.size() if p == NAS else -1

	func read_next(n: int) -> PackedByteArray:
		var chunk := content.slice(offset, offset + n)
		offset += chunk.size()
		return chunk

	func close_read() -> void:
		pass

	func get_last_error() -> String:
		return "missing"


var main: Node3D
var pane: Node
var issue: Node
var failures := 0
var checks := 0
var clip := OS.get_environment("FAILURE_CLIP")
var url := OS.get_environment("FAILURE_URL")
var ends := 0


func _initialize() -> void:
	Issue.Library.root_override = OS.get_user_data_dir().path_join("Library")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	await frames(6)
	pane = main.ui.ui
	issue = pane.failure
	main.set_environment("void")
	main.ui.show_panel()
	main.ui._on_file_selected(OS.get_user_data_dir().path_join("missing.mp4"))
	await frames(3)
	check("missing file keeps tablet open", main.ui.is_open() and issue.visible and issue.kind == "missing")
	check("no playing diagnostic pattern", not main.player.is_playing() and not main.screen.is_shown())
	check("no invented playback duration", main.player.get_duration() == 0.0 and not main.player.can_seek())
	check("focus goes to the recovery action", pane.stick_focus() == issue.primary)
	check("engine detail hidden", not issue.diagnostics.visible and issue.details.visible)
	issue.details.button_pressed = true
	check("details identify file and error", issue.diagnostics.visible and "MP4" in issue.diagnostics.text
			and "File not found" in issue.diagnostics.text)
	issue.browse.pressed.emit()
	check("browse returns to Home", not issue.visible and pane._tablet_row.visible and pane.files.current == pane.files.HOME_FOLDER)
	var bad := Stub.new()
	bad.attach(main.player)
	bad.open_placeholder(NAS, "unsupported codec at smb://name:secret@storage.invalid/movie?token=hidden")
	bad.failed_format = {"codec": "av1", "width": 7680, "height": 4320, "bit_depth": 10, "fps": 60.0}
	main.adopt_next(NAS, bad)
	check("actual codec and dimensions instead of placeholder", issue.kind == "format"
			and "AV1" in issue.diagnostics.text and "7680" in issue.diagnostics.text and "10 bit" in issue.diagnostics.text)
	check("credentials and query redacted", not "secret" in issue.diagnostics.text and not "hidden" in issue.diagnostics.text)
	if OS.get_environment("FAILURE_SHOT") != "":
		issue.details.button_pressed = true
		await frames(5)
		await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.resize(960, roundi(960.0 * shot.get_height() / shot.get_width()), Image.INTERPOLATE_LANCZOS)
		shot.save_png(OS.get_environment("FAILURE_SHOT"))
	I18n.set_language("zh_CN")
	await frames(3)
	check("translated failure stays usable", issue.title.text != "Can't play this format"
			and issue.actions.size.x <= issue.size.x and issue.primary.is_visible_in_tree())
	I18n.set_language("en")
	await _decoder()
	await _network()
	await _drive()
	await _copy()
	Issue.Library.root_override = ""
	Issue.Copy.reader_override = Callable()
	print("test_playback_failure: %d checks, %s" % [checks, "all passed" if failures == 0 else "%d FAILED" % failures])
	quit(failures)


func _decoder() -> void:
	main.open_path("stub://flat_mono")
	await frames(3)
	main.player.seek(121.0)
	main.player.pause()
	var recovery: Node = main.features.decoder_recovery
	recovery._process(1.0)
	for i in recovery.MAX_TRIES + 1:
		main.player.source.test_fault = true
		recovery._process(1.0)
		await frames(3)
	check("automatic retry limit offers manual retry", recovery.recoveries == recovery.MAX_TRIES and issue.kind == "decoder"
			and is_equal_approx(issue.seconds, 121.0))
	var old: Object = main.player.source
	issue.primary.pressed.emit()
	await frames(3)
	check("manual retry opens a new source at position, paused", main.player.source != old
			and is_equal_approx(main.player.get_position(), 121.0) and not main.player.is_playing() and not issue.visible)
	recovery.retry_at("stub://flat_mono", 98.0, false)
	main.open_path("stub://flat_sbs")
	await frames(3)
	check("late seek does not change another opening", main.player.is_playing() and main.player.get_position() < 30.0)


func _network() -> void:
	var missing := Stub.new()
	missing.attach(main.player)
	missing.open_placeholder(NAS, "Access denied")
	main.adopt_next(NAS, missing)
	check("NAS credentials explained", issue.kind == "access" and issue.primary.text == "Reconnect")
	if url != "":
		var failed := Stub.new()
		failed.attach(main.player)
		failed.open_placeholder(url, "connection refused")
		main.adopt_next(url, failed)
		check("connection failure offers reconnect", issue.kind == "network" and issue.primary.text == "Reconnect")
		issue.primary.pressed.emit()
		await until(func(): return main.player.has_source() and main.player.get_position() > 0.3)
		check("reconnect to real LAN file", main.player.has_source() and not main.player.source.is_placeholder
				and main.current_path == url and not main.ui.is_open() and main.player.get_position() > 0.3
				and main.player.source.has_frame() and main.player.source.last_error == "")
	var stream := slow_source()
	main.player.seek(56.0)
	issue._process(1.1)
	main.player.ended.connect(func(): ends += 1)
	stream.last_error = "No response"
	stream.ended = true
	main.player._process(0.01)
	check("interruption bypasses normal EOF and preserves position", ends == 0 and issue.kind == "network"
			and is_equal_approx(issue.seconds, 56.0) and not main.player.is_playing())
	issue.browse.pressed.emit()
	var files: Node = pane.files
	files.current = NAS.get_base_dir()
	files._on_listed(files._request, files.current, {"error": "Connection failed", "entries": []})
	check("failed folder also offers reconnect", files.row_button("Reconnect") != null)
	files.open_home()


func _drive() -> void:
	var folder := OS.get_user_data_dir().path_join("card")
	DirAccess.make_dir_recursive_absolute(folder)
	main.features.drives.mounted["test"] = folder
	var path := folder.path_join("Clip.mp4")
	main.open_path(path)
	check("removed media offers wait and browse", issue.kind == "drive" and issue.browse.visible)
	issue.primary.pressed.emit()
	check("wait is explicit", issue.waiting and issue.primary.disabled)
	main.open_path("stub://flat_sbs")
	main.features.drives.changed.emit()
	await frames(4)
	check("new film cancels wait", not issue.waiting and main.current_path == "stub://flat_sbs")
	if clip != "":
		main.open_path(path)
		issue.primary.pressed.emit()
		check("return drive fixture", DirAccess.copy_absolute(clip, path) == OK)
		main.features.drives.changed.emit()
		await until(func(): return not issue.visible)
		check("drive return reopens same video", main.current_path == path and not main.player.source.is_placeholder
				and main.player.is_playing() and not issue.visible)
		main.player.seek(8.0)
		issue._process(1.1)
		check("simulate removal during playback", DirAccess.rename_absolute(path, path + ".away") == OK)
		await until(func(): return issue.visible)
		check("live removal offers position", issue.kind == "drive" and issue.seconds >= 7.9)
		issue.browse.pressed.emit()
		check("browsing cancels wait", not issue.waiting and not main.player.has_source())


func slow_source() -> SlowSource:
	var source := SlowSource.new()
	source.attach(main.player)
	source.open("stub://flat_mono")
	main.adopt_next(NAS, source)
	return source


func _copy() -> void:
	check("no copy for an unknown host", Issue.copy_target(NAS) == "")
	Issue.Hosts.save_host(-1, {"host": "storage.invalid"})
	check("no copy for stream playlists or signed URLs", Issue.copy_target("https://10.0.0.2/index.m3u8") == ""
			and Issue.copy_target("https://10.0.0.2/movie.mp4?token=hidden") == "")
	var source := slow_source()
	source.stalls = 1
	issue._process(1.1)
	check("one hiccup stays quiet", not issue.visible)
	source.stalls = 4
	issue._process(1.1)
	check("repeated stalls offer a local copy", issue.kind == "slow" and issue.copy.visible and main.player.is_playing())
	issue.primary.pressed.emit()
	issue._process(1.1)
	check("continue suppresses repeated interruptions", not issue.visible and main.player.is_playing())
	source = slow_source()
	source.stalls = 3
	issue._process(1.1)
	Reader.content = FileAccess.get_file_as_bytes(clip) if clip != "" else "test video".to_utf8_buffer()
	Issue.Copy.reader_override = func(): return Reader.new()
	issue.copy.pressed.emit()
	await until(func(): return issue._local != "" or not issue.copy.disabled)
	var local: String = issue._local
	check("Library worker copies the actual bytes", local != "" and FileAccess.get_file_as_bytes(local) == Reader.content)
	check("no overwrite", Issue.copy_target(NAS).ends_with("Movie (2).mp4"))
	if clip != "" and local != "":
		main.player.seek(7.0)
		issue.primary.pressed.emit()
		await frames(3)
		check("play local copy at latest position", main.current_path == local and not main.player.source.is_placeholder
				and absf(main.player.get_position() - 7.0) < 2.0)


func until(condition: Callable) -> void:
	var end := Time.get_ticks_msec() + 15000
	while not condition.call() and Time.get_ticks_msec() < end:
		await process_frame


func frames(count: int) -> void:
	for i in count:
		await process_frame


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)
