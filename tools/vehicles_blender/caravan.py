"""A touring caravan of the 2010s and 2020s, towed by the estate: a 5.2 m body (6.6 m with its A-frame), 2.24 m
wide, 2.62 m tall, one axle of 185 R14 tyres; a raked front with its window, the door on the nearside, two simple
stripes in the second colour. Its hitch (a named point) sits on the car's tow ball.
blender -b -P caravan.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402

ID = "caravan"
META = {"class": "towing", "title": "caravan", "palette": "caravan", "palette2": "stripe", "share": 1.0,
        "speed_mph": [50, 60], "length_hint": 6.6}
YB0, YB1 = -3.3, 1.9
HALF = 1.12
Z0, Z1 = 0.52, 2.62
R = 0.30
AXLE = -0.95
ARCH = 0.40
ARCH_Z = 0.86
WINS = [(0.25, 1.25), (-2.75, -1.75)]
DOOR = (-1.25, -0.6)
STRIPES = [(1.04, 1.14), (1.20, 1.24)]
HITCH = Vector((0.0, 3.2, 0.50))


def build(det):
    g = vc.Geo()
    ys = [AXLE - ARCH, AXLE + ARCH, DOOR[0], DOOR[1]] + [w for p in WINS for w in p]
    zs = (ARCH_Z, 1.45, 1.95, 0.62, 1.55, 2.35, 1.6, 2.1, 0.65, 1.2) + tuple(z for s in STRIPES for z in s)
    xs = (-0.85, 0.85, -0.8, 0.8, -0.6, 0.6)
    z0 = Z0
    if det == 2:
        ys = [w for p in WINS for w in p]
        zs = (1.45, 1.95)
        xs = (-0.85, 0.85)
        z0 = 0.58

    def glass(z0, z1, depth):
        return {"code": vc.CODE_GLASS, "col": vc.COL["glass"], "uv1": (z0, depth), "uv2y": z1 - z0}

    def cls(side, c):
        ax = abs(c.x)
        if side == "-z":
            return vh.F("under")
        if side == "+z":
            return vh.BODY
        if side == "+y":
            if 1.45 < c.z < 1.95 and ax < 0.85:
                return glass(1.45, 1.95, 4.5)
            if det == 0 and 0.65 < c.z < 1.2 and abs(ax - 0.6) < 0.004:
                return vh.F("shut")
            return vh.BODY
        if side == "-y":
            if 1.6 < c.z < 2.1 and ax < 0.8:
                return glass(1.6, 2.1, 4.5)
            return vh.BODY
        if det < 2 and abs(c.y - AXLE) < ARCH and c.z < ARCH_Z:
            return None
        if c.z < 0.62:
            return vh.F("trim")
        if side == "-x" and DOOR[0] < c.y < DOOR[1]:
            if 1.55 < c.z < 1.95:
                return glass(1.55, 1.95, 2.0)
            if c.z < 2.35:
                return vh.BODY
        if 1.45 < c.z < 1.95 and any(a < c.y < b for a, b in WINS):
            return glass(1.45, 1.95, 2.0)
        if any(a < c.z < b for a, b in STRIPES):
            return vh.BODY2
        return vh.BODY

    def deform(v):
        t = vc.clamp((v.y - (YB1 - 0.4)) / 0.4, 0.0, 1.0)
        return Vector((v.x, v.y - max(0.0, v.z - 1.25) * 0.28 * t, v.z))

    nr = (3, 1, 0)[det]
    vc.rbox(g, (-HALF, YB0, z0), (HALF, YB1, Z1), 0.16 if nr else 0.0, (9.0, 9.0, 9.0), cls, nr=nr,
            breaks=(xs, ys, zs), deform=deform)
    if det < 2:
        vh.wheelhouse(g, AXLE - ARCH, AXLE + ARCH, Z0 + 0.02, ARCH_Z, HALF)
    if det == 0:
        # The door's outline on the nearside.
        for y in DOOR:
            vc.flat_quad(g, (-HALF - 0.004, y, 1.47), (-1, 0, 0), 0.012, 1.74, code=vc.CODE_FIXED,
                         col=vc.COL["shut"])
    # The A-frame to the hitch, a jockey wheel, the gas locker lid's outline is in the body above.
    for side in (1, -1):
        a = Vector((side * 0.5, YB1 + 0.05, 0.56))
        b = Vector((side * 0.06, HITCH.y - 0.15, HITCH.z - 0.02))
        d = (b - a)
        n = (6, 2, 1)[det]
        for k in range(n):
            p0 = a + d * (k / n)
            p1 = a + d * ((k + 1) / n)
            lo = Vector((min(p0.x, p1.x) - 0.04, min(p0.y, p1.y), min(p0.z, p1.z) - 0.05))
            hi = Vector((max(p0.x, p1.x) + 0.04, max(p0.y, p1.y), max(p0.z, p1.z) + 0.05))
            vc.box(g, lo, hi, code=vc.CODE_FIXED, col=vc.COL["chassis"])
    vc.box(g, (-0.06, HITCH.y - 0.2, HITCH.z - 0.08), (0.06, HITCH.y + 0.1, HITCH.z + 0.04), code=vc.CODE_FIXED,
           col=vc.COL["chassis"])
    g.points["hitch"] = HITCH.copy()
    if det < 2:
        vc.box(g, (0.12, 2.75, 0.12), (0.18, 2.81, 0.56), code=vc.CODE_FIXED, col=vc.COL["steel"])
        vc.box(g, (0.11, 2.70, 0.0), (0.19, 2.86, 0.16), code=vc.CODE_FIXED, col=vc.COL["tyre"])
    # Lamps: clusters low on the rear corners, white markers on the front corners, the plate.
    for side in (1, -1):
        x = side * 0.88
        ind = vc.CODE_IND_R if side > 0 else vc.CODE_IND_L
        vh.lamp_box(g, (x, YB0 - 0.01, 0.80), (0.16, 0.03, 0.10), vc.CODE_TAIL, vc.COL["tail_lens"], (0, -1, 0),
                    0.38, (1.0, 0.06, 0.03), det)
        vh.lamp_box(g, (x - side * 0.17, YB0 - 0.01, 0.80), (0.16, 0.03, 0.10), vc.CODE_BRAKE,
                    vc.COL["tail_lens"], (0, -1, 0), 0.45, (1.0, 0.04, 0.02), det)
        vh.lamp_box(g, (x + side * 0.15 if det else x, YB0 - 0.01, 0.92), (0.14, 0.03, 0.06), ind,
                    vc.COL["ind_lens"], (0, -1, 0), 0.32, (1.0, 0.5, 0.05), det)
        if det < 2:
            vh.lamp_box(g, (side * (HALF - 0.12), YB1 - 0.38, Z1 - 0.06), (0.1, 0.04, 0.05), vc.CODE_MARKER,
                        vc.COL["marker_white"], (0, 1, 0), 0.18, (1.0, 0.95, 0.85), det)
            vh.lamp_box(g, (side * (HALF - 0.12), YB0 - 0.01, Z1 - 0.08), (0.1, 0.03, 0.05), vc.CODE_MARKER,
                        vc.COL["marker_red"], (0, -1, 0), 0.18, (1.0, 0.06, 0.03), det)
            vc.flat_quad(g, (side * 0.9, YB0 - 0.012, 0.66), (0, -1, 0), 0.10, 0.10, code=vc.CODE_RETRO,
                         col=vc.COL["retro_red"])
    vc.flat_quad(g, (0.0, YB0 - 0.012, 0.95), (0, -1, 0), 0.52, 0.111, code=vc.CODE_RETRO,
                 col=vc.COL["plate_rear"])
    vh.side_markers(g, YB1 - 0.3, YB0 + 0.3, 0.70, HALF + 0.004, det, step=2.4)
    vc.axle_pair(g, HALF - 0.08, AXLE, R, 0.185, det, style="alloy", rim_frac=0.62)
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
