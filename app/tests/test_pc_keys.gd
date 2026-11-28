extends SceneTree

## The companion's API keys sent from the PC (docs/pc-windows.md, "API keys"; scripts/pc/pc_session.gd): the PC
## windows service on its own against the fake PC (tools/pc_windows_fake_pc.py, python3). A paired PC's `api_key`
## goes into the key store (scripts/companion/companion_keys.gd) and is acknowledged, never echoed; a bad one is
## refused with its reason and stores nothing; `api_key_clear` clears; `api_keys` comes at the start and after each
## change, and again when the store changes on the headset; a key as the first line of a connection (no hello) is
## refused and stores nothing; a PC with a token (a later connection) can set keys too. The keys are invented.
## No main scene, no stream decoder needed.
## godot --headless --xr-mode off --path app --script res://tests/test_pc_keys.gd

const PcService := preload("res://scripts/pc/pc_service.gd")
const CompanionKeys := preload("res://scripts/companion/companion_keys.gd")

const PORT := 47923
const OUT := "user://pc_keys_test"
const KEY_A := "test-anthropic-key-0000-1111-2222-qrst"
const KEY_O := "test-openai-key-3333-4444-5555-uvwx"
const KEY_EVIL := "test-unpaired-key-6666-7777-8888-zzzz"

var _failures := 0
var _checks := 0
var _log := ""
var _token_file := ""
var _tool := ""
var svc: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		if not f.begins_with("tls."):
			DirAccess.remove_absolute(dir.path_join(f))
	CompanionKeys.set_root(OUT)
	_tool = ProjectSettings.globalize_path("res://").path_join("../tools/pc_windows_fake_pc.py").simplify_path()
	_log = dir.path_join("fake_pc.jsonl")
	_token_file = dir.path_join("token")
	svc = PcService.new()
	svc.port = PORT
	svc.bind_address = "127.0.0.1"
	svc.clients_path = OUT.path_join("clients.cfg")
	svc.tls_key_path = OUT.path_join("tls.key")
	svc.tls_cert_path = OUT.path_join("tls.crt")
	root.add_child(svc)
	await _test_keys()
	svc.queue_free()
	await process_frame
	CompanionKeys.set_root(CompanionKeys.DEFAULT_ROOT)
	print("test_pc_keys: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


func _test_keys() -> void:
	svc.start_pairing()
	if not await _wait(func() -> bool: return svc.is_listening(), 60.0):
		_check("listening (the certificate made) (%s)" % svc.problem, false)
		return
	# A key as the first line, before any hello: refused, nothing kept.
	var rc := await _fake(["--first-line-api-key", "anthropic:" + KEY_EVIL, "--name", "NO-HELLO"])
	_check("a key with no hello: refused (rc %d, %s)" % [rc, _last("answer")], rc == 2
			and str(_last("answer").get("type", "")) == "refused")
	_check("a key with no hello: nothing kept", not CompanionKeys.has_key("anthropic"))
	# A wrong code, then keys: the connection is refused before they are read.
	var code: String = svc.pairing_code()
	var wrong := "000000" if code != "000000" else "111111"
	rc = await _fake(["--code", wrong, "--name", "WRONG-PC", "--api-key-op", "set:anthropic:" + KEY_EVIL,
			"--seconds", "1"])
	_check("a wrong code with a key: refused, nothing kept (rc %d)" % rc, rc == 2
			and not CompanionKeys.has_key("anthropic"))
	# Paired with the right code: keys set, refused, cleared.
	var r0 := CompanionKeys.revision
	rc = await _fake(["--code", code, "--token-file", _token_file, "--name", "FAKE-PC",
			"--api-key-op", "set:anthropic:" + KEY_A,
			"--api-key-op", "set:openai:has a space",
			"--api-key-op", "set:mystery:" + KEY_O,
			"--api-key-op", "set:openai:" + KEY_O,
			"--api-key-op", "clear:openai",
			"--api-key-op", "number:openai",
			"--seconds", "1.5"])
	_check("paired: the fake PC ran (rc %d, %s)" % [rc, _last("answer")], rc == 0)
	_check("paired: the Anthropic key kept", CompanionKeys.get_key("anthropic") == KEY_A)
	_check("paired: the OpenAI key set then cleared", not CompanionKeys.has_key("openai"))
	_check("the store's revision moved", CompanionKeys.revision > r0)
	var acks := _got("api_key_ack")
	_check("an ack for each (%d)" % acks.size(), acks.size() == 6)
	if acks.size() == 6:
		_check("ack 1: ok", bool(acks[0].get("ok")) and str(acks[0].get("provider")) == "anthropic"
				and str(acks[0].get("why")) == "")
		_check("ack 2: refused, why (%s)" % acks[1], not bool(acks[1].get("ok"))
				and str(acks[1].get("why")) == CompanionKeys.WHY_CHARS)
		_check("ack 3: an unknown provider, not echoed (%s)" % acks[2], not bool(acks[2].get("ok"))
				and str(acks[2].get("why")) == CompanionKeys.WHY_PROVIDER and str(acks[2].get("provider")) == "")
		_check("ack 4: ok", bool(acks[3].get("ok")) and str(acks[3].get("provider")) == "openai")
		_check("ack 5: cleared", bool(acks[4].get("ok")) and str(acks[4].get("provider")) == "openai")
		_check("ack 6: a key that is no string is refused", not bool(acks[5].get("ok"))
				and str(acks[5].get("why")) == CompanionKeys.WHY_EMPTY)
	var told := _got("api_keys")
	_check("api_keys: at the start and after each (%d)" % told.size(), told.size() >= 7)
	if not told.is_empty():
		var start: Array = told[0].get("list", [])
		_check("api_keys at the start: the three providers, none set (%s)" % [start], start.size() == 3
				and not start.any(func(e: Dictionary) -> bool: return bool(e.get("set")))
				and str(start[2].get("provider")) == "google")
		var last: Array = told[-1].get("list", [])
		var a: Dictionary = last[0] if last.size() == 3 else {}
		var o: Dictionary = last[1] if last.size() == 3 else {}
		_check("api_keys at the end: Anthropic set, its last four (%s)" % [last], str(a.get("provider")) == "anthropic"
				and bool(a.get("set")) and str(a.get("about")) == "set, ends in ...qrst")
		_check("api_keys at the end: OpenAI not set", str(o.get("provider")) == "openai" and not bool(o.get("set"))
				and str(o.get("about")) == "not set")
	var everything := FileAccess.get_file_as_string(_log)
	_check("no key ever came back to the PC", not everything.contains(KEY_A) and not everything.contains(KEY_O)
			and not everything.contains(KEY_EVIL) and not everything.contains(KEY_A.left(20)))
	_check("the PC's status has no key", not JSON.stringify(svc.paired()).contains(KEY_A))
	_check("the clients file has no key", not FileAccess.get_file_as_string(OUT.path_join("clients.cfg")).contains(KEY_A))
	# Later, with its token: a key set; and a change made on the headset is told to the PC.
	_clear_log()
	var th := Thread.new()
	th.start(func() -> int: return _run_fake(["--token-file", _token_file, "--name", "FAKE-PC",
			"--api-key-op", "set:openai:" + KEY_O, "--seconds", "2.5"]))
	await _wait(func() -> bool: return CompanionKeys.has_key("openai"), 10.0)
	_check("with the token: the OpenAI key kept", CompanionKeys.get_key("openai") == KEY_O)
	CompanionKeys.clear("anthropic")
	while th.is_alive():
		await process_frame
	rc = th.wait_to_finish()
	_check("with the token: ran (rc %d)" % rc, rc == 0)
	var told2 := _got("api_keys")
	var end: Array = told2[-1].get("list", []) if not told2.is_empty() else []
	_check("a change on the headset reaches the PC (%s)" % [end], end.size() == 3 and not bool(end[0].get("set"))
			and bool(end[1].get("set")) and str(end[1].get("about")) == "set, ends in ...uvwx")
	_check("no key came back with the token either", not FileAccess.get_file_as_string(_log).contains(KEY_O))


# --- Helpers -----------------------------------------------------------------------------------------------------

func _run_fake(args: Array) -> int:
	var all := [_tool, "--host", "127.0.0.1", "--port", str(PORT), "--log", _log] + args
	return OS.execute("python3", PackedStringArray(all))


## Runs the fake PC on a thread so the service keeps its frames (OS.execute blocks).
func _fake(args: Array) -> int:
	var th := Thread.new()
	th.start(func() -> int: return _run_fake(args))
	while th.is_alive():
		await process_frame
	return th.wait_to_finish()


func _clear_log() -> void:
	if FileAccess.file_exists(_log):
		DirAccess.remove_absolute(_log)


func _logged() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line in FileAccess.get_file_as_string(_log).split("\n"):
		var v: Variant = JSON.parse_string(line) if line.strip_edges() != "" else null
		if v is Dictionary:
			out.append(v)
	return out


func _got(t: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _logged():
		if str(e.get("t", "")) == "got" and str(e["msg"].get("t", "")) == t:
			out.append(e["msg"])
	return out


func _last(t: String) -> Dictionary:
	var out := {}
	for e in _logged():
		if str(e.get("t", "")) == t:
			out = e
	return out


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)


func _wait(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())
