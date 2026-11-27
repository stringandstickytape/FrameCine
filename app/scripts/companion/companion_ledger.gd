extends RefCounted

## The companion's usage ledger (docs/companion.md; design 12): one record per model call, appended as a JSON line to
## user://companion/ledger/YYYY-MM.jsonl (the month of the record's time), with totals per programme and per month.
## Codex lookups are recorded too (call_type "lookup", no tokens) and counted apart.
##
## A record: {t (Unix seconds), session, programme, film_s, provider, model, effort,
##   call_type: "companion" | "question" | "wrapup" | "tidy" | "lookup", input, cache_write, cache_write_1h,
##   cache_read, output (tokens), cost (estimated dollars), latency_ms (first line; -1 with none), total_ms, returned, shown, dropped_late, dropped (other
##   reasons), ok, error, seconds (lookups)}
##
##   var ledger := preload("res://scripts/companion/companion_ledger.gd").new()   (or .new(dir) for tests)
##   ledger.append(record) -> the record as written (t, month and cost filled in when missing)
##   ledger.record_lookup(session, programme, seconds, ok, t = now)
##   ledger.read_month("2026-11") -> Array, ledger.month_totals(month, credit = 0.0), ledger.programme_totals(programme)
##   cost(model, usage) -> dollars, totals(records) -> Dictionary, month_of(unix) -> "YYYY-MM"   (static)
## totals: {calls, input, cache_write, cache_read, output, tokens, cost, avg_latency_ms, remarks_returned,
##   remarks_shown, dropped_late, lateness_rate, lookups, lookup_seconds, by_provider: {name: {calls, cost}},
##   by_type: {call_type: {calls, cost}}}; month_totals adds {month, credit, credit_share} (share 0 with no credit).
## The monthly credit is a setting passed in, never a constant here.

## ESTIMATES, looked up on PRICES_DATE: check the provider's pricing page before relying on them. Dollars per
## million tokens. Cache writes cost CACHE_WRITE_5M or CACHE_WRITE_1H times the input price. Haiku's prices rise for
## a prompt (input + cache write + cache read) above long_above tokens; its long cache-read price is not published
## and is taken at the same five times.
const PRICES_DATE := "2026-11-27"
const PRICES := {
	"claude-opus-5-5": {"input": 4.00, "output": 20.00, "cache_read": 0.20},
	"claude-sonnet-5-5": {"input": 2.00, "output": 10.00, "cache_read": 0.10},
	"claude-haiku-5-5": {"input": 0.10, "output": 0.50, "cache_read": 0.01,
		"long_above": 100000, "long_input": 0.50, "long_output": 2.50, "long_cache_read": 0.05},
}
const CACHE_WRITE_5M := 1.25
const CACHE_WRITE_1H := 2.0
const DIR := "user://companion/ledger/"
const TOKEN_FIELDS: Array[String] = ["input", "cache_write", "cache_write_1h", "cache_read", "output"]

var dir := DIR


func _init(directory := DIR) -> void:
	dir = directory


## Estimated dollars for one call's usage {input, cache_write, cache_write_1h, cache_read, output}; 0 for a model
## not in PRICES.
static func cost(model: String, usage: Dictionary) -> float:
	var p: Dictionary = PRICES.get(model, {})
	if p.is_empty():
		return 0.0
	var input := float(usage.get("input", 0))
	var write := float(usage.get("cache_write", 0))
	var write_1h := minf(float(usage.get("cache_write_1h", 0)), write)
	var read := float(usage.get("cache_read", 0))
	var output := float(usage.get("output", 0))
	var in_price: float = p["input"]
	var out_price: float = p["output"]
	var read_price: float = p["cache_read"]
	if p.has("long_above") and input + write + read > float(p["long_above"]):
		in_price = p["long_input"]
		out_price = p["long_output"]
		read_price = p["long_cache_read"]
	var dollars := input * in_price + output * out_price + read * read_price
	dollars += (write - write_1h) * in_price * CACHE_WRITE_5M + write_1h * in_price * CACHE_WRITE_1H
	return dollars / 1000000.0


static func month_of(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix)).substr(0, 7)


func append(record: Dictionary) -> Dictionary:
	var r := record.duplicate(true)
	if not r.has("t"):
		r["t"] = Time.get_unix_time_from_system()
	for k in TOKEN_FIELDS:
		r[k] = int(r.get(k, 0))
	if not r.has("cost"):
		r["cost"] = cost(str(r.get("model", "")), r)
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


func record_lookup(session: String, programme: String, seconds: float, ok: bool, t := -1.0) -> Dictionary:
	var r := {"session": session, "programme": programme, "call_type": "lookup", "provider": "codex",
		"seconds": seconds, "ok": ok, "cost": 0.0}
	if t >= 0.0:
		r["t"] = t
	return append(r)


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
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".jsonl"):
			for r: Dictionary in _read(dir.path_join(name)):
				if str(r.get("programme", "")) == programme:
					all.append(r)
	return totals(all)


static func totals(records: Array) -> Dictionary:
	var t := {"calls": 0, "input": 0, "cache_write": 0, "cache_read": 0, "output": 0, "tokens": 0, "cost": 0.0,
		"avg_latency_ms": 0.0, "remarks_returned": 0, "remarks_shown": 0, "dropped_late": 0, "lateness_rate": 0.0,
		"lookups": 0, "lookup_seconds": 0.0, "by_provider": {}, "by_type": {}}
	var latency_sum := 0.0
	var latency_n := 0
	for r: Dictionary in records:
		var type := str(r.get("call_type", "companion"))
		if type == "lookup":
			t["lookups"] += 1
			t["lookup_seconds"] += float(r.get("seconds", 0.0))
			continue
		t["calls"] += 1
		for k in ["input", "cache_write", "cache_read", "output"]:
			t[k] += int(r.get(k, 0))
		var c := float(r.get("cost", 0.0))
		t["cost"] += c
		if int(r.get("latency_ms", -1)) >= 0:
			latency_sum += float(r["latency_ms"])
			latency_n += 1
		t["remarks_returned"] += int(r.get("returned", 0))
		t["remarks_shown"] += int(r.get("shown", 0))
		t["dropped_late"] += int(r.get("dropped_late", 0))
		for group in [["by_provider", str(r.get("provider", ""))], ["by_type", type]]:
			var g: Dictionary = t[group[0]]
			if not g.has(group[1]):
				g[group[1]] = {"calls": 0, "cost": 0.0}
			g[group[1]]["calls"] += 1
			g[group[1]]["cost"] += c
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
