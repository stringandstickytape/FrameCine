extends SceneTree

## The companion's subtitle reader (scripts/companion/companion_subtitles.gd; docs/companion.md): SRT with a BOM,
## markup, a missing blank line, a repeated line, entities, backwards and empty cues and junk; WebVTT with STYLE and
## NOTE blocks, cue names, settings, voice and class tags, inline timestamps and minutes-only times; ASS with
## override tags, \N, commas in the text, comments and a broken line; chunk() in the system prompt's format; gaps();
## speech_fraction(); the time helpers; and the companion lines parser (scripts/companion/companion_lines.gd).
## godot --headless --xr-mode off --path app --script res://tests/test_companion_subtitles.gd

const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Lines := preload("res://scripts/companion/companion_lines.gd")
const Director := preload("res://scripts/director/director.gd")
const Companion := preload("res://scripts/companion/companion.gd")
const DIR := "res://tests/fixtures/companion/"

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	# SRT.
	var s := Subtitles.new()
	_check("the nasty SRT loads", s.load_file(DIR + "nasty.srt"))
	var texts: Array = s.cues.map(func(c: Dictionary) -> String: return c["text"])
	_check("six cues (%s)" % [texts], s.cues.size() == 6)
	_check("BOM and italics gone", texts[0] == "Previously, on the allotment...")
	_check("font, {\\an8} stripped, two lines joined, the next index not taken as text",
			texts[1] == "MARGERY: Who moved my marrow?")
	_check("a repeated line merged into one cue 6.5-9.0", texts[2] == "Not me." and _near(s.cues[2]["start"], 6.5)
			and _near(s.cues[2]["end"], 9.0))
	_check("entities decoded, a dot for the comma, a one-digit hour", texts[3] == "Fish & chips <again>."
			and _near(s.cues[3]["start"], 10.25))
	_check("a backwards cue ends where it starts", _near(s.cues[4]["end"], s.cues[4]["start"]))
	_check("coordinates after the end time ignored", texts[5] == "Coordinates after the end time."
			and _near(s.cues[5]["end"], 22.0))
	_check("an empty string gives no cues", not s.parse("") and s.cues.is_empty())
	_check("junk gives no cues", not s.parse("this is not\na subtitle file\n-->\n12 --> x"))
	_check("CR-only line ends", s.parse("1\r00:00:01,000 --> 00:00:02,000\rHello\r") and s.cues[0]["text"] == "Hello")
	_check("a missing file gives false", not s.load_file(DIR + "no_such.srt"))
	# WebVTT.
	_check("the VTT loads", s.load_file(DIR + "sample.vtt"))
	texts = s.cues.map(func(c: Dictionary) -> String: return c["text"])
	_check("four cues (%s)" % [texts], s.cues.size() == 4)
	_check("minutes-only time, settings and a voice tag", texts[0] == "Right, who's got the key?"
			and _near(s.cues[0]["start"], 1.0))
	_check("class tag stripped", texts[1] == "Des has it.")
	_check("inline timestamps stripped and the duplicate merged", texts[2] == "Rolling words")
	_check("an hour in", _near(s.cues[3]["start"], 3600.0))
	# ASS.
	_check("the ASS loads", s.load_file(DIR + "sample.ass"))
	texts = s.cues.map(func(c: Dictionary) -> String: return c["text"])
	_check("three dialogue lines, sorted, comment and broken line skipped (%s)" % [texts], s.cues.size() == 3
			and texts[0] == "Out of order but early")
	_check("override tags stripped", texts[1] == "Well, I never.")
	_check("\\N joined, the comma in the text kept", texts[2] == "First line Second line, with a comma"
			and _near(s.cues[2]["end"], 7.25))
	var ass2 := "[Events]\nFormat: Start, End, Text\nDialogue: 0:00:01.00,0:00:02.00,Reordered, fields\n"
	_check("a Format line in another order", s.parse(ass2) and s.cues[0]["text"] == "Reordered, fields")
	# chunk, gaps, speech.
	s.parse("1\n00:00:01,000 --> 00:00:03,000\nOne\n\n2\n00:00:05,000 --> 00:00:06,000\nTwo\n\n"
			+ "3\n00:00:12,340 --> 00:00:14,000\nThree\n")
	_check("chunk in the prompt's format", s.chunk(0.0, 10.0) == "[00:00:01.0] One\n[00:00:05.0] Two")
	_check("chunk is [from, to)", s.chunk(5.0, 12.34) == "[00:00:05.0] Two" and s.chunk(20.0, 30.0) == "")
	_check("tenths rounded", s.chunk(12.0, 13.0) == "[00:00:12.3] Three")
	var g := s.gaps(1.5)
	_check("gaps: 3-5, 6-12.34, after the last; the 1 s before the first is too short (%s)" % [g], g.size() == 3
			and _near(g[0]["start"], 3.0) and _near(g[0]["end"], 5.0) and _near(g[1]["start"], 6.0)
			and g[2]["end"] == INF and _near(g[2]["start"], 14.0))
	_check("the silence before the first cue counts", s.gaps(0.5)[0]["start"] == 0.0)
	_check("a smaller minimum is respected", s.gaps(2.5).size() == 2)
	_check("speech fraction", _near(s.speech_fraction(0.0, 6.0), 0.5) and s.speech_fraction(7.0, 12.0) == 0.0)
	_check("last end", _near(s.last_end(), 14.0))
	_check("format_time and format_clock", Subtitles.format_time(3723.46) == "01:02:03.5"
			and Subtitles.format_clock(3723.96) == "01:02:03")
	_check("parse_time forms", _near(Subtitles.parse_time("00:12:34.5"), 754.5)
			and _near(Subtitles.parse_time("12:34,5"), 754.5) and Subtitles.parse_time("a:b") < 0.0
			and Subtitles.parse_time("1:2:3:4") < 0.0 and Subtitles.parse_time("-1:00") < 0.0)
	_colours()
	_lines()
	print("test_companion_subtitles: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


## Speakers by colour: each markup form, a two-speaker cue, a one-colour file and a colourless one (no labels), the
## director's lines (a file and the engine's dump as the WSL engine gives it) through lines_to_srt to chunk().
func _colours() -> void:
	var s := Subtitles.new()
	s.load_file(DIR + "speakers.srt")
	var want := "\n".join(["[00:00:01.0] (yellow) Has anyone seen my good trowel?",
			"[00:00:03.5] (cyan) - Under the water butt. / (yellow) - Not again.",
			"[00:00:05.5] (white) DES: Morning, all.",
			"[00:00:07.5] (green) The marrows are in a state.",
			"[00:00:09.5] (yellow) Short colour form.",
			"[00:00:11.5] (colour-1) A rare orange voice.",
			"[00:00:13.5] (white) Nobody coloured this.",
			"[00:00:15.5] (cyan) Cyan once more in two tags."])
	_check("SRT font colours labelled, two speakers split, #FF0, an unnamed colour, white for none, the repeat "
			+ "merged:\n%s" % s.chunk(0.0, 60.0), s.chunk(0.0, 60.0) == want)
	_check("the cue text has no labels", s.cues[1]["text"] == "- Under the water butt. - Not again.")
	_check("gaps unchanged by colour", s.gaps(0.4).size() == 9 and _near(s.cues[7]["end"], 17.0))
	s.load_file(DIR + "speakers.vtt")
	want = "\n".join(["[00:00:01.0] (yellow) Margery's line.",
			"[00:00:03.0] (cyan) - Des answers. / (green) - Ken butts in.",
			"[00:00:05.0] (white) Nobody coloured this."])
	_check("WebVTT classes labelled:\n%s" % s.chunk(0.0, 60.0), s.chunk(0.0, 60.0) == want)
	s.load_file(DIR + "speakers.ass")
	want = "\n".join(["[00:00:01.0] (yellow) Yellow by its style",
			"[00:00:03.0] (cyan) - Cyan by an override / (green) - green by another",
			"[00:00:05.0] (yellow) Yellow, then / (white) white, / (yellow) yellow again",
			"[00:00:07.0] (white) Plain white"])
	_check("ASS style colour, \\c and \\1c overrides, \\r back to the style:\n%s" % s.chunk(0.0, 60.0),
			s.chunk(0.0, 60.0) == want)
	s.load_file(DIR + "one_colour.srt")
	_check("one colour throughout: no labels", s.labels.is_empty() and s.chunk(0.0, 60.0)
			== "[00:00:01.0] Every line is yellow.\n[00:00:03.0] - So nobody is told apart. - Quite right.")
	# A colourless file: exactly the output before colours, cue by cue.
	s.load_file(DIR + "allotment_s01e01.srt")
	var plain := PackedStringArray()
	var no_segs := true
	for c in s.cues:
		plain.append("[%s] %s" % [Subtitles.format_time(c["start"]), c["text"]])
		no_segs = no_segs and not c.has("segs")
	_check("a colourless file: no labels, chunk byte-identical", s.labels.is_empty() and no_segs
			and s.chunk(0.0, INF) == "\n".join(plain) and s.chunk(0.0, INF).begins_with("[00:00:"))
	s.load_file(DIR + "nasty.srt")
	_check("one coloured name in a file: that cue split, the rest white", s.chunk(4.0, 7.0)
			== "[00:00:04.0] (yellow) MARGERY: / (white) Who moved my marrow?\n[00:00:06.5] (white) Not me.")
	# The director's lines (a subtitle file beside a video) -> lines_to_srt -> the reader: as the companion gets them.
	var g := ProjectSettings.globalize_path(DIR)
	var idx := Director.build(g + "speakers.mkv", g + "speakers.srt", null, [], -1)
	_check("director text and norm carry no labels or tags", str(idx["lines"][1]["text"])
			== "- Under the water butt.\n- Not again."
			and str(idx["lines"][1]["norm"]) == "under the water butt not again" and str(idx["lines"][1].get("markup", "")).contains("<font color=\"#00ffff\">"))
	_check("director search ignores colours", Director.search(idx, "cyan", 5).size() == 2
			and Director.search(idx, "yellow", 5).is_empty())
	s.parse(Companion.lines_to_srt(idx["lines"]))
	_check("director file lines to chunk(): the same labels\n%s" % s.chunk(0.0, 60.0), s.chunk(0.0, 60.0)
			== "\n".join(["[00:00:01.0] (yellow) Has anyone seen my good trowel?",
			"[00:00:03.5] (cyan) - Under the water butt. / (yellow) - Not again.",
			"[00:00:05.5] (white) DES: Morning, all.",
			"[00:00:07.5] (green) The marrows are in a state.",
			"[00:00:09.5] (yellow) Short colour form.",
			"[00:00:11.5] (colour-1) A rare orange voice.",
			"[00:00:13.5] (white) Nobody coloured this.",
			"[00:00:15.5] (cyan) Cyan once more in two tags."]))
	idx = Director.build(g + "speakers.mkv", g + "speakers.ass", null, [], -1)
	s.parse(Companion.lines_to_srt(idx["lines"]))
	_check("director ASS lines to chunk()\n%s" % s.chunk(0.0, 60.0), s.chunk(0.0, 60.0).begins_with(
			"[00:00:01.0] (yellow) Yellow by its style\n[00:00:03.0] (cyan) - Cyan by an override / (green) - green"))
	idx = Director.build(g + "allotment_s01e01.mkv", g + "allotment_s01e01.srt", null, [], -1)
	var direct := Subtitles.new()
	direct.load_file(DIR + "allotment_s01e01.srt")
	s.parse(Companion.lines_to_srt(idx["lines"]))
	_check("director colourless lines: no markup, chunk as read directly", idx["lines"].all(
			func(l: Dictionary) -> bool: return not l.has("markup")) and s.chunk(0.0, INF) == direct.chunk(0.0, INF))
	# The engine's whole-track dump, as the WSL x86_64 engine gave it (2026-11-27) for an SRT with font tags (as an
	# external track and muxed into the film alike: SubRip colours arrive as ASS \c overrides in "ass", "text" plain)
	# and for an ASS track (its styles from get_subtitle_header).
	var media := FakeMedia.new()
	idx = Director.build("/nowhere/film.mkv", "", media, media.get_subtitle_tracks(), 0)
	_check("engine dump: text plain, markup kept", idx["source"] == "engine"
			and str(idx["lines"][0]["text"]) == "- Where are the leeks? - Under the shed."
			and idx["lines"][0].has("markup") and not idx["lines"][2].has("markup"))
	s.parse(Companion.lines_to_srt(idx["lines"]))
	_check("engine SRT dump to chunk()\n%s" % s.chunk(0.0, 60.0), s.chunk(0.0, 60.0) == "\n".join([
			"[00:00:01.0] (yellow) - Where are the leeks? / (cyan) - Under the shed.",
			"[00:00:03.0] (green) Plain green line.", "[00:00:05.0] (white) No colour at all."]))
	var header := "[Script Info]\nScriptType: v4.00+\n\n[V4+ Styles]\n" \
			+ "Format: Name, Fontname, Fontsize, PrimaryColour\nStyle: Default,Arial,20,&H00FFFFFF\nStyle: Yel,Arial,20,&H0000FFFF\n"
	idx = Director.build("/nowhere/film.mkv", "t1", media, media.get_subtitle_tracks(), 1, header)
	s.parse(Companion.lines_to_srt(idx["lines"]))
	_check("engine ASS dump, the track shown, its styles from the header, to chunk()\n%s" % s.chunk(0.0, 60.0),
			s.chunk(0.0, 60.0) == "\n".join(["[00:00:01.0] (cyan) Cyan override / (green) green override",
			"[00:00:03.0] (yellow) Yellow by style"]))
	idx = Director.build("/nowhere/film.mkv", "t1", media, media.get_subtitle_tracks(), 0, header)
	s.parse(Companion.lines_to_srt(idx["lines"]))
	_check("engine ASS dump of a track not shown: overrides only, no style colours\n%s" % s.chunk(0.0, 60.0),
			s.chunk(0.0, 60.0) == "\n".join(["[00:00:01.0] (cyan) Cyan override / (green) green override",
			"[00:00:03.0] (white) Yellow by style"]))


class FakeMedia:
	extends RefCounted

	func get_subtitle_tracks() -> Array:
		return [{"index": 0, "codec": "subrip", "text": true, "bitmap": false, "title": "", "language": ""},
				{"index": 1, "codec": "ass", "text": true, "bitmap": false, "title": "", "language": ""}]

	func get_subtitle_lines(track: int) -> Array:
		if track == 0:
			return [{"ass": "0,0,Default,,0,0,0,,{\\c&HFFFF&}- Where are the leeks?{\\c}\\N{\\c&HFFFF00&}- Under the "
					+ "shed.{\\c}", "end": 2.5, "start": 1.0, "text": "- Where are the leeks? - Under the shed."},
					{"ass": "1,0,Default,,0,0,0,,{\\c&HFF00&}Plain green line.{\\c}", "end": 4.5, "start": 3.0,
					"text": "Plain green line."},
					{"ass": "2,0,Default,,0,0,0,,No colour at all.", "end": 6.0, "start": 5.0,
					"text": "No colour at all."}]
		return [{"ass": "0,0,Default,,0,0,0,,{\\c&HFFFF00&}Cyan override\\N{\\1c&H00FF00&}green override",
				"end": 2.5, "start": 1.0, "text": "Cyan override green override"},
				{"ass": "1,0,Yel,,0,0,0,,Yellow by style", "end": 4.5, "start": 3.0, "text": "Yellow by style"}]


func _lines() -> void:
	var r := Lines.parse("{\"type\":\"remark\",\"id\":\"r0142\",\"at\":\"00:12:34.5\","
			+ "\"text\":\" He has. \",\"priority\":2}")
	_check("a remark", r["kind"] == "item" and r["item"]["id"] == "r0142" and _near(r["item"]["at"], 754.5)
			and r["item"]["text"] == "He has." and r["item"]["priority"] == 2)
	r = Lines.parse("{\"type\":\"remark\",\"at\":\"00:00:10.0\",\"text\":\"x\",\"priority\":7}")
	_check("no id is allowed, priority clamped", r["kind"] == "item" and r["item"]["id"] == ""
			and r["item"]["priority"] == 3)
	_check("missing priority is 2", Lines.parse("{\"type\":\"remark\",\"at\":\"00:00:10\",\"text\":\"x\"}")
			["item"]["priority"] == 2)
	_check("a remark with no time is malformed",
			Lines.parse("{\"type\":\"remark\",\"id\":\"r1\",\"text\":\"x\"}")["kind"] == "malformed")
	_check("a remark with a bad time is malformed",
			Lines.parse("{\"type\":\"remark\",\"at\":\"soon\",\"text\":\"x\"}")["kind"] == "malformed")
	_check("a remark with empty text is malformed",
			Lines.parse("{\"type\":\"remark\",\"at\":\"00:00:01.0\",\"text\":\"  \"}")["kind"] == "malformed")
	_check("a reply", Lines.parse("{\"type\":\"reply\",\"text\":\"That's Des.\"}")["item"]["text"] == "That's Des.")
	_check("a lookup", Lines.parse("{\"type\":\"lookup\",\"question\":\"Where was it filmed?\"}")["item"]
			["question"] == "Where was it filmed?")
	var m := Lines.parse("{\"type\":\"memory\",\"op\":\"add\",\"file\":\"show\",\"text\":\"Likes series 2.\"}")
	_check("a memory add", m["kind"] == "item" and m["item"]["op"] == "add" and m["item"]["file"] == "show")
	_check("a memory replace needs an id",
			Lines.parse("{\"type\":\"memory\",\"op\":\"replace\",\"file\":\"viewer\",\"text\":\"x\"}")["kind"]
			== "malformed")
	_check("a memory remove with an id", Lines.parse(
			"{\"type\":\"memory\",\"op\":\"remove\",\"file\":\"show\",\"id\":\"m011\"}")["item"]["id"] == "m011")
	_check("an unknown memory file", Lines.parse(
			"{\"type\":\"memory\",\"op\":\"add\",\"file\":\"system\",\"text\":\"x\"}")["kind"] == "malformed")
	_check("none", Lines.parse("{\"type\":\"none\"}")["item"]["type"] == "none")
	_check("blank and a code fence are blank", Lines.parse("   ")["kind"] == "blank"
			and Lines.parse("```json")["kind"] == "blank")
	for bad in ["not json", "[1,2]", "{\"type\":\"shout\",\"text\":\"x\"}", "{\"text\":\"no type\"}", "{\"type\":",
			"\"just a string\"", "{\"type\":\"reply\",\"text\":42}"]:
		_check("malformed: %s" % bad, Lines.parse(bad)["kind"] == "malformed")


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
