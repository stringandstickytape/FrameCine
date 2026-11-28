"""Builds the whole fleet in one Blender run: blender -b -P build_all.py -- <output folder>
(default: app/environments/vehicles beside this repository's tools folder)."""
import importlib
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402

BODIES = ["hatch_small", "hatch_family", "saloon", "estate", "suv_compact", "suv_large", "mpv", "van_small",
          "van_large", "pickup", "box_7t5", "curtain_18t", "tractor_unit", "trailer_curtain", "trailer_box",
          "trailer_tanker", "trailer_container", "coach", "caravan"]

if __name__ == "__main__":
    out = vc.out_dir_from_argv()
    for name in BODIES:
        mod = importlib.import_module(name)
        vc.export_vehicle(mod.ID, mod.build, mod.META, out)
