extends RefCounted

## What the companion is told about the programme (design 5.1, 11A "Show key"), from what the app already knows
## about the file: the library's own identification (scripts/library/library_index.gd details_for(): the NFO files and
## the folder names, the same source as the info overlay's title), else the file name, cleaned up. Nothing is
## invented: no cast, no year, no writer unless a file says so. The plot from an NFO is left out on purpose: a
## summary can give away what happens, and the companion must never spoil (design 5.4).
##
## Blocking (reads one or two small NFO files): call it on a worker thread, with the episode key.
##
##   const Programme := preload("res://scripts/companion/companion_programme.gd")
##   Programme.describe(path) -> {show_key, show_title, title, series, episode, film: bool, known: "library" |
##       "file name", programme: the text for {{programme_details}}}
##   Programme.clean_name(file_name) -> {show, title, series, episode}   (static, no file access)

const LibraryIndex := preload("res://scripts/library/library_index.gd")
const Memory := preload("res://scripts/companion/companion_memory.gd")

## Words in release file names that are not part of a title.
const JUNK := ["1080p", "2160p", "720p", "480p", "576p", "4k", "uhd", "hdr", "hdr10", "dv", "sdr", "bluray", "blu-ray",
	"bdrip", "brrip", "webrip", "web-dl", "webdl", "web", "hdtv", "dvdrip", "dvd", "remux", "x264", "x265", "h264",
	"h265", "hevc", "avc", "aac", "ac3", "dts", "ddp", "dd5", "10bit", "8bit", "proper", "repack", "extended",
	"internal", "multi", "subs", "remastered"]


static func describe(path: String) -> Dictionary:
	var d: Dictionary = {}
	if path != "" and not path.contains("://"):
		d = LibraryIndex.details_for(path)
	var out := {"show_key": "", "show_title": "", "title": "", "series": -1, "episode": -1, "film": false,
		"known": "library", "programme": ""}
	var lines: PackedStringArray = []
	match str(d.get("kind", "")):
		"episode":
			out["show_title"] = str(d["show"])
			out["title"] = str(d["title"])
			out["series"] = int(d["season"])
			out["episode"] = int(d["episode"])
			lines.append("Series: %s" % d["show"])
			if int(d["episode"]) >= 0:
				lines.append("Series %d, episode %d" % [maxi(int(d["season"]), 0), int(d["episode"])])
			if str(d["title"]) != "":
				lines.append("Episode title: %s" % d["title"])
		"movie":
			out["film"] = true
			out["show_title"] = str(d["title"])
			out["title"] = str(d["title"])
			lines.append("Film: %s" % d["title"])
			if int(d.get("year", 0)) > 0:
				lines.append("Year: %d" % int(d["year"]))
		_:
			var c := clean_name(path.get_file())
			out["known"] = "file name"
			out["show_title"] = c["show"] if str(c["show"]) != "" else c["title"]
			out["title"] = c["title"]
			out["series"] = c["series"]
			out["episode"] = c["episode"]
			out["film"] = int(c["episode"]) < 0
			lines.append("Only the file name is known: \"%s\". Nothing else about the programme is known; do not "
					% path.get_file() + "guess its cast, year or writer.")
			if str(c["show"]) != "":
				lines.append("From the name: series \"%s\"" % c["show"])
			if int(c["episode"]) >= 0:
				lines.append("From the name: series %d, episode %d" % [maxi(int(c["series"]), 0), int(c["episode"])])
			if str(c["title"]) != "" and str(c["title"]) != str(c["show"]):
				lines.append("From the name: title \"%s\"" % c["title"])
	if out["known"] == "library":
		lines.append("(From the viewer's library information. Nothing else is known: no cast or writer.)")
	out["show_key"] = Memory.show_key(str(out["show_title"]))
	out["programme"] = "\n".join(lines)
	return out


## A file name made readable: the extension, dots and underscores, bracketed tags and release words taken off;
## "S01E03" read as series and episode, the part before it as the show and the part after as the title.
static func clean_name(file_name: String) -> Dictionary:
	var stem := file_name.get_basename() if file_name.get_extension().length() <= 4 else file_name
	stem = RegEx.create_from_string("\\[[^\\]]*\\]|\\{[^}]*\\}").sub(stem, " ", true)
	stem = stem.replace("_", " ")
	# Dots between words (not in "Mr. Smith" with a space after it).
	stem = RegEx.create_from_string("\\.(?=\\S)").sub(stem, " ", true)
	var nums: Array = LibraryIndex.episode_numbers(stem)
	var show := ""
	var title := stem
	var m := RegEx.create_from_string("(?i)(?:^|[^a-z0-9])s\\d{1,3}e\\d{1,4}(?:-?e\\d{1,4})*").search(stem)
	if m != null:
		show = stem.substr(0, m.get_start())
		title = stem.substr(m.get_end())
	return {"show": _tidy(show), "title": _tidy(title), "series": nums[0], "episode": nums[1]}


static func _tidy(s: String) -> String:
	var words: PackedStringArray = []
	for w in s.split(" ", false):
		var bare := w.to_lower().strip_edges().trim_prefix("(").trim_suffix(")")
		if bare in JUNK or bare.begins_with("x26") or bare == "-":
			continue
		# A release group after the last dash ("...-GROUP") is left alone: it cannot be told from a word.
		words.append(w)
	var t := " ".join(words).strip_edges()
	t = RegEx.create_from_string("\\(\\s*\\)").sub(t, "", true)
	return t.trim_prefix("-").trim_suffix("-").strip_edges()
