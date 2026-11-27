# Companion

The companion watches a programme with the viewer and makes the odd remark as a toast, the way a friend on the sofa
would. The viewer can also talk to it. It reads the subtitles, a little ahead of the viewer, and sends them to a model
in one growing, cached conversation per programme. It is experimental and off by default.

This page is for developers. It covers the core loop: everything that runs a session with no user interface and no
player wiring. Memory (the notes files, the wrap-up) and key transfer have their own code. The prompts are
`app/companion/system_prompt.txt` and `app/companion/wrapup_prompt.txt`.

Code, all in `app/scripts/companion/`: `companion_subtitles.gd`, `companion_lines.gd`, `companion_provider.gd`,
`companion_provider_claude.gd`, `companion_provider_fake.gd`, `companion_planner.gd`, `companion_scheduler.gd`,
`companion_ledger.gd`, `companion_session.gd`. Tests: `app/tests/test_companion_subtitles.gd` (with the lines parser),
`test_companion_provider.gd`, `test_companion_planner.gd`, `test_companion_scheduler.gd`, `test_companion_session.gd`.
Fixtures, all invented, are in `app/tests/fixtures/companion/`. Everything runs headless against the fake provider and
a clock the test drives.

## The pieces

```
 position each tick ──► session ──► planner: is a call due? which cues?
                           │
                           ├──► provider.stream(request) ──► lines as they arrive ──► lines.gd checks each one
                           │                                                            │
                           │        remark ─► spoiler check ─► scheduler ─► toast_show / toast_hide
                           │        reply ──────────────────► scheduler (at once)
                           │        lookup, memory ─► the gate ─► lookup_wanted / memory_op
                           │
                           └──► ledger (one record per call) and the session log
```

- **`companion_subtitles.gd`** reads SRT, WebVTT and ASS/SSA into cues `{start, end, text}`. It strips tags, decodes
  entities and merges a repeated line into one cue. `chunk(from, to)` gives the lines as the prompt shows them,
  `[HH:MM:SS.s] text`. `gaps(min)` gives the silences, which the scheduler uses.
- **`companion_lines.gd`** parses and checks one output line: `remark`, `reply`, `lookup`, `memory` or `none`. A bad
  line comes back as `malformed`. The session drops it and counts it. Nothing in it throws.
- **`companion_provider.gd`** is the interface (below). **`companion_provider_claude.gd`** is the Claude Messages API.
  **`companion_provider_fake.gd`** gives scripted responses on the test's clock.
- **`companion_planner.gd`** decides when to call. It is driven by the playback position, never by a response
  finishing. A call sends the cues from the end of the last chunk to now + lookahead, about one call per 35 s of film.
  Paused: no calls. After a seek forward, the skipped cues go in the next call, marked as skipped. After a seek back,
  nothing new is sent until the position catches up. The lookahead covers one chunk plus the worst recent latency
  plus a margin. It rises when remarks arrive late. Chunks are shorter in dense dialogue.
- **`companion_scheduler.gd`** holds remarks until their time. It has one toast slot, and remarks are at least 8 s
  apart (scaled by the chattiness). Late remarks are dropped. When two remarks would overlap, the later one moves a
  little later, and if that is not enough, the higher priority wins. A remark is nudged into a nearby silence. A long
  remark waits for a silence with room, or is shown at its own time when there is none within 25 s. Replies,
  transcripts and notices show at once. The constants at the top of the script set all of this.
- **`companion_ledger.gd`** writes one JSON line per call to `user://companion/ledger/YYYY-MM.jsonl` (UTC month). It
  gives totals per programme and per month. The prices are estimates, in one table at the top with their date.
- **`companion_session.gd`** runs one programme's session. The player owns it.

## The session

```gdscript
var session := preload("res://scripts/companion/companion_session.gd").new({
	"provider": provider,             # built by the caller for the companion job
	"subtitles": subs,                # a companion_subtitles.gd with the programme's cues
	"system_text": filled_prompt,     # the system prompt with its notes filled in (or an Array of blocks)
	"settings": {"model": "claude-opus-5-5", "effort": "low", "chattiness": "talkative", "english": "British",
		"credit": 0.0, "month_spent": 0.0},
	"clock": func() -> int: return Time.get_ticks_msec(),
	"programme_info": {"show_key": ..., "show_title": ..., "title": ..., "episode_key": ..., "series": 1,
		"episode": 3, "programme": details_text, "duration": 1800.0},
})
session.tick(position, playing)       # every frame or so
session.viewer_said(text, position)   # after the voice button is released
session.lookup_answer(question, answer)
session.memory_saved(file, id, text)
session.feedback(remark_id, "good")   # or "shush"
var log := session.stop()
```

Signals: `toast_show(toast)` and `toast_hide(id)`, where a toast is `{id, kind, text, seconds, dismissible}` and
`kind` is one of `remark`, `reply`, `transcript`, `lookup_pending`, `notice`. Also `lookup_wanted(question)`,
`memory_op(op)`, `off(reason)` (`auth`, `credits` or `bad_request`) and `stats_changed`.

The model and the effort are fixed for the life of a session, because changing either mid-thread throws the cache
away. A change applies from the next programme. The chattiness can change at any time: it goes to the model in a
`<settings>` block.

What the session enforces:

- **Append-only.** A user turn and its response join the thread together, and only once the response has finished.
  A failed call leaves the thread as it was, and its blocks go in the next turn. Every request is the previous one
  plus one turn.
- **One call at a time.** A question waits for the call in flight to finish streaming, then goes next, ahead of any
  trigger. So the turns always alternate and nothing is edited. The cost is the rest of that response's streaming
  time, a few seconds.
- **The gate.** `lookup` and `memory` lines are accepted only in the response to a turn that holds `<viewer_said>`.
  Such a turn carries no subtitles and no lookup answers, so nothing untrusted shares it. A subtitle that says
  "remember this" cannot write a note.
- **The spoiler check.** A remark is dropped when its time is not later than the turn's `<now>`, or is more than 1.5 s
  after the end of the last cue sent.
- **Quiet.** Only replies and priority-3 remarks are shown.
- **Failures.** On a busy or network error, it skips to the next trigger. On an auth error, it switches itself off
  with a notice toast. On a refusal, it withdraws that response's pending remarks. When the month's credit is used, it
  switches itself off.

The session log is one JSON file per session in `user://companion/sessions/<id>.json`. It is rewritten after every
response and every viewer event. It holds every remark (shown or not, and why not), everything the viewer said,
the replies, the lookups and their answers, the feedback and the saved notes. It has `wrapped_up: false`, which the
memory code sets when the wrap-up is done. The header of `companion_session.gd` lists the fields.

## Providers

A provider streams one call per `stream(request)`. It emits `line(id, text)` for each complete output line as soon as
its newline arrives, then `finished(id, result)`. The session calls `poll()` every tick. The request does not depend
on the vendor:

```
{model, system: [text blocks], turns: [{role: "user", text} | {role: "assistant", id, text}], max_tokens, effort}
```

An assistant turn names the call that produced it. The provider sends back its own stored copy of that response.
`result` holds `{ok, error, status, retry_after, stop_reason, usage: {input, cache_write, cache_write_1h, cache_read,
output}, model, latency_first_line_ms, total_ms, replayable}`. `models()` and `efforts()` list what a settings page can
offer. There is no retry inside a provider. To add a vendor, extend `companion_provider.gd`.

## Wire format (Claude)

- `POST https://api.anthropic.com/v1/messages` with `content-type: application/json`, `x-api-key` and
  `anthropic-version: 2026-10-21`. The body has `stream: true`.
- The models are `claude-opus-5-5` (the default), `claude-sonnet-5-5` and `claude-haiku-5-5`. `max_tokens` is 8000
  (thinking counts against it). `output_config.effort` comes from the request, with `low` as the default and for an
  unknown value. The provider never sends `temperature`, `top_p`, `top_k` or `thinking`.
- On Opus and Sonnet only, the provider sends `anthropic-beta: server-side-fallback-2026-07-01` and
  `"fallbacks": "default"`. A `refusal` stop reason is reported as the error `refusal`. It never crashes the loop.
- Caching: `system` is an array of text blocks. The last one has `cache_control {type: ephemeral, ttl: 1h}`, because
  the prefix is fixed for the programme and a pause can be longer than five minutes. The top-level
  `cache_control {type: ephemeral}` caches the growing conversation.
- The stream is Server-Sent Events. The provider parses each `data:` JSON by its own `type`. It rebuilds the content
  array (thinking blocks with their signatures, text blocks, and unknown blocks as received) and sends it back
  unchanged as that assistant turn on every later call. Output lines come from the text blocks only.
- The provider maps errors as follows. 401 and 403 give `auth`. 429 and 5xx (529 too) give `busy`, with the
  `retry-after` seconds. A 400 gives `bad_request` with the message. A dropped connection or a timeout gives
  `network`.
- HTTPClient is polled every frame on the main thread, with no worker thread. Each step of the connection is
  non-blocking, so the signals arrive on the main thread with no locking. The connection stays open between calls.
- The SSE parser (`SseStream`) and the body builder work without a socket. `test_companion_provider.gd` feeds them a
  stream recorded by hand, split at awkward byte boundaries.
