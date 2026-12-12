extends SceneTree

## The companion in the player (scripts/companion/companion.gd, ui/companion_toast.gd, ui/companion_row.gd) against
## the real main scene, with the fake provider injected through the factory (companion_jobs.gd test_factory), a
## stand-in recorder and a stand-in speech to text; no network. A playable pattern with a local media identity with the invented sitcom's subtitle file next to it. Covers: off means nothing made; no key gives the
## notice; a session starts from the subtitle file and a remark is shown at its time, placed clear of the screen's
## picture; seek; the voice route (only under its rule, the existing routes unchanged), pause and resume, the
## transcript; stop runs the wrap-up through the notes job and marks the log; an auth refusal; the factory's
## lookups; the programme details; the Notes view lists and deletes; every companion command; the whole programme
## mode (its system text both ways, its setting, command and mid-programme note).
## godot --headless --xr-mode off --path app --script res://tests/test_companion_feature.gd

const DevCommands := preload("res://scripts/dev/dev_commands.gd")
const CommandHost := preload("res://scripts/dev/command_host.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")
const Fake := preload("res://scripts/companion/companion_provider_fake.gd")
const Programme := preload("res://scripts/companion/companion_programme.gd")
const Companion := preload("res://scripts/companion/companion.gd")
const Transcriber := preload("res://scripts/voice/transcriber.gd")

const ROOT := "user://test_companion_feature"
const FIXTURE := "res://tests/fixtures/companion/allotment_s01e01.srt"


## Stands in for push_to_talk.gd: begin() and end(), the clip sent to the link as it would be.
class FakeRecorder extends RefCounted:
	var link: Object
	var recording := false
	var begins := 0

	func begin() -> bool:
		recording = true
		begins += 1
		return true

	func end() -> float:
		if not recording:
			return 0.0
		recording = false
		var wav := PackedByteArray()
		wav.resize(44 + 3200)
		link.send_event("voice_clip", {"wav_b64": Marshalls.raw_to_base64(wav)})
		return 1.0


## Stands in for companion_lookup.gd: one answer, with a source, on the next poll.
class FakeLookup extends RefCounted:
	signal answered(id: int, result: Dictionary)
	var asked: Array = []
	var _due: Array = []

	func ask(question: String, context: Dictionary, _model := "", _effort := "") -> int:
		asked.append([question, context])
		_due.append(asked.size())
		return asked.size()

	func poll() -> void:
		for id: int in _due.duplicate():
			_due.erase(id)
			answered.emit(id, {"ok": true, "error": "", "answer": "Dora Pilling plays Margery.",
				"sources": [{"title": "An Invented Guide", "url": "https://example.com/guide"}], "usage": {},
				"searches": 1, "model": "fake-lookup", "total_ms": 120})

	func cancel(_id: int) -> void:
		pass

	func provider_name() -> String:
		return "fake"


## Stands in for the whisper backend.
class FakeWhisper extends RefCounted:
	var text := "who is that"

	func ready() -> bool:
		return true

	func describe() -> String:
		return "fake"

	func transcribe(id: int, _pcm: PackedByteArray, _final: bool) -> bool:
		Transcriber.emit_done(id, text, true)
		return true


var _failures := 0
var _checks := 0
var main: Node3D
var comp: Node
var pos := 0.0
var playing := true
var companion_fake: Fake
var notes_fake: Fake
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
	comp.position_source = func() -> Array: return [pos, playing]
	# The toasts display throughout (the panel, the default, has its own test: test_companion_panel.gd).
	comp.set_setting("display", "toasts")
	video = ProjectSettings.globalize_path(ROOT + "/video/The Pargeters - S01E03 - The Marrow.mkv")
	var f := FileAccess.open(video, FileAccess.WRITE)
	f.store_string("not a video")
	f.close()
	var srt := FileAccess.get_file_as_bytes(FIXTURE)
	var s := FileAccess.open(video.get_basename() + ".en.srt", FileAccess.WRITE)
	s.store_buffer(srt)
	s.close()

	await _test_off()
	_test_programme()
	await _test_no_key()
	await _test_session()
	await _test_voice()
	await _test_lookups()
	await _test_stop_and_wrapup()
	await _test_notes_view()
	await _test_commands()
	await _test_switched_off()
	await _test_auth()
	await _test_whole_programme()
	await _test_handover()

	Jobs.test_factory = Callable()
	Transcriber.backend = null
	comp.set_enabled(false)
	Keys.set_root("user://")
	_remove(ROOT)
	main.queue_free()
	await _frames(2)
	print("test_companion_feature: %d checks, %s" % [_checks,
			"all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _open_programme() -> void:
	preload("res://tests/companion_fixture.gd").adopt(main, video)


func _test_handover() -> void:
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else notes_fake if job == "notes" else null
	comp.set_setting("whole_programme", true)
	comp.set_setting("prepare", true)
	comp.set_setting("seen_only", true)
	pos = 0.0
	_open_programme()
	for i in 200:
		await process_frame
		if comp.session != null:
			break
	_check("seen only skips preparation", comp.session != null and not comp.prepare_wanted() and comp.gate.is_empty())
	if comp.session == null:
		return
	var prompt := str(comp.session.system_blocks)
	_check("no programme metadata, full script or memory", "The Pargeters" not in prompt
			and "Who has been at my marrow" not in prompt and "Viewer grows marrows" not in prompt)
	var previous: Object = comp.session
	var row: Node = main.ui.ui.system.companion_row
	row.refresh()
	_check("whole script and audio controls locked", row._whole.disabled and row._prepare.disabled)
	row._dismiss.pressed.emit()
	_check("one click stops this programme only", comp.enabled and comp.session == null and not previous.active)
	_open_programme()
	await _frames(8)
	_check("dismissal survives a retry", comp.session == null)
	var original := video
	video = video.get_base_dir().path_join("Next episode.mkv")
	DirAccess.copy_absolute(original, video)
	DirAccess.copy_absolute(original.get_basename() + ".en.srt", video.get_basename() + ".en.srt")
	_open_programme()
	for i in 200:
		await process_frame
		if comp.session != null:
			break
	_check("gapless adoption starts a new conversation", comp.session != null and comp.session != previous
			and comp.dismissed_path == "" and comp._path == video)
	var second: Object = comp.session
	video = original
	_open_programme()
	await _frames(30)
	_check("handover retires previous session", second != null and not second.active and comp.session != second)
	main.close_media()
	await _frames(3)


func _test_off() -> void:
	_check("off by default", not comp.enabled and comp.status == "off")
	_open_programme()
	await _frames(20)
	_check("off: no session, no toast, no store made", comp.session == null and comp.toast == null
			and comp._memory == null and comp._ledger == null)
	_check("off: no files written", not DirAccess.dir_exists_absolute(ROOT + "/memory")
			and not DirAccess.dir_exists_absolute(ROOT + "/sessions"))
	main.close_media()
	await _frames(2)


func _test_programme() -> void:
	var c := Programme.clean_name("The.Pargeters.S01E03.The.Marrow.1080p.WEB-DL.x264.mkv")  # An invented name. privacy-check: allow
	_check("file name: show, title, numbers (%s)" % [c], c["show"] == "The Pargeters" and c["title"] == "The Marrow"
			and c["series"] == 1 and c["episode"] == 3)
	var d := Programme.describe(video)
	_check("outside the library: the file name is all that is known", d["known"] == "file name"
			and str(d["programme"]).contains("Only the file name is known") and d["show_key"] == "pargeters")
	var film := Programme.describe("/films/A Quiet Field (1987) [remux].mkv")
	_check("a film is its own show", film["film"] and str(film["show_title"]).contains("A Quiet Field"))
	var filled := Companion.fill_prompt("{{viewer_memory}}|{{show_memory}}|{{programme_details}}|{{episode_digest}}",
			{"viewer_memory": "v", "show_memory": "s", "episode_digest": "e"}, {"programme": "p"})
	_check("the four placeholders filled", filled == "v|s|p|e")


func _test_no_key() -> void:
	comp.set_enabled(true)
	_check("on", comp.enabled and bool(main.settings.get_value("companion", "enabled", false)))
	_open_programme()
	await _frames(20)
	_check("no key: the notice names the PC app's API keys group (%s)" % comp.status, comp.status == "no_key"
			and comp.toast != null and str(comp.toast.current.get("text", "")).contains("\"API keys\"")
			and comp.session == null)
	main.close_media()
	await _frames(2)


func _test_session() -> void:
	companion_fake = Fake.new()
	notes_fake = Fake.new()
	companion_fake.responder = func(req: Dictionary) -> Dictionary:
		var last := str((req["turns"] as Array)[-1]["text"])
		if last.contains("<lookup_answer"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"Looked it up: Dora Pilling.\"}"], "first_ms": 0}
		if last.contains("<viewer_said"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"That is Margery.\"}"], "first_ms": 0}
		if (req["turns"] as Array).size() == 1:
			return {"lines": ["{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:00:10.0\",\"text\":\"Somebody has "
					+ "been at that marrow.\",\"priority\":2}"], "first_ms": 0, "between_ms": 0, "tail_ms": 0}
		return {"lines": [], "first_ms": 0, "tail_ms": 0}
	notes_fake.responder = func(_req: Dictionary) -> Dictionary:
		return {"lines": [
			"{\"type\":\"memory\",\"op\":\"add\",\"file\":\"viewer\",\"text\":\"Viewer grows marrows.\"}"],
			"first_ms": 0, "tail_ms": 0}
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else notes_fake if job == "notes" else null
	pos = 5.0
	_open_programme()
	for i in 120:
		await process_frame
		if comp.status == "running":
			break
	_check("a session starts from the subtitle file (%s)" % comp.status, comp.status == "running"
			and comp.session != null)
	await _frames(10)
	_check("the first call went out", companion_fake.requests.size() >= 1)
	if not companion_fake.requests.is_empty():
		var sys: String = "\n".join(companion_fake.requests[0]["system"])
		_check("the system text carries the programme and no placeholder", sys.contains("The Pargeters")
				and not sys.contains("{{"))
	# The film reaches the remark's time.
	# (A dialogue line runs to 11.3 s: the remark is nudged into the silence after it.)
	var shown: Dictionary = {}
	for t in [6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 11.5, 12.0, 12.5, 13.0]:
		pos = t
		await _frames(3)
		shown = comp.toast.current if comp.toast != null else {}
		if shown.get("kind") == "remark":
			break
	_check("the remark is shown at its time (%s)" % [shown], str(shown.get("text", "")).contains("marrow")
			and shown.get("kind") == "remark")
	_check("the toast has Good one and Shush on a remark", comp.toast.button_point("good") != null
			and comp.toast.button_point("shush") != null)
	var head: Vector3 = main.camera.global_position
	_check("placed below the gaze", comp.toast.global_position.y < head.y)
	_check("not over the screen's picture", not comp.toast._covers_picture(comp.toast.global_transform, head))
	# Good one through the laser's click.
	var gp: Variant = comp.toast.button_point("good")
	if gp != null:
		await _frames(1)
		comp.toast_click(comp.toast.button_point("good"))
	await _frames(2)
	_check("Good one goes to the session as feedback", _log_has("feedback"))
	# Seek forward: the skipped subtitles go in the next call, marked.
	var before := companion_fake.requests.size()
	main.player.seeked.emit(200.0)
	pos = 200.0
	await _frames(10)
	var skipped := false
	for r: Dictionary in companion_fake.requests.slice(before):
		skipped = skipped or str(r["turns"][-1]["text"]).contains("skipped=\"true\"")
	_check("seek forward: the skipped subtitles sent as skipped", skipped)


func _test_voice() -> void:
	var rec := FakeRecorder.new()
	rec.link = comp
	comp.recorder = rec
	Transcriber.backend = FakeWhisper.new()
	var ui: Node = main.ui
	_check("voice: the companion takes B with nothing selected and no voice target (%s)" % ui.voice_route(),
			ui.voice_target() == null and ui.voice_route() == "companion")
	main.player.play()
	await _frames(1)
	var before := companion_fake.requests.size()
	ui.on_bumper(ui.pointer_hand, true)
	_check("voice: recording", rec.recording)
	await create_timer(0.45).timeout
	_check("voice: the film paused once the press is longer than a tap", not main.player.is_playing())
	ui.on_bumper(ui.pointer_hand, false)
	await _frames(6)
	_check("voice: the film plays again", main.player.is_playing())
	_check("voice: the transcript toast (%s)" % [comp.toast.current], _log_has("viewer"))
	var asked := false
	for i in 30:
		await process_frame
		for r: Dictionary in companion_fake.requests.slice(before):
			asked = asked or str(r["turns"][-1]["text"]).contains("who is that")
		if asked:
			break
	_check("voice: the question went to the model", asked)
	# A tap: no pause, no notice, nothing asked.
	var n := companion_fake.requests.size()
	ui.on_bumper(ui.pointer_hand, true)
	ui.on_bumper(ui.pointer_hand, false)
	await _frames(3)
	_check("a tap of B is not a question", main.player.is_playing())
	# The rule: off, or no session, the route is what it was.
	comp.enabled = false
	_check("voice: with the companion off, the route as before (%s)" % ui.voice_route(), ui.voice_route() == "before")
	comp.enabled = true
	# A voice target chosen: it keeps the press unless the viewer chose the companion.
	main.settings.set_value("assistant", "voice_to", "companion")
	_check("voice: the viewer's choice of the companion holds", ui.voice_route() == "companion")
	main.settings.set_value("assistant", "voice_to", null)
	_check("talk hand is the pointer while the companion listens", ui.talk_hand() == ui.pointer_hand)
	n = n


## lookup_wanted (the session's gate is its own, test_companion_session.gd) -> the lookup job -> lookup_answer, the
## ledger, and the sources under the reply; with no lookup service, the "unavailable" answer goes to the model.
func _test_lookups() -> void:
	var lookup := FakeLookup.new()
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else notes_fake if job == "notes" else lookup
	comp._lookup = null
	# The reply on show holds the next toast until it goes (the scheduler's rule): Dismiss it.
	var gone := str(comp.toast.current.get("id", ""))
	if comp.toast.is_showing():
		comp.toast.press("dismiss")
	_check("Dismiss frees the session's toast slot (%s)" % gone,
			str(comp.session.scheduler.current().get("id", "")) != gone)
	var before := companion_fake.requests.size()
	comp._on_lookup_wanted("Who plays Margery?")
	_check("lookup: asked with the programme as context", lookup.asked.size() == 1
			and str(lookup.asked[0][1].get("programme", "")).contains("Pargeters"))
	var replied := ""
	for i in 60:
		await create_timer(0.05).timeout
		if comp.toast != null and str(comp.toast.current.get("kind", "")) == "reply":
			replied = str(comp.toast.current["text"])
			if replied.contains("Dora"):
				break
	_check("lookup: the answer went to the model", companion_fake.requests.slice(before).any(
			func(r: Dictionary) -> bool: return str(r["turns"][-1]["text"]).contains("Dora Pilling plays")))
	_check("lookup: the reply shows the source title (%s)" % replied, replied.contains("Sources: An Invented Guide"))
	var month: Array = comp.ledger().read_month(comp.Ledger.month_of(Time.get_unix_time_from_system()))
	_check("lookup: in the ledger", month.any(func(r: Dictionary) -> bool: return r.get("call_type") == "lookup"))
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else notes_fake if job == "notes" else null
	comp._lookup = null
	before = companion_fake.requests.size()
	comp._on_lookup_wanted("Where was it filmed?")
	var told := false
	for i in 40:
		await process_frame
		told = companion_fake.requests.slice(before).any(func(r: Dictionary) -> bool:
			return str(r["turns"][-1]["text"]).contains("Lookups are unavailable"))
		if told:
			break
	_check("lookup: with none, the model is told lookups are unavailable", told)


func _test_stop_and_wrapup() -> void:
	var sid: String = comp.session.session_id
	main.close_media()
	_check("stop: the session ends", comp.session == null)
	for i in 60:
		await process_frame
		if not notes_fake.requests.is_empty() and _read_log(sid).get("wrapped_up", false):
			break
	_check("stop: the wrap-up went through the notes job", notes_fake.requests.size() >= 1
			and str(notes_fake.requests[0]["system"][0]).length() > 50)
	_check("stop: the log is marked wrapped up", bool(_read_log(sid).get("wrapped_up", false)))
	var files: Array = comp.memory_store().list_files()
	var noted := false
	for fl: Dictionary in files:
		for n: Dictionary in fl["notes"]:
			noted = noted or str(n["text"]).contains("marrows")
	_check("stop: the wrap-up's note is saved", noted)
	_check("the ledger has the wrap-up call", comp.usage().has("anthropic"))


func _test_notes_view() -> void:
	var row: Node = main.ui.ui.system.companion_row if main.ui != null else null
	if row == null:
		_check("the System tab has the companion section", false)
		return
	row.refresh()
	_check("the section shows while on", row._body.visible)
	row._notes_box.visible = true
	row._draw_notes()
	var label := _find_label(row._notes_box, "marrows")
	_check("Notes lists the note", label != null)
	if label != null:
		var del: Button = label.get_parent().get_child(1)
		del.pressed.emit()
		await _frames(2)
		_check("Delete removes it", _find_label(row._notes_box, "marrows") == null
				and not JSON.stringify(comp.memory_store().list_files()).contains("marrows"))


func _test_commands() -> void:
	for c: String in ["companion_status", "companion_settings", "companion_key_clear", "companion_notes",
			"companion_note_delete", "companion_notes_file_delete", "companion_notes_delete_everything",
			"companion_feedback"]:
		_check("%s registered with an assistant level" % c, DevCommands.has_command(c)
				and DevCommands.get_spec(c).has("assistant"))
	Keys.set_key("anthropic", "sk-test-0123456789abcdef-WXYZ")
	var r := await DevCommands.execute("companion_status", {}, true)
	_check("companion_status: never the key", r["ok"] and r["result"]["keys_set"]["anthropic"] == true
			and not JSON.stringify(r["result"]).contains("WXYZ"))
	r = await DevCommands.execute("companion_settings", {"chattiness": "quiet", "credit_anthropic": 50.0}, true)
	_check("companion_settings: applied", r["ok"] and comp.chattiness == "quiet" and is_equal_approx(comp.credit(
			"anthropic"), 50.0))
	(r["call"] as DevCommands.Call).undo.call()
	_check("companion_settings: undo", comp.chattiness == "talkative" and is_zero_approx(comp.credit("anthropic")))
	r = await DevCommands.execute("companion_settings", {"companion_model": "no-such-model"}, true)
	_check("companion_settings: an unknown model refused", not r["ok"])
	r = await DevCommands.execute("companion_settings", {"notes_effort": "medium"}, true)
	_check("companion_settings: an effort the provider offers", r["ok"]
			and comp.jobs.job("notes")["effort"] == "medium")
	(r["call"] as DevCommands.Call).undo.call()
	r = await DevCommands.execute("companion_settings", {}, true)
	_check("companion_settings: nothing to change refused", not r["ok"])
	r = await DevCommands.execute("companion_key_clear", {"provider": "anthropic"}, true)
	_check("companion_key_clear: cleared, no key in the reply", r["ok"] and not Keys.has_key("anthropic")
			and not JSON.stringify(r["result"]).contains("sk-"))
	var mem: Object = comp.memory_store()
	mem.apply({"op": "add", "file": "viewer", "text": "Viewer likes the theme tune."})
	r = await DevCommands.execute("companion_notes", {}, true)
	var txt := JSON.stringify(r.get("result", {}))
	_check("companion_notes: lists the files and ids but never the text", r["ok"] and txt.contains("\"viewer\"")
			and not txt.contains("theme tune"))
	var id := ""
	for fl: Dictionary in mem.list_files():
		if fl["kind"] == "viewer" and not (fl["notes"] as Array).is_empty():
			id = str(fl["notes"][-1]["id"])
	r = await DevCommands.execute("companion_note_delete", {"kind": "viewer", "id": id}, true)
	_check("companion_note_delete: gone", r["ok"] and not JSON.stringify(mem.list_files()).contains("theme tune"))
	(r["call"] as DevCommands.Call).undo.call()
	_check("companion_note_delete: undo puts it back", JSON.stringify(mem.list_files()).contains("theme tune"))
	r = await DevCommands.execute("companion_note_delete", {"kind": "viewer", "id": "m999"}, true)
	_check("companion_note_delete: an unknown id refused", not r["ok"])
	r = await DevCommands.execute("companion_notes_file_delete", {"kind": "viewer"}, true)
	_check("companion_notes_file_delete: the viewer file gone", r["ok"]
			and not FileAccess.file_exists(ROOT + "/memory/viewer.md"))
	r = await DevCommands.execute("companion_notes_delete_everything", {"confirm": false}, true)
	_check("companion_notes_delete_everything: refused without confirm", not r["ok"])
	r = await DevCommands.execute("companion_notes_delete_everything", {"confirm": true}, true)
	_check("companion_notes_delete_everything: done", r["ok"] and mem.list_files().is_empty()
			and (not DirAccess.dir_exists_absolute(ROOT + "/sessions")
			or DirAccess.get_files_at(ROOT + "/sessions").is_empty()))
	if comp.toast != null:
		comp.toast._target = 0.0
		comp.toast.visible = false
	r = await DevCommands.execute("companion_feedback", {"kind": "good"}, true)
	_check("companion_feedback: refused with no toast", not r["ok"])
	comp.notice("A notice")
	r = await DevCommands.execute("companion_feedback", {"kind": "good"}, true)
	_check("companion_feedback: good refused on a notice", not r["ok"])
	r = await DevCommands.execute("companion_feedback", {"kind": "dismiss"}, true)
	_check("companion_feedback: dismiss", r["ok"] and not comp.toast.is_showing())


## Off is off: switching it off mid-programme stops the session and nothing more goes to any provider, not even the
## wrap-up; the log waits for the catch-up when it is next on.
func _test_switched_off() -> void:
	pos = 5.0
	_open_programme()
	for i in 200:
		await process_frame
		if comp.session != null and not companion_fake.requests.is_empty():
			break
	_check("off: a session was running first", comp.session != null)
	var sid: String = comp.session.session_id if comp.session != null else ""
	await _frames(10)
	var calls := companion_fake.requests.size()
	var notes := notes_fake.requests.size()
	comp.set_enabled(false)
	for i in 90:
		pos += 0.5
		await process_frame
	_check("off: the session is gone and the status is off", comp.session == null and comp.status == "off")
	_check("off: no call to the companion's provider after the switch (%d, %d)" % [calls, companion_fake.requests.size()],
			companion_fake.requests.size() == calls)
	_check("off: no wrap-up call either (%d, %d)" % [notes, notes_fake.requests.size()],
			notes_fake.requests.size() == notes)
	_check("off: the log is left unmarked", sid != "" and not bool(_read_log(sid).get("wrapped_up", false)))
	_check("off: the voice is not the companion's", not comp.wants_talk())
	main.close_media()
	await _frames(3)
	_open_programme()
	for i in 60:
		pos += 0.5
		await process_frame
	_check("off: another file starts nothing and calls nothing", comp.session == null
			and companion_fake.requests.size() == calls and notes_fake.requests.size() == notes)
	main.close_media()
	await _frames(3)
	comp.set_enabled(true)
	for i in 120:
		await process_frame
		if bool(_read_log(sid).get("wrapped_up", false)):
			break
	_check("on again: the catch-up wraps the log up", bool(_read_log(sid).get("wrapped_up", false))
			and notes_fake.requests.size() > notes)


func _test_auth() -> void:
	Keys.set_key("anthropic", "sk-test-0123456789abcdef-AUTH")
	companion_fake.responder = func(_req: Dictionary) -> Dictionary:
		return {"lines": [], "first_ms": 0, "tail_ms": 0, "error": "auth", "status": 401}
	pos = 5.0
	_open_programme()
	for i in 120:
		await process_frame
		if comp.status == "refused":
			break
	_check("auth: the session goes off, refused (%s)" % comp.status, comp.status == "refused" and comp.session == null)
	_check("auth: enabled stays on", comp.enabled)
	main.close_media()
	await _frames(2)
	_open_programme()
	await _frames(20)
	_check("auth: the next programme shows the notice and does not start", comp.status == "refused"
			and str(comp.toast.current.get("text", "")).contains("refused"))
	main.close_media()
	Keys.set_key("anthropic", "sk-test-0123456789abcdef-NEW1")
	_open_programme()
	for i in 120:
		await process_frame
		if comp.status in ["running", "refused"]:
			break
	_check("auth: a new key and it tries again", comp.status != "refused" or comp.session != null)
	main.close_media()
	await _frames(5)
	# The factory's real path: lookups need the lookup script; without a test factory and with no key, null.
	Jobs.test_factory = Callable()
	Keys.clear("openai")
	_check("factory: no key, no lookup", comp.jobs.lookup_for() == null and comp.jobs.why_not("lookup") == "no_key")
	_check("factory: the providers are there", Jobs.implemented("anthropic", "companion")
			and Jobs.implemented("openai", "companion") and Jobs.implemented("openai", "lookup")
			and not Jobs.implemented("anthropic", "lookup"))
	Keys.set_key("openai", "sk-test-0123456789abcdef-LOOK")
	var l: Object = comp.jobs.lookup_for()
	_check("factory: a lookup with its key", l != null and l.has_method("ask"))
	Keys.clear("openai")
	Keys.clear("anthropic")


## "Knows the whole programme": off, the last section says the script is not given; switched on mid-programme, the
## status says it applies from the next; the next programme's system text holds every cue, and everything before
## the last section is byte-identical to the off text; the log says which; the command and its undo.
func _test_whole_programme() -> void:
	Keys.set_key("anthropic", "sk-test-0123456789abcdef-WHOL")
	companion_fake.responder = func(_req: Dictionary) -> Dictionary:
		return {"lines": ["{\"type\":\"none\"}"], "first_ms": 0, "tail_ms": 0}
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else notes_fake if job == "notes" else null
	var mark := "\n--- THE WHOLE PROGRAMME ---\n"
	var sys_off := await _whole_run()
	_check("whole off: the default, and the last section says it is not given", not bool(comp.setting(
			"whole_programme")) and sys_off.ends_with(mark + Companion.WHOLE_PROGRAMME_OFF + "\n")
			and sys_off.count(mark) == 1)
	_check("whole off: the log says so", comp.session != null and comp.session._log.get("whole_programme") == false)
	var r := await DevCommands.execute("companion_settings", {"whole_programme": true}, true)
	_check("companion_settings whole_programme: applied, pending in this programme", r["ok"]
			and bool(comp.setting("whole_programme")) and r["result"]["whole_programme"] == true
			and r["result"]["whole_programme_pending"] == true)
	var row: Node = main.ui.ui.system.companion_row if main.ui != null else null
	if row != null:
		row.refresh()
		_check("the status line says it applies from the next programme (%s)" % row._status.text,
				row._status.text.contains("from the next programme") and row._whole.button_pressed)
	main.close_media()
	await _frames(2)
	var sys_on := await _whole_run()
	# The notes differ between the two runs (the first one's wrap-up wrote some): the instructions are the same.
	var digest := "--- NOTES ABOUT THE VIEWER ---"
	_check("whole on: the instructions as in the run with it off", sys_on.find(digest) > 0
			and sys_on.substr(0, sys_on.find(digest)) == sys_off.substr(0, sys_off.find(digest)))
	var template := FileAccess.get_file_as_string(Companion.SYSTEM_PROMPT)
	var parts := {"viewer_memory": "v", "show_memory": "s", "episode_digest": "e"}
	var off_text := Companion.fill_prompt(template, parts, {"programme": "p"})
	var on_text := Companion.fill_prompt(template, parts, {"programme": "p"},
			Companion.whole_programme_text("intro", comp.session.subtitles))
	_check("whole on: with the same notes, everything before the last section byte-identical to off",
			on_text.find(mark) > 0 and on_text.substr(0, on_text.find(mark)) == off_text.substr(0, off_text.find(mark))
			and on_text.length() > off_text.length() + 1000)
	var subs: Object = comp.session.subtitles if comp.session != null else null
	_check("whole on: the paragraph, then every cue in chunk() format", subs != null
			and sys_on.contains("you know what is coming") and sys_on.contains(subs.chunk(-INF, INF))
			and sys_on.contains("[00:00:0") and not sys_on.contains(Companion.WHOLE_PROGRAMME_OFF))
	_check("whole on: the log says so, not pending", comp.session != null
			and comp.session._log.get("whole_programme") == true and not comp.whole_programme_pending())
	(r["call"] as DevCommands.Call).undo.call()
	_check("companion_settings whole_programme: undo (off again, pending)", not bool(comp.setting("whole_programme"))
			and comp.whole_programme_pending() and not main.settings.has_value("companion", "whole_programme"))
	var st := await DevCommands.execute("companion_status", {}, true)
	_check("companion_status reports it", st["ok"] and st["result"]["whole_programme"] == false)
	main.close_media()
	await _frames(5)
	Jobs.test_factory = Callable()
	Keys.clear("anthropic")


## Opens the video, waits for the session's first call, and gives that call's system text.
func _whole_run() -> String:
	var before := companion_fake.requests.size()
	pos = 5.0
	_open_programme()
	for i in 120:
		await process_frame
		if comp.status == "running" and companion_fake.requests.size() > before:
			break
	if companion_fake.requests.size() <= before:
		return ""
	return "\n".join(companion_fake.requests[before]["system"])


# --- Helpers ------------------------------------------------------------------------------------------------------

func _log_has(type: String) -> bool:
	if comp.session == null:
		return false
	for e: Dictionary in comp.session._log["events"]:
		if e["type"] == type:
			return true
	return false


func _read_log(sid: String) -> Dictionary:
	var p := ROOT + "/sessions/" + sid + ".json"
	if not FileAccess.file_exists(p):
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return v if v is Dictionary else {}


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
