"""A 7.5 tonne box lorry of the 2010s and 2020s: 8.0 m long, 2.5 m wide, 3.55 m tall, 4.2 m between the axles,
215/75 R17.5 tyres, twin at the back; a narrow day cab in the body colour, the box in the second colour.
blender -b -P box_7t5.py -- <output folder>"""
import math  # noqa: F401
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402,F401
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402
import veh_trailer as vt  # noqa: E402,F401

ID = "box_7t5"
META = {"class": "rigid", "title": "7.5 t box lorry", "palette": "cab", "palette2": "trailer", "share": 0.55,
        "speed_mph": [54, 60], "length_hint": 8.0}

L = 8.0
YF = L * 0.5
R = 0.39
AXLES = [1.25, 5.45]


def build(det):
    g = vc.Geo()
    vh.cab(g, det, YF, 1.75, 0.98, 2.78, half=1.13, ws=(1.88, 2.58), rake=0.09)
    yb = YF - 1.85
    vh.box_body(g, det, -YF, yb, 1.05, 3.55, half=1.25, stripe=(1.25, 1.42))
    vh.chassis(g, YF - 0.4, -YF + 0.1, 0.62, 0.86, det)
    vh.tanks(g, YF - 1.9, YF - 2.7, det, half=1.12)
    ya, yr = YF - AXLES[0], YF - AXLES[1]
    vh.side_guards(g, yr + R + 0.15, YF - 2.75, 1.25, det)
    vh.mudflaps(g, yr - R - 0.12, 1.2, det, z1=0.8)
    vh.rear_end(g, -YF, 1.25, det, bar_z=0.5, marker_boards=False, body_z=(1.05, 3.55))
    vh.side_markers(g, yb - 0.3, -YF + 0.3, 0.95, 1.25, det, step=2.5)
    vh.side_tape(g, yb - 0.1, -YF + 0.1, 1.11, 1.25, det)
    vc.axle_pair(g, 1.12, ya, R, 0.215, det, style="steel", rim_frac=0.6)
    vc.axle_pair(g, 1.18, yr, R, 0.215, det, style="steel", rim_frac=0.6, twin=True)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
