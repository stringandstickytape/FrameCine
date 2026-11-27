extends SceneTree

## The companion's usage ledger (scripts/companion/companion_ledger.gd; docs/companion.md): prices for both providers,
## worked by hand in the comments; the long-prompt tiers (Haiku above 100,000, OpenAI above 272,000); cache-write
## multipliers per provider; lookups with tokens and web searches, and the old form with none; an unknown model costing
## 0 and counted as unpriced; month and programme totals with lookups, per provider; a month's credit share.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_ledger.gd

const Ledger := preload("res://scripts/companion/companion_ledger.gd")
const ROOT := "user://test_companion_ledger/"
## 2026-11-17, UTC.
const T0 := 1795000000.0

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_clean(ROOT)
	_prices()
	_records()
	_clean(ROOT)
	print("test_companion_ledger: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


func _prices() -> void:
	# Opus: 1000 x 4.00 + 100 x 20.00 = 4000 + 2000 = 6000 per million -> $0.006.
	_near("Opus input and output", Ledger.cost("claude-opus-5-5", {"input": 1000, "output": 100}), 0.006)
	# Opus cache writes, 1000 short + 1000 long: 1000 x 4 x 1.25 + 1000 x 4 x 2.0 = 5000 + 8000 = 13000 -> $0.013.
	_near("Claude cache writes: 1.25 short, 2.0 long", Ledger.cost("claude-opus-5-5",
			{"cache_write": 2000, "cache_write_1h": 1000}), 0.013)
	# Sol, the same writes: 1000 x 2 x 1.25 + 1000 x 2 x 2.5 = 2500 + 5000 = 7500 -> $0.0075.
	_near("OpenAI cache writes: 1.25 short (30 min), 2.5 long (12 h)", Ledger.cost("gpt-6.2-sol",
			{"cache_write": 2000, "cache_write_1h": 1000}), 0.0075)
	# Sol: 1000 x 2.00 + 10000 x 0.10 + 1000 x 2 x 1.25 + 1000 x 2 x 2.5 + 500 x 10.00
	#    = 2000 + 1000 + 2500 + 5000 + 5000 = 15500 -> $0.0155.
	_near("Sol, every kind of token", Ledger.cost("gpt-6.2-sol", _sol_usage()), 0.0155)
	# Astra: 100 x 8.00 + 1000 x 0.40 + 100 x 40.00 = 800 + 400 + 4000 = 5200 -> $0.0052.
	_near("Astra", Ledger.cost("gpt-6.2-astra", {"input": 100, "cache_read": 1000, "output": 100}), 0.0052)
	# Luna: 1000 x 0.10 + 1000 x 0.01 + 1000 x 0.50 = 100 + 10 + 500 = 610 -> $0.00061.
	_near("Luna", Ledger.cost("gpt-6-luna", {"input": 1000, "cache_read": 1000, "output": 1000}), 0.00061)
	# Sol at exactly 272,000 input: 272000 x 2.00 = 544000 -> $0.544 (not above the line).
	_near("Sol at 272,000 input: the short price", Ledger.cost("gpt-6.2-sol", {"input": 272000}), 0.544)
	# Sol at 272,001: 272001 x 4.00 = 1088004 -> $1.088004.
	_near("Sol above 272,000: input doubled", Ledger.cost("gpt-6.2-sol", {"input": 272001}), 1.088004)
	# Sol, 200,000 input + 100,000 cached (300,000 counted as input) + 1000 short write:
	#   200000 x 4.00 + 100000 x 0.20 + 1000 x 4.00 x 1.25 = 800000 + 20000 + 5000 = 825000 -> $0.825.
	_near("Sol long: cached and written input doubled too", Ledger.cost("gpt-6.2-sol",
			{"input": 200000, "cache_read": 100000, "cache_write": 1000}), 0.825)
	# Astra long: 300000 x 16.00 + 1000 x 60.00 = 4800000 + 60000 = 4860000 -> $4.86.
	_near("Astra long: output 1.5 times", Ledger.cost("gpt-6.2-astra", {"input": 300000, "output": 1000}), 4.86)
	# Luna long: 300000 x 0.20 + 1000 x 0.75 = 60000 + 750 = 60750 -> $0.06075.
	_near("Luna long", Ledger.cost("gpt-6-luna", {"input": 300000, "output": 1000}), 0.06075)
	# Haiku at 100,000: 100000 x 0.10 = 10000 -> $0.01; at 100,001: 100001 x 0.50 = 50000.5 -> $0.0500005.
	_near("Haiku at 100,000", Ledger.cost("claude-haiku-5-5", {"input": 100000}), 0.01)
	_near("Haiku above 100,000", Ledger.cost("claude-haiku-5-5", {"input": 100001}), 0.0500005)
	# Searches: 3 x $0.01 on OpenAI; Luna tokens 2000 x 0.10 + 300 x 0.50 = 200 + 150 = 350 -> $0.00035.
	_near("OpenAI searches at $0.01 each, plus tokens", Ledger.cost("gpt-6-luna",
			{"input": 2000, "output": 300, "searches": 3}), 0.03035)
	_near("searches on an unpriced model are still costed by provider", Ledger.cost("gpt-x",
			{"input": 100, "searches": 1}, "openai"), 0.01)
	_near("an unknown model costs 0", Ledger.cost("mystery-1", {"input": 1000000, "output": 1000000}), 0.0)
	_check("is_priced", Ledger.is_priced("gpt-6.2-sol") and Ledger.is_priced("claude-opus-5-5")
			and not Ledger.is_priced("mystery-1"))
	_check("the dates and multipliers are where the header says", Ledger.PRICES_DATE == "2026-11-27"
			and Ledger.CACHE_WRITE["openai"]["long"] == 2.5 and Ledger.CACHE_WRITE["claude"]["long"] == 2.0)


func _records() -> void:
	var led := Ledger.new(ROOT)
	# A: Opus companion call, $0.006 (above). B: Sol companion call, $0.0155 (above).
	var a := led.append({"t": T0, "programme": "p1", "provider": "claude", "model": "claude-opus-5-5",
		"effort": "low", "call_type": "companion", "input": 1000, "output": 100, "latency_ms": 1000})
	var b_rec := {"t": T0 + 1, "programme": "p1", "provider": "openai", "model": "gpt-6.2-sol", "effort": "low",
		"call_type": "companion", "latency_ms": 3000}
	b_rec.merge(_sol_usage())
	var b := led.append(b_rec)
	# C: a model not in the table, with tokens: cost 0, unpriced.
	var c := led.append({"t": T0 + 2, "programme": "p2", "provider": "openai", "model": "mystery-1",
		"call_type": "companion", "input": 500})
	_check("A and B costed, priced", absf(a["cost"] - 0.006) < 1e-12 and absf(b["cost"] - 0.0155) < 1e-12
			and a["priced"] and b["priced"])
	_check("C costs 0 and is unpriced", c["cost"] == 0.0 and not c["priced"])
	# D: an OpenAI Luna lookup from its result: $0.03035 (above).
	var d := led.record_lookup_result("s1", "p1", "openai", "low", {"ok": true, "model": "gpt-6-luna",
		"usage": {"input": 2000, "cache_write": 0, "cache_write_1h": 0, "cache_read": 0, "output": 300},
		"searches": 3, "total_ms": 4200}, T0 + 3)
	_check("D: a lookup with tokens and searches (%s)" % [d], absf(d["cost"] - 0.03035) < 1e-12
			and d["call_type"] == "lookup" and d["provider"] == "openai" and d["model"] == "gpt-6-luna"
			and d["effort"] == "low" and d["searches"] == 3 and is_equal_approx(d["seconds"], 4.2) and d["priced"])
	# E: the old form, no usage: cost 0, still priced (nothing to price).
	var e := led.record_lookup("s1", "p1", 12.5, true, T0 + 4)
	_check("E: the old no-token form", e["cost"] == 0.0 and e["provider"] == "codex" and e["priced"]
			and e["seconds"] == 12.5)
	# F: a lookup on an unknown model with tokens and one search: $0.01 for the search, unpriced tokens.
	var f := led.record_lookup("s1", "p2", 3.0, true, T0 + 5, "openai", "gpt-x", "low", {"input": 100}, 1)
	_check("F: an unpriced lookup still pays its search", absf(f["cost"] - 0.01) < 1e-12 and not f["priced"])
	# Month: calls A, B, C = 3; lookups D, E, F = 3.
	#   cost 0.006 + 0.0155 + 0 + 0.03035 + 0 + 0.01 = 0.06185; lookups 0.03035 + 0 + 0.01 = 0.04035.
	#   tokens: A 1100 + B 13500 + C 500 + D 2300 + F 100 = 17500. unpriced: C and F. searches: 3 + 1 = 4.
	#   claude: 1 call, $0.006. openai: 2 calls (B, C), 2 lookups (D, F), 0.0155 + 0.03035 + 0.01 = $0.05585.
	#   codex: 1 lookup, $0. Latency over calls with one: (1000 + 3000) / 2 = 2000 (C has none).
	var m := led.month_totals(Ledger.month_of(T0), 10.0)
	_check("month: 3 calls, 3 lookups (%s)" % [m], m["calls"] == 3 and m["lookups"] == 3 and m["month"] == "2026-11")
	_near("month cost with lookups", m["cost"], 0.06185)
	_near("month lookup cost", m["lookup_cost"], 0.04035)
	_check("month tokens, searches, unpriced", m["tokens"] == 17500 and m["searches"] == 4
			and m["unpriced_calls"] == 2)
	var bp: Dictionary = m["by_provider"]
	_check("per provider: claude", bp["claude"]["calls"] == 1 and bp["claude"]["lookups"] == 0
			and absf(bp["claude"]["cost"] - 0.006) < 1e-12)
	_check("per provider: openai", bp["openai"]["calls"] == 2 and bp["openai"]["lookups"] == 2
			and absf(bp["openai"]["cost"] - 0.05585) < 1e-12)
	_check("per provider: codex", bp["codex"]["calls"] == 0 and bp["codex"]["lookups"] == 1
			and bp["codex"]["cost"] == 0.0)
	_check("by type", m["by_type"]["companion"]["calls"] == 3 and m["by_type"]["lookup"]["calls"] == 3)
	_near("average latency over calls only", m["avg_latency_ms"], 2000.0)
	_near("credit share of a 10 dollar credit: 0.06185 / 10", m["credit_share"], 0.006185)
	_check("lookup seconds 4.2 + 12.5 + 3.0", is_equal_approx(m["lookup_seconds"], 19.7))
	# Programme p1: A, B, D, E: 0.006 + 0.0155 + 0.03035 + 0 = 0.05185; nothing unpriced.
	var p := led.programme_totals("p1")
	_check("programme p1: 2 calls, 2 lookups, nothing unpriced", p["calls"] == 2 and p["lookups"] == 2
			and p["unpriced_calls"] == 0 and p["by_provider"]["openai"]["lookups"] == 1)
	_near("programme p1 cost", p["cost"], 0.05185)
	var p2 := led.programme_totals("p2")
	_check("programme p2: the two unpriced records", p2["unpriced_calls"] == 2 and absf(p2["cost"] - 0.01) < 1e-12)
	_check("an empty month", Ledger.new(ROOT).month_totals("2020-01")["calls"] == 0)


static func _sol_usage() -> Dictionary:
	return {"input": 1000, "cache_read": 10000, "cache_write": 2000, "cache_write_1h": 1000, "output": 500}


func _near(what: String, got: float, want: float) -> void:
	_check("%s: %.9f, want %.9f" % [what, got, want], absf(got - want) < 1e-12)


static func _clean(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
