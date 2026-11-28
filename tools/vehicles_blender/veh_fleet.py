"""The fleet as a whole: classes, trains (a tractor and its trailer, a car and its caravan), body colours with their
shares, the surface codes and lamp bits; written into vehicles.json beside the models by every body script.

The colour shares are for vehicles seen on a British motorway in the 2020s (new-car colour registrations of the
2010s and 2020s and the older fleet still on the road, rounded): mostly grey, black, white, silver and blue, some
red, a little of the rest. Colours are sRGB. Plain colours only: no maker's named shade.
"""
import json
import os

import veh_common as vc

CLASSES = {
    "car": ["hatch_small", "hatch_family", "saloon", "estate", "suv_compact", "suv_large", "mpv"],
    "van": ["van_small", "van_large", "pickup"],
    "rigid": ["box_7t5", "curtain_18t"],
    "artic": ["curtain", "box", "tanker", "container"],
    "coach": ["coach"],
    "towing": ["caravan"],
}
# How often each class is met on a motorway (vehicle counts, rounded); within a class, each body's own "share".
CLASS_SHARES = {"car": 0.74, "van": 0.13, "rigid": 0.035, "artic": 0.08, "coach": 0.006, "towing": 0.009}

TRAINS = {
    "artic": {
        "curtain": [{"id": "tractor_unit"}, {"id": "trailer_curtain", "hitch": ["fifth_wheel", "kingpin"]}],
        "box": [{"id": "tractor_unit"}, {"id": "trailer_box", "hitch": ["fifth_wheel", "kingpin"]}],
        "tanker": [{"id": "tractor_unit"}, {"id": "trailer_tanker", "hitch": ["fifth_wheel", "kingpin"]}],
        "container": [{"id": "tractor_unit"}, {"id": "trailer_container", "hitch": ["fifth_wheel", "kingpin"]}],
    },
    "towing": {
        "caravan": [{"id": "estate"}, {"id": "caravan", "hitch": ["tow_ball", "hitch"]}],
    },
}
TRAIN_SHARES = {"artic": {"curtain": 0.5, "box": 0.3, "tanker": 0.08, "container": 0.12},
                "towing": {"caravan": 1.0}}

P = {
    "grey": [0.42, 0.44, 0.46], "gunmetal": [0.22, 0.23, 0.25], "light_grey": [0.62, 0.63, 0.62],
    "black": [0.03, 0.03, 0.035], "white": [0.92, 0.92, 0.91], "pearl": [0.87, 0.86, 0.83],
    "silver": [0.70, 0.71, 0.73], "navy": [0.07, 0.11, 0.24], "blue": [0.13, 0.27, 0.55],
    "light_blue": [0.38, 0.55, 0.72], "red": [0.62, 0.06, 0.06], "dark_red": [0.36, 0.04, 0.05],
    "green": [0.10, 0.22, 0.15], "orange": [0.86, 0.36, 0.06], "bronze": [0.40, 0.28, 0.18],
    "yellow": [0.88, 0.72, 0.10], "beige": [0.70, 0.65, 0.55], "purple": [0.25, 0.12, 0.30],
    "cream": [0.88, 0.85, 0.74], "stainless": [0.66, 0.67, 0.68], "rust": [0.50, 0.18, 0.10],
    "maroon": [0.32, 0.08, 0.08], "brown": [0.30, 0.20, 0.13], "lorry_green": [0.12, 0.33, 0.20],
    "lorry_blue": [0.07, 0.20, 0.50],
}


def _pal(pairs):
    total = sum(s for _, s in pairs)
    return [{"name": n, "srgb": P[n], "share": round(s / total, 4)} for n, s in pairs]


PALETTES = {
    "car": _pal([("grey", 12), ("gunmetal", 6), ("light_grey", 3), ("black", 19), ("white", 10), ("pearl", 5),
                 ("silver", 14), ("navy", 6), ("blue", 7), ("light_blue", 2), ("red", 6), ("dark_red", 3),
                 ("green", 2.5), ("orange", 1.2), ("bronze", 1.5), ("yellow", 0.5), ("beige", 0.8),
                 ("purple", 0.5)]),
    "van": _pal([("white", 68), ("silver", 10), ("grey", 6), ("gunmetal", 3), ("blue", 3), ("navy", 2),
                 ("black", 4), ("red", 2), ("green", 1), ("yellow", 1)]),
    "cab": _pal([("white", 45), ("red", 9), ("dark_red", 2), ("lorry_blue", 9), ("navy", 4), ("lorry_green", 6),
                 ("grey", 7), ("gunmetal", 3), ("black", 7), ("orange", 3), ("yellow", 2), ("silver", 3)]),
    "trailer": _pal([("white", 50), ("light_grey", 8), ("grey", 4), ("lorry_blue", 8), ("navy", 4),
                     ("lorry_green", 6), ("green", 2), ("red", 5), ("maroon", 1), ("black", 4), ("orange", 3),
                     ("yellow", 2), ("silver", 3)]),
    "tank": _pal([("stainless", 62), ("white", 28), ("light_grey", 10)]),
    "container": _pal([("rust", 14), ("maroon", 8), ("lorry_blue", 14), ("navy", 6), ("grey", 12),
                       ("light_grey", 6), ("white", 8), ("lorry_green", 10), ("orange", 8), ("brown", 10),
                       ("yellow", 4)]),
    "coach": _pal([("white", 55), ("silver", 10), ("navy", 6), ("blue", 5), ("red", 6), ("dark_red", 2),
                   ("black", 7), ("green", 5), ("purple", 3), ("yellow", 1)]),
    "stripe": _pal([("navy", 20), ("blue", 15), ("red", 18), ("grey", 15), ("black", 12), ("green", 10),
                    ("orange", 5), ("purple", 5)]),
    "caravan": _pal([("white", 70), ("cream", 20), ("silver", 6), ("light_grey", 4)]),
}

LAMP_BITS = {"running": 1, "lights": 2, "main_beam": 4, "brake": 8, "indicator_left": 16, "indicator_right": 32}


def write_manifest(out_dir, vid, entry):
    path = os.path.join(out_dir, "vehicles.json")
    data = {}
    if os.path.exists(path):
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
    vehicles = data.get("vehicles", {})
    vehicles[vid] = entry
    data = {
        "about": "The traffic fleet (docs/environments/vehicles.md; made by tools/vehicles_blender). Godot model "
                 "axes: metres, the nose at -Z, the right at +X, the ground at y 0, the origin under the middle of "
                 "the length.",
        "schema": 1,
        "codes": {str(k): v for k, v in sorted(vc.CODE_NAMES.items())},
        "lamp_bits": LAMP_BITS,
        "classes": CLASSES,
        "class_shares": CLASS_SHARES,
        "trains": TRAINS,
        "train_shares": TRAIN_SHARES,
        "palettes": PALETTES,
        "vehicles": {k: vehicles[k] for k in sorted(vehicles)},
    }
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(data, fh, indent=1, sort_keys=True)
        fh.write("\n")
