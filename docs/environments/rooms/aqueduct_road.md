# Ancient Aqueduct Road

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/aqueduct_road.env.json` (Drives), tested by `app/tests/test_room_aqueduct_road.gd`. The nineteenth
of the journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Ancient Aqueduct Road"): a drive through a
sun-bleached classical hill country. The road, the heights and the buildings' places are the Llanberis Pass road's
(route `llanberis`); the land, the ruins and the names are this room's own (the profile `aqueduct`). The shared
pieces are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `llanberis`, `profile` `aqueduct`. The cabins and the comfort
  settings are the Llanberis room's; 30 mph by default. No traffic, no weather, no walls.
- **The land:** dry gold (the profile's `land_mix`); seven new cards and two of the library's (`grass_gold_drift`,
  `tree_cypress`). Golden grass with poppies, rosemary in flower; olives, cypresses (most by the road) and stone
  pines; broken columns on the banks; colonnades 14 to 50 m off; the tiers of an aqueduct 160 to 520 m off.
- **The buildings:** the route's own, in lime wash under terracotta.
- **The dust** (the profile's `motes`, `when: show`): 70 gold points on a pause.
- **The cabin:** the trim **Marble & Olive Wood** by default (new); the film-time accent in warm gold.
- **The map** (`route_map`): skin `parchment`, titled "The Ancient Aqueduct Road".

## The tellings

| Telling | What |
|---|---|
| Golden afternoon (default) | high sun, a deep blue sky |
| Rose evening | the land turned rose and gold, a long afterglow |

## The moments

| When | What |
|---|---|
| The way out | a white goat stands on a marble block 7 to 16 m from the road, once |
| The way back | a tortoise on a fallen block of marble, 6 to 14 m from the road, once |
| Later runs (the third leg on) | a hoopoe bird with its crest raised, 6 to 14 m from the road, once |
| Paused, intermission, credits, ended | water runs close by; gold dust in the light |
| Credits | the goat (if it has not yet shown) |

## The places

Fontana (Capel Curig), Col of the Winds (Pen-y-Pass), Olivetum (Nant Peris), Aquae Clarae (Llanberis). The other
names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Llanberis room's engine bed | as that room | the car |
| `cicadas` | `cicadas` (recording) | all the way, low |
| `water` | `valley_brook` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `cicadas` (new): Freesound 539790 by denkmal, https://freesound.org/people/denkmal/sounds/539790/
- `valley_brook`: Freesound 819768 by pepasystem, https://freesound.org/people/pepasystem/sounds/819768/

No synth is used.

## Cards

Seven made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `aqueduct_arches`, `marble_colonnade`, `column_broken`, `tree_olive`, `tree_stone_pine`, `rosemary_drift`,
`goat_white`. Two more cards made in the same way (a cypress, golden grass) were not used: the library has cards of
those names already.

Added for the way back and the later runs (made and checked the same way): `marble_tortoise`, `hoopoe_capital`.

## Not done

- The road does not run on or under the aqueduct: the aqueduct is a flat card far off.
- No fountains, no statues, no vineyards.
- The land's shape is a Welsh pass: bare slopes, few trees where the route has no woods.

## To judge in the headset

- The aqueduct as a 70 m flat card: does it read at 160 to 520 m, and does it turn oddly as the car passes?
- The colonnades 14 to 50 m off: flat cards near the road.
- The cicadas' level under a film (a steady high sound).
- Rose evening: the land goes strongly orange.
- The trim: pale hide with green-gold wood.
