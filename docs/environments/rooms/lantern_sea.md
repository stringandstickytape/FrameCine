# Lantern Sea Express

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/lantern_sea.env.json` (Trains), tested by `app/tests/test_room_lantern_sea.gd`. The third of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a night train along a sea wall, the sea a dark mirror,
lanterns on posts in the water that light in a wave ahead of the train. The track, the five tunnels and the stations
are the sea wall line's (route `dawlish`); the night, the lanterns, the sea's light and the names are this room's own
(the profile `lanternsea`). The shared pieces are described in [`docs/environments/hillroad.md`](../hillroad.md),
"Journeys that never were".

## The parts

- **The line** (`hillroad`, id `motorway`): route `dawlish`, `profile` `lanternsea`. The carriages, the stops, the
  services and the pace are the sea wall room's. The line's own shore plants stay; it is always night and clear.
- **The lanterns** (the profile's `specimens`, standing `"sea"`): posts with a paper lantern in the sea 9 to 24 m
  from the line (one in four points), rafts of floating lanterns to 70 m, lantern boats to 110 m; stone lanterns by
  the line; pines hung with lanterns.
- **The wave** (the profile's `wave`, `lights: true`): as the train pulls out, a front of light runs ahead of it (2.6
  times its speed, to 900 m ahead): each lantern lights as the front passes it. Unlit, a lantern shows 3 % of its
  glow. On the way back the lanterns go out 220 m behind the train. From the third leg all are lit.
- **The sea's own light** (the profile's `stages`, `sea_light`; `app/shaders/env_hillroad_water.gdshader`): the five
  headland tunnels are blinks. East of them the sea is dark. After the first: lines of cold light on the swell near
  the shore (0.42). After the third: more (0.7). After the fifth: the whole sea glows softly and small warm lights
  ride on it out to 3 km (1.0). Each change is made in a tunnel's dark and eased over 3 s. Once alight the sea stays
  alight: all the way back along the sea wall, and on every later leg.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): warm, from the wave and
  at stations; eased (the test measures it: never faster than 0.75 of its range a second). No flicker.
- **The cabin:** the trim **Midnight & Dark Walnut** by default; the film-time accent in amber.
- **The map** (`route_map`): skin `night`, titled "The Lantern Sea".

## The tellings

| Telling | What |
|---|---|
| Festival night (default) | a full moon six times its size low over the sea in the east (out of the left window, a little behind), stars |
| New moon | no moon: the lanterns, the stars and the Milky Way are all the light there is |

## The moments

| When | What |
|---|---|
| The way out (west) | the wave of lanterns ahead; a lantern-hung ship off shore, once; each of tunnels 1, 3 and 5 opens on a richer sea |
| The way back | the whole sea alight along the sea wall; the lanterns go out behind the train; a grey heron standing on a stone with a small glowing paper lantern at its feet, 8 to 20 m from the line, once |
| Later runs (the third leg on) | a seal resting on a rock beside a small glowing paper lantern, 8 to 20 m from the line, once |
| From the third leg | every lantern lit and the whole sea alight, both ways |
| Paused, intermission, credits, ended | sky lanterns rise over the sea (140 points of warm light); wind chimes |
| Credits | the ship (if it has not yet shown) |
| At a station, outside the film | one stroke of a bell every 11 s or so; water lapping while the train stands |

## The stations

Emberquay (Exeter St Davids), Candlewick Halt (Exeter St Thomas), Marshlight Halt (Marsh Barton), Starwater
(Starcross), Glimmer Sands (Dawlish Warren), Lanternmouth (Dawlish), Tidelight (Teignmouth), Moonhaven (Newton Abbot).

## Sounds

| Bed | Sound | What |
|---|---|---|
| the sea wall room's train beds | recordings | running, joints, tunnel, bridge, idle, horn, doors, crossing bell |
| `sea` | `sea_wall_waves` (recording) | the sea on the left, all the way but in tunnels; 14 dB lower in the film |
| `lap` | `harbour_lap` (recording) | while the train stands; never over the film |
| `halt_bell` | `halt_bell` (recording) | at a station; never over the film |
| `chimes` | `wind_chimes` (recording) | in the show (pause, credits); never over the film |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `sea_wall_waves`: Freesound 640542 by richwise, https://freesound.org/people/richwise/sounds/640542/
- `harbour_lap`: Freesound 838025 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/838025/
- `halt_bell`: Freesound 390202 by ganapataye, https://freesound.org/people/ganapataye/sounds/390202/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

No synth is used by this room's own beds.

## Cards

Six, each made by an image model from a written description (`tools/flora`), each looked at before it was packed:
`lantern_post`, `lantern_boat`, `lantern_raft`, `lantern_stone`, `tree_pine_lantern`, `lantern_ship`.

Added for the way back and the later runs (made and checked the same way): `lantern_heron`, `lantern_seal`.

## Not done

- The moon's road of light on the water does not show: the water's haze with distance takes it (the same in every
  room with a sea at night). The sea's own light is added after the haze, so it shows.
- The passing trains keep the railway's own livery.

## To judge in the headset

- The wave: does it read as lanterns lighting ahead of the train, and is 900 m the right lead?
- The lanterns' size and spacing in the water, and their brightness against the dark sea.
- The sea's own light after tunnels 1, 3 and 5: the cold lines, and the small warm lights far out (do they shimmer?).
- The ship: its size and distance.
- The sky lanterns on a pause.
- New moon: is it too dark?
- The three recordings and the bell's level.
