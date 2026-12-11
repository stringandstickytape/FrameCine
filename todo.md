# To do: M1 Grand Tour and around it

Written 27 Nov 2026. Things put on the back burner, to come back to. The work itself is in
`framecine-release` (branch main, pushed to GitHub, released as v0.2.0 on 3 Dec 2026).

## Parked, decided

1. **Route map as an app visualiser.** Shows the M1 with marks on it (junctions, services, rivers, towns) and where
   we are now. Decided 27 Nov: it is one of the app's visualisers, not the car's dash screen or a floating panel.
   - The route's line can be rebuilt from `m1_route.bin` (headings, 100 m steps) anchored on the junctions'
     positions in `m1_route_meta.json`; the script that does it for the river signs is not in the repo yet
     (it was run from a scratch folder). It should go in `tools/` when this is built.
   - The motorway system already gives `current_km()`, `junctions()` and `sign_schedule()`.
2. **Traffic: better vehicles.** Better models (Blender is available), or generated textures, or both. The vehicles
   are plain boxes today.

## Parked, needs your ear or eye first

3. **Light-rain layer.** `app/environments/sounds/rain_soft.wav` (the later, lighter part of recording 1019) has not
   been judged on its own. The first try (rain on concrete) "sounds too much like a tap".
4. **Rain loops could be longer and better.** They are 40 to 44 s, 24 kHz mono, cut that short to save memory.
   Memory is not a constraint on the Frame, so they can be longer and at 48 kHz.
5. **Thunder from a recording.** Recording 1296 starts with a thunder roll; it could replace the synthesised one.
6. **Fine-tune position** (Room tab) passes its tests but has not been seen in the headset.
7. **Traffic in the wrong place in the inner and outer lanes.** Not reproduced in renders on a straight road. The
   slip lane used to cover half of lane 1 near junctions (fixed); bends and night were not tested.
8. **Windscreen in a storm.** The wipers clear about 94 % of the beads in their arcs. If it still looks bare, let
   more rain build up between wipes.
9. **Night step where the slip road meets lane 1.** The car's beams fall off sideways; the nearside could be wider.

## Parked, smaller

10. Road noises from recordings, done the way the rain now is (many points, layered). You said: once the rain is
    good, do the road noises similarly.
11. A true tin-roof rain recording (CC0). None found that downloads without a login; Freesound has several.
12. Second cabin (Modern saloon): the seats' quilting does not show; the navy is brighter than the reference; no
    perforation or stitching; plain discs for speaker grilles.
13. Slip roads end 42 m out with no roundabout or bridge, and no traffic uses them.
14. High-mast lighting at junctions.
15. A sliver of side rain glass still shows past the front pillar from the back seat.
16. Side glass at night has a grey wet-sheen veil from the cabin light (shared shader, left alone).
17. `docs/environments/rooms/m1_grand_tour.md` still mostly describes the first version of the room.
18. At start-up the log has one error: `Couldn't find the given section "controllers" and key "look"`
    (`app/scripts/main.gd:1172`, older than this work).
19. The stray folder `%APPDATA%\Godot\app_userdata\FrameCine` (made while trying to run the app
    on the PC) can be deleted.

## PC windows

21. The mouse pointer shows in the room as soon as the PC companion connects. It should hide itself and show only
    while the mouse has moved in the last few seconds.

## Watch-along companion

20. Built and on the headset 2026-11-27 (local commits, not pushed): off by default, System tab, "Companion
    (experimental)". Untested with real model calls. Look at first: the toast's size and place, the laser on its
    buttons, B held (film pauses after 0.3 s), the delay on a first file over a share, a real lookup.
22. Not built: calls placed so responses land in dialogue gaps; a gapless change to the next file ends the companion
    for that file; a Codex lookup worker (lookups go through OpenAI web search).
23. The session test leaks 51 objects at exit (signal and lambda cycles, test only).

## Other

24. The headset log is flooded by `film_layer.gd:533` (`_mark_front` looks for a non-Node3D in a typed array).
25. FrameCine starts a short-lived process every two seconds (seen in the Steam log); not traced.
26. 2026-11-27: the hardware decoder hung mid-episode ("V4L2Decoder: HANG: the decoder made no progress for 5.0 s",
    no driver error in the kernel log) just after the third hold-B question to the companion (each pauses and
    resumes the film). The app has no recovery: the film sits paused and will not play until the file is reopened.
    To do: reopen at the position when the decoder session closes; find whether pause/resume cycles cause it.
27. Companion: the planner does not know the playback speed (1.5x, 2x): more late remarks expected.
