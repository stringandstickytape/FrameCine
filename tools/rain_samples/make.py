"""The M1 room's rain loops (app/environments/sounds/, docs/environments/sound.md "Recorded beds").

Cuts, filters and loops three lengths of two CC0 recordings by Joseph Sardin (BigSoundBank.com):
  1293  rain on a car roof, recorded inside  https://bigsoundbank.com/rain-on-car-roof-s1293.html
  1019  summer rain on a terrace             (sound 1019 on the same site)
Get each as https://bigsoundbank.com/UPLOAD/flac/<number>.flac into a folder, then:
  python tools/rain_samples/make.py <folder with 1293.flac and 1019.flac> app/environments/sounds
Needs ffmpeg, numpy and scipy. Each loop: mono 16-bit PCM with a plain header (env_synth.gd _recorded() reads no
other), its level held even over its length, its end faded into its start, its peak at most -1 dBFS and RMS at most -20 dBFS.
"""
import subprocess, sys, wave
import numpy as np
from scipy import signal

SRC, OUT = sys.argv[1], sys.argv[2]
# name: (recording, from s, seconds, rate, high-pass Hz, low-pass Hz)
LOOPS = {
    # On the roof: hard rain on a car's steel roof, heard from inside.
    "rain_panel": ("1293", 4.0, 44.0, 24000, 50.0, 8000.0),
    # On the glass in hard rain: the terrace's rain at its heaviest.
    "rain_hard": ("1019", 1.0, 44.0, 24000, 200.0, 7500.0),
    # On the glass in light rain: the same shower as it eases.
    "rain_soft": ("1019", 112.0, 40.0, 24000, 300.0, 8000.0),
}
FADE = 1.5

for name, (rec, start, seconds, rate, hp, lp) in LOOPS.items():
    raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(start), "-t", str(seconds + FADE), "-i",
            f"{SRC}/{rec}.flac", "-ac", "1", "-ar", str(rate), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    x = signal.sosfiltfilt(signal.butter(2, hp, "highpass", fs=rate, output="sos"), x)
    x = signal.sosfiltfilt(signal.butter(4, lp, "lowpass", fs=rate, output="sos"), x)
    # Hold the level even: divide by the RMS over 6 s either side.
    win = int(rate * 6.0)
    env = np.sqrt(np.maximum(signal.fftconvolve(x * x, np.ones(win) / win, mode="same"), 1e-12))
    edge = np.sqrt(np.maximum(signal.fftconvolve(np.ones(len(x)), np.ones(win) / win, mode="same"), 1e-9))
    x = x / np.maximum(env / edge, 1e-6)
    n, f = int(rate * seconds), int(rate * FADE)
    t = np.linspace(0.0, np.pi / 2.0, f)
    loop = x[:n].copy()
    loop[:f] = x[:f] * np.sin(t) + x[n:n + f] * np.cos(t)
    # Keep both the peak ceiling and EnvSynth.REFERENCE_DB for direct cue playback.
    loop *= min(10.0 ** (-1.0 / 20.0) / np.abs(loop).max(), 0.1 / np.sqrt((loop ** 2).mean()))
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes((loop * 32767.0).astype("<i2").tobytes())
    rms = 20 * np.log10(np.sqrt((loop ** 2).mean()))
    print(f"{name}: {seconds:.0f} s at {rate} Hz, RMS {rms:.1f} dBFS, {n * 2 / 1e6:.2f} MB")
