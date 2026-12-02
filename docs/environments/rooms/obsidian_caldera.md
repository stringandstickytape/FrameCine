# Obsidian Caldera

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/obsidian_caldera.env.json` (Drives), tested by `app/tests/test_room_obsidian_caldera.gd`. The
sixteenth of the journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Obsidian Caldera Line", made as a
road): a night drive across a volcano's floor. The road, the heights and the buildings' places are the Kirkstone Pass
road's (route `kirkstone`); the land, the fire and the names are this room's own (the profile `caldera`). The shared
pieces are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `kirkstone`, `profile` `caldera`. The cabins, the speed (25 mph by
  default) and the comfort settings are the Kirkstone room's. No traffic, no weather, no walls.
- **The land:** charcoal (the profile's `land_mix`); eight new cards. Ember grass (it glows), fire lilies, pools of
  lava, shards of obsidian; charred trees with fire in their bark; vents of lava 30 to 130 m off and basalt columns
  12 to 40 m off. The lakes are lava (the profile's `water` colours).
- **The embers** (the profile's `motes`, `when: always`): 120 orange points rise near the road, in the film too.
- **The light in the cabin:** a low orange; more in the show; eased.
- **The cabin:** the trim **Basalt & Ember Wood** by default (new); the film-time accent in orange.
- **The map** (`route_map`): skin `ember`, titled "The Obsidian Caldera".

## The tellings

| Telling | What |
|---|---|
| Ember night (default) | no moon, few stars through the ash: the land is lit by its own fire |
| Ash dusk | a dull red sun through ash, the land's shape seen |

## The moments

| When | What |
|---|---|
| The way out | a great fire salamander lies on its rock 7 to 16 m from the road, once |
| The way back | a bird with feathers of glowing orange and gold fire, 8 to 18 m from the line, once |
| Later runs (the third leg on) | a black goat with horns that glow like embers, 6 to 10 m from the road, once (not made out in the renders) |
| Paused, intermission, credits, ended | fire crackles close by; the cabin's light brighter |
| Credits | the salamander (if it has not yet shown) |

## The places

Cinderfoot (Ambleside), Slagbeck (Troutbeck), Emberdale (Patterdale), Lavaside (Glenridding), Ashmere (Windermere).
The other names are left out; a name shows only where the route's data has that place.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Kirkstone room's engine bed | as that room | the car |
| `lava` | `lava_bubble` (recording) | all the way, low |
| `fire` | `fire_crackle` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `lava_bubble`: Freesound 618013 by Jim-Bretherick, https://freesound.org/people/Jim-Bretherick/sounds/618013/
- `fire_crackle`: Freesound 459392 by SamuelGremaud, https://freesound.org/people/SamuelGremaud/sounds/459392/

No synth is used. The fire's cut measured very quiet (-40 dBFS: sharp crackles, little between), so its bed has
more gain (0 dB) than the others: its level is a guess.

## Cards

Eight made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `lava_vent`, `basalt_columns`, `obsidian_shard`, `ember_grass_drift`, `tree_charred`, `lava_pool_drift`,
`fire_lily`, `salamander`.

Added for the way back and the later runs (made and checked the same way): `fire_bird`, `ember_goat`.

## Not done

- It is a road, not a railway: no lava-tube tunnels, no viaduct over a lava gorge, no glow on the cabin walls from
  a bridge.
- The lava does not flow or flicker: the cards and the lakes are still.
- No fumarole mist, no low rumble.

## To judge in the headset

- The ember grass: it covers the land evenly and glows. Is it too even, too bright round a film?
- The lava lakes: do they read as lava (the colour is the water's, not a light)?
- The sky: black in the test renders; the glow at its foot did not show.
- Ash dusk against Ember night: which is the better default?
- The fire's level on a pause (a guess); the lava's bubbling under the film.
- The trim: near-black hide with orange wood.
