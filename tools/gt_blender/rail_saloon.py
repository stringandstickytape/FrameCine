"""A modern British first-class open saloon, for the road rooms' Cabin setting (rail_saloon): the whole model in one script.

The frame is gt_common's (Blender Z up, +Y the direction of travel; the viewer's seat at the origin, eyes 1.2 m up,
the floor z = 0). The viewer sits in a single window seat on the left, facing forward, across a table from an empty
seat. Seats are 2 + 1 in facing bays with tables, a big window to each bay on both sides, no glass anywhere: the app
draws the panes. The app's film screen hangs from the ceiling 2.35 m ahead (screen_mount).

It writes the same eight draw groups and seven anchors as the other cabins (pass4_bake_export.py does the merge, the
contact shade in the vertex colours and the export). A carriage has no windscreen, wipers, dials, clock or dash
screen: those anchors are kept, out of sight beyond the front vestibule's far wall, so the room loads as the others do.
No people, no text, no marks or colours of any maker or operator.

Run: blender -b --python tools/gt_blender/rail_saloon.py   (GT_BLEND and GT_GLB as pass4_bake_export.py)
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gt_common as gc
import pass4_bake_export as p4

SHELL = "01_Shell_Greenhouse"
COCKPIT = "02_Cockpit_Dash"
SEATS = "03_Seats_Console"
CARDS = "04_DoorCards"
ANCHORS = "05_Anchors"

# The film screen's frame: the plane of the picture, its middle across, its width (16:9) and its lower edge.
SCREEN_Y = 2.35
SCREEN_X = 0.30
SCREEN_W = 1.30
SCREEN_BOTTOM = 1.02
SCREEN_H = SCREEN_W * 9.0 / 16.0

# The inside of the body.
XL = -0.42           # the left wall's inner face
XR = 2.28            # the right wall's inner face
XMID = (XL + XR) * 0.5
REAR = -5.20         # the rear bulkhead's inner face
FRONT = 10.80        # the front bulkhead's inner face
CEIL = 2.25
SILL = 0.80
HEAD = 1.80
WALL_T = 0.10        # the side walls: lining and body ...
SKIN_T = 0.02        # ... of which the outer skin
COVE_Z = 1.96        # where the cove leaves the wall
COVE_R = 0.32        # how far in it reaches the flat of the ceiling
AISLE = (0.33, 0.93)
DOOR_X = (0.23, 1.03)   # the end doors, on the aisle's line
DOOR_H = 2.00
VEST_D = 1.50           # the vestibules beyond the end doors

# The bays: the viewer's table is the middle of bay 0; seats face each other 1.42 m apart across it.
BAY0 = 0.71
BAY_PITCH = 2.10
BAYS = range(-2, 5)
FACE_HALF = 0.71
WIN_W = 1.80         # each bay's window, on its table's middle; the pillars between are 0.30
TILT = 5.0           # the seat backs' lean (deg)
BACK_FACE = 0.17     # the seat back's face behind the seat's middle
BACK_T = 0.065
SHELL_T = 0.015

RAIL_MATS = {
    "rail_cream": {"color": (0.80, 0.77, 0.70, 1.0), "rough": 0.8, "metal": 0.0},
    "rail_lining": {"color": (0.62, 0.60, 0.56, 1.0), "rough": 0.7, "metal": 0.0},
    "rail_gloss": {"color": (0.02, 0.02, 0.025, 1.0), "rough": 0.1, "metal": 0.0},
    "rail_dark": {"color": (0.025, 0.026, 0.03, 1.0), "rough": 0.7, "metal": 0.0},
    "rail_case": {"color": (0.20, 0.25, 0.30, 1.0), "rough": 0.4, "metal": 0.0},
    "rail_brass": {"color": (0.82, 0.62, 0.32, 1.0), "rough": 0.25, "metal": 1.0},
}
RAIL_GROUPS = {
    "rail_cream": ("GT_mat_soft_trim", (0.820, 0.790, 0.720), True),
    "rail_lining": ("GT_mat_soft_trim", (0.640, 0.615, 0.570), True),
    "rail_gloss": ("GT_mat_hard_trim", (0.030, 0.032, 0.040), True),
    "rail_dark": ("GT_mat_hard_trim", (0.022, 0.023, 0.026), True),
    "rail_case": ("GT_mat_hard_trim", (0.200, 0.250, 0.300), True),
    "rail_brass": ("GT_mat_metal", (0.820, 0.620, 0.320), True),
    "mat_headliner": ("GT_mat_soft_trim", (0.870, 0.850, 0.790), True),
    "mat_carpet": ("GT_mat_soft_trim", (0.120, 0.125, 0.165), True),
}

SEG = [3]   # bevel segments for soft boxes (fewer in the far bays)


def materials():
    mats = gc.build_materials()
    for name, s in RAIL_MATS.items():
        mat = bpy.data.materials.get(name) or bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is not None:
            gc._set_input(bsdf, ["Base Color"], s["color"])
            gc._set_input(bsdf, ["Roughness"], s["rough"])
            gc._set_input(bsdf, ["Metallic"], s["metal"])
        mat.diffuse_color = s["color"]
        mats[name] = mat
    return mats


def _finish(obj, mat, col, crisp_angle=30.0):
    gc.assign_mat(obj, mat)
    gc.link_obj(obj, col)
    sp = obj.modifiers.new("Split", "EDGE_SPLIT")
    sp.split_angle = math.radians(crisp_angle)
    gc.set_smooth(obj)
    return obj


def box(name, mat, col, lo, hi, soft=0.0, rot=None, pivot=None, seg=None):
    """A box from corner to corner. soft > 0: its edges rounded by that much (a cushion); else crisp, its faces
    flat. rot (deg, XYZ) turns it about its middle, or about pivot; seg: the rounding's segments (default SEG)."""
    lo = Vector(lo)
    hi = Vector(hi)
    c = (lo + hi) * 0.5
    h = (hi - lo) * 0.5
    verts = [(sx * h.x, sy * h.y, sz * h.z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    obj.location = c
    if rot is not None:
        obj.rotation_euler = Euler([math.radians(a) for a in rot], 'XYZ')
        if pivot is not None:
            p = Vector(pivot)
            obj.location = p + obj.rotation_euler.to_matrix() @ (c - p)
    gc.assign_mat(obj, mat)
    gc.link_obj(obj, col)
    if soft > 0.0:
        bev = obj.modifiers.new("Bevel", "BEVEL")
        bev.width = min(soft, min(h.x, h.y, h.z) * 0.9)
        bev.segments = seg or SEG[0]
    else:
        sp = obj.modifiers.new("Split", "EDGE_SPLIT")
        sp.split_angle = math.radians(30.0)
    gc.set_smooth(obj)
    return obj


def room_box(name, mat, col, lo, hi, skip=None):
    """A box seen from inside (its faces turned in). skip: the face to leave out, '-y' or '+y'."""
    lo = Vector(lo)
    hi = Vector(hi)
    c = (lo + hi) * 0.5
    h = (hi - lo) * 0.5
    verts = [(sx * h.x, sy * h.y, sz * h.z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = {"-x": (0, 1, 3, 2), "+x": (4, 6, 7, 5), "-y": (0, 4, 5, 1), "+y": (2, 3, 7, 6), "-z": (0, 2, 6, 4), "+z": (1, 5, 7, 3)}
    fl = [tuple(reversed(f)) for k, f in faces.items() if k != skip]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], fl)
    me.update()
    obj = bpy.data.objects.new(name, me)
    obj.location = c
    return _finish(obj, mat, col)


def prism(name, mat, col, prof, y0, y1, angle=30.0):
    """A solid from a closed outline [(x, z), ...] run along y from y0 to y1."""
    bm = bmesh.new()
    a = [bm.verts.new((u, y0, v)) for u, v in prof]
    b = [bm.verts.new((u, y1, v)) for u, v in prof]
    n = len(prof)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    return _finish(obj, mat, col, angle)


def cyl(name, mat, col, a, b, r, n=14):
    """A rod from a to b."""
    obj = gc.sweep_tube(name, [Vector(a), Vector(b)], gc.circle_profile(r, n=n), mat, col, cap_ends=True)
    sp = obj.modifiers.new("Split", "EDGE_SPLIT")
    sp.split_angle = math.radians(50.0)
    return obj


def cone(name, mat, col, x, y, z0, z1, r0, r1, n=24):
    """A truncated cone standing upright at (x, y)."""
    rings = []
    for z, r in ((z0, r0), (z1, r1)):
        rings.append([Vector((x + r * math.cos(2 * math.pi * i / n), y + r * math.sin(2 * math.pi * i / n), z)) for i in range(n)])
    obj = gc.loft_rings(name, rings, mat, col, closed_u=True, cap_ends=True)
    sp = obj.modifiers.new("Split", "EDGE_SPLIT")
    sp.split_angle = math.radians(50.0)
    return obj


def anchor(name, loc, rot):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.05
    e.location = Vector(loc)
    e.rotation_euler = rot
    gc.link_obj(e, ANCHORS)
    return e


def bay_mid(k):
    return BAY0 + BAY_PITCH * k


def windows():
    return [(bay_mid(k) - WIN_W * 0.5, bay_mid(k) + WIN_W * 0.5) for k in BAYS]


def solid_spans():
    """The side walls between and beyond the windows, along y."""
    w = windows()
    out = [(REAR, w[0][0])]
    for a, b in zip(w, w[1:]):
        out.append((a[1], b[0]))
    out.append((w[-1][1], FRONT))
    return out


def wx(side, d0, d1):
    """An x span measured from a side wall's inner face: side -1 left, 1 right; d > 0 into the wall, d < 0 into the
    carriage."""
    xi = XL if side < 0 else XR
    return tuple(sorted((xi + side * d0, xi + side * d1)))


def mirror_x(prof):
    return [(2.0 * XMID - x, z) for x, z in prof]


# ---------------------------------------------------------------------------------------------------- the body

def side_wall(m, side):
    body = wx(side, 0.0, WALL_T - SKIN_T)
    skin = wx(side, WALL_T - SKIN_T, WALL_T)
    y0, y1 = REAR - 0.10, FRONT + 0.10
    for xs, low, up, top in ((body, "rail_lining", "rail_cream", COVE_Z), (skin, "mat_paint", "mat_paint", CEIL + 0.06)):
        box("RS_WallLow", m[low], SHELL, (xs[0], y0, 0.0), (xs[1], y1, SILL))
        box("RS_WallHead", m[up], SHELL, (xs[0], y0, HEAD), (xs[1], y1, top))
        for a, b in solid_spans():
            box("RS_Pillar", m[up], SHELL, (xs[0], a if a > REAR + 0.01 else y0, SILL), (xs[1], b if b < FRONT - 0.01 else y1, HEAD))
    # A heater along the foot of the wall, with a bright top edge.
    xa, xb = wx(side, 0.005, -0.06)
    box("RS_Heater", m["mat_dark_trim"], CARDS, (xa, REAR, 0.005), (xb, FRONT, 0.20))
    xa, xb = wx(side, 0.0, -0.062)
    box("RS_HeaterTop", m["mat_alloy"], CARDS, (xa, REAR, 0.20), (xb, FRONT, 0.208))
    for w0, w1 in windows():
        # A moulded surround on the inner face, sides and head; the sill is a walnut ledge.
        xa, xb = wx(side, 0.005, -0.015)
        box("RS_WinSurroundT", m["rail_cream"], CARDS, (xa, w0 - 0.05, HEAD), (xb, w1 + 0.05, HEAD + 0.05))
        for ya, yb in ((w0 - 0.05, w0), (w1, w1 + 0.05)):
            box("RS_WinSurroundS", m["rail_cream"], CARDS, (xa, ya, SILL), (xb, yb, HEAD))
        xa, xb = wx(side, WALL_T - 0.035, -0.08)
        box("RS_WinLedge", m["mat_walnut"], CARDS, (xa, w0 - 0.03, 0.78), (xb, w1 + 0.03, 0.805), seg=1, soft=0.004)
        xa, xb = wx(side, -0.078, -0.084)
        box("RS_WinLedgeNose", m["mat_chrome"], CARDS, (xa, w0, 0.782), (xb, w1, 0.80))
        # The glazing rubber, deep in the reveal, where the app's pane sits.
        xa, xb = wx(side, WALL_T - 0.05, WALL_T - 0.006)
        box("RS_WinRubberT", m["mat_dark_trim"], SHELL, (xa, w0, HEAD - 0.022), (xb, w1, HEAD + 0.005))
        box("RS_WinRubberB", m["mat_dark_trim"], SHELL, (xa, w0, SILL - 0.005), (xb, w1, SILL + 0.022))
        for ya, yb in ((w0 - 0.005, w0 + 0.022), (w1 - 0.022, w1 + 0.005)):
            box("RS_WinRubberS", m["mat_dark_trim"], SHELL, (xa, ya, SILL), (xb, yb, HEAD))


def ceiling(m):
    y0, y1 = REAR - 0.10, FRONT + 0.10
    arc = []
    for i in range(7):
        t = math.radians(90.0 * i / 6)
        arc.append((XL + COVE_R - COVE_R * math.cos(t), COVE_Z + (CEIL - COVE_Z) * math.sin(t)))
    prof = arc + [(XL + COVE_R, CEIL + 0.06), (XL - WALL_T + SKIN_T, CEIL + 0.06), (XL - WALL_T + SKIN_T, COVE_Z)]
    prism("RS_Cove", m["mat_headliner"], SHELL, prof, y0, y1, angle=20.0)
    prism("RS_Cove", m["mat_headliner"], SHELL, mirror_x(prof), y0, y1, angle=20.0)
    box("RS_Ceiling", m["mat_headliner"], SHELL, (XL + COVE_R, y0, CEIL), (XR - COVE_R, y1, CEIL + 0.06))
    # A line of light where each cove leaves the wall, over the luggage racks.
    for side in (-1, 1):
        xa, xb = wx(side, 0.0, -0.022)
        box("RS_CoveLight", m["mat_cove"], SHELL, (xa, REAR + 0.2, COVE_Z - 0.006), (xb, FRONT - 0.2, COVE_Z + 0.022))
    # The strip light down the middle, air slots either side, and small round speakers.
    box("RS_StripFrame", m["mat_alloy"], SHELL, (XMID - 0.10, REAR + 0.35, CEIL - 0.014), (XMID + 0.10, FRONT - 0.35, CEIL + 0.01))
    box("RS_StripLight", m["mat_dome"], SHELL, (XMID - 0.08, REAR + 0.38, CEIL - 0.02), (XMID + 0.08, FRONT - 0.38, CEIL - 0.012))
    for s in (-1, 1):
        x = XMID + s * 0.36
        box("RS_AirSlot", m["mat_dark_trim"], SHELL, (x - 0.018, REAR + 0.5, CEIL - 0.004), (x + 0.018, FRONT - 0.5, CEIL + 0.01))
    for k in BAYS:
        for x in (0.10, 1.60):
            y = bay_mid(k)
            cyl("RS_CeilSpkRim", m["mat_alloy"], SHELL, (x, y, CEIL + 0.01), (x, y, CEIL - 0.004), 0.072, n=12)
            cyl("RS_CeilSpk", m["mat_dark_trim"], SHELL, (x, y, CEIL + 0.01), (x, y, CEIL - 0.006), 0.06, n=12)


def floor(m):
    box("RS_FloorPan", m["mat_dark_trim"], SHELL, (XL - WALL_T, REAR - 0.10, -0.06), (XR + WALL_T, FRONT + 0.10, 0.0))
    box("RS_Carpet", m["mat_carpet"], SHELL, (XL, REAR, 0.0), (XR, FRONT, 0.012))
    # Bright covers over the seat tracks along both edges of the aisle.
    for x in AISLE:
        box("RS_TrackCover", m["mat_alloy"], SHELL, (x - 0.012, REAR + 0.05, 0.008), (x + 0.012, FRONT - 0.05, 0.017))


def luggage_racks(m):
    """A slim rack of smoked glass on bright brackets over the windows, both sides, with reading lights under it."""
    y0, y1 = REAR + 0.62, FRONT - 0.62
    for side in (-1, 1):
        xa, xb = wx(side, 0.0, -0.32)
        box("RS_RackGlass", m["mat_mirror"], CARDS, (xa, y0, 1.872), (xb, y1, 1.882))
        xa, xb = wx(side, -0.24, -0.30)
        box("RS_RackCarrier", m["mat_alloy"], CARDS, (xa, y0, 1.85), (xb, y1, 1.868))
        xf = wx(side, -0.31, -0.31)[0]
        cyl("RS_RackRail", m["mat_chrome"], CARDS, (xf, y0, 1.90), (xf, y1, 1.90), 0.011, n=10)
        brackets = [y0 + 0.01] + [bay_mid(k) + WIN_W * 0.5 + 0.15 for k in BAYS[:-1]] + [y1 - 0.01]
        for by in brackets:
            xa, xb = wx(side, 0.005, -0.325)
            box("RS_RackBracket", m["mat_alloy"], CARDS, (xa, by - 0.008, 1.845), (xb, by + 0.008, 1.915))
        # A reading light under the carrier over each row of seats.
        xr = wx(side, -0.27, -0.27)[0]
        for k in BAYS:
            for y in (bay_mid(k) - FACE_HALF, bay_mid(k) + FACE_HALF):
                cyl("RS_ReadLight", m["mat_dome"], CARDS, (xr, y, 1.852), (xr, y, 1.846), 0.02, n=8)


def bulkhead(m, yf, dirn):
    """An end of the saloon at y = yf; dirn 1: the saloon lies towards +y (the rear end), -1 (the front)."""
    def yr(d0, d1):
        return tuple(sorted((yf + dirn * d0, yf + dirn * d1)))
    dx0, dx1 = DOOR_X
    ya, yb = yr(-0.10, 0.0)
    box("RS_Bulkhead", m["rail_cream"], SHELL, (XL, ya, 0.0), (dx0, yb, CEIL + 0.02))
    box("RS_Bulkhead", m["rail_cream"], SHELL, (dx1, ya, 0.0), (XR, yb, CEIL + 0.02))
    box("RS_Bulkhead", m["rail_cream"], SHELL, (dx0, ya, DOOR_H), (dx1, yb, CEIL + 0.02))
    # Veneered panels below a bright rail, a dark kick strip at the foot.
    ya, yb = yr(-0.005, 0.012)
    for x0, x1 in ((XL + 0.08, dx0 - 0.10), (dx1 + 0.10, XR - 0.08)):
        box("RS_BulkVeneer", m["mat_walnut"], CARDS, (x0, ya, 0.11), (x1, yb, 1.10), seg=1, soft=0.004)
    ya, yb = yr(-0.005, 0.018)
    for x0, x1 in ((XL + 0.01, dx0 - 0.05), (dx1 + 0.05, XR - 0.01)):
        box("RS_BulkRail", m["mat_chrome"], CARDS, (x0, ya, 1.125), (x1, yb, 1.14))
        box("RS_BulkKick", m["mat_dark_trim"], CARDS, (x0, yr(-0.005, 0.008)[0], 0.0), (x1, yr(-0.005, 0.008)[1], 0.09))
    # A bright architrave round the door.
    ya, yb = yr(-0.01, 0.02)
    box("RS_DoorJamb", m["mat_alloy"], CARDS, (dx0 - 0.05, ya, 0.0), (dx0, yb, DOOR_H + 0.05))
    box("RS_DoorJamb", m["mat_alloy"], CARDS, (dx1, ya, 0.0), (dx1 + 0.05, yb, DOOR_H + 0.05))
    box("RS_DoorHead", m["mat_alloy"], CARDS, (dx0 - 0.05, ya, DOOR_H), (dx1 + 0.05, yb, DOOR_H + 0.05))
    # The sliding door, shut: a frame of brushed metal round a tall pane (left open: the app draws no glass here, the
    # vestibule beyond is dark).
    ya, yb = yr(-0.075, -0.04)
    st = 0.09
    box("RS_DoorStile", m["mat_alloy"], CARDS, (dx0, ya, 0.0), (dx0 + st, yb, DOOR_H))
    box("RS_DoorStile", m["mat_alloy"], CARDS, (dx1 - st, ya, 0.0), (dx1, yb, DOOR_H))
    box("RS_DoorTop", m["mat_alloy"], CARDS, (dx0 + st, ya, DOOR_H - 0.12), (dx1 - st, yb, DOOR_H))
    box("RS_DoorKick", m["mat_alloy"], CARDS, (dx0 + st, ya, 0.0), (dx1 - st, yb, 0.45))
    ya, yb = yr(-0.08, -0.035)
    g = 0.014
    box("RS_DoorSeal", m["mat_dark_trim"], CARDS, (dx0 + st - 0.002, ya, 0.45), (dx0 + st + g, yb, DOOR_H - 0.12))
    box("RS_DoorSeal", m["mat_dark_trim"], CARDS, (dx1 - st - g, ya, 0.45), (dx1 - st + 0.002, yb, DOOR_H - 0.12))
    box("RS_DoorSeal", m["mat_dark_trim"], CARDS, (dx0 + st, ya, 0.448), (dx1 - st, yb, 0.45 + g))
    box("RS_DoorSeal", m["mat_dark_trim"], CARDS, (dx0 + st, ya, DOOR_H - 0.12 - g), (dx1 - st, yb, DOOR_H - 0.118))
    # The door's push button beside it.
    bx = dx1 + 0.16
    yb0 = yf + dirn * 0.0
    cyl("RS_DoorBtnRim", m["mat_chrome"], CARDS, (bx, yb0 - dirn * 0.004, 1.30), (bx, yb0 + dirn * 0.012, 1.30), 0.04, n=20)
    cyl("RS_DoorBtn", m["mat_dark_trim"], CARDS, (bx, yb0, 1.30), (bx, yb0 + dirn * 0.016, 1.30), 0.03, n=20)
    # The vestibule beyond: dark, a gangway's frame opposite, two grab poles, the outside doors' outlines.
    va, vb = yr(-0.10, -0.10 - VEST_D)
    room_box("RS_Vestibule", m["rail_dark"], SHELL, (XL - WALL_T, va, -0.06), (XR + WALL_T, vb, CEIL + 0.06),
             skip="+y" if dirn > 0 else "-y")
    yfar = yf - dirn * (0.10 + VEST_D)
    ya, yb = sorted((yfar, yfar + dirn * 0.02))
    for x0, x1 in ((0.22, 0.28), (0.98, 1.04)):
        box("RS_GangwayJamb", m["mat_alloy"], SHELL, (x0, ya, 0.0), (x1, yb, 2.0))
    box("RS_GangwayHead", m["mat_alloy"], SHELL, (0.22, ya, 1.98), (1.04, yb, 2.04))
    ym = yf - dirn * (0.10 + VEST_D * 0.5)
    for x in (-0.05, 1.31):
        cyl("RS_VestPole", m["mat_chrome"], SHELL, (x, ym, -0.01), (x, ym, CEIL + 0.01), 0.017)
    for side in (-1, 1):
        xa, xb = wx(side, WALL_T, WALL_T - 0.02)
        for ya, yb in ((ym - 0.62, ym - 0.56), (ym + 0.56, ym + 0.62)):
            box("RS_VestDoorEdge", m["mat_alloy"], SHELL, (xa, ya, 0.0), (xb, yb, 1.95))
        box("RS_VestDoorHead", m["mat_alloy"], SHELL, (xa, ym - 0.62, 1.95), (xb, ym + 0.62, 2.0))


# ---------------------------------------------------------------------------------------------------- furniture

def armchair(m, x, y, f, arms, back="full"):
    """An armchair centred (x, y), facing f (1 forward, -1 rearward). arms: [(x0, x1), ...] the arms it carries.
    back: 'full' (back and headrest to 1.15), 'low' (to 1.0, no headrest), 'own' (the viewer's: to 0.95)."""
    def ys(v0, v1):
        return tuple(sorted((y + f * v0, y + f * v1)))
    hw = 0.245
    # A dark pedestal on a bright foot, the seat pan, the cushion.
    a, b = ys(-0.12, 0.20)
    box("RS_SeatFoot", m["mat_alloy"], SEATS, (x - 0.17, a, 0.006), (x + 0.17, b, 0.024))
    a, b = ys(-0.08, 0.16)
    box("RS_SeatPedestal", m["mat_dark_trim"], SEATS, (x - 0.12, a, 0.02), (x + 0.12, b, 0.25))
    a, b = ys(-0.16, 0.28)
    box("RS_SeatPan", m["mat_dark_trim"], SEATS, (x - 0.24, a, 0.24), (x + 0.24, b, 0.32), seg=1, soft=0.012)
    a, b = ys(-BACK_FACE, 0.30)
    box("RS_SeatCushion", m["mat_hide"], SEATS, (x - hw, a, 0.30), (x + hw, b, 0.45), soft=0.045)
    # The back, leaning away, a dark shell behind it; a headrest.
    top = {"full": 1.02, "low": 1.00, "own": 0.95}[back]
    rot = (f * TILT, 0.0, 0.0)
    piv = (x, y - f * BACK_FACE, 0.42)
    a, b = ys(-BACK_FACE - BACK_T, -BACK_FACE)
    box("RS_SeatBack", m["mat_hide"], SEATS, (x - hw, a, 0.40), (x + hw, b, top), soft=0.04, rot=rot, pivot=piv)
    a, b = ys(-BACK_FACE - BACK_T - SHELL_T, -BACK_FACE - BACK_T + 0.003)
    shell_top = 1.16 if back == "full" else top + 0.012
    box("RS_SeatShell", m["mat_dark_trim"], SEATS, (x - hw - 0.008, a, 0.32), (x + hw + 0.008, b, shell_top), seg=1, soft=0.008, rot=rot, pivot=piv)
    if back == "full":
        a, b = ys(-BACK_FACE - BACK_T + 0.002, -BACK_FACE + 0.012)
        box("RS_SeatHead", m["mat_hide"], SEATS, (x - 0.20, a, 1.00), (x + 0.20, b, 1.15), soft=0.035, rot=rot, pivot=piv)
    for x0, x1 in arms:
        a, b = ys(-0.20, 0.20)
        box("RS_ArmPanel", m["mat_dark_trim"], SEATS, (x0, a, 0.24), (x1, b, 0.58))
        a, b = ys(-0.21, 0.225)
        box("RS_ArmPad", m["mat_hide"], SEATS, (x0 - 0.004, a, 0.575), (x1 + 0.004, b, 0.64), soft=0.024)


def table(m, x0, x1, yc, wall_end, lamp=True):
    """A walnut table across a bay from x0 to x1, its wall end at wall_end (x0 or x1), on a bright leg near the aisle."""
    y0, y1 = yc - 0.29, yc + 0.27
    box("RS_TableTop", m["mat_walnut"], SEATS, (x0, y0, 0.685), (x1, y1, 0.72), soft=0.01, seg=2)
    box("RS_TableEdge", m["mat_chrome"], SEATS, (x0 + 0.004, y0 - 0.004, 0.678), (x1 - 0.004, y1 + 0.004, 0.69))
    aisle_end = x1 if wall_end == x0 else x0
    s = 1.0 if aisle_end > wall_end else -1.0
    lx = aisle_end - s * 0.14
    cyl("RS_TableLeg", m["mat_chrome"], SEATS, (lx, yc - 0.01, 0.015), (lx, yc - 0.01, 0.68), 0.03, n=10)
    cyl("RS_TableFoot", m["mat_chrome"], SEATS, (lx, yc - 0.01, 0.006), (lx, yc - 0.01, 0.022), 0.14, n=16)
    xa, xb = sorted((wall_end, lx))
    box("RS_TableRail", m["mat_dark_trim"], SEATS, (xa, yc - 0.05, 0.64), (xb, yc + 0.03, 0.682))
    wa, wb = sorted((wall_end, wall_end + s * 0.06))
    box("RS_TableBracket", m["mat_dark_trim"], SEATS, (wa, yc - 0.06, 0.40), (wb, yc + 0.04, 0.682))
    if lamp:
        table_lamp(m, wall_end + s * 0.10, yc - 0.01)


def table_lamp(m, x, y):
    """A small lamp: a brass foot and stem, a cream shade that glows."""
    z = 0.72
    cyl("RS_LampFoot", m["rail_brass"], SEATS, (x, y, z - 0.002), (x, y, z + 0.014), 0.05, n=20)
    cone("RS_LampFootTop", m["rail_brass"], SEATS, x, y, z + 0.014, z + 0.03, 0.045, 0.014, n=20)
    cyl("RS_LampStem", m["rail_brass"], SEATS, (x, y, z + 0.02), (x, y, z + 0.27), 0.007, n=10)
    cone("RS_LampShade", m["mat_dome"], SEATS, x, y, z + 0.19, z + 0.30, 0.075, 0.045, n=24)
    cyl("RS_LampFinial", m["rail_brass"], SEATS, (x, y, z + 0.30), (x, y, z + 0.318), 0.008, n=10)


def bays(m):
    for k in BAYS:
        SEG[0] = 3 if -1 <= k <= 1 else 1
        yc = bay_mid(k)
        yf, yb = yc - FACE_HALF, yc + FACE_HALF
        # The single seats on the left: the viewer's is bay 0's forward-facing one. The seat across from it and the
        # forward-facing one in the next bay are low-backed, under the line to the film screen; so is the one back to
        # back with the viewer's, so that turning round looks down the saloon, not into a seat's shell.
        armchair(m, 0.0, yf, 1, [(-0.32, -0.255), (0.255, 0.32)], back="own" if k == 0 else ("low" if k == 1 else "full"))
        armchair(m, 0.0, yb, -1, [(-0.32, -0.255), (0.255, 0.32)], back="low" if k in (0, -1) else "full")
        # The pairs on the right, a broad shared arm between them.
        for y, f in ((yf, 1), (yb, -1)):
            armchair(m, 1.29, y, f, [(0.975, 1.04), (1.54, 1.68)])
            armchair(m, 1.93, y, f, [(2.18, 2.245)])
        table(m, -0.40, 0.30, yc, -0.40)
        table(m, 1.00, 2.26, yc, 2.26)
    SEG[0] = 3


def luggage_stack(m, y0, y1):
    """Open shelves for cases against an end, on the right."""
    x0, x1 = 1.66, 2.26
    for z in (0.06, 0.62, 1.18, 1.68):
        box("RS_StackShelf", m["mat_alloy"], CARDS, (x0 + 0.02, y0, z), (x1, y1, z + 0.022))
        cyl("RS_StackLip", m["mat_chrome"], CARDS, (x0 + 0.03, y0 + 0.01, z + 0.06), (x0 + 0.03, y1 - 0.01, z + 0.06), 0.009, n=10)
    box("RS_StackSide", m["mat_walnut"], CARDS, (x0, y0, 0.0), (x0 + 0.02, y1, 1.70), seg=1, soft=0.004)
    box("RS_StackSideCap", m["mat_chrome"], CARDS, (x0 - 0.002, y0, 1.70), (x0 + 0.022, y1, 1.708))
    for y in (y0 + 0.015, y1 - 0.015):
        cyl("RS_StackPost", m["mat_chrome"], CARDS, (x0 + 0.03, y, 0.0), (x0 + 0.03, y, 1.708), 0.012)
    # Two plain cases on the lower shelves.
    box("RS_Case", m["rail_case"], CARDS, (x0 + 0.10, y0 + 0.06, 0.082), (x1 - 0.04, y1 - 0.08, 0.36), soft=0.03)
    box("RS_Case", m["mat_beluga"], CARDS, (x0 + 0.14, y0 + 0.10, 0.642), (x1 - 0.08, y1 - 0.14, 0.86), soft=0.03)


def cupboard(m, y0, y1):
    """A low walnut cupboard against an end, on the left."""
    x0, x1 = XL + 0.005, 0.18
    box("RS_Cupboard", m["mat_walnut"], CARDS, (x0, y0, 0.0), (x1, y1, 1.02), seg=1, soft=0.005)
    box("RS_CupboardTop", m["rail_cream"], CARDS, (x0, y0 - 0.005, 1.02), (x1 + 0.01, y1 + 0.005, 1.045), seg=1, soft=0.006)
    yface = y1 if y1 < 0 else y0
    s = 1.0 if y1 < 0 else -1.0
    cyl("RS_CupboardPull", m["mat_chrome"], CARDS, (x1 - 0.08, yface + s * 0.015, 0.55), (x1 - 0.08, yface + s * 0.015, 0.80), 0.007)


def ends(m):
    bulkhead(m, REAR, 1)
    bulkhead(m, FRONT, -1)
    luggage_stack(m, REAR + 0.01, REAR + 0.57)
    cupboard(m, REAR, REAR + 0.48)
    luggage_stack(m, FRONT - 0.57, FRONT - 0.01)
    cupboard(m, FRONT - 0.48, FRONT)


def screen_mount(m):
    """A frame the app's screen hangs in: a dark back panel, a slim bright edge, two posts to the ceiling; a small
    speaker beside it on the right and one on the window pillar on the left (there is no room between the frame and
    the left wall)."""
    y = SCREEN_Y + 0.012
    z0 = SCREEN_BOTTOM - 0.02
    z1 = SCREEN_BOTTOM + SCREEN_H + 0.02
    hw = SCREEN_W * 0.5 + 0.02
    xa, xb = SCREEN_X - hw, SCREEN_X + hw
    box("RS_ScreenBack", m["rail_gloss"], CARDS, (xa, y, z0), (xb, y + 0.04, z1))
    box("RS_ScreenEdgeT", m["mat_alloy"], CARDS, (xa - 0.008, y - 0.004, z1), (xb + 0.008, y + 0.044, z1 + 0.008))
    box("RS_ScreenEdgeB", m["mat_alloy"], CARDS, (xa - 0.008, y - 0.004, z0 - 0.008), (xb + 0.008, y + 0.044, z0))
    for x0, x1 in ((xa - 0.008, xa), (xb, xb + 0.008)):
        box("RS_ScreenEdgeS", m["mat_alloy"], CARDS, (x0, y - 0.004, z0), (x1, y + 0.044, z1))
    # The posts clear the left luggage rack and the ceiling's air slots.
    for x in (SCREEN_X - 0.35, SCREEN_X + 0.35):
        cyl("RS_ScreenPost", m["mat_chrome"], CARDS, (x, y + 0.02, z1 + 0.008), (x, y + 0.02, CEIL + 0.01), 0.016)
        cyl("RS_ScreenPostRose", m["mat_chrome"], CARDS, (x, y + 0.02, CEIL - 0.012), (x, y + 0.02, CEIL + 0.01), 0.04, n=20)

    def grille(name, lo, hi, rot=None, pivot=None):
        box(name, m["rail_gloss"], CARDS, lo, hi, seg=1, soft=0.008, rot=rot, pivot=pivot)
    # Right: hung from the frame's edge.
    sx0, sx1 = xb + 0.03, xb + 0.11
    grille("RS_SpkRight", (sx0, y - 0.002, 1.14), (sx1, y + 0.04, 1.56))
    box("RS_SpkRightMesh", m["mat_dark_trim"], CARDS, (sx0 + 0.008, y - 0.006, 1.15), (sx1 - 0.008, y, 1.55))
    box("RS_SpkRightLink", m["mat_alloy"], CARDS, (xb + 0.008, y + 0.01, 1.50), (sx0 + 0.002, y + 0.03, 1.52))
    # Left: on the window pillar just behind the frame, turned towards the seats.
    py = bay_mid(0) + WIN_W * 0.5 + 0.15
    piv = (XL, py, 1.35)
    grille("RS_SpkLeft", (XL - 0.01, py - 0.07, 1.15), (XL + 0.045, py + 0.07, 1.55), rot=(0.0, 0.0, -40.0), pivot=piv)
    box("RS_SpkLeftMesh", m["mat_dark_trim"], CARDS, (XL + 0.045, py - 0.062, 1.16), (XL + 0.05, py + 0.062, 1.54),
        rot=(0.0, 0.0, -40.0), pivot=piv)


def anchors():
    """The car cabins' anchors, which a carriage has no use for: beyond the front vestibule's far wall, where nothing
    in the saloon can see them (the side windows look out of the body, the end door onto the vestibule's far wall)."""
    yb = FRONT + 0.10 + VEST_D + 0.50
    ws_rot = Euler((math.radians(6.0), 0.0, 0.0), 'XYZ')
    anchor("WindscreenAnchor", (XMID, yb + 0.10, 1.40), ws_rot)
    anchor("WiperLeftPivot", (XMID - 0.90, yb + 0.16, 0.87), ws_rot)
    anchor("WiperRightPivot", (XMID + 0.10, yb + 0.16, 0.87), ws_rot)
    anchor("TachoPivot", (XMID - 0.11, yb, 0.96), Euler((0.0, 0.0, 0.0), 'XYZ'))
    anchor("SpeedoPivot", (XMID + 0.11, yb, 0.96), Euler((0.0, 0.0, 0.0), 'XYZ'))
    anchor("DashScreenAnchor", (XMID, yb, 0.80), Euler((-math.radians(25.0), 0.0, 0.0), 'XYZ'))
    anchor("ClockAnchor", (XMID - 0.34, yb, 0.78), Euler((0.0, 0.0, 0.0), 'XYZ'))


def build():
    for c in (SHELL, COCKPIT, SEATS, CARDS, ANCHORS, "06_Studio"):
        gc.clear_collection(c)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    m = materials()
    floor(m)
    for side in (-1, 1):
        side_wall(m, side)
    ceiling(m)
    luggage_racks(m)
    ends(m)
    bays(m)
    screen_mount(m)
    anchors()


def export():
    here = os.path.dirname(os.path.abspath(__file__))
    saved = (p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH)
    groups = dict(p4.MAT_GROUPS)
    groups.update(RAIL_GROUPS)
    p4.MAT_GROUPS = groups
    p4.BLEND_SOURCE_PATH = os.environ.get("GT_BLEND", os.path.join(here, "rail_saloon_interior_source.blend"))
    p4.GLB_EXPORT_PATH = os.environ.get("GT_GLB", os.path.join(here, "rail_saloon_interior.glb"))
    try:
        p4.build_and_export_glb()
    finally:
        p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH = saved


if __name__ == "__main__":
    build()
    export()
