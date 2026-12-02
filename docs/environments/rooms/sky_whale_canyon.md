# Sky-Whale Canyon

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/sky_whale_canyon.env.json` (Trains), tested by `app/tests/test_room_sky_whale_canyon.gd`. The
twenty-third of the journeys that never were (`docs/fantasy-journeys-ideas.md`, "Sky-Whale Canyon"): a train
through a high green gorge country where a whale hangs in the air. The line, its stations' places, the heights and
the buildings' places are the Settle and Carlisle line's (route `settle`); the land, the light and the names are
this room's own (the profile `skywhale`). The shared pieces are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The line** (`hillroad`, id `motorway`): route `settle`, `profile` `skywhale`. The carriages, the speed, the
  services and the comfort settings are the Settle and Carlisle room's. The season and weather settings are taken
  away; the rain's beds too.
- **The land:** deep green (the profile's `land_mix`); eight new cards. Emerald moss with ferns, blue gentians;
  mossed pines, rhododendrons in violet flower; poles of plain cloth flags 7 to 11 m from the line; small
  lamp-lit shrines on rocks 9 to 30 m off. The lineside walls stay.
- **The tunnel:** Blea Moor tunnel (the line's second) is a curtain: the telling changes in its dark and stays
  changed, on the way back too.
- **The seeds** (the profile's `motes`, `when: show`): 80 pale points on a pause.
- **The cabin:** the trim **Gentian & Gold Oak** by default (new); the film-time accent in violet.
- **The map** (`route_map`): skin `parchment`, titled "Sky-Whale Canyon".

## The tellings

| Telling | Before the tunnel | Beyond it |
|---|---|---|
| Golden evening (default) | a low gold sun, mist in the valleys | violet-gold twilight, a moon, the first stars |
| Misty dawn | grey-green mist, no sun | a clear bright morning |

## The moments

| When | What |
|---|---|
| The way out, beyond the tunnel | a great pale whale with long fins, lit violet and gold, over the valley 130 to 260 m off, once |
| The way back | a white goat stands on a rock 8 to 18 m from the line, once; the far side's sky all the way |
| Later runs (the third leg on) | a whale calf, pale with long fins, over the valley 90 to 200 m off (beyond the tunnel, where the whale was), once |
| A station | wind chimes |
| Paused, intermission, credits, ended | a whale sings far off; seeds drift in the light |
| Credits | the whale (if it has not yet shown) |

## The stations

Mossgate (Settle), Flag Bridge (Horton-in-Ribblesdale), Whale Watch (Ribblehead), Cloudrest (Dent), High Shrine
(Garsdale).

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Settle and Carlisle room's train beds | as that room | the train |
| `wind` | `mountain_wind` (recording) | all the way, very low; none in a tunnel |
| `whale` | `whale_song` (recording) | in the show only, about every 37 s |
| `chimes` | `wind_chimes` (recording) | at a station, not over the film |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `whale_song`: Freesound 171945 by RebekahDay, https://freesound.org/people/RebekahDay/sounds/171945/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

No synth and no new recording: all three are from earlier journeys.

## Cards

Eight made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `gorge_whale`, `cliff_shrine`, `prayer_flags`, `tree_mossy_pine`, `tree_rhododendron`,
`moss_emerald_drift`, `gentian_drift`, `mountain_goat`. The flags are plain cloth: no writing. (The whale's card
was first made as `sky_whale`; the Cloud-Sea Express has a card of that name, so this one was renamed.)

Added for the way back and the later runs (made and checked the same way): `whale_calf`.

## Not done

- The whale hangs where the land is the furthest below the line (a land sighting's `low`, added for this room):
  it needs a drop of 5 m or more within 130 to 260 m. In the test render it stood over the valley beside a
  viaduct, 268 m off and well seen, but small in the window and below the horizon. Where the drop is small it
  will stand higher. It was seen in one place only.
- It is not a canyon: the Settle line runs on moors and hillsides, with walls beside the track.
- One whale, still; no pod, no slow swim.
- No waterfalls, no rope bridges.

## To judge in the headset

- The whale: its size and height from a seat (it is 75 m long, 130 to 260 m off, over the low side). It was seen
  in one render only.
- The change in Blea Moor tunnel: gold evening to violet twilight.
- The land: moss and gentians in even drifts; the mossed pines and rhododendrons are the best of it in the renders.
- The lineside walls in a fantasy land.
- The whale's song on a pause; the chimes at a station.
- The trim: gentian blue hide with pale oak.
