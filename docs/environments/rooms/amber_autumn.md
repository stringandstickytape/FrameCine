# Amber Autumn Valley

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/amber_autumn.env.json` (Drives), tested by `app/tests/test_room_amber_autumn.gd`. The first of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a drive up a river valley at the height of an autumn
that does not end. The line, the heights, the river and the villages are the Wye road's (route `wye`, as the
Enchanted Forest); what stands on the land is this room's own (the profile `amber`,
`app/scripts/env/systems/hillroad_profiles.gd`). The shared pieces it uses are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `wye`, `profile` `amber`, no traffic, no rain. 25 mph by default.
- **The land:** beech, oak and maple in copper, russet and crimson, gold birch, aspen and larch (larch above 140 m),
  rowan and cherry by the road; rust bracken, gold fern, drifts of fallen leaves, gold grass, rose hips, bramble,
  red dogwood and toadstools; mossy standing stones (a few metres from the road) and the arches of an old aqueduct
  far off (70 to 170 m); half of the valley's houses are ruins; the others are honey stone under russet tiles. The
  land's own colour is pulled to ochre (`land_mix`).
- **The falling leaves** (`weather`, `falls` `leaves`): 900 leaves in two colours (russet and gold), tumbling, in the
  wind. A drift, not weather: nothing is wet, no wipers, no sound of rain. A quarter of them fall while the film
  plays.
- **Gold dust** (the profile's `motes`): 90 slow points of warm light, at all hours.
- **The light in the cabin** (`light`: `outside_colour` and `outside_level` follow the channels `journey.light` and
  `journey.light_level`, eased over 0.8 s on top of the journey's own easing): the low sun where the valley lets it
  reach the road. Measured over six minutes of the drive: from 0 to 0.90, changing at most 0.36 a second.
- **The cabin** (`cabin`, `kit`): the three cabins of the hill roads; the trim **Russet & Honey Walnut** by default;
  the film-time accent strips in amber (`accent_film`).
- **The map** (`route_map`): skin `parchment`, titled "The Amber Valley".

## The tellings

The setting **Telling** (`time_of_day`):

| Telling | What |
|---|---|
| Golden hour (default) | the sun 8 degrees up in the west-north-west, warm haze, a third of the sky in cloud |
| Misty morning | the sun low in the east through thick mist on the river (about a kilometre is seen) |
| Harvest moon | night; the light is a great moon's, low in the east (6.5 times the Moon's real size), stars, no sun's disc |

## The moments

| When | What |
|---|---|
| The way out (leg 0) | a fox sits by the road on the left, 9 to 22 m off, once, between 20 % and 70 % of the line |
| The way back (leg 1) | a stag stands on open ground at least 4 m above the road, 55 to 140 m off, once |
| Later runs (the third leg on) | the fox and the stag do not come again; a tawny owl perched on a mossy stump among fallen leaves, 7 to 16 m from the road, once |
| Paused, intermission, credits, ended | the leaves come down four times as thick (over 4 s) and the sound of leaves rises; back over 6 s when the film goes on |
| Credits | the stag stands whichever leg it is (if it has not yet) |

## The places

The Wye's villages under their own names here: Russetgate (St Arvans), Amberwell (Tintern), Copperbeech (Brockweir),
Goldenfall (Llandogo), Fernbrook (Whitebrook), Rowanford (Redbrook), Harvest End (Monmouth). No other name is
written.

## Sounds

| Bed | Sound | What |
|---|---|---|
| `gt_w12` | synth | the engine, as the Enchanted Forest's |
| `valley_wind` | `mountain_wind` (recording) | the valley's air, low |
| `leaves` | `leaves_rustle` (recording) | leaves in the wind about the car; at 35 % in the film, full on a pause |
| `owl` | `owl_hoots` (recording) | a tawny owl, under the harvest moon only; never over the film |
| `birds` | `spring_birds` (recording) | birdsong in the morning, at half level in the golden hour; never over the film |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0):

- `leaves_rustle`: Freesound 378725 by lunchmoney, https://freesound.org/people/lunchmoney/sounds/378725/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `owl_hoots`: Freesound 745208 by Patrick_Corra, https://freesound.org/people/Patrick_Corra/sounds/745208/
- `spring_birds` (a spring recording in an autumn room: listen for it): Freesound 566147 by jakubp.jp, https://freesound.org/people/jakubp.jp/sounds/566147/
- `leaf_gust` (cut and registered, not yet played by this room): Freesound 848978 by gsparrysound,
  https://freesound.org/people/gsparrysound/sounds/848978/
- `wind_chimes` (cut and registered for the halts of later journeys): Freesound 644684 by Cigaro30,
  https://freesound.org/people/Cigaro30/sounds/644684/

The cuts were chosen by measurement (the steadiest length; the loudest gust), not by ear.

## Cards

Twenty, each made by an image model from a written description (`tools/flora`), each looked at before it was packed:
`tree_maple_crimson`, `tree_beech_autumn`, `tree_birch_gold`, `tree_oak_autumn`, `tree_larch_gold`,
`tree_aspen_gold`, `tree_rowan_autumn`, `tree_cherry_autumn`, `bracken_rust`, `fern_gold`, `leaf_drift`,
`toadstools`, `grass_gold_drift`, `rosehip`, `bramble_autumn`, `dogwood_red`, `stag`, `fox`, `stone_mossy`,
`aqueduct`.

Added for the way back and the later runs (made and checked the same way): `amber_owl`.

## Measured

1.63 million triangles and 918 draws with every plant of the route planted at once (the test's worst case; the
headset streams them), 900 particles, within the hill road's allowance. Comfort: the road's own limits (the same
line and speeds as the Enchanted Forest); the cabin's light is eased (above).

## To judge in the headset

- The leaves' size, speed and number through the side glass, in the film and on a pause.
- The sun in the cabin: does it read as sun through trees, or as the lamps changing?
- The fox and the stag: are they seen at all at 25 mph, and do they look like cards?
- The misty morning's thickness; the harvest moon's size.
- The leaves' sound: a recording chosen blind.
