extends RefCounted

## Opt-in, offline experiment. Look for the same timed run of lyrics or
## narration in two neighbouring episodes. Never touch the playback decoder.
const SubtitleFile := preload("res://scripts/play/subtitle_file.gd")
const MAX_CUES := 128
const WINDOW := 300.0
const MAX_BYTES := 512 * 1024


static func neighbours(a: String, b: String) -> bool:
	if not a.is_absolute_path() or a.contains("://") or a.begins_with("//") or a.begins_with("\\\\") \
			or a.get_base_dir() != b.get_base_dir():
		return false
	var re := RegEx.create_from_string("(?i)^(.*?)(?<![a-z0-9])s(\\d{1,3})e(\\d{1,4})(?![a-z0-9])")
	var x := re.search(a.get_file())
	var y := re.search(b.get_file())
	return x != null and y != null and x.get_string(1).to_lower() == y.get_string(1).to_lower() \
			and x.get_string(2).to_int() == y.get_string(2).to_int() \
			and absi(x.get_string(3).to_int() - y.get_string(3).to_int()) == 1


static func compare(a: String, b: String) -> Dictionary:
	if not neighbours(a, b):
		return {}
	for ext: String in ["srt", "vtt"]:
		var left := a.get_basename() + "." + ext
		var right := b.get_basename() + "." + ext
		if FileAccess.file_exists(left) and FileAccess.file_exists(right):
			var result := match_cues(_read(left, ext), _read(right, ext))
			if not result.is_empty():
				return result
	return {}


static func _read(path: String, ext: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return []
	return SubtitleFile.parse(SubtitleFile.decode(f.get_buffer(f.get_length())), ext)


static func _early(cues: Array) -> Array:
	var out := []
	for cue: Dictionary in cues.slice(0, MAX_CUES):
		var line := str(cue.text).strip_edges().to_lower().replace("\n", " ")
		if cue.start >= 0.0 and cue.end > cue.start and cue.end <= WINDOW and line.length() >= 5:
			out.append({"start": cue.start, "end": cue.end, "line": line})
	return out


static func match_cues(left: Array, right: Array) -> Dictionary:
	var a := _early(left)
	var b := _early(right)
	var best := {}
	var longest := 0.0
	for i in a.size():
		for j in b.size():
			if a[i].line != b[j].line:
				continue
			var offset: float = a[i].start - b[j].start
			var distinct := {}
			for k in mini(a.size() - i, b.size() - j):
				var x: Dictionary = a[i + k]
				var y: Dictionary = b[j + k]
				if x.line != y.line or absf(x.start - y.start - offset) > 1.0 \
						or absf(x.end - y.end - offset) > 1.0 \
						or (k > 0 and x.start - a[i + k - 1].end > 8.0):
					break
				distinct[x.line] = true
				var span: float = x.end - a[i].start
				if distinct.size() >= 4 and span >= 15.0 and span > longest:
					best = {"start": a[i].start, "end": x.end}
					longest = span
	return best
