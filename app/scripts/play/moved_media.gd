extends RefCounted

## Explicit, local-only move recognition. No directory enumeration or automatic lookups on open.
## Probes run on a worker. Only the main thread reads the settings and applies confirmed changes.
const FileKey := preload("res://scripts/play/file_key.gd")
const INDEX := "media_fingerprints"
const SPAN := 65536
const BLOCKS := 5
const SECTIONS := ["zoom_files", "horizon_files", "stereo_depth_files", "lens_files",
		"dual_fisheye_files", "episode_skips", "folder_preferences", "subtitle_delay_files"]


static func local(path: String) -> bool:
	return path.is_absolute_path() and not path.contains("://") and not path.replace("\\", "/").begins_with("//")


static func snapshot(settings: RefCounted) -> Dictionary:
	var records := {}
	for key: String in settings.get_keys(INDEX):
		var r: Variant = settings.get_value(INDEX, key, {})
		if r is Dictionary and r.get("path") is String and local(r.path) and r.get("size") is int \
				and key == FileKey.key_for_size(r.path, r.size) and r.get("digest") is String:
			records[key] = r.duplicate()
	return records


## Hash all bytes in small files. Larger ones contribute five evenly spaced samples including both ends.
static func probe(path: String, records: Dictionary) -> Dictionary:
	var failure := {"state": "unreadable"}
	if not local(path):
		return failure
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() <= 0:
		return failure
	var size := f.get_length()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("v1:%d:" % size).to_utf8_buffer())
	var small := size <= SPAN * BLOCKS
	for i in (1 if small else BLOCKS):
		@warning_ignore("integer_division")
		f.seek(0 if small else (size - SPAN) * i / (BLOCKS - 1))
		var n := size if small else SPAN
		var bytes := f.get_buffer(n)
		if bytes.size() != n:
			return failure
		ctx.update(bytes)
	if f.get_length() != size:
		return failure
	f.close()
	var digest := ctx.finish().hex_encode()
	var key := FileKey.key_for_size(path, size)
	var result := {"state": "new", "key": key, "record": {"path": path, "size": size, "digest": digest}}
	if records.has(key):
		result.state = "known" if records[key].digest == digest else "changed"
		return result
	for old: String in records:
		var r: Dictionary = records[old]
		if r.size != size or r.digest != digest:
			continue
		if result.has("old"):
			return {"state": "ambiguous"}
		result.old = old
		result.previous = r.path
	if result.has("old"):
		result.state = "copy" if FileAccess.file_exists(result.previous) else "match"
	return result


static func preferences(settings: RefCounted, key: String) -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	for section in SECTIONS:
		if section == "subtitle_delay_files":
			for track: String in settings.get_keys(section):
				if track.begins_with(key + "_"):
					changes.append({"section": section, "suffix": track.trim_prefix(key)})
		elif settings.has_value(section, key):
			changes.append({"section": section, "suffix": ""})
	return changes


## Apply only a freshly rechecked proposal. Reject a conflicting destination as a whole.
static func apply(main: Node, result: Dictionary) -> String:
	if result.state != "match":
		return "changed"
	var old: String = result.old
	var key: String = result.key
	var path: String = result.record.path
	var previous: String = result.previous
	return relocate(main, previous, path, old, key, result.record)


## A rename inside the Library already knows the identity of the source file.
static func relocate(main: Node, previous: String, path: String, old: String, key: String, record: Dictionary) -> String:
	if main.current_path in [path, previous]:
		return "playing"
	var settings: RefCounted = main.settings
	var resume: Node = main.features.resume
	if not resume.entry_by_key(key).is_empty() or not preferences(settings, key).is_empty() \
			or settings.get_file_mode(path) != "":
		return "conflict"
	if not main.features.bookmarks.copy_for_move(old, key):
		return "bookmarks"
	for item in preferences(settings, old):
		var from: String = old + item.suffix
		settings.set_value(item.section, key + item.suffix, settings.get_value(item.section, from, null))
		settings.set_value(item.section, from, null)
	var mode: String = settings.get_file_mode(previous)
	if mode != "":
		settings.set_file_mode(path, mode)
		settings.set_file_mode(previous, "")
	for pair in [["resume", "last_episode"], ["player", "last_file"]]:
		if settings.get_value(pair[0], pair[1], "") == previous:
			settings.set_value(pair[0], pair[1], path)
	if not record.is_empty():
		settings.set_value(INDEX, key, record)
		settings.set_value(INDEX, old, null)
	FileKey.clear_cache()
	resume.relocate(old, key, path)
	return "restored"
