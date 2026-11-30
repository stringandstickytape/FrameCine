"""The railway rooms' recorded sounds (app/environments/sounds/, docs/environments/sound.md "Recorded beds").

Cuts, filters and loops lengths of CC0 and public-domain recordings (the authors are named in
app/environments/CREDITS.md). Each page states its licence: Freesound "Creative Commons 0", Wikimedia Commons
{{CC-Zero}}, BigSoundBank.com "License CC0 (public domain)".
  189701  a regional train's empty carriage at speed       https://freesound.org/people/felix.blume/sounds/189701/
  stuk    wheels knocking over rail joints, from a carriage
          https://commons.wikimedia.org/wiki/File:Стук_колёс_поезда.ogg
  753796  a train through a tunnel, from a seat (binaural)  https://freesound.org/people/Sadiquecat/sounds/753796/
  556395  a train standing at a station, inside            https://freesound.org/people/Anya_Media/sounds/556395/
  2846    a train's horn, 100 m off                         https://bigsoundbank.com/train-horn-2-s2846.html
  3343    a train's door: its beeps, its closing            https://bigsoundbank.com/train-door-beeps-s3343.html
(train_knock, one wheel over one rail joint, is the mean of the knocks in "stuk".)
Get them into a folder, each file's name holding its key above (Freesound's without a login is the page's
"-hq.ogg" preview, https://cdn.freesound.org/previews/<first three digits>/<number>_<user>-hq.ogg; BigSoundBank's
https://bigsoundbank.com/UPLOAD/flac/<number>.flac), then:
  python tools/train_samples/make.py <that folder> app/environments/sounds
Needs ffmpeg, numpy and scipy. Each file: mono 16-bit PCM with a plain header (env_synth.gd _recorded() reads no
other), at the app's reference level (-20 dBFS RMS; a one-shot's loudest second). A loop's level is held even over
its length and its end is faded into its start; a one-shot is faded in and out. The lengths were chosen blind, by
measure (no speech-like modulation of the 300-3400 Hz band, a steady level); the first set (2026-11-29, a
high-speed train's carriage and a stop with people talking) was judged bad by ear and replaced on 2026-11-30.
"""
import glob, subprocess, sys, wave
import numpy as np
from scipy import signal

SRC, OUT = sys.argv[1], sys.argv[2]
RATE = 24000
# name: (recording, from s, seconds, high-pass Hz, low-pass Hz)
LOOPS = {
    # At speed: an empty carriage, the rush and rumble of the ride.
    "train_running": ("189701", 1.0, 38.0, 30.0, 9000.0),
    # The wheels over the rail joints: the knock of each pair of axles.
    "train_wheels": ("stuk", 2.0, 36.0, 60.0, 9000.0),
    # In a tunnel: the roar closed in.
    "train_tunnel": ("753796", 19.5, 20.0, 30.0, 9000.0),
    # Standing at a platform: the quiet of the carriage, its ventilation.
    "train_idle": ("556395", 188.0, 38.0, 40.0, 8000.0),
}
# The loops whose length is trimmed (by up to a second and a half) so that the end falls on the beat of the start.
ON_THE_BEAT = ["train_wheels"]
# name: (recording, from s, seconds, high-pass Hz, low-pass Hz)
SHOTS = {
    # The horn before a tunnel: from outside and far off, cut to what a carriage's body lets through.
    "train_horn": ("2846", 0.0, 4.6, 80.0, 3200.0),
    # The doors before the train leaves: from the platform, cut to what is heard from a seat down the carriage.
    "train_doors": ("3343", 0.0, 6.8, 120.0, 4200.0),
}
FADE = 1.5
# One wheel's knock over a rail joint: the mean of every knock that begins a group in the first 95 s of the wheels'
# recording, lined up on their peaks (what is not the knock, the carriage's rumble, averages away). The railway
# plays it once for each axle over each joint, so the beat follows the train's speed (hillroad_rail.gd).
KNOCK = ("train_knock", "stuk", 2.0, 95.0, 0.02, 0.20)


def read(rec, start, seconds):
    paths = glob.glob(f"{SRC}/*{rec}*")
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
    x = band(read(rec, start, seconds + 2.0 * FADE), hp, lp)
    # Hold the level even: divide by the RMS over 6 s either side.
    win = int(RATE * 6.0)
    env = np.sqrt(np.maximum(signal.fftconvolve(x * x, np.ones(win) / win, mode="same"), 1e-12))
    edge = np.sqrt(np.maximum(signal.fftconvolve(np.ones(len(x)), np.ones(win) / win, mode="same"), 1e-9))
    x = x / np.maximum(env / edge, 1e-6)
    n, f = int(RATE * seconds), int(RATE * FADE)
    if name in ON_THE_BEAT:
        # The length at which the knocks after the end best match the knocks at the start.
        e = np.abs(signal.hilbert(x))
        e = signal.sosfiltfilt(signal.butter(2, 30.0, "lowpass", fs=RATE, output="sos"), e)[::40]
        head = e[:f // 40 * 2] - e[:f // 40 * 2].mean()
        best = max(range(n // 40 - f // 40, n // 40 + 1), key=lambda k: float(np.dot(head, e[k:k + len(head)] - e[k:k + len(head)].mean())))
        n = best * 40
    t = np.linspace(0.0, np.pi / 2.0, f)
    loop = x[:n].copy()
    loop[:f] = x[:f] * np.sin(t) + x[n:n + f] * np.cos(t)
    write(name, loop)
name, rec, start, seconds, before, after = KNOCK
x = read(rec, start, seconds)
env = np.abs(signal.hilbert(band(x, 200.0, 4000.0)))
env = signal.sosfiltfilt(signal.butter(2, 60.0, "lowpass", fs=RATE, output="sos"), env)
slow = signal.sosfiltfilt(signal.butter(2, 1.0, "lowpass", fs=RATE, output="sos"), env)
peaks, _ = signal.find_peaks(env / np.maximum(slow, 1e-9), height=1.8, distance=int(0.05 * RATE))
firsts = [p for i, p in enumerate(peaks) if (i == 0 or p - peaks[i - 1] > 0.3 * RATE) and p > RATE and p + RATE < len(x)]
a, b = int(before * RATE), int(after * RATE)
knock = band(np.stack([x[p - a:p + b] for p in firsts]).mean(axis=0), 90.0, 7000.0)
knock[:a // 2] *= np.linspace(0.0, 1.0, a // 2)
tail = int(0.12 * RATE)
knock[-tail:] *= np.linspace(1.0, 0.0, tail) ** 2
SHOTS[name] = None
print(f"{name}: the mean of {len(firsts)} knocks")
write(name, knock)
del SHOTS[name]
for name, (rec, start, seconds, hp, lp) in SHOTS.items():
    x = band(read(rec, start, seconds), hp, lp)
    a, b = int(RATE * 0.03), int(RATE * 0.5)
    x[:a] *= np.linspace(0.0, 1.0, a)
    x[-b:] *= np.linspace(1.0, 0.0, b)
    write(name, x)
