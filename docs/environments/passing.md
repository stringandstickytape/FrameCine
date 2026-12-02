# The passing system

Part of the environments engine: [`docs/environments.md`](../environments.md) has the design and says where each part is.

`scripts/env/systems/passing.gd`, with `scripts/env/systems/passing/shape_mesh.gd` (the mesh the scenery is written
into), `scripts/env/systems/passing/shapes.gd` (the shapes) and four shaders: `shaders/env_passing.gdshader`,
`env_passing_lights.gdshader`, `env_passing_ground.gdshader` and `env_passing_beam.gdshader` (rotating volumetric
lighthouse beams, built only when a landmark emits a beam). Kind `journey`; it provides `flow`.

## What it is

Scenery that goes by outside a cabin's windows. The viewer never moves (`moves_viewer` false); the scenery does.

- **The journey is as long as the film.** The cabin's place along its way (`travel`) follows the film's position:
  at the journey's speed, a minute into the film is a minute along the way.
- **A pause holds it.** The cabin slows to a stop, no faster than the comfort limit, and stays where it is.
- **A seek goes dark and moves.** The scenery fades to black, the cabin is put where the film now is, and the
  scenery comes back. Nothing jumps in sight.
- **A film of known length arrives.** With `arrive` on, the route is the film's length at the journey's speed, less
  the distance the slowing for the end saves; the cabin slows gently and stops at the route's end as the film ends.
- **A film with no length never arrives.** A live stream has no route's end: the journey goes on, and its progress
  goes by the time watched (half way after an hour), as `film.progress` does.

All the bands and landmarks are one mesh (one draw), their points of light a second, the ground a third. Nothing
is moved on the CPU: each tick sets the shaders' uniforms, and the shaders carry the scenery past.

## The way's frame

The cabin goes along the room's Z axis (`forward` towards -Z, `backward` towards +Z), or straight vertically upward
along +Y (`up`, used by `sky_lift` while keeping shapes oriented upright in world space).

| | Forward | Backward | Up |
|---|---|---|---|
| along | (0, 0, -1) | (0, 0, 1) | (0, 1, 0) |
| across (to the right of the way it goes) | (1, 0, 0) | (-1, 0, 0) | (1, 0, 0) |
| up | (0, 1, 0) | (0, 1, 0) | (0, 0, -1) |

A point (a, y, t) of the way's frame (a across, y up, t along, ahead positive) is `across * a + up * y + along * t` in
the room's frame (for `up`, the scenery shader translates vertically by `travel` along Y while keeping shapes upright).
The system's nodes have identity transforms in the room. A shape is written in the way's frame about its item's foot
(`shape_mesh.gd` has the vertex format).

## Parameters

| Name | Type | Default | What |
|---|---|---|---|
| `facing` | enum forward, backward, up | forward | which way the cabin goes (`up` ascends vertically along +Y) |
| `speed` | float 0..12, live, motion (max 12) | 1.0 | metres a second under way |
| `arrive` | bool | true | with a film of known length, slow down and stop at the route's end |
| `bands` | list (max 10) of object | [] | the scenery that comes round (below) |
| `landmarks` | list (max 12) of object | [] | things that stand once on the route (below) |
| `ground` | list (max 12) of object | [] | strips of ground or water (below) |
| `light` | float 0..2, live, brightness | 1.0 | the scenery's light: 1 as the sky lights it |
| `sky_light` | bool | true | lit by the room's sky system (as the vista is) |
| `night` | color, live | `#1b2236` | the light without a sky system |
| `glow` | float 0..2, live, brightness | 0.6 | the cabin's own light on what passes close |
| `glow_colour` | color, live | `#ffc27a` | |
| `glow_reach` | float 1..20 | 6.0 | metres from the way's line at which the glow is gone |
| `glow_half_length` | float 0.5..30 | 3.0 | how far ahead and astern of the origin the cabin's windows reach |
| `windows` | float 0..2, live, brightness | 1.0 | the lit windows of the scenery (`ShapeMesh.M_WINDOW`) |
| `lights` | float 0..2, live, brightness | 1.0 | the scenery's points of light |
| `moon_road` | float 0..2, live, brightness | 1.0 | the Moon's road on the water: 1 as the room's sky makes it (none without a Moon in that sky) |
| `mist` | float 0..1, live, brightness | 0.0 | mist that takes the far scenery |
| `mist_colour` | color, live | `#3a4250` | |
| `spill` | float 0..4 | 1.0 | how much the near scenery catches the screen's light |
| `beam_spin` | float 0..2, live, motion (max 2) | 1.0 | lighthouse beam rotation speed scale (1.0 ≈ 0.55 rad/s, ~11.4 s/rev; Motion scales it, 0 holds still) |
| `tunnel` | float 0..1, live | 0.0 | scales all passing scenery, lights, ground and beams smoothly down to pitch black for railway tunnels (pair with `sky.blackout`) |
| `ground_vis` | float 0..1, live | 1.0 | scales the ground strips' visibility (hiding `_ground` cleanly when 0 so 360-degree space and Earth shine below on `sky_lift` and `moon_ferry`) |

### A band

Many of one shape on a loop that comes round again. `buoy` is a channel buoy on the water line: a can, a staff
and a red or green light. Its colour marks the channel's side, so the band's `colour` is not used. `telegraph` is a
tall wooden railway pole with dual cross-arms and porcelain insulators; `pine` is a tiered winter conifer (with snow
caps when placed over snow); `birch` is a slender white-barked winter birch with bare twigs; `mesa` is a flat-topped
Southwest canyon butte with stepped talus slopes; `cactus` is a multi-armed desert saguaro; `cloud_bank` is a
layered drifting cumulus puff for high-altitude air journeys; `kelp` is a tall swaying giant kelp stalk with ribbon
fronds; `sea_rock` is a craggy underwater basalt and coral outcrop; `highway_lamp` is a tall motorway sodium lighting
column with curved outreach arm; `gantry` is a motorway steel sign gantry with illuminated reflective directional board;
`tether_ring` is an orbital elevator guide collar with warning beacons; `dust_devil` is a towering ochre Martian dust
vortex funnel; and `mars_rock` is an angular iron-oxide Martian boulder outcrop.

| Field | Type | Default | What |
|---|---|---|---|
| `shape` | enum `Shapes.BANDS`, required | | what stands in the band |
| `side` | left, right, both | both | which side of the way |
| `near` | float 3..170 | 6 | the nearest its feet stand from the way's line |
| `far` | float 3..170 | 12 | the furthest (made at least `near`) |
| `count` | int 1..600 | 40 | how many |
| `length` | float 60..340 | 240 | the loop's length |
| `seems` | float 1..200 | 1 | how many times further off it seems than it is drawn; it goes by that much slower |
| `height` | float -40..40 | 0 | its feet's height |
| `size` | float 0.1..6 | 1 | times its natural size |
| `colour` | color | the shape's own (`Shapes.COLOURS`) | its main colour |
| `seed` | int 0..100000 | 0 | another arrangement of the same |
| `presence` | list (max 8) of [route fraction 0..1, 0..1] | [[0, 1]] | where along the route it stands, and how much of it |

A shape that stands end to end in a row (a key of `Shapes.SEGMENT`: hedge, fence, ridge) has `length` over its segment
items (rounded down; the loop is that many segments long), all at `near`; `count` does not apply. Any other shape has
`count` items, each at its own place along the loop and across from `near` to `far`, a little larger or smaller.
Where a band's presence is under 1, items drop out in their order: at 0.5, half of them show.

### A landmark

Something that stands once on the route: it comes into view ahead, passes and goes astern. `steamer` is a
sternwheel river steamer at anchor, with two deck houses, twin stacks, lit windows facing the way and six lights.
Its stern wheel has twelve paddles, two rims and spokes on an axle across the way. `pier` is a lit harbour pier with
bollard pilings, a timber deck, a dark-roofed passenger terminal shed with glowing windows, a roof lantern and nine
warm lights along the quay. `lighthouse` is a harbour breakwater stone mound with a tapered cylindrical tower, red
stripe band, gallery, lit lantern room (three lights) and two opposite rotating volumetric beam cones drawn into
`PassingBeams` (`env_passing_beam.gdshader`, one additive draw, zero live lights). `ship` is a distant ocean liner at
sea with a dark hull, white stepped superstructure decks, two raked striped funnels, masts, lit cabin portholes and
eight navigation/deck lights. `ferry_port` is a 1990s cross-Channel Ro-Ro ferry terminal with concrete quay, glazed
departure hall and elevated boarding gangway, twin-tower vehicle linkspan gantry with hazard bases and amber clearance
bar, four high-mast sodium/halide floodlight towers and berth alignment lights. `freighter` is a night container cargo
ship with stacked multi-coloured containers, tall white aft bridge superstructure, lit accommodation windows, deck
floods, steaming lights and bridge-wing navigation light. `signal` is a railway semaphore post with ladder, angled
blade and emerald/amber signal lamp; `station` is a raised wayside railway platform with timber canopy, warm globe
lamps and lit waiting-room windows; `water_tower` is a timber-stave railway water tank on braced trestle legs with
conical roof, water spout and warning lantern; `airship_mast` is a 36 m lattice steel mooring tower with glazed
illuminated passenger boarding gallery, nose cone and red aviation beacons; and `airport` is a 1960s jetport terminal
with cantilevered roof, glowing panoramic departure bays, canted glass control tower and blue taxiway edge lights.
`sunken_wreck` is a tilted 18th-century timber galleon hull with broken masts and glowing stern gallery; `hydro_vent` is
a dark mineral deep-sea volcanic chimney cluster with glowing fissures; `services` is a floodlit motorway service area
with illuminated fuel canopy, glazed amenity hall and warm parking lamps; `ocean_platform` is an equatorial sea-anchored
elevator launch rig with caisson legs, gantry frame and beacons; `orbital_station` is a glowing high-orbit docking ring
station with solar arrays and approach lights; `lunar_base` is a lunar Crater outpost with geodesic glass domes, airlock
tunnels and perimeter landing lights; and `mars_base` is a red-planet night colony of glowing pressurised geodesic domes,
pressurised corridors and communications masts.

| Field | Type | Default | What |
|---|---|---|---|
| `shape` | enum `Shapes.LANDMARKS`, required | | what it is |
| `at` | float 0..1, required | | its place on the route, as a fraction |
| `ahead` | float -400..400 | 0 | metres further along the way than `at` (negative: before it) |
| `side` | left, right | left | which side of the way |
| `distance` | float 3..170 | 8 | metres from the way's line |
| `height` | float -40..40 | 0 | its foot's height |
| `size` | float 0.1..6 | 1 | times its natural size |
| `colour` | color | the shape's own | its main colour |
| `seed` | int 0..100000 | 0 | another arrangement of the same |

With no route's end (a film with no length), a landmark at 0 (the place the journey starts from) is there, with its
`ahead`; the others never come.

**A fraction is not a distance.** A place on the route is a fraction of it, and the route is as long as the film: at
1 m/s, 0.99 is 72 m before the end of a film of two hours and 54 m before the end of one of ninety minutes. So what
must stand together is set out from one place in metres, with `ahead`: a landing's lamp at `at` 1.0, `ahead` 5 stands
5 m past the middle of its wharf in a film of any length. (Until 2026-11-10 there was no `ahead`. The Showboat's
landing lamp at 0.985 and its moored steamer at 0.992 were 216 m and 115 m short of the wharf in a film of two hours:
the hall tied up at a landing with nothing on it.)

**A landmark's clearing.** No band's item stands on the ground a landmark stands on (a hedge through a wharf's shed,
reeds through a moored boat, a willow on a bridge's road). `Shapes.clearing()` gives that ground as half its length
along the way and its nearest and furthest edge across it (signed as the way's frame is: left negative); a shape
with none gives nothing. The margins past the shape itself are for what reaches (below, `REACH`).

| Landmark | Half its length along | Across |
|---|---|---|
| `bridge` | 4.25 | both sides, out to its distance + 9 |
| `wharf` | 11.5 | its distance - 2 to its distance + 11 |
| `boat` | 8.5 x size | its distance -+ (size + 0.5) |
| `tower` | 20 x size | its distance -+ 8 x size |
| `lamp` | | none |
| `steamer` | 28 x size | its distance -+ (4.5 x size + 1) |
| `pier` | 34 | its distance - 6 to its distance + 22 |
| `lighthouse` | 20 x size | its distance - 5 x size to its distance + 14 x size |
| `ship` | 50 x size | its distance -+ 8 x size |
| `ferry_port` | 38 | its distance - 6 to its distance + 24 |
| `freighter` | 46 x size | its distance -+ 8 x size |
| `signal` | 4 x size | its distance - 2 x size to its distance + 2.5 x size |
| `station` | 22 | its distance - 2 to its distance + 14 |
| `water_tower` | 9 x size | its distance - 4 x size to its distance + 10 x size |
| `airship_mast` | 14 x size | its distance - 6 x size to its distance + 14 x size |
| `airport` | 38 | its distance - 6 to its distance + 24 |
| `sunken_wreck` | 18 x size | its distance - 6 x size to its distance + 8 x size |
| `hydro_vent` | 10 x size | its distance - 5 x size to its distance + 7 x size |
| `services` | 32 | its distance - 4 to its distance + 24 |
| `ocean_platform` | 24 x size | its distance - 14 x size to its distance + 16 x size |
| `orbital_station` | 24 x size | its distance - 14 x size to its distance + 16 x size |
| `lunar_base` | 32 | its distance - 6 to its distance + 24 |
| `mars_base` | 32 | its distance - 6 to its distance + 24 |

The scenery's shaders get them as `landmark_clear` (one a landmark), and `band_extent` for each band: how far one of
its items runs on along the way from its foot (a row's piece: its `SEGMENT` length; else 0). An item whose run along
the way overlaps a landmark's clearing and whose foot is inside it across is drawn at nothing. A band that goes by at
the landmark's pace (`seems` 1) keeps its place against it, so this holds for the whole time both are in view.

### A ground strip

| Field | Type | Default | What |
|---|---|---|---|
| `side` | left, right, both | both | which side of the way |
| `from`, `to` | float 0..175, required | | metres from the way's line |
| `height_from`, `height_to` | float -40..40 | 0 | its height at each edge |
| `kind` | water, grass, path, field, snow, sand, stone, sea, cloud_deck, seabed, asphalt, regolith | grass | what it is |
| `colour` | color | the kind's own | water `#0c1218`, grass `#1a2414`, path `#3b362c`, field `#201c16`, snow `#c8ccd6`, sand `#4a4232`, stone `#34322e`, sea `#08101c`, cloud_deck `#647490`, seabed `#18343a`, asphalt `#181a1f`, regolith `#484440` |

A strip runs 175 m ahead and astern. It stands still; its pattern goes by. `sea` draws a full 360-degree circular sea
disc out to 185 m (`SEA_HORIZON`) with an outer skirt rising to eye height (`1.2 m`) so open ocean meets the sky dome
cleanly all round with no edge gap; its shader blends ocean swells, open-sky Fresnel reflection and a broader
(`SEA_MOON_ROUGH` 0.16) Moon's road seamlessly into `sky_low` at the horizon. `cloud_deck` draws the same 360-degree
disc and horizon skirt far below an airborne cabin (`height_from` down to `-40 m`), shading billowing moonlit cloud tops
with subtle sleeping-town light glowing through rare cloud rifts and blending cleanly into the horizon. `seabed` shades
rippled ocean-floor sand crossed by an animated turquoise caustic web (`salon_1870`); `asphalt` shades damp night
motorway tarmac with subtle far dashed lane markings beyond `still_within` (`coach_trip_1988`, `back_seat_2004`); and
`regolith` shades cratered lunar or iron-oxide Martian planetary dust (`moon_ferry`, `mars_train`).

`shape` (a band's and a landmark's), `at` (a landmark's), `from` and `to` (a strip's) are required: the schema says
`"required": true` and refuses an entry without them (`docs/environments/checks.md`, item 1). A band of scenery with
no shape is a mistake in the document, not a row of whatever the system would draw in its place. A caller that skips
the schema gets the plainest: a band of posts, a lamp at the journey's start, a strip of no width (nothing drawn).

## The journey's rules

**Weather.** A journey has the setting Weather with clear, fog, rain, fog and rain, and thunderstorm (the older
rooms with a rain or snow setting of their own have the same five in it, beside their own choices). The setting is
mapped onto four things in the room's document: the weather system's `mode` and `storm` (rain or snow outside the
cabin's windows and drops on its glass, from `cabin`; `docs/environments/atmosphere.md`), this system's `mist`, and
the sky's `clouds` and `murk` (`docs/environments/sky.md`). The sound beds `rain` (follows `weather.rain`) and
`thunder_roll` are in each room. Not: the Salon 1870 (under the sea), the Moon ferry and the Sky lift (in space).
`test_ride_weather.gd` holds every room to it.

Each tick, in this order:

1. **The film.** Its position and duration, from the player (tests: the host's `snapshot_override`), and the
   timeline's state.
2. **The Motion setting.** The host has already scaled `speed` by it; the system keeps the document's speed
   (`own_speed`) beside it. Under `FLOW_MOTION_FLOOR` the journey does not go (its cruise is 0).
3. **The route.** Going, with a film of known length and `arrive` on: the film's length at this speed, less the
   distance the slowing for the end saves (cruise squared over twice `BRAKE`), so the cabin stops at the route's end as
   the film ends. Otherwise no end. While the journey does not go, the route shown keeps its value: what is in view
   stays where it is. The target is the film's position times the speed, never past the route's end.
4. **The first tick** puts the cabin at the target, at full speed if the film is under way, else stopped.
5. **Too far from the film** (more than a minute's travel, and at least 30 m) while the journey goes: a blink starts.
6. **The speed it wants.** The cruise while the film starts, plays or is in its credits, and after it ends while the
   cabin still has its arrival to finish; else 0. Under way it may go up to `CATCH_UP` faster or slower to close on
   the target (over about 20 s of travel). Near the route's end, never faster than it can still stop in at `BRAKE`.
7. **The speed changes** towards what it wants no faster than `FLOW_ACCEL`. The cabin goes on at that speed, never
   back, never past the route's end.
8. **The blink.** The scenery goes dark over `BLINK_OUT`; at dark the cabin is put at the target with the speed it
   wants there (no catch-up); it comes back over `BLINK_IN`. The speed and travel go on as usual while it fades. A
   seek starts a blink while the journey goes (one going dark carries on; one coming back goes dark again from where
   it is).
9. **The channels.** `journey.speed`: the speed now against the document's speed (0..1). `journey.progress`: how
   far along the route, or, with no end, by the time travelled as `film.progress` goes for a film with no length.

Then the shaders' uniforms.

## The comfort limits

From `env_checks.gd` (`docs/environments/checks.md`, item 10), with the reasons beside them there.

| Limit | Constant | Here |
|---|---|---|
| the fastest anything crosses the eye, at its nearest | `FLOW_MAX_DEG` | `comfort_for()`: a band (slowed by its `seems`) or a landmark at its nearest (below) at the fastest the journey goes (`speed` x (1 + `CATCH_UP`)) |
| the nearest anything passes the line the eyes go along | `FLOW_NEAREST` | `comfort_for()`: a band's or a landmark's nearest (below). Ground nearer than this is fine: its shader holds its pattern still there |
| how fast the speed changes | `FLOW_ACCEL` | step 7; an arrival slows at half of it (`BRAKE`) |
| clear of the picture's edges, from the room's own seat | `FLOW_CLEAR_DEG` | `flow_volumes()`: the boxes the moving scenery keeps to, for `flow_clear()` |
| the Motion setting under which nothing goes by | `FLOW_MOTION_FLOOR` | step 2 |

**Comfort is judged by the nearest any part of a shape comes,** not by where its foot stands. A tree whose foot is
9 m off has a crown that reaches to 3; a moored boat's side is a metre nearer than its middle. `Shapes.nearest(shape,
size, distance, foot, eye)` gives the nearest any part of it comes to the line the eyes go along (the eyes at
`EnvChecks.EYE_HEIGHT`, 1.2 m): the least of its stem's distance and its widest part's, that one measured up to the
height it hangs at. `comfort_for()` asks it at the largest the band draws its shape (a scattered band's items are up
to `VARY.y`, 1.25 times its `size`; a row's pieces are all its size). A bridge goes over the way: its nearest is its
arch, measured at nine points from pier to pier. Every other shape's lengths are `Shapes.REACH`, each [metres whatever
the size, metres times the size]:

- `stem`: how far its solid part stands out from its foot at any height (a trunk, a wall, half a hedge)
- `wide`: how far its widest part reaches (a crown, a willow's shoots, a lamp's arm, the eaves)
- `over`: the height over its foot under which that widest part never comes (0: it reaches at the ground)

| Shape | `stem` | `wide` | `over` |
|---|---|---|---|
| `reeds` | [0.25, 0.7] | [0.25, 0.7] | [0, 0] |
| `willow` | [0, 0.8] | [0, 3.75] | [0, 1.8] |
| `tree` | [0, 0.42] | [0, 6.0] | [0, 3.2] |
| `poplar` | [0, 0.24] | [0, 1.7] | [0, 1.4] |
| `hedge` | [0.68, 0] | [0.68, 0] | [0, 0] |
| `fence` | [0.05, 0] | [0.05, 0] | [0, 0] |
| `cottage` | [0, 2.25] | [0, 2.4] | [0, 2.6] |
| `post` | [0.07, 0] | [0.07, 0] | [0, 0] |
| `lamp` | [0.06, 0] | [0.61, 0] | [0, 2.85] |
| `boat` | [0, 1.0] | [0, 1.0] | [0, 0] |
| `tower` | [0, 3.5] | [0, 3.5] | [0, 0] |
| `steamer` | [0, 4.5] | [0, 4.5] | [0, 0] |
| `buoy` | [0, 0.45] | [0, 0.45] | [0, 0] |
| `lighthouse` | [0, 3.2] | [0, 3.6] | [0, 0] |
| `ship` | [0, 6.8] | [0, 7.2] | [0, 0] |
| `freighter` | [0, 6.6] | [0, 7.0] | [0, 0] |
| `telegraph` | [0, 0.16] | [0, 1.1] | [0, 6.8] |
| `pine` | [0, 0.25] | [0, 2.4] | [0, 1.4] |
| `birch` | [0, 0.16] | [0, 1.8] | [0, 2.4] |
| `mesa` | [0, 10.0] | [0, 14.0] | [0, 0] |
| `cactus` | [0, 0.28] | [0, 1.25] | [0, 1.2] |
| `cloud_bank` | [0, 6.0] | [0, 12.0] | [0, 0] |
| `signal` | [0, 0.45] | [0, 1.8] | [0, 6.5] |
| `water_tower` | [0, 2.8] | [0, 3.2] | [0, 5.0] |
| `airship_mast` | [0, 4.5] | [0, 5.5] | [0, 0] |
| `kelp` | [0, 0.4] | [0, 1.8] | [0, 0.8] |
| `sea_rock` | [0, 2.6] | [0, 3.0] | [0, 0] |
| `highway_lamp` | [0, 0.25] | [0, 2.7] | [0, 9.8] |
| `gantry` | [0, 0.4] | [0, 4.5] | [0, 5.2] |
| `tether_ring` | [0, 1.5] | [0, 2.5] | [0, 0] |
| `dust_devil` | [0, 1.5] | [0, 5.0] | [0, 0] |
| `mars_rock` | [0, 2.5] | [0, 2.8] | [0, 0] |
| `sunken_wreck` | [0, 5.0] | [0, 5.5] | [0, 0] |
| `hydro_vent` | [0, 4.0] | [0, 4.5] | [0, 0] |
| `ocean_platform` | [0, 12.0] | [0, 14.0] | [0, 0] |
| `orbital_station` | [0, 10.0] | [0, 14.0] | [0, 0] |

A shape not in the table (`ridge`, `lights`, `wharf`, `pier`, `ferry_port`, `station`, `airport`, `services`, `lunar_base`, `mars_base`) comes no nearer than its foot. The table is worked out from the
drawing functions at the largest each draws: a change to a shape is a change to its line here.

`flow_volumes()` gives, in the room's frame: for each band and side, across from where its largest item reaches (its
`near` less its `REACH` `wide`) to its `far`, along half its loop (at most 175 m) each way, from 2 m under its feet to
30 m over; for each landmark, 15 m either side of its distance (never under `FLOW_NEAREST`); for each ground strip,
its part beyond `FLOW_NEAREST`.

**The scenery's nodes are in the group `env_placed_in_shader`** (`EnvChecks.PLACED_IN_SHADER`). Their meshes hold
each item about its own foot and the vertex shader carries it to its place, so a check that reads the vertices as
they are sees every item heaped at the room's origin, round the viewer's head: it would hide everything behind it
from the sight line, the blended layers and `flow_clear()` alike. No check that casts rays reads a mesh in the group.
What it costs is still counted (draws, triangles); where it can be is `flow_volumes()`'s to say.

## The shaders

**Colours.** Every colour in these meshes is written as sRGB, as it is written: a document's, a shape's own
(`Shapes.COLOURS`, a willow's bark, a roof, a lit window) and a ground kind's alike (`passing.gd _written()`). The
shaders take them all to linear light in one place: `passing_colour()` in `env_passing_place.gdshaderinc` (the
ground's shader does the same sum in its `vertex()`). Converting some on the CPU and not the others would draw a
shape's own colours far lighter than the colour its document gave it.

**`env_passing_place.gdshaderinc`** (the placing the scenery and its points of light share, so a lamp's light is
always on its lamp). `passing_foot(CUSTOM0, CUSTOM1, grow)` returns an item's foot in the way's frame (x across, y up,
z along, ahead positive), and in `grow` how much of the item is there (0 none, 1 whole; the item is scaled about its
foot by it). A band's item goes round its loop by the band's phase (`fposmod(travel / seems, loop)`, on the CPU in 64
bits, so a long film does not lose precision) and grows from nothing over the last 18 % of the loop's half length
each way (`EDGE` 0.82). It stays at nothing where its band's presence at its own place on the route is under its
threshold (the presence texture: a row a band, 64 texels along the route); its own place does not change while it
goes by, so nothing appears or goes while it is in view. It stays at nothing on a landmark's clearing (above). A
landmark is placed at its own place on the route less the travel. Last, everything fades in over the last 6 % before
`FAR` (188 m from the origin: from 176.7 m): a thing comes out of the horizon's haze, it is not switched on.

**The light reaches the scenery only through the windows.** What the cabin's lamps and the screen give the scenery
is weighted by `from_windows`: 1 at the way's line, gone at `glow_reach` across it, and gone from `glow_half_length`
to 2 m past it ahead and astern. So the bank beside the boat flickers with the film, and the far bank and the fields
do not. The sky's light reaches everything.

**`env_passing.gdshader`** (the bands and landmarks, one draw). Unshaded: the sky's light by the surface's facing (the
sky system's colours, or `night`), and the screen's spill and the cabin's glow through the windows. Leaves are
mottled and catch more light on top; stems are paler at the tip; lit windows glow at `windows` and take no light.
Mist takes the far scenery, and everything fades into the horizon from 120 m. Every term of light is multiplied by
`shown`, so a blink takes it all to black.

**`env_passing_lights.gdshader`** (the points of light, one draw). Each light is placed as its item is, and grows
with it (a light that is not there is not drawn at the tenth of a degree either), then spread to face the eye as the
Crater's lunar lights are: its radius in metres, never under a tenth of a degree, so a far light stays a few pixels
wide and never shimmers. A soft round point added over what is behind, dimmed by mist.

**`env_passing_ground.gdshader`** (the ground, one draw). The strips stand still; their noise pattern goes by with the
travel (it repeats every 64 m). Nearer the way's line than `still_within(speed)` the pattern fades out, so the ground
that passes closest shows nothing moving. That distance is where the pattern would cross the eye faster than
`FLOW_MAX_DEG` at the fastest the journey goes, and never under `FLOW_NEAREST`: 3.3 m at 1 m/s, 6.6 m at 2 m/s, 40 m
at 12 m/s. A band or a landmark that near is refused; the ground is everywhere and cannot be, so it is quietened
instead. Ground takes the sky's light from above, and the screen's and the cabin's
through the windows. **Water mirrors:** it does not take light as ground does. It shows its own colour and, by
Fresnel, what it mirrors: looked at steeply, the sky overhead; looked along (the far water), what stands low on the
far side, the bank and its trees, dark (the water's colour at 0.6). The ripples (a noise texture going by) move the
mirrored light where the pattern is not held still. What it mirrors towards someone inside the boat is never the
boat's own windows, so the cabin's glow and the screen's light show on it only as a glint on the ripples' crests and
a trace of scatter. The same mist and horizon as the scenery.

**The Moon's road.** Under a sky with a Moon the water shows its road (`moon_road`; `sky.gd moon_shine()` says where
the Moon is and how bright its road is). A ripple throws the Moon to the eye when it faces half way between the two;
the further that is from straight up, the fewer ripples do (a bell curve of slopes, `MOON_ROUGH` 0.12, about 7
degrees: quiet water). So the road lies under the Moon, narrow, and long towards the eye, at most half as bright as
the Moon's face (`MOON_ROAD`). It goes with whoever looks at it, as the real one does: it is no place on the water,
and nothing of it passes by. What passes is the glitter in it (the noise going by), and that is held still where
the ground's pattern is. The road is less while the sky is light (0.3 of itself at `dusk` 0), less for a Moon low
down and less for a thin one. It costs no draw and no texture.

## Choosing a band's loop

What is seen through a side window is never further along the way than about 1.5 times its distance across. An item
grows from nothing over the last 18 % of half its loop. So a band's loop should be at least 3.7 times its `far`: then
nothing is seen growing.

## Measured

`tests/test_env_passing.gd`, headless, 2026-11-09. The test room is the `shopfront` hall (its defaults) with a passing
system: posts (30, 6 to 9 m), a far ridge (150 m, seeming 20 times further), far lights (40, 60 to 120 m, coming in
over the first half of the route), water from 2.9 to 8 m and grass to 170 m, at 1 m/s.

| What | Figure |
|---|---|
| Passing (bands and landmarks) | 356 triangles |
| PassingLights | 80 triangles (40 lights) |
| PassingGround | 8 triangles |
| Draws | 16 with the system, 13 without: 3 more |
| The test room | 16 draws, 12 654 triangles, 7.5 MB of textures |

The journey in the test: 0.6 m/s two seconds after the start (the limit); within 2 m of the film after a minute; a
pause stops it within 4.3 s; a seek of +1000 s goes dark before the cabin moves 5 m and is lit again within 1.8 s;
a film of 600 s arrives within 0.5 m of the route's end as it ends; under the Motion setting's floor it stops and
holds, and nothing jumps.

Not measured yet: the shaders' cost on the Frame. Under lavapipe all three compile and draw.
