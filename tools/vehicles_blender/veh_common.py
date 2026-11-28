"""The traffic fleet's shared frame, surface codes, mesh builders, bake, export and manifest.

See tools/vehicles_blender/README.md and docs/environments/vehicles.md.

Frame: metres; Blender Z up, +Y forward (the vehicle's nose), +X to the vehicle's right; the origin on the ground
under the middle of the vehicle's length. The glTF export with +Y up maps (X, Y, Z) to Godot (X, Z, -Y): the nose
points down Godot's -Z and the vehicle's right is Godot's +X.

Every model is one mesh a level of detail, with no material: what the surface is lives in its vertices.
  COLOR_0   sRGB: the surface's own colour times baked ambient occlusion (for codes BODY and BODY2, the
            occlusion alone, as grey: the colour comes from the instance).
  UV2.x     the surface code (CODE_* below), a whole number.
  UV2.y     GLASS: the window's height (m); otherwise 0.
  UV1       WHEEL: the axle's centre in Godot model space as (z, y); y is also the rolling radius.
            GLASS: (the window's sill height, the depth through the cabin behind it) in metres.
Nothing here reads a file from elsewhere: every shape is made in code.
"""
import bisect
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# --- Surface codes (UV2.x); app/shaders/env_vehicle.gdshader reads the same numbers. ---
CODE_FIXED = 0    # COLOR_0 is the colour
CODE_BODY = 1     # the instance's body colour
CODE_BODY2 = 2    # the instance's second colour (curtains, box bodies, tanks, stripes)
CODE_GLASS = 3    # dark glossy glass with a hint of the cabin behind it
CODE_HEAD = 4     # head lamps: dipped with the lights, brighter on main beam
CODE_TAIL = 5     # rear position lamps: with the lights
CODE_BRAKE = 6    # brake lamps
CODE_IND_L = 7    # indicators, the vehicle's left
CODE_IND_R = 8    # indicators, the vehicle's right
CODE_MARKER = 9   # marker and outline lamps, coloured by COLOR_0: with the lights
CODE_RETRO = 10   # retroreflective: number plates, conspicuity tape, reflectors (COLOR_0 is the colour)
CODE_DRL = 11     # daytime running lamps: whenever the engine runs
CODE_WHEEL = 12   # a wheel: COLOR_0 is the colour; it turns about its axle (UV1)

CODE_NAMES = {
    CODE_FIXED: "fixed", CODE_BODY: "body", CODE_BODY2: "body2", CODE_GLASS: "glass", CODE_HEAD: "head",
    CODE_TAIL: "tail", CODE_BRAKE: "brake", CODE_IND_L: "indicator_left", CODE_IND_R: "indicator_right",
    CODE_MARKER: "marker", CODE_RETRO: "retro", CODE_DRL: "drl", CODE_WHEEL: "wheel",
}
LAMP_CODES = (CODE_HEAD, CODE_TAIL, CODE_BRAKE, CODE_IND_L, CODE_IND_R, CODE_MARKER, CODE_DRL)


def to_srgb(v):
    """Linear to sRGB: the mesh keeps 8 bits a channel, so the colours are stored as sRGB."""
    v = max(0.0, min(1.0, v))
    return v * 12.92 if v <= 0.0031308 else 1.055 * (v ** (1.0 / 2.4)) - 0.055


def lin(r, g=None, b=None):
    """sRGB (0..1) to linear."""
    if g is None:
        g = b = r
    return tuple((v / 12.92) if v <= 0.04045 else (((v + 0.055) / 1.055) ** 2.4) for v in (r, g, b))


COL = {
    "white": (1.0, 1.0, 1.0),
    "under": lin(0.07),
    "trim": lin(0.075, 0.075, 0.08),       # matt black plastic
    "gloss_black": lin(0.035, 0.037, 0.042),
    "shut": lin(0.03),                     # a panel gap
    "grille": lin(0.05, 0.05, 0.055),
    "grille_bar": lin(0.16, 0.165, 0.17),
    "tyre": lin(0.10, 0.10, 0.10),
    "alloy": lin(0.64, 0.65, 0.67),
    "alloy_dark": lin(0.09, 0.09, 0.10),
    "steel_wheel": lin(0.70, 0.70, 0.68),
    "hub": lin(0.30, 0.30, 0.31),
    "head_lens": lin(0.50, 0.52, 0.55),
    "tail_lens": lin(0.42, 0.035, 0.035),
    "ind_lens": lin(0.62, 0.36, 0.08),
    "drl_lens": lin(0.78, 0.80, 0.82),
    "marker_amber": lin(0.85, 0.48, 0.06),
    "marker_red": lin(0.70, 0.04, 0.03),
    "marker_white": lin(0.86, 0.86, 0.84),
    "plate_rear": lin(0.96, 0.80, 0.06),
    "plate_front": lin(0.93, 0.93, 0.91),
    "retro_red": lin(0.62, 0.05, 0.04),
    "tape_yellow": lin(0.92, 0.76, 0.10),
    "tape_red": lin(0.78, 0.06, 0.05),
    "tape_white": lin(0.88, 0.88, 0.86),
    "glass": lin(0.045, 0.05, 0.055),
    "mirror": lin(0.30, 0.33, 0.36),
    "chassis": lin(0.065, 0.065, 0.07),
    "metal": lin(0.55, 0.56, 0.58),
    "steel": lin(0.42, 0.43, 0.44),
    "rubber": lin(0.05),
}


# --- Small maths ---------------------------------------------------------------------------------------------------

def clamp(v, a, b):
    return a if v < a else b if v > b else v


def lerp(a, b, t):
    return a + (b - a) * t


class Curve:
    """A monotone cubic through (s, value) points (no overshoot); flat beyond the ends."""

    def __init__(self, pts):
        pts = sorted(pts)
        self.x = [float(p[0]) for p in pts]
        self.y = [float(p[1]) for p in pts]
        n = len(pts)
        if n == 1:
            self.m = [0.0]
            return
        d = [(self.y[i + 1] - self.y[i]) / max(self.x[i + 1] - self.x[i], 1e-9) for i in range(n - 1)]
        m = [0.0] * n
        m[0] = d[0]
        m[-1] = d[-1]
        for i in range(1, n - 1):
            m[i] = 0.0 if d[i - 1] * d[i] <= 0.0 else 0.5 * (d[i - 1] + d[i])
        for i in range(n - 1):
            if abs(d[i]) < 1e-12:
                m[i] = m[i + 1] = 0.0
                continue
            a = m[i] / d[i]
            b = m[i + 1] / d[i]
            s = a * a + b * b
            if s > 9.0:
                t = 3.0 / math.sqrt(s)
                m[i] = t * a * d[i]
                m[i + 1] = t * b * d[i]
        self.m = m

    def __call__(self, s):
        x, y, m = self.x, self.y, self.m
        if len(x) == 1 or s <= x[0]:
            return y[0]
        if s >= x[-1]:
            return y[-1]
        i = bisect.bisect_right(x, s) - 1
        h = x[i + 1] - x[i]
        t = (s - x[i]) / h
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * y[i] + (t3 - 2 * t2 + t) * h * m[i] + (-2 * t3 + 3 * t2) * y[i + 1]
                + (t3 - t2) * h * m[i + 1])


# --- The geometry under construction ---------------------------------------------------------------------------------

class Geo:
    """Vertices, faces with their surface attributes, the lamps (for the glow quads), wheels and named points."""

    def __init__(self):
        self.v = []
        self.f = []          # (index tuple, attrs dict)
        self.lamps = []      # dicts: centre, facing, size, code, tint
        self.wheels = []     # dicts: y, z, radius (Blender), width, side
        self.points = {}     # name -> Vector (Blender), e.g. "tow_ball", "fifth_wheel", "kingpin"

    def vert(self, p):
        self.v.append(Vector(p))
        return len(self.v) - 1

    def face(self, idx, code=CODE_FIXED, col=None, uv1=(0.0, 0.0), uv2y=0.0, recalc=False, ao=True):
        if len(set(idx)) < 3:
            return
        self.f.append((tuple(idx), {"code": code, "col": col if col is not None else COL["white"], "uv1": uv1,
                                     "uv2y": uv2y, "recalc": recalc, "ao": ao}))

    def bvh(self, extra_ground=False):
        verts = [tuple(v) for v in self.v]
        polys = [f[0] for f in self.f]
        if extra_ground:
            base = len(verts)
            verts += [(-60.0, -60.0, 0.0), (60.0, -60.0, 0.0), (60.0, 60.0, 0.0), (-60.0, 60.0, 0.0)]
            polys = polys + [(base, base + 1, base + 2, base + 3)]
        return BVHTree.FromPolygons(verts, polys, all_triangles=False)

    def triangles(self):
        return sum(len(f[0]) - 2 for f in self.f)


def quad(g, a, b, c, d, **attrs):
    """A quad from four points, wound a, b, c, d (counter-clockwise seen from its front)."""
    i = [g.vert(p) for p in (a, b, c, d)]
    g.face(i, **attrs)


# --- The lofted body (cars, vans, pickups) ----------------------------------------------------------------------

# The ring's points on the right side, bottom middle to top middle (see _ring); which subset each level uses.
RING_SUBSETS = {
    0: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
    1: [0, 1, 3, 4, 5, 6, 7, 8, 9, 11],
    2: [0, 1, 3, 6, 7, 11],
}


class Body:
    """A body lofted from cross-sections along its length. `sp` (all lengths in metres, s from the nose):
      L, axles (s of each axle), wheel_r, top/belt/half/bottom/tumble: [(s, value)] curves (the top line, the
      beltline, the half width at the shoulder, the sill line, the roof's inset), crown (the roof's and bonnet's
      camber), ws (s range of the windscreen), rs (s range of the rear screen, or None), windows ([(s0, s1)] side
      glass), black_gaps (indices of the gaps between windows that are black: a B pillar), shut ([s] panel gaps),
      cladding (black plastic round the arches and sills), roof_black, keys ([s] extra stations).
    """

    def __init__(self, sp):
        self.sp = sp
        self.L = sp["L"]
        self.top = Curve(sp["top"])
        self.belt = Curve(sp["belt"])
        self.half = Curve(sp["half"])
        self.bottom = Curve(sp["bottom"])
        self.tumble = Curve(sp.get("tumble", [(0.0, 0.17)]))
        self.crown = sp.get("crown", 0.035)
        self.r = sp["wheel_r"]
        self.arch_r = self.r + sp.get("arch_gap", 0.045)

    def y(self, s):
        return self.L * 0.5 - s

    def arch(self, s):
        z = 0.0
        for a in self.sp["axles"]:
            d = s - a
            if abs(d) < self.arch_r:
                z = max(z, self.r + math.sqrt(self.arch_r * self.arch_r - d * d) * 1.0)
        return z

    def greenhouse(self, s):
        return max(0.0, self.top(s) - self.belt(s))

    def _ring(self, s):
        zb0 = self.bottom(s)
        zb = max(zb0, self.arch(s))
        zt = self.top(s)
        zbl = min(self.belt(s), zt)
        w = self.half(s)
        wr = w - self.tumble(s)
        cr = self.crown
        g = max(0.0, zt - zbl)
        k = clamp(g / 0.14, 0.0, 1.0)
        pts = [
            (0.0, zb),
            (w - 0.12, zb),
            (w - 0.03, zb + 0.05),
            (w, max(zb + 0.07, zb0 + 0.30 * (zbl - zb0))),
            (w + 0.008, max(zb + 0.09, zb0 + 0.66 * (zbl - zb0))),
            (w - 0.012, zbl - 0.022),
            (w - 0.03, zbl),
            (lerp(w - 0.05, wr + 0.015, k), zbl + max(0.006, g - 0.06)),
            (lerp(w - 0.085, wr - 0.03, k), zt + cr * 0.12),
            (lerp(w * 0.72, wr * 0.66, k), zt + cr * 0.62),
            (lerp(w * 0.38, wr * 0.33, k), zt + cr * 0.92),
            (0.0, zt + cr),
        ]
        # Keep the heights rising up the side (an arch or a low end can squeeze them).
        out = [pts[0]]
        for i in range(1, len(pts)):
            x, z = pts[i]
            if 1 <= i <= 7:
                z = max(z, out[-1][1] + 0.004)
            out.append((x, z))
        return out, g, zbl, w

    def stations(self, det):
        sp = self.sp
        L = self.L
        keys = [0.0, L] + list(sp["ws"])
        if det < 2:
            keys += list(sp.get("keys", []))
        if sp.get("rs"):
            keys += list(sp["rs"])
        if det < 2:
            for a, b in self.windows(det):
                keys += [a, b]
        n_arch = (14, 4, 2)[det]
        for a in sp["axles"]:
            for k in range(n_arch + 1):
                th = math.pi * k / n_arch
                keys.append(a - self.arch_r * math.cos(th))
        if det == 0:
            for s in sp.get("shut", []):
                keys += [s - 0.004, s + 0.004]
            # The ends round over in several steps.
            keys += [0.025, 0.07, 0.13, L - 0.025, L - 0.07, L - 0.13]
        elif det == 1:
            keys += [0.06, L - 0.06]
        step = (0.075, 0.45, 99.0)[det]
        out = sorted(set(round(clamp(k, 0.0, L), 4) for k in keys))
        n = int(L / step)
        for i in range(1, n):
            s = L * i / n
            if min(abs(s - k) for k in out) > step * 0.4:
                out.append(round(s, 4))
        out = sorted(out)
        merged = [out[0]]
        for s in out[1:]:
            if s - merged[-1] > 0.0035:
                merged.append(s)
        return merged

    def windows(self, det):
        """The side glass; the farthest level makes it one band, its pillars left out."""
        w = self.sp["windows"]
        if det == 2 and w:
            return [(w[0][0], w[-1][1])]
        return w

    def in_ranges(self, s, ranges):
        for i, (a, b) in enumerate(ranges):
            if a <= s <= b:
                return i
        return -1

    def classify(self, i, j, s, g, zbl, w):
        sp = self.sp
        under = {"code": CODE_FIXED, "col": COL["under"]}
        body = {"code": CODE_BODY}
        trim = {"code": CODE_FIXED, "col": COL["trim"]}
        if i == 0 or (i == 1 and j == 2):
            return under
        clad = sp.get("cladding", False)
        archy = self.arch(s) > self.bottom(s) + 0.01
        shut = self.det == 0 and any(abs(s - c) < 0.0045 for c in sp.get("shut", []))
        if i in (1, 2) and clad:
            return trim
        if i == 3 and clad and archy and j <= 4:
            return trim
        if 2 <= i <= 5 and j <= 6 and shut and g > 0.02:
            return {"code": CODE_FIXED, "col": COL["shut"]}
        if i == 5 and j == 6:
            return trim if g > 0.05 else body
        if i == 6 and j == 7:
            if g < 0.035:
                return body
            wi = self.in_ranges(s, self.windows(self.det))
            if wi >= 0:
                return {"code": CODE_GLASS, "col": COL["glass"], "uv1": (zbl, 2.0 * w * 0.9), "uv2y": g}
            # A gap between windows: which one?
            gaps = sp.get("black_gaps", []) if self.det < 2 else []
            for gi in gaps:
                if gi + 1 < len(sp["windows"]):
                    a = sp["windows"][gi][1]
                    b = sp["windows"][gi + 1][0]
                    if a <= s <= b:
                        return {"code": CODE_FIXED, "col": COL["gloss_black"]}
            return body
        if i == 7 and j < 11:
            if sp.get("roof_black") and g > 0.1 and not (sp["ws"][0] <= s <= sp["ws"][1]):
                return {"code": CODE_FIXED, "col": COL["gloss_black"]}
            return body
        if i >= 7:
            bed = sp.get("bed")
            if bed and bed[0] <= s <= bed[1]:
                return trim
            ws = sp["ws"]
            if ws[0] <= s <= ws[1]:
                return {"code": CODE_GLASS, "col": COL["glass"], "uv1": (self.belt(ws[0]), 1.9), "uv2y": 0.6}
            rs = sp.get("rs")
            if rs and rs[0] <= s <= rs[1]:
                return {"code": CODE_GLASS, "col": COL["glass"], "uv1": (self.belt(rs[1]), 1.9), "uv2y": 0.5}
            if sp.get("roof_black") and g > 0.1:
                return {"code": CODE_FIXED, "col": COL["gloss_black"]}
            return body
        return body

    def build(self, g, det):
        self.det = det
        subset = RING_SUBSETS[det]
        stations = self.stations(det)
        rings = []
        meta = []
        for s in stations:
            pts, gh, zbl, w = self._ring(s)
            right = [pts[i] for i in subset]
            ring = right + [(-x, z) for (x, z) in reversed(right[1:-1])]
            ids = subset + list(reversed(subset[1:-1]))
            y = self.y(s)
            rings.append([g.vert((x, y, z)) for (x, z) in ring])
            meta.append((s, gh, zbl, w))
        n = len(rings[0])
        for a in range(len(rings) - 1):
            sa, ga, za, wa = meta[a]
            sb, gb, zb, wb = meta[a + 1]
            sm = 0.5 * (sa + sb)
            gm = 0.5 * (ga + gb)
            zm = 0.5 * (za + zb)
            wm = 0.5 * (wa + wb)
            for m in range(n):
                m2 = (m + 1) % n
                i, j = sorted((ids[m], ids[m2]))
                at = self.classify(i, j, sm, gm, zm, wm)
                g.face((rings[a][m], rings[a][m2], rings[a + 1][m2], rings[a + 1][m]), recalc=True, **at)
        # The two ends: a fan to a middle point pushed out a little.
        for ring, s, bulge in ((rings[0], 0.0, 0.03), (rings[-1], self.L, -0.03)):
            zs = [g.v[i].z for i in ring]
            c = g.vert((0.0, self.y(s) + bulge, 0.5 * (min(zs) + max(zs))))
            for m in range(n):
                g.face((ring[m], ring[(m + 1) % n], c), code=CODE_BODY, recalc=True)
        return stations


# --- Rounded boxes (cabs, box bodies, coaches, caravans) -----------------------------------------------------------

def _lattice(a0, a1, r, step, extra, nr):
    out = [a0, a1]
    if r > 0.0 and nr > 0:
        for k in range(1, nr + 1):
            t = math.tan(math.radians(45.0 * k / nr))
            out += [a0 + r - r * t, a1 - r + r * t]
        out += [a0 + r, a1 - r]
    lo, hi = a0 + r, a1 - r
    span = hi - lo
    if span > 1e-6:
        n = max(1, int(round(span / step)))
        out += [lo + span * k / n for k in range(n + 1)]
    out += [e for e in extra if a0 < e < a1]
    out = sorted(out)
    res = [out[0]]
    for v in out[1:]:
        if v - res[-1] > 1e-4:
            res.append(v)
    return res


def rbox(g, lo, hi, r, steps, classify, nr=3, breaks=((), (), ()), deform=None, sides="+x-x+y-y+z-z",
         flip=False):
    """A box from lo to hi with edges rounded to r, faces on a lattice that has a line at every break (so a window
    or a stripe has exact edges). classify(side, centre) -> attrs dict, or None for no face; `centre` is the face's
    middle before rounding. deform(Vector) -> Vector bends the result (a raked front). Returns nothing."""
    lo, hi = Vector(lo), Vector(hi)
    lo, hi = (Vector((min(lo[a], hi[a]) for a in range(3))), Vector((max(lo[a], hi[a]) for a in range(3))))
    r = max(0.0, min(r, 0.49 * min(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)))
    lat = [_lattice(lo[a], hi[a], r, steps[a], breaks[a], nr) for a in range(3)]
    inner_lo = lo + Vector((r, r, r))
    inner_hi = hi - Vector((r, r, r))
    cache = {}

    def vid(p):
        key = (round(p[0], 5), round(p[1], 5), round(p[2], 5))
        if key in cache:
            return cache[key]
        v = Vector(p)
        if r > 0.0:
            q = Vector((clamp(v.x, inner_lo.x, inner_hi.x), clamp(v.y, inner_lo.y, inner_hi.y),
                        clamp(v.z, inner_lo.z, inner_hi.z)))
            d = v - q
            if d.length > 1e-9:
                v = q + d.normalized() * r
        if deform is not None:
            v = deform(v)
        i = g.vert(v)
        cache[key] = i
        return i

    # (side, normal axis, value, u axis, v axis): u x v points out of the box.
    specs = [("+x", 0, hi.x, 1, 2), ("-x", 0, lo.x, 2, 1), ("+y", 1, hi.y, 2, 0), ("-y", 1, lo.y, 0, 2),
             ("+z", 2, hi.z, 0, 1), ("-z", 2, lo.z, 1, 0)]
    for side, na, val, ua, va in specs:
        if side not in sides:
            continue
        lu, lv = lat[ua], lat[va]
        for a in range(len(lu) - 1):
            for b in range(len(lv) - 1):
                corners = []
                for (iu, iv) in ((a, b), (a + 1, b), (a + 1, b + 1), (a, b + 1)):
                    p = [0.0, 0.0, 0.0]
                    p[na] = val
                    p[ua] = lu[iu]
                    p[va] = lv[iv]
                    corners.append(p)
                c = [0.0, 0.0, 0.0]
                c[na] = val
                c[ua] = 0.5 * (lu[a] + lu[a + 1])
                c[va] = 0.5 * (lv[b] + lv[b + 1])
                at = classify(side, Vector(c))
                if at is None:
                    continue
                idx = [vid(p) for p in corners]
                if flip:
                    idx.reverse()
                g.face(idx, **at)


def tube_y(g, rings, n, classify, cap_front=True, cap_back=True, x0=0.0):
    """A tube along Y from rings [(y, rx, rz, zc)], n segments round; classify(ring_index, seg_index, angle) ->
    attrs. Ends closed by fans. Wound outwards."""
    ids = []
    for (y, rx, rz, zc) in rings:
        ring = []
        for k in range(n):
            a = 2.0 * math.pi * k / n
            ring.append(g.vert((x0 + rx * math.cos(a), y, zc + rz * math.sin(a))))
        ids.append(ring)
    for i in range(len(rings) - 1):
        for k in range(n):
            k2 = (k + 1) % n
            at = classify(i, k, 2.0 * math.pi * (k + 0.5) / n)
            g.face((ids[i][k], ids[i][k2], ids[i + 1][k2], ids[i + 1][k]), recalc=True, **at)
    if cap_front:
        y, rx, rz, zc = rings[0]
        c = g.vert((x0, y, zc))
        for k in range(n):
            g.face((ids[0][(k + 1) % n], ids[0][k], c), recalc=True, **classify(-1, k, 0.0))
    if cap_back:
        y, rx, rz, zc = rings[-1]
        c = g.vert((x0, y, zc))
        for k in range(n):
            g.face((ids[-1][k], ids[-1][(k + 1) % n], c), recalc=True, **classify(-2, k, 0.0))


def box(g, lo, hi, **attrs):
    """A plain box (six quads), wound outwards."""
    rbox(g, lo, hi, 0.0, (99.0, 99.0, 99.0), lambda side, c: attrs, nr=0)


# --- Wheels ---------------------------------------------------------------------------------------------------------

def wheel(g, x_out, y, r, width, side, det, style="alloy", rim_frac=0.66, twin=False, z=None):
    """A wheel turning about the X axis: its outer face at x_out on `side` (+1 right, -1 left), centre at (y, z).
    style: alloy (five spokes), steel (a lorry's disc with hand holes), plain. twin: a second tyre inside."""
    zc = r if z is None else z
    rr = r * rim_frac
    n = (30, 10, 6)[det]
    uv1 = (-y, zc)
    tyre = {"code": CODE_WHEEL, "col": COL["tyre"], "uv1": uv1}
    total_w = width * (2.08 if twin else 1.0)
    if det == 2:
        prof = [(0.0, 0.02), (r, 0.02)]
    elif det == 1:
        prof = [(0.0, 0.035), (rr * 0.9, 0.03), (rr, 0.012), (r - 0.02, 0.0), (r, 0.04), (r, total_w - 0.03),
                (rr, total_w), (0.0, total_w)]
    else:
        dish = 0.045 if style == "steel" else 0.03
        prof = [(0.0, dish - 0.012), (rr * 0.18, dish - 0.012), (rr * 0.24, dish), (rr * 0.78, dish * 0.6),
                (rr * 0.93, 0.008), (rr, 0.0), (rr + 0.012, 0.004), (lerp(rr, r, 0.55), -0.006),
                (r - 0.025, 0.006), (r, 0.035)]
        if twin:
            prof += [(r, width - 0.03), (r - 0.03, width), (r - 0.03, width + 0.02), (r, width + 0.05)]
        prof += [(r, total_w - 0.035), (r - 0.025, total_w - 0.006), (rr, total_w), (0.0, total_w)]
    rings = []
    for (pr, dx) in prof:
        x = x_out - side * dx
        if pr < 1e-6:
            rings.append([g.vert((x, y, zc))])
            continue
        ring = []
        for k in range(n):
            a = 2.0 * math.pi * (k + 0.5) / n
            ring.append(g.vert((x, y + pr * math.cos(a), zc + pr * math.sin(a))))
        rings.append(ring)
    spokes = 5 if style == "alloy" else 10
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        pr = 0.5 * (prof[i][0] + prof[i + 1][0])
        for k in range(n):
            a = 2.0 * math.pi * (k + 0.5) / n
            if pr < rr * 0.995:
                if style == "alloy":
                    if pr < rr * 0.2:
                        col = COL["hub"]
                    elif pr > rr * 0.85 or det == 2:
                        col = COL["alloy"]
                    else:
                        on = ((a / (2.0 * math.pi) * spokes) % 1.0) < 0.42
                        col = COL["alloy"] if (on or det > 0) else COL["alloy_dark"]
                        if det == 1:
                            col = COL["alloy"] if k % 2 == 0 else lin(0.30)
                elif style == "steel":
                    hole = (rr * 0.5 < pr < rr * 0.75) and ((a / (2.0 * math.pi) * spokes) % 1.0) < 0.38
                    col = COL["alloy_dark"] if (hole and det == 0) else COL["steel_wheel"]
                    if pr < rr * 0.2:
                        col = COL["hub"]
                else:
                    col = COL["steel"]
                if det == 2:
                    # Far off, one disc: a tyre's dark with a little of the rim's light in it.
                    col = lin(0.17)
                at = dict(tyre, col=col)
            else:
                at = tyre
            if len(ra) == 1 and len(rb) == 1:
                continue
            if len(ra) == 1:
                g.face((ra[0], rb[k], rb[(k + 1) % n]), recalc=True, **at)
            elif len(rb) == 1:
                g.face((ra[k], rb[0], ra[(k + 1) % n]), recalc=True, **at)
            else:
                g.face((ra[k], rb[k], rb[(k + 1) % n], ra[(k + 1) % n]), recalc=True, **at)
    g.wheels.append({"y": y, "z": zc, "radius": r, "width": total_w, "side": side, "x_out": x_out})


def axle_pair(g, half_track_out, y, r, width, det, **kw):
    for side in (1, -1):
        wheel(g, side * half_track_out, y, r, width, side, det, **kw)


# --- Decals: patches laid onto what is already built ---------------------------------------------------------------

def decal(g, bvh, origin, direction, w, h, up=(0.0, 0.0, 1.0), nu=4, nv=2, off=0.004, shape=None, lamp=None,
          **attrs):
    """A patch of nu x nv quads laid onto the geometry in `bvh`, cast from `origin` along `direction`: w x h on the
    plane across the direction. shape: four (u, v) corners in -0.5..0.5 (default the rectangle; a trapezoid tilts a
    lamp's edges). lamp: (code, tint, glow size) adds a glow quad at its middle. Returns the hit centre or None."""
    d = Vector(direction).normalized()
    upv = Vector(up)
    right = d.cross(upv)
    if right.length < 1e-6:
        right = d.cross(Vector((0.0, 1.0, 0.0)))
    right.normalize()
    upn = right.cross(d).normalized()
    o = Vector(origin)
    corners = shape or [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]

    def plane_pt(u, v):
        bu = lerp(lerp(corners[0][0], corners[1][0], u), lerp(corners[3][0], corners[2][0], u), v)
        bv = lerp(lerp(corners[0][1], corners[1][1], u), lerp(corners[3][1], corners[2][1], u), v)
        return o + right * (bu * w) + upn * (bv * h)

    grid = []
    for b in range(nv + 1):
        row = []
        for a in range(nu + 1):
            p = plane_pt(a / nu, b / nv)
            hit, nrm, _, _ = bvh.ray_cast(p, d, 50.0)
            if hit is None:
                row.append(None)
                continue
            if nrm.dot(d) > 0.0:
                nrm = -nrm
            row.append(g.vert(hit + nrm * off))
        grid.append(row)
    for b in range(nv):
        for a in range(nu):
            q = (grid[b][a], grid[b][a + 1], grid[b + 1][a + 1], grid[b + 1][a])
            if None in q:
                continue
            # Counter-clockwise seen from where it was cast from: it faces back along the cast.
            g.face(q, **attrs)
    hit, nrm, _, _ = bvh.ray_cast(plane_pt(0.5, 0.5), d, 50.0)
    if hit is None:
        return None
    if nrm.dot(d) > 0.0:
        nrm = -nrm
    if lamp is not None:
        code, tint, size = lamp
        g.lamps.append({"centre": hit + nrm * (off + 0.01), "facing": nrm.copy(), "size": size, "code": code,
                        "tint": tint})
    return hit


def lamp_glow(g, centre, facing, size, code, tint):
    g.lamps.append({"centre": Vector(centre), "facing": Vector(facing).normalized(), "size": size, "code": code,
                    "tint": tint})


def flat_quad(g, centre, normal, w, h, up=(0.0, 0.0, 1.0), **attrs):
    """A free quad w x h at centre facing `normal`."""
    n = Vector(normal).normalized()
    upv = Vector(up)
    right = upv.cross(n)
    if right.length < 1e-6:
        right = Vector((1.0, 0.0, 0.0))
    right.normalize()
    upn = n.cross(right).normalized()
    c = Vector(centre)
    a = c - right * (w * 0.5) - upn * (h * 0.5)
    b = c + right * (w * 0.5) - upn * (h * 0.5)
    cc = c + right * (w * 0.5) + upn * (h * 0.5)
    d = c - right * (w * 0.5) + upn * (h * 0.5)
    quad(g, a, b, cc, d, **attrs)


# --- Mesh, occlusion, export ----------------------------------------------------------------------------------------

def _hemisphere(n):
    dirs = []
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n):
        z = 0.08 + 0.9 * ((i + 0.5) / n)
        r = math.sqrt(max(0.0, 1.0 - z * z))
        th = golden * i
        dirs.append(Vector((r * math.cos(th), r * math.sin(th), z)))
    return dirs


def to_object(name, g, ao_dist=0.55, rays=16):
    """The Geo as a Blender object: faces wound, sharp edges by angle, occlusion baked into the colours, both UV
    maps written. Returns (object, triangle count)."""
    bm = bmesh.new()
    verts = [bm.verts.new(v) for v in g.v]
    made = []
    for idx, at in g.f:
        try:
            f = bm.faces.new([verts[i] for i in idx])
        except ValueError:
            continue
        f.smooth = True
        made.append((f, at))
    bm.faces.ensure_lookup_table()
    rec = [f for f, at in made if at["recalc"]]
    if rec:
        bmesh.ops.recalc_face_normals(bm, faces=rec)
    bm.normal_update()
    bm.verts.ensure_lookup_table()
    # Occlusion per vertex, against the whole model and the ground.
    bvh = g.bvh(extra_ground=True)
    hemi = _hemisphere(rays)
    ao = {}
    for v in bm.verts:
        n = v.normal
        if n.length_squared < 1e-8:
            ao[v.index] = 1.0
            continue
        n = n.normalized()
        ref = Vector((0.0, 0.0, 1.0)) if abs(n.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        t1 = ref.cross(n).normalized()
        t2 = n.cross(t1).normalized()
        o = v.co + n * 0.006
        occ = 0.0
        for hd in hemi:
            rd = t1 * hd.x + t2 * hd.y + n * hd.z
            loc, _, _, dist = bvh.ray_cast(o, rd, ao_dist)
            if loc is not None:
                wgt = 1.0 - dist / ao_dist
                occ += 0.4 + 0.6 * wgt
        open_ = max(0.0, 1.0 - occ / len(hemi) * 1.15)
        ao[v.index] = 0.38 + 0.62 * (open_ ** 0.8)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    tris = sum(len(f.verts) - 2 for f, _ in made)
    bm.free()
    # Per-face attributes, in the order the faces were made.
    attrs = [at for _, at in made]
    col = me.color_attributes.new(name="Color", type='FLOAT_COLOR', domain='CORNER')
    uv1 = me.uv_layers.new(name="UVMap")
    uv2 = me.uv_layers.new(name="UV2")
    flat_c = [0.0] * (len(me.loops) * 4)
    flat_u1 = [0.0] * (len(me.loops) * 2)
    flat_u2 = [0.0] * (len(me.loops) * 2)
    for p in me.polygons:
        at = attrs[p.index]
        c = at["col"]
        lampish = at["code"] in LAMP_CODES or at["code"] in (CODE_GLASS, CODE_RETRO)
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            a = ao[vi] if at["ao"] else 1.0
            if lampish:
                a = 0.75 + 0.25 * a
            flat_c[li * 4:li * 4 + 4] = [to_srgb(c[0] * a), to_srgb(c[1] * a), to_srgb(c[2] * a), 1.0]
            # glTF stores V flipped (1 - v); Godot reads it as stored, so write 1 - the value wanted.
            flat_u1[li * 2:li * 2 + 2] = [at["uv1"][0], 1.0 - at["uv1"][1]]
            flat_u2[li * 2:li * 2 + 2] = [float(at["code"]), 1.0 - at["uv2y"]]
    col.data.foreach_set("color", flat_c)
    uv1.data.foreach_set("uv", flat_u1)
    uv2.data.foreach_set("uv", flat_u2)
    me.color_attributes.active_color_index = 0
    me.uv_layers.active_index = 0
    me.set_sharp_from_angle(angle=math.radians(38.0))
    me.update()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj, tris


def halo_object(name, lamps):
    """One quad a lamp, all four corners at the lamp's middle (a shader spreads them, turned to the eye):
    UV1 the corner (-1..1), UV2 (code, glow size in metres), COLOR_0 the lamp's facing in Godot space, as 0..1."""
    g = Geo()
    for lp in lamps:
        c = lp["centre"]
        f = lp["facing"]
        fg = (f.x, f.z, -f.y)  # Godot axes
        colr = (0.5 + 0.5 * fg[0], 0.5 + 0.5 * fg[1], 0.5 + 0.5 * fg[2])
        ids = []
        for (cu, cv) in ((-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)):
            ids.append((g.vert(c + Vector((cu * 0.002, 0.0, cv * 0.002))), cu, cv))
        g.f.append((tuple(i for i, _, _ in ids), {"code": lp["code"], "col": colr, "uv1": (0.0, 0.0),
                                                   "uv2y": 0.0, "recalc": False, "ao": False,
                                                   "corners": [(cu, cv) for _, cu, cv in ids],
                                                   "size": lp["size"]}))
    bm = bmesh.new()
    verts = [bm.verts.new(v) for v in g.v]
    for idx, at in g.f:
        bm.faces.new([verts[i] for i in idx])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    col = me.color_attributes.new(name="Color", type='FLOAT_COLOR', domain='CORNER')
    uv1 = me.uv_layers.new(name="UVMap")
    uv2 = me.uv_layers.new(name="UV2")
    for p in me.polygons:
        at = g.f[p.index][1]
        for k, li in enumerate(p.loop_indices):
            cu, cv = at["corners"][k]
            col.data[li].color = (at["col"][0], at["col"][1], at["col"][2], 1.0)
            uv1.data[li].uv = (cu, 1.0 - cv)
            uv2.data[li].uv = (float(at["code"]), 1.0 - at["size"])
    me.color_attributes.active_color_index = 0
    me.update()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(path, objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    op_rna = bpy.ops.export_scene.gltf.get_rna_type()
    valid = {p.identifier for p in op_rna.properties}
    kw = {
        "filepath": path,
        "export_format": "GLB",
        "use_selection": True,
        "export_yup": True,
        "export_apply": False,
        "export_normals": True,
        "export_texcoords": True,
        "export_tangents": False,
        "export_materials": "NONE",
        "export_vertex_color": "ACTIVE",
        "export_all_vertex_colors": False,
        "export_cameras": False,
        "export_lights": False,
        "export_extras": False,
        "export_animations": False,
        "export_skins": False,
        "export_morph": False,
    }
    kw = {k: v for k, v in kw.items() if k in valid}
    bpy.ops.export_scene.gltf(**kw)


# --- Manifest -------------------------------------------------------------------------------------------------------

def gd(v):
    """A Blender point as Godot model coordinates, rounded."""
    return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]


def default_out_dir():
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.normpath(os.path.join(here, "..", "..", "app", "environments", "vehicles"))


def out_dir_from_argv():
    argv = sys.argv
    if "--" in argv:
        rest = argv[argv.index("--") + 1:]
        if rest:
            return os.path.abspath(rest[0])
    return default_out_dir()


def lod_distances(length, height):
    size = max(length, height * 2.2)
    return [round(22.0 + 3.0 * size, 1), round(70.0 + 9.0 * size, 1), 900.0]


def export_vehicle(vid, build, meta, out_dir):
    """Builds the three levels with build(det) -> Geo, bakes, exports <vid>.glb and writes its entry into
    vehicles.json beside it (veh_fleet.write_manifest)."""
    reset_scene()
    os.makedirs(out_dir, exist_ok=True)
    objs = []
    lods = []
    g0 = None
    big = max(meta.get("length_hint", 4.5), 6.0) > 6.0
    for det in (0, 1, 2):
        g = build(det)
        if det == 0:
            g0 = g
        obj, tris = to_object("%s_lod%d" % (vid, det), g, ao_dist=1.1 if big else 0.55, rays=(16, 10, 6)[det])
        objs.append(obj)
        lods.append({"mesh": obj.name, "triangles": tris})
        print("  %s lod%d: %d triangles, %d vertices" % (vid, det, tris, len(obj.data.vertices)))
    halo = halo_object("%s_halo" % vid, g0.lamps)
    objs.append(halo)
    path = os.path.join(out_dir, vid + ".glb")
    export_glb(path, objs)
    # Bounds and parts, from the nearest level.
    xs = [v.x for v in g0.v]
    ys = [v.y for v in g0.v]
    zs = [v.z for v in g0.v]
    lo = gd((min(xs), max(ys), min(zs)))
    hi = gd((max(xs), min(ys), max(zs)))
    size = [round(hi[0] - lo[0], 3), round(hi[1] - lo[1], 3), round(hi[2] - lo[2], 3)]
    wheels = []
    for i, w in enumerate(g0.wheels):
        wheels.append({"axle": [round(-w["y"], 4), round(w["z"], 4)], "radius": round(w["radius"], 4),
                       "x_outer": round(w["x_out"], 4), "width": round(w["width"], 4)})
    lamps = {}
    for lp in g0.lamps:
        lamps.setdefault(CODE_NAMES[lp["code"]], []).append(gd(lp["centre"]))
    entry = dict(meta)
    entry.pop("length_hint", None)
    entry.update({
        "file": vid + ".glb",
        "lods": lods,
        "halo": halo.name,
        "halo_count": len(g0.lamps),
        "size": size,
        "aabb": [lo, hi],
        "wheels": wheels,
        "lamps": lamps,
        "lod_distances": lod_distances(size[2], size[1]),
        "points": {k: gd(v) for k, v in sorted(g0.points.items())},
    })
    import veh_fleet
    veh_fleet.write_manifest(out_dir, vid, entry)
    print("EXPORTED %s (%.1f KB)" % (path, os.path.getsize(path) / 1024.0))
    return entry


def main(vid, build, meta):
    export_vehicle(vid, build, meta, out_dir_from_argv())
