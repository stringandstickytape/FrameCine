extends RefCounted

## The preparation pass (docs/companion-prepare.md): before a programme starts, a model that listens to its audio
## turns the subtitles into a script: who says each line, what was really said (subtitles shorten and paraphrase), a
## line two people share split in two, and what is heard besides speech (laughter, music, ...). The model is given the
## numbered lines with their times and returns line numbers only: no time from the model is ever used. This base is
## the vendor-independent part: the lumps, the questions, the checks and retries, the merging, threading and
## progress. A vendor (companion_prepare_gemini.gd) supplies the upload and the call.
##
## Lumps: the audio is cut into lumps of at most about LUMP_SECONDS, each cut in a silence between cues near the
## mark (never inside a cue; a gap of GOOD_GAP or more preferred, a long one better), each lump its own audio file,
## upload and calls, with only its own lines. A programme under ONE_LUMP_UNDER seconds is one lump. Within a lump the
## lines go LINES_PER_CALL at a time (one answer's output limit), against the same upload. Each call is told the
## speakers so far, each with a description and EXAMPLES earlier lines, to reuse their ids; it lists only new ones.
## An answer cut short is salvaged and the rest asked for again from the last complete line. Lines that fail the
## checks are asked for once more; what fails again stays the original, unlabelled line. A lump that is blocked
## (recitation, safety) keeps its original lines; the other lumps keep theirs. After the last lump the speakers are
## reconciled by name (companion_prepare_check.gd). Fatal errors (no key accepted, network, busy) end the pass.
##
##   var p := preload("res://scripts/companion/companion_prepare_gemini.gd").new(api_key)
##   p.prepare(request) -> id     request: {lines: [{n, start, end, text, colour?}] (n from 1, the cue order),
##       media_path, audio_track (position among the file's audio tracks, 0 = first), duration, programme (the
##       details text), english ("British"), model ("" = default), effort ("" = default),
##       done_lumps: {index: lump result} (cached lumps from an interrupted pass: not done again),
##       lumps (optional: a plan_lumps() result to use as it is)}
##   p.poll()                     every frame on the main thread: signals come from here
##   p.cancel(id)                 stops at the next step; the upload is deleted, the temporary audio too
##   p.busy() -> bool             a pass is in flight: keep the object alive and keep polling it until false
##   p.shutdown()                 quitting: everything cancelled and joined, no signals
##   p.progress_info(id) -> {stage, fraction, lump (1-based), lumps}
##   signal progress(id, stage, fraction)  stage: "extracting" | "uploading" | "listening" | "checking"
##   signal lump_done(id, lump)            one lump finished (prepared, blocked or fallback): cache it
##   signal called(id, call)               one model call: {model, effort, usage: {input, cache_read, output, audio,
##                                         thinking}, ok, error, total_ms} for the ledger
##   signal finished(id, result)           {ok, error ("" | "cancelled" | "no_audio" | "auth" | "credits" | "busy" |
##                                         "network" | "bad_request" | "upload"), message, script (assemble()), lumps}
##   provider_name(), models() -> [{id, name}], efforts() -> [String]   (the vendor's)
## A lump result: {index, from, to, first, last, status: "prepared" | "blocked" | "fallback", block (the code),
##   speakers: [{id, name, description, note}], lines: {"n": [{speaker, text}]} (only the labelled ones), events}
## Static, no network: plan_lumps(lines, duration), ask_text(ask), assemble(lines, lumps, results, meta),
##   examples_for(speakers, lines_by_n, texts) (the earlier lines of each speaker)
## Injected (tests): threaded (false: the pass runs inside poll()), extractor (an object with
##   extract(media_path, track, from_s, length_s, out_path, cancelled: Callable, on_progress: Callable) -> {ok,
##   path, mime, error}), tmp_dir, clock_ms (Callable -> ms).

const Check := preload("res://scripts/companion/companion_prepare_check.gd")
const Extract := preload("res://scripts/companion/companion_audio_extract.gd")

signal progress(id: int, stage: String, fraction: float)
signal lump_done(id: int, lump: Dictionary)
signal called(id: int, call: Dictionary)
signal finished(id: int, result: Dictionary)

const PROMPT := "res://companion/prepare_prompt.txt"
const LUMP_SECONDS := 1800.0
## A programme shorter than this is one lump (a 33-minute episode is not cut for three minutes).
const ONE_LUMP_UNDER := 2100.0
## Where a cut may go around the mark: up to this much before it...
const CUT_BEFORE := 300.0
## ...or this much after it.
const CUT_AFTER := 120.0
## A silence at least this long is a good place to cut; a shorter one only when there is none.
const GOOD_GAP := 1.0
## Audio kept either side of a lump's lines, so a first word or a last laugh is not clipped.
const PAD_SECONDS := 1.0
const LINES_PER_CALL := 200
## Earlier lines of each known speaker shown to a later call.
const EXAMPLES := 3
## Answers cut short in a row that are followed up before the rest counts as failing.
const MAX_CONTINUATIONS := 4
## The temporary audio (deleted after upload; companion.gd clears the folder when the feature first runs).
const TMP_DIR := "user://companion/tmp"
## Errors that end the whole pass (anything else is dealt with per lump).
const FATAL: Array[String] = ["auth", "credits", "busy", "network", "bad_request", "upload", "no_audio", "cancelled"]
## The weights of the stages within one lump, for the progress fraction.
const WEIGHTS := {"extracting": 0.15, "uploading": 0.2, "listening": 0.55, "checking": 0.1}

var threaded := true
var extractor: Object = null
var tmp_dir := TMP_DIR
var clock_ms: Callable = func() -> int: return Time.get_ticks_msec()

var _next_id := 1
var _jobs := {}
var _mutex := Mutex.new()


func provider_name() -> String:
	return ""


func models() -> Array[Dictionary]:
	return []


func efforts() -> Array[String]:
	return []


func prepare(request: Dictionary) -> int:
	var id := _next_id
	_next_id += 1
	var job := Job.new()
	job.id = id
	job.request = request.duplicate(true)
	_jobs[id] = job
	if threaded:
		job.thread = Thread.new()
		job.thread.start(_run.bind(job))
	return id


## Quitting: every pass cancelled and its worker joined (each stops at its next check: a network read, ffmpeg's
## pipe), with no signals.
func shutdown() -> void:
	for id: int in _jobs.keys():
		var job: Job = _jobs[id]
		job.cancelled = true
		if job.thread != null and job.thread.is_started():
			job.thread.wait_to_finish()
	_jobs.clear()


## A pass is still in flight (its worker not yet joined by poll()): keep the object and keep polling it.
func busy() -> bool:
	return not _jobs.is_empty()


func cancel(id: int) -> void:
	var job: Job = _jobs.get(id)
	if job != null:
		job.cancelled = true


func progress_info(id: int) -> Dictionary:
	var job: Job = _jobs.get(id)
	if job == null:
		return {}
	_mutex.lock()
	var d := {"stage": job.stage, "fraction": job.fraction, "lump": job.lump + 1, "lumps": job.lumps}
	_mutex.unlock()
	return d


func poll() -> void:
	for id: int in _jobs.keys():
		var job: Job = _jobs.get(id)
		if job == null:
			continue
		if not threaded and not job.ran:
			job.ran = true
			_run(job)
		_mutex.lock()
		var events := job.events
		job.events = []
		_mutex.unlock()
		for e: Array in events:
			match str(e[0]):
				"progress":
					progress.emit(id, e[1], e[2])
				"lump":
					lump_done.emit(id, e[1])
				"call":
					called.emit(id, e[1])
				"finished":
					if job.thread != null:
						job.thread.wait_to_finish()
					_jobs.erase(id)
					finished.emit(id, e[1])


# --- Vendor hooks (run on the worker thread; blocking) --------------------------------------------------------------

## Uploads one lump's audio. -> {ok, error, message, handle}
func _upload(_job: Job, _path: String, _mime: String) -> Dictionary:
	return {"ok": false, "error": "bad_request", "message": "no vendor"}


## One call: the system text, the question and the uploaded audio. -> {ok, error ("" | "blocked" | a FATAL name),
## block (the vendor's block code), message, text (the answer), cut (cut short by the output limit), usage, model,
## total_ms}
func _ask(_job: Job, _handle: Variant, _system: String, _text: String) -> Dictionary:
	return {"ok": false, "error": "bad_request", "message": "no vendor"}


## Deletes an upload (best effort).
func _forget(_job: Job, _handle: Variant) -> void:
	pass


# --- The pass ----------------------------------------------------------------------------------------------------------

func _run(job: Job) -> void:
	var req := job.request
	var lines: Array = req.get("lines", [])
	var lumps: Array = req.get("lumps", [])
	if lumps.is_empty():
		lumps = plan_lumps(lines, float(req.get("duration", 0.0)))
	job.lumps = lumps.size()
	var system := FileAccess.get_file_as_string(PROMPT)
	var by_n := {}
	for l: Dictionary in lines:
		by_n[int(l["n"])] = l
	var results := {}
	var speakers: Array = []
	var texts := {}
	var done: Dictionary = req.get("done_lumps", {})
	var error := ""
	var message := ""
	for i in lumps.size():
		var lump: Dictionary = lumps[i]
		job.lump = i
		var cached: Variant = done.get(i, done.get(str(i)))
		if cached is Dictionary:
			results[i] = cached
			_learn(cached, speakers, texts)
			continue
		if job.cancelled:
			error = "cancelled"
			break
		var r := _do_lump(job, lump, by_n, speakers, texts, system)
		if str(r.get("error", "")) != "":
			error = str(r["error"])
			message = str(r.get("message", ""))
			break
		results[i] = r["lump"]
		_learn(r["lump"], speakers, texts)
		_event(job, ["lump", r["lump"]])
	_set_stage(job, "checking", 1.0)
	var meta := {"model": str(req.get("model", "")), "effort": str(req.get("effort", "")),
		"provider": provider_name()}
	var script := assemble(lines, lumps, results, meta)
	var any := false
	for k: Variant in results:
		any = any or str(results[k].get("status", "")) == "prepared"
	_event(job, ["finished", {"ok": error == "" and any, "error": error if error != "" else ("" if any
			else "nothing_prepared"), "message": message, "script": script, "lumps": results}])


## One lump: its audio, the upload, the calls, the checks. -> {lump} or {error, message}
func _do_lump(job: Job, lump: Dictionary, by_n: Dictionary, speakers: Array, texts: Dictionary,
		system: String) -> Dictionary:
	var req := job.request
	_set_stage(job, "extracting", 0.0)
	var ex: Object = extractor if extractor != null else Extract.new()
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var out := tmp_dir.path_join("prepare-%d-%d.flac" % [job.id, int(lump["index"])])
	var a: Dictionary = ex.call("extract", str(req.get("media_path", "")), int(req.get("audio_track", 0)),
			float(lump["from"]), float(lump["to"]) - float(lump["from"]), out,
			func() -> bool: return job.cancelled,
			func(f: float) -> void: _set_stage(job, "extracting", f))
	if job.cancelled:
		_remove(str(a.get("path", out)))
		return {"error": "cancelled"}
	if not bool(a.get("ok", false)):
		_remove(str(a.get("path", out)))
		return {"error": "no_audio", "message": str(a.get("error", ""))}
	_set_stage(job, "uploading", 0.0)
	var up := _upload(job, str(a["path"]), str(a.get("mime", "audio/flac")))
	# The audio is not needed once uploaded (or once the upload failed).
	_remove(str(a["path"]))
	if job.cancelled:
		if up.get("ok", false):
			_forget(job, up["handle"])
		return {"error": "cancelled"}
	if not bool(up.get("ok", false)):
		return {"error": str(up.get("error", "upload")), "message": str(up.get("message", ""))}
	_set_stage(job, "listening", 0.0)
	var r := _label(job, lump, up["handle"], by_n, speakers, texts, system)
	_forget(job, up["handle"])
	return r


## The calls for one lump's lines: ranges, continuations of cut answers, one retry of what failed.
func _label(job: Job, lump: Dictionary, handle: Variant, by_n: Dictionary, speakers: Array, texts: Dictionary,
		system: String) -> Dictionary:
	var numbers: Array = range(int(lump["first"]), int(lump["last"]) + 1)
	var known: Array = speakers.duplicate(true)
	var my_texts := texts.duplicate(true)
	var labelled := {}
	var events: Array = []
	var failing: Array = []
	var res := {"index": lump["index"], "from": lump["from"], "to": lump["to"], "first": lump["first"],
		"last": lump["last"], "status": "prepared", "block": "", "speakers": [], "lines": {}, "events": []}
	var ranges: Array = []
	for i in range(0, numbers.size(), LINES_PER_CALL):
		ranges.append(numbers.slice(i, i + LINES_PER_CALL))
	ranges.append([])  # the retry slot, filled below
	var calls := 0
	var total_calls := ranges.size() - 1
	for ri in ranges.size():
		var todo: Array = ranges[ri]
		var retry := ri == ranges.size() - 1
		if retry:
			todo = failing.duplicate()
			failing = []
			if todo.is_empty():
				break
		var conts := 0
		while not todo.is_empty():
			if job.cancelled:
				return {"error": "cancelled"}
			var ask := {"lump": lump, "numbers": todo, "lines": by_n, "speakers": known, "texts": my_texts,
				"retry": retry, "programme": job.request.get("programme", ""),
				"english": job.request.get("english", "British"), "lump_count": job.lumps}
			_set_stage(job, "listening", clampf(float(calls) / maxf(total_calls, 1.0), 0.0, 0.95))
			var r := _ask(job, handle, system, ask_text(ask))
			calls += 1
			_event(job, ["call", {"model": str(r.get("model", job.request.get("model", ""))),
				"effort": str(job.request.get("effort", "")), "usage": r.get("usage", {}), "ok": bool(r.get("ok")),
				"error": str(r.get("error", "")), "total_ms": int(r.get("total_ms", 0))}])
			if str(r.get("error", "")) == "blocked":
				res["status"] = "blocked"
				res["block"] = str(r.get("block", ""))
				res["lines"] = {}
				res["events"] = []
				res["speakers"] = []
				return {"lump": res}
			if str(r.get("error", "")) != "":
				return {"error": str(r["error"]), "message": str(r.get("message", ""))}
			var cut := bool(r.get("cut", false))
			var c := Check.check(str(r.get("text", "")), todo, known.map(func(s: Dictionary) -> String:
				return str(s["id"])), cut)
			for s: Dictionary in c["new_speakers"]:
				known.append(s)
				(res["speakers"] as Array).append(s)
			var got: Dictionary = c["lines"]
			var top := -1
			for n: int in got:
				labelled[n] = got[n]
				top = maxi(top, n)
				for p: Dictionary in got[n]:
					var sid := str(p["speaker"])
					if not my_texts.has(sid):
						my_texts[sid] = []
					if (my_texts[sid] as Array).size() < EXAMPLES:
						(my_texts[sid] as Array).append(str(p["text"]))
			events.append_array(c["events"])
			failing.append_array(c["failing"])
			if not cut:
				break
			# Cut short: the rest, from after the last complete line.
			var rest: Array = []
			for n: int in todo:
				if n > top and not labelled.has(n) and not (c["failing"] as Array).has(n):
					rest.append(n)
			if got.is_empty():
				conts += 1
			else:
				conts = 0
			if conts >= MAX_CONTINUATIONS:
				failing.append_array(rest)
				break
			todo = rest
	var out_lines := {}
	for n: int in labelled:
		out_lines[str(n)] = labelled[n]
	res["lines"] = out_lines
	res["events"] = events
	res["status"] = "prepared" if not labelled.is_empty() else "fallback"
	return {"lump": res}


func _learn(lump: Dictionary, speakers: Array, texts: Dictionary) -> void:
	var have := {}
	for s: Dictionary in speakers:
		have[str(s["id"])] = true
	for s: Dictionary in lump.get("speakers", []):
		if not have.has(str(s["id"])):
			speakers.append(s)
			have[str(s["id"])] = true
	var lines: Dictionary = lump.get("lines", {})
	var keys := lines.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) < int(b))
	for k: Variant in keys:
		for p: Dictionary in lines[k]:
			var sid := str(p["speaker"])
			if not texts.has(sid):
				texts[sid] = []
			if (texts[sid] as Array).size() < EXAMPLES:
				(texts[sid] as Array).append(str(p["text"]))


func _set_stage(job: Job, stage: String, within: float) -> void:
	var before := 0.0
	for s: String in ["extracting", "uploading", "listening", "checking"]:
		if s == stage:
			break
		before += float(WEIGHTS[s])
	var per := (before + float(WEIGHTS.get(stage, 0.0)) * clampf(within, 0.0, 1.0))
	var f := (float(job.lump) + per) / maxf(float(job.lumps), 1.0) if stage != "checking" or within < 1.0 else 1.0
	_mutex.lock()
	var changed := stage != job.stage or absf(f - job.fraction) >= 0.01
	job.stage = stage
	job.fraction = f
	_mutex.unlock()
	if changed:
		_event(job, ["progress", stage, f])


func _event(job: Job, e: Array) -> void:
	_mutex.lock()
	job.events.append(e)
	_mutex.unlock()


static func _remove(path: String) -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


# --- Static: lumps, questions, the script ------------------------------------------------------------------------------

## The lumps for these lines: [{index, from, to, first, last}] (audio seconds; line numbers, inclusive). Each cut is
## in a silence between two cues, the best one in [mark - CUT_BEFORE, mark + CUT_AFTER]: a gap of GOOD_GAP or more
## nearest the mark, a long gap (a scene change, often) a little preferred; with none, the longest gap there; with no
## gap at all (wall-to-wall cues), the boundary nearest the mark. Never inside a cue.
static func plan_lumps(lines: Array, duration := 0.0) -> Array:
	var out: Array = []
	if lines.is_empty():
		return out
	var end := maxf(duration, float(lines[-1]["end"]))
	var first_i := 0
	var from := 0.0
	while first_i < lines.size():
		var start_s := float(lines[first_i]["start"])
		if end - start_s <= ONE_LUMP_UNDER or end - from <= ONE_LUMP_UNDER:
			out.append({"index": out.size(), "from": from, "to": end, "first": int(lines[first_i]["n"]),
				"last": int(lines[-1]["n"])})
			break
		var mark := from + LUMP_SECONDS
		var best := -1
		var best_score := INF
		for i in range(first_i, lines.size() - 1):
			var gap_from := float(lines[i]["end"])
			var gap_to := float(lines[i + 1]["start"])
			var cut := (gap_from + gap_to) / 2.0
			if cut < mark - CUT_BEFORE:
				continue
			if cut > mark + CUT_AFTER:
				break
			var gap := maxf(gap_to - gap_from, 0.0)
			var score := absf(cut - mark)
			if gap < GOOD_GAP:
				score += 10000.0 - gap * 1000.0
			else:
				score -= minf(gap, 10.0) * 6.0
			if score < best_score:
				best_score = score
				best = i
		if best < 0:
			# No boundary in the window (one cue spans it): the first boundary after the window's start.
			for i in range(first_i, lines.size() - 1):
				if float(lines[i]["end"]) >= mark - CUT_BEFORE:
					best = i
					break
			if best < 0:
				best = lines.size() - 2
		var cut_s := maxf((float(lines[best]["end"]) + float(lines[best + 1]["start"])) / 2.0,
				float(lines[best]["end"]))
		out.append({"index": out.size(), "from": from, "to": cut_s, "first": int(lines[first_i]["n"]),
			"last": int(lines[best]["n"])})
		from = cut_s
		first_i = best + 1
	# Pad each lump's audio a little, never past the neighbour's first or last cue.
	for i in out.size():
		var l: Dictionary = out[i]
		l["from"] = maxf(0.0, float(l["from"]) - (PAD_SECONDS if i > 0 else 0.0))
		l["to"] = float(l["to"]) + (PAD_SECONDS if i < out.size() - 1 else 0.0)
	return out


## The user text of one call: what is wanted, the known speakers with examples, and the numbered lines with their
## times from the start of this lump's audio.
static func ask_text(ask: Dictionary) -> String:
	var lump: Dictionary = ask["lump"]
	var base := float(lump["from"])
	var numbers: Array = ask["numbers"]
	var by_n: Dictionary = ask["lines"]
	var out := PackedStringArray()
	var count := int(ask.get("lump_count", 1))
	out.append("<programme>%s</programme>" % _esc(str(ask.get("programme", ""))))
	out.append("<english>%s</english>" % _esc(str(ask.get("english", "British"))))
	out.append("<audio>Part %d of %d of the programme: %s long. Times below are from the start of this audio.</audio>"
			% [int(lump["index"]) + 1, count, _clock(float(lump["to"]) - base)])
	var speakers: Array = ask.get("speakers", [])
	var texts: Dictionary = ask.get("texts", {})
	if speakers.is_empty():
		out.append("<known_speakers>None yet: list everyone who speaks in these lines.</known_speakers>")
	else:
		out.append("<known_speakers>")
		for s: Dictionary in speakers:
			var ex: Array = texts.get(str(s["id"]), [])
			var quoted := PackedStringArray()
			for t: Variant in ex.slice(0, EXAMPLES):
				quoted.append("\"%s\"" % _esc(str(t)))
			out.append("%s: %s%s%s%s" % [s["id"], _esc(str(s.get("name", ""))) if str(s.get("name", "")) != ""
					else "(no name)", "; " + _esc(str(s.get("description", ""))) if str(s.get("description", "")) != ""
					else "", "; " + _esc(str(s.get("note", ""))) if str(s.get("note", "")) != "" else "",
					"; said: " + ", ".join(quoted) if not quoted.is_empty() else ""])
		out.append("</known_speakers>")
	if bool(ask.get("retry", false)):
		out.append("<retry>These lines came back incomplete or inconsistent last time. Answer for exactly these line "
				+ "numbers.</retry>")
	out.append("<lines first=\"%d\" last=\"%d\" count=\"%d\">" % [int(numbers[0]), int(numbers[-1]), numbers.size()])
	for n: Variant in numbers:
		var l: Dictionary = by_n[int(n)]
		var colour := str(l.get("colour", ""))
		out.append("%d [%s-%s]%s %s" % [int(n), _clock(float(l["start"]) - base), _clock(float(l["end"]) - base),
				" (%s)" % colour if colour != "" else "", _esc(str(l["text"]))])
	out.append("</lines>")
	return "\n".join(out)


## The prepared script, for the store and companion_subtitles.gd: {version, made, provider, model, effort, speakers,
## lumps: [{index, from, to, first, last, status, block}], lines: [{n, start, end, original, parts: [{speaker, text,
## added (only when true: speech the subtitles missed)}], labelled (the pass answered for it), lump}], events: [{line,
## at, type, size, text}], complete}. A line not labelled is shown as its original text; a labelled one with no
## parts is not speech (its event says what it is).
static func assemble(lines: Array, lumps: Array, results: Dictionary, meta: Dictionary) -> Dictionary:
	var speakers: Array = []
	var out_lines: Array = []
	var events: Array = []
	var lump_rows: Array = []
	var have := {}
	var complete := true
	var of_n := {}
	for i in lumps.size():
		var l: Dictionary = lumps[i]
		var r: Variant = results.get(i, results.get(str(i)))
		var row := {"index": i, "from": l["from"], "to": l["to"], "first": l["first"], "last": l["last"],
			"status": "missing", "block": ""}
		if r is Dictionary:
			row["status"] = str(r.get("status", "fallback"))
			row["block"] = str(r.get("block", ""))
			for s: Dictionary in r.get("speakers", []):
				if not have.has(str(s["id"])):
					have[str(s["id"])] = true
					speakers.append(s.duplicate())
			var ls: Dictionary = r.get("lines", {})
			for k: Variant in ls:
				of_n[int(k)] = ls[k]
			for e: Dictionary in r.get("events", []):
				events.append(e.duplicate())
		else:
			complete = false
		lump_rows.append(row)
	for l: Dictionary in lines:
		var n := int(l["n"])
		var lump_i := 0
		for row: Dictionary in lump_rows:
			if n >= int(row["first"]) and n <= int(row["last"]):
				lump_i = int(row["index"])
		var parts: Array = []
		for p: Dictionary in of_n.get(n, []):
			var part := {"speaker": str(p["speaker"]), "text": str(p["text"])}
			if bool(p.get("added", false)):
				part["added"] = true
			parts.append(part)
		out_lines.append({"n": n, "start": float(l["start"]), "end": float(l["end"]), "original": str(l["text"]),
			"parts": parts, "labelled": of_n.has(n), "lump": lump_i})
	var rec := Check.reconcile(speakers, out_lines)
	# Only speakers that say something.
	var used := {}
	for l: Dictionary in out_lines:
		for p: Dictionary in l["parts"]:
			used[str(p["speaker"])] = true
	var kept: Array = (rec["speakers"] as Array).filter(func(s: Dictionary) -> bool: return used.has(str(s["id"])))
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["line"]) < int(b["line"]) or (int(a["line"]) == int(b["line"]) and str(a["at"]) == "with"
				and str(b["at"]) == "after"))
	return {"version": 1, "made": Time.get_unix_time_from_system(),
		"date": Time.get_date_string_from_system(true), "provider": str(meta.get("provider", "")),
		"model": str(meta.get("model", "")), "effort": str(meta.get("effort", "")), "speakers": kept,
		"lumps": lump_rows, "lines": out_lines, "events": events, "complete": complete}


static func _clock(s: float) -> String:
	var t := int(round(maxf(s, 0.0) * 10.0))
	return "%02d:%02d:%02d.%d" % [t / 36000, (t / 600) % 60, (t / 10) % 60, t % 10]


static func _esc(s: String) -> String:
	return s.replace("<", "&lt;").replace(">", "&gt;").replace("\n", " ")


## One preparation in flight. Fields written by the worker are read by poll() under the mutex.
class Job:
	var id := 0
	var request := {}
	var thread: Thread
	var ran := false
	var cancelled := false
	var stage := ""
	var fraction := 0.0
	var lump := 0
	var lumps := 0
	var events: Array = []
