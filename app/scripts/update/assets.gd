extends Node

## The asset packs (docs/packaging.md, "Asset packs"; tools/asset_packs.py). features.assets (scripts/play/features.gd).
##
## The large folders that change seldom (the journeys' plants, their roads and lines) are not in the package. Each is
## a pack: one .tar.gz in a GitHub release of its own. <install>/ASSETS.json (written by tools/package.sh) lists
## them: {packs: [{name, id, url, size, sha256, paths: [folders from the install folder], files, bytes}]}. A pack
## that is in place has its id in <install>/assets-<name>.id.
##
## 1. An update (updater.gd, the stage step): stage_packs() fills <staging>/new before new.complete is written. A
##    pack whose id the running install has is linked across (cp -al: no bytes copied; a copy where links cannot
##    be made); another is downloaded. So an update that changes no pack downloads none.
## 2. A start with a pack missing (a first install, or the first start after an update made by a version that did not
##    know of packs): the packs are downloaded into the install folder on a thread, with a notice at the start and at
##    the end. Until then a room that needs them does not open (blocks()); the other rooms and every film work.
##    A failed download is tried again every RETRY seconds and at the next start; what came is kept and continued.
##
## A run from the repository (no ASSETS.json beside app/) has every file in res:// and needs nothing.

const Core := preload("res://scripts/update/update_core.gd")
const Fetch := preload("res://scripts/update/update_fetch.gd")

## State or progress changed.
signal changed

const LIST := "ASSETS.json"
const START_DELAY := 4.0
const RETRY := 600.0
const STALL_TIMEOUT := 30.0
## A room needs the packs when its document has this system (the hill roads, the motorway and the railways).
const NEEDS := "\"motorway\""

var main: Node3D
var install_dir := ""
var staging_dir := ""
var stall_timeout := STALL_TIMEOUT
## Downloads at a start on (false in tests and outside an install; fetch_now() still works).
var auto := true
## "none" (nothing to do: no list), "ready", "waiting", "downloading".
var state := "none"
## The packs of ASSETS.json that are not in place.
var missing: Array = []
var last_result := ""

var _thread: Thread
var _progress: Fetch.Progress
var _total := 0
var _next_msec := -1
var _tick := 0.0
var _last_percent := -1
var _needs := {}


func _ready() -> void:
	staging_dir = Core.default_staging_dir()
	install_dir = Core.detect_install_dir()
	auto = install_dir != "" and not main.settings.read_only
	refresh()
	if state == "waiting":
		print("Assets: %d pack(s) to download (%s)" % [missing.size(), ", ".join(missing.map(
				func(p: Dictionary) -> String: return str(p["name"])))])


## Reads the list and the markers again.
func refresh() -> void:
	missing = missing_packs(install_dir) if install_dir != "" else []
	if install_dir == "" or read_list(install_dir).is_empty():
		state = "none"
	else:
		state = "ready" if missing.is_empty() else "waiting"
	_total = 0
	for p: Dictionary in missing:
		_total += int(p["size"])


## True when every pack is in place (or this copy has none).
func in_place() -> bool:
	return state == "none" or state == "ready"


## True when the room of this entry (EnvLibrary's [id, name, path, tags]) cannot open yet.
func blocks(entry: Array) -> bool:
	return not in_place() and room_needs(str(entry[2]) if entry.size() > 2 else "")


## True for a room document with a system that reads the packs.
func room_needs(doc_path: String) -> bool:
	if not doc_path.ends_with(".env.json"):
		return false
	if not _needs.has(doc_path):
		_needs[doc_path] = FileAccess.get_file_as_string(doc_path).contains(NEEDS)
	return bool(_needs[doc_path])


## 0..100 of the download (-1 when there is none).
func percent() -> int:
	if state != "downloading" or _progress == null or _total <= 0:
		return -1
	return clampi(int(100.0 * float(_progress.received()) / float(_total)), 0, 100)


## One line for the System tab ("" when there is nothing to say), translated.
func status_text() -> String:
	match state:
		"downloading":
			return tr("Downloading the journeys' scenery: %d %%") % maxi(percent(), 0)
		"waiting":
			return tr("The journeys' scenery is not downloaded yet.")
	return ""


## What a room that cannot open says.
func blocked_text() -> String:
	if state == "downloading":
		return tr("This journey's scenery is downloading (%d %%). It opens when that is done.") % maxi(percent(), 0)
	return tr("This journey's scenery is not downloaded yet. It needs the internet.")


## Starts the download now. False when there is nothing to fetch or one is going.
func fetch_now() -> bool:
	if _thread != null or missing.is_empty() or install_dir == "":
		return false
	state = "downloading"
	_progress = Fetch.Progress.new()
	_last_percent = -1
	_thread = Thread.new()
	_thread.start(_job.bind(missing.duplicate(true), install_dir, staging_dir, stall_timeout, _progress))
	print("Assets: downloading %d pack(s), %d bytes" % [missing.size(), _total])
	_notify(tr("Downloading the journeys' scenery. The journeys open when it is done."))
	changed.emit()
	return true


func busy() -> bool:
	return _thread != null


func _process(delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		_finish()
	if auto and _thread == null and state == "waiting":
		var now := Time.get_ticks_msec()
		if _next_msec < 0:
			_next_msec = now + int(START_DELAY * 1000.0)
		elif now >= _next_msec:
			_next_msec = now + int(RETRY * 1000.0)
			fetch_now()
	_tick += delta
	if _tick < 0.5:
		return
	_tick = 0.0
	var p := percent()
	if p != _last_percent:
		_last_percent = p
		changed.emit()


func _finish() -> void:
	var r: Variant = _thread.wait_to_finish()
	_thread = null
	_progress = null
	var d: Dictionary = r if r is Dictionary else {"error": "the job returned nothing"}
	refresh()
	if d.has("error"):
		last_result = "Assets: the download failed: %s (tried again later)" % d["error"]
	else:
		last_result = "Assets: every pack is in place"
		_notify(tr("The journeys' scenery is downloaded. Every journey is ready."))
	print(last_result)
	changed.emit()


func _notify(text: String) -> void:
	var layer: Node = main.get("ui")
	if layer != null and layer.has_method("notify"):
		layer.notify(text)


func _exit_tree() -> void:
	if _thread != null:
		if _progress != null:
			_progress.cancel()
		_thread.wait_to_finish()
		_thread = null


# --- The parts without a node (the thread's, the updater's and the tests') ------------------------------------------

## The packs of <root>/ASSETS.json, checked: [] when there is no list or it is not ours.
static func read_list(root: String) -> Array:
	var json := JSON.new()
	var parsed: Variant = json.data if json.parse(Core.read_text(root.path_join(LIST))) == OK else null
	if not parsed is Dictionary or not parsed.get("packs") is Array:
		return []
	var out := []
	var hex := RegEx.create_from_string("^[0-9a-f]{64}$")
	var word := RegEx.create_from_string("^[a-z0-9_]{1,32}$")
	for p: Variant in parsed["packs"]:
		if not p is Dictionary or not p.get("paths") is Array:
			return []
		var url := str(p.get("url", ""))
		var paths := []
		for path: Variant in p["paths"]:
			var s := str(path)
			# Folders under app/ only, and no way out of the install folder.
			if not s.begins_with("app/") or s.contains("..") or s.contains("//") or s.ends_with("/") or s.contains("'"):
				return []
			paths.append(s)
		if word.search(str(p.get("name", ""))) == null or word.search(str(p.get("id", ""))) == null \
				or hex.search(str(p.get("sha256", ""))) == null or int(p.get("size", 0)) <= 0 or paths.is_empty() \
				or not (url.begins_with("https://") or url.begins_with("http://")):
			return []
		out.append({"name": str(p["name"]), "id": str(p["id"]), "url": url, "size": int(p["size"]),
				"sha256": str(p["sha256"]), "paths": paths})
	return out


static func marker(root: String, pack_name: String) -> String:
	return root.path_join("assets-%s.id" % pack_name)


static func has_pack(root: String, pack: Dictionary) -> bool:
	return Core.read_text(marker(root, str(pack["name"]))).strip_edges() == str(pack["id"])


## The packs of <root>/ASSETS.json that are not in place there.
static func missing_packs(root: String) -> Array:
	return read_list(root).filter(func(p: Dictionary) -> bool: return not has_pack(root, p))


## The pack's folders from one install folder into another, as hard links (a copy where links cannot be made), then
## the marker. False when `from` does not have this pack or a folder did not come across.
static func carry_over(pack: Dictionary, from: String, to: String) -> bool:
	if from == "" or not has_pack(from, pack):
		return false
	for path: String in pack["paths"]:
		var src := from.path_join(path)
		var dst := to.path_join(path)
		if not DirAccess.dir_exists_absolute(src):
			return false
		Core.remove_tree(dst)
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		var out := []
		if OS.execute("cp", ["-al", "--", src, dst], out, true) != 0:
			Core.remove_tree(dst)
			if OS.execute("cp", ["-a", "--", src, dst], out, true) != 0:
				Core.remove_tree(dst)
				return false
	return Core.write_text(marker(to, str(pack["name"])), str(pack["id"]) + "\n")


## Downloads one pack (continued from <staging>/assets-<name>.part after a break), checks its size and SHA-256,
## unpacks it into `root` and writes the marker. {ok} or {error}. `base` is added to what `progress` counts.
static func install_pack(pack: Dictionary, root: String, staging: String, stall: float, progress: Fetch.Progress,
		base := 0) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(staging)
	var part := staging.path_join("assets-%s.part" % str(pack["name"]))
	var meta_path := part + ".id"
	if Core.read_text(meta_path).strip_edges() != str(pack["sha256"]):
		# A .part of another pack starts again.
		DirAccess.remove_absolute(part)
		Core.write_text(meta_path, str(pack["sha256"]) + "\n")
	var size := int(pack["size"])
	var have := _file_size(part)
	if have > size:
		DirAccess.remove_absolute(part)
		have = 0
	if have < size:
		var counted := _Offset.new(progress, base)
		var r := Fetch.fetch(str(pack["url"]), {"file": part, "offset": have, "stall_msec": int(stall * 1000.0)}, counted)
		if not r["ok"] and int(r["code"]) != 416:
			return {"error": "%s: %s" % [pack["name"], r["error"]]}
	if _file_size(part) != size:
		var got := _file_size(part)
		DirAccess.remove_absolute(part)
		return {"error": "%s is %d bytes, not %d" % [pack["name"], got, size]}
	if FileAccess.get_sha256(part) != str(pack["sha256"]):
		DirAccess.remove_absolute(part)
		DirAccess.remove_absolute(meta_path)
		return {"error": "%s: the SHA-256 is wrong; deleted" % pack["name"]}
	if progress != null:
		progress.set_bytes(base + size, -1)
	for path: String in pack["paths"]:
		Core.remove_tree(root.path_join(path))
	var out := []
	var code := OS.execute("tar", ["-xzf", part, "-C", root, "--no-same-owner"], out, true)
	if code != 0:
		return {"error": "tar could not unpack %s (%d): %s" % [pack["name"], code, "".join(out).strip_edges().left(200)]}
	for path: String in pack["paths"]:
		if not DirAccess.dir_exists_absolute(root.path_join(path)):
			return {"error": "%s has no %s" % [pack["name"], path]}
	if not Core.write_text(marker(root, str(pack["name"])), str(pack["id"]) + "\n"):
		return {"error": "can't write the marker of %s" % pack["name"]}
	DirAccess.remove_absolute(part)
	DirAccess.remove_absolute(meta_path)
	return {"ok": true}


## The updater's stage step: every pack of <new_dir>/ASSETS.json in place there, from `install` where it has the
## same pack, else from the network. {ok, linked, fetched} or {error}.
static func stage_packs(new_dir: String, install: String, staging: String, stall: float,
		progress: Fetch.Progress) -> Dictionary:
	var linked := 0
	var fetched := 0
	for pack: Dictionary in read_list(new_dir):
		if has_pack(new_dir, pack):
			continue
		if carry_over(pack, install, new_dir):
			linked += 1
			continue
		var r := install_pack(pack, new_dir, staging, stall, progress)
		if r.has("error"):
			return r
		fetched += 1
	return {"ok": true, "linked": linked, "fetched": fetched}


static func _job(packs: Array, root: String, staging: String, stall: float, progress: Fetch.Progress) -> Dictionary:
	var base := 0
	for pack: Dictionary in packs:
		var r := install_pack(pack, root, staging, stall, progress, base)
		if r.has("error"):
			return r
		base += int(pack["size"])
	return {"ok": true}


static func _file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else 0


## A Progress that adds the packs before this one to the bytes it reports.
class _Offset extends Fetch.Progress:
	var _to: Fetch.Progress
	var _base := 0

	func _init(to: Fetch.Progress, base: int) -> void:
		_to = to
		_base = base

	func set_bytes(received: int, total: int) -> void:
		if _to != null:
			_to.set_bytes(_base + received, total)

	func cancelled() -> bool:
		return _to != null and _to.cancelled()
