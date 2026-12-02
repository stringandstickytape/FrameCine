# Paper-Lantern Mountain Pass

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/lantern_pass.env.json` (Drives), tested by `app/tests/test_room_lantern_pass.gd`. The eighth of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a mountain road at night, marked on every bend by
lanterns. The road, the heights and the buildings' places are the Snake Pass's (route `snake`, 21.6 km); the plants,
the lanterns, the light and the names are this room's own (the profile `lanternpass`). The shared pieces are
described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The road** (`hillroad`, id `motorway`): route `snake`, `profile` `lanternpass`. The cabins, the speed (25 mph by
  default) and the comfort settings are the Snake Pass room's. No traffic, never day.
- **The lanterns** (the profile's `specimens`): stone lanterns 3.9 to 4.3 m from the road's middle (one point in
  three, each side: about one every 15 m); poles of three crimson paper lanterns (one in nine) and of two gold ones
  (one in thirteen) 4.4 to 7 m out; a wayside shrine with a lit lantern now and then. All shine with their own
  light. The road's own chevron signs stay.
- **The trees and plants:** seven new cards; the Sakura line's bamboo, cloud pine, maple, dwarf bamboo grass and
  mossy boulders. Dark cedars, wet ferns.
- **The sky lanterns** (the profile's `motes`, `when: show`): 120 warm lights rise round the road when the film is
  not the thing to look at.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): warm, low; more in the
  show; eased.
- **The cabin:** the trim **Red Lacquer & Black** by default (new); the film-time accent in gold.
- **The map** (`route_map`): skin `ember`, titled "Lantern Pass".

## The tellings

| Telling | What |
|---|---|
| Mountain mist (default) | a dry night, a moon through thin cloud in the south-south-east, stars, mist in the valleys |
| Soft rain | a dark wet night: it rains whatever the Weather setting is (the look's `weather` is `rain`: Clear gives this rain, Fog gives rain in fog, Thunderstorm a storm; the Snake Pass room's rain on the roof, the glass and the road), no moon, no stars |

## The moments

| When | What |
|---|---|
| The way out | the lanterns; a white fox sits 6 to 16 m from the road, once |
| The way back | a white crane standing in the rain beside a small glowing paper lantern, 8 to 18 m from the road, once |
| Later runs (the third leg on) | a small dark mountain deer standing beside a small glowing stone lantern, 8 to 18 m from the road, once |
| Paused, intermission, credits, ended | the sky lanterns rise; wind in bamboo; a bell far off every 17 s or so |
| Credits | the fox (if it has not yet shown) |

## The places

Lanterngate (Glossop), Fox Pass (Snake Pass). The other names are left out.

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Snake Pass room's engine, rain and wiper beds | as that room | the car; the rain in Soft rain |
| `pass_wind` | `mountain_wind` (recording) | all the way, low |
| `bamboo` | `bamboo_wind` (recording) | in the show only |
| `far_bell` | `halt_bell` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `bamboo_wind`: Freesound 667575 by Yoyodaman234, https://freesound.org/people/Yoyodaman234/sounds/667575/
- `halt_bell`: Freesound 390202 by ganapataye, https://freesound.org/people/ganapataye/sounds/390202/

No new synth is used (the rain beds are the Snake Pass room's).

## Cards

Seven made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed (the gold pole was made twice: the first kept a haze behind it): `tree_cedar_dark`, `tree_cedar_tall`,
`lantern_pole_red`, `lantern_pole_gold`, `wayside_shrine`, `fern_rain_drift`, `white_fox`. From the earlier
journeys: `lantern_stone`, `moss_rock`, `sasa_drift`, `tree_bamboo_grove`, `tree_pine_cloud`, `tree_maple_fresh`.

Added for the way back and the later runs (made and checked the same way): `pass_crane`, `pass_deer`.

## Not done

- The lanterns do not take the chevrons' places: they stand all along the road, and the chevron signs stay.
- No floating lanterns over the road, and no lanterns let go by the trigger ("Something to touch").

## To judge in the headset

- The lanterns from the seat: are there enough, are they too close, do the stone ones show above the door line?
- Soft rain: the drops on the glass at night (in the test renders they read as dark speckles); the lanterns through
  the rain.
- Mountain mist: is the land too bright in the headlights against the lanterns?
- The sky lanterns on a pause.
- The trim's red hide.
- The far bell: its level and how often.
