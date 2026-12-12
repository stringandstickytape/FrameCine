extends SceneTree

## The getting-ready gate before a programme (scripts/companion/companion.gd; docs/companion-prepare.md, "In the
## player") in the real main scene, with a fake preparer and the fake companion provider through the factory
## (companion_jobs.gd test_factory); no network. Covers: off is off (the companion on but prepare off: no hold, no
## preparation, the film plays as always); held at the start with the stages and progress in plain words; ready with
## Start, which plays; the session given the prepared script (names in its subtitles, the log says so); the ledger's
## prepare rows; the script cached, and the next opening instant from the cache with no call; Skip and the play
## button while getting ready (the film plays, the preparation stops, the plain subtitles); ask_before_start off (the
## film starts by itself); a failure (a line, Start, the film playable on the plain subtitles); prepare switched off
## mid-way; the panel's Start and Skip buttons; companion_start, companion_scripts (no text) and the settings.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_prepare_gate.gd

const DevCommands := preload("res://scripts/dev/dev_commands.gd")
const CommandHost := preload("res://scripts/dev/command_host.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")
const Fake := preload("res://scripts/companion/companion_provider_fake.gd")
const Prepare := preload("res://scripts/companion/companion_prepare.gd")
const Store := preload("res://scripts/companion/companion_script_store.gd")
const Ledger := preload("res://scripts/companion/companion_ledger.gd")

const ROOT := "user://test_companion_prepare_gate"
const FIXTURE := "res://tests/fixtures/companion/allotment_s01e01.srt"


## Stands in for companion_prepare_gemini.gd: the same signals; finishes when the test says.
class FakePreparer extends RefCounted:
	signal progress(id: int, stage: String, fraction: float)
	signal lump_done(id: int, lump: Dictionary)
	signal called(id: int, call: Dictionary)
	signal finished(id: int, result: Dictionary)
	var requests: Array = []
	var cancelled: Array = []
	## "ok", "network" or "" (never finishes until told).
	var outcome := "ok"
	var finish_now := false
	var _live := {}

	func prepare(request: Dictionary) -> int:
		requests.append(request)
		var id := requests.size()
		_live[id] = 0
		return id

	func cancel(id: int) -> void:
		cancelled.append(id)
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
			var step: int = _live[id]
			_live[id] = step + 1
			if step == 1:
				progress.emit(id, "extracting", 0.1)
			elif step == 2:
				progress.emit(id, "listening", 0.4)
				called.emit(id, {"model": "gemini-4-neon", "effort": "high", "usage": {"input": 60000,
					"cache_read": 0, "output": 20000, "audio": 57600, "thinking": 12000}, "ok": true, "error": "",
					"total_ms": 3000})
			elif step >= 3 and finish_now:
				_live.erase(id)
				var req: Dictionary = requests[id - 1]
				if outcome == "ok":
					var res := {}
					var lines: Array = req["lines"]
					var labelled := {}
					for l: Dictionary in lines:
						labelled[str(l["n"])] = [{"speaker": "s1" if int(l["n"]) % 2 == 1 else "s2",
							"text": str(l["text"]).replace("MARGERY: ", "").replace("DES: ", "")}]
					res[0] = {"index": 0, "status": "prepared", "block": "", "speakers": [
						{"id": "s1", "name": "Margery", "description": "allotment holder", "note": ""},
						{"id": "s2", "name": "Des", "description": "her neighbour", "note": ""}],
						"lines": labelled, "events": [{"line": 2, "at": "after", "type": "laughter", "size": "big",
						"text": ""}]}
					lump_done.emit(id, res[0])
					finished.emit(id, {"ok": true, "error": "", "message": "", "lumps": res,
						"script": Prepare.assemble(lines, req["lumps"], res, {"model": "gemini-4-neon",
						"provider": "google"})})
				else:
					finished.emit(id, {"ok": false, "error": outcome, "message": "connection lost", "lumps": {},
						"script": Prepare.assemble(req["lines"], req["lumps"], {}, {})})


var _failures := 0
var _checks := 0
var main: Node3D
var comp: Node
var pos := 0.0
var companion_fake: Fake
var prep: FakePreparer
var video := ""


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
	comp.scripts_dir = ROOT + "/scripts"
	comp.tmp_dir = ROOT + "/tmp"
	comp.position_source = func() -> Array: return [pos, main.player.is_playing()]
	comp.set_setting("display", "toasts")
	video = ProjectSettings.globalize_path(ROOT + "/video/The Pargeters - S01E03 - The Marrow.mkv")
	var f := FileAccess.open(video, FileAccess.WRITE)
	f.store_string("not a video")
	f.close()
	var s := FileAccess.open(video.get_basename() + ".en.srt", FileAccess.WRITE)
	s.store_buffer(FileAccess.get_file_as_bytes(FIXTURE))
	s.close()
	companion_fake = Fake.new()
	companion_fake.responder = func(_req: Dictionary) -> Dictionary:
		return {"lines": [], "first_ms": 0, "tail_ms": 0}
	prep = FakePreparer.new()
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else prep if job == "prepare" else Fake.new()
	comp.set_enabled(true)

	await _test_off_is_off()
	await _test_prepared_and_start()
	await _test_cache_instant()
	await _test_skip()
	await _test_play_is_skip()
	await _test_no_ask()
	await _test_failure()
	await _test_switched_off_midway()
	await _test_panel_buttons()
	_test_settings_commands()

	Jobs.test_factory = Callable()
	comp.set_enabled(false)
	Keys.set_root("user://")
	_remove(ROOT)
	main.queue_free()
	await _frames(2)
	print("test_companion_prepare_gate: %d checks, %s" % [_checks,
			"all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _open_and_wait(state: String, frames := 200) -> void:
	preload("res://tests/companion_fixture.gd").adopt(main, video)
	for i in frames:
		await process_frame
		if (state == "running" and comp.session != null and comp.gate.is_empty()) \
				or (state != "running" and not comp.gate.is_empty() and str(comp.gate["state"]) == state):
			return


func _close() -> void:
	main.close_media()
	await _frames(3)


func _toast_text() -> String:
	return str(comp.toast.current.get("text", "")) if comp.toast != null else ""


func _test_off_is_off() -> void:
	_check("prepare is off by default", comp.setting("prepare") == false and not comp.prepare_wanted())
	await _open_and_wait("running")
	_check("off is off: no hold, the film plays as always", comp.gate.is_empty() and main.player.is_playing())
	_check("off is off: no preparation asked for", prep.requests.is_empty())
	_check("off is off: no scripts and no temporary audio written", not DirAccess.dir_exists_absolute(ROOT + "/scripts")
			and not DirAccess.dir_exists_absolute(ROOT + "/tmp"))
	_check("off is off: the session runs on the plain subtitles", comp.session != null and not comp.session_prepared)
	await _close()


func _test_prepared_and_start() -> void:
	comp.set_setting("prepare", true)
	prep.finish_now = false
	await _open_and_wait("preparing")
	_check("held: the gate is getting ready (%s)" % [comp.gate], not comp.gate.is_empty()
			and comp.gate["state"] == "preparing")
	_check("held: the film is paused at its start", not main.player.is_playing())
	for i in 60:
		await process_frame
		if str(comp.gate.get("stage", "")) == "listening":
			break
	_check("progress: in plain words with the per cent (%s)" % comp.gate_text(),
			comp.gate_text() == "Getting ready: listening to the programme, 40 %")
	_check("progress: shown as a toast without the panel (%s)" % _toast_text(), _toast_text().begins_with(
			"Getting ready:"))
	_check("the request: the subtitle lines numbered, the file, the track, lumps", prep.requests.size() == 1
			and (prep.requests[0]["lines"] as Array).size() > 10 and int(prep.requests[0]["lines"][0]["n"]) == 1
			and str(prep.requests[0]["media_path"]) == video and (prep.requests[0]["lumps"] as Array).size() == 1)
	prep.finish_now = true
	await _open_wait_state("ready")
	_check("ready: Start offered, the film still held", comp.gate.get("state") == "ready" and not main.player.is_playing()
			and comp.gate_text().contains("Start"))
	_check("ready: the session is there, on the prepared script", comp.session != null and comp.session_prepared)
	if comp.session != null:
		_check("the session's subtitles carry the names and events",
				comp.session.subtitles.chunk(0.0, 30.0).contains("Margery: Who has been at my marrow?")
				and comp.session.subtitles.chunk(0.0, 30.0).contains("(big laugh)"))
	comp.gate_start()
	await _frames(3)
	_check("Start: the film plays and the gate is gone", main.player.is_playing() and comp.gate.is_empty())
	var key := str(comp._info.get("episode_key", ""))
	var saved := Store.new(ROOT + "/scripts").read(key)
	_check("the script is cached under the episode key, complete", not saved.is_empty() and bool(saved["complete"]))
	var rows: Array = Ledger.new(ROOT + "/ledger/").read_month(Ledger.month_of(Time.get_unix_time_from_system()))
	var prep_rows := rows.filter(func(r: Dictionary) -> bool: return r.get("call_type") == "prepare")
	_check("the ledger has the prepare call, priced, with audio and thinking", prep_rows.size() == 1
			and prep_rows[0]["provider"] == "google" and float(prep_rows[0]["cost"]) > 0.0
			and int(prep_rows[0]["audio"]) == 57600)
	_check("usage counts Google", int(comp.usage()["google"]["calls"]) == 1)
	var sid: String = comp.session.session_id if comp.session != null else ""
	await _close()
	_check("the session log says it ran on a prepared script", bool(_read_log(sid).get("prepared_script", false)))


func _open_wait_state(state: String) -> void:
	for i in 120:
		await process_frame
		if not comp.gate.is_empty() and str(comp.gate["state"]) == state:
			return


func _test_cache_instant() -> void:
	var before := prep.requests.size()
	preload("res://tests/companion_fixture.gd").adopt(main, video)
	var frames := 0
	for i in 120:
		await process_frame
		frames += 1
		if not comp.gate.is_empty() and str(comp.gate["state"]) == "ready":
			break
	_check("cache: ready with no preparation call (%d frames)" % frames, prep.requests.size() == before
			and comp.gate.get("state") == "ready")
	_check("cache: the session on the prepared script", comp.session_prepared)
	main.player.play()
	await _frames(2)
	_check("cache: the play button starts it", comp.gate.is_empty() and main.player.is_playing())
	await _close()


func _clear_cache() -> void:
	Store.new(ROOT + "/scripts").delete_all()


func _test_skip() -> void:
	_clear_cache()
	prep.finish_now = false
	await _open_and_wait("preparing")
	var id := prep.requests.size()
	await _frames(5)
	comp.gate_skip()
	await _frames(3)
	_check("skip: the film plays at once", main.player.is_playing() and comp.gate.is_empty())
	_check("skip: the preparation is stopped", prep.cancelled.has(id))
	for i in 120:
		await process_frame
		if comp.session != null:
			break
	_check("skip: the session runs on the plain subtitles", comp.session != null and not comp.session_prepared)
	await _frames(10)
	_check("skip: not run in the background", prep.requests.size() == id)
	await _close()


func _test_play_is_skip() -> void:
	_clear_cache()
	prep.finish_now = false
	await _open_and_wait("preparing")
	var id := prep.requests.size()
	main.player.play()
	await _frames(3)
	_check("play while getting ready is Skip", comp.gate.is_empty() and prep.cancelled.has(id)
			and main.player.is_playing())
	await _close()


func _test_no_ask() -> void:
	_clear_cache()
	comp.set_setting("ask_before_start", false)
	prep.finish_now = true
	await _open_and_wait("running")
	_check("ask_before_start off: the film starts by itself when ready", main.player.is_playing()
			and comp.gate.is_empty() and comp.session_prepared)
	comp.set_setting("ask_before_start", true)
	await _close()


func _test_failure() -> void:
	_clear_cache()
	prep.outcome = "network"
	prep.finish_now = true
	await _open_and_wait("ready")
	_check("failure: a line says so, and Start is offered (%s)" % comp.gate_text(),
			comp.gate_text().contains("Getting ready failed: Google could not be reached")
			and comp.gate_text().contains("Start"))
	_check("failure: the session runs on the plain subtitles", comp.session != null and not comp.session_prepared)
	comp.gate_start()
	await _frames(3)
	_check("failure: the film is playable", main.player.is_playing())
	prep.outcome = "ok"
	await _close()
	# No preparer at all (no key, or none for the provider): a line, and the film still starts.
	_clear_cache()
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else null
	await _open_and_wait("ready")
	_check("no preparer: a line and Start (%s)" % comp.gate_text(), comp.gate_text().contains("Getting ready failed")
			and comp.gate.get("state") == "ready")
	main.player.play()
	await _frames(3)
	_check("no preparer: the film plays", main.player.is_playing())
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else prep if job == "prepare" else Fake.new()
	await _close()


func _test_switched_off_midway() -> void:
	_clear_cache()
	prep.finish_now = false
	await _open_and_wait("preparing")
	var id := prep.requests.size()
	comp.set_setting("prepare", false)
	await _frames(3)
	_check("prepare switched off mid-way: the film plays, the preparation stops", main.player.is_playing()
			and comp.gate.is_empty() and prep.cancelled.has(id))
	await _close()
	comp.set_setting("prepare", true)
	# The companion itself off while getting ready: the film plays as it would have.
	await _open_and_wait("preparing")
	comp.set_enabled(false)
	await _frames(3)
	_check("companion off mid-way: the film plays", main.player.is_playing() and comp.gate.is_empty())
	await _close()
	comp.set_enabled(true)
	await _frames(2)


func _test_panel_buttons() -> void:
	_clear_cache()
	comp.set_setting("display", "panel")
	prep.finish_now = false
	await _open_and_wait("preparing")
	await _frames(5)
	var p: Node = comp.panel
	_check("panel: the getting-ready line shows with Skip", p != null and p.gate_shown() and p.gate_point("skip") != null
			and p.gate_point("start") == null)
	prep.finish_now = true
	await _open_wait_state("ready")
	await _frames(3)
	if p != null and p.can_show():
		p.active = true
		await _frames(3)
		var sp: Variant = p.gate_point("start")
		_check("panel: Start offered when ready", sp != null)
		if sp != null:
			_check("panel: the trigger on Start", comp.toast_click(sp) == "start")
		await _frames(3)
		_check("panel: Start played the film", main.player.is_playing() and comp.gate.is_empty()
				and not p.gate_shown())
	else:
		print("  (the panel cannot be placed here: its buttons are not pressed)")
		comp.gate_start()
	comp.set_setting("display", "toasts")
	await _close()


func _test_settings_commands() -> void:
	var st: Dictionary = comp.status_info()
	_check("status: prepare, ask_before_start, gate and the Google key", st.has("prepare") and st.has("gate")
			and st.has("ask_before_start") and (st["keys_set"] as Dictionary).has("google")
			and (st["jobs"] as Dictionary).has("prepare"))
	_check("status: the prepare job is Google's with Neon on offer", st["jobs"]["prepare"]["provider"] == "google")
	var list: Array = comp.script_store().list()
	_check("companion_scripts: listed without text", list.size() >= 1 and not str(list).contains("marrow"))
	_check("the prepare job offers only Google", Jobs.providers_for("prepare") == ["google"]
			and not Jobs.providers_for("companion").has("google"))
	_check("the prepare job's default thinking is medium", comp.jobs.job("prepare")["effort"] == "medium")
	_check("memory lists the prepared scripts with the notes", comp.memory_store().list_files().any(
			func(x: Dictionary) -> bool: return x["kind"] == "script"))


# --- Helpers ------------------------------------------------------------------------------------------------------

func _read_log(sid: String) -> Dictionary:
	var p := ROOT + "/sessions/" + sid + ".json"
	if not FileAccess.file_exists(p):
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return v if v is Dictionary else {}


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
