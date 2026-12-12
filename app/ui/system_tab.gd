extends ScrollContainer

## The System tab (docs/ui-design.md): the info overlay and the stats view; the panel's layout (size, distance,
## recentre hold, follow the head, left-handed, reset) so the numbers can be tuned in the headset; accessibility (#74);
## the first start's introduction again (ui/intro.gd); test patterns, calibration cards and the bandwidth meter (#48); the benchmark (#82); hardware 10-bit video (which way
## it plays, read-only, ui/hw_video_row.gd); the film layer (#70, a prototype); the controllers' look
## and haptics; the phone remote with its address and QR code (#13); the assistant (ui/assistant_row.gd); PC windows
## (ui/pc_windows_row.gd); the companion (ui/companion_row.gd); updates (ui/update_row.gd); the dev tools when dev mode is on (theme, remote changes and
## their undo); about.
##
## Hooks used: scripts/dev/stats.gd (made here while the stats view is on, freed when it goes off or the tab hides),
## DevHost.instance().permissions (scripts/dev/permission_ring.gd), scripts/remote/remote.gd,
## scripts/dev/test_lab.gd, scripts/dev/benchmark.gd, main.features.access.

const W := preload("res://ui/pane_widgets.gd")
const PaneStyle := preload("res://ui/pane_style.gd")
const DevHost := preload("res://scripts/dev/dev_host.gd")
const Remote := preload("res://scripts/remote/remote.gd")
const QrCode := preload("res://scripts/remote/qr_code.gd")
const StatsScript := preload("res://scripts/dev/stats.gd")
const TestLab := preload("res://scripts/dev/test_lab.gd")
const Benchmark := preload("res://scripts/dev/benchmark.gd")
const Tour := preload("res://scripts/dev/tour.gd")
const HwVideoRow := preload("res://ui/hw_video_row.gd")
const AssistantRow := preload("res://ui/assistant_row.gd")
const PcWindowsRow := preload("res://ui/pc_windows_row.gd")
const UpdateRow := preload("res://ui/update_row.gd")
const CompanionRow := preload("res://ui/companion_row.gd")
const PrivacyDashboard := preload("res://ui/privacy_dashboard.gd")
var privacy_page: PrivacyDashboard
const ControllerLook := preload("res://scripts/xr/controller_look.gd")
const ObjectSection := preload("res://ui/object_section.gd")
const I18n := preload("res://scripts/i18n.gd")
const WhisperBackend := preload("res://scripts/voice/whisper_backend.gd")

## Open a place of the Files tab (test patterns, network hosts).
signal open_place(path: String)
## A [pane] layout setting or the left-handed setting changed (the UI layer applies them).
signal layout_changed
## Back to the doc's layout.
signal reset_layout_requested
## Reload the theme file.
signal reload_theme_requested

const REMOTE_MODES := ["ask", "allow", "deny"]
const REMOTE_WORDS := ["Ask", "Allow", "Deny"] # i18n
## A controller look's button: wide enough for the icon and a name, three to a row.
const LOOK_WIDTH := 150
const LOOK_HELP := "Both controllers. The labels change ink, or get a dark outline, to stay readable." # i18n

var app: Node
var box: VBoxContainer
var _battery_status: Label
var _overlay: Button
var _stats_toggle: Button
var _health_toggle: Button
var _health_label: Label
var _stats_label: Label
var _stats: Node
## The controllers' look: the presets, the colour palette and the speed slider for a look that takes them.
var _look_grid: HFlowContainer
var _look_colours: HFlowContainer
var _look_speed: VBoxContainer
var _haptics: Button
var _strength: VBoxContainer
var _jog: Button
var _thumbs: Button
var _jog_turn: VBoxContainer
var _zoom_lens: Button
var _magnification: VBoxContainer
var _left_handed: Button
var _reduce_motion: Button
var _palette_box: HFlowContainer
var _palette_buttons := {}
var _film_layer: Button
var _adaptive_room: Button
var _adaptive_help: Label
var _cylinder_layers: Button
var _film_layer_help: Label
## The Panel section's sliders, by [pane] key.
var _layout_rows := {}
var _ui_scale: VBoxContainer
var _monocular: Button
var _monocular_eye: HFlowContainer
var _subs_always: Button
var _lab_path: LineEdit
var _lab_result: Label
var _lab_busy := false
var _bench_label: Label
var _bench: Node
var _tour_box: HBoxContainer
var _tour_label: Label
var _remote_toggle: Button
var _remote_url: Label
var _remote_qr: TextureRect
var _remote_server: Node
## Sharing the headset's files (docs/share.md): the same server; its own address and QR code (the code stays on screen).
var _share_toggle: Button
var _share_url: Label
var _share_qr: TextureRect
## Assistant (docs/assistant.md).
var assistant_row: AssistantRow
## PC windows (ui/pc_windows_row.gd; docs/pc-windows.md).
var pc_windows_row: PcWindowsRow
## Updates (ui/update_row.gd; scripts/update/updater.gd).
var update_row: UpdateRow
## The watch-along companion (ui/companion_row.gd; scripts/companion/companion.gd).
var companion_row: CompanionRow
var _dev_box: VBoxContainer
var _dev_status: Label
var _remote_mode: HFlowContainer
var _changes: VBoxContainer
var _ring: Node
## The stats view refreshes at 2 Hz (stats.gd's collect() is meant for 1 to 4 Hz).
var _stats_next_msec := 0
## The Language row's buttons, one per code offered (I18n.languages(): the pseudo-locale only in dev mode).
var _language_row: HFlowContainer
var _language_codes: Array = []
## The Voice language row: "Same as the menus", then one button per WhisperBackend.LANGUAGES code.
var _voice_row: HFlowContainer


func _init() -> void:
	name = "System"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	box = W.vbox()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_stop_stats())


func bind(p_app: Node) -> void:
	app = p_app
	box.add_child(W.section("Views"))
	_overlay = W.toggle("Info overlay", func(on: bool) -> void: app.set_overlay(on))
	_stats_toggle = W.toggle("Stats", func(on: bool) -> void:
		if on:
			_start_stats()
		else:
			_stop_stats())
	_health_toggle = W.toggle("Playback health", func(on: bool) -> void:
		app.features.playback_health.set_enabled(on)
		_sync_health())
	box.add_child(W.flow([_overlay, _health_toggle, _stats_toggle]))
	_health_label = W.label("")
	W.content(_health_label)
	_health_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_health_label.visible = false
	box.add_child(_health_label)
	_stats_label = W.label("", &"MutedLabel")
	W.content(_stats_label)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.visible = false
	box.add_child(_stats_label)

	box.add_child(W.section("Panel"))
	var set_layout := func(key: String, v: Variant) -> void:
		app.settings.set_value("pane", key, v)
		layout_changed.emit()
	_layout_rows["recentre_hold"] = W.slider_row("Hold menu to recentre", 0.3, 1.5, 0.05,
			func(v: float) -> String: return tr("%.2f s") % v, func(v: float) -> void: set_layout.call("recentre_hold", v))
	box.add_child(_layout_rows["recentre_hold"])
	var access: Node = app.features.access
	_left_handed = W.toggle("Left-handed", func(on: bool) -> void: access.set_value("left_handed", on))
	box.add_child(W.flow([_left_handed, W.button("Reset layout", func() -> void:
		reset_layout_requested.emit()
		sync())]))
	# The tablet's colours (ui/tablet.gd: the palettes of its style document).
	_palette_box = W.flow([])
	box.add_child(_palette_box)

	# The menus' language (scripts/i18n.gd, [language] ui): each name in its own language, so not translated.
	box.add_child(W.section("Language"))
	_language_row = W.flow()
	W.content(_language_row)
	box.add_child(_language_row)
	box.add_child(W.help("The menus and the controller labels. Names of films and files stay as they are."))
	box.add_child(W.help("The translations other than English were made automatically, by AI."))

	# The voice language ([voice] language, scripts/voice/whisper_backend.gd): what B held hears and types into the
	# selected window. The names are in their own languages, so not translated; "" follows the menus.
	box.add_child(W.section("Voice language"))
	_voice_row = W.flow()
	var voice_group := ButtonGroup.new()
	var same := W.button("Same as the menus", func() -> void: _set_voice_language(""))
	same.toggle_mode = true
	same.button_group = voice_group
	_voice_row.add_child(same)
	for l: Array in WhisperBackend.LANGUAGES:
		var code := str(l[0])
		var b := W.button(str(l[1]), func() -> void: _set_voice_language(code))
		W.content(b)
		b.toggle_mode = true
		b.button_group = voice_group
		_voice_row.add_child(b)
	box.add_child(_voice_row)
	box.add_child(W.help("Holding B types what you say into the selected window. English is tried; the others are "
			+ "not yet. A language other than English uses a second speech model, a one-time download of about 265 MB."))

	box.add_child(W.section("Accessibility"))
	_reduce_motion = W.toggle("Reduce motion and flashes", func(on: bool) -> void: access.set_value("reduce_motion", on))
	box.add_child(W.hbox([_reduce_motion]))
	var motion_note := W.label("Stops journeys, screen follow and visualisers. Reduces room flashes and transitions. The film itself can still flash.", &"MutedLabel")
	motion_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(motion_note)
	_ui_scale = W.slider_row("Larger panel", 1.0, 2.0, 0.05, func(v: float) -> String: return "%.2fx" % v,
			func(v: float) -> void: access.set_value("ui_scale", v))
	box.add_child(_ui_scale)
	_monocular = W.toggle("One eye for 3D", func(on: bool) -> void: access.set_value("monocular", on))
	_monocular_eye = W.choices(["Left eye", "Right eye"], func(i: int) -> void: access.set_value("monocular_eye", i))
	box.add_child(W.hbox([_monocular, _monocular_eye]))
	_subs_always = W.toggle("Subtitles always on", func(on: bool) -> void: access.set_value("subtitles_always", on))
	box.add_child(W.hbox([_subs_always]))
	access.changed.connect(func(_k: String, _v: Variant) -> void: sync())

	box.add_child(W.section("Test and setup"))
	# The first start's introduction again (ui/intro.gd): the eye calibration and the controls.
	box.add_child(W.flow([W.button("Show the introduction again", func() -> void:
		var layer: Node = app.get("ui")
		if layer != null and layer.has_method("show_intro"):
			layer.show_intro()),
			W.button("Agent controls", func() -> void: app.local_agents.show_controls())]))
	box.add_child(W.flow([W.button("Test patterns", func() -> void: open_place.emit("stub://")),
			W.button("Network hosts", func() -> void: open_place.emit("network://"))]))
	var cards := W.hbox()
	for card: Dictionary in TestLab.cards():
		var card_path: String = card["path"]
		# The card's name is a key (scripts/video/lab_video_source.gd CARDS): the button translates it.
		var card_button := W.button(str(card["label"]), func() -> void: app.open_path(card_path, false))
		cards.add_child(card_button)
	box.add_child(W.label("Calibration cards", &"MutedLabel"))
	var cards_scroll := ScrollContainer.new()
	cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cards_scroll.custom_minimum_size = Vector2(0, PaneStyle.constant(&"button_height") + 10)
	cards_scroll.add_child(cards)
	box.add_child(cards_scroll)
	_lab_path = LineEdit.new()
	_lab_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lab_path.virtual_keyboard_enabled = false
	_lab_path.placeholder_text = "a file on a share, e.g. smb://host/share/film.mkv"
	box.add_child(W.hbox([_lab_path, W.button("Measure bandwidth", _measure)]))
	_lab_result = W.label("", &"MutedLabel")
	W.content(_lab_result)
	_lab_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_lab_result)
	box.add_child(W.flow([W.button("Run benchmark", _run_benchmark)]))
	_bench_label = W.label("", &"MutedLabel")
	W.content(_bench_label)
	_bench_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_bench_label)
	app.file_opened.connect(func(p: String) -> void:
		if p.begins_with("smb://") and not _lab_busy:
			_lab_path.text = p)

	_tour_label = W.ellipsis(W.label("", &"MutedLabel"))
	W.content(_tour_label)
	_tour_box = W.hbox([_tour_label, W.button("Stop tour", func() -> void:
		Tour.stop()
		_sync_tour())])
	_tour_box.visible = false
	box.add_child(_tour_box)

	# Hardware 10-bit video (scripts/play/hw_video.gd): P010, Q10C or software, and Details. Read-only.
	if app.features.get("hwvideo") != null:
		box.add_child(W.section("Hardware video"))
		var hw_row := HwVideoRow.new()
		box.add_child(hw_row)
		hw_row.bind(app.features.hwvideo)

	box.add_child(W.section("Rendering"))
	var quality: Node = app.features.room_quality
	_adaptive_room = W.toggle("Adaptive room quality", func(on: bool) -> void:
		quality.set_enabled(on)
		_adaptive_help.text = quality.status())
	box.add_child(W.flow([_adaptive_room]))
	_adaptive_help = W.help(quality.status())
	W.content(_adaptive_help)
	box.add_child(_adaptive_help)
	# Film layer (#70, a prototype): the flat film drawn by the headset's compositor, for comparison.
	var film_layer: Node = app.features.film_layer
	_film_layer = W.toggle("Film drawn by the headset", func(on: bool) -> void:
		film_layer.set_enabled(on)
		_film_layer_help.text = film_layer.status())
	_cylinder_layers = W.toggle("Curved screen too", func(on: bool) -> void:
		film_layer.set_cylinder_layers(on)
		_film_layer_help.text = film_layer.status())
	_cylinder_layers.tooltip_text = "A curved screen as the headset's cylinder layer; off: drawn in the room, where things in front of it cover it"
	box.add_child(W.flow([_film_layer, _cylinder_layers]))
	# The film layer's own line, translated there.
	_film_layer_help = W.help(film_layer.status())
	W.content(_film_layer_help)
	box.add_child(_film_layer_help)

	box.add_child(W.section("Battery"))
	_battery_status = W.help("")
	W.content(_battery_status)
	box.add_child(_battery_status)
	box.add_child(W.flow([W.button("Refresh battery", func() -> void: app.features.battery.sample())]))
	app.features.battery.forecast_changed.connect(_sync_battery)

	box.add_child(W.section("Controllers"))
	_build_look()
	var haptics: Node = app.features.haptics
	_haptics = W.toggle("Haptic ticks", func(on: bool) -> void: haptics.set_enabled(on))
	box.add_child(W.hbox([_haptics]))
	_strength = W.slider_row("Tick strength", 0.0, 1.0, 0.05, func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
			func(v: float) -> void: haptics.set_strength(v))
	box.add_child(_strength)
	# Jog wheel (#63): circle a stick round its rim to scrub.
	var jog: Node = app.features.jog
	_jog = W.toggle("Jog wheel", func(on: bool) -> void:
		jog.set_enabled(on)
		_jog_turn.visible = on)
	box.add_child(W.hbox([_jog]))
	_jog_turn = W.slider_row("One turn", 10.0, 600.0, 10.0, func(v: float) -> String: return W.short_clock(v),
			func(v: float) -> void: jog.set_seconds_per_turn(v))
	box.add_child(_jog_turn)
	# Seek-bar thumbnails (#40): a second decoder session, about 150 MB at 2160p, so off by default.
	var thumbs: Node = app.features.thumbs
	_thumbs = W.toggle("Seek bar pictures", func(on: bool) -> void: thumbs.set_enabled(on))
	box.add_child(W.hbox([_thumbs]))
	# Zoom lens (#38): in 180 / 360, hold the grip and pull the trigger for a magnifier.
	var zoom_lens: Node = app.features.zoom_lens
	_zoom_lens = W.toggle("Zoom lens", func(on: bool) -> void:
		zoom_lens.set_enabled(on)
		_magnification.visible = on)
	_zoom_lens.tooltip_text = "In 180 and 360: hold the grip and pull the trigger for a magnifier"
	box.add_child(W.hbox([_zoom_lens]))
	_magnification = W.slider_row("Magnification", 1.5, 8.0, 0.5, func(v: float) -> String: return "%.1fx" % v,
			func(v: float) -> void: zoom_lens.set_magnification(v))
	box.add_child(_magnification)

	# The phone remote is not in the menu (2026-11-09: no use in VR); its widgets stay hidden so that the shared
	# server code (Share files) keeps one path. --remote still starts it.
	var remote_head := W.section("Phone remote")
	remote_head.visible = false
	box.add_child(remote_head)
	_remote_toggle = W.toggle("Phone remote", func(on: bool) -> void:
		if on:
			Remote.start(app, true)
		else:
			Remote.stop(app, true)
			if _live_server() == null:
				_remote_server = null
		_sync_remote())
	var remote_row := W.flow([_remote_toggle, W.button("Unpair phones", func() -> void:
		var server := Remote.instance()
		if server != null:
			server.new_key()
			_show_address())])
	remote_row.visible = false
	box.add_child(remote_row)
	_remote_url = W.label("", &"TimeLabel")
	W.content(_remote_url)
	_remote_url.visible = false
	box.add_child(_remote_url)
	_remote_qr = TextureRect.new()
	_remote_qr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_remote_qr.custom_minimum_size = Vector2(0, 0)
	_remote_qr.visible = false
	box.add_child(_remote_qr)

	box.add_child(W.section("Privacy"))
	var choices := W.flow()
	box.add_child(choices)
	box.add_child(W.notice("Until exit, history and the companion are off. Bookmarks and settings stay in memory. Restart to return to normal."))
	box.add_child(W.notice("Guest also closes playback and PC panes and hides previous queues and recent folders. Files, saved places and other services remain accessible."))
	privacy_page = PrivacyDashboard.new()
	box.add_child(privacy_page)
	privacy_page.bind(app)
	choices.visible = app.settings.privacy == ""
	for mode: String in ["private", "guest"]:
		var label := tr("Private session") if mode == "private" else tr("Guest session")
		var start := W.button(label, func() -> void:
			app.begin_temporary(mode)
			choices.visible = false
			companion_row.refresh())
		choices.add_child(start)

	box.add_child(W.section("Share files"))
	_share_toggle = W.toggle("Share this headset's files", func(on: bool) -> void:
		if on:
			Remote.start_share(app, true)
		else:
			Remote.stop_share(app, true)
			if _live_server() == null:
				_remote_server = null
		_sync_remote())
	box.add_child(W.hbox([_share_toggle]))
	var share_note := W.label("Anyone on this network with the QR link can upload, download and request screenshots over HTTP. Use only on a trusted network.", &"MutedLabel")
	share_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(share_note)
	_share_url = W.label("", &"TimeLabel")
	W.content(_share_url)
	box.add_child(_share_url)
	_share_qr = TextureRect.new()
	_share_qr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	box.add_child(_share_qr)

	box.add_child(W.section("Development AI assistant"))
	assistant_row = AssistantRow.new()
	box.add_child(assistant_row)
	assistant_row.bind(app)

	box.add_child(W.section("PC windows"))
	pc_windows_row = PcWindowsRow.new()
	box.add_child(pc_windows_row)
	pc_windows_row.bind(app)
	box.add_child(W.button("Keyboard", func() -> void:
		if app.ui != null and app.ui.keyboard != null:
			app.ui.keyboard.set_shown(not app.ui.keyboard.visible)))
	box.add_child(W.help("Type with either laser or controller tip. Hold the grip to move it, and the stick to resize it."))

	box.add_child(W.section("Companion"))
	companion_row = CompanionRow.new()
	box.add_child(companion_row)
	companion_row.bind(app)

	box.add_child(W.section("Updates"))
	update_row = UpdateRow.new()
	box.add_child(update_row)
	update_row.bind(app)

	_dev_box = W.vbox()
	box.add_child(_dev_box)
	_dev_box.add_child(W.section("Dev tools"))
	_dev_status = W.label("", &"MutedLabel")
	W.content(_dev_status)
	_dev_box.add_child(_dev_status)
	_dev_box.add_child(W.flow([W.button("Reload theme", func() -> void: reload_theme_requested.emit())]))
	_dev_box.add_child(W.label("Remote changes"))
	_remote_mode = W.choices(REMOTE_WORDS, func(i: int) -> void:
		app.settings.set_value("dev", "remote_changes", REMOTE_MODES[i])
		_sync_dev())
	_dev_box.add_child(_remote_mode)
	_dev_box.add_child(W.flow([W.button("Allow for an hour", func() -> void:
				if _ring != null:
					_ring.allow_for(3600.0)
				_sync_dev()),
			W.button("Revoke", func() -> void:
				if _ring != null:
					_ring.revoke()
				_sync_dev())]))
	_changes = VBoxContainer.new()
	_changes.add_theme_constant_override("separation", 0)
	_dev_box.add_child(_changes)

	box.add_child(W.section("About"))
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var about := W.label("FrameCine%s" % ((" " + version) if version != "" else ""))
	W.content(about)
	box.add_child(about)
	box.add_child(W.ellipsis(W.live_label(func() -> String: return tr("Engine %s, %s") % [
			Engine.get_version_info().get("string", ""),
			str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))], &"MutedLabel")))
	app.audio_settings_changed.connect(sync)
	sync()


func _tablet() -> Node:
	var layer: Node = app.get("ui") if app != null else null
	return layer.get("tablet") if layer != null else null


## The palette buttons, made once the tablet exists (after the panel: ui_layer.gd setup()); the one in use pressed.
func _sync_tablet() -> void:
	var t: Node = _tablet()
	if t == null:
		return
	if _palette_buttons.is_empty():
		for p: Dictionary in t.palette_names():
			var id := str(p["id"])
			var b := W.button(str(p["name"]), func() -> void:
				t.set_style({"palette": id})
				_sync_tablet())
			b.toggle_mode = true
			_palette_buttons[id] = b
			_palette_box.add_child(b)
	var current := str(t.palette_id())
	for id: String in _palette_buttons:
		(_palette_buttons[id] as Button).set_pressed_no_signal(id == current)


func _sync_battery(info: Dictionary) -> void:
	if not info.get("available", false):
		_battery_status.text = tr("No headset battery detected")
		return
	var level := int(info["percent"])
	_battery_status.text = tr("battery %d %%, charging") % level if info["charging"] else tr("battery %d %%") % level
	if info.get("battery_end_text", "") != "":
		_battery_status.text += "  ·  " + tr("Estimated empty at %s") % info["battery_end_text"]


func sync() -> void:
	_sync_battery(app.features.battery.get_forecast())
	_sync_tablet()
	W.set_on(_overlay, app.overlay_on)
	W.set_on(_stats_toggle, _stats != null)
	_sync_health()
	var haptics: Node = app.features.haptics
	W.set_on(_haptics, haptics.enabled)
	W.set_slider(_strength, haptics.strength)
	W.set_on(_thumbs, bool(app.features.thumbs.enabled))
	W.set_on(_film_layer, bool(app.features.film_layer.enabled))
	W.set_on(_adaptive_room, app.features.room_quality.enabled)
	_adaptive_help.text = app.features.room_quality.status()
	W.set_on(_cylinder_layers, bool(app.features.film_layer.cylinder_layers))
	_film_layer_help.text = app.features.film_layer.status()
	var jog: Node = app.features.jog
	W.set_on(_jog, bool(jog.enabled))
	W.set_slider(_jog_turn, float(jog.seconds_per_turn))
	_jog_turn.visible = bool(jog.enabled)
	var zoom_lens: Node = app.features.zoom_lens
	W.set_on(_zoom_lens, bool(zoom_lens.enabled))
	W.set_slider(_magnification, float(zoom_lens.magnification))
	_magnification.visible = bool(zoom_lens.enabled)
	var access: Node = app.features.access
	W.set_on(_reduce_motion, bool(access.get_value("reduce_motion")))
	W.set_on(_left_handed, bool(access.get_value("left_handed")))
	for key: String in _layout_rows:
		W.set_slider(_layout_rows[key], float(app.ui.layout_value(key)) if app.ui != null and app.ui.has_method("layout_value")
				else 1.0)
	W.set_slider(_ui_scale, float(access.get_value("ui_scale")))
	W.set_on(_monocular, bool(access.get_value("monocular")))
	W.set_choice(_monocular_eye, int(access.get_value("monocular_eye")))
	_monocular_eye.visible = bool(access.get_value("monocular"))
	W.set_on(_subs_always, bool(access.get_value("subtitles_always")))
	_sync_look()
	_sync_benchmark()
	_sync_remote()
	_sync_dev()
	_sync_language()
	_sync_voice_language()


## [voice] language ("" follows the menus), saved and told to the speech to text when it runs.
func _set_voice_language(code: String) -> void:
	app.settings.set_value("voice", "language", code if code != "" else null)
	var backend: Node = get_tree().root.get_node_or_null(WhisperBackend.NODE_NAME) if is_inside_tree() else null
	if backend != null:
		backend.set_language(code)
	_sync_voice_language()


func _sync_voice_language() -> void:
	var code := str(app.settings.get_value("voice", "language", ""))
	var codes: Array = [""]
	for l: Array in WhisperBackend.LANGUAGES:
		codes.append(str(l[0]))
	W.set_choice(_voice_row, maxi(codes.find(code), 0))


## The Language row: made again when the languages offered change (dev mode comes up after the tab), the one on
## show pressed.
func _sync_language() -> void:
	var langs := I18n.languages()
	var codes := langs.map(func(l: Array) -> String: return str(l[0]))
	if codes != _language_codes:
		_language_codes = codes
		for c in _language_row.get_children():
			_language_row.remove_child(c)
			c.queue_free()
		var group := ButtonGroup.new()
		for l: Array in langs:
			var code := str(l[0])
			var b := W.button(str(l[1]), func() -> void: I18n.choose(app.settings, code))
			b.toggle_mode = true
			b.button_group = group
			b.set_meta("language", code)
			_language_row.add_child(b)
	W.set_choice(_language_row, codes.find(I18n.language))


## A few times a second while the tab shows.
func tick() -> void:
	privacy_page.refresh()
	_sync_health()
	_adaptive_help.text = app.features.room_quality.status()
	if _stats != null and Time.get_ticks_msec() >= _stats_next_msec:
		_stats_next_msec = Time.get_ticks_msec() + 500
		_stats_label.text = "\n".join(StatsScript.summary_lines(_stats.collect()))
	if (_remote_toggle.button_pressed or _share_toggle.button_pressed) and _remote_server == null:
		_sync_remote()
	if _ring != null and float(_ring.allowed_seconds()) > 0.0:
		_sync_dev()
	_sync_tour()
	_film_layer_help.text = app.features.film_layer.status()
	assistant_row.tick()
	pc_windows_row.tick()
	companion_row.tick()
	if I18n.languages().size() != _language_codes.size():
		_sync_language()


func _sync_health() -> void:
	var health: Node = app.features.playback_health
	W.set_on(_health_toggle, health.enabled)
	_health_label.visible = health.enabled
	if health.enabled:
		_health_label.text = health.summary()


func _start_stats() -> void:
	if _stats != null:
		return
	_stats = StatsScript.new()
	_stats.name = "PaneStats"
	_stats.main = app
	add_child(_stats)
	_stats_label.visible = true
	_stats_label.text = "..."


func _stop_stats() -> void:
	if _stats != null:
		_stats.queue_free()
		_stats = null
	if _stats_label != null:
		_stats_label.visible = false
	if _stats_toggle != null:
		W.set_on(_stats_toggle, false)


## The remote and the file share are one server (remote_server.gd); each switch shows its own part of it.
## The controllers' look (scripts/xr/controller_look.gd): every preset as a button with its swatch or the effect's
## preview, three to a row; under them, for a look that takes them, a palette for its colour and a slider for its
## speed. The controllers in your hands are the preview: a choice shows on them at once.
func _build_look() -> void:
	box.add_child(W.label("Look"))
	_look_grid = W.flow()
	for id in ControllerLook.ids():
		var e := ControllerLook.entry(id)
		var b := W.button(str(e["name"]), func() -> void:
			app.set_controller_look(id, {})
			_sync_look(), &"RowButton")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.icon = _look_icon(id)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = str(e["description"])
		b.set_meta("look", id)
		b.custom_minimum_size.x = LOOK_WIDTH
		_look_grid.add_child(b)
	box.add_child(_look_grid)
	_look_colours = W.flow()
	for hex: String in ObjectSection.PALETTE:
		var b := W.button("", func() -> void: _set_look_option("color", hex))
		b.custom_minimum_size = Vector2(PaneStyle.constant(&"button_height"), PaneStyle.constant(&"button_height"))
		b.tooltip_text = hex
		var dot := ColorRect.new()
		dot.color = Color.html(hex)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		b.add_child(dot)
		_look_colours.add_child(b)
	box.add_child(_look_colours)
	_look_speed = W.slider_row("Speed", 0.0, 1.0, 0.05, func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
			func(v: float) -> void: _set_look_option("speed", v))
	box.add_child(_look_speed)
	box.add_child(W.help(LOOK_HELP))


## One option of the look on show, over the others it has.
func _set_look_option(key: String, value: Variant) -> void:
	var options: Dictionary = (app.controller_look_options as Dictionary).duplicate()
	options[key] = value
	app.set_controller_look(app.controller_look, options)
	_sync_look()


func _sync_look() -> void:
	if _look_grid == null:
		return
	var id := str(app.controller_look)
	for b: Button in _look_grid.get_children():
		b.set_pressed_no_signal(str(b.get_meta("look")) == id)
	var specs := ControllerLook.option_specs(id)
	_look_colours.visible = specs.has("color")
	_look_speed.visible = specs.has("speed")
	if specs.has("speed"):
		W.set_slider(_look_speed, float(ControllerLook.options_of(id, app.controller_look_options).get("speed",
				specs["speed"]["default"])))


## A look's picker icon: the effect's preview, or a square of the plastic's or the metal's colour.
static func _look_icon(id: String) -> Texture2D:
	var e := ControllerLook.entry(id)
	if e.has("effect"):
		return ObjectSection.effect_icon(str(e["effect"]))
	return ObjectSection.swatch_icon("#" + ControllerLook.body_colour(id).to_html(false))


func _sync_remote() -> void:
	var server := _live_server()
	W.set_on(_remote_toggle, bool(server.remote_enabled) if server != null
			else bool(app.settings.get_value("remote", "enabled", false)))
	W.set_on(_share_toggle, bool(server.share_enabled) if server != null
			else bool(app.settings.get_value("share", "enabled", false)))
	if server != null and server != _remote_server:
		_remote_server = server
		server.address_changed.connect(func(_url: String, _qr: Image) -> void: _show_address())
	_show_address()


func _show_address() -> void:
	var server: Node = _live_server() if _remote_server != null and is_instance_valid(_remote_server) else null
	var remote_url: String = server.get_url() if server != null and bool(server.remote_enabled) else ""
	# The pairing code is in the QR code; the address alone is easier to read.
	_show_code(_remote_url, _remote_qr, remote_url, server.get_qr_modules() if remote_url != "" else [])
	var share_url: String = server.get_share_url() if server != null and bool(server.share_enabled) \
			and str(server.get_url()) != "" else ""
	_show_code(_share_url, _share_qr, share_url, QrCode.encode(share_url, "M") if share_url != "" else [])


## The server, unless it is going away (it stays in the tree until the end of the frame).
static func _live_server() -> Node:
	var server := Remote.instance()
	return server if server != null and not server.is_queued_for_deletion() else null


## An address without its pairing code, and the QR code of the whole address; hidden when there is none.
func _show_code(label: Label, qr: TextureRect, url: String, modules: Array) -> void:
	label.text = url.get_slice("?", 0)
	label.visible = url != ""
	if modules.is_empty():
		qr.texture = null
		qr.visible = false
		return
	var img := QrCode.to_image(modules, 4, 4, PaneStyle.color(&"qr_dark"), PaneStyle.color(&"qr_light"))
	qr.texture = ImageTexture.create_from_image(img)
	qr.custom_minimum_size = Vector2(img.get_width(), img.get_height())
	qr.visible = true


func _sync_dev() -> void:
	var dev := DevHost.instance()
	_dev_box.visible = dev != null
	if dev == null:
		return
	var ring: Node = dev.get("permissions")
	if ring != null and ring != _ring:
		_ring = ring
		ring.remote_change.connect(func(_e: Dictionary) -> void: _sync_changes())
	var reload := tr("hot-reload on") if dev.get("hot_reload") != null else tr("hot-reload off")
	var allowed := float(_ring.allowed_seconds()) if _ring != null else 0.0
	_dev_status.text = tr("%s; remote changes allowed for %d more min") % [reload, ceili(allowed / 60.0)] if allowed > 0.0 \
			else reload
	var m := str(_ring.mode()) if _ring != null else "ask"
	W.set_choice(_remote_mode, REMOTE_MODES.find(m))
	_sync_changes()


## The latest remote changes, newest first, each with Undo while it can be undone.
func _sync_changes() -> void:
	for c in _changes.get_children():
		_changes.remove_child(c)
		c.queue_free()
	if _ring == null:
		return
	var hist: Array = _ring.status()["history"]
	for i in range(hist.size() - 1, maxi(-1, hist.size() - 6), -1):
		var e: Dictionary = hist[i]
		# The change as the dev link said it.
		var line := W.ellipsis(W.label("%s (%s)" % [e["summary"], e["state"]], &"MutedLabel"))
		W.content(line)
		var row := W.hbox([line])
		if bool(e.get("undoable", false)):
			var id := int(e["id"])
			row.add_child(W.button("Undo", func() -> void: _ring.undo(id)))
		_changes.add_child(row)


## The bandwidth meter (test lab, #48): reads the file for 8 s on a worker thread.
func _measure() -> void:
	var path := _lab_path.text.strip_edges()
	if path == "" or _lab_busy:
		return
	_lab_busy = true
	_lab_result.text = tr("Measuring %s ...") % path.get_file()
	var r: Dictionary = await TestLab.measure_async(get_tree(), path, 8.0)
	_lab_busy = false
	if r.has("error"):
		_lab_result.text = tr("Can't measure: %s") % r["error"]
	else:
		_lab_result.text = tr("%.0f Mbit/s average, %.0f peak, opened in %d ms, %.0f MB read") % [
				float(r.get("mbps_avg", 0.0)),
				float(r.get("mbps_peak", 0.0)), int(r.get("open_ms", 0)), float(r.get("megabytes", 0.0))]


## The benchmark (#82): decode the biggest video for 10 s; progress and the result (saved in the settings).
func _run_benchmark() -> void:
	if Benchmark.running() != null:
		return
	_bench = Benchmark.start(app)
	if _bench == null:
		_bench_label.text = tr("This engine build can't run the benchmark.")
		return
	_bench.progress.connect(func(_f: float, text: String) -> void: _bench_label.text = text)
	_bench.finished.connect(func(_r: Dictionary) -> void:
		_bench = null
		_sync_benchmark())


func _sync_benchmark() -> void:
	if Benchmark.running() != null:
		return
	var r := Benchmark.saved(app.settings)
	_bench_label.text = str(r.get("summary", "")) if not r.is_empty() else ""


## A scripted tour (#91) running: its name, round and step, and Stop.
func _sync_tour() -> void:
	var t := Tour.running()
	_tour_box.visible = t != null
	if t == null:
		return
	var st: Dictionary = t.status()
	var fmt := tr("Tour %s (kiosk): round %d, step %d of %d") if bool(st.get("kiosk", false)) \
			else tr("Tour %s: round %d, step %d of %d")
	_tour_label.text = fmt % [st.get("name", ""), int(st.get("round", 0)), int(st.get("step", 0)) + 1,
			int(st.get("steps", 0))]
