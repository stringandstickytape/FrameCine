"""Pass 3, modern saloon (saloon_2020s): seats, the rear console that carries the film screen, the rear bench and
the door cards, an alternative to pass3_seats_doors.py on the same shell (pass1_shell.py, unchanged) and after
pass2_saloon_cockpit.py.

- Front seats: cream, diamond-quilted centres, smooth cream backs with a pocket panel, tall cushion headrests on
  a cream neck. No seat belts.
- Rear console: the front console's navy body rises behind the front armrest into a slim tower that holds the film
  screen (gt_common.SCREEN_CENTER, 0.48 x 0.27 m, facing the bench) in a gloss housing with a bright edge; twin
  tapered vents, two knurled knobs, a cubby and a cove light on the face towards the bench.
- Rear bench: three places (the eyes stay at x = -0.44, 0, 0.44), diamond-quilted cushions and backs, three
  cushion headrests. A navy centre armrest with cup holders, down by default (GT_REAR_ARMREST=up stows it into the
  backrest instead).
- Door cards: navy top roll, a cove light line (a bright-metal line too on the front doors, continuing the dash's),
  a navy diamond-quilted insert that tapers towards the front of each door, a bright handle in a dark pocket,
  cream lower card with armrest, pull and switch pod, a navy speaker pod with a bright grille, navy kick strip.

Ends with the sight-line audit of the first cabin (pass3_seats_doors.verify_sight_lines: three rear eyes, nine
points each on the screen inset 6 %) and a stricter one on the screen's full edge."""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree
import gt_common as gc
import pass1_shell as p1
import pass2_saloon_cockpit as p2s
from pass3_seats_doors import verify_sight_lines

COL_S = "03_Seats_Console"
COL_D = "04_DoorCards"
# Up by default: the app's viewer sits in the middle of the bench, where the armrest comes down.
REAR_ARMREST = os.environ.get("GT_REAR_ARMREST", "up").strip().lower()

rbox = p2s.rbox
box_at = p2s.box_at
disc = p2s.disc
ring_tube = p2s.ring_tube
frame = p2s.frame
quilt_sheet = p2s.quilt_sheet


def _lerp_table(table, x):
    """Piecewise-linear lookup in [(x, value), ...] sorted by x."""
    if x <= table[0][0]:
        return table[0][1]
    for (x0, v0), (x1, v1) in zip(table, table[1:]):
        if x <= x1:
            t = (x - x0) / (x1 - x0)
            return v0 + (v1 - v0) * t
    return table[-1][1]


def _superellipse(hw, hh, n=20, e=3.2):
    pts = []
    for i in range(n):
        a = 2.0 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        pts.append((hw * math.copysign(abs(c) ** (2.0 / e), c), hh * math.copysign(abs(s) ** (2.0 / e), s)))
    return pts


def _cushion(name, M, hw, hh, depth, mat, col, n=20):
    """A rounded cushion (headrest): superellipse outline in local X-Z, depth along local Y, rounded front and back."""
    rings = []
    prof = _superellipse(hw, hh, n)
    for dy, k in ((-0.5, 0.78), (-0.44, 0.90), (-0.30, 0.97), (0.0, 1.0), (0.30, 0.97), (0.44, 0.90), (0.5, 0.78)):
        rings.append([M @ Vector((u * k, dy * depth, v * k)) for (u, v) in prof])
    return gc.loft_rings(name, rings, mat, col, closed_u=True, cap_ends=True)


# ---------------------------------------------------------------------------------------------------------------
# Front seats
# ---------------------------------------------------------------------------------------------------------------
FS_X = 0.445
BACK_HW = [(0.30, 0.250), (0.45, 0.258), (0.65, 0.255), (0.85, 0.242), (0.93, 0.234), (0.975, 0.222), (1.005, 0.205),
           (1.025, 0.182), (1.040, 0.150)]
BACK_TH = [(0.30, 0.150), (0.65, 0.128), (0.93, 0.108), (1.005, 0.090), (1.040, 0.055)]
BACK_BOL = [(0.30, 0.050), (0.60, 0.060), (0.85, 0.042), (0.95, 0.020), (1.00, 0.006), (1.040, 0.0)]
BACK_ZS = (0.30, 0.36, 0.44, 0.53, 0.62, 0.71, 0.80, 0.87, 0.93, 0.975, 1.005, 1.025, 1.040)


def _back_y_rear(z):
    return 0.872 - (z - 0.30) * 0.245


def _back_front(cx, u, z):
    """Front surface of a front seat's backrest at u (-1..1 across) and height z."""
    hw = _lerp_table(BACK_HW, z)
    au = abs(u)
    bol = _lerp_table(BACK_BOL, z) * math.exp(-(((au - 0.80) / 0.20) ** 2))
    edge = -0.032 * max(0.0, (au - 0.88) / 0.12) ** 2
    y = _back_y_rear(z) + _lerp_table(BACK_TH, z) + bol + edge
    return Vector((cx + hw * u, y, z))


def _front_seat(side, tag, mats):
    col = COL_S
    cx = side * FS_X

    # Backrest: quilt-ready front, smooth convex back.
    rings = []
    for z in BACK_ZS:
        hw = _lerp_table(BACK_HW, z)
        th = _lerp_table(BACK_TH, z)
        yr = _back_y_rear(z)
        ring = [_back_front(cx, -1.0 + 2.0 * k / 16, z) for k in range(17)]
        ring.append(Vector((cx + hw * 1.005, yr + th * 0.40, z)))
        for k in range(13):
            u = 1.0 - 2.0 * k / 12
            ring.append(Vector((cx + hw * 0.965 * u, yr - 0.036 * (1.0 - u * u), z)))
        ring.append(Vector((cx - hw * 1.005, yr + th * 0.40, z)))
        rings.append(ring)
    gc.loft_rings(f"SAL_FrontSeat_Back_{tag}", rings, mats["mat_hide"], col, closed_u=True, cap_ends=True)

    back_tilt = math.atan(0.245)
    n_back = Vector((0.0, math.cos(back_tilt), math.sin(back_tilt)))

    def surf_back(um, z):
        hw = _lerp_table(BACK_HW, z)
        return _back_front(cx, um / hw, z), n_back
    quilt_sheet(f"SAL_FrontSeat_BackQuilt_{tag}", surf_back, -0.13, 0.13, 0.40, 0.90, 0.078, 0.088, 0.008,
                mats["mat_hide"], col, face_dir=n_back)

    # Pocket panel on the back, and a bright strip across its top.
    z_p = 0.50
    Mp, _ = frame((cx, _back_y_rear(z_p) - 0.034, z_p), tilt=-math.degrees(back_tilt))
    rbox(f"SAL_FrontSeat_Pocket_{tag}", Mp, 0.40, 0.010, 0.25, 0.030, mats["mat_hide"], col, segs=3)

    # Headrest: a tall cushion on a cream neck, leaning with the back.
    zh = 1.185
    yh = _back_y_rear(zh) + 0.058
    Mh = Matrix.Translation((cx, yh, zh)) @ Euler((back_tilt, 0.0, 0.0)).to_matrix().to_4x4()
    _cushion(f"SAL_FrontSeat_Headrest_{tag}", Mh, 0.150, 0.112, 0.105, mats["mat_hide"], col, n=32)
    rbox(f"SAL_FrontSeat_Neck_{tag}", Matrix.Translation((cx, _back_y_rear(1.05) + 0.045, 1.05)) @ Euler((back_tilt, 0.0, 0.0)).to_matrix().to_4x4(),
         0.17, 0.060, 0.07, 0.025, mats["mat_hide"], col)

    # Squab.
    rings = []
    for y, hw, zc, br in ((0.92, 0.232, 0.350, 0.030), (1.00, 0.248, 0.368, 0.050), (1.10, 0.252, 0.384, 0.058),
                          (1.22, 0.252, 0.396, 0.058), (1.32, 0.248, 0.404, 0.050), (1.385, 0.238, 0.392, 0.032),
                          (1.415, 0.222, 0.360, 0.012), (1.425, 0.200, 0.300, 0.0)):
        ring = []
        for k in range(15):
            u = -1.0 + 2.0 * k / 14
            au = abs(u)
            bol = br * math.exp(-(((au - 0.80) / 0.20) ** 2))
            edge = -0.03 * max(0.0, (au - 0.88) / 0.12) ** 2
            ring.append((cx + hw * u, y, zc + bol + edge))
        for k in range(5):
            u = 1.0 - 2.0 * k / 4
            ring.append((cx + hw * 0.96 * u, y, 0.22))
        rings.append(ring)
    gc.loft_rings(f"SAL_FrontSeat_Squab_{tag}", rings, mats["mat_hide"], col, closed_u=True, cap_ends=True)

    def surf_squab(um, y):
        zc = _lerp_table([(0.92, 0.350), (1.00, 0.368), (1.10, 0.384), (1.22, 0.396), (1.32, 0.404), (1.385, 0.392)], y)
        return Vector((cx + um, y, zc)), Vector((0.0, 0.0, 1.0))
    quilt_sheet(f"SAL_FrontSeat_SquabQuilt_{tag}", surf_squab, -0.13, 0.13, 1.03, 1.34, 0.078, 0.088, 0.008,
                mats["mat_hide"], col, face_dir=(0.0, 0.0, 1.0))

    # Base: navy valance and a dark plinth.
    box_at(f"SAL_FrontSeat_Base_{tag}", (cx, 1.17, 0.150), 0.46, 0.48, 0.15, mats["mat_navy"], col, r=0.02)
    box_at(f"SAL_FrontSeat_Rails_{tag}", (cx, 1.15, 0.040), 0.38, 0.62, 0.05, mats["mat_dark_trim"], col)
    # Seat switches on the outer side of the base.
    x_sw = cx + side * 0.232
    box_at(f"SAL_FrontSeat_Switches_{tag}", (x_sw, 1.26, 0.250), 0.16, 0.010, 0.040, mats["mat_alloy"], col, r=0.004, yaw=90.0)


# ---------------------------------------------------------------------------------------------------------------
# Rear console with the film screen
# ---------------------------------------------------------------------------------------------------------------

def _rear_console(mats):
    col = COL_S
    sc = gc.SCREEN_CENTER
    sw, sh = gc.SCREEN_W, gc.SCREEN_H
    y_face = sc.y + 0.012          # the tower's face, behind the screen plane

    # Tower: from the floor to the screen housing, narrowing as it rises.
    rings = []
    for z, hw, depth, r in ((0.05, 0.172, 0.13, 0.020), (0.30, 0.172, 0.13, 0.024), (0.62, 0.168, 0.13, 0.024),
                            (0.70, 0.150, 0.12, 0.026), (0.77, 0.122, 0.10, 0.026), (0.83, 0.110, 0.08, 0.024)):
        yc = y_face + depth * 0.5
        rings.append([(u, yc + v, z) for (u, v) in gc.rounded_rect_profile(hw, depth * 0.5, r, 2)])
    gc.loft_rings("SAL_RearConsole_Tower", rings, mats["mat_navy"], col, closed_u=True, cap_ends=True)

    # Screen housing: gloss, its face just behind the screen plane, bright edge round the screen.
    hx = sw * 0.5 + 0.018
    hz = sh * 0.5 + 0.018
    Ms = Matrix.Translation((sc.x, sc.y + 0.004 + 0.018, sc.z))
    rbox("SAL_Screen_Housing", Ms, hx * 2.0, 0.036, hz * 2.0, 0.014, mats["mat_gloss"], col, segs=3)
    rbox("SAL_Screen_HousingBack", Matrix.Translation((sc.x, sc.y + 0.046, sc.z)), hx * 2.0 - 0.03, 0.012, hz * 2.0 - 0.03, 0.02,
         mats["mat_navy"], col, segs=2)
    tx = sw * 0.5 + 0.0065
    tz = sh * 0.5 + 0.0065
    path = []
    for (u, v) in gc.rounded_rect_profile(tx, tz, 0.008, 2):
        path.append(Vector((sc.x + u, sc.y + 0.0035, sc.z + v)))
    gc.sweep_tube("SAL_Screen_BrightEdge", path, gc.circle_profile(0.0030, 0.0030, 6), mats["mat_chrome"], col,
                  closed_path=True, cap_ends=False, up_hint=Vector((0.0, -1.0, 0.0)))

    # Face towards the bench: two tapered vents, a gloss climate strip with knurled knobs, a cubby, a cove light.
    Mv, _ = frame((0.0, y_face - 0.002, 0.560), tilt=0.0)
    face_n = Vector((0.0, -1.0, 0.0))
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        Mside = Mv @ Matrix.Translation((side * 0.072, 0.0, 0.0)) @ Matrix.Scale(side, 4, Vector((1.0, 0.0, 0.0)))
        path = p2s.rrect_path(Mside, 0.056, 0.032, 0.012, segs=3, skew=0.30)
        if side < 0:
            path = list(reversed(path))
        gc.sweep_tube(f"SAL_RearConsole_Vent_{tag}_Frame", path, gc.circle_profile(0.0050, 0.0050, 6), mats["mat_chrome"], col,
                      closed_path=True, cap_ends=False, up_hint=face_n)
        rbox(f"SAL_RearConsole_Vent_{tag}_Recess", Mv @ Matrix.Translation((side * 0.072, 0.005, -0.002)), 0.108, 0.010, 0.054, 0.010,
             mats["mat_dark_trim"], col)
        for k in range(4):
            rbox(f"SAL_RearConsole_Vent_{tag}_Vane_{k}", Mv @ Matrix.Translation((side * 0.070, -0.001, -0.020 + 0.0135 * k)),
                 0.096, 0.006, 0.0028, 0.0, mats["mat_chrome"], col)
    Mc, _ = frame((0.0, y_face - 0.003, 0.470))
    rbox("SAL_RearConsole_ClimateStrip", Mc, 0.25, 0.008, 0.046, 0.010, mats["mat_gloss"], col)
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        disc(f"SAL_RearConsole_Knob_{tag}", Mc @ Matrix.Translation((side * 0.090, -0.004, 0.0)), 0.016, 0.016,
             mats["mat_chrome"], col, n=20, knurl=0.06)
    for k in range(4):
        rbox(f"SAL_RearConsole_Key_{k}", Mc @ Matrix.Translation((-0.042 + 0.028 * k, -0.005, 0.0)), 0.022, 0.004, 0.016, 0.003,
             mats["mat_alloy"], col, segs=1)
    rbox("SAL_RearConsole_Cubby", Matrix.Translation((0.0, y_face + 0.010, 0.300)), 0.24, 0.030, 0.12, 0.016, mats["mat_dark_trim"], col)
    box_at("SAL_RearConsole_Cove", (0.0, y_face - 0.004, 0.236), 0.22, 0.006, 0.006, mats["mat_cove"], col)


# ---------------------------------------------------------------------------------------------------------------
# Rear bench
# ---------------------------------------------------------------------------------------------------------------
RB_HW = 0.785
RB_SQUAB = [(-0.28, 0.340), (-0.16, 0.368), (0.02, 0.392), (0.20, 0.405), (0.31, 0.392), (0.355, 0.335)]
RB_BACK = [(0.32, -0.205), (0.46, -0.245), (0.62, -0.295), (0.78, -0.345), (0.92, -0.395), (0.99, -0.425)]
SEAT_XS = (-0.44, 0.0, 0.44)


def _rb_relief(x, bol):
    au = abs(x) / RB_HW
    outer = bol * 1.25 * math.exp(-(((au - 0.88) / 0.14) ** 2))
    div = bol * 0.55 * math.exp(-(((abs(x) - 0.222) / 0.060) ** 2))
    edge = -0.025 * max(0.0, (au - 0.92) / 0.08) ** 2
    return outer + div + edge


def _rear_bench(mats):
    col = COL_S
    centre_quilt = REAR_ARMREST != "down"
    # Squab.
    rings = []
    for y, zc in RB_SQUAB:
        bol = 0.036 if y < 0.33 else 0.012
        hw = RB_HW - (0.02 if y > 0.33 else 0.0)
        ring = [(hw * u, y, zc + _rb_relief(hw * u, bol)) for u in [-1.0 + 2.0 * k / 30 for k in range(31)]]
        ring += [(hw * 0.96, y, 0.17), (hw * 0.5, y, 0.14), (0.0, y, 0.14), (-hw * 0.5, y, 0.14), (-hw * 0.96, y, 0.17)]
        rings.append(ring)
    gc.loft_rings("SAL_RearBench_Squab", rings, mats["mat_hide"], col, closed_u=True, cap_ends=True)

    def surf_sq(x, y):
        return Vector((x, y, _lerp_table(RB_SQUAB, y) + _rb_relief(x, 0.036))), Vector((0.0, 0.0, 1.0))
    for i, x0 in enumerate(SEAT_XS):
        if x0 == 0.0 and not centre_quilt:
            continue
        hw = 0.135 if x0 == 0.0 else 0.150
        quilt_sheet(f"SAL_RearBench_SquabQuilt_{i}", surf_sq, x0 - hw, x0 + hw, -0.15, 0.27, 0.070, 0.060, 0.007,
                    mats["mat_hide"], col, face_dir=(0.0, 0.0, 1.0))

    # Backrest.
    rings = []
    for z, yf in RB_BACK:
        bol = 0.05 if z < 0.95 else 0.02
        hw = RB_HW - 0.01
        ring = [(hw * u, yf + _rb_relief(hw * u, bol), z) for u in [-1.0 + 2.0 * k / 30 for k in range(31)]]
        ring += [(hw * 0.96, yf - 0.14, z), (0.0, yf - 0.14, z), (-hw * 0.96, yf - 0.14, z)]
        rings.append(ring)
    gc.loft_rings("SAL_RearBench_Back", rings, mats["mat_hide"], col, closed_u=True, cap_ends=True)

    slope = (RB_BACK[-1][1] - RB_BACK[0][1]) / (RB_BACK[-1][0] - RB_BACK[0][0])
    n_b = Vector((0.0, 1.0, -slope)).normalized()

    def surf_bk(x, z):
        return Vector((x, _lerp_table(RB_BACK, z) + _rb_relief(x, 0.05), z)), n_b
    for i, x0 in enumerate(SEAT_XS):
        if x0 == 0.0 and not centre_quilt:
            continue
        hw = 0.135 if x0 == 0.0 else 0.150
        quilt_sheet(f"SAL_RearBench_BackQuilt_{i}", surf_bk, x0 - hw, x0 + hw, 0.42, 0.86, 0.070, 0.070, 0.007,
                    mats["mat_hide"], col, face_dir=n_b, nu=12, nv=18)

    # Three cushion headrests.
    for i, x0 in enumerate(SEAT_XS):
        z = 1.085
        y = _lerp_table(RB_BACK, 0.99) - 0.030
        M = Matrix.Translation((x0, y, z)) @ Euler((math.atan(-slope), 0.0, 0.0)).to_matrix().to_4x4()
        _cushion(f"SAL_RearHeadrest_{i}", M, 0.125, 0.085, 0.085, mats["mat_hide"], col, n=16)
        rbox(f"SAL_RearHeadrest_Neck_{i}", Matrix.Translation((x0, y - 0.010, 1.0)), 0.12, 0.05, 0.05, 0.02, mats["mat_hide"], col)

    # Centre armrest.
    if REAR_ARMREST == "down":
        rings = []
        for y, h in ((-0.215, 0.18), (-0.18, 0.205), (0.0, 0.215), (0.22, 0.212), (0.285, 0.195), (0.305, 0.160)):
            rings.append([(u, y, 0.40 + v) for (u, v) in (
                (-0.120, -0.02), (-0.125, h * 0.70), (-0.110, h), (0.0, h + 0.006), (0.110, h), (0.125, h * 0.70), (0.120, -0.02))])
        gc.loft_rings("SAL_RearArmrest", rings, mats["mat_navy"], col, closed_u=True, cap_ends=True)
        # Cup holders under a bright frame near its front end.
        zt = 0.40 + 0.214
        box_at("SAL_RearArmrest_CupDeck", (0.0, 0.185, zt + 0.002), 0.200, 0.135, 0.006, mats["mat_gloss"], col)
        path = [Vector((x, y, zt + 0.006)) for (x, y) in (
            (-0.094, 0.118), (0.094, 0.118), (0.100, 0.124), (0.100, 0.246), (0.094, 0.252), (-0.094, 0.252), (-0.100, 0.246), (-0.100, 0.124))]
        gc.sweep_tube("SAL_RearArmrest_CupRim", path, gc.circle_profile(0.0038, 0.0038, 6), mats["mat_chrome"], col,
                      closed_path=True, cap_ends=False)
        for side, tag in [(-1.0, "L"), (1.0, "R")]:
            p2s.flat_disc(f"SAL_RearArmrest_Cup_{tag}", (side * 0.046, 0.185, zt + 0.0062), 0.036, mats["mat_dark_trim"], col)
        box_at("SAL_RearArmrest_Pull", (0.0, 0.302, 0.55), 0.06, 0.006, 0.012, mats["mat_chrome"], col, r=0.004)
    else:
        rings = []
        for z, yf in RB_BACK[1:5]:
            rings.append([(u, yf + 0.012 + v, z) for (u, v) in gc.rounded_rect_profile(0.125, 0.03, 0.02, 2)])
        gc.loft_rings("SAL_RearArmrest_Stowed", rings, mats["mat_navy"], col, closed_u=True, cap_ends=True)


# ---------------------------------------------------------------------------------------------------------------
# Door cards
# ---------------------------------------------------------------------------------------------------------------
DOORS = (("F", 0.735, 1.965), ("R", -0.640, 0.640))


def _door_x(side, y, inset):
    return side * (p1.body_half_w(y) - inset)


def _quilt_low(t, z_top):
    """Lower edge of the quilted insert at door fraction t (0 front .. 1 rear): pinched at the front, deep at the rear."""
    s = max(0.0, min(1.0, (t - 0.04) / 0.55))
    s = s * s * (3.0 - 2.0 * s)
    return z_top - (0.045 + 0.175 * s)


def _door_cards(mats):
    col = COL_D
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        # Navy top roll along both doors.
        rings = []
        for y in (-0.66, -0.30, 0.15, 0.56, 1.02, 1.48, 1.88, 2.02):
            bz = p1.belt_z(y)
            pts = [
                (_door_x(side, y, 0.045), y, bz + 0.002),
                (_door_x(side, y, 0.092), y, bz + 0.006),
                (_door_x(side, y, 0.114), y, bz - 0.022),
                (_door_x(side, y, 0.114), y, bz - 0.100),
                (_door_x(side, y, 0.106), y, bz - 0.114),
                (_door_x(side, y, 0.045), y, bz - 0.114),
            ]
            if side < 0:
                pts = list(reversed(pts))
            rings.append(pts)
        gc.loft_rings(f"SAL_Door_TopRoll_{tag}", rings, mats["mat_navy"], col, closed_u=True, cap_ends=True)

        for dtag, y0, y1 in DOORS:
            L = y1 - y0

            def y_of(t, _y0=y0, _y1=y1):
                return _y1 - (_y1 - _y0) * t       # t = 0 at the door's front end

            def z_top(y):
                return p1.belt_z(y) - 0.100

            # Cove line (and the bright line on the front doors) under the top roll.
            pts_c, pts_b = [], []
            for k in range(13):
                t = 0.01 + 0.98 * k / 12
                y = y_of(t)
                pts_c.append(Vector((_door_x(side, y, 0.1165), y, z_top(y) + 0.004)))
                pts_b.append(Vector((_door_x(side, y, 0.1175), y, z_top(y) - 0.006)))
            gc.sweep_tube(f"SAL_Door_Cove_{dtag}_{tag}", pts_c, [(0.0022, 0.0016), (-0.0022, 0.0016), (-0.0022, -0.0016), (0.0022, -0.0016)],
                          mats["mat_cove"], col, up_hint=Vector((side, 0.0, 0.0)))
            if dtag == "F":
                # Continues the dash's bright line: from its end at the dash into the door.
                y_d = p2s.band_y(side * 0.872, p2s.BAND_LO)
                pts_b = [Vector((side * 0.874, y_d, p2s.BAND_LO - 0.003)),
                         Vector((_door_x(side, 1.90, 0.1175), 1.90, (p2s.BAND_LO + z_top(1.90)) * 0.5))] + pts_b[1:]
                gc.sweep_tube(f"SAL_Door_BrightLine_{dtag}_{tag}", pts_b, gc.rounded_rect_profile(0.0035, 0.0035, 0.0015, 1),
                              mats["mat_chrome"], col)

            # Quilted navy insert.
            def surf_d(y, z, _s=side):
                return Vector((_door_x(_s, y, 0.112), y, z)), Vector((-_s, 0.0, 0.0))

            def v_hi(y):
                return z_top(y) - 0.012

            def v_lo(y, _y1=y1, _L=L):
                return _quilt_low((_y1 - y) / _L, z_top(y)) + 0.012
            rear = dtag == "R"
            quilt_sheet(f"SAL_Door_Quilt_{dtag}_{tag}", surf_d, y0 + 0.02, y1 - 0.04, v_lo, v_hi, 0.080, 0.052, 0.006,
                        mats["mat_navy"], col, face_dir=(-side, 0.0, 0.0))

            # Cream lower card, its top edge following the insert's lower edge.
            rings = []
            n_st = 14
            for k in range(n_st + 1):
                t = k / n_st
                y = y_of(t) if 0 < k < n_st else (y1 - 0.004 if k == 0 else y0 + 0.004)
                zq = _quilt_low(t, z_top(y))
                z_arm = 0.635 if rear else 0.615
                pts = [
                    (_door_x(side, y, 0.080), y, zq + 0.004),
                    (_door_x(side, y, 0.114), y, zq + 0.004),
                    (_door_x(side, y, 0.126), y, zq - 0.012),
                    (_door_x(side, y, 0.128), y, min(zq - 0.03, z_arm + 0.06)),
                    (_door_x(side, y, 0.122), y, 0.46),
                    (_door_x(side, y, 0.118), y, 0.30),
                    (_door_x(side, y, 0.110), y, 0.205),
                    (_door_x(side, y, 0.080), y, 0.205),
                ]
                if side < 0:
                    pts = list(reversed(pts))
                rings.append(pts)
            gc.loft_rings(f"SAL_Door_Card_{dtag}_{tag}", rings, mats["mat_hide"], col, closed_u=True, cap_ends=True)

            # Navy kick strip at the foot.
            rings = []
            for y in (y0 + 0.004, (y0 + y1) * 0.5, y1 - 0.004):
                pts = [(_door_x(side, y, 0.080), y, 0.212), (_door_x(side, y, 0.112), y, 0.212),
                       (_door_x(side, y, 0.106), y, 0.150), (_door_x(side, y, 0.080), y, 0.150)]
                if side < 0:
                    pts = list(reversed(pts))
                rings.append(pts)
            gc.loft_rings(f"SAL_Door_Kick_{dtag}_{tag}", rings, mats["mat_navy"], col, closed_u=True, cap_ends=True)

            # Armrest with a pull recess.
            z_arm = 0.635 if rear else 0.615
            pts = []
            for k in range(9):
                t = 0.30 + 0.66 * k / 8
                y = y_of(t)
                pts.append(Vector((_door_x(side, y, 0.152), y, z_arm + 0.010 * math.sin(math.pi * t))))
            gc.sweep_tube(f"SAL_Door_Armrest_{dtag}_{tag}", pts, gc.rounded_rect_profile(0.030, 0.022, 0.012, 2), mats["mat_hide"], col)
            y_pull = y_of(0.45)
            box_at(f"SAL_Door_Pull_{dtag}_{tag}", (_door_x(side, y_pull, 0.150), y_pull, z_arm + 0.045), 0.15, 0.012, 0.022,
                   mats["mat_dark_trim"], col, r=0.008, yaw=90.0)

            # Bright handle in a dark pocket, in the insert near the front.
            y_h = y_of(0.24)
            z_h = z_top(y_h) - 0.060
            box_at(f"SAL_Door_HandlePocket_{dtag}_{tag}", (_door_x(side, y_h, 0.118), y_h, z_h), 0.150, 0.016, 0.040,
                   mats["mat_dark_trim"], col, r=0.014, yaw=90.0, segs=3)
            pts = [Vector((_door_x(side, y_h + dy, 0.128), y_h + dy, z_h + dz)) for (dy, dz) in
                   ((0.075, -0.004), (0.040, 0.010), (-0.020, 0.012), (-0.068, 0.002))]
            gc.sweep_tube(f"SAL_Door_Handle_{dtag}_{tag}", pts, gc.rounded_rect_profile(0.006, 0.0045, 0.002, 1), mats["mat_chrome"], col)

            # Switch pod on the cream ahead of the armrest.
            y_s = y_of(0.18)
            box_at(f"SAL_Door_SwitchPod_{dtag}_{tag}", (_door_x(side, y_s, 0.140), y_s, z_arm + 0.030), 0.110, 0.030, 0.012,
                   mats["mat_gloss"], col, r=0.005, yaw=90.0)
            for k in range(2 if rear else 4):
                box_at(f"SAL_Door_Switch_{dtag}_{tag}_{k}", (_door_x(side, y_s, 0.140), y_s - 0.036 + 0.024 * k, z_arm + 0.039),
                       0.018, 0.016, 0.008, mats["mat_chrome"], col, r=0.003)

            # Speaker pod: navy oval, bright ring, metal grille.
            y_sp = y_of(0.13 if rear else 0.16)
            z_sp = 0.330
            r_sp = 0.070
            Msp = Matrix.Translation((_door_x(side, y_sp, 0.120), y_sp, z_sp)) @ Euler((0.0, 0.0, math.radians(-90.0 * side))).to_matrix().to_4x4()
            disc(f"SAL_Door_SpeakerPod_{dtag}_{tag}", Msp @ Matrix.Translation((0.0, 0.006, 0.0)), r_sp * 1.55, 0.010,
                 mats["mat_navy"], col, n=24, rz=r_sp * 1.25)
            disc(f"SAL_Door_SpeakerGrille_{dtag}_{tag}", Msp @ Matrix.Translation((0.0, -0.002, 0.0)), r_sp, 0.004,
                 mats["mat_alloy"], col, n=24)
            ring_tube(f"SAL_Door_SpeakerRing_{dtag}_{tag}", Msp @ Matrix.Translation((0.0, -0.004, 0.0)), r_sp + 0.004, r_sp + 0.004, 0.0030,
                      mats["mat_chrome"], col, n=24, m=4)

        # B-pillar lower trim and a plain sill plate.
        box_at(f"SAL_BPillar_Lower_{tag}", (_door_x(side, 0.69, 0.110), 0.69, 0.54), 0.05, 0.090, 0.80, mats["mat_navy"], col, r=0.012)
        box_at(f"SAL_Sill_Plate_{tag}", (side * 0.84, 0.60, 0.145), 0.048, 2.25, 0.008, mats["mat_alloy"], col)


# ---------------------------------------------------------------------------------------------------------------
# Audit
# ---------------------------------------------------------------------------------------------------------------

def audit_full_edge(margin=0.0):
    """Like verify_sight_lines, but to the screen's full edge (no 6 % inset) grown by `margin`: 3 eyes x 16 points."""
    dg = bpy.context.evaluated_depsgraph_get()
    trees = []
    for cname in ("01_Shell_Greenhouse", "02_Cockpit_Dash", "03_Seats_Console", "04_DoorCards"):
        for o in bpy.data.collections[cname].objects:
            if o.type != 'MESH':
                continue
            eo = o.evaluated_get(dg)
            me = eo.to_mesh()
            bm = bmesh.new()
            bm.from_mesh(me)
            bm.transform(o.matrix_world)
            trees.append((o.name, BVHTree.FromBMesh(bm)))
            bm.free()
            eo.to_mesh_clear()
    sc = gc.SCREEN_CENTER
    hw = gc.SCREEN_W * 0.5 + margin
    hh = gc.SCREEN_H * 0.5 + margin
    pts = []
    for k in range(16):
        a = 2.0 * math.pi * k / 16
        c, s = math.cos(a), math.sin(a)
        f = 1.0 / max(abs(c), abs(s))
        pts.append(Vector((sc.x + hw * c * f, sc.y - 0.001, sc.z + hh * s * f)))
    hits = []
    blocked = set()
    for e_i, eye in enumerate(gc.SEAT_EYES):
        for p_i, p in enumerate(pts):
            d = p - eye
            dist = d.length
            for name, bvh in trees:
                loc, _, _, hd = bvh.ray_cast(eye, d / dist, dist - 0.004)
                if loc is not None and hd > 0.05:
                    hits.append((e_i, p_i, name, round(hd, 3)))
                    blocked.add((e_i, p_i))
    print(f"FULL-EDGE AUDIT (screen edge grown {margin * 100:.1f} cm): {48 - len(blocked)}/48 rays clear; hits {hits[:6]}")
    return len(hits) == 0


def build_seats_and_doors():
    gc.clear_collection(COL_S)
    gc.clear_collection(COL_D)
    mats = p2s.saloon_materials()
    _front_seat(-1.0, "L", mats)
    _front_seat(1.0, "R", mats)
    _rear_console(mats)
    _rear_bench(mats)
    _door_cards(mats)
    print(f"Pass 3 (saloon_2020s) built: seats/console={len(bpy.data.collections[COL_S].objects)}, "
          f"door cards={len(bpy.data.collections[COL_D].objects)}, rear armrest {REAR_ARMREST}")
    ok = verify_sight_lines()
    audit_full_edge(0.0)
    audit_full_edge(0.02)
    return ok


if __name__ == "__main__":
    build_seats_and_doors()
