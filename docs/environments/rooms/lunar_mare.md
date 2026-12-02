# Lunar Mare

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/lunar_mare.env.json` (Drives), tested by `app/tests/test_room_lunar_mare.gd`. The fifteenth of the
journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Lunar Mare Maglev", made as a road): a drive across
the Moon. The road, the heights and the buildings' places are the North York Moors road's (route `moors`, 27.2 km);
the dust, the rock, the sky and the names are this room's own (the profile `lunar`). The shared pieces are described
in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `moors`, `profile` `lunar`. The cabins, the speed (30 mph by
  default) and the comfort settings are the Moors room's. No traffic, no weather, no walls, no plant anywhere.
- **The land:** grey (the profile's `land_mix`, in full); seven new cards. Scatters of small rocks, boulders;
  pinnacles of rock where the route has woods (they are the profile's "trees", and solid: they do not sway).
- **The works** (the profile's `specimens`): beacon masts with a red lamp 5 to 7 m from the road's middle (one point
  in twelve); habitat domes with lit windows and solar arrays 14 to 50 m off. The buildings are the route's own, in
  white panels.
- **The sky** (the room's `sky` has `earth`): black by day and by night, the stars out, the Earth in it.
- **The light in the cabin:** cold and low; eased.
- **The cabin:** the trim **Moon Grey & Graphite** by default (new); the film-time accent in pale blue. The engine's
  bed is 8 dB lower than the Moors room's.
- **The map** (`route_map`): skin `night`, titled "The Lunar Mare".

## The tellings

| Telling | What |
|---|---|
| Lunar day (default) | a hard white sun in a black sky, the land bright grey |
| Earthlight | the sun below the rim: the land dim and blue, the Milky Way at its fullest |

## The moments

| When | What |
|---|---|
| The way out | a rover stands 8 to 18 m from the road, once |
| The way back | a small landing craft on four legs wrapped in gold foil, 14 to 36 m from the road, once |
| Later runs (the third leg on) | a silver telescope dish on a tripod with a small lit panel, 14 to 36 m from the road, once |
| Paused, intermission, credits, ended | the cabin's light a little brighter; nothing else: the Moon is silent |
| Credits | the rover (if it has not yet shown) |

## The places

Stillwater Base (Pickering), Rille Crossing (Lockton), Earthrise Station (Sleights). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Moors room's engine bed, 8 dB lower | as that room | the car |
| `air` | `habitat_air` (recording) | all the way, very low: the cabin's air plant |

The recording (`tools/journey_samples/make.py`; its page says Creative Commons 0; chosen by measurement, not by ear):

- `habitat_air`: Freesound 851794 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/851794/

It is a refrigerator's hum in a silent kitchen, used as a life-support hum. No synth is used. There is no sound
outside the car, by design.

## Cards

Seven made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed (the small rocks and the pinnacle were made twice: the first had flowers, and a tree): `moon_boulder`,
`moon_rocks_drift`, `moon_spire`, `beacon_mast`, `habitat_dome`, `solar_array`, `lunar_rover`. None has writing or
a flag.

Added for the way back and the later runs (made and checked the same way): `lunar_lander`, `lunar_telescope`.

## Not done

- It is a road, not a maglev line, and the car is a car: no low gravity, no dust thrown up.
- No craters: the land is the moor's own shape.
- The shadows are the engine's usual ones, not the Moon's hard black.
- The test renders did not catch the Earth in a window: where it stands from the seat is not known.

## To judge in the headset

- Find the Earth: is it in view from the seat, and how big?
- The black sky by day with a bright land: does it read as the Moon, or as night with floodlights?
- The pinnacles standing in "woods": too many together?
- The grey land: is any green left in the fields?
- The hum: is it there at all, and is it pleasant?
- Earthlight: the land's level round a film.
