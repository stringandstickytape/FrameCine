extends RefCounted

## Tidying the companion's notes (design section 11A; docs/companion-memory.md). A viewer or show file over CAP_WORDS
## is sent whole to a model (system text: app/companion/tidy_prompt.txt) and comes back rewritten shorter. The rewrite
## is checked before it is written: every note keeps an id that the file already had, no id is new or repeated, no note
## is without an id, no note is over the store's length cap, notes remain if there were any, and the file is shorter.
## Anything else is refused and the file is left as it was. The previous version is kept beside it as a dated backup
## (the store keeps three). The next free id carries over, so an id dropped by the rewrite is never given again. If
## the file changed while the call ran (a note saved mid-programme), the rewrite is refused: it would lose that note.
##
## Public surface:
##   new(memory)                         memory: companion_memory.gd instance
##   over_cap(kind, key := "") -> bool   kind "viewer" or "show"
##   run(kind, key, complete, done)      complete: func(system_text, user_text, done_call: Callable) -> void, done_call
##                                       later with {ok, text, error}; done gets {ok, error, before_words, after_words,
##                                       removed: [ids], backup: path}
##   static verify(before_doc, text) -> {ok, error, doc}

const Memory := preload("res://scripts/companion/companion_memory.gd")

const PROMPT_PATH := "res://companion/tidy_prompt.txt"
## A file over this many words is tidied ("a few hundred words": design 11A).
const CAP_WORDS := 300
## What a rewrite is asked to come down to.
const TARGET_WORDS := 200

var store: Memory
var prompt_path := PROMPT_PATH


func _init(memory: Memory) -> void:
	store = memory


func over_cap(kind: String, key := "") -> bool:
	return Memory.FILES.has(kind) and store.word_count(kind, key) > CAP_WORDS


func run(kind: String, key: String, complete: Callable, done: Callable) -> void:
	var fail := func(why: String) -> void:
		done.call({"ok": false, "error": why, "before_words": 0, "after_words": 0, "removed": [], "backup": ""})
	if not Memory.FILES.has(kind):
		fail.call("unknown file")
		return
	var before := store.load_doc(kind, key)
	if not before["exists"]:
		fail.call("no such file")
		return
	var system := FileAccess.get_file_as_string(prompt_path)
	if system.strip_edges() == "":
		fail.call("no tidy prompt at " + prompt_path)
		return
	var words := store.word_count(kind, key)
	var user := "<file kind=\"%s\" words=\"%d\" target_words=\"%d\">\n%s\n</file>\n" % [kind, words, TARGET_WORDS,
		Memory.render_md(before, false).strip_edges()]
	complete.call(system, user, func(r: Dictionary) -> void: _finish(kind, key, before, words, r, done))


func _finish(kind: String, key: String, before: Dictionary, words: int, r: Dictionary, done: Callable) -> void:
	var res := {"ok": false, "error": "", "before_words": words, "after_words": 0, "removed": [], "backup": ""}
	if not r.get("ok", false):
		res["error"] = str(r.get("error", "the call failed"))
		done.call(res)
		return
	var v := verify(before, str(r.get("text", "")))
	if not v["ok"]:
		res["error"] = v["error"]
		print("Companion tidy: refused the rewrite of %s %s: %s" % [kind, key, v["error"]])
		done.call(res)
		return
	var now := store.load_doc(kind, key)
	if Memory.render_md(now) != Memory.render_md(before):
		res["error"] = "the file changed while it was being tidied"
		done.call(res)
		return
	var doc: Dictionary = v["doc"]
	doc["next"] = maxi(int(before["next"]), int(doc["next"]))
	res["backup"] = store.backup(kind, key)
	if res["backup"] == "" or not store.save_doc(kind, key, doc):
		res["error"] = "could not write the file"
		done.call(res)
		return
	var kept := {}
	for n: Dictionary in Memory.notes_of(doc):
		kept[n["id"]] = true
	for n: Dictionary in Memory.notes_of(before):
		if not kept.has(n["id"]):
			res["removed"].append(n["id"])
	res["ok"] = true
	res["after_words"] = store.word_count(kind, key)
	done.call(res)


## Checks a rewrite against the file it replaces. -> {ok, error, doc (the parsed rewrite)}
static func verify(before: Dictionary, text: String) -> Dictionary:
	var lines := PackedStringArray()
	for l in text.replace("\r\n", "\n").split("\n"):
		if not l.strip_edges().begins_with("```"):
			lines.append(l)
	var clean := "\n".join(lines).strip_edges()
	var out := {"ok": false, "error": "", "doc": {}}
	if clean == "":
		out["error"] = "the rewrite is empty"
		return out
	var scan := Memory.scan_md(clean)
	if scan["unnumbered"] > 0:
		out["error"] = "a note in the rewrite has no id"
		return out
	var had := {}
	for n: Dictionary in Memory.notes_of(before):
		had[n["id"]] = true
	var seen := {}
	for id: String in scan["ids"]:
		if not had.has(id):
			out["error"] = "the rewrite has an id the file did not have (%s)" % id
			return out
		if seen.has(id):
			out["error"] = "the rewrite repeats an id (%s)" % id
			return out
		seen[id] = true
	var doc := Memory.parse_md(clean)
	if Memory.note_count(doc) == 0 and not had.is_empty():
		out["error"] = "the rewrite has no notes"
		return out
	for n: Dictionary in Memory.notes_of(doc):
		if str(n["text"]).length() > Memory.MAX_NOTE_CHARS:
			out["error"] = "a note in the rewrite is too long (%s)" % n["id"]
			return out
	if _words(Memory.render_md(doc, false)) >= _words(Memory.render_md(before, false)):
		out["error"] = "the rewrite is not shorter"
		return out
	out["ok"] = true
	out["doc"] = doc
	return out


static func _words(text: String) -> int:
	var n := 0
	for w in text.replace("\n", " ").split(" ", false):
		n += 1
	return n
