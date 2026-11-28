extends "res://scripts/companion/companion_prepare.gd"

## The preparation pass through Google's Gemini API (docs/companion-prepare.md): each lump's audio is uploaded with
## the Files API (resumable upload), then one or more Interactions API calls ask for the script of its lines as JSON
## to a response schema, and the upload is deleted. Raw HTTPS with Godot's HTTPClient, blocking, on the preparation's
## worker thread (companion_prepare.gd runs the pass there), so the main thread never waits on an upload.
##
##   var p := preload("res://scripts/companion/companion_prepare_gemini.gd").new(api_key)
##   the companion_prepare.gd interface; MODELS, DEFAULT_MODEL, EFFORTS, DEFAULT_EFFORT, API_REVISION
## Testable without a socket (static):
##   body(model, effort, system, text, file_uri, mime) -> Dictionary   one Interactions call's body
##   upload_start(key, size, mime, display) / upload_chunk(url, key, offset, bytes, last) / file_get(name, key) /
##   file_delete(name, key) / interaction(key, body) -> a request {method, url, headers: PackedStringArray, body}
##   file_of(body_text) -> {name, uri, state, mime}   (a finalize answer {"file": {...}} or a bare File)
##   answer_of(body_text) -> {status, text, usage, error_code, message}
##   map_error(code, body_text, key) -> {error, block, message}
##   usage_of(usage_json) -> {input, cache_read, output, audio, thinking}
##   redact(text, key)
## Tests: transport (Callable(request, cancelled: Callable) -> {code, headers: {lower-case name: value}, body:
## PackedByteArray, error ("" or why the network failed)}) replaces HTTPS; sleep_ms (Callable(ms)) replaces waiting.
##
## Wire choices, each checked against Google's documentation on 2026-11-28 (pages below):
## - Models: gemini-4-hydrogen (the default, at medium: see DEFAULT_MODEL), gemini-4-neon, gemini-4-carbon,
##   gemini-4-argon. All four take audio, structured output and thinking; output text only; 1,048,576 tokens of
##   context; 65,536 output tokens by default (more only "with long decode", not used here).
## - Endpoint: POST https://generativelanguage.googleapis.com/v1beta/interactions with x-goog-api-key and
##   "Api-Revision: 2026-05-20" (the revision every REST example on the pages sends). Not streamed: one JSON answer.
##   "store": false (no server-side copy of the interaction).
## - The request: "system_instruction" (a string: the prompt), "input": [{type: audio, uri, mime_type}, {type: text,
##   text}], "response_format": {type: text, mime_type: application/json, schema}, "generation_config":
##   {thinking_level, max_output_tokens}. Gemini 4 models ignore temperature, top_p and top_k: none is sent.
## - Thinking: generation_config.thinking_level. Neon and Hydrogen: low, medium, high (their default), xhigh; Carbon
##   and Argon: low, medium (their default), high. No "off" for Gemini 4. An unknown level, or xhigh for a model
##   without it, falls back to the model's own default.
## - Audio: the Files API. Start: POST /upload/v1beta/files with X-Goog-Upload-Protocol: resumable,
##   X-Goog-Upload-Command: start, X-Goog-Upload-Header-Content-Length, X-Goog-Upload-Header-Content-Type and a JSON
##   body {"file": {"display_name": ...}}; the upload URL comes back in the x-goog-upload-url header. Then the bytes:
##   POST to that URL with X-Goog-Upload-Offset and X-Goog-Upload-Command "upload, finalize". The documented example
##   sends the whole file in one finalize; this sends CHUNK_BYTES pieces ("upload" with the offset, the last one
##   "upload, finalize"), the same resumable protocol's chunking (UNVERIFIED on Google's Gemini pages; set CHUNK_BYTES
##   to 0 for the documented single request). The answer holds {"file": {name, uri, mimeType, state}}; while state is
##   PROCESSING, GET /v1beta/{name} until ACTIVE (FAILED: an upload error). DELETE /v1beta/{name} afterwards. Files
##   are kept 48 hours at most, 2 GB a file, 20 GB a project. Audio types include audio/flac and audio/wav; audio is
##   32 tokens a second, taken down to 16 kbps mono by the model.
## - Usage: usage.total_input_tokens, total_cached_tokens, total_output_tokens, total_thought_tokens,
##   input_tokens_by_modality [{modality, tokens}]. "input" here is total_input - cached (cached taken to be part of
##   the total, as elsewhere: UNVERIFIED), "output" is output + thought (thinking is billed as output).
## - Errors: {"error": {"code": snake_case, "message"}}. authentication (401), permission_denied (403): "auth";
##   payment_required (402), quota_exceeded (429): "credits"; rate_limit_exceeded, too_many_requests (429), 5xx:
##   "busy"; the generation-blocked codes (safety, recitation, language, prohibited_content, spii, blocklist,
##   content_blocked, jailbreak and the image_ ones) at any status: "blocked", never retried; anything else
##   "bad_request". A completed interaction with status "failed" carries the same codes in errors[]. Status
##   "incomplete" (the output limit reached) is a cut answer: salvaged and continued.
##
## Documentation relied on (fetched 2026-11-28; ai.google.dev/gemini-api/docs/* now redirects to aistudio.google.com):
##   https://aistudio.google.com/docs/models   https://aistudio.google.com/docs/models/gemini-4-neon
##   https://aistudio.google.com/docs/audio    https://aistudio.google.com/docs/files
##   https://aistudio.google.com/api-reference/files.md
##   https://aistudio.google.com/docs/text-generation   https://aistudio.google.com/docs/structured-output
##   https://aistudio.google.com/docs/thinking https://aistudio.google.com/docs/pricing
##   https://aistudio.google.com/api-reference/interactions-api.md?api-version=v1
##   https://aistudio.google.com/docs/safety-settings   https://aistudio.google.com/docs/api-errors
##   https://aistudio.google.com/docs/troubleshooting

const HOST := "generativelanguage.googleapis.com"
const BASE_URL := "https://generativelanguage.googleapis.com"
const API_REVISION := "2026-05-20"
const MODELS: Array[String] = ["gemini-4-hydrogen", "gemini-4-neon", "gemini-4-carbon", "gemini-4-argon"]
const MODEL_NAMES := {"gemini-4-neon": "Gemini 4 Neon", "gemini-4-hydrogen": "Gemini 4 Hydrogen",
	"gemini-4-carbon": "Gemini 4 Carbon", "gemini-4-argon": "Gemini 4 Argon"}
## Hydrogen at medium: on the owner's own comparison (one 15-minute episode, 2026-11-28) it gave nearly the same
## speakers as Neon at high and rewrote the lines as much, at under half the cost and half the time; Neon at high
## finds about twice the sound and music events.
const DEFAULT_MODEL := "gemini-4-hydrogen"
## The levels offered, the default first (Neon's own default). xhigh only for the models that list it.
const EFFORTS: Array[String] = ["medium", "high", "low", "xhigh"]
const DEFAULT_EFFORT := "medium"
const XHIGH_MODELS: Array[String] = ["gemini-4-neon", "gemini-4-hydrogen"]
const MODEL_DEFAULT_EFFORT := {"gemini-4-neon": "high", "gemini-4-hydrogen": "high", "gemini-4-carbon": "medium",
	"gemini-4-argon": "medium"}
## The documented default output limit of these models (thinking is not taken from it, as far as the pages say).
const MAX_OUTPUT_TOKENS := 65536
## Upload pieces: a multiple of 256 KiB (Google's resumable protocol). 0: one request, as the documented example.
const CHUNK_BYTES := 8 * 1024 * 1024
const BLOCK_CODES: Array[String] = ["safety", "recitation", "language", "prohibited_content", "spii", "blocklist",
	"content_blocked", "jailbreak", "image_safety", "image_prohibited_content", "image_recitation", "image_other"]
const PROCESSING_WAIT_MS := 120000
const PROCESSING_POLL_MS := 2000
const MAX_MESSAGE := 300
## A call that listens to half an hour of audio and thinks may take minutes; nothing arrives until it is done.
const CALL_TIMEOUT_MS := 900000
const UPLOAD_TIMEOUT_MS := 600000

var api_key := ""
var transport: Callable
var sleep_ms: Callable = func(ms: int) -> void: OS.delay_msec(ms)


func _init(key := "") -> void:
	api_key = key


func provider_name() -> String:
	return "google"


func models() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in MODELS:
		out.append({"id": m, "name": MODEL_NAMES[m]})
	return out


func efforts() -> Array[String]:
	return EFFORTS.duplicate()


static func model_of(model: String) -> String:
	return DEFAULT_MODEL if model == "" else model


static func effort_of(model: String, effort: String) -> String:
	var m := model_of(model)
	if not EFFORTS.has(effort) or (effort == "xhigh" and not XHIGH_MODELS.has(m)):
		return str(MODEL_DEFAULT_EFFORT.get(m, DEFAULT_EFFORT))
	return effort


# --- Requests (static, for the tests) ---------------------------------------------------------------------------------

static func body(model: String, effort: String, system: String, text: String, file_uri: String,
		mime: String) -> Dictionary:
	return {"model": model_of(model), "system_instruction": system,
		"input": [{"type": "audio", "uri": file_uri, "mime_type": mime}, {"type": "text", "text": text}],
		"response_format": {"type": "text", "mime_type": "application/json", "schema": Check.schema()},
		"generation_config": {"thinking_level": effort_of(model, effort), "max_output_tokens": MAX_OUTPUT_TOKENS},
		"store": false}


static func upload_start(key: String, size: int, mime: String, display: String) -> Dictionary:
	return {"method": "POST", "url": BASE_URL + "/upload/v1beta/files", "headers": PackedStringArray([
		"x-goog-api-key: " + key, "X-Goog-Upload-Protocol: resumable", "X-Goog-Upload-Command: start",
		"X-Goog-Upload-Header-Content-Length: %d" % size, "X-Goog-Upload-Header-Content-Type: " + mime,
		"Content-Type: application/json"]),
		"body": JSON.stringify({"file": {"display_name": display}}).to_utf8_buffer()}


static func upload_chunk(url: String, key: String, offset: int, bytes: PackedByteArray, last: bool) -> Dictionary:
	return {"method": "POST", "url": url, "headers": PackedStringArray(["x-goog-api-key: " + key,
		"Content-Length: %d" % bytes.size(), "X-Goog-Upload-Offset: %d" % offset,
		"X-Goog-Upload-Command: " + ("upload, finalize" if last else "upload")]), "body": bytes}


static func file_get(name: String, key: String) -> Dictionary:
	return {"method": "GET", "url": BASE_URL + "/v1beta/" + name, "headers": PackedStringArray(["x-goog-api-key: "
		+ key]), "body": PackedByteArray()}


static func file_delete(name: String, key: String) -> Dictionary:
	return {"method": "DELETE", "url": BASE_URL + "/v1beta/" + name, "headers": PackedStringArray([
		"x-goog-api-key: " + key]), "body": PackedByteArray()}


static func interaction(key: String, b: Dictionary) -> Dictionary:
	return {"method": "POST", "url": BASE_URL + "/v1beta/interactions", "headers": PackedStringArray([
		"x-goog-api-key: " + key, "Content-Type: application/json", "Api-Revision: " + API_REVISION]),
		"body": JSON.stringify(b).to_utf8_buffer()}


static func file_of(text: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(text) != OK or not (j.data is Dictionary):
		return {}
	var d: Dictionary = j.data
	var f: Dictionary = d["file"] if d.get("file") is Dictionary else d
	return {"name": str(f.get("name", "")), "uri": str(f.get("uri", "")),
		"state": str(f.get("state", "ACTIVE")) if f.get("state") != null else "ACTIVE",
		"mime": str(f.get("mimeType", f.get("mime_type", "")))}


## An Interaction (its JSON text) -> {status, text (the model's output text, joined), usage, error_code, message}.
static func answer_of(text: String) -> Dictionary:
	var out := {"status": "", "text": "", "usage": usage_of({}), "error_code": "", "message": ""}
	var j := JSON.new()
	if j.parse(text) != OK or not (j.data is Dictionary):
		out["error_code"] = "unreadable"
		return out
	var d: Dictionary = j.data
	out["status"] = str(d.get("status", ""))
	if d.get("usage") is Dictionary:
		out["usage"] = usage_of(d["usage"])
	var parts := PackedStringArray()
	for s: Variant in (d.get("steps", []) if d.get("steps") is Array else []):
		if not (s is Dictionary) or str(s.get("type", "")) != "model_output":
			continue
		for c: Variant in (s.get("content", []) if s.get("content") is Array else []):
			if c is Dictionary and str(c.get("type", "")) == "text":
				parts.append(str(c.get("text", "")))
	out["text"] = "".join(parts)
	var errs: Variant = d.get("errors")
	if errs is Array and not (errs as Array).is_empty() and errs[0] is Dictionary:
		out["error_code"] = str(errs[0].get("code", ""))
		out["message"] = str(errs[0].get("message", ""))
	elif d.get("error") is Dictionary:
		out["error_code"] = str(d["error"].get("code", ""))
		out["message"] = str(d["error"].get("message", ""))
	return out


static func usage_of(u: Dictionary) -> Dictionary:
	var total := _int(u, "total_input_tokens")
	var cached := _int(u, "total_cached_tokens")
	var audio := 0
	for m: Variant in (u.get("input_tokens_by_modality", []) if u.get("input_tokens_by_modality") is Array else []):
		if m is Dictionary and str(m.get("modality", "")) == "audio":
			audio += _int(m, "tokens")
	var thought := _int(u, "total_thought_tokens")
	return {"input": maxi(0, total - cached), "cache_read": cached, "output": _int(u, "total_output_tokens") + thought,
		"audio": audio, "thinking": thought}


static func _int(d: Dictionary, k: String) -> int:
	var v: Variant = d.get(k)
	return int(v) if v is int or v is float else 0


## An HTTP status and error body (or an interaction's error code) -> {error, block, message}.
static func map_error(code: int, text: String, key := "") -> Dictionary:
	var ecode := ""
	var message := ""
	var j := JSON.new()
	if j.parse(text) == OK and j.data is Dictionary:
		var e: Variant = (j.data as Dictionary).get("error")
		if e is Dictionary:
			ecode = str(e.get("code", "")) if not (e.get("code") is int or e.get("code") is float) \
					else str(e.get("status", "")).to_lower()
			message = str(e.get("message", ""))
	else:
		message = RegEx.create_from_string("<[^>]*>").sub(text.substr(0, 2000), " ", true).strip_edges()
	message = redact(message, key).substr(0, MAX_MESSAGE)
	return {"error": error_name(code, ecode), "block": ecode if ecode in BLOCK_CODES else "", "message": message}


static func error_name(status: int, ecode: String) -> String:
	if ecode in BLOCK_CODES:
		return "blocked"
	if ecode in ["authentication", "permission_denied", "unauthenticated"] or status == 401 or status == 403:
		return "auth"
	if ecode in ["payment_required", "quota_exceeded"] or status == 402:
		return "credits"
	if status == 429 or status >= 500 or ecode in ["rate_limit_exceeded", "too_many_requests", "service_unavailable",
			"api_error", "deadline_exceeded", "aborted"]:
		return "busy"
	return "bad_request"


static func redact(text: String, key := "") -> String:
	var s := text
	if key.length() >= 4:
		s = s.replace(key, "[key]")
	return RegEx.create_from_string("AIza[0-9A-Za-z_\\-]{8,}").sub(s, "[key]", true)


# --- The vendor hooks ----------------------------------------------------------------------------------------------

func _send(job: Job, request: Dictionary, timeout_ms: int) -> Dictionary:
	var cancelled := func() -> bool: return job.cancelled
	if transport.is_valid():
		return transport.call(request, cancelled)
	return Https.send(request, cancelled, timeout_ms)


func _upload(job: Job, path: String, mime: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return {"ok": false, "error": "no_audio", "message": "the audio file is empty"}
	var r := _send(job, upload_start(api_key, bytes.size(), mime, "framecine-prepare-%d" % int(job.lump + 1)),
			60000)
	if str(r.get("error", "")) != "":
		return {"ok": false, "error": "network", "message": str(r["error"])}
	if int(r["code"]) != 200:
		var e := map_error(int(r["code"]), (r["body"] as PackedByteArray).get_string_from_utf8(), api_key)
		return {"ok": false, "error": e["error"], "message": e["message"]}
	var url := str((r["headers"] as Dictionary).get("x-goog-upload-url", ""))
	if url == "":
		return {"ok": false, "error": "upload", "message": "no upload address came back"}
	var step := bytes.size() if CHUNK_BYTES <= 0 else CHUNK_BYTES
	var offset := 0
	var last_body := ""
	while offset < bytes.size():
		if job.cancelled:
			return {"ok": false, "error": "cancelled"}
		var piece := bytes.slice(offset, mini(offset + step, bytes.size()))
		var last := offset + piece.size() >= bytes.size()
		r = _send(job, upload_chunk(url, api_key, offset, piece, last), UPLOAD_TIMEOUT_MS)
		if str(r.get("error", "")) != "":
			return {"ok": false, "error": "network", "message": str(r["error"])}
		if int(r["code"]) != 200:
			var e := map_error(int(r["code"]), (r["body"] as PackedByteArray).get_string_from_utf8(), api_key)
			return {"ok": false, "error": e["error"] if e["error"] != "bad_request" else "upload",
				"message": e["message"]}
		offset += piece.size()
		_set_stage(job, "uploading", float(offset) / float(bytes.size()))
		last_body = (r["body"] as PackedByteArray).get_string_from_utf8()
	var f := file_of(last_body)
	if str(f.get("uri", "")) == "" or str(f.get("name", "")) == "":
		return {"ok": false, "error": "upload", "message": "the upload's answer named no file"}
	var waited := 0
	while str(f["state"]) == "PROCESSING" and waited < PROCESSING_WAIT_MS:
		if job.cancelled:
			_forget(job, f)
			return {"ok": false, "error": "cancelled"}
		sleep_ms.call(PROCESSING_POLL_MS)
		waited += PROCESSING_POLL_MS
		r = _send(job, file_get(str(f["name"]), api_key), 30000)
		if str(r.get("error", "")) == "" and int(r["code"]) == 200:
			var g := file_of((r["body"] as PackedByteArray).get_string_from_utf8())
			if not g.is_empty():
				f["state"] = g["state"]
	if str(f["state"]) != "ACTIVE":
		_forget(job, f)
		return {"ok": false, "error": "upload", "message": "the uploaded audio was not accepted (%s)" % f["state"]}
	if f["mime"] == "":
		f["mime"] = mime
	return {"ok": true, "handle": f}


func _ask(job: Job, handle: Variant, system: String, text: String) -> Dictionary:
	var f: Dictionary = handle
	var model := model_of(str(job.request.get("model", "")))
	var t0: int = clock_ms.call()
	var r := _send(job, interaction(api_key, body(model, str(job.request.get("effort", "")), system, text,
			str(f["uri"]), str(f["mime"]))), CALL_TIMEOUT_MS)
	var out := {"ok": false, "error": "", "block": "", "message": "", "text": "", "cut": false,
		"usage": usage_of({}), "model": model, "total_ms": int(clock_ms.call()) - t0}
	if job.cancelled:
		out["error"] = "cancelled"
		return out
	if str(r.get("error", "")) != "":
		out["error"] = "network"
		out["message"] = str(r["error"])
		return out
	var body_text := (r["body"] as PackedByteArray).get_string_from_utf8()
	if int(r["code"]) != 200:
		var e := map_error(int(r["code"]), body_text, api_key)
		out["error"] = e["error"]
		out["block"] = e["block"]
		out["message"] = e["message"]
		return out
	var a := answer_of(body_text)
	out["usage"] = a["usage"]
	if str(a["status"]) == "failed" or (str(a["error_code"]) != "" and str(a["status"]) != "completed"
			and str(a["status"]) != "incomplete"):
		var name := error_name(0, str(a["error_code"]))
		out["error"] = name if name != "bad_request" or str(a["error_code"]) != "" else "bad_request"
		out["block"] = str(a["error_code"]) if str(a["error_code"]) in BLOCK_CODES else ""
		out["message"] = redact(str(a["message"]), api_key).substr(0, MAX_MESSAGE)
		return out
	out["text"] = a["text"]
	out["cut"] = str(a["status"]) == "incomplete"
	out["ok"] = true
	return out


func _forget(job: Job, handle: Variant) -> void:
	if handle is Dictionary and str(handle.get("name", "")) != "":
		var was := job.cancelled
		job.cancelled = false
		_send(job, file_delete(str(handle["name"]), api_key), 15000)
		job.cancelled = was


## One blocking HTTPS request on the calling (worker) thread: HTTPClient polled in a loop, stopped when `cancelled`
## says so or the time is up. -> {code, headers: {lower-case name: value}, body, error}
class Https:
	static func send(request: Dictionary, cancelled: Callable, timeout_ms: int) -> Dictionary:
		var out := {"code": 0, "headers": {}, "body": PackedByteArray(), "error": ""}
		var url := str(request["url"])
		var rest := url.substr(url.find("://") + 3)
		var slash := rest.find("/")
		var host := rest.substr(0, slash) if slash >= 0 else rest
		var path := rest.substr(slash) if slash >= 0 else "/"
		var c := HTTPClient.new()
		var t0 := Time.get_ticks_msec()
		var err := c.connect_to_host(host, 443, TLSOptions.client())
		if err != OK:
			out["error"] = "can't connect: %s" % error_string(err)
			return out
		while c.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
			c.poll()
			if bool(cancelled.call()) or Time.get_ticks_msec() - t0 > 20000:
				c.close()
				out["error"] = "cancelled" if bool(cancelled.call()) else "timed out connecting"
				return out
			OS.delay_msec(10)
		if c.get_status() != HTTPClient.STATUS_CONNECTED:
			out["error"] = "can't connect (status %d)" % c.get_status()
			return out
		var methods := {"GET": HTTPClient.METHOD_GET, "POST": HTTPClient.METHOD_POST,
			"DELETE": HTTPClient.METHOD_DELETE}
		err = c.request_raw(methods.get(str(request["method"]), HTTPClient.METHOD_POST), path,
				request["headers"], request["body"])
		if err != OK:
			out["error"] = "request failed: %s" % error_string(err)
			return out
		while c.get_status() == HTTPClient.STATUS_REQUESTING:
			c.poll()
			if bool(cancelled.call()) or Time.get_ticks_msec() - t0 > timeout_ms:
				c.close()
				out["error"] = "cancelled" if bool(cancelled.call()) else "timed out"
				return out
			OS.delay_msec(20)
		if not c.has_response():
			out["error"] = "connection lost (status %d)" % c.get_status()
			return out
		out["code"] = c.get_response_code()
		for line_text in c.get_response_headers():
			var i := line_text.find(":")
			if i > 0:
				out["headers"][line_text.substr(0, i).strip_edges().to_lower()] = line_text.substr(i + 1).strip_edges()
		var body := PackedByteArray()
		while c.get_status() == HTTPClient.STATUS_BODY:
			c.poll()
			var chunk := c.read_response_body_chunk()
			if chunk.is_empty():
				if bool(cancelled.call()) or Time.get_ticks_msec() - t0 > timeout_ms:
					c.close()
					out["error"] = "cancelled" if bool(cancelled.call()) else "timed out"
					return out
				OS.delay_msec(10)
			else:
				body.append_array(chunk)
		out["body"] = body
		c.close()
		return out
