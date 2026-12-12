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
  `[HH:MM:SS.s] text`, with a speaker label from the subtitles' colours when there are any ("Speakers by colour",
  below). `gaps(min)` gives the silences, which the scheduler uses.
- **`companion_lines.gd`** parses and checks one output line: `remark`, `reply`, `lookup`, `memory`, `play_next`
  (below, "After the programme") or `none`. A bad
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

## In the player

Under System → Companion, spacing and reading time follow the playback speed. **Silent during dialogue**
holds remarks while subtitle cues are active. This depends on accurate subtitles and cannot detect
unsubtitled speech. **Dismiss for this programme** stops the companion through retries of that path.
Opening a different film or advancing gaplessly clears dismissal.

**Seen scenes only** starts a fresh conversation when changed. It feeds completed cues from watched
intervals, skips over jumps and clears the conversation on rewind. It omits programme metadata,
preparation, lookups, memory notes, suggestions and the whole-programme discussion. It cannot erase a
model's prior knowledge or prevent a viewer from revealing a detail. Existing logs and usage records
remain on disk.

The programme estimate displays USD spent so far using the ledger prices, including attributable
preparation, lookups and notes. Missing model prices make it partial. It resets on changing paths
and can differ from the provider's bill.

`companion.gd` is the feature node (`main.features.companion`, made by `scripts/play/features.gd`). Its settings are
the `[companion]` section: `enabled` (false), `chattiness` ("talkative"), `whole_programme` (false), `display` ("panel": the chat panel, below; or "toasts"), `companion_provider`, `_model`, `_effort`,
the same for `notes_` and `lookup_` ("anthropic", "anthropic" and "openai"; model "" is the provider's default;
effort "low"), `credit_anthropic`, `credit_openai` (dollars a month for the usage display; 0 shows none) and
`refused_key` (a hash that marks a key the provider refused; never the key), `after_programme` (true) and
`share_library_titles` (true) (below, "After the programme"), and the preparation's (`docs/companion-prepare.md`,
with `script_sidecars`, true). Off, the node only registers its commands: no objects, no files, no network.

```
 file_opened ─► keys and refusal checked ─► subtitle files on a share loaded (external_subtitles.gd, up to 15 s)
            ─► Director.index(main): the whole track's text ─► companion_subtitles.gd (as SRT)
            ─► worker thread: companion_programme.gd describe(), episode_key(), prompt_parts(), this month's spend
            ─► the prompt filled ─► companion_jobs.gd provider_for("companion") ─► companion_session.gd
 every frame: session.tick(position, playing)      player.seeked ─► session.seek()
 the programme over (last line heard; credits or the player's end) ─► <watch_next> built ─► the closing piece
            ─► the talk afterwards (below, "After the programme")
 stop, another file, the switch, AFTER_MINUTES of silence after the end, or an end before the last line was heard
            ─► session.stop() ─► wrap-up (notes job) ─► tidy when over_cap
 the first time the feature is on in a run ─► catch_up
```

- **Subtitles.** The text of the whole programme comes from the director's index
  (`scripts/director/director.gd`): the engine's `MediaSource.get_subtitle_lines(track)`, which reads a text track
  inside the file (the engine reads the whole file for it: 8 s for 800 MB, more over a share) or a subtitle file the
  engine loaded, else subtitle files next to a local video. The track is the one shown, else the first text track.
  The engine already gives what the companion needs: nothing more is asked of it. Bitmap tracks have no text.
- **Speakers by colour.** Many subtitle files (British broadcast ones above all) colour each speaker's lines. The
  colours are carried to the model as a hint (`scripts/director/subtitle_colours.gd`): SubRip `<font color>` (hex,
  short hex or a name), WebVTT `<c.yellow>` classes, ASS `\c` / `\1c` overrides and `\r`, and an ASS line's style
  colour. The director's lines keep a `markup` field (canonical `<font color="#rrggbb">` tags) beside `text` and
  `norm`, which never hold it, so search is unchanged; `lines_to_srt` writes the markup when it holds the same words
  as the text. The engine's dump gives SubRip colours, from an external file and from a track in the film alike, as
  ASS overrides in each line's `ass` field (`text` is plain; checked with the WSL engine, 2026-11-27), so both are
  covered; ASS style colours of an engine track only for the track shown and only when `get_subtitle_header()` has
  them (an external ASS file: yes; an ASS track inside the film read before playing: the header came back empty).
  `chunk()` labels each part of a cue `(yellow) ...`, `(white) one / (cyan) two`: white, yellow, cyan, green,
  magenta, red and blue by name, any other colour `colour-1`, `colour-2` in order of first appearance, uncoloured
  text white. A file with no colours, or one colour throughout, gets no labels: its output is as before. The labels
  are in `chunk()` only; cue text, merging, `gaps()` and every time are as without them. The prompt tells the model
  what the labels mean and never to mention them.
- **The whole programme** (`[companion] whole_programme`, false; System, Companion, "Give it the whole script
  first"). The system prompt's last section, `--- THE WHOLE PROGRAMME ---` / `{{whole_programme}}`, comes after
  EARLIER VIEWINGS so that everything before it is byte-identical in both modes. Off, it holds one line
  (`WHOLE_PROGRAMME_OFF`); on, `app/companion/whole_programme.txt` (what the viewer chose, what may and may not be
  done with it) and then every cue in `chunk()` format with the speaker labels (`whole_programme_text()`). The two
  sentences near the top about subtitles a little ahead and the spoiler rule point to that section; nothing else in
  the prompt changes. Turns are unchanged: the planner sends chunks as before, and a remark's `at` must still be
  within the cues sent. The setting applies from the next programme (a new system text mid-thread would throw the
  cached thread away): `whole_programme_pending()`, `companion_status` `whole_programme_pending` and the section's
  status line say so. The session log records `whole_programme: true|false`. Cost: the system text is one block, the
  provider caches it (Claude an hour, OpenAI twelve); for a 550-cue episode the script is about 36,000
  characters (some 65 a cue with its time and label), so at 3.5 characters a token the first call writes roughly
  14,000 tokens to the cache instead of about 3,500 (the prompt and notes alone), and each later call reads those
  14,000 back from it, besides the thread.
- **Programme details** (`companion_programme.gd`): the library's identification (`LibraryIndex.details_for`, the
  same as the overlay's title), else the file name cleaned up, saying that it is all that is known. Never a cast, a
  year or a writer that no file gives. The NFO's plot is left out: it can spoil.
- **Jobs** (`companion_jobs.gd`): `provider_for(job)`, `lookup_for()`, `job(job)`, `why_not(job)` ("no_key",
  "no_implementation"). The scripts are found by path for each provider; a provider with no script for a job (the
  Anthropic lookup) shows as unavailable. `test_factory` stands in for all of it in tests.
- **The notes job** runs the wrap-up's and tidying's `complete`: one call, its lines collected, recorded in the
  ledger as `wrapup` or `tidy`. A call never holds up closing a file or quitting: an unfinished one is the
  catch-up's at the next start.
- **Memory lines** from the session go to `memory.apply()`; a saved one goes back as `memory_saved()`.
- **Lookups.** `lookup_wanted` → the lookup job's `ask(question, {programme, english}, model, effort)` → `answered`
  → `session.lookup_answer()`, and the ledger's `record_lookup_result()`. With no lookup service the model is told
  "Lookups are unavailable", so its reply says so. The sources' titles (up to three) go under the reply that follows
  the answer (within 90 s), as the search provider's terms require; the simpler of the two places, since the answer
  itself is shown only through the reply.
- **Off.** `off(reason)`: the session's own notice shows, the session stops and is wrapped up; `enabled` stays, and
  the next programme tries again, except after `auth`: until another key is set (the key store's `describe()`
  changes), each programme shows the refusal and does not start.
- **The preparation pass** (`[companion] prepare`, off by default; `docs/companion-prepare.md`): before the film
  starts, a model that listens to the programme's audio turns the subtitles into a script (speakers, the real words,
  what is heard). The film is held while it runs, with Start and Skip; the session then gets the prepared script.
  **With it on, the programme's audio and subtitles are sent to the chosen provider (Google by default) before it
  plays.** Google's Files API documentation says uploaded files are deleted automatically after 48 hours; the app
  deletes each upload as soon as its calls are done. Off (or the companion off), none of it runs.
- **Usage.** `usage()` is this month's ledger per provider (`claude` counts as `anthropic`): calls, lookups, tokens,
  estimated cost, and the share of the credit. When `unpriced_calls` > 0 (a model the ledger has no prices for) the
  display says the estimate is incomplete.

### After the programme

`[companion] after_programme` (true; System, Companion, **Talk it over when it ends**). The viewer's words: "It would
be good if after the episode it wrapped up with a longer comment and you could possibly discuss what to watch next".

- **When it is over** (`companion_session.gd`). First the last spoken line must be heard: the film plays through it
  (a tick while playing that lands inside it or crosses its end, not a seek that lands beyond it). Prepared, the last
  spoken line is the last cue that is not a non-speech line; plain, the last cue. Then the programme is over when the
  player ends (`player.ended` → `session.player_ended()`), or, still playing, when the position passes the credits
  point: with a prepared script, the first `music_start` heard with or after the last spoken line, plus
  `CREDITS_AFTER_MUSIC` (3 s), never before that line's end plus a second; else the last cue's end plus
  `CREDITS_AFTER_LAST` (15 s; a film that ends sooner is caught by the player's end). A seek past the last line, a
  stop or another file in the middle never ends it (stopping early gets nothing: the session stops as before). Once
  a session: `programme_over(at)`, a `programme_ended` event in the log, and no more subtitle turns.
- **The ended turn.** `companion.gd` builds the `<watch_next>` text on a worker thread
  (`companion_watch_next.gd`) and hands it over (`session.programme_ended(at, text)`); one turn goes with
  `<programme_ended at="HH:MM:SS"/>` and `<watch_next>...</watch_next>` (escaped like any material). No viewer words
  share it, so the gate is shut for its response. Its replies are the closing piece: toast kind `reply` with `closing`
  and `stays`; the panel keeps it as a reply item with the flash; without the panel the toast stays until it is
  dismissed or the next toast comes (`companion_toast.gd` `stays`). A remark after the end is dropped (`over`). Quiet:
  the turn waits until the viewer speaks, then goes just before their words with `viewer_waiting="true"`, and the
  prompt tells the model to answer it with `none` and answer the viewer next (one extra small call). A failed ended
  turn goes again once.
- **Then a conversation.** The session stays open while the same file is loaded (ended, or paused at the end): hold B
  as before (no film to pause: the film is paused only when it was playing), replies at once. It closes when another
  file opens, the file is closed (`main.current_path` changes), the companion is switched off, or after
  `AFTER_MINUTES` (20) without the viewer speaking (`session.after_idle_ms()`, from the end or the viewer's last
  words). The wrap-up then runs as ever; the log's `programme_ended`, `closing`, `play_next` events and the
  `after: true` viewer and reply events reach it (`companion_wrapup.gd` lines "the programme ended", "companion's
  closing piece: ...", "after the end, viewer said: ..."). Playing the film again from earlier after the end keeps the
  session in its talk: nothing is remarked until the next programme.
- **What to watch next** (`companion_watch_next.gd`), from what the app knows, no network: the next item in the
  queue (`main.playlist`, as `play_queue.gd` edits it) and whether it is the next episode; the next episode of this
  series from the library (`library_index.gd`: the show's seasons in its own order) or that the library does not have
  it; the "continue watching" entries (`resume.gd continue_watching()`, title and minutes in, up to 10); and the
  library's shows and films (kind, title, year), up to 300, the most recently added (the folder's or a season folder's
  change time) or watched (`resume.gd entry_by_key()` for the card's files) first. Titles as the library shows them
  (`title_for`); a file outside it by its cleaned-up name (`companion_programme.gd clean_name()`); never a path, a file
  name, an extension or a plot. With `[companion] share_library_titles` off ("Tell it what is in my library, for
  suggestions"), only the next episode of the same series. **With it on, the titles in the library go to the model
  provider at the end of a programme**; the settings' privacy lines say so.
- **play_next.** The "next" command's own action, `main.next_file()`, is safe to call: `{"type":"play_next"}` is
  accepted only in the response to a turn holding `<viewer_said>` (the gate of `lookup` and `memory`) and only after
  the end; the next file opens `PLAY_NEXT_DELAY_MS` (4 s) later, so the spoken-style confirmation can be read (the
  new file then starts a new list). Nothing next in the queue: a notice. Anything else the viewer asks to start, the
  model says how (the library, the Up next card).
- **The prompt** (`system_prompt.txt`, AFTER THE PROGRAMME): the closing piece (what a friend says as the credits roll,
  specific, may pick up something the viewer said, may look ahead to the next episode without spoiling it, ends
  leaving the door open with at most one light optional prompt); then an ordinary conversation with suggestions from
  the list, a reason each, a few at most; the spoiler rule lifted for the programme that ended, in full for anything
  else.
- **Cost.** The ended turn and the talk go in the same cached thread: nothing new.
- **Off is off.** Off (or switched off before the library was read), no ended turn and no titles are sent.
- **Commands.** `companion_status` `after_programme`, `share_library_titles`, `programme_over`; `companion_settings`
  {after_programme, share_library_titles}.

Tests: `app/tests/test_companion_after.gd`.

### The toast

`ui/companion_toast.gd`: a themed panel in the world, placed once when a toast appears: 1.4 m away, 24 degrees to the
right of the gaze and 16 below, moved further out while any corner of it, seen from the head, lies over the screen's
flat picture (not checked in 180 / 360). About 38 characters a line at 20 texture pixels a degree (the watch-along
card's density), 12 lines a page, **More** for the next page. The constants are at the top of the script, each with
its reason: they are best estimates, not seen in the headset. It fades with the theme's `fade_ms`. A reply stays until
it is dismissed, the next toast, or 120 s; other toasts follow the scheduler's hide. It is a laser target through
`ui_layer.gd` `point_hit()`, the watch-along card's way (marked `companion`): the trigger presses **Good one** or
**Shush** (remarks only, to `session.feedback()`), **More** or **Dismiss** (to `session.dismiss()`).

### The panel

`ui/companion_panel.gd`, the display by default (`[companion] display = "panel"`; `"toasts"` is the toast above,
unchanged). A themed panel in the world, fixed to the film's screen: its right edge 3 % of the picture's width
(`GAP_SHARE`) left of the picture, as tall as the picture, 20 % of its width (`WIDTH_SHARE`), in the screen's plane
(on a curved screen, along the tangent at the left edge). It is placed again every frame it shows, so it follows a
move, a resize, a recentre, the auto crop and a new room. With a picture all around (180 / 360), or no screen shown,
the toast stands in, and the panel still keeps the item.

- **What it holds.** Every toast the session shows becomes an item, and stays: `toast_hide` removes nothing.
  Remarks are plain text; the viewer's lines are indented from the left, right-aligned, on the toast fill, with "You"
  by the time; replies are on a card, indented from the right, with a lookup's source titles under them; lookup notes
  and notices are muted. Each has its film time, small. The newest item's time is in the accent for as long as its
  toast would have lasted. Up to 300 items (`MAX_ITEMS`); a new programme starts a new list.
- **Scrolling.** The view stays at the bottom as items arrive. Scrolled up, it stays put and **New** shows in the
  header; scrolling to the bottom, or New, follows again. The stick scrolls it while the laser is on it
  (`ui_layer.gd` `on_stick` → `companion.panel_scroll()`).
- **Buttons.** **Good one** and **Shush** show only on the remark under the laser (their space is kept on every
  remark, so nothing moves under the laser), to `session.feedback()`. **Hide** in the header hides it until the next
  programme or the settings' **Show the panel**; while hidden, replies, the viewer's lines and notices show as toasts,
  remarks only go to the list. There is no Dismiss. While the viewer holds B (past a tap) a muted "Listening..." line
  sits at the bottom until what was heard replaces it; speaking also lets go of a reply that holds the session's slot.
- **Text size by angle.** The texture has 20 pixels a degree from the head (`PX_PER_DEGREE`, the toast's), so its
  15 px text is about 0.75 degree tall at any distance. It flows again when the head's distance changes by more than
  a fifth or the picture's size by more than 2 %. Fewer than 18 characters a line (`MIN_CHARS`): it widens to at most
  60 % of the picture (`MAX_WIDTH_SHARE`), then the text gets smaller, down to 0.8 of the toast's
  (`MIN_TEXT_SCALE`). The panel is 40 % of the picture's width (`WIDTH_SHARE`; 20 % at first, doubled at the viewer's
  word, 2026-11-27).
- **Seen.** The laser and its dot are drawn over it while the laser is on it (`xr_hand.gd` `set_laser_on_top`).
  No depth test, render priority 11 (the toast's; under the pane's 12), whatever the room: the viewer's
  choice, so that a telly's cabinet or a car's dashboard never hides it.
- **The film layer.** The film's quad layer sits behind the scene with a hole punched only where the picture is, so
  the panel, beside it, is drawn in the eye buffers over the room as anything else is. The layers over the film
  (sort order 1) cover only the picture's rectangle seen from each eye, and draw only the front bit (the panel is not
  on it), so they neither cover nor redraw the panel. Checked by reading `film_layer.gd`; not seen in the headset.
- **Commands.** `companion_status` gives `display`, `display_in_use` (`panel`, `toasts`, `hidden` or `off`) and
  `panel_items` (a count, never the text). `companion_settings` takes `display` and `panel_shown`.
  `companion_feedback` good or shush goes to the newest remark in the panel; dismiss is refused there.

Tests: `app/tests/test_companion_panel.gd`.

### Voice

`ui_layer.gd` `voice_route()` gives the press to `"companion"` when the companion has a session running, nothing
selected takes text (page, PC window, agent window), and `voice_target()` is null or the viewer chose the companion
in "Voice goes to" (`[assistant] voice_to = "companion"`, offered in the assistant section's choice while the
companion is on). Every other route is as it was. `on_talk(true)` starts its own recorder (`push_to_talk.gd`, its
link the companion); the film pauses once the press is longer than a tap (300 ms: a tap of B is the keyboard). On
release the clip goes to the speech to text on the headset; the transcript goes to `viewer_said()` with the position
of the press, and the film plays again (also after 20 s with no answer, and at once for a tap or a failure, with a
short notice for a failure).

### Settings and commands

System, **Companion** (`ui/companion_row.gd`). The commands are registered by `companion.gd`; the coverage rows are in
`docs/dev/assistant-coverage/room-system.md`. No command takes or returns a key (`companion_status` says only whether
one is set), and `companion_notes` lists files and note ids without their text: the stricter reading of the rules for
private data (a PC window's title, a terminal's contents), since a note can be personal. Talking to the companion
has no command: a command's text would pass the `<viewer_said>` gate, which exists so that only the viewer's own
voice can write a note or start a lookup.

Tests: `app/tests/test_companion_feature.gd` (the main scene, the fake provider through `test_factory`, a stand-in
recorder and speech to text, a junk "video" with the invented sitcom's subtitles next to it).
