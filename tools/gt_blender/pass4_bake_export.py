"""Pass 4 (v2): Save editable .blend source, merge cabin cleanly into 8 optimal VR-budget draw groups
(keeping M1 Grand Tour <= 32 total draws!), generate smooth automotive metre-scale UVs, bake 24-ray
BVH crevice/contact AO * linear tint into COLOR_0, and export optimised gt_2004_interior.glb!"""
import math
import os
import time
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import gt_common as gc

CABIN_COLS = ["01_Shell_Greenhouse", "02_Cockpit_Dash", "03_Seats_Console", "04_DoorCards"]
ANCHOR_COL = "05_Anchors"
EXPORT_COL = "99_Export_Temp"

# Where the editable .blend is kept and where the room's model goes (tools/gt_blender/README.md).
BLEND_SOURCE_PATH = os.environ.get("GT_BLEND", os.path.join(os.path.dirname(os.path.abspath(__file__)), "gt_2004_interior_source.blend"))
GLB_EXPORT_PATH = os.environ.get("GT_GLB", os.path.join(os.path.dirname(os.path.abspath(__file__)), "gt_2004_interior.glb"))


def _srgb_to_linear(c):
    return tuple((v / 12.92) if v <= 0.04045 else (((v + 0.055) / 1.055) ** 2.4) for v in c)


# 8 ultra-tight VR draw groups matching FrameCine shaders 1:1!
# (group_name, sRGB_base_tint_for_COLOR_0, apply_ao)
# NOTE: mat_hide & mat_walnut stay pure (1,1,1) * AO because FrameCine tints them live for Saddle/Beluga/Oxblood!
MAT_GROUPS = {
    "mat_hide":      ("GT_mat_hide",      (1.00, 1.00, 1.00), True),
    "mat_walnut":    ("GT_mat_walnut",    (1.00, 1.00, 1.00), True),
    "mat_paint":     ("GT_mat_paint",     (1.00, 1.00, 1.00), True),
    "mat_dome":      ("GT_mat_dome",      (1.00, 1.00, 1.00), False),
    "mat_cove":      ("GT_mat_cove",      (1.00, 1.00, 1.00), False),
    # Soft cabin surfaces (Beluga leather, cream Alcantara headliner, dark Wilton carpet) -> 1 draw!
    "mat_beluga":    ("GT_mat_soft_trim", (0.115, 0.120, 0.132), True),
    "mat_headliner": ("GT_mat_soft_trim", (0.820, 0.775, 0.685), True),
    "mat_carpet":    ("GT_mat_soft_trim", (0.072, 0.075, 0.084), True),
    # Satin dark trims & deep navy-slate gauge/clock dials -> 1 draw!
    "mat_dark_trim": ("GT_mat_hard_trim", (0.088, 0.092, 0.102), True),
    "mat_dial":      ("GT_mat_hard_trim", (0.068, 0.105, 0.175), True),
    # Reflective metals & static tinted mirrors (chrome, brushed alloy, static mirror glass) -> 1 draw!
    "mat_chrome":    ("GT_mat_metal",     (0.950, 0.965, 0.985), False),
    "mat_alloy":     ("GT_mat_metal",     (0.680, 0.710, 0.750), True),
    "mat_mirror":    ("GT_mat_metal",     (0.160, 0.190, 0.230), False),
}


def _fibonacci_hemisphere(n_samples: int):
    dirs = []
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n_samples):
        z = 0.14 + 0.84 * ((i + 0.5) / n_samples)
        r = math.sqrt(max(0.0, 1.0 - z * z))
        theta = golden * i
        dirs.append(Vector((r * math.cos(theta), r * math.sin(theta), z)))
    return dirs


def _apply_world_metre_uvs(bm: bmesh.types.BMesh, group_name: str):
    uv_layer = bm.loops.layers.uv.verify()
    is_walnut = (group_name == "GT_mat_walnut")
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            p = loop.vert.co
            if ax >= ay and ax >= az:
                u, v = p.y, p.z
            elif ay >= ax and ay >= az:
                if is_walnut and abs(p.x) < 0.20:
                    u, v = p.z, p.x
                else:
                    u, v = p.x, p.z
            else:
                u, v = p.x, p.y
            loop[uv_layer].uv = (u, v)


def _bake_group_mesh(group_name: str, sub_bmeshes: list, bvh: BVHTree, hemi: list, max_dist: float = 0.42):
    """Merge sub-parts (mat_name, bmesh) into one clean mesh with exact linear_tint * 24-ray BVH AO in COLOR_0."""
    # Combine all vertices/faces while remembering per-vertex (linear_rgb_tint, apply_ao)
    combined = bmesh.new()
    vert_meta = []  # parallel list to combined.verts after creation

    for mat_name, sbm in sub_bmeshes:
        _, srgb_tint, do_ao = MAT_GROUPS[mat_name]
        lin_tint = _srgb_to_linear(srgb_tint)
        sbm.verts.ensure_lookup_table()
        # Append via index mapping so we keep exact per-subpart tint without bleeding across subparts!
        vmap = {}
        for v in sbm.verts:
            nv = combined.verts.new(v.co)
            vmap[v.index] = nv
            vert_meta.append((lin_tint, do_ao))
        for f in sbm.faces:
            try:
                nf = combined.faces.new([vmap[v.index] for v in f.verts])
                nf.smooth = True
            except ValueError:
                pass
        sbm.free()

    combined.verts.ensure_lookup_table()
    # Preserve every part's verified face winding (DO NOT recalc_face_normals across open headliner/floorpan sheets!)
    combined.normal_update()
    _apply_world_metre_uvs(combined, group_name)

    n_rays = len(hemi)
    nv = len(combined.verts)
    ao_vals = [1.0] * nv

    for idx, v in enumerate(combined.verts):
        _, do_ao = vert_meta[idx]
        if not do_ao:
            continue
        pos = v.co
        n = v.normal
        if n.length_squared < 1e-8:
            continue
        n = n.normalized()
        ref = Vector((0.0, 0.0, 1.0)) if abs(n.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        t1 = ref.cross(n).normalized()
        t2 = n.cross(t1).normalized()
        origin = pos + n * 0.0045
        occ = 0.0
        for h in hemi:
            rd = t1 * h.x + t2 * h.y + n * h.z
            loc, _, _, dist = bvh.ray_cast(origin, rd, max_dist)
            if loc is not None:
                w = 1.0 - (dist / max_dist)
                occ += w * w
        openness = max(0.0, 1.0 - (occ / n_rays) * 1.40)
        foot_g = 0.88 + 0.12 * min(1.0, max(0.0, pos.z / 0.55))
        ao_vals[idx] = (0.52 + 0.48 * (openness ** 0.85)) * foot_g

    # 2 smooth topological passes ONLY across vertices sharing the same tint!
    for _ in range(2):
        nxt = list(ao_vals)
        for idx, v in enumerate(combined.verts):
            t0, do_ao = vert_meta[idx]
            if not do_ao:
                continue
            s = ao_vals[idx] * 2.0
            w = 2.0
            for e in v.link_edges:
                o = e.other_vert(v)
                if vert_meta[o.index][0] == t0:
                    s += ao_vals[o.index]
                    w += 1.0
            nxt[idx] = s / w
        ao_vals = nxt

    me = bpy.data.meshes.new(group_name)
    combined.to_mesh(me)
    n_tris = len(combined.faces)
    combined.free()

    # Write linear RGBA (lin_tint * ao) to CORNER FLOAT_COLOR attribute for glTF COLOR_0!
    col_attr = me.color_attributes.new(name="Color", type='FLOAT_COLOR', domain='CORNER')
    loops = me.loops
    flat = [1.0] * (len(loops) * 4)
    for li, lp in enumerate(loops):
        vi = lp.vertex_index
        lin_tint, _ = vert_meta[vi]
        a = ao_vals[vi]
        b = li * 4
        flat[b] = lin_tint[0] * a
        flat[b + 1] = lin_tint[1] * a
        flat[b + 2] = lin_tint[2] * a
        flat[b + 3] = 1.0
    col_attr.data.foreach_set("color", flat)
    me.color_attributes.active_color_index = 0
    me.update()

    obj = bpy.data.objects.new(group_name, me)
    gc.set_smooth(obj)
    gc.link_obj(obj, EXPORT_COL)
    return obj, n_tris, nv


def build_and_export_glb():
    t0 = time.time()
    os.makedirs(os.path.dirname(BLEND_SOURCE_PATH), exist_ok=True)
    os.makedirs(os.path.dirname(GLB_EXPORT_PATH), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_SOURCE_PATH)
    print("Saved editable source .blend ->", BLEND_SOURCE_PATH)

    gc.clear_collection(EXPORT_COL)
    for m_old in list(bpy.data.meshes):
        if m_old.users == 0 and m_old.name.startswith("GT_mat_"):
            bpy.data.meshes.remove(m_old)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    by_group = {}  # group_name -> list of (mat_name, bmesh)
    bm_full = bmesh.new()

    for cname in CABIN_COLS:
        if cname not in bpy.data.collections:
            continue
        for obj in bpy.data.collections[cname].objects:
            if obj.type != 'MESH' or obj.hide_viewport:
                continue
            eo = obj.evaluated_get(depsgraph)
            me = eo.to_mesh()
            if len(me.polygons) == 0:
                eo.to_mesh_clear()
                continue
            mat_name = obj.data.materials[0].name if obj.data.materials else "mat_dark_trim"
            if mat_name not in MAT_GROUPS:
                mat_name = "mat_dark_trim"
            group_name = MAT_GROUPS[mat_name][0]
            by_group.setdefault(group_name, [])

            tmp = bmesh.new()
            tmp.from_mesh(me)
            tmp.transform(obj.matrix_world)
            bmesh.ops.triangulate(tmp, faces=tmp.faces[:])
            # Copy into full AO BVH mesh cleanly
            me_x = bpy.data.meshes.new("_tmp_x")
            tmp.to_mesh(me_x)
            bm_full.from_mesh(me_x)
            bpy.data.meshes.remove(me_x)

            by_group[group_name].append((mat_name, tmp))
            eo.to_mesh_clear()

    bm_full.verts.ensure_lookup_table()
    bvh = BVHTree.FromBMesh(bm_full)
    bm_full.free()

    hemi = _fibonacci_hemisphere(24)
    merged_objs = []
    total_tris = 0
    total_verts = 0
    for gname in sorted(by_group.keys()):
        obj, nt, nv = _bake_group_mesh(gname, by_group[gname], bvh, hemi)
        merged_objs.append(obj)
        total_tris += nt
        total_verts += nv
        print(f"  Group {gname:18s}: {nt:6d} tris, {nv:6d} verts")

    print(f"TOTAL MERGED CABIN: {len(merged_objs)} draw groups, {total_tris} tris, {total_verts} verts in {time.time() - t0:.2f}s!")

    bpy.ops.object.select_all(action='DESELECT')
    export_set = list(merged_objs)
    if ANCHOR_COL in bpy.data.collections:
        for emp in bpy.data.collections[ANCHOR_COL].objects:
            export_set.append(emp)
            print(f"  Anchor {emp.name:18s}: loc=({emp.location.x:.3f}, {emp.location.y:.3f}, {emp.location.z:.3f})")

    for o in export_set:
        o.select_set(True)
    if export_set:
        bpy.context.view_layer.objects.active = export_set[0]

    op_rna = bpy.ops.export_scene.gltf.get_rna_type()
    valid_props = {p.identifier for p in op_rna.properties}
    kwargs = {
        "filepath": GLB_EXPORT_PATH,
        "export_format": "GLB",
        "use_selection": True,
        "export_yup": True,
        "export_apply": True,
        "export_normals": True,
        "export_texcoords": True,
        "export_tangents": True,
        "export_materials": "NONE",
    }
    if "export_vertex_color" in valid_props:
        kwargs["export_vertex_color"] = "ACTIVE"
    elif "export_colors" in valid_props:
        kwargs["export_colors"] = True
    if "export_attributes" in valid_props:
        kwargs["export_attributes"] = True
    if "export_cameras" in valid_props:
        kwargs["export_cameras"] = False
    if "export_lights" in valid_props:
        kwargs["export_lights"] = False
    kwargs = {k: v for k, v in kwargs.items() if k in valid_props}
    bpy.ops.export_scene.gltf(**kwargs)

    size_kb = os.path.getsize(GLB_EXPORT_PATH) / 1024.0
    print(f"EXPORTED 8-DRAW GLB -> {GLB_EXPORT_PATH} ({size_kb:.1f} KB / {size_kb/1024.0:.2f} MB)")

    gc.clear_collection(EXPORT_COL)
    if EXPORT_COL in bpy.data.collections:
        bpy.data.collections.remove(bpy.data.collections[EXPORT_COL])
    bpy.ops.object.select_all(action='DESELECT')


if __name__ == "__main__":
    build_and_export_glb()
