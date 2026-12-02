# Rim Road

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/rim_road.env.json` (Drives), tested by `app/tests/test_room_rim_road.gd`. The twenty-first of the
journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Rim Road"): a drive along the rim of a made world.
The road, the sea, the heights and the buildings' places are the Exmoor coast road's (route `exmoor`); the land,
the works and the names are this room's own (the profile `rim`). The shared pieces are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `exmoor`, `profile` `rim`. The cabins, the speed (35 mph by
  default) and the comfort settings are the Exmoor room's. No traffic, no weather, no walls.
- **The land:** bright emerald (the profile's `land_mix`); eight new cards. Emerald turf with white flowers, drifts
  of cyan star flowers; umbrella trees and blue palms. The sea is turquoise (the profile's `sea_water`).
- **The works** (the profile's `specimens`): white relay pylons with a lit cyan ring 6 to 9 m from the road's
  middle (one point in thirty); dishes and low white habitats 14 to 50 m off. The buildings are the route's own, in
  white.
- **The lights** (the profile's `motes`, `when: show`): 70 bright points on a pause.
- **The cabin:** the trim **Pearl & Teal** by default (new); the film-time accent in cyan.
- **The map** (`route_map`): skin `chart`, titled "The Rim Road".

## The tellings

| Telling | What |
|---|---|
| Bright noon (default) | a clean deep sky above a turquoise sea |
| Long evening | violet above, a cyan-gold band at the sea's edge, a moon and the first stars |

## The moments

| When | What |
|---|---|
| The way out | a great white sea bird stands on a rock 7 to 16 m from the road, once |
| The way back | a white deer with pale blue antlers standing in grass, 9 to 20 m from the road, once |
| Later runs (the third leg on) | a sleek white hovering machine with a glowing cyan ring, 10 to 24 m from the road, once |
| Paused, intermission, credits, ended | gulls call; bright points drift in; the cabin's light cyan |
| Credits | the sea bird (if it has not yet shown) |

## The places

Anchorhead (Porlock), Greenshelf (Oare), Farpoint (Lynmouth). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Exmoor room's engine bed | as that room | the car |
| `waves` | `sea_wall_waves` (recording) | all the way, on the sea's side, below |
| `gulls` | `harbour_gulls` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `sea_wall_waves`: Freesound 640542 by richwise, https://freesound.org/people/richwise/sounds/640542/
- `harbour_gulls` (new): Freesound 829207 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/829207/

No synth is used. The gulls were recorded at a harbour pier: other harbour sounds may be in the cut.

## Cards

Eight made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `relay_pylon`, `relay_dish`, `habitat_white`, `tree_umbrella`, `tree_blue_palm`, `grass_emerald_drift`,
`flower_cyan_drift`, `sea_bird_white`. None has writing.

Added for the way back and the later runs (made and checked the same way): `white_deer`, `ring_drone`.

## Not done

- The world does not curve up: no far arc of land in the sky, no second sun. It reads as a clean bright coast with
  works on it, not plainly as a ring.
- The pylons are still: no beams between them.
- The sea has no specimens of its own (no platforms, no ships).

## To judge in the headset

- Is it more than "a green coast with white poles"? The idea's ring is not shown.
- The pylons 6 to 9 m from the road's middle, 14 m tall: their passing rate at 35 mph.
- The bright sky and land by day round a film.
- The gulls on a pause: harbour noise in the cut?
- The trim: pale hide with teal inserts.
