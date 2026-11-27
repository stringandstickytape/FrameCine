extends RefCounted

## The companion's model provider interface (docs/companion.md; design 11.1). A provider streams responses and owns its
## own wire format and its own copy of whatever must be replayed for an earlier assistant turn. Extend this script;
## companion_provider_claude.gd and companion_provider_fake.gd do.
##
## stream(request) -> int        starts one streamed call and returns its id (> 0). Never emits from inside stream():
##                               lines and the result come from poll().
## poll()                        does the provider's work; the session calls it every tick, on the main thread.
## cancel(id)                    abandons a call; nothing more is emitted for it.
## provider_name() -> String     for the usage ledger ("claude", "fake").
## models() -> [{id, name}], efforts() -> [String]   what a settings page can offer, the defaults first.
## A provider object serves one job (companion; wrap-up and tidy; lookup); the caller builds it from that job's
## settings and passes the model and effort in each request.
## signal line(id, text)         one complete output line, as soon as its newline arrives
## signal finished(id, result)   once per call that was not cancelled; result as make_result() below
##
## request (provider-neutral):
##   {model: String, system: [String, ...] (text blocks, most stable first), turns: [turn, ...],
##    max_tokens: int, effort: one of efforts() (a provider falls back to its default for an unknown one)}
##   An empty model means the provider's default.
##   turn: {role: "user", text: String}
##       | {role: "assistant", id: int, text: String}   id is the call that produced it: the provider replays its
##         own stored copy of that response exactly; text (the output lines) is only a fallback for a provider that
##         has none.
## result:
##   {ok: bool, error: "" | "auth" | "busy" | "network" | "bad_request" | "refusal", message: String,
##    status: int (HTTP, 0 when none), retry_after: float (seconds, -1 when not given), stop_reason: String,
##    usage: {input, cache_write, cache_write_1h, cache_read, output} (tokens; cache_write_1h is the part of
##    cache_write in the one-hour cache, 0 when the provider does not say), model: String (the model that answered),
##    latency_first_line_ms: int (-1 with no line), total_ms: int,
##    replayable: bool (true when the provider stored this response and it may be sent back as an assistant turn)}
## Errors are not retried inside a provider: the planner skips to its next trigger.

signal line(id: int, text: String)
signal finished(id: int, result: Dictionary)


func stream(_request: Dictionary) -> int:
	push_error("companion_provider.gd: stream() not implemented")
	return -1


func poll() -> void:
	pass


func cancel(_id: int) -> void:
	pass


func provider_name() -> String:
	return "none"


## The models this provider offers, for a settings page: [{id, name}], the default first.
func models() -> Array[Dictionary]:
	return []


## The effort (thinking) levels it accepts, the default first.
func efforts() -> Array[String]:
	return []


static func make_result() -> Dictionary:
	return {"ok": false, "error": "", "message": "", "status": 0, "retry_after": -1.0, "stop_reason": "",
		"usage": empty_usage(), "model": "", "latency_first_line_ms": -1, "total_ms": 0, "replayable": false}


static func empty_usage() -> Dictionary:
	return {"input": 0, "cache_write": 0, "cache_write_1h": 0, "cache_read": 0, "output": 0}
