"""Pass 4, modern saloon (saloon_2020s): pass4_bake_export.py's merge, bake and export, with the saloon's colours.

pass4_bake_export.py cannot be reused as it is: it knows only gt_common's materials, so the saloon's navy leather
(mat_navy) and gloss fascia (mat_gloss) would fall into GT_mat_hard_trim with the first cabin's charcoal tint.
This adds them to its table for the run and, for this cabin, gives the shell's charcoal parts (mat_beluga: the
B-pillar linings and parcel shelf) and its carpet the navy of the reference. Everything else is the original's
code, imported, not copied. The same 8 draw groups and 7 anchors come out.

Paths: GT_BLEND (the editable .blend, default beside this script) and GT_GLB (the model, default
saloon_2020s_interior.glb beside this script)."""
import os
import pass4_bake_export as p4

_HERE = os.path.dirname(os.path.abspath(__file__))
BLEND_SOURCE_PATH = os.environ.get("GT_BLEND", os.path.join(_HERE, "saloon_2020s_interior_source.blend"))
GLB_EXPORT_PATH = os.environ.get("GT_GLB", os.path.join(_HERE, "saloon_2020s_interior.glb"))

NAVY = (0.150, 0.180, 0.340)          # sRGB tint baked into COLOR_0 (soft trim is white in the app; COLOR_0 colours it)
SALOON_GROUPS = {
    "mat_navy":   ("GT_mat_soft_trim", NAVY, True),
    "mat_beluga": ("GT_mat_soft_trim", NAVY, True),
    "mat_carpet": ("GT_mat_soft_trim", (0.050, 0.058, 0.110), True),
    "mat_gloss":  ("GT_mat_hard_trim", (0.032, 0.034, 0.042), True),
}


def build_and_export_glb():
    saved = (p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH)
    groups = dict(p4.MAT_GROUPS)
    groups.update(SALOON_GROUPS)
    p4.MAT_GROUPS = groups
    p4.BLEND_SOURCE_PATH = BLEND_SOURCE_PATH
    p4.GLB_EXPORT_PATH = GLB_EXPORT_PATH
    try:
        p4.build_and_export_glb()
    finally:
        p4.MAT_GROUPS, p4.BLEND_SOURCE_PATH, p4.GLB_EXPORT_PATH = saved


if __name__ == "__main__":
    build_and_export_glb()
