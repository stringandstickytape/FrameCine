extends ScrollContainer

## A recovery belongs to a particular opening. Never let a returning drive, copy
## completion or retry seek take over a film the viewer opened in the meantime.
const W := preload("res://ui/pane_widgets.gd")
const Issue := preload("res://scripts/play/media_issue.gd")
const STALL_LIMIT := 3

var app: Node
var kind := ""
var opening := -1
var path := ""
var seconds := 0.0
var playing := true
var waiting := false
var title := W.label("", &"TitleLabel")
var name_label := W.ellipsis(W.label("", &"MutedLabel"))
var explanation := W.label("")
var actions := W.flow()
var primary := W.button("", _primary)
var copy := W.button("Copy to Library", _copy)
var browse := W.button("Browse files", _browse)
var details := W.toggle("Technical details", _toggle_details)
var diagnostics := W.label("", &"MutedLabel")
var status := W.label("")
var _local := ""
var _worker: Node
var _timer := 0.0
var _probe: Thread
var _probed := -1
var _drive := false
var _slow_shown := false
var _last_position := 0.0
var _source_opening := -1


func bind(main: Node) -> void:
	app = main
	visible = false
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := W.vbox()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	for label: Label in [title, explanation, name_label, diagnostics, status]:
		W.content(label)
		if label != name_label:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	W.content(primary)
	for b in [primary, copy, browse, details]:
		actions.add_child(b)
	for control in [title, name_label, explanation, actions, status, diagnostics]:
		box.add_child(control)
	app.file_opened.connect(_opened)
	app.player.connecting.connect(func(_path: String) -> void: dismiss())
	app.player.interrupted.connect(_interrupted)
	app.features.decoder_recovery.exhausted.connect(func(pos: float, wanted: bool) -> void:
		_present("decoder", pos, wanted))
	app.features.drives.changed.connect(func() -> void: _timer = 0.0)


func _opened(p: String) -> void:
	dismiss()
	_source_opening = app.player.opening_id()
	_last_position = 0.0
	_slow_shown = false
	_drive = Issue.on_drive(p, app.features.drives.mounted)
	_timer = 0.0
	var src: Object = app.player.source
	if src != null and src.is_placeholder:
		var failed: Dictionary = app.features.decoder_recovery.failed_retry
		_present(Issue.classify(p, src.last_error, src.failed_format, _drive),
				float(failed.get("position", 0.0)), bool(failed.get("playing", true)))


func _interrupted(wanted: bool) -> void:
	var src: Object = app.player.source
	var why := Issue.classify(app.current_path, src.last_error, src.get_video_info(), _drive)
	_present("decoder" if why == "format" and _last_position > 0.0 else why, _last_position, wanted)


func _process(delta: float) -> void:
	if _probe != null and not _probe.is_alive():
		var present := bool(_probe.wait_to_finish())
		_probe = null
		if _probed == app.player.opening_id() and _source_opening == _probed:
			if waiting and present:
				_retry()
			elif not visible and not present and app.player.has_source() and not app.player.source.is_placeholder:
				_present("drive", _last_position, app.player.is_playing())
	_timer -= delta
	if _timer > 0.0 or not app.player.has_source() or _source_opening != app.player.opening_id():
		return
	_timer = 1.0
	if _drive and _probe == null and (waiting or (not visible and not app.player.source.is_placeholder)):
		var file := str(app.current_path)
		_probed = _source_opening
		_probe = Thread.new()
		if _probe.start(func() -> bool: return FileAccess.file_exists(file)) != OK:
			_probe = null
	if visible or app.player.source.is_placeholder:
		return
	# A decoder can fail after opening but before the first frame. Automatic
	# recovery handles decoder faults and errors after playback has started.
	if app.player.source.get_kind() == "hw" and _last_position == 0.0 and not app.player.source.has_frame():
		var start: Dictionary = app.player.source.get_stats()
		if app.player.source.last_error != "" and not start.get("decoder_fault", false):
			_interrupted(app.player.is_playing())
			return
	if Issue.network(app.current_path):
		var stats: Dictionary = app.player.source.get_stats()
		if stats.get("network", false) and app.player.source.last_error != "":
			_interrupted(app.player.is_playing())
			return
		if not _slow_shown and int(stats.get("net_stalls", 0)) >= STALL_LIMIT and app.player.is_playing():
			_slow_shown = true
			_present("slow", app.player.get_position(), true)
			return
	_last_position = app.player.get_position()


func _exit_tree() -> void:
	if _probe != null:
		_probe.wait_to_finish()
		_probe = null


func _present(problem: String, at: float, wanted: bool) -> void:
	dismiss()
	kind = problem
	opening = app.player.opening_id()
	path = app.current_path
	seconds = at
	playing = wanted
	var src: Object = app.player.source
	var info: Dictionary = src.failed_format if src.is_placeholder else src.get_video_info()
	diagnostics.text = Issue.details(path, info, src.last_error, src.get_stats())
	diagnostics.visible = false
	W.set_on(details, false)
	details.visible = diagnostics.text != ""
	name_label.text = Issue.file_name(path)
	status.text = ""
	primary.disabled = false
	copy.visible = kind == "slow" and Issue.copy_target(path) != ""
	copy.disabled = false
	retranslate()
	if kind != "slow":
		app.ui.cinema.set_active(false)
		if app.player.is_playing():
			app.player.pause()
	var pane: Node = app.ui.ui
	if pane.finder.visible:
		pane.finder.close()
	visible = true
	scroll_vertical = 0
	if not app.ui.is_open():
		app.ui.show_panel()


func retranslate() -> void:
	primary.text = tr("Retry at %s") % W.clock(seconds) if seconds > 0.0 else tr("Retry")
	match kind:
		"drive":
			title.text = tr("Drive unavailable")
			explanation.text = tr("Reconnect the drive. Wait will reopen this file when it returns.")
			primary.text = tr("Waiting for drive") if waiting else tr("Wait for drive")
		"network", "access":
			title.text = tr("Can't open the network file")
			explanation.text = tr("Check the saved login and share permissions.") if kind == "access" \
					else tr("Check that the server is running and the headset is connected to the same network.")
			primary.text = tr("Reconnect")
		"missing":
			title.text = tr("File not found")
			explanation.text = tr("The file may have moved. Browse to its new location.")
		"decoder":
			title.text = tr("The decoder stopped")
			explanation.text = tr("Retry from the last good frame. If other videos stop too, restart the headset.")
		"slow":
			title.text = tr("The network is falling behind")
			explanation.text = tr("Playback has stalled several times. You can play a local copy instead.") if copy.visible \
					else tr("Playback has stalled several times. Try a faster connection or a smaller video.")
			primary.text = tr("Keep playing")
		"format":
			title.text = tr("Can't play this format")
			explanation.text = tr("The file may be damaged or use an unsupported codec. Try another version.")
	if _local != "":
		primary.text = tr("Play local copy")


func dismiss() -> void:
	visible = false
	waiting = false
	_local = ""
	kind = ""
	opening = -1
	if _worker != null and _worker.event.is_connected(_copy_event):
		_worker.event.disconnect(_copy_event)
	_worker = null


func _current() -> bool:
	return visible and opening == app.player.opening_id() and path == app.current_path


func _primary() -> void:
	if not _current():
		return
	if _local != "":
		_retry(_local)
	elif kind == "drive":
		waiting = true
		_timer = 0.0
		primary.disabled = true
		retranslate()
	elif kind == "slow":
		dismiss()
		app.ui.hide_panel()
	else:
		_retry()


func _retry(target := "") -> void:
	if not _current():
		return
	var file := path if target == "" else target
	var at: float = app.player.get_position() if kind == "slow" else seconds
	var wanted: bool = app.player.is_playing() if kind == "slow" else playing
	dismiss()
	app.ui.retry_at(file, at, wanted)


func _browse() -> void:
	if not _current():
		return
	var stop := kind != "slow"
	dismiss()
	if stop:
		app.close_media()
	var pane: Node = app.ui.ui
	pane.show_tab(pane.Tab.FILES)
	pane.files.open_home()


func _toggle_details(on: bool) -> void:
	diagnostics.visible = on


func _copy() -> void:
	if not _current() or copy.disabled:
		return
	var to := Issue.copy_target(path)
	if to == "":
		return
	var smb := Issue.Hosts.is_smb(path)
	var worker: Node = Issue.Copy.ensure(get_tree()) if smb else Issue.Fetch.ensure(get_tree())
	copy.disabled = true
	var id := opening
	# A just-created worker joins the tree deferred. Fetch also resolves names asynchronously.
	await get_tree().process_frame
	if id != opening or not _current():
		return
	var result: Dictionary
	if smb:
		result = worker.start(path, to)
	else:
		result = await worker.start(path, "", false, "", to)
	if id != opening or not _current():
		return
	if not result.ok:
		_copy_event({"state": "failed", "reason": result.error})
		return
	_worker = worker
	_worker.event.connect(_copy_event)
	status.text = tr("Copying to the Library…")


func _copy_event(data: Dictionary) -> void:
	if not _current() or data.state not in ["done", "cancelled", "failed"]:
		return
	if _worker != null:
		_worker.event.disconnect(_copy_event)
		_worker = null
	match data.state:
		"done":
			_local = data.path
			status.text = tr("Local copy ready")
			copy.visible = false
			retranslate()
		"cancelled":
			copy.disabled = false
			status.text = tr("Copy cancelled")
		"failed":
			copy.disabled = false
			status.text = tr("Couldn't copy the file. Check storage and the connection.")
			diagnostics.text += "\n" + Issue.safe_error(data.reason)
			details.visible = true
