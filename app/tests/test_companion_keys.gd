extends SceneTree

## The companion's API key store (scripts/companion/companion_keys.gd): the providers, set, get, has and clear, the
## reasons a key is refused, describe() never giving the key, the revision counter, the file (its own, JSON, owner
## only on Linux, no temporary file left, read again after a restart), a damaged file read as no keys, and no key in
## settings.cfg. The keys here are invented. No main scene.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_keys.gd

const CompanionKeys := preload("res://scripts/companion/companion_keys.gd")

const ROOT := "user://companion_keys_test"
const KEY_A := "test-anthropic-0123456789-wxyz"
const KEY_O := "test-openai-9876543210-abcd"

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := ProjectSettings.globalize_path(ROOT)
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	CompanionKeys.set_root(ROOT)
	_test_basics()
	_test_refusals()
	_test_file()
	CompanionKeys.set_root(CompanionKeys.DEFAULT_ROOT)
	print("test_companion_keys: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _test_basics() -> void:
	_check("providers: anthropic, openai and google (the preparation pass)", CompanionKeys.providers()
			== ["anthropic", "openai", "google"])
	_check("nothing set at first", not CompanionKeys.has_key("anthropic") and CompanionKeys.get_key("openai") == "")
	_check("describe: not set", CompanionKeys.describe("anthropic", false) == "not set")
	var r0 := CompanionKeys.revision
	_check("set: accepted", CompanionKeys.set_key("anthropic", KEY_A) == "")
	_check("set: the revision moved", CompanionKeys.revision == r0 + 1)
	_check("get: the key", CompanionKeys.get_key("anthropic") == KEY_A and CompanionKeys.has_key("anthropic"))
	_check("the other provider still unset", not CompanionKeys.has_key("openai"))
	var d := CompanionKeys.describe("anthropic", false)
	_check("describe: its last four only (%s)" % d, d == "set, ends in ...wxyz" and not d.contains(KEY_A.left(8)))
	_check("describe translated: no key either", not CompanionKeys.describe("anthropic").contains(KEY_A.left(8)))
	_check("set: a paste's spaces and new line at the ends taken off",
			CompanionKeys.set_key("openai", "  " + KEY_O + "\r\n") == "" and CompanionKeys.get_key("openai") == KEY_O)
	_check("set: a short key", CompanionKeys.set_key("openai", "short-key") == "")
	_check("describe: a short key shows no ending", CompanionKeys.describe("openai", false) == "set")
	_check("set: replaces", CompanionKeys.set_key("openai", KEY_O) == "" and CompanionKeys.get_key("openai") == KEY_O)
	var r1 := CompanionKeys.revision
	CompanionKeys.clear("openai")
	_check("clear: gone", not CompanionKeys.has_key("openai") and CompanionKeys.revision == r1 + 1)
	CompanionKeys.clear("openai")
	_check("clear again: nothing changes", CompanionKeys.revision == r1 + 1)
	_check("clear: the other kept", CompanionKeys.get_key("anthropic") == KEY_A)
	CompanionKeys.clear("nobody")
	_check("clear: an unknown provider does nothing", CompanionKeys.revision == r1 + 1)


func _test_refusals() -> void:
	var r := CompanionKeys.revision
	_check("refused: an unknown provider", CompanionKeys.set_key("someone", KEY_A) == CompanionKeys.WHY_PROVIDER)
	_check("refused: empty", CompanionKeys.set_key("openai", "") == CompanionKeys.WHY_EMPTY)
	_check("refused: only spaces", CompanionKeys.set_key("openai", "  \n") == CompanionKeys.WHY_EMPTY)
	_check("accepted: 512 characters", CompanionKeys.check("openai", "k".repeat(512)) == "")
	_check("refused: 513 characters", CompanionKeys.set_key("openai", "k".repeat(513)) == CompanionKeys.WHY_LONG)
	_check("refused: a space inside", CompanionKeys.set_key("openai", "abc def") == CompanionKeys.WHY_CHARS)
	_check("refused: a tab inside", CompanionKeys.set_key("openai", "abc\tdef") == CompanionKeys.WHY_CHARS)
	_check("refused: not ASCII", CompanionKeys.set_key("openai", "abcdé") == CompanionKeys.WHY_CHARS)
	_check("refused: a control character", CompanionKeys.set_key("openai", "ab" + char(1) + "c") == CompanionKeys.WHY_CHARS)
	_check("refusals change nothing", CompanionKeys.revision == r and not CompanionKeys.has_key("openai"))
	for why: String in [CompanionKeys.WHY_PROVIDER, CompanionKeys.WHY_EMPTY, CompanionKeys.WHY_LONG,
			CompanionKeys.WHY_CHARS, CompanionKeys.WHY_WRITE]:
		_check("a reason holds no key (%s)" % why, not why.contains(KEY_A) and not why.contains("abc"))


func _test_file() -> void:
	var path := CompanionKeys.path()
	_check("the file is its own, under the root (%s)" % path, path == ROOT.path_join("companion_keys.json")
			and FileAccess.file_exists(path))
	_check("no temporary file left", not FileAccess.file_exists(path + ".new")
			and not FileAccess.file_exists(path + ".new.tmp"))
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check("the file: JSON, the key under its provider", j is Dictionary and str(j.get("anthropic", "")) == KEY_A
			and not (j as Dictionary).has("openai"))
	if OS.get_name() == "Linux":
		var mode := FileAccess.get_unix_permissions(path)
		_check("the file: owner read and write only (%x)" % mode, mode & 511 == 384)  # 0777, 0600
	# A restart: the static cache gone, the file read again.
	CompanionKeys.set_root(ROOT)
	_check("read again after a restart", CompanionKeys.get_key("anthropic") == KEY_A
			and not CompanionKeys.has_key("openai"))
	# A hand-edited entry that breaks the rules is not taken.
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"anthropic": KEY_A, "openai": "has a space", "other": "x" + KEY_O}))
	f.close()
	CompanionKeys.set_root(ROOT)
	_check("a bad entry in the file is dropped", CompanionKeys.has_key("anthropic") and not CompanionKeys.has_key("openai"))
	# A damaged file: no keys, and nothing printed of it (only a warning without its text).
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{\"anthropic\": \"" + KEY_A)
	f.close()
	CompanionKeys.set_root(ROOT)
	_check("a damaged file: no keys", not CompanionKeys.has_key("anthropic"))
	_check("a damaged file: a key can be set again", CompanionKeys.set_key("anthropic", KEY_A) == ""
			and CompanionKeys.get_key("anthropic") == KEY_A)
	# Another folder: an empty store.
	CompanionKeys.set_root(ROOT.path_join("elsewhere"))
	_check("another root: nothing set", not CompanionKeys.has_key("anthropic"))
	CompanionKeys.set_root(ROOT)
	var settings := "user://settings.cfg"
	_check("not in settings.cfg", not FileAccess.file_exists(settings)
			or not FileAccess.get_file_as_string(settings).contains(KEY_A))


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
