extends RefCounted

## One line of the companion's output, parsed and checked (docs/companion.md; design 5.3, 11A). Static; nothing here
## throws. The model writes JSON lines, one object per line; each is one of:
##   remark  {type, id, at (seconds), at_text, text, priority 1..3}   id "" when the model gave none (the scheduler
##           numbers it); priority 2 when missing, clamped to 1..3
##   reply   {type, text}
##   lookup  {type, question}
##   memory  {type, op: "add" | "replace" | "remove", file: "viewer" | "show", id, text}  (shape only: whether the id
##           exists and the text fits is the memory code's check)
##   play_next {type}  put the next item of the queue on (after the programme, at the viewer's word: the session's
##           gate decides whether it counts)
##   none    {type}   the model's "nothing to say"; the caller ignores it
## parse(line) -> {kind: "item" | "blank" | "malformed", item: Dictionary, error: String}
##   "blank": an empty line or a code fence; ignored and not counted. "malformed": anything else that does not fit;
##   the caller drops it and counts it.
## parse_time("HH:MM:SS.s") -> seconds or -1.0 (also MM:SS.s, a comma for the point, or a plain number of seconds).

const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")

const TYPES: Array[String] = ["remark", "reply", "lookup", "memory", "play_next", "none"]
const MEMORY_OPS: Array[String] = ["add", "replace", "remove"]
const MEMORY_FILES: Array[String] = ["viewer", "show"]
const MAX_TEXT := 4000
const MAX_QUESTION := 600
const MAX_ID := 24


static func parse(line: String) -> Dictionary:
	var s := line.strip_edges()
	if s == "" or s.begins_with("```"):
		return {"kind": "blank", "item": {}, "error": ""}
	var j := JSON.new()
	if j.parse(s) != OK:
		return _bad("not JSON")
	if typeof(j.data) != TYPE_DICTIONARY:
		return _bad("not an object")
	var d: Dictionary = j.data
	var type := str(d.get("type", ""))
	match type:
		"remark":
			return _remark(d)
		"reply":
			var text := _text(d, "text", MAX_TEXT)
			if text == "":
				return _bad("reply without text")
			return _ok({"type": "reply", "text": text})
		"lookup":
			var q := _text(d, "question", MAX_QUESTION)
			if q == "":
				return _bad("lookup without a question")
			return _ok({"type": "lookup", "question": q})
		"memory":
			return _memory(d)
		"play_next":
			return _ok({"type": "play_next"})
		"none":
			return _ok({"type": "none"})
	return _bad("unknown type %s" % type.substr(0, 20))


static func parse_time(value: Variant) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value) if float(value) >= 0.0 else -1.0
	if typeof(value) != TYPE_STRING:
		return -1.0
	var s := str(value).strip_edges()
	if s.is_valid_float() and not s.contains(":"):
		return float(s) if float(s) >= 0.0 else -1.0
	return Subtitles.parse_time(s)


static func _remark(d: Dictionary) -> Dictionary:
	var text := _text(d, "text", MAX_TEXT)
	if text == "":
		return _bad("remark without text")
	var at := parse_time(d.get("at"))
	if at < 0.0:
		return _bad("remark without a time")
	var id := ""
	var raw_id: Variant = d.get("id")
	if typeof(raw_id) == TYPE_STRING:
		id = str(raw_id).strip_edges()
	elif typeof(raw_id) == TYPE_INT or typeof(raw_id) == TYPE_FLOAT:
		id = "r%04d" % int(raw_id)
	if id.length() > MAX_ID:
		return _bad("remark id too long")
	var priority := 2
	var p: Variant = d.get("priority", 2)
	if typeof(p) == TYPE_INT or typeof(p) == TYPE_FLOAT:
		priority = int(round(float(p)))
	elif typeof(p) == TYPE_STRING and str(p).is_valid_int():
		priority = int(str(p))
	elif p != null:
		return _bad("remark priority not a number")
	return _ok({"type": "remark", "id": id, "at": at, "at_text": str(d.get("at")), "text": text,
		"priority": clampi(priority, 1, 3)})


static func _memory(d: Dictionary) -> Dictionary:
	var op := str(d.get("op", ""))
	var file := str(d.get("file", ""))
	if not MEMORY_OPS.has(op):
		return _bad("memory op %s" % op.substr(0, 20))
	if not MEMORY_FILES.has(file):
		return _bad("memory file %s" % file.substr(0, 20))
	var id := str(d.get("id", "")).strip_edges() if d.get("id") != null else ""
	var text := _text(d, "text", MAX_TEXT)
	if op != "add" and id == "":
		return _bad("memory %s without an id" % op)
	if op != "remove" and text == "":
		return _bad("memory %s without text" % op)
	var item := {"type": "memory", "op": op, "file": file}
	if id != "":
		item["id"] = id
	if text != "":
		item["text"] = text
	return _ok(item)


## A string field, stripped; "" when missing, not a string, or longer than `limit`.
static func _text(d: Dictionary, key: String, limit: int) -> String:
	var v: Variant = d.get(key)
	if typeof(v) != TYPE_STRING:
		return ""
	var s := str(v).strip_edges()
	return "" if s.length() > limit else s


static func _ok(item: Dictionary) -> Dictionary:
	return {"kind": "item", "item": item, "error": ""}


static func _bad(why: String) -> Dictionary:
	return {"kind": "malformed", "item": {}, "error": why}
