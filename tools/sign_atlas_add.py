#!/usr/bin/env python3
"""Adds a sign face to a sign atlas (app/environments/routes/*_signs_atlas.png + .json), in a free place you give.

  python tools/sign_atlas_add.py ATLAS.png FACE.png KEY KIND WIDTH_MM HEIGHT_MM X Y W

FACE.png is scaled to W pixels wide (its own shape kept) and pasted at X, Y; the .json beside the atlas gets the
entry. It refuses a place that is not empty. The face of 2026-11-26 (FableRoadSignLibrary, at its 2 px/mm):
  render plate --lines "Tiredness|can kill|Take a break" --style blue --x-height 200   ->  tired, 2774 x 1550 mm
"""
import json
import sys

from PIL import Image


def main() -> int:
    if len(sys.argv) != 10:
        print(__doc__)
        return 2
    atlas_path, face_path, key, kind = sys.argv[1:5]
    width_mm, height_mm = float(sys.argv[5]), float(sys.argv[6])
    x, y, w = int(sys.argv[7]), int(sys.argv[8]), int(sys.argv[9])
    atlas = Image.open(atlas_path).convert("RGBA")
    face = Image.open(face_path).convert("RGBA")
    h = round(w * face.height / face.width)
    if x + w > atlas.width or y + h > atlas.height:
        print("the place is off the atlas")
        return 1
    if atlas.crop((x - 4, y - 4, x + w + 4, y + h + 4)).getchannel("A").getextrema()[1] != 0:
        print("the place is not empty")
        return 1
    atlas.alpha_composite(face.resize((w, h), Image.LANCZOS), (x, y))
    atlas.save(atlas_path)
    meta_path = atlas_path[:-4] + ".json"
    meta = json.load(open(meta_path, encoding="utf-8"))
    sample = next(iter(meta["signs"].values()))
    entry = {"Key": key, "Kind": kind, "X": x, "Y": y, "W": w, "H": h, "U0": x / atlas.width, "V0": y / atlas.height,
             "U1": (x + w) / atlas.width, "V1": (y + h) / atlas.height, "WidthMm": width_mm, "HeightMm": height_mm}
    meta["signs"][key] = {k: entry[k] for k in sample if k in entry} | {k: v for k, v in entry.items() if k not in sample}
    json.dump(meta, open(meta_path, "w", encoding="utf-8", newline="\n"), indent=2)
    print("added %s at %d,%d %dx%d" % (key, x, y, w, h))
    return 0


if __name__ == "__main__":
    sys.exit(main())
