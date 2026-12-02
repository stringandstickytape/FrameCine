#!/usr/bin/env python3
"""Packs hillroad flora card PNGs (app/environments/flora/cards/*.png) into full-resolution ASTC 4x4 .mtex files
with colour-bled transparent texels and Castano coverage-preserving alpha mipmaps, matching tools/flora/export_flora.py.

  python tools/flora/pack_cards.py [--in app/environments/flora/cards] [--out app/environments/flora/cards]
                                   [--packer ~/src/flora_pack/flora_pack] [--effort 98] [--only name,name] [--force]

Keeps every card at its full native resolution (1024x1024 or 1536x1536; never downscales). Checks every packed .mtex
for chance printable byte runs that would trip tools/privacy-check.sh, repacking at another effort if needed.

Needs Python 3 with Pillow and NumPy. The packer (tools/flora/make-packer.sh) runs in WSL on Windows (wsl -e),
directly elsewhere.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
DEFAULT_DIR = os.path.join(REPO, "app", "environments", "flora", "cards")

PRINTABLE = re.compile(rb"[\x20-\x7e]{6,}")
LOOKS_PERSONAL = re.compile(
    rb"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}"
    rb"|/home/|/Users/|Users\\"
    rb"|(?<![\d.])(?:10|172|192)\.\d{1,3}\.\d{1,3}\.\d{1,3}(?![\d.]*\d)"
)


def first_personal_offset(data):
    """Returns byte offset of the first looks_personal hit in data, or -1 if clean."""
    for m in PRINTABLE.finditer(data):
        h = LOOKS_PERSONAL.search(m.group(0))
        if h:
            return m.start() + h.start()
    return -1


def looks_personal(data):
    return first_personal_offset(data) >= 0


def wsl_path(p):
    p = os.path.abspath(p)
    return "/mnt/" + p[0].lower() + p[2:].replace("\\", "/")


def srgb_to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1.0 / 2.4) - 0.055)


def bleed(rgb, alpha, iterations=24):
    """Transparent texels take the colour of their nearest covered neighbours (then the mean), so filtering and the
    mip levels do not pull a dark or bright fringe into the cut-out's edge."""
    known = alpha > 0.02
    rgb = rgb.copy()
    if known.all() or not known.any():
        return rgb
    mean = rgb[known].mean(0)
    acc = rgb * known[..., None]
    cnt = known.astype(np.float32)
    for _ in range(iterations):
        if known.all():
            break
        s = np.zeros_like(acc)
        n = np.zeros_like(cnt)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)):
            s += np.roll(np.roll(acc, dy, 0), dx, 1)
            n += np.roll(np.roll(cnt, dy, 0), dx, 1)
        grow = (~known) & (n > 0)
        acc[grow] = s[grow] / n[grow][:, None]
        cnt[grow] = 1.0
        known = known | grow
    acc[~known] = mean
    rgb[~(alpha > 0.02)] = acc[~(alpha > 0.02)]
    return rgb


def halve(img):
    # The engine's mip sizes: each side halved and rounded down, at least 1 (3 -> 1).
    h, w = img.shape[:2]
    img = np.concatenate([img, img], 0) if h == 1 else img[:2 * (h // 2)]
    img = np.concatenate([img, img], 1) if w == 1 else img[:, :2 * (w // 2)]
    return 0.25 * (img[0::2, 0::2] + img[1::2, 0::2] + img[0::2, 1::2] + img[1::2, 1::2])


def coverage_scale(alpha, target, cut=0.5):
    """The scale that makes alpha's share above `cut` equal `target` (Castano's coverage-preserving mips)."""
    if target <= 0.0:
        return 1.0
    lo, hi = 0.0, 8.0
    for _ in range(24):
        mid = 0.5 * (lo + hi)
        if (np.clip(alpha * mid, 0.0, 1.0) > cut).mean() < target:
            lo = mid
        else:
            hi = mid
    return 0.5 * (lo + hi)


def mip_chain(rgba, colour=True, cutout=True):
    """Every level down to 1 x 1 as uint8 RGBA. colour: RGB is sRGB (filtered in linear light, weighted by alpha)."""
    rgba = rgba.astype(np.float32) / 255.0
    rgb, a = rgba[..., :3], rgba[..., 3]
    if colour:
        rgb = srgb_to_linear(rgb)
    target = (a > 0.5).mean() if cutout else None
    levels = []
    cur_rgb, cur_a = rgb, a
    while True:
        out_rgb = linear_to_srgb(cur_rgb) if colour else cur_rgb
        lvl = np.dstack([out_rgb, cur_a])
        levels.append(np.round(np.clip(lvl, 0.0, 1.0) * 255.0).astype(np.uint8))
        h, w = cur_a.shape
        if h == 1 and w == 1:
            break
        wgt = cur_a[..., None] + 1e-4
        nrgb = halve(cur_rgb * wgt) / halve(wgt)
        na = halve(cur_a[..., None])[..., 0]
        if cutout and target is not None:
            na = np.clip(na * coverage_scale(na, target), 0.0, 1.0)
        cur_rgb, cur_a = nrgb, na
    return levels


def write_raw(levels, raw_path):
    with open(raw_path, "wb") as f:
        for lvl in levels:
            f.write(lvl.tobytes())


def prepare_levels(src_path):
    """Reads PNG at full native resolution, bleeds transparent texels, builds coverage-preserving mip chain."""
    im = np.asarray(Image.open(src_path).convert("RGBA")).copy()
    a = im[..., 3].astype(np.float32) / 255.0
    rgb = bleed(im[..., :3].astype(np.float32), a)
    im = np.dstack([rgb, im[..., 3].astype(np.float32)]).round().clip(0, 255).astype(np.uint8)
    return mip_chain(im, colour=True, cutout=True)


def nudge_offending_block(levels, byte_offset, step):
    """Nudges one RGB channel of the 4x4 ASTC block at byte_offset (and its neighbour if straddling) by 1..2 LSBs."""
    off = max(byte_offset - 32, 0)
    for lvl in levels:
        h, w = lvl.shape[:2]
        bw = (w + 3) // 4
        bh = (h + 3) // 4
        lvl_bytes = bw * bh * 16
        if off < lvl_bytes:
            blk = off // 16
            bx = blk % bw
            by = blk // bw
            ch = (step - 1) % 3
            delta = 1 + ((step - 1) // 3)
            y0, y1 = by * 4, min(by * 4 + 4, h)
            x0, x1 = bx * 4, min(bx * 4 + 4, w)
            patch = lvl[y0:y1, x0:x1, ch].astype(np.int16)
            sign = 1 if (step % 2 == 1) else -1
            lvl[y0:y1, x0:x1, ch] = np.clip(patch + sign * delta, 0, 255).astype(np.uint8)
            return True
        off -= lvl_bytes
    return False


def _run_packer(packer_path, w, h, level_count, raw_path, out_path, effort):
    args = ["colour", "4", str(w), str(h), str(level_count)]
    if os.name == "nt":
        cmd = ["wsl", "-e", "bash", "-c", 'exec %s "$@"' % packer_path, "flora_pack"] + args + [
            wsl_path(raw_path), wsl_path(out_path), str(effort)]
    else:
        cmd = [os.path.expanduser(packer_path)] + args + [raw_path, out_path, str(effort)]
    subprocess.run(cmd, check=True)
    with open(out_path, "rb") as f:
        return f.read()


def pack_one(packer_path, effort, levels, raw_path, out_path):
    """Packs mip levels into ASTC 4x4 .mtex, retrying efforts and (for constant blocks) 1-LSB nudges if privacy-check hits."""
    h, w = levels[0].shape[:2]
    efforts = []
    for e in (effort, 95.0, 90.0, 80.0, 60.0):
        if e not in efforts:
            efforts.append(e)
    write_raw(levels, raw_path)
    last_hit = -1
    for e in efforts:
        data = _run_packer(packer_path, w, h, len(levels), raw_path, out_path, e)
        hit = first_personal_offset(data)
        if hit < 0:
            return len(data), e
        last_hit = hit
        print("  %s: chance printable run at effort %g; repacking" % (os.path.basename(out_path), e), flush=True)
    # Constant/near-constant blocks encode identically at every effort; a 1-LSB RGB flip on the offending 4x4 block fixes it.
    for step in range(1, 24):
        nudge_offending_block(levels, last_hit, step)
        write_raw(levels, raw_path)
        data = _run_packer(packer_path, w, h, len(levels), raw_path, out_path, effort)
        hit = first_personal_offset(data)
        if hit < 0:
            print("  %s: cleared printable run after 1-LSB block nudge at effort %g" % (
                os.path.basename(out_path), effort), flush=True)
            return len(data), effort
        last_hit = hit
    raise RuntimeError("%s: still matched looks_personal after all retries" % os.path.basename(out_path))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--in", dest="in_dir", default=DEFAULT_DIR, help="folder with card .png files")
    ap.add_argument("--out", dest="out_dir", default="", help="output folder for .mtex files (default: same as --in)")
    ap.add_argument("--packer", default="~/src/flora_pack/flora_pack", help="flora_pack binary path")
    ap.add_argument("--effort", type=float, default=98.0, help="ASTC encoder effort 0..100 (default 98)")
    ap.add_argument("--only", default="", help="comma-separated card stems to pack")
    ap.add_argument("--workers", type=int, default=4, help="parallel threads for mip-chain preparation")
    ap.add_argument("--force", action="store_true", help="repack even when .mtex already exists and is newer")
    args = ap.parse_args()

    in_dir = os.path.abspath(args.in_dir)
    out_dir = os.path.abspath(args.out_dir) if args.out_dir else in_dir
    os.makedirs(out_dir, exist_ok=True)
    only = set(filter(None, args.only.split(",")))

    files = sorted(f for f in os.listdir(in_dir) if f.endswith(".png"))
    if only:
        files = [f for f in files if f[:-4] in only]
    if not files:
        print("pack_cards: no matching .png files in %s" % in_dir, file=sys.stderr)
        sys.exit(1)

    t_start = time.time()
    work = tempfile.mkdtemp(prefix="cards_mtex_")
    pack_lock = threading.Lock()
    results = []
    skipped = 0

    def process(name):
        stem = name[:-4]
        src_path = os.path.join(in_dir, name)
        out_path = os.path.join(out_dir, stem + ".mtex")
        if not args.force and os.path.isfile(out_path) and os.path.getmtime(out_path) >= os.path.getmtime(src_path):
            with open(out_path, "rb") as f:
                data = f.read()
            if len(data) > 32 and data[:4] == b"MTEX" and not looks_personal(data):
                return (stem, 0, 0, len(data), args.effort, True)
        raw_path = os.path.join(work, stem + ".rgba")
        try:
            levels = prepare_levels(src_path)
            h, w = levels[0].shape[:2]
            # flora_pack already uses all CPU threads internally; serialize encoder calls to avoid thrashing.
            with pack_lock:
                size, used_effort = pack_one(args.packer, args.effort, levels, raw_path, out_path)
        finally:
            if os.path.exists(raw_path):
                os.remove(raw_path)
        return (stem, w, h, size, used_effort, False)

    try:
        with ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
            for idx, res in enumerate(pool.map(process, files), 1):
                stem, w, h, size, used_effort, was_skipped = res
                results.append(res)
                if was_skipped:
                    skipped += 1
                else:
                    print("[%3d/%d] %-22s %4dx%-4d -> %7.2f MB (effort %g)" % (
                        idx, len(files), stem, w, h, size / 1e6, used_effort), flush=True)
    finally:
        shutil.rmtree(work, ignore_errors=True)

    elapsed = time.time() - t_start
    total_bytes = sum(r[3] for r in results)
    print("pack_cards: %d cards (%d packed, %d skipped) in %.1fs; total %.2f MB" % (
        len(results), len(results) - skipped, skipped, elapsed, total_bytes / 1e6))


if __name__ == "__main__":
    main()
