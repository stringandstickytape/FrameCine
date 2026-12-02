# Bioluminescent Exoplanet Drive

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/lumen_drive.env.json` (Drives), tested by `app/tests/test_room_lumen_drive.gd`. The fourth of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a night drive on another world, its plants glowing blue,
cyan and violet, a ringed giant in the sky. The road, the heights, the lake and the buildings' places are the
Kirkstone road's (route `kirkstone`); the plants, the sky, the light and the names are this room's own (the profile
`lumen`). The shared pieces are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never
were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `kirkstone`, `profile` `lumen`. The cabins (grand tourer, saloon,
  touring coach), the speed and the comfort settings are the Kirkstone room's. No traffic, no weather, always night.
- **The plants:** twelve cards, every one with its own light: fans with glowing veins, bulbs on stalks, spiral
  ferns, cushion moss, beaded reeds, cup leaves, weeping tendrils; umbrella trees, spire trees, coral trees; pillars
  of rock veined with crystal. No lineside walls.
- **The wake** (the profile's `wake`; `app/shaders/env_hillroad_card.gdshaderinc`): away from the car a plant keeps
  14 % of its glow. It flares to 130 % as the car's beams reach it (from 75 m ahead) and fades behind the car over
  some 100 m (to a third in 110 m), its hue drifting to violet: a ribbon in the side and rear windows. Nothing is
  kept for each plant: the shader has the car's place.
- **The valley remembers:** from the way back on, the plants away from the car keep 40 % of their glow.
- **The ringed giant** (the sky's `moon_ringed`; `app/shaders/env_sky_moon.gdshader`): where the Moon would be, a
  banded gas giant 25 degrees across with tilted rings out to 2.3 times its radius, 30 degrees up in the east (the
  right of a car going north). The land's faint light comes from it.
- **The lake** (Ullswater's place): it glows (the stage's `sea_light` 0.62: lines of cold light on the ripples).
- **The spores** (the profile's `motes`, `when: show`): 110 points of cyan and violet light swirl round the car when
  the film is not the thing to look at.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): a cold blue from the
  dark outside (0.28 in the film), more and more violet in the show (0.51 on a pause); eased.
- **The cabin:** the trim **Midnight & Dark Walnut** by default; the film-time accent in cyan.
- **The map** (`route_map`): skin `lumen` (indigo land, cyan water, a violet line), titled "Lumen Pass".

## The tellings

| Telling | What |
|---|---|
| Deep night (default) | the giant high in the east, the stars and the Milky Way |
| Violet dusk | the giant low (12 degrees up) and 30 degrees across in the east-north-east, the sky's edge violet |

## The moments

| When | What |
|---|---|
| The way out | the wake; a tall grazer with glowing flanks stands 18 to 60 m from the road, once |
| The way back | the valley remembers: the plants the car woke still glow faintly, and flare again as it passes; an alien creature like a floating bell with long trailing tendrils, 12 to 30 m from the road, once |
| Later runs (the third leg on) | as the way back; a tall thin four-legged alien creature with a glowing cyan crest and spots along its back, 14 to 34 m from the road, once |
| Paused, intermission, credits, ended | the spores; a deep tone and chimes; the night chorus louder |
| Credits | the grazer (if it has not yet shown) |

## The places

Lowglow (Ambleside), Starfall Pass (Kirkstone Pass), Deepviolet (Hartsop), Glimmerdale (Patterdale), Tidelume
(Glenridding). The fells' names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Kirkstone room's engine bed | as that room | the car |
| `pass_wind` | `mountain_wind` (recording) | all the way |
| `night_chorus` | `night_crickets` (recording) | 40 % in the film, full in the show |
| `world_hum` | `deep_hum` (synth: no recording is this world's) | in the show only |
| `chimes` | `wind_chimes` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `night_crickets`: Freesound 570994 by TRP, https://freesound.org/people/TRP/sounds/570994/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

## Cards

Twelve, each made by an image model from a written description (`tools/flora`), each looked at before it was packed:
`lumen_fan`, `lumen_bulbs`, `lumen_spiral`, `lumen_moss_drift`, `lumen_reed_drift`, `lumen_cups`, `lumen_tendril`,
`tree_lumen_umbrella`, `tree_lumen_spire`, `tree_lumen_coral`, `lumen_pillar`, `lumen_grazer`.

Added for the way back and the later runs (made and checked the same way): `lumen_drifter`, `lumen_strider`.

## To judge in the headset

- The wake: does it read as a ribbon of light behind the car, and is 100 m the right length?
- The plants' brightness at 14 % against the dark, and at 40 % on the way back (is the way back too bright?).
- The giant: its size, its rings, and how often the fells hide it.
- The cabin's pale roof lining against so dark a night.
- The spores on a pause.
- The night chorus (earthly crickets on another world) and the wind.
