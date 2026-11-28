extends SceneTree

## The prepared script beside the video (scripts/companion/companion_script_store.gd, "The sidecar";
## docs/companion-prepare.md, "Beside the video"): first the store alone, then the real main scene with a fake
## preparer and the fake companion provider through the factory (companion_jobs.gd test_factory); no network. Covers:
## the sidecar written atomically beside a local video, without a path; read back and fitting (the same key, or a
## re-encode's matching lines); a mismatched or broken one ignored and left alone; an unwritable folder and a share
## (nothing written, nothing said); deleting one script and Delete everything removing both copies; the library, the
## file browser's filter and the subtitle finder not taking it for a video or subtitles; in the player: written when
## the preparation completes, used with no preparation after the store was lost (a reinstall), copied back into the
## store, a mismatched one ignored, script_sidecars off writing nothing, the Notes view's row and its Delete file,
## companion_scripts' sidecar flag with no path.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_sidecar.gd

const Store := preload("res://scripts/companion/companion_script_store.gd")
const Memory := preload("res://scripts/companion/companion_memory.gd")
const Prepare := preload("res://scripts/companion/companion_prepare.gd")
const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const LibraryIndex := preload("res://scripts/library/library_index.gd")
const LibraryFixture := preload("res://tests/library_fixture.gd")
const Director := preload("res://scripts/director/director.gd")
const VideoSourceFactory := preload("res://scripts/video/video_source_factory.gd")
const DevCommands := preload("res://scripts/dev/dev_commands.gd")
const CommandHost := preload("res://scripts/dev/command_host.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")
const Fake := preload("res://scripts/companion/companion_provider_fake.gd")

const ROOT := "user://test_companion_sidecar"
const FIXTURE := "res://tests/fixtures/companion/allotment_s01e01.srt"


## Stands in for companion_prepare_gemini.gd (as test_companion_prepare_gate.gd's, finishing at once).
class FakePreparer extends RefCounted:
	signal progress(id: int, stage: String, fraction: float)
	signal lump_done(id: int, lump: Dictionary)
	signal called(id: int, call: Dictionary)
	signal finished(id: int, result: Dictionary)
	var requests: Array = []
	var _live := {}

	func prepare(request: Dictionary) -> int:
		requests.append(request)
		_live[requests.size()] = 0
		return requests.size()

	func cancel(id: int) -> void:
		_live.erase(id)

	func progress_info(_id: int) -> Dictionary:
		return {"stage": "listening", "fraction": 0.4, "lump": 1, "lumps": 1}

	func provider_name() -> String:
		return "google"

	func models() -> Array[Dictionary]:
		return [{"id": "gemini-4-neon", "name": "Gemini 4 Neon"}]

	func efforts() -> Array[String]:
		return ["high"]

	func poll() -> void:
		for id: int in _live.keys():
			_live[id] = int(_live[id]) + 1
			if int(_live[id]) < 3:
				continue
			_live.erase(id)
			var req: Dictionary = requests[id - 1]
			var lines: Array = req["lines"]
			var labelled := {}
			for l: Dictionary in lines:
				labelled[str(l["n"])] = [{"speaker": "s1", "text": str(l["text"])}]
			var res := {0: {"index": 0, "status": "prepared", "block": "", "speakers": [
				{"id": "s1", "name": "Margery", "description": "allotment holder", "note": ""}],
				"lines": labelled, "events": []}}
			lump_done.emit(id, res[0])
			finished.emit(id, {"ok": true, "error": "", "message": "", "lumps": res,
				"script": Prepare.assemble(lines, req["lumps"], res, {"model": "gemini-4-neon", "provider": "google"})})


var _failures := 0
var _checks := 0
var main: Node3D
var comp: Node
var prep: FakePreparer
var video := ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_remove(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT + "/video")
	_test_store()
	_test_library_and_finders()
	await _test_in_player()
	_remove(ROOT)
	print("test_companion_sidecar: %d checks, %s" % [_checks,
			"all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _script(texts: Array) -> Dictionary:
	var lines: Array = []
	for i in texts.size():
		lines.append({"n": i + 1, "start": float(i * 3), "end": float(i * 3 + 2), "original": texts[i],
			"parts": [{"speaker": "s1", "text": texts[i]}], "labelled": true, "lump": 0})
	return {"version": 1, "speakers": [{"id": "s1", "name": "Gerald"}], "lumps": [{"index": 0, "status": "prepared"}],
		"lines": lines, "events": [], "complete": true, "model": "gemini-4-neon", "date": "2026-11-28"}


func _cues(texts: Array) -> Array:
	return texts.map(func(t: String) -> Dictionary: return {"text": t})


func _test_store() -> void:
	var dir := ProjectSettings.globalize_path(ROOT + "/video")
	var v := dir.path_join("The Pargeters - S01E04 - The Shed.mkv")
	_touch(v, "not a video")
	var texts := ["Morning.", "Is that my shed?", "It was.", "Where is the roof?"]
	var store := Store.new(ROOT + "/store")
	_check("saved with its video", store.save("k1", _script(texts), {"show_key": "pargeters", "series": 1,
		"episode": 4, "source": v}))
	var sp := Store.sidecar_path(v)
	_check("the sidecar's name: the video's without its extension (%s)" % sp.get_file(),
			sp.get_file() == "The Pargeters - S01E04 - The Shed.companion.json")
	_check("written beside the video", Store.write_sidecar(v, store.read("k1")) and FileAccess.file_exists(sp)
			and not FileAccess.file_exists(sp + ".tmp"))
	var raw := FileAccess.get_file_as_string(sp)
	_check("the sidecar has the format and the key, and no path", raw.contains("\"format\": 1")
			and raw.contains("\"key\": \"k1\"") and not raw.contains(dir) and not raw.contains("\"source\""))
	var side := Store.read_sidecar(v)
	_check("read back", not side.is_empty() and (side["lines"] as Array).size() == 4)
	_check("fits: the same key", Store.sidecar_fits(side, "k1", _cues(texts)))
	_check("fits: a re-encode (another key, the same lines)", Store.sidecar_fits(side, "k2", _cues(texts)))
	_check("does not fit: other lines under another key", not Store.sidecar_fits(side, "k2",
			_cues(["One.", "Two.", "Three.", "Four."])))
	_check("does not fit: the same key with another count", not Store.sidecar_fits(side, "k1", _cues(["One."])))
	_check("listed with sidecar: true, no path", store.list()[0]["sidecar"] == true
			and not JSON.stringify(store.list()).contains(dir))
	# A broken file there: ignored and left alone.
	var other := dir.path_join("Broken.mkv")
	_touch(other, "x")
	_touch(Store.sidecar_path(other), "{not json")
	_check("a broken sidecar is ignored", Store.read_sidecar(other).is_empty())
	_check("and left alone", not Store.remove_sidecar(other) and FileAccess.file_exists(Store.sidecar_path(other)))
	# Someone else's JSON of that name: not ours, left alone.
	_touch(Store.sidecar_path(other), "{\"title\": \"notes\"}")
	_check("a foreign JSON is not ours", Store.read_sidecar_raw(other).is_empty() and not Store.remove_sidecar(other))
	# An incomplete one is not used.
	var partial := store.read("k1")
	partial["complete"] = false
	_check("an incomplete script is never written", not Store.write_sidecar(dir.path_join("P.mkv"), partial))
	# A share: no write path, nothing read.
	_check("a share: no sidecar path", Store.sidecar_path("smb://host/share/Show - S01E01.mkv") == ""
			and not Store.write_sidecar("smb://host/share/Show - S01E01.mkv", store.read("k1"))
			and Store.read_sidecar("smb://host/share/Show - S01E01.mkv").is_empty())
	# An unwritable folder: nothing written, false, nothing said.
	var locked := dir.path_join("locked")
	DirAccess.make_dir_recursive_absolute(locked)
	OS.execute("chmod", ["555", locked])
	var lv := locked.path_join("Film.mkv")
	var wrote := Store.write_sidecar(lv, store.read("k1"))
	_check("an unwritable folder: not written", not wrote and not FileAccess.file_exists(Store.sidecar_path(lv)))
	OS.execute("chmod", ["755", locked])
	# Deleting the script removes both.
	_check("delete: the store's copy and the sidecar", store.delete("k1") and not FileAccess.file_exists(sp)
			and store.read("k1").is_empty())
	# delete_all, and the memory's Delete everything, likewise.
	store.save("k1", _script(texts), {"source": v})
	Store.write_sidecar(v, store.read("k1"))
	_check("delete_all removes the sidecars", store.delete_all() and not FileAccess.file_exists(sp))
	var mem := Memory.new(ROOT + "/memory", ROOT + "/sessions", ROOT + "/store")
	Store.new(ROOT + "/store").save("k1", _script(texts), {"source": v})
	Store.write_sidecar(v, Store.new(ROOT + "/store").read("k1"))
	var files := mem.list_files().filter(func(f: Dictionary) -> bool: return f["kind"] == "script")
	_check("the memory lists the script with sidecar: true", files.size() == 1 and files[0]["sidecar"] == true)
	mem.delete_everything()
	_check("Delete everything removes the sidecar", not FileAccess.file_exists(sp))
	# A sidecar whose key is another file's is not removed with this script.
	Store.new(ROOT + "/store").save("k1", _script(texts), {"source": v})
	var foreign := _script(texts)
	foreign["key"] = "zz"
	foreign["format"] = 1
	_touch(sp, JSON.stringify(foreign))
	Store.new(ROOT + "/store").delete("k1")
	_check("a sidecar of another key is left alone", FileAccess.file_exists(sp))
	DirAccess.remove_absolute(sp)
	DirAccess.remove_absolute(Store.sidecar_path(other))


func _test_library_and_finders() -> void:
	var lib := ProjectSettings.globalize_path(ROOT + "/Library")
	LibraryIndex.root_override = lib
	LibraryFixture.make(lib)
	var season := lib.path_join("TV Shows/Harbour Lights (2011)/Season 01")
	var ep := season.path_join("Harbour Lights - S01E02 - Salt.mkv")
	var before: Array = LibraryIndex.read(season).get("episodes", [])
	_touch(Store.sidecar_path(ep), JSON.stringify({"format": 1, "key": "k", "lines": [], "complete": true}))
	var after: Array = LibraryIndex.read(season).get("episodes", [])
	_check("the library does not list the sidecar (%d, %d)" % [before.size(), after.size()],
			after.size() == before.size() and not JSON.stringify(after).contains(".companion.json"))
	_check("the library's playlist leaves it out", not LibraryIndex.playlist_for(ep).any(
			func(p: String) -> bool: return p.ends_with(".json")))
	_check("not a video or a media file to the file browser", not VideoSourceFactory.is_video_file(
			Store.sidecar_path(ep)) and not VideoSourceFactory.is_media_file(Store.sidecar_path(ep)))
	_check("not a subtitle file to the subtitle finder", not Director.sidecar_files(ep).any(
			func(p: String) -> bool: return p.ends_with(".json")))
	var home := LibraryIndex.read(lib)
	_check("the library's home is unchanged by it", not JSON.stringify(home).contains(".companion.json"))
	LibraryIndex.root_override = ""


# --- In the player ------------------------------------------------------------------------------------------------

func _test_in_player() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	await _frames(5)
	CommandHost.ensure(self)
	await _frames(2)
	Keys.set_root(ROOT + "/")
	comp = main.features.companion
	comp.memory_root = ROOT + "/pmemory"
	comp.sessions_dir = ROOT + "/psessions"
	comp.ledger_dir = ROOT + "/pledger/"
	comp.scripts_dir = ROOT + "/pscripts"
	comp.tmp_dir = ROOT + "/tmp"
	comp.position_source = func() -> Array: return [0.0, main.player.is_playing()]
	comp.set_setting("display", "toasts")
	var dir := ProjectSettings.globalize_path(ROOT + "/pvideo")
	DirAccess.make_dir_recursive_absolute(dir)
	video = dir.path_join("The Pargeters - S01E03 - The Marrow.mkv")
	_touch(video, "not a video")
	var s := FileAccess.open(video.get_basename() + ".en.srt", FileAccess.WRITE)
	s.store_buffer(FileAccess.get_file_as_bytes(FIXTURE))
	s.close()
	var cf := Fake.new()
	cf.responder = func(_r: Dictionary) -> Dictionary: return {"lines": [], "first_ms": 0, "tail_ms": 0}
	prep = FakePreparer.new()
	Jobs.test_factory = func(job: String) -> Object:
		return cf if job == "companion" else prep if job == "prepare" else Fake.new()
	comp.set_enabled(true)
	comp.set_setting("prepare", true)
	comp.set_setting("ask_before_start", false)
	var sp := Store.sidecar_path(video)

	await _open()
	_check("prepared once", prep.requests.size() == 1 and comp.session_prepared)
	_check("the sidecar is written beside the video when the script completes", FileAccess.file_exists(sp))
	var key := str(comp._info.get("episode_key", ""))
	_check("the sidecar carries the episode key", str(Store.read_sidecar(video).get("key", "")) == key)
	var r := await DevCommands.execute("companion_scripts", {}, true)
	var listed: Array = r.get("result", {}).get("scripts", [])
	_check("companion_scripts: sidecar true, no path (%s)" % [listed], r["ok"] and listed.size() == 1
			and listed[0]["sidecar"] == true and not JSON.stringify(r["result"]).contains(dir))
	await _close()

	# A reinstall (the store gone, the sidecar still there): used with no preparation, copied back into the store.
	_remove(ROOT + "/pscripts")
	await _open()
	_check("the sidecar is used: no preparation call", prep.requests.size() == 1 and comp.session_prepared)
	_check("and copied into the store", not Store.new(ROOT + "/pscripts").read(key).is_empty())
	await _close()

	# A mismatched sidecar: ignored (the preparation runs) and left alone (not overwritten).
	_remove(ROOT + "/pscripts")
	var wrong := _script(["Nothing", "like", "this", "programme"])
	wrong["key"] = "elsewhere"
	wrong["format"] = 1
	_touch(sp, JSON.stringify(wrong))
	var wrong_text := FileAccess.get_file_as_string(sp)
	await _open()
	_check("a mismatched sidecar is ignored: prepared again", prep.requests.size() == 2 and comp.session_prepared)
	_check("and left alone", FileAccess.get_file_as_string(sp) == wrong_text)
	await _close()

	# script_sidecars off: nothing written.
	_remove(ROOT + "/pscripts")
	DirAccess.remove_absolute(sp)
	comp.set_setting("script_sidecars", false)
	await _open()
	_check("script_sidecars off: prepared, nothing written beside the video", prep.requests.size() == 3
			and not FileAccess.file_exists(sp))
	await _close()
	comp.set_setting("script_sidecars", true)

	# An unwritable folder: prepared, nothing written, no notice about it.
	_remove(ROOT + "/pscripts")
	OS.execute("chmod", ["555", dir])
	await _open()
	_check("an unwritable folder: prepared, nothing written", prep.requests.size() == 4
			and not FileAccess.file_exists(sp) and comp.session_prepared)
	await _close()
	OS.execute("chmod", ["755", dir])

	# The cached script written out on the next opening (a script from before sidecars).
	await _open()
	_check("a cached script with no sidecar: written on the next opening", prep.requests.size() == 4
			and FileAccess.file_exists(sp))
	await _close()

	# The Notes view: the row says so; Delete file removes both.
	var row: Node = main.ui.ui.system.companion_row if main.ui != null else null
	if row != null:
		row.refresh()
		row._notes_box.visible = true
		row._draw_notes()
		var help := _find_label(row._notes_box, "A copy is saved beside the video")
		_check("Notes: the script's row says a copy is beside the video", help != null)
		var title := _find_label(row._notes_box, "Prepared script")
		if title != null:
			var del: Button = title.get_parent().get_child(1)
			del.pressed.emit()
			await _frames(2)
		_check("Notes: Delete file removes both", Store.new(ROOT + "/pscripts").read(key).is_empty()
				and not FileAccess.file_exists(sp))
	else:
		_check("the System tab has the companion section", false)

	Jobs.test_factory = Callable()
	comp.set_enabled(false)
	Keys.set_root("user://")
	main.queue_free()
	await _frames(2)


func _open() -> void:
	main.open_path(video)
	for i in 300:
		await process_frame
		if comp.session != null and comp.gate.is_empty():
			break
	await _frames(3)


func _close() -> void:
	main.close_media()
	await _frames(3)


# --- Helpers ------------------------------------------------------------------------------------------------------

func _touch(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _find_label(n: Node, text: String) -> Label:
	if n is Label and (n as Label).text.contains(text):
		return n
	for c in n.get_children():
		var l := _find_label(c, text)
		if l != null:
			return l
	return null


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
