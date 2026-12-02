# Neon Rain Express

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/neon_rain_express.env.json` (Trains), tested by `app/tests/test_room_neon_rain_express.gd`. The
twenty-second of the journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Neon Rain Express"): a night
train through a city without end, in steady rain. The line, its stations' places, the heights and the buildings'
places are the Durham to Berwick line's (route `berwick`); the city, the light and the names are this room's own
(the profile `neon`). The shared pieces are described in [`docs/environments/hillroad.md`](../hillroad.md),
"Journeys that never were".

## The parts

- **The line** (`hillroad`, id `motorway`): route `berwick`, `profile` `neon`, the weather fixed at rain. The
  carriages (saloon and sleeping car), the speed, the services and the comfort settings are the Durham to Berwick
  room's. The season and weather settings are taken away.
- **The rain:** the Durham to Berwick room's own: drops on the panes, streaks in the air, the roof and glass beds.
  The land is wet (the stage's `wet`).
- **The city:** near-black land (the profile's `land_mix`); nine new cards, each with a light of its own. Towers
  of lit windows in amber, magenta and cyan 50 to 320 m off, many; cyan street lamps 7 to 10 m from the line
  (one point in nine); poles of neon shapes; lantern-lit stalls; small trees strung with lights; wet weeds. The
  buildings are the route's own, in dark concrete.
- **The sea** (where the line runs by it): it takes the city's light (the stage's `sea_light` 0.35).
- **The lit drops** (the profile's `motes`, `when: show`): 110 cyan, magenta and amber points on a pause.
- **The cabin:** the trim **Black & Magenta** by default (new); the light in the cabin magenta in the film, cyan
  in the show, eased.
- **The map** (`route_map`): skin `lumen`, titled "The Neon Rain Express".

## The tellings

| Telling | What |
|---|---|
| Midnight rain (default) | full night under lit cloud |
| Blue hour | the last cold light, the signs just lit |

## The moments

| When | What |
|---|---|
| The way out | a great koi of cyan and magenta light swims in the air 20 to 60 m off, once |
| The way back | a white cat sitting under a small glowing translucent magenta umbrella, 10 to 34 m from the line, once |
| Later runs (the third leg on) | a hovering machine with four rotors and glowing cyan and magenta lights, 10 to 24 m from the line, once |
| Paused, intermission, credits, ended | a neon tube buzzes by the window; lit drops hang in the air; the cabin's light cyan |
| Credits | the koi (if it has not yet shown) |

## The stations

Lowtown (Durham), Canal Street (Chester-le-Street), Neon Central (Newcastle), Arcade (Manors), Sodium Yards
(Cramlington), Umbrella Market (Morpeth), Wire Garden (Pegswood), Signal Row (Widdrington), Rainlight Halt
(Acklington), Harbour Lights (Alnmouth), Last Lamp (Chathill), Skyline Terminus (Berwick-upon-Tweed). Stopping:
Canal Street, Neon Central, Sodium Yards, Umbrella Market, Harbour Lights. Fast: Neon Central and Harbour Lights.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Durham to Berwick room's train and rain beds | as that room | the train; rain on the roof and the glass |
| `city` | `city_night` (recording) | all the way, low; none in a tunnel |
| `buzz` | `neon_buzz` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `city_night` (new): Freesound 723696 by HECKFRICKER, https://freesound.org/people/HECKFRICKER/sounds/723696/
- `neon_buzz` (new): Freesound 453496 by kyles, https://freesound.org/people/kyles/sounds/453496/

No new synth. The train's and the rain's sounds are the base room's.

## Cards

Nine made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `tower_cyan`, `tower_magenta`, `tower_amber`, `neon_sign_post`, `street_lamp_cyan`, `tree_neon_wire`,
`fern_wet_drift`, `umbrella_stall`, `holo_koi`. The signs are plain shapes (a ring, a square, a chevron, a
triangle): no writing, no brand.

Added for the way back and the later runs (made and checked the same way): `neon_cat`, `neon_drone`.

## Not done

- The city is cards on open land: no streets, no elevated line between towers, no traffic below.
- The sky has no magenta glow at its foot: the rain's overcast takes the afterglow away (seen in the test).
- The neon does not flicker; nothing is mirrored in the wet land.
- No change beyond a tunnel.
- The same koi serves both tellings.

## To judge in the headset

- Is the city thick enough? In the test renders the towers stand apart with dark between them.
- The rain on the panes against the neon: the best part in the renders. Is it too much round a film?
- The towers as flat cards 50 to 320 m off at 90 mph.
- The koi at 20 to 60 m, 9 m up.
- The neon buzz on a pause: restful or irritating? The city hum's level.
- The trim: black hide with magenta inserts; the saloon's tables went purple.
