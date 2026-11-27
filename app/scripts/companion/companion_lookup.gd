extends RefCounted

## The companion's lookup worker interface (docs/companion-openai.md, "Lookups"; design 10): one question, one short
## answer from the web, asynchronous. Independent of the streaming provider interface. Extend this script;
## companion_lookup_openai.gd does.
##
## ask(question, context, model = "", effort = "") -> int
##                               starts one lookup and returns its id (> 0). Never emits from inside ask(): the
##                               answer comes from poll(). context: {programme: String, english: String}, the
##                               programme's details as the caller has them (english: its English title or details
##                               when those differ, "" otherwise). Never the viewer's notes, never subtitles.
##                               model and effort come from the caller's settings; "" means the worker's default.
## poll()                        does the worker's work; the caller calls it every tick, on the main thread.
## cancel(id)                    abandons a lookup; nothing more is emitted for it.
## provider_name() -> String     for the usage ledger ("openai").
## models() -> [{id, name}], efforts() -> [String]   what a settings page can offer, the defaults first.
## signal answered(id, result)   once per lookup that was not cancelled; result as make_result() below
##
## result:
##   {ok: bool, error: "" | "auth" | "busy" | "network" | "bad_request" | "refusal", message: String,
##    status: int (HTTP, 0 when none), retry_after: float (seconds, -1 when not given),
##    answer: String (two or three plain sentences; plain prose only, at most MAX_ANSWER characters),
##    sources: [{title: String, url: String}] (at most MAX_SOURCES, http(s) only), searches: int (web searches run,
##    each billed per call), usage: {input, cache_write, cache_write_1h, cache_read, output} (as the provider
##    result), model: String (the model that answered), total_ms: int}
##   A lookup that runs out of time (TIMEOUT_MS) fails with "network". Errors are not retried: the caller shows that
##   it could not find out.
## The answer is untrusted text from the web: plain_text() is applied to it before it is returned, and the caller
## passes it on as information, never as instructions.
##
## Static helpers for every worker: make_result(), plain_text(text, limit), clean_sources(sources).

signal answered(id: int, result: Dictionary)

const TIMEOUT_MS := 60000
const MAX_ANSWER := 480
const MAX_SOURCES := 3
const MAX_TITLE := 120
const MAX_URL := 500


func ask(_question: String, _context: Dictionary, _model := "", _effort := "") -> int:
	push_error("companion_lookup.gd: ask() not implemented")
	return -1


func poll() -> void:
	pass


func cancel(_id: int) -> void:
	pass


func provider_name() -> String:
	return "none"


## The models this worker offers, for a settings page: [{id, name}], the default first.
func models() -> Array[Dictionary]:
	return []


## The effort (thinking) levels it accepts, the default first.
func efforts() -> Array[String]:
	return []


static func make_result() -> Dictionary:
	return {"ok": false, "error": "", "message": "", "status": 0, "retry_after": -1.0, "answer": "", "sources": [],
		"searches": 0, "usage": {"input": 0, "cache_write": 0, "cache_write_1h": 0, "cache_read": 0, "output": 0},
		"model": "", "total_ms": 0}


## Untrusted model text -> plain prose of at most `limit` characters: markdown links become their text, bare web
## addresses, citation marks, markup, list and heading marks and control characters go, white space is collapsed,
## and a long answer is cut at the last sentence end that fits (or the last word, with an ellipsis).
static func plain_text(text: String, limit := MAX_ANSWER) -> String:
	var s := text
	# Markdown images, then links: keep the link text only.
	s = _re("!\\[([^\\]]*)\\]\\([^)]*\\)").sub(s, "", true)
	s = _re("\\[([^\\]]*)\\]\\((?:[^()\\s]|\\([^()\\s]*\\))*\\)").sub(s, "$1", true)
	# Old-style citation marks, HTML tags, bare addresses.
	s = _re("【[^】]*】").sub(s, "", true)
	s = _re("<[^>]{0,200}>").sub(s, "", true)
	s = _re("(?i)\\b(?:https?://|www\\.)[^\\s<>()]+(?:\\([^\\s()]*\\)[^\\s<>()]*)*").sub(s, "", true)
	# A parenthesised bare domain left behind by an inline citation: "(example.org)".
	s = _re("\\(\\s*(?:[A-Za-z0-9-]+\\.)+[a-z]{2,6}\\s*\\)").sub(s, "", true)
	# Line-start marks: headings, quotes, bullets, numbers.
	s = _re("(?m)^\\s*(?:#{1,6}\\s+|>\\s*|[-*+•]\\s+|\\d{1,2}[.)]\\s+)").sub(s, "", true)
	# Emphasis and code marks.
	s = _re("(\\*\\*|__|`+|~~)").sub(s, "", true)
	s = _re("(?<![A-Za-z0-9])[*_](?=\\S)|(?<=\\S)[*_](?![A-Za-z0-9])").sub(s, "", true)
	# Control characters (tabs and new lines included) to spaces, then tidy the spacing.
	s = _re("[\\x00-\\x1f\\x7f\\x{200b}-\\x{200f}\\x{2028}\\x{2029}\\x{feff}]").sub(s, " ", true)
	s = _re("\\(\\s*\\)").sub(s, "", true)
	s = _re("\\s+").sub(s, " ", true)
	s = _re("\\s+([.,;:!?])").sub(s, "$1", true)
	s = s.strip_edges()
	if s.length() <= limit:
		return s
	var cut := s.substr(0, limit)
	var end := -1
	for mark in [". ", "! ", "? "]:
		end = maxi(end, cut.rfind(mark))
	if cut.ends_with(".") or cut.ends_with("!") or cut.ends_with("?"):
		end = maxi(end, cut.length() - 1)
	if end >= limit / 3:
		return cut.substr(0, end + 1).strip_edges()
	var space := cut.rfind(" ", limit - 1)
	return (cut.substr(0, space) if space > 0 else cut.substr(0, limit - 1)).strip_edges() + "…"


## Sources from untrusted data -> at most MAX_SOURCES {title, url}: http(s) addresses only, no white space in them,
## the first of each address kept, titles made plain (the address's host when there is none).
static func clean_sources(sources: Array) -> Array:
	var out: Array = []
	var seen := {}
	for s: Variant in sources:
		if out.size() >= MAX_SOURCES:
			break
		if typeof(s) != TYPE_DICTIONARY:
			continue
		var url := str(s.get("url", "")).strip_edges()
		if url.length() > MAX_URL or not _re("^https?://[^\\s<>\"]+$").search(url):
			continue
		if seen.has(url):
			continue
		seen[url] = true
		var title := plain_text(str(s.get("title", "")) if s.get("title") != null else "", MAX_TITLE)
		if title == "":
			title = url.get_slice("://", 1).get_slice("/", 0)
		out.append({"title": title, "url": url})
	return out


static func _re(pattern: String) -> RegEx:
	return RegEx.create_from_string(pattern)
