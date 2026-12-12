"""Run isolated player regressions. A successful process alone is insufficient."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time

SUITES = {
    "desktop": ("pane", "playback_session", "playback_repairs", "features", "ui"),
    "engine": ("gapless", "crossfade", "pip"),
    "snapshots": ("tablet_snapshots",),
    "soak": ("switches",),
    "audio": ("env_sound_bed",),
}
TITLES = {"pane": "Pane test", "ui": "UI input test"}
ERROR = re.compile(r"SCRIPT ERROR|Parse Error:|Compile Error:|Failed to load script|"
                   r"^FAIL(?:\b|ED)|^SKIP\b|^ERROR: .*resources still in use at exit|"
                   r"^ERROR: .*\.gd\b|^ERROR: .*crash", re.M | re.I)


def verdict(case, status, log):
    if status is None:
        return "timeout"
    problem = ERROR.search(log)
    if problem:
        return log[problem.start():].splitlines()[0][:220]
    if status:
        return f"exit {status}"
    title = re.escape(TITLES.get(case, "test_" + case))
    summary = rf"^{title}: [1-9]\d* (?:checks, (?:all passed|0 failures)|passed, 0 failed)\s*$"
    if not re.search(summary, log, re.M):
        return "missing successful completion summary"
    return ""


def run(args, case, out):
    command = [args.engine, "--xr-mode", "off", "--path", args.app, "--audio-driver", "Dummy"]
    if args.suite in ("engine", "snapshots"):
        command += ["--resolution", "640x360", "--disable-vsync"]
    else:
        command += ["--headless"]
    if case != "ui":
        command += ["--script", f"res://tests/test_{case}.gd"]
    command += ["--", "--no-save"]
    if case == "ui":
        command.append("--ui-test")
    target = out / (case + ".log")
    start = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="framecine-") as tmp:
        env = dict(os.environ, APPDATA=tmp, LOCALAPPDATA=tmp, XDG_DATA_HOME=tmp,
                   XDG_CACHE_HOME=tmp, XDG_CONFIG_HOME=tmp, PLAYER_SNAPSHOTS=str(out),
                   PLAYER_SWITCHES=str(args.switches))
        # Fork media fixtures live below HOME. The other suites use temporary homes.
        if args.suite != "engine":
            env.update(HOME=tmp, USERPROFILE=tmp)
        with target.open("wb") as dest:
            try:
                status = subprocess.run(command, env=env, stdout=dest, stderr=subprocess.STDOUT,
                                        timeout=args.timeout).returncode
            except subprocess.TimeoutExpired:
                status = None
    log = target.read_text(encoding="utf-8", errors="replace")
    reason = verdict(case, status, log)
    if not reason and case == "tablet_snapshots":
        if any(not (out / (name + ".png")).is_file() for name in ("quick", "picture", "privacy")):
            reason = "missing tablet capture"
    summary = next((line for line in log.splitlines() if line.startswith(
        TITLES.get(case, "test_" + case) + ":")), "")
    print(f"{case} {time.monotonic() - start:.1f}s {reason or summary}", flush=True)
    return not reason


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine")
    parser.add_argument("suite", choices=SUITES)
    parser.add_argument("--app", default="app")
    parser.add_argument("--output", type=Path, default=Path("build/out/player-tests"))
    parser.add_argument("--timeout", type=int, help="per case in seconds")
    parser.add_argument("--switches", type=int, default=100)
    args = parser.parse_args()
    if args.timeout is None:
        args.timeout = {"audio": 7200, "soak": 1800}.get(args.suite, 480)
    if args.timeout < 1 or args.switches < 1:
        parser.error("switches and timeout must be positive")
    args.output.mkdir(exist_ok=True, parents=True)
    out = Path(tempfile.mkdtemp(prefix=args.suite + "-", dir=args.output)).resolve()
    print(out, flush=True)
    results = [run(args, case, out) for case in SUITES[args.suite]]
    return int(not all(results))


if __name__ == "__main__":
    raise SystemExit(main())
