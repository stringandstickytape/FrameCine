"""The recorded sounds of the journeys that never were (app/environments/sounds/, docs/environments/sound.md
"Recorded beds", docs/fantasy-journeys-ideas.md "Sounds").

Cuts, filters and loops lengths of CC0 recordings (the authors are named in app/environments/CREDITS.md). Each
page states its licence: Freesound "Creative Commons 0".
  378725  leaves rustling in the wind, close                 https://freesound.org/people/lunchmoney/sounds/378725/
  848978  wind rustling the leaves of one tree               https://freesound.org/people/gsparrysound/sounds/848978/
  644684  a wind chime in a light wind                       https://freesound.org/people/Cigaro30/sounds/644684/
  640542  waves on rocks                                     https://freesound.org/people/richwise/sounds/640542/
  838025  water lapping at a concrete pier                   https://freesound.org/people/bruno.auzet/sounds/838025/
  390202  one stroke of a bell                               https://freesound.org/people/ganapataye/sounds/390202/
  570994  a night chorus of crickets in a field              https://freesound.org/people/TRP/sounds/570994/
  797666  wind round a mountain cabin                        https://freesound.org/people/HenKonen/sounds/797666/
  (760049, a great bell by ManDaKi, and 645863, crickets by BonnyOrbit, were measured and not used)

  python tools/journey_samples/make.py fetch <a folder>      gets each page, checks that it says Creative Commons 0,
                                                             and saves its preview (<number>.mp3) in the folder
  python tools/journey_samples/make.py measure <a folder>    prints, for each recording, how steady it is and where
                                                             its steadiest length begins (the lengths were chosen
                                                             by this measure, blind: judge them by ear)
  python tools/journey_samples/make.py cut <a folder> app/environments/sounds

Needs ffmpeg, numpy and scipy. Each file: mono 16-bit PCM with a plain header (env_synth.gd _recorded() reads no
other), at the app's reference level (-20 dBFS RMS; a one-shot's loudest second). A loop's level is held even over
its length and its end is faded into its start; a one-shot is faded in and out (tools/train_samples/make.py does the
same for the railway's).
"""
import glob
import os
import re
import subprocess
import sys
import time
import urllib.request
import wave

import numpy as np
from scipy import signal

RATE = 24000
# number: the page (the author's name is in it)
PAGES = {
    "378725": "https://freesound.org/people/lunchmoney/sounds/378725/",
    "848978": "https://freesound.org/people/gsparrysound/sounds/848978/",
    "644684": "https://freesound.org/people/Cigaro30/sounds/644684/",
    "640542": "https://freesound.org/people/richwise/sounds/640542/",
    "838025": "https://freesound.org/people/bruno.auzet/sounds/838025/",
    "390202": "https://freesound.org/people/ganapataye/sounds/390202/",
    "570994": "https://freesound.org/people/TRP/sounds/570994/",
    "797666": "https://freesound.org/people/HenKonen/sounds/797666/",
    "819768": "https://freesound.org/people/pepasystem/sounds/819768/",
    "566147": "https://freesound.org/people/jakubp.jp/sounds/566147/",
    "816644": "https://freesound.org/people/maucigo/sounds/816644/",
    "667575": "https://freesound.org/people/Yoyodaman234/sounds/667575/",
    "737896": "https://freesound.org/people/Vrymaa/sounds/737896/",
    "818918": "https://freesound.org/people/mentos987/sounds/818918/",
    "745208": "https://freesound.org/people/Patrick_Corra/sounds/745208/",
    "864872": "https://freesound.org/people/sound368/sounds/864872/",
    "735744": "https://freesound.org/people/Vrymaa/sounds/735744/",
    "504641": "https://freesound.org/people/Fission9/sounds/504641/",
    "193822": "https://freesound.org/people/jhumbucker/sounds/193822/",
    "171945": "https://freesound.org/people/RebekahDay/sounds/171945/",
    "797574": "https://freesound.org/people/Vrymaa/sounds/797574/",
    "108249": "https://freesound.org/people/Nick-Nac/sounds/108249/",
    "579250": "https://freesound.org/people/Danjocross/sounds/579250/",
    "770032": "https://freesound.org/people/Vrymaa/sounds/770032/",
    "484391": "https://freesound.org/people/ktandry/sounds/484391/",
    "315966": "https://freesound.org/people/MarekWojtaszek/sounds/315966/",
    "827927": "https://freesound.org/people/nicotep/sounds/827927/",
    "851794": "https://freesound.org/people/bruno.auzet/sounds/851794/",
    "618013": "https://freesound.org/people/Jim-Bretherick/sounds/618013/",
    "474850": "https://freesound.org/people/Fission9/sounds/474850/",
    "459392": "https://freesound.org/people/SamuelGremaud/sounds/459392/",
    "825476": "https://freesound.org/people/Filmscore/sounds/825476/",
    "539790": "https://freesound.org/people/denkmal/sounds/539790/",
    "676675": "https://freesound.org/people/felix.blume/sounds/676675/",
    "829207": "https://freesound.org/people/bruno.auzet/sounds/829207/",
    "723696": "https://freesound.org/people/HECKFRICKER/sounds/723696/",
    "453496": "https://freesound.org/people/kyles/sounds/453496/",
    "529670": "https://freesound.org/people/bruno.auzet/sounds/529670/",
    "647661": "https://freesound.org/people/ValentinPetiteau/sounds/647661/",
}
# name: (recording, from s, seconds, high-pass Hz, low-pass Hz)
LOOPS = {
    "meadow_ground": ("529670", 142.5, 30.0, 150.0, 10000.0),
    "neon_buzz": ("453496", 60.0, 28.0, 80.0, 10000.0),
    "city_night": ("723696", 126.0, 30.0, 40.0, 8000.0),
    "harbour_gulls": ("829207", 45.5, 30.0, 200.0, 9000.0),
    "jungle_morning": ("676675", 99.5, 30.0, 100.0, 10000.0),
    "cicadas": ("539790", 17.0, 28.0, 300.0, 11000.0),
    "buoy_surf": ("825476", 0.5, 30.0, 60.0, 8000.0),
    "fire_crackle": ("459392", 0.5, 26.0, 200.0, 10000.0),
    "lava_bubble": ("618013", 62.5, 30.0, 40.0, 6000.0),
    "habitat_air": ("851794", 6.5, 30.0, 40.0, 6000.0),
    "turbine_hum": ("827927", 74.0, 30.0, 40.0, 5000.0),
    "lavender_bees": ("315966", 60.5, 30.0, 150.0, 9000.0),
    "desert_wind": ("579250", 20.5, 30.0, 60.0, 7000.0),
    # Autumn leaves in a light wind, heard through a car's glass.
    "leaves_rustle": ("378725", 4.5, 28.0, 180.0, 7000.0),
    # A wind chime at a halt, some way off.
    "wind_chimes": ("644684", 0.5, 16.0, 300.0, 9000.0),
    # The sea on rocks under a sea wall, heard through a carriage's glass.
    "sea_wall_waves": ("640542", 130.0, 30.0, 70.0, 6000.0),
    # Water lapping at a pier: a train stood at a halt by the sea.
    "harbour_lap": ("838025", 29.5, 28.0, 150.0, 8000.0),
    # A thick chorus of crickets in a field at night.
    "night_crickets": ("570994", 110.5, 28.0, 400.0, 10000.0),
    # A steady wind round a mountain cabin: a high pass, the air over a sea of cloud.
    "mountain_wind": ("797666", 16.0, 30.0, 60.0, 5000.0),
    # A brook over stones: a river valley's water, heard through a carriage's glass.
    "valley_brook": ("819768", 16.0, 30.0, 120.0, 8000.0),
    # Birds in the country on a morning in early spring.
    "spring_birds": ("566147", 14.0, 30.0, 300.0, 10000.0),
    # A nightingale: a spring night.
    "nightingale": ("816644", 32.5, 30.0, 400.0, 10000.0),
    # Wind in bamboo leaves.
    "bamboo_wind": ("667575", 8.0, 30.0, 150.0, 8000.0),
    # A frozen lake's ice fracturing, far and near.
    "lake_ice": ("737896", 20.0, 30.0, 50.0, 9000.0),
    # A tawny owl hooting in a wood at night.
    "owl_hoots": ("745208", 4.0, 30.0, 150.0, 6000.0),
    # Under water: a soft close ambience, and the deep sea's.
    "undersea": ("504641", 12.0, 30.0, 40.0, 5000.0),
    "deep_sea": ("193822", 48.0, 30.0, 30.0, 4000.0),
    # A pendulum clock's tick.
    "clock_tick": ("797574", 0.0, 30.0, 120.0, 9000.0),
}
SHOTS = {
    # A gust through a tree: the leaves all at once, then quiet.
    "leaf_gust": ("848978", 19.5, 8.0, 160.0, 7000.0),
    # A whale's low song across the deep.
    "whale_song": ("171945", 1.5, 13.0, 30.0, 4000.0),
}
# A struck thing: no fade in (its first 5 ms only), a long fade out.
STRIKES = {
    "bumblebee_pass": ("647661", 3.0, 5.0, 100.0, 9000.0),
    "sleigh_bells": ("484391", 5.5, 12.0, 300.0, 10000.0),
    "hawk_cry": ("770032", 0.0, 8.0, 400.0, 9000.0),
    # One stroke of a bell at a halt, and its ring.
    "halt_bell": ("390202", 0.0, 9.0, 120.0, 9000.0),
    # A clock's bell chiming the hour.
    "tower_chime": ("108249", 0.5, 16.0, 100.0, 9000.0),
}
FADE = 1.5


def fetch(folder):
    os.makedirs(folder, exist_ok=True)
    for number, page in PAGES.items():
        if os.path.exists(os.path.join(folder, number + ".mp3")):
            continue  # (the site refuses many requests in a row: what is here is not asked for again)
        time.sleep(8.0)
        req = urllib.request.Request(page, headers={"User-Agent": "Mozilla/5.0"})
        html = urllib.request.urlopen(req, timeout=60).read().decode("utf-8", "replace")
        if "creativecommons.org/publicdomain/zero/1.0/" not in html or "Creative Commons 0" not in html:
            sys.exit("%s does not say Creative Commons 0: not taken" % page)
        m = re.search(r"https://cdn\.freesound\.org/previews/\d+/%s_\d+-hq\.mp3" % number, html)
        if not m:
            sys.exit("%s: no preview found" % page)
        out = os.path.join(folder, number + ".mp3")
        req = urllib.request.Request(m.group(0), headers={"User-Agent": "Mozilla/5.0"})
        with open(out, "wb") as f:
            f.write(urllib.request.urlopen(req, timeout=120).read())
        print("%s: Creative Commons 0, %d kB" % (page, os.path.getsize(out) // 1024))


def read(src, rec, start, seconds):
    paths = glob.glob(os.path.join(src, "*%s*" % rec))
    if not paths:
        sys.exit("no recording %s in %s" % (rec, src))
    cmd = ["ffmpeg", "-v", "error", "-ss", str(start)]
    if seconds > 0.0:
        cmd += ["-t", str(seconds)]
    cmd += ["-i", paths[0], "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def band(x, hp, lp):
    x = signal.sosfiltfilt(signal.butter(2, hp, "highpass", fs=RATE, output="sos"), x)
    return signal.sosfiltfilt(signal.butter(4, lp, "lowpass", fs=RATE, output="sos"), x)


def measure(src):
    """How steady each recording is (the level's spread over half seconds, dB), how much its 300-3400 Hz band
    moves at the rate of speech (2-8 Hz; under 0.25 is not a voice), and where its steadiest 30 s begins."""
    for rec in PAGES:
        x = read(src, rec, 0.0, 0.0)
        hop = RATE // 2
        lev = np.array([20 * np.log10(np.sqrt((x[i:i + hop] ** 2).mean()) + 1e-9) for i in range(0, len(x) - hop, hop)])
        sp = np.abs(signal.hilbert(band(x, 300.0, 3400.0)))
        sp = signal.sosfiltfilt(signal.butter(2, 20.0, "lowpass", fs=RATE, output="sos"), sp)[::240]
        mod = signal.sosfiltfilt(signal.butter(2, [2.0, 8.0], "bandpass", fs=100, output="sos"), sp)
        want = min(60, len(lev))
        best = min(range(0, len(lev) - want + 1), key=lambda k: lev[k:k + want].std()) if len(lev) > want else 0
        print("%s: loudest half second at %.1f s; over -20 dB of it from %.1f s to %.1f s" % (
            rec, lev.argmax() / 2.0, np.nonzero(lev > lev.max() - 20.0)[0][0] / 2.0, np.nonzero(lev > lev.max() - 20.0)[0][-1] / 2.0))
        print("%s: %.0f s, level spread %.1f dB (steadiest 30 s from %.1f s: %.1f dB), speech-rate movement %.2f"
              % (rec, len(x) / RATE, lev.std(), best / 2.0, lev[best:best + want].std(), mod.std() / (sp.mean() + 1e-9)))


def write(out, name, x, shot):
    sec = signal.fftconvolve(x * x, np.ones(RATE) / RATE, mode="valid") if len(x) > RATE else np.array([(x * x).mean()])
    loud = np.sqrt(max(sec.max() if shot else (x * x).mean(), 1e-12))
    x = x * min(10.0 ** (-20.5 / 20.0) / loud, 10.0 ** (-1.0 / 20.0) / np.abs(x).max())
    with wave.open(os.path.join(out, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767.0).astype("<i2").tobytes())
    rms = 20 * np.log10(np.sqrt((x ** 2).mean()))
    print("%s: %.1f s at %d Hz, RMS %.1f dBFS, %.2f MB" % (name, len(x) / RATE, RATE, rms, len(x) * 2 / 1e6))


def cut(src, out):
    for name, (rec, start, seconds, hp, lp) in LOOPS.items():
        x = band(read(src, rec, start, seconds + 2.0 * FADE), hp, lp)
        if len(x) < RATE * (seconds + FADE):
            sys.exit("%s: recording %s is shorter than %s s from %s s" % (name, rec, seconds, start))
        # Hold the level even: divide by the RMS over 6 s either side.
        win = int(RATE * 6.0)
        env = np.sqrt(np.maximum(signal.fftconvolve(x * x, np.ones(win) / win, mode="same"), 1e-12))
        edge = np.sqrt(np.maximum(signal.fftconvolve(np.ones(len(x)), np.ones(win) / win, mode="same"), 1e-9))
        x = x / np.maximum(env / edge, 1e-6)
        n, f = int(RATE * seconds), int(RATE * FADE)
        f = min(f, len(x) - n)
        t = np.linspace(0.0, np.pi / 2.0, f)
        loop = x[:n].copy()
        loop[:f] = x[:f] * np.sin(t) + x[n:n + f] * np.cos(t)
        write(out, name, loop, False)
    for name, (rec, start, seconds, hp, lp) in SHOTS.items():
        x = band(read(src, rec, start, seconds), hp, lp)
        a, b = int(RATE * 0.8), int(RATE * 2.0)
        x[:a] *= np.linspace(0.0, 1.0, a) ** 2
        x[-b:] *= np.linspace(1.0, 0.0, b) ** 2
        write(out, name, x, True)
    for name, (rec, start, seconds, hp, lp) in STRIKES.items():
        x = band(read(src, rec, start, seconds), hp, lp)
        a, b = int(RATE * 0.005), int(RATE * 3.0)
        x[:a] *= np.linspace(0.0, 1.0, a)
        x[-b:] *= np.linspace(1.0, 0.0, b) ** 2
        write(out, name, x, True)


if __name__ == "__main__":
    if len(sys.argv) < 3 or sys.argv[1] not in ("fetch", "measure", "cut"):
        sys.exit(__doc__)
    if sys.argv[1] == "fetch":
        fetch(sys.argv[2])
    elif sys.argv[1] == "measure":
        measure(sys.argv[2])
    else:
        cut(sys.argv[2], sys.argv[3])
