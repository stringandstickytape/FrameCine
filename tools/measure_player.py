"""Fixed synthetic release measurements. Run under Xvfb on a headless Linux host."""
import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import threading

from check_player import verdict


def review(result):
    """Desktop investigation thresholds, separate from functional correctness."""
    flags = []
    if result["first_draw_ms"] > 1000:
        flags.append("first draw > 1 s")
    if max(result["seek_ms"]) > 250:
        flags.append("seek > 250 ms")
    if result["retry_ms"] > 1000:
        flags.append("loopback retry > 1 s")
    initial = result["samples"][0]["static_mib"]
    for row in result["samples"]:
        case = row["case"]
        if row["worst_ms"] > 100:
            flags.append(f"{case} stall > 100 ms")
        if row["p99_ms"] > 25:
            flags.append(f"{case} p99 > 25 ms")
        if row["dropped"] > 2:
            flags.append(f"{case} dropped > 2")
        if case == "void" and row["static_mib"] - initial > 16:
            flags.append("returned to void with > 16 MiB growth")
    return flags


def warm(source, dest):
    """Reuse only renderer caches from an earlier isolated measurement."""
    profile = Path("godot/app_userdata/FrameCine")
    for name in (Path("mesa_shader_cache"), profile / "vulkan", profile / "lightmaps", profile / "shader_cache"):
        if (source / name).is_dir():
            shutil.copytree(source / name, dest / name)
    if not (dest / profile / "shader_cache").is_dir():
        raise SystemExit("Missing shader cache in previous run")


def generate(folder, long):
    pattern = folder / "pattern.mp4"
    movie = folder / ("film7240.mp4" if long else "film60.mp4")
    ffmpeg = ["ffmpeg", "-loglevel", "error", "-nostdin"]
    if not pattern.exists():
        subprocess.run(ffmpeg + ["-f", "lavfi", "-i", "testsrc2=size=320x180:rate=24",
                       "-t", "8", "-c:v", "libx264", "-preset", "veryfast", "-crf", "26",
                       "-g", "48", "-pix_fmt", "yuv420p", pattern], check=True)
    if not movie.exists():
        subprocess.run(ffmpeg + ["-stream_loop", "-1", "-i", pattern, "-f", "lavfi",
                       "-i", "sine=frequency=440:sample_rate=48000", "-t", "7240" if long else "60",
                       "-c:v", "copy", "-c:a", "aac", "-b:a", "64k", "-movflags", "+faststart", movie],
                       check=True)
    second = folder / "second.mp4"
    if not long and not second.exists():
        subprocess.run(ffmpeg + ["-stream_loop", "-1", "-i", pattern, "-t", "60",
                       "-c:v", "copy", second], check=True)
    return movie, second


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/film.mp4" or not self.server.online.exists():
            self.send_error(404)
            return
        data = self.server.movie
        req = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        start, end = 0, len(data) - 1
        if req:
            start = int(req[1])
            end = min(end, int(req[2] or end))
            if start > end:
                self.send_error(416)
                return
        self.send_response(206 if req else 200)
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Accept-Ranges", "bytes")
        if req:
            self.send_header("Content-Range", f"bytes {start}-{end}/{len(data)}")
        self.send_header("Content-Length", str(end - start + 1))
        self.end_headers()
        try:
            self.wfile.write(data[start:end + 1])
        except (BrokenPipeError, ConnectionResetError):
            pass


def measure(args, folder):
    drift = args.drift
    movie, second = generate(folder, drift)
    out = Path(tempfile.mkdtemp(prefix="run-", dir=folder))
    print(out, flush=True)
    if args.warm_from:
        warm(args.warm_from, out)
    case = "av_drift" if drift else "release_budget"
    if not drift:
        subprocess.run(["python3", Path(args.app).resolve().parent / "tools/pc_windows_fake_pc.py",
                        "--make-clips"], check=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
        server.movie = b"" if drift else movie.read_bytes()
        server.online = out / "online"
        threading.Thread(target=server.serve_forever, daemon=True).start()
        env = dict(os.environ, XDG_DATA_HOME=str(out), XDG_CACHE_HOME=str(out), XDG_CONFIG_HOME=str(out),
                   PLAYER_FILM=str(movie), PLAYER_SECOND=str(second), PLAYER_DURATION="7200",
                   PLAYER_LOOPBACK=f"http://127.0.0.1:{server.server_port}/film.mp4",
                   PLAYER_ONLINE=str(server.online))
        cmd = [args.engine, "--resolution", "320x180" if drift else "640x360", "--max-fps",
               "48" if drift else "72", "--disable-vsync", "--audio-driver", "Dummy",
               "--xr-mode", "off", "--path", args.app, "--script", f"res://tests/test_{case}.gd",
               "--", "--no-save", "--env=void"]
        target = out / "log"
        with target.open("wb") as dest:
            try:
                code = subprocess.run(cmd, env=env, stdout=dest, stderr=subprocess.STDOUT,
                                      timeout=8600 if drift else 300).returncode
            except subprocess.TimeoutExpired:
                code = None
        server.shutdown()
    log = target.read_text(encoding="utf-8", errors="replace")
    reason = verdict(case, code, log)
    marker = "AV drift " if drift else "RELEASE "
    result = next((json.loads(line[len(marker):]) for line in log.splitlines() if line.startswith(marker)), None)
    flags = []
    if result:
        result["cache"] = "reused" if args.warm_from else "fresh"
        if not drift:
            flags = result["review"] = review(result)
        (out / "metrics.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    if reason or not result:
        raise SystemExit(reason or "Missing metrics")
    print(out / "metrics.json")
    for flag in flags:
        print("REVIEW", flag)
    if flags and args.enforce:
        raise SystemExit("Desktop budget exceeded")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine")
    parser.add_argument("--app", default="app")
    parser.add_argument("--output", type=Path, default=Path("build/out/release-measurements"))
    parser.add_argument("--drift", action="store_true")
    parser.add_argument("--warm-from", type=Path, help="run directory whose renderer caches to reuse")
    parser.add_argument("--enforce", action="store_true", help="also fail on timing and memory warnings")
    options = parser.parse_args()
    options.output.mkdir(parents=True, exist_ok=True)
    measure(options, options.output.resolve())
