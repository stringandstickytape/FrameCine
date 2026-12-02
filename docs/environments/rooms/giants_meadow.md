# The Giant's Meadow

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/giants_meadow.env.json` (Drives; the room's name is written "The Giants Meadow": a room's name
cannot have an apostrophe), tested by `app/tests/test_room_giants_meadow.gd`. The twenty-fourth and last of the
journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Giant's Meadow"): a drive through a summer meadow
seen from a mouse's height. The road, the heights and the buildings' places are the Fosse Way's (route `fosse`);
the meadow and the names are this room's own (the profile `giantmeadow`). The shared pieces are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `fosse`, `profile` `giantmeadow`. The cabins, the speed (30 mph
  by default) and the comfort settings are the Fosse Way room's. No traffic, no weather, no walls.
- **The meadow:** ten new cards, at a giant's scale. Clover in drifts 7 m wide and 3.5 m tall, buttercups 6 m
  tall, acorns like boulders; as the "trees": grass blades 22 m tall, ox-eye daisies 26 m, foxgloves 28 m,
  dandelion clocks 30 m (many by the road); red toadstools 16 m tall 12 to 44 m off; a snail the size of a van
  8 to 22 m off, rare.
- **The seeds** (the profile's `motes`, `when: always`): 130 pale and gold points, larger than other rooms',
  drift over the road up to 14 m high, in the film too.
- **The cabin:** the trim **Buttercup & Leaf Green** by default (new); the film-time accent in gold.
- **The map** (`route_map`): skin `parchment`, titled "The Giant's Meadow".

## The tellings

| Telling | What |
|---|---|
| High summer (default) | a warm low sun through the stalks |
| Dewy morning | cool and misty, the sun pale |

## The moments

| When | What |
|---|---|
| The way out | a ladybird the size of a car climbs a stalk 9 to 20 m from the road, once |
| The way back | a huge bumblebee on a huge pink clover flower, 6 m up, 10 to 20 m from the road, once (not made out in the renders) |
| Later runs (the third leg on) | a huge green grasshopper clinging to a thick grass stem, 5 m up, 10 to 20 m from the road, once (not made out in the renders) |
| Paused, intermission, credits, ended | a bumblebee passes close, about every 23 s; the cabin's light gold |
| Credits | the ladybird (if it has not yet shown) |

## The places

Cloverholm (Stow-on-the-Wold), Dewpond (Bourton-on-the-Water), Buttercup Cross (Northleach), Snail Bridge
(Fossebridge), Dandelion Down (Fosse Cross). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Fosse Way room's engine bed | as that room | the car |
| `meadow` | `meadow_ground` (recording) | all the way: insects and birds, recorded on the ground in a meadow |
| `bee` | `bumblebee_pass` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `meadow_ground` (new): Freesound 529670 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/529670/
- `bumblebee_pass` (new): Freesound 647661 by ValentinPetiteau, https://freesound.org/people/ValentinPetiteau/sounds/647661/

No synth is used. The sounds are at their true size: nothing is slowed or deepened to match the giant scale.

## Cards

Ten made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `tree_giant_daisy`, `tree_giant_dandelion`, `tree_giant_grass`, `tree_giant_foxglove`,
`giant_clover_drift`, `giant_buttercup`, `giant_toadstool`, `giant_snail`, `giant_ladybird`, `giant_acorn`.

Added for the way back and the later runs (made and checked the same way): `giant_bumblebee`, `giant_grasshopper`.

## Not done

- **It is made of cards, not meshes.** The ideas page says this journey needs real 3D meshes, because a
  1024-pixel card 30 m tall is about 3 cm a pixel and will look soft close to. In the test renders (960 pixels
  wide) the cards read well; the headset will show them softer, and flat as the car passes close under them.
- **The dandelion clock does not let go** as the car passes under it (the idea's moment): the seeds drift all the
  time, from nowhere.
- Nothing arches over the road: the stalks stand beside it.
- The houses are the Cotswold villages' own, at their true size, in acorn-brown and straw: among 26 m daisies
  they read as small houses, which may be right or may break the scale.
- The road's own width and the car are at true size: only the plants are giant.

## To judge in the headset

- The softness and the flatness of the giant cards near the road: is this journey acceptable as cards, or must it
  wait for meshes?
- The clover drifts 3.5 m tall at the verge: they block much of the side view. Too close, too many?
- The houses' scale.
- The seeds: 130 large points all the time, in the film too. Too busy round a film?
- The bumblebee on a pause (its level is a guess); the meadow recording under a film.
- The trim: yellow hide with green inserts. Loud.
