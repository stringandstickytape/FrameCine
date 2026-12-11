extends RefCounted

## Settings and resume use one previous, successfully parsed snapshot. Never rotate a damaged
## primary over the backup. A failed write leaves the caller dirty for the next scheduled save.
var path: String
var _previous := PackedByteArray()


func _init(file: String) -> void:
	path = file


## Returns true if the primary needs repair from the backup. Ignore unfinished temporary files.
func load_into(cfg: ConfigFile) -> bool:
	_previous.clear()
	cfg.clear()
	for candidate: String in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var bytes := FileAccess.get_file_as_bytes(candidate)
		if not bytes.is_empty() and cfg.parse(bytes.get_string_from_utf8()) == OK:
			_previous = bytes
			return candidate != path
		# A parse error can leave part of a section behind.
		cfg.clear()
		push_warning("Can't read %s" % candidate)
	return false


func save(cfg: ConfigFile) -> Error:
	var encoded := cfg.encode_to_text()
	# Distinguish a deliberately cleared history from a truncated file.
	if encoded.is_empty():
		encoded = "; Empty configuration\n"
	var bytes := encoded.to_utf8_buffer()
	# Keep a backup even on the first successful save. Never replace a backup with a
	# partially parsed primary after recovery.
	var backup_err := _replace(path + ".bak", bytes if _previous.is_empty() else _previous)
	if backup_err != OK:
		return backup_err
	var err := _replace(path, bytes)
	if err == OK:
		_previous = bytes
	return err


## Write in the destination directory for a single rename. Verify the closed file as a short
## write (e.g. full disk) can otherwise leave a syntactically valid but incomplete config.
static func _replace(dest: String, bytes: PackedByteArray) -> Error:
	var tmp := dest + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var err := OK
	if OS.has_feature("linux"):
		# Both files can contain private data, including saved network logins.
		err = FileAccess.set_unix_permissions(ProjectSettings.globalize_path(tmp),
				FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	if err == OK and not file.store_buffer(bytes):
		err = ERR_FILE_CANT_WRITE
	file.close()
	if err == OK and FileAccess.get_file_as_bytes(tmp) != bytes:
		err = ERR_FILE_CANT_WRITE
	if err == OK:
		err = DirAccess.rename_absolute(tmp, dest)
	if err != OK:
		DirAccess.remove_absolute(tmp)
	return err
