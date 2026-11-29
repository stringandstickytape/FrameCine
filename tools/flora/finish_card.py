#!/usr/bin/env python3
"""Finishes a ground-cover card from the picture an image model gave (tools/flora/generate_card.py): the plant is
cropped to what is not transparent, set with its foot on the bottom edge and centred in a square, the colour is
carried out into the transparent texels (so no dark fringe shows when the picture is drawn smaller), and it is saved
at the size its height in the world calls for.

  python tools/flora/finish_card.py <raw.png> <out.png> [--pixels 1024]

Needs Pillow and NumPy.
"""
import argparse

import numpy as np
from PIL import Image


def bleed(rgb, alpha, passes=24):
    """Colour spread from the opaque texels into the clear ones, a texel a pass."""
    known = alpha > 0.5
    out = rgb.copy()
    for _ in range(passes):
        if known.all():
            break
        acc = np.zeros_like(out)
        cnt = np.zeros(known.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1))
            acc += np.roll(out, (dy, dx), (0, 1)) * k[..., None]
            cnt += k
        new = (~known) & (cnt > 0)
        out[new] = acc[new] / cnt[new][:, None]
        known = known | new
    out[~known] = out[known].mean(axis=0) if known.any() else 0.0
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("raw")
    ap.add_argument("out")
    ap.add_argument("--pixels", type=int, default=1024)
    args = ap.parse_args()
    im = np.asarray(Image.open(args.raw).convert("RGBA")).astype(np.float32) / 255.0
    a = im[..., 3]
    ys, xs = np.where(a > 0.2)
    if ys.size == 0:
        raise SystemExit("the picture is empty")
    crop = im[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = crop.shape[:2]
    side = max(h, w)
    sq = np.zeros((side, side, 4), np.float32)
    x0 = (side - w) // 2
    sq[side - h:, x0:x0 + w] = crop
    sq[..., :3] = bleed(sq[..., :3], sq[..., 3])
    img = Image.fromarray((sq * 255.0).round().clip(0, 255).astype(np.uint8))
    if side != args.pixels:
        img = img.resize((args.pixels, args.pixels), Image.LANCZOS)
    img.save(args.out, optimize=True)
    print("%s: %d x %d of the raw picture, saved at %d" % (args.out, w, h, args.pixels))


if __name__ == "__main__":
    main()
