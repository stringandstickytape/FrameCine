#!/usr/bin/env python3
"""Exercise chapter skips and optional local subtitle matching with the Linux playback build."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


def run(engine, directory):
    one, two, three = [directory / f"Series S01E{i:02}.mp4" for i in (1, 2, 3)]
    subprocess.run([
        "ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=480x270:rate=24",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "60",
        "-c:v", "libx264", "-preset", "ultrafast", "-g", "48", "-c:a", "aac", two,
    ], check=True)
    shutil.copyfile(two, three)
    metadata = directory / "chapters.txt"
    chapters = [(0, 5, "Previously on Series"), (5, 20, "Opening credits"), (20, 50, "Story"),
                (50, 56, "End credits"), (56, 60, "Bonus")]
    metadata.write_text(";FFMETADATA1\n" + "".join(
        f"[CHAPTER]\nTIMEBASE=1/1000\nSTART={start*1000}\nEND={end*1000}\ntitle={title}\n"
        for start, end, title in chapters), encoding="utf-8")
    subprocess.run([
        "ffmpeg", "-v", "error", "-i", two, "-i", metadata, "-map_chapters", "1", "-c", "copy", one,
    ], check=True)
    for path, offset in [(two, 6), (three, 13)]:
        path.with_suffix(".srt").write_text("".join(
            f"{i+1}\n00:00:{offset+i*4:02},000 --> 00:00:{offset+i*4+3:02},000\nTheme line {i}\n\n"
            for i in range(5)), encoding="utf-8")
    env = dict(os.environ, SKIP_CLIP=str(one), XDG_DATA_HOME=str(directory / "data"),
               XDG_CACHE_HOME=str(directory / "cache"), XDG_CONFIG_HOME=str(directory / "config"))
    return subprocess.run([
        engine, "--resolution", "640x360", "--disable-vsync", "--xr-mode", "off",
        "--audio-driver", "Dummy", "--path", str(Path(__file__).resolve().parents[1] / "app"),
        "--script", "res://tests/test_episode_skips.gd", "--", "--no-save",
    ], env=env, timeout=300).returncode


if __name__ == "__main__":
    with TemporaryDirectory(prefix="framecine-skips-") as tmp:
        sys.exit(run(sys.argv[1], Path(tmp)))
