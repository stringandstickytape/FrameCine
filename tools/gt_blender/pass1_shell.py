"""Pass 1 (v2): Precision-matched 2004 British Grand Tourer greenhouse, curved dome roof,
slim raked A-pillars (~5 cm), slim B-pillars (~6 cm), swept C-pillars, true seamless
trapezoidal GT daylight opening (DLO) with rubber + chrome surround, continuous sculpted
body sides, long power-domed GT bonnet, aerodynamic wing mirrors & flush headliner fittings."""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
import gt_common as gc


# --- Master shared automotive hull curves (every piece derives from these exact functions!) ---
def belt_z(y: float) -> float:
    """Gently rising GT shoulder/beltline from nose (Y=3.7) through cabin (Y=2.1..-0.95)."""
    if y >= 2.10:
        t = min(1.0, (y - 2.10) / 1.64)
        return 0.905 - 0.115 * (t ** 1.45)
    t = max(0.0, min(1.0, (2.10 - y) / 3.15))
    return 0.905 + 0.085 * (t ** 1.15)


def body_half_w(y: float) -> float:
    """Exterior body half-width at beltline (~1.94 m wide 2004 GT saloon)."""
    if y >= 2.10:
        t = min(1.0, (y - 2.10) / 1.64)
        return 0.945 - 0.105 * (t ** 1.55)
    elif y >= -0.60:
        t = (2.10 - y) / 2.70
        return 0.945 + 0.028 * math.sin(t * math.pi) + 0.014 * (t ** 2)
    else:
        t = min(1.0, (-0.60 - y) / 1.10)
        return 0.960 - 0.065 * (t ** 1.35)


def roof_center_z(y: float) -> float:
    """Exterior roof crown along Y = [-0.52 .. +1.52]."""
    t = (y - 0.48) / 1.04
    return 1.570 - 0.082 * (t * t)


def cantrail_x(y: float) -> float:
    """Exterior roof side rail half-width (graceful automotive tumblehome)."""
    t = (y - 0.48) / 1.04
    return 0.742 - 0.044 * (t * t)


def cantrail_z(y: float) -> float:
    """Exterior roof side rail height (4.8 cm lower than crown for real curved dome roof)."""
    return roof_center_z(y) - 0.048


def roof_ext_z(x: float, y: float) -> float:
    cx = max(cantrail_x(y), 0.1)
    u = max(-1.0, min(1.0, x / cx))
    dome = max(0.0, 1.0 - u * u)
    return cantrail_z(y) + (roof_center_z(y) - cantrail_z(y)) * (dome ** 0.82)


def headliner_z(x: float, y: float) -> float:
    """Interior Alcantara headliner surface strictly 3.8 cm below exterior painted roof."""
    return roof_ext_z(x, y) - 0.038


def apillar_pt(side: float, s: float) -> Vector:
    """Exact shared A-pillar spine from base at cowl (s=0) to front roof corner (s=1)."""
    p0 = Vector((side * (body_half_w(2.06) - 0.055), 2.06, belt_z(2.06)))
    p1 = Vector((side * 0.850, 1.88, 1.13))
    p2 = Vector((side * 0.780, 1.68, 1.36))
    p3 = Vector((side * cantrail_x(1.48), 1.48, cantrail_z(1.48)))
    mt = 1.0 - s
    return (mt**3) * p0 + 3 * (mt**2) * s * p1 + 3 * mt * (s**2) * p2 + (s**3) * p3


def cpillar_front_pt(side: float, s: float) -> Vector:
    """Exact shared C-pillar front (DLO rear) spine from rear roof corner (s=0) down to rear beltline (s=1)."""
    p0 = Vector((side * cantrail_x(-0.44), -0.44, cantrail_z(-0.44)))
    p1 = Vector((side * 0.775, -0.54, 1.36))
    p2 = Vector((side * 0.845, -0.66, 1.16))
    p3 = Vector((side * (body_half_w(-0.76) - 0.055), -0.76, belt_z(-0.76)))
    mt = 1.0 - s
    return (mt**3) * p0 + 3 * (mt**2) * s * p1 + 3 * mt * (s**2) * p2 + (s**3) * p3


def cpillar_rear_pt(side: float, s: float) -> Vector:
    """Exact shared C-pillar rear (back glass edge) spine from rear roof corner (s=0) to rear deck (s=1)."""
    p0 = Vector((side * cantrail_x(-0.50), -0.50, cantrail_z(-0.50)))
    p1 = Vector((side * 0.785, -0.70, 1.36))
    p2 = Vector((side * 0.855, -0.92, 1.17))
    p3 = Vector((side * (body_half_w(-1.12) - 0.055), -1.12, belt_z(-1.12)))
    mt = 1.0 - s
    return (mt**3) * p0 + 3 * (mt**2) * s * p1 + 3 * mt * (s**2) * p2 + (s**3) * p3


def ensure_normal_direction(obj, target_dir: Vector):
    """Flip mesh normals if average face normal points opposite to target_dir."""
    me = obj.data
    if not me.polygons:
        return
    avg = Vector((0.0, 0.0, 0.0))
    for p in me.polygons:
        avg += p.normal
    if avg.dot(target_dir) < 0.0:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        gc.set_smooth(obj)


def build_shell():
    gc.clear_collection("01_Shell_Greenhouse")
    mats = gc.build_materials()
    col = "01_Shell_Greenhouse"

    # 1. FLOORPAN & CARPET TUB (with front toeboard & central tunnel)
    rings_floor = []
    ys_floor = [-1.05, -0.50, 0.0, 0.55, 1.10, 1.65, 2.08]
    for y in ys_floor:
        hw = body_half_w(y) - 0.03
        z_fl = 0.0 if y < 1.82 else 0.14
        z_sill = 0.16
        rings_floor.append([
            (-hw, y, z_sill),
            (-hw + 0.10, y, z_fl),
            (-0.18, y, z_fl),
            (-0.13, y, z_fl + 0.12),
            (0.13, y, z_fl + 0.12),
            (0.18, y, z_fl),
            (hw - 0.10, y, z_fl),
            (hw, y, z_sill),
        ])
    fl_obj = gc.loft_rings("GT_Floorpan_Carpet", rings_floor, mats["mat_carpet"], col)
    ensure_normal_direction(fl_obj, Vector((0, 0, 1)))

    # 2. CONTINUOUS SCULPTED LOWER BODY SIDES + FRONT FENDERS + REAR HAUNCHES (Y = -1.35 .. +3.72!)
    ys_body = [-1.35, -1.05, -0.65, -0.10, 0.55, 1.25, 1.85, 2.12, 2.55, 3.05, 3.48, 3.72]
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        rings_side = []
        for y in ys_body:
            hw = body_half_w(y)
            bz = belt_z(y)
            # Smooth sculptural tumblehome & haunch flare from rocker sill up to beltline shoulder
            pts = [
                (side * (hw - 0.11), y, 0.02),
                (side * (hw - 0.02), y, 0.10),
                (side * (hw + 0.015), y, 0.42),
                (side * (hw + 0.012), y, 0.72),
                (side * (hw - 0.022), y, bz - 0.005),
                (side * (hw - 0.068), y, bz),
                (side * (hw - 0.095), y, bz - 0.035),
                (side * (hw - 0.110), y, 0.65),
                (side * (hw - 0.105), y, 0.14),
            ]
            if side < 0:
                pts = list(reversed(pts))
            rings_side.append(pts)
        gc.loft_rings(f"GT_BodySide_{tag}", rings_side, mats["mat_paint"], col, closed_u=True, cap_ends=True)

    # 3. CLOSED CURVED DOME ROOF SHELL (Exterior painted roof + interior cream Alcantara headliner!)
    ys_roof = [-0.50, -0.36, -0.14, 0.15, 0.48, 0.82, 1.14, 1.38, 1.50]
    rings_roof_ext = []
    rings_roof_int = []
    for y in ys_roof:
        cx = cantrail_x(y)
        ext_r = []
        int_r = []
        for k in range(15):
            u = -1.0 + 2.0 * (k / 14.0)
            x = cx * u
            z_e = roof_ext_z(x, y)
            z_i = headliner_z(x, y)
            # Slight wrap around cantrail edge so roof & headliner meet seamlessly
            ext_r.append((x, y, z_e))
            int_r.append((x * 0.985, y, z_i))
        rings_roof_ext.append(ext_r)
        rings_roof_int.append(int_r)
    roof_ext = gc.loft_rings("GT_Roof_Exterior", rings_roof_ext, mats["mat_paint"], col)
    ensure_normal_direction(roof_ext, Vector((0, 0, 1)))
    roof_int = gc.loft_rings("GT_Headliner", rings_roof_int, mats["mat_headliner"], col)
    ensure_normal_direction(roof_int, Vector((0, 0, -1)))

    # Smooth curved front & rear roof header trim closing front & rear roof lips cleanly
    for y_h, name_h, curve_y in [(1.49, "GT_Header_Front", 0.035), (-0.49, "GT_Header_Rear", -0.030)]:
        hpts = []
        cx = cantrail_x(y_h)
        for k in range(15):
            u = -1.0 + 2.0 * (k / 14.0)
            x = cx * u
            y_p = y_h + curve_y * (1.0 - u * u)
            z_p = (roof_ext_z(x, y_h) + headliner_z(x, y_h)) * 0.5
            hpts.append(Vector((x, y_p, z_p)))
        gc.sweep_tube(name_h, hpts, gc.rounded_rect_profile(0.022, 0.026, 0.010, 2), mats["mat_headliner"], col)
        # Exterior painted roof lip over header
        hpts_e = [p + Vector((0.0, 0.012 if curve_y > 0 else -0.012, 0.010)) for p in hpts]
        gc.sweep_tube(f"{name_h}_Ext", hpts_e, gc.rounded_rect_profile(0.016, 0.012, 0.005, 2), mats["mat_paint"], col)

    # 4. SLIM RAKED A-PILLARS (~5 cm), SLIM B-PILLARS (~6 cm), SWEPT C-PILLARS & EXACT SEAMLESS DLO!
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        # A-pillar (exact shared spine!)
        ap_pts = [apillar_pt(side, i / 12.0) for i in range(13)]
        # Slim Alcantara interior pillar lining (inboard & slightly aft)
        ap_int = [p + Vector((-side * 0.012, -0.010, -0.008)) for p in ap_pts]
        gc.sweep_tube(f"GT_APillar_Int_{tag}", ap_int, gc.rounded_rect_profile(0.022, 0.024, 0.010, 2), mats["mat_headliner"], col)
        # Sleek painted exterior A-pillar body structure (flush with roof & cowl)
        ap_ext = [p + Vector((side * 0.006, 0.010, 0.006)) for p in ap_pts]
        gc.sweep_tube(f"GT_APillar_Ext_{tag}", ap_ext, gc.rounded_rect_profile(0.018, 0.022, 0.008, 2), mats["mat_paint"], col)

        # Roof side cantrail beam joining roof exterior & headliner seamlessly right above the DLO!
        cant_pts = []
        for i in range(15):
            y = 1.48 + (-0.44 - 1.48) * (i / 14.0)
            cant_pts.append(Vector((side * cantrail_x(y), y, cantrail_z(y))))
        cant_int = [p + Vector((-side * 0.014, 0.0, -0.020)) for p in cant_pts]
        gc.sweep_tube(f"GT_Cantrail_Int_{tag}", cant_int, gc.rounded_rect_profile(0.022, 0.022, 0.010, 2), mats["mat_headliner"], col)
        cant_ext = [p + Vector((side * 0.002, 0.0, -0.005)) for p in cant_pts]
        gc.sweep_tube(f"GT_Cantrail_Ext_{tag}", cant_ext, gc.rounded_rect_profile(0.018, 0.016, 0.007, 2), mats["mat_paint"], col)

        # Slim angled B-pillar (~6.0 cm wide) aligned flush alongside the 20cm-aft reclined front seatbacks (Y = 0.68 -> 0.60)!
        bp_pts = gc.cubic_bezier(
            (side * (body_half_w(0.68) - 0.055), 0.68, belt_z(0.68) - 0.01),
            (side * 0.855, 0.66, 1.13),
            (side * 0.800, 0.63, 1.33),
            (side * (cantrail_x(0.60) - 0.004), 0.60, cantrail_z(0.60) - 0.015),
            10,
        )
        gc.sweep_tube(f"GT_BPillar_Int_{tag}", [p + Vector((-side * 0.010, 0.0, 0.0)) for p in bp_pts],
                      gc.rounded_rect_profile(0.028, 0.022, 0.009, 2), mats["mat_beluga"], col)
        gc.sweep_tube(f"GT_BPillar_Ext_{tag}", [p + Vector((side * 0.010, 0.0, 0.0)) for p in bp_pts],
                      gc.rounded_rect_profile(0.028, 0.008, 0.004, 2), mats["mat_dark_trim"], col)

        # Sculpted swept C-pillar sail panel seamlessly uniting rear roof cantrail, DLO rear & back glass!
        rings_cp_ext = []
        rings_cp_int = []
        for k in range(13):
            s = k / 12.0
            pf = cpillar_front_pt(side, s)
            pr = cpillar_rear_pt(side, s)
            pm = (pf + pr) * 0.5 + Vector((side * 0.016, 0.0, 0.006))
            # Outer painted skin
            re = [pf, pm, pr]
            # Inner Alcantara sail panel (offset inboard ~4.8 cm)
            in_off = Vector((-side * 0.048, 0.0, -0.012))
            ri = [pf + in_off, pm + in_off, pr + in_off]
            ring_closed = [pf, pm, pr, pr + in_off, pm + in_off, pf + in_off]
            if side < 0:
                re = list(reversed(re))
                ring_closed = list(reversed(ring_closed))
            rings_cp_ext.append(re)
            rings_cp_int.append(ring_closed)
        gc.loft_rings(f"GT_CPillar_Core_{tag}", rings_cp_int, mats["mat_headliner"], col, closed_u=True, cap_ends=True)
        cp_ext = gc.loft_rings(f"GT_CPillar_Ext_{tag}", rings_cp_ext, mats["mat_paint"], col)
        ensure_normal_direction(cp_ext, Vector((side, -0.35, 0.35)))

        # EXACT SEAMLESS TRAPEZOIDAL GT DAYLIGHT OPENING (DLO) — ZERO GAPS, ZERO FLOATING ARCHES!
        # Perimeter: A-pillar inner edge (up) -> Cantrail bottom edge (aft) -> C-pillar front edge (down) -> Beltline (forward)
        dlo_pts = []
        # 1) Up along A-pillar
        for i in range(11):
            s = i / 10.0
            dlo_pts.append(apillar_pt(side, s) + Vector((0.0, -0.014, -0.018)))
        # 2) Back along roof cantrail (hugging the roof beam tightly!)
        for i in range(1, 13):
            y = 1.48 + (-0.44 - 1.48) * (i / 12.0)
            dlo_pts.append(Vector((side * (cantrail_x(y) - 0.002), y, cantrail_z(y) - 0.026)))
        # 3) Down along C-pillar front edge
        for i in range(1, 11):
            s = i / 10.0
            dlo_pts.append(cpillar_front_pt(side, s) + Vector((0.0, 0.012, -0.016)))
        # 4) Forward along straight gently-falling GT beltline
        for i in range(1, 14):
            y = -0.76 + (2.06 - (-0.76)) * (i / 14.0)
            dlo_pts.append(Vector((side * (body_half_w(y) - 0.052), y, belt_z(y) + 0.004)))

        gc.sweep_tube(f"GT_DLO_Rubber_{tag}", dlo_pts, gc.circle_profile(0.011, 0.009, 8),
                      mats["mat_dark_trim"], col, closed_path=True, cap_ends=False)
        dlo_chrome = [p + Vector((side * 0.010, 0.0, 0.002)) for p in dlo_pts]
        gc.sweep_tube(f"GT_DLO_Chrome_{tag}", dlo_chrome, gc.circle_profile(0.0075, 0.0065, 8),
                      mats["mat_chrome"], col, closed_path=True, cap_ends=False)

    # 5. REAR PARCEL SHELF, REAR DECK & BOOT LID (strictly aft of rear bench backrest Y=-0.49!)
    rings_parcel = []
    for y in [-1.14, -0.92, -0.68, -0.49]:
        hw = body_half_w(y) - 0.10
        z_top = belt_z(y) - 0.036
        rings_parcel.append([
            (-hw, y, 0.12),
            (-hw, y, z_top),
            (-0.45, y, z_top + 0.012),
            (0.0, y, z_top + 0.016),
            (0.45, y, z_top + 0.012),
            (hw, y, z_top),
            (hw, y, 0.12),
        ])
    gc.loft_rings("GT_RearParcelShelf", rings_parcel, mats["mat_beluga"], col, closed_u=True, cap_ends=True)

    # Exterior painted rear deck / boot transition behind back glass (Y = -1.10 .. -1.42)
    rings_boot = []
    for y in [-1.10, -1.26, -1.42]:
        hw = body_half_w(y) - 0.03
        bz = belt_z(y)
        r = []
        for k in range(13):
            u = -1.0 + 2.0 * (k / 12.0)
            r.append((hw * u, y, bz + 0.025 * (1.0 - u*u) - 0.02 * ((-1.10 - y) / 0.32)))
        rings_boot.append(r)
    boot_obj = gc.loft_rings("GT_RearDeck", rings_boot, mats["mat_paint"], col)
    ensure_normal_direction(boot_obj, Vector((0, 0, 1)))

    # Rear glass dark rubber surround tracing exact C-pillar rear edges!
    rg_pts = []
    for i in range(9):
        rg_pts.append(cpillar_rear_pt(-1.0, 1.0 - i / 8.0))
    for k in range(1, 8):
        u = -1.0 + 2.0 * (k / 8.0)
        x = cantrail_x(-0.50) * u
        rg_pts.append(Vector((x, -0.50 - 0.025 * (1.0 - u*u), cantrail_z(-0.50) + (roof_center_z(-0.50) - cantrail_z(-0.50)) * ((1.0 - u*u)**0.82) - 0.015)))
    for i in range(9):
        rg_pts.append(cpillar_rear_pt(1.0, i / 8.0))
    for k in range(1, 8):
        u = 1.0 - 2.0 * (k / 8.0)
        x = (body_half_w(-1.12) - 0.055) * u
        rg_pts.append(Vector((x, -1.12 - 0.02 * (1.0 - u*u), belt_z(-1.12) + 0.01 * (1.0 - u*u))))
    gc.sweep_tube("GT_RearGlass_Trim", rg_pts, gc.circle_profile(0.013, 0.011, 8),
                  mats["mat_dark_trim"], col, closed_path=True, cap_ends=False)

    # 6. LONG SCULPTED 2004 GT BONNET, WIPER COWL & MUSCULAR FRONT WINGS!
    rings_cowl = []
    for y in [2.02, 2.12, 2.24]:
        hw = body_half_w(y) - 0.035
        z_base = belt_z(y) - 0.022
        r = []
        for k in range(15):
            u = -1.0 + 2.0 * (k / 14.0)
            r.append((hw * u, y, z_base + 0.032 * (1.0 - u*u)))
        rings_cowl.append(r)
    cowl_obj = gc.loft_rings("GT_WiperCowl", rings_cowl, mats["mat_dark_trim"], col)
    ensure_normal_direction(cowl_obj, Vector((0, 0, 1)))

    ys_bonnet = [2.22, 2.48, 2.78, 3.08, 3.38, 3.60, 3.74]
    rings_bonnet = []
    for y in ys_bonnet:
        t = (y - 2.22) / (3.74 - 2.22)
        hw = body_half_w(y) - 0.018
        bz = belt_z(y)
        r = []
        for k in range(23):
            u = -1.0 + 2.0 * (k / 22.0)
            au = abs(u)
            centre_bulge = 0.048 * math.exp(-((au / 0.36) ** 2)) * (1.0 - 0.22 * t)
            fender_haunch = 0.028 * math.exp(-(((au - 0.78) / 0.14) ** 2)) * (1.0 - 0.32 * t)
            side_roll = -0.055 * max(0.0, (au - 0.86) / 0.14) ** 1.8
            nose_roll = -0.075 * (t ** 4.0)
            r.append((hw * u, y, bz + centre_bulge + fender_haunch + side_roll + nose_roll))
        rings_bonnet.append(r)
    bon_obj = gc.loft_rings("GT_Bonnet_And_Fenders", rings_bonnet, mats["mat_paint"], col)
    ensure_normal_direction(bon_obj, Vector((0, 0, 1)))

    # Crisp subtle chrome bonnet power-dome crease lines
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        cpts = []
        for k in range(10):
            t = k / 9.0
            y = 2.26 + t * 1.36
            u = side * (0.41 - 0.06 * t)
            hw = body_half_w(y) - 0.018
            z = belt_z(y) + 0.046 * math.exp(-((abs(u) / 0.36) ** 2)) * (1.0 - 0.22 * t) + 0.003
            cpts.append(Vector((hw * u, y, z)))
        gc.sweep_tube(f"GT_BonnetCrease_{tag}", cpts, gc.circle_profile(0.004, 0.0025, 6), mats["mat_chrome"], col)

    # Front bulkhead / firewall closing the footwell completely behind dash (facing -Y into cabin!)
    bm = bmesh.new()
    bm.faces.new([
        bm.verts.new((-0.90, 2.12, 0.02)),
        bm.verts.new((-0.90, 2.12, 0.94)),
        bm.verts.new((0.90, 2.12, 0.94)),
        bm.verts.new((0.90, 2.12, 0.02)),
    ])
    me = bpy.data.meshes.new("GT_Firewall")
    bm.to_mesh(me)
    bm.free()
    fw = bpy.data.objects.new("GT_Firewall", me)
    ensure_normal_direction(fw, Vector((0, -1, 0)))
    gc.assign_mat(fw, mats["mat_carpet"])
    gc.link_obj(fw, col)

    # 7. AERODYNAMIC WING MIRRORS + COMPACT INTERIOR REAR-VIEW MIRROR + FLUSH HEADLINER FITTINGS!
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        stalk_pts = [
            Vector((side * 0.905, 1.72, belt_z(1.72) - 0.01)),
            Vector((side * 0.995, 1.705, belt_z(1.72) + 0.042)),
            Vector((side * 1.075, 1.685, belt_z(1.72) + 0.082)),
        ]
        gc.sweep_tube(f"GT_WingMirror_Stalk_{tag}", stalk_pts, gc.rounded_rect_profile(0.022, 0.010, 0.005, 2), mats["mat_dark_trim"], col)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=1.0, location=(side * 1.115, 1.685, belt_z(1.72) + 0.098))
        mh = bpy.context.active_object
        mh.name = f"GT_WingMirror_Cap_{tag}"
        mh.scale = (0.102, 0.066, 0.060)
        mh.rotation_euler = Euler((0.0, 0.0, side * math.radians(-10.0)), 'XYZ')
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        gc.assign_mat(mh, mats["mat_paint"])
        gc.set_smooth(mh)
        gc.link_obj(mh, col)
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.0, depth=0.007, location=(side * 1.120, 1.628, belt_z(1.72) + 0.098))
        mg = bpy.context.active_object
        mg.name = f"GT_WingMirror_Glass_{tag}"
        mg.scale = (0.085, 0.046, 1.0)
        mg.rotation_euler = Euler((math.radians(90.0), 0.0, side * math.radians(-12.0)), 'XYZ')
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        gc.assign_mat(mg, mats["mat_mirror"])
        gc.link_obj(mg, col)

    # Interior mirror strictly hanging BELOW front headliner!
    hz_mir = headliner_z(0.0, 1.48)
    im_stalk = [Vector((0.0, 1.49, hz_mir - 0.005)), Vector((0.0, 1.54, hz_mir - 0.055)), Vector((0.0, 1.53, hz_mir - 0.100))]
    gc.sweep_tube("GT_IntMirror_Stalk", im_stalk, gc.circle_profile(0.0075, 0.0075, 8), mats["mat_dark_trim"], col)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.525, hz_mir - 0.115))
    imh = bpy.context.active_object
    imh.name = "GT_IntMirror_Housing"
    imh.scale = (0.205, 0.034, 0.052)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(imh, bevel_width=0.011, segments=3)
    gc.assign_mat(imh, mats["mat_dark_trim"])
    gc.link_obj(imh, col)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.507, hz_mir - 0.115))
    img = bpy.context.active_object
    img.name = "GT_IntMirror_Glass"
    img.scale = (0.190, 0.004, 0.041)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(img, mats["mat_mirror"])
    gc.link_obj(img, col)

    # Sun visors strictly flush UNDER headliner (NEVER poking through painted roof!)
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        z_sv = headliner_z(side * 0.34, 1.36) - 0.014
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 0.34, 1.36, z_sv))
        sv = bpy.context.active_object
        sv.name = f"GT_SunVisor_{tag}"
        sv.scale = (0.33, 0.135, 0.014)
        sv.rotation_euler = Euler((math.radians(-7.5), side * math.radians(5.0), 0.0), 'XYZ')
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        gc.add_weighted_normal_or_bevel(sv, bevel_width=0.005, segments=2)
        gc.assign_mat(sv, mats["mat_headliner"])
        gc.link_obj(sv, col)

    # Front overhead dome console strictly flush UNDER headliner!
    z_oc = headliner_z(0.0, 1.32) - 0.012
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.32, z_oc))
    dc = bpy.context.active_object
    dc.name = "GT_OverheadConsole_Front"
    dc.scale = (0.185, 0.145, 0.020)
    dc.rotation_euler = Euler((math.radians(-6.0), 0.0, 0.0), 'XYZ')
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    gc.add_weighted_normal_or_bevel(dc, bevel_width=0.007, segments=3)
    gc.assign_mat(dc, mats["mat_dark_trim"])
    gc.link_obj(dc, col)
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.018, depth=0.006, location=(side * 0.044, 1.32, z_oc - 0.010))
        dl = bpy.context.active_object
        dl.name = f"GT_DomeLens_F_{tag}"
        gc.assign_mat(dl, mats["mat_dome"])
        gc.link_obj(dl, col)

    # Rear courtesy lamp console strictly flush UNDER headliner!
    z_ocr = headliner_z(0.0, 0.18) - 0.010
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.18, z_ocr))
    dcr = bpy.context.active_object
    dcr.name = "GT_OverheadConsole_Rear"
    dcr.scale = (0.155, 0.095, 0.016)
    bpy.ops.object.transform_apply(scale=True)
    gc.add_weighted_normal_or_bevel(dcr, bevel_width=0.005, segments=2)
    gc.assign_mat(dcr, mats["mat_dark_trim"])
    gc.link_obj(dcr, col)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.18, z_ocr - 0.008))
    dlr = bpy.context.active_object
    dlr.name = "GT_DomeLens_Rear"
    dlr.scale = (0.105, 0.038, 0.005)
    bpy.ops.object.transform_apply(scale=True)
    gc.assign_mat(dlr, mats["mat_dome"])
    gc.link_obj(dlr, col)

    # Curved roof grab handles centred neatly over front (Y=1.08) and rear (Y=0.06) doors!
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        for y_mid, gtag in [(1.08, "F"), (0.06, "R")]:
            x_g = side * (cantrail_x(y_mid) - 0.045)
            z_g = headliner_z(x_g, y_mid) - 0.018
            gpts = [
                Vector((x_g + side * 0.016, y_mid - 0.085, z_g + 0.010)),
                Vector((x_g - side * 0.012, y_mid - 0.045, z_g - 0.012)),
                Vector((x_g - side * 0.012, y_mid + 0.045, z_g - 0.012)),
                Vector((x_g + side * 0.016, y_mid + 0.085, z_g + 0.010)),
            ]
            gc.sweep_tube(f"GT_GrabHandle_{gtag}_{tag}", gpts, gc.circle_profile(0.0075, 0.006, 8), mats["mat_headliner"], col)

    print("Pass 1 (v2) Shell & Greenhouse rebuilt cleanly! Objects:", len(bpy.data.collections[col].objects))


if __name__ == "__main__":
    gc.setup_studio()
    build_shell()
