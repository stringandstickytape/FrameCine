"""An articulated lorry's tractor unit of the 2010s and 2020s: a 6x2 with a mid lift axle, a high-roof sleeper cab,
6.2 m long, 2.49 m wide, 3.85 m tall; 315/70 R22.5 tyres; the fifth wheel (a named point) takes any of the
trailers. blender -b -P tractor_unit.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402

ID = "tractor_unit"
META = {"class": "artic", "title": "tractor unit", "palette": "cab", "palette2": "trailer", "share": 1.0,
        "speed_mph": [52, 56], "length_hint": 6.2}
L = 6.2
YF = L * 0.5
HALF = 1.245
R = 0.53
AXLES = [1.45, 3.95, 5.30]
FIFTH = 4.82


def build(det):
    g = vc.Geo()
    vh.cab(g, det, YF, 2.35, 1.30, 3.82, half=HALF, ws=(2.28, 3.10), rake=0.11, high_roof=True)
    ycab = YF - 2.35
    vh.chassis(g, YF - 0.4, -L * 0.5 + 0.05, 0.82, 1.08, det, far=True)
    vh.tanks(g, YF - 2.45, YF - 3.4, det)
    # The fifth wheel: a dark plate on its mount, its coupling point on top.
    yfw = YF - FIFTH
    vc.box(g, (-0.55, yfw - 0.5, 1.08), (0.55, yfw + 0.45, 1.20), code=vc.CODE_FIXED, col=vc.COL["chassis"])
    g.points["fifth_wheel"] = Vector((0.0, yfw, 1.20))
    # A catwalk behind the cab.
    if det < 2:
        vc.box(g, (-0.5, ycab - 0.55, 1.08), (0.5, ycab - 0.05, 1.12), code=vc.CODE_FIXED, col=vc.COL["metal"])
    # Mudguards over the rear wheels.
    for side in ((1, -1) if det < 2 else ()):
        x0, x1 = sorted((side * 0.62, side * (HALF + 0.01)))
        ya, yb = YF - AXLES[1] + 0.62, YF - AXLES[2] - 0.62
        vc.box(g, (x0, yb, R * 2 + 0.06), (x1, ya, R * 2 + 0.1), code=vc.CODE_FIXED, col=vc.COL["trim"])
    vh.mudflaps(g, YF - AXLES[2] - 0.65, HALF, det, z1=1.0)
    vh.rear_end(g, -L * 0.5 + 0.08, HALF - 0.1, det, bar_z=0.75, marker_boards=False, outline=False)
    for k, s in enumerate(AXLES):
        twin = k == 2
        vc.axle_pair(g, HALF, YF - s, R, 0.31 if not twin else 0.28, det, style="steel", rim_frac=0.6, twin=twin)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
