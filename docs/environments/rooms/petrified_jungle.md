# Petrified Jungle

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/petrified_jungle.env.json` (Drives), tested by `app/tests/test_room_petrified_jungle.gd`. The
twentieth of the journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Petrified Jungle"): a drive
through a primeval jungle gorge. The road, the river, the heights and the buildings' places are the Wye Valley
road's (route `wye`); the jungle and the names are this room's own (the profile `jungle`). The shared pieces are
described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `wye`, `profile` `jungle`. The cabins and the comfort settings are
  the Wye road room's; 25 mph by default. No traffic, no weather. The road's stone walls stay, mossed.
- **The land:** deep green (the profile's `land_mix`); nine new cards. Emerald ferns, horsetails, orchids that glow
  like lanterns; tree ferns and cycads by the road, giant buttressed trees with lianas in the woods; fallen trunks
  turned to banded stone 7 to 22 m off; old stones carved with spirals 7 to 20 m off.
- **The fireflies** (the profile's `motes`, `when: always`): 90 green-gold points near the road.
- **The cabin:** the trim **Fern & Teak** by default (new); the film-time accent in pale green.
- **The map** (`route_map`): skin `parchment`, titled "The Petrified Jungle".

## The tellings

| Telling | What |
|---|---|
| Emerald morning (default) | a green light through mist |
| Lantern dusk | deep green dark; the orchids and the fireflies are the lights |

## The moments

| When | What |
|---|---|
| The way out | a giant dragonfly rests 7 to 15 m from the road, once |
| The way back | a giant butterfly with iridescent blue wings resting on a mossy stone, 7 to 15 m from the road, once |
| Later runs (the third leg on) | a small feathered dinosaur with green and russet plumage, 7 to 16 m from the road, once |
| Paused, intermission, credits, ended | a stream runs close by; the cabin's light warmer |
| Credits | the dragonfly (if it has not yet shown) |

## The places

Stonewood Gate (St Arvans), Fernhold (Tintern), Cycad Ford (Brockweir), Orchid Falls (Llandogo), Lianabrook
(Whitebrook), Amberford (Redbrook), The Old Stones (Monmouth). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Wye road room's engine bed | as that room | the car |
| `jungle` | `jungle_morning` (recording) | all the way: birds and insects of a rainforest morning |
| `water` | `valley_brook` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `jungle_morning` (new): Freesound 676675 by felix.blume, https://freesound.org/people/felix.blume/sounds/676675/
- `valley_brook`: Freesound 819768 by pepasystem, https://freesound.org/people/pepasystem/sounds/819768/

No synth is used. The jungle recording's page says a road is heard far away at its end; the cut is from 99.5 s to
129.5 s of 159 s, chosen as the steadiest half minute. Listen for it.

## Cards

Nine made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `tree_fern_giant`, `tree_jungle_giant`, `tree_cycad`, `orchid_lantern`, `fern_emerald_drift`,
`horsetail_drift`, `petrified_trunk`, `stone_idol`, `dragonfly_giant`. The carved stones have spirals only: no
writing, no face.

Added for the way back and the later runs (made and checked the same way): `butterfly_giant`, `feather_runner`.

## Not done

- No great beasts, no waterfalls, no hanging bridges.
- The dragonfly is a still card at rest: it does not fly.
- The same jungle sound serves both tellings: a morning chorus at dusk.
- The buildings are the Wye villages' houses in mossed stone, not ruins.

## To judge in the headset

- The houses and the neat stone walls in a jungle: do they break it?
- The mist by day: the far hills go pale green-grey.
- Lantern dusk: are the orchids enough light, or is it only dark?
- The jungle recording under a film (birds are busy); the far road at its end, if it is heard.
- The trim: dark green hide with teak.
