"""A private sleeping car, for the railway rooms' Cabin setting (rail_sleeper): the whole model in one script.

The frame is gt_common's (Blender Z up, +Y the direction of travel; the viewer's eyes at the origin's x, y and 1.2 m
up, the floor z = 0). The viewer sits up in a wide bed against the right wall, propped on pillows against its
headboard, looking forward down the carriage over quilted velvet throws. At the foot of the bed a tall walnut cabinet
stands across the right part of the carriage with a brass-framed surround for the app's film screen in it
(screen_mount); the way past it on the left leads on to two tub armchairs, a settee, a sideboard and a panelled door
with a mirror at the far end. Big windows down both sides at one pitch, heavy velvet curtains tied back with tassels,
walnut panelling with gilt lines, a gilded frieze over the windows, a cream barrel vault crossed by walnut ribs with
downlights, cove light along both sides. No glass anywhere: the app draws the panes.

It writes the same eight draw groups and seven anchors as the other cabins (pass4_bake_export.py does the merge, the
contact shade in the vertex colours and the export). The colours are in the vertex colours: every velvet is in
GT_mat_hide, the linen, pillows and the vault in GT_mat_soft_trim, the marble and the dark parts in GT_mat_hard_trim,
brass, gilt, mirror and cut glass in GT_mat_metal, the carpet in GT_mat_paint (a carriage has no paint). A carriage has
no windscreen, wipers, dials, clock or dash screen: those anchors are kept, out of sight beyond the front vestibule's
far wall, so the room loads as the others do. No people, no text, no marks or colours of any maker or operator.

Run: blender -b --python tools/gt_blender/rail_sleeper.py   (GT_BLEND and GT_GLB as pass4_bake_export.py)
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gt_common as gc
import pass4_bake_export as p4

SHELL = "01_Shell_Greenhouse"
COCKPIT = "02_Cockpit_Dash"
SEATS = "03_Seats_Console"
CARDS = "04_DoorCards"
ANCHORS = "05_Anchors"

EYE = Vector((0.0, 0.0, 1.2))

# The film screen's frame: the plane of the picture, its middle across, its width (16:9) and its lower edge.
SCREEN_Y = 2.80
SCREEN_X = -0.125
SCREEN_W = 1.60
SCREEN_BOTTOM = 0.90
SCREEN_H = SCREEN_W * 9.0 / 16.0

# The inside of the body.
XL = -2.10           # the left wall's inner face
XR = 0.85            # the right wall's inner face
XMID = (XL + XR) * 0.5
REAR = -1.00         # the rear bulkhead's inner face (behind the headboard)
FRONT = 10.20        # the front bulkhead's inner face
SPRING = 2.18        # where the vault leaves the walls
CEIL = 2.60          # the vault's crown
SILL = 0.82
HEAD = 1.95
WALL_T = 0.10        # the side walls: lining and body ...
SKIN_T = 0.02        # ... of which the outer skin
PANE_D = 0.07        # the panes' line, this far into the wall from its inner face
DOOR_H = 2.02
VEST_D = 1.50        # the vestibules beyond the end bulkheads

# The windows: one pitch on both sides; the piers between them are 0.56, and the cabinet stands on the first.
WIN0 = 1.50          # the first window's middle
WIN_PITCH = 2.40
WIN_W = 1.84
WINS = range(4)
RIBS = [0.30 + 1.2 * k for k in range(9)]

# The bed (x0, x1, y0 the headboard's face, y1 the mattress's foot) and the cabinet at its foot (x0, x1, y0, y1).
BED = (-0.80, XR, -0.93, 1.30)
MATTRESS_TOP = 0.50
CAB = (-1.10, XR, 2.42, 2.98)
CAB_TOP = 2.14

V_RED = (0.50, 0.035, 0.06)
V_BLUE = (0.06, 0.12, 0.40)

SL_MATS = {
    # velvet (GT_mat_hide)
    "sl_vel_red": {"color": V_RED, "rough": 0.65, "metal": 0.0, "sheen": 1.0},
    "sl_vel_blue": {"color": V_BLUE, "rough": 0.65, "metal": 0.0, "sheen": 1.0},
    "sl_vel_wine": {"color": (0.30, 0.04, 0.06), "rough": 0.7, "metal": 0.0, "sheen": 1.0},
    "sl_vel_curtain": {"color": (0.085, 0.07, 0.06), "rough": 0.7, "metal": 0.0, "sheen": 1.0},
    "sl_vel_taupe": {"color": (0.48, 0.41, 0.34), "rough": 0.7, "metal": 0.0, "sheen": 1.0},
    "sl_vel_gold": {"color": (0.80, 0.58, 0.24), "rough": 0.55, "metal": 0.0, "sheen": 1.0},
    # walnut (GT_mat_walnut)
    "sl_walnut_dark": {"color": (0.10, 0.035, 0.014), "rough": 0.3, "metal": 0.0},
    "sl_whisky": {"color": (0.55, 0.24, 0.05), "rough": 0.08, "metal": 0.0},
    # linen, pillows, vault (GT_mat_soft_trim)
    "sl_linen": {"color": (0.92, 0.89, 0.82), "rough": 0.85, "metal": 0.0},
    "sl_pillow": {"color": (0.90, 0.86, 0.77), "rough": 0.85, "metal": 0.0},
    "sl_vault": {"color": (0.88, 0.81, 0.66), "rough": 0.9, "metal": 0.0},
    # marble and dark parts (GT_mat_hard_trim)
    "sl_marble": {"color": (0.90, 0.88, 0.84), "rough": 0.2, "metal": 0.0},
    "sl_black": {"color": (0.018, 0.018, 0.02), "rough": 0.15, "metal": 0.0},
    "sl_dark": {"color": (0.03, 0.028, 0.026), "rough": 0.6, "metal": 0.0},
    # brass, gilt, mirror, glass (GT_mat_metal)
    "sl_brass": {"color": (0.82, 0.60, 0.30), "rough": 0.22, "metal": 1.0},
    "sl_gilt": {"color": (0.90, 0.68, 0.32), "rough": 0.3, "metal": 1.0},
    "sl_mirror": {"color": (0.22, 0.23, 0.25), "rough": 0.03, "metal": 1.0},
    "sl_glass": {"color": (0.82, 0.85, 0.88), "rough": 0.05, "metal": 1.0},
    # the carpet (GT_mat_paint)
    "sl_carpet": {"color": (0.17, 0.10, 0.065), "rough": 0.95, "metal": 0.0},
}
SL_GROUPS = {
    "sl_vel_red": ("GT_mat_hide", V_RED, True),
    "sl_vel_blue": ("GT_mat_hide", V_BLUE, True),
    "sl_vel_wine": ("GT_mat_hide", (0.30, 0.04, 0.06), True),
    "sl_vel_curtain": ("GT_mat_hide", (0.085, 0.07, 0.06), True),
    "sl_vel_taupe": ("GT_mat_hide", (0.48, 0.41, 0.34), True),
    "sl_vel_gold": ("GT_mat_hide", (0.80, 0.58, 0.24), True),
    "mat_walnut": ("GT_mat_walnut", (1.00, 1.00, 1.00), True),
    "sl_walnut_dark": ("GT_mat_walnut", (0.55, 0.52, 0.50), True),
    "sl_whisky": ("GT_mat_walnut", (1.00, 0.80, 0.42), False),
    "sl_linen": ("GT_mat_soft_trim", (0.92, 0.89, 0.82), True),
    "sl_pillow": ("GT_mat_soft_trim", (0.90, 0.86, 0.77), True),
    "sl_vault": ("GT_mat_soft_trim", (0.88, 0.81, 0.66), True),
    "sl_marble": ("GT_mat_hard_trim", (0.90, 0.88, 0.84), True),
    "sl_black": ("GT_mat_hard_trim", (0.018, 0.018, 0.020), True),
    "sl_dark": ("GT_mat_hard_trim", (0.030, 0.028, 0.026), True),
    "sl_brass": ("GT_mat_metal", (0.82, 0.60, 0.30), True),
    "sl_gilt": ("GT_mat_metal", (0.90, 0.68, 0.32), True),
    "sl_mirror": ("GT_mat_metal", (0.22, 0.23, 0.25), False),
    "sl_glass": ("GT_mat_metal", (0.82, 0.85, 0.88), False),
    "sl_carpet": ("GT_mat_paint", (0.17, 0.10, 0.065), True),
}

SEG = [3]   # bevel segments for soft boxes


def materials():
    mats = gc.build_materials()
    for name, s in SL_MATS.items():
        mat = bpy.data.materials.get(name) or bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        col = tuple(s["color"]) + (1.0,)
        if bsdf is not None:
            gc._set_input(bsdf, ["Base Color"], col)
            gc._set_input(bsdf, ["Roughness"], s["rough"])
            gc._set_input(bsdf, ["Metallic"], s["metal"])
            gc._set_input(bsdf, ["Sheen Weight", "Sheen"], 0.25 * s.get("sheen", 0.0))
            gc._set_input(bsdf, ["Sheen Tint"], col)
        mat.diffuse_color = col
        mats[name] = mat
    return mats


# ---------------------------------------------------------------------------------------------------- helpers

def _finish(obj, mat, col, crisp_angle=30.0):
    gc.assign_mat(obj, mat)
    gc.link_obj(obj, col)
    if crisp_angle is not None:
        sp = obj.modifiers.new("Split", "EDGE_SPLIT")
        sp.split_angle = math.radians(crisp_angle)
    gc.set_smooth(obj)
    return obj


def box(name, mat, col, lo, hi, soft=0.0, rot=None, pivot=None, seg=None, crisp=True):
    """A box from corner to corner. soft > 0: its edges rounded by that much (a cushion); else crisp, its faces
    flat (crisp=False: left smooth, for strips too small to show it). rot (deg, XYZ) turns it about its middle, or
    about pivot; seg: the rounding's segments (default SEG)."""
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
    elif crisp:
        sp = obj.modifiers.new("Split", "EDGE_SPLIT")
        sp.split_angle = math.radians(30.0)
    gc.set_smooth(obj)
    return obj


def strip(name, mat, col, lo, hi):
    """A thin gilt line or edge: a box left smooth (too small for its corners to show)."""
    return box(name, mat, col, lo, hi, crisp=False)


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


def cyl(name, mat, col, a, b, r, n=14, angle=50.0):
    """A rod from a to b."""
    obj = gc.sweep_tube(name, [Vector(a), Vector(b)], gc.circle_profile(r, n=n), mat, col, cap_ends=True)
    sp = obj.modifiers.new("Split", "EDGE_SPLIT")
    sp.split_angle = math.radians(angle)
    return obj


def lathe(name, mat, col, x, y, prof, n=24, angle=50.0, scale_y=1.0):
    """A solid turned about the upright through (x, y) from an outline [(r, z), ...] bottom to top (r 0 at an end
    closes it); scale_y squashes it into an oval."""
    rings = []
    for r, z in prof:
        r = max(r, 0.0004)
        rings.append([Vector((x + r * math.cos(2 * math.pi * i / n), y + scale_y * r * math.sin(2 * math.pi * i / n), z))
                      for i in range(n)])
    obj = gc.loft_rings(name, rings, mat, col, closed_u=True, cap_ends=True)
    if angle is not None:
        sp = obj.modifiers.new("Split", "EDGE_SPLIT")
        sp.split_angle = math.radians(angle)
    return obj


def cone(name, mat, col, x, y, z0, z1, r0, r1, n=24):
    """A truncated cone standing upright at (x, y)."""
    return lathe(name, mat, col, x, y, [(r0, z0), (r1, z1)], n=n)


def tube(name, mat, col, pts, r, n=6, closed=False):
    """A cord or moulding of round section along pts."""
    obj = gc.sweep_tube(name, [Vector(p) for p in pts], gc.circle_profile(r, n=n), mat, col, closed_path=closed,
                        cap_ends=not closed)
    return obj


def sheet(name, mat, col, rows, up, angle=70.0):
    """A one-sided surface from a grid of points rows[j][i], its front turned towards `up` (checked at its middle)."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rows]
    nj, ni = len(rows), len(rows[0])
    mid_j, mid_i = nj // 2, ni // 2
    e1 = rows[mid_j][mid_i + 1] - rows[mid_j][mid_i]
    e2 = rows[mid_j + 1][mid_i] - rows[mid_j][mid_i]
    flip = e1.cross(e2).dot(Vector(up)) < 0.0
    for j in range(nj - 1):
        for i in range(ni - 1):
            f = (vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i])
            bm.faces.new(tuple(reversed(f)) if flip else f)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    return _finish(obj, mat, col, angle)


def place(objs, loc, yaw=0.0):
    """Moves parts built about the origin to loc, turned yaw degrees about the upright."""
    m = Matrix.Translation(Vector(loc)) @ Matrix.Rotation(math.radians(yaw), 4, 'Z')
    for o in objs:
        o.matrix_world = m @ o.matrix_world
    return objs


def anchor(name, loc, rot):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.05
    e.location = Vector(loc)
    e.rotation_euler = rot
    gc.link_obj(e, ANCHORS)
    return e


def windows():
    return [(WIN0 + WIN_PITCH * k - WIN_W * 0.5, WIN0 + WIN_PITCH * k + WIN_W * 0.5) for k in WINS]


def piers():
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


def xin(side, d):
    """The x this far (d > 0) into the carriage from a side wall's inner face."""
    return (XL + d) if side < 0 else (XR - d)


def vault_pt(t, inset=0.0):
    """A point on the vault (t 0 at the left wall's spring, pi at the right's) and its downward normal; inset moves
    it that far down the normal."""
    a = (XR - XL) * 0.5
    b = CEIL - SPRING
    x = XMID - a * math.cos(t)
    z = SPRING + b * math.sin(t)
    n = Vector((math.cos(t) / a, 0.0, -math.sin(t) / b)).normalized()
    if t < 1e-4:
        n = Vector((1.0, 0.0, 0.0))
    elif t > math.pi - 1e-4:
        n = Vector((-1.0, 0.0, 0.0))
    return Vector((x, 0.0, z)) + n * inset, n


def vault_z(x):
    a = (XR - XL) * 0.5
    c = max(-1.0, min(1.0, (x - XMID) / a))
    return SPRING + (CEIL - SPRING) * math.sqrt(max(0.0, 1.0 - c * c))


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------------------------------------------- the body

def side_wall(m, side):
    body = wx(side, 0.0, WALL_T - SKIN_T)
    skin = wx(side, WALL_T - SKIN_T, WALL_T)
    y0, y1 = REAR - 0.10, FRONT + 0.10
    for xs, mat, top in ((body, "sl_walnut_dark", SPRING + 0.02), (skin, "sl_dark", CEIL + 0.10)):
        box("SL_WallLow", m[mat], SHELL, (xs[0], y0, 0.0), (xs[1], y1, SILL))
        box("SL_WallHead", m[mat], SHELL, (xs[0], y0, HEAD), (xs[1], y1, top))
        for a, b in piers():
            box("SL_Pier", m[mat], SHELL, (xs[0], a if a > REAR + 0.01 else y0, SILL), (xs[1], b if b < FRONT - 0.01 else y1, HEAD))
    dado(m, side)
    for a, b in piers():
        pier_panel(m, side, a, b)
    for w0, w1 in windows():
        window_frame(m, side, w0, w1)
    frieze(m, side)


def inlay(m, side, y0, y1, z0, z1, d, w=0.007):
    """A gilt line round a rectangle on a wall (d: how far proud of the wall's face)."""
    xa, xb = wx(side, -d, -d - 0.003)
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, y0, z0), (xb, y1, z0 + w))
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, y0, z1 - w), (xb, y1, z1))
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, y0, z0 + w), (xb, y0 + w, z1 - w))
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, y1 - w, z0 + w), (xb, y1, z1 - w))


def dado(m, side):
    """Walnut below the windows: a dark skirting, raised fields each with a gilt line, a rail along the top."""
    xa, xb = wx(side, 0.0, -0.022)
    box("SL_Skirting", m["sl_walnut_dark"], CARDS, (xa, REAR, 0.0), (xb, FRONT, 0.13), seg=1, soft=0.004)
    xa, xb = wx(side, 0.0, -0.03)
    box("SL_DadoRail", m["mat_walnut"], CARDS, (xa, REAR, SILL - 0.07), (xb, FRONT, SILL - 0.02), seg=2, soft=0.01)
    xa, xb = wx(side, -0.03, -0.034)
    strip("SL_DadoGilt", m["sl_gilt"], CARDS, (xa, REAR, SILL - 0.05), (xb, FRONT, SILL - 0.04))
    n = int(round((FRONT - REAR) / 0.80))
    pw = (FRONT - REAR) / n
    for i in range(n):
        a = REAR + pw * i + 0.05
        b = REAR + pw * (i + 1) - 0.05
        xa, xb = wx(side, 0.0, -0.014)
        box("SL_DadoField", m["mat_walnut"], CARDS, (xa, a, 0.19), (xb, b, SILL - 0.13), seg=1, soft=0.006)
        inlay(m, side, a + 0.045, b - 0.045, 0.235, SILL - 0.175, 0.014)


def pier_panel(m, side, a, b):
    """A raised walnut field on a pier between the windows, a gilt line round it."""
    a0 = a + (0.07 if a > REAR + 0.01 else 0.10)
    b0 = b - (0.07 if b < FRONT - 0.01 else 0.10)
    if b0 - a0 < 0.15:
        return
    xa, xb = wx(side, 0.0, -0.016)
    k = max(1, int(math.ceil((b0 - a0) / 0.8)))
    fw = (b0 - a0 - 0.06 * (k - 1)) / k
    for i in range(k):
        fa = a0 + (fw + 0.06) * i
        box("SL_PierField", m["mat_walnut"], CARDS, (xa, fa, SILL + 0.06), (xb, fa + fw, HEAD - 0.06), seg=1, soft=0.006)
        inlay(m, side, fa + 0.04, fa + fw - 0.04, SILL + 0.10, HEAD - 0.10, 0.016)


def rounded_rect(y0, y1, z0, z1, r, segs=5):
    """Points round a rectangle in the wall's plane with rounded corners, and their outward normals (y, z)."""
    pts = []
    corners = ((y1 - r, z1 - r, 0.0), (y0 + r, z1 - r, 90.0), (y0 + r, z0 + r, 180.0), (y1 - r, z0 + r, 270.0))
    for cy, cz, a0 in corners:
        for s in range(segs + 1):
            a = math.radians(a0 + 90.0 * s / segs)
            pts.append(((cy + r * math.cos(a), cz + r * math.sin(a)), (math.cos(a), math.sin(a))))
    return pts


def window_frame(m, side, w0, w1):
    """A thick brass frame round the opening, its rounded inner lip 3 cm into the opening; the reveal lined in brass
    to the panes' line; a walnut ledge with a brass nose at the sill."""
    lip = 0.03
    path = rounded_rect(w0 + lip, w1 - lip, SILL + lip, HEAD - lip, 0.075)
    prof = [(0.0, -0.004), (0.0, 0.02), (0.008, 0.036), (0.026, 0.046), (0.05, 0.048), (0.076, 0.040),
            (0.096, 0.026), (0.108, 0.010), (0.112, -0.004)]
    xi = XL if side < 0 else XR
    # o: away from the opening from the lip; d: proud of the wall's face.
    rings = [[Vector((xi - side * d, py + ny * o, pz + nz * o)) for o, d in prof] for (py, pz), (ny, nz) in path]
    gc.loft_rings("SL_WinFrame", rings, m["sl_brass"], CARDS, closed_u=True, closed_v=True)
    # The reveal, lined in brass, and a dark bead where the pane sits.
    xa, xb = wx(side, -0.002, PANE_D)
    t = 0.012
    box("SL_RevealT", m["sl_brass"], SHELL, (xa, w0, HEAD - t), (xb, w1, HEAD))
    box("SL_RevealB", m["sl_brass"], SHELL, (xa, w0, SILL), (xb, w1, SILL + t))
    box("SL_RevealS", m["sl_brass"], SHELL, (xa, w0, SILL), (xb, w0 + t, HEAD))
    box("SL_RevealS", m["sl_brass"], SHELL, (xa, w1 - t, SILL), (xb, w1, HEAD))
    xa, xb = wx(side, PANE_D - 0.006, PANE_D + 0.012)
    for lo, hi in (((w0, HEAD - 0.03), (w1, HEAD)), ((w0, SILL), (w1, SILL + 0.03)),
                   ((w0, SILL), (w0 + 0.03, HEAD)), ((w1 - 0.03, SILL), (w1, HEAD))):
        box("SL_PaneBead", m["sl_dark"], SHELL, (xa, lo[0], lo[1]), (xb, hi[0], hi[1]))
    xa, xb = wx(side, 0.02, -0.065)
    box("SL_WinLedge", m["mat_walnut"], CARDS, (xa, w0 - 0.04, SILL - 0.015), (xb, w1 + 0.04, SILL + 0.012), seg=2, soft=0.006)
    xa, xb = wx(side, -0.064, -0.072)
    strip("SL_WinLedgeNose", m["sl_brass"], CARDS, (xa, w0 - 0.035, SILL - 0.012), (xb, w1 + 0.035, SILL + 0.008))


def frieze(m, side):
    """Over the windows: a walnut pelmet band carrying the gilded frieze (a gilt line top and bottom, a lozenge every
    quarter metre); above it the cornice, whose upstand hides the cove light from the room."""
    z0, z1 = HEAD + 0.02, 2.10
    xa, xb = wx(side, 0.0, -0.12)
    box("SL_Pelmet", m["mat_walnut"], CARDS, (xa, REAR, z0), (xb, FRONT, z1), seg=1, soft=0.006)
    xa, xb = wx(side, -0.12, -0.126)
    strip("SL_FriezeLine", m["sl_gilt"], CARDS, (xa, REAR, z0 + 0.012), (xb, FRONT, z0 + 0.024))
    strip("SL_FriezeLine", m["sl_gilt"], CARDS, (xa, REAR, z1 - 0.024), (xb, FRONT, z1 - 0.012))
    zc = (z0 + z1) * 0.5
    xf = xin(side, 0.124)
    n = int((FRONT - REAR) / 0.25)
    for i in range(n):
        y = REAR + 0.125 + 0.25 * i
        box("SL_FriezeLozenge", m["sl_gilt"], CARDS, (xf - 0.006, y - 0.022, zc - 0.022), (xf + 0.006, y + 0.022, zc + 0.022),
            rot=(45.0, 0.0, 0.0), crisp=False)
        if i < n - 1:
            strip("SL_FriezeDash", m["sl_gilt"], CARDS, (xf - 0.004, y + 0.055, zc - 0.004), (xf + 0.004, y + 0.195, zc + 0.004))
    # The cornice: a moulded ledge, a gilt line on its face, an upstand; the light lies on it behind the upstand.
    prof = [(0.0, z1), (0.16, z1), (0.175, z1 + 0.02), (0.175, 2.245), (0.15, 2.245), (0.15, 2.165), (0.0, 2.165)]
    prof = [(xin(side, d), z) for d, z in prof]
    prism("SL_Cornice", m["mat_walnut"], CARDS, prof, REAR, FRONT, angle=30.0)
    xa, xb = wx(side, -0.175, -0.181)
    strip("SL_CorniceGilt", m["sl_gilt"], CARDS, (xa, REAR, 2.20), (xb, FRONT, 2.215))
    xa, xb = wx(side, -0.02, -0.12)
    box("SL_CoveLight", m["mat_cove"], SHELL, (xa, REAR + 0.05, 2.165), (xb, FRONT - 0.05, 2.172))


def vault(m):
    """The barrel vault, cream, crossed by walnut ribs edged in gilt, a gilt rose and two downlights in each; a gilt
    line along each side of the vault."""
    n = 40
    inner = [vault_pt(math.pi * i / n)[0] for i in range(n + 1)]
    outer = [vault_pt(math.pi * i / n, inset=-0.05)[0] for i in range(n + 1)]
    prof = [(p.x, p.z) for p in inner] + [(p.x, p.z) for p in reversed(outer)]
    prism("SL_Vault", m["sl_vault"], SHELL, prof, REAR - 0.02, FRONT + 0.02, angle=20.0)
    # Lines of gilt along the vault, either side, where the ribs' gilt rose lines would meet.
    for t0 in (0.62, math.pi - 0.62):
        ring_pts = []
        for dt, inset in ((-0.006, 0.0), (0.006, 0.0), (0.006, 0.004), (-0.006, 0.004)):
            p, _ = vault_pt(t0 + dt, inset=inset)
            ring_pts.append((p.x, p.z))
        prism("SL_VaultGilt", m["sl_gilt"], CARDS, ring_pts, REAR, FRONT, angle=60.0)
    for y in RIBS:
        rib(m, y)


def rib(m, y, half=0.075, depth=0.065):
    n = 26
    t0, t1 = 0.22, math.pi - 0.22     # from the cornice's upstand on one side to the other's
    pts = []
    for i in range(n + 1):
        t = t0 + (t1 - t0) * i / n
        pts.append(vault_pt(t))
    rings = []
    for p, nn in pts:
        rings.append([Vector((p.x, y - half, p.z)) - nn * 0.01, Vector((p.x, y + half, p.z)) - nn * 0.01,
                      Vector((p.x, y + half, p.z)) + nn * depth, Vector((p.x, y - half, p.z)) + nn * depth])
    obj = gc.loft_rings("SL_Rib", rings, m["mat_walnut"], CARDS, closed_u=True, cap_ends=True)
    sp = obj.modifiers.new("Split", "EDGE_SPLIT")
    sp.split_angle = math.radians(30.0)
    # Gilt beads along both lower edges of the rib.
    for s in (-1, 1):
        rings = []
        for p, nn in pts:
            yb = y + s * (half - 0.012)
            c = Vector((p.x, yb, p.z)) + nn * (depth + 0.004)
            rings.append([c + Vector((0, 0.008, 0)), c + nn * 0.008, c - Vector((0, 0.008, 0)), c - nn * 0.004])
        gc.loft_rings("SL_RibGilt", rings, m["sl_gilt"], CARDS, closed_u=True, cap_ends=True)
    # A gilt rose at the crown, and a downlight either side.
    zc = CEIL - depth
    lathe("SL_RibRose", m["sl_gilt"], CARDS, XMID, y, [(0.0, zc - 0.035), (0.035, zc - 0.03), (0.062, zc - 0.016),
                                                       (0.072, zc + 0.002)], n=14, angle=60.0)
    for s in (-1, 1):
        x = XMID + s * 0.78
        t = math.acos(max(-1.0, min(1.0, -(x - XMID) / ((XR - XL) * 0.5))))
        p, nn = vault_pt(t, inset=depth)
        a = p + Vector((0, y, 0)) - nn * 0.005
        cyl("SL_DownRing", m["sl_brass"], CARDS, a, a + nn * 0.012, 0.042, n=12)
        cyl("SL_Downlight", m["mat_dome"], CARDS, a + nn * 0.004, a + nn * 0.016, 0.028, n=12)


def floor(m):
    box("SL_FloorPan", m["sl_dark"], SHELL, (XL - WALL_T, REAR - 0.10, -0.06), (XR + WALL_T, FRONT + 0.10, 0.0))
    box("SL_Carpet", m["sl_carpet"], SHELL, (XL, REAR, 0.0), (XR, FRONT, 0.012))


def handrail(m):
    """A brass rail on brackets along the left wall below the windows."""
    d = 0.085
    x = xin(-1, d)
    y0, y1 = REAR + 0.25, 5.62          # it stops short of the desk
    cyl("SL_Handrail", m["sl_brass"], CARDS, (x, y0, 0.70), (x, y1, 0.70), 0.016, n=14, angle=60.0)
    for y in (y0, y1):
        lathe("SL_HandrailEnd", m["sl_brass"], CARDS, x, y, [(0.0, 0.676), (0.019, 0.684), (0.019, 0.716), (0.0, 0.724)], n=12)
    ys = [y0 + 0.08] + [b - 0.28 for a, b in piers()[1:-1]] + [a + 0.28 for a, b in piers()[1:-1]] + [y1 - 0.08]
    for y in [v for v in ys if y0 <= v <= y1]:
        cyl("SL_RailBracket", m["sl_brass"], CARDS, (XL - 0.005, y, 0.70), (x, y, 0.70), 0.008, n=8)
        cyl("SL_RailRose", m["sl_brass"], CARDS, (XL - 0.002, y, 0.70), (XL + 0.008, y, 0.70), 0.025, n=14)


# ---------------------------------------------------------------------------------------------------- the ends

def end_wall(m, yf, dirn):
    """A bulkhead across the carriage at y = yf, its top following the vault; dirn 1: the room lies towards +y."""
    n = 40
    prof = [(XL, -0.01), (XR, -0.01)] + [(vault_pt(math.pi * (n - i) / n)[0].x, vault_pt(math.pi * (n - i) / n)[0].z + 0.01)
                                       for i in range(n + 1)]
    y0, y1 = sorted((yf, yf - dirn * 0.10))
    prism("SL_Bulkhead", m["sl_walnut_dark"], SHELL, prof, y0, y1, angle=20.0)
    # Skirting, dado rail, a frieze line, as the side walls.
    def yr(d0, d1):
        return tuple(sorted((yf + dirn * d0, yf + dirn * d1)))
    ya, yb = yr(0.0, 0.022)
    box("SL_EndSkirting", m["sl_walnut_dark"], CARDS, (XL, ya, 0.0), (XR, yb, 0.13))
    ya, yb = yr(0.0, 0.03)
    box("SL_EndDadoRail", m["mat_walnut"], CARDS, (XL, ya, SILL - 0.07), (XR, yb, SILL - 0.02), seg=2, soft=0.01)
    ya, yb = yr(0.0, 0.12)
    box("SL_EndPelmet", m["mat_walnut"], CARDS, (XL, ya, HEAD + 0.02), (XR, yb, 2.10), seg=1, soft=0.006)
    ya, yb = yr(0.12, 0.126)
    strip("SL_EndFriezeLine", m["sl_gilt"], CARDS, (XL, ya, HEAD + 0.032), (XR, yb, HEAD + 0.044))
    strip("SL_EndFriezeLine", m["sl_gilt"], CARDS, (XL, ya, 2.076), (XR, yb, 2.088))
    # The vestibule beyond: dark; nothing looks into it (the doors are shut), but the body is its true length.
    va, vb = yr(-0.10, -0.10 - VEST_D)
    room_box("SL_Vestibule", m["sl_dark"], SHELL, (XL - WALL_T, va, -0.06), (XR + WALL_T, vb, CEIL + 0.06),
             skip="+y" if dirn > 0 else "-y")


def wall_field(m, yf, dirn, x0, x1, z0, z1, mirror=False):
    """A raised walnut field on a bulkhead with a gilt line round it, or a mirror in a gilt frame."""
    def yr(d0, d1):
        return tuple(sorted((yf + dirn * d0, yf + dirn * d1)))
    if mirror:
        ya, yb = yr(0.0, 0.03)
        box("SL_MirrorFrame", m["sl_gilt"], CARDS, (x0, ya, z0), (x1, yb, z1), seg=2, soft=0.01)
        ya, yb = yr(0.02, 0.034)
        box("SL_Mirror", m["sl_mirror"], CARDS, (x0 + 0.045, ya, z0 + 0.045), (x1 - 0.045, yb, z1 - 0.045))
        return
    ya, yb = yr(0.0, 0.016)
    box("SL_EndField", m["mat_walnut"], CARDS, (x0, ya, z0), (x1, yb, z1), seg=1, soft=0.006)
    ya, yb = yr(0.016, 0.019)
    w = 0.007
    xa, xb, za, zb = x0 + 0.04, x1 - 0.04, z0 + 0.04, z1 - 0.04
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, ya, za), (xb, yb, za + w))
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, ya, zb - w), (xb, yb, zb))
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, ya, za), (xa + w, yb, zb))
    strip("SL_Inlay", m["sl_gilt"], CARDS, (xb - w, ya, za), (xb, yb, zb))


def door(m, yf, dirn, x0, x1):
    """A panelled walnut door, shut, a mirror in its upper panel, a brass handle; a walnut architrave round it."""
    def yr(d0, d1):
        return tuple(sorted((yf + dirn * d0, yf + dirn * d1)))
    ya, yb = yr(0.0, 0.035)
    box("SL_Architrave", m["mat_walnut"], CARDS, (x0 - 0.09, ya, 0.0), (x0, yb, DOOR_H + 0.09), seg=2, soft=0.008)
    box("SL_Architrave", m["mat_walnut"], CARDS, (x1, ya, 0.0), (x1 + 0.09, yb, DOOR_H + 0.09), seg=2, soft=0.008)
    box("SL_Architrave", m["mat_walnut"], CARDS, (x0 - 0.09, ya, DOOR_H), (x1 + 0.09, yb, DOOR_H + 0.09), seg=2, soft=0.008)
    ya, yb = yr(0.035, 0.04)
    for xa, xb in ((x0 - 0.06, x0 - 0.05), (x1 + 0.05, x1 + 0.06)):
        strip("SL_ArchGilt", m["sl_gilt"], CARDS, (xa, ya, 0.0), (xb, yb, DOOR_H + 0.06))
    strip("SL_ArchGilt", m["sl_gilt"], CARDS, (x0 - 0.06, ya, DOOR_H + 0.05), (x1 + 0.06, yb, DOOR_H + 0.06))
    ya, yb = yr(0.0, 0.025)
    box("SL_Door", m["sl_walnut_dark"], CARDS, (x0, ya, 0.0), (x1, yb, DOOR_H))
    # Its panels: a mirror above, two raised fields below, gilt lines round them.
    wall_field(m, yf + dirn * 0.025, dirn, x0 + 0.09, x1 - 0.09, 0.12, 0.88)
    wall_field(m, yf + dirn * 0.025, dirn, x0 + 0.07, x1 - 0.07, 1.02, DOOR_H - 0.09, mirror=True)
    # The handle and its plate, on the side away from the hinge.
    hx = x1 - 0.08
    ya = yf + dirn * 0.025
    box("SL_DoorPlate", m["sl_brass"], CARDS, (hx - 0.022, min(ya, ya + dirn * 0.008), 0.86), (hx + 0.022, max(ya, ya + dirn * 0.008), 1.12), seg=1, soft=0.004)
    cyl("SL_DoorHandle", m["sl_brass"], CARDS, (hx, ya, 1.0), (hx, ya + dirn * 0.06, 1.0), 0.008, n=10)
    cyl("SL_DoorHandle", m["sl_brass"], CARDS, (hx + 0.006, ya + dirn * 0.06, 1.0), (hx - 0.11, ya + dirn * 0.06, 1.0), 0.011, n=10)


def sconce(m, col, base, normal, z, s=1.0):
    """A wall light: a brass back plate, an arm, a cup and a pleated cream shade that glows."""
    nrm = Vector(normal).normalized()
    b = Vector(base)
    p0 = Vector((b.x, b.y, z))
    cyl("SL_SconcePlate", m["sl_brass"], col, p0, p0 + nrm * 0.012, 0.045 * s, n=16)
    tip = p0 + nrm * 0.13 * s + Vector((0, 0, 0.06 * s))
    tube("SL_SconceArm", m["sl_brass"], col, [p0 + nrm * 0.01, p0 + nrm * 0.07 * s + Vector((0, 0, -0.01)), tip], 0.007, n=8)
    cone("SL_SconceCup", m["sl_brass"], col, tip.x, tip.y, tip.z, tip.z + 0.03 * s, 0.012, 0.025 * s, n=12)
    cone("SL_SconceShade", m["mat_dome"], col, tip.x, tip.y, tip.z + 0.03 * s, tip.z + 0.15 * s, 0.075 * s, 0.045 * s, n=12)
    cone("SL_SconceRim", m["sl_gilt"], col, tip.x, tip.y, tip.z + 0.144 * s, tip.z + 0.152 * s, 0.047 * s, 0.045 * s, n=12)


def ends(m):
    end_wall(m, REAR, 1)
    end_wall(m, FRONT, -1)
    # The rear: the headboard's wall on the right, a door to the dressing room on the left, a lamp between.
    door(m, REAR, 1, -1.86, -1.08)
    wall_field(m, REAR, 1, -0.80, XR - 0.06, 1.60, HEAD - 0.06)
    sconce(m, CARDS, (-0.92, REAR, 0.0), (0.0, 1.0, 0.0), 1.50)
    # The front: a door on the carriage's middle line, tall mirrors in gilt frames either side, a lamp on each.
    dx0, dx1 = XMID - 0.40, XMID + 0.40
    door(m, FRONT, -1, dx0, dx1)
    wall_field(m, FRONT, -1, XL + 0.12, dx0 - 0.22, 0.95, HEAD - 0.02, mirror=True)
    wall_field(m, FRONT, -1, dx1 + 0.22, XR - 0.12, 0.95, HEAD - 0.02, mirror=True)
    wall_field(m, FRONT, -1, XL + 0.12, dx0 - 0.22, 0.19, SILL - 0.13)
    wall_field(m, FRONT, -1, dx1 + 0.22, XR - 0.12, 0.19, SILL - 0.13)
    for x in ((XL + dx0 - 0.10) * 0.5, (dx1 + 0.10 + XR) * 0.5):
        sconce(m, CARDS, (x, FRONT, 0.0), (0.0, -1.0, 0.0), 1.42)


# ---------------------------------------------------------------------------------------------------- soft things

def cushion(name, mat, col, loc, hw, hh, ht, rot=(0.0, 0.0, 0.0), n=12, pipe=None, pinch=0.07, pipe_r=0.0065):
    """A plump cushion or pillow, wide hw*2 (local x), tall hh*2 (local z), ht thick at its middle each side (local y),
    its edges drawn in between the corners; turned by rot (deg, XYZ) and set at loc. pipe: the piping's material."""
    def spaced(k):
        s = -1.0 + 2.0 * k / n
        return math.sin(s * math.pi * 0.5)

    def f(u, v):
        return ((1.0 - abs(u) ** 3.0) * (1.0 - abs(v) ** 3.0)) ** 0.34

    bm = bmesh.new()
    front = {}
    back = {}
    for i in range(n + 1):
        for j in range(n + 1):
            u, v = spaced(i), spaced(j)
            x = hw * u * (1.0 - pinch * (1.0 - v * v))
            z = hh * v * (1.0 - pinch * (1.0 - u * u))
            t = ht * f(u, v)
            edge = i in (0, n) or j in (0, n)
            front[i, j] = bm.verts.new((x, -t, z))
            back[i, j] = front[i, j] if edge else bm.verts.new((x, t, z))
    for i in range(n):
        for j in range(n):
            q = (front[i, j], front[i + 1, j], front[i + 1, j + 1], front[i, j + 1])
            bm.faces.new(q)
            q = (back[i, j], back[i, j + 1], back[i + 1, j + 1], back[i + 1, j])
            bm.faces.new(q)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler([math.radians(a) for a in rot], 'XYZ')
    _finish(obj, mat, col, None)
    out = [obj]
    if pipe is not None:
        ring = []
        for i in range(0, n, 2):
            ring.append((i, 0))
        for j in range(0, n, 2):
            ring.append((n, j))
        for i in range(n, 0, -2):
            ring.append((i, n))
        for j in range(n, 0, -2):
            ring.append((0, j))
        pts = []
        for i, j in ring:
            u, v = spaced(i), spaced(j)
            pts.append(Vector((hw * u * (1.0 - pinch * (1.0 - v * v)), 0.0, hh * v * (1.0 - pinch * (1.0 - u * u)))))
        p = tube(name + "Pipe", pipe, col, pts, pipe_r, n=5, closed=True)
        p.location = obj.location
        p.rotation_euler = obj.rotation_euler
        out.append(p)
    return out


def throw(name, mat, col, x_wall, x_edge, y0, y1, z_top, r, drop_side, drop_foot, cell, amp, diamond, res=0.03,
          hem=None, phase=0.0):
    """A quilted velvet throw laid flat from the wall to x_edge and from y0 to y1, then over the bed's left side
    (drop_side below the roll) and its foot (drop_foot), its corner hanging lowest. cell: the quilting's square
    (diamond: turned 45 degrees); amp: how high each square puffs up. A hem cord along its free edges."""
    a_flat = x_wall - x_edge
    b_flat = y1 - y0
    roll = math.pi * r * 0.5
    a_tot = a_flat + roll + drop_side
    b_tot = b_flat + roll + drop_foot
    ni = int(a_tot / res) + 1
    nj = int(b_tot / res) + 1

    def wrap(e):
        if e <= 0.0:
            return 0.0, 0.0, 0.0
        if e <= roll:
            ph = e / r
            return r * math.sin(ph), r * (1.0 - math.cos(ph)), ph
        return r, r + (e - roll), math.pi * 0.5

    rows = []
    for j in range(nj + 1):
        b = b_tot * j / nj
        row = []
        for i in range(ni + 1):
            a = a_tot * i / ni
            oa, da, pa = wrap(a - a_flat)
            ob, db, pb = wrap(b - b_flat)
            x = (x_wall - a) if a <= a_flat else (x_edge - oa)
            y = (y0 + b) if b <= b_flat else (y1 + ob)
            z = z_top - da - db
            nrm = Vector((-math.sin(pa), math.sin(pb), math.cos(pa) * math.cos(pb))).normalized()
            if diamond:
                p, q = (a + b) / cell, (a - b) / cell
            else:
                p, q = a / cell, b / cell
            puff = amp * (abs(math.sin(math.pi * p) * math.sin(math.pi * q))) ** 0.55
            crush = 0.0035 * math.sin(a * 21.0 + b * 6.0 + phase) * math.sin(b * 17.0 - a * 5.0 + phase * 0.7)
            # the edges sit down onto what is under them; the hanging part swings a little
            sway = 0.012 * math.sin(b * 4.0 + phase) * min(1.0, max(0.0, (a - a_flat - roll) / 0.2))
            row.append(Vector((x, y, z)) + nrm * (puff + crush) + Vector((-sway, 0.0, 0.0)))
        rows.append(row)
    objs = [sheet(name, mat, col, rows, (0.0, 0.0, 1.0))]
    if hem is not None:
        pts = ([rows[0][i] for i in range(0, ni, 2)] + [rows[j][ni] for j in range(0, nj + 1, 2)]
               + [rows[nj][i] for i in range(ni - 2, -1, -2)])
        objs.append(tube(name + "Hem", hem, col, pts, 0.008, n=6))
    return objs


def bed(m):
    x0, x1, y0, y1 = BED
    # The base: walnut on a dark recessed plinth, a gilt line round it.
    box("SL_BedToe", m["sl_walnut_dark"], SEATS, (x0 + 0.05, y0, 0.0), (x1, y1 - 0.05, 0.07))
    box("SL_BedBase", m["mat_walnut"], SEATS, (x0, y0, 0.07), (x1, y1 + 0.02, 0.30), seg=2, soft=0.015)
    strip("SL_BedGilt", m["sl_gilt"], SEATS, (x0 - 0.004, y0, 0.24), (x0 + 0.004, y1 + 0.016, 0.248))
    strip("SL_BedGilt", m["sl_gilt"], SEATS, (x0 + 0.01, y1 + 0.02, 0.24), (x1, y1 + 0.026, 0.248))
    # The mattress and its sheet, a duvet over the lower part with its side falling over the edge, the top sheet
    # turned down over it.
    box("SL_Mattress", m["sl_linen"], SEATS, (x0 + 0.01, y0 + 0.01, 0.30), (x1 - 0.005, y1, MATTRESS_TOP), soft=0.06, seg=4)
    box("SL_Duvet", m["sl_linen"], SEATS, (x0 - 0.02, -0.12, MATTRESS_TOP - 0.03), (x1 - 0.01, y1 + 0.015, MATTRESS_TOP + 0.055), soft=0.035, seg=3)
    box("SL_DuvetSide", m["sl_linen"], SEATS, (x0 - 0.04, -0.12, 0.30), (x0 + 0.01, y1 + 0.015, MATTRESS_TOP + 0.03), soft=0.018, seg=2)
    box("SL_SheetFold", m["sl_linen"], SEATS, (x0 - 0.03, -0.16, MATTRESS_TOP + 0.02), (x1 - 0.01, 0.06, MATTRESS_TOP + 0.085), soft=0.03, seg=3)
    # The headboard: a walnut frame round a channel-tufted velvet panel, a gilt line along its crest.
    hy0, hy1 = REAR, y0
    box("SL_HeadFrame", m["mat_walnut"], SEATS, (x0 - 0.04, hy0, 0.25), (x1, hy1, 1.50), seg=2, soft=0.02)
    box("SL_HeadCrest", m["mat_walnut"], SEATS, (x0 - 0.06, hy0, 1.46), (x1, hy1 + 0.025, 1.54), seg=3, soft=0.025)
    strip("SL_HeadGilt", m["sl_gilt"], SEATS, (x0 - 0.05, hy1 + 0.024, 1.495), (x1 - 0.01, hy1 + 0.03, 1.505))
    nch = 7
    cw = (x1 - x0 - 0.12) / nch
    for k in range(nch):
        cx0 = x0 + 0.06 + cw * k
        box("SL_HeadChannel", m["sl_vel_wine"], SEATS, (cx0 + 0.004, hy1 - 0.005, 0.52), (cx0 + cw - 0.004, hy1 + 0.045, 1.40), soft=0.022, seg=3)
    # Pillows: two big square ones against the headboard, two in front, a velvet cushion either side of the viewer
    # and two leaning on the wall; none nearer the eyes than 0.35 m.
    for x in (-0.40, 0.43):
        cushion("SL_PillowEuro", m["sl_pillow"], SEATS, (x, -0.77, 0.86), 0.39, 0.34, 0.10, rot=(17.0, 0.0, 0.0), n=14)
    for x, rz in ((-0.39, -3.0), (0.41, 4.0)):
        cushion("SL_Pillow", m["sl_pillow"], SEATS, (x, -0.58, 0.71), 0.37, 0.245, 0.085, rot=(30.0, 0.0, rz), n=14)
    cushion("SL_Cushion", m["sl_vel_red"], SEATS, (-0.58, -0.40, 0.73), 0.22, 0.22, 0.075, rot=(32.0, 0.0, 18.0), pipe=m["sl_vel_blue"])
    cushion("SL_Cushion", m["sl_vel_blue"], SEATS, (-0.66, -0.25, 0.68), 0.19, 0.19, 0.07, rot=(40.0, 0.0, 28.0), pipe=m["sl_gilt"], pipe_r=0.005)
    cushion("SL_Cushion", m["sl_vel_blue"], SEATS, (0.58, -0.40, 0.74), 0.22, 0.22, 0.075, rot=(30.0, 0.0, -20.0), pipe=m["sl_vel_red"])
    cushion("SL_Cushion", m["sl_vel_red"], SEATS, (0.67, -0.14, 0.73), 0.23, 0.23, 0.075, rot=(-22.0, 0.0, -90.0), pipe=m["sl_vel_blue"])
    cushion("SL_Cushion", m["sl_vel_blue"], SEATS, (0.69, 0.22, 0.72), 0.21, 0.21, 0.07, rot=(-18.0, 0.0, -96.0), pipe=m["sl_gilt"], pipe_r=0.005)
    # The throws: blue over the middle of the bed, red folded across its foot, both over the left side.
    zb = MATTRESS_TOP + 0.06
    throw("SL_ThrowBlue", m["sl_vel_blue"], SEATS, x1 - 0.015, x0 - 0.02, 0.06, y1 + 0.015, zb, 0.055, 0.20, 0.10,
          0.16, 0.026, False, hem=m["sl_vel_blue"], phase=0.4)
    throw("SL_ThrowRed", m["sl_vel_red"], SEATS, x1 - 0.015, x0 - 0.03, 0.62, y1 + 0.015, zb + 0.042, 0.075, 0.36, 0.16,
          0.13, 0.022, True, hem=m["sl_vel_red"], phase=1.9)
    # A low velvet bench at the foot of the bed.
    by0, by1 = y1 + 0.13, y1 + 0.55
    for x in (x0 + 0.12, x1 - 0.12):
        for y in (by0 + 0.05, by1 - 0.05):
            cone("SL_BenchLeg", m["mat_walnut"], SEATS, x, y, 0.0, 0.26, 0.016, 0.026, n=10)
            cone("SL_BenchFoot", m["sl_brass"], SEATS, x, y, 0.0, 0.025, 0.018, 0.018, n=10)
    box("SL_BenchRail", m["mat_walnut"], SEATS, (x0 + 0.09, by0 + 0.02, 0.24), (x1 - 0.09, by1 - 0.02, 0.32), seg=2, soft=0.012)
    box("SL_BenchTop", m["sl_vel_blue"], SEATS, (x0 + 0.08, by0, 0.31), (x1 - 0.08, by1, 0.47), soft=0.05, seg=4)
    tube("SL_BenchPipe", m["sl_gilt"], SEATS, [(x0 + 0.10, by0 + 0.01, 0.335), (x1 - 0.10, by0 + 0.01, 0.335)], 0.005, n=5)
    # A reading lamp on the wall over the bed, and one on the rear wall by the side table.
    sconce(m, SEATS, (XR, -0.30, 0.0), (-1.0, 0.0, 0.0), 1.52)


def side_table(m):
    """A small marble-topped table at the bed's left, a brass tray on it with a decanter and two cut glasses."""
    x0, x1, y0, y1 = -1.38, -0.92, -0.14, 0.30
    zt = 0.60
    for x in (x0 + 0.035, x1 - 0.035):
        for y in (y0 + 0.035, y1 - 0.035):
            cone("SL_TableLeg", m["mat_walnut"], SEATS, x, y, 0.025, zt - 0.06, 0.013, 0.02, n=10)
            cone("SL_TableShoe", m["sl_brass"], SEATS, x, y, 0.0, 0.03, 0.015, 0.014, n=10)
    box("SL_TableApron", m["mat_walnut"], SEATS, (x0 + 0.015, y0 + 0.015, zt - 0.075), (x1 - 0.015, y1 - 0.015, zt - 0.005), seg=1, soft=0.005)
    box("SL_TableShelf", m["mat_walnut"], SEATS, (x0 + 0.03, y0 + 0.03, 0.15), (x1 - 0.03, y1 - 0.03, 0.17), seg=1, soft=0.004)
    box("SL_TableTop", m["sl_marble"], SEATS, (x0, y0, zt - 0.005), (x1, y1, zt + 0.022), seg=2, soft=0.008)
    strip("SL_TableGilt", m["sl_gilt"], SEATS, (x0 + 0.012, y0 + 0.012, zt - 0.012), (x1 - 0.012, y1 - 0.012, zt - 0.006))
    zt += 0.022
    tx, ty = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    lathe("SL_Tray", m["sl_brass"], SEATS, tx, ty, [(0.0, zt), (0.17, zt), (0.178, zt + 0.004), (0.18, zt + 0.018),
                                                    (0.172, zt + 0.018), (0.168, zt + 0.007), (0.0, zt + 0.007)], n=32, angle=40.0, scale_y=0.72)
    zt += 0.007
    # The decanter: square-shouldered, cut in eight faces; whisky in its lower part, a ball stopper.
    dx, dy = tx - 0.055, ty - 0.02
    liquid = 0.085
    prof = [(0.0, 0.0), (0.05, 0.0), (0.056, 0.008), (0.058, 0.06), (0.058, liquid)]
    lathe("SL_DecanterWhisky", m["sl_whisky"], SEATS, dx, dy, [(r, zt + z) for r, z in prof], n=8, angle=30.0)
    prof = [(0.058, liquid), (0.058, 0.15), (0.05, 0.172), (0.028, 0.19), (0.017, 0.205), (0.016, 0.245), (0.022, 0.25), (0.0, 0.252)]
    lathe("SL_Decanter", m["sl_glass"], SEATS, dx, dy, [(r, zt + z) for r, z in prof], n=8, angle=30.0)
    prof = [(0.0, 0.245), (0.012, 0.248), (0.026, 0.268), (0.028, 0.285), (0.02, 0.30), (0.0, 0.306)]
    lathe("SL_Stopper", m["sl_glass"], SEATS, dx, dy, [(r, zt + z) for r, z in prof], n=8, angle=30.0)
    # Two tumblers, open, one with whisky in it.
    for gx, gy, full in ((tx + 0.07, ty + 0.05, True), (tx + 0.085, ty - 0.055, False)):
        r, h = 0.036, 0.088
        prof = [(0.0, 0.0), (r - 0.002, 0.0), (r, 0.004), (r, h), (r - 0.004, h), (r - 0.004, 0.016), (0.0, 0.016)]
        lathe("SL_Tumbler", m["sl_glass"], SEATS, gx, gy, [(rr, zt + z) for rr, z in prof], n=10, angle=30.0)
        if full:
            lathe("SL_TumblerWhisky", m["sl_whisky"], SEATS, gx, gy, [(0.0, zt + 0.016), (r - 0.0045, zt + 0.016),
                                                                     (r - 0.0045, zt + 0.042), (0.0, zt + 0.042)], n=10, angle=30.0)


# ---------------------------------------------------------------------------------------------------- the cabinet

def cabinet(m):
    """The tall walnut cabinet at the foot of the bed: a sideboard with three panelled doors and a marble top, above it
    a panel holding the film's surround (a thick brass frame round a dark back; the app draws the film in it), fluted
    pilasters with gilt lines either side, a cornice on top."""
    x0, x1, y0, y1 = CAB
    zt = 0.80
    yp = SCREEN_Y + 0.03          # the upper panel's face
    box("SL_CabPlinth", m["sl_walnut_dark"], CARDS, (x0 + 0.03, y0 + 0.03, 0.0), (x1, y1 - 0.03, 0.09))
    box("SL_CabBody", m["mat_walnut"], CARDS, (x0, y0, 0.09), (x1, y1, zt - 0.03), seg=1, soft=0.006)
    box("SL_CabTop", m["sl_marble"], CARDS, (x0 - 0.02, y0 - 0.025, zt - 0.03), (x1, y1 + 0.02, zt), seg=2, soft=0.008)
    strip("SL_CabTopGilt", m["sl_gilt"], CARDS, (x0 - 0.018, y0 - 0.03, zt - 0.036), (x1, y0 - 0.024, zt - 0.03))
    nd = 3
    dw = (x1 - x0 - 0.10) / nd
    for k in range(nd):
        a = x0 + 0.05 + dw * k + 0.012
        b = a + dw - 0.024
        box("SL_CabDoor", m["mat_walnut"], CARDS, (a, y0 - 0.014, 0.14), (b, y0 + 0.002, zt - 0.08), seg=1, soft=0.005)
        w = 0.007
        za, zb, xa, xb = 0.19, zt - 0.13, a + 0.05, b - 0.05
        ya, yb = y0 - 0.017, y0 - 0.013
        strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, ya, za), (xb, yb, za + w))
        strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, ya, zb - w), (xb, yb, zb))
        strip("SL_Inlay", m["sl_gilt"], CARDS, (xa, ya, za), (xa + w, yb, zb))
        strip("SL_Inlay", m["sl_gilt"], CARDS, (xb - w, ya, za), (xb, yb, zb))
        hx = b - 0.04 if k < nd - 1 else a + 0.04
        cyl("SL_CabKnobStem", m["sl_brass"], CARDS, (hx, y0 - 0.012, zt - 0.20), (hx, y0 - 0.03, zt - 0.20), 0.006, n=8)
        cyl("SL_CabKnob", m["sl_brass"], CARDS, (hx, y0 - 0.028, zt - 0.20), (hx, y0 - 0.042, zt - 0.20), 0.013, n=12)
    # The upper panel round the screen.
    box("SL_CabUpper", m["mat_walnut"], CARDS, (x0, yp, zt), (x1, y1, CAB_TOP - 0.06), seg=1, soft=0.006)
    # Fluted pilasters either side of the screen, gilt lines in their flutes.
    sx0 = SCREEN_X - SCREEN_W * 0.5
    sx1 = SCREEN_X + SCREEN_W * 0.5
    for pa, pb in ((x0, sx0 - 0.055), (sx1 + 0.055, x1)):
        box("SL_Pilaster", m["mat_walnut"], CARDS, (pa, yp - 0.03, zt), (pb, yp, CAB_TOP - 0.06), seg=1, soft=0.006)
        for k in range(3):
            fx = pa + (pb - pa) * (k + 1) / 4.0
            strip("SL_PilasterGilt", m["sl_gilt"], CARDS, (fx - 0.004, yp - 0.034, zt + 0.10), (fx + 0.004, yp - 0.03, CAB_TOP - 0.16))
    # The screen's surround: a dark back just behind the picture's plane, a thick brass frame proud of it.
    z0, z1 = SCREEN_BOTTOM, SCREEN_BOTTOM + SCREEN_H
    box("SL_ScreenBack", m["sl_black"], CARDS, (sx0 - 0.005, SCREEN_Y + 0.012, z0 - 0.005), (sx1 + 0.005, yp, z1 + 0.005))
    path = rounded_rect(sx0, sx1, z0, z1, 0.012, segs=2)
    prof = [(0.0, -0.022), (0.0, -0.004), (0.006, 0.008), (0.022, 0.014), (0.04, 0.012), (0.05, 0.004), (0.055, -0.006), (0.055, -0.036)]
    # (o: away from the picture, d: towards the viewer from the picture's plane)
    rings = []
    for (px, pz), (nx, nz) in path:
        rings.append([Vector((px + nx * o, SCREEN_Y - d, pz + nz * o)) for o, d in prof])
    gc.loft_rings("SL_ScreenFrame", rings, m["sl_brass"], CARDS, closed_u=True, closed_v=True)
    # Above the screen: a field with a gilt cartouche line; the cornice.
    fa, fb = sx0 + 0.10, sx1 - 0.10
    za, zb = z1 + 0.10, CAB_TOP - 0.14
    if zb - za > 0.05:
        w = 0.007
        ya, yb = yp - 0.004, yp
        strip("SL_Inlay", m["sl_gilt"], CARDS, (fa, ya, za), (fb, yb, za + w))
        strip("SL_Inlay", m["sl_gilt"], CARDS, (fa, ya, zb - w), (fb, yb, zb))
        strip("SL_Inlay", m["sl_gilt"], CARDS, (fa, ya, za), (fa + w, yb, zb))
        strip("SL_Inlay", m["sl_gilt"], CARDS, (fb - w, ya, za), (fb, yb, zb))
    prof = [(0.0, CAB_TOP - 0.06), (0.03, CAB_TOP - 0.06), (0.05, CAB_TOP - 0.035), (0.06, CAB_TOP - 0.01), (0.06, CAB_TOP), (0.0, CAB_TOP)]
    # the cornice runs round the front and the left side
    pr = [(x0 - d, z) for d, z in prof]
    prism("SL_CabCorniceL", m["mat_walnut"], CARDS, pr, yp - 0.06, y1 + 0.06, angle=30.0)
    box("SL_CabCap", m["mat_walnut"], CARDS, (x0, yp, CAB_TOP - 0.062), (x1, y1, CAB_TOP - 0.002))
    bm_pts = [(yp - d, z) for d, z in prof]
    # front run: a prism along x built by swapping axes
    cornice_front(m, x0 - 0.06, x1, bm_pts)
    strip("SL_CabCorniceGilt", m["sl_gilt"], CARDS, (x0 - 0.06, yp - 0.066, CAB_TOP - 0.03), (x1, yp - 0.06, CAB_TOP - 0.018))
    strip("SL_CabCorniceGilt", m["sl_gilt"], CARDS, (x0 - 0.066, yp - 0.06, CAB_TOP - 0.03), (x0 - 0.06, y1 + 0.06, CAB_TOP - 0.018))
    # The cabinet's back, seen from beyond it: two raised fields with gilt lines.
    for a, b in ((x0 + 0.06, (x0 + x1) * 0.5 - 0.03), ((x0 + x1) * 0.5 + 0.03, x1 - 0.06)):
        box("SL_CabBackField", m["mat_walnut"], CARDS, (a, y1, 0.16), (b, y1 + 0.014, CAB_TOP - 0.16), seg=1, soft=0.005)
    box("SL_CabSideField", m["mat_walnut"], CARDS, (x0 - 0.014, y0 + 0.06, 0.16), (x0, y1 - 0.06, zt - 0.10), seg=1, soft=0.005)
    box("SL_CabSideField", m["mat_walnut"], CARDS, (x0 - 0.014, yp + 0.03, zt + 0.08), (x0, y1 - 0.04, CAB_TOP - 0.16), seg=1, soft=0.005)


def cornice_front(m, xa, xb, prof_yz):
    """A moulding run along x from xa to xb, its outline [(y, z), ...]."""
    bm = bmesh.new()
    a = [bm.verts.new((xa, u, v)) for u, v in prof_yz]
    b = [bm.verts.new((xb, u, v)) for u, v in prof_yz]
    n = len(prof_yz)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("SL_CabCorniceF")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("SL_CabCorniceF", me)
    return _finish(obj, m["mat_walnut"], CARDS, 30.0)


# ---------------------------------------------------------------------------------------------------- the lounge

def tub_chair(m, loc, yaw):
    """An upholstered tub armchair facing +y before turning: a round velvet drum on four turned walnut legs, a seat
    cushion, a back that wraps round to low arms with a rolled top."""
    parts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 0.22, sy * 0.21
            parts.append(cone("SL_ChairLeg", m["mat_walnut"], SEATS, x, y, 0.02, 0.14, 0.014, 0.022, n=10))
            parts.append(cone("SL_ChairShoe", m["sl_brass"], SEATS, x, y, 0.0, 0.022, 0.016, 0.015, n=10))
    parts.append(lathe("SL_ChairDrum", m["sl_vel_taupe"], SEATS, 0.0, 0.0,
                       [(0.0, 0.13), (0.30, 0.13), (0.325, 0.145), (0.335, 0.20), (0.335, 0.36), (0.32, 0.385), (0.0, 0.385)],
                       n=28, angle=None))
    parts.append(lathe("SL_ChairSeat", m["sl_vel_taupe"], SEATS, 0.0, 0.035,
                       [(0.0, 0.375), (0.24, 0.375), (0.285, 0.39), (0.30, 0.42), (0.29, 0.452), (0.25, 0.47), (0.0, 0.478)],
                       n=28, angle=None))
    # The back: a horseshoe from arm to arm round the back.
    rings = []
    R = 0.285
    span = 128.0
    steps = 24
    for k in range(steps + 1):
        th = math.radians(-span + 2.0 * span * k / steps)
        top = 0.62 + 0.20 * math.cos(math.radians(90.0 * (math.degrees(th) / span))) ** 1.5
        cth, sth = math.cos(th), math.sin(th)
        dr = Vector((sth, -cth, 0.0))       # outward from the seat's middle
        prof = [(-0.06, 0.37), (-0.065, top - 0.065)]
        for a in range(1, 8):
            ang = math.radians(180.0 - 180.0 * a / 8)
            prof.append((0.065 * math.cos(ang), top - 0.065 + 0.065 * math.sin(ang)))
        prof += [(0.065, top - 0.065), (0.06, 0.37)]
        rings.append([dr * (R + rr) + Vector((0.0, 0.0, z)) for rr, z in prof])
    parts.append(gc.loft_rings("SL_ChairBack", rings, m["sl_vel_taupe"], SEATS, closed_u=True, cap_ends=True))
    for th in (-span, span):
        t = math.radians(th)
        c = Vector((math.sin(t), -math.cos(t), 0.0)) * R
        parts.append(lathe("SL_ChairArmEnd", m["sl_vel_taupe"], SEATS, c.x, c.y,
                           [(0.0, 0.36), (0.064, 0.37), (0.068, 0.55), (0.06, 0.63), (0.035, 0.66), (0.0, 0.665)], n=14, angle=None))
    place(parts, loc, yaw)


def round_table(m, x, y, r=0.24, zt=0.56):
    lathe("SL_RTableBase", m["mat_walnut"], SEATS, x, y, [(0.0, 0.0), (0.16, 0.0), (0.16, 0.02), (0.12, 0.035), (0.04, 0.06),
                                                         (0.028, 0.10), (0.028, zt - 0.08), (0.045, zt - 0.05), (0.09, zt - 0.03), (0.0, zt - 0.03)], n=20)
    lathe("SL_RTableTop", m["sl_marble"], SEATS, x, y, [(0.0, zt - 0.03), (r, zt - 0.03), (r + 0.008, zt - 0.015), (r, zt), (0.0, zt)], n=32)
    lathe("SL_RTableGilt", m["sl_gilt"], SEATS, x, y, [(r - 0.004, zt - 0.036), (r + 0.002, zt - 0.036), (r + 0.002, zt - 0.03), (r - 0.004, zt - 0.03)], n=32)


def table_lamp(m, x, y, z, s=1.0):
    """A lamp: a brass foot and stem, a cream shade that glows."""
    lathe("SL_LampFoot", m["sl_brass"], SEATS, x, y, [(0.0, z), (0.06 * s, z), (0.062 * s, z + 0.012), (0.03 * s, z + 0.03),
                                                      (0.012, z + 0.05), (0.008, z + 0.05)], n=20)
    cyl("SL_LampStem", m["sl_brass"], SEATS, (x, y, z + 0.04), (x, y, z + 0.30 * s), 0.008, n=10)
    cone("SL_LampShade", m["mat_dome"], SEATS, x, y, z + 0.22 * s, z + 0.38 * s, 0.11 * s, 0.07 * s, n=20)


def settee(m):
    """A two-seat settee against the right wall beyond the cabinet, blue velvet, rolled arms."""
    x0, x1, y0, y1 = XR - 0.66, XR - 0.02, 3.30, 4.80
    for x in (x0 + 0.06, x1 - 0.08):
        for y in (y0 + 0.06, y1 - 0.06):
            cone("SL_SetteeLeg", m["mat_walnut"], SEATS, x, y, 0.0, 0.14, 0.015, 0.022, n=10)
    box("SL_SetteeBase", m["sl_vel_blue"], SEATS, (x0, y0 + 0.02, 0.13), (x1, y1 - 0.02, 0.38), soft=0.03)
    box("SL_SetteeBack", m["sl_vel_blue"], SEATS, (x1 - 0.17, y0 + 0.02, 0.30), (x1, y1 - 0.02, 0.80), soft=0.06, seg=4)
    for y in (y0, y1):
        a, b = sorted((y, y + (0.15 if y == y0 else -0.15)))
        box("SL_SetteeArm", m["sl_vel_blue"], SEATS, (x0, a, 0.30), (x1 - 0.02, b, 0.58), soft=0.04)
        yc = (a + b) * 0.5
        cyl("SL_SetteeRoll", m["sl_vel_blue"], SEATS, (x0 - 0.01, yc, 0.585), (x1 - 0.08, yc, 0.585), 0.085, n=16, angle=70.0)
    ym = (y0 + y1) * 0.5
    for a, b in ((y0 + 0.15, ym), (ym, y1 - 0.15)):
        box("SL_SetteeSeat", m["sl_vel_blue"], SEATS, (x0 + 0.02, a + 0.005, 0.37), (x1 - 0.15, b - 0.005, 0.49), soft=0.05, seg=4)
    cushion("SL_SetteeCushion", m["sl_vel_red"], SEATS, (x1 - 0.24, y0 + 0.40, 0.66), 0.21, 0.21, 0.07, rot=(-15.0, 0.0, -78.0), pipe=m["sl_gilt"], pipe_r=0.005)


def sideboard(m):
    x0, x1, y0, y1 = XR - 0.46, XR, 7.90, 9.50
    zt = 0.78
    box("SL_SideboardPlinth", m["sl_walnut_dark"], CARDS, (x0 + 0.03, y0 + 0.03, 0.0), (x1, y1 - 0.03, 0.08))
    box("SL_Sideboard", m["mat_walnut"], CARDS, (x0, y0, 0.08), (x1, y1, zt - 0.03), seg=1, soft=0.006)
    box("SL_SideboardTop", m["sl_marble"], CARDS, (x0 - 0.02, y0 - 0.02, zt - 0.03), (x1, y1 + 0.02, zt), seg=2, soft=0.008)
    for k in range(3):
        a = y0 + 0.05 + (y1 - y0 - 0.10) * k / 3 + 0.012
        b = y0 + 0.05 + (y1 - y0 - 0.10) * (k + 1) / 3 - 0.012
        box("SL_SideboardDoor", m["mat_walnut"], CARDS, (x0 - 0.014, a, 0.13), (x0 + 0.002, b, zt - 0.08), seg=1, soft=0.005)
        ya, yb = a + 0.045, b - 0.045
        w = 0.007
        for lo, hi in (((ya, 0.18), (yb, 0.18 + w)), ((ya, zt - 0.13 - w), (yb, zt - 0.13)), ((ya, 0.18), (ya + w, zt - 0.13)),
                       ((yb - w, 0.18), (yb, zt - 0.13))):
            strip("SL_Inlay", m["sl_gilt"], CARDS, (x0 - 0.017, lo[0], lo[1]), (x0 - 0.013, hi[0], hi[1]))
    table_lamp(m, x0 + 0.24, y0 + 0.30, zt)
    table_lamp(m, x0 + 0.24, y1 - 0.30, zt)


def desk(m):
    """A writing desk under a left window, its own lamp; a tub chair drawn up to it."""
    x0, x1, y0, y1 = XL, XL + 0.52, 5.80, 6.95
    zt = 0.74
    for x in (x0 + 0.06, x1 - 0.04):
        for y in (y0 + 0.04, y1 - 0.04):
            cone("SL_DeskLeg", m["mat_walnut"], SEATS, x, y, 0.0, zt - 0.08, 0.016, 0.024, n=10)
    box("SL_DeskApron", m["mat_walnut"], SEATS, (x0 + 0.03, y0 + 0.02, zt - 0.12), (x1 - 0.02, y1 - 0.02, zt - 0.02), seg=1, soft=0.005)
    box("SL_DeskTop", m["mat_walnut"], SEATS, (x0 + 0.02, y0, zt - 0.025), (x1, y1, zt), seg=2, soft=0.008)
    box("SL_DeskLeather", m["sl_vel_wine"], SEATS, (x0 + 0.10, y0 + 0.12, zt), (x1 - 0.06, y1 - 0.12, zt + 0.004))
    table_lamp(m, x0 + 0.20, y1 - 0.18, zt, s=0.85)
    tub_chair(m, (x1 + 0.28, (y0 + y1) * 0.5, 0.0), 90.0)


def lounge(m):
    tub_chair(m, (-1.50, 3.70, 0.0), 200.0)
    tub_chair(m, (-1.48, 5.05, 0.0), 240.0)
    round_table(m, -1.82, 4.40)
    settee(m)
    sideboard(m)
    desk(m)
    # A lamp on each pier beyond the cabinet, both sides.
    for a, b in piers()[2:-1]:
        y = (a + b) * 0.5
        sconce(m, CARDS, (XL, y, 0.0), (1.0, 0.0, 0.0), 1.50)
        sconce(m, CARDS, (XR, y, 0.0), (-1.0, 0.0, 0.0), 1.50)


# ---------------------------------------------------------------------------------------------------- curtains

def curtain(m, side, y_edge, dirn, z_top=2.05, z_bot=0.86, z_tie=1.22, lod=1.0):
    """A heavy velvet curtain gathered at a window's edge (y_edge; dirn 1: the window lies towards +y), tied back
    against the pier with a gilt cord and a tassel."""
    folds = 6
    n = max(12, int(26 * lod))
    nz = max(9, int(15 * lod))
    zs = []
    for k in range(nz + 1):
        t = k / nz
        zs.append(z_top + (z_bot - z_top) * t)
    zs.append(z_tie)
    zs = sorted(set(round(z, 4) for z in zs), reverse=True)

    def shape(z):
        if z >= z_tie:
            t = smooth((z_top - z) / (z_top - z_tie))
            w = 0.56 + (0.16 - 0.56) * t ** 1.3
            c = 0.07 + (-0.09 - 0.07) * t
            amp = 0.05 + (0.03 - 0.05) * t
            s = 0.04 + (0.025 - 0.04) * t
        else:
            t = (z_tie - z) / (z_tie - z_bot)
            w = 0.16 + (0.36 - 0.16) * math.sqrt(t)
            c = -0.09 + (-0.03 + 0.09) * math.sqrt(t)
            amp = 0.03 + (0.06 - 0.03) * t
            s = 0.025 + (0.035 - 0.025) * t
        return w, c, amp, s

    rings = []
    for z in zs:
        w, c, amp, s = shape(z)
        ring = []
        ph = 0.35 * math.sin(z * 3.1 + y_edge)
        for i in range(n + 1):
            u = i / n
            fold = 0.5 - 0.5 * math.cos(2.0 * math.pi * folds * u + ph)
            d = s + 0.014 + amp * fold ** 0.8 * (0.75 + 0.25 * math.sin(7.0 * u + y_edge))
            y = y_edge + dirn * (c + (u - 0.5) * w)
            ring.append(Vector((xin(side, d), y, z)))
        for u in (1.0, 0.0):
            y = y_edge + dirn * (c + (u - 0.5) * w)
            ring.append(Vector((xin(side, s), y, z)))
        rings.append(ring)
    obj = gc.loft_rings("SL_Curtain", rings, m["sl_vel_curtain"], CARDS, closed_u=True, cap_ends=True)
    sp = obj.modifiers.new("Split", "EDGE_SPLIT")
    sp.split_angle = math.radians(75.0)
    # The tie-back: a cord round the gathered curtain, a tassel hanging from its front.
    w, c, amp, s = shape(z_tie)
    pts = []
    for k in range(13):
        a = math.pi * k / 12
        y = y_edge + dirn * (c + 0.5 * (w + 0.03) * math.cos(a))
        d = s + (amp + 0.03) * math.sin(a) + 0.005
        pts.append(Vector((xin(side, d), y, z_tie + 0.01 * math.sin(a))))
    tube("SL_TieCord", m["sl_gilt"], CARDS, pts, 0.009, n=6)
    top = Vector((xin(side, s + amp + 0.035), y_edge + dirn * (c + 0.02), z_tie - 0.01))
    tube("SL_TasselCord", m["sl_gilt"], CARDS, [top, top - Vector((0, 0, 0.07))], 0.004, n=5)
    zt = top.z - 0.07
    lathe("SL_TasselHead", m["sl_gilt"], CARDS, top.x, top.y,
          [(0.0, zt), (0.016, zt - 0.006), (0.025, zt - 0.024), (0.02, zt - 0.044), (0.023, zt - 0.05), (0.023, zt - 0.062),
           (0.0, zt - 0.062)], n=10, angle=70.0)
    lathe("SL_TasselSkirt", m["sl_vel_gold"], CARDS, top.x, top.y,
          [(0.019, zt - 0.06), (0.026, zt - 0.09), (0.034, zt - 0.16), (0.038, zt - 0.215), (0.0, zt - 0.22)],
          n=12, angle=70.0)


def curtains(m):
    for side in (-1, 1):
        for k, (w0, w1) in enumerate(windows()):
            lod = 1.0 if k < 2 else 0.65
            for ye, dirn in ((w0, 1), (w1, -1)):
                # On the right the cabinet stands on the first pier: no curtains either side of it.
                if side > 0 and CAB[2] - 0.05 <= ye <= CAB[3] + 0.05:
                    continue
                curtain(m, side, ye, dirn, lod=lod)


# ---------------------------------------------------------------------------------------------------- anchors

def anchors():
    """The car cabins' anchors, which a carriage has no use for: beyond the front vestibule's far wall, where nothing
    in the carriage can see them."""
    yb = FRONT + 0.10 + VEST_D + 0.50
    ws_rot = Euler((math.radians(6.0), 0.0, 0.0), 'XYZ')
    anchor("WindscreenAnchor", (XMID, yb + 0.10, 1.40), ws_rot)
    anchor("WiperLeftPivot", (XMID - 0.90, yb + 0.16, 0.87), ws_rot)
    anchor("WiperRightPivot", (XMID + 0.10, yb + 0.16, 0.87), ws_rot)
    anchor("TachoPivot", (XMID - 0.11, yb, 0.96), Euler((0.0, 0.0, 0.0), 'XYZ'))
    anchor("SpeedoPivot", (XMID + 0.11, yb, 0.96), Euler((0.0, 0.0, 0.0), 'XYZ'))
    anchor("DashScreenAnchor", (XMID, yb, 0.80), Euler((-math.radians(25.0), 0.0, 0.0), 'XYZ'))
    anchor("ClockAnchor", (XMID - 0.34, yb, 0.78), Euler((0.0, 0.0, 0.0), 'XYZ'))


def check():
    """Nothing within 0.35 m of the eyes; prints the nearest parts."""
    dg = bpy.context.evaluated_depsgraph_get()
    near = []
    for cname in (SHELL, COCKPIT, SEATS, CARDS):
        if cname not in bpy.data.collections:
            continue
        for o in bpy.data.collections[cname].objects:
            if o.type != 'MESH':
                continue
            eo = o.evaluated_get(dg)
            me = eo.to_mesh()
            mw = o.matrix_world
            dmin = min(((mw @ v.co) - EYE).length for v in me.vertices) if len(me.vertices) else 9.0
            eo.to_mesh_clear()
            near.append((dmin, o.name))
    near.sort()
    print("NEAREST TO THE EYES:", ", ".join(f"{n} {d:.3f}" for d, n in near[:6]))
    if near and near[0][0] < 0.35:
        print("WARNING: something is within 0.35 m of the eyes")


def build():
    for c in (SHELL, COCKPIT, SEATS, CARDS, ANCHORS, "06_Studio"):
        gc.clear_collection(c)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    m = materials()
    floor(m)
    for side in (-1, 1):
        side_wall(m, side)
    handrail(m)
    vault(m)
    ends(m)
    bed(m)
    side_table(m)
    cabinet(m)
    lounge(m)
    curtains(m)
    anchors()
    check()


def export():
    here = os.path.dirname(os.path.abspath(__file__))
    saved = (p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH)
    groups = dict(p4.MAT_GROUPS)
    groups.update(SL_GROUPS)
    p4.MAT_GROUPS = groups
    p4.BLEND_SOURCE_PATH = os.environ.get("GT_BLEND", os.path.join(here, "rail_sleeper_interior_source.blend"))
    p4.GLB_EXPORT_PATH = os.environ.get("GT_GLB", os.path.join(here, "rail_sleeper_interior.glb"))
    try:
        p4.build_and_export_glb()
    finally:
        p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH = saved


if __name__ == "__main__":
    build()
    export()
