"""An 18 tonne rigid curtain-sider of the 2010s and 2020s: 10.0 m long, 2.55 m wide, 4.0 m tall, 5.8 m between
the axles, 295/80 R22.5 tyres, twin at the back; a day cab in the body colour, curtains in the second colour.
blender -b -P curtain_18t.py -- <output folder>"""
import math  # noqa: F401
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402,F401
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402
import veh_trailer as vt  # noqa: E402,F401

ID = "curtain_18t"
META = {"class": "rigid", "title": "18 t curtain-sider", "palette": "cab", "palette2": "trailer", "share": 0.45,
        "speed_mph": [52, 56], "length_hint": 10.0}

L = 10.0
YF = L * 0.5
R = 0.53
AXLES = [1.45, 7.25]


def build(det):
    g = vc.Geo()
    vh.cab(g, det, YF, 1.95, 1.25, 3.18, half=1.245, ws=(2.22, 2.98), rake=0.10)
    yb = YF - 2.07
    vh.curtain_body(g, det, -YF, yb, 1.30, 4.0, half=1.275)
    vh.chassis(g, YF - 0.4, -YF + 0.1, 0.80, 1.08, det)
    vh.tanks(g, YF - 2.15, YF - 3.0, det)
    ya, yr = YF - AXLES[0], YF - AXLES[1]
    vh.side_guards(g, yr + R + 0.15, YF - 3.05, 1.275, det)
    vh.mudflaps(g, yr - R - 0.12, 1.25, det, z1=0.9)
    vh.rear_end(g, -YF, 1.275, det, bar_z=0.55, marker_boards=False, body_z=(1.30, 4.0))
    vh.side_markers(g, yb - 0.3, -YF + 0.3, 1.18, 1.255, det, step=2.6)
    vh.side_tape(g, yb - 0.1, -YF + 0.1, 1.40, 1.275, det)
    vc.axle_pair(g, 1.245, ya, R, 0.30, det, style="steel", rim_frac=0.6)
    vc.axle_pair(g, 1.255, yr, R, 0.28, det, style="steel", rim_frac=0.6, twin=True)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
