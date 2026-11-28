"""A 12 m tank semi-trailer of the 2010s and 2020s: an elliptic barrel in the second colour (polished or white),
a catwalk with folding rails, a ladder at the back, a hose cabinet, three axles.
blender -b -P trailer_tanker.py -- <output folder>"""
import math  # noqa: F401
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402,F401
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402
import veh_trailer as vt  # noqa: E402,F401

ID = "trailer_tanker"
META = {"class": "artic", "title": "tanker trailer", "palette": "cab", "palette2": "tank", "share": 0.08,
        "length_hint": 13.0}

TY0, TY1 = -6.1, 6.0


def build(det):
    g = vc.Geo()
    n = (28, 14, 8)[det]
    rx, rz, zc = 1.22, 1.06, 2.52
    rings = [(TY1 + 0.32, rx * 0.35, rz * 0.35, zc), (TY1 + 0.22, rx * 0.8, rz * 0.8, zc),
             (TY1, rx, rz, zc)]
    if det == 0:
        rings += [(TY1 - 3.0, rx, rz, zc), (TY1 - 3.04, rx * 1.012, rz * 1.012, zc),
                  (TY1 - 3.08, rx, rz, zc), (0.0, rx, rz, zc), (-3.0, rx, rz, zc), (-3.04, rx * 1.012, rz * 1.012, zc),
                  (-3.08, rx, rz, zc)]
    rings += [(TY0, rx, rz, zc), (TY0 - 0.22, rx * 0.8, rz * 0.8, zc), (TY0 - 0.32, rx * 0.35, rz * 0.35, zc)]
    rings.sort(key=lambda r: -r[0])
    vc.tube_y(g, rings, n, lambda i, k, a: vh.BODY2)
    # Saddles down to the chassis, the catwalk, its rails, a ladder, a cabinet.
    for y in (TY1 - 0.6, -0.3, TY0 + 0.8):
        vc.box(g, (-0.7, y - 0.25, vt.DECK - 0.05), (0.7, y + 0.25, zc - rz + 0.12), code=vc.CODE_FIXED,
               col=vc.COL["chassis"])
    top = zc + rz
    vc.box(g, (-0.25, TY0 + 0.4, top - 0.02), (0.25, TY1 - 0.4, top + 0.04), code=vc.CODE_FIXED,
           col=vc.COL["metal"])
    if det < 2:
        for side in (1, -1):
            vc.box(g, (side * 0.3 - 0.02, TY0 + 0.4, top + 0.38), (side * 0.3 + 0.02, TY1 - 0.4, top + 0.42),
                   code=vc.CODE_FIXED, col=vc.COL["metal"])
        for z in [0.9 + k * 0.3 for k in range(int((top - 0.9) / 0.3))]:
            vc.box(g, (-0.22, TY0 - 0.38, z), (0.22, TY0 - 0.34, z + 0.03), code=vc.CODE_FIXED,
                   col=vc.COL["metal"])
        for side in (1, -1):
            vc.box(g, (side * 0.22 - 0.02, TY0 - 0.4, 0.9), (side * 0.22 + 0.02, TY0 - 0.32, top + 0.4),
                   code=vc.CODE_FIXED, col=vc.COL["metal"])
        vc.box(g, (0.7, -1.4, 0.75), (1.22, 0.4, vt.DECK - 0.02), code=vc.CODE_FIXED, col=vc.COL["metal"])
    vt.running_gear(g, det, body_z=(vt.DECK, top), rear=TY0 - 0.42, outline=False, front=TY1 + 0.32)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
