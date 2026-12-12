extends ScrollContainer

## The Subtitles tab (docs/ui-design.md): track (Off or one of the file's), a second track above it (#65), the
## look (size, below or inside the picture, offset, depth toward the eyes, background; the renderer of #67), delay,
## and the catch-up replay ("Replay
## 10 s": back 10 s with subtitles on, #11), and subtitle files next to the video (#50): on or off, and which were
## loaded. Script (director mode, #8): find a line by its words with the on-pane keyboard, or list the lines around
## now; a row jumps there (0.5 s before the line). Subtitle depth comes when the feature exists.
##
## Languages (docs/i18n.md): a track's title and language come from the file, a subtitle file's name from the folder,
## the script's lines from the subtitles and the search from the viewer: content. The words around them are built
## with tr(); the track rows again in sync(), which the pane calls on a language switch.

const W := preload("res://ui/pane_widgets.gd")
const Heading := preload("res://scripts/play/subtitle_heading.gd")
const SoundTab := preload("res://ui/sound_tab.gd")
const SearchForm := preload("res://ui/search_form.gd")
const Director := preload("res://scripts/director/director.gd")

var app: Node
var box: VBoxContainer
var _tracks: VBoxContainer
var _size: VBoxContainer
var _delay: VBoxContainer
var _sync_panel := preload("res://ui/subtitle_sync_panel.gd").new()
var _second: VBoxContainer
var _programme := preload("res://ui/programme_languages.gd").new()
var _place: HFlowContainer
var _bitmaps: Button
var _bitmap_help: Label
var _spherical: HFlowContainer
var _spherical_help: Label
var _offset: VBoxContainer
var _depth: VBoxContainer
var _background: VBoxContainer
var _find_files: Button
var _generate: Button
var _cancel_generation: Button
var _generation_status: Label
var _files_label: Label
var _script_rows: VBoxContainer
var _script_label: Label
var _find_form: SearchForm
var _query := ""
## The script's track when the file has more than one ("" lets Director pick the track shown), and its rows.
var _script_track := ""
var _script_tracks: VBoxContainer
## What the Script section last showed (find or around now), run again when another track is picked.
var _script_again := Callable()
## An index is being read (Director.building()): the line under Script says how long so far, refreshed by tick().
var _indexing := false
var _indexing_text := ""


func _init() -> void:
	name = "Subtitles"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	box = W.vbox()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)


func bind(p_app: Node) -> void:
	app = p_app
	var subs: Node = app.features.subtitles
	box.add_child(W.flow([W.button("Replay 10 s", func() -> void: app.features.catch_up.replay())]))
	box.add_child(W.section("Track"))
	_tracks = VBoxContainer.new()
	_tracks.add_theme_constant_override("separation", 0)
	box.add_child(_tracks)
	box.add_child(W.section("Second track"))
	_second = VBoxContainer.new()
	_second.add_theme_constant_override("separation", 0)
	box.add_child(_second)
	box.add_child(W.section("Series languages"))
	_programme.bind(app)
	box.add_child(_programme)
	box.add_child(W.section("Look and timing"))
	var display: Node = subs.display
	_size = W.slider_row("Size", 0.5, 3.0, 0.1, func(v: float) -> String: return "%.1fx" % v,
			func(v: float) -> void: display.set_scale_factor(v))
	box.add_child(_size)
	_place = W.choices(["Below the picture", "Inside the picture"], func(i: int) -> void:
		display.set_position_mode("below" if i == 0 else "inside"))
	box.add_child(_place)
	_bitmaps = W.toggle("Original bitmap positions", func(on: bool) -> void: display.set_original_bitmaps(on))
	box.add_child(_bitmaps)
	_bitmap_help = W.help("Picture subtitles move with the film and can be cropped. Text stays in the band.")
	box.add_child(_bitmap_help)
	_spherical = W.choices(["Original heading", "Gentle follow", "After a large turn"], func(i: int) -> void:
		display.set_spherical_mode(Heading.MODES[i]))
	box.add_child(_spherical)
	_spherical_help = W.help("Keep subtitles in place, follow your head or wait for a large turn.")
	box.add_child(_spherical_help)
	_offset = W.slider_row("Offset", -0.5, 0.5, 0.01, func(v: float) -> String: return "%+d %%" % roundi(v * 100.0),
			func(v: float) -> void: display.set_offset(v))
	box.add_child(_offset)
	_depth = W.slider_row("Nearer", 0.0, 2.0, 0.05, func(v: float) -> String: return tr("%.2f m") % v,
			func(v: float) -> void: display.set_depth(v))
	box.add_child(_depth)
	_background = W.slider_row("Background", 0.0, 1.0, 0.05, func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
			func(v: float) -> void: display.set_background(v))
	box.add_child(_background)
	var sub_delay: Node = app.features.sub_delay
	_delay = W.slider_row("Delay", -5.0, 5.0, 0.1, func(v: float) -> String: return tr("%+.1f s") % v,
			func(v: float) -> void: sub_delay.set_delay(v))
	box.add_child(_delay)
	box.add_child(W.flow([W.button("Reset delay", func() -> void: sub_delay.reset())]))
	_sync_panel.bind(app)
	box.add_child(_sync_panel)
	box.add_child(W.section("Subtitle files"))
	var sub_files: Node = app.features.sub_files
	_find_files = W.toggle("Find files next to the video", func(on: bool) -> void: sub_files.set_enabled(on))
	box.add_child(W.hbox([_find_files]))
	_files_label = W.label("", &"MutedLabel")
	W.content(_files_label)
	_files_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_files_label)
	var generator: Node = app.features.generated
	_generate = W.button("Generate locally", generator.start)
	_cancel_generation = W.button("Cancel generation", generator.cancel)
	box.add_child(W.flow([_generate, _cancel_generation]))
	_generation_status = W.label("", &"MutedLabel")
	W.content(_generation_status)
	_generation_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_generation_status)
	generator.changed.connect(_sync_generation)
	sub_files.loaded_changed.connect(func(_l: Array) -> void:
		Director.clear_cache()
		sync())

	box.add_child(W.section("Script"))
	box.add_child(W.flow([W.button("Find a line", _show_find), W.button("Lines around now", _around_now)]))
	_script_tracks = W.vbox()
	_script_tracks.add_theme_constant_override("separation", 0)
	box.add_child(_script_tracks)
	_script_label = W.label("", &"MutedLabel")
	W.content(_script_label)
	_script_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_script_label)
	_script_rows = VBoxContainer.new()
	_script_rows.add_theme_constant_override("separation", 0)
	box.add_child(_script_rows)
	_find_form = SearchForm.new()
	_find_form.title_text = "Find a line by its words (\"quoted phrases\" too)" # i18n
	_find_form.visible = false
	_find_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_find_form.search_requested.connect(func(q: String) -> void:
		_hide_find()
		_find(q))
	_find_form.cancelled.connect(_hide_find)
	box.add_child(_find_form)
	app.file_opened.connect(func(_p: String) -> void:
		_script_track = ""
		_script_again = Callable()
		_set_script_tracks([], "")
		_clear_script())
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree() and _find_form.visible:
			_hide_find())
	subs.tracks_changed.connect(func(_t: Array) -> void: sync())
	subs.secondary_changed.connect(func(_i: int) -> void: sync())
	subs.track_changed.connect(func(_i: int, _e: bool) -> void: sync())
	app.mode_changed.connect(func(_m: Variant, _auto: String) -> void: _sync_placement())
	display.spherical_mode_changed.connect(_sync_placement)
	display.original_bitmaps_changed.connect(_sync_placement)
	sub_delay.changed.connect(func(_d: float) -> void: sync())
	sync()


func _sync_generation() -> void:
	var gen: Node = app.features.generated
	_generate.visible = not gen.running()
	_cancel_generation.visible = gen.running()
	match gen.state:
		"working":
			_generation_status.text = tr("Generating subtitles (%s). Completed %d%%.") % [gen.language, int(gen.progress() * 100)]
		"ready":
			_generation_status.text = tr("Generated subtitles saved locally and selected.")
		"cached":
			_generation_status.text = tr("Using saved subtitles for this audio track.")
		"cancelled":
			_generation_status.text = tr("Subtitle generation cancelled.")
		"source":
			_generation_status.text = tr("Open a local film with an audio track first.")
		"setup":
			_generation_status.text = tr("Local generation needs FFmpeg, whisper-cli and a downloaded voice model.")
		"audio":
			_generation_status.text = tr("Could not read the selected audio track.")
		"silent":
			_generation_status.text = tr("No speech found in this track.")
		"speech":
			_generation_status.text = tr("Speech recognition failed. Check the voice model.")
		"write":
			_generation_status.text = tr("Could not save subtitles. Check free space.")
		"load":
			_generation_status.text = tr("Subtitles saved, but this player could not load them.")
		_:
			_generation_status.text = tr("Uses the voice language and saves an SRT on this device. Long films can drain the battery.")


func _sync_placement() -> void:
	var display: Node = app.features.subtitles.display
	var sphere: bool = app.mode.is_spherical()
	_place.visible = not sphere
	_bitmaps.visible = not sphere
	_bitmap_help.visible = not sphere and display.original_bitmaps
	W.set_on(_bitmaps, display.original_bitmaps)
	_offset.visible = not sphere
	_spherical.visible = sphere
	_spherical_help.visible = sphere
	W.set_choice(_place, 1 if str(display.position_mode) == "inside" else 0)
	W.set_choice(_spherical, Heading.MODES.find(display.spherical_mode))


func sync() -> void:
	var subs: Node = app.features.subtitles
	for c in _tracks.get_children():
		_tracks.remove_child(c)
		c.queue_free()
	var group := ButtonGroup.new()
	var off := _row("Off", func() -> void: subs.set_enabled(false), group)
	off.set_pressed_no_signal(not subs.enabled)
	var tracks: Array = subs.tracks
	if tracks.is_empty():
		_tracks.add_child(W.label("This file has no subtitle tracks", &"MutedLabel"))
	for t: Dictionary in tracks:
		var parts: Array[String] = []
		for key: String in ["title", "language", "codec"]:
			if str(t.get(key, "")) != "":
				parts.append(str(t[key]))
		for flag in SoundTab.track_flags(t):
			if flag != "default":
				parts.append(tr(flag))
		if bool(t.get("external", false)):
			parts.append(tr("file"))
		if bool(t.get("bitmap", false)):
			parts.append(tr("picture"))
		var index := int(t.get("index", 0))
		var b := _row(" / ".join(parts) if not parts.is_empty() else tr("Track %d") % index,
				func() -> void: subs.select_track(index), group)
		# The file's own title and language, and words translated above.
		W.content(b)
		b.set_pressed_no_signal(subs.enabled and int(subs.track) == index)
	var display: Node = subs.display
	W.set_slider(_size, float(display.scale_factor))
	_sync_placement()
	W.set_slider(_offset, float(display.offset))
	W.set_slider(_depth, float(display.depth))
	W.set_slider(_background, float(display.background))
	_sync_second()
	_programme.sync()
	_sync_generation()
	W.set_slider(_delay, float(app.features.sub_delay.delay))
	var sub_files: Node = app.features.sub_files
	W.set_on(_find_files, bool(sub_files.enabled))
	var names: Array[String] = []
	for f: Dictionary in sub_files.loaded:
		names.append(str(f.get("path", "")).get_file())
	_files_label.text = tr("Loaded: %s") % ", ".join(names) if not names.is_empty() \
			else tr("No subtitle files found for this video")


func _row(text: String, on_pressed: Callable, group: ButtonGroup) -> Button:
	var b := W.button(text, on_pressed, &"RowButton")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.button_group = group
	_tracks.add_child(b)
	return b


## The find form takes the tab's place (and the pane hides its seek bar and transport meanwhile).
func _show_find() -> void:
	W.show_form(box, _find_form, true)
	scroll_vertical = 0
	_find_form.edit(_query)
	(app.ui.ui as Node).call("set_form_mode", true)


func _hide_find() -> void:
	W.show_form(box, _find_form, false)
	sync()
	(app.ui.ui as Node).call("set_form_mode", false)


func _find(q: String) -> void:
	_query = q
	_script_again = _find.bind(q)
	_script_label.text = tr("Searching...")
	var idx: Dictionary = await _script_index()
	if int(idx.get("count", 0)) == 0:
		_show_lines([], _no_script(idx))
		return
	var hits := Director.search(idx, q, 50)
	# What the viewer typed, as typed.
	_show_lines(hits, tr_n("%d line with \"%s\"", "%d lines with \"%s\"", hits.size()) % [hits.size(), q])


## "No script for this file: ..." The reason as the index gives it (a reader's error), or its own words for none.
func _no_script(idx: Dictionary) -> String:
	var error := str(idx.get("error", ""))
	return tr("No script for this file: %s") % (error if error != "" else tr("no subtitle text"))


func _around_now() -> void:
	_script_again = _around_now
	_script_label.text = tr("Reading the script...")
	var idx: Dictionary = await _script_index()
	if int(idx.get("count", 0)) == 0:
		_show_lines([], _no_script(idx))
		return
	var at := Director.line_at(idx, app.player.get_position())
	_show_lines(Director.lines(idx, maxi(0, at - 4), 12), tr("Lines around %s") % W.clock(app.player.get_position()),
			at)


## The index for the chosen track; refreshes the "Script from" rows when the file has more than one track.
func _script_index() -> Dictionary:
	_indexing = true
	_indexing_text = _script_label.text
	var idx: Dictionary = await Director.index(app, _script_track)
	_indexing = false
	# A track that failed comes back with no track list: keep the rows, so another can be picked.
	if not (idx.get("tracks", []) as Array).is_empty():
		_set_script_tracks(idx["tracks"], str(idx.get("track", "")))
	return idx


## A few times a second while the tab shows: how long the index read has taken (a track inside the film means reading
## the whole film, which takes a while on a big one).
func tick() -> void:
	_sync_panel.tick()
	if app.features.generated.running():
		_sync_generation()
	if not _indexing:
		return
	var b: Dictionary = Director.building(app)
	if b.is_empty():
		return
	var s := roundi(float(b.get("seconds", 0.0)))
	_script_label.text = tr("Reading the film for its subtitles: %d s") % s if str(b.get("source", "")) == "engine" \
			else tr("%s %d s") % [_indexing_text, s]


## One row per track ("Script from: English"), only when there is a choice.
func _set_script_tracks(tracks: Array, chosen: String) -> void:
	for c in _script_tracks.get_children():
		_script_tracks.remove_child(c)
		c.queue_free()
	if tracks.size() < 2:
		return
	var group := ButtonGroup.new()
	for t: Dictionary in tracks:
		var id := str(t.get("id", ""))
		# The track's label from the file (its language or title).
		var b := W.button(tr("Script from: %s") % t.get("label", id), func() -> void: _pick_script_track(id), &"RowButton")
		W.content(b)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.toggle_mode = true
		b.button_group = group
		b.set_pressed_no_signal(id == chosen)
		_script_tracks.add_child(b)


func _pick_script_track(id: String) -> void:
	_script_track = id
	if _script_again.is_valid():
		_script_again.call()
	else:
		_around_now()


## Rows "0:42:17  the line"; a row jumps there. now: the index of the line being said, marked.
func _show_lines(entries: Array, heading: String, now := -1) -> void:
	_clear_script()
	_script_label.text = heading
	for e: Dictionary in entries:
		var b := W.button("%s  %s" % [W.clock(float(e.get("start", 0.0))), str(e.get("text", "")).replace("\n", " ")],
				Callable(), &"RowButton")
		# A line of the subtitles.
		W.content(b)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.toggle_mode = true
		b.set_pressed_no_signal(int(e.get("i", -2)) == now)
		var entry := e
		b.pressed.connect(func() -> void: Director.jump(app, entry))
		_script_rows.add_child(b)


func _clear_script() -> void:
	for c in _script_rows.get_children():
		_script_rows.remove_child(c)
		c.queue_free()
	_script_label.text = ""


## The second track (#65): Off, or a subtitle file next to the video other than the main track.
func _sync_second() -> void:
	var subs: Node = app.features.subtitles
	for c in _second.get_children():
		_second.remove_child(c)
		c.queue_free()
	var options: Array = subs.secondary_tracks()
	if options.is_empty():
		var note := W.label("A second track needs a subtitle file next to the video", &"MutedLabel")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_second.add_child(note)
		return
	var group := ButtonGroup.new()
	var off := _row_in(_second, "Off", func() -> void: subs.select_secondary(-1), group)
	off.set_pressed_no_signal(int(subs.secondary) < 0)
	for t: Dictionary in options:
		var parts: Array[String] = []
		for key: String in ["title", "language"]:
			if str(t.get(key, "")) != "":
				parts.append(str(t[key]))
		var index := int(t.get("index", 0))
		var b := _row_in(_second, " / ".join(parts) if not parts.is_empty() else tr("Track %d") % index,
				func() -> void: subs.select_secondary(index), group)
		W.content(b)
		b.set_pressed_no_signal(int(subs.secondary) == index)


func _row_in(parent: Container, text: String, on_pressed: Callable, group: ButtonGroup) -> Button:
	var b := W.button(text, on_pressed, &"RowButton")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.button_group = group
	parent.add_child(b)
	return b
