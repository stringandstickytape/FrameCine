# Mushroom Hollow Road

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/mushroom_hollow.env.json` (Drives), tested by `app/tests/test_room_mushroom_hollow.gd`. The seventh
of the journeys that never were (`docs/fantasy-journeys-ideas.md`): a drive through an old wood at deep twilight
where the mushrooms are the lamps. The road, the heights and the buildings' places are the New Forest drives' (route
`newforest`, 13 km); the plants, the light and the names are this room's own (the profile `hollow`). The shared
pieces are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `newforest`, `profile` `hollow`. The cabins, the speed (20 mph by
  default) and the comfort settings are the New Forest room's. No traffic, no weather, never day.
- **The plants:** nine new cards and the Enchanted Forest's ancient tree, every one with its own light: clusters of
  amber toadstools, tall turquoise bell caps, stumps tiered with glowing brackets, moss dotted with spore lights,
  ferns rimmed with light; willows with embers in their roots, mushrooms as tall as trees, hollow oaks lit from
  inside.
- **The wake** (the profile's `wake`): away from the car a plant keeps 30 % of its glow. It flares as the car's
  beams reach it and fades behind the car over some 100 m.
- **The wood remembers:** from the way back on, the plants away from the car keep 55 % of their glow.
- **The mist** (the look's `mist` 1): low on the road at twilight.
- **The spores** (the profile's `motes`, `when: show`): 120 points of amber and turquoise light drift round the car
  when the film is not the thing to look at.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): a faint green from the
  dark outside, amber in the show; eased.
- **The cabin:** the trim **Amber & Bog Oak** by default (new); the film-time accent in amber.
- **The map** (`route_map`): skin `night`, titled "Mushroom Hollow".

## The tellings

| Telling | What |
|---|---|
| Mushroom twilight (default) | the last green-blue light through the trees, a few stars, mist on the road |
| Owl-light | full night: the mushrooms, the stars and the Milky Way are all the light there is |

## The moments

| When | What |
|---|---|
| The way out | the wake; an owl on a stump 6 to 16 m from the road, its eyes lit, once |
| The way back | the wood remembers: the mushrooms the car woke still glow, and flare again as it passes; a hedgehog beside two small softly glowing mushrooms, 5 to 8 m from the road, once (not made out in the renders) |
| Later runs (the third leg on) | as the way back; a badger beside a softly glowing mushroom, 7 to 14 m from the road, once |
| Paused, intermission, credits, ended | the spores; an owl hooting; leaves in the wind; the crickets louder |
| Credits | the owl (if it has not yet shown) |

## The places

Mosshade (Mogshade Hill), Boletewood (Bolderwood Hill), Sporefall (Acres Down). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the New Forest room's engine bed | as that room | the car |
| `night_chorus` | `night_crickets` (recording) | 40 % in the film, full in the show |
| `owl` | `owl_hoots` (recording) | in the show only |
| `leaves` | `leaves_rustle` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `owl_hoots`: Freesound 745208 by Patrick_Corra, https://freesound.org/people/Patrick_Corra/sounds/745208/
- `night_crickets`: Freesound 570994 by TRP, https://freesound.org/people/TRP/sounds/570994/
- `leaves_rustle`: Freesound 378725 by lunchmoney, https://freesound.org/people/lunchmoney/sounds/378725/

No synth is used.

## Cards

Nine made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `shroom_amber_cluster`, `shroom_teal_tall`, `shroom_shelf_stump`, `moss_glow_drift`, `fern_dusk_drift`,
`tree_willow_roots`, `tree_shroom_giant`, `tree_oak_hollow`, `hollow_owl`. The Enchanted Forest's: `tree_ancient`.

Added for the way back and the later runs (made and checked the same way): `hollow_hedgehog`, `hollow_badger`.

## Not done

- The idea asks for a wake "warmer and shorter" than the Exoplanet Drive's: it is the same wake (the same length,
  the same drift to violet as it fades). Only its levels are this room's.
- No pools of spores on the tarmac: the spores are in the air, in the show.

## To judge in the headset

- How bright the wood is at 30 %, and at 55 % on the way back: is the film still the brightest thing?
- The wake's violet drift over amber mushrooms: right, or should this room's wake stay warm?
- The giant mushrooms beside the road: their size from the seat.
- The owl: can it be seen at 6 to 16 m?
- The trim's amber hide.
- The owl's hooting on a pause: its level and how often.
