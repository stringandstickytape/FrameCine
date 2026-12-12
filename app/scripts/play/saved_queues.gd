extends RefCounted

## Keep one restart snapshot and named lists in the existing atomic settings file.
## Only explicit restore can open media. No stream URLs, credentials, PC windows or browser sessions.
const Factory := preload("res://scripts/video/video_source_factory.gd")
const Hosts := preload("res://scripts/net/network_hosts.gd")
const LIMIT := 2000
const MAX_SAVED := 32


static func allowed(path: String) -> bool:
	if path.is_empty() or path.length() > 4096 or path.contains("\n"):
		return false
	if path.begins_with("stub://"):
		return path in Factory.list_videos("stub://")
	if not Factory.is_media_file(path):
		return false
	if Hosts.is_smb(path):
		var host := Hosts.host_of(path)
		return not host.contains("@") and not path.contains("/../") and not Hosts.find_host(host).is_empty()
	return path.is_absolute_path() and not path.contains("://") and not path.begins_with("//") \
			and not path.begins_with("\\\\") and path.simplify_path() == path


static func validate(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("paths") is Array or not data.get("selected") is String \
			or not data.get("original") is Array or data.paths.is_empty() or data.paths.size() > LIMIT:
		return {}
	var found := {}
	var paths: Array[String] = []
	for p: Variant in data.paths:
		if not p is String or found.has(p) or not allowed(p):
			return {}
		found[p] = true
		paths.append(p)
	if data.selected != "" and not found.has(data.selected):
		return {}
	var original: Array[String] = []
	if not data.original.is_empty():
		if data.original.size() != paths.size():
			return {}
		for p: Variant in data.original:
			if not p is String or not found.erase(p):
				return {}
			original.append(p)
	return {"paths": paths, "selected": data.selected, "original": original,
			"shuffle": data.get("shuffle") == true, "repeat": str(data.get("repeat", "off"))}


static func read(settings: Object) -> Dictionary:
	var lists: Variant = settings.get_value("queue", "saved", {})
	return lists.duplicate() if lists is Dictionary else {}


static func save(settings: Object, name: String, value: Dictionary) -> bool:
	var lists := read(settings)
	name = name.strip_edges()
	if name == "" or name.length() > 64 or lists.has(name) or lists.size() >= MAX_SAVED or value.is_empty():
		return false
	lists[name] = value
	settings.set_value("queue", "saved", lists)
	return true


static func remove(settings: Object, name: String) -> void:
	var lists := read(settings)
	if lists.erase(name):
		settings.set_value("queue", "saved", lists)
