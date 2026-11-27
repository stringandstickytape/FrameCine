extends SceneTree

## The OpenAI companion provider (scripts/companion/companion_provider_openai.gd; docs/companion-openai.md), with no
## socket: a recorded-shape Responses stream (a reasoning item with its encrypted content, text lines split across
## deltas with a multi-byte character, an unknown event, an unknown item type, usage with cached and written tokens
## and reasoning tokens) fed whole, a byte at a time, at awkward boundaries (inside the character, inside "data:",
## between \r and \n) and with CRLF line ends: the same lines, items, usage and status every time. A refusal, an error
## event, a failed response, an incomplete one, a stream cut short and a commentary preamble, through outcome(). The
## request body for a three-turn thread as exact JSON (developer message with the 12-hour breakpoint, the earlier
## response's items replayed, a text fallback, effort, no sampling fields), the effort mapping, the headers, the HTTP
## error mapping (the key never in a message), rate-limit headers.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_provider_openai.gd

const OpenAI := preload("res://scripts/companion/companion_provider_openai.gd")
const FIXTURE := "res://tests/fixtures/companion_openai/stream_reasoning.sse"
const KEY := "sk-proj-TESTKEY0123456789abcdefWXYZ"

const WANT_LINES := [
	"{\"type\":\"remark\",\"id\":\"r0001\",\"at\":\"00:12:34.5\","
		+ "\"text\":\"He has rehearsed that in the mirror — twice.\",\"priority\":2}",
	"{\"type\":\"remark\",\"id\":\"r0002\",\"at\":\"00:12:51.0\",\"text\":\"Note the tie. It gets worse.\",\"priority\":1}",
	"{\"type\":\"none\"}",
]
const REASONING_ITEM := ("{\"id\":\"rs_t1\",\"type\":\"reasoning\",\"summary\":[],\"status\":\"completed\","
	+ "\"encrypted_content\":\"ZW5jcnlwdGVkLXJlYXNvbmluZy1mb3ItdGVzdHM=\"}")
const MYSTERY_ITEM := "{\"id\":\"mx_t1\",\"type\":\"mystery_item\",\"payload\":\"kept as is\",\"count\":3}"

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var bytes := FileAccess.get_file_as_bytes(FIXTURE)
	_check("fixture read", bytes.size() > 1000)
	_check_stream("whole", _feed([bytes]))
	var singles: Array[PackedByteArray] = []
	for i in bytes.size():
		singles.append(bytes.slice(i, i + 1))
	_check_stream("a byte at a time", _feed(singles))
	var dash := bytes.find(0xE2)
	var data_at := _find(bytes, "data: {\"type\":\"response.output_text.delta\"".to_utf8_buffer())
	var mid := _find(bytes, "\"delta\":\"".to_utf8_buffer())
	_check("cut points found", dash > 0 and data_at > 0 and mid > 0)
	_check_stream("cut inside a character, inside data:, inside a delta",
			_feed(_split(bytes, [dash + 1, dash + 2, data_at + 2, data_at + 5, mid + 4])))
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
	_outcomes()
	_body()
	_errors()
	print("test_companion_provider_openai: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


func _check_stream(how: String, r: Dictionary) -> void:
	var p: OpenAI.EventStream = r["parser"]
	_check("%s: three lines, in order, the first before the stream ends (%s)" % [how, r["lines"]],
			r["lines"] == PackedStringArray(WANT_LINES) and int(r["first_at"]) >= 0
			and (int(r["chunks"]) < 100 or int(r["first_at"]) < int(r["chunks"]) - 100))
	var items := p.items()
	_check("%s: items are reasoning, message, the unknown item" % how, items.size() == 3
			and items[0]["type"] == "reasoning" and items[1]["type"] == "message"
			and items[2]["type"] == "mystery_item")
	_check("%s: the finished reasoning item, not the partial one" % how, OpenAI.to_json(items[0]) == REASONING_ITEM)
	_check("%s: the message item holds the whole text and its phase" % how, items[1]["phase"] == "final_answer"
			and items[1]["content"][0]["text"] == "\n".join(PackedStringArray([WANT_LINES[0], WANT_LINES[1], "",
			WANT_LINES[2]])))
	_check("%s: the unknown item kept as received" % how, OpenAI.to_json(items[2]) == MYSTERY_ITEM)
	_check("%s: usage (input is the ordinary part; 12-hour writes apart)" % how, p.usage == {"input": 212,
			"cache_write": 3100, "cache_write_1h": 2500, "cache_read": 18000, "output": 296})
	_check("%s: reasoning tokens" % how, p.reasoning_tokens == 200)
	_check("%s: model, status, stop reason, complete" % how, p.model == "gpt-6.2-sol" and p.status == "completed"
			and p.stop_reason == "completed" and p.complete and p.error_code == "" and p.refusal == ""
			and p.response_id == "resp_t1")


func _feed(chunks: Array) -> Dictionary:
	var p := OpenAI.EventStream.new()
	var lines := PackedStringArray()
	var first_at := -1
	for k in chunks.size():
		var got := p.feed(chunks[k])
		if not got.is_empty() and first_at < 0:
			first_at = k
		lines.append_array(got)
	lines.append_array(p.close())
	return {"parser": p, "lines": lines, "first_at": first_at, "chunks": chunks.size()}


func _sse(events: Array) -> PackedByteArray:
	var s := ""
	for e: Dictionary in events:
		s += "event: %s\ndata: %s\n\n" % [e["type"], JSON.stringify(e)]
	return s.to_utf8_buffer()


func _outcomes() -> void:
	var ok := _feed([FileAccess.get_file_as_bytes(FIXTURE)])["parser"] as OpenAI.EventStream
	var r := OpenAI.outcome(200, "", {}, "", ok)
	_check("a completed stream: ok, replayable, usage and model in the result", r["ok"] and r["replayable"]
			and r["error"] == "" and r["usage"]["cache_read"] == 18000 and r["model"] == "gpt-6.2-sol"
			and r["stop_reason"] == "completed" and r["status"] == 200)
	_check("the result has the interface's keys", r.keys() == OpenAI.make_result().keys())
	var msg := {"id": "msg_r", "type": "message", "status": "in_progress", "role": "assistant", "content": []}
	var refusal := _feed([_sse([
		{"type": "response.created", "response": {"id": "resp_r", "status": "in_progress", "model": "gpt-6.2-sol"}},
		{"type": "response.output_item.added", "output_index": 0, "item": msg},
		{"type": "response.content_part.added", "item_id": "msg_r", "output_index": 0, "content_index": 0,
			"part": {"type": "refusal", "refusal": ""}},
		{"type": "response.refusal.delta", "item_id": "msg_r", "output_index": 0, "content_index": 0,
			"delta": "I can't help "},
		{"type": "response.refusal.delta", "item_id": "msg_r", "output_index": 0, "content_index": 0,
			"delta": "with that."},
		{"type": "response.refusal.done", "item_id": "msg_r", "output_index": 0, "content_index": 0,
			"refusal": "I can't help with that."},
		{"type": "response.completed", "response": {"id": "resp_r", "status": "completed", "model": "gpt-6.2-sol",
			"usage": {"input_tokens": 40, "output_tokens": 7}}}])])
	r = OpenAI.outcome(200, "", {}, "", refusal["parser"])
	_check("a refusal: no lines, error refusal with its text, not replayable", refusal["lines"].is_empty()
			and r["error"] == "refusal" and r["message"] == "I can't help with that." and not r["ok"]
			and not r["replayable"] and r["stop_reason"] == "refusal" and r["usage"]["input"] == 40)
	var err := _feed([_sse([
		{"type": "response.created", "response": {"id": "resp_e", "status": "in_progress"}},
		{"type": "error", "code": "server_error", "message": "Something went wrong", "param": null}])])
	r = OpenAI.outcome(200, "", {}, "", err["parser"])
	_check("an error event: busy, its message, not complete", r["error"] == "busy"
			and r["message"] == "Something went wrong" and not (err["parser"] as OpenAI.EventStream).complete)
	var failed := _feed([_sse([{"type": "response.failed", "response": {"id": "resp_f", "status": "failed",
		"error": {"code": "server_error", "message": "The model failed to generate a response."}}}])])
	r = OpenAI.outcome(200, "", {}, "", failed["parser"])
	_check("a failed response: busy with the message", r["error"] == "busy"
			and r["message"] == "The model failed to generate a response.")
	var cut := ("event: response.output_item.added\ndata: {\"type\":\"response.output_item.added\",\"output_index\":0,"
		+ "\"item\":{\"type\":\"message\",\"id\":\"m\"}}\n\ndata: {\"type\":\"response.output_text.delta\","
		+ "\"output_index\":0,\"delta\":\"{\\\"a\\\":1}\\n{\\\"b\"}")
	var cr := _feed([cut.to_utf8_buffer()])
	r = OpenAI.outcome(200, "", {}, "", cr["parser"])
	_check("a stream cut short: the complete line only, then network (%s)" % [cr["lines"]],
			cr["lines"] == PackedStringArray(["{\"a\":1}"]) and r["error"] == "network")
	var inc := _feed([_sse([
		{"type": "response.output_item.added", "output_index": 0, "item": {"type": "message", "id": "m"}},
		{"type": "response.output_text.delta", "output_index": 0, "delta": "{\"x\":1}\n{\"y\":"},
		{"type": "response.incomplete", "response": {"status": "incomplete",
			"incomplete_details": {"reason": "max_output_tokens"}}}])])
	r = OpenAI.outcome(200, "", {}, "", inc["parser"])
	_check("out of output tokens: ok with the finished line, not replayed", inc["lines"] == PackedStringArray(
			["{\"x\":1}"]) and r["ok"] and not r["replayable"] and r["stop_reason"] == "max_output_tokens")
	var filt := _feed([_sse([{"type": "response.incomplete", "response": {"status": "incomplete",
		"incomplete_details": {"reason": "content_filter"}}}])])
	_check("an incomplete response for content_filter is a refusal",
			OpenAI.outcome(200, "", {}, "", filt["parser"])["error"] == "refusal")
	var pre := _feed([_sse([
		{"type": "response.output_item.added", "output_index": 0, "item": {"type": "message", "id": "c",
			"phase": "commentary"}},
		{"type": "response.output_text.delta", "output_index": 0, "delta": "Let me think.\n"},
		{"type": "response.output_text.done", "output_index": 0, "text": "Let me think.\n"},
		{"type": "response.output_item.added", "output_index": 1, "item": {"type": "message", "id": "f",
			"phase": "final_answer"}},
		{"type": "response.output_text.delta", "output_index": 1, "delta": "{\"type\":\"none\"}"},
		{"type": "response.output_text.done", "output_index": 1, "text": "{\"type\":\"none\"}"}])])
	_check("a commentary preamble is not an output line", pre["lines"] == PackedStringArray(["{\"type\":\"none\"}"]))
	var junk := ": comment\n\ndata: not json\n\nevent: x\ndata: {\"no_type\":1}\n\ndata: [1]\n\n"
	_check("comments, bad JSON and unknown shapes tolerated", _feed([junk.to_utf8_buffer()])["lines"].is_empty())
	r = OpenAI.outcome(0, "timed out", {}, "", OpenAI.EventStream.new())
	_check("a network failure", r["error"] == "network" and r["message"] == "timed out" and r["status"] == 0)


func _body() -> void:
	var parsed := _feed([FileAccess.get_file_as_bytes(FIXTURE)])["parser"] as OpenAI.EventStream
	var replay := {7: parsed.items()}
	var req := {"model": "gpt-6.2-sol", "system": ["fixed voice", "notes"], "max_tokens": 8000, "effort": "low",
		"turns": [{"role": "user", "text": "<now>00:00:00</now>"}, {"role": "assistant", "id": 7, "text": "x"},
			{"role": "user", "text": "<now>00:00:35</now>"}, {"role": "assistant", "id": 99, "text": "fallback"},
			{"role": "user", "text": "third"}]}
	var full_text := "\n".join(PackedStringArray([WANT_LINES[0], WANT_LINES[1], "", WANT_LINES[2]]))
	var message_item := ("{\"id\":\"msg_t1\",\"type\":\"message\",\"status\":\"completed\",\"role\":\"assistant\","
		+ "\"phase\":\"final_answer\",\"content\":[{\"type\":\"output_text\",\"text\":" + JSON.stringify(full_text)
		+ ",\"annotations\":[],\"logprobs\":[]}]}")
	var want := ("{\"model\":\"gpt-6.2-sol\",\"input\":["
		+ "{\"role\":\"developer\",\"content\":[{\"type\":\"input_text\",\"text\":\"fixed voice\"},"
		+ "{\"type\":\"input_text\",\"text\":\"notes\","
		+ "\"prompt_cache_breakpoint\":{\"mode\":\"explicit\",\"ttl\":\"12h\"}}]},"
		+ "{\"role\":\"user\",\"content\":[{\"type\":\"input_text\",\"text\":\"<now>00:00:00</now>\"}]},"
		+ REASONING_ITEM + "," + message_item + "," + MYSTERY_ITEM + ","
		+ "{\"role\":\"user\",\"content\":[{\"type\":\"input_text\",\"text\":\"<now>00:00:35</now>\"}]},"
		+ "{\"role\":\"assistant\",\"content\":\"fallback\"},"
		+ "{\"role\":\"user\",\"content\":[{\"type\":\"input_text\",\"text\":\"third\"}]}],"
		+ "\"reasoning\":{\"effort\":\"low\"},\"max_output_tokens\":8000,\"store\":false,\"stream\":true}")
	var got := OpenAI.to_json(OpenAI.build_body(req, replay))
	_check("the three-turn body, exactly (got %s)" % got, got == want)
	var b := OpenAI.build_body(req, replay)
	for k in ["temperature", "top_p", "instructions", "previous_response_id", "conversation", "prompt_cache_retention",
			"truncation", "text"]:
		_check("no %s" % k, not b.has(k))
	_check("written JSON parses back the same", JSON.parse_string(got) == JSON.parse_string(JSON.stringify(b)))
	for e in ["medium", "high", "xhigh", "max"]:
		req["effort"] = e
		_check("effort %s reaches the body" % e, OpenAI.build_body(req, replay)["reasoning"] == {"effort": e})
	req["effort"] = "none"
	_check("none is refused by Sol: low instead", OpenAI.build_body(req, replay)["reasoning"]["effort"] == "low")
	req["model"] = "gpt-6.2-astra"
	_check("none is refused by Astra: low instead", OpenAI.build_body(req, replay)["reasoning"]["effort"] == "low")
	req["model"] = "gpt-6-luna"
	_check("none is taken by Luna", OpenAI.build_body(req, replay)["reasoning"]["effort"] == "none")
	req["effort"] = "minimal"
	_check("minimal (not listed for these models) falls back to low",
			OpenAI.build_body(req, replay)["reasoning"]["effort"] == "low")
	req["effort"] = "extreme"
	_check("an unknown effort falls back to low", OpenAI.build_body(req, replay)["reasoning"]["effort"] == "low")
	req.erase("effort")
	_check("no effort: low", OpenAI.build_body(req, replay)["reasoning"]["effort"] == "low")
	req["model"] = ""
	_check("no model: the default", OpenAI.build_body(req, replay)["model"] == "gpt-6.2-sol")
	req["system"] = []
	_check("no system blocks: no developer message",
			OpenAI.build_body(req, replay)["input"][0] == {"role": "user", "content": [{"type": "input_text",
			"text": "<now>00:00:00</now>"}]})
	req.erase("max_tokens")
	_check("max_output_tokens defaults to 8000", OpenAI.build_body(req, replay)["max_output_tokens"] == 8000)
	var p := OpenAI.new(KEY)
	_check("provider name, models and efforts for a settings page", p.provider_name() == "openai"
			and p.models().size() == 3 and p.models()[0] == {"id": "gpt-6.2-sol", "name": "GPT-6.2 Sol"}
			and p.models()[1]["id"] == "gpt-6.2-astra" and p.models()[2]["id"] == "gpt-6-luna"
			and p.efforts() == ["low", "medium", "high", "xhigh", "max", "none"])
	var h := OpenAI.headers(KEY)
	_check("headers", h.has("content-type: application/json") and h.has("authorization: Bearer " + KEY)
			and h.size() == 3)


func _errors() -> void:
	var body := ("{\"error\":{\"message\":\"Incorrect API key provided: sk-proj-***********WXYZ. You can find your API "
		+ "key at https://platform.example/account/api-keys.\",\"type\":\"invalid_request_error\",\"param\":null,"
		+ "\"code\":\"invalid_api_key\"}}")
	var e := OpenAI.map_http_error(401, {}, body, KEY)
	_check("401 -> auth, the quoted key redacted (%s)" % e["message"], e["error"] == "auth"
			and not e["message"].contains("WXYZ") and e["message"].contains("[key]"))
	e = OpenAI.map_http_error(400, {}, "{\"error\":{\"message\":\"bad " + KEY + "\"}}", KEY)
	_check("the exact key never in a message", not e["message"].contains(KEY) and not e["message"].contains("TESTKEY"))
	e = OpenAI.map_http_error(400, {}, "{\"error\":{\"message\":\"Unsupported value: 'reasoning.effort' does not "
		+ "support 'none' with this model.\",\"type\":\"invalid_request_error\",\"code\":\"unsupported_value\"}}")
	_check("400 -> bad_request with the message", e["error"] == "bad_request"
			and e["message"].begins_with("Unsupported value"))
	_check("403 -> auth", OpenAI.map_http_error(403, {}, "")["error"] == "auth")
	e = OpenAI.map_http_error(429, {"retry-after": "12"},
		"{\"error\":{\"type\":\"rate_limit_error\",\"code\":\"slow_down\"}}")
	_check("429 -> busy with Retry-After", e["error"] == "busy" and e["retry_after"] == 12.0)
	e = OpenAI.map_http_error(429, {"x-ratelimit-remaining-requests": "5", "x-ratelimit-remaining-tokens": "0",
		"x-ratelimit-reset-tokens": "6m0s", "x-ratelimit-reset-requests": "1s"}, "")
	_check("429 without Retry-After: the exhausted limit's reset (%s)" % e["retry_after"], e["error"] == "busy"
			and e["retry_after"] == 360.0)
	e = OpenAI.map_http_error(429, {"retry-after": "5"}, "{\"error\":{\"message\":\"You have no prepaid credits.\","
		+ "\"code\":\"credit_balance_exhausted\"}}")
	_check("429 credit exhausted -> auth, no retry", e["error"] == "auth" and e["retry_after"] == -1.0)
	_check("429 spend limit -> auth", OpenAI.map_http_error(429, {}, "{\"error\":{\"code\":"
			+ "\"project_spend_limit_exceeded\"}}")["error"] == "auth")
	e = OpenAI.map_http_error(503, {"retry-after": "3"}, "{\"error\":{\"type\":\"service_unavailable_error\","
		+ "\"code\":\"server_is_overloaded\"}}")
	_check("503 -> busy with Retry-After", e["error"] == "busy" and e["retry_after"] == 3.0)
	_check("500 -> busy, no retry-after", OpenAI.map_http_error(500, {}, "")["error"] == "busy"
			and OpenAI.map_http_error(500, {}, "")["retry_after"] == -1.0)
	_check("a date Retry-After is ignored",
			OpenAI.map_http_error(503, {"retry-after": "Wed, 21 Oct 2026 07:28:00 GMT"}, "")["retry_after"] == -1.0)
	e = OpenAI.map_http_error(502, {}, "<html><body><h1>502 Bad Gateway</h1></body></html>")
	_check("a non-JSON body: its text without markup (%s)" % e["message"], e["message"] == "502 Bad Gateway")
	_check("error codes", OpenAI.map_error_code("invalid_api_key") == "auth"
			and OpenAI.map_error_code("insufficient_quota") == "auth"
			and OpenAI.map_error_code("invalid_prompt") == "bad_request"
			and OpenAI.map_error_code("context_length_exceeded") == "bad_request"
			and OpenAI.map_error_code("rate_limit_exceeded") == "busy"
			and OpenAI.map_error_code("server_error") == "busy")
	_check("redact a bearer header text",
			OpenAI.redact("sent Authorization: Bearer abc.def", "") == "sent Authorization: [key]")
	_check("durations", OpenAI.parse_duration("6m0s") == 360.0 and OpenAI.parse_duration("1s") == 1.0
			and OpenAI.parse_duration("20ms") == 0.02 and OpenAI.parse_duration("1h2m3.5s") == 3723.5
			and OpenAI.parse_duration("") == -1.0 and OpenAI.parse_duration("soon") == -1.0)
	_check("to_json escapes and numbers", OpenAI.to_json({"a": "q\"\n", "b": 1.5, "c": 2.0, "d": null, "e": [true]})
			== "{\"a\":\"q\\\"\\n\",\"b\":1.5,\"c\":2,\"d\":null,\"e\":[true]}")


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
