# Playback release budget

## Reproduce

Use a Linux build of the playback fork with MediaSource.open_stream, FFmpeg, Python 3, Xvfb
and a Vulkan driver. Run in a disposable profile. The generated test PC uses loopback port
47913. These commands use a dummy audio sink, with the audio clock and mixing active.

```sh
python3 tools/test_measure_player.py
xvfb-run -a python3 tools/measure_player.py "$ENGINE"
# Supply the run directory printed above. Reuse only renderer caches.
xvfb-run -a python3 tools/measure_player.py "$ENGINE" --warm-from "$COLD_RUN"
xvfb-run -a python3 tools/measure_player.py "$ENGINE" --drift
```

Keep metrics.json for each run. Logs and temporary fake PC credentials stay under the run
directory. Do not distribute that directory. The matrix fails on incomplete tests, script errors
or a timeout. Add --enforce to also fail on desktop budget flags. Run each release on the same
machine, with the same driver and background load. For release comparisons take at least three
samples of each case. Treat a single run as diagnostic.

The main fixture is an eight-second moving test pattern repeated for 60 seconds, 320 × 180,
H.264 8-bit 24 fps, two-second keyframes and a 48 kHz AAC tone. A second silent film supplies
picture in picture and video handovers. The PC sends a generated H.264 window. The server
first refuses a URL with HTTP 404, then supports byte ranges. Recovery starts at explicit
retry and ends at the resumed frame at 12 seconds. This measures application recovery on
loopback. Test physical network throughput and interrupted midstream reads separately.

- First frame is the decoder's first available frame. First draw includes the next completed
  render. Seek time includes settling and a render. Frame intervals use monotonic wall time.
- Drops are changes in the main decoder counter within each sample. A drop can appear after
  the stall that caused it. The first few frames around a handover can span two counters.
- Pipeline counts cover draw, surface and canvas compilations. Their longest coincident
  frame is a clue to shader stalls. It includes other work such as room construction.
- Memory is Godot static allocation in MiB. GPU and decoder allocations outside Godot are
  excluded. Peak requests count logical video consumers, including pending opens.
- Power is a battery reading at the end of each case when discharging. This desktop has no
  such battery. Keep the value null until measured on an unplugged headset.

## Investigation thresholds

The 72 fps desktop test has a 13.9 ms interval. Reused-cache playback in the empty room
normally stays around 15 ms at the 99th percentile. Flag p99 over 25 ms, any frame over
100 ms, more than two dropped frames in a sample, a first draw or loopback retry over
one second, a seek over 250 ms or growth above 16 MiB after returning to the empty room.
These thresholds flag regressions on the test machine. They do not imply that a headset
can sustain 72 or 120 Hz. Check compositor misses, power and thermal behaviour separately
at each rate with the headset worn and representative 4K and stereo films.

## 12 December 2026 desktop measurements

Godot 4.7.2 playback fork cff3804cf8, Linux x86-64 under WSL, Xvfb, Vulkan llvmpipe
LLVM 20.1.2, 640 × 360, 72 fps limit. Software decoding. These are single observations
with a separate A/V test running. The first run with the new scheduling and fresh caches
drew at 3,478 ms, including first frame at 2,229 ms. Reusing renderer caches brought those
figures to 149 ms and 121 ms. The three warm seeks to 12, 42 and 8 seconds took 38, 42
and 43 ms. Retry took 52 ms. All 29 functional checks passed on the warm run.

| Reused caches | Frames | p99 ms | Worst ms | Drops | Static MiB | Builds | Longest build frame ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Empty room, start | 218 | 14.7 | 16.5 | 0 | 240.6 | 0 | — |
| Enter Cinema | 55 | 883.6 | 883.6 | 30 | 245.4 | 9 | 555.1 |
| Enter Dim room | 202 | 15.9 | 223.1 | 2 | 245.0 | 2 | 223.1 |
| Return to empty room | 210 | 14.6 | 120.8 | 2 | 244.9 | 0 | — |
| Thumbnail | 145 | 14.8 | 14.9 | 0 | 257.9 | 0 | — |
| Picture in picture and thumbnail request | 145 | 14.7 | 14.8 | 0 | 257.9 | 0 | — |
| PC, picture in picture, gapless and thumbnail requests | 145 | 14.6 | 15.3 | 1 | 261.4 | 0 | — |
| PC, picture in picture, fade and thumbnail requests | 145 | 15.1 | 16.2 | 0 | 261.4 | 0 | — |
| Gapless handover | 491 | 15.6 | 33.7 | 0 | 245.8 | 1 | 33.7 |
| Video crossfade | 491 | 15.3 | 27.0 | 0 | 245.8 | 0 | — |

**Outstanding timing failures.** All three room changes exceeded 100 ms even with reused
caches. Entering Cinema with fresh caches produced a 14.75 s interval coincident with ten
pipeline builds. Only ten frames were sampled in that case. Its p99 equals the worst
frame. The most expensive room change needs separate profiling before shipping a claim of
smooth transitions.

Separate 1280 × 720 checks on this build missed two timing limits on a first run.
PC presentation lag had a 63 ms median against a 60 ms limit. A thumbnail test
measured a 137 ms audio clock difference against 100 ms. Repeating with renderer
caches passed all 152 PC and 13 thumbnail checks. Both runs used the same limits.

## Decoder priority

Before scheduling changes the two combined PC cases requested five decoders, reached
288.1 MiB static allocation and dropped ten frames each. After the change they requested
three, reached 261.5 MiB and dropped none in a fresh-cache run. First-use stalls shifted
to the later handover samples, which dropped 12 and 16 frames. The comparison supports
limiting concurrent work. It does not establish a reduction in total cold-start drops.

The main film and deliberately opened panes keep priority. One background video decoder
may prepare a handover or thumbnails while the main film plays alone. A transition gets
priority over thumbnail work. Opening a pane releases preparation unless a handover has
already started. Cached images survive. The usual queue remains available. Music fades
continue independently. There is no hard limit on the number of user-opened PC windows.

## Continuous A/V check

The long fixture is 7,240 seconds with one unbroken tone. Use the same engine with a
320 × 180 display at a 48 fps limit. Record the first 15 seconds separately, then compare
720 ten-second averages of audio clock minus displayed frame timestamp against the first
such average. Sample at 10 Hz. Fail on interruption, backward jumps, fewer than 50 samples
per window, an initial mean beyond 84 ms or a change over 42 ms (one source frame).
The test measures internal clock agreement. Speaker, display and Bluetooth latency require
physical measurement.
