# Salt Flats of a Dying Star

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/salt_flats.env.json` (Drives), tested by `app/tests/test_room_salt_flats.gd`. The fourteenth of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a white salt flat under a crimson sun. The road, the
heights (flat) and the buildings' places are the North Norfolk coast road's (route `norfolk`, 30.4 km); the salt, the
light and the names are this room's own (the profile `saltflat`). The shared pieces are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `norfolk`, `profile` `saltflat`. The cabins, the speed (35 mph by
  default) and the comfort settings are the Norfolk room's. No traffic, no walls, no hedges.
- **The land:** white (the profile's `land_mix`); seven new cards. Ridges of salt crust, salt crystals, red salt
  shrubs; a few bleached dead trees; spires of pink salt 30 to 160 m off and ruined brass dishes 60 to 220 m off.
  The buildings are the route's own, in salt-white.
- **The mirror** (the stage's `wet` 0.9): the road is mirror-wet all the way. No drops on the glass (the weather's
  panes are taken out). The sea is a still dark mirror with a faint light of its own.
- **The salt dust** (the profile's `motes`, `when: show`): 90 pale points lift when the film is not the thing to look
  at.
- **The light in the cabin:** a low ember; eased.
- **The cabin:** the trim **Garnet & Black** by default (new); the film-time accent in crimson.
- **The map** (`route_map`): skin `ember`, titled "The Salt Flats".

## The tellings

| Telling | What |
|---|---|
| Blood sun (default) | a crimson sun on the western horizon, the whole sky red, the salt rose-red |
| Mirror of stars | the star gone: the Milky Way at its fullest, a pale moon six times the Moon's size low in the west |

## The moments

| When | What |
|---|---|
| The way out (east) | the red sky all round; a flamingo stands 8 to 18 m from the road, once |
| The way back (west) | the car drives into the sun; a white llama standing on the salt, 9 to 22 m from the road, once |
| Later runs (the third leg on) | a small pale desert fox with large ears, 6 to 14 m from the road, once |
| Paused, intermission, credits, ended | the salt dust lifts; the crust cracks far off; the cabin's light warmer |
| Credits | the flamingo (if it has not yet shown) |

## The places

Brinegate (Brancaster), Old Dish (Burnham Market), Mirror Wells (Wells-next-the-Sea), Garnet Spit (Blakeney), Last
Light (Cley next the Sea). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Norfolk room's engine bed | as that room | the car |
| `wind` | `desert_wind` (recording) | all the way, low |
| `crust` | `lake_ice` (recording) | in the show only: the salt crust cracking |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `desert_wind`: Freesound 579250 by Danjocross, https://freesound.org/people/Danjocross/sounds/579250/
- `lake_ice`: Freesound 737896 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/737896/

No synth is used and no new recording was cut: both are from earlier journeys. The crust's sound is lake ice
cracking, used for salt. No flamingo's call was found under CC0.

## Cards

Seven made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed (the salt ridge was made twice: the first had a red sun in it): `salt_spire`, `salt_ridge_drift`,
`salt_crystals`, `brass_dish`, `tree_dead_white`, `shrub_red_salt`, `flamingo`.

Added for the way back and the later runs (made and checked the same way): `salt_llama`, `salt_fox`.

## Not done

- The sun is its true size: the sky system has no setting for a larger sun. The big disc in the night telling is the
  moon, and it is pale, not red.
- The land is not a mirror: only the road is wet. "The stars below the car" is not made.
- The salt ridges make the flat lumpy near the road; a true flat needs fewer, lower drifts.

## To judge in the headset

- The red: the whole world is red in Blood sun. Is it too much round a film?
- The way back into the sun: glare against the screen?
- The wet road's reflection of the sky.
- The salt ridges' size and number by the road.
- Mirror of stars: the land's level; the big pale moon.
- The trim's dark garnet hide.
