extends SceneTree

## Use a temporary profile. Run once to seed, then with CONTEXT_RUN=restore.
## CONTEXT_CLIP, when set, is a local video named like Show S01E02.mp4.
const Service := preload("res://scripts/pc/pc_service.gd")
const Session := preload("res://scripts/pc/pc_session.gd")
const Placement := preload("res://ui/pane_placement.gd")
const STORE := "user://test_restore_context.cfg"
var main: Node3D
var checks := 0
var failed := 0
var folder := ""
var restore := false


func _initialize() -> void:
	restore = OS.get_environment("CONTEXT_RUN") == "restore"
	folder = OS.get_user_data_dir().path_join("test_scroll")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	if restore:
		check("load previous profile", main.settings._cfg.load(STORE) == OK)
	else:
		DirAccess.make_dir_recursive_absolute(folder)
		for i in 80:
			FileAccess.open(folder.path_join("Video %03d.mp4" % i), FileAccess.WRITE).close()
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	await frames(8)
	var pane: Node = main.ui.ui
	var files: Node = pane.files
	var clip := OS.get_environment("CONTEXT_CLIP")
	check("starts at Home without playing anything", files.current == files.HOME_FOLDER and not main.player.has_source())
	if restore:
		check("last folder link", files.row_button("Last folder: test_scroll") != null)
		if clip != "":
			check("short episode on Home", files.row_button("Last episode: ") != null)
			main.features.resume.forget(clip)
			files.open_home()
			check("forget clears episode", files.row_button("Last episode: ") == null)
		if files.row_button("Last folder: test_scroll") != null:
			files.row_button("Last folder: test_scroll").pressed.emit()
	else:
		files.open_folder(folder)
	await listed(files)
	var scroll: ScrollContainer = files.list_scroll()
	if restore:
		check("folder scroll restored (%d)" % scroll.scroll_vertical, scroll.scroll_vertical == 637)
	else:
		scroll.scroll_vertical = 637
		check("folder scroll set", scroll.scroll_vertical == 637)
	files.open_folder(files.PATTERNS_FOLDER)
	files.open_folder(folder)
	await listed(files)
	check("return to same folder", scroll.scroll_vertical == 637)
	files.open_folder(folder)
	files.open_folder(files.HOME_FOLDER)
	await frames(7)
	check("late listing cannot scroll Home", scroll.scroll_vertical == 0 and files.current == files.HOME_FOLDER)
	pane.show_tab(pane.Tab.ROOM)
	if not restore:
		pane.show_section("Gallery")
	await frames(10)
	check("Gallery selected", pane.section_shown() == "Gallery")
	if not restore:
		pane.room.scroll_vertical = 782
	check("Gallery scroll (%d)" % pane.room.scroll_vertical, pane.room.scroll_vertical == 782)
	pane.show_section("Environment")
	await frames(6)
	check("separate section positions", pane.room.scroll_vertical == 0)
	pane.show_section("Gallery")
	await frames(9)
	check("return to Gallery", pane.room.scroll_vertical == 782)
	pane.show_tab(pane.Tab.PICTURE)
	pane.show_section("Removed section")
	check("unavailable section falls back", pane.section_shown() != "" and pane.section_shown() != "Removed section")
	test_windows()
	if restore:
		main.settings.set_value("browser", "last_folder", folder.path_join("unplugged"))
		main.settings.set_value("resume", "last_episode", folder.path_join("missing S01E03.mkv"))
		files.open_home()
		check("missing folder and episode are skipped", files.row_button("Last folder: ") == null
				and files.row_button("Last episode: ") == null and files.row_button("Browse everything") != null)
		main.ui.reset_layout()
		check("reset clears window placements", main.settings.get_keys(Placement.SECTION).is_empty())
	else:
		if clip != "":
			main.open_path(clip)
			await frames(8)
			check("short episode remembered before resume threshold", main.player.is_playing()
					and main.settings.get_value("resume", "last_episode", "") == clip)
		check("save profile", main.settings._cfg.save(STORE) == OK)
	print("test_restore_context %s: %d checks, %d failures" % ["restore" if restore else "seed", checks, failed])
	quit(failed)


func test_windows() -> void:
	var pc: Node = main.features.pc_windows
	var service := Service.new()
	service.clients = Service.AssistantClients.new()
	var session := Session.new()
	session.client_id = "paired-device"
	var id := "w:456" if restore else "w:123"
	session.windows.assign([{"id": id, "title": "private title", "app": "player", "kind": "window"},
			{"id": "w:789", "title": "second", "app": "player", "kind": "window"}])
	service._sessions[session.client_id] = session
	pc.service = service
	var head: Node3D = main.camera
	head.global_position = Vector3(2, 1, 3) if restore else Vector3.ZERO
	head.rotation = Vector3(0, 0.6 if restore else 0.0, 0)
	check("missing PC and missing window ignored", pc.open_window("gone", id) == null
			and pc.open_window(session.client_id, "w:999") == null and pc.panes.is_empty())
	var pane: Node3D = pc.open_window(session.client_id, id)
	var second: Node3D = pc.open_window(session.client_id, "w:789")
	check("two windows have separate slots", pane.placement_key != second.placement_key)
	var agent: Node3D = main.local_agents._pane
	var first := Transform3D(Basis(Vector3.UP, 0.2), Vector3(-0.42, 0.2, -1.1))
	var other := Transform3D(Basis.IDENTITY, Vector3(0.6, 0.0, -1.4))
	var terminal := Transform3D(Basis.IDENTITY, Vector3(0, -0.3, -0.8))
	if not restore:
		pane.global_transform = first
		pane.set_width(1.35)
		pc._holds[main.right_hand] = {"pane": pane}
		pc.on_trigger(main.right_hand, false)
		second.global_transform = other
		pc._remember_pane(second)
		agent.global_transform = terminal
		main.local_agents._save_placement()
		check("three placements, no window titles", main.settings.get_keys(Placement.SECTION).size() == 3
				and not main.settings._cfg.encode_to_text().contains("private title"))
	else:
		check("PC follows the new seat and heading", pane.global_transform.is_equal_approx(head.global_transform * first)
				and is_equal_approx(pane.width, 1.35))
		check("second PC pane placed independently", second.global_transform.is_equal_approx(head.global_transform * other))
		main.local_agents._show_pane(true)
		check("agent placement follows seat", agent.global_transform.is_equal_approx(head.global_transform * terminal))
		main.local_agents.hide_pane()
		main.settings.set_value(Placement.SECTION, "bad", {"pose": Transform3D.IDENTITY, "width": 0.1})
		check("bad pose ignored", not Placement.restore(main.settings, "bad", head, pane))
	service._sessions.clear()
	pc._on_sessions_changed()
	check("device disconnect closes panes", pc.panes.is_empty())
	pc.service = null
	service.free()


func listed(files: Node) -> void:
	for i in 300:
		if not files.is_busy():
			break
		await process_frame
	await frames(7)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
	print(("PASS " if ok else "FAIL ") + label)
