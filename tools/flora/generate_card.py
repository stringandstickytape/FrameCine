#!/usr/bin/env python3
"""Asks an image model for one picture of a plant on a transparent background, for a ground-cover card
(app/environments/flora/cards; scripts/env/systems/hillroad.gd draws them as two crossed quads).

  python tools/flora/generate_card.py <name> "<what the plant is>" [--tree | --object] [--where "..."] [--model M]
      [--size 1024x1024] [--out DIR]

The key is read from the environment (OPENAI_API_KEY) and never printed. Only the prompt is sent. The picture is
saved as <out>/<name>.png as it came; tools/flora/finish_card.py crops and cleans it.
"""
import argparse
import base64
import json
import os
import sys
import urllib.error
import urllib.request

PROMPT = (
    "A single clump of {what}, photographed straight from the side at ground level in soft overcast daylight, "
    "the whole plant in frame from its base at the very bottom edge of the picture to its tips, centred, natural "
    "colours as it grows {where}, sharp botanical detail, no ground, no soil, "
    "no shadow, no pot, no other plants, nothing behind it. Fully transparent background."
)


TREE_PROMPT = (
    "A single {what}, the whole tree photographed straight from the side in soft overcast daylight, from the base "
    "of its trunk at the very bottom edge of the picture to its topmost twig, centred, natural colours as it grows "
    "{where}, sharp detail in the leaves and bark, sky visible through the gaps "
    "in the crown as transparency, no ground, no grass, no shadow, no other trees, nothing behind it. Fully "
    "transparent background."
)


OBJECT_PROMPT = (
    "A single {what}, photographed straight from the side at ground level in soft overcast daylight, the whole of "
    "it in frame from its base at the very bottom edge of the picture to its top, centred, natural weathered "
    "colours, sharp detail, no ground, no grass, no shadow, no people, nothing behind it. Fully transparent background."
)
WHERE = "wild in the English Lake District in summer"
TREE_WHERE = "in the hills of northern England in summer"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("what")
    ap.add_argument("--model", default="gpt-image-2.6-sunburst")
    ap.add_argument("--size", default="1024x1024")
    ap.add_argument("--quality", default="high")
    ap.add_argument("--tree", action="store_true", help="the picture is of a whole tree, not a clump of ground cover")
    ap.add_argument("--object", action="store_true", help="the picture is of a thing (a boulder, an urn), not a plant")
    ap.add_argument("--where", default="", help="where and when it grows (default: wild in the Lake District in summer)")
    ap.add_argument("--out", default=os.path.join("app", "environments", "flora", "cards", "raw"))
    args = ap.parse_args()
    key = os.environ.get("OPENAI_API_KEY", "")
    if not key:
        sys.exit("OPENAI_API_KEY is not set")
    where = args.where or (TREE_WHERE if args.tree else WHERE)
    prompt = (OBJECT_PROMPT if args.object else TREE_PROMPT if args.tree else PROMPT).format(what=args.what, where=where)
    body = {"model": args.model, "prompt": prompt, "size": args.size, "n": 1,
            "background": "transparent", "output_format": "png", "quality": args.quality}
    req = urllib.request.Request("https://api.openai.com/v1/images/generations", json.dumps(body).encode("utf-8"),
                                 {"Authorization": "Bearer " + key, "Content-Type": "application/json",
                                  "User-Agent": "flora-card/1"})
    try:
        with urllib.request.urlopen(req, timeout=600) as r:
            d = json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit("the model refused: %d %s" % (e.code, e.read().decode("utf-8", "replace")[:600]))
    os.makedirs(args.out, exist_ok=True)
    path = os.path.join(args.out, args.name + ".png")
    with open(path, "wb") as f:
        f.write(base64.b64decode(d["data"][0]["b64_json"]))
    print(path, d.get("usage", ""))


if __name__ == "__main__":
    main()
