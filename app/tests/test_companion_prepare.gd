extends SceneTree

## The preparation pass (docs/companion-prepare.md) with no network, no key and no headset: the checks of a model's
## answer (every failure of design point 9: missing, duplicated, unknown speaker, reworded to nothing, extra numbers;
## splits; a cut answer salvaged), the speakers reconciled by name and never by description, the lumps' cuts (in
## silences, never inside a cue, one lump under 35 minutes), the whole pass through the Gemini vendor against a fake
## transport written from the documented shapes (the resumable upload and its headers, PROCESSING then ACTIVE, the
## Interactions body and schema, a cut answer continued, a missing line asked once more, a blocked middle lump that
## keeps its original lines while the others keep theirs, the speakers carried to the next lump with examples, every
## upload deleted, every temporary file removed, the progress), error mapping, the store's round trip, resuming from
## cached lumps and the re-encode fallback, the subtitles built from a script (names, splits, events, the lump note;
## unprepared output byte-identical), the laugh gap, the ledger's rows, the key store's Google entry, and the audio
## extractor's ffmpeg command (a fake runner, and the real ffmpeg on a generated clip when there is one).
## godot --headless --xr-mode off --path app --script res://tests/test_companion_prepare.gd

const Check := preload("res://scripts/companion/companion_prepare_check.gd")
const Prepare := preload("res://scripts/companion/companion_prepare.gd")
const Gemini := preload("res://scripts/companion/companion_prepare_gemini.gd")
const Store := preload("res://scripts/companion/companion_script_store.gd")
const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Ledger := preload("res://scripts/companion/companion_ledger.gd")
const Keys := preload("res://scripts/companion/companion_keys.gd")
const Extract := preload("res://scripts/companion/companion_audio_extract.gd")
const Memory := preload("res://scripts/companion/companion_memory.gd")

const BASE := "user://test_companion_prepare"

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_remove(ProjectSettings.globalize_path(BASE))
	_test_check()
	_test_salvage()
	_test_reconcile()
	_test_lumps()
	_test_requests()
	_test_errors()
	_test_pass()
	_test_blocked_and_resume()
	await _test_threaded()
	_test_store()
	_test_subtitles()
	_test_ledger_and_keys()
	_test_extract()
	await process_frame
	_remove(ProjectSettings.globalize_path(BASE))
	if _failures == 0:
		print("test_companion_prepare: %d checks, all passed" % _checks)
	else:
		print("test_companion_prepare: %d checks, %d FAILED" % [_checks, _failures])
	quit(_failures)


# --- The checks --------------------------------------------------------------------------------------------------------

func _answer(lines: Array, speakers := [], events := []) -> String:
	# In the schema's order, as the model writes it (Godot sorts keys unless told not to).
	return JSON.stringify({"speakers": speakers, "lines": lines, "events": events}, "", false)


func _test_check() -> void:
	var sp := [{"id": "s1", "name": "Gerald", "description": "the landlord", "note": ""},
		{"id": "s2", "name": "", "description": "delivery man", "note": ""}]
	var good := _answer([{"n": 1, "parts": [{"s": "s1", "t": "Right, who's been at the bitter?"}], "events": []},
		{"n": 2, "parts": [{"s": "s2", "t": "Not me."}, {"s": "s1", "t": "Nobody asked you."}],
			"events": [{"at": "after", "type": "laughter", "size": "big", "text": ""}]},
		{"n": 3, "parts": [{"s": "s2", "t": "Sign here, then."}],
			"events": [{"at": "with", "type": "kazoo", "size": "none", "text": ""}]}], sp,
		[{"line": 9, "at": "after", "type": "laughter", "size": "big", "text": ""},
		{"line": 3, "at": "with", "type": "music_sting", "size": "none", "text": "a brass sting"}])
	var c := Check.check(good, [1, 2, 3], [])
	_check("check: a good answer has no failures", (c["failing"] as Array).is_empty())
	_check("check: all three lines", (c["lines"] as Dictionary).size() == 3)
	_check("check: the split line has two parts in order", (c["lines"][2] as Array).size() == 2
			and c["lines"][2][0]["speaker"] == "s2" and c["lines"][2][1]["speaker"] == "s1")
	_check("check: two new speakers", (c["new_speakers"] as Array).size() == 2)
	_check("check: a line's own event kept with its number; one on a line not asked for and one of no known type "
			+ "dropped", (c["events"] as Array).size() == 2 and c["events"][0]["line"] == 2
			and c["events"][1]["type"] == "music_sting")
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "a"}]}, {"n": 2, "parts": [{"s": "s1", "t": "b"}]}],
			[]), [1, 2, 3], ["s1"])
	_check("check: a missing line fails", c["failing"] == [3])
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "a"}]}, {"n": 2, "parts": [{"s": "s1", "t": "b"}]},
			{"n": 2, "parts": [{"s": "s1", "t": "c"}]}, {"n": 3, "parts": [{"s": "s1", "t": "d"}]}]), [1, 2, 3], ["s1"])
	_check("check: a line given twice fails (both dropped)", c["failing"] == [2] and not (c["lines"] as Dictionary).has(2))
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s9", "t": "a"}]}, {"n": 2, "parts": [{"s": "s1", "t": "b"}]}]),
			[1, 2], ["s1"])
	_check("check: an unknown speaker fails that line", c["failing"] == [1])
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "   "}]}, {"n": 2, "parts": [{"s": "s1", "t": "b"}]}]),
			[1, 2], ["s1"])
	_check("check: a line reworded to nothing fails", c["failing"] == [1])
	c = Check.check(_answer([{"n": 1, "parts": []}, {"n": 2, "parts": [{"s": "s1", "t": "b"}]}]), [1, 2], ["s1"])
	_check("check: a line with no parts fails", c["failing"] == [1])
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "a"}]}, {"n": 7, "parts": [{"s": "s1", "t": "x"}]}]),
			[1], ["s1"])
	_check("check: a number not asked for is ignored, not failing", (c["failing"] as Array).is_empty()
			and int(c["extra"]) == 1 and not (c["lines"] as Dictionary).has(7))
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "a"}]}], [{"id": "s1", "name": "Gerald",
			"description": "x", "note": ""}]), [1], ["s1"])
	_check("check: a known speaker listed again is not new", (c["new_speakers"] as Array).is_empty())
	c = Check.check("Sorry, I can't help with that.", [1, 2], ["s1"])
	_check("check: an answer that is not JSON fails every line", c["failing"] == [1, 2] and not bool(c["parsed"]))
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "a\nb"}]}]), [1], ["s1"])
	_check("check: new lines inside a line's words become spaces", c["lines"][1][0]["text"] == "a b")
	c = Check.check(_answer([{"n": 1, "parts": [], "events": [{"at": "with", "type": "laughter", "size": "medium",
			"text": ""}]}, {"n": 2, "parts": [], "events": [{"at": "with", "type": "caption", "size": "none",
			"text": "THE LARKSPUR ARMS"}]}]), [1, 2], ["s1"])
	_check("check: a line that is not speech has no parts and an event (laughter, a caption)",
			(c["failing"] as Array).is_empty() and (c["lines"][1] as Array).is_empty() and c["events"][1]["type"]
			== "caption")
	c = Check.check(_answer([{"n": 1, "parts": [], "events": [{"at": "with", "type": "kazoo", "size": "none",
			"text": ""}]}]), [1], ["s1"])
	_check("check: no parts and no proper event fails", c["failing"] == [1])
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "Goodnight.", "added": false},
			{"s": "s2", "t": "Night, guv.", "added": true}]}], [{"id": "s2", "name": "", "description": "delivery man",
			"note": ""}]), [1], ["s1"])
	_check("check: speech the subtitles missed kept as an added part, in order", (c["lines"][1] as Array).size() == 2
			and not c["lines"][1][0].has("added") and bool(c["lines"][1][1]["added"]))
	c = Check.check(_answer([{"n": 1, "parts": [{"s": "s1", "t": "Eh?", "added": true}]}]), [1], ["s1"])
	_check("check: a line of only added words (none of its own) fails", c["failing"] == [1])


func _test_salvage() -> void:
	var full := _answer([{"n": 1, "parts": [{"s": "s1", "t": "Evening, {Gerald}"}]},
		{"n": 2, "parts": [{"s": "s2", "t": "Is it \"evening\" yet?"}]},
		{"n": 3, "parts": [{"s": "s1", "t": "It is in here."}]}],
		[{"id": "s1", "name": "Gerald", "description": "landlord", "note": ""},
		{"id": "s2", "name": "", "description": "a regular", "note": ""}])
	var cut := full.substr(0, full.find("It is in"))
	var s := Check.salvage(cut)
	_check("salvage: both speakers", (s["speakers"] as Array).size() == 2)
	_check("salvage: the two complete lines (braces and quotes inside words do not confuse it)",
			(s["lines"] as Array).size() == 2 and s["lines"][1]["n"] == 2)
	var c := Check.check(cut, [1, 2, 3], [], true)
	_check("salvage: a cut answer's unreached line is not failing", (c["failing"] as Array).is_empty()
			and (c["lines"] as Dictionary).size() == 2)
	var c2 := Check.check(_answer([{"n": 2, "parts": [{"s": "s1", "t": "b"}]}]).substr(0, 60), [1, 2, 3], ["s1"], true)
	_check("salvage: before the last complete line, a gap is failing", c2["failing"] == [1] or
			(c2["lines"] as Dictionary).is_empty())


func _test_reconcile() -> void:
	var speakers := [{"id": "s1", "name": "Gerald", "description": "landlord"},
		{"id": "s2", "name": "", "description": "a waiter"},
		{"id": "s3", "name": "gerald.", "description": "the man behind the bar"},
		{"id": "s4", "name": "", "description": "a waiter"},
		{"id": "s5", "name": "Maureen Pike", "description": "barmaid"},
		{"id": "s6", "name": "Maureen", "description": "woman"}]
	var lines := [{"parts": [{"speaker": "s3", "text": "a"}]}, {"parts": [{"speaker": "s6", "text": "b"}]},
		{"parts": [{"speaker": "s4", "text": "c"}]}]
	var r := Check.reconcile(speakers, lines)
	var ids: Array = (r["speakers"] as Array).map(func(s: Dictionary) -> String: return str(s["id"]))
	_check("reconcile: the same name (case and punctuation aside) is one person", not ids.has("s3")
			and lines[0]["parts"][0]["speaker"] == "s1")
	_check("reconcile: a first name that starts one full name is that person", not ids.has("s6")
			and lines[1]["parts"][0]["speaker"] == "s5")
	_check("reconcile: two descriptions alone are never merged", ids.has("s2") and ids.has("s4")
			and lines[2]["parts"][0]["speaker"] == "s4")


# --- Lumps ---------------------------------------------------------------------------------------------------------------

## Lines every `every` seconds, each `length` long, numbered from 1, up to `total` seconds.
func _lines(total: float, every := 10.0, length := 4.0) -> Array:
	var out: Array = []
	var t := 2.0
	var n := 1
	while t + length < total:
		out.append({"n": n, "start": t, "end": t + length, "text": "Line %d" % n})
		n += 1
		t += every
	return out


func _test_lumps() -> void:
	var short := _lines(25 * 60)
	_check("lumps: a 25-minute programme is one lump", Prepare.plan_lumps(short, 1500.0).size() == 1)
	_check("lumps: a 34-minute programme is one lump", Prepare.plan_lumps(_lines(34 * 60), 2040.0).size() == 1)
	# 90 minutes of lines 4 s long every 4.5 s (half-second gaps), with one long silence near 29 minutes.
	var lines := _lines(90 * 60, 4.5, 4.0)
	var gap_at := -1
	for i in lines.size():
		if float(lines[i]["start"]) > 1740.0:
			gap_at = i
			break
	for i in range(gap_at, lines.size()):
		lines[i]["start"] = float(lines[i]["start"]) + 6.0
		lines[i]["end"] = float(lines[i]["end"]) + 6.0
	var lumps := Prepare.plan_lumps(lines, 5500.0)
	_check("lumps: 90 minutes is three lumps (%d)" % lumps.size(), lumps.size() == 3)
	_check("lumps: the first cut is in the long silence near the mark", int(lumps[0]["last"]) == int(lines[gap_at - 1]["n"]))
	var all_in := true
	var contiguous := true
	var inside := false
	for i in lumps.size():
		var l: Dictionary = lumps[i]
		if i > 0:
			contiguous = contiguous and int(l["first"]) == int(lumps[i - 1]["last"]) + 1
		all_in = all_in and float(l["to"]) - float(l["from"]) <= Prepare.LUMP_SECONDS + Prepare.CUT_AFTER + 2.0 \
				or i == lumps.size() - 1
		if i < lumps.size() - 1:
			var cut := float(l["to"]) - Prepare.PAD_SECONDS
			for c: Dictionary in lines:
				if cut > float(c["start"]) + 0.01 and cut < float(c["end"]) - 0.01:
					inside = true
	_check("lumps: the lines are covered once, in order", contiguous and int(lumps[0]["first"]) == 1
			and int(lumps[-1]["last"]) == lines.size())
	_check("lumps: about half an hour each at most", all_in)
	_check("lumps: no cut inside a cue", not inside)
	# Wall-to-wall cues with tiny gaps: still a boundary between two cues.
	var dense := _lines(70 * 60, 4.2, 4.1)
	var dl := Prepare.plan_lumps(dense, 4200.0)
	var ok := dl.size() >= 2
	for i in dl.size() - 1:
		var cut := float(dl[i]["to"]) - Prepare.PAD_SECONDS
		var a: Dictionary = dense[int(dl[i]["last"]) - 1]
		var b: Dictionary = dense[int(dl[i]["last"])]
		ok = ok and cut >= float(a["end"]) - 0.001 and cut <= float(b["start"]) + 0.001
	_check("lumps: with only short gaps, the cut is still between two cues", ok)


# --- The wire -------------------------------------------------------------------------------------------------------------

func _test_requests() -> void:
	var b := Gemini.body("", "", "SYSTEM", "TEXT", "https://example.invalid/files/abc", "audio/flac")
	_check("body: Hydrogen by default", b["model"] == "gemini-4-hydrogen")
	_check("body: the prompt as system_instruction", b["system_instruction"] == "SYSTEM")
	_check("body: audio by uri first, then the text", b["input"][0] == {"type": "audio",
			"uri": "https://example.invalid/files/abc", "mime_type": "audio/flac"} and b["input"][1]["text"] == "TEXT")
	_check("body: JSON to the schema", b["response_format"]["mime_type"] == "application/json"
			and b["response_format"]["schema"] == Check.schema() and b["response_format"]["type"] == "text")
	_check("body: thinking level high (Neon's default), max output 65536",
			b["generation_config"] == {"thinking_level": "high", "max_output_tokens": 65536})
	_check("body: not stored, no sampling fields", b["store"] == false and not b.has("temperature")
			and not b["generation_config"].has("temperature"))
	_check("body: xhigh falls back to the model's default where the model lacks it",
			Gemini.body("gemini-4-carbon", "xhigh", "", "", "", "")["generation_config"]["thinking_level"] == "medium")
	_check("body: xhigh kept for Neon", Gemini.effort_of("gemini-4-neon", "xhigh") == "xhigh")
	var r := Gemini.interaction("KEY", b)
	_check("interaction: POST to v1beta/interactions", r["method"] == "POST"
			and r["url"] == "https://generativelanguage.googleapis.com/v1beta/interactions")
	_check("interaction: key, JSON and the API revision headers", Array(r["headers"]).has("x-goog-api-key: KEY")
			and Array(r["headers"]).has("Api-Revision: 2026-05-20") and Array(r["headers"]).has(
			"Content-Type: application/json"))
	var s := Gemini.upload_start("KEY", 1234, "audio/flac", "framecine-prepare-1")
	_check("upload: start is a resumable POST to /upload/v1beta/files", s["url"]
			== "https://generativelanguage.googleapis.com/upload/v1beta/files" and Array(s["headers"]).has(
			"X-Goog-Upload-Protocol: resumable") and Array(s["headers"]).has("X-Goog-Upload-Command: start"))
	_check("upload: the size and type headers", Array(s["headers"]).has("X-Goog-Upload-Header-Content-Length: 1234")
			and Array(s["headers"]).has("X-Goog-Upload-Header-Content-Type: audio/flac"))
	_check("upload: the display name body", JSON.parse_string((s["body"] as PackedByteArray).get_string_from_utf8())
			== {"file": {"display_name": "framecine-prepare-1"}})
	var c := Gemini.upload_chunk("https://u.example.invalid/x", "KEY", 0, PackedByteArray([1, 2, 3]), true)
	_check("upload: the last piece finalises at its offset", Array(c["headers"]).has("X-Goog-Upload-Offset: 0")
			and Array(c["headers"]).has("X-Goog-Upload-Command: upload, finalize"))
	_check("upload: a middle piece only uploads", Array(Gemini.upload_chunk("u", "K", 8, PackedByteArray([1]),
			false)["headers"]).has("X-Goog-Upload-Command: upload"))
	var f := Gemini.file_of('{"file": {"name": "files/abc-1", "uri": "https://x.invalid/v1beta/files/abc-1", '
			+ '"mimeType": "audio/flac", "state": "PROCESSING"}}')
	_check("file: name, uri, state from the finalize answer", f["name"] == "files/abc-1" and f["state"] == "PROCESSING"
			and f["mime"] == "audio/flac")
	_check("file: delete and get by name", Gemini.file_delete("files/abc-1", "K")["method"] == "DELETE"
			and Gemini.file_get("files/abc-1", "K")["url"].ends_with("/v1beta/files/abc-1"))
	var a := Gemini.answer_of(JSON.stringify({"id": "i1", "status": "completed", "steps": [
		{"type": "thought", "summary": []}, {"type": "model_output", "content": [{"type": "text", "text": "{\"a\":"},
		{"type": "text", "text": "1}"}]}], "usage": {"total_input_tokens": 60000, "total_cached_tokens": 1000,
		"total_output_tokens": 5000, "total_thought_tokens": 7000, "input_tokens_by_modality": [
		{"modality": "text", "tokens": 2400}, {"modality": "audio", "tokens": 57600}]}}))
	_check("answer: the model's text joined, thoughts left out", a["text"] == "{\"a\":1}")
	_check("answer: usage by kind", a["usage"] == {"input": 59000, "cache_read": 1000, "output": 12000,
			"audio": 57600, "thinking": 7000})


func _test_errors() -> void:
	var e := Gemini.map_error(400, '{"error": {"code": "recitation", "message": "Copyright or recitation."}}')
	_check("errors: recitation is a block", e["error"] == "blocked" and e["block"] == "recitation")
	_check("errors: safety is a block", Gemini.map_error(400, '{"error": {"code": "safety", "message": "x"}}')["error"]
			== "blocked")
	_check("errors: 401 is auth", Gemini.map_error(401, '{"error": {"code": "authentication", "message": "x"}}')["error"]
			== "auth")
	_check("errors: quota is credits", Gemini.map_error(429, '{"error": {"code": "quota_exceeded"}}')["error"]
			== "credits")
	_check("errors: rate limit is busy", Gemini.map_error(429, '{"error": {"code": "rate_limit_exceeded"}}')["error"]
			== "busy")
	_check("errors: 503 is busy", Gemini.map_error(503, "<html>down</html>")["error"] == "busy")
	_check("errors: an unknown model is a bad request", Gemini.map_error(404, '{"error": {"code": "model_not_found"}}'
			)["error"] == "bad_request")
	_check("errors: a key in a message is taken out", not Gemini.map_error(400,
			'{"error": {"code": "invalid_request", "message": "bad key AIzaSyEXAMPLEEXAMPLE123"}}')["message"].contains(
			"AIzaSy"))


# --- The pass, through a fake transport ----------------------------------------------------------------------------------

## A fake of Google's endpoints: uploads, file states, interactions answered from the lines asked for.
class FakeGoogle:
	var requests: Array = []
	var uploads := 0
	var deletes := 0
	var calls := 0
	var asks: Array = []
	var cut_first := false
	var drop_once := -1
	var block_upload := -1
	var dropped := false
	var processing_once := true
	var fail_network := false

	func send(request: Dictionary, _cancelled: Callable) -> Dictionary:
		requests.append(request)
		var url := str(request["url"])
		var hdr := Array(request["headers"])
		if url.ends_with("/upload/v1beta/files"):
			uploads += 1
			return _ok({"x-goog-upload-url": "https://upload.example.invalid/session/%d" % uploads}, "")
		if url.begins_with("https://upload.example.invalid/session/"):
			var n := int(url.get_file())
			if hdr.has("X-Goog-Upload-Command: upload, finalize"):
				return _ok({}, JSON.stringify({"file": {"name": "files/f%d" % n,
					"uri": "https://generativelanguage.googleapis.com/v1beta/files/f%d" % n, "mimeType": "audio/flac",
					"state": "PROCESSING" if processing_once else "ACTIVE"}}))
			return _ok({}, "")
		if request["method"] == "GET":
			return _ok({}, JSON.stringify({"name": url.get_file(), "uri": "u", "state": "ACTIVE"}))
		if request["method"] == "DELETE":
			deletes += 1
			return _ok({}, "{}")
		if url.ends_with("/v1beta/interactions"):
			calls += 1
			if fail_network:
				return {"code": 0, "headers": {}, "body": PackedByteArray(), "error": "connection lost"}
			var body: Dictionary = JSON.parse_string((request["body"] as PackedByteArray).get_string_from_utf8())
			var uri := str(body["input"][0]["uri"])
			var text := str(body["input"][1]["text"])
			asks.append(text)
			if int(uri.get_file().trim_prefix("f")) == block_upload:
				return {"code": 400, "headers": {}, "body": JSON.stringify({"error": {"code": "recitation",
					"message": "Copyright or recitation restrictions blocked the request."}}).to_utf8_buffer(),
					"error": ""}
			return _answer(text)
		return {"code": 404, "headers": {}, "body": PackedByteArray(), "error": ""}

	func _ok(headers: Dictionary, text: String) -> Dictionary:
		return {"code": 200, "headers": headers, "body": text.to_utf8_buffer(), "error": ""}

	func _answer(text: String) -> Dictionary:
		var numbers: Array = []
		var inside := false
		for l in text.split("\n"):
			if l.begins_with("<lines"):
				inside = true
				continue
			if l.begins_with("</lines>"):
				inside = false
			if inside:
				numbers.append(int(l.get_slice(" ", 0)))
		var known := text.contains("s1: Gerald")
		var speakers: Array = [] if known else [{"id": "s1", "name": "Gerald", "description": "the landlord",
			"note": "runs the pub"}, {"id": "s2", "name": "", "description": "delivery man", "note": ""}]
		var lines: Array = []
		for n: int in numbers:
			if n == drop_once and not dropped:
				dropped = true
				continue
			var ev: Array = []
			if n % 50 == 4:
				ev.append({"at": "after", "type": "laughter", "size": "big", "text": ""})
			if n % 50 == 5:
				lines.append({"n": n, "parts": [{"s": "s1", "t": "Said %d" % n}, {"s": "s2", "t": "And %d" % n}],
					"events": ev})
			else:
				lines.append({"n": n, "parts": [{"s": "s1" if n % 2 == 1 else "s2", "t": "Said %d" % n}], "events": ev})
		var json := JSON.stringify({"speakers": speakers, "lines": lines}, "", false)
		var status := "completed"
		if cut_first and calls == 1:
			json = json.substr(0, json.length() / 2)
			status = "incomplete"
		var interaction := {"id": "int%d" % calls, "status": status, "steps": [{"type": "model_output",
			"content": [{"type": "text", "text": json}]}], "usage": {"total_input_tokens": 60000,
			"total_cached_tokens": 0, "total_output_tokens": 4000, "total_thought_tokens": 6000,
			"input_tokens_by_modality": [{"modality": "audio", "tokens": 57600}, {"modality": "text", "tokens": 2400}]}}
		return _ok({}, JSON.stringify(interaction))


class FakeExtractor:
	var calls: Array = []
	var paths: Array = []

	func extract(media_path: String, track: int, from_s: float, length_s: float, out_path: String,
			_cancelled: Callable, on_progress: Callable) -> Dictionary:
		calls.append([media_path, track, from_s, length_s])
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_buffer(PackedByteArray([0x66, 0x4c, 0x61, 0x43, 1, 2, 3, 4]))
		f.close()
		paths.append(out_path)
		on_progress.call(1.0)
		return {"ok": true, "path": out_path, "mime": "audio/flac", "bytes": 8, "error": ""}


func _gemini(fake: FakeGoogle, ex: FakeExtractor) -> Object:
	var g := Gemini.new("TEST-KEY-0123456789")
	g.threaded = false
	g.transport = fake.send
	g.extractor = ex
	g.tmp_dir = BASE.path_join("tmp")
	g.sleep_ms = func(_ms: int) -> void: pass
	return g


## Runs one pass to the end: -> {result, lumps: [lump results], calls: [call records], progress: [[stage, f]]}
func _run_pass(g: Object, request: Dictionary) -> Dictionary:
	var out := {"result": {}, "lumps": [], "calls": [], "progress": []}
	g.lump_done.connect(func(_id: int, l: Dictionary) -> void: (out["lumps"] as Array).append(l))
	g.called.connect(func(_id: int, c: Dictionary) -> void: (out["calls"] as Array).append(c))
	g.progress.connect(func(_id: int, stage: String, f: float) -> void: (out["progress"] as Array).append([stage, f]))
	g.finished.connect(func(_id: int, r: Dictionary) -> void: out["result"] = r)
	g.prepare(request)
	for i in 5:
		g.poll()
	return out


func _test_pass() -> void:
	var lines := _lines(25 * 60)
	var fake := FakeGoogle.new()
	fake.cut_first = true
	fake.drop_once = 7
	var ex := FakeExtractor.new()
	var g := _gemini(fake, ex)
	var out := _run_pass(g, {"lines": lines, "media_path": "/films/larkspur.mkv", "audio_track": 1,
		"duration": 1500.0, "programme": "The Larkspur Arms, series 1, episode 2", "english": "British",
		"model": "", "effort": ""})
	var r: Dictionary = out["result"]
	_check("pass: finished ok (%s %s)" % [r.get("error"), r.get("message")], bool(r.get("ok", false)))
	var script: Dictionary = r.get("script", {})
	var labelled := 0
	for l: Dictionary in script.get("lines", []):
		if not (l["parts"] as Array).is_empty():
			labelled += 1
	_check("pass: every line labelled after the continuation and the retry (%d of %d)" % [labelled, lines.size()],
			labelled == lines.size())
	_check("pass: the cut answer was continued from after its last complete line", fake.calls >= 3)
	var retry_ask := ""
	for a: String in fake.asks:
		if a.contains("<retry>"):
			retry_ask = a
	_check("pass: the dropped line was asked for once more, alone", retry_ask.contains("<lines first=\"7\" last=\"7\""))
	_check("pass: one upload, deleted after", fake.uploads == 1 and fake.deletes == 1)
	_check("pass: the audio of the viewer's track was extracted", ex.calls.size() == 1 and ex.calls[0][1] == 1)
	_check("pass: the temporary audio is gone", not FileAccess.file_exists(str(ex.paths[0])))
	_check("pass: PROCESSING was waited out with a GET", fake.requests.any(func(q: Dictionary) -> bool:
			return q["method"] == "GET"))
	_check("pass: original text kept beside the correction", script["lines"][0]["original"] == "Line 1"
			and script["lines"][0]["parts"][0]["text"] == "Said 1")
	_check("pass: times are the subtitles', never the model's", is_equal_approx(float(script["lines"][3]["start"]),
			float(lines[3]["start"])))
	_check("pass: a split line kept as two parts", (script["lines"][4]["parts"] as Array).size() == 2)
	_check("pass: events kept with their line numbers", (script["events"] as Array).any(func(e: Dictionary) -> bool:
			return int(e["line"]) == 4 and e["type"] == "laughter" and e["size"] == "big"))
	_check("pass: the speakers named or described", (script["speakers"] as Array).size() == 2
			and script["speakers"][1]["description"] == "delivery man")
	_check("pass: one call record per call, with usage by kind", (out["calls"] as Array).size() == fake.calls
			and int(out["calls"][0]["usage"]["audio"]) == 57600)
	_check("pass: the lump was reported for caching", (out["lumps"] as Array).size() == 1)
	var stages: Array = (out["progress"] as Array).map(func(p: Array) -> String: return p[0])
	_check("pass: progress through extracting, uploading, listening, checking", stages.has("extracting")
			and stages.has("uploading") and stages.has("listening") and stages.has("checking"))
	_check("pass: the progress ends at 1", is_equal_approx(float(out["progress"][-1][1]), 1.0))
	_check("pass: the first ask lists no known speakers and the times are the lump's",
			str(fake.asks[0]).contains("None yet") and str(fake.asks[0]).contains("1 [00:00:02.0-00:00:06.0] Line 1"))
	# A network failure ends the pass with nothing prepared (the film then runs on the plain subtitles).
	var fake2 := FakeGoogle.new()
	fake2.fail_network = true
	var ex2 := FakeExtractor.new()
	var r2: Dictionary = _run_pass(_gemini(fake2, ex2), {"lines": lines, "media_path": "/films/x.mkv",
		"duration": 1500.0})["result"]
	_check("pass: a network failure is reported as such, not ok", not bool(r2["ok"]) and r2["error"] == "network")
	_check("pass: and its upload is still deleted", fake2.deletes == fake2.uploads)


func _test_blocked_and_resume() -> void:
	var lines := _lines(70 * 60)
	var lumps := Prepare.plan_lumps(lines, 4200.0)
	_check("blocked: seventy minutes is three lumps", lumps.size() == 3)
	var fake := FakeGoogle.new()
	fake.block_upload = 2
	var ex := FakeExtractor.new()
	var out := _run_pass(_gemini(fake, ex), {"lines": lines, "media_path": "/films/larkspur.mkv", "duration": 4200.0})
	var r: Dictionary = out["result"]
	var script: Dictionary = r["script"]
	_check("blocked: the pass still succeeds", bool(r["ok"]))
	_check("blocked: the middle lump is marked blocked with its code", script["lumps"][1]["status"] == "blocked"
			and script["lumps"][1]["block"] == "recitation")
	var mid_plain := true
	var outer_labelled := true
	for l: Dictionary in script["lines"]:
		if int(l["lump"]) == 1:
			mid_plain = mid_plain and (l["parts"] as Array).is_empty()
		else:
			outer_labelled = outer_labelled and not (l["parts"] as Array).is_empty()
	_check("blocked: the middle lump keeps its original lines only", mid_plain)
	_check("blocked: the other lumps keep their prepared lines", outer_labelled)
	_check("blocked: the block was not retried (one call for that lump)", fake.calls == 3)
	_check("blocked: each lump its own audio, upload and delete", ex.calls.size() == 3 and fake.uploads == 3
			and fake.deletes == 3)
	_check("carry-over: the third lump was told the speakers so far with examples",
			str(fake.asks[2]).contains("s1: Gerald; the landlord; runs the pub; said: \"Said 1\""))
	_check("carry-over: the third lump's audio times start from its own start",
			str(fake.asks[2]).contains("Part 3 of 3"))
	# Interrupted after the first lump: the cache resumes from it.
	var store := Store.new(BASE.path_join("scripts"))
	var first := {0: out["lumps"][0]}
	var partial := Prepare.assemble(lines, lumps, first, {"model": "gemini-4-neon"})
	_check("resume: a partial script is not complete", not bool(partial["complete"]))
	store.save("e1-aaaa", partial, {"show_key": "larkspur arms", "series": 1, "episode": 2}, first)
	var done := store.done_lumps(store.read("e1-aaaa"))
	var fake2 := FakeGoogle.new()
	var ex2 := FakeExtractor.new()
	var r2: Dictionary = _run_pass(_gemini(fake2, ex2), {"lines": lines, "media_path": "/films/larkspur.mkv",
		"duration": 4200.0, "done_lumps": done})["result"]
	_check("resume: the cached lump is not done again", ex2.calls.size() == 2 and fake2.uploads == 2)
	_check("resume: the result is complete and every line labelled", bool(r2["script"]["complete"])
			and (r2["script"]["lines"] as Array).all(func(l: Dictionary) -> bool: return not (l["parts"] as Array).is_empty()))
	_check("resume: the next lump knew the cached lump's speakers", str(fake2.asks[0]).contains("s1: Gerald"))


## On its worker thread, as in the player: signals arrive through poll() on the main thread; a cancel stops it.
func _test_threaded() -> void:
	var fake := FakeGoogle.new()
	var ex := FakeExtractor.new()
	var g := _gemini(fake, ex)
	g.threaded = true
	var done := {}
	var main_thread := OS.get_thread_caller_id()
	var on_main := [true]
	g.progress.connect(func(_id: int, _s: String, _f: float) -> void:
		on_main[0] = on_main[0] and OS.get_thread_caller_id() == main_thread)
	g.finished.connect(func(_id: int, r: Dictionary) -> void: done["r"] = r)
	g.prepare({"lines": _lines(70 * 60), "media_path": "/films/larkspur.mkv", "duration": 4200.0})
	for i in 600:
		g.poll()
		if done.has("r"):
			break
		await process_frame
	_check("threaded: finished ok", done.has("r") and bool(done["r"]["ok"]) and not g.busy())
	_check("threaded: signals on the main thread", on_main[0])
	var fake2 := FakeGoogle.new()
	var g2 := _gemini(fake2, FakeExtractor.new())
	g2.threaded = true
	var done2 := {}
	g2.finished.connect(func(_id: int, r: Dictionary) -> void: done2["r"] = r)
	var id: int = g2.prepare({"lines": _lines(70 * 60), "media_path": "/films/larkspur.mkv", "duration": 4200.0})
	g2.cancel(id)
	for i in 600:
		g2.poll()
		if done2.has("r"):
			break
		await process_frame
	_check("threaded: a cancel ends it as cancelled, uploads deleted (%s)" % [done2.get("r", {}).get("error")],
			done2.has("r") and done2["r"]["error"] == "cancelled" and fake2.deletes == fake2.uploads)
	var g3 := _gemini(FakeGoogle.new(), FakeExtractor.new())
	g3.threaded = true
	g3.prepare({"lines": _lines(70 * 60), "media_path": "/films/larkspur.mkv", "duration": 4200.0})
	g3.shutdown()
	_check("threaded: shutdown joins the worker", not g3.busy())


# --- The store -------------------------------------------------------------------------------------------------------------

func _test_store() -> void:
	var store := Store.new(BASE.path_join("scripts2"))
	var lines := _lines(600)
	var lumps := Prepare.plan_lumps(lines, 600.0)
	var res := {0: {"index": 0, "status": "prepared", "speakers": [{"id": "s1", "name": "Gerald", "description": "x",
		"note": ""}], "lines": {"1": [{"speaker": "s1", "text": "Hello"}, {"speaker": "s1", "text": "you", "added": true}],
		"2": []}, "events": [{"line": 2, "at": "with", "type": "caption", "size": "none", "text": "CLOSED"}]}}
	var script := Prepare.assemble(lines, lumps, res, {"model": "gemini-4-neon", "provider": "google"})
	var meta := {"show_key": "larkspur arms", "show_title": "The Larkspur Arms", "title": "", "series": 1,
		"episode": 2}
	_check("store: saved", store.save("e100-abc", script, meta))
	var back := store.read("e100-abc")
	_check("store: read back with its lines, speakers and model", (back["lines"] as Array).size() == lines.size()
			and back["speakers"][0]["name"] == "Gerald" and back["model"] == "gemini-4-neon"
			and int(back["format"]) == Store.FORMAT)
	_check("store: added words marked, a not-speech line labelled with no parts, an untouched line not labelled",
			bool(back["lines"][0]["parts"][1]["added"]) and not back["lines"][0]["parts"][0].has("added")
			and bool(back["lines"][1]["labelled"]) and (back["lines"][1]["parts"] as Array).is_empty()
			and not bool(back["lines"][2]["labelled"]))
	_check("store: no temporary file left", not FileAccess.file_exists(Store.path_for(store.dir, "e100-abc") + ".tmp"))
	var cues: Array = lines.map(func(l: Dictionary) -> Dictionary: return {"text": l["text"]})
	_check("store: found by its own key", store.find("e100-abc", meta, cues).get("reencode") == false)
	var re := store.find("e200-other", meta, cues)
	_check("store: a re-encode of the same episode finds it", re.get("reencode") == true and re["key"] == "e100-abc")
	var other := cues.duplicate(true)
	for i in 10:
		other[i]["text"] = "Different %d" % i
	other.append({"text": "extra"})
	_check("store: not when the subtitles differ", store.find("e200-other", meta, other).is_empty())
	_check("store: not for another episode", store.find("e200-other", {"show_key": "larkspur arms", "series": 1,
			"episode": 3}, cues).is_empty())
	_check("store: listed without text", store.list().size() == 1 and int(store.list()[0]["lines"]) == lines.size()
			and not str(store.list()[0]).contains("Hello"))
	_check("store: an unsafe key is refused", not store.save("../evil", script, meta))
	# Memory lists and deletes them with the notes.
	var mem := Memory.new(BASE.path_join("memory"), BASE.path_join("sessions"), BASE.path_join("scripts2"))
	_check("memory: lists the prepared script", mem.list_files().any(func(f: Dictionary) -> bool:
			return f["kind"] == "script" and f["key"] == "e100-abc"))
	_check("memory: deletes one", mem.delete_file("script", "e100-abc") and store.read("e100-abc").is_empty())
	store.save("e100-abc", script, meta)
	mem.delete_everything()
	_check("memory: delete everything removes the scripts", not DirAccess.dir_exists_absolute(store.dir))
	_check("memory: the default scripts folder is beside the memory folder",
			Memory.new("user://companion/memory").scripts_dir == "user://companion/scripts")


# --- The subtitles -----------------------------------------------------------------------------------------------------------

const SRT := "1\n00:00:01,000 --> 00:00:03,000\nRight, who's been at the bitter?\n\n" \
		+ "2\n00:00:04,000 --> 00:00:06,000\nNot me. - Nobody asked.\n\n" \
		+ "3\n00:00:08,000 --> 00:00:09,000\nSign here.\n\n" \
		+ "4\n00:00:20,000 --> 00:00:22,000\nLater that day.\n\n" \
		+ "5\n00:00:30,000 --> 00:00:31,000\nGoodnight.\n\n" \
		+ "6\n00:00:40,000 --> 00:00:41,000\n[LAUGHTER]\n"


func _test_subtitles() -> void:
	var plain := Subtitles.new()
	plain.parse(SRT)
	var before := plain.chunk(0.0, 100.0)
	var before_gaps := plain.gaps(2.0)
	var subs := Subtitles.new()
	subs.parse(SRT)
	_check("subtitles: unprepared output is unchanged", subs.chunk(0.0, 100.0) == before)
	var script := {"speakers": [{"id": "s1", "name": "Gerald", "description": "landlord"},
		{"id": "s2", "name": "", "description": "delivery man"}],
		"lines": [{"n": 1, "start": 1.0, "end": 3.0, "original": "Right, who's been at the bitter?", "lump": 0,
			"parts": [{"speaker": "s1", "text": "Right, who's been at my bitter?"}]},
		{"n": 2, "start": 4.0, "end": 6.0, "original": "Not me. - Nobody asked.", "lump": 0,
			"parts": [{"speaker": "s2", "text": "Not me, guv."}, {"speaker": "s1", "text": "Nobody asked you."}]},
		{"n": 3, "start": 8.0, "end": 9.0, "original": "Sign here.", "lump": 0, "parts": []},
		{"n": 4, "start": 20.0, "end": 22.0, "original": "Later that day.", "lump": 1,
			"parts": [{"speaker": "s1", "text": "Later that day, then."}]},
		{"n": 5, "start": 30.0, "end": 31.0, "original": "Goodnight.", "lump": 1, "labelled": true,
			"parts": [{"speaker": "s1", "text": "Goodnight."}, {"speaker": "s2", "text": "Night, guv.", "added": true}]},
		{"n": 6, "start": 40.0, "end": 41.0, "original": "[LAUGHTER]", "lump": 1, "labelled": true, "parts": []}],
		"events": [{"line": 2, "at": "after", "type": "laughter", "size": "big", "text": ""},
		{"line": 2, "at": "with", "type": "overlapping_speech", "size": "none", "text": "both at once"},
		{"line": 3, "at": "after", "type": "music_start", "size": "none", "text": "a brass sting"},
		{"line": 4, "at": "after", "type": "applause", "size": "medium", "text": "the studio audience"},
		{"line": 6, "at": "with", "type": "laughter", "size": "medium", "text": ""}]}
	_check("subtitles: a script of another length is refused", not subs.apply_script({"lines": [{"n": 1}]})
			and not subs.prepared)
	_check("subtitles: the script applies", subs.apply_script(script) and subs.prepared)
	var want := "\n".join(PackedStringArray([
		"[00:00:01.0] Gerald: Right, who's been at my bitter?",
		"[00:00:04.0] delivery man: Not me, guv. / Gerald: Nobody asked you.",
		"[00:00:04.0] (overlapping speech: both at once)",
		"[00:00:06.0] (big laugh)",
		"[00:00:08.0] Sign here.",
		"[00:00:09.0] (music starts: a brass sting)",
		"[00:00:20.0] " + Subtitles.LUMP_NOTE,
		"[00:00:20.0] Gerald: Later that day, then.",
		"[00:00:22.0] (medium applause)",
		"[00:00:30.0] Gerald: Goodnight. / delivery man: Night, guv.",
		"[00:00:40.0] (medium laugh)"]))
	var got := subs.chunk(0.0, 100.0)
	_check("subtitles: names, splits, events and the lump note in chunk()\n" + got, got == want)
	_check("subtitles: a chunk's events go with its lines only", subs.chunk(0.0, 5.0).split("\n").size() == 4)
	_check("subtitles: cue times unchanged", subs.cues[1]["start"] == plain.cues[1]["start"])
	var g := subs.gaps(2.0)
	# Unprepared: a gap from 6.0 to 8.0; after the big laugh the first LAUGH_HOLD seconds are not free.
	_check("gaps: unprepared has the gap after the laughed line", before_gaps.any(func(x: Dictionary) -> bool:
			return is_equal_approx(float(x["start"]), 6.0)))
	var held := true
	for x: Dictionary in g:
		if float(x["start"]) >= 5.99 and float(x["start"]) < 8.0:
			held = false
	_check("gaps: the big laugh holds the gap after its line", held)
	_check("gaps: other gaps unchanged", g.any(func(x: Dictionary) -> bool:
			return is_equal_approx(float(x["start"]), 9.0) and is_equal_approx(float(x["end"]), 20.0)))
	_check("gaps: applause holds the start of a long gap, the rest is free", g.any(func(x: Dictionary) -> bool:
			return is_equal_approx(float(x["start"]), 22.0 + Subtitles.LAUGH_HOLD) and is_equal_approx(float(x["end"]),
			30.0)))
	var built := Subtitles.from_script(script)
	_check("subtitles: built from the script alone gives the same text", built.chunk(0.0, 100.0) == want)


# --- The ledger and the keys -------------------------------------------------------------------------------------------------

func _test_ledger_and_keys() -> void:
	var ledger := Ledger.new(BASE.path_join("ledger"))
	var rec := ledger.append({"session": "", "programme": "The Larkspur Arms", "provider": "google",
		"model": "gemini-4-neon", "effort": "high", "call_type": "prepare", "input": 60000, "cache_read": 0,
		"output": 20000, "audio": 57600, "thinking": 12000, "ok": true})
	_check("ledger: a Neon call priced at 3 and 15 a million (%.4f)" % float(rec["cost"]),
			is_equal_approx(float(rec["cost"]), 0.18 + 0.30) and bool(rec["priced"]))
	_check("ledger: audio and thinking kept on the record", int(rec["audio"]) == 57600 and int(rec["thinking"]) == 12000)
	_check("ledger: Hydrogen priced", is_equal_approx(Ledger.cost("gemini-4-hydrogen", {"input": 1000000}), 1.5))
	_check("ledger: cached input at the cache price", is_equal_approx(Ledger.cost("gemini-4-neon",
			{"cache_read": 1000000}), 0.15))
	var t := Ledger.totals(ledger.read_month(Ledger.month_of(float(rec["t"]))))
	_check("ledger: totals by type and provider", t["by_type"].has("prepare") and t["by_provider"].has("google"))
	Keys.set_root(BASE.path_join("keys"))
	_check("keys: google is a provider", Keys.providers().has("google"))
	_check("keys: a Google key is stored and described", Keys.set_key("google", "AIzaTESTKEY0123456789") == ""
			and Keys.has_key("google") and Keys.describe("google", false) == "set, ends in ...6789")
	Keys.clear("google")
	_check("keys: and cleared", not Keys.has_key("google"))
	Keys.set_root(Keys.DEFAULT_ROOT)


# --- The extractor ------------------------------------------------------------------------------------------------------------

func _test_extract() -> void:
	var a := Extract.args("/films/larkspur.mkv", 1, 1795.5, 1810.25, "/tmp/out.flac")
	_check("extract: the documented command", Array(a) == ["-nostdin", "-v", "error", "-y", "-ss", "1795.500", "-t",
			"1810.250", "-i", "/films/larkspur.mkv", "-map", "0:a:1", "-vn", "-ac", "1", "-ar", "16000", "-c:a", "flac",
			"-progress", "pipe:1", "-nostats", "/tmp/out.flac"])
	_check("extract: a share has no local path", Extract.local_path("smb://host/films/x.mkv") == "")
	_check("extract: a file URL does", Extract.local_path("file:///films/a%20b.mkv") == "/films/a b.mkv")
	var x := Extract.new()
	var seen: Array = []
	var fractions: Array = []
	x.runner = func(exe: String, args: PackedStringArray, _c: Callable, on_line: Callable) -> Dictionary:
		seen.append([exe, args])
		on_line.call("out_time_us=5000000")
		var f := FileAccess.open(args[args.size() - 1], FileAccess.WRITE)
		f.store_buffer(PackedByteArray([1, 2, 3]))
		f.close()
		return {"exit": 0, "error": ""}
	x.ffmpeg = "/usr/bin/ffmpeg"
	var out := BASE.path_join("tmp/x.flac")
	var r := x.extract("/films/larkspur.mkv", 0, 0.0, 10.0, out, func() -> bool: return false,
			func(f: float) -> void: fractions.append(f))
	_check("extract: through the runner, ok", bool(r["ok"]) and r["mime"] == "audio/flac" and int(r["bytes"]) == 3)
	_check("extract: progress from ffmpeg's out_time", fractions.has(0.5) and fractions.has(1.0))
	var noop := func(_f: float) -> void: pass
	var r2 := x.extract("smb://host/x.mkv", 0, 0.0, 10.0, out, func() -> bool: return false, noop)
	_check("extract: a share is refused, not tried", r2["error"] == "share" and seen.size() == 1)
	# The real ffmpeg on a generated clip, where there is one (the WSL build machine and the headset have it).
	var ff := Extract.find_ffmpeg()
	if ff == "":
		print("  (no ffmpeg here: the real extraction is not tried)")
		return
	var clip := ProjectSettings.globalize_path(BASE.path_join("clip.mkv"))
	DirAccess.make_dir_recursive_absolute(clip.get_base_dir())
	var made := OS.execute(ff, PackedStringArray(["-nostdin", "-v", "error", "-y", "-f", "lavfi", "-i",
		"sine=frequency=440:duration=6:sample_rate=48000", "-f", "lavfi", "-i",
		"sine=frequency=880:duration=6:sample_rate=44100", "-map", "0:a", "-map", "1:a", "-ac", "2", "-c:a",
		"aac", clip]))
	_check("extract: a two-track clip was made", made == 0 and FileAccess.file_exists(clip))
	var real := Extract.new()
	var t0 := Time.get_ticks_msec()
	var rr := real.extract(clip, 1, 1.0, 3.0, BASE.path_join("tmp/real.flac"), func() -> bool: return false, noop)
	_check("extract: the real ffmpeg wrote FLAC (%s)" % rr["error"], bool(rr["ok"]) and int(rr["bytes"]) > 100)
	var probe := []
	var ffprobe := ff.get_base_dir().path_join("ffprobe")
	if FileAccess.file_exists(ffprobe):
		OS.execute(ffprobe, PackedStringArray(["-v", "error", "-show_entries",
			"stream=codec_name,sample_rate,channels:format=duration", "-of", "default=nw=1",
			ProjectSettings.globalize_path(BASE.path_join("tmp/real.flac"))]), probe)
		var info := "".join(PackedStringArray(probe))
		_check("extract: mono 16 kHz FLAC, three seconds (%s)" % info.replace("\n", " "), info.contains("codec_name=flac")
				and info.contains("sample_rate=16000") and info.contains("channels=1") and info.contains("duration=3.0"))
	print("  real extraction of 3 s took %d ms" % (Time.get_ticks_msec() - t0))


# --- Helpers ----------------------------------------------------------------------------------------------------------------

func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(sub))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: " + what)
