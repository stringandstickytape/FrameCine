extends RefCounted

## The local journal belongs to tablet imports from saved SMB shares. It contains no credentials.
## Loading it never contacts a share. Only the copy worker touches the remote file.
const Store := preload("res://scripts/config_store.gd")
const Index := preload("res://scripts/library/library_index.gd")
const Manage := preload("res://scripts/library/library_manage.gd")
const Hosts := preload("res://scripts/net/network_hosts.gd")
const Factory := preload("res://scripts/video/video_source_factory.gd")
const FileKey := preload("res://scripts/play/file_key.gd")
const PATH := "user://offline_downloads.cfg"
var store: Store
var _cfg := ConfigFile.new()


func _init(path := PATH) -> void:
	store = Store.new(path)
	store.load_into(_cfg)


static func id_for(path: String) -> String:
	return "d" + path.sha256_text()


static func partial(path: String, token: String) -> String:
	return path + "." + token + ".part" if token != "" else path + ".part"


static func size_of(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file != null else 0


func get_entry(id: String) -> Dictionary:
	var item: Variant = _cfg.get_value("downloads", id, {})
	if not item is Dictionary or not item.get("path") is String or id_for(item.path) != id \
			or not item.path.begins_with(Index.root() + "/") or not Factory.is_video_file(item.path) \
			or not item.get("token") is String or item.token.length() != 24 or not item.token.is_valid_hex_number() \
			or not item.get("state") in ["partial", "done"] or not item.get("total") is int \
			or not item.get("digest") is String or not item.get("reason") is String or not Manage.safe(item.path) \
			or not item.get("fields") is Dictionary or not Hosts.is_smb(str(item.fields.get("source", ""))):
		return {}
	return item.duplicate(true)


func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _cfg.has_section("downloads"):
		for id in _cfg.get_section_keys("downloads"):
			var entry := get_entry(id)
			if not entry.is_empty():
				out.append(entry)
	return out


func put(item: Dictionary) -> bool:
	var id := id_for(item.path)
	_cfg.set_value("downloads", id, item.duplicate(true))
	return store.save(_cfg) == OK


func forget(id: String) -> bool:
	if _cfg.has_section_key("downloads", id):
		_cfg.erase_section_key("downloads", id)
	return store.save(_cfg) == OK


func begin(path: String, fields: Dictionary) -> Dictionary:
	var item := {"path": path, "token": Crypto.new().generate_random_bytes(12).hex_encode(),
			"fields": fields.duplicate(true), "state": "partial", "total": int(fields.get("estimate", -1)),
			"reason": "", "digest": ""}
	return item if put(item) else {}


func finish(job: Dictionary) -> bool:
	var path: String = job.path
	var id := id_for(path)
	var entry := get_entry(id)
	if entry.is_empty():
		return false
	if job.state == "cancelled":
		return discard(id)
	if int(job.total) > 0:
		entry.total = job.total
	entry.reason = job.reason
	if job.state == "done":
		entry.state = "done"
		entry.digest = job.digest
		FileKey.clear_cache()
	return put(entry)


## Paused items only. Never remove another download or an arbitrary .part file at that location.
func discard(id: String) -> bool:
	var item := get_entry(id)
	if item.is_empty() or item.state != "partial":
		return false
	var part := partial(item.path, item.token)
	if not Manage.safe(part):
		return false
	if FileAccess.file_exists(part) and DirAccess.remove_absolute(part) != OK:
		return false
	return forget(id)


static func can_remove(main: Node, entry: Dictionary) -> bool:
	if entry.is_empty() or entry.state != "done" or main.current_path == entry.path \
			or not Manage.safe(entry.path) or entry.digest == "" or size_of(entry.path) != entry.total:
		return false
	var history: Dictionary = main.features.resume.entry_by_key(FileKey.key_for_size(entry.path, entry.total))
	return history.get("finished", false) and float(history.get("position", 0.0)) == 0.0


## Called after explicit confirmation and worker verification. The source and sidecars stay in place.
func remove_verified(main: Node, id: String, digest: String, modified: int) -> bool:
	var entry := get_entry(id)
	if not can_remove(main, entry) or entry.digest != digest or FileAccess.get_modified_time(entry.path) != modified:
		return false
	if DirAccess.remove_absolute(entry.path) != OK:
		return false
	FileKey.clear_cache()
	return forget(id)
