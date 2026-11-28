"""Lorries, trailers, the coach and the caravan: rounded boxes (veh_common.rbox) whose faces are coloured by where
they lie, with chassis, wheels, lamps, plates, reflectors and conspicuity tape. Lengths in metres; Blender frame
(the nose at +Y); y_front is the front face's Y.

Liveries are plain: the cab in the body colour (BODY), the load body in the second colour (BODY2), a stripe in one
of them. No words, no marks.
"""
import math
from mathutils import Vector
import veh_common as vc
from veh_common import COL

BODY = {"code": vc.CODE_BODY}
BODY2 = {"code": vc.CODE_BODY2}


def F(name):
    return {"code": vc.CODE_FIXED, "col": COL[name]}


def lamp_box(g, centre, size, code, col, facing, glow=0.35, tint=(1.0, 1.0, 1.0), det=0):
    """A small lamp as a box (all of it the lamp's code) and its glow."""
    c = Vector(centre)
    h = Vector(size) * 0.5
    f = Vector(facing).normalized()
    if det == 2:
        # Far off: only head, tail and brake lamps, as one quad each on the lamp's face.
        if code not in (vc.CODE_HEAD, vc.CODE_TAIL, vc.CODE_BRAKE):
            return
        ax = max(range(3), key=lambda i: abs(f[i]))
        n = Vector((0.0, 0.0, 0.0))
        n[ax] = 1.0 if f[ax] > 0.0 else -1.0
        dims = [size[i] for i in range(3) if i != ax]
        vc.flat_quad(g, c + n * h[ax], n, dims[0], dims[1], code=code, col=col)
        return
    vc.box(g, c - h, c + h, code=code, col=col)
    vc.lamp_glow(g, c + Vector((f.x * h.x, f.y * h.y, f.z * h.z)) + f * 0.01, f, glow, code, tint)


def tape(g, a, b, normal, width, colour, det):
    """A strip of retroreflective tape from a to b on a face looking along `normal`."""
    if det == 2:
        return
    a, b = Vector(a), Vector(b)
    n = Vector(normal).normalized()
    d = (b - a)
    up = n.cross(d).normalized() * (width * 0.5)
    o = n * 0.006
    vc.quad(g, a - up + o, b - up + o, b + up + o, a + up + o, code=vc.CODE_RETRO, col=COL[colour])
    # quad() winds a, b, c, d: make sure it faces along n.
    f = g.f[-1]
    vs = [g.v[i] for i in f[0]]
    if (vs[1] - vs[0]).cross(vs[2] - vs[0]).dot(n) < 0.0:
        g.f[-1] = (tuple(reversed(f[0])), f[1])


# --- Cab --------------------------------------------------------------------------------------------------------

def cab(g, det, yf, length, floor, roof, half=1.24, ws=(None, None), rake=0.10, high_roof=False, colour=BODY):
    """A cab-over lorry cab, its front face at yf. ws: the windscreen's (bottom, top) heights."""
    yb = yf - length
    wz0 = ws[0] if ws[0] else floor + 0.95
    wz1 = ws[1] if ws[1] else min(roof - 0.18, wz0 + 1.0)
    gz0, gz1 = floor + 0.12, wz0 - 0.12
    door0, door1 = yf - 1.15, yf - 0.14
    slats = [gz0 + k * 0.075 for k in range(int((gz1 - gz0) / 0.075) + 1)] if det == 0 else []
    xs = (-1.12, 1.12, -0.86, 0.86)
    ys = (door0 - 0.006, door0 + 0.006, door1 - 0.006, door1 + 0.006, door0 + 0.06, door1 - 0.05)
    zs = (wz0, wz1, gz0, gz1, wz0 + 0.02, floor + 0.05) + tuple(slats)
    if det == 2:
        xs, ys, zs = (-1.12, 1.12), (door0 + 0.06, door1 - 0.05), (wz0, wz1, gz0, gz1)
    steps = (9.0, 0.6, 9.0) if det == 0 else (9.0, 9.0, 9.0)

    def cls(side, c):
        ax = abs(c.x)
        if side == "+y":
            if wz0 < c.z < wz1 and ax < 1.12:
                return {"code": vc.CODE_GLASS, "col": COL["glass"], "uv1": (wz0, length * 0.7),
                        "uv2y": wz1 - wz0}
            if gz0 < c.z < gz1 and ax < 0.86:
                if det == 0:
                    k = int((c.z - gz0) / 0.075)
                    return F("grille_bar") if k % 2 == 0 else F("grille")
                return F("grille")
            return colour
        if side in ("+x", "-x"):
            if door0 + 0.06 < c.y < door1 - 0.05 and wz0 + 0.02 < c.z < wz1:
                return {"code": vc.CODE_GLASS, "col": COL["glass"], "uv1": (wz0 + 0.02, half * 1.8),
                        "uv2y": wz1 - wz0}
            if det == 0 and (abs(c.y - door0) < 0.006 or abs(c.y - door1) < 0.006) and c.z < wz1:
                return F("shut")
            return colour
        if side == "-z":
            return F("chassis")
        return colour

    def deform(v):
        t = vc.clamp((v.y - (yf - 0.6)) / 0.6, 0.0, 1.0)
        lift = max(0.0, v.z - wz0)
        v = Vector((v.x, v.y - lift * rake * t, v.z))
        if high_roof and v.z > wz1:
            v.y -= (v.z - wz1) * 0.35 * t
        return v

    nr = (3, 1, 0)[det]
    vc.rbox(g, (-half, yb, floor), (half, yf, roof), 0.12 if nr else 0.0, steps, cls, nr=nr, breaks=(xs, ys, zs),
            deform=deform)
    # The bumper with its lamps, the steps, the mirrors, a sun visor.
    vc.rbox(g, (-half + 0.02, yf - 0.32, 0.38), (half - 0.02, yf + 0.05, floor + 0.04), 0.05 if nr else 0.0,
            (9.0, 9.0, 9.0), lambda s, c: F("trim") if s != "+y" else F("trim"), nr=min(nr, 1))
    for side in (1, -1):
        x = side * (half - 0.26)
        lamp_box(g, (x, yf + 0.055, floor - 0.22), (0.30, 0.02, 0.13), vc.CODE_HEAD, COL["head_lens"], (0, 1, 0),
                 0.6, (1.0, 0.95, 0.85), det)
        ind = vc.CODE_IND_R if side > 0 else vc.CODE_IND_L
        lamp_box(g, (side * (half - 0.07), yf + 0.04, floor - 0.22), (0.07, 0.03, 0.12), ind, COL["ind_lens"],
                 (side * 0.5, 1, 0), 0.35, (1.0, 0.5, 0.05), det)
        if det < 2:
            lamp_box(g, (x, yf + 0.055, floor - 0.105), (0.30, 0.012, 0.025), vc.CODE_DRL, COL["drl_lens"],
                     (0, 1, 0), 0.3, (0.9, 0.95, 1.0), det)
            # Side repeater behind the door, low.
            lamp_box(g, (side * (half + 0.005), yf - 1.3, floor + 0.12), (0.02, 0.10, 0.04), ind,
                     COL["ind_lens"], (side, 0, 0), 0.25, (1.0, 0.5, 0.05), det)
            # Steps under the door.
            vc.box(g, (side * half - 0.12 if side > 0 else -half, door0 + 0.2, 0.45),
                   (half if side > 0 else -half + 0.12, door1 - 0.25, floor), code=vc.CODE_FIXED, col=COL["trim"])
        # The mirror on its arm: a tall main glass and a small wide-angle one below.
        mx = side * (half + 0.22)
        my = yf - 0.12
        mz = wz0 + 0.42
        vc.box(g, (mx - 0.07, my - 0.07, mz - 0.25), (mx + 0.07, my + 0.07, mz + 0.25), code=vc.CODE_FIXED,
               col=COL["trim"])
        if det < 2:
            vc.box(g, (mx - 0.06, my - 0.065, mz - 0.45), (mx + 0.06, my + 0.065, mz - 0.29), code=vc.CODE_FIXED,
                   col=COL["trim"])
            ax0, ax1 = sorted((side * half, mx))
            vc.box(g, (ax0, my - 0.02, mz + 0.2), (ax1, my + 0.02, mz + 0.24), code=vc.CODE_FIXED,
                   col=COL["chassis"])
            vc.box(g, (ax0, my - 0.02, mz - 0.3), (ax1, my + 0.02, mz - 0.26), code=vc.CODE_FIXED,
                   col=COL["chassis"])
            # Position lamps on the roof's front corners, white ahead.
            lamp_box(g, (side * (half - 0.15), yf - 0.05 - (roof - wz0) * rake - (0.35 * (roof - wz1)
                                                                               if high_roof else 0.0),
                         roof + 0.03), (0.12, 0.05, 0.05), vc.CODE_MARKER, COL["marker_white"], (0, 1, 0), 0.22,
                     (1.0, 0.95, 0.85), det)
    if det < 2:
        vy = yf - (wz1 + 0.06 - wz0) * rake + 0.08
        vc.box(g, (-half + 0.08, vy - 0.22, wz1 + 0.02), (half - 0.08, vy, wz1 + 0.07), code=vc.CODE_FIXED,
               col=COL["trim"])
        # The front plate on the bumper.
        vc.flat_quad(g, (0.0, yf + 0.056, floor - 0.2), (0, 1, 0), 0.52, 0.111, code=vc.CODE_RETRO,
                     col=COL["plate_front"])


# --- Chassis, guards, rear end -------------------------------------------------------------------------------

def chassis(g, y0, y1, z0=0.75, z1=1.0, det=0, far=False):
    """Two frame rails; far off, one block between them (or nothing, unless `far`: a tractor's shows)."""
    if det == 2:
        if far:
            vc.box(g, (-0.48, y0, z0), (0.48, y1, z1), code=vc.CODE_FIXED, col=COL["chassis"])
        return
    for side in (1, -1):
        vc.box(g, (side * 0.43 - 0.05, y0, z0), (side * 0.43 + 0.05, y1, z1), code=vc.CODE_FIXED,
               col=COL["chassis"])


def tanks(g, y0, y1, det, half=1.24):
    """A fuel tank on the right, a battery box on the left, between y0 and y1 (not drawn far off)."""
    if det == 2:
        return
    vc.rbox(g, (0.5, y0, 0.48), (half - 0.12, y1, 0.98), 0.12 if det == 0 else 0.0, (9.0, 9.0, 9.0),
            lambda s, c: F("metal"), nr=(2, 1, 0)[det])
    vc.box(g, (-half + 0.14, y0 + 0.1, 0.55), (-0.5, y0 + 0.7, 0.98), code=vc.CODE_FIXED, col=COL["trim"])


def side_guards(g, y0, y1, half, det):
    if det == 2 or y1 - y0 < 0.3:
        return
    for side in (1, -1):
        x0 = side * (half - 0.05)
        for z in (0.48, 0.78):
            vc.box(g, (min(x0, x0 + side * 0.05), y0, z), (max(x0, x0 + side * 0.05), y1, z + 0.1),
                   code=vc.CODE_FIXED, col=COL["steel"])


def mudflaps(g, y, half, det, z1=0.75):
    if det == 2:
        return
    for side in (1, -1):
        x0, x1 = sorted((side * (half - 0.05), side * (half - 0.6)))
        vc.box(g, (x0, y - 0.01, 0.22), (x1, y + 0.01, z1), code=vc.CODE_FIXED, col=COL["rubber"])


def rear_end(g, yr, half, det, bar_z=0.5, marker_boards=True, body_z=(1.2, 4.0), outline=True):
    """The rear under-run bar with lamp clusters and the plate, reflectors, marker boards, the red outline."""
    vc.box(g, (-half + 0.08, yr - 0.08, bar_z - 0.08), (half - 0.08, yr + 0.04, bar_z + 0.08), code=vc.CODE_FIXED,
           col=COL["chassis"])
    for side in (1, -1):
        x = side * (half - 0.35)
        lamp_box(g, (x + side * 0.08, yr - 0.1, bar_z + 0.17), (0.14, 0.04, 0.12), vc.CODE_TAIL, COL["tail_lens"],
                 (0, -1, 0), 0.42, (1.0, 0.06, 0.03), det)
        lamp_box(g, (x - side * 0.08, yr - 0.1, bar_z + 0.17), (0.14, 0.04, 0.12), vc.CODE_BRAKE,
                 COL["tail_lens"], (0, -1, 0), 0.5, (1.0, 0.04, 0.02), det)
        ind = vc.CODE_IND_R if side > 0 else vc.CODE_IND_L
        lamp_box(g, (x + side * 0.24, yr - 0.1, bar_z + 0.17), (0.12, 0.04, 0.12), ind, COL["ind_lens"],
                 (0, -1, 0), 0.38, (1.0, 0.5, 0.05), det)
        if det < 2:
            vc.flat_quad(g, (side * (half - 0.2), yr - 0.125, bar_z + 0.02), (0, -1, 0), 0.14, 0.07,
                         code=vc.CODE_RETRO, col=COL["retro_red"])
    vc.flat_quad(g, (0.0, yr - 0.125, bar_z + 0.17), (0, -1, 0), 0.52, 0.111, code=vc.CODE_RETRO,
                 col=COL["plate_rear"])
    if marker_boards and det < 2:
        # Long-vehicle rear marker boards: yellow with a red border, two on the body's back above the bar.
        for side in (1, -1):
            cx = side * (half - 0.42)
            cz = body_z[0] + 0.28
            vc.flat_quad(g, (cx, yr - 0.012, cz), (0, -1, 0), 0.56, 0.20, code=vc.CODE_RETRO, col=COL["tape_red"])
            vc.flat_quad(g, (cx, yr - 0.016, cz), (0, -1, 0), 0.48, 0.13, code=vc.CODE_RETRO,
                         col=COL["tape_yellow"])
    if outline and det < 2:
        z0, z1 = body_z
        x0, x1 = -half + 0.04, half - 0.04
        n = (0, -1, 0)
        y = yr - 0.004
        tape(g, (x0, y, z0 + 0.03), (x1, y, z0 + 0.03), n, 0.05, "tape_red", det)
        tape(g, (x0 + 0.03, y, z0), (x0 + 0.03, y, z1), n, 0.05, "tape_red", det)
        tape(g, (x1 - 0.03, y, z0), (x1 - 0.03, y, z1), n, 0.05, "tape_red", det)
        tape(g, (x0, y, z1 - 0.03), (x1, y, z1 - 0.03), n, 0.05, "tape_red", det)


def side_markers(g, y0, y1, z, half, det, step=3.0):
    """Amber side marker lamps along the body's lower edge."""
    if det == 2:
        return
    n = max(2, int((y1 - y0) / step) + 1)
    for k in range(n):
        y = y0 + (y1 - y0) * k / (n - 1)
        for side in (1, -1):
            lamp_box(g, (side * (half + 0.012), y, z), (0.024, 0.08, 0.04), vc.CODE_MARKER, COL["marker_amber"],
                     (side, 0, 0), 0.18, (1.0, 0.5, 0.05), det)


def side_tape(g, y0, y1, z, half, det, colour="tape_yellow"):
    for side in (1, -1):
        tape(g, (side * (half + 0.002), y0, z), (side * (half + 0.002), y1, z), (side, 0, 0), 0.05, colour, det)


# --- Load bodies --------------------------------------------------------------------------------------------------

def box_body(g, det, y0, y1, z0, z1, half=1.27, stripe=None, doors=True, roof_col="tape_white"):
    """A box van body: second colour sides, a light roof, rear doors with locking bars, a dark bottom rail.
    stripe: (z0, z1) a band in the body colour along the sides."""
    bars = (-0.62, -0.58, -0.006, 0.006, 0.58, 0.62)
    zs = (z0 + 0.12,) + (stripe if stripe else ())

    def cls(side, c):
        if c.z < z0 + 0.12 and side != "-z":
            return F("chassis")
        if side == "+z":
            return F("tape_white") if roof_col == "tape_white" else F(roof_col)
        if side == "-z":
            return F("chassis")
        if side == "-y" and doors and det < 2:
            ax = abs(c.x)
            if ax < 0.006 or 0.58 < ax < 0.62:
                return F("metal") if ax > 0.1 else F("shut")
            return BODY2
        if stripe and side in ("+x", "-x") and stripe[0] < c.z < stripe[1]:
            return BODY
        return BODY2

    vc.rbox(g, (-half, y0, z0), (half, y1, z1), 0.0, (9.0, 9.0, 9.0), cls, nr=0,
            breaks=(bars if det < 2 else (), (), zs), sides="+x-x+y-y")
    roof(g, half, y0, y1, z1, roof_col)


def roof(g, half, y0, y1, z1, colour="tape_white"):
    """A load body's flat roof, one face (the sides' lattice would cut it into strips for nothing)."""
    at = F(colour) if isinstance(colour, str) else colour
    vc.rbox(g, (-half, y0, z1 - 0.1), (half, y1, z1), 0.0, (99.0, 99.0, 99.0), lambda s, c: at, nr=0, sides="+z")


def curtain_body(g, det, y0, y1, z0, z1, half=1.27, stripe=True):
    """A curtain-sider: pleated curtains (second colour) between a metal top rail and a bottom rail in the body
    colour; a solid front bulkhead; rear doors."""
    top_rail = z1 - 0.16
    bot_rail = z0 + 0.20
    pitch = 0.5
    ys = []
    if det == 0:
        n = int((y1 - y0) / (pitch / 2))
        ys = [y0 + (y1 - y0) * k / n for k in range(1, n)]
        straps = [y0 + 0.5 + k * 1.1 for k in range(int((y1 - y0 - 0.6) / 1.1) + 1)]
        for s in straps:
            ys += [s - 0.02, s + 0.02]
    strap_set = []
    if det == 0:
        strap_set = [y0 + 0.5 + k * 1.1 for k in range(int((y1 - y0 - 0.6) / 1.1) + 1)]
    bars = (-0.62, -0.58, -0.006, 0.006, 0.58, 0.62)

    def cls(side, c):
        if side == "-z":
            return F("chassis")
        if side == "+z":
            return F("tape_white")
        if side in ("+x", "-x"):
            if c.z > top_rail:
                return F("metal")
            if c.z < bot_rail:
                return BODY if stripe else BODY2
            if any(abs(c.y - s) < 0.02 for s in strap_set) and c.z < bot_rail + 0.55:
                return F("trim")
            return BODY2
        if side == "-y" and det < 2:
            ax = abs(c.x)
            if 0.58 < ax < 0.62:
                return F("metal")
            if ax < 0.006:
                return F("shut")
        return BODY2

    def deform(v):
        if det == 0 and abs(abs(v.x) - half) < 0.002 and bot_rail < v.z < top_rail and y0 + 0.05 < v.y < y1 - 0.05:
            k = math.cos(2.0 * math.pi * (v.y - y0) / pitch)
            v = Vector((v.x - math.copysign(0.018 * (1.0 - k) * 0.5, v.x), v.y, v.z))
        return v

    vc.rbox(g, (-half, y0, z0), (half, y1, z1), 0.0, (9.0, 9.0, 9.0), cls, nr=0,
            breaks=(bars if det < 2 else (), ys, (top_rail, bot_rail, bot_rail + 0.55)),
            deform=deform, sides="+x-x+y-y")
    roof(g, half, y0, y1, z1)


def wheelhouse(g, y0, y1, z0, z1, half):
    """A dark box seen from outside through an arch cut in a body (its faces look inwards)."""
    vc.rbox(g, (-half + 0.02, y0, z0), (half - 0.02, y1, z1), 0.0, (99.0, 99.0, 99.0), lambda s, c: F("under"),
            nr=0, sides="+x-x+y-y+z", flip=True)
