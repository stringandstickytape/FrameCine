extends SceneTree

## The companion's chat panel (ui/companion_panel.gd, wired in scripts/companion/companion.gd) against the real main
## scene, with the fake provider through the factory (companion_jobs.gd test_factory), a stand-in recorder and speech
## to text; no network. Covers: placed left of the screen at the picture's height and WIDTH_SHARE of its width, and
## again after the screen is moved, resized and curved; items stack in order with their kinds and stay (toast_hide
## removes nothing), the newest marked new; the view stays at the bottom, and stays put when scrolled up (New shows,
## the bottom clears it); Good one and Shush only on the pointed remark, reaching the session; the stick; Hide (and
## what still shows as a toast then), Show the panel, a new programme; the listening line; the toasts display and a
## spherical picture fall back to the toast; text size by angle at 2 m and 15 m; the car's small screen; the status
## and settings commands (a count, never the text).
## godot --headless --xr-mode off --path app --script res://tests/test_companion_panel.gd

const DevCommands := preload("res://scripts/dev/dev_commands.gd")
const CommandHost := preload("res://scripts/dev/command_host.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")
const Fake := preload("res://scripts/companion/companion_provider_fake.gd")
const Transcriber := preload("res://scripts/voice/transcriber.gd")
const ChatPanel := preload("res://ui/companion_panel.gd")
const CompanionToast := preload("res://ui/companion_toast.gd")
const VideoMode := preload("res://scripts/video_mode.gd")

const ROOT := "user://test_companion_panel"
const FIXTURE := "res://tests/fixtures/companion/allotment_s01e01.srt"


class FakeRecorder extends RefCounted:
	var link: Object
	var recording := false

	func begin() -> bool:
		recording = true
		return true

	func end() -> float:
		if not recording:
			return 0.0
		recording = false
		var wav := PackedByteArray()
		wav.resize(44 + 3200)
		link.send_event("voice_clip", {"wav_b64": Marshalls.raw_to_base64(wav)})
		return 1.0


class FakeWhisper extends RefCounted:
	func ready() -> bool:
		return true

	func describe() -> String:
		return "fake"

	func transcribe(id: int, _pcm: PackedByteArray, _final: bool) -> bool:
		Transcriber.emit_done(id, "who grew that marrow", true)
		return true


var _failures := 0
var _checks := 0
var main: Node3D
var comp: Node
var panel: ChatPanel
var pos := 5.0
var video := ""
var fake: Fake


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	CommandHost.ensure(self)
	await _frames(2)
	_remove(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT + "/video")
	Keys.set_root(ROOT + "/")
	comp = main.features.companion
	comp.memory_root = ROOT + "/memory"
	comp.sessions_dir = ROOT + "/sessions"
	comp.ledger_dir = ROOT + "/ledger/"
	comp.position_source = func() -> Array: return [pos, true]
	video = ProjectSettings.globalize_path(ROOT + "/video/The Pargeters - S01E04 - The Shed.mkv")
	var f := FileAccess.open(video, FileAccess.WRITE)
	f.store_string("not a video")
	f.close()
	var s := FileAccess.open(video.get_basename() + ".en.srt", FileAccess.WRITE)
	s.store_buffer(FileAccess.get_file_as_bytes(FIXTURE))
	s.close()
	fake = Fake.new()
	fake.responder = func(req: Dictionary) -> Dictionary:
		var last := str((req["turns"] as Array)[-1]["text"])
		if last.contains("<viewer_said"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"Margery did, by the look of it.\"}"], "first_ms": 0}
		if (req["turns"] as Array).size() == 1:
			return {"lines": ["{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:00:10.0\",\"text\":\"Somebody has "
					+ "been at that marrow.\",\"priority\":2}"], "first_ms": 0, "between_ms": 0, "tail_ms": 0}
		return {"lines": [], "first_ms": 0, "tail_ms": 0}
	Jobs.test_factory = func(job: String) -> Object: return fake if job == "companion" else null

	_check("the panel is the default display", comp.display() == "panel")
	comp.set_enabled(true)
	await _start()
	if comp.session == null or comp.panel == null:
		_check("a session runs with a panel (%s)" % comp.status, false)
	else:
		panel = comp.panel
		await _test_place()
		await _test_items()
		await _test_bottom()
		await _test_pointing()
		await _test_hide()
		await _test_voice()
		await _test_toasts_and_sphere()
		await _test_angle()
		await _test_commands()
		await _test_new_programme()
		await _test_flash()

	Jobs.test_factory = Callable()
	Transcriber.backend = null
	comp.set_enabled(false)
	Keys.set_root("user://")
	_remove(ROOT)
	main.queue_free()
	await _frames(2)
	print("test_companion_panel: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _start() -> void:
	pos = 5.0
	preload("res://tests/companion_fixture.gd").adopt(main, video)
	for i in 120:
		await process_frame
		if comp.status == "running":
			break
	await _frames(4)


# --- Where ---------------------------------------------------------------------------------------------------------

## The panel in the screen's frame: its right edge GAP_SHARE of the picture's width left of the picture's left edge,
## its centre at the picture's height, as tall as the picture, WIDTH_SHARE of its width, facing as the screen.
func _placed_right(what: String) -> void:
	var pic: Vector2 = main.screen.get_flat_size()
	var g: Transform3D = main.screen.global_transform
	var inv := Transform3D(g.basis.orthonormalized(), g.origin).affine_inverse()
	var c: Vector3 = inv * panel.global_position
	var share := float(panel.metrics()["width_share"])
	var right := c.x + panel.size_m.x * 0.5
	_check("%s: right edge %.3f m from the picture's left edge (%.3f)" % [what, -pic.x * 0.5 - right,
			pic.x * ChatPanel.GAP_SHARE], absf(right - (-pic.x * 0.5 - pic.x * ChatPanel.GAP_SHARE)) < 1e-3)
	_check("%s: at the picture's height and in its plane (%s)" % [what, c], absf(c.y) < 1e-3 and absf(c.z) < 1e-3)
	_check("%s: as tall as the picture, %.2f of its width (%s, %s)" % [what, share, panel.size_m, pic],
			absf(panel.size_m.y - pic.y) < 1e-3 and absf(panel.size_m.x - pic.x * share) < 1e-3)
	var facing: Vector3 = (inv.basis * panel.global_basis.z).normalized()
	_check("%s: facing as the screen (%s)" % [what, facing], facing.distance_to(Vector3(0, 0, 1)) < 1e-3)
	var vp: Vector2 = Vector2(panel.viewport.size)
	_check("%s: the texture has the panel's shape (%s, %s)" % [what, vp, panel.size_m],
			absf(vp.x / vp.y - panel.size_m.x / panel.size_m.y) < 0.02)


func _test_flash() -> void:
	# A new item flashes the panel gently, and the flash dies away; the viewer's own words do not.
	panel.flash_left = 0.0
	panel.add_item({"id": "f1", "kind": "remark", "text": "A flash.", "seconds": 4.0}, 1.0)
	_check("a new remark starts the flash", panel.flash_left > 0.0)
	await create_timer(ChatPanel.FLASH_SECONDS + 0.4).timeout
	_check("the flash is over within its time", is_zero_approx(panel.flash_left))
	panel.add_item({"id": "", "kind": "transcript", "text": "My own words.", "seconds": 4.0}, 2.0)
	_check("what the viewer said does not flash", is_zero_approx(panel.flash_left))


func _test_place() -> void:
	_check("the screen shows a flat picture", panel.can_show())
	_check("the panel shows while a session runs", panel.is_showing())
	_check("its default share at the room's own screen (%s)" % [panel.metrics()],
			is_equal_approx(float(panel.metrics()["width_share"]), ChatPanel.WIDTH_SHARE))
	_placed_right("placed")
	var before: Vector3 = panel.global_position
	main.set_screen(4.0, 5.0, 0.4, true)
	await _frames(2)
	_check("the screen was resized and moved, and the panel with it (%s)" % [main.screen.get_flat_size()],
			is_equal_approx(main.screen.get_flat_size().x, 4.0) and panel.global_position.distance_to(before) > 0.5)
	_placed_right("after a resize and a move")
	main.screen_yaw = 0.4
	main._place_screen()
	await _frames(2)
	_placed_right("after the screen turned")
	main.screen_yaw = 0.0
	main.set_screen(3.0, 3.0, 0.0, true)
	await _frames(2)
	# A curved screen: along the tangent at the left edge.
	main.screen.set_curve_radius(3.0)
	await _frames(2)
	var pic: Vector2 = main.screen.get_flat_size()
	var phi := pic.x * 0.5 / 3.0
	var g: Transform3D = main.screen.global_transform
	var inv := Transform3D(g.basis.orthonormalized(), g.origin).affine_inverse()
	var edge := Vector3(-3.0 * sin(phi), 0.0, 3.0 * (1.0 - cos(phi)))
	var right: Vector3 = inv * (panel.global_transform * Vector3(panel.size_m.x * 0.5, 0.0, 0.0))
	var facing: Vector3 = (inv.basis * panel.global_basis.z).normalized()
	_check("curved: facing as the curve at its left edge (%s)" % facing,
			facing.distance_to(Vector3(sin(phi), 0.0, cos(phi))) < 1e-3)
	_check("curved: the right edge the gap along the tangent from the picture's edge (%.3f)" % right.distance_to(edge),
			absf(right.distance_to(edge) - pic.x * ChatPanel.GAP_SHARE) < 1e-3
			and (right - edge).normalized().distance_to(Vector3(-cos(phi), 0.0, sin(phi))) < 1e-3)
	main.screen.set_curve_radius(0.0)
	await _frames(2)


# --- What it shows -------------------------------------------------------------------------------------------------

func _test_items() -> void:
	# The fake's remark at 10 s, through the session and its scheduler.
	for t in [6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 11.5, 12.0, 12.5, 13.0]:
		pos = t
		await _frames(3)
		if not panel.newest("remark").is_empty():
			break
	var remark: Dictionary = panel.newest("remark")
	_check("the session's remark is in the panel at its film time (%s, %s)" % [remark.get("text"), remark.get("at")],
			str(remark.get("text", "")).contains("marrow") and float(remark.get("at", 0.0)) >= 10.0)
	_check("no toast in panel mode", comp.toast == null or not comp.toast.is_showing())
	var n: int = panel.items.size()
	comp.session.toast_hide.emit(str(remark.get("id", "")))
	await _frames(2)
	_check("toast_hide removes nothing in the panel", panel.items.size() == n)
	pos = 20.0
	comp._on_toast_show({"id": "t901", "kind": "transcript", "text": "who grew that", "seconds": 4.0})
	comp._sources = {"titles": ["An Invented Guide"], "at": Time.get_ticks_msec()}
	comp._on_toast_show({"id": "t902", "kind": "reply", "text": "Margery, by the look of it.", "seconds": 6.0})
	comp._on_toast_show({"id": "t903", "kind": "lookup_pending", "text": "Looking that up...", "seconds": 4.0})
	comp.notice("A notice")
	await _frames(3)
	var kinds: Array = panel.items.slice(n).map(func(r: Dictionary) -> String: return str(r["kind"]))
	_check("items stack in order with their kinds (%s)" % [kinds],
			kinds == ["transcript", "reply", "lookup_pending", "notice"])
	var reply: Dictionary = panel.items[n + 1]
	_check("the reply carries the lookup's source titles, apart from its text", reply["sources"] == ["An Invented Guide"]
			and not str(reply["text"]).contains("Sources"))
	_check("each item has its film time", is_equal_approx(float(panel.items[n]["at"]), 20.0))
	var tops: Array = panel.items.map(func(r: Dictionary) -> float: return (r["node"] as Control).position.y)
	var ordered := true
	for i in range(1, tops.size()):
		ordered = ordered and tops[i] > tops[i - 1]
	_check("laid out top to bottom, newest at the bottom", ordered)
	_check("the newest is marked new, the one before is not", panel.is_new(str(panel.items[-1]["id"]))
			and not panel.is_new(str(panel.items[-2]["id"])))
	_check("the newest's time in the accent token", (panel.items[-1]["time"] as Label).get_theme_color(&"font_color")
			== preload("res://ui/pane_style.gd").color(&"accent"))
	# Told apart by layout: the viewer's line indented from the left and right-aligned; the reply on a card.
	var you: Control = panel.items[n]["node"]
	_check("the viewer's line is right-aligned, indented, with You by the time",
			(panel.items[n]["time"] as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
			and str((panel.items[n]["time"] as Label).text).begins_with("You") and you.get_child(1) is HBoxContainer
			and (you.get_child(1).get_child(0) as Control).custom_minimum_size.x > 0.0)
	_check("the reply sits on a card", _has_variation(reply["node"], &"CardPanel"))
	_check("the remark is plain, with its buttons hidden", not _has_variation(remark["node"], &"CardPanel")
			and is_zero_approx((remark["row"] as Control).modulate.a))


# --- Scrolling -----------------------------------------------------------------------------------------------------

func _test_bottom() -> void:
	for i in 30:
		comp.notice("Notice number %d, long enough to wrap onto a second line of the narrow panel." % i)
	await _frames(4)
	_check("many items: the view at the bottom", panel.at_bottom() and panel._scroll.scroll_vertical > 0)
	panel.scroll_by(300.0)
	await _frames(2)
	var at: int = panel._scroll.scroll_vertical
	_check("scrolled up: not at the bottom", not panel.at_bottom())
	comp.notice("A newer notice")
	await _frames(4)
	_check("a new item while scrolled up: the view stays put (%d, %d)" % [at, panel._scroll.scroll_vertical],
			panel._scroll.scroll_vertical == at and not panel.at_bottom())
	_check("and New shows", panel.unseen and panel.header_point("bottom") != null)
	panel.click(panel.header_point("bottom"))
	await _frames(3)
	_check("New: to the bottom, New gone", panel.at_bottom() and not panel.unseen and panel.header_point("bottom") == null)
	panel.scroll_by(200.0)
	await _frames(1)
	panel.scroll_by(-100000.0)
	await _frames(2)
	_check("scrolling to the bottom follows again", panel.at_bottom() and panel._follow)


# --- The laser -----------------------------------------------------------------------------------------------------

func _test_pointing() -> void:
	# The remark into view: scrolled up until it is.
	var remark: Dictionary = panel.newest("remark")
	var id := str(remark["id"])
	for i in 200:
		var r: Rect2 = (remark["node"] as Control).get_global_rect()
		if panel._scroll.get_global_rect().encloses(r):
			break
		panel.scroll_by(40.0)
		await _frames(1)
	var p: Variant = panel.item_point(id)
	var eye: Vector3 = main.camera.global_position
	var hit: Dictionary = comp.toast_hit(eye, ((p as Vector3) - eye).normalized())
	_check("the laser meets the panel at the item", not hit.is_empty() and (hit["point"] as Vector3).distance_to(p) < 1e-3)
	comp.toast_hover(hit.get("point"))
	await _frames(1)
	_check("pointed: its Good one and Shush show", is_equal_approx((remark["row"] as Control).modulate.a, 1.0))
	var other: Dictionary = {}
	for r: Dictionary in panel.items:
		if r.has("row") and str(r["id"]) != id:
			other = r
	_check("only on the pointed remark", other.is_empty() or is_zero_approx((other["row"] as Control).modulate.a))
	var y_before: float = (remark["node"] as Control).position.y
	var bp: Variant = panel.button_point(id, "good")
	comp.toast_hover(bp)
	var action: String = comp.toast_click(bp)
	await _frames(2)
	_check("Good one through the trigger (%s)" % action, action == "good" and _log_has("feedback", "good"))
	_check("showing the buttons moved nothing", is_equal_approx((remark["node"] as Control).position.y, y_before))
	action = comp.toast_click(panel.button_point(id, "shush"))
	await _frames(2)
	_check("Shush through the trigger", action == "shush" and _log_has("feedback", "shush"))
	_check("the remark stays after Shush", not panel.newest("remark").is_empty())
	comp.toast_hover(null)
	await _frames(1)
	_check("the laser gone: the buttons hide", is_zero_approx((remark["row"] as Control).modulate.a))
	_check("the text itself is no button", comp.toast_click(panel._world((remark["time"] as Label).get_global_rect()
			.get_center())) == "")
	# The stick, while the laser is on it.
	var at: int = panel._scroll.scroll_vertical
	_check("the stick is taken on the panel", comp.panel_scroll(hit["point"], 1.0, 0.1))
	await _frames(1)
	_check("stick up scrolls up (%d -> %d)" % [at, panel._scroll.scroll_vertical],
			panel._scroll.scroll_vertical < at or at == 0)
	_check("the stick off the panel is not taken", not comp.panel_scroll(eye + Vector3(0, 0, -50), 1.0, 0.1))
	panel.scroll_by(-100000.0)
	await _frames(2)


func _test_hide() -> void:
	var hp: Variant = panel.header_point("hide")
	_check("Hide in the header", hp != null and comp.toast_click(hp) == "hide")
	await create_timer(0.4).timeout
	_check("hidden: the panel goes", comp.panel_hidden and not panel.is_showing() and not panel.visible
			and comp.display_in_use() == "hidden")
	var n: int = panel.items.size()
	comp._on_toast_show({"id": "t950", "kind": "remark", "text": "A quiet remark.", "seconds": 5.0, "at": 30.0})
	await _frames(2)
	_check("hidden: a remark is kept, not toasted", panel.items.size() == n + 1
			and (comp.toast == null or not comp.toast.is_showing()))
	comp._on_toast_show({"id": "t951", "kind": "reply", "text": "You asked, so here it is.", "seconds": 5.0})
	await _frames(2)
	_check("hidden: a reply shows as a toast", comp.toast != null and comp.toast.is_showing()
			and str(comp.toast.current.get("id", "")) == "t951")
	comp.toast.press("dismiss")
	var row: Node = main.ui.ui.system.companion_row if main.ui != null else null
	if row != null:
		row.refresh()
		_check("the settings offer Show the panel", row._show_panel.visible)
		row._show_panel.pressed.emit()
		await _frames(3)
		_check("Show the panel: back", not comp.panel_hidden and panel.is_showing())
		row.refresh()
		_check("and the button goes", not row._show_panel.visible)
	else:
		_check("the System tab has the companion section", false)


func _test_voice() -> void:
	var rec := FakeRecorder.new()
	rec.link = comp
	comp.recorder = rec
	Transcriber.backend = FakeWhisper.new()
	var ui: Node = main.ui
	main.player.play()
	await _frames(1)
	var n: int = panel.items.size()
	ui.on_bumper(ui.pointer_hand, true)
	await create_timer(0.45).timeout
	_check("held: the listening line at the bottom", panel._listening.visible
			and panel._listening.get_index() == panel._list.get_child_count() - 1)
	ui.on_bumper(ui.pointer_hand, false)
	for i in 20:
		await process_frame
		if panel.items.size() > n:
			break
	_check("released: what was heard replaces it (%s)" % [panel.items.slice(n).map(func(r: Dictionary) -> String:
			return str(r["kind"]))], not panel._listening.visible and panel.items.size() > n
			and str(panel.items[n]["kind"]) == "transcript" and str(panel.items[n]["text"]).contains("marrow"))
	ui.on_bumper(ui.pointer_hand, true)
	ui.on_bumper(ui.pointer_hand, false)
	await _frames(2)
	_check("a tap shows no listening line", not panel._listening.visible)


func _test_toasts_and_sphere() -> void:
	comp.set_setting("display", "toasts")
	await create_timer(0.4).timeout
	_check("toasts: the panel goes", not panel.is_showing() and comp.display_in_use() == "toasts")
	comp._on_toast_show({"id": "t960", "kind": "remark", "text": "On a toast, as before.", "seconds": 5.0, "at": 40.0})
	await _frames(2)
	_check("toasts: a remark on the toast, with its buttons", comp.toast.is_showing()
			and str(comp.toast.current.get("id", "")) == "t960" and comp.toast.button_point("good") != null)
	comp.toast.press("dismiss")
	comp.set_setting("display", "panel")
	await _frames(3)
	_check("panel again", panel.is_showing() and comp.display_in_use() == "panel")
	var flat: VideoMode = main.mode.copy()
	main.set_video_mode(VideoMode.make(VideoMode.Proj.EQUIRECT_360, VideoMode.Layout.MONO), false)
	await create_timer(0.4).timeout
	_check("all around: no edge, no panel", not panel.can_show() and not panel.visible
			and comp.display_in_use() == "toasts")
	var n: int = panel.items.size()
	comp._on_toast_show({"id": "t961", "kind": "remark", "text": "Round and round.", "seconds": 5.0, "at": 41.0})
	await _frames(2)
	_check("all around: the toast stands in, and the panel keeps it", comp.toast.is_showing()
			and str(comp.toast.current.get("id", "")) == "t961" and panel.items.size() == n + 1)
	comp.toast.press("dismiss")
	main.set_video_mode(flat, false)
	await _frames(3)
	_check("flat again: the panel back", panel.is_showing())


# --- Legibility ----------------------------------------------------------------------------------------------------

func _test_angle() -> void:
	var toast_line: float = 15.0 / CompanionToast.PX_PER_DEGREE
	for d in [2.0, 15.0]:
		main.set_screen(2.4 if d < 5.0 else 13.0, d, 0.0, true)
		await _frames(2)
		var m: Dictionary = panel.metrics()
		print("  panel at %.0f m: %s" % [d, m])
		var want := toast_line * ChatPanel.TEXT_BOOST
		_check("at %.0f m: a line TEXT_BOOST of the toast's angle (%.3f degree, the toast's %.3f)" % [d,
				float(m["line_degrees"]), toast_line], absf(float(m["line_degrees"]) - want) < want * 0.05)
		_check("at %.0f m: at least %d characters a line (%d), at its own share" % [d, ChatPanel.MIN_CHARS, m["chars"]],
				int(m["chars"]) >= ChatPanel.MIN_CHARS and is_equal_approx(float(m["width_share"]), ChatPanel.WIDTH_SHARE))
		_placed_right("at %.0f m" % d)
	# The head moves by less than a fifth: no flow; by more: flowed again.
	var vp: Vector2i = panel.viewport.size
	main.set_screen(13.0, 16.0, 0.0, true)
	await _frames(2)
	_check("a small change in distance: not flowed again", panel.viewport.size == vp)
	main.set_screen(13.0, 8.0, 0.0, true)
	await _frames(2)
	_check("a big one: flowed again", panel.viewport.size != vp)
	# The car (m1_grand_tour.env.json): a 0.48 m dashboard display 0.61 m from the seat, put there as the room does.
	main.set_screen(0.48, 0.61, 0.0, true)
	await _frames(2)
	var car: Dictionary = panel.metrics()
	print("  the car's screen: %s" % [car])
	_check("the car: %d characters a line at %.2f of the width, text %.2f of the toast's" % [car["chars"],
			car["width_share"], car["text_scale"]], int(car["chars"]) >= ChatPanel.MIN_CHARS
			or is_equal_approx(float(car["text_scale"]), ChatPanel.MIN_TEXT_SCALE))
	_check("the car: within the limits", float(car["width_share"]) <= ChatPanel.MAX_WIDTH_SHARE + 1e-6
			and float(car["text_scale"]) >= ChatPanel.MIN_TEXT_SCALE - 1e-6)
	_placed_right("the car")
	# A telly (tv_1966.env.json): 0.48 x 0.36 at 1.35 m, the narrowest in angle.
	main.set_screen(0.48, 1.35, 0.0, true)
	await _frames(2)
	var tv: Dictionary = panel.metrics()
	print("  a telly's screen: %s" % [tv])
	_check("a telly: within the limits, %d characters" % tv["chars"], float(tv["width_share"]) <= ChatPanel.MAX_WIDTH_SHARE
			+ 1e-6 and float(tv["text_scale"]) >= ChatPanel.MIN_TEXT_SCALE - 1e-6
			and (int(tv["chars"]) >= ChatPanel.MIN_CHARS or is_equal_approx(float(tv["text_scale"]), ChatPanel.MIN_TEXT_SCALE)))
	main.set_screen(3.0, 3.0, 0.0, true)
	await _frames(2)


# --- Commands ------------------------------------------------------------------------------------------------------

func _test_commands() -> void:
	var r := await DevCommands.execute("companion_status", {}, true)
	var res: Dictionary = r.get("result", {})
	_check("companion_status: the display and the count (%s, %s, %s)" % [res.get("display"), res.get("display_in_use"),
			res.get("panel_items")], r["ok"] and res["display"] == "panel" and res["display_in_use"] == "panel"
			and int(res["panel_items"]) == panel.items.size())
	var txt := JSON.stringify(res)
	_check("companion_status: never the items' text", not txt.contains("marrow") and not txt.contains("Margery")
			and not txt.contains("Notice number"))
	r = await DevCommands.execute("companion_settings", {"display": "toasts"}, true)
	_check("companion_settings: display toasts", r["ok"] and comp.display() == "toasts"
			and r["result"]["display_in_use"] == "toasts")
	(r["call"] as DevCommands.Call).undo.call()
	_check("companion_settings: undo", comp.display() == "panel")
	r = await DevCommands.execute("companion_settings", {"display": "sideways"}, true)
	_check("companion_settings: an unknown display refused", not r["ok"])
	r = await DevCommands.execute("companion_settings", {"panel_shown": false}, true)
	_check("companion_settings: panel_shown false hides it", r["ok"] and comp.panel_hidden
			and r["result"]["display_in_use"] == "hidden")
	(r["call"] as DevCommands.Call).undo.call()
	_check("companion_settings: undo shows it", not comp.panel_hidden)
	var remark: Dictionary = panel.newest("remark")
	r = await DevCommands.execute("companion_feedback", {"kind": "good"}, true)
	_check("companion_feedback: good on the panel's newest remark", r["ok"] and remark["feedback"] == "good")
	r = await DevCommands.execute("companion_feedback", {"kind": "dismiss"}, true)
	_check("companion_feedback: nothing to dismiss in the panel", not r["ok"])


func _test_new_programme() -> void:
	comp.panel_hidden = true
	main.close_media()
	await _frames(2)
	await _start()
	_check("a new programme: a new list, the panel back (%d items)" % panel.items.size(),
			panel.items.size() <= 1 and not comp.panel_hidden)
	main.close_media()
	await _frames(2)


# --- Helpers -------------------------------------------------------------------------------------------------------

func _has_variation(n: Node, v: StringName) -> bool:
	if n is Control and (n as Control).theme_type_variation == v:
		return true
	for c in n.get_children():
		if _has_variation(c, v):
			return true
	return false


func _log_has(type: String, kind := "") -> bool:
	if comp.session == null:
		return false
	for e: Dictionary in comp.session._log["events"]:
		if e["type"] == type and (kind == "" or str(e.get("kind", "")) == kind):
			return true
	return false


func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(d))
	DirAccess.remove_absolute(dir)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL " + what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
