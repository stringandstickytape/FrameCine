# Coral Highway

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/coral_highway.env.json` (Drives), tested by `app/tests/test_room_coral_highway.gd`. The ninth of
the journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Sunken Forest / Coral Highway"): a drive along a
sea bed's shelf. The road, the heights and the buildings' places are the Exmoor coast road's (route `exmoor`,
18.4 km); the kelp, the coral, the water and the names are this room's own (the profile `coral`). The shared pieces
are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `exmoor`, `profile` `coral`. The cabins, the speed (25 mph by
  default) and the comfort settings are the Exmoor room's. No traffic, no weather.
- **The water for air** (the looks): teal above and below, thick teal haze close in (`fog` 0.34 in the shallows), no
  sun's disc, no stars.
- **The plants:** ten new cards. Kelp as tall as trees (gold, and a glowing green), coral spires in rose and orange;
  violet sea fans, brain corals, anemones, tube sponges, sea grass. Most have a light of their own.
- **The abyss** (the stage's `sea_light` 0.5): the real sea below the road, dark, with lines of cold light on it.
- **The plankton** (the profile's `motes`, `when: always`): 110 points of pale light that rise, in the film too.
- **A sighting's lift** (new: a land sighting's `lift`, metres above the ground): the manta ray hangs 7 m up, the
  jellyfish 3 m.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): aqua, low; eased.
- **The cabin:** the trim **Lagoon & Driftwood** by default (new); the film-time accent in aqua. The engine's bed is
  6 dB lower than the Exmoor room's.
- **The map** (`route_map`): skin `chart`, titled "The Coral Highway".

## The tellings

| Telling | What |
|---|---|
| Sunlit shallows (default) | green-gold light from straight above through teal water |
| The abyss | deep water: the corals' own light and the car's beams |

## The moments

| When | What |
|---|---|
| The way out | a manta ray glides 22 to 70 m from the road, once |
| The way back | a great jellyfish hangs 9 to 26 m from the road, once |
| Later runs (the third leg on) | a green sea turtle swimming 3.5 m up, 14 to 30 m from the road, once |
| Paused, intermission, credits, ended | the deep's sound; a whale's low song far off every 38 s or so; the cabin's light brighter |
| Credits | the manta ray (if it has not yet shown) |

## The places

Pearl Gate (Porlock), Kelpstead (Oare), Coralmouth (Lynmouth). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Exmoor room's engine bed, 6 dB lower | as that room | the car |
| `water` | `undersea` (recording) | all the way |
| `deep` | `deep_sea` (recording) | in the show only |
| `whale` | `whale_song` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `undersea`: Freesound 504641 by Fission9, https://freesound.org/people/Fission9/sounds/504641/
- `deep_sea`: Freesound 193822 by jhumbucker, https://freesound.org/people/jhumbucker/sounds/193822/
- `whale_song`: Freesound 171945 by RebekahDay, https://freesound.org/people/RebekahDay/sounds/171945/

No synth is used. The pages' titles say what the recordings are; whether the whale is a true whale or a made sound
is not known from the page: judge it by ear.

## Cards

Ten made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `kelp_tall`, `kelp_glow`, `coral_spire`, `coral_fan`, `coral_brain`, `anemone_drift`, `seagrass_drift`,
`tube_sponges`, `manta_ray`, `jellyfish`.

Added for the way back and the later runs (made and checked the same way): `sea_turtle`.

## Not done

- No caustics (the idea's "caustic sky"): the light is plain. No bubbles.
- The manta ray and the jellyfish do not move: each hangs where it is.
- The road is still a road, with its white lines, and the buildings are the real ones in drowned stone.

## To judge in the headset

- The haze: does it read as water? Is 0.34 too thick or too thin?
- The colour: violet fans and green brain corals close by the road, are they too loud?
- The corals' size from the seat (the brain corals reach the window line).
- The manta ray at 22 to 70 m and 7 m up: can it be seen, does its stillness spoil it?
- The abyss telling: is the film still the brightest thing?
- The trim's teal hide.
- The whale on a pause: its level, how often, and whether it sounds like a whale.
