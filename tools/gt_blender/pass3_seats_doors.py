"""Pass 3: Sculpted plush 2004 British Grand Tourer seats, bespoke burr-walnut rear cinema console,
and sweeping two-tone Crewe door cards:
- Contoured cobra front bucket seats (strictly empty, subdiv-smoothed bolsters, walnut seatback shells,
  brushed-alloy seatbelt shoulder guides, strictly verified 100% clear of all 3 rear seat sight lines!)
- Plush 3-across contoured rear saloon bench (dead-centre throne at X=0, fluted leather pleats,
  3 ergonomic headrests on twin chrome posts)
- Bespoke burr-walnut & stitched-hide rear cinema console cradling the primary 16:9 screen cleanly
  with twin chrome rear bullseye climate vents, organ-stop pulls & subtle footwell ambient cove
- Sculpted sweeping two-tone door cards (Beluga top roll, glossy burr-walnut waistrail, curved
  boomerang leather armrest/grab handle, recessed chrome door pull latches, speaker grilles & sills)."""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree
import gt_common as gc
import pass1_shell as p1
import pass2_cockpit as p2


def _build_cobra_front_seat(side: float, tag: str, mats: dict, col: str):
    """Lush, substantial, properly reclined (17 deg aft!) 2004 Crewe cobra GT bucket seat
    shifted 20 cm aft for natural legroom to steering wheel & pedals, dead-flush with B-pillar (Y=0.68)!"""
    cx = side * 0.445
    dy = -0.20  # 20 cm aft -> natural driving ergonomics & flush B-pillar alignment!

    # 1. Substantial dark satin under-seat plinth & electric adjuster rails grounding seat on carpet
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, 1.27 + dy, 0.125))
    plinth = bpy.context.active_object
    plinth.name = f"GT_FrontSeat_Plinth_{tag}"
    plinth.scale = (0.39, 0.46, 0.16)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(plinth, bevel_width=0.018, segments=2)
    gc.assign_mat(plinth, mats["mat_dark_trim"])
    gc.link_obj(plinth, col)

    # 2. Sumptuous plush seat squab (Y = 0.84 .. 1.375, natural knee clearance under steering wheel!)
    squab_slices = [
        (1.04 + dy, 0.220, 0.20, 0.320, 0.048, 0.004),
        (1.13 + dy, 0.238, 0.19, 0.335, 0.072, 0.009),
        (1.27 + dy, 0.242, 0.19, 0.352, 0.078, 0.011),
        (1.41 + dy, 0.238, 0.20, 0.372, 0.068, 0.010),
        (1.52 + dy, 0.222, 0.23, 0.382, 0.040, 0.005),
        (1.575 + dy, 0.188, 0.28, 0.348, 0.014, 0.000),
    ]
    rings_sq = []
    for y, hw, zb, zc, br, pd in squab_slices:
        ring = []
        for k in range(13):
            u = -1.0 + 2.0 * (k / 12.0)
            au = abs(u)
            x = cx + hw * u
            bol = br * math.exp(-(((au - 0.78) / 0.22) ** 2))
            pleat = pd * math.cos(u * math.pi * 4.0) if au < 0.56 else 0.0
            edge_drop = -0.028 * max(0.0, (au - 0.88) / 0.12) ** 2
            ring.append((x, y, zc + bol + pleat + edge_drop))
        ring.append((cx + hw * 0.96, y, zb + 0.028))
        ring.append((cx + hw * 0.72, y, zb))
        ring.append((cx, y, zb - 0.005))
        ring.append((cx - hw * 0.72, y, zb))
        ring.append((cx - hw * 0.96, y, zb + 0.028))
        rings_sq.append(ring)
    sq_obj = gc.loft_rings(f"GT_FrontSeat_Squab_{tag}", rings_sq, mats["mat_hide"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(sq_obj, subdiv=1)

    # 3. Properly RECLINED (~17 deg backward!) Lush Thick GT Cobra Backrest (Y_back = 0.875 lumbar -> 0.65 shoulder!)
    back_slices = [
        (0.28, 1.075 + dy, 0.228, 0.220, 0.170, 0.055, 0.005),
        (0.42, 1.045 + dy, 0.238, 0.228, 0.178, 0.078, 0.010),
        (0.58, 0.995 + dy, 0.236, 0.226, 0.172, 0.084, 0.011),
        (0.74, 0.945 + dy, 0.228, 0.218, 0.160, 0.072, 0.010),
        (0.89, 0.900 + dy, 0.210, 0.200, 0.146, 0.054, 0.007),
        (0.98, 0.875 + dy, 0.172, 0.166, 0.132, 0.030, 0.003),
        (1.045, 0.862 + dy, 0.122, 0.120, 0.118, 0.012, 0.000),
        (1.125, 0.855 + dy, 0.132, 0.130, 0.125, 0.018, 0.000),
        (1.202, 0.848 + dy, 0.120, 0.118, 0.112, 0.010, 0.000),
        (1.238, 0.854 + dy, 0.076, 0.074, 0.064, 0.000, 0.000),
    ]
    rings_bk = []
    for z, yb, hwo, hwi, th, bf, pd in back_slices:
        def x_at(u):
            if side > 0:
                return cx + (hwo * u if u >= 0 else hwi * u)
            else:
                return cx + (hwi * u if u >= 0 else hwo * u)

        ring = []
        for k in range(13):
            u = -1.0 + 2.0 * (k / 12.0)
            au = abs(u)
            x = x_at(u)
            bol = bf * math.exp(-(((au - 0.78) / 0.23) ** 2))
            pleat = pd * math.cos(u * math.pi * 4.0) if au < 0.56 else 0.0
            edge_back = -0.028 * max(0.0, (au - 0.84) / 0.16) ** 2
            y_f = yb + th + bol + pleat + edge_back
            ring.append((x, y_f, z))
        for k in range(9):
            u = 1.0 - 2.0 * (k / 8.0)
            x = x_at(u * 0.94)
            y_r = yb - 0.018 * (1.0 - u * u)
            ring.append((x, y_r, z))
        rings_bk.append(ring)
    bk_obj = gc.loft_rings(f"GT_FrontSeat_Back_{tag}", rings_bk, mats["mat_hide"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(bk_obj, subdiv=1)

    # 4. Gracefully Arched Glossy Burr-Walnut Seatback Inlay Shell
    rings_wb = []
    for z, yb, hw, depth_off in [
        (0.45, 1.035 + dy, 0.138, 0.005),
        (0.56, 1.001 + dy, 0.152, 0.007),
        (0.70, 0.957 + dy, 0.150, 0.007),
        (0.82, 0.920 + dy, 0.132, 0.006),
        (0.90, 0.896 + dy, 0.098, 0.004),
        (0.935, 0.886 + dy, 0.054, 0.000),
    ]:
        ring = []
        for k in range(9):
            u = -1.0 + 2.0 * (k / 8.0)
            ring.append((cx + hw * u, yb - 0.017 * (1.0 - u * u) - depth_off, z))
        for k in range(9):
            u = 1.0 - 2.0 * (k / 8.0)
            ring.append((cx + hw * u, yb + 0.018, z))
        rings_wb.append(ring)
    wb_obj = gc.loft_rings(f"GT_FrontSeat_WalnutBack_{tag}", rings_wb, mats["mat_walnut"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(wb_obj, subdiv=1)

    # Sleek stitched-hide rear map pocket band
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, 1.015 + dy, 0.495), rotation=Euler((math.radians(17.0), 0.0, 0.0), 'XYZ'))
    pkt = bpy.context.active_object
    pkt.name = f"GT_FrontSeat_MapPocket_{tag}"
    pkt.scale = (0.292, 0.024, 0.138)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(pkt, bevel_width=0.009, segments=2)
    gc.assign_mat(pkt, mats["mat_hide"])
    gc.link_obj(pkt, col)

    # 5. Signature Brushed-Alloy Shoulder Seatbelt Guide Escutcheon + Clean Vertical B-Pillar Strap!
    guide_pos = Vector((cx + side * 0.148, 0.935 + dy, 0.962))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=guide_pos, rotation=Euler((math.radians(17.0), side * math.radians(14.0), 0.0), 'XYZ'))
    sg = bpy.context.active_object
    sg.name = f"GT_FrontSeat_BeltGuide_{tag}"
    sg.scale = (0.028, 0.064, 0.100)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(sg, bevel_width=0.008, segments=3)
    gc.assign_mat(sg, mats["mat_alloy"])
    gc.link_obj(sg, col)

    # Seatbelt drops cleanly & tightly down the aligned B-pillar (Y=0.68)!
    belt_pts = [
        guide_pos + Vector((side * 0.014, -0.012, 0.016)),
        Vector((side * 0.74, 0.70, 0.72)),
        Vector((side * 0.815, 0.67, 0.28)),
    ]
    gc.sweep_tube(f"GT_FrontSeat_BeltStrap_{tag}", belt_pts, gc.rounded_rect_profile(0.021, 0.004, 0.002, 1), mats["mat_dark_trim"], col)


def _build_rear_cinema_console(mats: dict, col: str):
    """Authentic compact burr-walnut rear climate console between the front seats (NO podium!),
    with the floating 16:9 cinema screen anchored cleanly at its top shoulders to BOTH front seatbacks
    via bespoke twin brushed-alloy bridge brackets!"""
    sc = gc.SCREEN_CENTER
    sw, sh = gc.SCREEN_W, gc.SCREEN_H

    # 1. Compact Stitched-Hide & Burr-Walnut Rear Climate Console ending cleanly between front seats (Y = 0.76..1.06)!
    rings_rc = []
    for y_c, hw_b, hw_t, z_t in [
        (1.06, 0.174, 0.162, 0.665),
        (0.95, 0.176, 0.164, 0.668),
        (0.84, 0.170, 0.158, 0.660),
        (0.76, 0.156, 0.144, 0.632),
    ]:
        rings_rc.append([
            (-hw_b, y_c, 0.11),
            (-hw_b * 1.03, y_c, 0.42),
            (-hw_t, y_c, z_t),
            (0.0, y_c, z_t + 0.010),
            (hw_t, y_c, z_t),
            (hw_b * 1.03, y_c, 0.42),
            (hw_b, y_c, 0.11),
        ])
    rc_obj = gc.loft_rings("GT_RearConsole_HideBody", rings_rc, mats["mat_hide"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(rc_obj, subdiv=1)

    # Glossy burr-walnut rear vent & climate fascia facing rear bench
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.765, 0.495), rotation=Euler((math.radians(-10.0), 0.0, 0.0), 'XYZ'))
    rw = bpy.context.active_object
    rw.name = "GT_RearConsole_WalnutFascia"
    rw.scale = (0.268, 0.036, 0.232)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(rw, bevel_width=0.010, segments=3)
    gc.assign_mat(rw, mats["mat_walnut"])
    gc.link_obj(rw, col)

    rear_n = Vector((0.0, -math.cos(math.radians(10.0)), math.sin(math.radians(10.0)))).normalized()
    p2._build_bullseye_vent("GT_RearVent_L", Vector((-0.070, 0.750, 0.548)), rear_n, 0.033, mats, col)
    p2._build_bullseye_vent("GT_RearVent_R", Vector((0.070, 0.750, 0.548)), rear_n, 0.033, mats, col)
    p2._build_organ_stop("GT_RearOrganStop_L", Vector((-0.024, 0.755, 0.498)), rear_n, mats, col)
    p2._build_organ_stop("GT_RearOrganStop_R", Vector((0.024, 0.755, 0.498)), rear_n, mats, col)

    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=18, radius=0.014, depth=0.014,
            location=(side * 0.068, 0.764, 0.430),
            rotation=rear_n.to_track_quat('Z', 'Y').to_euler(),
        )
        rk = bpy.context.active_object
        rk.name = f"GT_RearClimateKnob_{tag}"
        gc.assign_mat(rk, mats["mat_chrome"])
        gc.set_smooth(rk)
        gc.link_obj(rk, col)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.778, 0.338))
    rcove = bpy.context.active_object
    rcove.name = "GT_RearConsole_FootwellCove"
    rcove.scale = (0.22, 0.012, 0.008)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(rcove, mats["mat_cove"])
    gc.link_obj(rcove, col)

    # 2. Sleek Floating Display Chassis + Twin Brushed-Alloy Seatback-Shoulder Bridge Brackets (NO console podium!)
    # Anchors the top rear corners of the display seamlessly into BOTH front cobra seatbacks (Y = 0.63 -> 0.70)!
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sc.x, sc.y + 0.015, sc.z))
    chassis = bpy.context.active_object
    chassis.name = "GT_CinemaScreen_Chassis"
    chassis.scale = (sw + 0.020, 0.020, sh + 0.020)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(chassis, bevel_width=0.005, segments=3)
    gc.assign_mat(chassis, mats["mat_dark_trim"])
    gc.link_obj(chassis, col)

    p_hw = sw * 0.5 + 0.009
    p_hh = sh * 0.5 + 0.009
    trim_pts = [
        Vector((-p_hw, sc.y + 0.006, sc.z - p_hh)),
        Vector((p_hw, sc.y + 0.006, sc.z - p_hh)),
        Vector((p_hw, sc.y + 0.006, sc.z + p_hh)),
        Vector((-p_hw, sc.y + 0.006, sc.z + p_hh)),
    ]
    gc.sweep_tube("GT_CinemaScreen_ChromeTrim", trim_pts, gc.circle_profile(0.0028, 0.0028, 8),
                  mats["mat_chrome"], col, closed_path=True, cap_ends=False)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sc.x, sc.y + 0.026, sc.z))
    shroud = bpy.context.active_object
    shroud.name = "GT_CinemaScreen_WalnutBack"
    shroud.scale = (sw * 0.74, 0.009, sh * 0.68)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(shroud, bevel_width=0.004, segments=2)
    gc.assign_mat(shroud, mats["mat_walnut"])
    gc.link_obj(shroud, col)

    # Twin sculpted brushed-alloy mounting bridge arms hooking cleanly from top of display chassis into BOTH front seatback shoulders!
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        br_pts = [
            Vector((side * (sw * 0.34), sc.y + 0.022, sc.z + sh * 0.32)),
            Vector((side * (sw * 0.52), sc.y + 0.036, sc.z + sh * 0.32)),
            Vector((side * 0.345,       sc.y + 0.090, sc.z + sh * 0.24)),
        ]
        gc.sweep_tube(f"GT_CinemaScreen_SeatBracket_{tag}", br_pts,
                      gc.rounded_rect_profile(0.013, 0.018, 0.006, 2), mats["mat_alloy"], col)
        # Flush dark satin escutcheon pad where bracket meets inner seatback shoulder
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=16, radius=0.024, depth=0.014,
            location=(side * 0.340, sc.y + 0.088, sc.z + sh * 0.24),
            rotation=Euler((math.radians(90.0), 0.0, side * math.radians(14.0)), 'XYZ'),
        )
        pad = bpy.context.active_object
        pad.name = f"GT_CinemaScreen_SeatBoss_{tag}"
        gc.assign_mat(pad, mats["mat_dark_trim"])
        gc.set_smooth(pad)
        gc.link_obj(pad, col)


def _build_rear_bench(mats: dict, col: str):
    """Plush contoured 3-across rear Crewe saloon bench (dead-centre throne at X=0, zero aisle!)."""
    # 1. Contoured 3-across Rear Squab Cushion (X = -0.80..+0.80, Y = -0.26..+0.34, Z = 0.14..0.42)
    squab_y = [
        (-0.28, 0.80, 0.14, 0.340, 0.025),
        (-0.14, 0.81, 0.14, 0.365, 0.038),
        (0.04,  0.81, 0.14, 0.388, 0.044),
        (0.20,  0.79, 0.15, 0.405, 0.038),
        (0.31,  0.76, 0.18, 0.388, 0.020),
        (0.355, 0.72, 0.24, 0.330, 0.005),
    ]
    rings_rsq = []
    for y, hw, zb, zc, bol in squab_y:
        ring = []
        # 25-point top profile sculpting 3 comfortable seated cradles (at X=-0.44, 0.0, +0.44) + outer bolsters!
        for k in range(25):
            u = -1.0 + 2.0 * (k / 24.0)
            x = hw * u
            au = abs(u)
            # Outer sculpted thigh bolster at |x| ~ 0.68..0.78
            outer_b = bol * 1.25 * math.exp(-(((au - 0.86) / 0.16) ** 2))
            # Gentle divider ridges between centre throne and outer seats at |x| ~ 0.22
            div_b = bol * 0.42 * math.exp(-(((abs(x) - 0.225) / 0.075) ** 2))
            # Fine vertical leather pleating inside each seat pan
            pleat = 0.005 * math.cos(x * 36.0) if au < 0.78 else 0.0
            edge_drop = -0.025 * max(0.0, (au - 0.90) / 0.10) ** 2
            ring.append((x, y, zc + outer_b + div_b + pleat + edge_drop))
        # Bottom return closing the seat base solidly onto carpet
        ring.append((hw * 0.96, y, zb + 0.03))
        ring.append((hw * 0.65, y, zb))
        ring.append((0.0, y, zb))
        ring.append((-hw * 0.65, y, zb))
        ring.append((-hw * 0.96, y, zb + 0.03))
        rings_rsq.append(ring)
    rsq = gc.loft_rings("GT_RearBench_Squab", rings_rsq, mats["mat_hide"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(rsq, subdiv=1)

    # 2. Reclined Contoured 3-Across Rear Backrest (Y = -0.22 at lumbar reclining smoothly back to Y = -0.42 at shoulder!)
    back_z = [
        (0.32, -0.21, 0.80, 0.16, 0.035),
        (0.46, -0.25, 0.81, 0.16, 0.052),
        (0.62, -0.30, 0.81, 0.15, 0.056),
        (0.78, -0.35, 0.80, 0.14, 0.048),
        (0.92, -0.40, 0.78, 0.12, 0.030),
        (0.99, -0.43, 0.74, 0.08, 0.010),
    ]
    rings_rbk = []
    for z, yf, hw, th, bol in back_z:
        ring = []
        for k in range(25):
            u = -1.0 + 2.0 * (k / 24.0)
            x = hw * u
            au = abs(u)
            outer_b = bol * 1.45 * math.exp(-(((au - 0.87) / 0.16) ** 2))
            div_b = bol * 0.45 * math.exp(-(((abs(x) - 0.225) / 0.075) ** 2))
            pleat = 0.005 * math.cos(x * 36.0) if au < 0.78 else 0.0
            ring.append((x, yf + outer_b + div_b + pleat, z))
        # Rear backing tucking cleanly into parcel shelf / boot bulkhead
        ring.append((hw * 0.96, yf - th, z))
        ring.append((0.0, yf - th, z))
        ring.append((-hw * 0.96, yf - th, z))
        rings_rbk.append(ring)
    rbk = gc.loft_rings("GT_RearBench_Backrest", rings_rbk, mats["mat_hide"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(rbk, subdiv=1)

    # 3. Three Sleek Automotive Rear Headrests on Twin Chrome Posts (X = -0.44, 0.0, +0.44!)
    for idx, hx in enumerate([-0.44, 0.0, 0.44]):
        is_c = (idx == 1)
        hr_w = 0.115 if is_c else 0.130
        hr_h = 0.074 if is_c else 0.086
        hr_z = 1.085 if is_c else 1.105
        hr_y = -0.375
        # Twin gleaming chrome posts emerging from top of rear backrest
        for ps in (-1.0, 1.0):
            gc.sweep_tube(
                f"GT_RearHeadrest_Post_{idx}_{'L' if ps < 0 else 'R'}",
                [Vector((hx + ps * 0.056, hr_y - 0.015, 0.95)), Vector((hx + ps * 0.056, hr_y - 0.002, hr_z - 0.02))],
                gc.circle_profile(0.0065, 0.0065, 10),
                mats["mat_chrome"], col,
            )
        # Sculpted ergonomic rounded cushion headrest
        rings_hr = []
        for s_k, dz, sc_x, sc_y in [
            (0, -hr_h, 0.84, 0.80),
            (1, -hr_h * 0.45, 1.00, 1.00),
            (2,  hr_h * 0.25, 0.98, 0.96),
            (3,  hr_h * 0.80, 0.86, 0.78),
            (4,  hr_h * 1.05, 0.62, 0.50),
        ]:
            ring = []
            for j in range(14):
                a = 2.0 * math.pi * j / 14.0
                ring.append((hx + hr_w * sc_x * math.cos(a), hr_y + 0.052 * sc_y * math.sin(a) + dz * 0.18, hr_z + dz))
            rings_hr.append(ring)
        hr_obj = gc.loft_rings(f"GT_RearHeadrest_{idx}", rings_hr, mats["mat_hide"], col, closed_u=True, cap_ends=True)
        gc.add_weighted_normal_or_bevel(hr_obj, subdiv=1)


def _build_door_cards(mats: dict, col: str):
    """Sweeping Crewe two-tone door cards: Beluga top roll, continuous glossy burr-walnut waistrail,
    sculpted Saddle-hide lower card, boomerang leather armrest/grab handle, recessed chrome door pulls & speakers!"""
    ys_dc = [-0.66, -0.30, 0.15, 0.56, 1.02, 1.48, 1.88, 2.02]
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        # 1. Curved Beluga Charcoal Upper Door Top-Roll hugging right under the window DLO beltline!
        rings_top = []
        for y in ys_dc:
            x_in = side * (p1.body_half_w(y) - 0.100)
            x_out = side * (p1.body_half_w(y) - 0.045)
            bz = p1.belt_z(y)
            pts = [
                (x_out, y, bz + 0.002),
                (x_in + side * 0.008, y, bz + 0.006),
                (x_in - side * 0.014, y, bz - 0.025),
                (x_in - side * 0.012, y, bz - 0.088),
                (x_out, y, bz - 0.095),
            ]
            if side < 0:
                pts = list(reversed(pts))
            rings_top.append(pts)
        gc.loft_rings(f"GT_Door_BelugaTopRoll_{tag}", rings_top, mats["mat_beluga"], col, closed_u=True, cap_ends=True)

        # 2. Broad Sweeping Glossy Burr-Walnut Door Waistrail Fillet (flows right out of twin-wing dash!)
        rings_wal = []
        for y in ys_dc:
            x_in = side * (p1.body_half_w(y) - 0.112)
            x_out = side * (p1.body_half_w(y) - 0.075)
            bz = p1.belt_z(y)
            z_hi = bz - 0.082
            z_lo = bz - 0.168
            pts = [
                (x_out, y, z_hi),
                (x_in, y, z_hi - 0.006),
                (x_in - side * 0.010, y, (z_hi + z_lo) * 0.5),
                (x_in, y, z_lo + 0.006),
                (x_out, y, z_lo),
            ]
            if side < 0:
                pts = list(reversed(pts))
            rings_wal.append(pts)
        gc.loft_rings(f"GT_Door_WalnutWaistrail_{tag}", rings_wal, mats["mat_walnut"], col, closed_u=True, cap_ends=True)

        # 3. Sculpted Stitched-Hide Lower Door Card Panel + Map Pocket Bulge
        rings_lc = []
        for y in ys_dc:
            x_in = side * (p1.body_half_w(y) - 0.106)
            x_out = side * (p1.body_half_w(y) - 0.068)
            bz = p1.belt_z(y)
            z_hi = bz - 0.162
            pts = [
                (x_out, y, z_hi),
                (x_in, y, z_hi),
                (x_in - side * 0.012, y, 0.56),
                (x_in - side * 0.016, y, 0.36),
                (x_in - side * 0.008, y, 0.16),
                (x_out, y, 0.14),
            ]
            if side < 0:
                pts = list(reversed(pts))
            rings_lc.append(pts)
        gc.loft_rings(f"GT_Door_HidePanel_{tag}", rings_lc, mats["mat_hide"], col, closed_u=True, cap_ends=True)

        # 4. Sweeping Ergonomic Boomerang Leather Door Armrest & Grab Handle aligned with 20cm-aft front row (B-pillar at Y=0.68)!
        for door_tag, y_start, y_end, z_arm in [("F", 0.76, 1.82, 0.605), ("R", -0.34, 0.58, 0.635)]:
            arm_pts = []
            for k in range(11):
                t = k / 10.0
                y = y_start + (y_end - y_start) * t
                x = side * (p1.body_half_w(y) - 0.132 - 0.014 * math.sin(t * math.pi))
                # Signature Crewe upward boomerang sweep toward the front of the door!
                z = z_arm + 0.092 * (max(0.0, (t - 0.68) / 0.32) ** 1.6)
                arm_pts.append(Vector((x, y, z)))
            gc.sweep_tube(f"GT_Door_Armrest_{door_tag}_{tag}", arm_pts,
                          gc.rounded_rect_profile(0.036, 0.028, 0.016, 3), mats["mat_hide"], col)

            # Recessed dark handle pocket + gleaming sculpted chrome door pull latch (natural reach per row!)
            y_lat = y_start + (y_end - y_start) * 0.72
            z_lat = p1.belt_z(y_lat) - 0.125
            x_lat = side * (p1.body_half_w(y_lat) - 0.118)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x_lat, y_lat, z_lat))
            lp = bpy.context.active_object
            lp.name = f"GT_Door_LatchPocket_{door_tag}_{tag}"
            lp.scale = (0.018, 0.115, 0.044)
            bpy.ops.object.transform_apply(scale=True)
            gc.add_weighted_normal_or_bevel(lp, bevel_width=0.008, segments=2)
            gc.assign_mat(lp, mats["mat_dark_trim"])
            gc.link_obj(lp, col)

            # Curved chrome pull lever inside pocket
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x_lat - side * 0.010, y_lat, z_lat))
            lh = bpy.context.active_object
            lh.name = f"GT_Door_ChromeLatch_{door_tag}_{tag}"
            lh.scale = (0.012, 0.088, 0.016)
            bpy.ops.object.transform_apply(scale=True)
            gc.add_weighted_normal_or_bevel(lh, bevel_width=0.005, segments=2)
            gc.assign_mat(lh, mats["mat_chrome"])
            gc.link_obj(lh, col)

            # Brushed-alloy circular door speaker bezel in lower forward corner of each door
            y_sp = y_end - 0.16 if door_tag == "F" else y_end - 0.16
            x_sp = side * (p1.body_half_w(y_sp) - 0.122)
            sp_rot = Euler((0.0, math.radians(90.0), 0.0), 'XYZ')
            bpy.ops.mesh.primitive_torus_add(
                major_segments=24, minor_segments=8,
                major_radius=0.072, minor_radius=0.006,
                location=(x_sp, y_sp, 0.30), rotation=sp_rot,
            )
            spr = bpy.context.active_object
            spr.name = f"GT_Door_SpeakerRing_{door_tag}_{tag}"
            gc.assign_mat(spr, mats["mat_alloy"])
            gc.set_smooth(spr)
            gc.link_obj(spr, col)
            bpy.ops.mesh.primitive_cylinder_add(
                vertices=24, radius=0.068, depth=0.010,
                location=(x_sp + side * 0.004, y_sp, 0.30), rotation=sp_rot,
            )
            spg = bpy.context.active_object
            spg.name = f"GT_Door_SpeakerGrille_{door_tag}_{tag}"
            gc.assign_mat(spg, mats["mat_dark_trim"])
            gc.link_obj(spg, col)

        # 5. Sleek Lower B-Pillar Interior Trim Post aligned directly with B-pillar (Y=0.68) & Polished Sill Treadplate!
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * (p1.body_half_w(0.68) - 0.115), 0.68, 0.54))
        bpl = bpy.context.active_object
        bpl.name = f"GT_BPillar_LowerTrim_{tag}"
        bpl.scale = (0.042, 0.072, 0.80)
        bpy.ops.object.transform_apply(scale=True)
        gc.add_weighted_normal_or_bevel(bpl, bevel_width=0.010, segments=2)
        gc.assign_mat(bpl, mats["mat_beluga"])
        gc.link_obj(bpl, col)

        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 0.84, 0.60, 0.145))
        sill = bpy.context.active_object
        sill.name = f"GT_Sill_Treadplate_{tag}"
        sill.scale = (0.048, 2.25, 0.008)
        bpy.ops.object.transform_apply(scale=True)
        gc.add_weighted_normal_or_bevel(sill, bevel_width=0.002, segments=2)
        gc.assign_mat(sill, mats["mat_alloy"])
        gc.link_obj(sill, col)


def verify_sight_lines():
    """Exact FrameCine EnvChecks.sight_line audit: 3 rear seats x 9 inset screen points = 27 rays!"""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    # Collect all cabin meshes (excluding 06_Studio reference screen/lights!)
    cabin_cols = {"01_Shell_Greenhouse", "02_Cockpit_Dash", "03_Seats_Console", "04_DoorCards"}
    objs = []
    for cname in cabin_cols:
        if cname in bpy.data.collections:
            for o in bpy.data.collections[cname].objects:
                if o.type == 'MESH':
                    objs.append(o)

    # Build BVH trees for every cabin object
    trees = []
    for o in objs:
        eo = o.evaluated_get(depsgraph)
        me = eo.to_mesh()
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.transform(o.matrix_world)
        bm.verts.ensure_lookup_table()
        bvh = BVHTree.FromBMesh(bm)
        bm.free()
        eo.to_mesh_clear()
        trees.append((o.name, bvh))

    sc = gc.SCREEN_CENTER
    hw = gc.SCREEN_W * 0.5 * 0.94  # FrameCine 6% inset matching EnvChecks!
    hh = gc.SCREEN_H * 0.5 * 0.94
    targets = []
    for u in (-1.0, 0.0, 1.0):
        for v in (-1.0, 0.0, 1.0):
            targets.append(Vector((sc.x + hw * u, sc.y - 0.003, sc.z + hh * v)))

    blocked = []
    for s_idx, eye in enumerate(gc.SEAT_EYES):
        for t_idx, tgt in enumerate(targets):
            d = tgt - eye
            dist = d.length
            dn = d / dist
            for oname, bvh in trees:
                loc, norm, idx, hdist = bvh.ray_cast(eye, dn, dist - 0.005)
                if loc is not None and hdist > 0.05:
                    blocked.append((s_idx, t_idx, oname, hdist, loc))
    if not blocked:
        print("SIGHT-LINE AUDIT: PASS 27/27 rays 100% unobstructed from all 3 rear bench seats!")
    else:
        print(f"SIGHT-LINE AUDIT: FAIL ({len(blocked)} hits)!")
        for b in blocked[:8]:
            print("  BLOCKED:", b)
    return len(blocked) == 0


def build_seats_and_doors():
    gc.clear_collection("03_Seats_Console")
    gc.clear_collection("04_DoorCards")
    mats = gc.build_materials()

    _build_cobra_front_seat(-1.0, "L", mats, "03_Seats_Console")
    _build_cobra_front_seat(1.0, "R", mats, "03_Seats_Console")
    _build_rear_cinema_console(mats, "03_Seats_Console")
    _build_rear_bench(mats, "03_Seats_Console")
    _build_door_cards(mats, "04_DoorCards")

    n_sc = len(bpy.data.collections["03_Seats_Console"].objects)
    n_dc = len(bpy.data.collections["04_DoorCards"].objects)
    print(f"Pass 3 Seats, Console & Door Cards built! Seats/Console={n_sc}, DoorCards={n_dc}")
    verify_sight_lines()


if __name__ == "__main__":
    build_seats_and_doors()
