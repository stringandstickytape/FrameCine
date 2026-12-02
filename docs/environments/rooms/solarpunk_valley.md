# Solarpunk Valley Road

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/solarpunk_valley.env.json` (Drives), tested by `app/tests/test_room_solarpunk_valley.gd`. The
thirteenth of the journeys that never were (`docs/fantasy-journeys-ideas.md`): a green valley of a kinder future, by
day. The road, the heights and the buildings' places are the Fosse Way's (route `fosse`, 26.8 km); the plants, the
houses, the light and the names are this room's own (the profile `solarpunk`). The shared pieces are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `fosse`, `profile` `solarpunk`. The cabins, the speed (30 mph by
  default) and the comfort settings are the Garden Drive room's. No traffic, no weather, no walls, the headlights
  off.
- **The land:** lavender and poppies by the road, with grass and buttercups (the lavender is new; the others are
  the library's); orchards of apple trees (new), poplars, oaks and birches (the library's).
- **The buildings:** the route's own, white under dark solar roofs; and as cards (the profile's `specimens`) white
  terraced houses with gardens on every balcony and glass garden domes 14 to 44 m off, and tall white wind turbines
  140 to 520 m off.
- **The pollen** (the profile's `motes`, `when: always`): 70 faint pale points near the road.
- **The light in the cabin:** the sun's; eased.
- **The cabin:** the trim **Oat Linen & Pale Oak** by default (new); the film-time accent in leaf green.
- **The map** (`route_map`): skin `parchment`, titled "The Solarpunk Valley Road".

## The tellings

| Telling | What |
|---|---|
| Summer morning (default) | a clear sun in the east, a few high clouds |
| Golden evening | a low sun in the west-north-west, a warm sky |

There is no night telling: this journey is the bright one.

## The moments

| When | What |
|---|---|
| The way out | a white stork stands in the grass 8 to 18 m from the road, once |
| The way back | a brown hare sitting upright among wildflowers, 6 to 14 m from the road, once |
| Later runs (the third leg on) | a white and leaf-green hot-air balloon with a wicker basket, 60 to 180 m from the road, once |
| Paused, intermission, credits, ended | bees in the lavender; the turbines' low sound far off; the cabin's light a little warmer |
| Credits | the stork (if it has not yet shown) |

## The places

Sunmarket (Stow-on-the-Wold), Watermeadows (Bourton-on-the-Water), Orchard Cross (Northleach), Greenbridge
(Fossebridge), Windrow (Fosse Cross). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Garden Drive room's engine bed | as that room | the car |
| `birds` | `spring_birds` (recording) | all the way, low |
| `bees` | `lavender_bees` (recording) | in the show only |
| `turbine` | `turbine_hum` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `lavender_bees`: Freesound 315966 by MarekWojtaszek, https://freesound.org/people/MarekWojtaszek/sounds/315966/
- `turbine_hum`: Freesound 827927 by nicotep, https://freesound.org/people/nicotep/sounds/827927/
- `spring_birds`: Freesound 566147 by jakubp.jp, https://freesound.org/people/jakubp.jp/sounds/566147/

No synth is used. The car keeps its engine's sound: an electric car's quiet was not made.

## Cards

Six made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `wind_turbine`, `eco_house`, `glass_dome`, `lavender_drift`, `tree_orchard`, `white_stork`. A poppy drift
and a poplar were made too, but the library has its own cards of those names: the library's are used and the new
ones were not kept.

Added for the way back and the later runs (made and checked the same way): `meadow_hare`, `white_balloon`.

## Not done

- The turbines' blades do not turn.
- No airships, no canals, no people (the app has none).
- The car's engine sound is the grand tourer's.

## To judge in the headset

- By day the film competes with a bright land: is the room too bright for a film? (Golden evening is dimmer.)
- The turbines as still cards on the skyline.
- The houses and domes as flat cards 14 to 44 m off: do they turn oddly as the car goes by?
- The lavender's violet and the poppies' red together.
- The trim: the pale hide reads olive-cream and the door panels pale green in the test renders.
- Bees and turbines on a pause: their levels.
