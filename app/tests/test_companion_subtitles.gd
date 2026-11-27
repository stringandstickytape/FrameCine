extends SceneTree

## The companion's subtitle reader (scripts/companion/companion_subtitles.gd; docs/companion.md): SRT with a BOM,
## markup, a missing blank line, a repeated line, entities, backwards and empty cues and junk; WebVTT with STYLE and
## NOTE blocks, cue names, settings, voice and class tags, inline timestamps and minutes-only times; ASS with
## override tags, \N, commas in the text, comments and a broken line; chunk() in the system prompt's format; gaps();
## speech_fraction(); the time helpers; and the companion lines parser (scripts/companion/companion_lines.gd).
## godot --headless --xr-mode off --path app --script res://tests/test_companion_subtitles.gd

const Subtitles := preload("res://scripts/companion/companion_subtitles.gd")
const Lines := preload("res://scripts/companion/companion_lines.gd")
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
	_lines()
	print("test_companion_subtitles: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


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
