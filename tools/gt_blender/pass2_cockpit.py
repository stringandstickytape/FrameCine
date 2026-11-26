"""Pass 2 (v2): Polished 2004 British Grand Tourer twin-wing burr-walnut & stitched-hide cockpit.
Fixes all alignment & organic surface polish from visual inspection:
- Silky-smooth 45-station Beluga upper dash roll + organic RHD binnacle dome (Subsurf smoothed)
- Flush curved Saddle-hide console wings tucked seamlessly under Beluga top pad (zero blunt top posts)
- Open deep hooded RHD 4-gauge walnut binnacle cavity with all 4 chrome dials + trip LCD visible through wheel
- Exact waterfall slope orientation (-tilt) so infotainment bezel, 4+4 pill keys, DashScreen & rotary dials sit 100% flush
- Ergonomic downward-sloping steering column & correctly canted 4-spoke Beluga wheel (unbranded!) + alloy paddles."""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
import gt_common as gc


def _wf_frame(z_val: float):
    """Return (y_surface, euler_rot, outward_normal) on the gently bowed sloping centre waterfall."""
    t = max(0.0, min(1.0, (0.985 - z_val) / 0.420))
    y = 1.745 - 0.230 * t + 0.014 * math.sin(t * math.pi)
    dy_dt = -0.230 + 0.014 * math.pi * math.cos(t * math.pi)
    dy_dz = dy_dt / (-0.420)  # positive (~0.55): top leans forward (+Y)
    # Rotating local +Z forward (+Y) and local -Y upward (+Z) requires NEGATIVE X rotation!
    ang = math.atan(dy_dz)
    rot = Euler((-ang, 0.0, 0.0), 'XYZ')
    n = Vector((0.0, -math.cos(ang), math.sin(ang))).normalized()
    return y, rot, n


def _add_anchor(name: str, loc: Vector, rot_euler: Euler, col_name="05_Anchors"):
    emp = bpy.data.objects.new(name, None)
    emp.empty_display_type = 'ARROWS'
    emp.empty_display_size = 0.045
    emp.location = loc
    emp.rotation_euler = rot_euler
    gc.link_obj(emp, col_name)
    return emp


def _build_bullseye_vent(name_prefix: str, center: Vector, normal_dir: Vector, radius: float, mats: dict, col: str):
    """Deep sculpted Crewe knurled-chrome bullseye air vent with recessed dark barrel & chrome cross vanes."""
    n = normal_dir.normalized()
    quat = n.to_track_quat('Z', 'Y')
    rot = quat.to_euler()
    rot_m = quat.to_matrix().to_4x4()

    bpy.ops.mesh.primitive_torus_add(
        major_segments=28, minor_segments=12,
        major_radius=radius, minor_radius=radius * 0.16,
        location=center + n * 0.005, rotation=rot,
    )
    outer = bpy.context.active_object
    outer.name = f"{name_prefix}_ChromeRing"
    gc.assign_mat(outer, mats["mat_chrome"])
    gc.set_smooth(outer)
    gc.link_obj(outer, col)

    bpy.ops.mesh.primitive_cylinder_add(
        vertices=24, radius=radius * 0.90, depth=0.026,
        location=center - n * 0.009, rotation=rot,
    )
    barrel = bpy.context.active_object
    barrel.name = f"{name_prefix}_Barrel"
    gc.assign_mat(barrel, mats["mat_dark_trim"])
    gc.set_smooth(barrel)
    gc.link_obj(barrel, col)

    bpy.ops.mesh.primitive_torus_add(
        major_segments=24, minor_segments=8,
        major_radius=radius * 0.74, minor_radius=radius * 0.062,
        location=center - n * 0.002, rotation=rot,
    )
    inner_ring = bpy.context.active_object
    inner_ring.name = f"{name_prefix}_InnerRing"
    gc.assign_mat(inner_ring, mats["mat_chrome"])
    gc.set_smooth(inner_ring)
    gc.link_obj(inner_ring, col)

    for idx, frac in enumerate([-0.38, 0.0, 0.38]):
        v_len = radius * 1.48 * math.sqrt(max(0.15, 1.0 - (frac * 1.15) ** 2))
        w_pos = center + (rot_m @ Vector((0.0, frac * radius * 0.85, 0.001)))
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=w_pos, rotation=rot)
        vane = bpy.context.active_object
        vane.name = f"{name_prefix}_Vane_{idx}"
        vane.scale = (v_len, radius * 0.082, 0.013)
        bpy.ops.object.transform_apply(scale=True)
        gc.assign_mat(vane, mats["mat_chrome"] if idx == 1 else mats["mat_alloy"])
        gc.link_obj(vane, col)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=radius * 0.155, location=center + n * 0.005)
    boss = bpy.context.active_object
    boss.name = f"{name_prefix}_Boss"
    gc.assign_mat(boss, mats["mat_chrome"])
    gc.set_smooth(boss)
    gc.link_obj(boss, col)


def _build_organ_stop(name: str, base_pos: Vector, normal_dir: Vector, mats: dict, col: str):
    """Iconic Crewe turned-chrome organ-stop vent pull plunger (stem + flared knurled cap)."""
    n = normal_dir.normalized()
    rot = n.to_track_quat('Z', 'Y').to_euler()
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.011, depth=0.006, location=base_pos + n * 0.002, rotation=rot)
    col_obj = bpy.context.active_object
    col_obj.name = f"{name}_Collar"
    gc.assign_mat(col_obj, mats["mat_chrome"])
    gc.set_smooth(col_obj)
    gc.link_obj(col_obj, col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.0046, depth=0.015, location=base_pos + n * 0.010, rotation=rot)
    stem = bpy.context.active_object
    stem.name = f"{name}_Stem"
    gc.assign_mat(stem, mats["mat_chrome"])
    gc.set_smooth(stem)
    gc.link_obj(stem, col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.0122, depth=0.0085, location=base_pos + n * 0.0185, rotation=rot)
    knob = bpy.context.active_object
    knob.name = f"{name}_Knob"
    gc.add_weighted_normal_or_bevel(knob, bevel_width=0.0022, segments=2)
    gc.assign_mat(knob, mats["mat_chrome"])
    gc.link_obj(knob, col)


def _binnacle_dome(x: float) -> float:
    """Silky C2-smooth raised RHD instrument binnacle dome centred over X = +0.44."""
    u = (x - 0.44) / 0.275
    if abs(u) >= 1.0:
        return 0.0
    # Smooth raised cosine^2 bell — zero sharp creases!
    c = 0.5 * (1.0 + math.cos(math.pi * u))
    return 0.112 * (c ** 1.35)


def build_cockpit():
    gc.clear_collection("02_Cockpit_Dash")
    gc.clear_collection("05_Anchors")
    mats = gc.build_materials()
    col = "02_Cockpit_Dash"

    # =========================================================================
    # 1. SILKY-SMOOTH BELUGA UPPER DASHBOARD ROLL + ORGANIC RHD BINNACLE HOOD!
    # =========================================================================
    n_x = 45
    rings_upper = []
    for i in range(n_x):
        x = -0.88 + 1.76 * (i / (n_x - 1))
        ax = abs(x)
        y_sweep = 0.055 * (ax / 0.88) ** 1.8
        bin_h = _binnacle_dome(x)
        # Subtle graceful twin-wing crest on passenger side too
        wing_u = (x + 0.46) / 0.34
        wing_h = 0.018 * (0.5 * (1.0 + math.cos(math.pi * wing_u))) if abs(wing_u) < 1.0 else 0.0
        z_top = 0.992 + bin_h + wing_h - 0.016 * (ax / 0.88) ** 2
        y_front = 2.095 - 0.012 * (1.0 - (ax / 0.88) ** 2)
        # Hood overhangs gracefully aft over the recessed gauges and waterfall top!
        y_lip = 1.720 + y_sweep - 0.048 * (bin_h / 0.112)

        ring = [
            (x, y_front, 0.905),
            (x, y_front - 0.035, 0.960 + bin_h * 0.25),
            (x, (y_front + y_lip) * 0.55, z_top + 0.015),
            (x, y_lip + 0.045, z_top + 0.010),
            (x, y_lip + 0.005, z_top - 0.008),
            (x, y_lip - 0.006, z_top - 0.028),
            (x, y_lip + 0.038, z_top - 0.036),
            (x, y_lip + 0.140, 0.975 + bin_h * 0.72),  # deep hollow ceiling inside binnacle hood clearing big dials!
            (x, y_front - 0.05, 0.895),
        ]
        rings_upper.append(ring)
    top_pad = gc.loft_rings("GT_Dash_BelugaTopPad", rings_upper, mats["mat_beluga"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(top_pad, subdiv=1)

    # Subtle windscreen demister grille along upper Beluga pad
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.985, 0.992))
    dem = bpy.context.active_object
    dem.name = "GT_Dash_DemisterGrille"
    dem.scale = (1.16, 0.042, 0.009)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(dem, bevel_width=0.003, segments=2)
    gc.assign_mat(dem, mats["mat_dark_trim"])
    gc.link_obj(dem, col)

    # =========================================================================
    # 2. ICONIC SYMMETRIC TWIN-WING STITCHED-HIDE FASCIA (WITH OPEN BINNACLE POCKET!)
    # =========================================================================
    rings_lower = []
    for i in range(41):
        x = -0.87 + 1.74 * (i / 40.0)
        ax = abs(x)
        y_sweep = 0.055 * (ax / 0.87) ** 1.8
        y_face = 1.745 + y_sweep
        # Smooth recessed pocket across driver binnacle (X = 0.21 .. 0.67) so the 4 gauges shine right out!
        bu = (x - 0.44) / 0.24
        in_bin = 0.5 * (1.0 + math.cos(math.pi * bu)) if abs(bu) < 1.0 else 0.0
        y_upper_face = y_face + 0.145 * (in_bin ** 0.7)  # recesses smoothly back to Y=1.89 behind binnacle!
        z_hi = 0.955 - 0.135 * (in_bin ** 0.8)          # drops down under steering column across binnacle!

        ring = [
            (x, 2.09, 0.90),
            (x, y_upper_face, z_hi),
            (x, y_upper_face - 0.008, min(z_hi - 0.03, 0.865)),
            (x, y_face - 0.012, 0.775),
            (x, y_face + 0.016, 0.680),
            (x, y_face + 0.095, 0.595),
            (x, 2.09, 0.560),
        ]
        rings_lower.append(ring)
    gc.loft_rings("GT_Dash_HideBody", rings_lower, mats["mat_hide"], col, closed_u=True, cap_ends=True)

    # Signature Crewe Rolled Stitched-Hide Twin-Wing Trim Lips hugging FLUSH under the Beluga hood!
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        brow_pts = []
        for k in range(21):
            t = k / 20.0
            x = side * (0.175 + 0.685 * t)
            ax = abs(x)
            y_sweep = 0.055 * (ax / 0.88) ** 1.8
            bin_h = _binnacle_dome(x) if side > 0 else 0.0
            wing_u = (x + 0.46) / 0.34
            wing_h = 0.018 * (0.5 * (1.0 + math.cos(math.pi * wing_u))) if (side < 0 and abs(wing_u) < 1.0) else 0.0
            z = 0.962 + bin_h + wing_h - 0.018 * (ax / 0.88) ** 2
            y = 1.724 + y_sweep - 0.044 * (bin_h / 0.112)
            brow_pts.append(Vector((x, y, z)))
        gc.sweep_tube(f"GT_DashWing_UpperLip_{tag}", brow_pts, gc.rounded_rect_profile(0.017, 0.014, 0.009, 3), mats["mat_hide"], col)

        sill_pts = []
        for k in range(15):
            t = k / 14.0
            x = side * (0.175 + 0.685 * t)
            ax = abs(x)
            y_sweep = 0.055 * (ax / 0.87) ** 1.8
            z = 0.778 + 0.022 * math.sin(t * math.pi) - 0.006 * t
            y = 1.728 + y_sweep
            sill_pts.append(Vector((x, y, z)))
        gc.sweep_tube(f"GT_DashWing_LowerLip_{tag}", sill_pts, gc.rounded_rect_profile(0.016, 0.014, 0.008, 3), mats["mat_hide"], col)

    # PASSENGER LEFT WING: Lush Curved Glossy Burr-Walnut Fascia Panel inset inside the Saddle-hide wing!
    rings_pw = []
    for k in range(15):
        t = k / 14.0
        x = -0.195 - 0.640 * t
        ax = abs(x)
        y_sweep = 0.055 * (ax / 0.88) ** 1.8
        y_base = 1.734 + y_sweep
        wing_u = (x + 0.46) / 0.34
        wing_h = 0.018 * (0.5 * (1.0 + math.cos(math.pi * wing_u))) if abs(wing_u) < 1.0 else 0.0
        z_hi = 0.952 + wing_h - 0.016 * (ax / 0.88) ** 2
        z_lo = 0.784 + 0.020 * math.sin(t * math.pi) - 0.006 * t
        z_mid = (z_hi + z_lo) * 0.5
        rings_pw.append([
            (x, y_base + 0.018, z_hi),
            (x, y_base - 0.004, z_hi - 0.008),
            (x, y_base - 0.012, z_mid),
            (x, y_base - 0.004, z_lo + 0.008),
            (x, y_base + 0.018, z_lo),
        ])
    gc.loft_rings("GT_Dash_PassengerWalnutWing", rings_pw, mats["mat_walnut"], col, closed_u=True, cap_ends=True)

    # Glovebox chrome-accented pull latch on lower passenger leather fascia
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.38, 1.732, 0.710))
    gl = bpy.context.active_object
    gl.name = "GT_Glovebox_Latch"
    gl.scale = (0.072, 0.016, 0.020)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(gl, bevel_width=0.005, segments=2)
    gc.assign_mat(gl, mats["mat_dark_trim"])
    gc.link_obj(gl, col)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.38, 1.723, 0.710))
    glc = bpy.context.active_object
    glc.name = "GT_Glovebox_LatchChrome"
    glc.scale = (0.052, 0.005, 0.006)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(glc, mats["mat_chrome"])
    gc.link_obj(glc, col)

    # =========================================================================
    # 3. HOODED RHD 4-GAUGE INSTRUMENT BINNACLE (OPEN, DEEP & CRISP — matches frame_021!)
    # =========================================================================
    bin_c = Vector((0.44, 1.832, 0.944))
    bin_ang = math.radians(10.0)
    bin_rot = Euler((-bin_ang, 0.0, 0.0), 'XYZ')  # tilts top slightly forward so dials face driver eyes!
    bin_n = Vector((0.0, -math.cos(bin_ang), math.sin(bin_ang))).normalized()
    bin_mat = Matrix.Translation(bin_c) @ bin_rot.to_matrix().to_4x4()

    # Glossy arched burr-walnut instrument surround matching frame_021!
    bm = bmesh.new()
    arch_pts = []
    for k in range(21):
        u = -1.0 + 2.0 * (k / 20.0)
        lx = 0.220 * u
        lz = 0.095 * math.sqrt(max(0.05, 1.0 - 0.86 * u * u))
        arch_pts.append((lx, lz))
    for k in range(21):
        u = 1.0 - 2.0 * (k / 20.0)
        lx = 0.220 * u
        lz = -0.078 + 0.012 * (1.0 - u * u)
        arch_pts.append((lx, lz))
    fv = [bm.verts.new(Vector((lx, -0.006, lz))) for (lx, lz) in arch_pts]
    bv = [bm.verts.new(Vector((lx, 0.016, lz))) for (lx, lz) in arch_pts]
    bm.faces.new(fv)
    bm.faces.new(list(reversed(bv)))
    nv = len(arch_pts)
    for i in range(nv):
        inext = (i + 1) % nv
        bm.faces.new((fv[i], fv[inext], bv[inext], bv[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me_bf = bpy.data.meshes.new("GT_Binnacle_WalnutFascia")
    bm.to_mesh(me_bf)
    bm.free()
    bf_obj = bpy.data.objects.new("GT_Binnacle_WalnutFascia", me_bf)
    bf_obj.location = bin_c
    bf_obj.rotation_euler = bin_rot
    gc.assign_mat(bf_obj, mats["mat_walnut"])
    gc.set_smooth(bf_obj)
    gc.link_obj(bf_obj, col)

    # Outer driver-side walnut wing strip outboard of binnacle
    rings_dw = []
    for k in range(7):
        t = k / 6.0
        x = 0.665 + 0.165 * t
        y_base = 1.734 + 0.055 * (x / 0.88) ** 1.8
        rings_dw.append([
            (x, y_base + 0.015, 0.940 - 0.016 * t),
            (x, y_base - 0.008, 0.930 - 0.016 * t),
            (x, y_base - 0.008, 0.794),
            (x, y_base + 0.015, 0.784),
        ])
    gc.loft_rings("GT_Dash_DriverWalnutOuter", rings_dw, mats["mat_walnut"], col, closed_u=True, cap_ends=True)

    # 4 Deep Chrome-Ringed Gauges (Tacho left, Speedo right, 2 small lower-centre) + Chrome Trip LCD!
    gauges = [
        ("Tacho", -0.114, -0.002, 0.055, True),
        ("Speedo", 0.114, -0.002, 0.055, True),
        ("Temp", -0.030, -0.038, 0.025, False),
        ("Fuel",  0.030, -0.038, 0.025, False),
    ]
    g_qrot = bin_n.to_track_quat('Z', 'Y').to_euler()
    for gname, gx, gz, gr, is_main in gauges:
        g_pos = bin_mat @ Vector((gx, -0.009, gz))
        # Deep tapered watch-bezel chrome ring
        bpy.ops.mesh.primitive_torus_add(
            major_segments=28 if is_main else 20, minor_segments=10,
            major_radius=gr, minor_radius=0.0056 if is_main else 0.0038,
            location=g_pos + bin_n * 0.005, rotation=g_qrot,
        )
        gring = bpy.context.active_object
        gring.name = f"GT_Gauge_{gname}_ChromeRing"
        gc.assign_mat(gring, mats["mat_chrome"])
        gc.set_smooth(gring)
        gc.link_obj(gring, col)
        # Recessed dark navy-slate dial face
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=24 if is_main else 16, radius=gr * 0.95, depth=0.008,
            location=g_pos - bin_n * 0.003, rotation=g_qrot,
        )
        gface = bpy.context.active_object
        gface.name = f"GT_Gauge_{gname}_Face"
        gc.assign_mat(gface, mats["mat_dial"])
        gc.set_smooth(gface)
        gc.link_obj(gface, col)
        # Fine brushed-chrome centre needle boss cap
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=14, radius=gr * 0.145, depth=0.007,
            location=g_pos + bin_n * 0.003, rotation=g_qrot,
        )
        gcap = bpy.context.active_object
        gcap.name = f"GT_Gauge_{gname}_CenterCap"
        gc.assign_mat(gcap, mats["mat_chrome"])
        gc.set_smooth(gcap)
        gc.link_obj(gcap, col)
        if is_main:
            for ti in range(11):
                ang = math.radians(-130.0 + 26.0 * ti)
                tx = gr * 0.78 * math.sin(ang)
                tz = gr * 0.78 * math.cos(ang)
                t_pos = bin_mat @ Vector((gx + tx, -0.011, gz + tz))
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=t_pos, rotation=bin_rot)
                tp = bpy.context.active_object
                tp.name = f"GT_Gauge_{gname}_Tick_{ti}"
                tp.scale = (0.0028, 0.002, 0.009)
                tp.rotation_euler.rotate_axis('Y', ang)
                bpy.ops.object.transform_apply(scale=True)
                gc.assign_mat(tp, mats["mat_chrome"])
                gc.link_obj(tp, col)
            _add_anchor(f"{gname}Pivot", g_pos + bin_n * 0.004, bin_rot)

    # Central chrome-bezelled rounded-rect trip computer LCD
    lcd_pos = bin_mat @ Vector((0.0, -0.008, 0.030))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=lcd_pos, rotation=bin_rot)
    lcd_f = bpy.context.active_object
    lcd_f.name = "GT_Binnacle_TripLCD_ChromeFrame"
    lcd_f.scale = (0.082, 0.010, 0.058)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(lcd_f, bevel_width=0.004, segments=2)
    gc.assign_mat(lcd_f, mats["mat_chrome"])
    gc.link_obj(lcd_f, col)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=bin_mat @ Vector((0.0, -0.012, 0.030)), rotation=bin_rot)
    lcd_s = bpy.context.active_object
    lcd_s.name = "GT_Binnacle_TripLCD_Screen"
    lcd_s.scale = (0.074, 0.006, 0.050)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(lcd_s, mats["mat_dial"])
    gc.link_obj(lcd_s, col)

    # =========================================================================
    # 4. SLOPING BURR-WALNUT CENTRE WATERFALL & FLUSH LEATHER CONSOLE WINGS!
    # =========================================================================
    wf_spine = []
    for k in range(13):
        z = 0.985 - 0.420 * (k / 12.0)
        y, _, _ = _wf_frame(z)
        wf_spine.append((y, z))
    for y_t in [1.46, 1.36, 1.24, 1.10, 0.96, 0.84]:
        wf_spine.append((y_t, 0.562))

    rings_wf = []
    for idx, (y_s, z_s) in enumerate(wf_spine):
        hw = 0.168 - 0.024 * min(1.0, idx / 13.0)
        bow = 0.012 if idx < 13 else 0.006
        if idx < 13:
            ring = [
                (-hw, y_s + 0.026, z_s),
                (-hw, y_s, z_s),
                (-hw * 0.5, y_s - bow, z_s),
                (0.0, y_s - bow * 1.15, z_s),
                (hw * 0.5, y_s - bow, z_s),
                (hw, y_s, z_s),
                (hw, y_s + 0.026, z_s),
            ]
        else:
            ring = [
                (-hw, y_s, z_s - 0.022),
                (-hw, y_s, z_s),
                (-hw * 0.5, y_s, z_s + bow),
                (0.0, y_s, z_s + bow * 1.15),
                (hw * 0.5, y_s, z_s + bow),
                (hw, y_s, z_s),
                (hw, y_s, z_s - 0.022),
            ]
        rings_wf.append(ring)
    gc.loft_rings("GT_Center_WalnutWaterfall", rings_wf, mats["mat_walnut"], col, closed_u=True, cap_ends=True)

    # Flush curved Saddle-hide console wings — tuck smoothly UNDER the Beluga top roll (zero blunt posts!)
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        bol_pts = []
        # Top transition tucks smoothly back INTO Beluga upper roll at (Y=1.76, Z=0.962)!
        bol_pts.append(Vector((side * 0.186, 1.775, 0.966)))
        for idx, (y_s, z_s) in enumerate(wf_spine[1:], start=1):
            hw = 0.168 - 0.024 * min(1.0, idx / 13.0)
            if idx < 13:
                bol_pts.append(Vector((side * (hw + 0.019), y_s + 0.004, z_s)))
            else:
                bol_pts.append(Vector((side * (hw + 0.022), y_s, z_s - 0.004)))
        gc.sweep_tube(f"GT_Console_LeatherWing_{tag}", bol_pts, gc.rounded_rect_profile(0.024, 0.028, 0.014, 3), mats["mat_hide"], col)

        rings_skirt = []
        for y_sk in [1.62, 1.48, 1.32, 1.12, 0.92, 0.78]:
            hw = 0.168 if y_sk > 1.45 else 0.168
            z_top = 0.61 if y_sk > 1.50 else 0.562
            pts = [
                (side * 0.11, y_sk, 0.10),
                (side * (hw + 0.036), y_sk, 0.10),
                (side * (hw + 0.042), y_sk, 0.34),
                (side * (hw + 0.032), y_sk, z_top),
                (side * 0.12, y_sk, z_top),
            ]
            if side < 0:
                pts = list(reversed(pts))
            rings_skirt.append(pts)
        gc.loft_rings(f"GT_Tunnel_HideSkirt_{tag}", rings_skirt, mats["mat_hide"], col, closed_u=True, cap_ends=True)

    # =========================================================================
    # 5. FOUR KNURLED-CHROME BULLSEYE VENTS, ORGAN-STOP PLUNGERS & ANALOGUE CLOCK!
    # =========================================================================
    y_vc, _, n_vc = _wf_frame(0.930)
    _build_bullseye_vent("GT_Vent_CenterL", Vector((-0.092, y_vc - 0.010, 0.930)), n_vc, 0.040, mats, col)
    _build_bullseye_vent("GT_Vent_CenterR", Vector((0.092, y_vc - 0.010, 0.930)), n_vc, 0.040, mats, col)

    y_os, _, n_os = _wf_frame(0.884)
    _build_organ_stop("GT_OrganStop_CL", Vector((-0.036, y_os - 0.013, 0.884)), n_os, mats, col)
    _build_organ_stop("GT_OrganStop_CR", Vector((0.036, y_os - 0.013, 0.884)), n_os, mats, col)

    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        v_pos = Vector((side * 0.760, 1.750, 0.862))
        v_n = Vector((-side * 0.16, -0.98, 0.10)).normalized()
        _build_bullseye_vent(f"GT_Vent_Outer_{tag}", v_pos, v_n, 0.038, mats, col)
        _build_organ_stop(f"GT_OrganStop_Outer_{tag}", Vector((side * 0.698, 1.744, 0.895)), v_n, mats, col)

    # Recessed Central Chrome-Bezel Analogue Clock + exact ClockAnchor!
    y_clk, clk_euler, clk_n = _wf_frame(0.940)
    clk_pos = Vector((0.0, y_clk - 0.013, 0.940))
    clk_qrot = clk_n.to_track_quat('Z', 'Y').to_euler()
    bpy.ops.mesh.primitive_torus_add(
        major_segments=28, minor_segments=10,
        major_radius=0.0275, minor_radius=0.0050,
        location=clk_pos + clk_n * 0.005, rotation=clk_qrot,
    )
    cring = bpy.context.active_object
    cring.name = "GT_Clock_ChromeBezel"
    gc.assign_mat(cring, mats["mat_chrome"])
    gc.set_smooth(cring)
    gc.link_obj(cring, col)
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=24, radius=0.0255, depth=0.008,
        location=clk_pos - clk_n * 0.002, rotation=clk_qrot,
    )
    cface = bpy.context.active_object
    cface.name = "GT_Clock_Face"
    gc.assign_mat(cface, mats["mat_dial"])
    gc.set_smooth(cface)
    gc.link_obj(cface, col)
    _add_anchor("ClockAnchor", clk_pos + clk_n * 0.004, clk_euler)

    # =========================================================================
    # 6. FLUSH INFOTAINMENT BEZEL, LIVE `DashScreenAnchor`, 4+4 SOFT KEYS & ROTARY DIAL!
    # =========================================================================
    y_sc, sc_rot, sc_n = _wf_frame(0.774)
    sc_origin = Vector((0.0, y_sc - 0.011, 0.774))
    sc_mat = Matrix.Translation(sc_origin) @ sc_rot.to_matrix().to_4x4()

    # Main flush dark bevelled infotainment surround plate sitting 100% FLUSH on walnut waterfall!
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=sc_mat @ Vector((0.0, 0.004, 0.0)), rotation=sc_rot)
    ib = bpy.context.active_object
    ib.name = "GT_Infotainment_Bezel"
    ib.scale = (0.262, 0.018, 0.158)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(ib, bevel_width=0.007, segments=3)
    gc.assign_mat(ib, mats["mat_dark_trim"])
    gc.link_obj(ib, col)

    # Recessed dark backing cavity for live DashScreen + exact `DashScreenAnchor`!
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=sc_mat @ Vector((0.0, -0.001, -0.010)), rotation=sc_rot)
    ds_back = bpy.context.active_object
    ds_back.name = "GT_DashScreen_Backplate"
    ds_back.scale = (0.160, 0.005, 0.092)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(ds_back, mats["mat_dial"])
    gc.link_obj(ds_back, col)
    _add_anchor("DashScreenAnchor", sc_mat @ Vector((0.0, -0.0095, -0.010)), sc_rot)

    # Studio preview DashScreen card (exact flush orientation, cleanly proud of backplate!)
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=sc_mat @ Vector((0.0, -0.0092, -0.010)),
                                     rotation=Euler((sc_rot.x + math.radians(90.0), 0.0, 0.0), 'XYZ'))
    ds_ref = bpy.context.active_object
    ds_ref.name = "Ref_DashScreen"
    ds_ref.scale = (0.156, 0.088, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(ds_ref, mats["mat_screen_ref"])
    gc.link_obj(ds_ref, "06_Studio")

    # 4 left + 4 right chrome-rimmed rounded pill soft keys flanking the DashScreen!
    for side in (-1.0, 1.0):
        for r in range(4):
            kz = 0.022 - r * 0.0215
            kpos = sc_mat @ Vector((side * 0.102, -0.006, kz))
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=kpos, rotation=sc_rot)
            kr = bpy.context.active_object
            kr.name = f"GT_SoftKey_Rim_{'L' if side < 0 else 'R'}_{r}"
            kr.scale = (0.028, 0.006, 0.014)
            bpy.ops.object.transform_apply(scale=True)
            gc.add_weighted_normal_or_bevel(kr, bevel_width=0.0032, segments=2)
            gc.assign_mat(kr, mats["mat_chrome"])
            gc.link_obj(kr, col)

            bpy.ops.mesh.primitive_cube_add(size=1.0, location=sc_mat @ Vector((side * 0.102, -0.0085, kz)), rotation=sc_rot)
            kp = bpy.context.active_object
            kp.name = f"GT_SoftKey_Pad_{'L' if side < 0 else 'R'}_{r}"
            kp.scale = (0.022, 0.004, 0.009)
            bpy.ops.object.transform_apply(scale=True)
            gc.add_weighted_normal_or_bevel(kp, bevel_width=0.0018, segments=2)
            gc.assign_mat(kp, mats["mat_dark_trim"])
            gc.link_obj(kp, col)

    # Top climate bar strip of dark buttons above DashScreen
    for bi in range(6):
        bx = -0.095 + bi * 0.038
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=sc_mat @ Vector((bx, -0.006, 0.058)), rotation=sc_rot)
        cb = bpy.context.active_object
        cb.name = f"GT_ClimateKey_{bi}"
        cb.scale = (0.030, 0.006, 0.014)
        bpy.ops.object.transform_apply(scale=True)
        gc.add_weighted_normal_or_bevel(cb, bevel_width=0.0028, segments=2)
        gc.assign_mat(cb, mats["mat_dark_trim"])
        gc.link_obj(cb, col)

    # Lower Audio/Nav Strip + Large Prominent Knurled Chrome-Rimmed Central Rotary Dial (100% FLUSH!)
    y_au, au_rot, au_n = _wf_frame(0.642)
    au_mat = Matrix.Translation(Vector((0.0, y_au - 0.011, 0.642))) @ au_rot.to_matrix().to_4x4()
    au_qrot = au_n.to_track_quat('Z', 'Y').to_euler()

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=au_mat @ Vector((0.0, 0.004, 0.0)), rotation=au_rot)
    aub = bpy.context.active_object
    aub.name = "GT_AudioPanel_Bezel"
    aub.scale = (0.248, 0.016, 0.072)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(aub, bevel_width=0.005, segments=2)
    gc.assign_mat(aub, mats["mat_dark_trim"])
    gc.link_obj(aub, col)

    # Fine chrome horizontal divider rule across Audio/Nav panel (matches frame_023!)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=au_mat @ Vector((0.0, -0.005, 0.002)), rotation=au_rot)
    rule = bpy.context.active_object
    rule.name = "GT_AudioPanel_ChromeRule"
    rule.scale = (0.232, 0.003, 0.0028)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(rule, mats["mat_chrome"])
    gc.link_obj(rule, col)

    dial_c = au_mat @ Vector((0.0, -0.008, 0.006))
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.021, depth=0.016, location=dial_c, rotation=au_qrot)
    rd_c = bpy.context.active_object
    rd_c.name = "GT_CenterRotary_Chrome"
    gc.add_weighted_normal_or_bevel(rd_c, bevel_width=0.0022, segments=2)
    gc.assign_mat(rd_c, mats["mat_chrome"])
    gc.link_obj(rd_c, col)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.0165, depth=0.004, location=dial_c + au_n * 0.0075, rotation=au_qrot)
    rd_f = bpy.context.active_object
    rd_f.name = "GT_CenterRotary_Face"
    gc.assign_mat(rd_f, mats["mat_dark_trim"])
    gc.link_obj(rd_f, col)

    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        kc = au_mat @ Vector((side * 0.086, -0.007, -0.019))
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.0125, depth=0.014, location=kc, rotation=au_qrot)
        sk = bpy.context.active_object
        sk.name = f"GT_SubRotary_{tag}"
        gc.assign_mat(sk, mats["mat_chrome"])
        gc.set_smooth(sk)
        gc.link_obj(sk, col)

    # =========================================================================
    # 7. MACHINED-ALLOY OVAL SHIFTER GATE, UPRIGHT GEAR LEVER & BELUGA ARMREST!
    # =========================================================================
    bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=1.0, depth=0.012, location=(0.0, 1.355, 0.569))
    sg = bpy.context.active_object
    sg.name = "GT_Shifter_AlloyBezel"
    sg.scale = (0.072, 0.106, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(sg, bevel_width=0.003, segments=2)
    gc.assign_mat(sg, mats["mat_alloy"])
    gc.link_obj(sg, col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=1.0, depth=0.010, location=(0.0, 1.355, 0.571))
    sgi = bpy.context.active_object
    sgi.name = "GT_Shifter_GateCore"
    sgi.scale = (0.052, 0.084, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(sgi, mats["mat_dark_trim"])
    gc.link_obj(sgi, col)

    stem_pts = [Vector((0.0, 1.355, 0.570)), Vector((0.0, 1.368, 0.635)), Vector((0.0, 1.375, 0.688))]
    gc.sweep_tube("GT_Shifter_AlloyStem", stem_pts, gc.circle_profile(0.011, 0.011, 14), mats["mat_chrome"], col)

    rings_knob = []
    knob_prof = [
        (0.678, 0.014, 0.016, 0.0),
        (0.700, 0.019, 0.023, 0.002),
        (0.728, 0.022, 0.030, 0.006),
        (0.756, 0.023, 0.033, 0.008),
        (0.776, 0.019, 0.027, 0.004),
        (0.786, 0.010, 0.014, 0.0),
    ]
    for z_k, rx, ry, dy in knob_prof:
        ring = [(rx * math.cos(2.0 * math.pi * i / 16.0), 1.375 + dy + ry * math.sin(2.0 * math.pi * i / 16.0), z_k) for i in range(16)]
        rings_knob.append(ring)
    gc.loft_rings("GT_Shifter_Handle", rings_knob, mats["mat_alloy"], col, closed_u=True, cap_ends=True)

    # Stitched Beluga leather wrap around rear grip of shifter handle!
    rings_grip = []
    for z_k, rx, ry, dy in knob_prof[1:4]:
        ring = []
        for i in range(9):
            a = math.radians(150.0 + 240.0 * (i / 8.0))
            ring.append(((rx + 0.0022) * math.cos(a), 1.375 + dy + (ry + 0.0022) * math.sin(a), z_k))
        rings_grip.append(ring)
    gc.loft_rings("GT_Shifter_LeatherGrip", rings_grip, mats["mat_beluga"], col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.011, depth=0.016, location=(-0.095, 1.37, 0.575))
    sw = bpy.context.active_object
    sw.name = "GT_Tunnel_MirrorKnob"
    gc.assign_mat(sw, mats["mat_chrome"])
    gc.set_smooth(sw)
    gc.link_obj(sw, col)

    # Plush padded Beluga charcoal front centre armrest
    rings_arm = []
    for y_a, h_a, w_a in [
        (1.22, 0.068, 0.125),
        (1.16, 0.098, 0.138),
        (1.04, 0.104, 0.140),
        (0.92, 0.100, 0.138),
        (0.84, 0.072, 0.130),
    ]:
        z0 = 0.562
        rings_arm.append([
            (-w_a, y_a, z0),
            (-w_a * 1.04, y_a, z0 + h_a * 0.65),
            (-w_a * 0.80, y_a, z0 + h_a),
            (0.0, y_a, z0 + h_a + 0.010),
            (w_a * 0.80, y_a, z0 + h_a),
            (w_a * 1.04, y_a, z0 + h_a * 0.65),
            (w_a, y_a, z0),
        ])
    gc.loft_rings("GT_Front_BelugaArmrest", rings_arm, mats["mat_beluga"], col, closed_u=True, cap_ends=True)

    # =========================================================================
    # 8. ERGONOMIC 4-SPOKE BELUGA STEERING WHEEL (UNBRANDED!), PADDLES, STALKS & PEDALS!
    # =========================================================================
    sw_c = Vector((0.44, 1.495, 0.892))
    # NEGATIVE X rotation tilts top forward toward windscreen so face aims up at driver & column slopes DOWN into dash!
    sw_rot = Euler((-math.radians(20.0), 0.0, 0.0), 'XYZ')
    sw_mat = Matrix.Translation(sw_c) @ sw_rot.to_matrix().to_4x4()

    R_wheel = 0.184
    rim_rings = []
    n_seg, n_prof = 40, 14
    for i in range(n_seg):
        theta = 2.0 * math.pi * i / n_seg
        top_ang = abs(((theta - math.pi * 0.5 + math.pi) % (2.0 * math.pi)) - math.pi)
        bolster = 0.0045 * math.exp(-((abs(top_ang - 0.62) / 0.22) ** 2))
        rx, ry = 0.0175 + bolster, 0.0195 + bolster * 0.7
        cx_l, cz_l = R_wheel * math.cos(theta), R_wheel * math.sin(theta)
        radial, axial = Vector((math.cos(theta), 0.0, math.sin(theta))), Vector((0.0, 1.0, 0.0))
        ring = [sw_mat @ (Vector((cx_l, 0.0, cz_l)) + radial * (rx * math.cos(2.0 * math.pi * j / n_prof)) + axial * (ry * math.sin(2.0 * math.pi * j / n_prof))) for j in range(n_prof)]
        rim_rings.append(ring)
    gc.loft_rings("GT_SteeringWheel_Rim", rim_rings, mats["mat_beluga"], col, closed_u=True, closed_v=True)

    rings_hub = []
    for dy, sx, sz in [
        (0.055, 0.052, 0.048),
        (0.025, 0.068, 0.060),
        (-0.005, 0.074, 0.066),
        (-0.024, 0.066, 0.058),
        (-0.032, 0.044, 0.038),
    ]:
        pts_h = [
            (-sx * 0.96, dy, sz * 0.85), (0.0, dy, sz * 1.02), (sx * 0.96, dy, sz * 0.85),
            (sx * 1.02, dy, 0.0), (sx * 0.72, dy, -sz * 0.95), (0.0, dy, -sz * 1.05),
            (-sx * 0.72, dy, -sz * 0.95), (-sx * 1.02, dy, 0.0),
        ]
        rings_hub.append([sw_mat @ Vector(p) for p in pts_h])
    hub_obj = gc.loft_rings("GT_SteeringWheel_AirbagBoss", rings_hub, mats["mat_beluga"], col, closed_u=True, cap_ends=True)
    gc.add_weighted_normal_or_bevel(hub_obj, subdiv=1)

    for idx, ang_d in enumerate([-8.0, 188.0, -58.0, -122.0]):
        a = math.radians(ang_d)
        d_vec = Vector((math.cos(a), 0.0, math.sin(a)))
        p0 = sw_mat @ (d_vec * 0.055 + Vector((0.0, 0.012, 0.0)))
        p1 = sw_mat @ (d_vec * 0.115 + Vector((0.0, 0.008, 0.0)))
        p2 = sw_mat @ (d_vec * (R_wheel - 0.008))
        gc.sweep_tube(f"GT_SteeringWheel_Spoke_{idx}", [p0, p1, p2],
                      gc.rounded_rect_profile(0.022 if idx < 2 else 0.017, 0.014, 0.007, 2),
                      mats["mat_beluga"], col)
        if idx < 2:
            pa = sw_mat @ (d_vec * 0.108 + Vector((0.0, -0.015, 0.0)))
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=pa, rotation=sw_rot)
            tp = bpy.context.active_object
            tp.name = f"GT_SteeringWheel_ThumbPod_{idx}"
            tp.scale = (0.042, 0.010, 0.024)
            bpy.ops.object.transform_apply(scale=True)
            gc.add_weighted_normal_or_bevel(tp, bevel_width=0.003, segments=2)
            gc.assign_mat(tp, mats["mat_alloy"])
            gc.link_obj(tp, col)

    # Steering column now slopes cleanly FORWARD & DOWN below the 4-gauge binnacle!
    col_pts = [
        sw_mat @ Vector((0.0, 0.045, 0.0)),
        sw_mat @ Vector((0.0, 0.165, -0.006)),
        sw_mat @ Vector((0.0, 0.305, -0.014)),
    ]
    gc.sweep_tube("GT_Steering_ColumnShroud", col_pts, gc.rounded_rect_profile(0.052, 0.048, 0.020, 3), mats["mat_dark_trim"], col)

    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        pad_pos = sw_mat @ Vector((side * 0.118, 0.074, 0.016))
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=pad_pos, rotation=sw_rot)
        pad = bpy.context.active_object
        pad.name = f"GT_ShiftPaddle_{tag}"
        pad.scale = (0.040, 0.007, 0.092)
        bpy.ops.object.transform_apply(scale=True)
        gc.add_weighted_normal_or_bevel(pad, bevel_width=0.0025, segments=2)
        gc.assign_mat(pad, mats["mat_alloy"])
        gc.link_obj(pad, col)

        st_p0 = sw_mat @ Vector((side * 0.046, 0.112, 0.012))
        st_p1 = sw_mat @ Vector((side * 0.160, 0.096, 0.036))
        gc.sweep_tube(f"GT_ColumnStalk_{tag}", [st_p0, st_p1], gc.circle_profile(0.0065, 0.0055, 8), mats["mat_dark_trim"], col)

    for pname, px, pw, ph in [("Footrest", 0.255, 0.068, 0.165), ("Brake", 0.415, 0.088, 0.068), ("Throttle", 0.545, 0.050, 0.145)]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, 1.965, 0.215), rotation=Euler((math.radians(-38.0), 0.0, 0.0), 'XYZ'))
        ped = bpy.context.active_object
        ped.name = f"GT_Pedal_{pname}"
        ped.scale = (pw, 0.012, ph)
        bpy.ops.object.transform_apply(scale=True)
        gc.add_weighted_normal_or_bevel(ped, bevel_width=0.003, segments=2)
        gc.assign_mat(ped, mats["mat_alloy"])
        gc.link_obj(ped, col)

    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 0.48, 1.80, 0.575))
        cf = bpy.context.active_object
        cf.name = f"GT_FootwellCove_{tag}"
        cf.scale = (0.28, 0.014, 0.008)
        bpy.ops.object.transform_apply(scale=True)
        gc.assign_mat(cf, mats["mat_cove"])
        gc.link_obj(cf, col)

    print("Pass 2 (v2) Polished Cockpit built! Objects:", len(bpy.data.collections[col].objects))


if __name__ == "__main__":
    build_cockpit()
