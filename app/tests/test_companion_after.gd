extends SceneTree

## After the programme (docs/companion.md, "After the programme"): the session's end rule, the ended turn, the closing
## piece, the talk afterwards, play_next's gate, and the wrap-up's view of it, first against the session alone (the
## fake provider and a clock driven by hand), then in the real main scene with the fake provider through the factory
## (companion_jobs.gd test_factory), an invented library (tests/library_fixture.gd) and the invented sitcom's
## subtitles beside one of its episodes; no network. Covers: the end only once the last line was heard and the
## credits reached (plain subtitles: the last cue's end plus the margin; a prepared script: the music after the last
## spoken line), never after a seek past the last line or a stop in the middle, once per session; the ended turn with
## <programme_ended/> and <watch_next>, no subtitle turns after it; the closing piece shown and kept (a toast that
## stays; the panel's reply item with the flash); quiet holds the turn until the viewer speaks; talk after the end
## reaching the model with no film to pause; the session closing on the timeout, another file, closing the file and
## the switch; the wrap-up seeing the closing piece and the talk; <watch_next> with the library's titles and without
## (no path, no file name, no plot); play_next only at the viewer's word after the end, and the next file opening;
## off is off (no ended turn, no titles sent).
## godot --headless --xr-mode off --path app --script res://tests/test_companion_after.gd

const Session := preload("res://scripts/companion/companion_session.gd")
const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Fake := preload("res://scripts/companion/companion_provider_fake.gd")
const Ledger := preload("res://scripts/companion/companion_ledger.gd")
const Memory := preload("res://scripts/companion/companion_memory.gd")
const Wrapup := preload("res://scripts/companion/companion_wrapup.gd")
const WatchNext := preload("res://scripts/companion/companion_watch_next.gd")
const Lines := preload("res://scripts/companion/companion_lines.gd")
const DevCommands := preload("res://scripts/dev/dev_commands.gd")
const CommandHost := preload("res://scripts/dev/command_host.gd")
const Jobs := preload("res://scripts/companion/companion_jobs.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")
const Transcriber := preload("res://scripts/voice/transcriber.gd")
const LibraryIndex := preload("res://scripts/library/library_index.gd")
const LibraryFixture := preload("res://tests/library_fixture.gd")

const ROOT := "user://test_companion_after"
const SRT := "res://tests/fixtures/companion/allotment_s01e01.srt"
const UNIX0 := 1795000000.0
const CLOSING := "That last scene was the whole series in one shed.\\n\\nThe next one is waiting when you are."


## Stands in for push_to_talk.gd (as test_companion_feature.gd's).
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
	var text := "what should I watch next"

	func ready() -> bool:
		return true

	func describe() -> String:
		return "fake"

	func transcribe(id: int, _pcm: PackedByteArray, _final: bool) -> bool:
		Transcriber.emit_done(id, text, true)
		return true


var _failures := 0
var _checks := 0
var _ms := 0
var _subs: RefCounted
var main: Node3D
var comp: Node
var pos := 0.0
var playing := true
var companion_fake: Fake
var notes_fake: Fake
var lib := ""
var video := ""
var video2 := ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_remove(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT)
	_subs = Subtitles.new()
	_subs.load_file(SRT)
	_test_end_rule_plain()
	_test_end_rule_prepared()
	_test_no_end_after_a_seek_or_stop()
	_test_ended_turn_and_talk()
	_test_quiet()
	_test_after_programme_off()
	_test_lines_and_wrapup()
	await _test_in_player()
	_remove(ROOT)
	print("test_companion_after: %d checks, %s" % [_checks,
			"all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


# --- The session alone --------------------------------------------------------------------------------------------

func _clock() -> int:
	return _ms


func _unix() -> float:
	return UNIX0 + _ms / 1000.0


func _session(fake: RefCounted, subs: RefCounted, extra := {}) -> RefCounted:
	var settings := {"model": "claude-opus-5-5", "effort": "low", "chattiness": "talkative", "english": "British"}
	for k: String in extra.get("settings", {}):
		settings[k] = extra["settings"][k]
	return Session.new({"provider": fake, "subtitles": subs, "system_text": ["voice"], "settings": settings,
		"clock": _clock, "unix_clock": _unix, "ledger": Ledger.new(ROOT + "/ledger/"), "log_dir": ROOT + "/sessions/",
		"programme_info": {"show_key": "the-allotment", "show_title": "The Allotment", "title": "The Marrow",
			"episode_key": "e123", "series": 1, "episode": 1, "programme": "The Allotment 1x01.", "duration": 600.0}})


## Film and wall clock together, 100 ms a tick (film only when playing).
func _play(s: RefCounted, from: float, to: float, on := true) -> void:
	var steps := int(round((to - from) * 10.0))
	for k in steps + 1:
		s.tick(from + k * 0.1 if on else from, on)
		if k < steps:
			_ms += 100


func _fake_none() -> Fake:
	var f := Fake.new(_clock)
	f.responder = func(_r: Dictionary) -> Dictionary: return {"lines": ["{\"type\":\"none\"}"], "first_ms": 100,
		"tail_ms": 50}
	return f


func _test_end_rule_plain() -> void:
	var f := _fake_none()
	var s := _session(f, _subs)
	var over: Array = []
	s.programme_over.connect(func(at: float) -> void: over.append(at))
	var last: Dictionary = _subs.end_point()
	_check("end point: the last cue (%s)" % [last], is_equal_approx(float(last["end"]), 561.3)
			and float(last["music"]) == INF)
	s.tick(0.0, true)
	_ms += 100
	s.seek(550.0)
	_play(s, 550.0, 576.0)
	_check("plain: not over before the last cue's end plus the margin", over.is_empty() and not s.is_over())
	_play(s, 576.0, 577.0)
	_check("plain: over once the credits point is passed (%s)" % [over], over.size() == 1
			and float(over[0]) >= 561.3 + Session.CREDITS_AFTER_LAST - 0.01)
	_play(s, 577.0, 590.0)
	_check("plain: once per session", over.size() == 1 and s.is_over())
	_check("the log has programme_ended", _events(s, "programme_ended").size() == 1)
	s.stop()


func _test_end_rule_prepared() -> void:
	var script := {"speakers": [{"id": "s1", "name": "Margery", "description": "", "note": ""}],
		"lines": [{"n": 1, "start": 10.0, "end": 12.0, "original": "Hello.", "labelled": true,
			"parts": [{"speaker": "s1", "text": "Hello."}]},
			{"n": 2, "start": 50.0, "end": 52.0, "original": "Bye.", "labelled": true,
			"parts": [{"speaker": "s1", "text": "Bye."}]},
			{"n": 3, "start": 60.0, "end": 64.0, "original": "[THEME MUSIC]", "labelled": true, "parts": []}],
		"events": [{"line": 1, "at": "after", "type": "music_start", "text": "a sting"},
			{"line": 3, "at": "with", "type": "music_start", "text": "the theme"}]}
	var subs: RefCounted = Subtitles.from_script(script)
	var ep: Dictionary = subs.end_point()
	_check("prepared: the last spoken line, the music after it (%s)" % [ep], is_equal_approx(float(ep["end"]), 52.0)
			and is_equal_approx(float(ep["music"]), 60.0))
	var s := _session(_fake_none(), subs)
	var over: Array = []
	s.programme_over.connect(func(at: float) -> void: over.append(at))
	s.tick(0.0, true)
	_ms += 100
	s.seek(45.0)
	_play(s, 45.0, 62.5)
	_check("prepared: not over before the music plus its margin", over.is_empty())
	_play(s, 62.5, 63.5)
	_check("prepared: over at the music after the last line (%s)" % [over], over.size() == 1
			and float(over[0]) >= 60.0 + Session.CREDITS_AFTER_MUSIC - 0.01)
	s.stop()


func _test_no_end_after_a_seek_or_stop() -> void:
	var s := _session(_fake_none(), _subs)
	var over: Array = []
	s.programme_over.connect(func(at: float) -> void: over.append(at))
	s.tick(100.0, true)
	_ms += 100
	# A seek from the middle to past the last line: it was never heard.
	s.seek(570.0)
	_play(s, 570.0, 590.0)
	_check("a seek past the last line: never over", over.is_empty() and not s.is_over())
	_check("a seek past the last line: the player's end is not the programme's", not s.player_ended(595.0)
			and over.is_empty())
	s.stop()
	var s2 := _session(_fake_none(), _subs)
	s2.programme_over.connect(func(at: float) -> void: over.append(at))
	_play(s2, 100.0, 105.0)
	_check("a stop in the middle: no end", not s2.player_ended(105.0) and over.is_empty())
	s2.stop()
	# The player's end after the last line was heard: over at once (before the credits point).
	var s3 := _session(_fake_none(), _subs)
	s3.programme_over.connect(func(at: float) -> void: over.append(at))
	s3.tick(0.0, true)
	_ms += 100
	s3.seek(555.0)
	_play(s3, 555.0, 563.0)
	_check("heard to the end, then the player ended: over", s3.player_ended(563.0) and over.size() == 1
			and s3.is_over())
	_check("the player's end again: still once", s3.player_ended(563.0) and over.size() == 1)
	s3.stop()


func _test_ended_turn_and_talk() -> void:
	var f := Fake.new(_clock)
	f.responder = func(r: Dictionary) -> Dictionary:
		var last := str((r["turns"] as Array)[-1]["text"])
		if last.contains("<programme_ended"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"%s\"}" % CLOSING,
				"{\"type\":\"memory\",\"op\":\"add\",\"file\":\"viewer\",\"text\":\"Viewer loves sheds.\"}",
				"{\"type\":\"play_next\"}",
				"{\"type\":\"remark\",\"id\":\"r0099\",\"at\":\"00:09:40.0\",\"text\":\"Late.\",\"priority\":3}"],
				"first_ms": 100, "between_ms": 10, "tail_ms": 50}
		if last.contains("<viewer_said"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"Putting the next one on now.\"}",
				"{\"type\":\"play_next\"}"], "first_ms": 100, "between_ms": 10, "tail_ms": 50}
		return {"lines": ["{\"type\":\"none\"}"], "first_ms": 100, "tail_ms": 50}
	var s := _session(f, _subs)
	var shown: Array = []
	var nexts: Array = []
	var memory: Array = []
	s.toast_show.connect(func(t: Dictionary) -> void: shown.append(t))
	s.play_next_wanted.connect(func() -> void: nexts.append(true))
	s.memory_op.connect(func(op: Dictionary) -> void: memory.append(op))
	# play_next before the end, even at the viewer's word: dropped.
	s.tick(0.0, true)
	_ms += 100
	s.viewer_said("put the next one on", 0.0)
	_play(s, 0.0, 1.0)
	_check("play_next before the end: not acted on", nexts.is_empty())
	s.seek(555.0)
	_play(s, 555.0, 563.0)
	_check("ended: over at the player's end", s.player_ended(563.0))
	var before := f.requests.size()
	_play(s, 563.0, 564.0, false)
	_check("ended: nothing sent before the watch_next text is given", f.requests.size() == before)
	s.programme_ended(563.0, "Next episode of this series: The Allotment S01E02: Rain <b>Stops</b> Play.")
	_play(s, 563.0, 565.0, false)
	var ended_req: Dictionary = f.requests[before] if f.requests.size() > before else {}
	var text := str((ended_req.get("turns", [{}]) as Array)[-1].get("text", "")) if not ended_req.is_empty() else ""
	_check("the ended turn: <programme_ended at> and <watch_next>, escaped (%s)" % text,
			text.contains("<programme_ended at=\"00:09:23\"/>") and text.contains("<watch_next>\nNext episode")
			and text.contains("&lt;b&gt;Stops") and not text.contains("<subtitles")
			and not text.contains("<viewer_said"))
	var closing := shown.filter(func(t: Dictionary) -> bool: return bool(t.get("closing", false)))
	_check("the closing piece: a reply that stays (%s)" % [closing], closing.size() == 1
			and closing[0]["kind"] == "reply" and bool(closing[0].get("stays", false))
			and str(closing[0]["text"]).contains("\n\nThe next one"))
	_check("the closing piece in the log", _events(s, "closing").size() == 1)
	_check("the ended turn's response: no memory, no play_next, no remark (the gate)", memory.is_empty()
			and nexts.is_empty() and shown.all(func(t: Dictionary) -> bool: return t["kind"] != "remark"))
	# No more subtitle turns after the end, however long the film runs on.
	var n := f.requests.size()
	_play(s, 565.0, 640.0)
	_check("no subtitle turns after the end", f.requests.size() == n)
	# Talk afterwards: at once, with no subtitles.
	var idle_before: int = s.after_idle_ms()
	s.viewer_said("put the next one on", 600.0)
	_check("after_idle_ms starts again when the viewer speaks", s.after_idle_ms() < idle_before)
	_play(s, 600.0, 601.0, false)
	var q := str(f.requests[-1]["turns"][-1]["text"]) if f.requests.size() > n else ""
	_check("talk after the end reaches the model (%s)" % q, q.contains("<viewer_said") and not q.contains("<subtitles"))
	_check("play_next at the viewer's word after the end: acted on", nexts.size() == 1)
	var after := _events(s, "viewer").filter(func(e: Dictionary) -> bool: return bool(e.get("after", false)))
	_check("the talk afterwards is marked in the log", after.size() == 1 and _events(s, "reply").any(
			func(e: Dictionary) -> bool: return bool(e.get("after", false))) and _events(s, "play_next").size() == 1)
	var log: Dictionary = s.stop()
	var mem := Memory.new(ROOT + "/memory", ROOT + "/sessions")
	var user := Wrapup.new(mem).user_text(log)
	_check("the wrap-up sees the end, the closing piece and the talk afterwards", user.contains("the programme ended")
			and user.contains("companion's closing piece: That last scene") and user.contains("after the end, viewer "
			+ "said: put the next one on") and user.contains("after the end, companion replied: Putting"))


func _test_quiet() -> void:
	var f := _fake_none()
	var s := _session(f, _subs, {"settings": {"chattiness": "quiet"}})
	s.tick(0.0, true)
	_ms += 100
	s.seek(555.0)
	_play(s, 555.0, 563.0)
	s.player_ended(563.0)
	s.programme_ended(563.0, "Nothing is known about what comes next.")
	var n := f.requests.size()
	_play(s, 563.0, 600.0, false)
	_check("quiet: no closing piece unasked", f.requests.size() == n)
	s.viewer_said("well that was good", 563.0)
	_play(s, 563.0, 566.0, false)
	var texts: Array = f.requests.slice(n).map(func(r: Dictionary) -> String: return str(r["turns"][-1]["text"]))
	_check("quiet: the viewer speaks, the ended turn goes first, waiting, then their words (%s)" % [texts],
			texts.size() == 2 and str(texts[0]).contains("viewer_waiting=\"true\"") and str(texts[1]).contains(
			"well that was good") and not str(texts[0]).contains("well that was good"))
	s.stop()


func _test_after_programme_off() -> void:
	var s := _session(_fake_none(), _subs, {"settings": {"after_programme": false}})
	var over: Array = []
	s.programme_over.connect(func(at: float) -> void: over.append(at))
	s.tick(0.0, true)
	_ms += 100
	s.seek(555.0)
	_play(s, 555.0, 590.0)
	_check("after_programme off: never over", over.is_empty() and not s.player_ended(590.0))
	s.stop()


func _test_lines_and_wrapup() -> void:
	_check("play_next parses", Lines.parse("{\"type\":\"play_next\"}")["item"].get("type") == "play_next")
	# Outside the library: the queue's next file is the next episode by its name; named without its file name. (An
	# empty library of its own: never the machine's.)
	LibraryIndex.root_override = ProjectSettings.globalize_path(ROOT + "/EmptyLibrary")
	var cur :="/films/odd/The.Pargeters.S01E03.The.Marrow.1080p.mkv"
	var nxt := "/films/odd/The.Pargeters.S01E04.The.Shed.1080p.mkv"
	var d := WatchNext.read(cur, nxt, [{"path": "/films/odd/A.Quiet.Field.1987.mkv", "position": 1200.0,
		"duration": 5400.0}], false)
	var t := WatchNext.text(d, false, Callable())
	_check("outside the library, share off: the next episode by name, in the queue (%s)" % t,
			t.contains("The Pargeters S01E04: The Shed") and t.contains("play_next puts it on")
			and not t.contains("/") and not t.contains(".mkv") and not t.contains("1080p") and not t.contains("Quiet"))
	d = WatchNext.read(cur, "", [{"path": "/films/odd/A.Quiet.Field.1987.mkv", "position": 1200.0,
		"duration": 5400.0}], true)
	t = WatchNext.text(d, true, Callable())
	_check("share on: continue watching with minutes, nothing next in the queue (%s)" % t,
			t.contains("Continue watching") and t.contains("20 of 90 minutes") and t.contains("Nothing is next in the "
			+ "queue") and not t.contains("/") and not t.contains(".mkv"))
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
	comp.memory_root = ROOT + "/memory"
	comp.sessions_dir = ROOT + "/psessions"
	comp.ledger_dir = ROOT + "/pledger/"
	comp.scripts_dir = ROOT + "/scripts"
	comp.tmp_dir = ROOT + "/tmp"
	comp.position_source = func() -> Array: return [pos, playing]
	comp.set_setting("display", "toasts")
	lib = ProjectSettings.globalize_path(ROOT + "/Library")
	LibraryIndex.root_override = lib
	LibraryFixture.make(lib)
	var season := lib.path_join("TV Shows/Harbour Lights (2011)/Season 01")
	video = season.path_join("Harbour Lights - S01E01 - The Long Tide.mkv")
	video2 = season.path_join("Harbour Lights - S01E02 - Salt.mkv")
	for v: String in [video, video2]:
		var s := FileAccess.open(v.get_basename() + ".en.srt", FileAccess.WRITE)
		s.store_buffer(FileAccess.get_file_as_bytes(SRT))
		s.close()
	companion_fake = Fake.new()
	notes_fake = Fake.new()
	companion_fake.responder = func(r: Dictionary) -> Dictionary:
		var last := str((r["turns"] as Array)[-1]["text"])
		if last.contains("<programme_ended"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"%s\"}" % CLOSING], "first_ms": 0, "tail_ms": 0}
		if last.contains("put the next"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"Putting it on.\"}", "{\"type\":\"play_next\"}"],
				"first_ms": 0, "tail_ms": 0}
		if last.contains("<viewer_said"):
			return {"lines": ["{\"type\":\"reply\",\"text\":\"Try Night Ferry next.\"}"], "first_ms": 0, "tail_ms": 0}
		return {"lines": ["{\"type\":\"none\"}"], "first_ms": 0, "tail_ms": 0}
	notes_fake.responder = func(_r: Dictionary) -> Dictionary:
		return {"lines": ["{\"type\":\"none\"}"], "first_ms": 0, "tail_ms": 0}
	Jobs.test_factory = func(job: String) -> Object:
		return companion_fake if job == "companion" else notes_fake if job == "notes" else null
	Keys.set_key("anthropic", "sk-test-0123456789abcdef-AFTR")

	await _test_off_is_off()
	comp.set_enabled(true)
	await _test_closing_and_watch_next()
	await _test_talk_after_and_timeout()
	await _test_closes()
	await _test_share_off()
	await _test_play_next()
	await _test_panel_keeps_it()
	_test_settings()

	Jobs.test_factory = Callable()
	Transcriber.backend = null
	comp.set_enabled(false)
	Keys.clear("anthropic")
	Keys.set_root("user://")
	LibraryIndex.root_override = ""
	main.queue_free()
	await _frames(2)


## Opens the episode, plays it through its last line and ends it; waits for the closing piece's request.
func _watch_to_the_end() -> void:
	pos = 5.0
	playing = true
	main.open_path(video)
	for i in 200:
		await process_frame
		if comp.session != null and comp.status == "running":
			break
	pos = 556.0
	await _frames(3)
	while pos < 563.0:
		pos += 0.25
		await process_frame
	playing = false
	# The stand-in film does not stop by itself: as a real end leaves it.
	main.player.pause()
	main.player.ended.emit()
	for i in 200:
		await process_frame
		if _sent_ended():
			break
	await _frames(5)


func _sent_ended() -> bool:
	return companion_fake.requests.any(func(r: Dictionary) -> bool:
		return str(r["turns"][-1]["text"]).contains("<programme_ended"))


## The ended turn's <watch_next> text (between its tags), or "".
func _ended_text() -> String:
	for r: Dictionary in companion_fake.requests:
		var t := str(r["turns"][-1]["text"])
		var a := t.find("<watch_next>\n")
		var b := t.find("\n</watch_next>")
		if t.contains("<programme_ended") and a >= 0 and b > a:
			return t.substr(a + 13, b - a - 13)
	return ""


func _test_off_is_off() -> void:
	_check("off by default", not comp.enabled)
	pos = 556.0
	main.open_path(video)
	await _frames(10)
	main.player.ended.emit()
	await _frames(20)
	_check("off: no session, no ended turn, nothing sent", comp.session == null and companion_fake.requests.is_empty())
	main.close_media()
	await _frames(3)


func _test_closing_and_watch_next() -> void:
	await _watch_to_the_end()
	_check("the session stays open after the end", comp.session != null and comp.session.is_over()
			and comp.status == "running")
	var t := _ended_text()
	_check("the ended turn went (%d requests)" % companion_fake.requests.size(), t != "")
	_check("watch_next: the next episode, in the library and next in the queue (%s)" % t,
			t.contains("Next episode of this series: Harbour Lights S01E02: Salt") and t.contains("next in the queue"))
	_check("watch_next: the library's shows and films with years", t.contains("show: Night Ferry (2018)")
			and t.contains("film: Quiet Water (2019)") and t.contains("film: The Long Weekend (1987)"))
	_check("watch_next: no path, no file name, no plot", not t.contains(lib) and not t.contains("/")
			and not t.contains(".mkv") and not t.contains("lamp room") and not t.contains("TV Shows"))
	_check("the closing piece shows as a toast that stays (%s)" % [comp.toast.current if comp.toast else {}],
			comp.toast != null and str(comp.toast.current.get("text", "")).contains("whole series")
			and comp.toast._left == INF)
	await create_timer(0.3).timeout
	_check("the closing piece is still there", comp.toast.is_showing()
			and str(comp.toast.current.get("text", "")).contains("whole series"))
	var st := await DevCommands.execute("companion_status", {}, true)
	_check("companion_status: programme_over", st["ok"] and st["result"]["programme_over"] == true)


func _test_talk_after_and_timeout() -> void:
	var rec := FakeRecorder.new()
	rec.link = comp
	comp.recorder = rec
	Transcriber.backend = FakeWhisper.new()
	_check("the companion still takes the talk button after the end", comp.wants_talk())
	var n := companion_fake.requests.size()
	comp.on_talk(true)
	await create_timer(0.4).timeout
	_check("talking after the end: no film to pause or play", not main.player.is_playing())
	comp.on_talk(false)
	var asked := ""
	for i in 60:
		await process_frame
		for r: Dictionary in companion_fake.requests.slice(n):
			if str(r["turns"][-1]["text"]).contains("what should I watch next"):
				asked = str(r["turns"][-1]["text"])
		if asked != "":
			break
	_check("talk after the end reaches the model, no subtitles (%s)" % asked, asked != ""
			and not asked.contains("<subtitles"))
	await _frames(5)
	_check("the film still not playing", not main.player.is_playing())
	var sid: String = comp.session.session_id
	var notes_before := notes_fake.requests.size()
	comp.after_limit_ms = 200
	await create_timer(0.4).timeout
	await _frames(3)
	_check("the timeout closes the session", comp.session == null)
	for i in 60:
		await process_frame
		if notes_fake.requests.size() > notes_before:
			break
	var user := str(notes_fake.requests[-1]["turns"][0]["text"]) if notes_fake.requests.size() > notes_before else ""
	_check("the wrap-up sees the closing piece and the talk afterwards", user.contains("closing piece: That last scene")
			and user.contains("after the end, viewer said: what should I watch next")
			and user.contains("after the end, companion replied: Try Night Ferry"))
	_check("the log says the programme ended", _read_log(sid).get("events", []).any(func(e: Dictionary) -> bool:
			return e["type"] == "programme_ended"))
	comp.after_limit_ms = comp.AFTER_MINUTES * 60 * 1000
	main.close_media()
	await _frames(3)


func _test_closes() -> void:
	# Another file opens.
	await _watch_to_the_end()
	var s1: RefCounted = comp.session
	main.open_path(video2)
	await _frames(5)
	_check("another file: the old session closes", comp.session != s1 and s1 != null and not s1.active)
	main.close_media()
	await _frames(3)
	# The file is closed.
	await _watch_to_the_end()
	_check("over before closing", comp.session != null and comp.session.is_over())
	main.close_media()
	await _frames(3)
	_check("the file closed: the session closes", comp.session == null)
	# The switch.
	await _watch_to_the_end()
	var calls := companion_fake.requests.size()
	comp.set_enabled(false)
	await _frames(10)
	_check("switched off after the end: closed, nothing more sent", comp.session == null
			and companion_fake.requests.size() == calls)
	comp.set_enabled(true)
	main.close_media()
	await _frames(3)


func _test_share_off() -> void:
	comp.set_setting("share_library_titles", false)
	companion_fake.requests.clear()
	await _watch_to_the_end()
	var t := _ended_text()
	_check("share off: only the next episode (%s)" % t, t.contains("Next episode of this series: Harbour Lights S01E02")
			and not t.contains("Night Ferry") and not t.contains("Quiet Water") and not t.contains("In the library")
			and not t.contains("/") and not t.contains(".mkv"))
	comp.set_setting("share_library_titles", true)
	main.close_media()
	await _frames(3)


func _test_play_next() -> void:
	comp.play_next_delay_ms = 50
	await _watch_to_the_end()
	comp.session.viewer_said("put the next one on", pos)
	for i in 120:
		await process_frame
		if str(main.current_path) == video2:
			break
	_check("play_next: the next file in the queue opens (%s)" % str(main.current_path).get_file(),
			str(main.current_path) == video2)
	main.close_media()
	await _frames(3)
	# With nothing next in the queue: a notice, nothing opens.
	main.open_path(video)
	for i in 200:
		await process_frame
		if comp.session != null:
			break
	main.playlist.assign([video])
	main.playlist_index = 0
	comp._on_play_next()
	await _frames(2)
	_check("play_next with nothing next: a notice", str(main.current_path) == video and comp.toast != null
			and str(comp.toast.current.get("text", "")).contains("Nothing is next"))
	main.close_media()
	await _frames(3)


func _test_panel_keeps_it() -> void:
	comp.set_setting("display", "panel")
	await _watch_to_the_end()
	var items: Array = comp.panel.items if comp.panel != null else []
	var found := items.filter(func(it: Dictionary) -> bool:
		return it["kind"] == "reply" and str(it["text"]).contains("whole series"))
	_check("panel: the closing piece is a reply item that stays", found.size() == 1)
	_check("panel: with the gentle flash", comp.panel != null and comp.panel.flash_left > 0.0)
	comp.set_setting("display", "toasts")
	main.close_media()
	await _frames(3)


func _test_settings() -> void:
	_check("the settings' defaults", comp.setting("after_programme") == true
			and comp.setting("share_library_titles") == true and comp.setting("script_sidecars") == true)
	var row: Node = main.ui.ui.system.companion_row if main.ui != null else null
	if row != null:
		row.refresh()
		_check("the settings show Talk it over and the library line", row._after.button_pressed
				and row._library_titles.visible and _find_label(row, "the titles in your library go to the model "
				+ "provider") != null)


# --- Helpers ------------------------------------------------------------------------------------------------------

func _events(s: RefCounted, type: String) -> Array:
	return (s._log["events"] as Array).filter(func(e: Dictionary) -> bool: return e["type"] == type)


func _read_log(sid: String) -> Dictionary:
	var p := ROOT + "/psessions/" + sid + ".json"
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
