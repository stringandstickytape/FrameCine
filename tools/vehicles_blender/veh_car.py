"""Cars, vans and pickups: a lofted body (veh_common.Body) dressed with lamps, plates, grille, mirrors and wheels.

A body script gives a spec (see Body) and an `opt` dict for the dressing, all in metres, s from the nose:
  head: {x, z, w, h, s, wrap, tilt}  the head lamps (x: the middle's distance from the centre line)
  grille: {z, w, h}, intake: {z, w, h}, plate_front_z, fog: {x, z} or None
  tail: {x, z, w, h, s, wrap}  the rear lamp clusters (outer part tail, inner part brake, a strip indicator)
  plate_rear_z, chmsl_z, reflector_z, diffuser: {z, w, h} or None
  mirror_s, mirror_z, handles: [s], handle_z, roof_rails, towbar, wheel_style, wheel_width, track_inset
"""
import math
from mathutils import Vector
import veh_common as vc
from veh_common import COL


def _off(det):
    return (0.004, 0.009, 0.016)[det]


def _res(det, nu, nv):
    if det == 0:
        return nu, nv
    if det == 1:
        return max(1, nu // 3), 1
    return 1, 1


def _cast(g, bvh, body, s_guess, x, z, d, w, h, det, nu=4, nv=2, shape=None, lamp=None, **at):
    d = Vector(d).normalized()
    target = Vector((x, body.y(s_guess), z))
    origin = target - d * 2.5
    nu, nv = _res(det, nu, nv)
    return vc.decal(g, bvh, origin, d, w, h, nu=nu, nv=nv, off=_off(det), shape=shape, lamp=lamp, **at)


def dress_front(g, bvh, body, o, det):
    hd = o["head"]
    for side in (1, -1):
        d = (-side * hd.get("wrap", 0.35), -1.0, -hd.get("tilt", 0.15))
        shape = [(-0.5, -0.5), (0.5, -0.5 + hd.get("slope", 0.12)), (0.5, 0.5), (-0.5, 0.5 - hd.get("slope", 0.0))]
        if side < 0:
            shape = [(-0.5, -0.5 + hd.get("slope", 0.12)), (0.5, -0.5), (0.5, 0.5 - hd.get("slope", 0.0)),
                     (-0.5, 0.5)]
        _cast(g, bvh, body, hd["s"], side * hd["x"], hd["z"], d, hd["w"], hd["h"], det, nu=6, nv=2, shape=shape,
              code=vc.CODE_HEAD, col=COL["head_lens"], lamp=(vc.CODE_HEAD, (1.0, 0.96, 0.88), 0.55))
        if det < 2:
            # The running-lamp strip along the lamp's lower edge, and the indicator at its outer end.
            _cast(g, bvh, body, hd["s"], side * hd["x"], hd["z"] - hd["h"] * 0.36, d, hd["w"] * 0.9, 0.022, det,
                  nu=6, nv=1, code=vc.CODE_DRL, col=COL["drl_lens"],
                  lamp=(vc.CODE_DRL, (0.92, 0.96, 1.0), 0.3) if det == 0 else None)
        if det < 2:
            _cast(g, bvh, body, hd["s"], side * (hd["x"] + hd["w"] * 0.42), hd["z"] + hd["h"] * 0.05, d,
                  hd["w"] * 0.16, hd["h"] * 0.7, det, nu=1, nv=1,
                  code=vc.CODE_IND_R if side > 0 else vc.CODE_IND_L, col=COL["ind_lens"],
                  lamp=(vc.CODE_IND_R if side > 0 else vc.CODE_IND_L, (1.0, 0.5, 0.05), 0.32))
    gr = o.get("grille")
    if gr:
        _cast(g, bvh, body, 0.05, 0.0, gr["z"], (0.0, -1.0, -0.1), gr["w"], gr["h"], det, nu=6, nv=2,
              code=vc.CODE_FIXED, col=COL["grille"])
    it = o.get("intake")
    if it:
        _cast(g, bvh, body, 0.02, 0.0, it["z"], (0.0, -1.0, 0.05), it["w"], it["h"], det, nu=6, nv=1,
              code=vc.CODE_FIXED, col=COL["grille"])
    _cast(g, bvh, body, 0.02, 0.0, o["plate_front_z"], (0.0, -1.0, 0.0), 0.52, 0.111, det, nu=2, nv=1,
          code=vc.CODE_RETRO, col=COL["plate_front"])
    fog = o.get("fog")
    if fog and det == 0:
        for side in (1, -1):
            _cast(g, bvh, body, 0.05, side * fog["x"], fog["z"], (-side * 0.3, -1.0, 0.0), 0.11, 0.05, det, nu=2,
                  nv=1, code=vc.CODE_FIXED, col=COL["head_lens"])


def dress_rear(g, bvh, body, o, det):
    tl = o["tail"]
    L = body.L
    for side in (1, -1):
        d = (-side * tl.get("wrap", 0.45), 1.0, 0.0)
        ind = vc.CODE_IND_R if side > 0 else vc.CODE_IND_L
        # Outer two thirds: the position lamp; the inner third: brake; a strip under: indicator.
        _cast(g, bvh, body, tl["s"], side * (tl["x"] + tl["w"] * 0.17), tl["z"] + tl["h"] * 0.12, d,
              tl["w"] * 0.66, tl["h"] * 0.76, det, nu=4, nv=2, code=vc.CODE_TAIL, col=COL["tail_lens"],
              lamp=(vc.CODE_TAIL, (1.0, 0.06, 0.03), 0.42))
        _cast(g, bvh, body, tl["s"], side * (tl["x"] - tl["w"] * 0.33), tl["z"] + tl["h"] * 0.12, d,
              tl["w"] * 0.34, tl["h"] * 0.76, det, nu=2, nv=2, code=vc.CODE_BRAKE, col=COL["tail_lens"],
              lamp=(vc.CODE_BRAKE, (1.0, 0.03, 0.02), 0.5))
        if det < 2:
            _cast(g, bvh, body, tl["s"], side * tl["x"], tl["z"] - tl["h"] * 0.38, d, tl["w"], tl["h"] * 0.22, det,
                  nu=4, nv=1, code=ind, col=COL["ind_lens"], lamp=(ind, (1.0, 0.5, 0.05), 0.34))
    _cast(g, bvh, body, L - 0.02, 0.0, o["plate_rear_z"], (0.0, 1.0, 0.0), 0.52, 0.111, det, nu=2, nv=1,
          code=vc.CODE_RETRO, col=COL["plate_rear"])
    if o.get("chmsl_z") and det < 2:
        _cast(g, bvh, body, L - 0.3, 0.0, o["chmsl_z"], (0.0, 1.0, -0.5), 0.26, 0.03, det, nu=2, nv=1,
              code=vc.CODE_BRAKE, col=COL["tail_lens"], lamp=(vc.CODE_BRAKE, (1.0, 0.03, 0.02), 0.3))
    if o.get("reflector_z") and det == 0:
        for side in (1, -1):
            _cast(g, bvh, body, L - 0.02, side * (body.half(L - 0.05) - 0.12), o["reflector_z"],
                  (-side * 0.3, 1.0, 0.0), 0.10, 0.03, det, nu=1, nv=1, code=vc.CODE_RETRO, col=COL["retro_red"])
    df = o.get("diffuser")
    if df and det < 2:
        _cast(g, bvh, body, L - 0.02, 0.0, df["z"], (0.0, 1.0, 0.0), df["w"], df["h"], det, nu=4, nv=1,
              code=vc.CODE_FIXED, col=COL["trim"])


def mirrors(g, body, o, det):
    if det == 2:
        return
    s = o["mirror_s"]
    z = o["mirror_z"]
    y = body.y(s)
    w = body.half(s) - 0.06
    mw, md, mh = o.get("mirror_size", (0.21, 0.09, 0.13))
    for side in (1, -1):
        x0, x1 = (w, w + mw) if side > 0 else (-w - mw, -w)
        outer = "+x" if side > 0 else "-x"
        ind = vc.CODE_IND_R if side > 0 else vc.CODE_IND_L

        def cls(sd, c, outer=outer, ind=ind, x0=x0, x1=x1):
            if sd == "-y":
                return {"code": vc.CODE_FIXED, "col": COL["mirror"]}
            if sd == "+y" and c.z < z - mh * 0.25 and abs(c.x) > (abs(x0) + abs(x1)) * 0.5:
                return {"code": ind, "col": COL["ind_lens"]}
            if sd == "-z":
                return {"code": vc.CODE_FIXED, "col": COL["trim"]}
            return {"code": vc.CODE_BODY}
        nr = (2, 1, 0)[det]
        vc.rbox(g, (x0, y - md * 0.5, z - mh * 0.5), (x1, y + md * 0.5, z + mh * 0.5), 0.035 if nr else 0.0,
                (0.1, 0.1, 0.1) if det == 0 else (9.0, 9.0, 9.0), cls, nr=nr,
                breaks=((), (), (z - mh * 0.25,)) if det == 0 else ((), (), ()),
                sides="+x-x+y-y+z-z")
        if det == 0:
            vc.lamp_glow(g, (x1 if side > 0 else x0, y + md * 0.5 + 0.01, z - mh * 0.38), (side * 0.6, 0.6, 0.0),
                         0.22, ind, (1.0, 0.5, 0.05))


def side_glass(g, bvh, body, o, det):
    """Windows laid on as patches (a van's or pickup's, whose glass is not the whole band above the belt):
    side_glass [(s0, s1, z0, z1)] on both sides; rear_glass [(x0, x1, z0, z1)] on the back."""
    for (s0, s1, z0, z1) in o.get("side_glass", []):
        for side in (1, -1):
            _cast(g, bvh, body, 0.5 * (s0 + s1), side * 2.0, 0.5 * (z0 + z1), (-side, 0.0, 0.0), s1 - s0, z1 - z0,
                  det, nu=3, nv=2, code=vc.CODE_GLASS, col=COL["glass"], uv1=(z0, 2.0 * body.half(s0) * 0.9),
                  uv2y=z1 - z0)
    for (x0, x1, z0, z1) in o.get("rear_glass", []):
        _cast(g, bvh, body, body.L - 0.02, 0.5 * (x0 + x1), 0.5 * (z0 + z1), (0.0, 1.0, 0.0), x1 - x0, z1 - z0,
              det, nu=2, nv=2, code=vc.CODE_GLASS, col=COL["glass"], uv1=(z0, body.L * 0.8), uv2y=z1 - z0)


def handles(g, bvh, body, o, det):
    if det != 0:
        return
    for s in o.get("handles", []):
        for side in (1, -1):
            _cast(g, bvh, body, s, side * 2.0, o["handle_z"], (-side, 0.0, 0.0), 0.14, 0.028, det, nu=1, nv=1,
                  code=vc.CODE_BODY if not o.get("black_handles") else vc.CODE_FIXED, col=COL["trim"])


def roof_rails(g, body, o, det):
    rr = o.get("roof_rails")
    if not rr or det == 2:
        return
    s0, s1 = rr
    z = max(body.top(s) for s in (s0, s1, 0.5 * (s0 + s1))) + body.crown * 0.1
    for side in (1, -1):
        x = side * (body.half(0.5 * (s0 + s1)) - body.tumble(0.5 * (s0 + s1)) - 0.02)
        vc.box(g, (x - 0.025, body.y(s1), body.top(s1) - 0.01), (x + 0.025, body.y(s0), z + 0.045),
               code=vc.CODE_FIXED, col=COL["trim"])


def towbar(g, body, o, det):
    tb = o.get("towbar")
    if not tb:
        return
    L = body.L
    y = body.y(L)
    z = tb["z"]
    vc.box(g, (-0.04, y - 0.16, z - 0.04), (0.04, y + 0.15, z + 0.04), code=vc.CODE_FIXED, col=COL["chassis"])
    if det < 2:
        vc.box(g, (-0.025, y - 0.13, z + 0.04), (0.025, y - 0.09, z + 0.10), code=vc.CODE_FIXED, col=COL["metal"])
    g.points["tow_ball"] = Vector((0.0, y - 0.11, z + 0.10))


def make_spec(L, half, H, fo, wb, r, nose=0.74, bonnet=0.95, belt=0.97, belt_rise=0.06, ws=(1.1, 2.0),
              roof_end=None, tail="hatch", clearance=0.17, boot=None, pillars=None, tumble=0.19, crown=0.035,
              tail_top=None, cab_end=None, quarter=True, black_b=True, shut=None, cladding=False, roof_black=False):
    """A body spec (veh_common.Body) from a few dimensions. tail: hatch (a steep rear screen to a tailgate), estate
    (the roof to the back, an upright screen), saloon (a sloping screen to a boot deck at `boot`), box (a van or
    people carrier: square to the back), pickup (a cab to `cab_end`, then a covered load bed at the belt)."""
    ro = L - fo - wb
    ws0, ws1 = ws
    roof = H - crown
    # Noses of the 2010s and 2020s are high and blunt (pedestrian rules): never far under the bonnet's line.
    nose = max(nose, bonnet - 0.10)
    top = [(0.0, nose), (0.04, nose + 0.045), (0.12, nose + 0.075), (ws0 * 0.5, bonnet - 0.02), (ws0, bonnet),
           (lerp_(ws0, ws1, 0.5), lerp_(bonnet, roof, 0.56)), (ws1, roof - 0.02), (ws1 + 0.35, roof)]
    rs = None
    if tail == "hatch":
        re = roof_end if roof_end else L - 0.6
        tt = tail_top if tail_top else belt + belt_rise - 0.02
        top += [(re - 0.6, roof - 0.01), (re - 0.1, roof - 0.04), (re + 0.06, roof - 0.10), (L - 0.11, tt + 0.03),
                (L - 0.04, tt - 0.03), (L, tt - 0.09)]
        rs = (re + 0.02, L - 0.11)
    elif tail == "estate":
        top += [(L - 0.6, roof - 0.01), (L - 0.26, roof - 0.04), (L - 0.2, roof - 0.08),
                (L - 0.07, belt + belt_rise + 0.02), (L, belt + belt_rise - 0.08)]
        rs = (L - 0.21, L - 0.07)
    elif tail == "saloon":
        re = roof_end if roof_end else L - 1.4
        bt = boot if boot else L - 0.45
        deck = belt + belt_rise + 0.04
        top += [(re - 0.4, roof - 0.01), (re, roof - 0.05), (lerp_(re, bt, 0.5), lerp_(roof, deck, 0.6)),
                (bt, deck + 0.02), (L - 0.12, deck), (L - 0.03, deck - 0.05), (L, deck - 0.12)]
        rs = (re + 0.03, bt - 0.02)
    elif tail == "box":
        top += [(L - 0.15, roof - 0.01), (L - 0.04, roof - 0.04), (L, roof - 0.12)]
    elif tail == "pickup":
        ce = cab_end
        bed = belt + belt_rise + 0.03
        top += [(ce - 0.3, roof - 0.01), (ce - 0.05, roof - 0.03), (ce, roof - 0.07), (ce + 0.02, bed + 0.02),
                (ce + 0.06, bed), (L - 0.05, bed), (L, bed - 0.03)]
        rs = (ce - 0.04, ce + 0.03)
    belt_c = [(0.0, nose), (ws0, belt), (L - 0.3, belt + belt_rise), (L, belt + belt_rise)]
    halfc = [(0.0, half - 0.17), (0.07, half - 0.08), (0.22, half - 0.025), (0.6, half - 0.005), (1.0, half),
             (L - 0.7, half), (L - 0.25, half - 0.015), (L - 0.07, half - 0.05), (L, half - 0.10)]
    bottom = [(0.0, clearance + 0.11), (fo * 0.45, clearance + 0.045), (fo, clearance), (fo + wb, clearance),
              (L - ro * 0.4, clearance + 0.07), (L, clearance + 0.2)]
    if pillars is None:
        b = fo + wb * 0.52
        c = fo + wb - 0.33
        pillars = [(ws0 + 0.18, b - 0.05), (b + 0.05, c)]
        if quarter and rs:
            pillars.append((c + 0.07, rs[0] - 0.08))
    if shut is None:
        shut = [fo + r + 0.12, fo + wb * 0.52, fo + wb - r - 0.07]
    return {
        "L": L, "axles": [fo, fo + wb], "wheel_r": r, "top": top, "belt": belt_c, "half": halfc, "bottom": bottom,
        "tumble": [(0.0, tumble)], "crown": crown, "ws": (ws0, ws1), "rs": rs, "windows": pillars,
        "black_gaps": [0] if black_b else [], "shut": shut, "cladding": cladding, "roof_black": roof_black,
        "keys": [ws1 + 0.35],
    }


def make_opt(sp, **over):
    """The dressing for a body spec, placed from its lines; `over` replaces any entry (a dict entry is merged)."""
    L = sp["L"]
    top = vc.Curve(sp["top"])
    belt = vc.Curve(sp["belt"])
    half = vc.Curve(sp["half"])(1.0)
    nose = top(0.0)
    clearance = sp["bottom"][2][1]
    fo, ra = sp["axles"]
    rs = sp.get("rs")
    tail_z = (top(rs[1]) - 0.07) if rs else (belt(L) - 0.02)
    o = {
        "head": {"x": half - 0.27, "z": nose + 0.055, "w": 0.36, "h": 0.10, "s": 0.10, "wrap": 0.5, "tilt": 0.35,
                 "slope": 0.25},
        "grille": {"z": nose - 0.085, "w": 0.68, "h": 0.10},
        "intake": {"z": clearance + 0.22, "w": 2.0 * half - 0.62, "h": 0.14},
        "plate_front_z": nose - 0.215,
        "fog": {"x": half - 0.22, "z": clearance + 0.23},
        "tail": {"x": half - 0.21, "z": tail_z, "w": 0.34, "h": 0.12, "s": L - 0.08, "wrap": 0.55},
        "plate_rear_z": tail_z - 0.24,
        "chmsl_z": (top(rs[0]) - 0.04) if rs else None,
        "reflector_z": clearance + 0.27,
        "diffuser": {"z": clearance + 0.21, "w": 2.0 * half - 0.6, "h": 0.07},
        "mirror_s": sp["ws"][0] + 0.22, "mirror_z": belt(sp["ws"][0] + 0.22) + 0.075,
        "handles": [fo + (ra - fo) * 0.52 - 0.3, ra - 0.47], "handle_z": belt(2.0) - 0.085,
    }
    for k, v in over.items():
        if isinstance(v, dict) and isinstance(o.get(k), dict):
            o[k] = dict(o[k], **v)
        else:
            o[k] = v
    return o


def lerp_(a, b, t):
    return a + (b - a) * t


def build(sp, o, det):
    g = vc.Geo()
    body = vc.Body(sp)
    body.build(g, det)
    bvh = g.bvh()
    dress_front(g, bvh, body, o, det)
    dress_rear(g, bvh, body, o, det)
    side_glass(g, bvh, body, o, det)
    handles(g, bvh, body, o, det)
    mirrors(g, body, o, det)
    roof_rails(g, body, o, det)
    towbar(g, body, o, det)
    r = sp["wheel_r"]
    for a in sp["axles"]:
        x = body.half(a) - o.get("track_inset", 0.035)
        vc.axle_pair(g, x, body.y(a), r, o.get("wheel_width", 0.205), det, style=o.get("wheel_style", "alloy"),
                     rim_frac=o.get("rim_frac", 0.66))
    return g
