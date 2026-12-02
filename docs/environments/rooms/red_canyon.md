# Red Canyon Road

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/red_canyon.env.json` (Drives), tested by `app/tests/test_room_red_canyon.gd`. The eleventh of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a desert canyon road. The road, the heights and the
buildings' places are the Llanberis Pass road's (route `llanberis`, 17.0 km); the rock's colour, the plants, the
light and the names are this room's own (the profile `canyon`). The shared pieces are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `llanberis`, `profile` `canyon`. The cabins, the speed (30 mph by
  default) and the comfort settings are the Llanberis room's. No traffic, no weather, no walls.
- **The land:** red sandstone (the profile's `land_mix`); eleven new cards. Sage and golden grass, agaves, a few
  cactus in flower; twisted junipers high up; cottonwoods and fan palms low down by turquoise water.
- **The rocks** (the profile's `specimens`): sandstone spires with cap rocks and natural arches 24 to 110 m off;
  broken carved obelisks 9 to 30 m off.
- **The dust** (the profile's `motes`, `when: always`): 70 faint warm points near the road.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): the sun's by day, a low
  ember at night; eased.
- **The cabin:** the trim **Terracotta & Dark Walnut** by default (new); the film-time accent in orange.
- **The map** (`route_map`): skin `parchment`, titled "The Red Canyon Road".

## The tellings

| Telling | What |
|---|---|
| Golden hour (default) | a low sun in the west-north-west, the rock on fire, a violet sky above |
| Desert stars | a clear moonless night, the Milky Way at its fullest, a last ember on the horizon |

## The moments

| When | What |
|---|---|
| The way out | an ibex stands on its rock 8 to 16 m from the road, once |
| The way back | a desert tortoise on a flat red rock, 6 to 14 m from the road, once |
| Later runs (the third leg on) | a coyote sitting on a red rock, 8 to 18 m from the road, once |
| Paused, intermission, credits, ended | a hawk cries far off every 31 s or so; the cabin's light warmer |
| Credits | the ibex (if it has not yet shown) |

## The places

Cottonwood Wells (Capel Curig), Echo Summit (Pen-y-Pass), Arch Rock (Nant Peris), Mirror Oasis (Llanberis). The
other names are left out; a name shows only where the route's data has that place.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Llanberis room's engine bed | as that room | the car |
| `wind` | `desert_wind` (recording) | all the way, low |
| `hawk` | `hawk_cry` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `desert_wind`: Freesound 579250 by Danjocross, https://freesound.org/people/Danjocross/sounds/579250/
- `hawk_cry`: Freesound 770032 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/770032/

No synth is used. The wind is wind in cottonwood leaves: it may read as leaves more than as desert.

## Cards

Eleven made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `tree_juniper_twisted`, `tree_palm_oasis`, `tree_cottonwood_gold`, `sandstone_arch`, `sandstone_spire`,
`obelisk_ruin`, `sage_drift`, `agave`, `cactus_bloom`, `red_grass_drift`, `canyon_ibex`.

Added for the way back and the later runs (made and checked the same way): `canyon_tortoise`, `canyon_coyote`.

## Not done

- The land's shape is a Welsh pass: smooth slopes, not cliffs and mesas. Only the colour and the cards make the
  canyon.
- No heat shimmer; no dust behind the car.
- The ibex is twice its true size so that it reads from the seat.

## To judge in the headset

- The red of the land in the low sun: rich, or too much?
- The slopes: do they pass for a canyon, or do they read as red hills?
- The cactus flowers' magenta (cut down once already).
- The spires and arches as flat cards at 24 to 110 m: do they turn oddly as the car goes by?
- Desert stars: the land's level against the sky.
- The wind's sound; the hawk's level.
