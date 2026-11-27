extends SceneTree

## The companion's memory store (scripts/companion/companion_memory.gd; docs/companion-memory.md): the note format and
## hand-edited files (no ids, reordered, repeated ids, a heading and sheet, Windows line endings, emoji, a BOM); every
## operation and every refusal; ids never reused; show keys of awkward titles; episode keys (same content under
## another name, one changed byte at either end, a URL, a 4 GB sparse file and its timing); episode records and the
## re-encode pick-up; the prompt parts with zero, one and three earlier viewings; listing and deleting; delete
## everything leaving only the ledger; corrupt files set aside. Wrap-up, catch-up and tidying:
## test_companion_memory_wrapup.gd.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_memory.gd

const Memory := preload("res://scripts/companion/companion_memory.gd")

const BASE := "user://test_companion_memory"
const FIX := "res://tests/fixtures/companion_memory"

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func _fresh() -> Memory:
	Memory._remove_tree(BASE)
	DirAccess.make_dir_recursive_absolute(BASE)
	return Memory.new(BASE.path_join("memory"), BASE.path_join("sessions"))


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _run() -> void:
	_format()
	_operations()
	_show_keys()
	_episode_keys()
	_records_and_prompt()
	_listing_and_deleting()
	_corrupt()
	Memory._remove_tree(BASE)
	print("test_companion_memory: %d checks, %s" % [_checks,
		"all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _format() -> void:
	var m := _fresh()
	# A round trip of a clean file is exact.
	var clean := "# Viewer\n\n- [m001] Likes dry remarks.\n- [m003] Prefers fewer remarks in monologues.\n" \
		+ "<!-- next id: m005 -->\n"
	var doc := Memory.parse_md(clean)
	_check("a clean file parses unchanged", not doc["changed"] and doc["next"] == 5 and Memory.note_count(doc) == 2)
	_check("a clean file renders back exactly", Memory.render_md(doc) == clean)
	_check("the prompt copy has no marker", not Memory.render_md(doc, false).contains("next id"))
	# The hand-edited fixture, with Windows line endings and a BOM.
	var hand := FileAccess.get_file_as_string(FIX.path_join("show_hand_edited.md"))
	var crlf := "﻿" + hand.replace("\n", "\r\n")
	var path := m.path_for("show", "pargeters")
	_write(path, crlf)
	doc = m.load_doc("show", "pargeters")
	var notes := Memory.notes_of(doc)
	var ids := notes.map(func(n: Dictionary) -> String: return n["id"])
	_check("hand-edited: five notes in file order (%s)" % [ids], ids.size() == 5)
	_check("hand-edited: kept ids stay, in their order", ids[0] == "m004" and ids[1] == "m002")
	_check("hand-edited: a note with no id and a repeated id get the next free numbers (%s)" % [ids],
		ids[2] == "m005" and ids[3] == "m006" and ids[4] == "m007")
	_check("hand-edited: the emoji survives", str(notes[1]["text"]).ends_with("🎉"))
	var after := FileAccess.get_file_as_string(path)
	_check("hand-edited: the file was rewritten with the ids", after.contains("- [m005] Viewer asked who plays")
		and after.contains("- [m007] added by hand, no id either"))
	_check("hand-edited: no CR, no BOM after the rewrite", not after.contains("\r") and not after.begins_with("﻿"))
	_check("hand-edited: the heading, the sheet and its * bullet are kept as they were",
		after.begins_with("# The Pargeters\n\nA builders' yard sitcom")
		and after.contains("\n* Running joke: the cement"))
	_check("hand-edited: the blank line between notes is kept", after.contains("underrated.\n\n- [m007]"))
	_check("hand-edited: the marker holds the next id", after.contains("<!-- next id: m008 -->"))
	var again := m.load_doc("show", "pargeters")
	_check("a second read changes nothing", not again["changed"] and Memory.render_md(again) == after)
	# Ids written short are normalised; an id with text missing is not a note.
	var odd := Memory.parse_md("- [m7] short id\n- [m009]\n")
	_check("[m7] reads as m007; '- [m009]' with no text is a new note", Memory.notes_of(odd)[0]["id"] == "m007"
		and Memory.note_count(odd) == 2 and odd["changed"])


func _operations() -> void:
	var m := _fresh()
	m.set_show("pargeters", "The Pargeters")
	var r := m.apply({"type": "memory", "op": "add", "file": "viewer", "text": "Likes dry remarks."})
	_check("add to viewer: ok, m001", r["ok"] and r["id"] == "m001" and r["file"] == "viewer"
		and r["text"] == "Likes dry remarks.")
	r = m.apply({"op": "add", "file": "viewer", "text": "Second note.\nWith a line break."})
	_check("add: m002, line break flattened", r["ok"] and r["id"] == "m002"
		and r["text"] == "Second note. With a line break.")
	r = m.apply({"op": "add", "file": "show", "text": "Viewer thinks series 2 is the best one."})
	_check("add to the current show: m001 there", r["ok"] and r["id"] == "m001")
	var show_text := FileAccess.get_file_as_string(m.path_for("show", "pargeters"))
	_check("a new show file starts with the show's title", show_text.begins_with("# The Pargeters\n\n- [m001]"))
	r = m.apply({"op": "replace", "file": "viewer", "id": "m001", "text": "Likes very dry remarks."})
	_check("replace: ok, same id", r["ok"] and r["id"] == "m001" and r["text"] == "Likes very dry remarks.")
	r = m.apply({"op": "replace", "file": "viewer", "id": "m1", "text": "Short id form."})
	_check("replace with id m1 finds m001", r["ok"] and r["id"] == "m001")
	r = m.apply({"op": "remove", "file": "viewer", "id": "m002"})
	_check("remove: ok, returns the removed text", r["ok"] and r["id"] == "m002"
		and r["text"] == "Second note. With a line break.")
	r = m.apply({"op": "add", "file": "viewer", "text": "Third."})
	_check("ids never reused: after removing m002 the next is m003", r["ok"] and r["id"] == "m003")
	m.apply({"op": "remove", "file": "viewer", "id": "m003"})
	var m2 := Memory.new(BASE.path_join("memory"), BASE.path_join("sessions"))
	r = m2.apply({"op": "add", "file": "viewer", "text": "Fourth."})
	_check("ids never reused, even when the highest was removed and the store is new (%s)" % r["id"],
		r["ok"] and r["id"] == "m004")
	r = m.apply({"op": "add", "file": "show", "text": "Other show."}, "another-show")
	_check("an explicit show key writes to that show", r["ok"] and FileAccess.file_exists(m.path_for("show",
		"another-show")))
	# Refusals: each changes nothing.
	var before_v := FileAccess.get_file_as_string(m.path_for("viewer"))
	var before_s := FileAccess.get_file_as_string(m.path_for("show", "pargeters"))
	var refusals := [
		[{"op": "rename", "file": "viewer", "text": "x"}, "unknown operation"],
		[{"file": "viewer", "text": "x"}, "unknown operation"],
		[{"op": "add", "file": "diary", "text": "x"}, "unknown file"],
		[{"op": "add", "file": "episode", "text": "x"}, "unknown file"],
		[{"op": "add", "file": "viewer"}, "no text"],
		[{"op": "add", "file": "viewer", "text": 42}, "no text"],
		[{"op": "add", "file": "viewer", "text": "   \n "}, "empty text"],
		[{"op": "add", "file": "viewer", "text": "x".repeat(401)}, "text longer than 400 characters"],
		[{"op": "replace", "file": "viewer", "id": "m099", "text": "x"}, "unknown id"],
		[{"op": "replace", "file": "viewer", "id": "m002", "text": "x"}, "unknown id"],
		[{"op": "replace", "file": "viewer", "text": "x"}, "unknown id"],
		[{"op": "replace", "file": "viewer", "id": "m001", "text": ""}, "empty text"],
		[{"op": "remove", "file": "show", "id": "m777"}, "unknown id"],
		[{"op": "remove", "file": "show", "id": "zz"}, "unknown id"],
	]
	for case: Array in refusals:
		r = m.apply(case[0])
		_check("refused (%s): %s" % [case[1], JSON.stringify(case[0]).left(60)], not r["ok"] and r["error"] == case[1])
	var no_show := Memory.new(BASE.path_join("memory"), BASE.path_join("sessions"))
	r = no_show.apply({"op": "add", "file": "show", "text": "x"})
	_check("refused: a show op with no current show", not r["ok"] and r["error"] == "no show to write to")
	r = no_show.apply({"op": "add", "file": "show", "text": "x"}, "../escape")
	_check("refused: a show key that climbs out", not r["ok"] and r["error"] == "no show to write to")
	_check("refusals changed nothing", FileAccess.get_file_as_string(m.path_for("viewer")) == before_v
		and FileAccess.get_file_as_string(m.path_for("show", "pargeters")) == before_s)
	_check("refusals are logged", m.refusals.size() == refusals.size())
	_check("400 characters exactly is accepted", m.apply({"op": "add", "file": "show", "text": "y".repeat(400)})["ok"])
	# The cap on notes a file.
	var full := _fresh()
	for i in Memory.MAX_NOTES:
		full.apply({"op": "add", "file": "viewer", "text": "Note %d." % i})
	r = full.apply({"op": "add", "file": "viewer", "text": "One too many."})
	_check("refused: the file already has MAX_NOTES", not r["ok"] and r["error"].begins_with("file already has"))
	_check("but a replace in a full file works", full.apply({"op": "replace", "file": "viewer", "id": "m001",
		"text": "Changed."})["ok"])
	_check("no .tmp files left behind", not Array(DirAccess.get_files_at(BASE.path_join("memory"))).any(
		func(n: String) -> bool: return n.ends_with(".tmp")))
	if OS.get_name() == "Linux":
		var out := []
		OS.execute("stat", ["-c", "%a", ProjectSettings.globalize_path(full.path_for("viewer"))], out)
		var dir_out := []
		OS.execute("stat", ["-c", "%a", ProjectSettings.globalize_path(BASE.path_join("memory"))], dir_out)
		_check("the file is owner-only (%s), its folder too (%s)" % [str(out[0]).strip_edges(),
			str(dir_out[0]).strip_edges()], str(out[0]).strip_edges() == "600"
			and str(dir_out[0]).strip_edges() == "700")


func _show_keys() -> void:
	var cases := [
		["The Pargeters", "pargeters"],
		["Pargeters, The", "pargeters"],
		["  THE PARGETERS  ", "pargeters"],
		["A Touch of Mortar", "touch-of-mortar"],
		["An Hour in the Yard", "hour-in-the-yard"],
		["The", "the"],
		["Norman's Yard", "normans-yard"],
		["Norman’s Yard", "normans-yard"],
		["Bricks & Mortar", "bricks-and-mortar"],
		["Yard: The Return (1997)", "yard-the-return-1997"],
		["What?!/Why\\Not*", "what-why-not"],
		["Café Société", "café-société"],
		["Дом и двор", "дом-и-двор"],
		["工事現場", "工事現場"],
		["Yard 🎉 Party", "yard-party"],
		["CON", "con-show"],
		["", "untitled"],
	]
	for c: Array in cases:
		var k := Memory.show_key(c[0])
		_check("show key of %s is %s (got %s)" % [c[0], c[1], k], k == c[1])
	var emoji_only := Memory.show_key("🎉🎉")
	_check("a title of only emoji gets a hashed key (%s)" % emoji_only, emoji_only.begins_with("show-")
		and emoji_only.length() == 17 and emoji_only == Memory.show_key("🎉🎉"))
	_check("a very long title is cut to 80", Memory.show_key("word ".repeat(40)).length() <= 80)
	for c: Array in cases:
		_check("key %s is a safe file name" % c[1], Memory.safe_key(Memory.show_key(c[0])))


func _episode_keys() -> void:
	_fresh()
	var dir := BASE.path_join("keys")
	DirAccess.make_dir_recursive_absolute(dir)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1994
	var size := 12 * 1024 * 1024
	var bytes := PackedByteArray()
	bytes.resize(size)
	for i in range(0, size, 4096):
		bytes.encode_u32(i, rng.randi())
	var a := dir.path_join("Pargeters S01E03.mkv")
	var b := dir.path_join("renamed copy.mkv")
	_write_bytes(a, bytes)
	_write_bytes(b, bytes)
	var ka := Memory.episode_key(a)
	_check("a local file gets a strong key (%s)" % ka, ka.begins_with("e") and not Memory.is_weak_key(ka)
		and Memory.safe_key(ka))
	_check("the same content under another name has the same key", Memory.episode_key(b) == ka)
	_check("file:// form too", Memory.episode_key("file://" + ProjectSettings.globalize_path(b).uri_encode()
		.replace("%2F", "/")) == ka)
	var c := bytes.duplicate()
	c[1000] = c[1000] ^ 0xFF
	_write_bytes(b, c)
	_check("one byte changed in the first 4 MB: another key", Memory.episode_key(b) != ka)
	c = bytes.duplicate()
	c[size - 10] = c[size - 10] ^ 0xFF
	_write_bytes(b, c)
	_check("one byte changed in the last 4 MB: another key", Memory.episode_key(b) != ka)
	c = bytes.duplicate()
	c[size / 2] = c[size / 2] ^ 0xFF
	_write_bytes(b, c)
	_check("a byte changed in the middle (outside both spans) is not seen: same key", Memory.episode_key(b) == ka)
	c = bytes.duplicate()
	c.append(0)
	_write_bytes(b, c)
	_check("one byte longer: another key", Memory.episode_key(b) != ka)
	var small := dir.path_join("small.mkv")
	_write_bytes(small, "tiny".to_utf8_buffer())
	_check("a file under 8 MB is hashed whole", Memory.episode_key(small).begins_with("e4-"))
	var url := Memory.episode_key("smb://nas/films/x.mkv")
	_check("an smb:// path is weak (%s)" % url, Memory.is_weak_key(url)
		and url == Memory.weak_key("smb://nas/films/x.mkv"))
	_check("an https URL is weak", Memory.is_weak_key(Memory.episode_key("https://example.invalid/x.mp4")))
	_check("a missing file is weak", Memory.is_weak_key(Memory.episode_key(dir.path_join("missing.mkv"))))
	_check("weak keys differ by path", Memory.weak_key("smb://a/1.mkv") != Memory.weak_key("smb://a/2.mkv"))
	# A 4 GB sparse file: only 8 MB of it is read.
	var big := dir.path_join("big.mkv")
	var f := FileAccess.open(big, FileAccess.WRITE)
	var four_gb := 4 * 1024 * 1024 * 1024
	f.seek(four_gb - 1)
	f.store_8(1)
	f.close()
	var t0 := Time.get_ticks_usec()
	var kb := Memory.episode_key(big)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("episode key of a 4 GB sparse file: %.1f ms (%s)" % [ms, kb])
	_check("a 4 GB file's key has its size (%s)" % kb, kb.begins_with("e100000000-"))
	_check("and takes well under a second here (%.1f ms)" % ms, ms < 1000.0)
	DirAccess.remove_absolute(big)


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _viewing_log(n: int, key := "e1-test", series := 1, episode := 3) -> Dictionary:
	return {"id": "session-%d" % n, "started": 1795208400.0 + n * 86400.0, "show_key": "pargeters",
		"show_title": "The Pargeters", "episode_key": key, "series": series, "episode": episode,
		"position": 600.0 + n, "events": [
			{"type": "remark", "id": "r%04d" % n, "at": 60.0 * n, "text": "Remark of viewing %d." % n},
			{"type": "remark", "id": "r9999", "at": 70.0, "text": "Dropped, not shown.", "shown": false},
			{"type": "viewer", "at": 100.0, "text": "Question %d" % n},
			{"type": "lookup_answer", "at": 120.0, "question": "Who?", "answer": "Answer %d" % n}]}


func _records_and_prompt() -> void:
	var m := _fresh()
	var p := m.prompt_parts("pargeters", "e1-test")
	_check("zero viewings: every part says it is empty, none is ''", str(p["viewer_memory"]).begins_with("(No notes")
		and str(p["show_memory"]).begins_with("(No notes") and str(p["episode_digest"]).begins_with("(No earlier"))
	m.set_show("pargeters", "The Pargeters")
	m.apply({"op": "add", "file": "viewer", "text": "Likes dry remarks."})
	m.apply({"op": "add", "file": "show", "text": "Viewer thinks series 2 is the best one."})
	p = m.prompt_parts("pargeters", "e1-test")
	_check("notes go in with their ids", str(p["viewer_memory"]) == "- [m001] Likes dry remarks."
		and str(p["show_memory"]).contains("- [m001] Viewer thinks series 2"))
	_check("no marker in the prompt", not str(p["show_memory"]).contains("next id"))
	var rec := m.record_viewing(_viewing_log(1))
	_check("one viewing recorded", rec["times_watched"] == 1 and (rec["viewings"] as Array).size() == 1
		and is_equal_approx(float(rec["last_position"]), 601.0) and rec["show_key"] == "pargeters")
	var v: Dictionary = rec["viewings"][0]
	_check("the viewing holds shown remarks only, the question and the lookup", (v["remarks"] as Array).size() == 1
		and v["remarks"][0]["id"] == "r0001" and v["questions"][0]["text"] == "Question 1"
		and v["lookups"][0]["answer"] == "Answer 1" and v["date"] == "2026-11-21")
	rec = m.record_viewing(_viewing_log(1))
	_check("recording the same session again changes nothing", rec["times_watched"] == 1)
	p = m.prompt_parts("pargeters", "e1-test")
	var d := str(p["episode_digest"])
	_check("one viewing: the digest has its remark and how far (%s)" % d.replace("\n", " | "),
		d.contains("1 time before") and d.contains("Remark of viewing 1.") and d.contains("00:10:01")
		and not d.contains("Dropped, not shown"))
	m.record_viewing(_viewing_log(2))
	m.record_viewing(_viewing_log(3))
	d = str(m.prompt_parts("pargeters", "e1-test")["episode_digest"])
	_check("three viewings: the last two only, oldest first (%s)" % d.replace("\n", " | "),
		d.contains("3 times before") and not d.contains("Remark of viewing 1.")
		and d.find("Remark of viewing 2.") < d.find("Remark of viewing 3.") and d.find("Remark of viewing 2.") >= 0)
	# A re-encode of the same episode picks the history up.
	d = str(m.prompt_parts("pargeters", "e2-reencode", 1, 3)["episode_digest"])
	_check("a new file of the same episode sees the history in its prompt", d.contains("3 times before"))
	rec = m.record_viewing(_viewing_log(4, "e2-reencode"))
	_check("and its first record takes it up", rec["times_watched"] == 4 and rec["picked_up_from"] == "e1-test")
	var found := m.find_episode("pargeters", 1, 3)
	_check("find_episode: the most recently updated match", found["key"] == "e2-reencode")
	_check("find_episode: another episode does not match", m.find_episode("pargeters", 1, 4).is_empty())
	_check("find_episode: an unknown episode number never matches", m.find_episode("pargeters", -1, -1).is_empty())
	_check("a weak key is flagged in its record", m.record_viewing(_viewing_log(5, Memory.weak_key("smb://x"),
		2, 1))["weak"] == true)
	var many := _fresh()
	for i in Memory.MAX_VIEWINGS + 3:
		many.record_viewing(_viewing_log(i + 10))
	rec = many.load_episode("e1-test")
	_check("at most MAX_VIEWINGS kept, times watched still counts all", (rec["viewings"] as Array).size()
		== Memory.MAX_VIEWINGS and rec["times_watched"] == Memory.MAX_VIEWINGS + 3)
	_check("seconds() reads numbers and clock strings", Memory.seconds("00:02:10.5") == 130.5
		and Memory.seconds("01:05") == 65.0 and Memory.seconds(7) == 7.0 and Memory.seconds("x") == 0.0)


func _listing_and_deleting() -> void:
	var m := _fresh()
	m.set_show("pargeters", "The Pargeters")
	m.apply({"op": "add", "file": "viewer", "text": "Likes dry remarks."})
	m.apply({"op": "add", "file": "viewer", "text": "Asked to be reminded about their sister's visit."})
	m.apply({"op": "add", "file": "show", "text": "Thinks series 2 is the best."})
	m.apply({"op": "add", "file": "show", "text": "Other show note."}, "second-show")
	m.record_viewing(_viewing_log(1))
	_write(BASE.path_join("sessions/session-1.json"), "{}")
	var ledger := BASE.path_join("ledger.json")
	_write(ledger, "{\"calls\": []}")
	m.backup("show", "pargeters")
	var files := m.list_files()
	var kinds := files.map(func(e: Dictionary) -> String: return "%s:%s" % [e["kind"], e["key"]])
	_check("list_files: viewer, two shows, one episode (%s)" % [kinds], kinds == ["viewer:", "show:pargeters",
		"show:second-show", "episode:e1-test"])
	_check("list_files: notes with ids and the show's title", files[0]["notes"].size() == 2
		and files[1]["title"] == "The Pargeters" and files[1]["notes"][0]["id"] == "m001"
		and files[3]["title"] == "The Pargeters S1E3" and files[3]["viewings"] == 1)
	_check("delete_note", m.delete_note("viewer", "", "m002") and m.list_files()[0]["notes"].size() == 1)
	_check("delete_note of an unknown id is false", not m.delete_note("viewer", "", "m002"))
	_check("delete_file removes the file and its backups", m.backups("show", "pargeters").size() == 1
		and m.delete_file("show", "pargeters") and not FileAccess.file_exists(m.path_for("show", "pargeters"))
		and m.backups("show", "pargeters").is_empty())
	_check("delete_file of an episode record", m.delete_file("episode", "e1-test")
		and m.load_episode("e1-test").is_empty())
	_check("delete_file of what is not there is false", not m.delete_file("show", "nothing"))
	_check("delete_file refuses a path out", not m.delete_file("broken", "../ledger.json"))
	m.apply({"op": "add", "file": "show", "text": "Back."})
	m.record_viewing(_viewing_log(2))
	_check("delete_everything", m.delete_everything())
	var left := []
	for name in DirAccess.get_files_at(BASE):
		left.append(name)
	_check("nothing left but the ledger (%s, folders %s)" % [left, DirAccess.get_directories_at(BASE)],
		left == ["ledger.json"] and DirAccess.get_directories_at(BASE).is_empty())
	_check("the ledger is untouched", FileAccess.get_file_as_string(ledger) == "{\"calls\": []}")
	_check("list_files is empty after", m.list_files().is_empty())


func _corrupt() -> void:
	var m := _fresh()
	m.set_show("pargeters", "The Pargeters")
	m.apply({"op": "add", "file": "viewer", "text": "Likes dry remarks."})
	var seen := []
	m.file_set_aside.connect(func(p: String, b: String) -> void: seen.append(b))
	# A half-written show file: valid start, then NULs.
	var path := m.path_for("show", "pargeters")
	var bytes := "# The Pargeters\n- [m001] A note\n".to_utf8_buffer()
	bytes.append_array(PackedByteArray([0, 0, 0, 0]))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_write_bytes(path, bytes)
	var p := m.prompt_parts("pargeters", "")
	_check("a half-written show file is set aside and reported", FileAccess.file_exists(path + ".broken")
		and not FileAccess.file_exists(path) and seen.size() == 1 and m.problems.size() == 1)
	_check("the rest carries on: the viewer notes still come", str(p["viewer_memory"]).contains("Likes dry remarks.")
		and str(p["show_memory"]).begins_with("(No notes"))
	_check("a new note starts a fresh show file", m.apply({"op": "add", "file": "show", "text": "Fresh."})["ok"])
	# Invalid UTF-8.
	_write_bytes(path, PackedByteArray([0x2D, 0x20, 0xC3, 0x28, 0x0A]))
	m.load_doc("show", "pargeters")
	_check("invalid UTF-8 is set aside under a second name", m.problems.size() == 2
		and Array(DirAccess.get_files_at(path.get_base_dir())).filter(
			func(n: String) -> bool: return n.ends_with(".broken")).size() == 2)
	# A broken episode record.
	var ep := m.path_for("episode", "e1-test")
	_write(ep, "{\"times_watched\": 2, \"viewings\": [")
	_check("a broken record reads as none and is set aside", m.load_episode("e1-test").is_empty()
		and FileAccess.file_exists(ep + ".broken"))
	var rec := m.record_viewing(_viewing_log(1))
	_check("and recording starts a new one", rec["times_watched"] == 1)
	var broken := m.list_files().filter(func(e: Dictionary) -> bool: return e["kind"] == "broken")
	_check("broken files are listed for the user (%d)" % broken.size(), broken.size() == 3)
	_check("and can be deleted", m.delete_file("broken", broken[0]["key"])
		and m.list_files().filter(func(e: Dictionary) -> bool: return e["kind"] == "broken").size() == 2)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
