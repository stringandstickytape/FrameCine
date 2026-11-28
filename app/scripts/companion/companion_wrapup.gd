extends RefCounted

## The companion's wrap-up and catch-up (design section 11A; docs/companion-memory.md). After a programme, one model
## call reads the session log with the current notes and returns memory operations for the viewer file and the show
## file; the app applies at most MAX_OPS of them through the store, writes the viewing into the episode record itself
## (no model), and marks the log wrapped up. A log left unmarked (the app closed, the call failed) is done by catch_up
## at the next start.
##
## The model's output is untrusted: only {"type":"memory"} lines are read, an operation the store refuses (unknown file
## or id, too long) is dropped, and everything from the log goes into the user text as data, inside tags, with "<" and
## ">" escaped and line breaks flattened, so no remark, subtitle or lookup answer can pose as part of the prompt.
##
## The session log (one JSON file per session in the sessions folder, written by the core's session). Fields read:
##   id: String               the session's id; the file is "<id>.json" unless the log carries "_path"
##   started, ended: float    Unix times (ended 0 when the session did not end cleanly)
##   wrapped_up: bool         set here (with wrapped_up_at) once the wrap-up is done
##   show_key, show_title     the show (Memory.show_key of the library's series title; a film is its own show)
##   title: String            the episode's or film's own title, if any
##   episode_key: String      Memory.episode_key of the file
##   series, episode: int     -1 when not known
##   programme: String or Dictionary  the programme details as the companion was given them
##   position: float          how far the viewer got, in film seconds; also duration: float
##   events: [{type, at, ...}] in order, at = film seconds (or "HH:MM:SS.s"):
##       remark {id, text, shown?: bool (false: dropped, not shown)}   viewer {text}   reply {text}
##       lookup {question}   lookup_answer {question, answer}   feedback {kind: "good"|"shush", id, text}
##       memory_saved {file, id, text}
##       after the programme (docs/companion.md, "After the programme"): programme_ended {}, closing {text} (the
##       closing piece), play_next {}, and viewer / reply with after: true for the talk afterwards
##   Any other event type is skipped (passed on as nothing).
## Other fields are kept as they are when the log is marked.
##
## Public surface:
##   new(memory, sessions := "")  memory: companion_memory.gd instance; sessions defaults to memory.sessions_dir
##   run(log, complete, done)     complete: func(system_text, user_text, done_call: Callable) -> void, done_call later
##                                with {ok, text, error}; done gets {ok, error, applied: [apply results],
##                                refused: [apply results], dropped: int}
##   pending(dir := "") -> Array  unmarked logs, oldest first, each with "_path"
##   catch_up(complete, done, skip_id := "")  every pending log in turn; done gets {ok, wrapped, recorded_only,
##                                failed, left}; stops at the first failed call (the rest wait for the next start)
##   user_text(log) -> String; static parse_ops(text) -> {ops, dropped}; mark(log) -> bool

const Memory := preload("res://scripts/companion/companion_memory.gd")

const PROMPT_PATH := "res://companion/wrapup_prompt.txt"
## Operations applied from one wrap-up at most (design: five a session).
const MAX_OPS := 5
## A log older than this is recorded in its episode record without a model call.
const OLD_DAYS := 30.0

var store: Memory
var sessions_dir: String
var prompt_path := PROMPT_PATH


func _init(memory: Memory, sessions := "") -> void:
	store = memory
	sessions_dir = sessions if sessions != "" else memory.sessions_dir


## Wraps up one session log. A log already marked is done at once with nothing applied.
func run(log: Dictionary, complete: Callable, done: Callable) -> void:
	if log.get("wrapped_up", false) == true:
		done.call({"ok": true, "error": "", "applied": [], "refused": [], "dropped": 0})
		return
	var system := FileAccess.get_file_as_string(prompt_path)
	if system.strip_edges() == "":
		done.call({"ok": false, "error": "no wrap-up prompt at " + prompt_path, "applied": [], "refused": [],
			"dropped": 0})
		return
	var show_key := str(log.get("show_key", ""))
	store.remember_title(show_key, str(log.get("show_title", "")))
	# The earlier viewings in the user text must not include this one: build it first.
	var user := user_text(log)
	store.record_viewing(log)
	complete.call(system, user, func(r: Dictionary) -> void: _finish(log, show_key, r, done))


func _finish(log: Dictionary, show_key: String, r: Dictionary, done: Callable) -> void:
	if not r.get("ok", false):
		done.call({"ok": false, "error": str(r.get("error", "the call failed")), "applied": [], "refused": [],
			"dropped": 0})
		return
	var parsed := parse_ops(str(r.get("text", "")))
	var applied := []
	var refused := []
	var dropped: int = parsed["dropped"]
	for op: Dictionary in parsed["ops"]:
		if applied.size() >= MAX_OPS:
			dropped += 1
			continue
		var res: Dictionary = store.apply(op, show_key)
		if res["ok"]:
			applied.append(res)
		else:
			refused.append(res)
	if not mark(log):
		done.call({"ok": false, "error": "could not mark the log", "applied": applied, "refused": refused,
			"dropped": dropped})
		return
	done.call({"ok": true, "error": "", "applied": applied, "refused": refused, "dropped": dropped})


## The memory operations in the model's output: one JSON object a line, {"type":"memory", op, file, id?, text?}.
## Blank lines, code fences and {"type":"none"} are ignored; anything else is dropped and counted.
static func parse_ops(text: String) -> Dictionary:
	var ops := []
	var dropped := 0
	for raw in text.replace("\r\n", "\n").split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("```"):
			continue
		var json := JSON.new()
		var v: Variant = json.data if json.parse(line) == OK else null
		if not (v is Dictionary):
			dropped += 1
			continue
		var kind := str(v.get("type", ""))
		if kind == "none":
			continue
		if kind != "memory" or not (v.get("op") is String) or not (v.get("file") is String):
			dropped += 1
			continue
		var op := {"op": v["op"], "file": v["file"]}
		for k: String in ["id", "text"]:
			if v.has(k):
				op[k] = v[k]
		ops.append(op)
	return {"ops": ops, "dropped": dropped}


## The wrap-up call's user text: the programme details, the current notes, the earlier viewings and the session log,
## each in its own block, as wrapup_prompt.txt says it receives them.
func user_text(log: Dictionary) -> String:
	var parts: Dictionary = store.prompt_parts(str(log.get("show_key", "")), str(log.get("episode_key", "")),
		int(log.get("series", -1)), int(log.get("episode", -1)))
	var programme: Variant = log.get("programme", "")
	var details := JSON.stringify(programme, " ") if programme is Dictionary else str(programme)
	if details.strip_edges() == "":
		details = str(log.get("show_title", log.get("title", "(not known)")))
	var out := PackedStringArray()
	out.append("<programme_details>\n%s\n</programme_details>" % _data_block(details))
	out.append("<viewer_notes>\n%s\n</viewer_notes>" % _data_block(parts["viewer_memory"]))
	out.append("<show_notes>\n%s\n</show_notes>" % _data_block(parts["show_memory"]))
	out.append("<earlier_viewings>\n%s\n</earlier_viewings>" % _data_block(parts["episode_digest"]))
	var lines := PackedStringArray()
	for e: Variant in log.get("events", []):
		if e is Dictionary:
			var l := _event_line(e)
			if l != "":
				lines.append(l)
	if lines.is_empty():
		lines.append("(The viewer watched and nothing was said.)")
	out.append("<session_log watched_to=\"%s\">\n%s\n</session_log>" % [
		Memory.clock(Memory.seconds(log.get("position", 0.0))), "\n".join(lines)])
	return "\n\n".join(out) + "\n"


static func _event_line(e: Dictionary) -> String:
	var at := "[%s] " % Memory.clock(Memory.seconds(e.get("at", 0.0)))
	var text := _data(str(e.get("text", "")))
	match str(e.get("type", "")):
		"remark":
			if e.get("shown", true) == false:
				return ""
			return at + "remark %s: %s" % [_data(str(e.get("id", ""))), text]
		"viewer":
			return at + ("after the end, " if e.get("after", false) == true else "") + "viewer said: " + text
		"reply":
			return at + ("after the end, " if e.get("after", false) == true else "") + "companion replied: " + text
		"programme_ended":
			return at + "the programme ended"
		"closing":
			return at + "companion's closing piece: " + text
		"play_next":
			return at + "the next item in the queue was put on, at the viewer's word"
		"lookup":
			return at + "lookup asked: " + _data(str(e.get("question", text)))
		"lookup_answer":
			return at + "lookup answer to \"%s\": %s" % [_data(str(e.get("question", ""))),
				_data(str(e.get("answer", e.get("text", ""))))]
		"feedback":
			return at + "viewer feedback %s on remark %s: %s" % [_data(str(e.get("kind", ""))),
				_data(str(e.get("id", ""))), text]
		"memory_saved":
			return at + "note saved during the session (%s file, %s): %s" % [_data(str(e.get("file", ""))),
				_data(str(e.get("id", ""))), text]
	return ""


## Text from the log, made safe to sit inside a block: one line, no tags.
static func _data(s: String) -> String:
	return s.replace("<", "&lt;").replace(">", "&gt;").replace("\r", " ").replace("\n", " ").strip_edges()


## A multi-line block's text with its tags escaped.
static func _data_block(s: String) -> String:
	return s.replace("<", "&lt;").replace(">", "&gt;").strip_edges()


## Marks a log wrapped up in its file (re-read first, so fields written since are kept). Also sets it in `log`.
func mark(log: Dictionary) -> bool:
	var path := _path_of(log)
	if path == "":
		return false
	var on_disk: Variant = store.read_json(path) if FileAccess.file_exists(path) else null
	var data: Dictionary = (on_disk as Dictionary).duplicate(true) if on_disk is Dictionary else log.duplicate(true)
	data.erase("_path")
	data["wrapped_up"] = true
	data["wrapped_up_at"] = Time.get_unix_time_from_system()
	if not store.write_json(path, data):
		return false
	log["wrapped_up"] = true
	return true


func _path_of(log: Dictionary) -> String:
	if str(log.get("_path", "")) != "":
		return str(log["_path"])
	var id := str(log.get("id", ""))
	return sessions_dir.path_join(id + ".json") if Memory.safe_key(id) else ""


## Unmarked session logs, oldest first (by started, then by file name). A log that is not JSON is set aside.
func pending(dir := "") -> Array:
	var d := dir if dir != "" else sessions_dir
	var out := []
	if not DirAccess.dir_exists_absolute(d):
		return out
	var names := Array(DirAccess.get_files_at(d))
	names.sort()
	for name: String in names:
		if not name.ends_with(".json"):
			continue
		var v: Variant = store.read_json(d.path_join(name))
		if not (v is Dictionary) or v.get("wrapped_up", false) == true:
			continue
		v["_path"] = d.path_join(name)
		out.append(v)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("started", 0.0)) < float(b.get("started", 0.0)))
	return out


## Wraps up every pending log, one at a time, oldest first, skipping skip_id (the session now running). A log older than
## OLD_DAYS is recorded and marked with no call. Stops at the first failed call.
func catch_up(complete: Callable, done: Callable, skip_id := "") -> void:
	var queue := pending().filter(func(l: Dictionary) -> bool: return skip_id == "" or str(l.get("id", "")) != skip_id)
	_next(queue, complete, done, {"ok": true, "wrapped": 0, "recorded_only": 0, "failed": 0, "left": 0})


func _next(queue: Array, complete: Callable, done: Callable, summary: Dictionary) -> void:
	if queue.is_empty():
		done.call(summary)
		return
	var log: Dictionary = queue.pop_front()
	if _age_days(log) > OLD_DAYS:
		store.record_viewing(log)
		mark(log)
		summary["recorded_only"] += 1
		_next(queue, complete, done, summary)
		return
	run(log, complete, func(r: Dictionary) -> void:
		if r["ok"]:
			summary["wrapped"] += 1
			_next(queue, complete, done, summary)
		else:
			summary["ok"] = false
			summary["failed"] += 1
			summary["error"] = r["error"]
			summary["left"] = queue.size()
			done.call(summary))


func _age_days(log: Dictionary) -> float:
	var t := float(log.get("ended", 0.0))
	if t <= 0.0:
		t = float(log.get("started", 0.0))
	if t <= 0.0 and str(log.get("_path", "")) != "":
		t = float(FileAccess.get_modified_time(str(log["_path"])))
	if t <= 0.0:
		return 0.0
	return (Time.get_unix_time_from_system() - t) / 86400.0
