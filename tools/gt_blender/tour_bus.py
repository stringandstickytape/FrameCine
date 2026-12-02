"""A touring coach's lounge, for the road rooms' Cabin setting (tour_bus): the whole model in one script.

The frame is gt_common's (Blender Z up, +Y forward; the viewer's seat at the origin, eyes 1.2 m up, the floor z = 0).
The viewer sits in the middle of the rear sofa of a U-shaped lounge; a large screen hangs across the coach 2.6 m
ahead; beyond it a dinette, a galley and the driver's place under a tall windscreen. Glass all round, none of it
tinted: the app draws the panes (rain on them) and the windscreen.

It writes the same eight draw groups and seven anchors as the car cabins (pass4_bake_export.py does the merge, the
contact shade in the vertex colours and the export), so scripts/env/systems/kit/m1_grand_tour.gd loads it as it
loads them. No people, no marks of any maker.

Run: blender -b --python tools/gt_blender/tour_bus.py   (GT_BLEND and GT_GLB as pass4_bake_export.py)
"""
import math
import os
import sys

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

# The inside of the body.
HW = 1.22            # half the width
REAR = -0.62         # the rear wall's inner face
FRONT = 7.40         # the windscreen's plane
CEIL = 2.08
SILL = 0.82
HEAD = 1.90
WALL_T = 0.09
PILLARS = [REAR, 0.78, 2.38, 3.98, 5.58, 6.62, FRONT]   # the pillars' middles along the side walls
PILLAR_W = 0.10
SCREEN_Y = 2.60
SCREEN_W = 1.52
SCREEN_BOTTOM = 0.86
SCREEN_H = SCREEN_W * 9.0 / 16.0

BUS_MATS = {
    "bus_cream": {"color": (0.78, 0.74, 0.66, 1.0), "rough": 0.8, "metal": 0.0, "coat": 0.0},
    "bus_floor": {"color": (0.16, 0.09, 0.05, 1.0), "rough": 0.3, "metal": 0.0, "coat": 0.5},
    "bus_gloss": {"color": (0.02, 0.02, 0.025, 1.0), "rough": 0.08, "metal": 0.0, "coat": 1.0},
}
BUS_GROUPS = {
    "bus_cream": ("GT_mat_soft_trim", (0.800, 0.765, 0.690), True),
    "bus_floor": ("GT_mat_walnut", (1.00, 1.00, 1.00), True),
    "bus_gloss": ("GT_mat_hard_trim", (0.030, 0.032, 0.040), True),
    # A mocha suede lining: a pale one caught the film's light and glowed over the picture (2026-12-02).
    "mat_headliner": ("GT_mat_soft_trim", (0.300, 0.255, 0.225), True),
    "mat_carpet": ("GT_mat_soft_trim", (0.110, 0.105, 0.110), True),
}


def materials():
    mats = gc.build_materials()
    for name, s in BUS_MATS.items():
        mat = bpy.data.materials.get(name) or bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is not None:
            gc._set_input(bsdf, ["Base Color"], s["color"])
            gc._set_input(bsdf, ["Roughness"], s["rough"])
        mat.diffuse_color = s["color"]
        mats[name] = mat
    return mats


def box(name, mat, col, lo, hi, soft=0.0, rot=None, pivot=None):
    """A box from corner to corner. soft > 0: its edges rounded by that much (a cushion); else crisp, its faces
    flat (the edges are split so the smooth shading the export gives does not round it)."""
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
            # Turned about a point other than its middle.
            p = Vector(pivot)
            obj.location = p + obj.rotation_euler.to_matrix() @ (c - p)
    gc.assign_mat(obj, mat)
    gc.link_obj(obj, col)
    if soft > 0.0:
        bev = obj.modifiers.new("Bevel", "BEVEL")
        bev.width = min(soft, min(h.x, h.y, h.z) * 0.9)
        bev.segments = 3
    else:
        sp = obj.modifiers.new("Split", "EDGE_SPLIT")
        sp.split_angle = math.radians(30.0)
    gc.set_smooth(obj)
    return obj


def cyl(name, mat, col, a, b, r, n=14):
    """A rod from a to b."""
    a = Vector(a)
    b = Vector(b)
    pts = [a, b]
    obj = gc.sweep_tube(name, pts, gc.circle_profile(r, n=n), mat, col, cap_ends=True)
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


def shell(m):
    # Floor: polished boards, a runner of carpet down the lounge.
    box("BUS_Floor", m["bus_floor"], SHELL, (-HW - WALL_T, REAR - WALL_T, -0.06), (HW + WALL_T, FRONT + 0.3, 0.0))
    box("BUS_Rug", m["mat_carpet"], SHELL, (-0.58, 0.36, 0.0), (0.58, 2.30, 0.012), soft=0.005)
    # Ceiling, with a lowered soffit along each side. No lamps up here: the lounge is lit low (low_lights()); lit from
    # above it was top-heavy, and still so with the house lights down for a film (the user, 2026-12-02).
    box("BUS_Ceiling", m["mat_headliner"], SHELL, (-HW - WALL_T, REAR - WALL_T, CEIL), (HW + WALL_T, FRONT + 0.3, CEIL + 0.06))
    for s in (-1, 1):
        x0, x1 = sorted((s * HW, s * (HW - 0.34)))
        box("BUS_Soffit", m["mat_headliner"], SHELL, (x0, REAR, HEAD + 0.06), (x1, FRONT - 0.5, CEIL))
    # A slim bright trim down the middle of the ceiling.
    box("BUS_RoofTrim", m["mat_alloy"], SHELL, (-0.012, 0.2, CEIL - 0.006), (0.012, 6.2, CEIL))
    # Side walls: a lined band under the windows, a header over them, pillars between.
    for s in (-1, 1):
        x0, x1 = sorted((s * HW, s * (HW + WALL_T)))
        box("BUS_WallLow", m["bus_cream"], SHELL, (x0, REAR - WALL_T, 0.0), (x1, FRONT, SILL))
        box("BUS_WallHead", m["bus_cream"], SHELL, (x0, REAR - WALL_T, HEAD), (x1, FRONT, CEIL))
        # A rail of bright metal along the sill, and a walnut capping under it.
        xa, xb = sorted((s * (HW - 0.035), s * HW))
        box("BUS_SillCap", m["mat_walnut"], CARDS, (xa, REAR, SILL - 0.03), (xb, FRONT - 0.2, SILL + 0.012))
        xa, xb = sorted((s * (HW - 0.012), s * HW))
        box("BUS_SillRail", m["mat_chrome"], CARDS, (xa, REAR, SILL + 0.012), (xb, FRONT - 0.2, SILL + 0.024))
        box("BUS_Skirting", m["mat_dark_trim"], CARDS, (xa, REAR, 0.0), (xb, FRONT - 0.2, 0.09))
        for py in PILLARS:
            w = PILLAR_W if py not in (REAR, FRONT) else 0.16
            box("BUS_Pillar", m["bus_cream"], SHELL, (x0, py - w * 0.5, SILL), (x1, py + w * 0.5, HEAD))
    # Rear wall with a wide window over the sofa's back.
    box("BUS_RearLow", m["bus_cream"], SHELL, (-HW, REAR - WALL_T, 0.0), (HW, REAR, 1.0))
    box("BUS_RearHead", m["bus_cream"], SHELL, (-HW, REAR - WALL_T, HEAD), (HW, REAR, CEIL))
    for s in (-1, 1):
        x0, x1 = sorted((s * HW, s * (HW - 0.14)))
        box("BUS_RearPillar", m["bus_cream"], SHELL, (x0, REAR - WALL_T, 1.0), (x1, REAR, HEAD))
    box("BUS_RearSill", m["mat_walnut"], CARDS, (-HW + 0.14, REAR - 0.02, 0.985), (HW - 0.14, REAR + 0.03, 1.012))
    # Front: the scuttle under the windscreen, the header over it, the corner posts.
    box("BUS_Scuttle", m["mat_dark_trim"], SHELL, (-HW, FRONT, 0.0), (HW, FRONT + 0.3, 0.84))
    box("BUS_FrontHead", m["mat_headliner"], SHELL, (-HW, FRONT - 0.02, 1.96), (HW, FRONT + 0.3, CEIL))
    for s in (-1, 1):
        x0, x1 = sorted((s * HW, s * (HW - 0.10)))
        box("BUS_APost", m["mat_dark_trim"], SHELL, (x0, FRONT - 0.04, 0.84), (x1, FRONT + 0.12, 1.96))
    # Sun visor band and an interior mirror (dark glass, no reflection of anyone).
    box("BUS_VisorBand", m["mat_dark_trim"], COCKPIT, (-HW + 0.1, FRONT - 0.06, 1.86), (HW - 0.1, FRONT - 0.03, 1.96))


def low_lights(m):
    """The lounge's light, all of it low: a warm line set in each walnut sill (mat_dome: the house lamps, which go
    out for the film) and strips at the foot of the sofas, the galley, the wardrobe and the partition (mat_cove: the
    app turns them from warm to a low blue while a film plays, and draws their light on the floor)."""
    for s in (-1, 1):
        # In the sill capping's inner face, under its bright rail: 12 mm high, 3 mm proud.
        xa, xb = sorted((s * (HW - 0.038), s * (HW - 0.035)))
        box("BUS_SillLight", m["mat_dome"], CARDS, (xa, REAR + 0.02, SILL - 0.024), (xb, FRONT - 0.25, SILL - 0.012))
    # Toe strips, 12 mm high and proud, a little off the floor.
    z0, z1 = 0.012, 0.024
    t = 0.012
    side = HW - 0.6   # the side sofas' plinths' inner faces
    box("BUS_ToeRear", m["mat_cove"], SEATS, (-side, 0.26, z0), (side, 0.26 + t, z1))
    for s in (-1, 1):
        xa, xb = sorted((s * side, s * (side - t)))
        box("BUS_ToeSide", m["mat_cove"], SEATS, (xa, 0.27, z0), (xb, 2.25, z1))
    box("BUS_ToeGalley", m["mat_cove"], CARDS, (-HW + 0.565, 5.32, z0), (-HW + 0.565 + t, 6.48, z1))
    box("BUS_ToeWardrobe", m["mat_cove"], CARDS, (HW - 0.5 - t, 5.52, z0), (HW - 0.5, 6.38, z1))
    box("BUS_ToePartitionL", m["mat_cove"], COCKPIT, (-HW + 0.57, 6.50 - t, z0), (-0.32, 6.50, z1))
    box("BUS_ToePartitionR", m["mat_cove"], COCKPIT, (0.32, 6.50 - t, z0), (HW - 0.01, 6.50, z1))


def cushion_run(name, m, lo, hi, n, along):
    """n seat cushions side by side from lo to hi, split along axis `along` (0 x, 1 y)."""
    lo = Vector(lo)
    hi = Vector(hi)
    span = (hi[along] - lo[along]) / n
    for k in range(n):
        a = lo.copy()
        b = hi.copy()
        a[along] = lo[along] + span * k + 0.006
        b[along] = lo[along] + span * (k + 1) - 0.006
        box("%s_%d" % (name, k), m["mat_hide"], SEATS, a, b, soft=0.045)


def lounge(m):
    seat_top = 0.45
    # The rear sofa (the viewer's), across the coach.
    box("BUS_RearPlinth", m["mat_dark_trim"], SEATS, (-HW, REAR, 0.0), (HW, 0.26, 0.17))
    cushion_run("BUS_RearSeat", m, (-HW + 0.02, -0.34, 0.17), (HW - 0.02, 0.31, seat_top), 4, 0)
    # Its back, leaning away, in four pads with a roll along the top.
    for k in range(4):
        x0 = -HW + 0.02 + k * (2 * HW - 0.04) / 4 + 0.006
        x1 = -HW + 0.02 + (k + 1) * (2 * HW - 0.04) / 4 - 0.006
        box("BUS_RearBack_%d" % k, m["mat_hide"], SEATS, (x0, REAR + 0.01, seat_top - 0.04), (x1, -0.34, 0.97), soft=0.05,
            rot=(-9.0, 0.0, 0.0), pivot=((x0 + x1) * 0.5, -0.34, seat_top))
    # The side sofas, along both walls, with low backs under the windows.
    for s in (-1, 1):
        xo, xi = s * HW, s * (HW - 0.64)
        x0, x1 = sorted((xo, xi))
        box("BUS_SidePlinth", m["mat_dark_trim"], SEATS, (min(xo, s * (HW - 0.6)), 0.26, 0.0), (max(xo, s * (HW - 0.6)), 2.26, 0.17))
        cushion_run("BUS_SideSeat%d" % s, m, (x0 + 0.01, 0.33, 0.17), (x1 - 0.01, 2.28, seat_top), 3, 1)
        xa, xb = sorted((s * (HW - 0.012), s * (HW - 0.2)))
        for k in range(3):
            y0 = 0.33 + k * 0.65 + 0.006
            box("BUS_SideBack%d_%d" % (s, k), m["mat_hide"], SEATS, (xa, y0, seat_top - 0.03), (xb, y0 + 0.638, SILL - 0.035), soft=0.045)
        # An end panel in walnut with a bright cap, and a small shelf with a lamp's glow under it.
        xa, xb = sorted((xo, s * (HW - 0.66)))
        box("BUS_SofaEnd", m["mat_walnut"], SEATS, (xa, 2.29, 0.0), (xb, 2.335, 0.60))
        box("BUS_SofaEndCap", m["mat_chrome"], SEATS, (xa, 2.285, 0.60), (xb, 2.34, 0.612))
        # Scatter cushions in the corners.
        box("BUS_Scatter%d" % s, m["mat_beluga"], SEATS, (s * (HW - 0.52) - 0.19, -0.28, seat_top + 0.0), (s * (HW - 0.52) + 0.19, -0.14, seat_top + 0.36),
            soft=0.06, rot=(-18.0, 0.0, s * 24.0))
    # A low table on a bright pedestal.
    box("BUS_TableTop", m["mat_walnut"], SEATS, (-0.30, 0.86, 0.385), (0.30, 1.86, 0.42), soft=0.012)
    box("BUS_TableEdge", m["mat_chrome"], SEATS, (-0.305, 0.855, 0.378), (0.305, 1.865, 0.386))
    for y in (1.08, 1.64):
        cyl("BUS_TableLeg", m["mat_chrome"], SEATS, (0.0, y, 0.012), (0.0, y, 0.38), 0.035)
        cyl("BUS_TableFoot", m["mat_chrome"], SEATS, (0.0, y, 0.012), (0.0, y, 0.03), 0.16, n=24)


def screen_mount(m):
    """A frame the app's screen hangs in: a dark back panel, a slim bright edge, two posts to the ceiling, and a
    low sound bar under it."""
    y = SCREEN_Y + 0.012
    z0 = SCREEN_BOTTOM - 0.02
    z1 = SCREEN_BOTTOM + SCREEN_H + 0.02
    hw = SCREEN_W * 0.5 + 0.02
    box("BUS_ScreenBack", m["bus_gloss"], CARDS, (-hw, y, z0), (hw, y + 0.04, z1))
    box("BUS_ScreenEdgeT", m["mat_alloy"], CARDS, (-hw - 0.008, y - 0.004, z1), (hw + 0.008, y + 0.044, z1 + 0.008))
    box("BUS_ScreenEdgeB", m["mat_alloy"], CARDS, (-hw - 0.008, y - 0.004, z0 - 0.008), (hw + 0.008, y + 0.044, z0))
    for s in (-1, 1):
        xa, xb = sorted((s * hw, s * (hw + 0.008)))
        box("BUS_ScreenEdgeS", m["mat_alloy"], CARDS, (xa, y - 0.004, z0), (xb, y + 0.044, z1))
        cyl("BUS_ScreenPost", m["mat_chrome"], CARDS, (s * 0.6, y + 0.03, z1), (s * 0.6, y + 0.03, CEIL), 0.018)
        # A speaker either side of the sound bar's middle.
    box("BUS_SoundBar", m["mat_dark_trim"], CARDS, (-0.55, y - 0.03, z0 - 0.085), (0.55, y + 0.04, z0 - 0.015), soft=0.012)


def speakers(m):
    """The film's speakers, where the app places its channels (the rooms' acoustics, by_setting tour_bus): a tower
    either side of the screen against the walls, the centre behind the picture, a satellite on each sill beside
    the rear sofa and a pair on the rear sill."""
    def drivers(x, y, zs, r, ny):
        for z, k in zs:
            cyl("BUS_SpkCone", m["mat_dark_trim"], CARDS, (x, y, z), (x, y + ny * 0.004, z), r * k, n=24)
            cyl("BUS_SpkRing", m["mat_alloy"], CARDS, (x, y + ny * 0.001, z), (x, y + ny * 0.003, z), r * k + 0.008, n=24)
    for s in (-1, 1):
        # Towers: 1.34 m, the tweeter at the ear's height.
        xa, xb = sorted((s * (HW - 0.02), s * (HW - 0.22)))
        box("BUS_Tower", m["bus_gloss"], CARDS, (xa, SCREEN_Y - 0.1, 0.03), (xb, SCREEN_Y + 0.16, 1.34), soft=0.012)
        box("BUS_TowerPlinth", m["mat_alloy"], CARDS, (xa - 0.015, SCREEN_Y - 0.115, 0.0), (xb + 0.015, SCREEN_Y + 0.175, 0.03))
        drivers(s * (HW - 0.12), SCREEN_Y - 0.1, [(1.2, 0.3), (1.05, 0.8), (0.82, 1.0), (0.58, 1.0), (0.34, 1.0)], 0.075, -1)
        # Sill satellites, facing across the coach.
        box("BUS_Satellite", m["bus_gloss"], CARDS, (min(s * (HW - 0.006), s * (HW - 0.12)), -0.19, SILL + 0.024),
            (max(s * (HW - 0.006), s * (HW - 0.12)), -0.01, SILL + 0.32), soft=0.01)
        # The rear pair, on the rear sill.
        box("BUS_RearSpk", m["bus_gloss"], CARDS, (s * 0.35 - 0.09, REAR + 0.004, 1.012), (s * 0.35 + 0.09, REAR + 0.1, 1.27), soft=0.01)
        drivers(s * 0.35, REAR + 0.1, [(1.2, 0.35), (1.09, 0.9)], 0.06, 1)


def captain_chair(m, x, y, facing):
    """An armchair at (x, y); facing 1 forward, -1 rearward."""
    f = facing
    box("BUS_ChairBase", m["mat_chrome"], SEATS, (x - 0.06, y - 0.06, 0.0), (x + 0.06, y + 0.06, 0.2))
    box("BUS_ChairSeat", m["mat_hide"], SEATS, (x - 0.27, y - 0.26, 0.2), (x + 0.27, y + 0.26, 0.46), soft=0.05)
    ya, yb = sorted((y - f * 0.26, y - f * 0.40))
    box("BUS_ChairBack", m["mat_hide"], SEATS, (x - 0.26, ya, 0.42), (x + 0.26, yb, 1.12), soft=0.05,
        rot=(f * 8.0, 0.0, 0.0), pivot=(x, y - f * 0.3, 0.44))
    box("BUS_ChairHead", m["mat_hide"], SEATS, (x - 0.15, ya - f * 0.0, 1.10), (x + 0.15, yb, 1.30), soft=0.05,
        rot=(f * 8.0, 0.0, 0.0), pivot=(x, y - f * 0.3, 0.44))
    for s in (-1, 1):
        xa, xb = sorted((x + s * 0.27, x + s * 0.34))
        box("BUS_ChairArm", m["mat_beluga"], SEATS, (xa, y - 0.24, 0.42), (xb, y + 0.22, 0.62), soft=0.03)


def saloon(m):
    """Between the screen and the driver: a dinette each side, then a galley."""
    for s in (-1, 1):
        x = s * (HW - 0.40)
        captain_chair(m, x, 3.30, 1)
        captain_chair(m, x, 4.72, -1)
        xa, xb = sorted((s * HW, s * (HW - 0.62)))
        box("BUS_DinetteTop", m["mat_walnut"], SEATS, (xa, 3.74, 0.70), (xb, 4.26, 0.735), soft=0.01)
        cyl("BUS_DinetteLeg", m["mat_chrome"], SEATS, (s * (HW - 0.5), 4.0, 0.0), (s * (HW - 0.5), 4.0, 0.70), 0.03)
    # The galley on the left: walnut fronts, a dark top, a small sink of bright metal; on the right a wardrobe.
    box("BUS_GalleyBody", m["mat_walnut"], CARDS, (-HW, 5.30, 0.0), (-HW + 0.55, 6.50, 0.86))
    box("BUS_GalleyTop", m["bus_gloss"], CARDS, (-HW, 5.28, 0.86), (-HW + 0.57, 6.52, 0.89))
    box("BUS_GalleySink", m["mat_alloy"], CARDS, (-HW + 0.12, 5.75, 0.884), (-HW + 0.45, 6.15, 0.893))
    cyl("BUS_GalleyTap", m["mat_chrome"], CARDS, (-HW + 0.1, 5.95, 0.89), (-HW + 0.1, 5.95, 1.08), 0.012)
    cyl("BUS_GalleyTapArm", m["mat_chrome"], CARDS, (-HW + 0.1, 5.95, 1.07), (-HW + 0.26, 5.95, 1.07), 0.01)
    for k in range(3):
        y0 = 5.33 + k * 0.39
        box("BUS_GalleyDoor", m["mat_walnut"], CARDS, (-HW + 0.55, y0, 0.08), (-HW + 0.565, y0 + 0.36, 0.83))
        cyl("BUS_GalleyPull", m["mat_chrome"], CARDS, (-HW + 0.575, y0 + 0.30, 0.50), (-HW + 0.575, y0 + 0.30, 0.66), 0.006)
    box("BUS_Wardrobe", m["mat_walnut"], CARDS, (HW - 0.5, 5.50, 0.0), (HW, 6.40, 0.80))
    box("BUS_WardrobeTop", m["bus_gloss"], CARDS, (HW - 0.52, 5.48, 0.80), (HW, 6.42, 0.83))


def cockpit(m):
    """The driver's place, on the right; a courier's seat on the left."""
    dash_y = FRONT - 0.42
    box("BUS_Dash", m["mat_dark_trim"], COCKPIT, (-HW + 0.1, dash_y, 0.62), (HW - 0.1, FRONT, 0.90), soft=0.04)
    box("BUS_DashPad", m["mat_beluga"], COCKPIT, (-HW + 0.1, dash_y - 0.04, 0.86), (HW - 0.1, dash_y + 0.2, 0.93), soft=0.03)
    box("BUS_DashWood", m["mat_walnut"], COCKPIT, (-HW + 0.14, dash_y - 0.012, 0.70), (0.2, dash_y, 0.84))
    # The binnacle: two dials ahead of the wheel.
    dx = 0.62
    tilt = 25.0
    rot = Euler((-math.radians(tilt), 0.0, 0.0), 'XYZ')
    box("BUS_Binnacle", m["mat_dark_trim"], COCKPIT, (dx - 0.24, dash_y - 0.06, 0.88), (dx + 0.24, dash_y + 0.1, 1.04), soft=0.03)
    face = Vector((0.0, dash_y - 0.062, 0.96))
    for name, ox in (("Tacho", -0.11), ("Speedo", 0.11)):
        c = Vector((dx + ox, face.y, face.z))
        cyl("BUS_DialRim", m["mat_chrome"], COCKPIT, c + Vector((0, 0.004, 0)), c + Vector((0, -0.004, 0)), 0.062, n=28)
        cyl("BUS_DialFace", m["mat_dial"], COCKPIT, c + Vector((0, 0.003, 0)), c + Vector((0, -0.006, 0)), 0.055, n=28)
        anchor("%sPivot" % name, c + Vector((0, -0.0075, 0)), Euler((0.0, 0.0, 0.0), 'XYZ'))
    # The wheel: large and flat, as a coach's is.
    wc = Vector((dx, dash_y - 0.30, 0.98))
    wrot = math.radians(52.0)
    ring = []
    for i in range(33):
        a = 2.0 * math.pi * i / 32
        p = Vector((math.cos(a) * 0.22, 0.0, math.sin(a) * 0.22))
        p = Euler((wrot, 0.0, 0.0), 'XYZ').to_matrix() @ p
        ring.append(wc + p)
    gc.sweep_tube("BUS_WheelRim", ring[:-1], gc.circle_profile(0.016, n=10), m["mat_beluga"], COCKPIT, closed_path=True, cap_ends=False)
    hub = wc
    for a in (math.radians(200.0), math.radians(340.0), math.radians(90.0)):
        p = Euler((wrot, 0.0, 0.0), 'XYZ').to_matrix() @ Vector((math.cos(a) * 0.21, 0.0, math.sin(a) * 0.21))
        cyl("BUS_WheelSpoke", m["mat_dark_trim"], COCKPIT, hub, hub + p, 0.014)
    cyl("BUS_WheelColumn", m["mat_dark_trim"], COCKPIT, hub, Vector((dx, dash_y + 0.05, 0.72)), 0.035)
    # The middle of the dash: a screen (the app's picture is shown on it) and a small clock.
    dsc = Vector((0.0, dash_y - 0.045, 0.80))
    box("BUS_DashScreenBezel", m["bus_gloss"], COCKPIT, (dsc.x - 0.125, dsc.y - 0.002, dsc.z - 0.075), (dsc.x + 0.125, dsc.y + 0.03, dsc.z + 0.075),
        rot=(-tilt, 0.0, 0.0), pivot=dsc)
    anchor("DashScreenAnchor", dsc + rot.to_matrix() @ Vector((0.0, -0.004, 0.0)), rot)
    cc = Vector((-0.34, dash_y - 0.016, 0.78))
    cyl("BUS_ClockRim", m["mat_chrome"], COCKPIT, cc + Vector((0, 0.004, 0)), cc + Vector((0, -0.004, 0)), 0.034, n=24)
    cyl("BUS_ClockFace", m["mat_dial"], COCKPIT, cc + Vector((0, 0.003, 0)), cc + Vector((0, -0.005, 0)), 0.029, n=24)
    anchor("ClockAnchor", cc + Vector((0, -0.0056, 0)), Euler((0.0, 0.0, 0.0), 'XYZ'))
    # The seats: the driver's on a sprung pedestal, the courier's opposite.
    for x in (dx, -0.62):
        y = dash_y - 0.78
        box("BUS_DriveSeatBase", m["mat_dark_trim"], COCKPIT, (x - 0.16, y - 0.16, 0.0), (x + 0.16, y + 0.16, 0.26))
        box("BUS_DriveSeat", m["mat_beluga"], COCKPIT, (x - 0.25, y - 0.24, 0.26), (x + 0.25, y + 0.26, 0.48), soft=0.05)
        box("BUS_DriveBack", m["mat_beluga"], COCKPIT, (x - 0.24, y - 0.36, 0.44), (x + 0.24, y - 0.24, 1.18), soft=0.05,
            rot=(8.0, 0.0, 0.0), pivot=(x, y - 0.3, 0.46))
        box("BUS_DriveHead", m["mat_beluga"], COCKPIT, (x - 0.13, y - 0.36, 1.16), (x + 0.13, y - 0.25, 1.36), soft=0.045,
            rot=(8.0, 0.0, 0.0), pivot=(x, y - 0.3, 0.46))
    # A low partition of walnut and bright rail behind the driver's place.
    for s in (-1, 1):
        xa, xb = sorted((s * HW, s * 0.32))
        box("BUS_Partition", m["mat_walnut"], COCKPIT, (xa, 6.50, 0.0), (xb, 6.54, 0.86))
        box("BUS_PartitionRail", m["mat_chrome"], COCKPIT, (xa, 6.495, 0.86), (xb, 6.545, 0.875))
    # Glass and wipers: the app draws them here.
    ws_rot = Euler((math.radians(6.0), 0.0, 0.0), 'XYZ')
    anchor("WindscreenAnchor", (0.0, FRONT + 0.06, 1.40), ws_rot)
    anchor("WiperLeftPivot", (-0.95, FRONT + 0.12, 0.87), ws_rot)
    anchor("WiperRightPivot", (0.12, FRONT + 0.12, 0.87), ws_rot)


def build():
    for c in (SHELL, COCKPIT, SEATS, CARDS, ANCHORS, "06_Studio"):
        gc.clear_collection(c)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    m = materials()
    shell(m)
    low_lights(m)
    lounge(m)
    screen_mount(m)
    speakers(m)
    saloon(m)
    cockpit(m)


def export():
    here = os.path.dirname(os.path.abspath(__file__))
    saved = (p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH)
    groups = dict(p4.MAT_GROUPS)
    groups.update(BUS_GROUPS)
    p4.MAT_GROUPS = groups
    p4.BLEND_SOURCE_PATH = os.environ.get("GT_BLEND", os.path.join(here, "tour_bus_interior_source.blend"))
    p4.GLB_EXPORT_PATH = os.environ.get("GT_GLB", os.path.join(here, "tour_bus_interior.glb"))
    try:
        p4.build_and_export_glb()
    finally:
        p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH = saved


if __name__ == "__main__":
    build()
    export()
