extends RefCounted

## The companion's API keys (one per model provider), kept on the headset in a file of their own:
## user://companion_keys.json, owner read and write only, written atomically (a new file renamed over the old one).
## Not in settings.cfg, which the dev link's `get`, the assistant and diagnostics read and print. Keys arrive from the
## PC companion app over the paired, pinned PC windows control connection (docs/pc-windows.md, "API keys"), since a
## key cannot be typed in VR. A key is never printed, logged, put in an error message or returned by describe().
## Static: the companion's provider calls, the PC session and the user interface share one store.
##
## providers() -> Array[String]          "anthropic", "openai", "google" (the preparation pass's Gemini)
## has_key(provider) -> bool
## get_key(provider) -> String           "" when not set
## set_key(provider, key) -> String      "" or why it was refused (unknown provider, empty, over MAX_LENGTH
##                                       characters, characters outside printable ASCII); spaces and new lines at the
##                                       ends (a paste) are taken off first
## clear(provider)
## describe(provider, translated := true) -> String
##                                       for a user interface, never the key: "set, ends in ...abcd" or "not set"
## revision                              a static counter, one up at every change (set, clear, a new root): a user
##                                       interface keeps the last value it drew and draws again when it differs
## set_root(dir)                         tests: keep the file in another folder ("user://" by default)

const FILE_NAME := "companion_keys.json"
const DEFAULT_ROOT := "user://"
const PROVIDERS: Array[String] = ["anthropic", "openai", "google"]
const MAX_LENGTH := 512
## A key shorter than this is only "set": its last four would be too much of it.
const SHOW_END_FROM := 16
## Why a key was refused: plain English, sent to the PC as they are; a user interface on the headset shows tr() of them.
const WHY_PROVIDER := "unknown provider" # i18n
const WHY_EMPTY := "the key is empty" # i18n
const WHY_LONG := "the key is longer than 512 characters" # i18n
const WHY_CHARS := "the key has characters outside printable ASCII" # i18n
const WHY_WRITE := "the key could not be written on the headset" # i18n

static var revision := 0
static var _root := DEFAULT_ROOT
## provider -> key, read from the file at the first use after start or set_root().
static var _keys := {}
static var _loaded := false


static func providers() -> Array[String]:
	return PROVIDERS.duplicate()


static func has_key(provider: String) -> bool:
	return get_key(provider) != ""


static func get_key(provider: String) -> String:
	_load()
	return str(_keys.get(provider, ""))


static func set_key(provider: String, key: String) -> String:
	var why := check(provider, key)
	if why != "":
		return why
	_load()
	var keys := _keys.duplicate()
	keys[provider] = key.strip_edges()
	if not _save(keys):
		return WHY_WRITE
	_keys = keys
	revision += 1
	return ""


## Why `key` would be refused for `provider`, or "" (set_key() and the PC app apply the same rules).
static func check(provider: String, key: String) -> String:
	if not provider in PROVIDERS:
		return WHY_PROVIDER
	var k := key.strip_edges()
	if k == "":
		return WHY_EMPTY
	if k.length() > MAX_LENGTH:
		return WHY_LONG
	for i in k.length():
		var c := k.unicode_at(i)
		if c < 0x21 or c > 0x7e:
			return WHY_CHARS
	return ""


static func clear(provider: String) -> void:
	_load()
	if not _keys.has(provider):
		return
	var keys := _keys.duplicate()
	keys.erase(provider)
	if not _save(keys):
		push_warning("Companion: can't write the API keys file")
		return
	_keys = keys
	revision += 1


static func describe(provider: String, translated := true) -> String:
	var key := get_key(provider)
	if key == "":
		return TranslationServer.translate("not set") if translated else "not set"
	if key.length() < SHOW_END_FROM:
		return TranslationServer.translate("set") if translated else "set"
	var format := "set, ends in ...%s"
	return (TranslationServer.translate(format) if translated else format) % key.right(4)


static func set_root(dir: String) -> void:
	_root = dir
	_keys = {}
	_loaded = false
	revision += 1


static func path() -> String:
	return _root.path_join(FILE_NAME)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_keys = {}
	if not FileAccess.file_exists(path()):
		return
	# JSON.new().parse() prints nothing on bad input (JSON.parse_string would print where it failed).
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path())) != OK or not j.data is Dictionary:
		push_warning("Companion: the API keys file can't be read; no keys")
		return
	var d: Dictionary = j.data
	for p: String in PROVIDERS:
		var k := str(d.get(p, ""))
		if k != "" and check(p, k) == "":
			_keys[p] = k


## Written to a new file, made owner-only, then renamed over the old one: never half a file, never readable by others.
static func _save(keys: Dictionary) -> bool:
	var final_path := ProjectSettings.globalize_path(path())
	DirAccess.make_dir_recursive_absolute(final_path.get_base_dir())
	var tmp := final_path + ".new"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(keys, "\t") + "\n")
	var ok := f.get_error() == OK
	f.close()
	if ok:
		_owner_only(tmp)
		ok = DirAccess.rename_absolute(tmp, final_path) == OK
	if not ok:
		DirAccess.remove_absolute(tmp)
		return false
	_owner_only(final_path)
	return true


static func _owner_only(p: String) -> void:
	if OS.get_name() in ["Linux", "macOS", "FreeBSD", "NetBSD", "OpenBSD", "BSD", "Android"]:
		FileAccess.set_unix_permissions(p, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
