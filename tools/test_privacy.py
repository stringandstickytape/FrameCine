"""Run a real sequence of launches without reading or modifying the viewer's profile."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def run(engine, app):
    with tempfile.TemporaryDirectory(prefix="framecine-privacy-") as tmp:
        env = dict(os.environ, PRIVACY_PROFILE=tmp, HOME=tmp, XDG_DATA_HOME=tmp + "/data",
                   XDG_CACHE_HOME=tmp + "/cache", XDG_CONFIG_HOME=tmp + "/config")
        for phase in ("seed", "private", "guest", "switch", "verify"):
            args = [engine, "--headless", "--xr-mode", "off", "--path", app,
                    "--script", "res://tests/test_privacy.gd", "--", "--env=void"]
            if phase in ("private", "guest"):
                args.append("--" + phase)
            result = subprocess.run(args, env=dict(env, PRIVACY_PHASE=phase),
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
            log = result.stdout.decode("utf-8", "replace")
            if (result.returncode or "SCRIPT ERROR" in log or "test_privacy: " + phase not in log
                    or "temporary-canary" in log or (phase != "verify" and "stub://flat_sbs" in log)):
                print(log)
                raise SystemExit("Privacy test failed during " + phase)
            print(next(line for line in log.splitlines() if line.startswith("test_privacy:")), flush=True)
            for file in Path(tmp, "data").rglob("*"):
                if file.is_file() and b"temporary-canary" in file.read_bytes():
                    raise SystemExit("Temporary data left on disk in " + file.name)


if __name__ == "__main__":
    run(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "app")
