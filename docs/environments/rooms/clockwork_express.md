# Midnight Clockwork Express

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/clockwork_express.env.json` (Trains), tested by `app/tests/test_room_clockwork_express.gd`. The
tenth of the journeys that never were (`docs/fantasy-journeys-ideas.md`): a night train through a valley of brass and
gaslight. The track, the heights, the tunnels and the stations' places are the Hope Valley line's (route `hope`,
70.3 km); the plants, the lamps, the sky and the names are this room's own (the profile `clockwork`). The shared
pieces are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The railway** (`hillroad`, id `motorway`): route `hope`, `profile` `clockwork`. The carriages (the saloon and the
  sleeping car), the services, the pace and the comfort settings are the Hope Valley room's. Jointed track.
- **The land:** nine new cards. Copper-leaved trees and firs with sparks in them; bronze grass and brass-headed
  thistles; the Sakura line's mossy boulders.
- **The things by the line** (the profile's `specimens`): gas lamps 7 to 10 m out (one point in eight); great cogs
  half sunk in the moss; astrolabes; clock towers with lit faces 40 to 140 m off. The lamps, the astrolabes and the
  towers shine with their own light.
- **The tunnels as curtains** (the profile's `stages`): Totley tunnel (the fourth) and Cowburn tunnel (the fifth).
  The sky changes in the tunnel's dark and stays changed: the way back keeps the last sky.
- **The sparks** (the profile's `motes`, `when: show`): 90 warm points rise round the train when the film is not the
  thing to look at.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): warm gaslight, low; more
  at a station and in the show; eased.
- **The cabin:** the trim **Bottle Green & Brass** by default (new); the film-time accent in amber.
- **The map** (`route_map`): skin `ember`, titled "The Clockwork Express".

## The tellings

| Telling | Before Totley tunnel | Between the tunnels | Beyond Cowburn tunnel |
|---|---|---|---|
| Gaslight evening (default) | a brass-coloured dusk, no moon | moonrise: a full amber moon nine times its size, low in the west-south-west | midnight: the moon high (six times), the stars thick |
| The small hours | night, a moon four times its size | deeper night, the Milky Way | first light: a thin brass line, the moon going down |

## The moments

| When | What |
|---|---|
| The way out | the two curtains; a great stag of brass clockwork, lit from within, 9 to 18 m from the line, once |
| The way back | the last sky all the way (midnight, or first light); a mechanical owl made of brass with glowing amber eyes, 8 to 16 m from the line, once |
| Later runs (the third leg on) | a mechanical fox made of copper and brass with glowing amber eyes, 8 to 16 m from the line, once |
| A station | the cabin's light warmer; a clock's bell chimes far off |
| Paused, intermission, credits, ended | the sparks rise; the carriage clock ticks |
| Credits | the stag (if it has not yet shown) |

## The stations

Brasswick (Sheffield), Cogsworth Road, Pendulum Halt, Lamplighters, Mainspring, Escapement, Orrery Vale, Chimeley,
Copper Grove, Flywheel Moor, Ratchet Lane, Great Viaduct (Stockport), Bell Chapel, Tinkers Halt, Foundry Sidings,
Meridian Central, Midnight Terminus.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Hope Valley room's train beds | as that room | the train |
| `crickets` | `night_crickets` (recording) | all the way, low; none in a tunnel |
| `clock` | `clock_tick` (recording) | in the show only |
| `chime` | `tower_chime` (recording) | at a station only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `clock_tick`: Freesound 797574 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/797574/
- `tower_chime`: Freesound 108249 by Nick-Nac, https://freesound.org/people/Nick-Nac/sounds/108249/
- `night_crickets`: Freesound 570994 by TRP, https://freesound.org/people/TRP/sounds/570994/

No synth is used. The tick's loop is 30 s cut by the clock, not by the beat: listen for a stumble where it joins.

## Cards

Nine made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `tree_fir_night`, `tree_copperleaf`, `lamp_gas`, `astrolabe`, `clock_tower`, `gear_half`,
`grass_bronze_drift`, `thistle_brass`, `brass_stag`. From the Sakura line: `moss_rock`. The astrolabe's ring has
small numerals and signs on it (a real astrolabe's); the clock face has plain marks.

Added for the way back and the later runs (made and checked the same way): `brass_owl`, `brass_fox`.

## The budget

The line is 70 km: the whole-line count of draws is over the limit in the Hope Valley room too. The test asks for no
more than that room's own count plus a tenth. In view, the renders measured 91 to 221 draws.

## Not done

- No moving parts: the cogs do not turn, the clock hands do not move, the stag stands still.
- No steam, no smoke.
- The passing trains keep the Hope Valley room's livery.

## To judge in the headset

- The moon at nine times its size beyond Totley tunnel: grand, or too much?
- The gas lamps from the seat: enough of them, their brightness.
- The stag: it is twice a stag's size and bright so that it reads at night. Too big?
- The mossy boulders: they read large and green in the bronze grass.
- The trim: the saloon's walls read blue-grey in the test renders at night; look at them against the green hide.
- The tick on a pause (and its loop's join); the chime at a station: its level and length (16 s).
