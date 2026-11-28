"""A touring coach of the 2010s and 2020s: 12.9 m long, 2.55 m wide, 3.65 m tall, three axles (a twin-tyred drive
axle and a tag axle), 295/80 R22.5 tyres; a deep windscreen, a band of bonded side glass with black pillars, the
door on the nearside, an engine grille at the back, a stripe in the second colour.
blender -b -P coach.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402
import veh_common as vc  # noqa: E402
import veh_heavy as vh  # noqa: E402

ID = "coach"
META = {"class": "coach", "title": "coach", "palette": "coach", "palette2": "stripe", "share": 1.0,
        "speed_mph": [56, 62], "length_hint": 12.9}
L = 12.9
YF = L * 0.5
HALF = 1.275
Z0, Z1 = 0.32, 3.62
R = 0.53
AXLES = [2.75, 8.85, 10.25]
ARCH = 0.64
ARCH_Z = 1.16
WIN = (1.98, 3.18)
WS = (1.18, 3.34)
STRIPE = (1.52, 1.78)
PILLARS = [YF - 1.45 - k * 1.48 for k in range(8)]
SHUTS = [YF - 3.5, YF - 5.4, YF - 7.3]
DOOR = (YF - 1.25, YF - 0.28)


def build(det):
    g = vc.Geo()
    ays = [YF - s for s in AXLES]
    win_end = -YF + 1.0
    ys = [a + d for a in ays for d in (-ARCH, ARCH)] + [DOOR[0], DOOR[1], win_end]
    if det == 0:
        ys += [p + d for p in PILLARS for d in (-0.045, 0.045)]
    if det == 0:
        ys += [s + d for s in SHUTS for d in (-0.005, 0.005)]
    zs = (ARCH_Z, WIN[0], WIN[1], STRIPE[0], STRIPE[1], WS[0], WS[1], WS[1] + 0.16, 0.95, 1.85, 2.35, 3.35, 0.55)
    xs = (-1.17, 1.17, -0.95, 0.95, -0.9, 0.9, -1.0, 1.0)
    z0 = Z0
    if det == 1:
        xs = (-1.17, 1.17, -0.95, 0.95)
        zs = (ARCH_Z, WIN[0], WIN[1], STRIPE[0], STRIPE[1], WS[0], WS[1], 0.95, 1.85, 2.35, 3.35)
    if det == 2:
        # Far off: no arches (the skirt stops above the tyres' lower halves), the glass in plain bands.
        ys = [DOOR[0], DOOR[1], win_end]
        zs = (WIN[0], WIN[1], STRIPE[0], STRIPE[1], WS[0], WS[1])
        xs = (-1.17, 1.17)
        z0 = 0.62

    def cls(side, c):
        ax = abs(c.x)
        if side == "-z":
            return vh.F("under")
        if side == "+z":
            return vh.BODY
        if side == "+y":
            if WS[0] < c.z < WS[1] and ax < 1.17:
                return {"code": vc.CODE_GLASS, "col": vc.COL["glass"], "uv1": (WS[0], 9.0), "uv2y": 1.2}
            if WS[1] < c.z < WS[1] + 0.16 and ax < 0.9:
                return vh.F("gloss_black")
            if 0.95 < c.z < WS[0] - 0.05 and ax < 0.9:
                return vh.F("grille")
            return vh.BODY
        if side == "-y":
            if 2.35 < c.z < 3.35 and ax < 1.0:
                return {"code": vc.CODE_GLASS, "col": vc.COL["glass"], "uv1": (2.35, 9.0), "uv2y": 1.0}
            if 0.95 < c.z < 1.85 and ax < 0.95:
                if det == 0:
                    return vh.F("grille_bar") if int((c.z - 0.95) / 0.09) % 2 == 0 else vh.F("grille")
                return vh.F("grille")
            return vh.BODY
        # Sides.
        for a in ays:
            if det < 2 and abs(c.y - a) < ARCH and c.z < ARCH_Z:
                return None
        nearside = side == "-x"
        if nearside and DOOR[0] < c.y < DOOR[1] and c.z < WIN[1]:
            return {"code": vc.CODE_GLASS, "col": vc.COL["glass"], "uv1": (0.55, 2.3), "uv2y": WIN[1] - 0.55}
        if (not nearside) and DOOR[0] < c.y < DOOR[1] + 0.1 and WIN[0] < c.z < WIN[1]:
            return {"code": vc.CODE_GLASS, "col": vc.COL["glass"], "uv1": (WIN[0], 2.3), "uv2y": WIN[1] - WIN[0]}
        if WIN[0] < c.z < WIN[1] and win_end < c.y < DOOR[0]:
            if det == 0 and any(abs(c.y - p) < 0.045 for p in PILLARS):
                return vh.F("gloss_black")
            return {"code": vc.CODE_GLASS, "col": vc.COL["glass"], "uv1": (WIN[0], 2.3), "uv2y": WIN[1] - WIN[0]}
        if det == 0 and c.z < STRIPE[0] and any(abs(c.y - s) < 0.005 for s in SHUTS):
            return vh.F("shut")
        if STRIPE[0] < c.z < STRIPE[1]:
            return vh.BODY2
        return vh.BODY

    def deform(v):
        t = vc.clamp((v.y - (YF - 0.5)) / 0.5, 0.0, 1.0)
        return Vector((v.x, v.y - max(0.0, v.z - 1.2) * 0.07 * t, v.z))

    nr = (3, 1, 0)[det]
    vc.rbox(g, (-HALF, -YF, z0), (HALF, YF, Z1), 0.16 if nr else 0.0, (9.0, 9.0, 9.0), cls, nr=nr,
            breaks=(xs, ys, zs), deform=deform)
    for a in (ays if det < 2 else []):
        vh.wheelhouse(g, a - ARCH, a + ARCH, Z0 + 0.05, ARCH_Z, HALF)
    # The roof's air-conditioning pod.
    if det < 2:
        vc.rbox(g, (-0.85, -2.5, Z1 - 0.02), (0.85, 0.5, Z1 + 0.2), 0.08 if det < 2 else 0.0, (9.0, 9.0, 9.0),
                lambda s, c: vh.BODY, nr=(2, 1, 0)[det], sides="+x-x+y-y+z")
    # Lamps: head lamps low in the front corners, the rear clusters up the back corners.
    for side in (1, -1):
        x = side * 0.88
        vh.lamp_box(g, (x, YF + 0.01, 0.74), (0.42, 0.03, 0.14), vc.CODE_HEAD, vc.COL["head_lens"], (0, 1, 0), 0.6,
                    (1.0, 0.95, 0.85), det)
        ind = vc.CODE_IND_R if side > 0 else vc.CODE_IND_L
        vh.lamp_box(g, (side * 1.16, YF - 0.02, 0.74), (0.1, 0.03, 0.12), ind, vc.COL["ind_lens"],
                    (side * 0.5, 1, 0), 0.35, (1.0, 0.5, 0.05), det)
        if det < 2:
            vh.lamp_box(g, (x, YF + 0.01, 0.62), (0.40, 0.02, 0.025), vc.CODE_DRL, vc.COL["drl_lens"], (0, 1, 0),
                        0.3, (0.9, 0.95, 1.0), det)
            vh.lamp_box(g, (side * (HALF - 0.14), YF - 0.25, Z1 + 0.01), (0.1, 0.05, 0.04), vc.CODE_MARKER,
                        vc.COL["marker_white"], (0, 1, 0), 0.2, (1.0, 0.95, 0.85), det)
            vh.lamp_box(g, (side * (HALF - 0.14), -YF + 0.1, Z1 - 0.05), (0.1, 0.04, 0.05), vc.CODE_MARKER,
                        vc.COL["marker_red"], (0, -1, 0), 0.2, (1.0, 0.06, 0.03), det)
        xr = side * (HALF - 0.13)
        for z, code, col, glow, tint in ((1.55, vc.CODE_TAIL, "tail_lens", 0.4, (1.0, 0.06, 0.03)),
                                         (1.33, vc.CODE_BRAKE, "tail_lens", 0.48, (1.0, 0.04, 0.02)),
                                         (1.11, ind, "ind_lens", 0.36, (1.0, 0.5, 0.05))):
            vh.lamp_box(g, (xr, -YF - 0.005, z), (0.16, 0.03, 0.18), code, vc.COL[col], (0, -1, 0), glow, tint, det)
        # Mirrors on arms that reach forward from the roof's front corners.
        mx = side * (HALF + 0.08)
        if det < 2:
            vc.box(g, (mx - 0.07, YF + 0.3, 2.62), (mx + 0.07, YF + 0.42, 3.08), code=vc.CODE_FIXED,
                   col=vc.COL["trim"])
            ax0, ax1 = sorted((side * (HALF - 0.2), mx))
            vc.box(g, (ax0, YF - 0.2, 3.12), (ax1, YF + 0.38, 3.18), code=vc.CODE_FIXED, col=vc.COL["trim"])
    vc.flat_quad(g, (0.0, YF + 0.01, 0.5), (0, 1, 0), 0.52, 0.111, code=vc.CODE_RETRO, col=vc.COL["plate_front"])
    vc.flat_quad(g, (0.0, -YF - 0.01, 0.62), (0, -1, 0), 0.52, 0.111, code=vc.CODE_RETRO,
                 col=vc.COL["plate_rear"])
    if det < 2:
        for side in (1, -1):
            vc.flat_quad(g, (side * 0.9, -YF - 0.01, 0.55), (0, -1, 0), 0.14, 0.07, code=vc.CODE_RETRO,
                         col=vc.COL["retro_red"])
    vh.side_markers(g, YF - 1.6, -YF + 0.5, 0.48, HALF + 0.005, det, step=2.6)
    for k, a in enumerate(ays):
        vc.axle_pair(g, HALF - 0.02, a, R, 0.30 if k != 1 else 0.28, det, style="steel", rim_frac=0.6,
                     twin=(k == 1))
    return g


if __name__ == "__main__":
    vc.main(ID, build, META)
