#!/usr/bin/env python3
"""Exercise viewing profiles with isolated settings and a seekable video."""
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory


def run(engine, directory):
    video = directory / "sample.mp4"
    subprocess.run([
        "ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=480x270:rate=24",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "30",
        "-c:v", "libx264", "-preset", "ultrafast", "-g", "48", "-c:a", "aac", video,
    ], check=True)
    env = dict(os.environ, PROFILE_CLIP=str(video), XDG_DATA_HOME=str(directory / "data"),
               XDG_CACHE_HOME=str(directory / "cache"), XDG_CONFIG_HOME=str(directory / "config"))
    return subprocess.run([
        engine, "--resolution", "640x360", "--disable-vsync", "--xr-mode", "off",
        "--audio-driver", "Dummy", "--path", str(Path(__file__).resolve().parents[1] / "app"),
        "--script", "res://tests/test_viewing_profiles.gd",
    ], env=env, timeout=300).returncode


if __name__ == "__main__":
    with TemporaryDirectory(prefix="framecine-profiles-") as tmp:
        sys.exit(run(sys.argv[1], Path(tmp)))
