# The roadway system

Part of the environments engine: [`docs/environments.md`](../environments.md) has the design and says where each part is.

`app/scripts/env/systems/roadway.gd`, kind `journey` (`moves_viewer: false`): the rebuild of the M1 Grand Tour's
world (the old one, [`motorway.md`](motorway.md), stays as it is until the owner has judged this one). The room
`app/environments/m1_grand_tour_next.env.json` is the old room's document with this system in place of `motorway`
(its id stays `motorway`: the cabin kit asks for that id for the speed, the rain and the wipers).

## The idea

The route is real geometry at true scale, built in chunks along it as the car goes. The viewer's seat stays at the
room's origin as in every room (the app's seat, screen and comfort code assume it): the **world** moves past the car
as one rigid transform each frame (`RoadWorld`'s transform is the inverse of the car's pose), never bent per vertex.
Chunk meshes are in their own frames (metres from the centreline's point at the chunk's start, unrotated) and the
world is rebased when the car is 1.2 km from its origin, so every number near the car is small.

## Files

| File | What it is |
|---|---|
| `systems/roadway.gd` | The system: the drive, the chunks' streaming, the look (time of day, weather, sky), the bridges' sound, the signals |
| `systems/roadway/route_data.gd` | The baked route read once: the centreline integrated every 5 m from the records' headings, the road's engineered level, lanes, land, meta, sign plan |
| `systems/roadway/cross_section.gd` | The cross-section at a chainage per carriageway: lanes, hard shoulder or all-lane running, slip roads, crossfall |
| `systems/roadway/chunk_builder.gd` | One chunk as plain arrays, on a worker thread |
| `systems/roadway/mesh_kit.gd` | The arrays being built; committed to a surface on the main thread |
| `systems/roadway/furniture.gd` | Low-poly models built once in code: lamp columns (two kinds), markers, phones, pylons, masts, cooling towers, chimneys, turbines, fence and barrier posts |
| `systems/roadway/planting_plan.gd` | Where things grow, as plain data (for the flora library) |
| `systems/roadway/planting_placeholder.gd` | The plan drawn as grey-green stand-ins (one file, to be replaced) |
| `systems/roadway/traffic.gd` | The traffic agents and their drawing; `vehicle_mesh(class, variant)` is the stand-in to rebind |
| `shaders/env_roadway_light.gdshaderinc` | The one lighting model every roadway shader includes |
| `shaders/env_roadway_{road,land,struct,sign,halo,vehicle,horizon}.gdshader` | Paving, land, structures (and stand-in plants), sign faces, lamp glows, vehicles, the horizon ring |

## Chunks

250 m of route each (`chunk_builder.gd CHUNK`). Kept from 1 km behind the car to the view distance ahead: 2.5 km in
clear air, `1.25 x visibility + 250 m` in haze, rain and fog (600 m at least). Levels of detail by distance along the
route: **0** within 300 m (everything: markings, studs, marker posts, phones, fences, barrier posts, all planting),
**1** within 1 km (paving and markings, barriers, lamp columns, gantries and signs, bridges, trees and hedges, wood
blocks), **2** beyond (paving with its edge lines, the land, bridges, gantries and signs, the skyline, wood blocks).
A chunk is asked for its next level 160 m before it is due.

Building runs on `WorkerThreadPool` (at most three at once); the main thread adds finished chunks, at most 3 ms of a
frame, and frees the old version of a chunk in the same frame. A chunk is one node with up to five surfaces (paving,
land, structures, sign faces, planting stand-ins), each one draw. Neighbouring chunks share their boundary rows
exactly at every pairing of levels (the test holds the widest gap under 2 cm). At a start or a jump the chunks
within 300 m are built at once (level 1) so the first frame has a road. `set_build_sync(true)` builds everything in
the frame it is wanted (tests, pictures).

## The road

- **Line**: the records' headings interpolated and integrated every 5 m from the route's start; `pose(s)` and
  `point(s, x)`. The land's columns and the junctions' chainages are the bake's.
- **Level**: the land under the route (the record's elevation) smoothed with a Gaussian of 260 m and held to 4 %;
  a Catmull-Rom curve between records. The road is engineered: it does not follow every bump.
- **Cross-section** (UK practice): central reserve 2.2 m (grass, or paved under a concrete barrier), hard strips,
  lanes 3.65 m, a hard shoulder 3.3 m where the road has three lanes or fewer and all-lane running (a hard strip
  only) where it has four or more (the bake gives a lane count, nothing about hard shoulders: that rule is this
  system's), 2.5 % crossfall to each verge. The lane count is the commonest over a kilometre with no run under
  1.2 km; a change tapers over 100 m.
- **Markings**: offside edge line, lane lines (2 m mark, 7 m gap), nearside edge line, a wide broken line beside an
  auxiliary lane, chevrons in a diverge's or merge's gore, slip road edges, a give-way line at a slip road's end.
  **Studs** every 18 m: white on lane lines, red at the nearside edge, amber at the offside edge, green at the
  auxiliary lane. They are retroreflective.
- **Slip roads** (both carriageways): a way off at every junction with one (the sign plan's `no_exit`), a way on
  650 m past every junction with a way off the other way (motorway.gd's rule), and both at every service area.
  An auxiliary lane beside lane 1 for 240 m (tapered over 100 m), the gore opening over the last 90 m, the nose,
  then the slip road curving away and rising 6 m over 260 m to its give-way line 400 m on. Where it goes after that
  (the junction's roundabout) is not built.
- **Barriers**: the reserve's from the route's flags: concrete step barrier, a double-sided steel beam, or a planted
  reserve with a steel beam each side; verge barriers where the road is on a viaduct, on a bank over 3.5 m, or near
  a bridge.
- **Furniture**: lamp columns where the route is lit (motorway.gd `lamp_plan()`: twin-arm central columns every 42 or
  63 m, single-arm verge columns every 36 m), marker posts every 100 m, an emergency telephone every kilometre on
  roads with a hard shoulder, the boundary fence (posts every 3 m, two wires), timber noise barriers by towns.
- **Signs** from the plan as motorway.gd reads it (route_data.gd `_plan_signs()` is the same rules): verge signs
  1.6 m behind the paving's edge, 1.5 m up, their posts and backs; ADS gantries are portals over their carriageway,
  signal gantries cantilevers on three-lane roads and portals on wider ones, a lane signal over each lane (blank, or
  the amber 50 in fog and storms).
- **Bridges**: overbridges from the meta at their chainage, width and skew, 5.3 m clear: family A (the 1959 M1
  design: four spans, slim wall piers in the reserve and at the verges, bank seats), family B (two spans, a pier of
  round columns, solid abutments with wing walls), rail (steel, two spans), foot (a slim deck on three columns), and
  the services' restaurant bridges. The crossing road leads off each end down a bank to the land and on along it
  120 m. Rivers (the sign plan's list): a channel carved across the land, water in it, the road's deck edges and
  parapets over it, abutments at its banks.
- **Landmarks and skyline** at their true places: pylons (lattice, three crossarms), masts with their red lamps,
  chimneys, turbines, the eight cooling towers and chimney, the Emley tower.

## The land

The bake holds the land's height and colour at 11 distances across (0, 32, 85, 180, 350, 600 m each side) every
100 m. To 600 m the land is that, smoothed across the columns; beyond it a continuation settles over 1.2 km onto the
corridor's regional height (smoothed over 3 km) with a gentle swell of seeded noise, out to 2.6 km. On the inside of
a bend the land stops short of its radius (0.55 / curvature) so its rows never fold. The horizon ring (2.9 km, the
air's colour) closes the view beyond.

Earthworks: the natural land is cut at 1 in 2.2 and filled at 1 in 2 to meet the road's platform (and any slip road
beside it): the land is clamped into the cone round each platform, so cuttings and embankments come by themselves.
Chalk where the route's flag says. Fields: a grid turned 0.42 rad off the compass, columns 260 m (± 55), rows 210 m
(± 60) per column (`planting_plan.gd`, and the same numbers and hash in `env_roadway_land.gdshader`): pasture, rough
grass, stubble, ploughed or drilled by each field's hash and by how green the land cover is there; grass margins.

**What the bake would need for a 2.5 km view to the sides**: the land's height and cover out to 2.5 to 3 km either
side (coarser is fine: columns at 1, 1.6 and 2.5 km), a land-cover class rather than an averaged colour (woodland,
arable, pasture, urban, water), the river's line across the route (not only its chainage), the slip roads' and
junctions' own geometry (OpenStreetMap has them), and where emergency areas and hard shoulders are.

## Planting (the flora library's to draw)

`planting_plan.gd plan_chunk()` gives per chunk `{kind: {xf: [Transform3D], custom: PackedColorArray}}` in the
chunk's frame (the basis carries the size; custom: seed, variety, density, age). Kinds: `verge_grass`, `tall_herb`,
`flowers` (verges and banks, level 0 only), `hedge` (4 m runs on field edges beyond the fence, with gateways),
`scrub` and `tree` (on banks over 2 m, and hedgerow trees), `wood` (trees on a 7.5 m grid inside wooded fields near
the road; a whole block as one transform further out, custom.b 1), `reserve_shrub`. Wooded fields: a field is a wood
when its hash is under the route's woodland share on that side. The stand-ins (`planting_placeholder.gd`) are one
merged mesh per chunk on the structure material.

## Traffic

`traffic.gd`: agents on both carriageways' lanes, the Intelligent Driver Model for following, lane changes (overtake
on the right, back to the left; lorries and coaches never in the offside lane of three or more), cars about 70 mph,
lorries 56, coaches 62; one in eight in lane 1 leaves at the next way off (onto the slip lane where it is clear,
and queues at its give-way line), some join from ways on (they wait at the end of the auxiliary lane until lane 1
has a gap). A vehicle changing lane counts in both lanes until it is across, and a lane taken in one round of
decisions is seen at once by the next vehicle deciding. Density: 14 vehicles a km a lane at Traffic 1. The traffic runs in the car's time (the car is a
vehicle at 70 mph in it; the clock runs at the car's real speed over that): a pause holds the road, Motion slows
everything alike. Vehicles appear and go only beyond the view distance ahead or 950 m behind. The car's lane ahead of
it is kept for vehicles faster than it (the car never brakes for traffic): only cars and vans go into it, one held
up within 150 m ahead moves out to either side, and one within 25 m (and any close in front of that one) is kept
faster than the car without braking. Drawn as one MultiMesh per class (car,
van, rigid lorry, articulated lorry, coach) with `vehicle_mesh(class, variant)` (stand-in boxes); lamps at dusk,
night, rain and fog, brake lamps when slowing, glows after dark.

## Light

One model (`env_roadway_light.gdshaderinc`) for every surface, no live light: the sun (its direction from the hour
for the route's latitude near the equinox; it stays put in the sky as the car turns), the sky's hemisphere (from the
sky colours the look sends the sky system), the street lamps' light baked into each vertex by the chunk builder (a
wide, flat luminaire falloff; LOD 2 has none, the lamps' glows carry the far view), the car's two dipped beams (a
flat cut-off raised on the nearside), retroreflection of those beams from signs, studs, markers and paint, fog by
Koschmieder's law from the weather's visibility (25 km clear, 150 m in fog), and the wet (darker surfaces that
mirror the sky and the lamps). Lamp heads glow and a halo MultiMesh adds their glare at night and in fog.

## The camera and the sky

The app's camera far plane is 200 m and the sky's dome is drawn 190 m off. While this room shows, the system sets
the viewport camera's far plane to 3.3 km (put back when the room goes) and the sky's dome `radius` uniform to
3.1 km after every change it sends the sky (the sky system resets it). The sky's stars and Moon are still drawn at
185 and 178 m and can show in front of far land at night: a `far` parameter in `sky.gd` would be the clean fix.

## Comfort

As motorway.gd: faster and nearer than the limits for scenery that goes by, and `comfort_for()` reports nothing.
The car's body follows the road's heading, gradient and crossfall through a critically damped spring (2.2 rad/s);
the room's test holds its rates under 3 deg/s yaw, 1 deg/s pitch and roll over 20 km. It rolls 1.4 degrees with
the crossfall (the nearside is lower), as a car does.

## Signals and calls

Channels: `journey.speed`, `journey.progress`; `weather.rain` and `weather.wet` through the weather system it leads
(`weather.gd lead()`). Rain beds `rain_roof`, `rain_windscreen`, `rain_glass`, `rain_drops` get `external_gain` under
a road or rail bridge; `bridge_whoosh` and `thunder_roll` are played. For the cabin kit: `speed_mph()`,
`rain_level()`, `wet_level()`, `wiper_phase()`, `day_level()`. Also `current_km()`, `under_bridge()`,
`bridge_shelter()`, `matrix_active()`, `lightning_glow()`, `nearest_sign_key()`, `overbridge_count()`,
`overbridge_km(i)`, `junctions()`, `sign_schedule(direction)`, `flow_volumes()`; tests and tools: `car_pose()`,
`car_rates()`, `chunk_info()`, `settled()`, `set_build_sync(on)`, `traffic()`, `route()`, `view_distance()`,
`world()`, `chunk_node(k)`.
