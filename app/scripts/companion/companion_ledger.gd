extends RefCounted

## The companion's usage ledger (docs/companion.md; design 12): one record per model call or lookup, appended as a
## JSON line to user://companion/ledger/YYYY-MM.jsonl (the UTC month of the record's time), with totals per programme
## and per month, per provider.
##
## A record: {t (Unix seconds), session, programme, film_s, provider, model, effort,
##   call_type: "companion" | "question" | "wrapup" | "tidy" | "lookup" | "prepare" (the preparation pass, provider
##   "google"; its record also has audio and thinking: the audio part of input, the thinking part of output, for the
##   record only), input, cache_write, cache_write_1h,
##   cache_read, output (tokens), searches (web searches, lookups), cost (estimated dollars), priced (false when the
##   model is not in PRICES and tokens were used: the cost is then 0 and the estimate incomplete), latency_ms (first
##   line; -1 with none), total_ms, returned, shown, dropped_late, dropped (other reasons), ok, error, seconds
##   (lookups)}
##   cache_write_1h is the long-lifetime part of cache_write for either provider (Claude's one-hour cache, OpenAI's
##   twelve-hour one), whatever its actual lifetime; the rest of cache_write is the short-lifetime part.
##
##   var ledger := preload("res://scripts/companion/companion_ledger.gd").new()   (or .new(dir) for tests)
##   ledger.append(record) -> the record as written (t, cost and priced filled in when missing)
##   ledger.record_lookup(session, programme, seconds, ok, t = -1 (now), provider = "codex", model = "",
##       effort = "", usage = {} (tokens, costed at the model's prices), searches = 0) -> the record
##       The old form, record_lookup(session, programme, seconds, ok[, t]), is a lookup with no usage: cost 0.
##   ledger.record_lookup_result(session, programme, provider, effort, result, t = -1)
##       the same from a companion_lookup.gd result {ok, error, usage, searches, model, total_ms}
##   ledger.read_month("2026-11") -> Array, ledger.month_totals(month, credit = 0.0), ledger.programme_totals(programme)
##   cost(model, usage, provider = "") -> dollars, is_priced(model), totals(records), month_of(unix)   (static)
## totals: {calls (model calls, lookups apart), lookups, lookup_seconds, lookup_cost, searches, input, cache_write,
##   cache_read, output, tokens (calls and lookups), cost (calls and lookups), unpriced_calls (records of either kind
##   with priced false), avg_latency_ms (calls), remarks_returned, remarks_shown, dropped_late, lateness_rate,
##   by_provider: {name: {calls, lookups, cost}}, by_type: {call_type: {calls, cost}} (lookups under "lookup")};
##   month_totals adds {month, credit, credit_share} (share 0 with no credit).
## The monthly credit is a setting passed in, never a constant here.

## ESTIMATES, looked up on PRICES_DATE: check each provider's pricing page before relying on them. Dollars per
## million tokens: input, cache_read (cached input), output. A row's long_* prices apply when the prompt (input +
## cache write + cache read: everything the provider counts as input) is above long_above tokens:
##   Haiku 5.5 above 100,000: 0.50 / 2.50 published; its long cache-read price is not, and is taken at the same five
##   times (0.05). OpenAI above 272,000: input and cache prices double, output 1.5 times.
## Cache writes cost the provider's CACHE_WRITE multiplier times the input price in force (long prices included).
## (The Google rows were looked up a day later, 2026-11-28: see their comment.)
const PRICES_DATE := "2026-11-27"
const PRICES := {
	"claude-opus-5-5": {"provider": "claude", "input": 4.00, "cache_read": 0.20, "output": 20.00},
	"claude-sonnet-5-5": {"provider": "claude", "input": 2.00, "cache_read": 0.10, "output": 10.00},
	"claude-haiku-5-5": {"provider": "claude", "input": 0.10, "cache_read": 0.01, "output": 0.50,
		"long_above": 100000, "long_input": 0.50, "long_cache_read": 0.05, "long_output": 2.50},
	"gpt-6.2-sol": {"provider": "openai", "input": 2.00, "cache_read": 0.10, "output": 10.00,
		"long_above": 272000, "long_input": 4.00, "long_cache_read": 0.20, "long_output": 15.00},
	"gpt-6.2-astra": {"provider": "openai", "input": 8.00, "cache_read": 0.40, "output": 40.00,
		"long_above": 272000, "long_input": 16.00, "long_cache_read": 0.80, "long_output": 60.00},
	"gpt-6-luna": {"provider": "openai", "input": 0.10, "cache_read": 0.01, "output": 0.50,
		"long_above": 272000, "long_input": 0.20, "long_cache_read": 0.02, "long_output": 0.75},
	# Google (checked 2026-11-28, https://aistudio.google.com/docs/pricing, Standard tier): one input price for text
	# and audio alike (the page lists no separate audio rate), output includes thinking, implicit caching only.
	# Carbon and Argon are 2.00 / 10.00 / 0.10 until 2026-11-30 and the prices below from 2026-12-01.
	"gemini-4-neon": {"provider": "google", "input": 3.00, "cache_read": 0.15, "output": 15.00},
	"gemini-4-hydrogen": {"provider": "google", "input": 1.50, "cache_read": 0.075, "output": 7.50},
	"gemini-4-carbon": {"provider": "google", "input": 4.00, "cache_read": 0.20, "output": 20.00},
	"gemini-4-argon": {"provider": "google", "input": 4.00, "cache_read": 0.20, "output": 20.00},
}
## Cache-write multipliers of the input price, per provider: short = the short-lifetime cache (Claude five minutes,
## OpenAI thirty minutes), long = the long-lifetime one (Claude one hour, OpenAI twelve hours; cache_write_1h).
const CACHE_WRITE := {
	"claude": {"short": 1.25, "long": 2.0},
	"openai": {"short": 1.25, "long": 2.5},
	# Implicit caching only: nothing is written at a price of its own (cache_write stays 0).
	"google": {"short": 1.0, "long": 1.0},
}
## Dollars per web search, per provider (OpenAI: $10.00 per 1,000 web search calls).
const SEARCH_PRICE := {"openai": 0.01}
const DIR := "user://companion/ledger/"
const TOKEN_FIELDS: Array[String] = ["input", "cache_write", "cache_write_1h", "cache_read", "output"]

var dir := DIR


func _init(directory := DIR) -> void:
	dir = directory


static func is_priced(model: String) -> bool:
	return PRICES.has(model)


## Estimated dollars for one call's usage {input, cache_write, cache_write_1h, cache_read, output, searches}: the
## tokens at the model's prices (0 for a model not in PRICES), plus searches at the provider's search price. The
## provider is the model's row's when it has one, else `provider`.
static func cost(model: String, usage: Dictionary, provider := "") -> float:
	var p: Dictionary = PRICES.get(model, {})
	var prov := str(p.get("provider", provider))
	var dollars := float(usage.get("searches", 0)) * float(SEARCH_PRICE.get(prov, 0.0))
	if p.is_empty():
		return dollars
	var input := float(usage.get("input", 0))
	var write := float(usage.get("cache_write", 0))
	var write_long := minf(float(usage.get("cache_write_1h", 0)), write)
	var read := float(usage.get("cache_read", 0))
	var output := float(usage.get("output", 0))
	var in_price: float = p["input"]
	var out_price: float = p["output"]
	var read_price: float = p["cache_read"]
	if p.has("long_above") and input + write + read > float(p["long_above"]):
		in_price = p["long_input"]
		out_price = p["long_output"]
		read_price = p["long_cache_read"]
	var mult: Dictionary = CACHE_WRITE.get(prov, CACHE_WRITE["claude"])
	var tokens := input * in_price + output * out_price + read * read_price
	tokens += (write - write_long) * in_price * float(mult["short"]) + write_long * in_price * float(mult["long"])
	return dollars + tokens / 1000000.0


static func month_of(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix)).substr(0, 7)


func append(record: Dictionary) -> Dictionary:
	var r := record.duplicate(true)
	if not r.has("t"):
		r["t"] = Time.get_unix_time_from_system()
	for k in TOKEN_FIELDS:
		r[k] = int(r.get(k, 0))
	r["searches"] = int(r.get("searches", 0))
	if not r.has("cost"):
		r["cost"] = cost(str(r.get("model", "")), r, str(r.get("provider", "")))
	if not r.has("priced"):
		var used := 0
		for k in TOKEN_FIELDS:
			used += int(r[k])
		r["priced"] = used == 0 or is_priced(str(r.get("model", "")))
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(month_of(float(r["t"])) + ".jsonl")
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		push_warning("Can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return r
	f.seek_end()
	f.store_line(JSON.stringify(r))
	f.close()
	return r


func record_lookup(session: String, programme: String, seconds: float, ok: bool, t := -1.0, provider := "codex",
		model := "", effort := "", usage := {}, searches := 0) -> Dictionary:
	var r := {"session": session, "programme": programme, "call_type": "lookup", "provider": provider,
		"model": model, "effort": effort, "seconds": seconds, "ok": ok, "searches": searches}
	for k in TOKEN_FIELDS:
		r[k] = int(usage.get(k, 0))
	if t >= 0.0:
		r["t"] = t
	return append(r)


## A lookup from a companion_lookup.gd result.
func record_lookup_result(session: String, programme: String, provider: String, effort: String, result: Dictionary,
		t := -1.0) -> Dictionary:
	return record_lookup(session, programme, float(result.get("total_ms", 0)) / 1000.0, bool(result.get("ok", false)),
			t, provider, str(result.get("model", "")), effort, result.get("usage", {}), int(result.get("searches", 0)))


func read_month(month: String) -> Array:
	return _read(dir.path_join(month + ".jsonl"))


func month_totals(month: String, credit := 0.0) -> Dictionary:
	var t := totals(read_month(month))
	t["month"] = month
	t["credit"] = credit
	t["credit_share"] = float(t["cost"]) / credit if credit > 0.0 else 0.0
	return t


func programme_totals(programme: String) -> Dictionary:
	var all: Array = []
	if DirAccess.dir_exists_absolute(dir):
		for name in DirAccess.get_files_at(dir):
			if name.ends_with(".jsonl"):
				for r: Dictionary in _read(dir.path_join(name)):
					if str(r.get("programme", "")) == programme:
						all.append(r)
	return totals(all)


static func totals(records: Array) -> Dictionary:
	var t := {"calls": 0, "lookups": 0, "lookup_seconds": 0.0, "lookup_cost": 0.0, "searches": 0, "input": 0,
		"cache_write": 0, "cache_read": 0, "output": 0, "tokens": 0, "cost": 0.0, "unpriced_calls": 0,
		"avg_latency_ms": 0.0, "remarks_returned": 0, "remarks_shown": 0, "dropped_late": 0, "lateness_rate": 0.0,
		"by_provider": {}, "by_type": {}}
	var latency_sum := 0.0
	var latency_n := 0
	for r: Dictionary in records:
		var type := str(r.get("call_type", "companion"))
		var lookup := type == "lookup"
		var c := float(r.get("cost", 0.0))
		t["cost"] += c
		for k in ["input", "cache_write", "cache_read", "output"]:
			t[k] += int(r.get(k, 0))
		t["searches"] += int(r.get("searches", 0))
		if not bool(r.get("priced", true)):
			t["unpriced_calls"] += 1
		var prov := str(r.get("provider", ""))
		var bp: Dictionary = t["by_provider"]
		if not bp.has(prov):
			bp[prov] = {"calls": 0, "lookups": 0, "cost": 0.0}
		bp[prov]["lookups" if lookup else "calls"] += 1
		bp[prov]["cost"] += c
		var bt: Dictionary = t["by_type"]
		if not bt.has(type):
			bt[type] = {"calls": 0, "cost": 0.0}
		bt[type]["calls"] += 1
		bt[type]["cost"] += c
		if lookup:
			t["lookups"] += 1
			t["lookup_seconds"] += float(r.get("seconds", 0.0))
			t["lookup_cost"] += c
			continue
		t["calls"] += 1
		if int(r.get("latency_ms", -1)) >= 0:
			latency_sum += float(r["latency_ms"])
			latency_n += 1
		t["remarks_returned"] += int(r.get("returned", 0))
		t["remarks_shown"] += int(r.get("shown", 0))
		t["dropped_late"] += int(r.get("dropped_late", 0))
	t["tokens"] = int(t["input"]) + int(t["cache_write"]) + int(t["cache_read"]) + int(t["output"])
	t["avg_latency_ms"] = latency_sum / latency_n if latency_n > 0 else 0.0
	if int(t["remarks_returned"]) > 0:
		t["lateness_rate"] = float(t["dropped_late"]) / float(t["remarks_returned"])
	return t


static func _read(path: String) -> Array:
	var out: Array = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var j := JSON.new()
		if j.parse(line) == OK and typeof(j.data) == TYPE_DICTIONARY:
			out.append(j.data)
	return out
