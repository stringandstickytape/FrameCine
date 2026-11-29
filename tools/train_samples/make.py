"""The railway rooms' recorded sounds (app/environments/sounds/, docs/environments/sound.md "Recorded beds").

Cuts, filters and loops lengths of five CC0 recordings from BigSoundBank.com (each page says "License CC0 (public
domain)"; the authors are named in app/environments/CREDITS.md):
  0635  a train's carriage at speed, inside     https://bigsoundbank.com/eurostar-car-s0635.html
  0636  the same carriage in a long tunnel      https://bigsoundbank.com/eurostar-car-in-a-tunnel-s0636.html
  2727  a train's carriage: a stop at a station https://bigsoundbank.com/train-car-s2727.html
  2846  a train's horn, 100 m off               https://bigsoundbank.com/train-horn-2-s2846.html
  3343  a train's door: its beeps, its closing  https://bigsoundbank.com/train-door-beeps-s3343.html
Get them as https://bigsoundbank.com/UPLOAD/bwf-en/<number>.wav (0635, 0636) and
https://bigsoundbank.com/UPLOAD/flac/<number>.flac (the others) into a folder, then:
  python tools/train_samples/make.py <that folder> app/environments/sounds
Needs ffmpeg, numpy and scipy. Each file: mono 16-bit PCM with a plain header (env_synth.gd _recorded() reads no
other), at the app's reference level (-20 dBFS RMS; a one-shot's loudest second). A loop's level is held even over
its length and its end is faded into its start; a one-shot is faded in and out.
"""
import glob, subprocess, sys, wave
import numpy as np
from scipy import signal

SRC, OUT = sys.argv[1], sys.argv[2]
RATE = 24000
# name: (recording, from s, seconds, high-pass Hz, low-pass Hz)
LOOPS = {
    # At speed: the steadiest stretch, the rush and rumble with no wheel beat.
    "train_running": ("0635", 12.0, 40.0, 30.0, 9000.0),
    # In a tunnel: the same carriage, the roar closed in.
    "train_tunnel": ("0636", 96.0, 40.0, 30.0, 9000.0),
    # Standing at a platform: the quiet of the carriage, its ventilation.
    "train_idle": ("2727", 66.0, 40.0, 40.0, 8000.0),
}
# name: (recording, from s, seconds, high-pass Hz, low-pass Hz)
SHOTS = {
    # The horn before a tunnel: from outside and far off, cut to what a carriage's body lets through.
    "train_horn": ("2846", 0.0, 4.6, 80.0, 3200.0),
    # The doors before the train leaves: from the platform, cut to what is heard from a seat down the carriage.
    "train_doors": ("3343", 0.0, 6.8, 120.0, 4200.0),
}
FADE = 1.5


def read(rec, start, seconds):
    paths = glob.glob(f"{SRC}/*{rec}.*")
    if not paths:
        sys.exit(f"no recording {rec} in {SRC}")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(start), "-t", str(seconds), "-i", paths[0], "-ac", "1",
            "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def band(x, hp, lp):
    x = signal.sosfiltfilt(signal.butter(2, hp, "highpass", fs=RATE, output="sos"), x)
    return signal.sosfiltfilt(signal.butter(4, lp, "lowpass", fs=RATE, output="sos"), x)


def write(name, x):
    # At the app's reference level (env_synth.gd REFERENCE_DB: -20 dBFS RMS, a one-shot's loudest second), the peak
    # no higher than -1 dBFS.
    sec = signal.fftconvolve(x * x, np.ones(RATE) / RATE, mode="valid") if len(x) > RATE else np.array([(x * x).mean()])
    loud = np.sqrt(max(sec.max() if name in SHOTS else (x * x).mean(), 1e-12))
    x = x * min(10.0 ** (-20.5 / 20.0) / loud, 10.0 ** (-1.0 / 20.0) / np.abs(x).max())
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767.0).astype("<i2").tobytes())
    rms = 20 * np.log10(np.sqrt((x ** 2).mean()))
    print(f"{name}: {len(x) / RATE:.1f} s at {RATE} Hz, RMS {rms:.1f} dBFS, {len(x) * 2 / 1e6:.2f} MB")


for name, (rec, start, seconds, hp, lp) in LOOPS.items():
    x = band(read(rec, start, seconds + FADE), hp, lp)
    # Hold the level even: divide by the RMS over 6 s either side.
    win = int(RATE * 6.0)
    env = np.sqrt(np.maximum(signal.fftconvolve(x * x, np.ones(win) / win, mode="same"), 1e-12))
    edge = np.sqrt(np.maximum(signal.fftconvolve(np.ones(len(x)), np.ones(win) / win, mode="same"), 1e-9))
    x = x / np.maximum(env / edge, 1e-6)
    n, f = int(RATE * seconds), int(RATE * FADE)
    t = np.linspace(0.0, np.pi / 2.0, f)
    loop = x[:n].copy()
    loop[:f] = x[:f] * np.sin(t) + x[n:n + f] * np.cos(t)
    write(name, loop)
for name, (rec, start, seconds, hp, lp) in SHOTS.items():
    x = band(read(rec, start, seconds), hp, lp)
    a, b = int(RATE * 0.03), int(RATE * 0.5)
    x[:a] *= np.linspace(0.0, 1.0, a)
    x[-b:] *= np.linspace(1.0, 0.0, b)
    write(name, x)
