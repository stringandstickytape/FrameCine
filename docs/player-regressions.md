# Player regression checks

Run from the repository root. Keep the matching log directory printed by each invocation.
The runner creates a separate temporary settings profile for each case. Use a disposable OS account
if the machine contains personal media. Desktop directory discovery can still query OS locations.

```sh
python tools/test_check_player.py
python tools/check_player.py /path/to/stock-godot-4.7 desktop
python tools/check_player.py /path/to/playback-fork desktop
python tools/check_player.py /path/to/playback-fork soak --switches 100
python tools/check_player.py /path/to/playback-fork snapshots
python tools/check_player.py /path/to/playback-fork engine
python tools/check_player.py /path/to/playback-fork audio
```

Use the console executable on Windows. The headless **desktop** suite covers pane rules, playback
transitions, history, sleep, integrated features and controller input. Stock uses simulated SMB
folders and exercises the missing decoder page. The fork uses its native browser and tests offline
recovery. A host named nas.local must not be a real share on the test network.

**Soak** repeats open, seek, pause, resume and close with different projections. It checks node
counts after warmup. **Snapshots** renders Quick, Picture and Privacy, checks resolution, contrast
and distinct contents, and saves PNGs for review. Examine text clipping, focus and layout on each.
These checks do not compare against a pixel-perfect baseline.

**Engine** needs the playback fork with a display (Xvfb works), the gapless and trick10 clips
under ~/media-tests/app-features and tone_steps WAV and FLAC under ~/media-tests/features/music.
It exercises real gapless handover, audio and video crossfades and picture-in-picture swaps.
**Audio** checks ambient levels in every shipped room and allows two hours. It uses a dummy
audio sink with the engine mixer running.

Any script error, failed assertion, skip, missing positive summary, nonzero exit, resource leak
diagnostic or timeout fails the run. Check engine diagnostics separately, including missing
cache messages on a template build, unavailable OS services and intentional invalid media.
Use --timeout for a per-process wall-clock limit in seconds. A timeout after the summary fails too.

## Worn headset

Use an available headset and its controllers. Record engine, firmware, refresh rate, codec,
resolution and pass or fail without filenames or identifiable screenshots. Keep this report
separate from desktop results.

1. From a clean launch, confirm both eyes show the correct projection. Check Quick, Picture and
   Privacy against the captures. Read the smallest label and operate each with either hand.
2. Start an episode, seek twice, pause, remove and replace the headset. Confirm intentional pause
   survives focus changes. Exercise resume, sleep, gapless, crossfade and a picture-in-picture swap.
3. Disconnect the test share and restore it. Confirm retry returns to the correct episode and time.
4. Check subtitle placement, audio direction and long-term sync. Run the unplugged refresh and
   sustained performance checks in the improvement plan. Record missing hardware results as pending.
