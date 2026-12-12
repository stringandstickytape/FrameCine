#!/usr/bin/env python3
"""Exercise the real playback monitor with a temporary film and a stalled LAN read.

Run under Xvfb or on a Linux desktop with FFmpeg and the player engine.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Thread
import time


def run(engine, directory):
    film = directory / "film.mp4"
    subprocess.run([
        "ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=24",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000",
        "-t", "24", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p",
        "-g", "24", "-c:a", "aac", "-movflags", "+faststart", film,
    ], check=True)
    data = film.read_bytes()

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path != "/film.mp4":
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "video/mp4")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            # Deliver roughly six seconds, let both queues drain, then recover.
            split = len(data) // 4
            self.wfile.write(data[:split])
            time.sleep(12)
            self.wfile.write(data[split:])

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            env = dict(os.environ, HEALTH_CLIP=str(film),
                       HEALTH_URL=f"http://127.0.0.1:{server.server_port}/film.mp4",
                       XDG_DATA_HOME=str(directory / "data"), XDG_CACHE_HOME=str(directory / "cache"),
                       XDG_CONFIG_HOME=str(directory / "config"))
            result = subprocess.run([
                engine, "--resolution", "640x360", "--disable-vsync", "--xr-mode", "off",
                "--audio-driver", "Dummy", "--path", str(Path(__file__).resolve().parents[1] / "app"),
                "--script", "res://tests/test_playback_health.gd", "--", "--no-save",
            ], env=env, timeout=300)
            return result.returncode
        finally:
            server.shutdown()


if __name__ == "__main__":
    with TemporaryDirectory(prefix="framecine-health-") as tmp:
        sys.exit(run(sys.argv[1], Path(tmp)))
