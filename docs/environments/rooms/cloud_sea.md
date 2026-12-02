# Cloud-Sea Sky Railway

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/cloud_sea.env.json` (Trains), tested by `app/tests/test_room_cloud_sea.gd`. The second of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a railway out of a grey drizzle, through a long tunnel,
and out above a sea of cloud. The track, the tunnels, the viaducts and the stations are the Settle and Carlisle
line's (route `settle`); the land, the cloud and the names are this room's own (the profile `cloudsea`). The shared
pieces are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The line** (`hillroad`, id `motorway`): route `settle`, `profile` `cloudsea`. The carriages, the stops, the
  services and the pace are the Settle room's.
- **The stages** (the profile's `stages`): south of the middle of Blea Moor tunnel (the line's second, 2.4 km, about
  90 s of dark) the journey is under the cloud: a lid of grey 120 m over the line, a drizzle (rain 0.3), wet land, no
  sun's disc. North of it the journey is above the cloud. The change is made at the tunnel's middle, in the dark,
  whichever way the train goes.
- **The sea of cloud** (the profile's `cloud_sea`; `app/shaders/env_hillroad_deck.gdshader`): one plane of slow
  billows at 320 m (never less than 26 m under the line), lit by the sun; the land goes softly into it. North of the
  tunnel the line runs at about 346 m: the valley of the Dee lies under the cloud, the fells stand out of it.
- **The spectre:** away from the sun, on the cloud, the train's shadow and a glory round it (rings at 3 to 4.5
  degrees and, fainter, at 6.5 to 8), only while the sun is on the train. At 60 % in the film, full in the show.
  At dawn the sun is 10 degrees up in the east-north-east, the right of a train going north, so the spectre is out
  of the left window, where the saloon's seat is.
- **The land above:** silver grass, gold alpine flowers, white heather, edelweiss, silver thistles and cotton grass;
  wind-bent pines, silver birches, rowans in white blossom; cairns, and stone posts hung with wind chimes by the
  line; ivory houses. No lineside walls above 300 m, so the view down to the cloud is open.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): the sun out of the
  tunnel. Measured: 0.09 under the cloud, 1.00 within 40 s of the tunnel's mouth, changing at most 0.39 a second.
  The fells to the east hide the low sun for stretches: between Blea Moor and Rise Hill tunnels the sun is on the
  train 52 % of the time.
- **The cabin:** the trim **Ivory & Pale Oak** by default; the film-time accent in pale gold.
- **The map** (`route_map`): skin `frost`, titled "The Sky Railway".

## The tellings

| Telling | What |
|---|---|
| Dawn (default) | the sun low in the east-north-east, a clear sky over the cloud; grey and wet under it |
| Moonrise | night: a full moon five times its size where the dawn's sun stood (out of the right windows), the cloud silver, the stars and the Milky Way; under the cloud, dark and wet |

## The moments

| When | What |
|---|---|
| The way out (north) | drizzle from Lowmere to the tunnel; out of it above the cloud, the sun in the cabin, the spectre on the left |
| The way back | a whale's tail stands out of the cloud, 320 to 1000 m off, once; then the tunnel, and the grey again |
| Later runs (the third leg on) | a golden eagle perched on a cairn of stones, 9 to 22 m from the line, once |
| From the third leg | above the cloud both ways, no drizzle: south of the tunnel the cloud goes down under the line with it |
| Paused, intermission, credits, ended | the spectre at full strength; the cloud's wind is heard |
| Credits | the whale (if it has not yet shown), whichever leg it is |
| At a station, outside the film | wind chimes |

Direction **To Lowmere** starts above the cloud at Sunhaven and goes down into the grey first.

## The stations

Lowmere (Settle), Greywater (Horton-in-Ribblesdale), Rainhead (Ribblehead), Skyreach (Dent), Sunhaven (Garsdale).

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Settle room's train beds | recordings | running, joints, tunnel, bridge, idle, horn, doors |
| the Settle room's rain beds | recordings | on the roof and the glass, by `weather.rain`: heard under the cloud only |
| `cloud_wind` | `mountain_wind` (recording) | above the cloud only (`journey.stage`) |
| `chimes` | `wind_chimes` (recording) | while the train stands at a station; never over the film |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/

No synth is used by this room's own beds.

## Cards

Twelve, each made by an image model from a written description (`tools/flora`), each looked at before it was packed:
`grass_silver_drift`, `meadow_gold_drift`, `edelweiss_drift`, `heather_white`, `thistle_silver`, `cotton_gold`,
`tree_pine_wind`, `tree_birch_silver`, `tree_rowan_white`, `cairn`, `chime_post`, `sky_whale`.

Added for the way back and the later runs (made and checked the same way): `cloud_eagle`.

## Measured

1.63 million triangles and 1053 draws with every plant of the route planted at once (the test's worst case), 3800
particles (the rain), within the hill road's allowance. The cloud is two triangles and one draw.

## Not done

- The passing trains keep the railway's own livery (not ivory and gold).
- The cloud is a flat plane: from 26 m over it its billows read as long soft streaks, not as heaped cloud.

## To judge in the headset

- The sea of cloud itself: does it read as cloud, or as a pale lake? (The weakest part in the pictures.)
- The tunnel's exit: the sun into the cabin, and its speed.
- The spectre: its size, and whether the rings are seen at all at 60 % in the film.
- The whale's tail: its size and distance.
- Moonrise above the cloud.
- The wind chimes at a halt: a recording chosen by measurement.
