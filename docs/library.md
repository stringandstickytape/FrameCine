# The Library

The **Library** in Source shows the folder `~/Videos/Library` as posters, seasons and episodes.
You can fill it in VR, copy files there yourself or ask an assistant (`app/assistant/library.md`).
The player reads the folders you select. It does not search the network for films or fetch metadata from the web.

![The Library's first page](shots/library/library-home.png)

![A show's page](shots/library/library-show.png)

![A season's episodes](shots/library/library-season.png)

These are the real panel at its own 740 x 600 pixels, drawn from the generated library in
`app/tests/library_fixture.gd`.

## Layout

The one Kodi and Jellyfin expect, relative to `~/Videos/Library`:

```
TV Shows/<Show> (<Year>)/tvshow.nfo
TV Shows/<Show> (<Year>)/poster.jpg
TV Shows/<Show> (<Year>)/fanart.jpg
TV Shows/<Show> (<Year>)/Season 01/<Show> - S01E01 - <Title>.<ext>
TV Shows/<Show> (<Year>)/Season 01/<Show> - S01E01 - <Title>.nfo
TV Shows/<Show> (<Year>)/Season 01/<Show> - S01E01 - <Title>-thumb.jpg
Movies/<Title> (<Year>)/<Title> (<Year>).<ext>
Movies/<Title> (<Year>)/<Title> (<Year>).nfo
Movies/<Title> (<Year>)/poster.jpg
Movies/<Title> (<Year>)/fanart.jpg
Music Videos/<Artist>/<Track>/<any name>.<ext>                  a track: one file, or several versions
Music Videos/<Artist>/<Album> (<Year>)/01 - <Title>.<ext>       an album: a file a track
Music Videos/<Artist>/<Artist> - <Track>.<ext>                  a track with no folder of its own
Music Videos/<Artist>/folder.jpg (or poster.jpg), fanart.jpg, artist.nfo     optional
```

The place is always listed in Files, and opening it makes the folders. A folder with no NFO shows as a plain folder and
lists like any other.

## What shows

| Folder | View |
|---|---|
| `Library` | Shows and films as a grid of posters, then plain folders |
| `TV Shows`, `Movies` | That half of the grid |
| A show | Its fanart, poster, year, genres and plot; a row per season, with how much was watched |
| A season | A row per episode: thumbnail, S01E01, title, short plot, watched or how far |
| A film | Its fanart, poster, year, length, genres and plot; Play |
| `Music Videos` | The artists as a grid (also a section of the first page) |
| An artist | Its picture, genres and words; a row per album ("3 videos") and per track that has versions ("2 versions"), then a row per track of one file |
| An album | A row per track, by its number |
| A track | A row per version, named by what it adds to the track's name ("Live at the Pier") |

### Television viewing

Open a show or season and choose **Continue** for its first unfinished file. The estimate
uses saved durations or NFO runtimes, subtracts saved progress and lists how many runtimes
are unknown. Choosing an episode yourself starts the queue there. Home's episode shortcuts
and Library playback skip later finished files and can cross into the next season. **Play on**
still controls automatic advance. The series starts in order with repeat off. Opening a new
playlist restores your prior shuffle and repeat choices unless you changed them.

**Series options** remembers these preferences across shows.

- **Hide spoilers** hides unwatched episode pictures and plots. Titles stay visible.
- **Include specials** includes season zero. Otherwise, selecting a special directly plays
  only specials. Specials come last unless placed in a season by the display order.
- **NFO display order** uses `displayseason` and `displayepisode` for ordering where supplied.
  The original episode numbers and physical folders stay visible.

Choose **Play 2 then sleep**, for example, to start at Continue and stop after two files.
A double episode in one file counts once. The action follows the Room sleep timer setting.
If it closes the app or powers off the headset, the button says so.

### Manage films and episodes

In **Source**, browse a local folder or a saved SMB share. Choose **Manage**, select a video
and choose **Add to Library**. Pick **Film** or **Episode**. Select any field to edit it with
the tablet keyboard. For episodes, check the show name and the season and episode numbers.
For films, a year is optional. Review the destination and choose **Add to Library** to copy.
The original file stays where it is.

**Include artwork and subtitles** checks the selected folder for matching captions such as
`Film.en.forced.srt`, film posters, fanart and episode thumbnails. Turn it off to skip the extra
folder listing. The player creates NFO files from the details on the form. It keeps existing
show information and artwork. Video and sidecar files are staged before the video appears.

For corrections, open the Library and choose **Manage**. Select a film's Play row or an episode,
then **Edit Library details**. Edit the display title, plot, year or episode numbers. The
player saves these values in `<video>.framecine.json` beside the video and keeps the NFO intact.
Changing episode numbers changes the label and episode order within the current folder.
The file stays under the same season folder.

To rename a video, stop playback of that file and change **Filename without extension**.
Matching captions, thumbnails and the per-video NFO follow it, along with history, scene
bookmarks and playback settings. A conflicting name blocks the rename.

### Offline downloads

For a saved SMB share, **Add to Library** shows the video's estimated size when the
folder listing provides it. Allow extra room for artwork, captions and metadata. The
worker checks the actual length and reserves 2 GiB. One copy runs at a time.

Open **Source → Library → Offline downloads** for progress, free space and any error.
After disconnection or shutdown, reconnect the share and choose **Resume download**.
The player reads the saved portion from the share again to verify it before appending
to the local file. This uses network bandwidth even when little disk space remains
to be filled. If that check fails, use **Discard partial** and start again.
**Cancel copy** also discards the unfinished video. A local import or an assistant
copy is a one-time operation without a resume entry.

The local journal in `user://offline_downloads.cfg` stores source and destination paths,
import details and a checksum. Opening the list does not connect to the share.
**Remove watched copy** requires confirmation. The player verifies the checksum and
checks watch and playback status again before deleting the downloaded video.
The original on the share, metadata, artwork, captions and viewing history remain.
Moving or renaming a download outside its recorded path disables removal from this list.

### Temporary viewing

In **System → Privacy**, choose **Private session** before opening a film or **Guest session**
before handing over the headset. The session name appears on the tablet. Exit and start
normally to return to your profile. You can also launch with `-- --private` or `-- --guest`.

Both modes turn off resume, viewing history and the companion. New scene bookmarks and
settings changes stay in memory until exit. Guest also stops playback, closes PC panes
and hides previous queues, the last URL, recent rooms and the last folder. Starting a
session keeps any existing history on disk, including activity from before the switch.

These modes share the same OS account. Files, saved places, paired services and library
content remain accessible. Explicit file operations, screenshots, downloads, thumbnail
caches, browser activity and external services can leave records. The player omits media
titles and URLs from routine playback messages. Decoder errors and system logs can still
contain file paths.

### Watch status

In **Source**, choose **Manage**, then select a film or episode on Home, in the Library or in a
folder. This selects the title without opening it. **Cancel** returns to normal browsing.

- **Mark watched** clears the saved position and counts the title as completed.
- **Mark unwatched** removes the completion. A partially watched replay keeps its place.
- **Remove from Continue watching** hides the suggestion and clears its Last episode shortcut.
  Opening the title again still resumes it. Saving fresh progress on that new visit brings it back.

A manual mark takes priority over automatic saves until you reopen the title or start over.
The player stores completed titles in `user://watched.cfg` and keeps up to 500 positions in
`user://resume.cfg`. It migrates existing completions on startup. Marks that older versions
already evicted cannot be recovered. NFO play counts and watched flags are ignored.

A season or show displays the number of completed episodes. A replay can show its own progress
bar while the season still counts the original completion.

### Recognise a moved file

1. Before moving or renaming a local file, go to **Source → Manage**, select the file,
   then choose **Check for moves → Remember file**.
2. After the move, select the new file the same way and choose **Check for moves** again.
3. Check the original filename and folder. Stop playback of either file before choosing
   **Restore history**. The player checks the match again before applying it.

The player restores progress, completions, file-specific playback preferences, picture geometry,
subtitle timing, skip markers and scene bookmarks. Folder and series rules follow the new location.
The original bookmark snapshot stays available for recovery. Existing history, settings or different
bookmarks at the destination block the restore. So do multiple remembered matches or an original
that still exists. **Forget fingerprint** removes the selected file's index entry and keeps its history.

Each check reads only the selected file and checks whether a matching old path still exists.
There is no directory scan. URLs and network share paths are excluded. A network drive mounted
as a local folder can still perform I/O when selected. The index in `settings.cfg` stores the
path, byte count and a SHA-256 digest of up to five 64 KiB samples. Files up to 320 KiB are hashed
in full. Two larger files can differ outside the sampled regions, so confirm the title carefully.

Opening an episode or film from the Library, by any route, shows the NFO's title on the overlay and in `/state`:
"Show S01E02: Title", "Title (2019)". `/state` also has `library`, with what the NFO says. Without an NFO the name of the
file gives the numbers and title. Direct opens outside the series controls use the folder's order. Posters and thumbnails sit
beside the videos, so the playlist of a Library file takes videos only.

## Music videos

Music videos need no NFO (since 2026-11-30; the user: "music video -> artist -> track name -> files (more than one
version, possibly) and mv -> artist -> album -> files"). Every folder of `Music Videos` with a video somewhere in it is
an artist. Of an artist's folders, `library_index.gd _is_album()` says which is an album and which one track's
versions: an `album.nfo` makes an album; so do different track numbers on the files (`01 - Title`, `03. Title`,
`1-03 Title`, also after `Artist - ` and `Album - `); otherwise several files that all carry the folder's name are
versions of that track, and files that do not are an album without numbers. One file in a folder is a track.

The overlay and `/state` say "Artist: Track" and, for one of several versions, "Artist: Track (Live at the Pier)".
Next and previous: an album plays in its order; from any other track the artist's tracks follow by title, each by
one version (the one playing, or its first). The same watch history applies. Read from NFOs when they are
there: `artist.nfo` (`name`, `genre`, `biography`), `album.nfo` (`title`, `year`), a file's own (`title`, `track`,
`runtime`, `plot`).

## NFO files

`scripts/library/library_nfo.gd` reads Kodi's XML with the engine's `XMLParser`. The fields are those of Kodi's own
parser (`xbmc/video/VideoInfoTag.cpp`, master): the Kodi wiki refused every request when this was written, so the
fields were not checked against it. Read: `title`, `showtitle`, `originaltitle`, `sorttitle`, `plot`, `outline`,
`tagline`, `premiered`, `aired`, `year`, `runtime` (minutes), `season`, `episode`, `displayseason`, `displayepisode`,
`mpaa`, `genre`, `studio`, `namedseason`. Year as in Kodi: `premiered` first, then `year`.

Everything is optional. A broken file gives what was read before it broke. Several `episodedetails` in one file are one
file with several episodes. A URL line after the XML is ignored. Nothing in a file is followed or run: `thumb` and `fanart`
URLs are not read, nested elements are skipped, entities are not expanded, and files over 1 MiB are not read.

## Keeping it light

- A view is read on a worker thread, like any folder listing. Drawing it on the main thread took 2 to 3 ms for the poster
  wall (lavapipe, on a PC), and the worst frame while it opened matched the worst frame with nothing happening.
- Pictures (`scripts/library/library_images.gd`) are decoded on one low-priority worker, cropped and scaled to the size they
  are shown at, and kept as small JPEGs in `user://library_cache/`. They reach the GPU one per frame, and 120 stay in
  memory. A picture over 32 MiB is not decoded. Marks update in place from the resume data, with no file read.

## Filling it

`copy_to_library {from, to}` (control level) copies a file from a saved SMB host into the Library, on a worker, with
`download`-style events (`library_copy`), a card with Cancel, a `.part` file, and 2 GB of the disk kept free. There is no
SMB mount on the headset and no smbclient, and an agent must never see the login, so the app reads the file with the login
it holds. `to` must be a plain path under `TV Shows/`, `Movies/` or `Music Videos/`, and a video, an NFO, a picture or subtitles.

`fetch` takes `to` as well, for what an assistant serves from its own machine. `list_dir` with `all=true` lists every
file of a folder, so an NFO or picture already on a share can be found and copied.

Copying needs the engine's `MediaBrowser.open_read`, `read_next` and `close_read` (fork branch `frame/library-copy`,
`docs/BUILD.md`). An older engine has only `read_file`, so files up to 64 MiB copy and a bigger one fails saying why.

An agent on the headset gets the short version in `CLAUDE.md` and `AGENTS.md`: what "import" and "info files" mean, where
things go, and that shares go only through the player. It loads in every session, so the details are in the guide. The app
owns a marked block in those files and rewrites it when its text changes; anything outside it stays. A file written before
there was a block loses the app's own lines, and any line the user added or changed stays.

## Tests

```
godot --headless --xr-mode off --path app --script res://tests/test_library.gd
ROOM_SNAPSHOT_OUT=dir godot --display-driver x11 --rendering-driver vulkan --xr-mode off --path app --script res://tests/test_library_view.gd
```

`test_library.gd` (131 checks): NFOs (entities, CDATA, nested elements, several episodes, a cut file, rubbish, an external
entity, a byte order mark, UTF-16, an oversized file); the views; episode order; titles on the overlay and in `/state`; next
and previous; music videos (artists, albums, versions, their titles and order); watched marks; the picture cache, rubbish pictures, one texture a frame; finding a file on a share through
`list_dir`; `copy_to_library` with its refusals, a failed read, the disk, cancel, one at a time; the engine's read in
pieces on a 70 MiB local file; the guide. `test_library_view.gd`: the four views fit the panel, the cost of building the
wall, and the pictures. `test_local_agents.gd` covers the marked block.

## Not done yet

- Not run on the headset.
- `open_read` has not been run against a real SMB server: it uses the `SmbFile` class that plays videos from shares, but
  only local files went through the new calls here. The first copy from a share on the headset is its first real test.
- `get_iplayer`'s options are described from its source (`--pid-recursive-list`, `--metadata`, `--metadata-only`,
  `--thumb`, `--thumbnail-only`), not from a run.
- An agent writing into the folder directly shows when the place is next opened; a finished `copy_to_library` refreshes
  the view at once.
