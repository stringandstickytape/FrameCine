"""Pass 2, modern saloon (saloon_2020s): the cockpit of a current four-door luxury saloon for the M1 Grand Tour
cabin, an alternative to pass2_cockpit.py on the same shell (pass1_shell.py, unchanged).

Right-hand drive like the first cabin (wheel at x = +0.44). Navy upper dash with a cream welt along its lip, a dark
gloss band across the dash holding the wide central screen and the hooded digital cluster, a bright-metal line
under the band that runs out into the doors and down the centre stack, round outer vents, a centre stack with a row
of keys, two tapered vents and the clock, cream lower dash, a three-spoke wheel with a round hub and a plain oval
boss, and a tall centre console with a stubby selector, knurled rotary controllers, a field of small keys, cup
holders and a navy armrest.

Blender materials -> the app's draw groups (pass4_saloon_export.py): mat_hide (cream leather) -> GT_mat_hide,
mat_navy (navy leather) -> GT_mat_soft_trim, mat_gloss and mat_dark_trim -> GT_mat_hard_trim, mat_chrome and
mat_alloy -> GT_mat_metal, mat_walnut -> GT_mat_walnut, mat_cove -> GT_mat_cove.

Writes the seven anchors the app reads into 05_Anchors: TachoPivot, SpeedoPivot, ClockAnchor, DashScreenAnchor,
and WindscreenAnchor, WiperLeftPivot, WiperRightPivot exactly where the first cabin's model has them.
The helpers here (materials, boxes, the diamond quilt) are shared with pass3_saloon_seats_doors.py."""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
import gt_common as gc

COL = "02_Cockpit_Dash"
ANCHOR_COL = "05_Anchors"
DRIVER_X = 0.44  # right-hand drive, as the first cabin

# Materials added to gt_common's set (pass4_saloon_export.py maps them to draw groups).
SALOON_MATS = {
    "mat_navy": {"color": (0.030, 0.040, 0.105, 1.0), "rough": 0.55, "metal": 0.0, "coat": 0.05},
    "mat_gloss": {"color": (0.008, 0.009, 0.012, 1.0), "rough": 0.05, "metal": 0.0, "coat": 1.0},
}


def saloon_materials():
    mats = gc.build_materials()
    for name, s in SALOON_MATS.items():
        mat = bpy.data.materials.get(name)
        if mat is None:
            mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is not None:
            gc._set_input(bsdf, ["Base Color"], s["color"])
            gc._set_input(bsdf, ["Roughness"], s["rough"])
            gc._set_input(bsdf, ["Metallic"], s["metal"])
            gc._set_input(bsdf, ["Coat Weight", "Clearcoat"], s["coat"])
        mat.diffuse_color = s["color"]
        mats[name] = mat
    return mats


# ---------------------------------------------------------------------------------------------------------------
# Small geometry helpers (shared with pass 3)
# ---------------------------------------------------------------------------------------------------------------

def frame(origin, tilt=0.0, yaw=0.0):
    """A local frame whose -Y faces the rear (towards the back seats) tilted up by tilt degrees (top leaning
    forward), then turned by yaw degrees about Z. Anchors use the same convention (glTF +Z = Blender local -Y)."""
    rot = Euler((-math.radians(tilt), 0.0, math.radians(yaw)), 'XYZ')
    return Matrix.Translation(Vector(origin)) @ rot.to_matrix().to_4x4(), rot


def mesh_obj(name, verts, faces, mat, col, smooth=True, face_dir=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    gc.assign_mat(obj, mat)
    if smooth:
        gc.set_smooth(obj)
    gc.link_obj(obj, col)
    if face_dir is not None:
        orient(obj, face_dir)
    return obj


def orient(obj, target_dir):
    """Flip an open sheet's faces if, on average, they face away from target_dir."""
    me = obj.data
    avg = Vector((0.0, 0.0, 0.0))
    for p in me.polygons:
        avg += p.normal * p.area
    if avg.dot(Vector(target_dir)) < 0.0:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.update()


def rbox(name, M, dx, dy, dz, r, mat, col, segs=2):
    """Box dx (local X) x dy (local Y) x dz (local Z), its four edges along local Y rounded by r, placed by M."""
    prof = gc.rounded_rect_profile(dx * 0.5, dz * 0.5, r, segs) if r > 0.0 else [
        (dx * 0.5, dz * 0.5), (-dx * 0.5, dz * 0.5), (-dx * 0.5, -dz * 0.5), (dx * 0.5, -dz * 0.5)]
    rings = []
    for yy in (-dy * 0.5, dy * 0.5):
        rings.append([M @ Vector((u, yy, v)) for (u, v) in prof])
    return gc.loft_rings(name, rings, mat, col, closed_u=True, cap_ends=True)


def box_at(name, loc, dx, dy, dz, mat, col, r=0.0, tilt=0.0, yaw=0.0, segs=2):
    M, _ = frame(loc, tilt, yaw)
    return rbox(name, M, dx, dy, dz, r, mat, col, segs)


def disc(name, M, radius, depth, mat, col, n=16, knurl=0.0, rz=None):
    """Cylinder along local -Y (facing the rear) from local y=0 out to y=-depth. knurl > 0 ridges the rim."""
    rings = []
    rz = radius if rz is None else rz
    for yy in (0.0, -depth):
        ring = []
        for i in range(n):
            a = 2.0 * math.pi * i / n
            k = 1.0 - (knurl if (i % 2) else 0.0)
            ring.append(M @ Vector((radius * k * math.cos(a), yy, rz * k * math.sin(a))))
        rings.append(ring)
    return gc.loft_rings(name, rings, mat, col, closed_u=True, cap_ends=True)


def flat_disc(name, centre, radius, mat, col, n=20, up=(0.0, 0.0, 1.0)):
    """One flat n-gon facing `up` (a cup holder's dark well seen from above)."""
    u = Vector(up).normalized()
    t1 = u.cross(Vector((0.0, 1.0, 0.0)) if abs(u.y) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
    t2 = u.cross(t1)
    c = Vector(centre)
    verts = [c + (t1 * math.cos(2.0 * math.pi * i / n) + t2 * math.sin(2.0 * math.pi * i / n)) * radius for i in range(n)]
    return mesh_obj(name, verts, [tuple(range(n))], mat, col, smooth=False, face_dir=u)


def ring_tube(name, M, rx, rz, tube_r, mat, col, n=20, m=6):
    """A thin closed tube (torus) of radii rx/rz in the local X-Z plane."""
    pts = [M @ Vector((rx * math.cos(2.0 * math.pi * i / n), 0.0, rz * math.sin(2.0 * math.pi * i / n))) for i in range(n)]
    return gc.sweep_tube(name, pts, gc.circle_profile(tube_r, tube_r, m), mat, col, closed_path=True, cap_ends=False,
                         up_hint=(M.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized())


def rrect_path(M, hw, hh, r, segs=3, skew=0.0):
    """Closed rounded-rectangle path in local X-Z; skew lowers the outer (+X) end's height (tapered vents)."""
    pts = []
    for (u, v) in gc.rounded_rect_profile(hw, hh, r, segs):
        t = (u + hw) / (2.0 * hw)
        pts.append(M @ Vector((u, 0.0, v * (1.0 - skew * t))))
    return pts


def quilt_sheet(name, surf, u0, u1, v_lo, v_hi, w, h, depth, mat, col, face_dir, nu=None, nv=None, lift=0.002,
                phase=(0.0, 0.0)):
    """Diamond-quilted sheet over a surface. surf(u, v) -> (point, outward normal) in metres. The sheet spans u0..u1
    and, at each u, v_lo(u)..v_hi(u) (callables or numbers). Diamonds are w wide (along u) and h tall (along v), puffed
    by depth; their seams sink to `lift` above the surface and the sheet's edges sink too. Each grid cell is split
    along its lower diagonal so the seams stay crisp."""
    vlo = v_lo if callable(v_lo) else (lambda u, _c=v_lo: _c)
    vhi = v_hi if callable(v_hi) else (lambda u, _c=v_hi: _c)
    if nu is None:
        nu = max(2, int(round((u1 - u0) / (w * 0.25))))
    if nv is None:
        span = max(vhi(u0) - vlo(u0), vhi(u1) - vlo(u1), vhi((u0 + u1) * 0.5) - vlo((u0 + u1) * 0.5))
        nv = max(2, int(round(span / (h * 0.25))))
    verts = []
    heights = []
    for i in range(nu + 1):
        u = u0 + (u1 - u0) * i / nu
        a, b = vlo(u), vhi(u)
        for j in range(nv + 1):
            v = a + (b - a) * j / nv
            p, n = surf(u, v)
            pu = (u + phase[0]) / (w * 0.5)
            pv = (v + phase[1]) / (h * 0.5)
            s = (pu + pv) * 0.5
            t = (pu - pv) * 0.5
            fs = s - math.floor(s + 0.5)
            ft = t - math.floor(t + 0.5)
            puff = max(0.0, math.cos(math.pi * fs) * math.cos(math.pi * ft)) ** 0.55
            # Sink the sheet's own edge so it tucks into the panel it sits on.
            edge = min(i, nu - i, j, nv - j)
            if edge == 0:
                puff = 0.0
            elif edge == 1:
                puff *= 0.55
            hgt = lift + depth * puff
            heights.append(hgt)
            verts.append(Vector(p) + Vector(n).normalized() * hgt)
    faces = []
    for i in range(nu):
        for j in range(nv):
            a = i * (nv + 1) + j
            b = (i + 1) * (nv + 1) + j
            c = b + 1
            d = a + 1
            if heights[a] + heights[c] <= heights[b] + heights[d]:
                faces.append((a, b, c))
                faces.append((a, c, d))
            else:
                faces.append((a, b, d))
                faces.append((b, c, d))
    return mesh_obj(name, verts, faces, mat, col, face_dir=face_dir)


def add_anchor(name, loc, rot_euler, col_name=ANCHOR_COL):
    emp = bpy.data.objects.new(name, None)
    emp.empty_display_type = 'ARROWS'
    emp.empty_display_size = 0.045
    emp.location = Vector(loc)
    emp.rotation_euler = rot_euler
    gc.link_obj(emp, col_name)
    return emp


# ---------------------------------------------------------------------------------------------------------------
# The dash's shared lines
# ---------------------------------------------------------------------------------------------------------------

def hood(x):
    """0..1 bump over the driver's cluster."""
    u = (x - DRIVER_X) / 0.235
    return 0.5 * (1.0 + math.cos(math.pi * u)) if abs(u) < 1.0 else 0.0


def dash_lip(x):
    """(y, z) of the top pad's rear lip: it sweeps forward towards the doors and back over the cluster."""
    ax = min(1.0, abs(x) / 0.875)
    hd = hood(x)
    y = 1.738 + 0.075 * ax ** 2 - 0.050 * hd
    z = 0.986 + 0.040 * hd - 0.014 * ax ** 2
    return y, z


BAND_TILT = 16.0       # the gloss band leans back this far from upright (top forward)
BAND_LO = 0.800        # the band's bottom edge (where the bright-metal line runs)
CT = 0.640             # the front console's top


def band_y(x, z):
    """The gloss band's face: just under the lip, leaning back."""
    y_l, z_l = dash_lip(x)
    z_top = z_l - 0.045
    return y_l + 0.034 + (z - z_top) * math.tan(math.radians(BAND_TILT))


def stack_y(z):
    """The centre stack's face below the band, leaning back further as it falls to the console."""
    y0 = band_y(0.0, BAND_LO)
    t = max(0.0, BAND_LO - z)
    return y0 - 0.36 * t - 0.25 * t * t


# ---------------------------------------------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------------------------------------------

# The app's windscreen glass (m1_grand_tour.gd: 1.60 m wide at the foot, 1.38 m at the head, 0.84 m up the slope,
# its edges bowed 5 cm nearer the cabin than its middle), placed on WindscreenAnchor.
WS_ORIGIN = Vector((0.0, 1.7799999713897705, 1.2024999856948853))
WS_ANGLE = 2.0 * math.atan2(0.3765706419944763, 0.9263880252838135)
WS_UP = Vector((0.0, -math.sin(WS_ANGLE), math.cos(WS_ANGLE)))
WS_IN = Vector((0.0, -math.cos(WS_ANGLE), -math.sin(WS_ANGLE)))     # towards the cabin


def glass_y(x, z):
    """y of the windscreen glass at (x, z), for keeping the dash behind it."""
    y = 2.0
    for _ in range(6):
        p = Vector((x, y, z)) - WS_ORIGIN
        v = max(-0.42, min(0.42, p.dot(WS_UP)))
        w = 1.60 + (1.38 - 1.60) * (v + 0.42) / 0.84
        e = max(-1.0, min(1.0, x / (w * 0.5)))
        gap = p.dot(WS_IN) - (e * e * 0.05 - 0.025)      # > 0: on the cabin side of the glass
        y -= gap / WS_IN.y
    return y


def _top_pad(mats):
    rings = []
    n_x = 41
    for i in range(n_x):
        x = -0.875 + 1.75 * i / (n_x - 1)
        ax = abs(x) / 0.875
        hd = hood(x)
        y_front = 2.095 - 0.012 * (1.0 - ax * ax)
        y_l, z_t = dash_lip(x)
        rings.append([
            (x, y_front, 0.905),
            (x, min(y_front - 0.035, glass_y(x, 0.958 + 0.010 * hd) - 0.012), 0.958 + 0.010 * hd),
            (x, min((y_front + y_l) * 0.5 + 0.03, glass_y(x, z_t + 0.012) - 0.015), z_t + 0.012),
            (x, y_l + 0.055, z_t + 0.007),
            (x, y_l + 0.010, z_t - 0.004),
            (x, y_l, z_t - 0.022),
            (x, y_l + 0.012, z_t - 0.040),
            (x, y_l + 0.090 + 0.03 * hd, z_t - 0.050 - 0.020 * hd),
            (x, y_front - 0.06, 0.888),
        ])
    gc.loft_rings("SAL_Dash_TopPad", rings, mats["mat_navy"], COL, closed_u=True, cap_ends=True)

    # Cream welt along the lip's underside.
    pts = []
    for i in range(33):
        x = -0.868 + 1.736 * i / 32
        y_l, z_t = dash_lip(x)
        pts.append(Vector((x, y_l + 0.004, z_t - 0.031)))
    gc.sweep_tube("SAL_Dash_Welt", pts, gc.circle_profile(0.0042, 0.0042, 6), mats["mat_hide"], COL)


def _gloss_band(mats):
    # A slab across the dash under the lip; the cluster, screen and vents sit on its face.
    rings = []
    n_x = 33
    for i in range(n_x):
        x = -0.855 + 1.71 * i / (n_x - 1)
        y_l, z_l = dash_lip(x)
        z_top = z_l - 0.045
        rings.append([
            (x, band_y(x, z_top) + 0.004, z_top + 0.012),
            (x, band_y(x, z_top), z_top),
            (x, band_y(x, BAND_LO), BAND_LO),
            (x, band_y(x, BAND_LO) + 0.07, BAND_LO - 0.01),
            (x, band_y(x, z_top) + 0.09, z_top + 0.010),
        ])
    gc.loft_rings("SAL_Dash_GlossBand", rings, mats["mat_gloss"], COL, closed_u=True, cap_ends=True)

    # Passenger-side veneer panel set in the band.
    rings = []
    for i in range(9):
        x = -0.80 + 0.50 * i / 8
        z_hi = dash_lip(x)[1] - 0.045 - 0.022
        z_lo = BAND_LO + 0.028
        rings.append([
            (x, band_y(x, z_hi) - 0.002, z_hi),
            (x, band_y(x, z_lo) - 0.002, z_lo),
            (x, band_y(x, z_lo) + 0.010, z_lo),
            (x, band_y(x, z_hi) + 0.010, z_hi),
        ])
    gc.loft_rings("SAL_Dash_PassengerVeneer", rings, mats["mat_walnut"], COL, closed_u=True, cap_ends=True)


def _bright_line(mats):
    """The bright-metal line under the gloss band, door to door, and the cove light under it."""
    pts = []
    for i in range(41):
        x = -0.872 + 1.744 * i / 40
        pts.append(Vector((x, band_y(x, BAND_LO) - 0.004, BAND_LO - 0.003)))
    gc.sweep_tube("SAL_Dash_BrightLine", pts, gc.rounded_rect_profile(0.0060, 0.0042, 0.002, 1), mats["mat_chrome"], COL)

    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        cpts = []
        for i in range(9):
            x = side * (0.27 + 0.60 * i / 8)
            cpts.append(Vector((x, band_y(x, BAND_LO) + 0.002, BAND_LO - 0.013)))
        gc.sweep_tube(f"SAL_Dash_Cove_{tag}", cpts, [(0.0025, 0.0016), (-0.0025, 0.0016), (-0.0025, -0.0016), (0.0025, -0.0016)],
                      mats["mat_cove"], COL)


def _cluster(mats):
    """Hooded digital cluster ahead of the wheel; the app's needles turn on TachoPivot and SpeedoPivot."""
    zc = 0.918
    y = band_y(DRIVER_X, zc) - 0.006
    M, rot = frame((DRIVER_X, y, zc), tilt=12.0)
    rbox("SAL_Cluster_Housing", M @ Matrix.Translation((0.0, 0.010, 0.0)), 0.330, 0.020, 0.132, 0.012, mats["mat_gloss"], COL)
    rbox("SAL_Cluster_Screen", M @ Matrix.Translation((0.0, -0.001, 0.0)), 0.306, 0.004, 0.112, 0.008, mats["mat_dial"], COL)
    n = (M.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized()
    for name, lx in (("Tacho", -0.098), ("Speedo", 0.098)):
        c = M @ Vector((lx, -0.004, 0.002))
        ring_tube(f"SAL_Cluster_{name}_Ring", Matrix.Translation(c) @ rot.to_matrix().to_4x4(), 0.047, 0.047, 0.0016,
                  mats["mat_chrome"], COL, n=24, m=4)
        add_anchor(f"{name}Pivot", c + n * 0.001, rot)


def _centre_screen(mats):
    """Wide central screen in the band. DashScreenAnchor sits on its glass, facing the cabin."""
    zc = 0.874
    tilt = BAND_TILT
    y = band_y(0.0, zc) - 0.007
    M, rot = frame((0.0, y, zc), tilt=tilt)
    rbox("SAL_Screen_Bezel", M @ Matrix.Translation((0.0, 0.004, 0.0)), 0.330, 0.012, 0.138, 0.010, mats["mat_gloss"], COL)
    rbox("SAL_Screen_Glass", M @ Matrix.Translation((0.0, -0.003, 0.0)), 0.312, 0.004, 0.122, 0.006, mats["mat_dial"], COL)
    n = (M.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized()
    add_anchor("DashScreenAnchor", M @ Vector((0.0, -0.0052, 0.0)), rot)
    # Preview of the app's DashScreen quad (0.156 x 0.088) in 06_Studio, which is never exported.
    old = bpy.data.objects.get("Ref_DashScreen")
    if old is not None:
        bpy.data.objects.remove(old, do_unlink=True)
    rbox("Ref_DashScreen", M @ Matrix.Translation((0.0, -0.0062, 0.0)), 0.156, 0.001, 0.088, 0.0, mats["mat_screen_ref"], "06_Studio")
    # A bright strip under the screen.
    pts = [M @ Vector((x, -0.003, -0.074)) for x in (-0.150, -0.05, 0.05, 0.150)]
    gc.sweep_tube("SAL_Screen_UnderStrip", pts, gc.rounded_rect_profile(0.004, 0.0025, 0.0015, 1), mats["mat_chrome"], COL)
    return n


def _vent_round(name, centre, normal, radius, mats):
    n = Vector(normal).normalized()
    q = n.to_track_quat('-Y', 'Z')
    M = Matrix.Translation(Vector(centre)) @ q.to_matrix().to_4x4()
    ring_tube(f"{name}_Ring", M @ Matrix.Translation((0.0, -0.004, 0.0)), radius, radius, radius * 0.13, mats["mat_chrome"], COL, n=20, m=6)
    disc(f"{name}_Barrel", M @ Matrix.Translation((0.0, 0.018, 0.0)), radius * 0.92, 0.018, mats["mat_dark_trim"], COL, n=16)
    for k, fz in enumerate((-0.45, 0.0, 0.45)):
        half = radius * 0.86 * math.sqrt(max(0.1, 1.0 - fz * fz))
        rbox(f"{name}_Vane_{k}", M @ Matrix.Translation((0.0, -0.002, fz * radius)), half * 2.0, 0.010, 0.0035, 0.0,
             mats["mat_chrome"] if k == 1 else mats["mat_dark_trim"], COL)
    disc(f"{name}_Pull", M @ Matrix.Translation((0.0, -0.002, 0.0)), radius * 0.20, 0.012, mats["mat_chrome"], COL, n=12)


def _outer_vents(mats):
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        x = side * 0.775
        zc = 0.885
        y = band_y(x, zc) - 0.010
        nrm = Vector((-side * 0.25, -math.cos(math.radians(BAND_TILT)), math.sin(math.radians(BAND_TILT))))
        _vent_round(f"SAL_Vent_Outer_{tag}", (x, y, zc), nrm, 0.040, mats)


def _centre_stack(mats):
    """Keys, two tapered vents with the clock between them, framed in bright metal, down to the console."""
    # Gloss stack face from the band down to the console.
    rings = []
    zs = [BAND_LO + 0.004, 0.77, 0.73, 0.69, 0.665, CT - 0.012]
    for z in zs:
        y = stack_y(z)
        hw = 0.192 - 0.25 * max(0.0, BAND_LO - z) * 0.2
        rings.append([(-hw, y + 0.05, z), (-hw, y, z), (0.0, y - 0.004, z), (hw, y, z), (hw, y + 0.05, z)])
    gc.loft_rings("SAL_Stack_Face", rings, mats["mat_gloss"], COL, closed_u=True, cap_ends=True)

    # Row of keys with a knob at each end.
    zk = 0.776
    tilt_k = math.degrees(math.atan(0.36))
    Mk, rk = frame((0.0, stack_y(zk) - 0.006, zk), tilt=tilt_k)
    for i in range(7):
        x = -0.105 + 0.035 * i
        rbox(f"SAL_Stack_Key_{i}", Mk @ Matrix.Translation((x, 0.0, 0.0)), 0.029, 0.007, 0.013, 0.003, mats["mat_dark_trim"], COL, segs=1)
    rbox("SAL_Stack_KeyStrip", Mk @ Matrix.Translation((0.0, 0.003, 0.0)), 0.26, 0.004, 0.022, 0.004, mats["mat_alloy"], COL, segs=1)
    for side in (-1.0, 1.0):
        disc(f"SAL_Stack_Knob_{'L' if side < 0 else 'R'}", Mk @ Matrix.Translation((side * 0.152, 0.0, 0.0)), 0.014, 0.016,
             mats["mat_chrome"], COL, n=20, knurl=0.06)

    # Tapered vents and the clock.
    zv = 0.705
    yv = stack_y(zv) - 0.004
    tilt_v = math.degrees(math.atan(0.36 + 0.5 * (BAND_LO - zv)))
    Mv, rv = frame((0.0, yv, zv), tilt=tilt_v)
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        Mside = Mv @ Matrix.Translation((side * 0.100, 0.0, 0.0)) @ Matrix.Scale(side, 4, Vector((1.0, 0.0, 0.0)))
        path = rrect_path(Mside, 0.064, 0.032, 0.012, segs=3, skew=0.35)
        if side < 0:
            path = list(reversed(path))
        nrm = (Mv.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized()
        gc.sweep_tube(f"SAL_Stack_Vent_{tag}_Frame", path, gc.circle_profile(0.0048, 0.0048, 6), mats["mat_chrome"], COL,
                      closed_path=True, cap_ends=False, up_hint=nrm)
        rbox(f"SAL_Stack_Vent_{tag}_Recess", Mv @ Matrix.Translation((side * 0.100, 0.006, -0.003)), 0.124, 0.010, 0.054, 0.010,
             mats["mat_dark_trim"], COL)
        for k in range(4):
            vz = -0.019 + 0.0125 * k
            rbox(f"SAL_Stack_Vent_{tag}_Vane_{k}", Mv @ Matrix.Translation((side * 0.098, -0.001, vz)), 0.112 - 0.012 * k * 0.5,
                 0.006, 0.0028, 0.0, mats["mat_chrome"], COL)
    # Clock: bright bezel, dark face; ClockAnchor on the face.
    Mc = Mv @ Matrix.Translation((0.0, -0.002, 0.0))
    ring_tube("SAL_Clock_Bezel", Mc, 0.031, 0.031, 0.0050, mats["mat_chrome"], COL, n=24, m=6)
    disc("SAL_Clock_Face", Mc @ Matrix.Translation((0.0, 0.006, 0.0)), 0.029, 0.006, mats["mat_dial"], COL, n=24)
    add_anchor("ClockAnchor", Mc @ Vector((0.0, -0.0005, 0.0)), rv)

    # Bright-metal frame down both sides of the stack and back along the console's top edges.
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        pts = []
        for z in (BAND_LO - 0.003, 0.76, 0.70, CT + 0.012):
            pts.append(Vector((side * 0.198, stack_y(z) - 0.002, z)))
        for y in (1.55, 1.36, 1.10, 0.98):
            pts.append(Vector((side * 0.170, y, CT + 0.004)))
        gc.sweep_tube(f"SAL_Stack_BrightSide_{tag}", pts, gc.rounded_rect_profile(0.0042, 0.0042, 0.002, 1), mats["mat_chrome"], COL)
        # Navy cheeks flanking the stack, flowing down into the console.
        rings = []
        for z in (BAND_LO + 0.004, 0.74, 0.68, 0.62, 0.56):
            y = stack_y(max(z, CT))
            x0 = side * 0.200
            x1 = side * 0.248
            rings.append([(x0, y, z), (x1, y + 0.008, z), (x1, y + 0.16, z), (x0, y + 0.16, z)])
        gc.loft_rings(f"SAL_Stack_Cheek_{tag}", rings, mats["mat_navy"], COL, closed_u=True, cap_ends=True)


def _lower_dash(mats):
    """Cream lower dash both sides of the stack (passenger fascia, driver's knee panel)."""
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        rings = []
        n = 15
        for i in range(n):
            x = side * (0.240 + 0.632 * i / (n - 1))
            yb = band_y(x, BAND_LO)
            rings.append([
                (x, yb + 0.012, BAND_LO - 0.006),
                (x, yb - 0.018, BAND_LO - 0.055),
                (x, yb - 0.022, 0.700),
                (x, yb + 0.010, 0.630),
                (x, yb + 0.100, 0.570),
                (x, 2.06, 0.550),
                (x, 2.06, BAND_LO - 0.006),
            ])
        gc.loft_rings(f"SAL_LowerDash_{tag}", rings, mats["mat_hide"], COL, closed_u=True, cap_ends=True)
        # Navy piping along its lower edge.
        pts = []
        for i in range(n):
            x = side * (0.240 + 0.632 * i / (n - 1))
            pts.append(Vector((x, band_y(x, BAND_LO) + 0.008, 0.632)))
        gc.sweep_tube(f"SAL_LowerDash_Piping_{tag}", pts, gc.circle_profile(0.0045, 0.0045, 6), mats["mat_navy"], COL)
    # Glovebox shut line and catch on the passenger side.
    box_at("SAL_Glovebox_Catch", (-0.54, band_y(-0.54, BAND_LO) - 0.024, 0.715), 0.075, 0.006, 0.012, mats["mat_chrome"], COL,
           r=0.004, tilt=6.0)
    # Footwell cove lights.
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        box_at(f"SAL_FootwellCove_{tag}", (side * 0.50, 1.86, 0.556), 0.30, 0.010, 0.006, mats["mat_cove"], COL)


def _wheel(mats):
    """Three-spoke wheel with a round hub and a plain oval boss."""
    c = Vector((DRIVER_X, 1.495, 0.892))
    rot = Euler((-math.radians(20.0), 0.0, 0.0), 'XYZ')
    M = Matrix.Translation(c) @ rot.to_matrix().to_4x4()
    R = 0.182
    n_seg, n_prof = 36, 10
    rings_c, rings_n = [], []
    for i in range(n_seg + 1):
        th = 2.0 * math.pi * i / n_seg
        radial = Vector((math.cos(th), 0.0, math.sin(th)))
        ring = []
        for j in range(n_prof):
            a = 2.0 * math.pi * j / n_prof
            p = Vector((R * math.cos(th), 0.0, R * math.sin(th))) + radial * (0.0165 * math.cos(a)) + Vector((0.0, 1.0, 0.0)) * (0.0195 * math.sin(a))
            ring.append(M @ p)
        rings_c.append(ring)
    # Navy upper arc (10 to 2 o'clock), cream elsewhere.
    top0, top1 = int(n_seg * 40 / 360), int(n_seg * 140 / 360)
    gc.loft_rings("SAL_Wheel_RimNavy", rings_c[top0:top1 + 1], mats["mat_navy"], COL, closed_u=True, cap_ends=True)
    gc.loft_rings("SAL_Wheel_RimCream", rings_c[top1:] + rings_c[1:top0 + 1], mats["mat_hide"], COL, closed_u=True, cap_ends=True)

    # Round hub (domed), plain oval boss.
    rings = []
    for dy, r in ((0.050, 0.050), (0.020, 0.072), (-0.008, 0.074), (-0.022, 0.066), (-0.030, 0.046), (-0.033, 0.020)):
        rings.append([M @ Vector((r * math.cos(2.0 * math.pi * k / 20), dy, r * math.sin(2.0 * math.pi * k / 20))) for k in range(20)])
    gc.loft_rings("SAL_Wheel_Hub", rings, mats["mat_hide"], COL, closed_u=True, cap_ends=True)
    Mb = M @ Matrix.Translation((0.0, -0.030, 0.0))
    disc("SAL_Wheel_Boss", Mb, 0.034, 0.006, mats["mat_chrome"], COL, n=20, rz=0.024)
    ring_tube("SAL_Wheel_HubRing", M @ Matrix.Translation((0.0, -0.012, 0.0)), 0.071, 0.071, 0.0025, mats["mat_chrome"], COL, n=24, m=4)

    # Spokes: left, right, bottom; switch pads on the side spokes.
    for k, ang in enumerate((180.0, 0.0, 270.0)):
        a = math.radians(ang)
        d = Vector((math.cos(a), 0.0, math.sin(a)))
        pts = [M @ (d * 0.060 + Vector((0.0, 0.010, 0.0))), M @ (d * 0.115 + Vector((0.0, 0.004, 0.0))), M @ (d * (R - 0.010))]
        wide = 0.030 if k < 2 else 0.020
        gc.sweep_tube(f"SAL_Wheel_Spoke_{k}", pts, gc.rounded_rect_profile(wide, 0.011, 0.006, 2), mats["mat_hide"], COL,
                      up_hint=(M.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized())
        if k < 2:
            Mp = M @ Matrix.Translation(d * 0.112 + Vector((0.0, -0.010, 0.0)))
            rbox(f"SAL_Wheel_SwitchPad_{k}", Mp, 0.056, 0.008, 0.040, 0.008, mats["mat_dark_trim"], COL)
            ring_tube(f"SAL_Wheel_PadRing_{k}", Mp @ Matrix.Translation((0.0, -0.004, 0.0)), 0.031, 0.023, 0.0016,
                      mats["mat_chrome"], COL, n=16, m=4)

    # Column shroud, stalks, paddles.
    cpts = [M @ Vector((0.0, 0.040, 0.0)), M @ Vector((0.0, 0.170, -0.008)), M @ Vector((0.0, 0.300, -0.016))]
    gc.sweep_tube("SAL_Column_Shroud", cpts, gc.rounded_rect_profile(0.048, 0.042, 0.018, 2), mats["mat_navy"], COL)
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        gc.sweep_tube(f"SAL_Column_Stalk_{tag}", [M @ Vector((side * 0.045, 0.110, 0.012)), M @ Vector((side * 0.150, 0.098, 0.030))],
                      gc.circle_profile(0.006, 0.005, 6), mats["mat_dark_trim"], COL)
        rbox(f"SAL_Wheel_Paddle_{tag}", M @ Matrix.Translation((side * 0.115, 0.062, 0.020)), 0.036, 0.006, 0.075, 0.010,
             mats["mat_alloy"], COL)

    for pname, px, pw, ph in (("Footrest", 0.255, 0.068, 0.165), ("Brake", 0.415, 0.088, 0.068), ("Throttle", 0.545, 0.050, 0.145)):
        box_at(f"SAL_Pedal_{pname}", (px, 1.965, 0.215), pw, 0.012, ph, mats["mat_alloy"], COL, r=0.004, tilt=-38.0)


def _console(mats):
    """Tall front centre console: navy sides, gloss top with bright rim, selector, rotary controllers, keys,
    cup holders and a navy armrest. Ends at y = 0.72, where pass 3's rear console takes over."""
    rings = []
    for y, hw, zt in ((1.69, 0.200, CT - 0.004), (1.60, 0.196, CT - 0.002), (1.45, 0.192, CT - 0.002), (1.25, 0.190, CT - 0.002),
                      (1.05, 0.188, CT - 0.004), (0.88, 0.186, CT - 0.010), (0.72, 0.184, CT - 0.016)):
        rings.append([
            (-hw + 0.012, y, 0.06), (-hw, y, 0.30), (-hw + 0.004, y, zt - 0.025), (-hw + 0.020, y, zt),
            (hw - 0.020, y, zt), (hw - 0.004, y, zt - 0.025), (hw, y, 0.30), (hw - 0.012, y, 0.06),
        ])
    gc.loft_rings("SAL_Console_Body", rings, mats["mat_navy"], COL, closed_u=True, cap_ends=True)

    # Gloss top plate with a bright rim (from the stack back to the cup holders).
    y0, y1 = 1.235, 1.660
    box_at("SAL_Console_TopPlate", (0.0, (y0 + y1) * 0.5, CT), 0.300, y1 - y0, 0.010, mats["mat_gloss"], COL, r=0.0)
    path = [Vector((x, y, CT + 0.007)) for (x, y) in (
        (-0.150, y0), (0.150, y0), (0.156, y0 + 0.01), (0.156, y1 - 0.01), (0.150, y1), (-0.150, y1), (-0.156, y1 - 0.01), (-0.156, y0 + 0.01))]
    gc.sweep_tube("SAL_Console_TopRim", path, gc.circle_profile(0.0038, 0.0038, 6), mats["mat_chrome"], COL, closed_path=True, cap_ends=False)

    # Stubby selector.
    rings = []
    for z, rx, ry in ((CT + 0.005, 0.030, 0.040), (CT + 0.036, 0.024, 0.034), (CT + 0.064, 0.022, 0.031), (CT + 0.080, 0.020, 0.028), (CT + 0.086, 0.012, 0.016)):
        rings.append([(rx * math.cos(2 * math.pi * k / 16), 1.505 + ry * math.sin(2 * math.pi * k / 16), z) for k in range(16)])
    gc.loft_rings("SAL_Console_Selector", rings[:3], mats["mat_chrome"], COL, closed_u=True, cap_ends=True)
    gc.loft_rings("SAL_Console_SelectorTop", rings[2:], mats["mat_dark_trim"], COL, closed_u=True, cap_ends=True)
    disc("SAL_Console_SelectorCollar", Matrix.Translation((0.0, 1.505, CT + 0.005)) @ Euler((math.radians(-90.0), 0.0, 0.0)).to_matrix().to_4x4(),
         0.036, 0.006, mats["mat_dark_trim"], COL, n=16, rz=0.048)

    # Knurled rotary controllers.
    up = Euler((math.radians(-90.0), 0.0, 0.0)).to_matrix().to_4x4()   # local -Y -> world +Z
    for name, (x, y, r, hgt) in {"Main": (0.0, 1.340, 0.027, 0.024), "L": (-0.095, 1.600, 0.017, 0.018),
                                 "R": (0.095, 1.600, 0.017, 0.018)}.items():
        Mr = Matrix.Translation((x, y, CT + 0.005)) @ up
        disc(f"SAL_Console_Rotary_{name}", Mr, r, hgt, mats["mat_chrome"], COL, n=24, knurl=0.05)
        disc(f"SAL_Console_RotaryCap_{name}", Mr @ Matrix.Translation((0.0, -hgt, 0.0)), r * 0.80, 0.003, mats["mat_dark_trim"], COL, n=16)

    # Field of small keys, each on a bright plate.
    keys = []
    for row, y in enumerate((1.585, 1.555, 1.420, 1.390, 1.290, 1.262)):
        for x in ((-0.115, -0.080, -0.045, 0.045, 0.080, 0.115) if row in (0, 1) else (-0.120, -0.085, 0.085, 0.120)):
            if row in (0, 1) and abs(x) > 0.07 and abs(y - 1.60) < 0.03:
                continue
            keys.append((x, y))
    for k, (x, y) in enumerate(keys):
        box_at(f"SAL_Console_KeyPlate_{k}", (x, y, CT + 0.007), 0.031, 0.024, 0.003, mats["mat_alloy"], COL)
        box_at(f"SAL_Console_Key_{k}", (x, y, CT + 0.011), 0.026, 0.019, 0.005, mats["mat_dark_trim"], COL)

    # Cup holders under a bright frame.
    box_at("SAL_Console_CupDeck", (0.0, 1.120, CT - 0.001), 0.300, 0.200, 0.012, mats["mat_gloss"], COL)
    path = [Vector((x, y, CT + 0.007)) for (x, y) in (
        (-0.140, 1.030), (0.140, 1.030), (0.146, 1.040), (0.146, 1.200), (0.140, 1.210), (-0.140, 1.210), (-0.146, 1.200), (-0.146, 1.040))]
    gc.sweep_tube("SAL_Console_CupRim", path, gc.circle_profile(0.0042, 0.0042, 6), mats["mat_chrome"], COL, closed_path=True, cap_ends=False)
    for side, tag in [(-1.0, "L"), (1.0, "R")]:
        flat_disc(f"SAL_Console_Cup_{tag}", (side * 0.066, 1.120, CT + 0.0062), 0.040, mats["mat_dark_trim"], COL)

    # Navy armrest.
    rings = []
    for y, h, w in ((1.010, 0.020, 0.150), (0.990, 0.050, 0.168), (0.930, 0.062, 0.172), (0.840, 0.062, 0.172),
                    (0.760, 0.056, 0.168), (0.735, 0.030, 0.160)):
        z0 = CT - 0.012
        rings.append([(-w, y, z0), (-w * 1.02, y, z0 + h * 0.6), (-w * 0.82, y, z0 + h), (0.0, y, z0 + h + 0.008),
                      (w * 0.82, y, z0 + h), (w * 1.02, y, z0 + h * 0.6), (w, y, z0)])
    gc.loft_rings("SAL_Console_Armrest", rings, mats["mat_navy"], COL, closed_u=True, cap_ends=True)


def _fixed_anchors():
    """Windscreen and wiper anchors exactly as in the first cabin's model (the app's glass and wipers fit them)."""
    rot = Euler((WS_ANGLE, 0.0, 0.0), 'XYZ')
    add_anchor("WindscreenAnchor", WS_ORIGIN, rot)
    add_anchor("WiperLeftPivot", (-0.3799999952316284, 2.0850000381469727, 0.925000011920929), rot)
    add_anchor("WiperRightPivot", (0.23999999463558197, 2.0850000381469727, 0.925000011920929), rot)


def build_cockpit():
    gc.clear_collection(COL)
    gc.clear_collection(ANCHOR_COL)
    mats = saloon_materials()
    _top_pad(mats)
    _gloss_band(mats)
    _bright_line(mats)
    _cluster(mats)
    _centre_screen(mats)
    _outer_vents(mats)
    _centre_stack(mats)
    _lower_dash(mats)
    _wheel(mats)
    _console(mats)
    _fixed_anchors()
    print("Pass 2 (saloon_2020s) cockpit built. Objects:", len(bpy.data.collections[COL].objects))


if __name__ == "__main__":
    build_cockpit()
