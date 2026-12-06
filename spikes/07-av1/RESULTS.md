# Spike 07: AV1 in the headset's hardware decoder

Run on 2026-12-06 on the headset: SteamOS 0.5.11, kernel 7.2.0-g72c2485b7cd2, the player 0.2.1 as installed. The
driver of SteamOS 0.5.10 and later lists `AV01` ("AV1 OBU Stream", 96x96 to 8192x8192, dynamic resolution); spike 06
has the rest of what that driver does. Until now the player decoded AV1 in software, up to 1920x1088.

## The clips

Synthetic, 4 s at 60 fps, a white line on the picture's own edge (`make-clips.sh`, run in WSL). SVT-AV1 1.7 for all
but one; `_aom` is libaom with alternate reference frames; `_grain` has film grain synthesis. Each clip twice: `.ivf`
(temporal units with their delimiters) for the decode-only client, `.mkv` (as a film has it) for the player.

In these streams a temporal unit holds up to five frames, of which one is shown, and every second unit only shows a
frame decoded earlier (`show_existing_frame`).

## The driver alone (`driver-tests.sh`)

`spikes/06-decoder-0511/budget.c` with `--av1`: one temporal unit per OUTPUT buffer, nothing drawn.

| Clip | CAPTURE | Result |
|---|---|---|
| 1920x1080 8-bit | NV12, Q08C | 240 of 240 pictures, about 800 fps |
| 1920x1080 10-bit | P010, Q10C | 240 of 240, 670 fps (P010), 800 fps (Q10C) |
| 1916x1076 8-bit | Q08C | 240 of 240; coded 1920x1088, visible 1916x1076 |
| 1920x1080 8-bit, film grain | Q08C | 240 of 240, 705 fps |
| 1920x1080 8-bit, libaom | Q08C | 240 of 240, 720 fps |
| 3840x2160 8-bit | Q08C | 240 of 240, 276 fps |
| 3840x2160 10-bit | P010 | 240 of 240, 218 fps |
| 7680x3840 8-bit | Q08C | 240 of 240, 93 fps (declared 4096x2320 at the start, 4 + 5 buffers) |
| 7680x3840 10-bit | P010 | 240 of 240, 69 fps (the same start) |

No line from the driver in the kernel log in any run of this spike.

What the driver does with AV1:

- **Framing.** A temporal unit per buffer, with or without its temporal delimiter (`--strip-td`: the same result), so
  a Matroska or MP4 packet can go in as it is. A sequence header alone in the first buffer raises the source change
  (`--seq-first`).
- **Frames that are not shown.** Each one comes back as an empty CAPTURE buffer: `bytesused` 0, timestamp 0, flags
  `ERROR` and no frame type (0x4040). 119 of them for the 240 units of the SVT clips. They are not errors.
- **Shown frames** carry the timestamp of their unit, also when the unit only shows an earlier frame. Keyframes
  have the `KEYFRAME` flag, the rest `PFRAME`.
- **The start of a large stream** is as for HEVC (spike 06): declared as 4096x2320, the real size comes with the
  source change, CAPTURE buffers are added after STREAMON.
- **The visible picture** is right before `S_FMT` on CAPTURE, as for the other codecs.
- **MIN_BUFFERS_FOR_CAPTURE** is 4 for these clips.
- **A keyframe in the middle of the stream, no flush** (`--loops 3`: the file three times over): decodes.

## The fault: a session that fails on its first keyframe (`repeat.sh`)

Some sessions fail on the very first keyframe. The buffer comes back empty with `ERROR | KEYFRAME` (0x4048), and
then every unit after it comes back as `ERROR | PFRAME` (0x4050), one buffer per unit, until the next keyframe. In
a few runs the keyframe decoded and a picture soon after it failed, with the same end. A real film would show
nothing until its next keyframe, which can be many seconds away.

Counted over repeated single decodes of a clip:

| Run | Sessions with a picture lost |
|---|---|
| 1080p 8-bit, fed flat out | 5 of 60, then 4 of 120 |
| the same, 3 pictures held back as a player's queue does | 3 of 60 |
| the same, fed at 120 units a second | 1 of 25 |
| the same, one unit, then the rest after CAPTURE is set up (`--wait-change`) | 2 of 120 |
| the same, the sequence header alone first (`--seq-first`) | 2 of 120 |
| the same, and 150 ms of quiet before the keyframe (`--settle-ms 150`) | 5 of 120 |
| 3840x2160 10-bit | 8 of 60 had a failed picture |
| HEVC 1080p, fed flat out | 0 of 120 |

So it is AV1's own, it does not depend on how fast or in what order the start is fed, and waiting does not avoid it.

**What cures it:** when a buffer comes back with `ERROR` and a frame type, feed the units again from the keyframe
(`--refeed`). 200 starts of the 1080p clip: 6 had a failed picture, each was fed again once, no picture was lost.
60 starts of the 4K 10-bit clip: 8 had one, fed again once each, no picture lost.

The two kinds of `ERROR` buffer are told apart by the frame type flags: none for a frame that is not shown, one for
a picture the decoder failed on.

## The engine (fork branch `frame/av1`, on top of `frame/decoder-0511`)

`modules/hwvideo`: AV1 goes to the hardware when the decoder lists `AV01` (`V4L2Decoder.is_av1_available()`; read in
the look at the idle device the player takes at its start, and from every session's own list). The Main profile in
4:2:0 only; the rest, and every AV1 film on an older SteamOS, stay in software as before. `HWVIDEO_HW_AV1=0` sends
AV1 to software.

- A container packet goes in as it is. A keyframe with no sequence header of its own gets the container's in front.
- No flush after a seek, as with VP9.
- An `ERROR` buffer with no frame type is counted as a frame that is not shown, not as an error.
- An `ERROR` buffer with a frame type is a failed picture. The units since the keyframe (kept, up to 64 of them or
  64 MB) go in again, at most 3 times for one keyframe, and the pictures that were given out before are dropped as
  they come out the second time.
- 8 failed pictures in a row that this did not cure stop the session as a decoder fault; the app's decoder recovery
  then opens the film again at its position.
- `get_stats()` has `av1_hidden_frames`, `av1_failed`, `av1_replays`, `av1_repeats_dropped`, `av1_pictures_out`,
  and the decoder logs them when it closes.
- `HWVIDEO_AV1_FAIL_AT=N` is a test hook: picture N of the session, and those after it up to the next keyframe
  picture, are treated as failed.

### On the headset, flat window (`engine-test.sh`, `av1_test.gd`)

| Test | Result |
|---|---|
| The nine clips, 1080p to 7680x3840, 8-bit and 10-bit, grain, libaom | hardware, all pictures out, screenshot right (Q08C for 8-bit, P010 for 10-bit) |
| 3840x2160 10-bit started 30 times | no failed picture in any start (the decode-only client had one in 8 of 60) |
| Picture 1, 2, 8 or 40 made to fail (`HWVIDEO_AV1_FAIL_AT`) | the units go in again once; 240 of 240 pictures given out; 0, 1, 7 and 39 repeated pictures dropped |
| Picture 100 made to fail (past the 64 units kept) | decoder fault after 8 failed pictures; the app opens the film again at 1.4 s |
| Seeks in a 4K clip with a keyframe every second: 8-bit and 10-bit | first picture 22 to 122 ms after the seek (HEVC 4K: 22 to 67 ms); twelve seeks in a row, then the end of the file: all pass |

The first-keyframe fault itself has not shown in the engine yet, so its cure there is proven only with the test hook.
The engine starts a session differently from the decode-only client (its own buffer counts and pacing); why that
matters to the firmware is not known.

On the PC build (no decoder) `spikes/03-player/demux-test/codecs-tests.sh` passes for the AV1 clips as before: AV1
stays in software there.

## Not tested

- A real film in VR: long groups of pictures, audio in step, an hour of play.
- Two AV1 sessions at once (VP9 crashes the firmware that way), and AV1 beside another codec's session.
- A change of size in the stream; a session restart in the middle of a group of pictures.
- Whether film grain is drawn by the hardware (the screenshots are too small to tell).
- Spatial or temporal layers, 4:0:0, the High and Professional profiles.
- A damaged stream.

## To run again

```
bash spikes/07-av1/make-clips.sh                      # in WSL: the clips, in ~/fc-dectest/av1
# build spikes/06-decoder-0511/budget.c (see its head) and copy it to frame:fc-dectest/budget-av1, the clips to
# frame:fc-dectest/av1/, the scripts to frame:fc-dectest/. Then on the headset, with nothing playing in the player:
bash driver-tests.sh
bash repeat.sh 200 refeed --av1 --file av1/av8_1920x1080.ivf --size 1920x1080 --capture Q08C --refeed
# The engine (a build of the fork's frame/av1 as ~/fc-dectest/engine-av1), with the player not running:
ENGINE=~/fc-dectest/engine-av1 bash engine-test.sh av8_1920x1080 av10_3840x2160 av10_7680x3840
HWVIDEO_AV1_FAIL_AT=8 ENGINE=~/fc-dectest/engine-av1 bash engine-test.sh av8_1920x1080
# av1_test.gd beside spikes/03-player/demux-test/project.godot in ~/fc-dectest/av1proj:
DISPLAY=:0 ~/fc-dectest/engine-av1 --path ~/fc-dectest/av1proj --display-driver x11 --xr-mode off \
    --script res://av1_test.gd -- --file=$HOME/fc-dectest/av1/av10_3840x2160_seek.mkv
```
