extends RefCounted

## Subtitle colours as speaker hints (docs/companion.md): many subtitle files colour each speaker's lines. This reads
## a cue's markup into segments of one colour each, so the companion can tell its model who says what. Shared by the
## director's index (director.gd, subtitle_text.gd) and the companion's reader (companion_subtitles.gd). Static;
## preload to use.
##
## Understood: SubRip / HTML <font color="#rrggbb">, <font color="#rgb">, <font color=name>; WebVTT <c.yellow> classes;
## ASS {\c&HBBGGRR&} and {\1c&H...&} overrides, {\c} and {\r} (back to the line's own colour), the line's style colour.
## The engine's whole-track dump gives SubRip font tags as ASS overrides in its "ass" field, so one reader does both.
## A colour is "#rrggbb" (lower case), or a lower-case name when a file names one this does not know; "" is the
## default (white).
##
##   segments(markup, base := "") -> [{colour, text}]  in order; text keeps its line breaks, neighbours of one colour
##                                     joined, empty ones dropped; base: the line's own colour (an ASS style's)
##   has_colour(segs) -> bool          some segment is a colour other than white
##   to_markup(segs) -> String         canonical SubRip markup: <font color="#rrggbb">text</font> for each segment that
##                                     is not white, the rest plain ("" when no segment has a colour)
##   style_colours(ass_text) -> {style name (lower case): "#rrggbb"} from [V4+ Styles] / [V4 Styles], white styles
##                                     left out (a file whose lines all share one style colour gets no labels anyway)
##   ass_colour(v) -> "#rrggbb" or ""  "&HBBGGRR&", "&HAABBGGRR", or an SSA decimal
##   from_name(name) -> "#rrggbb", or the lower-case name when it is not a known one, "" for an empty one
##   ass_event_markup(ass) -> the Text fields of FFmpeg ASS event lines ("ReadOrder,Layer,Style,...,Text"), and
##   ass_event_style(line) -> that line's Style

const WHITE := "#ffffff"
const NAMES := {"white": "#ffffff", "yellow": "#ffff00", "cyan": "#00ffff", "aqua": "#00ffff", "lime": "#00ff00",
		"green": "#00ff00", "magenta": "#ff00ff", "fuchsia": "#ff00ff", "red": "#ff0000", "blue": "#0000ff",
		"black": "#000000"}

static var _font_re: RegEx


static func segments(markup: String, base := "") -> Array[Dictionary]:
	if _font_re == null:
		_font_re = RegEx.create_from_string("(?i)color\\s*=\\s*[\"']?\\s*([#\\w]+)")
	var out: Array[Dictionary] = []
	var cur := base
	var stack: Array[String] = []
	var buf := ""
	var i := 0
	var n := markup.length()
	while i < n:
		var ch := markup[i]
		if ch == "<" or ch == "{":
			var close := markup.find(">" if ch == "<" else "}", i + 1)
			var inner := markup.substr(i + 1, close - i - 1) if close >= 0 else ""
			if close >= 0 and not inner.contains("<") and not inner.contains("{"):
				var was := cur
				if ch == "<":
					var low := inner.strip_edges().to_lower()
					if low.begins_with("font"):
						stack.append(cur)
						var m := _font_re.search(inner)
						if m != null:
							cur = from_name(m.get_string(1))
					elif low.begins_with("/font"):
						cur = stack.pop_back() if not stack.is_empty() else base
					elif low.begins_with("c.") or low == "c":
						stack.append(cur)
						for cls in low.substr(2).split(".", false):
							if NAMES.has(cls):
								cur = NAMES[cls]
								break
					elif low == "/c":
						cur = stack.pop_back() if not stack.is_empty() else base
				else:
					for raw in inner.split("\\", false):
						var t := raw.strip_edges()
						if t.begins_with("1c&") or t.begins_with("c&"):
							var c := ass_colour(t.substr(2 if t.begins_with("1c") else 1))
							if c != "":
								cur = c
						elif t == "c" or t == "1c" or t.begins_with("r"):
							cur = base
				if cur != was:
					_flush(out, buf, was)
					buf = ""
				i = close + 1
				continue
		if ch == "\\" and i + 1 < n and markup[i + 1] in ["N", "n", "h"]:
			buf += " " if markup[i + 1] == "h" else "\n"
			i += 2
			continue
		buf += ch
		i += 1
	_flush(out, buf, cur)
	return out


static func _flush(out: Array[Dictionary], text: String, colour: String) -> void:
	if text.strip_edges() == "":
		if not out.is_empty():
			out[-1]["text"] = str(out[-1]["text"]) + text
		return
	var c := "" if colour == WHITE else colour
	if not out.is_empty() and out[-1]["colour"] == c:
		out[-1]["text"] = str(out[-1]["text"]) + text
		return
	out.append({"colour": c, "text": text})


static func has_colour(segs: Array) -> bool:
	for s: Dictionary in segs:
		if str(s["colour"]) != "" and str(s["colour"]) != WHITE:
			return true
	return false


static func to_markup(segs: Array) -> String:
	if not has_colour(segs):
		return ""
	var out := ""
	for s: Dictionary in segs:
		var c := str(s["colour"])
		var t := str(s["text"])
		if c == "" or c == WHITE:
			out += t
			continue
		# The tags go round the words only, so a line break stays outside them.
		var lead := t.substr(0, t.length() - t.strip_edges(true, false).length())
		var trail := t.substr(t.strip_edges(false, true).length())
		out += "%s<font color=\"%s\">%s</font>%s" % [lead, c, t.strip_edges(), trail]
	var lines: PackedStringArray = []
	for l in out.split("\n"):
		if l.strip_edges() != "":
			lines.append(l.strip_edges())
	return "\n".join(lines)


static func ass_colour(v: String) -> String:
	var s := v.strip_edges().replace("&", "")
	var hex := ""
	if s.begins_with("H") or s.begins_with("h"):
		hex = s.substr(1)
		if not hex.is_valid_hex_number() or hex == "":
			return ""
	elif s.is_valid_int():
		hex = "%06x" % (int(s) & 0xffffff)
	else:
		return ""
	hex = hex.lpad(6, "0").right(6).to_lower()
	return "#" + hex.substr(4, 2) + hex.substr(2, 2) + hex.substr(0, 2)


static func from_name(name: String) -> String:
	var s := name.strip_edges().to_lower()
	if s.begins_with("#"):
		var h := s.substr(1)
		if h.length() == 3 and h.is_valid_hex_number():
			return "#" + h[0] + h[0] + h[1] + h[1] + h[2] + h[2]
		if h.length() == 6 and h.is_valid_hex_number():
			return s
		return s
	return NAMES.get(s, s)


static func style_colours(ass_text: String) -> Dictionary:
	var all := {}
	var fields := PackedStringArray()
	var in_styles := false
	for raw in ass_text.replace("\r", "").split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("["):
			in_styles = line.to_lower().contains("styles]")
			continue
		if not in_styles:
			continue
		if line.to_lower().begins_with("format:"):
			fields = PackedStringArray()
			for f in line.substr(7).split(","):
				fields.append(f.strip_edges().to_lower())
			continue
		if not line.to_lower().begins_with("style:"):
			continue
		var name_i := fields.find("name") if not fields.is_empty() else 0
		var col_i := fields.find("primarycolour") if not fields.is_empty() else 3
		var parts := line.substr(6).split(",")
		if name_i < 0 or col_i < 0 or parts.size() <= maxi(name_i, col_i):
			continue
		var name := parts[name_i].strip_edges().to_lower()
		var c := ass_colour(parts[col_i])
		if c == "":
			continue
		all[name] = c
	var out := {}
	for k: String in all:
		if all[k] != WHITE:
			out[k] = all[k]
	return out


static func ass_event_style(line: String) -> String:
	var parts := line.split(",", true, 8)
	return parts[2].strip_edges().to_lower() if parts.size() > 8 else ""


static func ass_event_text(line: String) -> String:
	var parts := line.split(",", true, 8)
	return parts[8] if parts.size() > 8 else line


## FFmpeg's ASS event line(s) -> canonical markup ("" when no colour), each line's style colour taken from `styles`.
static func ass_event_markup(ass: String, styles := {}) -> String:
	var segs: Array[Dictionary] = []
	for line in ass.split("\n", false):
		if not segs.is_empty():
			segs.append({"colour": segs[-1]["colour"], "text": "\n"})
		segs.append_array(segments(ass_event_text(line), str(styles.get(ass_event_style(line), ""))))
	return to_markup(segs)
