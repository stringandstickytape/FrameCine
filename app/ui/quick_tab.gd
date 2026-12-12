extends ScrollContainer

## The tablet keeps the transport and scrub bar above this card. Choices expand in the pane
## because a native popup would sit outside the surface the controllers can reach.

const W := preload("res://ui/pane_widgets.gd")
const SoundTab := preload("res://ui/sound_tab.gd")
const RoomTab := preload("res://ui/room_tab.gd")
const PinnedSettings := preload("res://ui/pinned_settings.gd")
const SkipControls := preload("res://ui/skip_controls.gd")
const Bookmarks := preload("res://ui/bookmarks.gd")

var app: Node
var box := W.vbox()
var pages: HFlowContainer
var undo: Button
var cinema: Button
var skips := SkipControls.new()
var playback := W.vbox()
var pins := PinnedSettings.new()
var bookmarks := Bookmarks.new()
var volume: VBoxContainer
var width_row: VBoxContainer
var fixed: Label
var speed: HFlowContainer
var audio: Button
var captions: Button
var room: Button
var options := W.vbox()
var _expanded: Button


func _init() -> void:
	name = "Quick"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)


func bind(p_app: Node) -> void:
	app = p_app
	pages = W.choices(["Playback", "Pinned settings", "Bookmarks"], show_page)
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.size_flags_stretch_ratio = 4.0
	undo = W.button("Undo", app.ui.ui.edits.undo)
	W.content(undo)
	undo.disabled = true
	undo.clip_text = true
	undo.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(W.hbox([pages, undo]))
	box.add_child(playback)
	box.add_child(pins)
	bookmarks.bind(self, app.features.bookmarks)
	box.add_child(bookmarks)
	show_page(0)
	cinema = W.toggle("Cinema mode", app.ui.cinema.set_active)
	skips.bind(app.features.skips, cinema)
	playback.add_child(skips)
	app.ui.cinema.changed.connect(_sync_cinema)
	volume = W.slider_row("Volume", 0.0, 100.0, 1.0, func(v: float) -> String: return "%d %%" % roundi(v),
			func(v: float) -> void: app.set_volume(v / 100.0))
	width_row = W.slider_row("Screen size", 0.5, 30.0, 0.1, func(v: float) -> String: return tr("%.1f m") % v,
			func(v: float) -> void: app.set_screen(v, app.screen_distance, app.screen_height_offset))
	fixed = W.ellipsis(W.label("This room has a fixed screen", &"MutedLabel"))
	var screen := W.vbox()
	screen.add_child(width_row)
	screen.add_child(fixed)
	volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	playback.add_child(W.hbox([volume, screen]))
	var steps: Array = app.features.speed.STEPS
	var names := steps.map(func(v: float) -> String: return str(v) + "x")
	speed = W.choices(names, func(i: int) -> void: app.features.speed.set_speed(steps[i]))
	var edits = app.ui.ui.edits
	edits.watch_field(volume, app, "volume", app.set_volume)
	edits.watch_screen(width_row)
	edits.watch_field(speed, app.features.speed, "speed", app.features.speed.set_speed, "Speed")
	W.content(speed)
	speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	playback.add_child(W.hbox([W.label("Speed"), speed]))
	var row := W.hbox()
	playback.add_child(row)
	audio = _picker(row, "Audio track") # i18n
	captions = _picker(row, "Subtitles") # i18n
	room = _picker(row, "Room") # i18n
	playback.add_child(options)
	app.audio_settings_changed.connect(_levels)
	app.screen_changed.connect(func(_w: float, _d: float, _h: float) -> void: _levels())
	app.features.speed.changed.connect(func(_s: float) -> void: _levels())
	app.file_opened.connect(func(_p: String) -> void: sync())
	app.player.audio_track_selected.connect(func(_i: int) -> void: sync())
	app.features.subtitles.tracks_changed.connect(func(_tracks: Array) -> void: sync())
	app.features.subtitles.track_changed.connect(func(_idx: int, _on: bool) -> void: sync())
	app.environment_changed.connect(func(id: String, _light: float) -> void:
		if visible and id != room.get_meta("room_id", ""):
			sync())
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			sync())
	sync()


func show_page(index: int) -> void:
	W.set_choice(pages, index)
	playback.visible = index == 0
	pins.visible = index == 1
	bookmarks.visible = index == 2
	scroll_vertical = 0


func _picker(row: Container, title: String) -> Button:
	var b := W.button("", Callable())
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	W.content(b)
	b.toggle_mode = true
	b.pressed.connect(func() -> void: _expand(b if b != _expanded else null))
	var group := W.vbox()
	group.add_child(W.ellipsis(W.label(title)))
	group.add_child(b)
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(group)
	return b


func _levels() -> void:
	W.set_slider(volume, app.volume * 100.0)
	width_row.visible = not app.screen_fixed()
	fixed.visible = not width_row.visible
	W.set_slider(width_row, app.screen_width)
	W.set_choice(speed, app.features.speed.STEPS.find(app.features.speed.speed))


func _track_name(t: Dictionary) -> String:
	var parts: Array[String] = []
	for key in ["title", "language", "codec"]:
		if str(t.get(key, "")) != "":
			parts.append(str(t[key]))
	for flag in SoundTab.track_flags(t):
		parts.append(tr(flag))
	return " / ".join(parts) if not parts.is_empty() else tr("Track %d") % int(t["index"])


func _sync_cinema() -> void:
	W.set_on(cinema, app.ui.cinema.active)
	cinema.disabled = not app.ui.cinema.active and not app.ui.cinema.available()


func sync() -> void:
	_sync_cinema()
	skips.sync()
	if not visible:
		return
	_levels()
	_expand(null)
	var src = app.player.source
	var tracks: Array = src.get_audio_tracks() if src != null else []
	audio.disabled = tracks.size() < 2
	audio.text = tr("No audio tracks")
	for t: Dictionary in tracks:
		if t["index"] == src.get_audio_track():
			audio.text = _track_name(t)
	var subs: Node = app.features.subtitles
	captions.disabled = subs.tracks.is_empty()
	captions.text = tr("Off") if not captions.disabled else tr("No subtitles")
	for t: Dictionary in subs.tracks:
		if subs.enabled and t["index"] == subs.track:
			captions.text = _track_name(t)
	room.set_meta("room_id", app.env_id)
	room.text = tr("Choose a room")
	for e: Array in app.get_environment_list():
		if e[0] == app.env_id:
			room.text = _room_title(e)
			break


func _room_title(e: Array) -> String:
	var id := str(e[0])
	if id.begins_with(RoomTab.EnvLibrary.SKY_PREFIX):
		return tr("%s (photo)") % id.trim_prefix(RoomTab.EnvLibrary.SKY_PREFIX).get_basename()
	return str(e[1]) if RoomTab.is_yours(id) else tr(e[1])


func _expand(which: Button) -> void:
	_expanded = which
	for b in [audio, captions, room]:
		b.set_pressed_no_signal(b == which)
	for child in options.get_children():
		options.remove_child(child)
		child.queue_free()
	options.visible = which != null
	if which == null:
		return
	if which == room:
		for e: Array in app.get_environment_list():
			var id := str(e[0])
			_option(_room_title(e), id == app.env_id, func() -> void: app.ui.ui.edits.choose_room(id))
	elif which == captions:
		var subs: Node = app.features.subtitles
		_option(tr("Off"), not subs.enabled, func() -> void: subs.set_enabled(false))
		for t: Dictionary in subs.tracks:
			var i := int(t["index"])
			_option(_track_name(t), subs.enabled and subs.track == i, func() -> void: subs.select_track(i))
	elif app.player.source != null:
		for t: Dictionary in app.player.source.get_audio_tracks():
			var i := int(t["index"])
			_option(_track_name(t), app.player.source.get_audio_track() == i,
					func() -> void: app.player.select_audio_track(i))


func _option(title: String, selected: bool, action: Callable) -> void:
	var b := W.button(title, func() -> void:
		_expand(null)
		action.call(), &"RowButton")
	b.clip_text = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.toggle_mode = true
	b.set_pressed_no_signal(selected)
	W.content(b)
	options.add_child(b)
