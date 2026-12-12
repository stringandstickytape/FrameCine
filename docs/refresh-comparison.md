# Comparing 72 and 120 Hz

The question is whether a smoother cadence is worth a rate change and its power cost on the Frame.
Keep **Match the video** as it is until the same workload has been measured on the headset.
The existing [SteamVR measurements](features.md#refresh-rate-that-fits-the-video) were taken
with a paused video. At 120 Hz about half the presents were reprojected. The [earlier power
run](../spikes/04-power/results/SUMMARY.md) used different content at 72 Hz only. Those
observations cannot establish a paired power difference.

## Desktop results, 12 December 2026

The Linux 4.7.2 player fork ran all eight [motion cards](test-lab.md) for six seconds each at
each app frame cap, with Vulkan llvmpipe under Xvfb, a 640 × 360 window, VSync off and the Void room.
All 16 samples completed. No card indices were skipped. The longest app draw gap during the
72 to 120 cap change was 9.6 ms. SteamVR, panel switching and battery draw were unavailable.
The engine logged script cache, worker and resource cleanup errors, including leaked shaders
and textures at shutdown.

| Source fps | Ideal RMS ms at 72 / 120 | Observed app RMS ms at 72 / 120 | App draws/s at 72 / 120 |
| --- | --- | --- | --- |
| 23.976 | 0.76 / 0.59 | 0.89 / 2.88 | 72.0 / 115.9 |
| 24 | 0 / 0 | 0.76 / 1.03 | 72.0 / 120.0 |
| 25 | 4.51 / 3.33 | 4.59 / 3.36 | 72.0 / 119.8 |
| 29.97 | 6.81 / 0.53 | 6.91 / 0.63 | 72.0 / 119.9 |
| 30 | 6.80 / 0 | 6.89 / 0.89 | 72.0 / 120.1 |
| 50 | 6.89 / 4.08 | 7.06 / 3.81 | 72.0 / 120.1 |
| 59.94 | 5.57 / 0.37 | 5.66 / 2.22 | 72.0 / 115.0 |
| 60 | 5.56 / 0 | 5.55 / 3.07 | 72.0 / 110.1 |

RMS is the root mean square difference between each complete picture hold and one source frame
period. Lower means more even timing. At 25 fps and 72 Hz, three pictures out of 25 get two
refreshes and 22 get three. At 120 Hz one in five gets four refreshes and the rest get five.
At 50 fps the corresponding patterns are one or two refreshes at 72 Hz and two or three at
120 Hz. Both British rates improved in this desktop run. The desktop also fell short of 120
draws/s for several sources, particularly 60 fps. Fractional sources use exact NTSC ratios.
A short sample can miss their occasional extra holds, so the ideal column uses full cycles.

## Run on the Frame

Use a free, awake headset on battery. Launch this build through Steam with the following user
arguments. Leave brightness, room, headset fit and background activity unchanged across runs.
The test takes about four minutes by default and exits on completion. A rate change can briefly
blank the display. Keep the app focused and avoid opening panels during a sample.

```text
--compare-refresh=12 --env=void
```

Repeat with `--env=cinema` to see how room cost affects presentation. Increase the duration to
60 seconds per card for a longer power sample. The player starts with clean in-memory settings,
suppresses automatic rate requests and keeps the tablet closed. It measures the same eight
cards at each rate, reversing card order at 120 Hz. It requests the initial rate again when
finished, including after a failed sample. A forced process kill can prevent restoration.

The log prints the path to `user://refresh-comparison-<UTC timestamp>.json`. Each completed
row is saved before continuing. The tool writes only the running player's SteamVR rate key,
identified from its Steam app ID or a unique generated FrameCine OpenXR entry. A missing runtime
rate, ambiguous counters, failed change, lost focus during a sample or stopped counter leaves
an incomplete run. Check the error field before interpreting any partial results.

```sh
python tools/refresh_compare.py capture.json --out comparison.md
python tools/refresh_compare.py
```

The second command prints just the calculated cadence. To exercise capture on a desktop, use
the player engine with `--xr-mode off --disable-vsync --resolution 640x360 --path app -- --compare-refresh=6 --desktop-caps --env=void`.
Desktop caps change the app's frame limit. Only the headset run changes SteamVR.

## Reading a capture

- Each draw callback records a monotonic timestamp in microseconds and the frame index of
  the moving bar. Skips count missing indices. The first and last holds are incomplete and
  excluded. This measures the app's timing for rendered cards. Real media can add decoder cost.
- SteamVR's `vrcmd --stats` counters bracket the sample on a worker. The report divides the
  change in presents by elapsed time between command midpoints. Reprojection uses presents as
  its denominator. A compositor present need not contain a new picture. The raw capture also
  records submits, drops, timed-out presents and command durations.
- Battery power is the mean of voltage times absolute current, sampled about once a second.
  A row requires at least two valid readings and discharging throughout. The paired difference
  requires all eight pairs. Compare repeated runs to estimate variation and thermal effects.
- The switch record gives request to first observed target rate sustained with focused playback
  for half a second, the largest app draw gap and SteamVR timeout counts. For actual visible
  blackout duration, record the lens with a high-speed camera and count dark frames separately.
  Compositor counters cannot identify a black picture that was presented successfully.
- Headset results are pending. The Frame was charging and another VR application was active
  when the desktop comparison was made.
