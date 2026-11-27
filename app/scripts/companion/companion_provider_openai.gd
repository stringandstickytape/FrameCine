extends "res://scripts/companion/companion_provider.gd"

## The OpenAI Responses API as a companion provider (docs/companion-openai.md), over raw HTTPS with Godot's
## HTTPClient: there is no SDK for GDScript. Same interface and the same polling model as the Claude provider
## (companion_provider.gd): stream() starts a call, poll() on the main thread advances it a step at a time without
## blocking, and every signal comes from poll(). The connection is kept open between calls (keep-alive).
##
##   var p := preload("res://scripts/companion/companion_provider_openai.gd").new(api_key)
##   p.stream(request) -> id; p.poll() every frame; p.cancel(id); p.reset(); signals line / finished
##   p.models() -> [{id, name}], p.efforts(); MODELS, DEFAULT_MODEL, EFFORTS, DEFAULT_EFFORT
##   model_of(request), effort_of(request) (static: the model and effort that will be sent)
## Testable without a socket:
##   build_body(request, replay) -> Dictionary, headers(key) -> PackedStringArray, to_json(value) -> String,
##   map_http_error(status, headers, body_text, key = "") -> {error, message, retry_after},
##   map_error_code(code) -> error name, redact(text, key) -> String, parse_duration("6m0s") -> seconds,
##   outcome(status, failed, headers, err_text, stream, key) -> the finished call's result (no timings),
##   EventStream.new(): feed(bytes) -> PackedStringArray of complete output lines; close(); items(); usage;
##   reasoning_tokens; model; status; stop_reason; complete; error_code; error_message; refusal;
##   EventStream.usage_from(usage_json) (static, also used by companion_lookup_openai.gd)
##   Exchange: one HTTPS request polled a step at a time (also used by companion_lookup_openai.gd)
##
## Wire choices (each checked against the documentation below on 2026-11-27):
## - Endpoint: POST /v1/responses with "stream": true. The Responses API is the documented path for new work and the
##   one prompt-caching breakpoints, reasoning replay and the web search tool are documented for.
## - Stateless: "store": false, and every earlier response is replayed by us, never by a previous_response_id. Each
##   response's output items (reasoning items with their encrypted_content, message items with their phase) are taken
##   from the response.output_item.done events, kept per call id and sent back unchanged and in order as that
##   assistant turn. The thread is append-only in our own hands; nothing depends on the server keeping the
##   conversation for 30 days, and previous_response_id would bill the same input tokens anyway.
## - Caching: the system blocks are one developer message at the start of "input" (models from GPT-6.2 on append
##   top-level "instructions" after the input and never cache them). Its last block carries an explicit
##   prompt_cache_breakpoint with a 12-hour lifetime (the system text is fixed for the programme and survives a long
##   pause); the growing conversation uses the default implicit breakpoint at the end of the latest user message
##   (30-minute lifetime). Request settings that are part of the cached prefix (model, effort) stay fixed per
##   programme, as the session already guarantees.
## - Effort: "reasoning": {"effort": ...}. No temperature, top_p or other sampling fields.
## - Usage: usage.input_tokens counts all input, cached and written; "input" here is the ordinary part
##   (input_tokens - cached_tokens - cache_write_tokens), "cache_read" is cached_tokens, "cache_write" is
##   cache_write_tokens, "cache_write_1h" is its 12-hour part (ttl_12h_tokens: the long-lived part, priced 2.5 times
##   input, not 2). Reasoning tokens are inside output_tokens; EventStream.reasoning_tokens keeps them apart.
## - Refusal: a "refusal" content part (response.refusal.delta / .done), or an incomplete response whose reason is
##   content_filter: error "refusal".
## - Errors: 401/403 "auth"; 429 "busy" with Retry-After (or the x-ratelimit reset of the exhausted limit), except
##   the quota codes (credit balance, spend and usage limits), which no retry can fix: "auth"; 5xx "busy"; anything
##   else "bad_request". Messages built from error bodies go through redact(): a 401 body quotes part of the key.
##
## Documentation relied on (fetched 2026-11-27):
##   https://developers.openai.com/api/docs/models
##   https://developers.openai.com/api/docs/models/gpt-6.2-sol (also gpt-6.2-astra, gpt-6-luna)
##   https://developers.openai.com/api/reference/resources/responses/methods/create
##   https://developers.openai.com/api/reference/resources/responses/streaming-events
##   https://developers.openai.com/api/docs/guides/streaming-responses
##   https://developers.openai.com/api/docs/guides/prompt-caching
##   https://developers.openai.com/api/docs/guides/reasoning
##   https://developers.openai.com/api/docs/guides/conversation-state
##   https://developers.openai.com/api/docs/guides/error-codes
##   https://developers.openai.com/api/docs/guides/rate-limits
##   https://developers.openai.com/api/reference/overview
##   https://developers.openai.com/api/docs/pricing

const HOST := "api.openai.com"
const PATH := "/v1/responses"
## The default first: the everyday model, then the top one, then the fast cheap one.
const MODELS: Array[String] = ["gpt-6.2-sol", "gpt-6.2-astra", "gpt-6-luna"]
const MODEL_NAMES := {"gpt-6.2-sol": "GPT-6.2 Sol", "gpt-6.2-astra": "GPT-6.2 Astra", "gpt-6-luna": "GPT-6 Luna"}
const DEFAULT_MODEL := "gpt-6.2-sol"
## reasoning.effort values, sent as they are. GPT-6.2 Sol and Astra take low to max and reject "none"; GPT-6 Luna
## and GPT-6.1 Terra also take "none". "minimal" is not offered: none of these models lists it. An unknown value,
## or "none" for a model that rejects it, falls back to DEFAULT_EFFORT (the loop is latency-bound: low).
const EFFORTS: Array[String] = ["low", "medium", "high", "xhigh", "max", "none"]
const DEFAULT_EFFORT := "low"
const NONE_MODELS: Array[String] = ["gpt-6-luna", "gpt-6.1-terra"]
## The system text's cache breakpoint lifetime ("30m" or "12h").
const SYSTEM_CACHE_TTL := "12h"
const MAX_TOKENS := 8000
## 429 codes that only the account owner can fix: reported as "auth", not "busy".
const QUOTA_CODES: Array[String] = ["credit_balance_exhausted", "insufficient_quota",
	"organization_spend_limit_exceeded", "project_spend_limit_exceeded", "organization_usage_limit_exceeded"]
const MAX_MESSAGE := 300
const MAX_ERROR_BODY := 65536

var api_key := ""
## Responses to replay: call id -> output items.
var _replay := {}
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
		out.append({"id": m, "name": MODEL_NAMES[m]})
	return out


func efforts() -> Array[String]:
	return EFFORTS.duplicate()


static func model_of(request: Dictionary) -> String:
	var m := str(request.get("model", ""))
	return DEFAULT_MODEL if m == "" else m


static func effort_of(request: Dictionary) -> String:
	var e := str(request.get("effort", DEFAULT_EFFORT))
	if not EFFORTS.has(e) or (e == "none" and not NONE_MODELS.has(model_of(request))):
		return DEFAULT_EFFORT
	return e


func stream(request: Dictionary) -> int:
	var id := _next_id
	_next_id += 1
	var x := Exchange.new(HOST, PATH, to_json(build_body(request, _replay)), headers(api_key), _idle)
	_idle = null
	_calls[id] = {"id": id, "x": x, "parser": EventStream.new(), "first_line": -1, "err_body": PackedByteArray()}
	return id


func cancel(id: int) -> void:
	var c: Dictionary = _calls.get(id, {})
	if c.is_empty():
		return
	_calls.erase(id)
	(c["x"] as Exchange).close()


func poll() -> void:
	for id: int in _calls.keys():
		if not _calls.has(id):
			continue
		var c: Dictionary = _calls[id]
		var x: Exchange = c["x"]
		for chunk in x.step():
			if x.code == 200:
				for text in (c["parser"] as EventStream).feed(chunk):
					if int(c["first_line"]) < 0:
						c["first_line"] = Time.get_ticks_msec() - x.t0
					line.emit(id, text)
					if not _calls.has(id):
						return
			elif (c["err_body"] as PackedByteArray).size() < MAX_ERROR_BODY:
				(c["err_body"] as PackedByteArray).append_array(chunk)
		if x.done or x.failed != "":
			_calls.erase(id)
			finished.emit(id, _finish(c))


## Forget the stored responses (a new programme).
func reset() -> void:
	_replay.clear()


func _finish(c: Dictionary) -> Dictionary:
	var x: Exchange = c["x"]
	var p: EventStream = c["parser"]
	if x.code == 200 and x.failed == "":
		for text in p.close():
			line.emit(c["id"], text)
	if x.failed != "":
		x.close()
	else:
		var keep := x.keep_alive()
		if keep != null:
			_idle = keep
	var r := outcome(x.code, x.failed, x.resp_headers, (c["err_body"] as PackedByteArray).get_string_from_utf8(),
			p, api_key)
	r["total_ms"] = Time.get_ticks_msec() - x.t0
	r["latency_first_line_ms"] = int(c["first_line"])
	if r["replayable"]:
		_replay[int(c["id"])] = p.items()
	return r


## The result of a finished call (make_result() shape; total_ms and latency left to the caller) from its HTTP status,
## its network failure ("" when none), the response headers, the error body's text and the parsed stream.
## replayable is true when the response completed with items to replay (an incomplete one keeps its lines but is not
## replayed: its items may be partial).
static func outcome(code: int, failed: String, resp_headers: Dictionary, err_text: String, p: EventStream,
		key := "") -> Dictionary:
	var r := make_result()
	r["status"] = code
	r["usage"] = p.usage.duplicate()
	r["model"] = p.model
	r["stop_reason"] = p.stop_reason
	if failed != "":
		r["error"] = "network"
		r["message"] = failed
		return r
	if code != 200:
		var e := map_http_error(code, resp_headers, err_text, key)
		r["error"] = e["error"]
		r["message"] = e["message"]
		r["retry_after"] = e["retry_after"]
		return r
	if p.error_code != "":
		r["error"] = map_error_code(p.error_code)
		r["message"] = redact(p.error_message, key).substr(0, MAX_MESSAGE)
		return r
	if p.refusal != "" or p.stop_reason == "content_filter":
		r["error"] = "refusal"
		r["stop_reason"] = "refusal" if p.refusal != "" else p.stop_reason
		r["message"] = p.refusal.substr(0, MAX_MESSAGE)
		return r
	if not p.complete:
		r["error"] = "network"
		r["message"] = "the stream ended early"
		return r
	r["ok"] = true
	r["replayable"] = p.status == "completed" and not p.items().is_empty()
	return r


## The request body (before to_json). `replay` maps call ids to stored output item arrays.
static func build_body(request: Dictionary, replay: Dictionary) -> Dictionary:
	var input: Array = []
	var blocks: Array = request.get("system", [])
	if not blocks.is_empty():
		var content: Array = []
		for i in blocks.size():
			var b := {"type": "input_text", "text": str(blocks[i])}
			if i == blocks.size() - 1:
				b["prompt_cache_breakpoint"] = {"mode": "explicit", "ttl": SYSTEM_CACHE_TTL}
			content.append(b)
		input.append({"role": "developer", "content": content})
	for turn: Dictionary in request.get("turns", []):
		if str(turn.get("role", "")) == "assistant":
			var items: Variant = replay.get(int(turn.get("id", -1)))
			if items == null:
				input.append({"role": "assistant", "content": str(turn.get("text", ""))})
			else:
				input.append_array(items)
		else:
			input.append({"role": "user", "content": [{"type": "input_text", "text": str(turn.get("text", ""))}]})
	return {"model": model_of(request), "input": input, "reasoning": {"effort": effort_of(request)},
		"max_output_tokens": int(request.get("max_tokens", MAX_TOKENS)), "store": false, "stream": true}


static func headers(key: String) -> PackedStringArray:
	return PackedStringArray(["content-type: application/json", "authorization: Bearer " + key,
		"user-agent: FrameCine-companion/1"])


## An HTTP error status -> {error, message, retry_after}. The message is the body's error.message, redacted and
## capped; never a request header.
static func map_http_error(status: int, resp_headers: Dictionary, body_text: String, key := "") -> Dictionary:
	var message := ""
	var code := ""
	var j := JSON.new()
	var parsed := j.parse(body_text) == OK and typeof(j.data) == TYPE_DICTIONARY
	if parsed:
		var e: Variant = (j.data as Dictionary).get("error")
		if typeof(e) == TYPE_DICTIONARY:
			message = str((e as Dictionary).get("message", ""))
			if (e as Dictionary).get("code") != null:
				code = str((e as Dictionary)["code"])
	else:
		# Not JSON (a proxy's page): the start of it, with markup taken out.
		message = RegEx.create_from_string("<[^>]*>").sub(body_text.substr(0, 2000), " ", true).strip_edges()
	message = redact(message, key).substr(0, MAX_MESSAGE)
	var retry := -1.0
	var ra := str(resp_headers.get("retry-after", "")).strip_edges()
	if ra.is_valid_float():
		retry = maxf(0.0, float(ra))
	elif status == 429:
		for kind in ["requests", "tokens", "project-tokens"]:
			if str(resp_headers.get("x-ratelimit-remaining-" + kind, "")).strip_edges() == "0":
				retry = maxf(retry, parse_duration(str(resp_headers.get("x-ratelimit-reset-" + kind, ""))))
	var error := "bad_request"
	if status == 401 or status == 403:
		error = "auth"
	elif status == 429 and QUOTA_CODES.has(code):
		error = "auth"
		retry = -1.0
	elif status == 429 or status >= 500:
		error = "busy"
	return {"error": error, "message": message, "retry_after": retry}


## A stream's error code (an "error" event, or response.failed's error.code) -> the provider's error name.
static func map_error_code(code: String) -> String:
	if QUOTA_CODES.has(code) or code in ["invalid_api_key", "unauthorized", "permission_denied"]:
		return "auth"
	if code.begins_with("invalid") or code in ["context_length_exceeded", "model_not_found", "not_found",
			"unsupported_value", "unsupported_parameter", "bad_request"]:
		return "bad_request"
	return "busy"


## Text with the key, anything shaped like an API key and any bearer credential taken out.
static func redact(text: String, key := "") -> String:
	var s := text
	if key.length() >= 4:
		s = s.replace(key, "[key]")
	var re := RegEx.create_from_string("(sk-[A-Za-z0-9_\\-*.]{4,}|Bearer\\s+\\S+)")
	return re.sub(s, "[key]", true)


## "6m0s", "1s", "20ms", "1h2m3.5s" -> seconds; -1.0 when it does not parse.
static func parse_duration(text: String) -> float:
	var s := text.strip_edges()
	var re := RegEx.create_from_string("^(?:(\\d+(?:\\.\\d+)?)h)?(?:(\\d+(?:\\.\\d+)?)m(?!s))?"
		+ "(?:(\\d+(?:\\.\\d+)?)s)?(?:(\\d+(?:\\.\\d+)?)ms)?$")
	var m := re.search(s)
	if s == "" or m == null:
		return -1.0
	return float(m.get_string(1)) * 3600.0 + float(m.get_string(2)) * 60.0 + float(m.get_string(3)) \
		+ float(m.get_string(4)) / 1000.0


## JSON text for the wire (the same rules as the Claude provider's): whole numbers without a fraction, since Godot
## parses every JSON number as a float; strings and keys escaped by JSON.stringify; keys in insertion order.
static func to_json(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floor(f) and absf(f) < 9.0e15:
				return str(int(f))
			return JSON.stringify(f)
		TYPE_DICTIONARY:
			var parts := PackedStringArray()
			for k: Variant in v:
				parts.append(JSON.stringify(str(k)) + ":" + to_json(v[k]))
			return "{" + ",".join(parts) + "}"
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY:
			var parts := PackedStringArray()
			for x: Variant in v:
				parts.append(to_json(x))
			return "[" + ",".join(parts) + "]"
	return JSON.stringify(str(v))


## One HTTPS POST, advanced a step at a time by step() without blocking. Reuses an idle keep-alive connection when
## one is handed in and still connected.
class Exchange:
	enum { CONNECTING, REQUESTING, BODY }

	var client: HTTPClient
	var state: int = CONNECTING
	var t0 := 0
	var last := 0
	## The HTTP status, once the response has started; 0 before.
	var code := 0
	## Response headers, names lower-cased.
	var resp_headers := {}
	## Why the exchange failed at the network level, or "".
	var failed := ""
	## The whole body has been read.
	var done := false
	var connect_timeout_ms := 10000
	## No bytes for this long: a network failure (the stream sends events while the model reasons).
	var idle_timeout_ms := 45000
	var total_timeout_ms := 180000
	var _path := ""
	var _body := ""
	var _headers := PackedStringArray()

	func _init(host: String, path: String, body: String, request_headers: PackedStringArray,
			reuse: HTTPClient = null) -> void:
		t0 = Time.get_ticks_msec()
		last = t0
		_path = path
		_body = body
		_headers = request_headers
		if reuse != null:
			reuse.poll()
			if reuse.get_status() == HTTPClient.STATUS_CONNECTED:
				client = reuse
				return
			reuse.close()
		client = HTTPClient.new()
		var err := client.connect_to_host(host, 443, TLSOptions.client())
		if err != OK:
			failed = "can't connect: %s" % error_string(err)

	## Advances the exchange; returns the body chunks read on this step.
	func step() -> Array[PackedByteArray]:
		var out: Array[PackedByteArray] = []
		if failed != "" or done:
			return out
		var now := Time.get_ticks_msec()
		client.poll()
		var st := client.get_status()
		match state:
			CONNECTING:
				if st == HTTPClient.STATUS_CONNECTED:
					var err := client.request(HTTPClient.METHOD_POST, _path, _headers, _body)
					if err != OK:
						failed = "request failed: %s" % error_string(err)
						return out
					state = REQUESTING
					last = now
				elif st == HTTPClient.STATUS_RESOLVING or st == HTTPClient.STATUS_CONNECTING:
					if now - t0 > connect_timeout_ms:
						failed = "timed out connecting"
				else:
					failed = "can't connect (status %d)" % st
			REQUESTING:
				if st == HTTPClient.STATUS_REQUESTING:
					pass
				elif client.has_response():
					code = client.get_response_code()
					for line_text in client.get_response_headers():
						var i := line_text.find(":")
						if i > 0:
							resp_headers[line_text.substr(0, i).strip_edges().to_lower()] = \
								line_text.substr(i + 1).strip_edges()
					state = BODY
					last = now
					_read(out)
				else:
					failed = "connection lost (status %d)" % st
			BODY:
				_read(out)
		if failed == "" and not done:
			if Time.get_ticks_msec() - last > idle_timeout_ms or Time.get_ticks_msec() - t0 > total_timeout_ms:
				failed = "timed out"
		return out

	## The connection, when the exchange ended cleanly and it can carry the next request; else null.
	func keep_alive() -> HTTPClient:
		if done and failed == "" and client.get_status() == HTTPClient.STATUS_CONNECTED:
			return client
		return null

	func close() -> void:
		client.close()

	func _read(out: Array[PackedByteArray]) -> void:
		for i in 64:
			if client.get_status() != HTTPClient.STATUS_BODY:
				done = true
				return
			var chunk := client.read_response_body_chunk()
			if chunk.is_empty():
				client.poll()
				if client.get_status() == HTTPClient.STATUS_BODY:
					return
				continue
			last = Time.get_ticks_msec()
			out.append(chunk)


## The Server-Sent Events of one streamed response: parses by each data JSON's own "type", keeps the finished
## output items for replay, and returns the output lines of the message text as their newlines arrive. Unknown event
## and item types are tolerated (unknown items are kept as received and replayed).
class EventStream:
	var usage := {"input": 0, "cache_write": 0, "cache_write_1h": 0, "cache_read": 0, "output": 0}
	var reasoning_tokens := 0
	var model := ""
	var response_id := ""
	## The response's status: "in_progress", "completed", "incomplete", "failed".
	var status := ""
	## "completed", or the incomplete reason ("max_output_tokens", "content_filter").
	var stop_reason := ""
	## A response.completed or response.incomplete arrived.
	var complete := false
	var error_code := ""
	var error_message := ""
	## The refusal text, when the model refused.
	var refusal := ""
	var _buf := PackedByteArray()
	var _data := PackedStringArray()
	var _event := ""
	## output_index -> finished item (from response.output_item.done).
	var _items := {}
	## output_index -> {type, phase} from response.output_item.added.
	var _kinds := {}
	var _text := ""

	## The interface's usage from a Responses usage object.
	static func usage_from(u: Dictionary) -> Dictionary:
		var d: Dictionary = {}
		if typeof(u.get("input_tokens_details")) == TYPE_DICTIONARY:
			d = u["input_tokens_details"]
		var w: Dictionary = {}
		if typeof(d.get("cache_write_tokens_details")) == TYPE_DICTIONARY:
			w = d["cache_write_tokens_details"]
		var total := _count(u, "input_tokens")
		var cached := _count(d, "cached_tokens")
		var write := _count(d, "cache_write_tokens")
		return {"input": maxi(0, total - cached - write), "cache_write": write,
			"cache_write_1h": mini(_count(w, "ttl_12h_tokens"), write), "cache_read": cached,
			"output": _count(u, "output_tokens")}

	static func _count(d: Dictionary, key: String) -> int:
		var v: Variant = d.get(key)
		return int(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else 0

	static func reasoning_of(u: Dictionary) -> int:
		if typeof(u.get("output_tokens_details")) == TYPE_DICTIONARY:
			var d: Dictionary = u["output_tokens_details"]
			if d.get("reasoning_tokens") != null:
				return int(d["reasoning_tokens"])
		return 0

	func feed(bytes: PackedByteArray) -> PackedStringArray:
		var out := PackedStringArray()
		_buf.append_array(bytes)
		var start := 0
		while true:
			var nl := _buf.find(10, start)
			if nl < 0:
				break
			var s := _buf.slice(start, nl).get_string_from_utf8()
			start = nl + 1
			if s.ends_with("\r"):
				s = s.substr(0, s.length() - 1)
			_field(s, out)
		if start > 0:
			_buf = _buf.slice(start)
		return out

	## End of the stream: a last event with no blank line after it. A text line still open is not emitted (its part
	## never finished, so it may be cut off); a finished part's last line was emitted at its output_text.done.
	func close() -> PackedStringArray:
		var out := PackedStringArray()
		if not _buf.is_empty():
			_field(_buf.get_string_from_utf8(), out)
			_buf = PackedByteArray()
		_dispatch(out)
		return out

	## The finished output items, in output order, for replay.
	func items() -> Array:
		var keys := _items.keys()
		keys.sort()
		var out: Array = []
		for k: int in keys:
			out.append(_items[k])
		return out

	func _field(s: String, out: PackedStringArray) -> void:
		if s == "":
			_dispatch(out)
		elif s.begins_with(":"):
			return
		elif s.begins_with("data:"):
			_data.append(s.substr(6) if s.begins_with("data: ") else s.substr(5))
		elif s.begins_with("event:"):
			_event = s.substr(6).strip_edges()

	func _dispatch(out: PackedStringArray) -> void:
		if _data.is_empty():
			_event = ""
			return
		var text := "\n".join(_data)
		_data.clear()
		var fallback_type := _event
		_event = ""
		var j := JSON.new()
		if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
			return
		var d: Dictionary = j.data
		var idx := int(d.get("output_index", -1)) if d.get("output_index") != null else -1
		match str(d.get("type", fallback_type)):
			"response.created", "response.in_progress", "response.queued":
				_response(d.get("response"))
			"response.output_item.added":
				if typeof(d.get("item")) == TYPE_DICTIONARY:
					_kind(idx, d["item"])
			"response.output_item.done":
				if typeof(d.get("item")) == TYPE_DICTIONARY:
					var item: Dictionary = d["item"]
					_items[idx] = item
					_kind(idx, item)
					if str(item.get("type", "")) == "message" and refusal == "" \
							and typeof(item.get("content")) == TYPE_ARRAY:
						for part: Variant in item["content"]:
							if typeof(part) == TYPE_DICTIONARY and str(part.get("type", "")) == "refusal":
								refusal = str(part.get("refusal", ""))
			"response.output_text.delta":
				if _speaks(idx):
					_on_text(str(d.get("delta", "")), out)
			"response.output_text.done", "response.content_part.done":
				if _speaks(idx):
					_flush(out)
			"response.refusal.delta":
				refusal += str(d.get("delta", ""))
			"response.refusal.done":
				if d.get("refusal") != null:
					refusal = str(d["refusal"])
			"response.completed", "response.incomplete":
				_response(d.get("response"))
				complete = true
			"response.failed":
				_response(d.get("response"))
				var r: Variant = d.get("response")
				var failure: Variant = r.get("error") if typeof(r) == TYPE_DICTIONARY else null
				error_code = "failed"
				if typeof(failure) == TYPE_DICTIONARY:
					if failure.get("code") != null:
						error_code = str(failure["code"])
					error_message = str(failure.get("message", ""))
			"error":
				# Documented with code and message at the top level; a nested "error" object is read too.
				var ev: Dictionary = d["error"] if typeof(d.get("error")) == TYPE_DICTIONARY else d
				error_code = str(ev["code"]) if ev.get("code") != null else "error"
				error_message = str(ev.get("message", ""))

	func _response(r: Variant) -> void:
		if typeof(r) != TYPE_DICTIONARY:
			return
		if r.get("model") != null:
			model = str(r["model"])
		if r.get("id") != null:
			response_id = str(r["id"])
		if r.get("status") != null:
			status = str(r["status"])
			if status == "completed":
				stop_reason = "completed"
		if typeof(r.get("incomplete_details")) == TYPE_DICTIONARY and r["incomplete_details"].get("reason") != null:
			stop_reason = str(r["incomplete_details"]["reason"])
		if typeof(r.get("usage")) == TYPE_DICTIONARY:
			usage = usage_from(r["usage"])
			reasoning_tokens = reasoning_of(r["usage"])

	func _kind(idx: int, item: Dictionary) -> void:
		_kinds[idx] = {"type": str(item.get("type", "")),
			"phase": str(item["phase"]) if item.get("phase") != null else ""}

	## Whether text at this output index is the model's answer (a message, not a commentary preamble).
	func _speaks(idx: int) -> bool:
		var k: Dictionary = _kinds.get(idx, {})
		if k.is_empty():
			return true
		return str(k["type"]) == "message" and str(k["phase"]) != "commentary"

	func _on_text(t: String, out: PackedStringArray) -> void:
		_text += t
		var parts := _text.split("\n")
		for i in parts.size() - 1:
			var l := parts[i].strip_edges()
			if l != "":
				out.append(l)
		_text = parts[parts.size() - 1]

	func _flush(out: PackedStringArray) -> void:
		var l := _text.strip_edges()
		_text = ""
		if l != "":
			out.append(l)
