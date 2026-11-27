extends SceneTree

## The companion's providers (scripts/companion/companion_provider*.gd; docs/companion.md, "Wire format"), with no
## socket: a recorded stream (a thinking block with its signature, text lines split across deltas, an unknown block
## type and an unknown event) fed through the SSE parser whole, a byte at a time, at awkward boundaries (inside a
## multi-byte character, inside "data:", between \r and \n) and with CRLF line ends: the same lines, content array,
## usage and stop reason every time. A refusal, an error event and a stream cut short. The request body (models,
## no sampling or thinking fields, effort, max_tokens, the fallback for Opus and Sonnet only, cache control on the
## last system block with the one-hour TTL and at the top level) and the exact replay of an earlier response; the
## headers; the HTTP error mapping; whole numbers written as integers. The fake provider's timing.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_provider.gd

const Claude := preload("res://scripts/companion/companion_provider_claude.gd")
const Fake := preload("res://scripts/companion/companion_provider_fake.gd")
const FIXTURE := "res://tests/fixtures/companion/stream_thinking.sse"

const WANT_LINES := [
	"{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:12:34.5\","
		+ "\"text\":\"He has rehearsed that in the mirror — twice.\",\"priority\":2}",
	"{\"type\":\"remark\",\"id\":\"r0002\",\"at\":\"00:12:51.0\","
		+ "\"text\":\"Note the tie. It gets worse.\",\"priority\":1}",
	"{\"type\":\"none\"}",
]

var _failures := 0
var _checks := 0
var _now := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var bytes := FileAccess.get_file_as_bytes(FIXTURE)
	_check("fixture read", bytes.size() > 1000)
	var whole := _feed([bytes])
	_check_stream("whole", whole)
	var singles: Array[PackedByteArray] = []
	for i in bytes.size():
		singles.append(bytes.slice(i, i + 1))
	_check_stream("a byte at a time", _feed(singles))
	# Awkward cuts: inside the em dash (a three-byte character), inside "data:", mid-line in a text delta.
	var dash := bytes.find(0xE2)
	var data_at := _find(bytes, "data: {\"type\":\"content_block_delta\",\"index\":1".to_utf8_buffer())
	var mid := _find(bytes, "\\\"rem\"}}".to_utf8_buffer())
	_check("cut points found", dash > 0 and data_at > 0 and mid > 0)
	var cuts := [dash + 1, dash + 2, data_at + 2, data_at + 5, mid + 3]
	_check_stream("cut inside a character, inside data:, mid-line", _feed(_split(bytes, cuts)))
	var odd: Array[PackedByteArray] = []
	var i := 0
	var size := 1
	while i < bytes.size():
		odd.append(bytes.slice(i, i + size))
		i += size
		size = size % 37 + 7
	_check_stream("odd chunk sizes", _feed(odd))
	var crlf := bytes.get_string_from_utf8().replace("\n", "\r\n").to_utf8_buffer()
	var crlf_cut := _find(crlf, "\r\n".to_utf8_buffer())
	_check_stream("CRLF, cut between \\r and \\n", _feed(_split(crlf, [crlf_cut + 1, crlf_cut + 300])))
	_more_streams()
	_body()
	_errors()
	_fake()
	print("test_companion_provider: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


func _check_stream(how: String, r: Dictionary) -> void:
	var p: Claude.SseStream = r["parser"]
	_check("%s: three lines, in order, the first before the stream ends (%s)" % [how, r["lines"]],
			r["lines"] == PackedStringArray(WANT_LINES) and int(r["first_at"]) >= 0
			and (int(r["chunks"]) < 100 or int(r["first_at"]) < int(r["chunks"]) - 100))
	var c := p.content()
	_check("%s: content is thinking, text, the unknown block" % how, c.size() == 3 and c[0]["type"] == "thinking"
			and c[1]["type"] == "text" and c[2]["type"] == "mystery_block")
	_check("%s: thinking and its signature rebuilt" % how, c[0]["thinking"] == "The tie line lands at 00:12:30."
			and c[0]["signature"] == "c2lnbmF0dXJlLWZvci10ZXN0cw==")
	_check("%s: the text block holds the whole text" % how, c[1]["text"] == "\n".join(PackedStringArray(
			[WANT_LINES[0], WANT_LINES[1], "", WANT_LINES[2]])))
	_check("%s: the unknown block kept, its string delta appended" % how, c[2]["payload"] == "kept as is"
			and int(c[2]["count"]) == 3)
	_check("%s: usage" % how, p.usage == {"input": 212, "cache_write": 3100, "cache_write_1h": 2500,
		"cache_read": 18000, "output": 96})
	_check("%s: model, stop reason, complete" % how, p.model == "claude-opus-5-5" and p.stop_reason == "end_turn"
			and p.complete and p.error_type == "")


func _feed(chunks: Array) -> Dictionary:
	var p := Claude.SseStream.new()
	var lines := PackedStringArray()
	var first_at := -1
	for k in chunks.size():
		var got := p.feed(chunks[k])
		if not got.is_empty() and first_at < 0:
			first_at = k
		lines.append_array(got)
	lines.append_array(p.close())
	return {"parser": p, "lines": lines, "first_at": first_at, "chunks": chunks.size()}


func _more_streams() -> void:
	var refusal := ("event: message_start\ndata: {\"type\":\"message_start\","
		+ "\"message\":{\"model\":\"claude-opus-5-5\","
		+ "\"usage\":{\"input_tokens\":10,\"cache_creation_input_tokens\":0,\"cache_read_input_tokens\":0}}}\n\n"
		+ "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"refusal\",\"stop_details\":{\"type\":"
		+ "\"refusal\",\"category\":\"cyber\"}},\"usage\":{\"output_tokens\":0}}\n\n"
		+ "data: {\"type\":\"message_stop\"}\n\n")
	var r := _feed([refusal.to_utf8_buffer()])
	var p: Claude.SseStream = r["parser"]
	_check("a refusal: no lines, stop reason refusal, the category kept", r["lines"].is_empty()
			and p.stop_reason == "refusal" and p.refusal_category == "cyber" and p.content().is_empty())
	var err := ("data: {\"type\":\"message_start\",\"message\":{\"usage\":{\"input_tokens\":5}}}\n\n"
		+ "event: error\ndata: {\"type\":\"error\","
		+ "\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}\n\n")
	p = _feed([err.to_utf8_buffer()])["parser"]
	_check("an error event", p.error_type == "overloaded_error" and p.error_message == "Overloaded"
			and Claude.map_error_type(p.error_type) == "busy" and not p.complete)
	var cut := ("data: {\"type\":\"content_block_start\",\"index\":0,"
		+ "\"content_block\":{\"type\":\"text\",\"text\":\"\"}}\n\n"
		+ "data: {\"type\":\"content_block_delta\",\"index\":0,"
		+ "\"delta\":{\"type\":\"text_delta\",\"text\":\"{\\\"a\\\":1}\\n{\\\"b\"}}")
	r = _feed([cut.to_utf8_buffer()])
	_check("a stream cut short: the complete line only, not complete (%s)" % [r["lines"]],
			r["lines"] == PackedStringArray(["{\"a\":1}"]) and not (r["parser"] as Claude.SseStream).complete)
	var junk := ": comment\n\ndata: not json\n\nevent: x\ndata: {\"no_type\":1}\n\ndata: [1]\n\n"
	r = _feed([junk.to_utf8_buffer()])
	_check("comments, bad JSON and unknown shapes tolerated", r["lines"].is_empty())
	var tool := ("data: {\"type\":\"content_block_start\",\"index\":0,"
		+ "\"content_block\":{\"type\":\"tool_use\",\"id\":\"t1\",\"name\":\"x\",\"input\":{}}}\n\n"
		+ "data: {\"type\":\"content_block_delta\",\"index\":0,"
		+ "\"delta\":{\"type\":\"input_json_delta\",\"partial_json\":\"{\\\"n\\\": \"}}\n\n"
		+ "data: {\"type\":\"content_block_delta\",\"index\":0,"
		+ "\"delta\":{\"type\":\"input_json_delta\",\"partial_json\":\"2}\"}}\n\n"
		+ "data: {\"type\":\"content_block_stop\",\"index\":0}\n\n")
	var tc: Array = (_feed([tool.to_utf8_buffer()])["parser"] as Claude.SseStream).content()
	_check("a block type with JSON deltas rebuilt and written back with an integer",
			Claude.to_json(tc[0]) == "{\"type\":\"tool_use\",\"id\":\"t1\",\"name\":\"x\",\"input\":{\"n\":2}}")


func _body() -> void:
	var parsed := _feed([FileAccess.get_file_as_bytes(FIXTURE)])["parser"] as Claude.SseStream
	var replay := {7: parsed.content()}
	var req := {"model": "claude-opus-5-5", "system": ["fixed voice", "notes"], "max_tokens": 8000, "effort": "low",
		"turns": [{"role": "user", "text": "<now>00:00:00</now>"}, {"role": "assistant", "id": 7, "text": "x"},
			{"role": "user", "text": "<now>00:00:35</now>"}, {"role": "assistant", "id": 99, "text": "fallback"},
			{"role": "user", "text": "third"}]}
	var b := Claude.build_body(req, replay)
	_check("model, max_tokens 8000, stream", b["model"] == "claude-opus-5-5" and b["max_tokens"] == 8000
			and b["stream"] == true)
	_check("no temperature, top_p, top_k or thinking", not (b.has("temperature") or b.has("top_p") or b.has("top_k")
			or b.has("thinking")))
	_check("effort from the request", b["output_config"] == {"effort": "low"})
	_check("one-hour cache on the last system block only", not b["system"][0].has("cache_control")
			and b["system"][1]["cache_control"] == {"type": "ephemeral", "ttl": "1h"})
	_check("top-level cache control for the conversation", b["cache_control"] == {"type": "ephemeral"})
	_check("fallbacks default on Opus", b["fallbacks"] == "default")
	_check("roles alternate", b["messages"].map(func(m: Dictionary) -> String: return m["role"])
			== ["user", "assistant", "user", "assistant", "user"])
	_check("the earlier response replayed exactly, thinking and signature first",
			Claude.to_json(b["messages"][1]["content"]) == Claude.to_json(parsed.content())
			and b["messages"][1]["content"][0]["signature"] == "c2lnbmF0dXJlLWZvci10ZXN0cw==")
	_check("an unknown id falls back to the text",
			b["messages"][3]["content"] == [{"type": "text", "text": "fallback"}])
	var json := Claude.to_json(b)
	_check("written JSON parses back the same", JSON.parse_string(json) == JSON.parse_string(JSON.stringify(b)))
	_check("max_tokens written as an integer", json.contains("\"max_tokens\":8000,"))
	_check("the unknown block's count written as 3, not 3.0", json.contains("\"count\":3}"))
	for e in ["medium", "high", "xhigh", "max"]:
		req["effort"] = e
		_check("effort %s reaches the body" % e, Claude.build_body(req, replay)["output_config"] == {"effort": e})
	req["effort"] = "extreme"
	_check("an unknown effort falls back to low", Claude.build_body(req, replay)["output_config"]["effort"] == "low")
	req.erase("effort")
	_check("no effort: low", Claude.build_body(req, replay)["output_config"]["effort"] == "low")
	req["model"] = ""
	_check("no model: the default", Claude.build_body(req, replay)["model"] == "claude-opus-5-5")
	var cp := Claude.new("k")
	_check("models() and efforts() for a settings page", cp.models().size() == 3
			and cp.models()[0] == {"id": "claude-opus-5-5", "name": "Claude Opus 5.5"}
			and cp.efforts() == ["low", "medium", "high", "xhigh", "max"])
	req["model"] = "claude-haiku-5-5"
	_check("no fallbacks on Haiku", not Claude.build_body(req, replay).has("fallbacks"))
	req["model"] = "claude-sonnet-5-5"
	_check("fallbacks on Sonnet", Claude.build_body(req, replay)["fallbacks"] == "default")
	var h := Claude.headers("claude-opus-5-5", "KEY")
	_check("headers", h.has("content-type: application/json") and h.has("x-api-key: KEY")
			and h.has("anthropic-version: 2026-10-21") and h.has("anthropic-beta: server-side-fallback-2026-07-01"))
	_check("no beta header on Haiku", Array(Claude.headers("claude-haiku-5-5", "KEY")).all(
			func(x: String) -> bool: return not x.begins_with("anthropic-beta")))
	_check("the three models, Opus first", Claude.MODELS == ["claude-opus-5-5", "claude-sonnet-5-5",
		"claude-haiku-5-5"] and Claude.DEFAULT_MODEL == "claude-opus-5-5")
	_check("to_json escapes and numbers", Claude.to_json({"a": "q\"\n", "b": 1.5, "c": 2.0, "d": null, "e": [true]})
			== "{\"a\":\"q\\\"\\n\",\"b\":1.5,\"c\":2,\"d\":null,\"e\":[true]}")


func _errors() -> void:
	var body := "{\"type\":\"error\",\"error\":{\"type\":\"invalid_request_error\",\"message\":\"messages: bad\"}}"
	var e := Claude.map_http_error(400, {}, body)
	_check("400 -> bad_request with the message", e["error"] == "bad_request" and e["message"] == "messages: bad")
	_check("401 and 403 -> auth", Claude.map_http_error(401, {}, "")["error"] == "auth"
			and Claude.map_http_error(403, {}, "")["error"] == "auth")
	e = Claude.map_http_error(429, {"retry-after": "12"}, "")
	_check("429 -> busy with retry-after", e["error"] == "busy" and e["retry_after"] == 12.0)
	_check("529 and 500 -> busy, no retry-after", Claude.map_http_error(529, {}, "")["error"] == "busy"
			and Claude.map_http_error(500, {}, "")["retry_after"] == -1.0)
	_check("a date retry-after is ignored",
			Claude.map_http_error(503, {"retry-after": "Wed, 21 Oct 2026 07:28:00 GMT"}, "")["retry_after"] == -1.0)
	_check("auth error event", Claude.map_error_type("authentication_error") == "auth"
			and Claude.map_error_type("invalid_request_error") == "bad_request")


func _fake() -> void:
	var f := Fake.new(func() -> int: return _now)
	var got: Array = []
	var done: Array = []
	f.line.connect(func(id: int, text: String) -> void: got.append([id, text, _now]))
	f.finished.connect(func(id: int, r: Dictionary) -> void: done.append([id, r]))
	f.queue_response({"lines": ["a", "b"], "first_ms": 500, "between_ms": 300,
		"usage": {"input": 3, "output": 4}})
	f.queue_response({"lines": [], "error": "busy", "retry_after": 5.0, "first_ms": 100})
	var id := f.stream({"model": "claude-opus-5-5", "turns": []})
	f.poll()
	_check("fake: nothing from stream() or before its time", got.is_empty() and done.is_empty())
	_now = 500
	f.poll()
	_now = 799
	f.poll()
	_check("fake: the first line at 500 ms", got.size() == 1 and got[0][1] == "a" and got[0][2] == 500)
	_now = 900
	f.poll()
	_check("fake: the second at 800, finished after its tail", got.size() == 2 and done.size() == 1
			and done[0][1]["ok"] and done[0][1]["usage"]["output"] == 4 and done[0][1]["replayable"]
			and done[0][1]["latency_first_line_ms"] == 500 and done[0][0] == id)
	var id2 := f.stream({"model": "m", "turns": []})
	_now = 1100
	f.poll()
	_check("fake: a scripted failure", done.size() == 2 and not done[1][1]["ok"] and done[1][1]["error"] == "busy"
			and done[1][1]["retry_after"] == 5.0 and not done[1][1]["replayable"])
	var id3 := f.stream({"model": "m", "turns": []})
	f.cancel(id3)
	_now = 5000
	f.poll()
	_check("fake: a cancelled call emits nothing", done.size() == 2 and f.cancelled == [id3] and id2 != id3)
	_check("fake: requests recorded", f.requests.size() == 3)


static func _find(hay: PackedByteArray, needle: PackedByteArray) -> int:
	for i in hay.size() - needle.size():
		if hay.slice(i, i + needle.size()) == needle:
			return i
	return -1


static func _split(bytes: PackedByteArray, cuts: Array) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	var prev := 0
	cuts.sort()
	for c: int in cuts:
		out.append(bytes.slice(prev, c))
		prev = c
	out.append(bytes.slice(prev))
	return out


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
