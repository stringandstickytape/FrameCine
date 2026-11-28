# The traffic fleet, in Blender

The scripts that build `app/environments/vehicles/*.glb` and `vehicles.json`: generic, unbranded British road
vehicles of the 2010s and 2020s, modelled in code (no downloaded model, no texture, no real make's shape, badge or
grille). What the app does with them: `docs/environments/vehicles.md`.

Run headless with Blender 5.x (built with 5.2.3), one body or all of them:

    blender -b -P tools/vehicles_blender/hatch_family.py -- <output folder>
    blender -b -P tools/vehicles_blender/build_all.py -- <output folder>

The output folder defaults to `app/environments/vehicles` in this repository. Each body script writes its glb and its
entry in `vehicles.json` there (the manifest is read, the entry replaced, and written back sorted, so the runs can
come in any order). The same scripts give the same files.

- `veh_common.py`: the frame, the surface codes, the builders (`Body`, a body lofted from cross-sections; `rbox`, a
  rounded box whose faces are coloured by where they lie; `tube_y`; `wheel`; `decal`, a patch laid onto what is
  built), the bake (vertex occlusion by ray casts against the model and the ground) and the export.
- `veh_car.py`: cars, vans and pickups from a few dimensions (`make_spec`, `make_opt`) dressed with lamps, plates,
  grille, mirrors, handles, rails and a tow bar.
- `veh_heavy.py`, `veh_trailer.py`: cabs, chassis, guards, rear ends with marker boards and tape, box, curtain and
  container bodies, a semi-trailer's running gear.
- `veh_fleet.py`: classes, trains (tractor and trailer, car and caravan), body colours with their shares; written into
  the manifest.
- One script a body: `hatch_small`, `hatch_family`, `saloon`, `estate`, `suv_compact`, `suv_large`, `mpv`,
  `van_small`, `van_large`, `pickup`, `box_7t5`, `curtain_18t`, `tractor_unit`, `trailer_curtain`, `trailer_box`,
  `trailer_tanker`, `trailer_container`, `coach`, `caravan`.

Conventions, as the cabins' scripts (`tools/gt_blender`): Blender Z up, +Y forward (the nose), exported with +Y up, so
Godot sees the nose at -Z and the right at +X; the origin on the ground under the middle of the length; no materials
in the file (`export_materials NONE`), the surface in the vertices; occlusion baked into the colours. Each glb holds
`<id>_lod0`, `<id>_lod1`, `<id>_lod2` and `<id>_halo` (the lamps' glow quads).

Vertex data (read by `app/shaders/env_vehicle.gdshader`):

| Channel | Meaning |
|---|---|
| `COLOR_0` | sRGB (the mesh keeps 8 bits a channel): the colour times occlusion; for codes 1 and 2 the occlusion alone |
| `TEXCOORD_1` (UV2) x | the surface code: 0 fixed, 1 body colour, 2 second colour, 3 glass, 4 head lamp, 5 tail lamp, 6 brake lamp, 7 left indicator, 8 right indicator, 9 marker lamp, 10 retroreflective, 11 running lamp, 12 wheel |
| UV2 y | glass: the window's height (m) |
| `TEXCOORD_0` (UV) | wheel: the axle's centre in Godot model space as (z, y), y the rolling radius; glass: (sill height, depth through the cabin) |

glTF stores V flipped; the scripts write `1 - v` so Godot reads the value meant.

The motorcycle with a rider was left out: the rooms' rule is no people (`docs/environments/checks.md`, item 7;
`docs/environments/rooms/README.md`), and a rider is a person.
