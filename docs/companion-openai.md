# Companion: OpenAI provider and lookups

Two sections for the companion's developer page (`docs/companion.md`). They cover the OpenAI API as a second
provider for the companion's thread (design 11.1), and the lookup worker that answers one question from the web
(design 10).

## OpenAI provider

`app/scripts/companion/companion_provider_openai.gd` uses the same interface as the Claude provider
(`companion_provider.gd`). It talks to the OpenAI Responses API over raw HTTPS with Godot's `HTTPClient`, and the
response is streamed. `provider_name()` is `"openai"`. The key comes in as the constructor's argument, from
`companion_keys.gd` under the provider name `"openai"`.

```gdscript
var p := preload("res://scripts/companion/companion_provider_openai.gd").new(CompanionKeys.get_key("openai"))
var id := p.stream(request)   # lines and the result come from p.poll(), called every frame
```

The provider polls on the main thread, the same as the Claude provider: there is no worker thread, and every signal
is emitted on the main thread. The connection is kept open between calls.

### Models and effort

| Model id | Name | Use |
|---|---|---|
| `gpt-6.2-sol` | GPT-6.2 Sol | The default: the documented model for everyday work |
| `gpt-6.2-astra` | GPT-6.2 Astra | The top model, at four times Sol's price |
| `gpt-6-luna` | GPT-6 Luna | Fast and cheap |

The request's `effort` is sent as `reasoning.effort` and is not changed. The names are `low` (the default), `medium`,
`high`, `xhigh`, `max` and `none`. Sol and Astra reject `none`, so for those models `none` becomes `low`. Luna and
Terra accept it. None of these models lists `minimal`, so `minimal` is treated as an unknown value. An unknown value
becomes `low`. The provider sends no sampling fields (`temperature`, `top_p`).

### Wire format

- `POST https://api.openai.com/v1/responses`, `"stream": true`, `"store": false`, header
  `authorization: Bearer <key>`.
- **System text.** The system blocks go into one `developer` message at the start of `input`, one `input_text` part
  for each block. The last part has `"prompt_cache_breakpoint": {"mode": "explicit", "ttl": "12h"}`. Top-level
  `instructions` is not used, because models from GPT-6.2 on put it after the input and never cache it.
- **Conversation.** A user turn is a `user` message with one `input_text` part. The conversation is cached through
  the default implicit breakpoint at the end of the latest user message, which has a 30-minute lifetime. Earlier
  user-message endings stay lookup points, so each call reads the previous call's prefix from the cache.
- **Earlier assistant turns.** The provider keeps each response's output items from its
  `response.output_item.done` events: reasoning items with their `encrypted_content`, message items with their
  `phase`, and any item type it does not know. It keeps them under the call id and sends them back as received, in
  order. A turn whose id has no stored items is sent as `{"role": "assistant", "content": "<text>"}`.
  `previous_response_id` and server-side conversations are not used. This keeps the thread append-only in the app's
  own hands, and nothing depends on the server keeping the conversation. With `previous_response_id`, all earlier
  input tokens are billed as input in any case.
- **Lines.** The provider sends one `line` signal for each complete line of `response.output_text.delta` text in a
  message item. It sends a part's last line at `response.output_text.done`. It sends nothing from a `commentary`
  phase message.
- **Usage.** `usage.input_tokens` includes the cached and the written tokens. The result's `input` is the ordinary
  part, `input_tokens - cached_tokens - cache_write_tokens`. `cache_read` is `cached_tokens` and `cache_write` is
  `cache_write_tokens`. `cache_write_1h` is the 12-hour part (`ttl_12h_tokens`). Reasoning tokens are counted in
  `output`, and `EventStream.reasoning_tokens` also gives them separately.
- **Refusal.** A `refusal` content part (`response.refusal.delta` / `.done`), or `response.incomplete` with the reason
  `content_filter`, gives the error `"refusal"`. The message is the refusal text.
- **Incomplete.** When the response runs out of output tokens, `ok` is true and the lines are kept.
  `stop_reason` is `max_output_tokens` and the response is not replayed, because its items may be partial.
- **Errors.** No error is retried inside the provider.

| Status | Error |
|---|---|
| 401, 403 | `auth` |
| 429 with `credit_balance_exhausted`, `insufficient_quota` or a spend or usage limit code | `auth` (only the account owner can fix it; `retry_after` -1) |
| 429 | `busy`, `retry_after` from `Retry-After`, else from the reset of an exhausted `x-ratelimit-*` limit |
| 5xx | `busy` (`Retry-After` when given, e.g. 503 `server_is_overloaded`) |
| other | `bad_request`, with the body's `error.message` |

For an error event or `response.failed` inside the stream, the provider maps the code: quota and key codes give
`auth`, `invalid*` and context-length codes give `bad_request`, and anything else gives `busy`.

- **Keys.** Every message built from an error body goes through `redact()`. It takes out the key itself, anything
  shaped like `sk-...`, and any `Bearer ...`, because a 401 body quotes part of the key.

### Ledger rows

`companion_ledger.gd` holds the price table. These are the OpenAI rows, standard tier, short context (up to 272K
input tokens), in dollars per million tokens, from https://developers.openai.com/api/docs/pricing on 2026-11-27:

| Model | Input | Cached input | Output | 30-minute write | 12-hour write |
|---|---|---|---|---|---|
| `gpt-6.2-sol` | 2.00 | 0.10 | 10.00 | 2.50 (1.25×) | 5.00 (2.5×) |
| `gpt-6.2-astra` | 8.00 | 0.40 | 40.00 | 10.00 (1.25×) | 20.00 (2.5×) |
| `gpt-6-luna` | 0.10 | 0.01 | 0.50 | 0.125 (1.25×) | 0.25 (2.5×) |

The 30-minute write multiplier is the same as the ledger's `CACHE_WRITE_5M` (1.25). The 12-hour write is 2.5 times
input, not the 2.0 times of `CACHE_WRITE_1H`. Above 272K input tokens, the input and cache prices double and output
is priced at 1.5 times.

### Tests

`app/tests/test_companion_provider_openai.gd` tests the provider with the fixture
`app/tests/fixtures/companion_openai/stream_reasoning.sse`. No socket is used.

## Lookups

A lookup is one question and one short answer from the web. It is separate from the streaming provider interface.

### Interface: `companion_lookup.gd`

```gdscript
ask(question: String, context: Dictionary, model := "", effort := "") -> int
poll(); cancel(id); provider_name(); models(); efforts()
signal answered(id, result)
```

- `context` is `{programme, english}`. `english` holds the programme's English title or details when they differ from
  `programme`, and is otherwise `""`. Do not put the viewer's notes or subtitles in `context`. The worker reads only
  these two fields.
- `result` has these fields: `{ok, error, message, status, retry_after, answer, sources: [{title, url}], searches,
  usage, model, total_ms}`. The errors are the same as the provider's, and the lookup fails with `network` after
  `TIMEOUT_MS` (60 s). Errors are not retried.
- `answer` is untrusted text and has been through `plain_text()`. Markdown links become their text. Addresses,
  citation marks, markup, list marks and control characters are removed. The answer is at most `MAX_ANSWER` (480)
  characters and is cut at a sentence end. `sources` holds at most three http(s) addresses, with titles made plain.
  The caller passes the answer on as a note that carries no `<viewer_said>` (design 9 and 10).

### OpenAI: `companion_lookup_openai.gd`

- One request, not streamed: `POST /v1/responses` with the instruction `app/companion/lookup_prompt.txt` as a
  developer message, and the programme and the question as the user message. Each value is in its own tag, with
  `< > &` escaped.
- `tools: [{"type": "web_search", "search_context_size": "low"}]`, `tool_choice: "required"`,
  `max_tool_calls: 4` (a limit on cost), `include: ["web_search_call.action.sources"]`, `reasoning.effort`,
  `max_output_tokens: 4000` and `store: false`.
- Models: `gpt-6-luna` (the default: a search does not need a top model), `gpt-6.2-sol` and `gpt-6.2-astra`. The
  efforts and their mapping are the provider's.
- Answer: the message's `output_text`, with each `url_citation` span removed where the span is a rendered link.
  Sources: the citations (title, url) first, then the search's own source list.
- Cost: $10.00 per 1,000 web search calls, counted per `search` action (`result.searches`), plus the search content
  tokens at the model's input price. Those tokens are already in `usage`. Source:
  https://developers.openai.com/api/docs/pricing ("Built-in tools"), 2026-11-27.
- OpenAI's web search guide says that an interface that shows information from web results must show the inline
  citations. On the headset, the answer's card must show the sources' titles.

### Tests

`app/tests/test_companion_lookup_openai.gd` tests the lookup with these fixtures:

- `lookup_citations.json`: an answer with citations.
- `lookup_no_results.json`: a search that found nothing.
- `lookup_refusal.json`: a refusal.

No socket is used.
