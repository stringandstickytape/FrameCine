extends RefCounted

## The companion's memory (design section 11A; docs/companion-memory.md): three levels of plain files, read at the
## start of a programme and written by the app, never by the model directly.
##
## Files, under the root (default user://companion/memory, injectable for tests):
##   viewer.md                    the viewer: how they like the companion to behave, what they asked it to remember
##   shows/<show-key>.md          one show: a free-text sheet (heading, cast, tone) above the notes, then the notes
##   episodes/<episode-key>.json  one file: times watched, last position, viewings (remarks shown, questions, lookups)
## Beside a .md file: up to MAX_BACKUPS dated backups "<name>.md.<YYYYMMDD-HHMMSS>.bak" (written by tidying), and
## files set aside as "<name>.broken" when they could not be read.
##
## The .md format: one note a line, "- [m017] text". Ids are "m" + a number (three digits at least) unique within the
## file and never reused after a removal: the next free number is kept in a last line "<!-- next id: m018 -->". Any
## line that starts with "- " is a note; a note with no id (added by hand) is given the next free one when the file is
## next read, and the file is rewritten; a repeated id is renumbered the same way. Every other line (a heading, a blank
## line, the show sheet's prose or "* " bullets above the notes) is kept as it is. A byte-order mark and Windows line
## endings are accepted; a rewritten file has neither.
##
## Writes are atomic (a ".tmp" file, then a rename), files and folders are made owner-only where the platform has
## Unix permissions, and a file that is not valid UTF-8 (or JSON, for a record) is renamed to ".broken", reported in
## `problems` and by file_set_aside, and the rest of the memory carries on as if it were not there.
##
## The session logs (default user://companion/sessions, one JSON file per session, written by the core's session; the
## fields read here are listed in companion_wrapup.gd) belong to this memory for deletion: delete_everything() removes
## the memory folder and the session logs, backups and broken files included. It does NOT remove the usage ledger
## (token counts and cost, no viewer text): that is the ledger's, and the settings clear it separately.
##
## Public surface:
##   new(root_dir := DEFAULT_ROOT, sessions := DEFAULT_SESSIONS, scripts := "" (beside root))
##   set_show(key, title := "")             the current show for apply() without a show key
##   apply(op, show_key := "") -> {ok, error, file, id, text}
##       op = {op: "add"|"replace"|"remove", file: "viewer"|"show", id?, text?} (extra keys such as type ignored)
##   prompt_parts(show_key, episode_key, series := -1, episode := -1) -> {viewer_memory, show_memory, episode_digest}
##   record_viewing(log) -> Dictionary      the episode record after adding the log's viewing ({} if it has no key)
##   load_episode(key) / find_episode(show_key, series, episode) -> Dictionary ({} when none)
##   list_files() -> [{kind, key, title, notes: [{id, text}], ...}]; delete_note(kind, key, id); delete_file(kind,
##       key); delete_everything()
##   load_doc(kind, key) / save_doc(kind, key, doc) / backup(kind, key) / backups(kind, key) / word_count(kind, key)
##   read_json(path) / write_json(path, data)   atomic, set aside when broken (the wrap-up uses them on logs)
##   static: show_key(title), episode_key(path), weak_key(path), is_weak_key(key), safe_key(key), parse_md(text),
##       scan_md(text), render_md(doc, marker := true), note_count(doc), notes_of(doc), normal_id(id), digest(rec),
##       seconds(v), clock(seconds)

## The prepared scripts (docs/companion-prepare.md) count as memory for seeing and deleting: list_files() lists them
## (kind "script", no text, sidecar: true when a copy sits beside its video), delete_file("script", key) removes one,
## delete_everything() removes their folder (scripts_dir: "scripts" beside the memory root unless given); both remove
## the scripts' sidecars beside the videos too (companion_script_store.gd).

signal file_set_aside(path: String, broken_path: String)

const ScriptStore := preload("res://scripts/companion/companion_script_store.gd")

const DEFAULT_ROOT := "user://companion/memory"
const DEFAULT_SESSIONS := "user://companion/sessions"
## The files the model can write to.
const FILES: Array[String] = ["viewer", "show"]
## A note's longest text, in characters (about fifty words with room to spare).
const MAX_NOTE_CHARS := 400
## Notes a file may hold; an add beyond this is refused (tidying keeps files far below it).
const MAX_NOTES := 50
## Viewings kept in an episode record (the oldest go first); the digest uses the last two.
const MAX_VIEWINGS := 20
const DIGEST_VIEWINGS := 2
const MAX_BACKUPS := 3
## The episode key hashes this much of the start and of the end of a file.
const KEY_SPAN := 4 * 1024 * 1024
const READ_CHUNK := 1024 * 1024
const OWNER_RW := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER
const OWNER_RWX := OWNER_RW | FileAccess.UNIX_EXECUTE_OWNER
const WINDOWS_RESERVED: Array[String] = ["con", "prn", "aux", "nul", "com1", "com2", "com3", "com4", "com5",
	"com6", "com7", "com8", "com9", "lpt1", "lpt2", "lpt3", "lpt4", "lpt5", "lpt6", "lpt7", "lpt8", "lpt9"]

static var _note_id_re := RegEx.create_from_string("^\\s*-\\s+\\[m(\\d{1,6})\\]\\s*(\\S.*)$")
static var _note_re := RegEx.create_from_string("^\\s*-\\s+(\\S.*)$")
static var _marker_re := RegEx.create_from_string("^\\s*<!--\\s*next id:\\s*m(\\d{1,6})\\s*-->\\s*$")
static var _id_re := RegEx.create_from_string("^m(\\d{1,6})$")
static var _trailing_article_re := RegEx.create_from_string(",\\s*(the|a|an)$")

var root: String
var sessions_dir: String
## The prepared scripts (companion_script_store.gd): beside the memory folder ("scripts" next to "memory").
var scripts_dir: String
## The current show's key and title (set_show).
var show := ""
## Problems met reading or writing files (a file set aside, a failed write), newest last.
var problems: Array[String] = []
## Refused operations, "reason: op", newest last.
var refusals: Array[String] = []
## Show titles seen (set_show, remember_title), for the heading of a new show file.
var _titles := {}


func _init(root_dir := DEFAULT_ROOT, sessions := DEFAULT_SESSIONS, scripts := "") -> void:
	root = root_dir.trim_suffix("/")
	sessions_dir = sessions.trim_suffix("/")
	scripts_dir = scripts.trim_suffix("/") if scripts != "" else root.get_base_dir().path_join("scripts")


## The show a programme belongs to: apply() without a show key writes to it.
func set_show(key: String, title := "") -> void:
	show = key
	remember_title(key, title)


## A title for the heading of a show file made later (the wrap-up's show may not be the current one).
func remember_title(key: String, title: String) -> void:
	if key != "" and title.strip_edges() != "":
		_titles[key] = title.strip_edges()


# --- Paths -----------------------------------------------------------------------------------------------------------

## The file of a level: kind "viewer" (no key), "show" or "episode". "" for an unknown kind or an unsafe key.
func path_for(kind: String, key := "") -> String:
	match kind:
		"viewer":
			return root.path_join("viewer.md")
		"show":
			return root.path_join("shows").path_join(key + ".md") if safe_key(key) else ""
		"episode":
			return root.path_join("episodes").path_join(key + ".json") if safe_key(key) else ""
	return ""


## Whether a key can be a file name on Linux and Windows (and cannot climb out of its folder).
static func safe_key(key: String) -> bool:
	if key == "" or key == "." or key == ".." or key.length() > 120 or key.ends_with(".") or key.ends_with(" "):
		return false
	for c: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		if key.contains(c):
			return false
	for i in key.length():
		if key.unicode_at(i) < 32:
			return false
	return true


# --- Show and episode keys -------------------------------------------------------------------------------------------

## The normalised series title: lower case; a leading "the", "a" or "an" dropped (and a trailing ", The"); apostrophes
## dropped ("Bob's" is "bobs"); "&" is "and"; every run of other punctuation, spaces and symbols one "-". Letters and
## digits outside ASCII (accented Latin, Cyrillic, Greek, CJK, ...) are kept as they are, lower-cased where the script
## has case: both file systems take them. Emoji, symbols and punctuation in any script count as separators. At most 80
## characters. A title with nothing left is "show-" + a hash of it; Windows device names get "-show" added.
static func show_key(title: String) -> String:
	var t := title.strip_edges().to_lower()
	var m := _trailing_article_re.search(t)
	if m != null:
		t = t.substr(0, m.get_start()).strip_edges()
	t = t.replace("&", " and ")
	var out := ""
	for i in t.length():
		var c := t.unicode_at(i)
		if c == 0x27 or c == 0x2019 or c == 0x2018 or c == 0x60 or c == 0xB4:
			continue
		if _word_char(c):
			out += char(c)
		elif out != "" and not out.ends_with("-"):
			out += "-"
	out = out.trim_suffix("-")
	for a: String in ["the-", "a-", "an-"]:
		if out.begins_with(a) and out.length() > a.length():
			out = out.substr(a.length())
			break
	if out.length() > 80:
		out = out.substr(0, 80).trim_suffix("-")
	if out == "":
		return "untitled" if title.strip_edges() == "" else "show-" + title.strip_edges().sha256_text().substr(0, 12)
	if WINDOWS_RESERVED.has(out):
		out += "-show"
	return out


static func _word_char(c: int) -> bool:
	if (c >= 0x61 and c <= 0x7A) or (c >= 0x30 and c <= 0x39):
		return true
	if c < 0xC0 or c == 0xD7 or c == 0xF7:
		return false
	# General punctuation, symbols, arrows, dingbats; CJK punctuation; variation selectors and small forms;
	# fullwidth punctuation; private use; emoji and everything above the multilingual plane's symbols.
	var ranges := [[0x2000, 0x2BFF], [0x2E00, 0x2E7F], [0x3000, 0x303F], [0xE000, 0xF8FF], [0xFE00, 0xFE6F],
		[0xFF00, 0xFF0F], [0xFF1A, 0xFF20], [0xFF3B, 0xFF40], [0xFF5B, 0xFF65], [0xFFF0, 0xFFFF], [0x1F000, 0x10FFFF]]
	for r: Array in ranges:
		if c >= r[0] and c <= r[1]:
			return false
	return true


## The key of a video file: "e<size in hex>-<32 hex digits>", the file's size plus a SHA-256 of its first and last
## KEY_SPAN bytes (the whole file when it is under twice that), read in READ_CHUNK pieces. The same content under
## another name or folder has the same key. Blocking: call it off the main thread. About 8 MB is read whatever the
## size (see docs/companion-memory.md for a timing). A path that is not a local file (a URL, smb://, a file that
## cannot be opened) gets weak_key(path) instead.
static func episode_key(path: String) -> String:
	var p := path
	if p.begins_with("file://"):
		p = p.substr(7).uri_decode()
	if p == "" or (p.contains("://") and not p.begins_with("res://") and not p.begins_with("user://")):
		return weak_key(path)
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return weak_key(path)
	var size := f.get_length()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(str(size).to_utf8_buffer())
	var ok := true
	if size <= 2 * KEY_SPAN:
		ok = _hash_range(f, ctx, 0, size)
	else:
		ok = _hash_range(f, ctx, 0, KEY_SPAN) and _hash_range(f, ctx, size - KEY_SPAN, KEY_SPAN)
	f.close()
	if not ok:
		return weak_key(path)
	return "e%x-%s" % [size, ctx.finish().hex_encode().substr(0, 32)]


static func _hash_range(f: FileAccess, ctx: HashingContext, from: int, count: int) -> bool:
	f.seek(from)
	var left := count
	while left > 0:
		var buf := f.get_buffer(mini(READ_CHUNK, left))
		if buf.is_empty():
			return false
		ctx.update(buf)
		left -= buf.size()
	return true


## A key from the path alone, for what cannot be read here: "w" + 32 hex digits. It changes when the file is renamed.
static func weak_key(path: String) -> String:
	return "w" + path.sha256_text().substr(0, 32)


static func is_weak_key(key: String) -> bool:
	return key.begins_with("w")


# --- The .md format --------------------------------------------------------------------------------------------------

## Parses a .md memory file. -> {lines: [{id, text} for a note | {raw} for anything else], next: int, changed: bool}
## (changed: ids were given or renumbered, so the file wants rewriting).
static func parse_md(text: String) -> Dictionary:
	var t := text.trim_prefix("﻿").replace("\r\n", "\n").replace("\r", "\n")
	var src := t.split("\n")
	if src.size() > 0 and src[src.size() - 1] == "":
		src.remove_at(src.size() - 1)
	var lines: Array = []
	var used := {}
	var unnumbered: Array[int] = []
	var next := 1
	var changed := false
	for line in src:
		var m := _marker_re.search(line)
		if m != null:
			next = maxi(next, int(m.get_string(1)))
			continue
		m = _note_id_re.search(line)
		if m != null:
			var n := int(m.get_string(1))
			var body := m.get_string(2).strip_edges()
			if n <= 0 or used.has(n):
				unnumbered.append(lines.size())
				lines.append({"id": "", "text": body})
			else:
				used[n] = true
				var id := "m%03d" % n
				if id != "m" + m.get_string(1):
					changed = true
				lines.append({"id": id, "text": body})
			continue
		m = _note_re.search(line)
		if m != null:
			unnumbered.append(lines.size())
			lines.append({"id": "", "text": m.get_string(1).strip_edges()})
			continue
		lines.append({"raw": line})
	for n: int in used:
		next = maxi(next, n + 1)
	for i in unnumbered:
		lines[i]["id"] = "m%03d" % next
		next += 1
		changed = true
	return {"lines": lines, "next": next, "changed": changed}


## The note ids written in a text, as written (normalised, repeats kept, in order), and how many note lines have none.
## For checking a rewrite before parse_md numbers it. -> {ids: Array[String], unnumbered: int}
static func scan_md(text: String) -> Dictionary:
	var ids: Array[String] = []
	var unnumbered := 0
	for line in text.replace("\r\n", "\n").split("\n"):
		var m := _note_id_re.search(line)
		if m != null:
			ids.append("m%03d" % int(m.get_string(1)))
		elif _note_re.search(line) != null:
			unnumbered += 1
	return {"ids": ids, "unnumbered": unnumbered}


## The file's text. Without the marker: what goes into a prompt.
static func render_md(doc: Dictionary, marker := true) -> String:
	var out := PackedStringArray()
	for e: Dictionary in doc["lines"]:
		out.append(str(e["raw"]) if e.has("raw") else "- [%s] %s" % [e["id"], e["text"]])
	if marker:
		out.append("<!-- next id: m%03d -->" % int(doc["next"]))
	return "\n".join(out) + "\n" if not out.is_empty() else ""


static func note_count(doc: Dictionary) -> int:
	var n := 0
	for e: Dictionary in doc["lines"]:
		if not e.has("raw"):
			n += 1
	return n


static func notes_of(doc: Dictionary) -> Array:
	var out := []
	for e: Dictionary in doc["lines"]:
		if not e.has("raw"):
			out.append({"id": e["id"], "text": e["text"]})
	return out


static func _index_of(doc: Dictionary, id: String) -> int:
	var lines: Array = doc["lines"]
	for i in lines.size():
		if not lines[i].has("raw") and lines[i]["id"] == id:
			return i
	return -1


## "m17", "m017" -> "m017"; "" when it is not an id.
static func normal_id(id: String) -> String:
	var m := _id_re.search(id.strip_edges())
	return "m%03d" % int(m.get_string(1)) if m != null else ""


## A viewer or show file, read (and rewritten when ids were given). A missing or set-aside file gives an empty doc.
## -> {lines, next, exists: bool}
func load_doc(kind: String, key := "") -> Dictionary:
	var path := path_for(kind, key)
	var empty := {"lines": [], "next": 1, "exists": false}
	if path == "" or kind == "episode" or not FileAccess.file_exists(path):
		return empty
	var text: Variant = _read_text(path)
	if text == null:
		return empty
	var doc := parse_md(text)
	doc["exists"] = true
	if doc["changed"]:
		save_doc(kind, key, doc)
	return doc


func save_doc(kind: String, key: String, doc: Dictionary) -> bool:
	var path := path_for(kind, key)
	if path == "" or kind == "episode":
		return false
	return _write_atomic(path, render_md(doc).to_utf8_buffer())


## The words in a file (its notes and its other text), for the tidy cap.
func word_count(kind: String, key := "") -> int:
	var text := render_md(load_doc(kind, key), false)
	var n := 0
	for w in text.split(" ", false):
		for part in w.split("\n", false):
			if part.strip_edges() != "":
				n += 1
	return n


# --- Operations ------------------------------------------------------------------------------------------------------

## Applies one memory operation (the model's `memory` line, already gated by the session) to the viewer file or to the
## show file of show_key (else of the current show). Refused, with a reason, logged and with nothing changed, when:
## the op is unknown; the file is unknown; there is no show for "show"; the id is not one of the file's notes (replace,
## remove); the text is missing or empty or over MAX_NOTE_CHARS (add, replace); the file already has MAX_NOTES (add).
## Line breaks and tabs in the text become spaces. -> {ok, error, file, id, text} (the new or changed note's id and
## text, or the removed note's, for the session's memory_saved confirmation).
func apply(op: Dictionary, show_key := "") -> Dictionary:
	var file := str(op.get("file", ""))
	var res := {"ok": false, "error": "", "file": file, "id": str(op.get("id", "")), "text": ""}
	var what := str(op.get("op", ""))
	if not ["add", "replace", "remove"].has(what):
		return _refuse(res, op, "unknown operation")
	if not FILES.has(file):
		return _refuse(res, op, "unknown file")
	var key := ""
	if file == "show":
		key = show_key if show_key != "" else show
		if not safe_key(key):
			return _refuse(res, op, "no show to write to")
	var text := ""
	if what != "remove":
		var v: Variant = op.get("text")
		if not (v is String):
			return _refuse(res, op, "no text")
		text = (v as String).replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
		if text == "":
			return _refuse(res, op, "empty text")
		if text.length() > MAX_NOTE_CHARS:
			return _refuse(res, op, "text longer than %d characters" % MAX_NOTE_CHARS)
	var doc := load_doc(file, key)
	var id := ""
	if what == "add":
		if note_count(doc) >= MAX_NOTES:
			return _refuse(res, op, "file already has %d notes" % MAX_NOTES)
		id = "m%03d" % int(doc["next"])
		doc["next"] = int(doc["next"]) + 1
		if not doc["exists"] and file == "show" and _titles.has(key):
			doc["lines"].append({"raw": "# " + str(_titles[key])})
			doc["lines"].append({"raw": ""})
		doc["lines"].append({"id": id, "text": text})
	else:
		id = normal_id(str(op.get("id", "")))
		var i := _index_of(doc, id) if id != "" else -1
		if i < 0:
			return _refuse(res, op, "unknown id")
		if what == "replace":
			doc["lines"][i]["text"] = text
		else:
			text = doc["lines"][i]["text"]
			doc["lines"].remove_at(i)
	if not save_doc(file, key, doc):
		return _refuse(res, op, "could not write the file")
	res["ok"] = true
	res["id"] = id
	res["text"] = text
	return res


func _refuse(res: Dictionary, op: Dictionary, why: String) -> Dictionary:
	res["error"] = why
	refusals.append("%s: %s" % [why, JSON.stringify(op)])
	print("Companion memory: refused (%s): %s" % [why, JSON.stringify(op).left(200)])
	return res


# --- Episode records -------------------------------------------------------------------------------------------------

## An episode record, {} when there is none (or it was set aside).
func load_episode(key: String) -> Dictionary:
	var path := path_for("episode", key)
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var v: Variant = read_json(path)
	return v if v is Dictionary else {}


func save_episode(key: String, rec: Dictionary) -> bool:
	var path := path_for("episode", key)
	return path != "" and write_json(path, rec)


## The record of another file of the same episode (a re-encode): same show key, series and episode number; the most
## recently updated one if several. Needs a show key and an episode number (>= 0; series may be -1). A film, or an
## episode whose number is not known, is never matched this way: it would pick up the wrong history. {} when none.
func find_episode(show_key: String, series: int, episode: int, except_key := "") -> Dictionary:
	if show_key == "" or episode < 0:
		return {}
	var best := {}
	var dir := root.path_join("episodes")
	if not DirAccess.dir_exists_absolute(dir):
		return {}
	for name in DirAccess.get_files_at(dir):
		if not name.ends_with(".json") or name.get_basename() == except_key:
			continue
		var rec := load_episode(name.get_basename())
		if rec.is_empty() or str(rec.get("show_key", "")) != show_key:
			continue
		if int(rec.get("series", -1)) != series or int(rec.get("episode", -1)) != episode:
			continue
		if best.is_empty() or float(rec.get("updated", 0)) > float(best.get("updated", 0)):
			best = rec
	return best


## Adds a session log's viewing to its episode record (log fields: companion_wrapup.gd). A log already recorded (its
## id among the viewings) changes nothing, so a catch-up after a crash cannot count it twice. A first record for a key
## takes the history of a re-encode of the same episode (find_episode). -> the record, {} with no episode key.
func record_viewing(log: Dictionary) -> Dictionary:
	var key := str(log.get("episode_key", ""))
	if not safe_key(key):
		return {}
	var session := str(log.get("id", ""))
	var rec := load_episode(key)
	var show_key := str(log.get("show_key", ""))
	var series := int(log.get("series", -1))
	var episode := int(log.get("episode", -1))
	if rec.is_empty():
		rec = {"version": 1, "key": key, "times_watched": 0, "last_position": 0.0, "viewings": []}
		var other := find_episode(show_key, series, episode, key)
		if not other.is_empty():
			rec["times_watched"] = int(other.get("times_watched", 0))
			rec["viewings"] = (other.get("viewings", []) as Array).duplicate(true)
			rec["picked_up_from"] = str(other.get("key", ""))
	var viewings: Array = rec.get("viewings", [])
	for v: Variant in viewings:
		if v is Dictionary and session != "" and str(v.get("session", "")) == session:
			return rec
	rec["key"] = key
	rec["weak"] = is_weak_key(key)
	rec["show_key"] = show_key
	rec["show_title"] = str(log.get("show_title", ""))
	rec["series"] = series
	rec["episode"] = episode
	if str(log.get("title", "")) != "":
		rec["title"] = str(log.get("title", ""))
	var started := float(log.get("started", 0.0))
	var v := {"session": session, "date": Time.get_date_string_from_unix_time(int(started)) if started > 0.0 else "",
		"position": seconds(log.get("position", 0.0)), "remarks": [], "questions": [], "lookups": []}
	for e: Variant in log.get("events", []):
		if not (e is Dictionary):
			continue
		var at := seconds(e.get("at", 0.0))
		match str(e.get("type", "")):
			"remark":
				if e.get("shown", true) != false:
					v["remarks"].append({"id": str(e.get("id", "")), "at": at, "text": str(e.get("text", ""))})
			"viewer":
				v["questions"].append({"at": at, "text": str(e.get("text", ""))})
			"lookup_answer":
				v["lookups"].append({"at": at, "question": str(e.get("question", "")),
					"answer": str(e.get("answer", e.get("text", "")))})
	viewings.append(v)
	while viewings.size() > MAX_VIEWINGS:
		viewings.remove_at(0)
	rec["viewings"] = viewings
	rec["times_watched"] = int(rec.get("times_watched", 0)) + 1
	rec["last_position"] = v["position"]
	rec["updated"] = Time.get_unix_time_from_system()
	save_episode(key, rec)
	return rec


# --- The prompt ------------------------------------------------------------------------------------------------------

## The memory for the system prompt's placeholders, as plain text: the viewer file and the show file as they are
## (notes with their ids, so the model can replace and remove them), and a digest of the episode record (the record of
## a re-encode when this key has none: find_episode). Never "": an empty level says so in a short line.
func prompt_parts(show_key: String, episode_key: String, series := -1, episode := -1) -> Dictionary:
	var viewer := render_md(load_doc("viewer"), false).strip_edges()
	var shown := render_md(load_doc("show", show_key), false).strip_edges() if safe_key(show_key) else ""
	var rec := load_episode(episode_key) if safe_key(episode_key) else {}
	if rec.is_empty():
		rec = find_episode(show_key, series, episode, episode_key)
	return {"viewer_memory": viewer if viewer != "" else "(No notes about the viewer yet.)",
		"show_memory": shown if shown != "" else "(No notes about this show yet.)",
		"episode_digest": digest(rec)}


## The digest of an episode record: how often it was watched, and for the last DIGEST_VIEWINGS viewings how far the
## viewer got and every remark shown (so none is repeated).
static func digest(rec: Dictionary) -> String:
	var viewings: Array = rec.get("viewings", [])
	if viewings.is_empty():
		return "(No earlier viewings: this is the first time this file has been watched with the companion.)"
	var times := int(rec.get("times_watched", viewings.size()))
	var out := PackedStringArray()
	out.append("Watched with the companion %d time%s before." % [times, "" if times == 1 else "s"])
	var recent := viewings.slice(maxi(0, viewings.size() - DIGEST_VIEWINGS))
	out.append("The last %s (oldest first). Do not repeat these remarks." % (
		"viewing" if recent.size() == 1 else "%d viewings" % recent.size()))
	for v: Variant in recent:
		if not (v is Dictionary):
			continue
		out.append("")
		var date := str(v.get("date", ""))
		out.append("Viewing%s: watched to %s." % [" on " + date if date != "" else "",
			clock(float(v.get("position", 0.0)))])
		var remarks: Array = v.get("remarks", [])
		if remarks.is_empty():
			out.append("(No remarks shown.)")
		for r: Variant in remarks:
			if r is Dictionary:
				out.append("- [%s] %s" % [clock(float(r.get("at", 0.0))), str(r.get("text", ""))])
	return "\n".join(out)


## Film time from seconds (int or float) or "HH:MM:SS(.s)" / "MM:SS"; 0 when it is neither.
static func seconds(v: Variant) -> float:
	if v is float or v is int:
		return float(v)
	if v is String:
		var parts := (v as String).strip_edges().split(":")
		var total := 0.0
		for p in parts:
			if not p.is_valid_float():
				return 0.0
			total = total * 60.0 + float(p)
		return total
	return 0.0


## "HH:MM:SS".
static func clock(s: float) -> String:
	var t := int(maxf(s, 0.0))
	return "%02d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]


# --- Seeing and deleting (section 14) --------------------------------------------------------------------------------

## Everything kept, for the settings: the viewer file, each show file, each episode record and each file set aside.
## -> [{kind: "viewer"|"show"|"episode"|"broken", key, title, notes: [{id, text}]}]; an episode also has
## {viewings: int}; a broken file's key is its path under the root.
func list_files() -> Array:
	var out := []
	if FileAccess.file_exists(path_for("viewer")):
		var doc := load_doc("viewer")
		out.append({"kind": "viewer", "key": "", "title": tr("About you"), "notes": notes_of(doc)})
	for name in _names(root.path_join("shows"), ".md"):
		var key := name.get_basename()
		var doc := load_doc("show", key)
		var title := key
		for e: Dictionary in doc["lines"]:
			if e.has("raw") and str(e["raw"]).begins_with("# "):
				title = str(e["raw"]).substr(2).strip_edges()
				break
		out.append({"kind": "show", "key": key, "title": title, "notes": notes_of(doc)})
	for name in _names(root.path_join("episodes"), ".json"):
		var rec := load_episode(name.get_basename())
		if rec.is_empty():
			continue
		var title := str(rec.get("title", rec.get("show_title", rec.get("show_key", name.get_basename()))))
		if int(rec.get("episode", -1)) >= 0:
			title += " S%dE%d" % [int(rec.get("series", 0)), int(rec.get("episode", 0))]
		out.append({"kind": "episode", "key": name.get_basename(), "title": title, "notes": [],
			"viewings": (rec.get("viewings", []) as Array).size()})
	for sub: String in ["", "shows", "episodes"]:
		for name in _names(root.path_join(sub) if sub != "" else root, ".broken"):
			out.append({"kind": "broken", "key": sub.path_join(name) if sub != "" else name, "title": name,
				"notes": []})
	for s: Dictionary in ScriptStore.new(scripts_dir).list():
		out.append({"kind": "script", "key": s["key"], "title": tr("Prepared script: %s") % s["title"], "notes": [],
			"lines": s["lines"], "sidecar": bool(s.get("sidecar", false))})
	return out


## Removes one note from the viewer file or a show file. false when there is no such note.
func delete_note(kind: String, key: String, id: String) -> bool:
	if not FILES.has(kind):
		return false
	return apply({"op": "remove", "file": kind, "id": id}, key)["ok"]


## Removes a whole file with its backups: kind "viewer", "show", "episode", or "broken" (key from list_files).
func delete_file(kind: String, key := "") -> bool:
	if kind == "script":
		return ScriptStore.new(scripts_dir).delete(key)
	if kind == "broken":
		if key == "" or key.contains("..") or key.contains("\\") or key.begins_with("/") \
				or not key.ends_with(".broken"):
			return false
		return DirAccess.remove_absolute(root.path_join(key)) == OK
	var path := path_for(kind, key)
	if path == "" or not FileAccess.file_exists(path):
		return false
	for b in backups(kind, key):
		DirAccess.remove_absolute(b)
	return DirAccess.remove_absolute(path) == OK


## Removes all the memory (notes, episode records, backups, broken files) and every session log. Not the usage
## ledger. true when nothing is left.
func delete_everything() -> bool:
	var ok := _remove_tree(root)
	# The scripts' sidecars beside the videos go with them (companion_script_store.gd delete_all()).
	ok = ScriptStore.new(scripts_dir).delete_all() and ok
	ok = _remove_tree(scripts_dir) and ok
	return _remove_tree(sessions_dir) and ok


# --- Backups (tidying) -----------------------------------------------------------------------------------------------

## Copies a .md file to "<file>.<YYYYMMDD-HHMMSS>.bak" beside it and keeps the newest MAX_BACKUPS. "" or the path.
func backup(kind: String, key := "") -> String:
	var path := path_for(kind, key)
	if path == "" or not FileAccess.file_exists(path):
		return ""
	var stamp := Time.get_datetime_string_from_system(false, true).replace("-", "").replace(":", "").replace(" ", "-")
	var dest := "%s.%s.bak" % [path, stamp]
	var n := 2
	while FileAccess.file_exists(dest):
		dest = "%s.%s-%d.bak" % [path, stamp, n]
		n += 1
	if not _write_atomic(dest, FileAccess.get_file_as_bytes(path)):
		return ""
	var all := backups(kind, key)
	while all.size() > MAX_BACKUPS:
		DirAccess.remove_absolute(all[0])
		all.remove_at(0)
	return dest


## A file's backups, oldest first.
func backups(kind: String, key := "") -> Array[String]:
	var path := path_for(kind, key)
	var out: Array[String] = []
	if path == "" or not DirAccess.dir_exists_absolute(path.get_base_dir()):
		return out
	var prefix := path.get_file() + "."
	var names := Array(DirAccess.get_files_at(path.get_base_dir()))
	names.sort()
	for name: String in names:
		if name.begins_with(prefix) and name.ends_with(".bak"):
			out.append(path.get_base_dir().path_join(name))
	return out


# --- Files -----------------------------------------------------------------------------------------------------------

## A JSON file's value, null when it is missing; a file that is not JSON is set aside (and null).
func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text: Variant = _read_text(path)
	if text == null:
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		_set_aside(path, "not JSON (%s)" % json.get_error_message())
		return null
	return json.data


func write_json(path: String, data: Variant) -> bool:
	return _write_atomic(path, (JSON.stringify(data, "\t") + "\n").to_utf8_buffer())


## The text of a file, or null when it is not valid UTF-8 or has a NUL (a half-written file), in which case it is
## set aside.
func _read_text(path: String) -> Variant:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return "" if FileAccess.file_exists(path) else null
	if bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF:
		bytes = bytes.slice(3)
	if bytes.has(0):
		_set_aside(path, "has NUL bytes")
		return null
	var s := bytes.get_string_from_utf8()
	if s.to_utf8_buffer() != bytes:
		_set_aside(path, "not valid UTF-8")
		return null
	return s


func _set_aside(path: String, why: String) -> void:
	var broken := path + ".broken"
	if FileAccess.file_exists(broken):
		broken = "%s.%d.broken" % [path, int(Time.get_unix_time_from_system())]
	DirAccess.rename_absolute(path, broken)
	var msg := "%s set aside as %s: %s" % [path, broken.get_file(), why]
	problems.append(msg)
	push_warning("Companion memory: " + msg)
	file_set_aside.emit(path, broken)


func _write_atomic(path: String, data: PackedByteArray) -> bool:
	_make_dir(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		problems.append("could not write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	FileAccess.set_unix_permissions(ProjectSettings.globalize_path(tmp), OWNER_RW)
	f.store_buffer(data)
	var err := f.get_error()
	f.close()
	if err != OK or DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		problems.append("could not write %s" % path)
		return false
	return true


func _make_dir(dir: String) -> void:
	if DirAccess.dir_exists_absolute(dir):
		return
	DirAccess.make_dir_recursive_absolute(dir)
	# Owner-only on every folder made under the companion's own folder.
	var d := dir
	while d.length() > 0 and (d.begins_with(root) or d.begins_with(sessions_dir)) and d != root.get_base_dir():
		FileAccess.set_unix_permissions(ProjectSettings.globalize_path(d), OWNER_RWX)
		d = d.get_base_dir()


func _names(dir: String, suffix: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var names := Array(DirAccess.get_files_at(dir))
	names.sort()
	for name: String in names:
		if name.ends_with(suffix):
			out.append(name)
	return out


static func _remove_tree(dir: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir):
		return true
	var ok := true
	for sub in DirAccess.get_directories_at(dir):
		ok = _remove_tree(dir.path_join(sub)) and ok
	for name in DirAccess.get_files_at(dir):
		ok = DirAccess.remove_absolute(dir.path_join(name)) == OK and ok
	return DirAccess.remove_absolute(dir) == OK and ok
