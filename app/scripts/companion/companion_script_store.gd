extends RefCounted

## Prepared scripts (docs/companion-prepare.md, "The store"): the preparation pass's result per episode key
## (companion_memory.gd episode_key()), one JSON file each under user://companion/scripts/, written atomically (a
## ".tmp" file renamed over the old one), owner-only where the platform has Unix permissions. Part of the companion's
## memory for seeing and deleting: companion_memory.gd lists these files and its delete_everything() removes them.
##
## A file: {format: FORMAT, key, show_key, show_title, title, series, episode, saved (Unix seconds), and the script
## (companion_prepare.gd assemble()): version, made, date, provider, model, effort, speakers, lumps, lines: [{n, start,
## end, original, parts, lump}], events, complete}; while a pass is unfinished also lump_results: {index: lump
## result}, which an interrupted pass resumes from (done_lumps), dropped once complete.
##
##   var store := preload("res://scripts/companion/companion_script_store.gd").new()   (or .new(dir) for tests)
##   store.save(key, script, meta := {show_key, show_title, title, series, episode}, lump_results := {}) -> bool
##   store.read(key) -> Dictionary ({} when none or unreadable)
##   store.find(key, meta, cues) -> {script, key (the file used), reencode: bool} or {}: this key's file, else the
##       file of another copy of the same episode (same show key, series and episode number, as the episode record's
##       fallback) whose lines match these cues (same count, MATCH_SHARE of the texts the same); a partial file only
##       for its own key (to resume), never a re-encode's
##   store.done_lumps(file) -> {index: lump result} to resume from
##   store.list() -> [{key, title, lines, speakers, model, date, complete, sidecar: bool}] (no text, no path)
##   store.delete(key) -> bool, store.delete_all() -> bool: each also removes the file's sidecar (below), the viewer
##       having asked for the script to go
##   static: matches(script, cues) -> bool, path_for(dir, key)
##
## The sidecar (docs/companion-prepare.md, "Beside the video"): a complete script is also written next to a LOCAL video
## as "<video name without extension>.companion.json" (SIDECAR_SUFFIX), the same JSON as the store's file with its
## format and episode key but no path, so that it survives a reinstall, a reset of the app's data and "Delete
## everything" done elsewhere, and travels with the file. Atomic (a ".tmp" beside it, renamed); a folder that cannot
## be written to is skipped without a word. A file on a share (any path with "://") has no write path: nothing is
## written or read there, and the store's copy serves. The store's own copy records the video's path ("source") so that
## deleting it can remove the sidecar too; that path never leaves the headset (list() gives only sidecar: true|false).
##   static sidecar_path(video) -> String ("" for a share or no path)
##   static write_sidecar(video, file) -> bool        file: the store's file (read()); only a complete one
##   static read_sidecar(video) -> Dictionary         {} when none, unreadable, of an unknown format or incomplete
##   static sidecar_fits(sidecar, key, cues) -> bool  the same episode key with as many lines as cues, or (a
##                                                    re-encode) matches(sidecar, cues)
##   static remove_sidecar(video) -> bool             only a file that is one of ours (format and key fields)

const DIR := "user://companion/scripts"
const FORMAT := 1
const SIDECAR_SUFFIX := ".companion.json"
## A re-encode's script is used when at least this share of its lines' original texts match the cues one for one.
const MATCH_SHARE := 0.9
const OWNER_RW := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER
const OWNER_RWX := OWNER_RW | FileAccess.UNIX_EXECUTE_OWNER

var dir := DIR


func _init(directory := DIR) -> void:
	dir = directory


static func path_for(directory: String, key: String) -> String:
	if not _safe(key):
		return ""
	return directory.path_join(key + ".json")


static func _safe(key: String) -> bool:
	if key == "" or key.length() > 80:
		return false
	for i in key.length():
		var c := key[i]
		if not ((c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_"):
			return false
	return true


func save(key: String, script: Dictionary, meta := {}, lump_results := {}) -> bool:
	var path := path_for(dir, key)
	if path == "":
		return false
	var d := script.duplicate(true)
	d["format"] = FORMAT
	d["key"] = key
	for k: String in ["show_key", "show_title", "title"]:
		d[k] = str(meta.get(k, ""))
	d["series"] = int(meta.get("series", -1))
	d["episode"] = int(meta.get("episode", -1))
	# The video this was made for (local files only): where its sidecar is, for deleting both. Kept from an earlier
	# save when this one does not say.
	var source := str(meta.get("source", ""))
	if source == "" and FileAccess.file_exists(path):
		source = str(read(key).get("source", ""))
	if sidecar_path(source) != "":
		d["source"] = source
	else:
		d.erase("source")
	d["saved"] = Time.get_unix_time_from_system()
	if not bool(d.get("complete", false)) and not lump_results.is_empty():
		var lr := {}
		for k: Variant in lump_results:
			lr[str(k)] = lump_results[k]
		d["lump_results"] = lr
	else:
		d.erase("lump_results")
	_make_dir()
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	FileAccess.set_unix_permissions(ProjectSettings.globalize_path(tmp), OWNER_RW)
	f.store_string(JSON.stringify(d, "\t") + "\n")
	var err := f.get_error()
	f.close()
	if err != OK or DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	return true


func read(key: String) -> Dictionary:
	var path := path_for(dir, key)
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK or not (j.data is Dictionary):
		return {}
	var d: Dictionary = j.data
	if int(d.get("format", 0)) != FORMAT or not (d.get("lines") is Array):
		return {}
	return d


func find(key: String, meta: Dictionary, cues: Array) -> Dictionary:
	var own := read(key)
	if not own.is_empty() and matches(own, cues):
		return {"script": own, "key": key, "reencode": false}
	var show := str(meta.get("show_key", ""))
	var series := int(meta.get("series", -1))
	var episode := int(meta.get("episode", -1))
	if show == "" or episode < 0 or not DirAccess.dir_exists_absolute(dir):
		return {}
	var best := {}
	for name in DirAccess.get_files_at(dir):
		if not name.ends_with(".json") or name.get_basename() == key:
			continue
		var d := read(name.get_basename())
		if d.is_empty() or not bool(d.get("complete", false)) or str(d.get("show_key", "")) != show:
			continue
		if int(d.get("series", -1)) != series or int(d.get("episode", -1)) != episode or not matches(d, cues):
			continue
		if best.is_empty() or float(d.get("saved", 0)) > float(best.get("saved", 0)):
			best = d
	if best.is_empty():
		return {}
	return {"script": best, "key": str(best["key"]), "reencode": true}


func done_lumps(file: Dictionary) -> Dictionary:
	var out := {}
	var lr: Variant = file.get("lump_results")
	if lr is Dictionary:
		for k: Variant in lr:
			if lr[k] is Dictionary:
				out[int(k)] = lr[k]
	return out


## The script's lines are the same subtitles as these cues: the same count, and MATCH_SHARE of the original texts
## equal (white space and case aside).
static func matches(script: Dictionary, cues: Array) -> bool:
	var lines: Array = script.get("lines", [])
	if lines.size() != cues.size() or lines.is_empty():
		return false
	var same := 0
	for i in lines.size():
		if _norm(str(lines[i].get("original", ""))) == _norm(str(cues[i].get("text", ""))):
			same += 1
	return float(same) >= MATCH_SHARE * float(lines.size())


static func _norm(s: String) -> String:
	return " ".join(s.to_lower().split(" ", false))


func list() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var names := Array(DirAccess.get_files_at(dir))
	names.sort()
	for name: String in names:
		if not name.ends_with(".json"):
			continue
		var d := read(name.get_basename())
		if d.is_empty():
			continue
		var title := str(d.get("title", "")) if str(d.get("title", "")) != "" else str(d.get("show_title", ""))
		if int(d.get("episode", -1)) >= 0:
			title += " S%dE%d" % [int(d.get("series", 0)), int(d.get("episode", 0))]
		out.append({"key": name.get_basename(), "title": title.strip_edges(),
			"lines": (d.get("lines", []) as Array).size(), "speakers": (d.get("speakers", []) as Array).size(),
			"model": str(d.get("model", "")), "date": str(d.get("date", "")), "complete": bool(d.get("complete")),
			"sidecar": _has_sidecar(d)})
	return out


## The store's copy and the sidecar beside its video (when it is one of ours).
func delete(key: String) -> bool:
	var path := path_for(dir, key)
	if path == "" or not FileAccess.file_exists(path):
		return false
	_remove_sidecar_of(read(key))
	return DirAccess.remove_absolute(path) == OK


func delete_all() -> bool:
	if not DirAccess.dir_exists_absolute(dir):
		return true
	var ok := true
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".json"):
			_remove_sidecar_of(read(name.get_basename()))
		ok = DirAccess.remove_absolute(dir.path_join(name)) == OK and ok
	return DirAccess.remove_absolute(dir) == OK and ok


func _has_sidecar(file: Dictionary) -> bool:
	var sp := sidecar_path(str(file.get("source", "")))
	return sp != "" and FileAccess.file_exists(sp)


func _remove_sidecar_of(file: Dictionary) -> void:
	var source := str(file.get("source", ""))
	if source == "":
		return
	var side := read_sidecar_raw(source)
	# Only the sidecar of this script: one of ours with the same episode key (another key there is another file's).
	if not side.is_empty() and str(side.get("key", "")) == str(file.get("key", "")):
		remove_sidecar(source)


# --- The sidecar beside the video -------------------------------------------------------------------------------------

static func sidecar_path(video: String) -> String:
	if video == "" or video.contains("://") or video.get_file() == "":
		return ""
	return video.get_basename() + SIDECAR_SUFFIX


## Writes the store's file (complete only) beside the video, without its path; atomic. false (silently) when the
## video is on a share or the folder cannot be written to.
static func write_sidecar(video: String, file: Dictionary) -> bool:
	var sp := sidecar_path(video)
	if sp == "" or not bool(file.get("complete", false)) or not (file.get("lines") is Array):
		return false
	if not DirAccess.dir_exists_absolute(sp.get_base_dir()):
		return false
	var d := file.duplicate(true)
	d.erase("source")
	d.erase("lump_results")
	d["format"] = FORMAT
	var tmp := sp + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t") + "\n")
	var err := f.get_error()
	f.close()
	if err != OK or DirAccess.rename_absolute(tmp, sp) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	return true


## The sidecar beside the video when it is a usable one: our format, with lines, complete. {} otherwise (left alone).
static func read_sidecar(video: String) -> Dictionary:
	var d := read_sidecar_raw(video)
	if d.is_empty() or int(d.get("format", 0)) != FORMAT or not (d.get("lines") is Array) \
			or not bool(d.get("complete", false)):
		return {}
	return d


## Any JSON object of ours beside the video (it has format and key fields), complete or not. {} otherwise.
static func read_sidecar_raw(video: String) -> Dictionary:
	var sp := sidecar_path(video)
	if sp == "" or not FileAccess.file_exists(sp):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(sp)) != OK or not (j.data is Dictionary):
		return {}
	var d: Dictionary = j.data
	if not d.has("format") or not (d.get("key") is String):
		return {}
	return d


## This sidecar is this file's script: its episode key is this file's and it has a line for each cue, or (a re-encode
## of the same episode: another key) its lines match the cues as the store's fallback checks them.
static func sidecar_fits(sidecar: Dictionary, key: String, cues: Array) -> bool:
	if sidecar.is_empty():
		return false
	var lines: Array = sidecar.get("lines", [])
	if str(sidecar.get("key", "")) == key and key != "" and lines.size() == cues.size() and not lines.is_empty():
		return true
	return matches(sidecar, cues)


## Deletes the sidecar beside the video if it is one of ours.
static func remove_sidecar(video: String) -> bool:
	if read_sidecar_raw(video).is_empty():
		return false
	return DirAccess.remove_absolute(sidecar_path(video)) == OK


func _make_dir() -> void:
	if DirAccess.dir_exists_absolute(dir):
		return
	DirAccess.make_dir_recursive_absolute(dir)
	FileAccess.set_unix_permissions(ProjectSettings.globalize_path(dir), OWNER_RWX)
