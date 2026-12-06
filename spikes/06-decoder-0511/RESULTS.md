# Spike 06: the decoder driver of SteamOS 0.5.10 and later

Run on 2026-12-05 on the headset: SteamOS 0.5.11 (build 20261201.6121205), kernel 7.2.0-g72c2485b7cd2, the
player 0.2.0 as installed (engine PLAYER_PCWIN2). SteamOS 0.5.10 replaced Valve's fork of the iris driver with one
that follows mainline Linux. `docs/research-device.md` (2026-10-30) describes the earlier driver.

## What the driver lists now

- Coded formats: H.264, HEVC, VP9 and **AV1** (`AV01`, Main profile, level up to 6.1), each 96x96 to 8192x8192,
  each with the dynamic-resolution flag.
- Decoded formats: NV12, Q08C, **P010**, Q10C. NV21, AB24 and QC24 are gone.
- `V4L2_CID_MIN_BUFFERS_FOR_CAPTURE` exists (7 for the 4K and 8K HEVC clips here).

## The clips

Synthetic, 4 s at 60 fps, x265 ultrafast (`make-clips.sh`, run in WSL). "def" is x265's default structure: a DPB of
5 pictures (`sps_max_dec_pic_buffering_minus1` 4), 2 reordered. "ref1" has a DPB of 3. "dpb6" has a DPB of 6.

## Results

"Driver alone" is `v4l2-ctl` with the stream's own size declared (`driver-tests.sh`): it shows whether the stream
starts and gives a picture, not whether it keeps up. "Our player" is the installed engine in a flat window
(`app-tests.sh`): 600 frames, a screenshot at frame 300.

| Clip | Driver alone | Our player |
|---|---|---|
| 3840x2160 8-bit | starts | plays (Q08C, 12 buffers) |
| 3840x2160 10-bit | starts as Q10C and as P010 | plays as P010 (what it picks now), and as Q10C with `HWVIDEO_P010=0` (the picture check passes) |
| 8192x4096 8-bit, DPB 5 | starts (NV12, Q08C) | plays (Q08C, 12 buffers) |
| 8192x4096 8-bit, DPB 6 | **STREAMON fails, ENOMEM** | **black screen** (STREAMON ENOMEM) |
| 7680x3840 10-bit | starts as Q10C and as P010 | **black screen**. P010: STREAMON ENOMEM with our 12 buffers. Q10C: the decoder starts, then the GPU import is refused |
| 8192x4032 10-bit | starts as Q10C and as P010 | **black screen**, for the same two reasons |
| 8192x4096 10-bit, DPB 3 | starts with the driver's minimum of buffers; fails with our probe's 9 | **black screen** (STREAMON ENOMEM) |
| 8192x4096 10-bit, DPB 5 | **STREAMON fails, ENOMEM** (Q10C and P010) | **black screen** (STREAMON ENOMEM) |

So on this SteamOS our player shows no 10-bit video above 4K, and no 8-bit 8192x4096 video whose stream declares a
DPB of 6. After each failure a 4K stream decoded again at once: nothing needed a restart.

What the viewer gets on a failure: a black screen, and in the info overlay "STREAMON CAPTURE failed: Cannot allocate
memory". The log blames "the driver's admission check", which was the earlier driver's reason and is wrong here.

### Declaring a smaller size at the start

With 4096x2320 declared on the OUTPUT queue in place of the stream's own size (`driver-tests2.sh`), every stream
that failed above started and gave a picture through `v4l2-ctl`: 8192x4096 10-bit with a DPB of 5 as Q10C and as
P010, and 8192x4096 8-bit with a DPB of 6 as NV12 and as Q08C. The stream's real size arrives with the source change.

### Is the picture read exactly?

`probe-tests.sh`: our `q10c-probe` (spike 04) decodes the first picture, imports the buffer as the engine does, reads
it back through the sampler and compares every sample with FFmpeg's software decode (`rowdiff.py`).

| Clip | Q10C through the YCbCr sampler | P010 |
|---|---|---|
| 3840x2160 | identical | identical |
| 7680x3840 | **not importable**: the image needs 59,289,600 bytes, the decoder's buffer holds 59,260,928 | identical |
| 8192x4032 | **not importable**: needs 66,936,832, the buffer holds 66,871,296 | identical |
| 8192x4096 (DPB 3) | the probe could not start the stream with 9 buffers | the same |

So above 4K the GPU driver lays a Q10C image out differently from the decoder, and our import (rightly) refuses it.
Whether a Q10C plane over 2^24 samples would also be misread could not be tested through this path. P010 is exact
at 8K.

## The buffer budget (`budget.c`, `budget-tests.sh`)

`budget` is a decode-only client of ours. It starts CAPTURE with a chosen count of buffers, adds more one at a time
with `VIDIOC_CREATE_BUFS`, and decodes the clip as fast as the decoder goes.

What gets a stream started:

| Stream, format | Own size declared | 4096x2320 declared |
|---|---|---|
| 7680x3840 10-bit, P010, 12 buffers at once | **refused** | starts |
| 7680x3840 10-bit, P010, 9 at once, or the minimum (7) and 5 added after STREAMON | starts | starts |
| 8192x4096 10-bit (DPB 5), the minimum (7) | **refused** | starts (P010 and Q10C) |
| 8192x4096 10-bit (DPB 5), 12 at once | | **refused** |
| 8192x4096 8-bit, DPB 6, the minimum (8) | **refused** | starts |
| 8192x4096 10-bit, DPB 6, the minimum (8) | | **refused** (P010 and Q10C) |

Other declared sizes for 8192x4096 10-bit: 4096x4096 starts, 7680x3840 is refused, 1920x1088 fails later (its OUTPUT
buffers are 7 MB; with 4096x2320 they are 13,369,344 bytes, the same as with 8192x4096).

How many buffers the driver takes (4096x2320 declared, the minimum first, then one at a time after STREAMON until
`CREATE_BUFS` returns ENOMEM; the refusal harms nothing, and the kernel logs "dma alloc of size ... failed"):

| Stream | P010 | Q10C | 8-bit (Q08C, NV12) |
|---|---|---|---|
| 3840x2160 | 32 | 32 | |
| 5760x2880, 4096x4096 | 31 or more | | |
| 7680x3840, 8192x4032 | 13 | 27 | |
| 8192x4096, DPB 5 | 10 | 10 (12 with a DPB of 3) | 27 (25 with a DPB of 6) |

Buffers added **before** STREAMON are accepted, and then STREAMON is refused. So: the minimum, STREAMON, then the rest.

Decode speed, three passes of each clip, three pictures held out of the driver:

| Stream | P010 | Q10C | Q08C | NV12 |
|---|---|---|---|---|
| 3840x2160 10-bit | 371 fps | 480 | | |
| 7680x3840 10-bit | 111 | 148 | | |
| 8192x4096 10-bit | 98 | 130 | | |
| 8192x4096 8-bit | | | 132 | 128 |

The decoder kept its speed with 6 of 10 buffers held out of it, and with only its minimum of 7.
5760x2880 and 4096x4096 10-bit as P010: about 190 fps (one pass, nothing held; `budget-mid.sh`). `budget-extra.sh`
has the DPB 6, held-picture and declared-size runs.

x265 at 8192x4096 declares a DPB of 5 with every preset up to slow, and 6 with veryslow.

## The player's own fault: a closed film's buffers

In one run of the player, every 8K film after the first was refused at STREAMON (`seek-test.sh`), whatever the start.
The GPU images of a closed film's CAPTURE buffers were freed only when the next film imported its first picture, and
until then the buffers filled the decoder's address space. The earlier driver had no such limit, so it never showed.
The installed 0.2.0 has this fault too.

## Hardware VP9 (`make-vp9-clips.sh`, `vp9-tests.sh`)

- **FFmpeg's `vp9_v4l2m2m`** (the repro of Valve's SteamOS#2865): the first 4K session decoded 240 pictures; the
  second gave `qcom-iris: received system error of type 0x5000003` and FFmpeg waited for ever. The process was left
  alone and the headset restarted. The newer driver has not cured that fault.
- **Our player 0.2.0**, seven VP9 sessions in a run with seeks and a replay, four runs: no hang. In the second run the
  kernel logged the same system error three times and the player went on as if nothing had happened; in the fourth,
  the first session returned 8 error buffers after a seek, the player closed it and turned hardware VP9 off for the
  run, and 4K VP9 then had no picture (software stops at 1920x1088). In each run the 7680x3840 10-bit VP9 clip was
  refused at STREAMON, as HEVC of that size is.
- **The player with the engine change below**, the same four runs: 28 VP9 sessions, no fault, nothing in the kernel
  log, and the 7680x3840 clips play (8-bit and 10-bit).

### What the viewer is told after a fault (`fault-test.sh`)

A 4K VP9 clip with its packets damaged after the first second (FFmpeg's `noise` bitstream filter,
`-c copy -bsf:v "noise=amount='if(gt(n,60),30,0)'"`) gives the fault on demand: 8 error buffers in a row, the engine
closes the session and turns hardware VP9 off for the run. Nothing in the kernel log, no hang, twice. After it, in
the same run: 1080p VP9 plays in software, 4K VP9 has no picture (the stand-in), 4K HEVC plays in hardware.

The app now tells the viewer once (`app/scripts/play/hw_video.gd`; docs/features.md, "Hardware 10-bit video"). In
that run, under the screen: "A headset firmware bug made the decoder fail on a VP9 video. / Restart FrameCine to play VP9
videos above 1080p. / If other videos stop too, restart the headset." `fault-test.sh` runs a copy of the installed
app with the changed scripts laid over it (`setup`), so the install is not touched.

## The engine change, and its test

Engine fork, branch `frame/decoder-0511` (f8af6392cc): on the driver with `V4L2_FMT_FLAG_DYN_RESOLUTION`, a stream
larger than 4096x2320 is declared as 4096x2320; CAPTURE starts with the driver's minimum and gets the rest after
STREAMON; a closed film's buffers are freed as their frames pass, and the decoder waits for that before it allocates
(about 90 ms); a STREAMON refused at a film's start is tried once more; a final refusal reads "The headset's video
decoder has too little memory for this 8192x4096 video."

With that build on the installed app's files (`ENGINE=... TAG=final bash app-tests.sh`):

| Clip | Result |
|---|---|
| 3840x2160 8-bit and 10-bit | play, 12 buffers |
| 5760x2880, 4096x4096, 7680x3840 (DPB 5 and 6), 8192x4032 10-bit | play as P010, 12 buffers |
| 8192x4096 10-bit, DPB 3 and 5 | play as P010, 12 and 10 buffers |
| 8192x4096 8-bit, DPB 5 and 6 | play, 12 buffers |
| 7680x3840 VP9, 8-bit and 10-bit | play |
| 8192x4096 10-bit, DPB 6 | no picture, with the message above |
| 10-bit above 4K with `HWVIDEO_P010=0` | no picture: the Q10C import is refused, as before |

`seek-test.sh` (seeks, a 7 s pause, five films one after another) ends with no error. `change-test.sh` (21 changes of
film into and out of 8192x4096 10-bit) ran twice: 42 starts at the first try. Before the 50 ms pause after the wait,
2 of 21 were refused and started again.

## The picture's edge: padding shown as picture (2026-12-06)

A real 5400x2700 film played in the headset with the build above: stable, one session, 12 buffers. Its log gave a
visible picture of 5408x2720, the coded size. `budget.c` now prints the driver's rectangles (and takes `--h264`):

| Stream | CAPTURE as the driver first has it (NV12, Q10C) | After S_FMT to Q08C or P010 |
|---|---|---|
| 1920x1080 H.264 (coded 1920x1088) | 1920x1080 | **1920x1088** |
| 1920x1080 HEVC, x265 ultrafast (coded 1088) | | **1920x1088** |
| 5400x2700 HEVC (coded 5408x2704) | 5400x2700 | **5408x2704** |
| 3800x2100 HEVC (coded 3808x2112) | 3800x2100 | **3808x2112** |

So S_FMT on the CAPTURE queue puts COMPOSE (and CROP) back to the coded size, whatever size was declared. The player
read the rectangle after S_FMT, so it showed the padding: 8 rows under every 1080p H.264 film. Player 0.2.0 reads it
at the same place. VP9, and sizes that need no padding (3840x2160, 7680x3840, 8192x4096), are not touched by it.

Engine fork 2927449e33: the rectangle is read right after the source change, and kept. `edge-test.sh` with clips
that have a white line on the picture's own edge (`make-edge-clips.sh`): with the build before, the line at the
bottom of 1080p H.264 is three screen rows thick against one at the top; with the fix both are the same, and the log
gives 1920x1080, 5400x2700 (8-bit and 10-bit) and 3800x2100.

## Not tested

- The headset view (all of the above is the flat window, `--xr-mode off`), and real films.
- AV1 on this driver; Steam's recording holding a session; a change of resolution inside an 8K stream.
- Whether a Q10C plane over 2^24 samples is misread.

## To run again

```
wsl -d Ubuntu --exec bash spikes/06-decoder-0511/make-clips.sh        # clips into ~/fc-dectest (WSL)
wsl -d Ubuntu --exec bash spikes/06-decoder-0511/make-vp9-clips.sh    # and ~/fc-dectest/vp9
# build budget (see budget.c); copy the clips, the scripts, budget and spikes/04-q10c-probe/q10c-probe to
# frame:fc-dectest/, then on the headset, with the player not running:
bash ~/fc-dectest/driver-tests.sh; bash ~/fc-dectest/driver-tests2.sh; bash ~/fc-dectest/probe-tests.sh
bash ~/fc-dectest/budget-tests.sh
bash ~/fc-dectest/app-tests.sh
bash ~/fc-dectest/seek-test.sh; bash ~/fc-dectest/change-test.sh      # these two run ~/fc-dectest/engine-new
bash ~/fc-dectest/vp9-tests.sh            # part A can crash the decoder firmware: restart the headset after it
# the changed app files into ~/fc-dectest/new-app/{scripts/play,ui,locale}, the damaged clip into ~/fc-dectest/vp9:
bash ~/fc-dectest/fault-test.sh setup; bash ~/fc-dectest/fault-test.sh run1
```
