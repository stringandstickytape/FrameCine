# Winter Glass Kingdom

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/winter_glass.env.json` (Drives), tested by `app/tests/test_room_winter_glass.gd`. The twelfth of
the journeys that never were (`docs/fantasy-journeys-ideas.md`): a snowbound kingdom of ice at night. The road, the
heights and the buildings' places are the Hartside road's (route `hartside`, 17.0 km), with that room's lying snow;
the ice, the lights, the sky and the names are this room's own (the profile `winterglass`). The shared pieces are
described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `hartside`, `profile` `winterglass`. The cabins, the speed (25 mph
  by default) and the comfort settings are the Hartside room's. No traffic, no walls.
- **The ice** (the profile's `specimens`): lanterns of ice with a candle in each, 4.2 to 4.7 m from the road's
  middle (one point in five, each side); arches of ice 9 to 24 m off; the Glass Fjord's ice spires; castles of blue
  ice with gold in their windows 150 to 420 m off. The lanterns and the castles shine with their own light.
- **The trees:** firs heavy with snow and hung with small warm lights (new), with the Hartside room's snowy spruce,
  pine and birch. Snowy tussocks, rushes and heather; a few ice shards.
- **The ice dust** (the profile's `motes`, `when: always`): 110 small bright points that sink slowly near the road.
- **The snow on the air** (`weather`, `falls: snow`): a little all the time; more when the film is not the thing to
  look at (the cues `snow_falls` and `snow_eases`). No drops on the glass.
- **The light in the cabin:** cold and low in the film, warm candle-gold in the show; eased.
- **The cabin:** the trim **Ermine & Pale Birch** by default (new); the film-time accent in ice blue.
- **The map** (`route_map`): skin `frost`, titled "The Winter Glass Kingdom".

## The tellings

| Telling | What |
|---|---|
| Diamond night (default) | a full moon three times its size high in the south-south-east, the stars thick, the snow lit |
| Blue hour | the sun just down: blue snow, a rose line in the south-west, the moon low in the east |

## The moments

| When | What |
|---|---|
| The way out | a reindeer stands in the snow 8 to 18 m from the road, once |
| The way back | a white mountain hare sitting upright on snow, 6 to 14 m from the road, once |
| Later runs (the third leg on) | a swan carved from clear ice, 8 to 18 m from the road, once |
| Paused, intermission, credits, ended | the snow comes down; ice chimes; sleigh bells far off every 29 s or so; the cabin's light turns warm |
| Credits | the reindeer (if it has not yet shown) |

## The places

Frostgate (Melmerby), Crown Pass (Hartside), Glasshaven (Alston). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Hartside room's engine bed | as that room | the car |
| `wind` | `mountain_wind` (recording) | all the way, low |
| `chimes` | `wind_chimes` (recording) | in the show only |
| `sleigh` | `sleigh_bells` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `sleigh_bells`: Freesound 484391 by ktandry, https://freesound.org/people/ktandry/sounds/484391/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

No synth is used.

## Cards

Five made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `ice_castle`, `ice_arch`, `tree_fir_lights`, `ice_lamp`, `reindeer`. From the Glass Fjord: `ice_spire`,
`ice_shards`. The snowy plants and trees are the Hartside room's.

Added for the way back and the later runs (made and checked the same way): `winter_hare`, `ice_swan`.

## Not done

- The snow does not glitter of itself: the ice dust in the air stands in for "diamond" snow.
- The arches do not span the road: they stand beside it.
- No aurora (the Glass Fjord has it).

## To judge in the headset

- The ice lanterns at the road's edge: their number, their brightness against the headlights.
- The castles at 150 to 420 m: flat cards 44 m high. Do they read as far castles or as pictures?
- The moon on the snow: is the land bright enough to see, dark enough for the film?
- The trim: the pale hide read cream, and the door panels faintly green, in the test renders.
- The snow on a pause; the sleigh bells' level.
