# Glass Fjord Aurora Line

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/glass_fjord.env.json` (Trains), tested by `app/tests/test_room_glass_fjord.gd`. The sixth of the
journeys that never were (`docs/fantasy-journeys-ideas.md`, "The Glass Fjord & Aurora Line"): an arctic train along a
still sea, snow to the water's edge, an aurora that grows. The track, the five tunnels, the bridges and the stations
are the Cambrian Coast line's (route `cambrian`); the snow, the ice, the sky and the names are this room's own (the
profile `fjord`). The shared pieces are described in [`docs/environments/hillroad.md`](../hillroad.md), "Journeys
that never were".

## The parts

- **The line** (`hillroad`, id `motorway`): route `cambrian`, `profile` `fjord`. The carriages, the stops, the
  services and the pace are the Cambrian Coast room's. Always clear; snow lies (`snow` 1).
- **The trees and plants:** eight new cards and the winter road's snow cards. Pines and spruces cased in frost and
  icicles, birches in clear ice; clusters of ice crystals; boulders of black glass veined with ice.
- **By the line and in the sea** (the profile's `specimens`): spires of blue ice 16 to 60 m from the line; icebergs
  standing in the sea 90 to 420 m out. The spires, the crystals and the icebergs have a faint light of their own.
- **The ringed moon** (the sky's `moon_ringed`): eleven degrees across, 21 degrees up in the west-south-west, over
  the sea (Blue twilight).
- **The aurora** (the profile's `stages`; the sky's `aurora`): green low, violet high, over the north-west. The
  fourth and the fifth tunnels are the curtains. Before them: a thread (0.22; Polar night 0.35). Beyond the fourth:
  a bloom (0.7; 0.8). Beyond the fifth: full (1.0). Each change is made in a tunnel's dark. Once grown it stays: all
  the way back, and every later leg.
- **The sea's own light** (`sea_light`): none, then 0.4, then 0.7: lines of cold light on the still water.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): cold blue; warm at
  stations; green in the show; eased (the test measures it). No flicker.
- **The cabin:** the trim **Glacier & Grey Ash** by default (new); the film-time accent in aurora green.
- **The map** (`route_map`): skin `frost`, titled "The Glass Fjord".

## The tellings

| Telling | What |
|---|---|
| Blue twilight (default) | deep blue, a pale band low in the sky, the ringed moon over the sea, stars |
| Polar night | no moon: the stars, the Milky Way and the aurora are the light |

The direction **To Frosthaven** starts beyond the tunnels: the full aurora from the first minute.

## The moments

| When | What |
|---|---|
| The way out | the aurora grows tunnel by tunnel; a white stag with antlers of ice stands 14 to 40 m from the line, once |
| The way back | the full aurora all the way; a white arctic fox sitting on snow, 8 to 18 m from the line, once |
| Later runs (the third leg on) | as the way back; a snowy owl perched on a block of clear ice, 8 to 18 m from the line, once |
| Paused, intermission, credits, ended | ice crystals in the air round the train (110 points); the fjord's ice cracking far off; chimes; the cabin's light turns green |
| Credits | the stag (if it has not yet shown) |
| At a stand | still water lapping |

## The stations

Frosthaven (Machynlleth), Glass Junction (Dovey Junction), Rime Halt (Penhelyg), Icemouth (Aberdyfi), Palewater
(Tywyn), Shardness (Tonfanau), Whitecliff (Llwyngwril), Fairfrost (Fairbourne), Mirror Sands (Morfa Mawddach), Aurora
Bridge (Barmouth), Stillwater (Llanaber), Cold Ford (Talybont), Silverglen (Dyffryn Ardudwy), Hoarfrost (Llanbedr),
Bluefloe (Pensarn), Seal Rock (Llandanwg), Glasskeep (Harlech), Snowlight Halt (Tygwyn), Tidefrost (Talsarnau),
Crystal Halt (Llandecwyn), Two Waters (Penrhyndeudraeth), Wayside (Minffordd), Port Boreal (Porthmadog), Castle Rime
(Criccieth), Icicle Point (Penychain), Paleshore (Abererch), Northlight (Pwllheli).

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Cambrian Coast room's train beds | as that room | the train |
| `fjord_wind` | `mountain_wind` (recording) | all the way; none in a tunnel |
| `lap` | `harbour_lap` (recording) | at a stand only |
| `ice` | `lake_ice` (recording) | in the show only |
| `chimes` | `wind_chimes` (recording) | in the show only |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `lake_ice`: Freesound 737896 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/737896/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `harbour_lap`: Freesound 838025 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/838025/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

No synth is used (the synth `ice_creak` was not needed).

## Cards

Eight made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed: `tree_pine_crystal`, `tree_spruce_crystal`, `tree_birch_ice`, `ice_spire`, `ice_shards`, `obsidian_rock`,
`iceberg`, `frost_stag`. The winter road's: `snow_tussock`, `rushes_snow`, `heather_snow`, `boulder_snow`,
`tree_bare_snow`.

Added for the way back and the later runs (made and checked the same way): `fjord_fox`, `fjord_owl`.

## The budget

The line is 93 km. Counted whole (every strip's land and plants, seen or not), the Cambrian Coast room is over the
headset's count of draws (3008 against 1800), and so is this room (2891). The test asks for no more than the real
room. `app/tests/journey_render.gd` prints the draws in view from the seat for each picture.

## Not done

- The aurora is not bound to the film's quiet scenes (`film.quiet`): it follows the journey's stages.
- The cliffs are the real land under snow: no obsidian cliff faces, only boulders.
- No falling snow.

## To judge in the headset

- The aurora's three strengths, and its colour on the snow and in the cabin.
- The ringed moon: its size and its place over the sea.
- The icebergs: how many can be seen from the seat, and their faint light.
- The ice crystals on a pause.
- The trim's blue hide.
- The ice cracking on a pause: eerie or pleasant; its level.
