"""A 13.6 m refrigerated box semi-trailer of the 2010s and 2020s, 4.05 m tall: a plain box in the second colour
with a body-colour stripe, a refrigeration unit on its front, rear doors with locking bars.
blender -b -P trailer_box.py -- <output folder>"""
import math  # noqa: F401
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402,F401
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402
import veh_trailer as vt  # noqa: E402,F401

ID = "trailer_box"
META = {"class": "artic", "title": "box trailer", "palette": "cab", "palette2": "trailer", "share": 0.3,
        "length_hint": 13.6}


def build(det):
    g = vc.Geo()
    vh.box_body(g, det, -vt.YF, vt.YF, vt.DECK + 0.05, 4.05, half=vt.HALF, stripe=(1.45, 1.62))
    # The refrigeration unit on the front: a grey case with a dark grille.
    def unit(side, c):
        if side == "+y" and abs(c.x) < 0.7 and 2.85 < c.z < 3.75:
            return vh.F("grille")
        return vh.F("light_case")
    vc.COL.setdefault("light_case", vc.lin(0.78, 0.79, 0.80))
    vc.rbox(g, (-0.95, vt.YF - 0.02, 2.65), (0.95, vt.YF + 0.42, 3.95), 0.08 if det < 2 else 0.0,
            (9.0, 9.0, 9.0), unit, nr=(2, 1, 0)[det], breaks=((-0.7, 0.7), (), (2.85, 3.75)))
    vt.running_gear(g, det, body_z=(vt.DECK + 0.05, 4.05), tape_z=vt.DECK + 0.14)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
