extends SceneTree

## tools/test_folder_preferences.py supplies local episodes with two audio
## and two subtitle languages. The pattern has the same track order.
const Prefs := preload("res://scripts/play/folder_preferences.gd")
var main: Node3D
var checks := 0
var failures := 0
var library := OS.get_environment("PREFERENCE_LIBRARY")
var real := not library.is_empty()


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _frames() -> void:
	for i in 5:
		await process_frame


func _open(path: String) -> void:
	if real:
		main.open_path(path)
	else:
		main.current_path = path
		main._publish_file()
	await _frames()


func _run() -> void:
	await _frames()
	main.set_environment("void")
	var f: Node = main.features
	var prefs: Node = f.folder_preferences
	var subs: Node = f.subtitles
	var panel: Node = main.ui.ui.subtitles._programme
	if not real:
		main.open_path("stub://flat_mono")
		library = "/videos/TV"
	var one := library.path_join("Season 1/City.Lights.S01E01.mkv")
	var two := library.path_join("Season 2/City Lights - S02E02.mkv")
	var other := library.path_join("Season 1/Elsewhere S01E01.mkv")
	var film := library.path_join("Outside.mkv")
	check("same series across seasons", Prefs.programme(one).key == Prefs.programme(two).key)
	check("same folder distinct programmes", Prefs.programme(one).key != Prefs.programme(other).key)
	check("standalone film", Prefs.programme(film).is_empty())
	check("alternate format", Prefs.programme("/TV/City.Lights.1x03.mkv").title == "City Lights")
	check("season-only names", Prefs.programme("C:\\Shows\\One\\Season 2\\03 - Three.mkv").title == "One")
	check("no resolution match", Prefs.programme("/Films/Movie 640x360.mp4").is_empty())
	check("reject signed addresses", Prefs.programme("https://server/Film.S01E02.mp4?token=x").is_empty())
	check("share isolation", Prefs.programme("smb://nas/TV/Show.S01E01.mkv").key != Prefs.programme("smb://nas2/TV/Show.S01E01.mkv").key)
	await _open(film)
	f.languages.apply_preferences(PackedStringArray(["en"]), PackedStringArray(["en"]), true, true)
	var defaults: String = main.settings._cfg.encode_to_text()
	await _open(one)
	check("editor recognises series", panel._editor.visible and panel._status.text.contains("City Lights"))
	var audio: Node = panel._audio_row.get_child(0)
	var captions: Node = panel._caption_row.get_child(0)
	check("editor offers both tracks", audio.get_child_count() == 3 and captions.get_child_count() == 4)
	if audio.get_child_count() < 3 or captions.get_child_count() < 4:
		quit(1)
		return
	audio.get_child(2).pressed.emit()
	captions.get_child(3).pressed.emit()
	check("draft leaves playback alone", main.player.source.get_audio_track() == 0 and subs.track == 0)
	panel._save.pressed.emit()
	await _frames()
	check("original language plus translation", main.player.source.get_audio_track() == 1 and subs.track == 1
			and f.languages.audio_language == "ja" and f.languages.subtitle_language == "fr")
	check("source shown", prefs.active.languages.series == "City Lights")
	var persisted := ConfigFile.new()
	check("settings round trip", persisted.parse(main.settings._cfg.encode_to_text()) == OK)
	main.settings._cfg = persisted
	await _open(other)
	check("new programme starts with defaults", main.player.source.get_audio_track() == 0 and subs.enabled and subs.track == 0)
	panel._caption_row.get_child(0).get_child(0).pressed.emit()
	panel._save.pressed.emit()
	check("other programme no subtitles", not subs.enabled and not f.languages.forced_auto)
	await _open(two)
	check("same show inherits", main.player.source.get_audio_track() == 1 and subs.track == 1)
	check("stale editor cannot write", not prefs.set_programme(one, {}))
	main.player.select_audio_track(0)
	subs.set_enabled(false)
	prefs.save_current("languages", true)
	await _open(two)
	check("file beats series", prefs.active.languages.file and main.player.source.get_audio_track() == 0 and not subs.enabled)
	prefs.clear_current("languages", true)
	await _open(one)
	check("other episode unchanged", main.player.source.get_audio_track() == 1 and subs.track == 1)
	await _open(other)
	check("off remembered", not subs.enabled and main.player.source.get_audio_track() == 0)
	f.access.set_value("subtitles_always", true)
	await _open(other)
	check("accessibility wins", subs.enabled)
	f.access.set_value("subtitles_always", false)
	await _open(film)
	check("global preferences back", main.player.source.get_audio_track() == 0 and subs.enabled and subs.track == 0
			and f.languages.forced_auto and not panel._editor.visible)
	var original := ConfigFile.new()
	original.parse(defaults)
	for pair: Array in [["language", "audio"], ["language", "subtitles"], ["subtitles", "enabled"], ["subtitles", "forced_auto"]]:
		check("global unchanged " + pair[1], main.settings._cfg.get_value(pair[0], pair[1], null)
				== original.get_value(pair[0], pair[1], null))
	prefs.save_current("languages", false)
	await _open(two)
	check("series beats folder", prefs.active.languages.has("series") and subs.track == 1)
	panel._clear.pressed.emit()
	await _frames()
	check("forget restores inherited rule", not prefs.active.languages.has("series") and subs.track == 0
			and main.player.source.get_audio_track() == 0 and prefs.programme_value(one).is_empty())
	prefs.clear_current("languages", false)
	await _open(other)
	panel._clear.pressed.emit()
	check("forget restores usual settings", not prefs.active.has("languages") and subs.enabled and f.languages.forced_auto)
	print("test_programme_languages: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
