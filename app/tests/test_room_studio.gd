extends SceneTree

var main: Node3D
var count := 0
var failed := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func _run() -> void:
	await process_frame
	var f: Node = main.features
	var Objects := preload("res://scripts/assistant/object_library.gd")
	var Pack := preload("res://scripts/env/room_package.gd")
	var Room := preload("res://scripts/assistant/assistant_room.gd")
	var editor: Node = Objects.editor_for(self)
	editor.perf_after_change = false
	main.set_environment("void")
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.OBJECTS)
	pane.show_section("Room studio")
	for i in 5:
		await process_frame
	var ui: Node = pane.objects.studio
	var pack: RefCounted = ui.exchange
	check(ui.is_visible_in_tree(), "studio visible")
	check(pack.bases.has("void") and pack.bases.has("cinema") and not pack.bases.has("passthrough"), "stock bases")
	var input := OS.get_environment("STUDIO_IMPORT")
	if input != "":
		check(pack.files().is_empty() and not FileAccess.file_exists(Room.json_path("Orbit")), "fresh install storage")
		check(DirAccess.copy_absolute(input, Pack.DIR.path_join("clean" + Pack.EXT)) == OK, "copy only the package")
	else:
		await ui._copy("Orbit")
		check(main.env_id == "recipe:Orbit", "new copy " + ui.note.text)
		if main.env_id != "recipe:Orbit":
			quit(1)
			return
		await ui._add()
		check(ui.points.size() == 1, "add shape " + ui.note.text)
		if ui.points.is_empty():
			quit(1)
			return
		var origin: float = ui.points[0][2]
		await ui._change("left")
		check(ui.points[0][2] == origin - 0.25, "move")
		await ui._undo()
		check(ui.points[0][2] == origin, "undo")
		await ui._change("turn")
		await ui._change("finish")
		var p: Dictionary = editor.current_doc().parts[0]
		check(p.rotation[1] == 15 and p.material.library_material == "brown_leather", "turn and change material")
		await ui._sound(2)
		check(main.env.has_node("Systems/studio_bed"), "trusted sound layer " + ui.note.text)
		await ui._add()
		check(ui.points.size() == 2, "second shape")
		ui._export()
		check(not pack.files().is_empty(), "export " + ui.note.text)
		if pack.files().is_empty():
			quit(1)
			return
	ui._browse()
	var data: Dictionary = ui._package
	check(not data.is_empty(), "read " + ui.note.text)
	if data.is_empty():
		quit(1)
		return
	check(data.preview.size() == 2 and data.dependencies.objects == ["box"], "preview and deduplicated objects")
	check(data.dependencies.materials.has("brown_leather") and data.credits.size() >= 3, "credits and materials")
	check(data.performance.triangles > 0 and data.performance.draws > 0, "measured cost")
	check(data.room.systems == Pack.ambience("crickets"), "sound retained")
	check(pack.read("../bad" + Pack.EXT).is_empty(), "reject non-local name")
	for key in ["object", "texture", "base", "system", "material"]:
		var bad: Dictionary = data.room.duplicate(true)
		match key:
			"object": bad.parts[0].object = "nonportable"
			"texture": bad.parts[0].material = {"texture_file": "private.jpg"}
			"base": bad.base = "recipe:Orbit"
			"system": bad.systems[0].system = "unknown"
			"material": bad.parts[0].material = {"library_material": "missing"}
		check(pack.inspect(bad).is_empty(), "reject " + key)
	var out := OS.get_environment("STUDIO_EXPORT")
	if out != "":
		check(DirAccess.copy_absolute(Pack.DIR.path_join(pack.files()[0]), out) == OK, "export clean fixture")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		main.ui.panel.viewport.get_texture().get_image().save_png(OS.get_environment("OUTPUT_SHOT"))
	await ui._import()
	if main.env.has_node("Systems/studio_bed"):
		main.env.get_node("Systems/studio_bed").finish_loading()
	await process_frame
	var name := "Orbit" if input != "" else "Orbit 2"
	check(main.env_id == "recipe:" + name and FileAccess.file_exists(Room.json_path(name)), "import unique copy " + ui.note.text)
	main.set_environment("void")
	main.set_environment("recipe:" + name)
	for i in 4:
		await process_frame
	check(main.env.has_node("Systems/studio_bed") and main.env.get_node("Systems/studio_bed").playing(), "cached sound plays on reopen")
	check(main.env_id == "recipe:" + name and editor.current_doc().parts.size() == 2 and main.env.has_node("Systems/studio_bed"), "reopen from disk")
	main.set_environment("void")
	for i in 6:
		await process_frame
	# The first visit to Objects builds thumbnails on a worker that needs scene frames.
	var tasks := preload("res://scripts/dev/worker_task.gd")
	var deadline := Time.get_ticks_msec() + 15000
	while tasks.pending().running > 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	check(tasks.pending().running == 0, "catalogue completed")
	print("test_room_studio: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
