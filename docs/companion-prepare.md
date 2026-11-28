# Companion: the preparation pass

Before a programme starts, the companion can have its subtitles turned into a proper script by a model that listens
to the programme's audio: who says each line, what was really said (subtitles shorten and paraphrase), a line two
people share split in two, and what is heard besides speech (laughter and how big, applause, gasps, people talking
over each other, music starting, ending or a sting, sound effects, on-screen captions). The companion then reads
names instead of colour guesses, keeps clear of big laughs and treats music as a scene or episode boundary. It is off
by default (`[companion] prepare`).

This page is for developers. The companion itself is `docs/companion.md`.

Code, all in `app/scripts/companion/`: `companion_prepare.gd` (the vendor-independent pass: lumps, questions, checks,
retries, merging, threading), `companion_prepare_gemini.gd` (Google's Files API and Interactions API),
`companion_prepare_check.gd` (the checks of an answer, salvaging a cut answer, reconciling speakers),
`companion_audio_extract.gd` (the audio out of the file), `companion_script_store.gd` (the cache). The prompt is
`app/companion/prepare_prompt.txt`. Tests: `app/tests/test_companion_prepare.gd` (everything without the player) and
`test_companion_prepare_gate.gd` (the gate in the main scene).

## What is fixed by design

- **Timed lines.** The numbered cues with their start and end times (and the colour labels as a hint) are what is
  sent. A file with no subtitles is not prepared: the companion says it needs subtitles, as without the pass.
- **The model never gives a time.** It answers by line number only; every time the companion uses is the
  subtitles'. Events are placed relative to a line ("after" or "with" line n), never at a clock time.
- **Corrected words are wanted.** The original subtitle text is kept beside each corrected line in the store, so a bad
  correction can be seen and undone.
- **Honest when unsure.** An unnamed person gets a description ("woman at the reception desk"), never an invented
  name; unknown music is described, not titled. Sung words go to a speaker described as "song" (or the singer, when a
  character plainly sings in the scene); a narrator or voice-over is its own speaker, "narrator".
- **Lines that are not speech** (`[LAUGHTER]`, a line of music notes, `(door slams)`, on-screen text) come back with
  no parts and the thing as an event on that line (type `caption` for on-screen text). In the companion's prompt such
  a line shows as its event line only.
- **Speech the subtitles missed** is added as an extra part on the nearest line, before or after its own words in
  spoken order, with its own speaker, marked `added: true` in the store. Never a new line number.
- **Checked in code** (`companion_prepare_check.gd`): every line number asked for comes back exactly once; every
  part's speaker is a known one or one this answer lists; no part has empty words; a line with no parts has an
  event; a line is not made only of added words (unless it is a non-speech line with an event); numbers not asked for
  are ignored. The lines that fail are asked for once more, alone; what fails again stays the original, unlabelled
  line.
- **Blocks** (recitation, safety and the other generation-blocked codes) are reported as their own result. The lump
  that is blocked keeps its original lines; the others keep theirs; it is never retried.

## Lumps

The audio is cut into lumps of at most about half an hour (`LUMP_SECONDS = 1800`). A programme under 35 minutes
(`ONE_LUMP_UNDER = 2100`) is one lump. Each cut is in a silence between two cues, never inside one: the best gap in
[mark - 5 min, mark + 2 min] around each half-hour mark, a gap of a second or more (`GOOD_GAP`) nearest the mark,
with a long gap (often a scene change) a little preferred; with only short gaps, the longest; with none in the window,
the first boundary after it. Each lump's audio is padded by a second either side. Each lump is its own audio file,
upload and calls, with only its own lines; times in the question are from the start of that lump's audio.

Within a lump, lines go `LINES_PER_CALL = 200` at a time (one answer's output limit), against the same upload. A
programme of 500 cues in half an hour needs three calls at most; at about 35 output tokens a line the answers stay far
below the documented 65,536-token output limit even with thinking.

**Speakers across lumps.** A call hears only its own lump, so voices cannot carry the identity over. Each call is
given the speakers so far (`<known_speakers>`): id, name or description, note, and up to three of their earlier
(corrected) lines as examples; it is told to reuse those ids for the same people and to add a new speaker only when
sure. The answer's `speakers` lists only new ones. After the last lump the speakers are reconciled in code: the same
name (case, spaces and punctuation aside) is one person, and a one-word name that starts exactly one longer name
("Gerald", "Gerald Pike") is that person. A description alone never merges anyone. Where one lump passes to the next,
the companion's prompt gets one line, `(new section of the listening pass: a speaker's name may not match the one
used before)`, and the system prompt tells it what that means.

**A cut answer** (status `incomplete`: the output limit) is salvaged: every complete line object in it is kept, and the
lines after the last complete one are asked for again (up to `MAX_CONTINUATIONS` empty continuations in a row). Each
line carries its own events, so a cut answer keeps the events of the lines it kept.

**Cached as they finish.** Each lump is stored as it finishes (`lump_results` in the store's file while the script is
incomplete), so an interrupted preparation resumes from the next lump with the same cuts. Fatal errors (key refused,
no credit, network, busy, a bad request, the audio) end the pass; the film runs on the plain subtitles and the cached
lumps wait for the next time.

## Audio

`companion_audio_extract.gd`, way 1: the system's ffmpeg (`/usr/bin/ffmpeg` on the headset's image), one process per
lump, off the main thread (the pass's worker), through `OS.execute_with_pipe` so that it can be stopped (`OS.kill`)
and its `-progress pipe:1` read for the progress:

    ffmpeg -nostdin -v error -y -ss <from> -t <length> -i <file> -map 0:a:<track> -vn -ac 1 -ar 16000 -c:a flac
           -progress pipe:1 -nostats <user://companion/tmp/prepare-<id>-<lump>.flac>

The track is the one the viewer is listening to, as its position among the file's audio tracks. Google's audio guide
says audio is taken down to 16 kbps and one channel whatever is sent, and counted at 32 tokens a second, so mono
16 kHz is all that is worth sending; FLAC is lossless, accepted (`audio/flac`) and about 12 to 15 MB a half hour where
16-bit WAV would be 58 MB. The file is deleted once uploaded (or the upload failed); `companion.gd` clears
`user://companion/tmp/` the first time the feature is on in a run. Checked with the WSL build: a generated two-track
clip, track 2, three seconds from 1 s: mono 16 kHz FLAC of 3.0 s, in about 0.1 s.

Way 2, the engine's own decoder, is not built. A file on a share that the engine opens itself (`smb://`) has no path
ffmpeg can read, so it is refused with `share` and the film runs on the plain subtitles. What way 2 would need from
the engine: a second `MediaSource` opened on the same path (with the share's credentials, as
`hw_video_source.gd open_media_blocking` does), its audio track selected and downmixed, and a way to read decoded
frames faster than real time and from a given position without a playback clock. Today `read_audio_frames(count)`
drains the playback ring that `get_audio_stream()` feeds (`playback_controller.gd`'s `audio_external` note), so it
runs at the pace of playback; that is the part that would have to change (a seek plus a pull-mode decode, e.g.
`decode_audio(from_s, seconds) -> PackedVector2Array` or a WAV writer in the engine). Not tested.

**Cost in bytes and time.** A two-hour film: four lumps, about 50 to 60 MB of FLAC in all, uploaded in 8 MB pieces;
at 20 Mbit/s about 25 s of upload. The extraction is seconds per lump on a desktop; on the headset it is not measured.
The model calls are not measured either (no key was available to this work): each listens to up to half an hour.

## Google's API (checked 2026-11-28)

The header of `companion_prepare_gemini.gd` lists every wire detail with the pages it was checked against. In short:

- Models: `gemini-4-neon` (the default), `gemini-4-hydrogen`, `gemini-4-carbon`, `gemini-4-argon`; all take audio,
  structured output and thinking; 1,048,576 tokens of context, 65,536 output tokens by default.
- `POST https://generativelanguage.googleapis.com/v1beta/interactions`, headers `x-goog-api-key`,
  `Content-Type: application/json`, `Api-Revision: 2026-05-20`; body `model`, `system_instruction` (the prompt),
  `input` (the audio by `uri` and `mime_type`, then the question as text), `response_format` (`type: text`,
  `mime_type: application/json`, `schema`), `generation_config` (`thinking_level`, `max_output_tokens`), `store:
  false`. Not streamed.
- Thinking levels: Neon and Hydrogen low, medium, high (default), xhigh; Carbon and Argon low, medium (default), high.
- Files API: resumable upload (start, then the bytes with `upload, finalize`), the answer's `file.uri`; while
  `PROCESSING`, a GET until `ACTIVE`; a DELETE afterwards. Files are kept 48 hours at most, 2 GB a file, 20 GB a
  project.
- Errors: `{"error": {"code", "message"}}` with snake_case codes; the generation-blocked codes (`safety`,
  `recitation`, ...) are a block; status `failed` carries the same in `errors[]`; status `incomplete` is a cut answer.
- Prices (Standard, per million tokens): Neon 3.00 input, 15.00 output (thinking included), 0.15 cached; Hydrogen
  1.50 / 7.50 / 0.075; Carbon and Argon 4.00 / 20.00 / 0.20 from 2026-12-01 (2.00 / 10.00 / 0.10 until then). Audio
  input at the same price as text (the page lists one input price). Implicit caching only.

**A half-hour episode on Neon, estimated:** 57,600 audio tokens plus about 15,000 of prompt and lines (about $0.22),
and about 20,000 output tokens plus thinking (at high, perhaps as much again: about $0.60): roughly $0.80. A two-hour
film about four times that. These are estimates from the documented rates, not measurements.

Not verified on Google's pages: sending the upload in several pieces (the documented example sends one finalize;
`CHUNK_BYTES = 0` gives that); whether `total_input_tokens` includes the cached tokens; whether `max_output_tokens`
counts thinking; how a block shows on a non-background call beyond the documented 400 with the error code; the raw
REST shape of a structured-output answer (taken as the model's text in `steps[].content[]`).

## The store

`companion_script_store.gd`: one JSON file per episode key (`companion_memory.gd episode_key()`) under
`user://companion/scripts/`, written atomically, owner-only. It holds the speakers, the lines (number, start, end,
original text, parts with `added` where so, `labelled`, the lump), the events, the lumps with their status (prepared,
blocked, fallback) and block code, the provider, model, effort and date, and a format version. A re-encode of the same
episode (another key) finds it through the episode record's fallback (same show key, series and episode number),
used only when its lines match the new file's cues (the same count, 90 % of the texts the same), and it is then saved
under the new key too. The scripts are listed and deleted with the notes (`companion_memory.gd list_files()` kind
`script`, `delete_file`, `delete_everything()`), never with their text over a command.

## Beside the video

The store lives in the app's user data, so a reinstall, a reset of the app's data or "Delete everything" loses it,
and the listening pass costs money and minutes. So a complete script is also written next to a local video
(`[companion] script_sidecars`, default true; System, Companion, **Save the script beside the video**, shown with the
preparation on):

- **The file.** `<video name without extension>.companion.json` in the video's folder: the store's JSON (format
  version, episode key, the script and the episode's show key, series and number) without the video's path. Written
  atomically (a `.tmp` beside it, renamed); a folder that cannot be written to is skipped without a word. It is written
  when a pass completes, and also when a cached script is used and nothing is beside the video yet (scripts made before
  this existed); a file already there, ours or not, is never overwritten.
- **Found first.** Before preparing, after the store (this key, then a re-encode's), the worker reads the sidecar: used
  when its format is known, it is complete and it fits this file (the same episode key with a line for each cue, or,
  for a re-encode, the store's own subtitle check: the same count and 90 % of the texts equal). It is then copied into
  the store under this file's key. One that does not parse, is not ours, is incomplete or does not fit is ignored and
  left alone. Reading happens whatever the setting (it costs nothing and saves a pass); the setting stops writing.
- **Shares.** A file on a share (`smb://`) has no write path: nothing is written or read there, and the store's copy
  serves.
- **Deleting.** The store's copy records the video's path (`source`; it never leaves the headset), so deleting a script
  (Notes' Delete file, `companion_script_delete`, `companion_notes_file_delete` kind script) and Delete everything
  remove the sidecar too, when it is ours with the same episode key. The Notes view's row says "A copy is saved
  beside the video. Delete file removes both." A sidecar whose store copy is gone (after a reinstall) is not known to
  Delete everything until the programme is played again and the sidecar is copied back into the store.
- **The library.** It lists only video files (`library_index.gd _videos`, the file browser's `is_media_file`), and the
  subtitle finders take only `.srt`, `.vtt`, `.ass`, `.ssa`: no exclusion was needed. `test_companion_sidecar.gd`
  checks the library's views, its playlist, the browser's filter and `director.gd sidecar_files()`.
- **Commands.** `companion_scripts` gives `sidecar: true|false` per script, never a path.

Tests: `app/tests/test_companion_sidecar.gd`.

## In the player

`companion.gd`, a fourth job `prepare` (`companion_jobs.gd`; Google only, its own model and thinking level, default
"high"), settings `[companion] prepare` (false), `prepare_provider` ("google"), `prepare_model`, `prepare_effort`,
`ask_before_start` (true), `credit_google`. The key store and the PC companion app's API keys group offer "Google
Gemini".

With the companion and `prepare` on, when a file opens:

```
 file_opened ─► the film held (paused where it opened: its start or its resume position)
            ─► subtitles read ─► worker: details, episode key, the store (this key, else a re-encode's), else the
                 script beside the video (below, "Beside the video")
            ─► cached and complete: ready at once (and written beside the video when nothing is there yet)
            ─► else the preparer (resuming cached lumps): extracting ─► uploading ─► listening ─► checking
                 progress on the panel's line (or toasts), "Getting ready: listening to the programme (part 2 of
                 3), 40 %"; each lump cached; each call in the ledger (call type "prepare"); complete: also
                 written beside the video
            ─► ready: "Ready: press Start, or play." ─► Start (the panel's button, companion_start, or play)
                 ask_before_start off: it starts by itself
```

**Skip** (the panel's button, `companion_start {action: skip}`, or the play button while getting ready) starts the
film at once on the plain subtitles; the preparation is cancelled and not run in the background. **Any failure** (no
key, network, no credit, a whole-programme block, the audio) says so in a line, and the companion runs on the plain
subtitles; with `ask_before_start` on, Start is offered as for a success, else the film starts. Switching `prepare` or
the companion off while it gets ready starts the film. Opening another file cancels it. With the companion off, or
`prepare` off, nothing of this runs: no hold, no extraction, no upload, no call, no file.

The session's subtitles get the script (`companion_subtitles.gd apply_script()`): `chunk()` gives `[HH:MM:SS.s] NAME:
text` (a split line's parts with `/` between), events on their own lines after the line they follow (at the line's
end, or its start for one heard with it), the lump note; a big laugh or applause holds the first `LAUGH_HOLD` (4 s) of
the silence after its line out of `gaps()`, so no remark is put on top of it. Everything else (cue times, the planner,
the scheduler) is as before; an unprepared file's output is byte-identical. The whole-programme mode uses the same
`chunk()`. The session log has `prepared_script: true|false`.

**Privacy.** With the preparation on, the programme's audio and its subtitles are sent to the chosen provider (Google
by default) before it plays. Google's Files API page says uploaded files are deleted automatically after 48 hours; the
app deletes each upload as soon as its lump's calls are done, and sends `store: false` with each call. The settings'
privacy lines say so.

**Commands.** `companion_status` (prepare, ask_before_start, gate, prepared_script, script_sidecars, the prepare job
and its lists), `companion_settings` (prepare, ask_before_start, script_sidecars, prepare_provider, prepare_model,
prepare_effort, credit_google), `companion_start` {start, skip}, `companion_scripts` (key, title, counts, model,
date, sidecar: never the text or a path, as the notes),
`companion_script_delete` {script} (its episode key), `companion_notes_file_delete` {kind: script}. Rows in
`docs/dev/assistant-coverage/room-system.md`.
