# Companion memory

The companion's memory: what it keeps between programmes, how the files look, what is sent where, and how a user sees
and deletes it. The code is in `app/scripts/companion/`:

| Script | Does |
|---|---|
| `companion_memory.gd` | the store: the files, the memory operations, episode records, the prompt parts, listing and deleting |
| `companion_wrapup.gd` | the wrap-up after a programme, and the catch-up at the next start for sessions with no wrap-up |
| `companion_tidy.gd` | rewrites a notes file shorter when it grows over its cap |

The prompts are `app/companion/wrapup_prompt.txt` and `app/companion/tidy_prompt.txt`. Tests:
`app/tests/test_companion_memory.gd` and `app/tests/test_companion_memory_wrapup.gd`.

## Privacy

**The viewer's notes can contain personal information**: whatever the viewer asked the companion to remember, about the
programme or about themselves. They are kept in plain, unencrypted files on the headset, beside the raw session logs,
which hold everything the viewer said to the companion. The viewer file and the show's file are sent to the model
provider at the start of every programme, with the programme details and the subtitles. The session log is sent to the
wrap-up call, and a notes file that has grown too long is sent to the tidy call. Deleting a note on the headset does
not recall what a provider has already been sent.

## The files

Under `user://companion/`:

| File | Holds | Written by |
|---|---|---|
| `memory/viewer.md` | how the viewer likes the companion to behave, which remarks land, what they asked it to remember | the model's `memory` lines, the wrap-up, tidying, the user |
| `memory/shows/<show-key>.md` | a free-text sheet (a heading, cast, tone), then the notes about one show | the same |
| `memory/episodes/<episode-key>.json` | one file: times watched, last position, viewings | the app only |
| `memory/**/*.bak` | the previous version of a notes file, kept by tidying (three at most) | tidying |
| `memory/**/*.broken` | a file that could not be read, set aside | the store |
| `sessions/<id>.json` | the raw session log, one file a session | the companion's session |

Writes are atomic: a `.tmp` file, then a rename. Files are owner-only (600, folders 700) on the headset.

### Notes files

```
# The Pargeters

A builders' yard sitcom. Norman runs the yard; Mrs Venables is his landlady.
* Running joke: the cement mixer that never starts.

- [m001] Viewer thinks series 2 is the best one.
- [m004] Mrs Venables is played by Dora Pilling (looked up).
<!-- next id: m005 -->
```

- Every line that starts with `- ` is a note. Every other line (a heading, a blank line, the sheet's prose or `*`
  bullets) is kept as it is and goes to the model as it is.
- A note's id is `m` and a number, unique in its file. An id is never given again after its note is removed: the last
  line keeps the next free number. If that line is deleted by hand, numbering starts after the highest id in the file.
- A note added by hand with no id, or with an id that is already in the file, gets the next free id when the file is
  next read, and the file is written again. A byte-order mark and Windows line endings are accepted. A rewritten file
  has `\n` endings and no mark.
- A note is at most 400 characters (about fifty words), with no line breaks. A file has at most 50 notes. Tidying
  keeps files well under that.

### The model's memory operations

The model writes one line for each operation. The session lets these lines through only in a reply to something the
viewer said:

```json
{"type":"memory","op":"add","file":"show","text":"..."}
{"type":"memory","op":"replace","file":"viewer","id":"m004","text":"..."}
{"type":"memory","op":"remove","file":"show","id":"m011"}
```

`apply(op)` checks the operation, applies it and returns `{ok, error, file, id, text}`. The session builds its
`<memory_saved>` confirmation from that result. The store refuses an operation that is unknown, names an unknown file,
has no show to write to, names an id that is not in the file, or has text that is missing, empty or too long. It also
refuses an add to a full file. A refused operation changes nothing, and the store logs it.

### Keys

- **Show key**: the normalised series title, made with `show_key(title)` from the library's identification of the file.
  The key is lower case. A leading "the", "a" or "an" is dropped, and so is a trailing ", The". Apostrophes are
  dropped, `&` becomes "and", and every other run of punctuation, spaces and symbols becomes one `-`. Letters and
  digits in other scripts (accented Latin, Cyrillic, CJK and so on) are kept, lower-cased where the script has case.
  Emoji are separators. A key is at most 80 characters. A title with nothing left gets `show-` and a hash. Windows
  device names (`con` and so on) get `-show` added. Articles in other languages are not dropped.
- **Episode key**: `episode_key(path)` reads the file's size and a SHA-256 of its first and last 4 MB and gives
  `e<size in hex>-<hash>`. The same file under another name has the same key, and one changed byte at either end gives
  another key. A change only in the middle of a large file is not seen. The function blocks: it reads 8 MB whatever
  the size of the file. In the test, a 4 GB sparse file takes about 25 ms in WSL. On the headset's storage, or over a
  share, the time is that of reading 8 MB, so call it off the main thread. A path that cannot be read here (`smb://`,
  a URL, a missing file) gets a **weak** key from the path alone: `w<hash>`, `is_weak_key()`. A weak key changes when
  the file is renamed.

### Episode records

```json
{"key": "e…", "weak": false, "show_key": "pargeters", "show_title": "The Pargeters", "series": 1, "episode": 3,
 "times_watched": 2, "last_position": 1273.5, "updated": 1795210200.0,
 "viewings": [{"session": "…", "date": "2026-11-20", "position": 1273.5,
   "remarks": [{"id": "r0001", "at": 62.0, "text": "…"}],
   "questions": [{"at": 180.0, "text": "…"}],
   "lookups": [{"at": 215.0, "question": "…", "answer": "…"}]}]}
```

`record_viewing(log)` writes a viewing from a session log. It writes only the remarks that were shown. A session that
is already in the record is not counted again. A record keeps the last 20 viewings. A first record for a new key takes
the history of another record with the same show key, series and episode number (`find_episode`). This happens when
the file is a re-encode of an episode already watched. An episode whose number is not known, and a film, are never
matched this way.

## What goes into the prompt

`prompt_parts(show_key, episode_key, series, episode)` fills the system prompt's placeholders:

- `{{viewer_memory}}` and `{{show_memory}}`: the files as they are, notes with their ids, without the `next id` line.
- `{{episode_digest}}`: how many times the file was watched, and for each of the last two viewings, how far the viewer
  got and every remark shown, so that none is repeated.

An empty part is a short line such as "(No notes about this show yet.)", never an empty string. The parts are read
once at the start of a programme. A note saved during the programme goes into the prompt only from the next programme.

## The wrap-up and the catch-up

When a programme stops or ends, or the video changes, `companion_wrapup.gd` `run(log, complete, done)` does these
steps:

1. Makes the user text: the programme details, the viewer and show notes, the earlier viewings, and the session log
   as one line for each event. Everything from the log is data inside tags, with `<` and `>` escaped and line breaks
   removed, so a remark or a lookup answer cannot pose as part of the prompt.
2. Writes the viewing into the episode record. No model is needed for this.
3. Calls the model through `complete` (the provider is the core's), with `wrapup_prompt.txt` as the system text.
4. Reads only the `{"type":"memory"}` lines that come back and applies at most five operations through the store. It
   drops the other lines, and the store refuses operations with unknown files or ids.
5. Marks the log `wrapped_up: true` in its file. If the call fails, the log stays unmarked.

The fields that the wrap-up reads from a session log are listed at the top of `companion_wrapup.gd`.

At the next start, `catch_up(complete, done, skip_id)` wraps up every unmarked log, oldest first, one at a time.
`skip_id` is the session that is running. A log older than 30 days is recorded in its episode record and marked, with
no model call. The catch-up stops at the first failed call, and the other logs wait for the next start. A session log
that is not valid JSON is set aside.

## Tidying

Each notes file has a cap of 300 words (`companion_tidy.gd` `CAP_WORDS`). When `over_cap(kind, key)` is true,
`run(kind, key, complete, done)` sends the whole file with `tidy_prompt.txt` and asks for about 200 words. The rewrite
is written only when all these are true:

- each note in it has an id that the file already had;
- no id is new or repeated;
- no note is without an id or too long;
- some notes remain;
- it is shorter than the file;
- the file did not change while the call ran.

The previous version is kept beside the file as `<name>.md.<YYYYMMDD-HHMMSS>.bak`, three at most. The next free id
carries over, so an id that the rewrite dropped is not given again. A refused rewrite changes nothing.

## Seeing and deleting

For the settings page:

- `list_files()` returns `[{kind, key, title, notes: [{id, text}]}]`. It lists the viewer file, each show file
  (titled from its heading), each episode record (with `viewings`), and each file that was set aside (`kind:
  "broken"`).
- `delete_note(kind, key, id)` removes one note.
- `delete_file(kind, key)` removes one file and its backups.
- `delete_everything()` removes all the memory and every session log, including backups and files that were set
  aside. It does not remove the usage ledger (token counts and cost, no viewer text), which belongs to the ledger's
  code and is cleared separately.

The files can also be edited by hand. The store reads them again for each operation, so a hand edit is never
overwritten by an older copy.

A file that is not valid UTF-8, has NUL bytes (a half-written file), or (for a record or a log) is not JSON, is renamed
`<name>.broken`. The store reports it in `problems` and with `file_set_aside`, and works as if the file were not
there. The rest of the memory is not affected.
