extends SceneTree

## Only writes to a unique test directory. The failed-save warnings and malformed input are intentional.
const Settings := preload("res://scripts/app_settings.gd")
const Resume := preload("res://scripts/play/resume.gd")
const Store := preload("res://scripts/config_store.gd")

var checks := 0
var failed := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)


func _initialize() -> void:
	var folder := OS.get_user_data_dir().path_join("config_store_test_%d" % OS.get_process_id())
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	var path := folder.path_join("test.cfg")
	var s := Settings.new()
	s._store.path = path
	s.read_only = true
	s.set_value("test", "id", 1)
	s.save_if_dirty()
	check("read only creates nothing", DirAccess.get_files_at(folder).is_empty())
	s.read_only = false
	s.save_if_dirty()
	check("first save", not s._dirty and _read(path) == 1)
	s.override_for_playback("test", {"id": 42, "extra": true})
	check("playback values visible", s.get_value("test", "id", 0) == 42 and s.has_value("test", "extra")
			and "extra" in s.get_keys("test"))
	s.set_value("test", "id", null)
	check("temporary reset reads default", s.get_value("test", "id", 99) == 99 and not s.has_value("test", "id")
			and "id" not in s.get_keys("test") and not s._dirty)
	s.clear_playback_overrides()
	check("usual settings return", s.get_value("test", "id", 0) == 1 and not s.has_value("test", "extra"))
	_write(path + ".tmp", "[test]\nid=91\n")
	s.load_file()
	check("ignore incomplete write", s.get_value("test", "id", 0) == 1)
	s.set_value("test", "id", 2)
	s.save_if_dirty()
	check("previous version retained", _read(path) == 2 and _read(path + ".bak") == 1)

	_write(path, "[partial]\nkey=42\n[broken")
	s.load_file()
	check("partial parse cleared on fallback", not s.has_value("partial", "key")
			and s.get_value("test", "id", 0) == 1 and s._dirty)
	s.save_if_dirty()
	check("repair keeps good backup", _read(path) == 1 and _read(path + ".bak") == 1)
	_write(path, "")
	s.load_file()
	check("empty primary recovered", s.get_value("test", "id", 0) == 1)

	# Block the primary's temporary file, then unblock it for the retry.
	check("block temporary file", DirAccess.make_dir_absolute(path + ".tmp") == OK)
	s.set_value("test", "id", 3)
	s.save_if_dirty()
	check("settings retry pending", s._dirty and _read(path + ".bak") == 1)
	DirAccess.remove_absolute(path + ".tmp")
	s.save_if_dirty()
	check("retry persisted", not s._dirty and _read(path) == 3)

	var r := Resume.new()
	r._store.path = path
	r._store.load_into(r._cfg)
	r._cfg.set_value("test", "id", 4)
	r._dirty = true
	r.read_only = true
	r.save_if_dirty()
	check("read-only history", _read(path) == 3)
	r.read_only = false
	check("block backup", DirAccess.make_dir_absolute(path + ".bak.tmp") == OK)
	r.save_if_dirty()
	check("history retained on failed backup", r._dirty and _read(path) == 3)
	DirAccess.remove_absolute(path + ".bak.tmp")
	r.save_if_dirty()
	check("history retry", not r._dirty and _read(path) == 4 and _read(path + ".bak") == 3)
	r._cfg.clear()
	r._dirty = true
	r.save_if_dirty()
	var empty := ConfigFile.new()
	check("clearing history survives restart", not Store.new(path).load_into(empty) and empty.get_sections().is_empty())
	r.free()

	# A directory in place of the destination allows staging but prevents the final rename.
	DirAccess.remove_absolute(path)
	check("block replacement", DirAccess.make_dir_absolute(path) == OK)
	s.set_value("test", "id", 5)
	s.save_if_dirty()
	check("rename failure leaves data retryable", s._dirty and not FileAccess.file_exists(path + ".tmp")
			and _read(path + ".bak") == 3)
	DirAccess.remove_absolute(path)
	s.save_if_dirty()
	check("retry after failed rename", not s._dirty and _read(path) == 5)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("test_config_store: %d checks, %d failures" % [checks, failed])
	quit(failed)


func _write(path: String, data: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(data)
	f.close()


func _read(path: String) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return -1
	return int(cfg.get_value("test", "id", -1))
