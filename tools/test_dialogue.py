#!/usr/bin/env python3
"""Compare the player's downmix at matched integrated loudness, without using speakers."""
import array
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def fixture(folder):
    # Three equal stretches of quiet centre speech, a chord progression and loud effects.
    speech = ROOT / "build/whisper/samples/jfk-11s.wav"
    music = "aevalsrc=0.06*(sin(2*PI*220*t)+sin(2*PI*330*t)+sin(2*PI*(440+55*floor(t))*t)):s=48000:d=4"
    mix = ("[0:a]atrim=duration=4,aresample=48000,volume=-17dB,apad=whole_dur=12.1[c];"
           "[1:a]adelay=4000,apad=whole_dur=12.1[m];"
           "[2:a]adelay=8000,apad=whole_dur=12.1[e];"
           "[m][e]amix=inputs=2:normalize=0,pan=stereo|c0=c0|c1=c0[lr];"
           "[lr][c]join=inputs=2:channel_layout=3.0:map=0.0-FL|0.1-FR|1.0-FC,"
           "pan=5.1|FL=FL|FR=FR|FC=FC[a]")
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", speech, "-f", "lavfi", "-i", music,
                    "-f", "lavfi", "-i", "anoisesrc=sample_rate=48000:duration=4:amplitude=0.7:seed=42",
                    "-f", "lavfi", "-i", "color=size=160x90:rate=1:duration=13",
                    "-filter_complex", mix, "-map", "3:v", "-map", "[a]", "-c:v", "libx264",
                    "-preset", "ultrafast", "-c:a", "pcm_s16le", folder / "mix.mkv"], check=True)
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", folder / "mix.mkv", "-c:v", "copy",
                    "-ac", "2", "-c:a", "pcm_s16le", folder / "stereo.mkv"], check=True)


def measure(path):
    audio = array.array("f", path.read_bytes())
    # The engine test writes exactly twelve seconds at the mixer's output rate.
    rate = len(audio) // (2 * 12)
    report = subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-f", "f32le", "-ar", str(rate),
                             "-ac", "2", "-i", "-", "-af", "ebur128=framelog=verbose", "-f", "null", "-"],
                            input=audio.tobytes(), capture_output=True, check=True)
    lufs = float(re.findall(r"I:\s+([-\d.]+) LUFS", report.stderr.decode())[-1])
    # Apply a single constant gain per render. Matching each section separately
    # would erase the changes we want to measure.
    gain = -23.0 - lufs
    levels = []
    for i in range(3):
        part = audio[i * 8 * rate:(i + 1) * 8 * rate]
        levels.append(10 * math.log10(sum(x * x for x in part) / len(part)) + gain)
    print(f"{path.stem} {lufs:.1f} LUFS, gain {gain:+.1f} dB, matched RMS dBFS",
          [round(x, 2) for x in levels], flush=True)
    return levels


def run(engine, folder):
    fixture(folder)
    env = dict(os.environ, DIALOGUE_DIR=str(folder), XDG_DATA_HOME=str(folder / "data"),
               XDG_CACHE_HOME=str(folder / "cache"), XDG_CONFIG_HOME=str(folder / "config"))
    subprocess.run([engine, "--headless", "--xr-mode", "off", "--path", ROOT / "app",
                    "--script", "res://tests/test_night.gd", "--", "--no-save"],
                   env=env, check=True, timeout=240)
    normal = measure(folder / "normal.f32")
    for path in sorted(folder.glob("level*.f32")):
        levels = measure(path)
        print("Speech advantage over music and effects",
              [round(levels[0] - normal[0] - levels[i] + normal[i], 2) for i in (1, 2)])
    dialogue = measure(folder / "dialogue.f32")
    changes = [b - a for a, b in zip(normal, dialogue)]
    print("Speech, music, effects change in dB", [round(x, 2) for x in changes])
    if changes[0] <= changes[1] or changes[0] <= changes[2]:
        raise SystemExit("Quiet centre speech did not gain relative to both other passages")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="framecine-dialogue-") as temp:
        run(sys.argv[1], Path(temp))
