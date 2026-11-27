extends "res://scripts/companion/companion_provider.gd"

## The Claude Messages API as a companion provider (docs/companion.md, "Wire format"), over raw HTTPS with Godot's
## HTTPClient: there is no SDK for GDScript.
##
## Polled per frame on the main thread, not on a worker thread: HTTPClient's resolve, connect, TLS handshake and body
## reads all advance a step at a time inside poll() without blocking, so the session's tick drives it and every
## signal is emitted on the main thread with no locking or deferred calls. The cost is one poll per frame while a call
## is open (a few microseconds when nothing has arrived) and at most a frame (~11 ms) of added latency. The connection
## is kept open between calls (keep-alive), so later calls skip the TLS handshake.
##
##   var p := preload("res://scripts/companion/companion_provider_claude.gd").new(api_key)
##   p.stream(request) -> id; p.poll() every frame; p.cancel(id); signals line / finished (companion_provider.gd)
##   p.models() -> [{id, name}], p.efforts(); MODELS, DEFAULT_MODEL, EFFORTS, DEFAULT_EFFORT
##   model_of(request), effort_of(request) (static: the model and effort that will be sent)
## Testable without a socket:
##   build_body(request, replay) -> Dictionary, headers(model, key) -> PackedStringArray, to_json(value) -> String,
##   map_http_error(status, headers, body_text) -> {error, message, retry_after},
##   SseStream.new(): feed(bytes) -> PackedStringArray of complete output lines; close(); content(); usage; model;
##   stop_reason; complete; error_type; error_message
##
## History is replayed exactly: each response's content array (thinking blocks with their signatures, text blocks,
## and any block type this script does not know, as received) is rebuilt from the stream, kept per call id, and sent
## back unchanged and in order as that assistant turn on every later call.

const HOST := "api.anthropic.com"
const PORT := 443
const PATH := "/v1/messages"
const API_VERSION := "2026-10-21"
const MODELS: Array[String] = ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"]
const MODEL_NAMES := {"claude-opus-5-5": "Claude Opus 5.5", "claude-sonnet-5-5": "Claude Sonnet 5.5",
	"claude-haiku-5-5": "Claude Haiku 5.5"}
const DEFAULT_MODEL := "claude-opus-5-5"
## output_config.effort values; the request's, or DEFAULT_EFFORT for a missing or unknown one. The companion loop
## is latency-bound: low. Thinking itself is never configured (it cannot be turned off on Opus 5.5; leaving the
## field out is right on all three).
const EFFORTS: Array[String] = ["low", "medium", "high", "xhigh", "max"]
const DEFAULT_EFFORT := "low"
## Server-side refusal fallback: Opus and Sonnet only, not Haiku.
const FALLBACK_MODELS: Array[String] = ["claude-opus-5-5", "claude-sonnet-5-5"]
const FALLBACK_BETA := "server-side-fallback-2026-07-01"
## The system prompt is fixed for the programme and a viewer may pause for longer than five minutes: one hour.
const SYSTEM_CACHE_TTL := "1h"
## The growing conversation: the default five-minute cache (no ttl field). Longer TTL first, as the API requires.
const THREAD_CACHE_CONTROL := {"type": "ephemeral"}
const MAX_TOKENS := 8000
const CONNECT_TIMEOUT_MS := 10000
## No bytes for this long (the stream sends pings while the model thinks): a network failure.
const IDLE_TIMEOUT_MS := 45000
const TOTAL_TIMEOUT_MS := 180000
const MAX_ERROR_BODY := 65536

enum { CONNECTING, REQUESTING, BODY }

var api_key := ""
## Responses to replay: call id -> content array.
var _replay := {}
var _calls := {}
var _idle: HTTPClient
var _next_id := 1


func _init(key := "") -> void:
	api_key = key


func provider_name() -> String:
	return "claude"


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
	return e if EFFORTS.has(e) else DEFAULT_EFFORT


func stream(request: Dictionary) -> int:
	var id := _next_id
	_next_id += 1
	var model := model_of(request)
	var c := {"id": id, "t0": Time.get_ticks_msec(), "last": Time.get_ticks_msec(), "state": CONNECTING,
		"body": to_json(build_body(request, _replay)), "headers": headers(model, api_key), "code": 0,
		"resp_headers": {}, "err_body": PackedByteArray(), "failed": "", "first_line": -1, "parser": SseStream.new()}
	if _idle != null:
		_idle.poll()
	if _idle != null and _idle.get_status() == HTTPClient.STATUS_CONNECTED:
		c["client"] = _idle
		_idle = null
	else:
		var client := HTTPClient.new()
		var err := client.connect_to_host(HOST, PORT, TLSOptions.client())
		c["client"] = client
		if err != OK:
			c["failed"] = "can't connect: %s" % error_string(err)
	_calls[id] = c
	return id


func cancel(id: int) -> void:
	var c: Dictionary = _calls.get(id, {})
	if c.is_empty():
		return
	_calls.erase(id)
	(c["client"] as HTTPClient).close()


func poll() -> void:
	for id: int in _calls.keys():
		if not _calls.has(id):
			continue
		var c: Dictionary = _calls[id]
		if c["failed"] == "":
			_step(c)
		if c.get("done", false) or c["failed"] != "":
			_calls.erase(id)
			finished.emit(id, _finish(c))


## Forget the stored responses (a new programme).
func reset() -> void:
	_replay.clear()


func _step(c: Dictionary) -> void:
	var client: HTTPClient = c["client"]
	var now := Time.get_ticks_msec()
	client.poll()
	var st := client.get_status()
	match int(c["state"]):
		CONNECTING:
			if st == HTTPClient.STATUS_CONNECTED:
				var err := client.request(HTTPClient.METHOD_POST, PATH, c["headers"], c["body"])
				if err != OK:
					c["failed"] = "request failed: %s" % error_string(err)
					return
				c["state"] = REQUESTING
				c["last"] = now
			elif st == HTTPClient.STATUS_RESOLVING or st == HTTPClient.STATUS_CONNECTING:
				if now - int(c["t0"]) > CONNECT_TIMEOUT_MS:
					c["failed"] = "timed out connecting"
			else:
				c["failed"] = "can't connect (status %d)" % st
		REQUESTING:
			if st == HTTPClient.STATUS_REQUESTING:
				if now - int(c["last"]) > IDLE_TIMEOUT_MS:
					c["failed"] = "timed out waiting for a response"
			elif client.has_response():
				c["code"] = client.get_response_code()
				var h := {}
				for line_text in client.get_response_headers():
					var i := line_text.find(":")
					if i > 0:
						h[line_text.substr(0, i).strip_edges().to_lower()] = line_text.substr(i + 1).strip_edges()
				c["resp_headers"] = h
				c["state"] = BODY
				c["last"] = now
				_read_body(c)
			else:
				c["failed"] = "connection lost (status %d)" % st
		BODY:
			_read_body(c)
	if c["failed"] == "" and not c.get("done", false):
		if now - int(c["last"]) > IDLE_TIMEOUT_MS or now - int(c["t0"]) > TOTAL_TIMEOUT_MS:
			c["failed"] = "timed out reading the response"


func _read_body(c: Dictionary) -> void:
	var client: HTTPClient = c["client"]
	for i in 64:
		var st := client.get_status()
		if st != HTTPClient.STATUS_BODY:
			c["done"] = true
			if st == HTTPClient.STATUS_CONNECTED:
				_idle = client
			return
		var chunk := client.read_response_body_chunk()
		if chunk.is_empty():
			client.poll()
			if client.get_status() == HTTPClient.STATUS_BODY:
				return
			continue
		c["last"] = Time.get_ticks_msec()
		if int(c["code"]) == 200:
			for text in (c["parser"] as SseStream).feed(chunk):
				if int(c["first_line"]) < 0:
					c["first_line"] = Time.get_ticks_msec() - int(c["t0"])
				line.emit(c["id"], text)
				if not _calls.has(c["id"]):
					return
		elif (c["err_body"] as PackedByteArray).size() < MAX_ERROR_BODY:
			(c["err_body"] as PackedByteArray).append_array(chunk)


func _finish(c: Dictionary) -> Dictionary:
	var r := make_result()
	r["status"] = int(c["code"])
	r["total_ms"] = Time.get_ticks_msec() - int(c["t0"])
	r["latency_first_line_ms"] = int(c["first_line"])
	var p: SseStream = c["parser"]
	if int(c["code"]) == 200:
		for text in p.close():
			line.emit(c["id"], text)
	r["usage"] = p.usage.duplicate()
	r["model"] = p.model
	r["stop_reason"] = p.stop_reason
	if c["failed"] != "":
		(c["client"] as HTTPClient).close()
		r["error"] = "network"
		r["message"] = c["failed"]
		return r
	if int(c["code"]) != 200:
		var e := map_http_error(int(c["code"]), c["resp_headers"],
				(c["err_body"] as PackedByteArray).get_string_from_utf8())
		r["error"] = e["error"]
		r["message"] = e["message"]
		r["retry_after"] = e["retry_after"]
		return r
	if p.error_type != "":
		r["error"] = map_error_type(p.error_type)
		r["message"] = p.error_message
		return r
	# The stop reason before the content: a refusal has no lines to keep and nothing to replay.
	if p.stop_reason == "refusal":
		r["error"] = "refusal"
		r["message"] = p.refusal_category
		return r
	if not p.complete:
		r["error"] = "network"
		r["message"] = "the stream ended early"
		return r
	r["ok"] = true
	var content := p.content()
	if not content.is_empty():
		_replay[int(c["id"])] = content
		r["replayable"] = true
	return r


## The request body (before to_json). `replay` maps call ids to stored content arrays.
static func build_body(request: Dictionary, replay: Dictionary) -> Dictionary:
	var model := model_of(request)
	var system: Array = []
	var blocks: Array = request.get("system", [])
	for i in blocks.size():
		var b := {"type": "text", "text": str(blocks[i])}
		if i == blocks.size() - 1:
			b["cache_control"] = {"type": "ephemeral", "ttl": SYSTEM_CACHE_TTL}
		system.append(b)
	var messages: Array = []
	for turn: Dictionary in request.get("turns", []):
		if str(turn.get("role", "")) == "assistant":
			var content: Variant = replay.get(int(turn.get("id", -1)))
			if content == null:
				content = [{"type": "text", "text": str(turn.get("text", ""))}]
			messages.append({"role": "assistant", "content": content})
		else:
			messages.append({"role": "user", "content": [{"type": "text", "text": str(turn.get("text", ""))}]})
	var body := {"model": model, "max_tokens": int(request.get("max_tokens", MAX_TOKENS)), "stream": true}
	if not system.is_empty():
		body["system"] = system
	body["messages"] = messages
	body["cache_control"] = THREAD_CACHE_CONTROL.duplicate()
	body["output_config"] = {"effort": effort_of(request)}
	if FALLBACK_MODELS.has(model):
		body["fallbacks"] = "default"
	return body


static func headers(model: String, key: String) -> PackedStringArray:
	var h := PackedStringArray(["content-type: application/json", "x-api-key: " + key,
		"anthropic-version: " + API_VERSION, "user-agent: FrameCine-companion/1"])
	if FALLBACK_MODELS.has(model):
		h.append("anthropic-beta: " + FALLBACK_BETA)
	return h


## An HTTP error status -> {error, message, retry_after}: 401/403 "auth"; 429, 5xx (529 too) "busy" with the
## retry-after header's seconds when given; anything else "bad_request" with the body's message.
static func map_http_error(status: int, resp_headers: Dictionary, body_text: String) -> Dictionary:
	var message := ""
	var j := JSON.new()
	if j.parse(body_text) == OK and typeof(j.data) == TYPE_DICTIONARY:
		var e: Variant = (j.data as Dictionary).get("error")
		if typeof(e) == TYPE_DICTIONARY:
			message = str((e as Dictionary).get("message", ""))
	if message == "":
		message = body_text.substr(0, 300)
	var retry := -1.0
	var ra := str(resp_headers.get("retry-after", "")).strip_edges()
	if ra.is_valid_float():
		retry = maxf(0.0, float(ra))
	var error := "bad_request"
	if status == 401 or status == 403:
		error = "auth"
	elif status == 429 or status >= 500:
		error = "busy"
	return {"error": error, "message": message, "retry_after": retry}


## An "error" event's error.type -> the provider's error name.
static func map_error_type(t: String) -> String:
	match t:
		"authentication_error", "permission_error":
			return "auth"
		"invalid_request_error", "not_found_error", "request_too_large":
			return "bad_request"
	return "busy"


## JSON text for the wire. Whole numbers are written without a fraction (Godot parses every JSON number as a float,
## and the API wants integers where it wants integers); strings and keys are escaped by JSON.stringify.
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


## The Server-Sent Events of one streamed response: parses by each data JSON's own "type", rebuilds the content
## array, and returns the output lines of the text blocks as their newlines arrive. Unknown event and block types are
## tolerated (unknown blocks are kept as received, with any string deltas appended to their fields).
class SseStream:
	var usage := {"input": 0, "cache_write": 0, "cache_write_1h": 0, "cache_read": 0, "output": 0}
	var model := ""
	var stop_reason := ""
	var refusal_category := ""
	## A message_stop arrived.
	var complete := false
	var error_type := ""
	var error_message := ""
	var _buf := PackedByteArray()
	var _data := PackedStringArray()
	var _event := ""
	var _blocks := {}
	var _partial_json := {}
	var _text := ""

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

	## End of the stream: a last event with no blank line after it. A text line still open is not emitted (its block
	## never stopped, so it may be cut off); a finished block's last line was emitted at its content_block_stop.
	func close() -> PackedStringArray:
		var out := PackedStringArray()
		if not _buf.is_empty():
			_field(_buf.get_string_from_utf8(), out)
			_buf = PackedByteArray()
		_dispatch(out)
		return out

	## The content array, in index order, for replay.
	func content() -> Array:
		var keys := _blocks.keys()
		keys.sort()
		var out: Array = []
		for k: int in keys:
			out.append(_blocks[k])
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
		var j := JSON.new()
		var fallback_type := _event
		_event = ""
		if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
			return
		var d: Dictionary = j.data
		match str(d.get("type", fallback_type)):
			"message_start":
				var m: Dictionary = d.get("message", {}) if typeof(d.get("message")) == TYPE_DICTIONARY else {}
				model = str(m.get("model", ""))
				if typeof(m.get("usage")) == TYPE_DICTIONARY:
					_usage(m["usage"])
			"content_block_start":
				var b: Variant = d.get("content_block")
				if typeof(b) == TYPE_DICTIONARY:
					var idx := int(d.get("index", _blocks.size()))
					_blocks[idx] = b
					if str(b.get("type", "")) == "text" and str(b.get("text", "")) != "":
						_on_text(str(b["text"]), out)
			"content_block_delta":
				_delta(int(d.get("index", -1)), d.get("delta"), out)
			"content_block_stop":
				var idx := int(d.get("index", -1))
				if _partial_json.has(idx) and _blocks.has(idx):
					var pj := JSON.new()
					if pj.parse(_partial_json[idx]) == OK:
						_blocks[idx]["input"] = pj.data
					_partial_json.erase(idx)
				if _blocks.has(idx) and str(_blocks[idx].get("type", "")) == "text":
					_flush(out)
			"message_delta":
				var delta: Variant = d.get("delta")
				if typeof(delta) == TYPE_DICTIONARY:
					if delta.get("stop_reason") != null:
						stop_reason = str(delta["stop_reason"])
					if typeof(delta.get("stop_details")) == TYPE_DICTIONARY:
						refusal_category = str(delta["stop_details"].get("category", ""))
				if typeof(d.get("usage")) == TYPE_DICTIONARY:
					_usage(d["usage"])
			"message_stop":
				complete = true
			"error":
				var e: Variant = d.get("error")
				error_type = str(e.get("type", "error")) if typeof(e) == TYPE_DICTIONARY else "error"
				error_message = str(e.get("message", "")) if typeof(e) == TYPE_DICTIONARY else ""

	func _delta(idx: int, delta: Variant, out: PackedStringArray) -> void:
		if typeof(delta) != TYPE_DICTIONARY or not _blocks.has(idx):
			return
		var b: Dictionary = _blocks[idx]
		match str(delta.get("type", "")):
			"text_delta":
				var t := str(delta.get("text", ""))
				b["text"] = str(b.get("text", "")) + t
				if str(b.get("type", "")) == "text":
					_on_text(t, out)
			"thinking_delta":
				b["thinking"] = str(b.get("thinking", "")) + str(delta.get("thinking", ""))
			"signature_delta":
				b["signature"] = str(b.get("signature", "")) + str(delta.get("signature", ""))
			"input_json_delta":
				_partial_json[idx] = str(_partial_json.get(idx, "")) + str(delta.get("partial_json", ""))
			"citations_delta":
				if typeof(b.get("citations")) != TYPE_ARRAY:
					b["citations"] = []
				b["citations"].append(delta.get("citation"))
			_:
				# Unknown delta: append its string fields to the block's string fields of the same name.
				for k: String in delta:
					if k != "type" and typeof(delta[k]) == TYPE_STRING and typeof(b.get(k)) == TYPE_STRING:
						b[k] = str(b[k]) + str(delta[k])

	func _usage(u: Dictionary) -> void:
		if u.get("input_tokens") != null:
			usage["input"] = int(u["input_tokens"])
		if u.get("cache_creation_input_tokens") != null:
			usage["cache_write"] = int(u["cache_creation_input_tokens"])
		if u.get("cache_read_input_tokens") != null:
			usage["cache_read"] = int(u["cache_read_input_tokens"])
		if u.get("output_tokens") != null:
			usage["output"] = int(u["output_tokens"])
		if typeof(u.get("cache_creation")) == TYPE_DICTIONARY:
			var cc: Dictionary = u["cache_creation"]
			if cc.get("ephemeral_1h_input_tokens") != null:
				usage["cache_write_1h"] = int(cc["ephemeral_1h_input_tokens"])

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
