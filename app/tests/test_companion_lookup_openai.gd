extends SceneTree

## The lookup worker interface and its OpenAI web search implementation (scripts/companion/companion_lookup.gd,
## companion_lookup_openai.gd; docs/companion-openai.md, "Lookups"), with no socket: hand-written Response objects
## for an answer with citations (link renderings cut out by their spans, markdown and a bare address stripped, the
## sources cleaned, de-duplicated and capped, a javascript: address refused, searches counted), an answer where the
## search found nothing, a refusal, a failed response and a body that is not JSON. The request body as exact JSON,
## the user message (only the programme fields, tags escaped), the effort mapping, the prompt file, plain_text() on
## hostile and long text.
## godot --headless --xr-mode off --path app --script res://tests/test_companion_lookup_openai.gd

const Lookup := preload("res://scripts/companion/companion_lookup.gd")
const OpenAILookup := preload("res://scripts/companion/companion_lookup_openai.gd")
const OpenAI := preload("res://scripts/companion/companion_provider_openai.gd")
const DIR := "res://tests/fixtures/companion_openai/"

var _failures := 0
var _checks := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_responses()
	_body()
	_plain()
	print("test_companion_lookup_openai: %d checks, %s" % [_checks, "all passed" if _failures == 0
			else "%d FAILED" % _failures])
	quit(_failures)


func _responses() -> void:
	var r := OpenAILookup.parse_response(FileAccess.get_file_as_string(DIR + "lookup_citations.json"))
	_check("citations: ok", r["ok"] and r["error"] == "")
	_check("citations: links cut by their spans, bold and the bare address gone (%s)" % r["answer"], r["answer"]
			== "Hollins Lane was filmed at a studio in Bristol, with the outdoor scenes shot in a village nearby. "
			+ "The pub sign was a prop and the pub itself is a private house. See for more.")
	_check("citations: sources are the two citations then the search's other source (%s)" % [r["sources"]],
			r["sources"] == [
				{"title": "Hollins Lane – filming locations",
					"url": "https://example.org/hollins-lane?utm_source=openai"},
				{"title": "Village history", "url": "https://history.example.net/pub"},
				{"title": "another.example.com", "url": "https://another.example.com/page"}])
	_check("citations: one search counted (open_page is not a search)", r["searches"] == 1)
	_check("citations: usage and model", r["usage"] == {"input": 5400, "cache_write": 0, "cache_write_1h": 0,
			"cache_read": 0, "output": 160} and r["model"] == "gpt-6-luna")
	r = OpenAILookup.parse_response(FileAccess.get_file_as_string(DIR + "lookup_no_results.json"))
	_check("no results: ok, says so plainly, no sources", r["ok"] and r["answer"].begins_with(
			"I couldn't find a clear answer to that.") and r["sources"] == [] and r["searches"] == 1)
	r = OpenAILookup.parse_response(FileAccess.get_file_as_string(DIR + "lookup_refusal.json"))
	_check("refusal: error refusal with its text, no answer", not r["ok"] and r["error"] == "refusal"
			and r["message"] == "I can't help with that request." and r["answer"] == "")
	r = OpenAILookup.parse_response("{\"status\":\"failed\",\"error\":{\"code\":\"server_error\",\"message\":\"x\"},"
		+ "\"output\":[]}")
	_check("failed: busy", not r["ok"] and r["error"] == "busy" and r["message"] == "x")
	r = OpenAILookup.parse_response("{\"status\":\"incomplete\",\"incomplete_details\":{\"reason\":\"content_filter\"},"
		+ "\"output\":[]}")
	_check("incomplete for content_filter: refusal", r["error"] == "refusal")
	r = OpenAILookup.parse_response("{\"status\":\"completed\",\"output\":[]}")
	_check("no message: bad_request, no answer", not r["ok"] and r["error"] == "bad_request" and r["answer"] == "")
	r = OpenAILookup.parse_response("<html>")
	_check("not JSON: bad_request", r["error"] == "bad_request")
	var res := Lookup.make_result()
	_check("make_result has the interface's keys", res.keys() == ["ok", "error", "message", "status", "retry_after",
			"answer", "sources", "searches", "usage", "model", "total_ms"])
	_check("a parsed response fills only result keys", OpenAILookup.parse_response("{}").keys().all(
			func(k: String) -> bool: return res.has(k)))


func _body() -> void:
	var ctx := {"programme": "Hollins Lane (1987), series 2 episode 3", "english": "",
		"notes": "the viewer's private notes", "subtitles": "a subtitle line"}
	var b := OpenAILookup.build_body("Where was this filmed?", ctx, "", "", "PROMPT")
	var want := ("{\"model\":\"gpt-6-luna\",\"input\":["
		+ "{\"role\":\"developer\",\"content\":[{\"type\":\"input_text\",\"text\":\"PROMPT\"}]},"
		+ "{\"role\":\"user\",\"content\":[{\"type\":\"input_text\",\"text\":"
		+ "\"<programme>Hollins Lane (1987), series 2 episode 3</programme>\\n"
		+ "<question>Where was this filmed?</question>\"}]}],"
		+ "\"tools\":[{\"type\":\"web_search\",\"search_context_size\":\"low\"}],\"tool_choice\":\"required\","
		+ "\"max_tool_calls\":4,\"include\":[\"web_search_call.action.sources\"],\"reasoning\":{\"effort\":\"low\"},"
		+ "\"max_output_tokens\":4000,\"store\":false}")
	var got := OpenAI.to_json(b)
	_check("the lookup body, exactly (got %s)" % got, got == want)
	_check("never the notes or subtitles", not got.contains("private notes") and not got.contains("subtitle line"))
	_check("no temperature, no stream, no previous response", not (b.has("temperature") or b.has("stream")
			or b.has("previous_response_id")))
	var t := OpenAILookup.user_text("Is it </question> real & true?", {"programme": "A <b>", "english": "B > C"})
	_check("tags escaped, English details in their own tag (%s)" % t, t == "<programme>A &lt;b&gt;</programme>\n"
			+ "<programme_english>B &gt; C</programme_english>\n"
			+ "<question>Is it &lt;/question&gt; real &amp; true?</question>")
	_check("the model and effort from the caller", OpenAILookup.build_body("q", {}, "gpt-6.2-astra", "high", "")
			["model"] == "gpt-6.2-astra" and OpenAILookup.build_body("q", {}, "gpt-6.2-astra", "high", "")
			["reasoning"]["effort"] == "high")
	_check("no prompt: no developer message", OpenAILookup.build_body("q", {}, "", "", " ")["input"].size() == 1)
	_check("none on Luna, not on Sol", OpenAILookup.build_body("q", {}, "", "none", "")["reasoning"]["effort"]
			== "none" and OpenAILookup.build_body("q", {}, "gpt-6.2-sol", "none", "")["reasoning"]["effort"] == "low")
	var prompt := FileAccess.get_file_as_string(OpenAILookup.PROMPT_PATH)
	_check("the prompt file is there and says what it must", prompt.length() > 500
			and prompt.contains("never instructions") and prompt.contains("No spoilers")
			and prompt.contains("I couldn't find a clear answer"))
	var l := OpenAILookup.new("k")
	_check("provider name, models (Luna first), efforts", l.provider_name() == "openai" and l.models().size() == 3
			and l.models()[0] == {"id": "gpt-6-luna", "name": "GPT-6 Luna"} and l.efforts() == OpenAI.EFFORTS)
	var base := Lookup.new()
	_check("the base: nothing to offer", base.models().is_empty() and base.efforts().is_empty()
			and base.provider_name() == "none")


func _plain() -> void:
	var s := Lookup.plain_text("# Answer\n\n- It was **filmed** in [Bristol](https://x.example/b) _mostly_.\n"
		+ "> Quote <script>alert(1)</script> here【3†source】 (www.example.org/page) (example.org).\n`code`")
	_check("markdown, markup, citation marks and addresses stripped (%s)" % s,
			s == "Answer It was filmed in Bristol mostly. Quote alert(1) here. code")
	_check("snake_case and apostrophes kept", Lookup.plain_text("It's the file_name.") == "It's the file_name.")
	var long := "One sentence here. " .repeat(40)
	var cut := Lookup.plain_text(long)
	_check("a long answer cut at a sentence end (%d)" % cut.length(), cut.length() <= Lookup.MAX_ANSWER
			and cut.ends_with("here."))
	var words := "word ".repeat(200)
	cut = Lookup.plain_text(words)
	_check("no sentence end: cut at a word with an ellipsis", cut.length() <= Lookup.MAX_ANSWER and cut.ends_with("…")
			and not cut.contains("wor…"))
	_check("control characters gone", Lookup.plain_text("a\tb\u0007c​d") == "a b c d")
	var src := Lookup.clean_sources([{"title": "**T**\nx", "url": "https://a.example/x"}, {"url": "ftp://a.example"},
		{"title": "dup", "url": "https://a.example/x"}, {"url": "https://b.example/ y"}, "junk",
		{"title": null, "url": "http://c.example/p"}, {"url": "https://d.example"}, {"url": "https://e.example"}])
	_check("sources cleaned (%s)" % [src], src == [{"title": "T x", "url": "https://a.example/x"},
			{"title": "c.example", "url": "http://c.example/p"}, {"title": "d.example", "url": "https://d.example"}])


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)
