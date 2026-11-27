# The motorway system

Part of the environments engine: [`docs/environments.md`](../environments.md) has the design and says where each part is.

`app/scripts/env/systems/motorway.gd`, kind `journey` (`moves_viewer: false`). A real road comes to a car that sits
still: 70 mph (31.29 m/s) while the film plays, 78 % of that before and after, none while it is paused; the room's
Motion setting scales it (the room binds `speed_scale` to `comfort.motion`) and under a quarter it does not go. The
speed changes at 1.5 m/s2. Built for the **Real drives** category (`category: "drive"`).

## Comfort

This system goes faster and nearer than the limits `env_checks.gd` sets for scenery that goes by (`FLOW_MAX_DEG`,
`FLOW_NEAREST`, `FLOW_ACCEL`), and the road shows all round the picture. Its `comfort_for()` reports nothing and
its `flow_volumes()` are the verges beside the cabin only, so the comfort check passes a room that uses it without
having judged the road ahead. Tried on the headset on 2026-11-26 from the back seat for a quarter of an hour: fine.

## The route's files (`app/environments/routes/`)

A room names a route (`route: "m1"`), never a file; the files of each route are a table in the system.

| File | What it is | Licence |
|---|---|---|
| `m1_route.bin` | The M1, 310.03 km, a record every 100 m (3,101 of 76 bytes): heading, curvature, elevation, grade, the land's height and colour at 11 distances across (600 m either side), and flags (lit, lamp kind, barrier, viaduct, chalk, woodland each side), town, valley mist | ODbL 1.0 / CC-BY 4.0 |
| `m1_route_meta.json` | 54 junctions, 10 service areas, 279 bridges over the road (chainage, width, skew, road/rail/foot), 649 things on the skyline (pylons, masts, turbines, chimneys), 5 landmarks | ODbL 1.0 |
| `m1_signs_atlas.png` + `.json` | The 167 sign faces on one 2048 x 4096 sheet, with each face's place and its real size in millimetres | OGL 3.0 / CC0 |
| `m1_sign_plan.json` | Which face stands where. Every face says something particular (a junction's number, a road, miles), so each stands only where it is true | CC0 |
| `uk_trees_impostors.png` | 4 x 4 cut-out trees and hedge shrubs | CC0 |

`tools/m1_signs` bakes the atlas from the sign library's sources (`Program.cs` has the command). Nothing in the
repository makes the route's `.bin`, the `.json` beside it or the tree sheet: they were baked outside it.

## How it is drawn (seven draws)

1. **`MotorwayRoad`** (`env_motorway_road.gdshader`): both carriageways, markings, studs, wet reflections, the street
   lamps' light under each column, the car's own beams. Everything along the road is drawn from the chainage wrapped
   every 1,260 m: the whole chainage in a 32-bit float is good to 3 cm, which shows as a judder at 31 m/s.
2. **`MotorwayTerrain`** (`env_motorway_terrain.gdshader`): the land either side. The whole route is in two textures
   (11 columns, a row a sample) made once; each vertex reads the four cells round where it is on the route. Nothing is
   written while the car goes. `motorway.gd ground_y()` is the same sum, so trees stand on the land.
3. **`MotorwayTrees`**, 4. **`MotorwaySigns`**, 5. **`MotorwayHardware`** (boxes), 6. **`MotorwayTowers`**
   (cylinders), 7. **`MotorwayHalos`**: MultiMeshes. Their instances are written every 10 m of road, where they
   stand then, in the room's frame with the road straight; the shaders (`env_motorway_place.gdshaderinc`) bring each
   one on by how far the car has gone since, times its own speed (1 by the road; a vehicle has its own), and bend it
   with the road. The trees are written in a frame of their own, half way between the others.

The road's bend and rise are a profile the system writes every frame (`env_motorway_common.gdshaderinc`): 32 slots
over the 214 m that are drawn in full, and 40 more, one every 100 m, to 4 km. Bridges (to 1.5 km), the skyline and
the landmarks (to 4 km) are placed where they truly are and as big as they are; whatever is further than 160 m is
drawn nearer along the eye's own ray (`mw_fit`), into the 14 m behind, in its true order: the camera's far plane is
200 m and the sky's Moon is 178 m off. Near things come out of the distance through a screen-door fade; far things
out of the haze (`mw_haze`).

Measured headless on the desktop (2026-11-26): a frame costs 0.07 ms, a placing 0.4 to 0.7 ms about three times a
second at 70 mph. Before, every frame wrote every instance: 0.9 ms.

## What is by the road

- **Signs** from the plan and the route's own junction and service-area chainages: the advance sign a mile before
  a junction, its gantry half a mile before, 300/200/100 yard countdown markers at every junction with a way off,
  the exit sign at the nose, a route confirmatory sign 1,200 m past every junction (a face for each, with the miles from there), a service area's sign, "Tiredness
  can kill" before every service area; a river's or a canal's name 40 m before the road crosses it (15 rivers and
  4 canals, where OpenStreetMap has them under an M1 bridge); a lane-signal gantry every 800 m (amber 50 in fog and storms); a marker post
  every 100 m and an emergency telephone every mile. The plan puts a signal gantry in any length over 900 m with no sign, and the room's test holds the gap under 940 m (30 s).
  Signs are their real size; the verge is clear of hedge and tree for 80 m before each.
- **Slip roads**: a way off and a way on at every junction that has one (`slip_at()`), a lane beside lane 1 that leaves over the
  land, nothing growing on them. No markings change on the main carriageway there, and no traffic uses them.
- **Lamps** every 42 m on the stretches the route says are lit, sodium of the kind it says.
- **Traffic**: each lane a line of vehicles at its own speed, placed from the odometer (a pause holds the road):
  slower in lane 1, the odd faster car in lane 3, three lanes the other way (lorries in their lane 1).
- **Trees**: a hedge at the fence, a belt on the bank, woods behind where the route has woodland.

## Light and weather

`time_mode` and `weather_mode` set the sky system's parameters (one `set_params()` when something has changed, not
every frame) and lead the weather system's rain (`weather.gd lead()`). After dark the sky's and the sun's light fall
to next to nothing (`mw_light`): the road is lit by the car's beams and the street lamps, and by sheet lightning in
a storm (a 1.15 s swell, never a flash; off with Flickering lights). Under a road or rail bridge the rain beds'
`external_gain` dips and `bridge_whoosh` plays.

Channels: `journey.speed`, `journey.progress`; `weather.rain` and `weather.wet` come from the weather system it
leads. For the cabin and tests: `current_km()`, `speed_mph()`, `rain_level()`, `wet_level()`, `day_level()`,
`wiper_phase()`, `under_bridge()`, `bridge_shelter()`, `matrix_active()`, `junctions()`, `sign_schedule()`,
`slip_at()`, `ground_y()`, `placed_counts()`.
