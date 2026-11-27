extends "res://scripts/companion/companion_lookup.gd"

## A lookup through the OpenAI Responses API with its hosted web search tool (docs/companion-openai.md, "Lookups";
## the interface is companion_lookup.gd). One non-streamed POST /v1/responses per question, polled a step at a time on
## the main thread with the OpenAI provider's Exchange; the connection is kept open for the next lookup.
##
##   var l := preload("res://scripts/companion/companion_lookup_openai.gd").new(api_key)
##   l.ask(question, {programme, english}, model, effort) -> id; l.poll() every frame; l.cancel(id);
##   signal answered(id, result); MODELS, DEFAULT_MODEL, EFFORTS (the provider's), DEFAULT_EFFORT
## Testable without a socket:
##   build_body(question, context, model, effort, prompt) -> Dictionary, user_text(question, context) -> String,
##   parse_response(json_text) -> the result's answer, sources, searches, usage, model, ok, error, message
##
## The request: the instruction (app/companion/lookup_prompt.txt) as a developer message, the programme and the
## question as the user message, tools [{"type": "web_search", "search_context_size": "low"}] with tool_choice
## "required" (a lookup exists because a search is wanted), max_tool_calls MAX_TOOL_CALLS (a cost cap: each search
## is billed per call), include ["web_search_call.action.sources"] (the full source list, used when the answer cites
## nothing), reasoning.effort, max_output_tokens, store false. Not streamed: one answer, read whole.
##
## The answer: the message's output_text with its url_citation spans taken out (a span is removed only when its text
## is a link rendering), then companion_lookup.gd plain_text(). Sources: the citations (title, url) first, then the
## search's sources, cleaned and capped. A "refusal" content part, or an incomplete response for content_filter:
## error "refusal".
##
## Cost (pricing page, 2026-11-27): $10.00 per 1,000 web search calls (each "search" action) plus the search content
## tokens at the model's input rate, which arrive in usage like any other input.
##
## Documentation relied on (fetched 2026-11-27), besides the provider's list:
##   https://developers.openai.com/api/docs/guides/tools-web-search
##   https://developers.openai.com/api/docs/pricing (Built-in tools)

const OpenAI := preload("res://scripts/companion/companion_provider_openai.gd")

const PROMPT_PATH := "res://companion/lookup_prompt.txt"
## The default first: the cheap fast one is enough for a search (design 10), then the everyday and the top one.
const MODELS: Array[String] = ["gpt-6-luna", "gpt-6.2-sol", "gpt-6.2-astra"]
const DEFAULT_MODEL := "gpt-6-luna"
const DEFAULT_EFFORT := "low"
const MAX_TOOL_CALLS := 4
const MAX_OUTPUT_TOKENS := 4000
const MAX_QUESTION := 600
const MAX_CONTEXT := 300
const MAX_ERROR_BODY := 65536
const MAX_BODY := 4194304

var api_key := ""
var prompt_path := PROMPT_PATH
var _calls := {}
var _idle: HTTPClient
var _next_id := 1


func _init(key := "") -> void:
	api_key = key


func provider_name() -> String:
	return "openai"


func models() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in MODELS:
		out.append({"id": m, "name": OpenAI.MODEL_NAMES[m]})
	return out


func efforts() -> Array[String]:
	return OpenAI.EFFORTS.duplicate()


func ask(question: String, context: Dictionary, model := "", effort := "") -> int:
	var id := _next_id
	_next_id += 1
	var prompt := FileAccess.get_file_as_string(prompt_path)
	var body := OpenAI.to_json(build_body(question, context, model, effort, prompt))
	var x := OpenAI.Exchange.new(OpenAI.HOST, OpenAI.PATH, body, OpenAI.headers(api_key), _idle)
	_idle = null
	# Not streamed: nothing arrives until the answer is ready, so the idle limit is the whole lookup's.
	x.idle_timeout_ms = TIMEOUT_MS
	x.total_timeout_ms = TIMEOUT_MS
	_calls[id] = {"x": x, "body": PackedByteArray(), "no_prompt": prompt.strip_edges() == ""}
	return id


func cancel(id: int) -> void:
	var c: Dictionary = _calls.get(id, {})
	if c.is_empty():
		return
	_calls.erase(id)
	(c["x"] as OpenAI.Exchange).close()


func poll() -> void:
	for id: int in _calls.keys():
		if not _calls.has(id):
			continue
		var c: Dictionary = _calls[id]
		var x: OpenAI.Exchange = c["x"]
		var limit := MAX_BODY if x.code == 200 else MAX_ERROR_BODY
		for chunk in x.step():
			if (c["body"] as PackedByteArray).size() < limit:
				(c["body"] as PackedByteArray).append_array(chunk)
		if x.done or x.failed != "":
			_calls.erase(id)
			answered.emit(id, _finish(c))


func _finish(c: Dictionary) -> Dictionary:
	var x: OpenAI.Exchange = c["x"]
	var r := make_result()
	r["status"] = x.code
	r["total_ms"] = Time.get_ticks_msec() - x.t0
	if x.failed != "":
		x.close()
		r["error"] = "network"
		r["message"] = x.failed
		return r
	var keep := x.keep_alive()
	if keep != null:
		_idle = keep
	var text := (c["body"] as PackedByteArray).get_string_from_utf8()
	if x.code != 200:
		var e := OpenAI.map_http_error(x.code, x.resp_headers, text, api_key)
		r["error"] = e["error"]
		r["message"] = e["message"]
		r["retry_after"] = e["retry_after"]
		return r
	var parsed := parse_response(text)
	for k: String in parsed:
		r[k] = parsed[k]
	r["message"] = OpenAI.redact(str(r["message"]), api_key)
	return r


## The request body (before to_json).
static func build_body(question: String, context: Dictionary, model: String, effort: String,
		prompt: String) -> Dictionary:
	var m := DEFAULT_MODEL if model == "" else model
	var e := OpenAI.effort_of({"model": m, "effort": DEFAULT_EFFORT if effort == "" else effort})
	var input: Array = []
	if prompt.strip_edges() != "":
		input.append({"role": "developer", "content": [{"type": "input_text", "text": prompt}]})
	input.append({"role": "user", "content": [{"type": "input_text", "text": user_text(question, context)}]})
	return {"model": m, "input": input,
		"tools": [{"type": "web_search", "search_context_size": "low"}], "tool_choice": "required",
		"max_tool_calls": MAX_TOOL_CALLS, "include": ["web_search_call.action.sources"],
		"reasoning": {"effort": e}, "max_output_tokens": MAX_OUTPUT_TOKENS, "store": false}


## The user message: the programme (and its English details when given) and the question, each in its own tag, with
## < > & escaped so no value can close a tag. Only these two context fields are read.
static func user_text(question: String, context: Dictionary) -> String:
	var parts := PackedStringArray()
	var programme := _field(str(context.get("programme", "")), MAX_CONTEXT)
	var english := _field(str(context.get("english", "")), MAX_CONTEXT)
	if programme != "":
		parts.append("<programme>%s</programme>" % programme)
	if english != "":
		parts.append("<programme_english>%s</programme_english>" % english)
	parts.append("<question>%s</question>" % _field(question, MAX_QUESTION))
	return "\n".join(parts)


## A whole (non-streamed) Response object -> {ok, error, message, answer, sources, searches, usage, model}.
static func parse_response(json_text: String) -> Dictionary:
	var out := {"ok": false, "error": "", "message": "", "answer": "", "sources": [], "searches": 0,
		"usage": make_result()["usage"], "model": ""}
	var j := JSON.new()
	if j.parse(json_text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		out["error"] = "bad_request"
		out["message"] = "the response was not JSON"
		return out
	var d: Dictionary = j.data
	out["model"] = str(d.get("model", "")) if d.get("model") != null else ""
	if typeof(d.get("usage")) == TYPE_DICTIONARY:
		out["usage"] = OpenAI.EventStream.usage_from(d["usage"])
	var status := str(d.get("status", "")) if d.get("status") != null else ""
	var reason := ""
	if typeof(d.get("incomplete_details")) == TYPE_DICTIONARY and d["incomplete_details"].get("reason") != null:
		reason = str(d["incomplete_details"]["reason"])
	var texts := PackedStringArray()
	var refusal := ""
	var cited: Array = []
	var found: Array = []
	var searches := 0
	var output: Array = d["output"] if typeof(d.get("output")) == TYPE_ARRAY else []
	for item: Variant in output:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		match str(item.get("type", "")):
			"web_search_call":
				var action: Variant = item.get("action")
				if typeof(action) == TYPE_DICTIONARY and str(action.get("type", "")) == "search":
					searches += 1
					if typeof(action.get("sources")) == TYPE_ARRAY:
						for s: Variant in action["sources"]:
							if typeof(s) == TYPE_DICTIONARY:
								found.append({"title": "", "url": str(s.get("url", ""))})
			"message":
				if str(item.get("phase", "")) == "commentary" or typeof(item.get("content")) != TYPE_ARRAY:
					continue
				for part: Variant in item["content"]:
					if typeof(part) != TYPE_DICTIONARY:
						continue
					if str(part.get("type", "")) == "refusal":
						refusal = str(part.get("refusal", ""))
					elif str(part.get("type", "")) == "output_text":
						var anns: Array = part["annotations"] if typeof(part.get("annotations")) == TYPE_ARRAY else []
						texts.append(_without_citations(str(part.get("text", "")), anns))
						for a: Variant in anns:
							if typeof(a) == TYPE_DICTIONARY and str(a.get("type", "")) == "url_citation":
								cited.append({"title": a.get("title"), "url": str(a.get("url", ""))})
	out["searches"] = searches
	if status == "failed":
		var e: Variant = d.get("error")
		var code := str(e.get("code", "failed")) if typeof(e) == TYPE_DICTIONARY else "failed"
		out["error"] = OpenAI.map_error_code(code)
		out["message"] = str(e.get("message", "")) if typeof(e) == TYPE_DICTIONARY else ""
		return out
	if refusal != "" or reason == "content_filter":
		out["error"] = "refusal"
		out["message"] = refusal.substr(0, OpenAI.MAX_MESSAGE)
		return out
	var answer := plain_text(" ".join(texts))
	if answer == "":
		out["error"] = "bad_request"
		out["message"] = "no answer (%s)" % (reason if reason != "" else status)
		return out
	out["ok"] = true
	out["answer"] = answer
	out["sources"] = clean_sources(cited + found)
	return out


## The text with each url_citation span cut out where the span is a rendered link (it holds "http" or "]("); other
## spans (a citation over the claim itself) are kept. Spans are applied from the end so earlier indices hold.
static func _without_citations(text: String, annotations: Array) -> String:
	var spans: Array = []
	for a: Variant in annotations:
		if typeof(a) != TYPE_DICTIONARY or str(a.get("type", "")) != "url_citation":
			continue
		var s: Variant = a.get("start_index")
		var e: Variant = a.get("end_index")
		if typeof(s) not in [TYPE_INT, TYPE_FLOAT] or typeof(e) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		if int(s) < 0 or int(e) <= int(s) or int(e) > text.length():
			continue
		spans.append([int(s), int(e)])
	spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := text
	var floor_at := text.length() + 1
	for sp: Array in spans:
		if sp[1] > floor_at:
			continue
		var piece := out.substr(sp[0], sp[1] - sp[0])
		if piece.contains("http") or piece.contains("]("):
			out = out.substr(0, sp[0]) + out.substr(sp[1])
			floor_at = sp[0]
	return out


static func _field(value: String, limit: int) -> String:
	var s := value.strip_edges().substr(0, limit)
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
