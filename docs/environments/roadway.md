# The roadway system

Part of the environments engine: [`docs/environments.md`](../environments.md) has the design and says where each part is.

`app/scripts/env/systems/roadway.gd`, kind `journey` (`moves_viewer: false`): the rebuild of the M1 Grand Tour's
world (the old one, [`motorway.md`](motorway.md), stays as it is until the owner has judged this one). The room
`app/environments/m1_grand_tour_next.env.json` is the old room's document with this system in place of `motorway`
(its id stays `motorway`: the cabin kit asks for that id for the speed, the rain and the wipers). The room is
`hidden` (its document's `room.hidden`): it is not in the viewer's list of rooms, and the dev and assistant
commands open it by its id, `m1_grand_tour_next`.

## The idea

The route is real geometry at true scale, built in chunks along it as the car goes. The viewer's seat stays at the
room's origin as in every room (the app's seat, screen and comfort code assume it): the **world** moves past the car
as one rigid transform each frame (`RoadWorld`'s transform is the inverse of the car's pose), never bent per vertex.
Chunk meshes are in their own frames (metres from the centreline's point at the chunk's start, unrotated) and the
world is rebased when the car is 1.2 km from its origin, so every number near the car is small.

## Files

| File | What it is |
|---|---|
| `systems/roadway.gd` | The system: the drive, the chunks' streaming, the look (time of day, weather, sky, season), the bridges' sound, the signals |
| `systems/roadway/route_data.gd` | The baked route read once: the centreline integrated every 5 m from the records' headings, the road's engineered level, lanes, land, meta, sign plan |
| `systems/roadway/cross_section.gd` | The cross-section at a chainage per carriageway: lanes, hard shoulder or all-lane running, slip roads, crossfall |
| `systems/roadway/chunk_builder.gd` | One chunk as plain arrays, on a worker thread, with its planting packed for the planter |
| `systems/roadway/mesh_kit.gd` | The arrays being built; committed to a surface on the main thread |
| `systems/roadway/furniture.gd` | Low-poly models built once in code: lamp columns (two kinds), markers, phones, pylons, masts, cooling towers, chimneys, turbines, fence and barrier posts |
| `systems/roadway/planting_plan.gd` | Where things grow, plant by plant of the flora library, as plain data; the field grid the land shader shares |
| `systems/roadway/planter.gd` | Draws the plan with the flora library: pooled MultiMeshes per plant and level, put together on a worker thread; the outdoor lights |
| `systems/roadway/traffic.gd` | The traffic agents, drawn with the vehicle library (`vehicle_mesh(class, variant)` is the binding) |
| `shaders/env_roadway_light.gdshaderinc` | The one lighting model every roadway shader includes |
| `shaders/env_roadway_{road,land,struct,sign,halo,horizon}.gdshader` | Paving, land, structures, sign faces, lamp glows, the horizon ring |
| `shaders/env_air.gdshaderinc` | The air (fog) for the flora's and the vehicles' shaders, from one global uniform |

## Chunks

250 m of route each (`chunk_builder.gd CHUNK`). Kept from 1 km behind the car to the view distance ahead: 2.5 km in
clear air (1.8 km at detail low), `1.25 x visibility + 250 m` in haze, rain and fog (600 m at least). Levels of
detail by distance along the route: **0** within 300 m (everything: markings, studs, marker posts, phones, fences,
barrier posts, the verges' planting, the crops), **1** within 1 km (paving and markings, barriers, lamp columns,
gantries and signs, bridges, the boundary hedges, the banks' trees, hedgerows and woods near), **2** beyond (paving
with its edge lines, the land, bridges, gantries and signs, the skyline, hedges and woods). A chunk is asked for its
next level 160 m before it is due.

Building runs on `WorkerThreadPool` (at most three at once); the main thread adds finished chunks, at most 3 ms of a
frame, and frees the old version of a chunk in the same frame. A chunk is one node with up to four surfaces (paving,
land, structures, sign faces), each one draw; its plants go to the planter. Neighbouring chunks share their boundary
rows exactly at every pairing of levels (the test holds the widest gap under 2 cm). At a start or a jump the chunks
within 300 m are built at once (the car's at level 1, the others at 2) without their plants, so the first frame has a
road and the room's build stays short; the workers build them again with their plants within a second or so.
`set_build_sync(true)` builds everything, plants too, in the frame it is wanted (tests, pictures).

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
  **Studs** every 18 m: white on lane lines, red at the nearside edge, amber at the offside edge, green across a slip
  road's mouth. They are retroreflective.
- **Slip roads** (both carriageways): a way off at every junction with one (the sign plan's `no_exit`), a way on
  650 m past every junction with a way off the other way (motorway.gd's rule), and both at every service area. A
  parallel diverge or merge as UK practice has it: an auxiliary lane beside lane 1 for 200 m (developed over a 75 m
  taper), the slip lane parting from it over the last 80 m (a hatched gore 3.5 m wide at the nose), then the slip
  road curving away (radius 600 m on top of the gore's slope) and rising 6 m over 220 m to its give-way line 260 m
  past the nose, some 80 m out from the main road. The slip road's width is kept square to its own line where it
  crosses at an angle. Where it goes after that (the junction's roundabout or bridge) is not built. The boundary
  fence runs outside it.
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
  chimneys, turbines, the eight cooling towers and chimney, the Emley tower. **Farms** far off (250 m to 2.3 km): a
  barn or two and a farmhouse at a corner of one field in twenty.

## The land

The bake holds the land's height and colour at 11 distances across (0, 32, 85, 180, 350, 600 m each side) every
100 m. To 600 m the land is that, smoothed across the columns; beyond it a continuation settles over 1.2 km onto the
corridor's regional height (smoothed over 3 km) with a gentle swell of seeded noise, out to 2.6 km. On the inside of
a bend the land stops short of its radius (0.55 / curvature) so its rows never fold. The horizon ring (2.9 km, the
air's colour) closes the view beyond.

Earthworks: the natural land is cut at 1 in 2.2 and filled at 1 in 2 to meet the road's platform (and any slip road
beside it): the land is clamped into the cone round each platform, so cuttings and embankments come by themselves.
Chalk where the route's flag says.

**Fields** (`planting_plan.gd`, and the same numbers and hashes in `env_roadway_land.gdshader`): a grid turned
0.42 rad off the compass and bent by a slow warp (up to 70 m over 640 m, so the hedge lines curve), columns 260 m
wide (+- 85) and rows 210 m long (+- 80) per column; a third of the fields split across their column at a seeded
place; one column edge in ten carries a lane (tarmac between grass verges, shown from 90 m out from the road, with a
hedge each side). Each field is pasture, rough grass, stubble, ploughed or drilled by its hash and by how green the
land cover is there, with grass margins.

**What the bake would need for a 2.5 km view to the sides**: the land's height and cover out to 2.5 to 3 km either
side (coarser is fine: columns at 1, 1.6 and 2.5 km), a land-cover class rather than an averaged colour (woodland,
arable, pasture, urban, water), the river's line across the route (not only its chainage), the slip roads' and
junctions' own geometry (OpenStreetMap has them), and where emergency areas and hard shoulders are.

## Planting

`planting_plan.gd plan_chunk()` says which plant of the flora library ([`flora.md`](flora.md)) stands where in a
chunk, `{key: {xf, custom}}` in the chunk's frame (key: a flora id, or `<id>@wood` for a tree in a wood); each
transform's origin is the plant's foot on the land mesh's own surface (`chunk_builder.gd surface_height()`: the same
triangles the land is drawn with, so nothing floats or sinks on a bank). Motorway planting, not a meadow:

- **Verges** (the near level): rough grass and wildflower grass, verge grass a and b in small drifts by a slow noise
  along the verge, rows across it to 30 m out. Drifts of flowers every 11 m by chance, of the verge's **character**,
  which changes every 320 m by a seeded choice led by the place: near a junction cow parsley and ox-eye, in a cutting
  cow parsley, ox-eye, knapweed and cowslip, on an embankment rosebay willowherb, ragwort, thistle and knapweed,
  elsewhere buttercup, dandelion, dock, nettle and thistle; only the flowers in season. Poppies at field edges by the
  fence; tall herbs and nettles at the back of the verge; gorse and bramble patches here and there on embankments and
  round bridges; buddleia at bridges' abutments. A planted central reserve has low patches of gorse and bramble.
- **The boundary hedge** just beyond the fence: hawthorn and blackthorn in long runs with gaps, a hedgerow tree now
  and then.
- **Banks**: belts of young trees (ash, birch, hawthorn, wild cherry, oak, sycamore, a little Scots pine) on cuttings
  and embankments over 2.5 m, two rows on banks over 5 m; a lone tree now and then on a low verge.
- **Rivers** (the sign plan's): alder along both banks square to the road, willow further out.
- **Fields**: hawthorn and blackthorn hedges on the field edges (with gateways), hedgerow trees in them (oak, ash,
  sycamore, wild cherry); woods where the land cover is wooded (broadleaf, or one in five a Scots pine plantation),
  their trees on a jittered grid near the road and the edge and a sparse middle further out; crops near the fence,
  by a seeded choice per field and the season (young crop, ripe crop, oilseed rape in flower in spring, stubble,
  a grass ley).
- **Kept off**: the paving and everything inside the barrier line (but a planted reserve), any slip road and its
  verge, the land under bridges, and the faces of verge signs: nothing over 0.8 m stands in the 160 m upstream of a
  verge sign between the paving and beyond the sign.
- **The weak plants close up** are kept far off: the beech's, maple's and willow's thin crowns only over 150 m from
  the road; the gorse shrub and the single bramble (leafless at its far levels) not planted (their patches are).

The **season** (the room's `season` setting: spring, summer, autumn, winter; summer by default) sets the flora's time
of year (`flora_library.gd set_season()`: 0.31, 0.55, 0.785, 0.04 of the year) and which flowers and crops are
planted. The wind (from the south-west, stronger in rain), the wet and the fog go to the plants from the look.

**The planter** (`planter.gd`) pools the plants across chunks: one MultiMeshInstance3D per plant and level of detail,
so a plant costs its few levels' draws however many chunks it grows in. An instance's level goes by its distance
from the car, from the library's own distances: trees at their last mesh level (two at detail high) to 70 % of its
reach, then their impostor to the view's end; a wood's trees give way to their impostor by 60 m; hedges at two mesh
levels (three at high); shrubs and scrub two; grasses, herbs, flowers and crops two (three at high) and their
impostor to the library's end for low plants (scaled by the detail), then the land's colour. Across a level's far end
an instance is drawn in both levels, cross-faded by the library's dithered fade over 12 % of the distance. The pools
are put together on a worker thread when the car has gone 5 m or a chunk has come or gone (a group of a chunk's
plants all in one level is appended whole), and handed to the GPU as whole buffers.

## Traffic

`traffic.gd`: agents on both carriageways' lanes, drawn with the vehicle library ([`vehicles.md`](vehicles.md)):
classes and variants by the library's shares (cars about three quarters, vans, articulated and rigid lorries,
coaches, now and then a car towing a caravan), speeds from each model's own range, body and second colours by its
palettes' shares. The Intelligent Driver Model for following; lane changes signalled for 1.2 s first (overtake on the
right, back to the left; lorries, coaches and caravans never in the offside lane of three or more); one in eight in
lane 1 leaves at the next way off (signalling from 300 m, onto the slip lane where it is clear, queueing at its
give-way line), some join from ways on (signalling, waiting at the end of the auxiliary lane until lane 1 has a gap).
The end of a lane that drops is a stopped vehicle to whoever is in it. A vehicle changing lane counts in both lanes
until it is across, and a lane taken in one round of decisions is seen at once by the next vehicle deciding.
Density: 14 vehicles a km a lane at Traffic 1. The traffic runs in the car's time (the car is a vehicle at 70 mph in
it; the clock runs at the car's real speed over that): a pause holds the road, Motion slows everything alike.
Vehicles appear and go only beyond the view distance ahead or 950 m behind.

The car never brakes for traffic, so nothing in front of it in its lane may be slower, and nothing ever changes speed
in a step (no vehicle's speed changes faster than 8 m/s2, the model's hardest braking): only cars and vans faster
than the car are placed in its lane (and in any lane of its carriageway where that is two lanes wide); nothing
slower may move into its lane anywhere ahead, nor anything that would follow something slower there; a vehicle in it
that is held up within 600 m moves over to either side; one close in front of the car does not brake for a moment's
dip in its leader's speed.

**Drawing**: one MultiMesh per model and level (the library's three, by its distances; nothing beyond 900 m) and one
per model for the lamps' glow while it shows, all in pools made as they are first needed. An articulated lorry is a
tractor and a trailer: the trailer's kingpin is on the tractor's fifth wheel and its axle follows the lane behind,
so it turns through bends; a caravan hangs on its car's tow ball the same way. Each part pitches with the road's
grade. Lamps by the library's bits: running lamps always, head and tail lamps at dusk, at night and in rain and fog,
brake lamps while a vehicle brakes, indicators while it signals and changes lane and at the slips. Wheels turn by the
distance travelled. `night`, the glow, the wet and the air come from the look.

## Light

One model (`env_roadway_light.gdshaderinc`) for every roadway surface, no live light: the sun (its direction from the
hour for the route's latitude near the equinox; it stays put in the sky as the car turns), the sky's hemisphere (from
the sky colours the look sends the sky system), the street lamps' light baked into each vertex by the chunk builder
(a wide, flat luminaire falloff; LOD 2 has none, the lamps' glows carry the far view), the car's two dipped beams (a
flat cut-off raised on the nearside), retroreflection of those beams from signs, studs, markers and paint, fog by
Koschmieder's law from the weather's visibility (25 km clear, 150 m in fog), and the wet (darker surfaces that
mirror the sky and the lamps). Lamp heads glow and a halo MultiMesh adds their glare at night and in fog.

The flora's and the vehicles' shaders are lit by the engine's lights. The planter keeps three directional lights in
the road world that only the plants and the traffic receive (visual layer 20, `planter.gd OUTDOOR_LAYER`): the sun
(the same direction, colour and strength), and the sky's light as two fills (high up from the side away from the
sun, and low from the other side of the sky). The street lamps reach the plants through their brightness: each plant
carries the lamps' light where it stands, and while the lamps are on the fills rise to a lit verge's level and each
plant is made as bright as its own light says. The air reaches them through `env_air.gdshaderinc` (the global
`env_air_fog`: the fog's colour and extinction), the wet through `env_wet` and `flora_wet`.

## The camera and the sky

The app's camera far plane is 200 m. While this room shows, the system sets the viewport camera's far plane to 3.3 km
(put back when the room goes). The room's sky has `far` 16.3 (`sky.gd`): its dome at 3.1 km, its stars at 3.0 and
its Moon at 2.9, beyond the land's 2.6 km.

## Detail

The room's `detail` setting (low, medium, high; medium by default) scales what is drawn, for tuning on the headset:

| | low | medium | high |
|---|---|---|---|
| view distance in clear air | 1.8 km | 2.5 km | 2.5 km |
| plants' density | 0.6 | 1.0 | 1.3 |
| how far their mesh levels reach | 0.7 | 1.0 | 1.3 |
| low plants' impostors reach | 0.7 | 1.0 | 1.2 |
| levels | the last mesh level, then the impostor | two mesh levels (trees one) | three (trees two) |

## Cost

At Watford Gap, clear afternoon, detail medium, rendered (lavapipe; `get_render_info`, what is drawn in view), with
each part hidden in turn to count it:

| Looking | Draws | Triangles | Road | Land | Plants near | Plants far | Vehicles |
|---|---|---|---|---|---|---|---|
| ahead | 160 | 518 000 | 30 / 45 k | 15 / 18 k | 22 / 230 k | 26 / 72 k | 45 / 89 k |
| sideways | 134 | 517 000 | 12 / 44 k | 15 / 18 k | 22 / 230 k | 27 / 72 k | 45 / 89 k |

(draws / triangles; the rest is the cabin and the sky.) About 36 000 plant instances are drawn, in 52 pools; the
field-boundary hedges are most of the near plants' triangles. Headless, counting every instance whether in view or
not (`env_checks.gd measure()`): 202 to 211 draws, 529 000 to 548 000 triangles (by the traffic of the moment), 3 lights, 3 801 particles, 93 MB of texture on the headset (the flora's 68 MB and the sign atlas). The room's budget
is the roadway's allowance (`env_checks.gd SYSTEM_ALLOWANCE`: 350 draws, 900 000 triangles, 3 lights, 128 MB).
Nothing had to be cut to reach the targets; what keeps it there: the pools (a plant's levels are its draws, whatever
the number of chunks), trees at their last mesh level only (their nearest levels are 20 000 to 65 000 triangles),
woods' trees as impostors from 60 m, the grasses' and flowers' impostors ending where the land's colour carries them.
Not measured: the GPU time on the headset (overdraw of the cut-out impostors over fields and woods is the risk).

Build: the route's first read takes about 0.7 s, every flora mesh and texture about 3.7 s the first time in a run
(textures decoded for a GPU without ASTC; on the headset they load as they are), the vehicle models 0.2 s; all of
them in the room's load, not when they first come into view. Under lavapipe the first build of the room took 8 to
10 s, against 2.4 s headless: the rest is the software renderer compiling the shaders on first use. The room's
second build is the chunks round the car without their plants.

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
`car_rates()`, `chunk_info()`, `settled()`, `set_build_sync(on)`, `traffic()`, `planter()`, `route()`,
`view_distance()`, `world()`, `chunk_node(k)`.

The plants' and the traffic's MultiMeshes are in the group `env_outside` (`env_checks.gd OUTSIDE`): scenery outside
the car that goes by, which no ray check reads.
