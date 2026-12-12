#!/usr/bin/env python3
"""Exercise inherited and file-specific settings with real tracks in nested folders."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


def run(engine, directory):
    library = directory / "Library"
    series = library / "Series"
    series.mkdir(parents=True)
    srt = directory / "subs.srt"
    srt.write_text("1\n00:00:00,000 --> 00:00:15,000\nSubtitle\n", encoding="utf-8")
    sample = library / "parent.mkv"
    subprocess.run([
        "ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=432x240:rate=25",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-i", srt,
        "-map", "0:v", "-map", "1:a", "-map", "1:a", "-map", "2:s", "-map", "2:s",
        "-t", "24", "-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac", "-c:s", "srt",
        "-metadata:s:a:0", "language=eng", "-metadata:s:a:1", "language=jpn",
        "-metadata:s:s:0", "language=eng", "-metadata:s:s:1", "language=fre",
        "-disposition:a:0", "default", "-disposition:s:0", "default", sample,
    ], check=True)
    for path in [series / "one.mkv", series / "two.mkv", directory / "outside.mkv"]:
        shutil.copyfile(sample, path)
    env = dict(os.environ, PREFERENCE_LIBRARY=str(library), XDG_DATA_HOME=str(directory / "data"),
               XDG_CACHE_HOME=str(directory / "cache"), XDG_CONFIG_HOME=str(directory / "config"))
    command = [
        engine, "--resolution", "640x360", "--disable-vsync", "--xr-mode", "off",
        "--audio-driver", "Dummy", "--path", str(Path(__file__).resolve().parents[1] / "app"),
        "--script",
    ]
    subprocess.run(command + ["res://tests/test_folder_preferences.gd"], env=env, timeout=420, check=True)
    for name in ["Season 1/City.Lights.S01E01.mkv", "Season 2/City Lights - S02E02.mkv",
                 "Season 1/Elsewhere S01E01.mkv", "Outside.mkv"]:
        path = library / name
        path.parent.mkdir(exist_ok=True)
        shutil.copyfile(sample, path)
    return subprocess.run(command + ["res://tests/test_programme_languages.gd"], env=env, timeout=420).returncode


if __name__ == "__main__":
    with TemporaryDirectory(prefix="framecine-settings-") as tmp:
        sys.exit(run(sys.argv[1], Path(tmp)))
