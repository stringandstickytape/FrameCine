extends VBoxContainer

signal closed
const W := preload("res://ui/pane_widgets.gd")
const Copy := preload("res://scripts/library/library_copy.gd")
const Downloads := preload("res://scripts/library/offline_downloads.gd")
const Manage := preload("res://scripts/library/library_manage.gd")
const Index := preload("res://scripts/library/library_index.gd")
const Fetch := preload("res://scripts/assistant/assistant_fetch.gd")

var app: Node
var copy: Node
var back: Button
var _rows: VBoxContainer
var _status: Label
var _bar: ProgressBar
var _cancel: Button
var _busy := false
var _next := 0
var _confirm := ""
var _task := -1
var _verification := {}


func _ready() -> void:
	back = W.button("Back", func() -> void: closed.emit())
	add_child(W.flow([back, W.label("Offline downloads", &"AccentLabel")]))
	_status = W.ellipsis(W.label("", &"MutedLabel"))
	W.content(_status)
	add_child(_status)
	_bar = ProgressBar.new()
	add_child(_bar)
	_cancel = W.button("Cancel copy", func() -> void: copy.cancel())
	add_child(_cancel)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	visibility_changed.connect(func() -> void:
		if not visible:
			_confirm = ""
			_verification = {})


func open(main: Node) -> void:
	app = main
	copy = Copy.ensure(get_tree())
	visible = true
	_draw()


func _draw(message := "") -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_busy = copy.busy()
	_cancel.visible = _busy
	_bar.visible = _busy
	if _busy:
		_progress()
		return
	if _task >= 0:
		_status.text = tr("Checking the local file…")
		return
	var free := Fetch.space_left(Index.root())
	_status.text = message if message != "" else tr("%s free · 2 GiB reserved") % [
			String.humanize_size(free) if free >= 0 else tr("Unknown")]
	var entries: Array = copy.downloads.entries()
	if entries.is_empty():
		_line(tr("To download a video, choose Manage on a saved share, then Add to Library."))
	for entry: Dictionary in entries:
		var id := Downloads.id_for(entry.path)
		_line(str(entry.path).get_file(), &"AccentLabel")
		var total := String.humanize_size(entry.total) if entry.total > 0 else tr("Unknown")
		if entry.state == "partial":
			var part := Downloads.partial(entry.path, entry.token)
			var size := Downloads.size_of(part) if Manage.safe(part) else 0
			_line(tr("%s of %s saved") % [String.humanize_size(size), total])
			if entry.reason != "":
				_line(entry.reason)
			_rows.add_child(W.flow([W.button("Resume download", _resume.bind(id)),
					W.button("Discard partial", _discard.bind(id))]))
		elif Downloads.can_remove(app, entry):
			_line(tr("Watched · %s") % total)
			if _confirm == id:
				_line(tr("Delete this video from the headset? The original and subtitles will stay."))
				_rows.add_child(W.flow([W.button("Confirm removal", _verify.bind(entry)),
						W.button("Cancel", _ask.bind(""))]))
			else:
				_rows.add_child(W.button("Remove watched copy", _ask.bind(id)))
		else:
			_line(tr("Downloaded · %s") % total if FileAccess.file_exists(entry.path) else tr("Local copy missing"))
		_rows.add_child(HSeparator.new())


func _line(value: String, style := &"MutedLabel") -> void:
	var label := W.label("", style)
	W.content(label)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = value
	_rows.add_child(label)


func _ask(id: String) -> void:
	_confirm = id
	_draw()


func _resume(id: String) -> void:
	var result: Dictionary = copy.retry(id)
	_draw("" if result.ok else result.error)


func _discard(id: String) -> void:
	if not copy.busy():
		_draw("" if copy.downloads.discard(id) else tr("Could not discard this download."))


func _verify(entry: Dictionary) -> void:
	_confirm = ""
	if not Downloads.can_remove(app, entry) or copy.busy() or _task >= 0:
		_draw()
		return
	var path: String = entry.path
	var result := {"id": Downloads.id_for(path), "modified": FileAccess.get_modified_time(path), "hash": ""}
	_verification = result
	_task = WorkerThreadPool.add_task(func() -> void:
		result.hash = FileAccess.get_sha256(path), false, "Check downloaded video")
	_draw()


func _progress() -> void:
	var job: Dictionary = copy.status()
	var checking: bool = job.state == "checking"
	var bytes: int = job.verified if checking else job.bytes
	var total: int = job.bytes if checking else job.total
	_bar.value = 100.0 * bytes / total if total > 0 else 0.0
	_status.text = (tr("Checking %s of %s") if checking else tr("Copying %s of %s")) % [
			String.humanize_size(bytes), String.humanize_size(total) if total > 0 else tr("Unknown")] + " · " + job.name


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var v := _verification
		_verification = {}
		if visible:
			var removed: bool = not v.is_empty() and not copy.busy() and copy.downloads.remove_verified(
					app, v.id, v.hash, v.modified)
			_draw(tr("Local copy removed.") if removed else tr("File changed or in use. Nothing removed."))
	if not visible or copy == null or Time.get_ticks_msec() < _next:
		return
	_next = Time.get_ticks_msec() + 200
	if copy.busy() != _busy:
		_draw()
	elif _busy:
		_progress()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
