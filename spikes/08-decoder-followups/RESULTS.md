# Spike 08: the decoder follow-ups

Run on 2026-12-06 and 2026-12-07 on the headset: SteamOS 0.5.11, kernel 7.2.0, the player as installed (the hardware
AV1 engine, spike 07). Seven small questions that were left after spikes 06 and 07. Engine branch
`frame/decoder-followups`; decision D36 in `docs/decisions.md`.

## The clips (`make-clips.sh`, run in WSL)

All synthetic, from FFmpeg's test picture.

- `i_*`: H.264 that allows field pictures (`frame_mbs_only_flag` 0, coded by x264 as MBAFF) with real interlaced
  motion, top field first: 1920x1080 at 25 and 29.97 frames a second, 720x576 at 25. `i_1920x1080_fake` has
  progressive pictures in such a stream ("fake interlaced", as 25p and 30p on a Blu-ray).
- `d_*`: 1080p30 H.264 and HEVC, 10 s, a keyframe each second. `good` is clean. `mid` has random bytes in packets 61
  to 151 (seconds 2 to 5), `tail` in every packet after the 61st. The damage is in the Annex-B bytes (FFmpeg's
  `noise` bitstream filter after `*_mp4toannexb`); raw streams for the driver test, MPEG-TS for the player.
- `sw_*`: 8 s clips with moving detail (the test picture with noise that changes each frame) at bit rates a file
  has: H.264 9 to 54 Mb/s, HEVC 8 to 40, VP9 8 to 25. H.264 8-bit, H.264 High 10, HEVC 4:2:2 10-bit, HEVC 8-bit
  (4K only) and VP9, at 1920x1080, 2560x1440 and 3840x2160, 30 and 60 fps.

## 1. Interlaced H.264: the hardware refuses it

The driver alone (`driver-tests.sh`: `spikes/06-decoder-0511/budget.c`, nothing drawn):

| Clip | Result | Kernel |
|---|---|---|
| The three `i_*_mbaff` clips | 0 pictures; REQBUFS CAPTURE fails after the source change | `qcom-iris: unsupported content, bit depth: 80008, pic_struct = 2` |
| `i_1920x1080_fake` | the same | the same line with `pic_struct = 0` |
| Clean 1080p H.264 and HEVC | 300 of 300 pictures, no error | none |

So the decoder refuses every H.264 stream whose sequence header allows field pictures, also when its pictures are
whole frames. Through the engine as installed, these files opened on the hardware path and showed nothing.

Now: `SPSInfo::field_pictures`, and `MediaSource` gives "Interlaced H.264 can't be decoded in hardware (the Frame's
decoder takes H.264 with whole frames only)." The four clips play in software to the end (`fu_test.gd interlaced`).
The streams tested are MBAFF; a stream with separate field pictures (PAFF) has the same flag and takes the same
way, but none was at hand.

The field order: the Matroska header of the top-field-first clips says `tb`, the decoder's pictures say top field
first (`software_field_order` "tt"). FFmpeg's own tools write `tb` for top field first. The app's deinterlacer now
goes by the decoder's pictures when the software decoder has flagged them, and by the container otherwise
(`scripts/play/deinterlace.gd`).

## 2. 10-bit H.264 (High 10): the hardware refuses it too

Found on the way. Since the driver offers P010, the engine let 10-bit H.264 through to the hardware. The decoder
answers `session error received 0x4000008: unsupported stream`, every DQBUF fails with EIO, and the session ends in
the hang check after 5 s; the app then opened the file again three times and gave up. The engine of release 0.2.1 has the same rule,
so the fault is there on SteamOS 0.5.10 and later.

Now: "10-bit H.264 can't be decoded in hardware (the Frame's decoder takes 8-bit H.264 only)." and the file plays in
software (speeds below).

## 3. A run of decode errors on H.264 and HEVC is damaged video, not a fault

The driver alone, then the same through the engine (`fu_test.gd damaged`):

| Clip | Pictures | Error buffers | After the damage |
|---|---|---|---|
| H.264, damage in the middle | 209 of 285 | 70, in runs of over 30 | pictures again from the next clean keyframe |
| HEVC, damage in the middle | 180 of 291 | 100 to 103 | the same |
| H.264, damage to the end | 61 | 190 in a row | no picture again |
| HEVC, damage to the end | 64 | 189 to 195 | a picture now and then |

Failed keyframes are among the error buffers. No kernel line, no hang, and the session ends cleanly at the end of
the stream. So a rule like VP9's (8 error buffers in a row end the session) would stop files that play through
today, and no session fault of either codec has been seen (HEVC: none in 120 starts in spike 06). H.264 and HEVC
therefore get no such rule: 30 error buffers in a row are noted in the log ("damaged video, most likely"), at most
five times a session, and the session goes on.

## 4. Hardware VP9 is tried again after a fault

Before, any decoder fault on VP9 turned hardware VP9 off until the player restarted. But the fault seen on this
firmware (one session in about 25 gives nothing but errors, spike 06) is over when the session is closed, and a
damaged file gives the same run of errors. Now:

- A run of error buffers ends that session only. The film goes on in software when software can take it; the next
  VP9 video goes to the hardware again.
- A decoder that stopped answering (DQBUF failures, no picture for the input, the hang check) is counted. After two
  such sessions in a run hardware VP9 is off until the player restarts, with the reason for the viewer.

`fu_test.gd vp9retry`: the damaged 4K60 clip of spike 06 three times, a good 4K clip after each: every good clip
plays in hardware, hardware VP9 stays on. `fu_test.gd vp9stop` with `HWVIDEO_VP9_STOP_AT=20` (a test hook: each VP9
session stops at picture 20 as if the decoder had stopped answering): the first film goes on in software and
hardware VP9 stays on, the second turns it off, the third starts in software.

## 5. Software decode: how much the headset's CPU takes (`sw-tests.sh`, `sw_test.gd`)

Each clip played once in real time through `HWVideoTexture` in a flat window, the size limit lifted, 4 decoder
threads. CPU is the whole process's CPU seconds for a second of video. The second figure is with three busy loops
beside the player (the rooms and the compositor are not in a flat window).

| Clip | 30 fps | 60 fps |
|---|---|---|
| H.264 8-bit 1920x1080 | 0.48 / 0.39 | 0.71 / 0.66 |
| H.264 8-bit 2560x1440 | 0.67 / 0.61 | 1.04 / 1.06 |
| H.264 8-bit 3840x2160 | 1.22 / 1.25 | 2.02 / 2.30 |
| H.264 High 10 1920x1080 | 0.59 / 0.53 | 0.89 / 0.89 |
| H.264 High 10 2560x1440 | 0.84 / 0.82 | 1.27 / 1.44 |
| H.264 High 10 3840x2160 | 1.53 / 1.68 | 2.63 / 3.17, too slow with the busy loops (15 dropped) |
| HEVC 8-bit 3840x2160 | 1.36 / 1.56 | too slow (7 and 51 dropped) |
| HEVC 4:2:2 10-bit 1920x1080 | 0.94 / 0.93 | 1.45 / 1.68 |
| HEVC 4:2:2 10-bit 2560x1440 | 1.36 / 1.51 | 2.36 / 2.87 (1 dropped) |
| HEVC 4:2:2 10-bit 3840x2160 | 2.86, the first picture 1.3 s late / no picture | no picture |
| VP9 2560x1440 | 0.49 / 0.42 | 0.73 / 0.71 |
| VP9 3840x2160 | 0.79 / 0.77 | 1.29 / 1.48 |

Everything without a remark kept up: every picture decoded, none dropped. Pictures that are not 4:2:0 at 8 or 10
bits go through swscale, which took 5.4 to 6.0 ms a picture at 1080p and 8.7 to 9.5 ms at 1440p.

The limit was 1920x1088 for every codec but AV1. Now, for every codec: a frame up to 3840x2176 at a pixel rate up
to 3840x2160 at 30 fps (so 2560x1440 at 60). Pictures that go through swscale: up to 2560x1440 at a pixel rate up to
1920x1088 at 60 (so 1440p at 30). Never less than `HWVideoTexture.software_max_pixels`. `fu_test.gd limits` checks
the 24 clips against it.

Not measured: these sizes in VR with a room drawn (the upload of a 4K frame is on the main thread), and real files
at higher bit rates.

## 6. The decoder device opens on the worker

The Frame's decoder needs a second between a close and the next open. That wait was in `open_source()`, on the main
thread: a film opened right after another closed (the next file, a seek thumbnail, the recovery) stopped the picture
in the headset for up to a second. Now `open_source()` only checks that the device is there; the worker opens it, and
its wait ends at once when the texture is closed.

| `fu_test.gd open` | Before | Now |
|---|---|---|
| `open_source()` right after a close | 1000 ms | 1 ms |
| `close()` right after that open | 15 ms | 20 ms |
| The next `open_source()` | 1000 ms | 19 ms |
| The first picture after it | 98 ms | 1035 ms |

The film starts as late as before; the room and the menus keep moving while it does. A device that cannot be opened
shows a moment later as the decoder's error state, not as a failed `open_source()`.

## 7. The log line "can't play VP9" for other codecs

`HWVideoTexture` printed "can't play VP9" for any stream that neither path took. It names the codec now.

## Left out

Clamping the buffer count of the stream header (`max_dec_frame_buffering`): the case seen is a synthetic stream that
declares more than it uses. Rewriting the header would break a stream that does use them, and the decoder gives its
own "too little memory" reason at 8K already.

## The regression runs with the new engine

On the headset, in a flat window: the size and format runs of spike 06 (`app-tests.sh`: H.264, HEVC 8 and 10-bit,
VP9 up to 8192x4096) as before; 21 film changes with no failure; the seek tour; hardware AV1 (spike 07's clips and
its seek test). On the PC: `test_decoder_recovery`, `test_hw_source_helpers`, `test_hw_video_fault`,
`test_media_features`, `test_picture`, `test_display_rate`, and `codecs_test.gd` and `vp9_test.gd` of spike 03.

Not judged in VR.
