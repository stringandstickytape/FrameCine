#!/usr/bin/env python3
"""Run the adaptive room test with embedded subtitles on the Linux player."""
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory


def run(engine, directory):
    # Keep the subtitle input out of the player's sidecar search.
    film = directory / "media" / "film.mp4"
    film.parent.mkdir()
    subtitles = directory / "caption.srt"
    # Keep delivering new cues after the track has been selected.
    def timestamp(t):
        return f"00:{t // 60:02}:{t % 60:02},000"

    subtitles.write_text("".join(
        f"{t + 1}\n{timestamp(t)} --> {timestamp(t + 2)}\nA legible subtitle {t}\n\n"
        for t in range(0, 75, 2)), encoding="utf-8")
    subprocess.run([
        "ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=24",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-i", subtitles,
        "-t", "75", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-c:s", "mov_text", "-movflags", "+faststart", film,
    ], check=True)
    env = dict(os.environ, QUALITY_CLIP=str(film), XDG_DATA_HOME=str(directory / "data"),
               XDG_CACHE_HOME=str(directory / "cache"), XDG_CONFIG_HOME=str(directory / "config"))
    return subprocess.run([
        engine, "--resolution", "640x360", "--disable-vsync", "--xr-mode", "off",
        "--audio-driver", "Dummy", "--path", str(Path(__file__).resolve().parents[1] / "app"),
        "--script", "res://tests/test_room_quality.gd", "--", "--no-save", "--long-frames",
    ], env=env, timeout=300).returncode


if __name__ == "__main__":
    with TemporaryDirectory(prefix="framecine-quality-") as tmp:
        sys.exit(run(sys.argv[1], Path(tmp)))
