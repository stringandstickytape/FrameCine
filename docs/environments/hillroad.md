# The hill road system and the route map

Part of the environments engine: [`docs/environments.md`](../environments.md) has the design and says where each part is.

`app/scripts/env/systems/hillroad.gd`, kind `journey` (`moves_viewer: false`): a real road over real land, the car
driving along it. Ten rooms use it, each a different road (below). In a room the system's id is `motorway`, as the
M1's is: the cabin kit asks for that id for the speed, the rain and the wipers.

`app/scripts/env/systems/route_map.gd`, kind `screen`: a small lit map of the road in the cabin with the car's place
on it. It works with this system and with `roadway` (the M1).

## The idea

One baked file a route (`app/environments/routes/<route>.hill`, made by `tools/hill_route`) holds the road's line every
5 m, the land round it at two grains (10 m within 130 m of the road, 60 m beyond, to 6 km), the land's colour, the
map's land cover (wood, heath, meadow, rock, scrub, built ground), the lakes, the places along the way and the map's
buildings within 260 m of the road. The viewer's seat stays at the room's origin; the land moves and turns under the
car as one rigid transform (as `roadway.gd`), rebased every 1.2 km.

Everything that grows is a **card**: one picture of a plant, a tree or a stone thing (from an image model, with a
transparent background: `tools/flora/generate_card.py`, `tools/flora/finish_card.py`) on two crossed quads. From 25 m
to 40 m off (70 m to 130 m for a tree) the second quad narrows to nothing and the first turns about the plant's own
upright to face the eye, so far plants are one quad each and nothing is seen to change. Ground cover thins with
distance (one in five by 380 m, the ones that stay drawn larger). All the trees of a route are layers of one array of
pictures, so a wood of many kinds is one draw.

## The routes

| Route | Room | The road | Its character |
|---|---|---|---|
| `kirkstone` | Kirkstone Pass | The Struggle from Ambleside, the A592 to Ullswater, 14.6 km | steep and twisting: bracken fell, dry-stone walls, the lake |
| `snake` | Snake Pass | the A57 from Glossop to Ladybower, 21.6 km | peat moor, heather and moor grass, spruce and larch plantations, a causeway over the reservoir |
| `fosse` | Garden Drive | the Fosse Way (A429) from Stow-on-the-Wold to Cirencester, 26.7 km | a real road's line and heights, long and easy, through an invented garden: flower borders, roses, lavender, blossom trees, ivy on honey stone, ruins, urns |
| `exmoor` | Exmoor Coast | the A39 from the top of Porlock Hill to Lynmouth, 15 km | gorse and heather above sea cliffs; the sea |
| `moors` | North York Moors | the A169 from Pickering to Sleights, 25.5 km | open moor, the heather in flower |
| `llanberis` | Llanberis Pass | the A4086 from Capel Curig to Llanberis, 17 km | rock, scree and boulders, slate walls, the lakes |
| `hartside` | Hartside in Snow | the A686 from Melmerby over Hartside to Alston, 17 km | deep winter: snow lying on the land, the walls and the roofs, the road ploughed, bare and snow-laden trees, snow poles, falling snow for rain |
| `norfolk` | North Norfolk Coast | the A149 from Brancaster to Cley, 30 km | flat land and a great sky: salt marsh and reed beds to seaward, barley and poppies inland, flint villages, pines, a windmill now and then |
| `wye` | Enchanted Forest | the A466 up the Wye Valley from St Arvans to Monmouth, 21 km | a real road's line and heights through an invented forest at an endless dusk: immense old trees, mushrooms as tall as trees, plants that shine with their own light, standing stones, ruins |
| `newforest` | New Forest Drives | the Bolderwood and Rhinefield ornamental drives to Brockenhurst, 12.5 km | old beeches and oaks, tall redwoods and Douglas firs, rhododendrons, bluebells, heath; no walls |

What differs from road to road is one table, `app/scripts/env/systems/hillroad_profiles.gd` (its header lists the
keys): where the drive begins, the paving's width, a sea, where walls stand and their stone and ivy, what grows on the
verge, the bank, the open ground and under trees, which trees, the houses' stone and roofs, and the things that stand
about (urns, a sundial, a broken column, ruins). Three keys make a whole look: `snow` (snow lying on the land but
its steepest slopes, on the walls' caps and the roofs, ploughed to the road's edges; the room's weather system then
drops snow for rain), `marsh_below` with `marsh` (low ground by the sea grows its own table), and `fill` with
`twilight` (a light the land always has and the sky's own colours at dusk, for a forest that is never black).

A card named in `GLOW` (`hillroad.gd`) shines with its own light after dark: the bright parts of its picture are
added to what the sun and sky give it, not by day. A tree's glow rides with it in the tree array.

`settle` is a railway, not a road (room Settle and Carlisle Line): see "Railways" below. `bernina` is the first
route outside Britain (room Bernina Line), a single metre-gauge mountain railway.

## Railways

A route whose file has a `rail` header is a railway (since 2026-11-29; `app/scripts/env/systems/hillroad_rail.gd`,
built by the same system: the land, the plants, the sky, the weather and the route map are the road's). One so far:
the Settle and Carlisle line from Settle to Garsdale, 33.4 km, five stations, three tunnels (Blea Moor 2.4 km),
Ribblehead, Dent Head and Arten Gill viaducts, 26 roads over the line.

- **The line.** The bake takes the map's rails (`railway=rail`) from the first place to the last, each way's
  `tunnel` and `bridge`, the stations and their platforms, the roads on bridges that cross it. Its level is the
  land's evened out over about 700 m (no steeper than 1 in 72 here), straight from end to end of a tunnel or a bridge;
  cuttings and banks make up the difference, no steeper than they stand. The baked line is one track; the second is
  3.4 m to the side away from the first station's platform.
- **The formation and its sides.** The strip is ballast with sleepers and four rails, the cess, and from 9.3 m out to
  27 m the cutting's side or the bank's, a point every 5 m (the file's `sides`: the land's 10 m grid is too coarse to
  stand that near a train, and lies under the strip there). A dry-stone wall stands each side at 9 m.
- **Tunnels.** A brick bore for both tracks with a stone mouth at each end; the land's cells at a mouth are left out
  (`holes`). Inside there is no daylight (a vertex's colour carries it: 1 at a mouth, 0 by 45 m in): the lining and
  the track are lit only by the carriage's windows, in patches that keep their place by the train while the brick
  goes by (`env_hillroad_tunnel.gdshader`).
- **Bridges.** 40 m long and 6 m high or more is a viaduct: piers and round arches of about 14 m, parapets. Shorter
  or lower is a walled deck.
- **Stations.** A platform outside each track with a white and a yellow line, lamps along the back (lit when the day
  is not), a stone shelter, the station's name on three boards a platform. The train begins standing at the first
  station, stops at every one (braking 0.55 m/s2, pulling away 0.42, 26 s standing, 40 s at an end of the line) and at
  the line's end goes back the way it came.
- **Roads over the line.** A stone arch 7 m through with its deck and a walled ramp to the land either side (square
  across, whatever the road's angle).
- **A train on the other track** comes the other way every 4 to 9 minutes: four plain carriages at 24 m/s.
- **Planting** keeps off the formation: the bank from 10.6 m, trees from 16 m, on the strip's sides.
- **A city's approaches** (a route baked since 2026-11-30; the Hope Valley line): the file's `beside` section gives
  the other tracks at each point (up to eight, metres right of ours) and `wider` how much wider than two tracks'
  the formation is each side; the strip, the cutting's sides, the lineside walls, a bridge's deck and parapets, a
  road bridge's arch and the planting all stand that much further out, and each other track is drawn with its own
  ballast and rails. The header's `wires` are the stretches under overhead wires (a portal every 50 m, a contact
  wire and its catenary over each track). A station's sixth element lists its mapped platforms; a station of
  three or more is built from them (each slab in the gap between the tracks either side, a canopy at four or
  more). In a town (land cover built, which the bake also gives to railway and industrial land and to land with
  three buildings within 45 m) the lineside wall is brick. Buildings carry the map's height and kind
  (`building_floats` 8): a brick block, a works or an office block, drawn by `env_hillroad_house.gdshader`.
- **Through places**: a railway route with more than two places is found in one search that must come within 90 m
  of each in turn and turns no more than 50 degrees; running against a way's drawn direction costs more, so the
  line keeps to the left-hand track.
- **Services**: `service` (`all`, `stopping`, `fast`) picks the calling points from the route's profile
  (`hillroad_profiles.gd` `services`); the line's two ends are always called at.
- **A line by the sea** (the route `dawlish`, Exeter to Newton Abbot): the profile's `sea` floods the land below
  it, so the estuaries and the open sea lie beside the line; no lineside wall stands on a side whose land
  45 m out is under the sea.
- **More lines** (the routes `cambrian`, `conwy`, `berwick`, `heartwales`): Machynlleth to Pwllheli, Llandudno to
  Blaenau Ffestiniog, Durham to Berwick-upon-Tweed, Llandovery to Llandrindod. A terminus whose rails end at
  its buffers keeps its station (the bake tool: a station is dropped only where the line runs on 500 m past its
  end); the tool's `skipStations` leaves out another railway's stations beside the line, `stationNames` writes a
  shorter name. A profile's `station_names` writes invented names on the stations (the Night Train to Evermere,
  a line that never was, on the Heart of Wales line with the enchanted forest's plants and twilight).
- **A line outside Britain** (the route `bernina`, room Bernina Line, since 2026-12-03): St. Moritz to Tirano over
  the Bernina Pass, 60.7 km, 433 m to 2243 m, 21 stations, 13 tunnels, the spiral viaduct at Brusio (the line
  crosses over itself), gradients to 1 in 14 and curves down to 42 m, under the wires. The bake reads the route's
  own data set (below, "Baking a route") and the map's `railway=narrow_gauge`. The profile makes it a mountain
  line: `rail_single` (one track: no second track, no train passing on it, one platform at a small station, a
  bore 5.2 m across, turf on the cess), `rail_gauge` 1.0 (the rails and shorter sleepers), `rail_walls` false (no
  lineside wall), `rail_masonry` (viaducts, tunnel linings and platform faces in blocks of one grey stone, not
  brick, in a town too) and `snow_above` 2800 (the land's shader lays snow the year round above a line that
  wanders 250 m with the ground and its lie, on all but steep ground, as the `snow` look does everywhere). Its
  plants: larch, Norway spruce and Swiss stone pine above 1150 m, chestnut and broadleaves below; alpenrose,
  gentians, cotton grass, dwarf mountain pine and boulders above 2050 m, hay meadow flowers below (five cards
  made for it: `tree_arolla`, `tree_norway_spruce`, `alpenrose`, `alpine_meadow_drift`, `mountain_pine`). The
  room's speed is 15 to 50 mph (35), its bends taken at 1.4 m/s2 across at most. `tests/test_room_bernina_line.gd`.
  Not done for it: the avalanche galleries, snow fences, station buildings of the country's own kind, a
  narrow-gauge train's own body (the carriage and the train outside are the British rooms'), a winter look.
- **Signals and mileposts** (`_place_signals()`, `_build_lineside()`): colour-light signals for a train each
  way along our track, 250 m before each station, at each platform's far end, 80 m before each tunnel and
  about every mile between; all green but the last before the end of the line (yellow). A yellow milepost
  each quarter mile. Both stand outside our track, in the open only. The track's shader draws the lamps
  (the vertex colour's blue).
- **Station furniture**: a small station has a white fence and benches along each platform's back, a footbridge
  near its first end with stairs down each platform (`_footbridge()`; higher under the wires) and, where the
  land is near the platform's level, a building behind our platform. A large station has a covered footbridge
  across its platforms, a lift tower on each.
- **Pace**: `pace` `film` has the train arrive as the film ends. From the film's time left
  (`film.minutes`, `film.progress`) `hillroad_rail.gd` `pace_speed()` picks a number of runs of the line and
  the cruise speed for them (0.4 to 1.5 times `cruise_mph`, 90 mph at most; the bends, the stops and the
  standing allowed for), the choice nearest the line speed, and keeps to that number while it can. The
  train is in about a minute early and stands at the terminus till the film ends. A seek is taken up; a
  film too short for any speed allowed leaves the line speed. `tests/test_rail_pace.gd`.
- **Signals** (unit): `journey.daylight` (the day that reaches the cabin: the hour's and the weather's, none in a
  tunnel; a railway room binds its light system's `daylight` to it, so the carriage is dark in a tunnel), `journey.tunnel`, `journey.bridge`, `journey.station` (standing at one), `journey.passing`
  (the other train going by). The system plays the room's sound beds `train_horn` (350 m before a tunnel's mouth) and
  `train_doors` (7 s before leaving a station) where the room has beds of those ids.
- **Parameters:** `seat_left` (the seat's place left of its track's middle: the carriage's body is about the track),
  `ride_height` (the carriage's floor over the rail, 1.25), `cruise_mph` to 90. `traffic` and `headlights` are 0 in
  a railway room.
- **A second carriage**, the kit's variant `rail_sleeper` (`tools/gt_blender/rail_sleeper.py`,
  `environments/m1_grand_tour/rail_sleeper_interior.glb`, 78,608 triangles): a private sleeping car after a picture
  the owner made, 2.95 m by 11.2 m inside under a vaulted ceiling, four 1.84 m windows a side at 2.4 m, the viewer
  sitting up in a bed against the right wall (0.625 m right of the carriage's middle: `seat_left` -0.625), the
  screen 1.6 m wide in a walnut cabinet 2.8 m ahead. Its hues are in its vertex colours, so its slots take their
  own library materials (`m1_grand_tour.gd SLOT_LIBS`: velvet, linen, marble, brass, carpet) and the trim setting
  leaves it alone. Both railway rooms choose with the setting `carriage`, which maps the cabin's body and windows,
  the screen, the seat's place on the track, the map's place, the rain's panes and the acoustics.
- **The carriage** is the kit's variant `rail_saloon` (`tools/gt_blender/rail_saloon.py`,
  `environments/m1_grand_tour/rail_saloon_interior.glb`): a first-class open saloon, 2.7 m by 16 m, seven bays of 2.1 m with a 1.8 m window each, the viewer in a
  single window seat on the left with a table and a lamp, the screen 1.3 m wide hung 2.35 m ahead. The room's `cabin`
  has `centre_x` and `screen_shift` for a body that is not about the seat.

Not done for railways: signals and mileposts, overhead wires, level crossings (the bake finds them; this line has
none), a skew to the roads over the line, the daylight inside the carriage going out in a tunnel, rain kept off the
glass in a tunnel, other carriages of our own train seen from outside.

## What is drawn

- **The land:** the far grid in chunks and the near tiles, lit by the sun and sky in the land's own frame, hazed with
  distance; its colour the baked one deepened by the land cover. The land more than 4.5 km from where the drive begins
  is meshed by the worker, so the room opens quickly.
- **The road:** paving with its lines, a verge either side to the land 16 m out, dry-stone walls below a height the
  profile gives. Where the line crosses water the bake lifts the road 4.5 m over it on a causeway with 4 % ramps.
- **Water:** the lakes as flat sheets at their own level; a sea for a coast.
- **Plants:** on the verge, on the bank beyond the wall, over the open ground to 340 m either side, under the map's
  woods if the profile has a woodland floor, and trees by the road, in the fields and in the map's woods to 900 m.
  Nothing is planted on water, in a house or on the road.
- **Houses:** each of the map's buildings as a box with a pitched roof and a chimney, its stone, windows, doors and
  slates drawn in the shader; some windows are lit after dark. A profile's **ruins** are the same boxes without roofs,
  their tops broken and their windows open pointed arches, ivy climbing them.
- **Light and weather:** time of day, weather and season as the M1 has them, the car's dipped beams, wet tarmac, a
  storm's sheet lightning (a slow swell, never a flash). `weather_mode`: `clear`, `fog`, `rain`, `fog_rain` (rain in
  fog: some 250 m to see), `storm`, and on the real roads `overcast` and `mixed`. Each ride has the setting Weather
  with at least clear, fog, rain, fog and rain, and thunderstorm (the rain beds, the wipers' and the thunder's beds
  in each room's document); the one room without it is the Coral Highway, which is under the sea. In a world with
  its own sky (a profile's `looks`) the weather's cloud and murk keep some of that sky's colour, and the weather is
  never thinner or clearer than the look's own air. A snow room (`falls` `snow`) has the same modes as snow.

## Streaming

A stretch of 400 m of road is planted when the car comes within 1150 m of its middle and let go beyond 1500 m, on a
worker thread, nearest first; the woods, the houses and the far land are one piece of work each for the whole road.
So a 27 km road costs what a short one does, and the room's counts in the checks are of about 2.5 km of road.

The same worker makes what is far from where the ride begins (since 2026-12-02; a 131 km railway held the main thread
4.9 s before its first frame, and now 0.25 s on the same desktop):

- the near land's tiles more than 1.2 km from the start, three super-tiles a turn, nearest the car first;
- the lakes' sheets (their outlines are read at once: plants and sightings ask where the water is);
- a railway's track, lineside, wires, bridges, tunnels and overbridges more than 700 m from the train, four stretches
  a turn, nearest the train first. Their meshes are made on the main thread, two a frame. A stretch the train comes
  within 450 m of before the worker reached it (a jump along the line) is built at once;
- a railway's stations more than 3.4 km from the train are built on the main thread, one a frame (their name boards are
  nodes).

`rail().build_all()` builds the whole line now (tests that count what stands along it). The route's file, read and
unpacked, is kept for the next build of the same route in a run.

A profile's `spacing` keeps low plants apart (none nearer another than that share of the two cards' widths added):
the garden has it, so its borders are plants side by side and not stacks of the same pixels; without it plants are
set by chance alone, thick and overlapping, as bracken grows.

## The drive and comfort

The car slows for the bends ahead in time (never more than the Cornering speed setting across, 2 m/s2 by default),
its body follows the road's heading with a damped spring, and Follow the hill sets how much of the road's slope the
cabin takes. Speed, cornering and tilt are room settings; the Motion comfort setting scales the speed. At an end of
the road the car is turned round (a cut) and drives back.

## The cabins

The room's **Cabin** setting chooses what the viewer rides in: the M1's 2004 grand tourer, its modern saloon, or
the lounge of a touring coach (`tools/gt_blender/tour_bus.py`, `environments/m1_grand_tour/tour_bus_interior.glb`).
The coach is a body of its own: 2.44 m wide inside and 8 m long, its deck 1.2 m over the road, glass all round and
none of it tinted. The viewer sits in the middle of the rear sofa of a U-shaped lounge with a low table; a 1.52 m
screen hangs across the coach 2.6 m ahead; beyond it are a dinette, a galley and the driver's place under a tall
windscreen. The film's speakers are modelled in it and the film's channels stand on them (the document's `acoustics.by_setting`,
`docs/environments/sound.md`). So the same setting, through a map in the room's document, also chooses the cabin builder's size and
screen, the weather's rain glass and the boxes the rain falls through, the route map's place (on the table) and
the road system's `ride_height` and `lamps_ahead`. The Cabin trim setting colours the sofas and the woodwork as it
does the cars' seats. The M1 room does not have the coach yet (its road system has its own seat height).

## The route map

The map's `skin` gives its colours: `screen` (the default), `parchment`, `night`, `chart`, `ember`, `frost`, `blossom` or
`lumen` (`route_map.gd`, `SKINS`).

A panel between the front seats, below the film: the land's relief and lakes drawn once from the road system's own
data, north at the top; the road over it, the part driven in amber and the part ahead pale; the car a ringed dot that
breathes slowly; the towns and villages along the way named; two lines of words: what is next and how far, and how far
the car has come of the whole. The panel takes the road's shape (tall for a road that runs north, wide for one that
runs east) within the size the room gives. It dims to 40 % while the film plays; the room setting **Route map**
switches it off. For the M1 the places are London, Leeds and the service areas.

It is a window as the others are: while the UI is shown (X) it has a title bar, and the trigger on the bar takes hold
of it; it goes where the laser goes, the stick (held) makes it bigger or smaller and brings it nearer or further, and
**Put back** beside it returns it to the room's own place. With the UI hidden it has no bar and stays put. Where it
was left is kept for each room (`[route_map]` in the settings). Moved in front of the film, it is drawn over it.

The trigger on the map itself goes there: the car is set down at the place on the road nearest the laser (the road
system's `jump_km`), with the UI shown or hidden. A press further from the road than a tenth of the map's width does
nothing.

A road system serves it with `outline()`, `road_length()`, `current_km()`, `going_forward()`, and, where it has them,
`places()`, `waters()`, `ground(x, z)` and `land_box()`.

## Journeys that never were

A room may put another land on a real line: the road system's `profile` names a profile other than the route's own
(`"profile": "amber"` on the route `wye`). The line, the heights, the water and the buildings' places are the
route's; the plants, the colours, the light and the names are the profile's. Three shared pieces serve these rooms
(`app/scripts/env/systems/hillroad_fantasy.gd`; ideas and the catalogue: `docs/fantasy-journeys-ideas.md`).

**1. The journey's place, for shaders.** Two globals every hill road shader has: `hill_journey` (metres along the
line, the way it goes (1 or -1), metres a second, the wave's front in metres) and `hill_journey_b` (the leg, the
show (0 to 1), a clock in seconds, the wave's level). Two more: `hill_deck` (the cloud's height, whether it is
there, the spectre, lid or sea) and `hill_stage` (the stage eased, how the wave lights the cards, their unlit glow,
the sea's own light).

**2. Legs, tunnels and the show, for cues.** Channels: `journey.leg` (0 on the way out, 1 on the way back, then 2,
3...), `journey.outbound` (1 or 0), `journey.tunnel_index` (the tunnel the train is in or last left, counted from
1), `journey.stage` (the stage's number), `journey.show` (0 in the film; 1, eased over 3 s, before it and when it is paused, in an intermission, in the
credits or ended), `journey.sun`, `journey.light`, `journey.light_level`, `journey.wave`. A cue may carry `if`
(`docs/environments.md`, "Cues"): `"if": [{"signal": "journey.leg", "above": 0.5}]` fires only on the way back.

**3. The light outside, in the cabin.** The light system's `outside_colour` and `outside_level` (live; a room binds
them to `journey.light` and `journey.light_level`) add to the cabin's fill, `outside_gain` at the most. The journey
gives them from the profile's `cabin_light`: the sun where the land does not hide it (a march of ten steps along the
sun's line over the land's heights, nothing in a tunnel), and a colour and level for a bridge, a tunnel, a station,
the dark, the wave and the show. It is eased: never faster than 0.75 of its range in a second.

The profile's keys for these rooms:

| Key | What |
|---|---|
| `looks` | `{time mode: {...}}`: what a time of day is here (a room's tellings). `hour`, `dusk`, `sun_hour` (where the light comes from: a sun's place or a moon's); `top`, `low`, `sun` (colours: the sky overhead and at the horizon, the light); `sun_power`; `sun_disc` (0: none drawn); `fog`, `clouds`, `mist` (in fair weather; in the room's weather they are the least there is); `weather` (`rain`: a telling that is itself a wet one, so Clear gives rain here and Fog gives rain in fog); `fill` (added to the land's light); `sky` (the sky system's own parameters) |
| `motes` | `{count, colours, low, high, size, span, rise, when (dark, day, always, show), level}`: drifting points of light |
| `cabin_light` | `{sun: share, always, bridge, tunnel, station, dark, wave, show: [r, g, b, level]}` |
| `sightings` | `[{card, legs (out, back, later: the third leg on, all), credits, side, near, far, rise, from, to, scale, on (deck, sea), sink}]`: a rare thing by the line, once a leg: placed 900 m ahead on open ground at least `rise` metres above the line, dropped 500 m behind |
| `wake` | `{base, base_back}`: the cards that glow flare where the car is and fade behind it over some 100 m, their hue drifting to violet; elsewhere they keep `base` of their glow (`base_back` after the first leg) |
| `wave` | `{speed, least, ahead, back, behind, lights, unlit}`: a front that runs ahead of the journey (for a land that wakes as it comes). `lights: true`: the cards that glow are lit where the front has passed on the way out, where it has not yet left them behind on the way back, and all from the third leg; `unlit` is their glow elsewhere |
| `stages` | `{curtains: [tunnel numbers], later: "last", later_from, list: [{deck (sea, lid, none), weather, rain, wet, fog, clouds, sea_light, look, looks}]}`: the journey's stages, one more past the middle of each curtain tunnel (by place, so the change is made in the dark, whichever way the train goes). `later: "last"`: from the third leg (or the leg `later_from`) the stage only rises. A stage may set the weather (in fair weather its `rain`, `wet`, `fog` and `clouds` are the stage's own; in the room's weather they are the least there is), put its own values over the looks, put a cloud over or under the line and give the sea its own light (0 to 1: lines of cold light on the swell, then the whole sea glowing with small warm lights on it) |
| `cloud_sea` | `{level, margin, lid, spectre, spectre_film}`: the cloud's height (a sea: never less than `margin` under the line; a lid: `lid` over it; `app/shaders/env_hillroad_deck.gdshader`) and the Brocken spectre's strength in the show and its share of that in the film |
| `specimens` | `[[card, one in so many points, near, far, "sea"]]`: things that stand about; with `"sea"`, only in the sea or at its edge; with `"water"`, afloat on a lake, a river or the sea |
| `wall_below` | lineside walls only where the line is lower than this |
| `water`, `sea_water` | `{deep, shallow}`: colours |
| `place_names` | a road's: `{the map's name: the name written; "": left out; "*": for every other}` (a railway's: `station_names`) |

Also for these rooms: the weather's drifts (`falls` `leaves`, `petals` or `embers`: `docs/environments/atmosphere.md`),
the route map's skins (below; `night`, `frost`, `lumen` and the others) and the kit's `accent_film` and trims `russet`, `ivory`, `midnight`, `moss`, `glacier`, `amberwood`, `lacquer`, `lagoon`, `brass`, `adobe`, `ermine`, `meadow`, `garnet`, `regolith`, `basalt`, `rust`, `marble`, `fern`, `pearl`, `neon`, `gentian`, `buttercup` and
`blossom`.

| Room | Route | Profile | Page |
|---|---|---|---|
| Amber Autumn Valley | `wye` | `amber` | [`rooms/amber_autumn.md`](rooms/amber_autumn.md) |
| Cloud-Sea Sky Railway | `settle` | `cloudsea` | [`rooms/cloud_sea.md`](rooms/cloud_sea.md) |
| Lantern Sea Express | `dawlish` | `lanternsea` | [`rooms/lantern_sea.md`](rooms/lantern_sea.md) |
| Bioluminescent Exoplanet Drive | `kirkstone` | `lumen` | [`rooms/lumen_drive.md`](rooms/lumen_drive.md) |
| Sakura Blossom Line | `conwy` | `sakura` | [`rooms/sakura_line.md`](rooms/sakura_line.md) |
| Glass Fjord Aurora Line | `cambrian` | `fjord` | [`rooms/glass_fjord.md`](rooms/glass_fjord.md) |
| Mushroom Hollow Road | `newforest` | `hollow` | [`rooms/mushroom_hollow.md`](rooms/mushroom_hollow.md) |
| Paper-Lantern Mountain Pass | `snake` | `lanternpass` | [`rooms/lantern_pass.md`](rooms/lantern_pass.md) |
| Coral Highway | `exmoor` | `coral` | [`rooms/coral_highway.md`](rooms/coral_highway.md) |
| Midnight Clockwork Express | `hope` | `clockwork` | [`rooms/clockwork_express.md`](rooms/clockwork_express.md) |
| Red Canyon Road | `llanberis` | `canyon` | [`rooms/red_canyon.md`](rooms/red_canyon.md) |
| Winter Glass Kingdom | `hartside` | `winterglass` | [`rooms/winter_glass.md`](rooms/winter_glass.md) |
| Solarpunk Valley Road | `fosse` | `solarpunk` | [`rooms/solarpunk_valley.md`](rooms/solarpunk_valley.md) |
| Salt Flats of a Dying Star | `norfolk` | `saltflat` | [`rooms/salt_flats.md`](rooms/salt_flats.md) |
| Lunar Mare | `moors` | `lunar` | [`rooms/lunar_mare.md`](rooms/lunar_mare.md) |
| Obsidian Caldera | `kirkstone` | `caldera` | [`rooms/obsidian_caldera.md`](rooms/obsidian_caldera.md) |
| Martian Canyon | `snake` | `mars` | [`rooms/martian_canyon.md`](rooms/martian_canyon.md) |
| Starlight Archipelago | `norfolk` | `archipelago` | [`rooms/starlight_archipelago.md`](rooms/starlight_archipelago.md) |
| Ancient Aqueduct Road | `llanberis` | `aqueduct` | [`rooms/aqueduct_road.md`](rooms/aqueduct_road.md) |
| Petrified Jungle | `wye` | `jungle` | [`rooms/petrified_jungle.md`](rooms/petrified_jungle.md) |
| Rim Road | `exmoor` | `rim` | [`rooms/rim_road.md`](rooms/rim_road.md) |
| Neon Rain Express | `berwick` | `neon` | [`rooms/neon_rain_express.md`](rooms/neon_rain_express.md) |
| Sky-Whale Canyon | `settle` | `skywhale` | [`rooms/sky_whale_canyon.md`](rooms/sky_whale_canyon.md) |
| The Giants Meadow | `fosse` | `giantmeadow` | [`rooms/giants_meadow.md`](rooms/giants_meadow.md) |

A look that sets a moon (`sky: {moon, moon_bearing, ...}`) needs the room's sky system to have `moon` over 0 (0.01
will do): the sky builds its Moon only then. `moon_ringed: 1` makes it a ringed gas giant.

## Baking a route

```
dotnet run --project tools/hill_route -c Release -- <data folder> app/environments/routes/<route>.hill <route> [dry]
```

The data folder holds an OpenStreetMap extract of Great Britain, a 30 m elevation model of England and Wales and its
land-cover colours (none of it is in this repository; the header of `tools/hill_route/Program.cs` names the files).
A route is a few places in the tool's switch, joined by the shortest way along the roads; a place snaps to a named
road number where one is within 400 m. `dry` stops once the road is found and prints the roads' names, its length,
its steepest slope, its tightest bend and the places along it: check those before a full bake. Scotland is outside the
elevation model. A railway (`rail = true` in the switch) is given its two ends only (a place between them could snap
to the other track); `dry` prints its tunnels and bridges, its stations, the roads over it, its steepest 100 m and its
deepest cutting and highest bank. `RAIL_EVEN` (points, default 140) is how far the level is evened out.

**A route outside England and Wales** names its own data in the switch: `dataSet` (the heights and the colour,
`<dataSet>.tif` and `<dataSet>.surroundcolour`) and `mapFile` (one map file or several with `;` between, each an
`.osm.pbf` or an `.osm`; a thing in two of them is taken once: a line over a border needs both countries').

```
python tools/hill_data/fetch.py bernina 46.12 9.70 46.60 10.30 --out <data folder> --only heights,colour
```

fetches the heights (GEDTM30 v1.2) and the land's colour (the Sentinel-2 composite of ESA WorldCover 2021) for a
box (south west north east) by byte-range requests, only the tiles the box touches: 47 MB for this box, written
as a 6.6 MB GeoTIFF and a 0.2 MB colour file in the forms the bake reads. Needs Python 3.9 and numpy; no GDAL.
The map for the Bernina line is two regional extracts from download.geofabrik.de (Switzerland 553 MB, Italy
north-west 597 MB). The tool can also ask the Overpass API for a box's map (`--only map`, written as
`<name>.osm`), but on 2026-12-03 no public server answered for a box of this size, so that way and the bake's
reading of `.osm` are untried. Three more route options: `railKind` (`narrow_gauge` for a metre-gauge line),
`terminusKeep` (a terminus's station is kept when the map puts it this near the buffers; 45 m by default, 0 here)
and `endReach` (a line by way of places may begin and end on any track within this of its first and last place:
a terminus's yard, where the nearest track may be a siding with no way out but by backing). A line with sharp
points in its yards is given places on the line itself between its ends, so the search is the one that turns no
more than 50 degrees; the Bernina line's first bake from its two ends alone doubled back in both yards (curves
of 3 m). `HILL_DEBUG=1` prints each point tighter than 30 m.

## Files

| File | What it is |
|---|---|
| `app/scripts/env/systems/hillroad.gd` | the system |
| `app/scripts/env/systems/hillroad_profiles.gd` | what differs from road to road |
| `app/scripts/env/systems/hillroad_rail.gd`, `app/shaders/env_hillroad_track.gdshader`, `env_hillroad_tunnel.gdshader` | a railway: the track, tunnels, bridges, stations, the roads over it, the stops, the train that passes |
| `app/scripts/env/systems/route_map.gd`, `app/shaders/env_route_map.gdshader` | the route map |
| `app/shaders/env_hillroad_*.gdshader`, `env_hillroad_light.gdshaderinc`, `env_hillroad_card.gdshaderinc` | land, road, wall, house, card and tree shaders and their shared light |
| `app/environments/routes/*.hill` | the baked routes (0.5 to 1.1 MB each) |
| `app/environments/flora/cards/*.png` | the cards' pictures |
| `tools/hill_route/` | the bake |
| `tools/hill_data/fetch.py` | the heights and the land's colour for a box anywhere (a route outside England and Wales) |
| `tools/flora/generate_card.py`, `finish_card.py` | a card's picture from an image model, cropped and cleaned |
| `app/tests/test_room_<room>.gd`, `test_route_map.gd` | the tests |

## Not done

Road signs, finer land than the 30 m model gives, bridges as bridges (a causeway stands in), and
compressed card pictures (they are PNG: about 115 MB in all).
