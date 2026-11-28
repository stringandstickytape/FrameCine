# The traffic fleet

Part of the environments engine: [`docs/environments.md`](../environments.md) has the design and says where each part
is. Built 2026-11-28 for the M1 Grand Tour's rebuild (the motorway's traffic was boxes); any room may use it.

Nineteen generic, unbranded British road vehicles of the 2010s and 2020s, modelled in code in Blender
(`tools/vehicles_blender`, its README has the build) and exported as glTF to `app/environments/vehicles/`, one file a
body, described by `vehicles.json` beside them. They are made to be seen from a car on a motorway, 5 to 300 m off,
overtaking or overtaken, by day, at dusk, at night and in rain, and to hold up for the few seconds one sits 4 m from
the window. No make, badge, maker's grille or word anywhere; plates are blank (white at the front, yellow at the
back). Liveries are plain colours and simple stripes. Credited in `app/environments/CREDITS.md` (CC0 1.0).

## The fleet

| Class | Variant / model | Size (w with mirrors x h x l, m) | Triangles lod0 / lod1 / lod2 |
|---|---|---|---|
| car | `hatch_small` small hatchback | 2.04 x 1.48 x 4.02 | 7032 / 1644 / 284 |
| car | `hatch_family` family hatchback | 2.10 x 1.46 x 4.37 | 7604 / 1680 / 284 |
| car | `saloon` | 2.13 x 1.45 x 4.81 | 7472 / 1644 / 284 |
| car | `estate` (tow bar, roof rails) | 2.13 x 1.50 x 4.89 | 7388 / 1764 / 296 |
| car | `suv_compact` | 2.14 x 1.63 x 4.46 | 7276 / 1668 / 284 |
| car | `suv_large` (tow bar) | 2.26 x 1.77 x 5.09 | 7564 / 1728 / 296 |
| car | `mpv` people carrier | 2.12 x 1.68 x 4.62 | 7208 / 1644 / 284 |
| van | `van_small` | 2.15 x 1.84 x 4.51 | 7292 / 1460 / 244 |
| van | `van_large` high roof, long wheelbase | 2.41 x 2.55 x 6.04 | 8240 / 1538 / 248 |
| van | `pickup` double cab, covered bed | 2.16 x 1.81 x 5.39 | 7780 / 1644 / 284 |
| rigid | `box_7t5` 7.5 t box lorry | 2.84 x 3.55 x 8.19 | 7150 / 2006 / 276 |
| rigid | `curtain_18t` 18 t curtain-sider | 3.07 x 4.00 x 10.19 | 7958 / 2006 / 276 |
| artic | `tractor_unit` (6x2, sleeper cab) | 3.07 x 3.88 x 6.31 | 8632 / 2056 / 278 |
| artic | `trailer_curtain` 13.6 m | 2.57 x 4.00 x 13.73 | 6008 / 1192 / 132 |
| artic | `trailer_box` 13.6 m refrigerated | 2.57 x 4.05 x 14.15 | 5268 / 1412 / 192 |
| artic | `trailer_tanker` | 2.56 x 4.00 x 12.97 | 5566 / 1406 / 226 |
| artic | `trailer_container` 40 ft | 2.56 x 3.90 x 12.93 | 6980 / 1280 / 108 |
| coach | `coach` 12.9 m, three axles | 2.85 x 3.82 x 13.3 | 11680 / 2500 / 296 |
| towing | `caravan` (with its A-frame) | 2.30 x 2.62 x 6.63 | 4756 / 2136 / 214 |

The exact counts are in `vehicles.json` (`lods[].triangles`) and checked by `app/tests/test_vehicle_library.gd`.
An articulated lorry is the tractor and one trailer (`artic`: `curtain`, `box`, `tanker`, `container`); a car
towing a caravan is the estate and the caravan (`towing`: `caravan`). Each trailer's kingpin (`points.kingpin`) sits
on the tractor's fifth wheel (`points.fifth_wheel`, 1.20 m up); the caravan's hitch on the estate's tow ball (0.50 m).

**No motorcycle.** The brief asked for one with a simple helmeted rider; the rooms' rule is no people
(`docs/environments/checks.md` item 7, `docs/environments/rooms/README.md`), a rider is a person, and a riderless
motorcycle at 70 mph would read wrong. Left out. Cars' glass shows a dark cabin with the far windows' light through
it, never a figure.

## One material for the whole fleet

Every model and level of detail draws with one `ShaderMaterial` (`app/shaders/env_vehicle.gdshader`), opaque, lit by
the scene's own lights (sun, sky, the room's omni and spot lights, the viewer's head lamps). A MultiMesh of one model
at one level is one draw; the lamps' glow is one more (additive, `env_vehicle_halo.gdshader`).

**Vertex colours, not an atlas.** The surface lives in the vertices: no texture fetch, no UV seams, no mip shimmer
at 300 m, and one material serves nineteen models (an atlas would need one shared layout or one material each). The
models are made of flat-coloured regions anyway; the detail a texture would give at 4 m (door gaps, handles, the
grille's bars, the curtains' pleats and straps, a container's ribs) is geometry and colour regions here.

| Channel | Meaning |
|---|---|
| `COLOR` | sRGB (the mesh keeps 8 bits a channel; linear banded in the darks): the surface's colour times baked occlusion. For codes 1 and 2, the occlusion alone |
| `UV2.x` | the surface code (below) |
| `UV2.y` | glass: the window's height (m) |
| `UV` | wheel: its axle's centre (z, y) in model space, y also the rolling radius; glass: (sill height, depth through the cabin) |

Surface codes: 0 fixed colour, 1 body colour, 2 second colour (curtains, box bodies, tanks, containers, coach and
caravan stripes), 3 glass, 4 head lamp, 5 tail (position) lamp, 6 brake lamp, 7 left indicator, 8 right indicator,
9 marker lamp (amber sides, white front, red rear: its colour from `COLOR`), 10 retroreflective (plates, conspicuity
tape, marker boards, reflectors), 11 daytime running lamp, 12 wheel.

**Per instance** (`INSTANCE_CUSTOM`, packed by `vehicle_library.gd pack_custom()`; a lone MeshInstance3D sets the
instance uniform `vehicle_custom` instead, as a Vector4 through `custom_vec4()`, since a Color there is converted to
linear on its way and the packed numbers lost):

| | |
|---|---|
| x | 1 + the body colour as 24-bit sRGB (`r * 65536 + g * 256 + b`) |
| y | lamp bits + 64 x the second colour as RGB565 |
| z | metres travelled (the wheels turn by it; wrap it at a few kilometres if precision matters) |
| w | a number 0..1 of its own (the indicators' phase) |

Lamp bits: 1 running (DRLs), 2 lights (dipped head lamps, tail and marker lamps), 4 main beam, 8 brake, 16 left
indicator, 32 right indicator (both for hazards). Indicators blink at `indicator_hz` (1.45 Hz).

**Glass** is a dark glossy opaque surface (no blending: overdraw is the headset's weak point). The fragment casts the
eye's ray through the window to a plane `depth` behind it: above the far sill it shows the far windows' light
(`through_colour`, dimmed by `night`), below it the dark of seats and door cards. **Wheels** turn in the vertex
shader about their axle by `z / radius`. **Lamps** are emissive by state, a lit lens paling at its heart. **Retroreflectors**
return the viewer's head lamps: they light with `night`, strongest face on. **Wet:** the global `env_wet` (0..1)
makes paint and glass glossier and porous surfaces and the spray-dirtied lower body darker. `project.godot`'s
`[shader_globals]` declares it (since 2026-11-28; `vehicle_library.gd` would add it at run time otherwise). **Air:**
both shaders include `shaders/env_air.gdshaderinc`: the body fogs by the global `env_air_fog`, the glow fades
through it (a room with air sets it, the roadway; 0 is clear).

Uniforms for the room: `lamp_gain`, `night`, `through_colour`, `paint_roughness`, `indicator_hz`; on the glow,
`glow` (0 by bright day, about 1 at dusk, more at night and in mist) and `min_angle` (a far lamp keeps at least this
size on the eye, so it stays a point of light at 300 m).

**Glow.** Each model has a mesh `<id>_halo`: one quad a lamp, all four corners at the lamp's middle, spread by the
shader and turned to the eye, brought towards the eye by its own size so the body round the lamp does not cut it. A
dark lamp's quad collapses to nothing. Its facing (in `COLOR`) limits a head lamp's glare to the front.

## Levels of detail

`lod_distances(id)` gives [0 to 1, 1 to 2, no longer drawn], from the model's size: about 35, 110 and 900 m for a car,
up to about 64, 197 and 900 m for a trailer. The nearest level has door gaps, handles, lamps in parts, five-spoke
alloys, pleats and straps; the middle level keeps the shape, the glass, every lamp and plate; the farthest is the
silhouette with its glass band, head and tail lamps, plates and one disc a wheel.

## The run-time library

`app/scripts/env/vehicles/vehicle_library.gd` (static; preload by path): `classes()`, `variants(class)`, `ids()`,
`mesh(id, lod)`, `halo_mesh(id)`, `size(id)`, `lod_distances(id)`, `wheels(id)`, `point(id, name)`, `info(id)`,
`material()`, `halo_material()`, `make_multimesh(id, lod, transforms, custom)`, `make_halo_multimesh(...)`,
`pack_custom(...)`, `custom_vec4(...)`, `palette(name)`, `pick_colour(name, u)`, `class_share(class)`,
`variant_share(class, variant)`.

**The binding point:** a traffic system calls `vehicle_mesh(class, variant)` and gets `{"parts": [{"id", "lods":
[Mesh x3], "halo", "offset", "pivot"}], "length", "lod_distances", "palette", "palette2"}`. Each part's origin sits at
`offset` from the vehicle's when the train is straight; a trailer turns about its `pivot` (its kingpin or hitch, in its
own model space), which lies on the part before it at `offset + pivot`.

## Colours and shares

`vehicles.json` `palettes` gives each kind its colours (sRGB) and shares. Cars, as seen on a British motorway in the
2020s: about 21 % greys, 19 % black, 15 % white and pearl, 14 % silver, 15 % blues, 9 % reds, the rest green,
orange, bronze, beige, yellow, purple. Vans are two thirds white; lorry cabs about half white; trailers about half
white; tanks mostly stainless; containers the usual rust, blue, grey, green, brown and orange. `class_shares` and
each model's `share` (or `train_shares`) give how often each is met: cars 74 %, vans 13 %, artics 8 %, rigids
3.5 %, coaches and caravans under 1 % each. `speed_mph` gives each its usual speeds (lorries limited to 56 mph).

## Cost

Per instance: one draw per model and level shared by all its instances (MultiMesh), plus one for the glows; a
vehicle at the nearest level is 5,000 to 12,000 triangles (most under 9,000), at the middle 1,200 to 2,500, far 100
to 300. No textures (0 MB). The glb files are 0.4 to 0.7 MB each, 8.3 MB in all. Frame time on the headset is
not measured: software rendering tells nothing about it.

## Pictures

Made through the app's engine with this shader (lavapipe, not committed): line-ups of every vehicle at each level
from the side, front three-quarter and rear three-quarter by day and at dusk with lamps on; a motorway moment (the
viewer's eye 1.2 m up in the middle lane, a lorry ahead in lane 1, a car alongside at 4 m, two cars at 60 and 150 m)
by day, wet and at night.

## Not done, or not seen

- Wheel spin is checked only as geometry (every wheel vertex within its axle's radius); no moving picture was made.
- The wet look is subtle under an even grey sky; it shows more with a sun or street lamps to reflect.
- No interior beyond the glass's hint; no tipper (the pickup stands in the brief's "pickup or tipper").
- Nothing here places traffic: that is the traffic system's (another piece of the rebuild), through `vehicle_mesh()`.
