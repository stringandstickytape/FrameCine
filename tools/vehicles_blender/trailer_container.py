"""A skeletal semi-trailer of the 2010s and 2020s carrying a 40 ft container: corrugated steel in the second
colour, doors with four locking bars, dark corner castings; 3.9 m tall.
blender -b -P trailer_container.py -- <output folder>"""
import math  # noqa: F401
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402,F401
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402
import veh_trailer as vt  # noqa: E402,F401

ID = "trailer_container"
META = {"class": "artic", "title": "container trailer", "palette": "cab", "palette2": "container", "share": 0.12,
        "length_hint": 13.6}

CY0, CY1 = -6.0, 6.19
CZ0, CZ1 = 1.30, 3.89
HALF = 1.22


def build(det):
    g = vc.Geo()
    pitch = 0.28
    ys = []
    if det == 0:
        n = int((CY1 - CY0) / (pitch / 4))
        ys = [CY0 + 0.12 + (CY1 - CY0 - 0.24) * k / n for k in range(n + 1)]
    bars = (-0.78, -0.74, -0.33, -0.29, 0.29, 0.33, 0.74, 0.78, -0.006, 0.006)

    def cls(side, c):
        corner = (abs(abs(c.x) - HALF) < 0.12 or abs(c.x) > HALF - 0.12) and (c.z < CZ0 + 0.12 or c.z > CZ1 - 0.12)
        if side in ("+x", "-x") and (c.z < CZ0 + 0.1 or c.z > CZ1 - 0.1):
            return vh.F("chassis") if c.z < CZ0 + 0.1 else vh.BODY2
        if side == "-y" and det < 2:
            ax = abs(c.x)
            if any(a0 < ax < a1 for a0, a1 in ((0.29, 0.33), (0.74, 0.78))):
                return vh.F("metal")
            if ax < 0.006:
                return vh.F("shut")
        if side == "-z":
            return vh.F("chassis")
        return vh.BODY2

    def deform(v):
        if det == 0 and abs(abs(v.x) - HALF) < 0.002 and CZ0 + 0.1 < v.z < CZ1 - 0.1 and CY0 + 0.1 < v.y < CY1 - 0.1:
            k = math.sin(2.0 * math.pi * (v.y - CY0) / pitch)
            v = Vector((v.x - math.copysign(0.025 * (0.5 + 0.5 * (1.0 if k > 0.0 else -1.0)), v.x), v.y, v.z))
        return v

    vc.rbox(g, (-HALF, CY0, CZ0), (HALF, CY1, CZ1), 0.0, (9.0, 9.0, 9.0), cls, nr=0,
            breaks=(bars if det < 2 else (), ys, (CZ0 + 0.1, CZ1 - 0.1)), deform=deform, sides="+x-x+y-y")
    vh.roof(g, HALF, CY0, CY1, CZ1, vh.BODY2)
    # Corner castings.
    if det < 2:
        for x in (-HALF, HALF - 0.16):
            for y in (CY0 - 0.01, CY1 - 0.17):
                for z in (CZ0, CZ1 - 0.12):
                    vc.box(g, (x - 0.005, y, z), (x + 0.165, y + 0.18, z + 0.125), code=vc.CODE_FIXED,
                           col=vc.COL["chassis"])
    vt.running_gear(g, det, body_z=(CZ0, CZ1), rail_top=CZ0, outline=False, guards=True,
                    tape_z=None, rear=CY0 - 0.3)
    vh.side_tape(g, CY1 - 0.2, CY0 + 0.2, CZ0 - 0.12, 0.47, det)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
