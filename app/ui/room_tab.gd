extends ScrollContainer

## The Room tab (docs/ui-design.md): environment (with photo rooms and glTF rooms, #18 / #53, "use this picture as
## the room", and the showrooms in a group of their own, docs/showrooms.md), seat (#19), floor reflection (#62), the
## room's effects (bias light #29, reacting to the film #81, the projector beam #92, time of day #84), room light (and
## whether it dims while the film plays), screen placement reset, recentre, the showing (curtains #37, up next #34,
## intermission #39) and the sleep timer (#17). Each control is also a command (scripts/dev/room_tab_commands.gd),
## which calls the same code and then sync().
##
## Languages (docs/i18n.md): the rooms that ship and the showrooms show their names translated (ROOM_NAMES, and the
## showrooms' index.json); the viewer's own rooms, seat names an assistant gave and what was typed are content. The
## built lines go through tr() in sync(), so they switch with the language.

const W := preload("res://ui/pane_widgets.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")
const EnvDoc := preload("res://scripts/env/env_doc.gd")
const Recipes := preload("res://scripts/dev/recipes.gd")
const Showrooms := preload("res://scripts/env/showrooms.gd")
const Icons := preload("res://ui/icons.gd")
const PaneStyle := preload("res://ui/pane_style.gd")
const SeatPlan := preload("res://ui/seat_plan.gd")
const RoomGallery := preload("res://ui/room_gallery.gd")
const ViewingProfiles := preload("res://ui/viewing_profiles.gd")

const SLEEP_WORDS := ["Off", "15 min", "30 min", "60 min", "90 min", "End of file"] # i18n
## What the sleep timer does at the end, in sleep_timer.gd THENS' order.
const SLEEP_THENS := ["Pause the film", "Close the app", "Turn the headset off"] # i18n
## The names of the rooms that ship (main.gd ENVIRONMENTS, scripts/env/env_library.gd BUILT_IN; a room that ships as a
## document alone has its name extracted from its .env.json by tools/i18n.py), as keys: their rows
## translate them. test_i18n.gd checks that each built-in room's name is here.
# i18n: begin
## Fine-tune position: the axis button's text, by axis (x, y, z).
const NUDGE_AXES := ["Axis: left / right", "Axis: up / down", "Axis: forward / back"]
const ROOM_NAMES := ["Void", "Dim room", "Cinema", "Passthrough", "Home theatre", "Drive-in", "Planetarium",
		"Dome"]
# i18n: end

var app: Node
var box: VBoxContainer
var profiles := ViewingProfiles.new()
var screenings := preload("res://ui/period_screenings.gd").new()
var planner := preload("res://ui/journey_planner.gd").new()
var personal := preload("res://ui/personal_rooms.gd").new()
## One row per environment, rebuilt when the list changes (photo rooms and glTF rooms come and go).
## The rooms that ship with the app, then the viewer's own (kept rooms, glTF rooms, photo rooms: user data, never
## shipped) under their own heading, as the Objects tab does (the user, 2026-11-05).
var _envs: Container
var _yours_box: VBoxContainer
var _yours: HFlowContainer
var _env_ids: Array[String] = []
## The rooms' categories (a room document's room.category, EnvLibrary.category_of()): a folding group each above the
## other rooms, made from EnvDoc.ROOM_GROUPS. Category -> its group's box, and -> its rows.
var _category_boxes := {}
var _category_rows := {}
## The first two by name (the Television group has controls of its own; tests read these).
var _cinema_box: VBoxContainer
var _cinemas: Container
var _tv_box: VBoxContainer
var _tvs: Container
var _built_in_label: Button
## The showrooms (scripts/env/showrooms.gd), the list's last rows: their own group under the rooms, one row each.
var _showroom_box: VBoxContainer
var _showrooms: HFlowContainer
var _built_in_box: VBoxContainer
## The rooms' groups fold: closed when the app starts, one open at a time (the user, 2026-11-08: "less
## impenetrable"). Title -> {head: Button, body: VBoxContainer, rows: HFlowContainer}; _open_group: the open one's.
## The groups that are not a category (the categories' headings are EnvDoc.ROOM_GROUPS' own keys).
const GROUP_TITLES: Array[String] = ["Built in", "Yours", "Showrooms"] # i18n
var _groups := {}
var _open_group := ""
## Every environment row, the rooms' then the showrooms', in _env_ids' order.
var _env_rows: Array[Button] = []
var gallery: RoomGallery
var _use_picture: Button
## This room's settings: the controls built from the declarations (name -> control), rebuilt when they change.
var _this_room_box: VBoxContainer
## Time travel through television (scripts/env/time_travel.gd), under Television.
var _time_travel: Button
var _time_travel_every: HFlowContainer
## The room's line about itself, under This room (EnvLibrary.description_of()), and who built it (author_of()).
var _about: Label
var _author: Label
var _this_room: VBoxContainer
var _this_room_controls := {}
var _this_room_key := ""
var _seat_box: VBoxContainer
var _seat_plan: Control
var _seat_label: Label
var _point_seat: Button
## An assistant moved the viewer's seat: goes there (faded).
var _seat_moved: Button
## Fine-tune position: which axis the steps move along (0 x, 1 y, 2 z), its button and the offsets' line.
var _nudge_axis := 2
var _nudge_axis_button: Button
var _nudge_label: Label
## Hidden where the room hangs its own screen (main.screen_fixed()).
var _reset_screen: Button
var _reflection_box: VBoxContainer
var _reflection: Button
var _reflection_strength: VBoxContainer
var _bias: Button
var _bias_strength: VBoxContainer
var _react: Button
var _react_strength: VBoxContainer
var _react_note: Label
var _beam: Button
var _time_box: VBoxContainer
var _time_mode: HFlowContainer
var _latitude: VBoxContainer
var _curtains: Button
var _film_light: VBoxContainer
var _normal_speed: Button
var _mute_room: Button
var _curtains_note: Label
var _up_next: Button
var _up_next_seconds: VBoxContainer
var _intermission: Button
var _intermission_minutes: VBoxContainer
var _intermission_note: Label
var _crossfade_music: VBoxContainer
var _crossfade_video: VBoxContainer
var _light: VBoxContainer
var _follow: Button
var _play_level: VBoxContainer
var audience: HFlowContainer
var _audience_note: Label
var _sleep: HFlowContainer
var _sleep_then: HFlowContainer
var _sleep_then_help: Label
var _sleep_status: Label


func _init() -> void:
	name = "Room"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	box = W.vbox()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)


func bind(p_app: Node) -> void:
	app = p_app
	box.add_child(W.section("Environment"))
	for category: String in EnvDoc.ROOM_GROUPS:
		var title := str(EnvDoc.ROOM_GROUPS[category])
		_category_boxes[category] = _group(title)
		_category_rows[category] = _groups[title]["rows"]
	_cinema_box = _category_boxes["cinema"]
	_cinemas = _category_rows["cinema"]
	_tv_box = _category_boxes["tv"]
	_tvs = _category_rows["tv"]
	# What a category has of its own goes in its group's body, under its rows: the Television group's time travel,
	# the Journeys group's line about what a journey is.
	(_groups[EnvDoc.ROOM_GROUPS["journey"]]["body"] as VBoxContainer).add_child(W.help(
			"A journey is as long as the film: it leaves when the film starts and arrives with the credits. "
			+ "Pause, and it waits."))
	(_groups[EnvDoc.ROOM_GROUPS["drive"]]["body"] as VBoxContainer).add_child(W.help(
			"Real-world roads built from open geographic data: pick where to join and which way to head, and "
			+ "cruise through authentic terrain, landmarks, signage and weather."))
	(_groups[EnvDoc.ROOM_GROUPS["train"]]["body"] as VBoxContainer).add_child(W.help(
			"Real railway lines built from open geographic data, from a window seat: tunnels, viaducts, "
			+ "cuttings and the stations on the way, where the train stops."))
	(_groups[EnvDoc.ROOM_GROUPS["world"]]["body"] as VBoxContainer).add_child(W.help(
			"Impossible sanctuaries to watch a film: crystal caverns, orbital rings, cloud temples, "
			+ "floating aerostats, sunken ruins and miniature worlds."))
	(_groups[EnvDoc.ROOM_GROUPS["retreat"]]["body"] as VBoxContainer).add_child(W.help(
			"Warm, intimate hideaways sheltered from the weather: snowed-in cabins, stormy lighthouses, "
			+ "rainy treehouses, quiet gardens, glasshouses and late-night bookshops."))
	var tv_body: VBoxContainer = _groups[EnvDoc.ROOM_GROUPS["tv"]]["body"]
	_time_travel = W.toggle("Time travel", _on_time_travel)
	tv_body.add_child(W.hbox([_time_travel]))
	_time_travel_every = W.choices(["Over the film", "Every 5 minutes", "Every 10 minutes", "Every 15 minutes"],
			_on_time_travel_every)
	tv_body.add_child(_time_travel_every)
	tv_body.add_child(W.help("One film, and the room moves forward through the history of television, "
			+ "an era at a time while it plays."))
	app.features.time_travel.changed.connect(func(_on: bool) -> void: _sync_time_travel())
	_built_in_box = _group("Built in")
	_built_in_label = _groups["Built in"]["head"]
	_envs = _groups["Built in"]["rows"]
	_yours_box = _group("Yours")
	_yours = _groups["Yours"]["rows"]
	_use_picture = W.button("Use this picture as the room", _use_picture_as_room)
	box.add_child(W.hbox([_use_picture]))
	_showroom_box = _group("Showrooms")
	_showrooms = _groups["Showrooms"]["rows"]
	_showrooms.add_theme_constant_override("separation", 0)

	box.add_child(W.section("Gallery"))
	gallery = RoomGallery.new()
	gallery.bind(self)
	box.add_child(gallery.filters)
	box.add_child(gallery)
	box.add_child(gallery.preview)

	box.add_child(W.section("Profiles"))
	profiles.bind(self, app.features.profiles)
	box.add_child(profiles)
	box.add_child(W.section("Personal rooms"))
	personal.bind(self, app.features.personal_rooms)
	box.add_child(personal)
	box.add_child(W.section("Journey planner"))
	planner.bind(app.features.journeys)
	box.add_child(planner)
	box.add_child(W.section("Period screenings"))
	screenings.bind(app)
	box.add_child(screenings)

	# This room (docs/environments.md, "Room settings"): built from the room's declarations, the common ones and the
	# room's own; their labels and descriptions are keys (env_doc.gd COMMON_TEXTS, the documents' settings).
	_this_room_box = W.vbox()
	box.add_child(_this_room_box)
	# Current: the room in use: its line, its settings, its seats on a plan and the placement (the user, 2026-11-08).
	_this_room_box.add_child(W.section("Current"))
	_about = W.help("")
	_this_room_box.add_child(_about)
	_author = W.help("")
	W.content(_author)
	_this_room_box.add_child(_author)
	_this_room = W.vbox()
	_this_room_box.add_child(_this_room)
	var defaults := W.button("Back to defaults", func() -> void:
		app.features.room_settings.reset()
		_sync_this_room())
	_this_room_box.add_child(W.flow([defaults]))
	var edits = app.ui.ui.edits
	var rs: Node = app.features.room_settings
	edits.watch(defaults, rs.values, func(values: Dictionary) -> void:
		for key in values:
			rs.set_value(key, values[key]), "Back to defaults")
	app.features.room_settings.changed.connect(_sync_this_room)

	# Seats (#19), under Current: the room's plan from above (ui/seat_plan.gd), pointing at a seat sits there.
	_seat_box = W.vbox()
	box.add_child(_seat_box)
	var seat: Node = app.features.seat
	_seat_plan = SeatPlan.new()
	_seat_plan.app = app
	_seat_box.add_child(_seat_plan)
	_seat_label = W.label("", &"MutedLabel")
	W.content(_seat_label)
	# Wraps: a seat's name and a longer language fit the card.
	_seat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_seat_box.add_child(_seat_label)
	# In the headset: the laser picks one in the room (the layer's seat picking).
	_point_seat = W.button("Pick a seat", func() -> void: app.ui.start_seat_pick())
	_seat_moved = W.button("", func() -> void: seat.go_to_seat(int(seat.seat)))
	_seat_moved.visible = false
	W.content(_seat_moved)
	_seat_box.add_child(W.flow([W.button("Default seat", func() -> void: seat.go_to_seat(-1)), _point_seat,
			_seat_moved]))
	# Fine-tune position, under the seats: the viewer's own offset from the seat, an axis at a time (the user,
	# 2026-11-27: a seat that is nearly right).
	box.add_child(W.section("Fine-tune position"))
	_nudge_label = W.label("", &"MutedLabel")
	W.content(_nudge_label)
	_nudge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_nudge_label)
	_nudge_axis_button = W.button("", func() -> void:
		_nudge_axis = (_nudge_axis + 1) % 3
		_sync_room_parts())
	W.content(_nudge_axis_button)
	var nudges := [
			W.button("Less", func() -> void: seat.nudge_by(_nudge_axis, -_nudge_sign() * float(seat.NUDGE_STEP))),
			W.button("More", func() -> void: seat.nudge_by(_nudge_axis, _nudge_sign() * float(seat.NUDGE_STEP))),
			W.button("Zero", func() -> void: seat.set_nudge(Vector3.ZERO))]
	for button in nudges:
		edits.watch_field(button, seat, "nudge", seat.set_nudge, "Fine-tune position")
	box.add_child(W.flow([_nudge_axis_button] + nudges))
	box.add_child(W.help("Moves you in the room 2 cm a press: forward and back, left and right, up and down. Kept per room."))
	seat.changed.connect(func(_s: int) -> void: _sync_room_parts())

	# Placement, under Current: "Reset room" replaces "Recentre", which recentred the view and turned the screen to the
	# gaze in the same frame, before the recentre had moved the camera: the screen swung away from the room, into a
	# wall (headset, 2026-10-31).
	_reset_screen = W.button("Reset screen", func() -> void: app.reset_screen())
	edits.watch_screen(_reset_screen, "Reset screen")
	box.add_child(W.flow([W.button("Reset room", func() -> void: app.reset_room()), _reset_screen]))
	box.add_child(W.help("Reset room: back to the room's own seat, facing the screen, view recentred."))

	# Floor reflection (#62): rooms with a floor for it.
	_reflection_box = W.vbox()
	box.add_child(_reflection_box)
	var reflection: Node = app.features.reflection
	_reflection = W.toggle("Floor reflection", func(on: bool) -> void: reflection.set_enabled(on))
	_reflection_box.add_child(W.hbox([_reflection]))
	_reflection_strength = W.slider_row("Reflection", 0.0, 0.6, 0.05,
			func(v: float) -> String: return "%d %%" % roundi(v * 100.0), func(v: float) -> void: reflection.set_strength(v))
	_reflection_box.add_child(_reflection_strength)
	reflection.changed.connect(_sync_room_parts)

	# The room's effects.
	box.add_child(W.section("Effects"))
	var bias: Node = app.features.bias
	_bias = W.toggle("Bias light", func(on: bool) -> void:
		bias.set_enabled(on)
		_sync_room_parts())
	var react: Node = app.features.react
	_react = W.toggle("React to the film", func(on: bool) -> void:
		react.set_enabled(on)
		_sync_room_parts())
	var projector: Node = app.features.projector
	_beam = W.toggle("Projector beam", func(on: bool) -> void:
		projector.set_beam(on)
		_sync_room_parts())
	box.add_child(W.flow([_bias, _react, _beam]))
	_bias_strength = W.slider_row("Bias light", 0.0, 1.0, 0.05,
			func(v: float) -> String: return "%d %%" % roundi(v * 100.0), func(v: float) -> void: bias.set_strength(v))
	box.add_child(_bias_strength)
	_react_strength = W.slider_row("Reaction", 0.0, 1.0, 0.05,
			func(v: float) -> String: return "%d %%" % roundi(v * 100.0), func(v: float) -> void: react.set_strength(v))
	box.add_child(_react_strength)
	_react_note = W.label("", &"MutedLabel")
	W.content(_react_note)
	_react_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_react_note)
	bias.changed.connect(_sync_room_parts)
	projector.changed.connect(_sync_room_parts)

	# Time of day (#84): outdoor rooms only.
	_time_box = W.vbox()
	box.add_child(_time_box)
	var time_of_day: Node = app.features.time_of_day
	_time_box.add_child(W.label("Time of day"))
	_time_mode = W.choices(["Night", "Now", "Dusk", "Day"], func(i: int) -> void:
		time_of_day.set_mode(time_of_day.MODES[i])
		_sync_room_parts())
	_time_box.add_child(_time_mode)
	_latitude = W.slider_row("Latitude", -90.0, 90.0, 1.0, func(v: float) -> String: return "%+d°" % roundi(v),
			func(v: float) -> void: time_of_day.set_latitude(v))
	_time_box.add_child(_latitude)
	_light = W.slider_row("Room light", 0.0, 2.0, 0.05, func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
			func(v: float) -> void: app.set_room_light(v))
	box.add_child(_light)
	var follow: Node = app.features.light_follow
	_follow = W.toggle("Dim while playing", func(on: bool) -> void: follow.set_enabled(on))
	box.add_child(W.hbox([_follow]))
	_play_level = W.slider_row("Dimmed to", 0.0, 1.0, 0.05, func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
			func(v: float) -> void: follow.set_play_level(v))
	box.add_child(_play_level)
	edits.watch_field(_light, app, "room_light", app.set_room_light)
	edits.watch_field(_follow, follow, "enabled", follow.set_enabled)
	edits.watch_field(_play_level, follow, "play_level", follow.set_play_level)
	edits.watch_field(_reflection, reflection, "enabled", reflection.set_enabled)
	edits.watch_field(_reflection_strength, reflection, "strength", reflection.set_strength)
	edits.watch_field(_bias, bias, "enabled", bias.set_enabled)
	edits.watch_field(_bias_strength, bias, "strength", bias.set_strength)
	edits.watch_field(_react, react, "enabled", react.set_enabled)
	edits.watch_field(_react_strength, react, "strength", react.set_strength)
	edits.watch_field(_beam, projector, "beam", projector.set_beam)
	edits.watch_field(_time_mode, time_of_day, "mode", time_of_day.set_mode, "Time of day")
	edits.watch_field(_latitude, time_of_day, "latitude", time_of_day.set_latitude)

	box.add_child(W.section("The showing"))
	box.add_child(W.label("Owl audience"))
	audience = W.choices(["Off", "Cinema", "Concert"], app.features.audience.select)
	box.add_child(audience)
	_audience_note = W.label("Choose an auditorium such as Cinema to see the owls.", &"MutedLabel")
	_audience_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_audience_note)
	box.add_child(W.help("Local only. Cinema is quiet. Concert adds swaying. The owls leave during credits."))
	var cinema: Node = app.ui.cinema
	box.add_child(W.label("Cinema mode"))
	_film_light = W.slider_row("Cinema light", 0.0, 1.0, 0.05,
			func(v: float) -> String: return "%d %%" % roundi(v * 100.0), cinema.set_light)
	_normal_speed = W.toggle("Play at normal speed", cinema.set_normal_speed)
	_mute_room = W.toggle("Mute room sounds", cinema.set_mute_room)
	box.add_child(_film_light)
	box.add_child(W.flow([_normal_speed, _mute_room]))
	box.add_child(W.help("In Quick, press Cinema mode to start. Press it again to leave early."))
	edits.watch_field(_film_light, cinema, "light", cinema.set_light)
	edits.watch_field(_normal_speed, cinema, "normal_speed", cinema.set_normal_speed)
	edits.watch_field(_mute_room, cinema, "mute_room", cinema.set_mute_room)
	var preshow: Node = app.features.preshow
	_curtains = W.toggle("Curtains", func(on: bool) -> void: preshow.set_enabled(on))
	var up_next: Node = app.features.up_next
	_up_next = W.toggle("Up next countdown", func(on: bool) -> void: up_next.set_enabled(on))
	var intermission: Node = app.features.intermission
	_intermission = W.toggle("Intermission", func(on: bool) -> void: intermission.set_enabled(on))
	box.add_child(W.flow([_curtains, _up_next, _intermission]))
	_curtains_note = W.label("", &"MutedLabel")
	W.content(_curtains_note)
	_curtains_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_curtains_note)
	_up_next_seconds = W.slider_row("Up next in", 3.0, 30.0, 1.0,
			func(v: float) -> String: return tr("%d s") % roundi(v), func(v: float) -> void: up_next.set_seconds(v))
	box.add_child(_up_next_seconds)
	_intermission_minutes = W.slider_row("Intermission", 1.0, 20.0, 1.0,
			func(v: float) -> String: return tr("%d min") % roundi(v),
			func(v: float) -> void: intermission.set_minutes(v))
	box.add_child(_intermission_minutes)
	_intermission_note = W.label("", &"MutedLabel")
	W.content(_intermission_note)
	_intermission_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_intermission_note)
	# Crossfade into the next file (#94): 0 is a plain cut (the default).
	var crossfade: Node = app.features.crossfade
	var fade_text := func(v: float) -> String: return tr("off") if v <= 0.0 else tr("%d s") % roundi(v)
	_crossfade_music = W.slider_row("Crossfade music", 0.0, 12.0, 1.0, fade_text,
			func(v: float) -> void: crossfade.set_music_seconds(v))
	box.add_child(_crossfade_music)
	_crossfade_video = W.slider_row("Crossfade films", 0.0, 10.0, 1.0, fade_text,
			func(v: float) -> void: crossfade.set_video_seconds(v))
	box.add_child(_crossfade_video)

	box.add_child(W.section("Sleep timer"))
	var sleep: Node = app.features.sleep
	_sleep = W.choices(SLEEP_WORDS, func(i: int) -> void:
		match i:
			0:
				sleep.cancel()
			5:
				sleep.start_end_of_file()
			_:
				sleep.start(float(sleep.CHOICES[i - 1]))
		_sync_sleep())
	box.add_child(_sleep)
	_sleep_status = W.label("", &"MutedLabel")
	W.content(_sleep_status)
	box.add_child(_sleep_status)
	box.add_child(W.label("Then"))
	_sleep_then = W.choices(SLEEP_THENS, func(i: int) -> void:
		sleep.set_then(str(sleep.THENS[i]))
		_sync_sleep())
	box.add_child(_sleep_then)
	_sleep_then_help = W.help("")
	W.content(_sleep_then_help)
	box.add_child(_sleep_then_help)
	sleep.changed.connect(func(_a: bool, _r: float) -> void: _sync_sleep())
	app.environment_changed.connect(func(_id: String, _l: float) -> void: sync())
	sync()


func sync() -> void:
	_sync_envs()
	profiles.sync()
	_sync_this_room()
	_sync_room_parts()
	_sync_showing()
	W.set_slider(_light, app.room_light)
	var follow: Node = app.features.light_follow
	W.set_on(_follow, follow.enabled)
	W.set_slider(_play_level, follow.play_level)
	_play_level.visible = follow.enabled
	_sync_sleep()
	_sync_time_travel()


func _sync_sleep() -> void:
	var sleep: Node = app.features.sleep
	var choice := 0
	if sleep.active:
		if sleep.end_of_file:
			choice = 5
		else:
			var minutes := int(app.settings.get_value("sleep", "last_minutes", 0))
			choice = maxi(1, (sleep.CHOICES as Array).find(minutes) + 1)
	W.set_choice(_sleep, choice)
	_sleep_status.text = sleep.status_text(true) if sleep.active else ""
	W.set_choice(_sleep_then, (sleep.THENS as Array).find(sleep.then))
	_sleep_then_help.text = sleep.then_text()


## A few times a second while the tab shows: the countdowns.
func tick() -> void:
	var sleep: Node = app.features.sleep
	if sleep.active:
		_sleep_status.text = sleep.status_text(true)
	_sync_showing()


func _on_time_travel(on: bool) -> void:
	var tt: Node = app.features.time_travel
	if on:
		tt.start(int(tt.minutes))
	else:
		tt.stop()
	_sync_time_travel()


func _on_time_travel_every(i: int) -> void:
	var tt: Node = app.features.time_travel
	var m: int = tt.CHOICES[i]
	if tt.active:
		tt.start(m)
	else:
		tt.minutes = m
		app.settings.set_value("time_travel", "minutes", m)
	_sync_time_travel()


func _sync_time_travel() -> void:
	var tt: Node = app.features.time_travel
	W.set_on(_time_travel, bool(tt.active))
	W.set_choice(_time_travel_every, (tt.CHOICES as Array).find(int(tt.minutes)))


## The environment rows: rebuilt when the list changed (a photo room or a glTF room added), else only the mark moves.
## The viewer's own rooms go under Yours, the showrooms in their own group (Showrooms), a room with a category under
## its category's heading (EnvLibrary.category_of(): Cinemas, Television, Journeys); one mark for all.
## Current shows the builder's credit.
func _sync_envs() -> void:
	var list: Array = app.get_environment_list()
	var ids: Array[String] = []
	for e: Array in list:
		ids.append(str(e[0]))
	if ids != _env_ids:
		_env_ids = ids
		_env_rows.clear()
		for holder: Container in _category_rows.values() + [_envs, _yours, _showrooms]:
			for c in holder.get_children():
				holder.remove_child(c)
				c.queue_free()
		var group := ButtonGroup.new()
		for e: Array in list:
			var id := str(e[0])
			var b := W.button(str(e[1]), func() -> void: app.ui.ui.edits.choose_room(id))
			b.toggle_mode = true
			b.button_group = group
			# A room that ships translates its name (a key); the viewer's own is content, a photo room's word aside.
			if is_yours(id):
				W.content(b)
				if id.begins_with(EnvLibrary.SKY_PREFIX):
					b.text = tr("%s (photo)") % id.trim_prefix(EnvLibrary.SKY_PREFIX).get_basename()
					b.set_meta("photo", id.trim_prefix(EnvLibrary.SKY_PREFIX).get_basename())
			var holder: Container = _showrooms if Showrooms.is_showroom(id) else (_yours if is_yours(id) else _envs)
			if holder == _envs:
				holder = _category_rows.get(EnvLibrary.category_of(id), _envs)
			holder.add_child(b)
			_env_rows.append(b)
		_yours_box.visible = _yours.get_child_count() > 0
		_showroom_box.visible = _showrooms.get_child_count() > 0
		# A category with no room yet shows no heading.
		for category: String in _category_boxes:
			(_category_boxes[category] as Control).visible = (_category_rows[category] as Node).get_child_count() > 0
		_built_in_box.visible = _envs.get_child_count() > 0
	for i in _env_rows.size():
		_env_rows[i].set_pressed_no_signal(_env_ids[i] == str(app.env_id))
		if _env_rows[i].has_meta("photo"):
			_env_rows[i].text = tr("%s (photo)") % _env_rows[i].get_meta("photo")
	_use_picture.visible = bool(app.features.slideshow.is_picture()) and not str(app.current_path).begins_with("smb://")
	gallery.set_rooms(_env_ids, _env_rows)
	_sync_groups()


static func room_buttons(rows: Node) -> Array[Button]:
	var out: Array[Button] = []
	for c in rows.get_children():
		if c is Button:
			out.append(c)
	return out


## A folding group of rooms under the box: its heading (a button with a chevron) and its body (the rows, then what
## the caller adds), closed until opened.
func _group(title: String) -> VBoxContainer:
	var outer := W.vbox()
	box.add_child(outer)
	var head := W.button("", func() -> void: open_group("" if _open_group == title else title))
	W.content(head)
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.set_meta("group", title)
	head.set_meta("label", title)
	outer.add_child(head)
	var body := W.vbox()
	body.visible = false
	outer.add_child(body)
	var rows: Container = W.flow()
	body.add_child(rows)
	_groups[title] = {"head": head, "body": body, "rows": rows}
	return outer


## Opens one group of rooms and closes the rest ("": all closed).
func open_group(title: String) -> void:
	_open_group = title if _groups.has(title) else ""
	_sync_groups()


## The groups' headings and bodies: the open one's body shown; a closed heading names the room in use when it is in
## that group ("Television · TV 1953"), so the list says where the viewer is with every group closed.
func _sync_groups() -> void:
	var px := roundi(PaneStyle.constant(&"button_height") * 0.5)
	for title: String in _groups:
		var g: Dictionary = _groups[title]
		var open := title == _open_group
		(g["body"] as Control).visible = open
		var head: Button = g["head"]
		var here := ""
		if not open:
			for row: Button in room_buttons(g["rows"]):
				if row.button_pressed:
					here = row.atr(row.text)
		head.text = tr(title) + ("  ·  " + here if here != "" else "")
		head.icon = Icons.texture("chevron-open" if open else "chevron-closed", px, PaneStyle.color(&"text"))


## "This room": a toggle for a bool, a slider for a range, a row of choices for a choice, each with its description
## under it; rebuilt when the room's declarations change, else only the values move.
func _sync_this_room() -> void:
	var rs: Node = app.features.room_settings
	var decls: Array = rs.declarations()
	var key := str(app.env_id) + ":" + ",".join(decls.map(func(d: Dictionary) -> String: return str(d["name"])))
	if key != _this_room_key:
		_this_room_key = key
		_this_room_controls.clear()
		for c in _this_room.get_children():
			_this_room.remove_child(c)
			c.queue_free()
		for d: Dictionary in decls:
			_this_room.add_child(_setting_control(d))
			_this_room.add_child(W.help(str(d["description"])))
	for d: Dictionary in decls:
		var c: Control = _this_room_controls.get(d["name"])
		var v: Variant = rs.value(str(d["name"]))
		match str(d["type"]):
			"bool":
				W.set_on(c as Button, bool(v))
			"range":
				W.set_slider(c, float(v))
			"choice":
				W.set_choice(c.get_meta("choices") as Container, (d["choices"] as Array).find(v))
	var about := EnvLibrary.description_of(str(app.env_id))
	_about.text = tr(about) if about != "" else ""
	_about.visible = about != ""
	# Every room that ships has a builder (EnvLibrary.builder_of()); the viewer's own rooms name none.
	var author := "" if is_yours(str(app.env_id)) else EnvLibrary.builder_of(str(app.env_id))
	_author.text = tr("Built by %s") % author if author != "" else ""
	_author.visible = author != ""
	_this_room_box.visible = not decls.is_empty() or about != "" or author != ""


func _setting_control(d: Dictionary) -> Control:
	var rs: Node = app.features.room_settings
	var n := str(d["name"])
	var c: Control
	match str(d["type"]):
		"bool":
			var t := W.toggle(str(d["label"]), func(on: bool) -> void: rs.set_value(n, on))
			_this_room_controls[n] = t
			c = W.hbox([t])
		"range":
			var RoomSettings: GDScript = rs.get_script()
			c = W.slider_row(str(d["label"]), float(d["min"]), float(d["max"]), float(d.get("step", 0.05)),
					func(v: float) -> String: return RoomSettings.format(d, v), func(v: float) -> void: rs.set_value(n, v))
			_this_room_controls[n] = c
		_:
			c = W.vbox()
			c.add_child(W.label(str(d["label"])))
			var choices: Array = d["choices"]
			var row := W.choices(d["labels"], func(i: int) -> void: rs.set_value(n, choices[i]))
			c.add_child(row)
			c.set_meta("choices", row)
			_this_room_controls[n] = c
	# Search includes the labels of the current room's options, e.g. Rain under Weather.
	var target: Control = _this_room_controls[n]
	target.set_meta("setting", str(d["label"]))
	target.set_meta("room_setting", n)
	target.set_meta("terms", d.get("labels", []))
	app.ui.ui.edits.watch(target.get_meta("choices", target), rs.value.bind(n),
			func(v: Variant) -> void: rs.set_value(n, v), str(d["label"]))
	return c


## A room of the viewer's own: a kept room, a glTF room or a photo room (user data), not one that ships.
static func is_yours(id: String) -> bool:
	return id.begins_with(Recipes.PREFIX) or id.begins_with(EnvLibrary.SKY_PREFIX) or id.begins_with(EnvLibrary.ROOM_PREFIX)


## A photo room from the picture on show (#18): copied into the photo rooms and shown at once.
func _use_picture_as_room() -> void:
	var id := EnvLibrary.add_skybox(app.current_path)
	if id == "":
		app.ui.notify(tr("This picture can't be a room (only local pictures)."))
		return
	app.ui.ui.edits.choose_room(id)
	sync()


## Seats, the floor reflection and the effects: only what this room has.
func _sync_room_parts() -> void:
	var seat: Node = app.features.seat
	var seats: Array = seat.seats()
	_seat_box.visible = not seats.is_empty()
	_reset_screen.visible = not app.screen_fixed()
	if _seat_box.visible:
		_seat_plan.refresh()
	_point_seat.visible = bool(app.use_xr)
	var names: Array = seat.names()
	var at := int(seat.seat)
	var n := seats.size()
	if at >= 0 and at < names.size():
		_seat_label.text = (tr("%s (moved) (%d of %d)") if seat.moved else tr("%s (%d of %d)")) \
				% [seat_name(names, at), at + 1, n]
	elif seat.moved:
		_seat_label.text = tr_n("Where %s was (%d seat)", "Where %s was (%d seats)", n) % [seat.moved_name, n]
	else:
		_seat_label.text = tr_n("The room's own spot (%d seat)", "The room's own spot (%d seats)", n) % n
	_seat_moved.visible = bool(seat.moved) and at >= 0
	var nudge: Vector3 = seat.nudge
	_nudge_axis_button.text = tr(NUDGE_AXES[_nudge_axis])
	# Forward is -z: shown as a positive number.
	_nudge_label.text = tr("Forward %+d cm, right %+d cm, up %+d cm") % [roundi(-nudge.z * 100.0),
			roundi(nudge.x * 100.0), roundi(nudge.y * 100.0)]
	_seat_moved.text = tr("Go to %s") % seat_name(names, at) if at >= 0 and at < names.size() else ""
	var reflection: Node = app.features.reflection
	_reflection_box.visible = bool(reflection.available())
	W.set_on(_reflection, bool(reflection.enabled))
	W.set_slider(_reflection_strength, float(reflection.strength))
	_reflection_strength.visible = bool(reflection.enabled)
	var f: Node = app.features
	W.set_on(_bias, bool(f.bias.enabled))
	W.set_slider(_bias_strength, float(f.bias.strength))
	_bias_strength.visible = bool(f.bias.enabled)
	W.set_on(_react, bool(f.react.enabled))
	W.set_slider(_react_strength, float(f.react.strength))
	_react_strength.visible = bool(f.react.enabled)
	_react_note.text = tr("Flashes only in rooms that react, such as the drive-in; the room pulses with the bass.") \
			if bool(f.react.enabled) and not bool(f.react.room_opts_in()) else ""
	_react_note.visible = _react_note.text != ""
	W.set_on(_beam, bool(f.projector.beam))
	_time_box.visible = app.env != null and app.env.has_method("set_time_of_day")
	W.set_choice(_time_mode, (f.time_of_day.MODES as Array).find(str(f.time_of_day.mode)))
	W.set_slider(_latitude, float(f.time_of_day.latitude))
	_latitude.visible = str(f.time_of_day.mode) == "clock"


## More is right, up and forward (forward is -z).
func _nudge_sign() -> float:
	return -1.0 if _nudge_axis == 2 else 1.0


## A seat's name for the row: one the room gave (content, an assistant's word), or "Seat 2" in the menus' language
## (seat_choice.gd names() keeps the English, as the settings and an assistant read it).
func seat_name(names: Array, i: int) -> String:
	var given := str(names[i])
	return tr("Seat %d") % (i + 1) if given == "Seat %d" % (i + 1) else given


## Curtains, up next and intermission (cheap: also each tick while the tab shows, for the countdowns).
func _sync_showing() -> void:
	var f: Node = app.features
	W.set_choice(audience, f.audience.mode)
	_audience_note.visible = not f.audience.available()
	W.set_slider(_film_light, app.ui.cinema.light)
	W.set_on(_normal_speed, app.ui.cinema.normal_speed)
	W.set_on(_mute_room, app.ui.cinema.mute_room)
	W.set_on(_curtains, bool(f.preshow.enabled))
	_curtains_note.text = "" if f.preshow.available() \
			else tr("Curtains: in the cinema and the home theatre, flat screen.")
	_curtains_note.visible = _curtains_note.text != ""
	W.set_on(_up_next, bool(f.up_next.enabled))
	_up_next_seconds.visible = bool(f.up_next.enabled)
	W.set_slider(_up_next_seconds, float(f.up_next.seconds))
	W.set_on(_intermission, bool(f.intermission.enabled))
	_intermission_minutes.visible = bool(f.intermission.enabled)
	W.set_slider(_intermission_minutes, float(f.intermission.minutes))
	var note := ""
	if bool(f.intermission.active):
		note = tr("Intermission: %s left. Play ends it.") % W.short_clock(float(f.intermission.remaining))
	elif bool(f.intermission.enabled):
		var at: float = f.intermission.point()
		note = tr("This film stops at %s.") % W.clock(at) if at >= 0.0 \
				else tr("Films over %d min with chapters stop once, near the middle.") \
				% roundi(float(f.intermission.min_film_minutes))
	_intermission_note.text = note
	_intermission_note.visible = note != ""
	W.set_slider(_crossfade_music, float(f.crossfade.music_seconds))
	W.set_slider(_crossfade_video, float(f.crossfade.video_seconds))
