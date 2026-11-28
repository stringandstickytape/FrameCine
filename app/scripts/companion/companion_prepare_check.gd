extends RefCounted

## The preparation pass's checks (docs/companion-prepare.md): everything about the model's answer that code decides,
## with no network and no files. The model labels numbered subtitle lines with speakers, corrects their words, splits
## a line two people share, and lists what is heard besides speech; it never gives a time. This script checks one
## answer against the line numbers asked for (point 9 of the design: every number exactly once, a split line as its
## parts, every speaker from the one list, nothing extra), salvages the complete lines of an answer cut short, and
## after the last lump reconciles the speaker list (two entries with the same name are one person; a description alone
## never merges anyone).
##
##   const Check := preload("res://scripts/companion/companion_prepare_check.gd")
##   Check.schema() -> Dictionary        the JSON schema sent as the response format (JSON Schema subset)
##   Check.check(answer, asked, known_ids, cut := false) -> {
##       lines: {n: [{speaker, text, added?}]} (added: speech the subtitles missed, put on this line; a line that is
##       not speech, such as "[LAUGHTER]" or on-screen text, has no parts and must have an event),
##       failing: [n] (missing, duplicated, unknown speaker, empty text, no parts and no event, only added words),
##       new_speakers: [{id, name, description, note}], events: [{line, at: "after"|"with", type, size, text}]
##       (from each line's own "events", so a cut answer keeps the events of the lines it kept),
##       extra: int (line numbers not asked for, ignored), problems: [String], parsed: bool}
##     answer: the answer's text (JSON) or an already parsed Dictionary; cut: the answer was cut short (its text is
##     salvaged, and its missing numbers are not "failing" but left for the caller to ask again)
##   Check.salvage(text) -> {speakers: [...], lines: [...]}   the complete objects of a cut-off answer
##   Check.reconcile(speakers, lines) -> {speakers, map: {old id: kept id}}  merges by name; lines' parts rewritten
##   Check.speaker_label(speaker) -> String    the name, else the description, else the id
##   Check.event_text(event) -> String         "(big laugh)", "(music starts: a brass sting)" ...
##   Check.normal_name(name) -> String
##   EVENT_TYPES, SIZES, MAX_TEXT

## What can be heard besides the dialogue, as the model must name it.
## "caption": on-screen text that a subtitle line gives (a sign, a title card), not speech.
const EVENT_TYPES: Array[String] = ["laughter", "applause", "gasp", "overlapping_speech", "music_start", "music_end",
	"music_sting", "sound_effect", "caption"]
## How big a laugh (or applause, or a gasp) is; "none" where it does not apply.
const SIZES: Array[String] = ["small", "medium", "big", "none"]
## A corrected line longer than this is cut (a model that ran on would fill the prompt with it).
const MAX_TEXT := 600
const MAX_NAME := 80
const MAX_DESCRIPTION := 120
const MAX_EVENT_TEXT := 120


## The response schema. Short property names keep the answer small (every line has them) and the compiled schema
## simple, as Google's structured output guide asks.
static func schema() -> Dictionary:
	return {
		"type": "object",
		"properties": {
			"speakers": {"type": "array", "description": "Speakers not in the known list you were given.",
				"items": {"type": "object", "properties": {
					"id": {"type": "string", "description": "s1, s2, ... continuing after the known ids"},
					"name": {"type": "string", "description": "The name used in the programme, or empty"},
					"description": {"type": "string", "description": "Who they are, in a few words"},
					"note": {"type": "string", "description": "e.g. the presenter; may be empty"}},
					"required": ["id", "name", "description", "note"]}},
			"lines": {"type": "array", "items": {"type": "object", "properties": {
				"n": {"type": "integer", "description": "The line number as given"},
				"parts": {"type": "array", "description": "Empty when the line is not speech (then it has an event)",
					"items": {"type": "object", "properties": {
					"s": {"type": "string", "description": "Speaker id"},
					"t": {"type": "string", "description": "What was actually said"},
					"added": {"type": "boolean", "description": "Speech the subtitles missed, added to this line"}},
					"required": ["s", "t", "added"]}},
				"events": {"type": "array", "description": "What is heard with or after this line; often none",
					"items": {"type": "object", "properties": {
						"at": {"type": "string", "enum": ["with", "after"]},
						"type": {"type": "string", "enum": EVENT_TYPES},
						"size": {"type": "string", "enum": SIZES},
						"text": {"type": "string", "description": "A short description"}},
						"required": ["at", "type", "size", "text"]}}},
				"required": ["n", "parts", "events"]}},
		},
		"required": ["speakers", "lines"],
	}


static func check(answer: Variant, asked: Array, known_ids: Array, cut := false) -> Dictionary:
	var out := {"lines": {}, "failing": [], "new_speakers": [], "events": [], "extra": 0, "problems": [],
		"parsed": false}
	var d: Dictionary = {}
	if answer is Dictionary:
		d = answer
		out["parsed"] = true
	else:
		var j := JSON.new()
		if j.parse(str(answer)) == OK and j.data is Dictionary:
			d = j.data
			out["parsed"] = true
		elif cut:
			d = salvage(str(answer))
		else:
			(out["problems"] as Array).append("the answer is not a JSON object")
	var asked_set := {}
	for n: Variant in asked:
		asked_set[int(n)] = true
	# Speakers: new ones only; a known id listed again is the known speaker.
	var ids := {}
	for k: Variant in known_ids:
		ids[str(k)] = true
	for s: Variant in _array(d.get("speakers")):
		if not (s is Dictionary):
			continue
		var id := str(s.get("id", "")).strip_edges()
		if id == "" or id.length() > 16:
			(out["problems"] as Array).append("a speaker with no usable id")
			continue
		if ids.has(id):
			continue
		ids[id] = true
		(out["new_speakers"] as Array).append({"id": id,
			"name": str(s.get("name", "")).strip_edges().left(MAX_NAME),
			"description": str(s.get("description", "")).strip_edges().left(MAX_DESCRIPTION),
			"note": str(s.get("note", "")).strip_edges().left(MAX_DESCRIPTION)})
	# Lines: each asked number exactly once, every part with a known speaker and some words.
	var seen := {}
	var bad := {}
	for l: Variant in _array(d.get("lines")):
		if not (l is Dictionary) or not _is_int(l.get("n")):
			(out["problems"] as Array).append("a line with no number")
			continue
		var n := int(l["n"])
		if not asked_set.has(n):
			out["extra"] = int(out["extra"]) + 1
			continue
		if seen.has(n):
			bad[n] = "line %d came back twice" % n
			continue
		seen[n] = true
		var parts: Array = []
		var why := ""
		var heard := 0
		for e: Variant in _array(l.get("events")):
			if e is Dictionary and str(e.get("type", "")) in EVENT_TYPES:
				heard += 1
		for p: Variant in _array(l.get("parts")):
			if not (p is Dictionary):
				why = "line %d has a part that is not an object" % n
				break
			var sid := str(p.get("s", "")).strip_edges()
			var text := _one_line(str(p.get("t", "")))
			if not ids.has(sid):
				why = "line %d has an unknown speaker %s" % [n, sid.left(16)]
				break
			if text == "":
				why = "line %d came back with no words" % n
				break
			var part := {"speaker": sid, "text": text.left(MAX_TEXT)}
			if bool(p.get("added", false)):
				part["added"] = true
			parts.append(part)
		# A line that is not speech ([LAUGHTER], a caption) has no parts, and then must say what it is as an event.
		if why == "" and parts.is_empty() and heard == 0:
			why = "line %d has no parts and no event" % n
		elif why == "" and heard == 0 and parts.all(func(q: Dictionary) -> bool: return q.has("added")):
			why = "line %d has only added words, none of its own" % n
		if why != "":
			bad[n] = why
			continue
		out["lines"][n] = parts
	for n: int in bad:
		(out["lines"] as Dictionary).erase(n)
		(out["problems"] as Array).append(bad[n])
	var labelled: Dictionary = out["lines"]
	var top := -1
	for n: int in labelled:
		top = maxi(top, n)
	for n: Variant in asked:
		var k := int(n)
		if labelled.has(k):
			continue
		# A cut answer: the numbers after the last complete line were never reached; the caller asks again for them.
		if cut and k > top and not bad.has(k):
			continue
		(out["failing"] as Array).append(k)
		if not bad.has(k):
			(out["problems"] as Array).append("line %d is missing" % k)
	# Events: each line's own (and a top-level list with line numbers, tolerated), anchored to an asked line, of a
	# known type; a bad one is dropped (it costs no line its labels). A line given twice keeps none.
	var all_events: Array = []
	for l: Variant in _array(d.get("lines")):
		if l is Dictionary and _is_int(l.get("n")) and not bad.has(int(l["n"])):
			for e: Variant in _array(l.get("events")):
				if e is Dictionary:
					var copy: Dictionary = e.duplicate()
					copy["line"] = int(l["n"])
					all_events.append(copy)
	all_events.append_array(_array(d.get("events")))
	for e: Variant in all_events:
		if not (e is Dictionary) or not _is_int(e.get("line")) or not asked_set.has(int(e["line"])):
			continue
		var type := str(e.get("type", ""))
		if not type in EVENT_TYPES:
			continue
		var at := str(e.get("at", "after"))
		var size := str(e.get("size", "none"))
		(out["events"] as Array).append({"line": int(e["line"]), "at": at if at in ["after", "with"] else "after",
			"type": type, "size": size if size in SIZES else "none",
			"text": _one_line(str(e.get("text", ""))).left(MAX_EVENT_TEXT)})
	return out


## The complete speakers, lines and events of an answer cut off part way (a response that hit its output limit):
## every object in those arrays whose closing brace arrived. Nothing after the cut is guessed.
static func salvage(text: String) -> Dictionary:
	var out := {"speakers": [], "lines": []}
	for key: String in out:
		var at := text.find("\"%s\"" % key)
		if at < 0:
			continue
		var open := text.find("[", at)
		if open < 0:
			continue
		for obj_text in _objects(text, open + 1):
			var j := JSON.new()
			if j.parse(obj_text) == OK and j.data is Dictionary:
				(out[key] as Array).append(j.data)
	return out


## The complete top-level objects of a JSON array whose body starts at `from`, up to its end or the end of the text.
static func _objects(text: String, from: int) -> PackedStringArray:
	var out := PackedStringArray()
	var depth := 0
	var start := -1
	var in_string := false
	var escaped := false
	var i := from
	while i < text.length():
		var c := text[i]
		if in_string:
			if escaped:
				escaped = false
			elif c == "\\":
				escaped = true
			elif c == "\"":
				in_string = false
		elif c == "\"":
			in_string = true
		elif c == "{" or c == "[":
			if depth == 0 and c == "{":
				start = i
			depth += 1
		elif c == "}" or c == "]":
			if depth == 0:
				return out
			depth -= 1
			if depth == 0 and c == "}" and start >= 0:
				out.append(text.substr(start, i - start + 1))
				start = -1
		i += 1
	return out


## Merges speakers that are one person by name, after the last lump: the same name (case, spaces and punctuation
## aside), or a one-word name that is the first word of exactly one longer name ("Gerald" and "Gerald Pike"). A
## description is never enough: two lumps' "a waiter" may be two waiters. The earlier entry is kept, with the longer
## name. `lines`: [{parts: [{speaker, text}]}], rewritten in place. -> {speakers, map}
static func reconcile(speakers: Array, lines: Array) -> Dictionary:
	var kept: Array = []
	var map := {}
	for s: Dictionary in speakers:
		var name := normal_name(str(s.get("name", "")))
		var into := -1
		if name != "":
			for i in kept.size():
				if normal_name(str(kept[i]["name"])) == name:
					into = i
					break
		if into < 0:
			kept.append(s.duplicate())
		else:
			map[str(s["id"])] = str(kept[into]["id"])
	# First names: a one-word name that starts exactly one longer name.
	var by_first := {}
	for s: Dictionary in kept:
		var words := normal_name(str(s["name"])).split(" ", false)
		if words.size() > 1:
			by_first[words[0]] = (by_first.get(words[0], []) as Array) + [s]
	var merged: Array = []
	for s: Dictionary in kept:
		var words := normal_name(str(s["name"])).split(" ", false)
		if words.size() == 1 and (by_first.get(words[0], []) as Array).size() == 1:
			var full: Dictionary = by_first[words[0]][0]
			map[str(s["id"])] = str(full["id"])
			merged.append(s)
	for s: Dictionary in merged:
		kept.erase(s)
	# Chains (a -> b -> c) resolved.
	for k: String in map:
		var v: String = map[k]
		while map.has(v) and map[v] != v:
			v = map[v]
		map[k] = v
	for l: Dictionary in lines:
		for p: Dictionary in l.get("parts", []):
			if map.has(str(p["speaker"])):
				p["speaker"] = map[str(p["speaker"])]
	return {"speakers": kept, "map": map}


static func normal_name(name: String) -> String:
	var s := name.to_lower().strip_edges()
	var out := ""
	for i in s.length():
		var c := s[i]
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c.unicode_at(0) > 127 else " "
	return " ".join(out.split(" ", false))


static func speaker_label(s: Dictionary) -> String:
	for k: String in ["name", "description"]:
		var v := str(s.get(k, "")).strip_edges()
		if v != "":
			return v
	return str(s.get("id", "someone"))


## An event as the companion's prompt shows it, in round brackets.
static func event_text(e: Dictionary) -> String:
	var size := str(e.get("size", "none"))
	var sized := size + " " if size in ["small", "medium", "big"] else ""
	var text := str(e.get("text", "")).strip_edges().replace("(", "").replace(")", "")
	var t := ""
	match str(e.get("type", "")):
		"laughter":
			t = sized + "laugh" if sized != "" else "laughter"
		"applause":
			t = sized + "applause"
		"gasp":
			t = sized + "gasp"
		"overlapping_speech":
			t = "overlapping speech"
		"music_start":
			t = "music starts"
		"music_end":
			t = "music ends"
		"music_sting":
			t = "music sting"
		"sound_effect":
			t = "sound"
		"caption":
			t = "on screen"
		_:
			t = "heard"
	return "(%s%s)" % [t, ": " + text if text != "" and not str(e.get("type", "")) in ["laughter", "applause"]
			else ""]


static func _array(v: Variant) -> Array:
	return v if v is Array else []


static func _is_int(v: Variant) -> bool:
	return (v is int) or (v is float and float(v) == floor(float(v)))


static func _one_line(s: String) -> String:
	return " ".join(s.replace("\r", " ").replace("\n", " ").replace("\t", " ").split(" ", false))
