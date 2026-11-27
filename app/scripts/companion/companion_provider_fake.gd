extends "res://scripts/companion/companion_provider.gd"

## A scripted provider for tests (docs/companion.md). Responses come from queue_response() in order, or from
## `responder` (a Callable taking the request and returning a response) when one is set. Time is the test's: `clock`
## returns milliseconds and poll() emits whatever is due.
##   queue_response(response), requests (every request seen, deep copies), live_count(), cancelled (ids)
## A response: {lines: [String], first_ms (1000), between_ms (200), tail_ms (100) after the last line,
##   error: "" (or "auth", "busy", ... : the lines are still emitted, then it fails), status (200), message,
##   retry_after (-1), stop_reason ("end_turn"), usage: {input, cache_write, cache_write_1h, cache_read, output},
##   model (the request's), replayable (true when ok)}

var clock: Callable
var responder: Callable
var requests: Array[Dictionary] = []
var cancelled: Array[int] = []
var _queue: Array[Dictionary] = []
var _live := {}
var _next_id := 1


func _init(clock_ms: Callable = Callable()) -> void:
	clock = clock_ms if clock_ms.is_valid() else func() -> int: return Time.get_ticks_msec()


func provider_name() -> String:
	return "fake"


func queue_response(response: Dictionary) -> void:
	_queue.append(response)


func live_count() -> int:
	return _live.size()


func stream(request: Dictionary) -> int:
	var id := _next_id
	_next_id += 1
	requests.append(request.duplicate(true))
	var r: Dictionary
	if responder.is_valid():
		r = responder.call(request)
	elif not _queue.is_empty():
		r = _queue.pop_front()
	else:
		r = {"lines": ["{\"type\":\"none\"}"]}
	_live[id] = {"r": r, "t0": int(clock.call()), "emitted": 0, "model": str(request.get("model", ""))}
	return id


func cancel(id: int) -> void:
	if _live.erase(id):
		cancelled.append(id)


func poll() -> void:
	var now := int(clock.call())
	for id: int in _live.keys():
		if not _live.has(id):
			continue
		var c: Dictionary = _live[id]
		var r: Dictionary = c["r"]
		var lines: Array = r.get("lines", [])
		var first := int(r.get("first_ms", 1000))
		var between := int(r.get("between_ms", 200))
		while int(c["emitted"]) < lines.size() and now >= int(c["t0"]) + first + int(c["emitted"]) * between:
			var text := str(lines[c["emitted"]])
			c["emitted"] = int(c["emitted"]) + 1
			line.emit(id, text)
			if not _live.has(id):
				break
		if not _live.has(id):
			continue
		var end := int(c["t0"]) + first + maxi(lines.size() - 1, 0) * between + int(r.get("tail_ms", 100))
		if int(c["emitted"]) >= lines.size() and now >= end:
			_live.erase(id)
			var res := make_result()
			var err := str(r.get("error", ""))
			res["ok"] = err == ""
			res["error"] = err
			res["message"] = str(r.get("message", ""))
			res["status"] = int(r.get("status", 200))
			res["retry_after"] = float(r.get("retry_after", -1.0))
			res["stop_reason"] = str(r.get("stop_reason", "end_turn" if err == "" else ""))
			var u := empty_usage()
			var given: Dictionary = r.get("usage", {})
			for k: String in given:
				u[k] = int(given[k])
			res["usage"] = u
			res["model"] = str(r.get("model", c["model"]))
			res["latency_first_line_ms"] = first if lines.size() > 0 else -1
			res["total_ms"] = now - int(c["t0"])
			res["replayable"] = bool(r.get("replayable", err == ""))
			finished.emit(id, res)
