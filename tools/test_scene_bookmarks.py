#!/usr/bin/env python3
"""Test scene capture and reopen with identifiable H.264/AAC frames and a 360 view."""
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory


def run(engine, directory):
    media = directory / "frames"
    media.mkdir()
    # Centred red light only during the solo, green slide only in the second
    # lesson section, blue on the right of the panorama and red in front.
    for name, source in [
        ("Concert", "color=black:s=640x360:r=24,drawbox=x=200:y=60:w=240:h=240:"
                    "c=red:t=fill:enable='between(t,11,14)'"),
        ("Lesson", "color=white:s=640x360:r=24,drawbox=x=100:y=80:w=440:h=200:"
                   "c=lime:t=fill:enable='between(t,8,10)'"),
        ("Demo_360", "color=red:s=720x360:r=24,drawbox=x=450:y=0:w=180:h=360:c=blue:t=fill"),
    ]:
        subprocess.run([
            "ffmpeg", "-v", "error", "-f", "lavfi", "-i", source,
            "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "30",
            "-c:v", "libx264", "-preset", "ultrafast", "-g", "48", "-c:a", "aac", media / f"{name}.mp4",
        ], check=True)
    env = dict(os.environ, BOOKMARK_FIXTURES=str(media), XDG_DATA_HOME=str(directory / "data"),
               XDG_CACHE_HOME=str(directory / "cache"), XDG_CONFIG_HOME=str(directory / "config"))
    return subprocess.run([
        engine, "--resolution", "640x360", "--disable-vsync", "--xr-mode", "off",
        "--audio-driver", "Dummy", "--path", str(Path(__file__).resolve().parents[1] / "app"),
        "--script", "res://tests/test_scene_bookmarks.gd",
    ], env=env, timeout=300).returncode


if __name__ == "__main__":
    with TemporaryDirectory(prefix="framecine-bookmarks-") as tmp:
        sys.exit(run(sys.argv[1], Path(tmp)))
