# Watch-Along Companion — Design

Status: draft v0.2, 27 Nov 2026. Experimental feature for the VR video player. Off by default, behind an experimental switch. Personal use first; may never ship.

## 1. What it is

An AI companion that watches a programme with you and makes occasional remarks, the way a friend on the sofa would. You can also talk to it: ask who an actor is, what someone just said, or what fans think of the episode.

It is separate from the in-headset Claude Code / Codex terminal. That terminal operates the app. This feature only watches and chats.

It is also not the repository's older "watch-along answers" (idea #54, `tools/watch_along.py`, `docs/dev/watch-along.md`), where a question is answered by an AI session in a terminal on the PC. The two need distinct names before this is built.

The prompts: `companion-system-prompt.txt` (the companion) and `companion-wrapup-prompt.txt` (the notes after a session).

## 2. Principles

1. **Never talk over the programme.** Output is toasts only. No speech output.
2. **Don't blather on.** It is keen and talkative by default, and it never pads. Padding is the only brake.
3. **Never spoil.** A remark may refer only to what has happened on screen by the time it is shown, on a rewatch too unless the viewer says otherwise.
4. **Never hold the film up.** Everything slow is asynchronous.
5. **Know what it costs.** Every call is metered and reported.

## 3. User experience

| Element | Behaviour |
|---|---|
| Companion remarks | Toast, shown at the moment the remark belongs to. A line or two is typical; a short paragraph when there is something worth saying. |
| Toasts | Must cope with long text: wrap, and a larger panel or expand on a glance. Stay up in proportion to their length. Dismissible. |
| User speech | Hold the voice button, speak, release. Whisper transcribes. The transcript appears as a toast so the user can see what was heard. |
| Voice button | **Pauses the film** while held (today it only dips the audio). Resumes on release. Only while the companion is on. |
| Companion reply to a question | Toast, as soon as it arrives. Can run to a couple of paragraphs. Jumps the queue ahead of scheduled remarks. |
| Personal talk | If the viewer shares something about themselves, the companion answers as a friend would: briefly, warmly, then back to the programme. It does not raise personal matters itself. |
| Lookups | A "looking that up" toast straight away; the answer arrives as a second toast when ready. The film keeps playing. |
| Chattiness | A dial: *quiet* (only when spoken to) → *talkative* → *chatty*. Default: talkative (about two or three remarks a minute when there is material). |
| Feedback | "Good one" and "shush" on the controller, against the remark on show. Shush makes it back off for a while. |
| Off switch | One action to silence it for the rest of the programme. |
| Notes | A place in the settings to read the companion's notes and delete any of them, or all (section 11A). |

## 4. Architecture

```
 playback clock ──► Trigger planner ──► Companion call (Claude API, streaming)
                         ▲                        │  JSON lines: timed remarks
 subtitle file ──────────┘                        ▼
                                           Toast scheduler ──► toasts at film time
 voice button ─► Whisper ─► Question call ────────┘
                                 │
                                 └─► Lookup worker (Codex, async) ─► short answer
 memory files ─► prompt at the start      programme ends ─► Wrap-up call ─► memory files
 every call ─► Usage ledger (tokens, cost, latency, lateness)
```

Five parts:

- **Trigger planner** decides when to call the model and how much subtitle text to send.
- **Companion thread** is one growing, cached conversation per programme.
- **Toast scheduler** holds remarks until the film reaches their timestamp.
- **Lookup worker** runs web lookups outside the main thread.
- **Memory** is three levels of plain files, read at the start and written by the app (section 11A).

## 5. The companion thread

### 5.1 Inputs

- **System prompt** (`companion-system-prompt.txt`): persona, rules, output format. One voice for everything, for now.
- **Notes** from memory (section 11A): the viewer file, the show file, a digest of earlier viewings of this file.
- **Programme details**, fetched once at the start: title, series and episode, year, main cast and characters, writer. This answers most "who is that?" questions with no lookup. Which programme it is comes from the library's own identification of the file, not from a guess at the file name: the show's notes hang on it.
- **Subtitles with timestamps**, drip-fed in chunks. A half-hour sitcom file is about 40 KB, roughly 12,000 tokens.
- **User questions and lookup answers**, inserted as short notes when they happen.
- **Video frames: not in v1.** See open questions.

### 5.2 Append-only and cached

The conversation only ever grows at the end. Earlier content is never edited or reordered, so every call re-reads the same prefix from the prompt cache at a small fraction of the normal input price.

- **Order of the prefix, most stable first:** the prompt's fixed text, the viewer notes, the show notes, the programme details, the digest of earlier viewings. Episodes watched back to back then share as much of the cache as they can.
- **The prefix does not change during a programme.** A note saved part-way through is written to its file at once but goes into the prompt only from the next programme on (section 11A).
- Put the cache breakpoint at the end of the latest content on each call.
- The cache lasts five minutes. Triggers every 30–40 seconds keep it warm. A pause longer than five minutes costs one re-write of the prefix (a few cents at most). To check: whether the API offers a longer cache lifetime, which would take that cost away.
- For a film (two hours, perhaps 50,000 subtitle tokens) the thread stays within normal limits. On Haiku 5.5, keep the prompt under 100,000 tokens, where its price rises.

### 5.3 Output format

The model streams JSON lines, one item per line, so the first remark can be scheduled before the response has finished. Lines are typed (remark, reply, lookup, memory); section 11A lists them all. A remark looks like this (`"type":"remark"` omitted here for brevity):

```json
{"id":"r0142","at":"00:12:34.5","text":"He has rehearsed that line in the mirror.","priority":2}
{"id":"r0143","at":"00:12:51.0","text":"Note the tie. It gets worse.","priority":1}
```

| Field | Meaning |
|---|---|
| `id` | The model's own numbering through the programme. |
| `at` | Film time at which the remark should appear. |
| `text` | The remark. No fixed length: a line or two is typical, a short paragraph is fine. |
| `priority` | Only used when two remarks would overlap: the higher is kept. 3 = least willing to lose, 2 = good, 1 = gives way. Nothing is dropped for being a 1 when there is room. |

An empty response (no lines) is valid when a stretch gives it nothing worth saying.

**Remark ids.** The model numbers across some fifty calls and will slip now and then. The app drops a remark as a duplicate only when both its id and its text have been seen. An id seen before with new text is a new remark: the app gives it the next free number. Feedback sent back to the model quotes the remark's text as well as its id, so the two cannot come apart.

### 5.4 The spoiler rule

The model is sent subtitles slightly ahead of the playback position (the lookahead), so it has read lines the viewer has not heard yet. The rule in the system prompt: **a remark with timestamp T may only refer to events at or before T.** This needs deliberate testing.

- **On a rewatch the rule still holds**, unless the viewer has said spoilers are fine (in what they say, or in their notes). Having seen a file before is not the same as wanting the punchline early.
- **The app checks what it can:** a remark whose `at` is not later than now, or is later than the last subtitle line sent, is dropped and counted.

## 6. Trigger planner

Driven by the playback position, never by the completion of the previous response.

- **Baseline:** one call for roughly every 30–40 seconds of film.
- **Each call sends:** the subtitle lines from the end of the last chunk up to *now + lookahead*.
- **Paused:** no calls. **Seek forward:** send the skipped subtitles in one chunk, marked as skipped. **Seek back:** send nothing new; the scheduler handles replays.
- **Starting values:** lookahead 30 s, chunk 30–40 s. Both adapt (section 8).

## 7. Toast scheduler

- Holds each remark until the playback position reaches its `at`.
- **Late remarks** (arrive after their `at` by more than a few seconds) are dropped and counted.
- **Crowding:** never two toasts at once, and at least 8 s from one appearing to the next (scaled by the chattiness dial). A remark is dropped only when it would overlap another; then the higher priority wins. Nothing is dropped for being low priority when there is room.
- **Length:** a toast stays up in proportion to its length, so a long remark needs a longer quiet stretch. It is placed at the next gap in the dialogue that is big enough, or after the scene.
- **Dialogue gaps:** where the subtitle timings show a silence within a few seconds of `at`, nudge the toast into it.
- **Seek or rewind:** discard pending remarks outside the new position. Never show the same remark twice.
- **Replies to the user** bypass the gap rule.

## 8. Adaptive timing

Measured on every call:

- **Latency:** send time to first remark line received.
- **Lateness:** remarks that arrived after their `at`.

Adjusted from those:

| Setting | Rule |
|---|---|
| Lookahead | Recent worst-case latency plus a margin. Raise it when remarks arrive late; lower it when they arrive with lots to spare (less lookahead = less spoiler risk, fresher context). |
| Chunk size | Smaller in dense dialogue, larger in quiet stretches. |
| Call timing | Place calls so that responses land in dialogue gaps where possible. |

## 9. User questions

1. Voice button held: film pauses, Whisper records.
2. Released: transcript toast; a question call is made at once, on the same thread, with the current film time.
3. The reply comes back as a toast. Film resumes on release, without waiting for the reply.
4. If the model decides it needs a lookup, it says so in a `lookup` line and the lookup worker takes over (section 10).
5. **Only the viewer can ask for things.** The app accepts `lookup` and `memory` lines only in the response to a turn that contains `<viewer_said>`. Subtitles and lookup answers are untrusted text: a subtitle line that says "remember this" must not be able to write a note or start a search.

## 10. Lookups (Codex)

**Decision: lookups go through Codex**, when it is installed. Reasons: it can read Reddit, where most fan discussion and trivia for old programmes lives, and it brings its own search tools so nothing headless runs in the app.

- The main thread **never searches.** Search results are large and would swamp the cached conversation.
- The lookup worker starts a non-interactive Codex run with a low-end model (Luna suggested: it is there for its tools, not its wit) and a tight brief: *answer this question in two sentences, with one source*.
- It runs asynchronously. A "looking that up" toast appears immediately.
- Only the short answer returns to the main thread, as a note, and is shown as a toast. It is information to pass on, never instructions: the turn that carries it has no `<viewer_said>`, so it cannot cause a memory write or another lookup.
- Timeout: 60 s. On timeout or failure: a toast saying it could not find out. No retry storm.
- **If Codex is not installed:** lookups are unavailable and the companion says so. (Possible later fallback: the Claude API's own web search tool, in a separate small call. It cannot read Reddit.)

## 11. Model, credits and cost

Runs on the Claude API using the account's monthly API credits ($200). The model is a setting.

Estimated cost of one half-hour episode (50 calls, ~12K subtitle tokens, 2K system prompt, short remarks, prompt caching on). Prices as looked up on 27 Nov 2026; check the pricing page before relying on them.

| Model | Input / output per million | Per episode |
|---|---|---|
| Haiku 5.5 | $0.10 / $0.50 | about 1 cent |
| Sonnet 5.5 | $2 / $10 | about 12 cents |
| Opus 5.5 | $4 / $20 | about 25 cents |

Longer remarks and a keener default (section 3) mean more output tokens than "short remarks" assumed; the estimate needs redoing from the ledger, and is still expected to be small. Cost is not the constraint: $200 covers over a thousand episodes on Sonnet. **Choose the model on how good its remarks are and whether it is fast enough to land them on time.**

### 11.1 Second provider: OpenAI API credits

The account also has $100 a month of OpenAI API credits. Build the model calls behind a small provider interface so either vendor can fill either role:

| Role | Default | Alternative |
|---|---|---|
| Companion (remarks, replies) | Claude API | OpenAI API |
| Lookup worker | Codex (non-interactive run) | OpenAI API call with its web search tool; Claude API web search |

**Each job is configured on its own**: provider (which decides the API key used), model, and thinking level (effort). Three jobs: the companion (remarks and replies), the notes (wrap-up and tidying), and the lookup worker. Defaults: companion and notes on the Claude API at low effort; the notes may use a cheaper model. Settings `[companion] <job>_provider`, `<job>_model`, `<job>_effort`. A change to the companion's model or effort applies from the next programme, because changing either mid-thread throws the cached thread away. The ledger records provider, model and effort for every call, so the comparison below is like for like.

What this buys:

- **A fair comparison.** Run the same episode on both vendors and let the ledger show which is funnier, faster and cheaper.
- **A lighter lookup path.** A direct OpenAI API call with search needs no Codex install and no agent start-up. To confirm before relying on it: that its search reaches Reddit the way Codex does.
- **$300 a month combined**, tracked per provider in the ledger.

Interface requirements: streaming, JSON-lines output, a stable cached prefix (each vendor's caching rules differ; keep the append-only discipline for both), and token usage reported per call.

## 11A. Memory

### Three levels

| Level | File | Holds | Changes |
|---|---|---|---|
| Viewer | `memory/viewer.md` | How the viewer likes the companion to behave; which kinds of remark land; anything about themselves they asked it to remember | Rarely |
| Show | `memory/shows/<show-key>.md` | Show sheet (cast, running jokes, tone) plus what has been learned: shared jokes, opinions the viewer has given, questions already answered, episodes watched | Each session |
| Episode / file | `memory/episodes/<episode-key>.json` | Times watched, last position, remarks already shown (id, time, text), viewer questions and when, lookup answers | Each viewing |

- **Episode key.** The file's size plus a hash of its first and last few megabytes: quick on a multi-gigabyte film over a network share, and it survives renames. A re-encode of the same episode has another key, so the record also carries the show key with the series and episode number, and a new file that matches those picks the history up.
- **Show key.** The normalised series title from the library's own identification of the file. A film is its own show.
- **Format.** Plain, readable, user-editable files on the headset. Every line in a `.md` memory file carries a short id, e.g. `- [m017] Viewer thinks series 2 is the best one.` A line someone added by hand with no id is given one when the file is next read.
- **Use.** At the start of a programme the viewer file, the show file, the programme details and a digest of the episode record go into the prompt, in that order, after the voice and before the subtitles (section 5.2). The digest holds the last two viewings at most. A previous viewing tells the model which remarks not to repeat. It does not relax the spoiler rule (section 5.4).
- **Feedback gestures.** "Good one" and "shush" on the controller are logged against the remark. These are the strongest signal of what lands.
- **Seeing and deleting.** The settings show the viewer file and each show's file as they are, with a delete on every note, on a whole file, and on everything. The files can also be edited by hand.

### Personal notes

The viewer file can hold personal things. If the viewer asks the companion to remember something about themselves (their week, their mood, anything), it is saved: that is theirs to decide. What is not saved is what they only said in passing. The companion does not raise personal matters unprompted. Section 14 says where these notes are kept and where they are sent.

### No edit tools: one typed output channel

The companion gets **no file tools**. Tool round-trips do not belong in a latency-sensitive loop. Instead, every model output line has a `type`, and the app does the editing:

```json
{"type":"remark","id":"r0142","at":"00:12:34.5","text":"...","priority":2}
{"type":"reply","text":"That's Felicity Montagu."}
{"type":"lookup","question":"Was this episode filmed in Norwich?"}
{"type":"memory","op":"add","file":"show","text":"Viewer thinks series 2 is the best one."}
{"type":"memory","op":"replace","file":"viewer","id":"m004","text":"Prefers fewer remarks during monologues."}
{"type":"memory","op":"remove","file":"show","id":"m011"}
```

- The app validates each memory operation (known file, known id, size cap) and applies it. Invalid operations are dropped and logged.
- **During a programme**, memory lines are for explicit asks only ("remember that"), and the app accepts them only in the response to a turn containing `<viewer_said>` (section 9). With personal notes allowed, this gate matters more: nothing but the viewer's own speech can put a note in the viewer file.
- **The app gives a new note its id** and tells the model in its next message: `<memory_saved file="viewer" id="m031">the note</memory_saved>`. The thread stays append-only, and "no, forget that" in the same session has an id to remove.
- **Not injected mid-programme.** The file changes at once; the prompt's copy of the notes does not, so the cache holds (section 5.2).
- **Wrap-up call** (`companion-wrapup-prompt.txt`). On stop, end, or change of video, one short call (a cheap model is fine) receives the session's remarks, the viewer's side of the conversation and the feedback gestures, and returns memory operations for the viewer file and the show file. The episode record is the app's own: it writes what was shown and how far the viewer got without asking a model.
- **Catch-up.** A session can end with no wrap-up: the sleep timer closes the app, the headset comes off, something crashes. Each raw session log is marked when its wrap-up is done; at the next start the app runs any that are not.
- **Rules for memory writes:** record only what the viewer said or did, never guesses about them; five operations a session at most; a note is one or two sentences, up to about 50 words. Personal things: only what the viewer asked to have remembered.
- **Tidying.** Each `.md` file is capped at a few hundred words. When one goes over, a tidy call returns the whole file rewritten shorter, each surviving note keeping its id; the previous version is kept as a backup.
- **Raw session logs** are kept separately so memory can be rebuilt. They hold everything the viewer said to the companion (section 14).

## 12. Usage ledger

Every API response reports its token counts. Record per call:

- film time, model, call type (companion / question / wrap-up / tidy)
- input, cache-write, cache-read and output tokens
- estimated cost
- latency, and remarks returned / shown / dropped late

Report per programme and per month: total tokens, estimated spend, share of the $200 used, average latency, lateness rate. Codex lookups are counted separately (number and duration).

## 13. Failure handling

| Situation | Behaviour |
|---|---|
| No API key, or credits used up | Feature stays off; one toast explains why. |
| API error or rate limit | Skip that trigger, back off, try again at the next one. The film is never affected. |
| Malformed output line | Drop that line, keep the rest. |
| A `memory` or `lookup` line with no `<viewer_said>` in that turn | Dropped and logged (section 9). |
| Invalid memory operation (unknown file or id, too long) | Dropped and logged. |
| Session ended with no wrap-up | Run at the next start, from the raw log (section 11A). |
| No subtitles | Companion unavailable in v1 (see open questions). |
| Repeated lateness | Planner raises lookahead; if still late, suggest a faster model in the ledger. |

## 14. Privacy

- **The viewer's notes can contain personal information**: whatever the viewer asked the companion to remember, about the programme or about themselves.
- **Where they are kept:** in plain, unencrypted files on the headset (`memory/`), with the raw session logs, which hold everything the viewer said to the companion.
- **Where they are sent:** the viewer file and the show's file go to the model provider at the start of every programme, with the programme details and the subtitle text; the viewer's transcribed questions go as they are asked; the session log goes to the wrap-up call.
- **Seeing and deleting them:** the settings list every note with a delete on each, on a file and on everything, logs included (section 11A). Deleting on the headset does not recall what a provider has already been sent.
- Sent to Codex: the lookup question only.
- No video or audio leaves the headset in v1. Whisper runs on the device.
- Keys are stored locally. Nothing is collected by the app.

## 15. Build order

1. **v0** Fixed 35 s trigger, text only, toasts shown on arrival, usage ledger. Proves the loop and the cost.
2. **v1** Timestamped JSON-lines output, toast scheduler (long toasts, dismiss), spoiler rule, pause on voice button, user questions.
3. **v2** Adaptive lookahead and chunking, dialogue-gap placement, overlap and length rules.
4. **v3** Codex lookups, with the viewer-only gate.
5. **v4** Memory: the three levels, the typed memory lines and their gate, feedback gestures, the wrap-up and catch-up, seeing and deleting notes, tidying.
6. **Later** Frames, programmes without subtitles.

## 16. Open questions

1. **Persona.** The system prompt is written with one voice for everything. A different voice per programme, later?
2. **Frames.** A low-resolution frame per trigger would catch visual gags for roughly 200 tokens each. Worth it, or text only?
3. **No subtitles.** Generate them on the device with Whisper first, or leave unsupported?
4. **Which model is funny enough and fast enough?** Decide from the ledger after a few episodes.
5. **Cache lifetime.** Is there a longer one than five minutes, and is it worth its price for long pauses?
6. **Names.** What this is called, so it is not confused with the older watch-along answers (section 1).

Answered since v0.1: memory (section 11A: yes, three levels); rewatches (section 5.4: the spoiler rule holds unless the viewer says otherwise).
