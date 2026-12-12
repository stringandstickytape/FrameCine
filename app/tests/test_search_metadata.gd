extends SceneTree

const Index := preload("res://scripts/library/library_index.gd")
const Search := preload("res://scripts/play/favourites_search.gd")
const Fixture := preload("res://tests/library_fixture.gd")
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
	var base := OS.get_user_data_dir().path_join("search-%d" % Time.get_ticks_usec())
	Index.root_override = base.path_join("Library")
	Fixture.make(Index.root())
	var films := base.path_join("Films")
	Fixture._text(films, "Recordings/Lamp.mkv", "video")
	Fixture._text(films, "Recordings/Lamp.nfo", "<movie><title>Café Moon</title><originaltitle>Luna</originaltitle><genre>Western</genre></movie>")
	Fixture._text(films, "Recordings/Light.mp3", "audio")
	var hits := Search.walk_local(films, "luna cafe western")
	check(hits.size() == 1 and hits[0].title == "Café Moon" and hits[0].source == "folder", "accent and original title " + str(hits))
	check(Search.walk(films, "light").size() == 1, "music file")
	check(Search.walk(films, "recordings").any(func(e: Dictionary) -> bool: return e.is_dir), "folder result")
	hits = Search.walk_local("", "drama rebuild")
	check(hits.size() == 1 and hits[0].source == "library" and hits[0].title == "Quiet Water", "film metadata")
	hits = Search.walk_local("", "harbour fifteen")
	check(hits.is_empty(), "every word required")
	hits = Search.walk_local("", "harbour log")
	check(hits.size() == 1 and hits[0].title.contains("S01E02") and hits[0].title.contains("Salt"), "episode name and plot " + str(hits))
	hits = Search.walk_local("", "second half")
	check(hits.size() == 1 and hits[0].title.contains("Double Bill / Second Half"), "multi episode")
	hits = Search.walk_local("", "tables dawn")
	check(hits.size() == 1 and hits[0].title.contains("Anchor (Dawn Mix)"), "music video artist")
	hits = Search.walk_local("", "friends harbour")
	check(hits.size() == 1 and hits[0].is_dir and hits[0].title == "The Tide Tables", "artist biography")
	Fixture._text(films, "Recordings/Lamp.framecine.json", JSON.stringify({"format": "FrameCine1", "kind": "movie", "title": "Revised", "plot": "Snow falls", "year": "2001"}))
	check(Search.walk(films, "revised snow").size() == 1, "correction metadata")
	check(Search.walk(films, "cafe moon").is_empty(), "replaced title gone")
	check(Search.walk(Index.root(), "tide", 6, 100, 2).size() == 2, "tight result cap")
	for path in ["smb://nas/media", "//nas/media", "\\\\nas\\media", "https://host", films + "/../Library"]:
		check(Search.walk(path, "film").is_empty(), "unsafe root " + path)
	check(not Search._safe_root(films.path_join("Recordings"), PackedStringArray([films])), "remote mount excluded")
	var cancelled := Semaphore.new()
	cancelled.post()
	check(Search.walk_local(films, "lamp", cancelled).is_empty(), "obsolete scan stopped")
	Fixture._text(base, "private/forbidden.mkv", "video")
	Fixture._text(base, "private/secret.nfo", "<movie><title>Forbidden</title></movie>")
	Fixture._text(films, "No metadata.mkv", "video")
	if DirAccess.open(films).create_link(base.path_join("private"), films.path_join("Shortcut")) == OK:
		check(Search.walk(films.path_join("Shortcut"), "forbidden").is_empty(), "linked root")
		DirAccess.open(films).create_link(base.path_join("private/secret.nfo"), films.path_join("No metadata.nfo"))
		check(Search.walk(films, "forbidden").is_empty(), "linked folder and NFO")
	var lib: Node = main.features.library
	var video := films.path_join("Recordings/Lamp.mkv")
	var resume: Node = main.features.resume
	resume.mark_watched(video)
	resume.update_title(video, "Holiday memories")
	check(lib.search_known("holiday memories").size() == 1, "completed history by title")
	lib.add_favourite(video, "Holiday memories")
	lib.add_favourite("smb://nas/Films/Lamp.mkv", "Lamp at night")
	main.features.queue.append(video)
	hits = lib.search_known("lamp")
	check(hits.size() == 2 and hits.any(func(e: Dictionary) -> bool: return e.path == video and e.sources.size() == 3), "deduplicate file with three sources")
	main.set_environment("void")
	main.ui.show_panel()
	var files: Node = main.ui.ui.files
	files._last_local = films
	files.search_for("wrong")
	files.search_for("lamp")
	var end := Time.get_ticks_msec() + 12000
	while files._search_pending and Time.get_ticks_msec() < end:
		await process_frame
	check(not files._search_pending and files.row_button("Holiday memories") != null and files.row_button("Lamp at night") != null, "known results without share scan")
	var local: Array = files._rows.filter(func(r: Dictionary) -> bool: return r.path == video)
	check(local.size() == 1 and local[0].origin.contains("History") and local[0].origin.contains("Local folder"), "local sources combined " + str(local))
	check(files._rows.any(func(r: Dictionary) -> bool: return r.get("origin") == "Library"), "library source on latest query")
	for i in 5:
		await process_frame
	var button: Button = local[0].button
	var chip: Label = button.get_child(0).get_child(1)
	check(chip.get_global_rect().end.y <= button.get_global_rect().end.y, "source line fits the result")
	if OS.get_environment("OUTPUT_SHOT") != "":
		for i in 5:
			await RenderingServer.frame_post_draw
		var shot: Image = main.ui.panel.viewport.get_texture().get_image()
		shot.save_png(OS.get_environment("OUTPUT_SHOT"))
	Index.root_override = ""
	print("test_search_metadata: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
