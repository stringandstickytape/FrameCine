# The M1 Grand Tour's cabin, in Blender

The scripts that built `app/environments/m1_grand_tour/gt_2004_interior.glb`: a generic 2004 British grand tourer's
cabin, modelled in code. First written by Gemini 4 Neon Extra High outside the repository (2026-11-25), brought in
on 2026-11-26 as they were but for the two paths in `pass4_bake_export.py`.

Run in Blender (5.x), in order, with this folder on `sys.path`:

1. `pass1_shell.py`: the body's inside, pillars, roof, glass openings.
2. `pass2_cockpit.py`: dash, instruments, wheel, console.
3. `pass3_seats_doors.py`: seats, door cards, the rear screen's mount.
4. `pass4_bake_export.py`: merges to 8 draw groups, bakes contact shade into the vertex colours, writes the `.blend`
   (`GT_BLEND`, default beside the script; not kept in the repository) and the `.glb` (`GT_GLB`).

`gt_common.py` has the shared frame (Blender Z up, +Y forward; the seat eyes and the screen), materials and helpers.

The model in the repository differs from what these write in one thing: the front seat belts were taken out
afterwards (`tools/glb_drop_parts.py`). Take them out again after a new export, or out of `pass3_seats_doors.py`.
