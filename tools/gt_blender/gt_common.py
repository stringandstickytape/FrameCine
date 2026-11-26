"""Shared utilities, constants, materials, studio lighting and cameras for the 2004 British GT interior."""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

# Exact shared coordinate contract (Blender Z-up, +Y forward -> glTF maps (X,Y,Z) to Godot (X,Z,-Y))
SEAT_EYES = [
    Vector((-0.44, 0.0, 1.20)),
    Vector((0.00, 0.0, 1.20)),
    Vector((0.44, 0.0, 1.20)),
]
SCREEN_CENTER = Vector((0.0, 0.61, 0.99))
SCREEN_W = 0.48
SCREEN_H = 0.27


def get_or_create_collection(name: str):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def clear_collection(name: str):
    if name not in bpy.data.collections:
        return
    col = bpy.data.collections[name]
    for obj in list(col.objects):
        bpy.data.objects.remove(obj, do_unlink=True)


def link_obj(obj, col_name: str):
    col = get_or_create_collection(col_name)
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj


def set_smooth(obj):
    if obj.type != 'MESH' or not obj.data:
        return
    mesh = obj.data
    n = len(mesh.polygons)
    if n > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * n)
    mesh.update()


def add_weighted_normal_or_bevel(obj, bevel_width=0.0, segments=2, subdiv=0):
    if bevel_width > 0.0:
        bev = obj.modifiers.new("Bevel", "BEVEL")
        bev.width = bevel_width
        bev.segments = segments
        bev.limit_method = 'ANGLE'
        bev.angle_limit = math.radians(32.0)
        bev.harden_normals = False
    if subdiv > 0:
        sub = obj.modifiers.new("Subsurf", "SUBSURF")
        sub.levels = subdiv
        sub.render_levels = subdiv
    set_smooth(obj)


def assign_mat(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)


def _find_principled(mat):
    return next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def _set_input(node, names, value):
    for name in names:
        if name in node.inputs:
            node.inputs[name].default_value = value
            return


def build_materials():
    """Create named FrameCine-compatible PBR materials with rich procedural Blender previews."""
    specs = {
        "mat_hide":      {"color": (0.56, 0.39, 0.21, 1.0), "rough": 0.52, "metal": 0.0,  "coat": 0.06, "leather": True},
        "mat_walnut":    {"color": (0.14, 0.042, 0.015, 1.0), "rough": 0.14, "metal": 0.0, "coat": 0.92, "walnut": True},
        "mat_beluga":    {"color": (0.042, 0.044, 0.050, 1.0), "rough": 0.56, "metal": 0.0, "coat": 0.05, "leather": True},
        "mat_headliner": {"color": (0.66, 0.60, 0.50, 1.0), "rough": 0.88, "metal": 0.0,  "coat": 0.0},
        "mat_carpet":    {"color": (0.028, 0.030, 0.035, 1.0), "rough": 0.94, "metal": 0.0, "coat": 0.0},
        "mat_chrome":    {"color": (0.90, 0.92, 0.95, 1.0), "rough": 0.11, "metal": 0.98, "coat": 0.25},
        "mat_alloy":     {"color": (0.68, 0.71, 0.75, 1.0), "rough": 0.28, "metal": 0.92, "coat": 0.10},
        "mat_paint":     {"color": (0.055, 0.070, 0.092, 1.0), "rough": 0.16, "metal": 0.55, "coat": 0.95},
        "mat_dark_trim": {"color": (0.032, 0.034, 0.038, 1.0), "rough": 0.48, "metal": 0.05, "coat": 0.05},
        "mat_dial":      {"color": (0.022, 0.036, 0.065, 1.0), "rough": 0.25, "metal": 0.10, "coat": 0.40},
        "mat_mirror":    {"color": (0.14, 0.18, 0.22, 1.0), "rough": 0.04, "metal": 0.95, "coat": 0.50},
        "mat_dome":      {"color": (1.0, 0.88, 0.68, 1.0),  "rough": 0.20, "metal": 0.0,  "coat": 0.10, "emit": (1.0, 0.86, 0.62, 1.0), "emit_str": 2.4},
        "mat_cove":      {"color": (0.85, 0.92, 1.0, 1.0),  "rough": 0.20, "metal": 0.0,  "coat": 0.0,  "emit": (0.85, 0.92, 1.0, 1.0), "emit_str": 1.8},
        "mat_screen_ref":{"color": (0.08, 0.14, 0.24, 1.0), "rough": 0.12, "metal": 0.0,  "coat": 0.2,  "emit": (0.14, 0.26, 0.42, 1.0), "emit_str": 1.1},
    }
    mats = {}
    for name, s in specs.items():
        mat = bpy.data.materials.get(name)
        if mat is None:
            mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        out.location = (500, 0)
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.location = (180, 0)
        nt.links.new(bsdf.outputs[0], out.inputs[0])

        _set_input(bsdf, ["Base Color"], s["color"])
        _set_input(bsdf, ["Roughness"], s["rough"])
        _set_input(bsdf, ["Metallic"], s["metal"])
        _set_input(bsdf, ["Coat Weight", "Clearcoat"], s.get("coat", 0.0))
        _set_input(bsdf, ["Coat Roughness", "Clearcoat Roughness"], 0.06)
        if "emit" in s:
            _set_input(bsdf, ["Emission Color", "Emission"], s["emit"])
            _set_input(bsdf, ["Emission Strength"], s.get("emit_str", 1.0))

        # Subtle viewport procedural burr walnut & leather grain so Blender renders read authentically
        if s.get("walnut"):
            tc = nt.nodes.new("ShaderNodeTexCoord")
            tc.location = (-680, 0)
            noise = nt.nodes.new("ShaderNodeTexNoise")
            noise.location = (-460, 0)
            noise.inputs["Scale"].default_value = 9.5
            noise.inputs["Detail"].default_value = 8.0
            noise.inputs["Roughness"].default_value = 0.62
            noise.inputs["Distortion"].default_value = 2.4
            ramp = nt.nodes.new("ShaderNodeValToRGB")
            ramp.location = (-180, 0)
            ramp.color_ramp.elements[0].position = 0.28
            ramp.color_ramp.elements[0].color = (0.045, 0.012, 0.004, 1.0)
            ramp.color_ramp.elements[1].position = 0.76
            ramp.color_ramp.elements[1].color = (0.24, 0.082, 0.026, 1.0)
            nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
            nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
            nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
        elif s.get("leather"):
            tc = nt.nodes.new("ShaderNodeTexCoord")
            tc.location = (-680, -180)
            noise = nt.nodes.new("ShaderNodeTexNoise")
            noise.location = (-460, -180)
            noise.inputs["Scale"].default_value = 90.0
            noise.inputs["Detail"].default_value = 5.0
            bump = nt.nodes.new("ShaderNodeBump")
            bump.location = (-160, -180)
            bump.inputs["Strength"].default_value = 0.06
            bump.inputs["Distance"].default_value = 0.002
            nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
            nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
            nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

        mat.diffuse_color = s["color"]
        mats[name] = mat
    return mats


def setup_studio():
    """Set up warm golden-hour world sky + crisp interior fill lights & inspection cameras."""
    clear_collection("06_Studio")
    scene = bpy.context.scene

    # World: soft golden dusk sky gradient so exterior through windows looks natural
    if scene.world is None:
        scene.world = bpy.data.worlds.new("GT_World")
    scene.world.use_nodes = True
    wnt = scene.world.node_tree
    wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    wbg.inputs["Strength"].default_value = 1.4
    tc = wnt.nodes.new("ShaderNodeTexCoord")
    sep = wnt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = wnt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.14, 0.16, 0.20, 1.0)
    e1 = ramp.color_ramp.elements.new(0.48)
    e1.color = (0.78, 0.56, 0.36, 1.0)
    ramp.color_ramp.elements[-1].position = 0.85
    ramp.color_ramp.elements[-1].color = (0.18, 0.30, 0.54, 1.0)
    wnt.links.new(tc.outputs["Generated"], sep.inputs["Vector"])
    wnt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    wnt.links.new(ramp.outputs["Color"], wbg.inputs["Color"])
    wnt.links.new(wbg.outputs["Background"], wout.inputs["Surface"])

    # Sun + soft interior preview lights (in 06_Studio only, never exported to GLB)
    def add_light(name, ltype, loc, rot_deg, energy, color, size=1.0):
        ld = bpy.data.lights.new(name=name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == 'AREA':
            ld.size = size
        elif ltype == 'SUN':
            ld.angle = math.radians(4.0)
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = Euler([math.radians(a) for a in rot_deg], 'XYZ')
        link_obj(lo, "06_Studio")
        return lo

    add_light("Sun_Golden", 'SUN', (0, 0, 5), (62, -18, -32), 3.6, (1.0, 0.84, 0.64))
    add_light("Area_CabinRoof", 'AREA', (0.0, 0.55, 1.46), (0, 0, 0), 22.0, (1.0, 0.91, 0.78), size=1.1)
    add_light("Area_CockpitFill", 'AREA', (0.0, 1.25, 1.38), (-20, 0, 0), 18.0, (0.94, 0.95, 1.0), size=0.9)
    add_light("Area_RearFill", 'AREA', (0.0, -0.15, 1.38), (22, 0, 0), 14.0, (1.0, 0.92, 0.80), size=0.8)

    # Cameras for systematic visual inspection
    def add_cam(name, loc, target, lens=24.0):
        cd = bpy.data.cameras.new(name)
        cd.lens = lens
        cd.clip_start = 0.03
        cd.clip_end = 200.0
        co = bpy.data.objects.new(name, cd)
        co.location = Vector(loc)
        direction = Vector(target) - Vector(loc)
        co.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
        link_obj(co, "06_Studio")
        return co

    c_main = add_cam("Cam_RearCentre", (0.0, 0.0, 1.20), (0.0, 1.85, 0.94), lens=21.0)
    add_cam("Cam_RearLeft", (-0.44, 0.0, 1.20), (0.0, 1.20, 0.92), lens=22.0)
    add_cam("Cam_Cockpit", (-0.18, 0.86, 1.16), (0.28, 1.82, 0.88), lens=26.0)
    add_cam("Cam_Waterfall", (-0.12, 1.06, 0.98), (0.0, 1.72, 0.82), lens=32.0)
    add_cam("Cam_SideWindow", (-0.42, 0.25, 1.15), (0.95, 0.65, 1.10), lens=24.0)
    add_cam("Cam_AftBench", (0.28, 1.05, 1.18), (-0.08, -0.22, 0.78), lens=22.0)
    add_cam("Cam_Exterior34", (3.25, 2.75, 1.62), (0.0, 0.85, 0.86), lens=35.0)
    add_cam("Cam_ExteriorSide", (3.90, 0.80, 1.05), (0.0, 0.80, 0.88), lens=42.0)
    scene.camera = c_main

    # Reference placeholder for primary cinema screen (in 06_Studio so we verify framing & sight lines!)
    mats = build_materials()
    bm = bmesh.new()
    hw, hh = SCREEN_W * 0.5, SCREEN_H * 0.5
    v0 = bm.verts.new((-hw, 0.0, -hh))
    v1 = bm.verts.new((hw, 0.0, -hh))
    v2 = bm.verts.new((hw, 0.0, hh))
    v3 = bm.verts.new((-hw, 0.0, hh))
    bm.faces.new((v0, v1, v2, v3))
    me = bpy.data.meshes.new("Ref_CinemaScreen")
    bm.to_mesh(me)
    bm.free()
    scr_obj = bpy.data.objects.new("Ref_CinemaScreen", me)
    scr_obj.location = SCREEN_CENTER
    assign_mat(scr_obj, mats["mat_screen_ref"])
    link_obj(scr_obj, "06_Studio")


def loft_rings(name, rings, mat, col_name, closed_u=False, closed_v=False, cap_ends=False, flip_normals=False):
    """Create a clean quad mesh by lofting a list of rings (each ring = list of Vector3 of same length)."""
    bm = bmesh.new()
    bm_rings = []
    for ring in rings:
        bm_rings.append([bm.verts.new(Vector(p)) for p in ring])
    n_rings = len(bm_rings)
    n_pts = len(bm_rings[0])
    ring_count = n_rings if closed_v else n_rings - 1
    pt_count = n_pts if closed_u else n_pts - 1
    for i in range(ring_count):
        r0 = bm_rings[i]
        r1 = bm_rings[(i + 1) % n_rings]
        for j in range(pt_count):
            jn = (j + 1) % n_pts
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.smooth = True
            except ValueError:
                pass
    if cap_ends and not closed_v and closed_u:
        try:
            f0 = bm.faces.new(list(reversed(bm_rings[0])))
            f0.smooth = False
        except ValueError:
            pass
        try:
            f1 = bm.faces.new(bm_rings[-1])
            f1.smooth = False
        except ValueError:
            pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if flip_normals:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    assign_mat(obj, mat)
    set_smooth(obj)
    link_obj(obj, col_name)
    return obj


def sweep_tube(name, points, profile_2d, mat, col_name, closed_path=False, cap_ends=True, up_hint=Vector((0, 0, 1))):
    """Sweep a closed 2D cross-section [(u, v), ...] along a 3D spine path."""
    pts = [Vector(p) for p in points]
    n = len(pts)
    rings = []
    for i, p in enumerate(pts):
        if closed_path:
            tang = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
        elif i == 0:
            tang = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tang = (pts[-1] - pts[-2]).normalized()
        else:
            tang = (pts[i + 1] - pts[i - 1]).normalized()
        ref = up_hint if abs(tang.dot(up_hint)) < 0.94 else Vector((1, 0, 0))
        side = tang.cross(ref).normalized()
        up = side.cross(tang).normalized()
        ring = [p + side * u + up * v for (u, v) in profile_2d]
        rings.append(ring)
    return loft_rings(name, rings, mat, col_name, closed_u=True, closed_v=closed_path, cap_ends=cap_ends)


def circle_profile(rx, rz=None, n=12):
    if rz is None:
        rz = rx
    return [(rx * math.cos(2.0 * math.pi * i / n), rz * math.sin(2.0 * math.pi * i / n)) for i in range(n)]


def rounded_rect_profile(hw, hh, r, segs=3):
    """2D rounded rectangle cross-section centered at (0,0)."""
    r = min(r, hw * 0.95, hh * 0.95)
    corners = [
        (hw - r, hh - r, 0.0, math.pi * 0.5),
        (-hw + r, hh - r, math.pi * 0.5, math.pi),
        (-hw + r, -hh + r, math.pi, math.pi * 1.5),
        (hw - r, -hh + r, math.pi * 1.5, math.pi * 2.0),
    ]
    pts = []
    for cx, cy, a0, a1 in corners:
        for s in range(segs + 1):
            a = a0 + (a1 - a0) * (s / segs)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def cubic_bezier(p0, p1, p2, p3, steps):
    p0, p1, p2, p3 = Vector(p0), Vector(p1), Vector(p2), Vector(p3)
    out = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        pt = (mt**3) * p0 + 3 * (mt**2) * t * p1 + 3 * mt * (t**2) * p2 + (t**3) * p3
        out.append(pt)
    return out


def set_active_camera(name: str):
    cam = bpy.data.objects.get(name)
    if cam:
        bpy.context.scene.camera = cam
        return True
    return False
