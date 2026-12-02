# Martian Canyon

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/martian_canyon.env.json` (Drives), tested by `app/tests/test_room_martian_canyon.gd`. The
seventeenth of the journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Martian Canyon Sleeper", made as
a road): a drive on Mars. The road, the heights and the buildings' places are the Snake Pass road's (route `snake`,
21.6 km); the dust, the rock, the sky and the names are this room's own (the profile `mars`). The shared pieces are
described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `snake`, `profile` `mars`. The cabins, the speed (30 mph by
  default) and the comfort settings are the Snake Pass room's. No traffic, no weather, no walls, no plant outside
  the greenhouses.
- **The land:** rust-red (the profile's `land_mix`, in full); eight new cards. Scatters of red rocks, dark boulders;
  wind-carved pinnacles where the route has woods (the profile's "trees", solid: they do not sway); mesas 220 to
  700 m off.
- **The works** (the profile's `specimens`): weather masts with a green lamp 5 to 7 m from the road's middle (one
  point in fourteen); habitat modules and greenhouse tunnels with their lights on 14 to 44 m off. The buildings are
  the route's own, in dusted white.
- **The dust** (the profile's `motes`, `when: always`): 70 faint points near the road.
- **The cabin:** the trim **Rust & Pale Ash** by default (new); the film-time accent in orange. The engine's bed is
  5 dB lower than the Snake Pass room's.
- **The map** (`route_map`): skin `parchment`, titled "The Martian Canyon".

## The tellings

| Telling | What |
|---|---|
| Butterscotch noon (default) | a small pale sun in a tan sky |
| Blue sunset | the sky dark tan above and cold blue round the low sun, as it is on Mars |

## The moments

| When | What |
|---|---|
| The way out | a dust devil stands 24 to 70 m off over the plain, once |
| The way back | a small six-wheeled rover with a solar panel deck and a camera mast, 9 to 22 m from the line, once |
| Later runs (the third leg on) | a silver landing craft on three legs with a dusty hull, 16 to 44 m from the line, once |
| Paused, intermission, credits, ended | the cabin's air plant hums; the cabin's light warmer |
| Credits | the dust devil (if it has not yet shown) |

## The places

Rustgate (Glossop), Dust Devil Pass (Snake Pass), Greenhouse Row (Bamford). The other names are left out; a name
shows only where the route's data has that place.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Snake Pass room's engine bed, 5 dB lower | as that room | the car |
| `wind` | `desert_wind` (recording) | all the way, very low: thin air |
| `air` | `habitat_air` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `desert_wind`: Freesound 579250 by Danjocross, https://freesound.org/people/Danjocross/sounds/579250/
- `habitat_air`: Freesound 851794 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/851794/

No synth is used and no new recording was cut: both are from earlier journeys.

## Cards

Eight made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `mars_boulder`, `mars_rocks_drift`, `mars_mesa`, `mars_spire`, `mars_greenhouse`, `mars_habitat`,
`mars_mast`, `dust_devil`. None has writing or a flag.

Added for the way back and the later runs (made and checked the same way): `mars_rover`, `mars_lander`.

## Not done

- It is a road, not a sleeper train.
- The dust devil is a still card, thin and pale: the test render did not show it clearly.
- No two small moons; no dust thrown up by the car.
- Where the route has woods the pinnacles stand as thick as trees: a "stone forest", not a true Martian plain.

## To judge in the headset

- The stone forests: striking, or wrong?
- The tan sky by day: is the room too bright round a film?
- Blue sunset: does the blue round the sun read, on the way back (west)?
- The dust devil: can it be seen at all?
- The mesas as flat cards 220 to 700 m off.
- The trim: rust hide with pale inserts.
