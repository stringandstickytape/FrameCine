"""A 13.6 m curtain-sided semi-trailer of the 2010s and 2020s, 4.0 m tall: pleated curtains in the second
colour, a bottom rail in the body colour, straps, three axles, marker boards and tape.
blender -b -P trailer_curtain.py -- <output folder>"""
import math  # noqa: F401
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402,F401
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402
import veh_trailer as vt  # noqa: E402,F401

ID = "trailer_curtain"
META = {"class": "artic", "title": "curtain-sider trailer", "palette": "cab", "palette2": "trailer", "share": 0.5,
        "length_hint": 13.6}


def build(det):
    g = vc.Geo()
    vh.curtain_body(g, det, -vt.YF, vt.YF, vt.DECK, 4.0, half=vt.HALF)
    vt.running_gear(g, det, body_z=(vt.DECK, 4.0), tape_z=vt.DECK + 0.1)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
