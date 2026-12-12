# Generate subtitles offline

## On the player

1. Open a local film, select the audio track and check the voice language in System.
   Install the voice model first. The English-only model always transcribes in English.
2. Choose **Subtitles → Subtitle files → Generate locally**. Keep watching or pause.
   The player runs one job at a time. **Cancel generation** stops it. Opening another
   film cancels the pending job and ignores late results.
3. When the SRT is ready the player selects it. On a later viewing, choose **Generate
   locally** again to reuse the cached track. A changed film, audio track, language
   or model gets a separate cache entry.

The player sends no film audio to a service or paired PC. A worker runs FFmpeg and
the bundled CPU build of whisper-cli at reduced priority with two recognition threads.
Temporary mono WAV files cover at most two minutes each, about 3.8 MB. Progress
advances after each chunk. The player removes temporary WAV and SRT files after
each chunk and publishes the completed SRT under `user://generated-subtitles/`.
This is a persistent local transcript. Remove its SRT from that folder to clear it.
A forced shutdown can leave partial files there. The player uses only finished entries.

A local, readable file, known duration, external subtitle support, FFmpeg and a
downloaded speech model are required. Direct network shares and live streams are
unsupported. Recognition can mishear words, invent lines during silence or split
speech at a chunk boundary. Check the text and timing before relying on it.

## On a Linux PC or in WSL

For longer programmes, run the same worker against a local copy on a PC with
FFmpeg, ffprobe and the Linux player build. Use the normal CPU Whisper build
and installed model, or give the paths as below from the checkout.

```sh
"$GODOT" --headless --xr-mode off --path app \
  --script res://tools/generate_subtitles.gd -- \
  --movie="/absolute/path/Film.mkv" --audio-index=0 \
  --whisper-dir="$PWD/build/out/whisper/x86_64" \
  --whisper-model="$PWD/build/out/whisper-models/ggml-small.en-q8_0.bin" \
  --whisper-language=en
```

The audio index counts from zero. For this example the tool writes `Film.en.srt`
beside the film. It refuses to replace an existing file. Copy the SRT beside the
headset's film and use **Find files next to the video**. The tool performs no transfer.

## Desktop measurements

The [playback test](../app/tests/test_subtitle_generation.gd) used the bundled 11 s
speech sample repeated over a generated 640 × 360, 24 fps H.264/AAC pattern.
The Linux player used software video decoding, Xvfb, software Vulkan, a 1280 × 720
window, vsync off and dummy audio. Each baseline was two seconds before generation.
Frame times measure the application loop. The headset compositor was absent.

| English model and input | Job time | Media advanced | Median frame, before → during | 95th percentile | Longest frame |
| --- | ---: | ---: | ---: | ---: | ---: |
| tiny Q5, five repeats, first run | 2.89 s | 2.86 s | 10 → 11 ms | 12 → 13 ms | 16 → 19 ms |
| tiny Q5, five repeats, rerun | 3.51 s | 3.42 s | 10 → 12 ms | 15 → 18 ms | 17 → 140 ms |
| small Q8, 135 s, two chunks | 40.99 s | 41.00 s | 10 → 10 ms | 11 → 12 ms | 18 → 54 ms |

The short baseline and varying load limit comparisons. Playback advanced throughout,
with occasional long frames. The test checked cancellation, cleanup, timestamps,
selection, on-screen text, reuse after reopening and stale results. A PC run with
spaces in the filename produced a sidecar and left its SHA-256 unchanged on retry.
These checks establish operation on the test machine. They do not measure accuracy
on films or battery impact.

### Repeat the measurement

Set `CAPTION_CLIP` to the absolute path of a fresh local test film with continuous speech,
use a fresh XDG data directory and run the same player with
`--script res://tests/test_subtitle_generation.gd` and the model flags above.
The test expects an empty cache and uses the first audio track.

For the Frame, use the same room, film, audio track, refresh rate, brightness and
volume on an awake, unplugged headset. Measure steady playback first, then repeat
from the same position with a cold subtitle cache. Record the battery gauge's watts
and watt-hours, job time, presentation misses, audio underruns, controller response
and caption readability. Repeat at least three times, alternating the order.
This measurement is still pending.
