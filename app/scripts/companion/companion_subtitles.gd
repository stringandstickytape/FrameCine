extends RefCounted

## Subtitles for the companion (docs/companion.md; design 5.1, 6, 7): reads an SRT, WebVTT or ASS/SSA file into cues
## {start, end, text} in seconds, sorted by start. Tags are stripped ("<i>", "<font ...>", "<v Name>", "{\an8}", ASS
## overrides), entities decoded, the lines of one cue joined with a space. A cue repeated with the same text while the
## first is still up (rolling captions, files stitched from two sources) is merged into one. No engine media calls:
## it takes a path or a string, and nothing here can fail loudly (a broken file gives fewer cues, or none).
## Speakers by colour: a cue's colours (<font color>, WebVTT <c.yellow>, ASS \c and \1c overrides and style colours;
## scripts/director/subtitle_colours.gd) are kept as its "segs". When the file has two colours or more, chunk() puts
## a label made from the colour before each segment ("(yellow) text", "(white) one / (cyan) two"): the common
## broadcast colours by name, others "colour-1", "colour-2" in order of first appearance; uncoloured text is white. A
## file with no colours, or one colour throughout, gets no labels. The labels are in chunk() only: text, merging,
## gaps() and the times are as without them.
## Preload to use (no class_name):
##   var subs := preload("res://scripts/companion/companion_subtitles.gd").new()
##   subs.load_file(path) -> bool / subs.parse(text) -> bool      true when at least one cue was read
##   subs.cues                       Array of {start: float, end: float, text: String, segs (only when coloured):
##                                   [{colour: "#rrggbb" or "" (white), text}]}
##   subs.labels                     colour -> label ("" -> "white"), empty when the file gets no labels
##   subs.chunk(from_s, to_s)        the cues starting in [from_s, to_s) as the system prompt shows them, one per line:
##                                   "[HH:MM:SS.s] text", or with labels "[HH:MM:SS.s] (yellow) text / (white) text"
##                                   ("" when there are none)
##   subs.cues_between(from_s, to_s) the same cues as dictionaries
##   subs.gaps(min_seconds)          the silences of at least min_seconds: [{start, end}], the one before the first cue
##                                   included and the one after the last (end = INF)
##   subs.speech_fraction(from_s, to_s)  share of that stretch covered by cues, 0..1 (dense dialogue is near 1)
##   subs.last_end()                 end of the last cue (0 with none)
##   format_time(s) -> "HH:MM:SS.s", format_clock(s) -> "HH:MM:SS", parse_time(text) -> seconds or -1.0 (static)

## A repeat of the same text starting this soon after the previous one ends is merged into it.
const MERGE_TOLERANCE := 0.25
## How many earlier cues are compared when merging (two speakers' overlapping lines interleave).
const MERGE_LOOKBACK := 6
const Colours := preload("res://scripts/director/subtitle_colours.gd")
## The speaker labels for the common broadcast colours; any other is "colour-N".
const COLOUR_LABELS := {"#ffffff": "white", "#ffff00": "yellow", "#00ffff": "cyan", "#00ff00": "green",
		"#ff00ff": "magenta", "#ff0000": "red", "#0000ff": "blue"}

var cues: Array[Dictionary] = []
var labels := {}

static var _tag_re: RegEx
static var _brace_re: RegEx
static var _space_re: RegEx


func load_file(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		cues.clear()
		return false
	var bytes := f.get_buffer(f.get_length())
	var text := bytes.get_string_from_utf8()
	if text == "" and bytes.size() > 0:
		# Not UTF-8: read it as Latin-1, which keeps the ASCII timings and most Western text.
		text = bytes.get_string_from_ascii()
	return parse(text)


func parse(text: String) -> bool:
	cues.clear()
	labels.clear()
	var t := text.replace("\r\n", "\n").replace("\r", "\n")
	if t.begins_with("﻿"):
		t = t.substr(1)
	var raw: Array[Dictionary] = _parse_ass(t) if _looks_like_ass(t) else _parse_timed(t)
	_finish(raw)
	return not cues.is_empty()


func chunk(from_s: float, to_s: float) -> String:
	var out := PackedStringArray()
	for c in cues_between(from_s, to_s):
		out.append("[%s] %s" % [format_time(c["start"]), _labelled(c)])
	return "\n".join(out)


func _labelled(c: Dictionary) -> String:
	if labels.is_empty():
		return c["text"]
	var parts := PackedStringArray()
	for s: Dictionary in c.get("segs", [{"colour": "", "text": c["text"]}]):
		parts.append("(%s) %s" % [labels.get(s["colour"], "white"), s["text"]])
	return " / ".join(parts)


func cues_between(from_s: float, to_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in cues:
		var s: float = c["start"]
		if s >= to_s:
			break
		if s >= from_s:
			out.append(c)
	return out


func gaps(min_seconds: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := 0.0
	for c in cues:
		if float(c["start"]) - t >= min_seconds:
			out.append({"start": t, "end": float(c["start"])})
		t = maxf(t, c["end"])
	out.append({"start": t, "end": INF})
	return out


func speech_fraction(from_s: float, to_s: float) -> float:
	if to_s <= from_s:
		return 0.0
	var covered := 0.0
	for c in cues:
		if float(c["start"]) >= to_s:
			break
		covered += maxf(0.0, minf(c["end"], to_s) - maxf(c["start"], from_s))
	return clampf(covered / (to_s - from_s), 0.0, 1.0)


func last_end() -> float:
	var e := 0.0
	for c in cues:
		e = maxf(e, c["end"])
	return e


## "HH:MM:SS.s", tenths rounded.
static func format_time(seconds: float) -> String:
	var t := int(round(maxf(seconds, 0.0) * 10.0))
	return "%02d:%02d:%02d.%d" % [t / 36000, (t / 600) % 60, (t / 10) % 60, t % 10]


## "HH:MM:SS", whole seconds (the <now> block).
static func format_clock(seconds: float) -> String:
	var t := int(floor(maxf(seconds, 0.0)))
	return "%02d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]


## "HH:MM:SS.mmm", "HH:MM:SS,mmm", "H:MM:SS.cc", "MM:SS.mmm", "HH:MM:SS" -> seconds; -1.0 when it is none of them.
static func parse_time(text: String) -> float:
	var parts := text.strip_edges().replace(",", ".").split(":")
	if parts.size() < 2 or parts.size() > 3:
		return -1.0
	var secs := parts[parts.size() - 1]
	if not secs.is_valid_float() or secs.begins_with("-") or secs.begins_with("+"):
		return -1.0
	var total := float(secs)
	var mult := 60.0
	for i in range(parts.size() - 2, -1, -1):
		if not parts[i].is_valid_int() or parts[i].begins_with("-") or parts[i].begins_with("+"):
			return -1.0
		total += float(int(parts[i])) * mult
		mult *= 60.0
	return total


static func _looks_like_ass(t: String) -> bool:
	return t.contains("[Events]") or t.begins_with("Dialogue:") or t.contains("\nDialogue:")


## SRT and WebVTT: a timing line "start --> end [settings]", then text lines up to a blank line. Index numbers and
## VTT cue names come before the timing line and are passed over; NOTE, STYLE and REGION blocks have no timing line.
static func _parse_timed(t: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lines := t.split("\n")
	var i := 0
	while i < lines.size():
		var times := _arrow_times(lines[i])
		i += 1
		if times.is_empty():
			continue
		var text_lines := PackedStringArray()
		while i < lines.size():
			var l := lines[i].strip_edges()
			if l == "" or not _arrow_times(l).is_empty():
				break
			# An index number with no blank line before it: the next cue has started.
			if l.is_valid_int() and i + 1 < lines.size() and not _arrow_times(lines[i + 1]).is_empty():
				break
			text_lines.append(l)
			i += 1
		out.append(_with_segs({"start": times[0], "end": times[1], "text": clean(" ".join(text_lines))},
				Colours.segments("\n".join(text_lines))))
	return out


## Adds a cue's coloured segments, cleaned, when it has a colour.
static func _with_segs(cue: Dictionary, raw: Array[Dictionary]) -> Dictionary:
	if not Colours.has_colour(raw):
		return cue
	var segs: Array[Dictionary] = []
	for s: Dictionary in raw:
		var t := clean(str(s["text"]))
		if t == "":
			continue
		var c: String = "" if s["colour"] == Colours.WHITE else s["colour"]
		if not segs.is_empty() and segs[-1]["colour"] == c:
			segs[-1]["text"] = str(segs[-1]["text"]) + " " + t
		else:
			segs.append({"colour": c, "text": t})
	cue["segs"] = segs
	return cue


static func _arrow_times(line: String) -> Array:
	var i := line.find("-->")
	if i < 0:
		return []
	var left := line.substr(0, i).strip_edges()
	var right := line.substr(i + 3).strip_edges().replace("\t", " ").get_slice(" ", 0)
	var a := parse_time(left)
	var b := parse_time(right)
	if a < 0.0 or b < 0.0:
		return []
	return [a, b]


## ASS/SSA: "Dialogue:" lines in the [Events] section, fields in the order of its "Format:" line (the standard order
## when there is none). Text is the last field and may hold commas. "Comment:" lines are skipped.
static func _parse_ass(t: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fields := PackedStringArray(["layer", "start", "end", "style", "name", "marginl", "marginr", "marginv",
			"effect", "text"])
	var in_events := not t.contains("[Events]")
	var styles := Colours.style_colours(t)
	for raw_line in t.split("\n"):
		var line := raw_line.strip_edges()
		if line.begins_with("["):
			in_events = line.to_lower() == "[events]"
			continue
		if not in_events:
			continue
		if line.to_lower().begins_with("format:"):
			var f := PackedStringArray()
			for name in line.substr(7).split(","):
				f.append(name.strip_edges().to_lower())
			if f.has("start") and f.has("end") and f.has("text"):
				fields = f
			continue
		if not line.to_lower().begins_with("dialogue:"):
			continue
		var values := line.substr(9).strip_edges().split(",", true, fields.size() - 1)
		if values.size() < fields.size():
			continue
		var a := parse_time(values[fields.find("start")])
		var b := parse_time(values[fields.find("end")])
		if a < 0.0 or b < 0.0:
			continue
		var text := values[fields.find("text")].replace("\\N", " ").replace("\\n", " ").replace("\\h", " ")
		var style := values[fields.find("style")].strip_edges().to_lower() if fields.has("style") else ""
		out.append(_with_segs({"start": a, "end": b, "text": clean(text)},
				Colours.segments(values[fields.find("text")], str(styles.get(style, "")))))
	return out


## Strips markup and entities and collapses white space.
static func clean(text: String) -> String:
	if _tag_re == null:
		_tag_re = RegEx.create_from_string("<[^<>]*>")
		_brace_re = RegEx.create_from_string("\\{[^{}]*\\}")
		_space_re = RegEx.create_from_string("\\s+")
	var s := _tag_re.sub(text, "", true)
	s = _brace_re.sub(s, "", true)
	s = s.replace("&lrm;", "").replace("&rlm;", "").replace("&nbsp;", " ").replace("&quot;", "\"")
	s = s.replace("&#39;", "'").replace("&apos;", "'").replace("&lt;", "<").replace("&gt;", ">")
	s = s.replace("&amp;", "&")
	return _space_re.sub(s, " ", true).strip_edges()


func _finish(raw: Array[Dictionary]) -> void:
	var good: Array[Dictionary] = []
	for c in raw:
		if float(c["start"]) < 0.0 or str(c["text"]) == "":
			continue
		if float(c["end"]) < float(c["start"]):
			c["end"] = c["start"]
		good.append(c)
	good.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["start"] < b["start"] or (a["start"] == b["start"] and a["end"] < b["end"]))
	for c in good:
		var merged := false
		for j in range(cues.size() - 1, maxi(-1, cues.size() - 1 - MERGE_LOOKBACK), -1):
			var k: Dictionary = cues[j]
			if k["text"] == c["text"] and float(c["start"]) <= float(k["end"]) + MERGE_TOLERANCE:
				k["end"] = maxf(k["end"], c["end"])
				merged = true
				break
		if not merged:
			cues.append(c)
	_make_labels()


## The speaker labels, in order of first appearance; none unless two colours or more are used.
func _make_labels() -> void:
	labels.clear()
	var order: Array[String] = []
	for c in cues:
		for s: Dictionary in c.get("segs", [{"colour": ""}]):
			if str(s["colour"]) not in order:
				order.append(str(s["colour"]))
	if order.size() < 2:
		return
	var other := 0
	for col in order:
		var key := Colours.WHITE if col == "" else col
		if COLOUR_LABELS.has(key):
			labels[col] = COLOUR_LABELS[key]
		else:
			other += 1
			labels[col] = "colour-%d" % other
