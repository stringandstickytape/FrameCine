# Starlight Archipelago

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/starlight_archipelago.env.json` (Drives), tested by `app/tests/test_room_starlight_archipelago.gd`.
The eighteenth of the journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Starlight Archipelago", made
as a road): a night drive along a chain of low islands. The road, the heights and the buildings' places are the
North Norfolk coast road's (route `norfolk`); the land, the sea's light and the names are this room's own (the
profile `archipelago`). The shared pieces are described in [`docs/environments/hillroad.md`](../hillroad.md),
"Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `norfolk`, `profile` `archipelago`. The cabins, the speed (30 mph
  by default) and the comfort settings are the Norfolk room's. No traffic, no weather, no walls.
- **The land:** dark blue-green (the profile's `land_mix`); eight new cards. Silver sea grass with starlight in it
  (it glows), night thrift, wind-bent pines; white lighthouses with lit lanterns 50 to 200 m off.
- **The sea** (the profile's `sea` specimens and a stage's `sea_light` 0.7): the sea has a light of its own; in it
  sea stacks, pine islets and fishing boats each with one lamp.
- **The lights** (the profile's `motes`, `when: show`): 100 pale points over the grass on a pause.
- **The cabin:** the trim **Midnight Blue & Dark Walnut** by default; the film-time accent in pale blue.
- **The map** (`route_map`): skin `chart`, titled "The Starlight Archipelago".

## The tellings

| Telling | What |
|---|---|
| Starlight (default) | no moon, the Milky Way, the sea's own light |
| Lamplighting | the last of a green-gold dusk, the first stars |

## The moments

| When | What |
|---|---|
| The way out | a whale's tail, its skin full of stars, rises from the sea 80 to 300 m off, once |
| The way back | a seal on a rock, 7 to 16 m from the road, once |
| Later runs (the third leg on) | a white swan whose feathers shine softly with points of starlight, 7 to 16 m from the road, once |
| Paused, intermission, credits, ended | water laps close by; a whale sings far off; points of light over the grass |
| Credits | the whale (if it has not yet shown) |

## The places

First Light (Brancaster), Pinehold (Holkham), Lanternquay (Wells-next-the-Sea), Whale Sound (Blakeney), Star Haven
(Cley next the Sea). The other names are left out; a name shows only where the route's data has that place.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Norfolk room's engine bed | as that room | the car |
| `surf` | `buoy_surf` (recording) | all the way, on the sea's side: surf, wind and a bell buoy |
| `lap` | `harbour_lap` (recording) | in the show only |
| `whale` | `whale_song` (recording) | in the show only, about every 41 s |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `buoy_surf` (new): Freesound 825476 by Filmscore, https://freesound.org/people/Filmscore/sounds/825476/
- `harbour_lap`: Freesound 838025 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/838025/
- `whale_song`: Freesound 171945 by RebekahDay, https://freesound.org/people/RebekahDay/sounds/171945/

No synth is used.

## Cards

Eight made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `lighthouse_white`, `sea_stack`, `island_pines`, `tree_pine_star`, `star_grass_drift`, `sea_thrift_night`,
`fishing_boat_lamp`, `star_whale`.

Added for the way back and the later runs (made and checked the same way): `star_seal`, `star_swan`.

## Not done

- It is a road on one coast, not causeways from island to island: the sea is on one side only.
- The lighthouses' beams do not turn.
- The stars are not mirrored in the sea.
- In the test renders the sea is a thin dark band beyond the marsh: the lighthouses show well (two seen at once
  at one place), but the stacks, the islets and the boats were not made out. The whale was brought nearer and
  made larger (80 to 300 m, 1.6 times); in the next render its tail showed over a roof, 299 m off. The boats
  were brought in to 40 to 220 m; seven more sea renders showed the lighthouses again and still no boat. The stacks and islets were then given a faint glow (0.35) and the boats a stronger one (1.6): seven more renders, still none seen. The cause, read from the code afterwards: a sea thing is placed only where the ground at its place is at or under the sea (level 0.9 here), and on this road the sea is mostly further off than the 40 to 520 m the things are placed in, so few or none are placed. The sea level was then raised from 0.9 to 2.6: in six more renders water lies near the road in two places, with a pine islet seen in one; stacks and boats were still not made out. The raised sea floods low marsh: judge the shore in the headset. Found on 2026-12-02: that reading of the code was wrong. The stacks, islets and boats were there all along (19 within 640 m of the car at km 1.8, counted), but they are dark pictures against a night sky and the renders were 95 degrees wide: black on black, a few degrees tall. A card that stands in a glowing sea is now lit by the sea from below (the card shader, `v_sea`), and renders aimed at them with a narrow view show the stacks and the pine islets beyond the houses. The boats' lamps are small at their distance: judge them in the headset.

## To judge in the headset

- The star grass: bright white against a black land. Too bright round a film? Too even?
- The sea: how often is it seen, and do the islets, stacks and boats read? (Stacks and islets seen in narrow renders since 2026-12-02; the boats not.)
- The whale: is it seen at 80 to 300 m?
- The bell buoy in the surf loop: does its ring get tiresome under a film?
- Lamplighting's green-gold sky.
