# Fantasy journeys: morning report

Written 2026-12-02 at the end of the overnight run. All **24** journeys of [`fantasy-journeys-ideas.md`](fantasy-journeys-ideas.md) are built as rooms and committed on `main`, locally. Nothing was pushed to GitHub and the headset was not touched.

## After the report (2026-12-02, with the owner)

- **A fog over every ride, the old ones too (seen on the headset): mended** (f517e82). The Cloud-Sea told the land's
  shaders of its sea of cloud through a global that nothing put back, so every ride chosen after it in one run was
  painted the cloud's colour. Each ride now puts the journey's globals back. Shown in renders: an old ride after the
  Cloud-Sea, flat fog before the change and its own land after.
- **Railways open quickly** (8e2d326): Durham to Berwick 4.9 s to 0.25 s on the desktop, Hope Valley 2.2 s to 0.17 s.
  Judge in the headset: for the first moments of a railway ride the far land, the far line and far lakes are still
  being made (nearest first); look for a gap in the middle distance or track that comes late.
- **Starlight Archipelago's stacks and islets show** (1d9981d): they were there, dark against the night; they are now
  lit by the glowing sea.
- Still as the report says: nothing judged by ear; The Giant's Meadow is cards, not meshes; the Bioluminescent
  drive's low hum is a synth (no real sound is that world's); several return and later-run sightings are small.

## The run

- **Time:** about 8 hours of the 8 hours.
- **Image calls:** 274 (the limit was 500).
- **Commits:** 37, one a journey after the first (which also carries the shared pieces), then the whale fix, the reports and the second pass, `eb26fe9` to `89cadfd`.
- **Worked alone:** no agents.
- **Order:** Amber Autumn, Cloud-Sea, Lantern Sea, Bioluminescent, Sakura, then the catalogue, The Giant's Meadow last.

## What every journey has

Its own room file; a profile (land, sky, water, ambient life); card art made through `tools/flora` with the image API, each card looked at on a contact sheet before it was packed, each credited in `app/environments/CREDITS.md`; a sighting on the way out, another on the way back and a third kept for the later runs (the third leg on; `test_journey_moments` checks all twenty-four), and on some a change beyond a tunnel; a pause and credits show; two tellings (Amber Autumn has three); invented names and a map skin; a cabin trim and accent light; sounds; a test that also checks the draw budget against the base room and that the cabin's light is eased; renders of each moment; a page in `docs/environments/rooms`.

Renders: `build/out/journey-renders/<room>/` (not in git).

## Read this first: what is weak

- **Nothing was judged by ear.** Every recording was chosen by measurement (level spread, steadiness) and its page's licence line. Levels are guesses. Each one must be listened to.
- **Nothing was judged in VR.** The renders are 960 pixels wide from one seat.
- **Most journeys after the fifth are a base road or line with a new skin:** the same land shape, houses and road, new cards, colours, sky, names and sounds. They are finished by the list, but several are thin against their idea. The thinnest: Rim Road (no ring), Red Canyon and Aqueduct (a Welsh pass's shape), Lunar Mare (a road, not a maglev), Martian Canyon (pinnacle forests).
- **Sky-Whale Canyon's whale was seen in one render only**, after a late change (a sighting may now ask for the low side of the line). It is small in the window there.
- **Starlight Archipelago's sea is a thin dark band in the renders:** the lighthouses show; the stacks, islets and boats were not made out in 21 sea renders, also after they were brought nearer and given a glow; the code places a sea thing only where the land is under the sea, and this road is mostly too far inland. The sea was then raised (0.9 to 2.6): water now lies near the road in places and a pine islet shows; stacks and boats still do not. The whale was brought nearer and made larger in the second pass: its tail then showed over a roof, 299 m off. **After the report (2026-12-02):** the stacks, islets and boats were there all along, dark against the night; they are now lit by the glowing sea, and the stacks and islets show in renders aimed at them.
- **The Giant's Meadow is cards, not meshes**, against the ideas page's own advice. It looked good in the renders; the headset may show it soft and flat.
- **Sightings are still cards.** Nothing swims, flies or turns. Close ones are two crossed cards: the white deer and the ice swan read as two animals in the renders.
- **The return and later-run sightings were added in a second pass** (44 cards, one image call each, all looked at). Each was rendered up to eleven times, and re-placed, resized or brightened where it did not show. All 44 can now be told in a render, some only small, dark or partly hidden (the grasshopper of The Giant's Meadow is half behind the door pillar). Some small animals are now larger than life. The ember goat's card was made twice (the first, a black goat, never showed against black rock). The list is below.
- **The frame-rate budget** is checked in each room's test against its base room's allowance (draws, triangles, blended layers), not on the headset. **The comfort checks** are the eased cabin light in each room's test and the base rooms' own speed and motion settings, which no journey changes.

## The second pass: moments made out in the renders

Renders: `build/out/journey-renders/<room>/back_<card>.png` and `later_<card>.png`, with `_side` to `_side9` for the later tries. "Seen" means the thing can be told in a 960-pixel render from one seat; "not made out" means it was placed (the engine said where) but the render does not show it.

| Journey | The way back | Later runs |
|---|---|---|
| Amber Autumn Valley | the stag (first pass) | owl: seen on its stump by a wall, small |
| Cloud-Sea Sky Railway | the whale's tail (first pass) | eagle: seen well on its cairn |
| Lantern Sea Express | heron: seen | seal: seen (made larger) |
| Bioluminescent Exoplanet Drive | drifter: seen, small | strider: seen on the skyline |
| Sakura Blossom Line | fox: seen | deer: seen |
| Glass Fjord Aurora Line | fox: seen | owl: seen, small |
| Mushroom Hollow Road | hedgehog: seen at the road's edge (3 to 5 m, larger than life) | badger: its striped head seen among the mushrooms |
| Paper-Lantern Mountain Pass | crane: seen beside a stone lantern | deer: seen, dark |
| Coral Highway | the jellyfish (first pass) | turtle: seen well over the corals (3.5 m up, 14 to 30 m off) |
| Midnight Clockwork Express | owl: seen, large, at the far window | fox: seen through the far window, behind the table lamp |
| Red Canyon Road | tortoise: seen on its rock (made larger, nearer) | coyote: seen, small |
| Winter Glass Kingdom | hare: seen (made larger) | ice swan: seen, lit |
| Solarpunk Valley Road | hare: seen above the flowers (made larger) | balloon: seen |
| Salt Flats of a Dying Star | llama: seen, faint against the red | fox: seen, pale against the red |
| Lunar Mare | lander: seen, between rocks | telescope: seen |
| Obsidian Caldera | fire bird: seen, the best of them | goat: seen well after its card was made again as a goat of embers (the black goat never showed); that render was at a larger size and glow than the final ones |
| Martian Canyon | rover: seen | lander: seen |
| Starlight Archipelago | seal: seen, dark | swan: seen |
| Ancient Aqueduct Road | tortoise: seen on its marble block | hoopoe: seen, small |
| Petrified Jungle | butterfly: seen | feathered runner: seen |
| Rim Road | white deer: seen (reads as two) | drone: seen, large, over the grass |
| Neon Rain Express | cat: seen through the rain, 36 m off | drone and lantern: seen |
| Sky-Whale Canyon | the goat (first pass) | whale calf: seen over the valley, 229 m off, after it was given the low side of the line as the whale has |
| The Giant's Meadow | bumblebee: seen on its clover, 9 m off (the card had been so tall and near that only its foot was in the window; it is half the size now) | grasshopper: seen clinging to its stem, 13 m off, half behind the door pillar in the render (0.7 of its first size) |

All 44 can now be told in a render; several are small, dark or partly hidden from the render's seat. Judge those in the headset first.

## Tests at the end

Run one at a time after the last commit.

| Test | Checks | Result |
|---|---|---|
| `test_room_amber_autumn` | 44 | all passed |
| `test_room_cloud_sea` | 34 | all passed |
| `test_room_lantern_sea` | 48 | all passed |
| `test_room_lumen_drive` | 31 | all passed |
| `test_room_sakura_line` | 34 | all passed |
| `test_room_glass_fjord` | 36 | all passed |
| `test_room_lantern_pass` | 27 | all passed |
| `test_room_coral_highway` | 25 | all passed |
| `test_room_clockwork_express` | 30 | all passed |
| `test_room_red_canyon` | 22 | all passed |
| `test_room_winter_glass` | 24 | all passed |
| `test_room_solarpunk_valley` | 24 | all passed |
| `test_room_salt_flats` | 23 | all passed |
| `test_room_lunar_mare` | 19 | all passed |
| `test_room_martian_canyon` | 22 | all passed |
| `test_room_starlight_archipelago` | 25 | all passed |
| `test_room_aqueduct_road` | 23 | all passed |
| `test_room_petrified_jungle` | 22 | all passed |
| `test_room_rim_road` | 23 | all passed |
| `test_room_neon_rain_express` | 24 | all passed |
| `test_room_sky_whale_canyon` | 29 | all passed |
| `test_room_mushroom_hollow` | 28 | all passed |
| `test_room_obsidian_caldera` | 22 | all passed |
| `test_journey_moments` | 268 | all passed |
| `test_hillroad_profiles` | 874 | all passed |
| `test_room_giants_meadow` | 22 | all passed |
| `test_environments` | 1091 | all passed since 2026-12-02 (14 FAILED when the report was written) |

**Mended after the report (2026-12-02, commit 8e2d326): a railway now builds only what is about the train before its first frame, and the worker thread makes the rest; all 1091 checks pass.** As the report was written: `test_environments` (every room in the app; 1091 checks) has 14 failing checks, all of one kind: a railway room's build time against a limit of 4.0. The base railway rooms fail it too (Hope Valley, Durham to Berwick, Settle and Carlisle, Cambrian Coast, Conwy Valley, Dawlish, Night Train to Evermere), so it was failing before this run; the seven journeys on those lines inherit it. The check has a waiver list (`EnvChecks.BUILD_WAIVED`); no room was added to it: that is a judgement for the owner. Solarpunk Valley Road failed it by a little (4.2) in the first pass; its low plants were spaced a little wider (0.3 to 0.4) and it now passes. The lines:

- `FAIL: cambrian_coast.env.json: builds in 34.5 (2314 ms here), at most 4.0`
- `FAIL: clockwork_express.env.json: builds in 31.3 (2098 ms here), at most 4.0`
- `FAIL: cloud_sea.env.json: builds in 11.7 (786 ms here), at most 4.0`
- `FAIL: conwy_valley.env.json: builds in 18.6 (1246 ms here), at most 4.0`
- `FAIL: dawlish_sea_wall.env.json: builds in 12.7 (852 ms here), at most 4.0`
- `FAIL: durham_berwick.env.json: builds in 71.9 (4815 ms here), at most 4.0`
- `FAIL: glass_fjord.env.json: builds in 34.8 (2332 ms here), at most 4.0`
- `FAIL: hope_valley.env.json: builds in 32.3 (2162 ms here), at most 4.0`
- `FAIL: lantern_sea.env.json: builds in 12.7 (853 ms here), at most 4.0`
- `FAIL: neon_rain_express.env.json: builds in 71.9 (4820 ms here), at most 4.0`
- `FAIL: night_train_evermere.env.json: builds in 16.1 (1076 ms here), at most 4.0`
- `FAIL: sakura_line.env.json: builds in 18.5 (1240 ms here), at most 4.0`
- `FAIL: settle_carlisle.env.json: builds in 11.8 (794 ms here), at most 4.0`
- `FAIL: sky_whale_canyon.env.json: builds in 11.5 (771 ms here), at most 4.0`

## The journeys

### 1. Amber Autumn Valley

Room `amber_autumn`; page [`amber_autumn.md`](environments/rooms/amber_autumn.md); test `test_room_amber_autumn` (44 checks, all passed).

**To judge in VR**

- The leaves' size, speed and number through the side glass, in the film and on a pause.
- The sun in the cabin: does it read as sun through trees, or as the lamps changing?
- The fox and the stag: are they seen at all at 25 mph, and do they look like cards?
- The misty morning's thickness; the harvest moon's size.
- The leaves' sound: a recording chosen blind.

**Not done, or done another way**

- No passing-train livery, no postcards (the shared ideas page lists both).

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `leaves_rustle`: Freesound 378725 by lunchmoney, https://freesound.org/people/lunchmoney/sounds/378725/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `owl_hoots`: Freesound 745208 by Patrick_Corra, https://freesound.org/people/Patrick_Corra/sounds/745208/
- `spring_birds` (a spring recording in an autumn room: listen for it): Freesound 566147 by jakubp.jp, https://freesound.org/people/jakubp.jp/sounds/566147/
- `leaf_gust` (cut and registered, not yet played by this room): Freesound 848978 by gsparrysound, https://freesound.org/people/gsparrysound/sounds/848978/
- `wind_chimes` (cut and registered for the halts of later journeys): Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

### 2. Cloud-Sea Sky Railway

Room `cloud_sea`; page [`cloud_sea.md`](environments/rooms/cloud_sea.md); test `test_room_cloud_sea` (34 checks, all passed).

**To judge in VR**

- The sea of cloud itself: does it read as cloud, or as a pale lake? (The weakest part in the pictures.)
- The tunnel's exit: the sun into the cabin, and its speed.
- The spectre: its size, and whether the rings are seen at all at 60 % in the film.
- The whale's tail: its size and distance.
- Moonrise above the cloud.
- The wind chimes at a halt: a recording chosen by measurement.

**Not done, or done another way**

- The passing trains keep the railway's own livery (not ivory and gold).
- The cloud is a flat plane: from 26 m over it its billows read as long soft streaks, not as heaped cloud.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/

### 3. Lantern Sea Express

Room `lantern_sea`; page [`lantern_sea.md`](environments/rooms/lantern_sea.md); test `test_room_lantern_sea` (48 checks, all passed).

**To judge in VR**

- The wave: does it read as lanterns lighting ahead of the train, and is 900 m the right lead?
- The lanterns' size and spacing in the water, and their brightness against the dark sea.
- The sea's own light after tunnels 1, 3 and 5: the cold lines, and the small warm lights far out (do they shimmer?).
- The ship: its size and distance.
- The sky lanterns on a pause.
- New moon: is it too dark?
- The three recordings and the bell's level.

**Not done, or done another way**

- The moon's road of light on the water does not show: the water's haze with distance takes it (the same in every
  room with a sea at night). The sea's own light is added after the haze, so it shows.
- The passing trains keep the railway's own livery.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `sea_wall_waves`: Freesound 640542 by richwise, https://freesound.org/people/richwise/sounds/640542/
- `harbour_lap`: Freesound 838025 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/838025/
- `halt_bell`: Freesound 390202 by ganapataye, https://freesound.org/people/ganapataye/sounds/390202/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

### 4. Bioluminescent Exoplanet Drive

Room `lumen_drive`; page [`lumen_drive.md`](environments/rooms/lumen_drive.md); test `test_room_lumen_drive` (31 checks, all passed).

**To judge in VR**

- The wake: does it read as a ribbon of light behind the car, and is 100 m the right length?
- The plants' brightness at 14 % against the dark, and at 40 % on the way back (is the way back too bright?).
- The giant: its size, its rings, and how often the fells hide it.
- The cabin's pale roof lining against so dark a night.
- The spores on a pause.
- The night chorus (earthly crickets on another world) and the wind.

**Not done, or done another way**

- The low hum is a synth (`deep_hum`): no real sound exists for it.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `night_crickets`: Freesound 570994 by TRP, https://freesound.org/people/TRP/sounds/570994/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

### 5. Sakura Blossom Line

Room `sakura_line`; page [`sakura_line.md`](environments/rooms/sakura_line.md); test `test_room_sakura_line` (34 checks, all passed).

**To judge in VR**

- The colour: is the blossom too much pink at dusk? Are the azaleas and irises by the line too bright?
- The night beyond the tunnel: the blossom under the moon (the land's light is 0.34 of the day's).
- The lantern rafts: can they be seen from the seat, and how often?
- The petals in the film (22 %): a distraction or not; the thick fall on a pause.
- The trim's rose hide.
- The brook's level against the train; the nightingale and the bamboo on a pause.

**Not done, or done another way**

- Petals on the window pane (the idea's "petals on the pane"): the petals are in the air only.
- The buildings are the real line's shapes in pale plaster: no temple, no pagoda.
- The renders did not catch a lantern raft in view; the test counts them afloat (three or more near the train on the
  lower river).

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `valley_brook`: Freesound 819768 by pepasystem, https://freesound.org/people/pepasystem/sounds/819768/
- `spring_birds`: Freesound 566147 by jakubp.jp, https://freesound.org/people/jakubp.jp/sounds/566147/
- `nightingale`: Freesound 816644 by maucigo, https://freesound.org/people/maucigo/sounds/816644/
- `bamboo_wind`: Freesound 667575 by Yoyodaman234, https://freesound.org/people/Yoyodaman234/sounds/667575/
- `halt_bell`: Freesound 390202 by ganapataye, https://freesound.org/people/ganapataye/sounds/390202/

### 6. Glass Fjord Aurora Line

Room `glass_fjord`; page [`glass_fjord.md`](environments/rooms/glass_fjord.md); test `test_room_glass_fjord` (36 checks, all passed).

**To judge in VR**

- The aurora's three strengths, and its colour on the snow and in the cabin.
- The ringed moon: its size and its place over the sea.
- The icebergs: how many can be seen from the seat, and their faint light.
- The ice crystals on a pause.
- The trim's blue hide.
- The ice cracking on a pause: eerie or pleasant; its level.

**Not done, or done another way**

- The aurora is not bound to the film's quiet scenes (`film.quiet`): it follows the journey's stages.
- The cliffs are the real land under snow: no obsidian cliff faces, only boulders.
- No falling snow.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `lake_ice`: Freesound 737896 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/737896/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `harbour_lap`: Freesound 838025 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/838025/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

### 7. Mushroom Hollow Road

Room `mushroom_hollow`; page [`mushroom_hollow.md`](environments/rooms/mushroom_hollow.md); test `test_room_mushroom_hollow` (28 checks, all passed).

**To judge in VR**

- How bright the wood is at 30 %, and at 55 % on the way back: is the film still the brightest thing?
- The wake's violet drift over amber mushrooms: right, or should this room's wake stay warm?
- The giant mushrooms beside the road: their size from the seat.
- The owl: can it be seen at 6 to 16 m?
- The trim's amber hide.
- The owl's hooting on a pause: its level and how often.

**Not done, or done another way**

- The idea asks for a wake "warmer and shorter" than the Exoplanet Drive's: it is the same wake (the same length,
  the same drift to violet as it fades). Only its levels are this room's.
- No pools of spores on the tarmac: the spores are in the air, in the show.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `owl_hoots`: Freesound 745208 by Patrick_Corra, https://freesound.org/people/Patrick_Corra/sounds/745208/
- `night_crickets`: Freesound 570994 by TRP, https://freesound.org/people/TRP/sounds/570994/
- `leaves_rustle`: Freesound 378725 by lunchmoney, https://freesound.org/people/lunchmoney/sounds/378725/

### 8. Paper-Lantern Mountain Pass

Room `lantern_pass`; page [`lantern_pass.md`](environments/rooms/lantern_pass.md); test `test_room_lantern_pass` (27 checks, all passed).

**To judge in VR**

- The lanterns from the seat: are there enough, are they too close, do the stone ones show above the door line?
- Soft rain: the drops on the glass at night (in the test renders they read as dark speckles); the lanterns through
  the rain.
- Mountain mist: is the land too bright in the headlights against the lanterns?
- The sky lanterns on a pause.
- The trim's red hide.
- The far bell: its level and how often.

**Not done, or done another way**

- The lanterns do not take the chevrons' places: they stand all along the road, and the chevron signs stay.
- No floating lanterns over the road, and no lanterns let go by the trigger ("Something to touch").

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `bamboo_wind`: Freesound 667575 by Yoyodaman234, https://freesound.org/people/Yoyodaman234/sounds/667575/
- `halt_bell`: Freesound 390202 by ganapataye, https://freesound.org/people/ganapataye/sounds/390202/

### 9. Coral Highway

Room `coral_highway`; page [`coral_highway.md`](environments/rooms/coral_highway.md); test `test_room_coral_highway` (25 checks, all passed).

**To judge in VR**

- The haze: does it read as water? Is 0.34 too thick or too thin?
- The colour: violet fans and green brain corals close by the road, are they too loud?
- The corals' size from the seat (the brain corals reach the window line).
- The manta ray at 22 to 70 m and 7 m up: can it be seen, does its stillness spoil it?
- The abyss telling: is the film still the brightest thing?
- The trim's teal hide.
- The whale on a pause: its level, how often, and whether it sounds like a whale.

**Not done, or done another way**

- No caustics (the idea's "caustic sky"): the light is plain. No bubbles.
- The manta ray and the jellyfish do not move: each hangs where it is.
- The road is still a road, with its white lines, and the buildings are the real ones in drowned stone.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `undersea`: Freesound 504641 by Fission9, https://freesound.org/people/Fission9/sounds/504641/
- `deep_sea`: Freesound 193822 by jhumbucker, https://freesound.org/people/jhumbucker/sounds/193822/
- `whale_song`: Freesound 171945 by RebekahDay, https://freesound.org/people/RebekahDay/sounds/171945/

### 10. Midnight Clockwork Express

Room `clockwork_express`; page [`clockwork_express.md`](environments/rooms/clockwork_express.md); test `test_room_clockwork_express` (30 checks, all passed).

**To judge in VR**

- The moon at nine times its size beyond Totley tunnel: grand, or too much?
- The gas lamps from the seat: enough of them, their brightness.
- The stag: it is twice a stag's size and bright so that it reads at night. Too big?
- The mossy boulders: they read large and green in the bronze grass.
- The trim: the saloon's walls read blue-grey in the test renders at night; look at them against the green hide.
- The tick on a pause (and its loop's join); the chime at a station: its level and length (16 s).

**Not done, or done another way**

- No moving parts: the cogs do not turn, the clock hands do not move, the stag stands still.
- No steam, no smoke.
- The passing trains keep the Hope Valley room's livery.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `clock_tick`: Freesound 797574 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/797574/
- `tower_chime`: Freesound 108249 by Nick-Nac, https://freesound.org/people/Nick-Nac/sounds/108249/
- `night_crickets`: Freesound 570994 by TRP, https://freesound.org/people/TRP/sounds/570994/

### 11. Red Canyon Road

Room `red_canyon`; page [`red_canyon.md`](environments/rooms/red_canyon.md); test `test_room_red_canyon` (22 checks, all passed).

**To judge in VR**

- The red of the land in the low sun: rich, or too much?
- The slopes: do they pass for a canyon, or do they read as red hills?
- The cactus flowers' magenta (cut down once already).
- The spires and arches as flat cards at 24 to 110 m: do they turn oddly as the car goes by?
- Desert stars: the land's level against the sky.
- The wind's sound; the hawk's level.

**Not done, or done another way**

- The land's shape is a Welsh pass: smooth slopes, not cliffs and mesas. Only the colour and the cards make the
  canyon.
- No heat shimmer; no dust behind the car.
- The ibex is twice its true size so that it reads from the seat.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `desert_wind`: Freesound 579250 by Danjocross, https://freesound.org/people/Danjocross/sounds/579250/
- `hawk_cry`: Freesound 770032 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/770032/

### 12. Winter Glass Kingdom

Room `winter_glass`; page [`winter_glass.md`](environments/rooms/winter_glass.md); test `test_room_winter_glass` (24 checks, all passed).

**To judge in VR**

- The ice lanterns at the road's edge: their number, their brightness against the headlights.
- The castles at 150 to 420 m: flat cards 44 m high. Do they read as far castles or as pictures?
- The moon on the snow: is the land bright enough to see, dark enough for the film?
- The trim: the pale hide read cream, and the door panels faintly green, in the test renders.
- The snow on a pause; the sleigh bells' level.

**Not done, or done another way**

- The snow does not glitter of itself: the ice dust in the air stands in for "diamond" snow.
- The arches do not span the road: they stand beside it.
- No aurora (the Glass Fjord has it).

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `sleigh_bells`: Freesound 484391 by ktandry, https://freesound.org/people/ktandry/sounds/484391/
- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

### 13. Solarpunk Valley Road

Room `solarpunk_valley`; page [`solarpunk_valley.md`](environments/rooms/solarpunk_valley.md); test `test_room_solarpunk_valley` (24 checks, all passed).

**To judge in VR**

- By day the film competes with a bright land: is the room too bright for a film? (Golden evening is dimmer.)
- The turbines as still cards on the skyline.
- The houses and domes as flat cards 14 to 44 m off: do they turn oddly as the car goes by?
- The lavender's violet and the poppies' red together.
- The trim: the pale hide reads olive-cream and the door panels pale green in the test renders.
- Bees and turbines on a pause: their levels.

**Not done, or done another way**

- The turbines' blades do not turn.
- No airships, no canals, no people (the app has none).
- The car's engine sound is the grand tourer's.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `lavender_bees`: Freesound 315966 by MarekWojtaszek, https://freesound.org/people/MarekWojtaszek/sounds/315966/
- `turbine_hum`: Freesound 827927 by nicotep, https://freesound.org/people/nicotep/sounds/827927/
- `spring_birds`: Freesound 566147 by jakubp.jp, https://freesound.org/people/jakubp.jp/sounds/566147/

### 14. Salt Flats of a Dying Star

Room `salt_flats`; page [`salt_flats.md`](environments/rooms/salt_flats.md); test `test_room_salt_flats` (23 checks, all passed).

**To judge in VR**

- The red: the whole world is red in Blood sun. Is it too much round a film?
- The way back into the sun: glare against the screen?
- The wet road's reflection of the sky.
- The salt ridges' size and number by the road.
- Mirror of stars: the land's level; the big pale moon.
- The trim's dark garnet hide.

**Not done, or done another way**

- The sun is its true size: the sky system has no setting for a larger sun. The big disc in the night telling is the
  moon, and it is pale, not red.
- The land is not a mirror: only the road is wet. "The stars below the car" is not made.
- The salt ridges make the flat lumpy near the road; a true flat needs fewer, lower drifts.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `desert_wind`: Freesound 579250 by Danjocross, https://freesound.org/people/Danjocross/sounds/579250/
- `lake_ice`: Freesound 737896 by Vrymaa, https://freesound.org/people/Vrymaa/sounds/737896/

### 15. Lunar Mare

Room `lunar_mare`; page [`lunar_mare.md`](environments/rooms/lunar_mare.md); test `test_room_lunar_mare` (19 checks, all passed).

**To judge in VR**

- Find the Earth: is it in view from the seat, and how big?
- The black sky by day with a bright land: does it read as the Moon, or as night with floodlights?
- The pinnacles standing in "woods": too many together?
- The grey land: is any green left in the fields?
- The hum: is it there at all, and is it pleasant?
- Earthlight: the land's level round a film.

**Not done, or done another way**

- It is a road, not a maglev line, and the car is a car: no low gravity, no dust thrown up.
- No craters: the land is the moor's own shape.
- The shadows are the engine's usual ones, not the Moon's hard black.
- The test renders did not catch the Earth in a window: where it stands from the seat is not known.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `habitat_air`: Freesound 851794 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/851794/

### 16. Obsidian Caldera

Room `obsidian_caldera`; page [`obsidian_caldera.md`](environments/rooms/obsidian_caldera.md); test `test_room_obsidian_caldera` (22 checks, all passed).

**To judge in VR**

- The ember grass: it covers the land evenly and glows. Is it too even, too bright round a film?
- The lava lakes: do they read as lava (the colour is the water's, not a light)?
- The sky: black in the test renders; the glow at its foot did not show.
- Ash dusk against Ember night: which is the better default?
- The fire's level on a pause (a guess); the lava's bubbling under the film.
- The trim: near-black hide with orange wood.

**Not done, or done another way**

- It is a road, not a railway: no lava-tube tunnels, no viaduct over a lava gorge, no glow on the cabin walls from
  a bridge.
- The lava does not flow or flicker: the cards and the lakes are still.
- No fumarole mist, no low rumble.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `lava_bubble`: Freesound 618013 by Jim-Bretherick, https://freesound.org/people/Jim-Bretherick/sounds/618013/
- `fire_crackle`: Freesound 459392 by SamuelGremaud, https://freesound.org/people/SamuelGremaud/sounds/459392/

### 17. Martian Canyon

Room `martian_canyon`; page [`martian_canyon.md`](environments/rooms/martian_canyon.md); test `test_room_martian_canyon` (22 checks, all passed).

**To judge in VR**

- The stone forests: striking, or wrong?
- The tan sky by day: is the room too bright round a film?
- Blue sunset: does the blue round the sun read, on the way back (west)?
- The dust devil: can it be seen at all?
- The mesas as flat cards 220 to 700 m off.
- The trim: rust hide with pale inserts.

**Not done, or done another way**

- It is a road, not a sleeper train.
- The dust devil is a still card, thin and pale: the test render did not show it clearly.
- No two small moons; no dust thrown up by the car.
- Where the route has woods the pinnacles stand as thick as trees: a "stone forest", not a true Martian plain.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `desert_wind`: Freesound 579250 by Danjocross, https://freesound.org/people/Danjocross/sounds/579250/
- `habitat_air`: Freesound 851794 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/851794/

### 18. Starlight Archipelago

Room `starlight_archipelago`; page [`starlight_archipelago.md`](environments/rooms/starlight_archipelago.md); test `test_room_starlight_archipelago` (25 checks, all passed).

**To judge in VR**

- The star grass: bright white against a black land. Too bright round a film? Too even?
- The sea: how often is it seen, and do the islets, stacks and boats read? (Not seen in the renders.)
- The whale: is it seen at 80 to 300 m?
- The bell buoy in the surf loop: does its ring get tiresome under a film?
- Lamplighting's green-gold sky.

**Not done, or done another way**

- It is a road on one coast, not causeways from island to island: the sea is on one side only.
- The lighthouses' beams do not turn.
- The stars are not mirrored in the sea.
- In the test renders the sea is a thin dark band beyond the marsh: the lighthouses show well (two seen at once
  at one place), but the stacks, the islets and the boats were not made out. The whale was brought nearer and
  made larger (80 to 300 m, 1.6 times); in the next render its tail showed over a roof, 299 m off. The boats
  were brought in to 40 to 220 m; seven more sea renders showed the lighthouses again and still no boat. The stacks and islets were then given a faint glow (0.35) and the boats a stronger one (1.6): seven more renders, still none seen. The cause, read from the code afterwards: a sea thing is placed only where the ground at its place is at or under the sea (level 0.9 here), and on this road the sea is mostly further off than the 40 to 520 m the things are placed in, so few or none are placed. The sea level was then raised from 0.9 to 2.6: in six more renders water lies near the road in two places, with a pine islet seen in one; stacks and boats were still not made out. The raised sea floods low marsh: judge the shore in the headset.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `buoy_surf` (new): Freesound 825476 by Filmscore, https://freesound.org/people/Filmscore/sounds/825476/
- `harbour_lap`: Freesound 838025 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/838025/
- `whale_song`: Freesound 171945 by RebekahDay, https://freesound.org/people/RebekahDay/sounds/171945/

### 19. Ancient Aqueduct Road

Room `aqueduct_road`; page [`aqueduct_road.md`](environments/rooms/aqueduct_road.md); test `test_room_aqueduct_road` (23 checks, all passed).

**To judge in VR**

- The aqueduct as a 70 m flat card: does it read at 160 to 520 m, and does it turn oddly as the car passes?
- The colonnades 14 to 50 m off: flat cards near the road.
- The cicadas' level under a film (a steady high sound).
- Rose evening: the land goes strongly orange.
- The trim: pale hide with green-gold wood.

**Not done, or done another way**

- The road does not run on or under the aqueduct: the aqueduct is a flat card far off.
- No fountains, no statues, no vineyards.
- The land's shape is a Welsh pass: bare slopes, few trees where the route has no woods.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `cicadas` (new): Freesound 539790 by denkmal, https://freesound.org/people/denkmal/sounds/539790/
- `valley_brook`: Freesound 819768 by pepasystem, https://freesound.org/people/pepasystem/sounds/819768/

### 20. Petrified Jungle

Room `petrified_jungle`; page [`petrified_jungle.md`](environments/rooms/petrified_jungle.md); test `test_room_petrified_jungle` (22 checks, all passed).

**To judge in VR**

- The houses and the neat stone walls in a jungle: do they break it?
- The mist by day: the far hills go pale green-grey.
- Lantern dusk: are the orchids enough light, or is it only dark?
- The jungle recording under a film (birds are busy); the far road at its end, if it is heard.
- The trim: dark green hide with teak.

**Not done, or done another way**

- No great beasts, no waterfalls, no hanging bridges.
- The dragonfly is a still card at rest: it does not fly.
- The same jungle sound serves both tellings: a morning chorus at dusk.
- The buildings are the Wye villages' houses in mossed stone, not ruins.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `jungle_morning` (new): Freesound 676675 by felix.blume, https://freesound.org/people/felix.blume/sounds/676675/
- `valley_brook`: Freesound 819768 by pepasystem, https://freesound.org/people/pepasystem/sounds/819768/

### 21. Rim Road

Room `rim_road`; page [`rim_road.md`](environments/rooms/rim_road.md); test `test_room_rim_road` (23 checks, all passed).

**To judge in VR**

- Is it more than "a green coast with white poles"? The idea's ring is not shown.
- The pylons 6 to 9 m from the road's middle, 14 m tall: their passing rate at 35 mph.
- The bright sky and land by day round a film.
- The gulls on a pause: harbour noise in the cut?
- The trim: pale hide with teal inserts.

**Not done, or done another way**

- The world does not curve up: no far arc of land in the sky, no second sun. It reads as a clean bright coast with
  works on it, not plainly as a ring.
- The pylons are still: no beams between them.
- The sea has no specimens of its own (no platforms, no ships).

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `sea_wall_waves`: Freesound 640542 by richwise, https://freesound.org/people/richwise/sounds/640542/
- `harbour_gulls` (new): Freesound 829207 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/829207/

### 22. Neon Rain Express

Room `neon_rain_express`; page [`neon_rain_express.md`](environments/rooms/neon_rain_express.md); test `test_room_neon_rain_express` (24 checks, all passed).

**To judge in VR**

- Is the city thick enough? In the test renders the towers stand apart with dark between them.
- The rain on the panes against the neon: the best part in the renders. Is it too much round a film?
- The towers as flat cards 50 to 320 m off at 90 mph.
- The koi at 20 to 60 m, 9 m up.
- The neon buzz on a pause: restful or irritating? The city hum's level.
- The trim: black hide with magenta inserts; the saloon's tables went purple.

**Not done, or done another way**

- The city is cards on open land: no streets, no elevated line between towers, no traffic below.
- The sky has no magenta glow at its foot: the rain's overcast takes the afterglow away (seen in the test).
- The neon does not flicker; nothing is mirrored in the wet land.
- No change beyond a tunnel.
- The same koi serves both tellings.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `city_night` (new): Freesound 723696 by HECKFRICKER, https://freesound.org/people/HECKFRICKER/sounds/723696/
- `neon_buzz` (new): Freesound 453496 by kyles, https://freesound.org/people/kyles/sounds/453496/

### 23. Sky-Whale Canyon

Room `sky_whale_canyon`; page [`sky_whale_canyon.md`](environments/rooms/sky_whale_canyon.md); test `test_room_sky_whale_canyon` (29 checks, all passed).

**To judge in VR**

- The whale: its size and height from a seat (it is 75 m long, 130 to 260 m off, over the low side). It was seen
  in one render only.
- The change in Blea Moor tunnel: gold evening to violet twilight.
- The land: moss and gentians in even drifts; the mossed pines and rhododendrons are the best of it in the renders.
- The lineside walls in a fantasy land.
- The whale's song on a pause; the chimes at a station.
- The trim: gentian blue hide with pale oak.

**Not done, or done another way**

- The whale hangs where the land is the furthest below the line (a land sighting's `low`, added for this room):
  it needs a drop of 5 m or more within 130 to 260 m. In the test render it stood over the valley beside a
  viaduct, 268 m off and well seen, but small in the window and below the horizon. Where the drop is small it
  will stand higher. It was seen in one place only.
- It is not a canyon: the Settle line runs on moors and hillsides, with walls beside the track.
- One whale, still; no pod, no slow swim.
- No waterfalls, no rope bridges.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `mountain_wind`: Freesound 797666 by HenKonen, https://freesound.org/people/HenKonen/sounds/797666/
- `whale_song`: Freesound 171945 by RebekahDay, https://freesound.org/people/RebekahDay/sounds/171945/
- `wind_chimes`: Freesound 644684 by Cigaro30, https://freesound.org/people/Cigaro30/sounds/644684/

### 24. The Giant's Meadow

Room `giants_meadow`; page [`giants_meadow.md`](environments/rooms/giants_meadow.md); test `test_room_giants_meadow` (22 checks, all passed).

**To judge in VR**

- The softness and the flatness of the giant cards near the road: is this journey acceptable as cards, or must it
  wait for meshes?
- The clover drifts 3.5 m tall at the verge: they block much of the side view. Too close, too many?
- The houses' scale.
- The seeds: 130 large points all the time, in the film too. Too busy round a film?
- The bumblebee on a pause (its level is a guess); the meadow recording under a film.
- The trim: yellow hide with green inserts. Loud.

**Not done, or done another way**

- **It is made of cards, not meshes.** The ideas page says this journey needs real 3D meshes, because a
  1024-pixel card 30 m tall is about 3 cm a pixel and will look soft close to. In the test renders (960 pixels
  wide) the cards read well; the headset will show them softer, and flat as the car passes close under them.
- **The dandelion clock does not let go** as the car passes under it (the idea's moment): the seeds drift all the
  time, from nowhere.
- Nothing arches over the road: the stalks stand beside it.
- The houses are the Cotswold villages' own, at their true size, in acorn-brown and straw: among 26 m daisies
  they read as small houses, which may be right or may break the scale.
- The road's own width and the car are at true size: only the plants are giant.

**Recordings** (each page's licence line read as Creative Commons 0 when it was fetched)

- `meadow_ground` (new): Freesound 529670 by bruno.auzet, https://freesound.org/people/bruno.auzet/sounds/529670/
- `bumblebee_pass` (new): Freesound 647661 by ValentinPetiteau, https://freesound.org/people/ValentinPetiteau/sounds/647661/

## Every recording, once

| Page | Used by |
|---|---|
| https://freesound.org/people/Cigaro30/sounds/644684/ | Amber Autumn Valley, Cloud-Sea Sky Railway, Lantern Sea Express, Bioluminescent Exoplanet Drive, Glass Fjord Aurora Line, Winter Glass Kingdom, Sky-Whale Canyon |
| https://freesound.org/people/Danjocross/sounds/579250/ | Red Canyon Road, Salt Flats of a Dying Star, Martian Canyon |
| https://freesound.org/people/Filmscore/sounds/825476/ | Starlight Archipelago |
| https://freesound.org/people/Fission9/sounds/504641/ | Coral Highway |
| https://freesound.org/people/HECKFRICKER/sounds/723696/ | Neon Rain Express |
| https://freesound.org/people/HenKonen/sounds/797666/ | Amber Autumn Valley, Cloud-Sea Sky Railway, Bioluminescent Exoplanet Drive, Glass Fjord Aurora Line, Paper-Lantern Mountain Pass, Winter Glass Kingdom, Sky-Whale Canyon |
| https://freesound.org/people/Jim-Bretherick/sounds/618013/ | Obsidian Caldera |
| https://freesound.org/people/MarekWojtaszek/sounds/315966/ | Solarpunk Valley Road |
| https://freesound.org/people/Nick-Nac/sounds/108249/ | Midnight Clockwork Express |
| https://freesound.org/people/Patrick_Corra/sounds/745208/ | Amber Autumn Valley, Mushroom Hollow Road |
| https://freesound.org/people/RebekahDay/sounds/171945/ | Coral Highway, Starlight Archipelago, Sky-Whale Canyon |
| https://freesound.org/people/SamuelGremaud/sounds/459392/ | Obsidian Caldera |
| https://freesound.org/people/TRP/sounds/570994/ | Bioluminescent Exoplanet Drive, Mushroom Hollow Road, Midnight Clockwork Express |
| https://freesound.org/people/ValentinPetiteau/sounds/647661/ | The Giant's Meadow |
| https://freesound.org/people/Vrymaa/sounds/737896/ | Glass Fjord Aurora Line, Salt Flats of a Dying Star |
| https://freesound.org/people/Vrymaa/sounds/770032/ | Red Canyon Road |
| https://freesound.org/people/Vrymaa/sounds/797574/ | Midnight Clockwork Express |
| https://freesound.org/people/Yoyodaman234/sounds/667575/ | Sakura Blossom Line, Paper-Lantern Mountain Pass |
| https://freesound.org/people/bruno.auzet/sounds/529670/ | The Giant's Meadow |
| https://freesound.org/people/bruno.auzet/sounds/829207/ | Rim Road |
| https://freesound.org/people/bruno.auzet/sounds/838025/ | Lantern Sea Express, Glass Fjord Aurora Line, Starlight Archipelago |
| https://freesound.org/people/bruno.auzet/sounds/851794/ | Lunar Mare, Martian Canyon |
| https://freesound.org/people/denkmal/sounds/539790/ | Ancient Aqueduct Road |
| https://freesound.org/people/felix.blume/sounds/676675/ | Petrified Jungle |
| https://freesound.org/people/ganapataye/sounds/390202/ | Lantern Sea Express, Sakura Blossom Line, Paper-Lantern Mountain Pass |
| https://freesound.org/people/gsparrysound/sounds/848978/ | Amber Autumn Valley |
| https://freesound.org/people/jakubp.jp/sounds/566147/ | Amber Autumn Valley, Sakura Blossom Line, Solarpunk Valley Road |
| https://freesound.org/people/jhumbucker/sounds/193822/ | Coral Highway |
| https://freesound.org/people/ktandry/sounds/484391/ | Winter Glass Kingdom |
| https://freesound.org/people/kyles/sounds/453496/ | Neon Rain Express |
| https://freesound.org/people/lunchmoney/sounds/378725/ | Amber Autumn Valley, Mushroom Hollow Road |
| https://freesound.org/people/maucigo/sounds/816644/ | Sakura Blossom Line |
| https://freesound.org/people/nicotep/sounds/827927/ | Solarpunk Valley Road |
| https://freesound.org/people/pepasystem/sounds/819768/ | Sakura Blossom Line, Ancient Aqueduct Road, Petrified Jungle |
| https://freesound.org/people/richwise/sounds/640542/ | Lantern Sea Express, Rim Road |

## Other notes

- `tools/privacy-check.sh` passes at the last commit. One card (`tree_mossy_pine`) was repacked a shade darker: its packed bytes matched a private pattern by chance.
- Card names already in the library were not overwritten: the Aqueduct Road uses the library's `tree_cypress` and `grass_gold_drift`; Sky-Whale Canyon's whale is `gorge_whale`.
- New trims in `kit/m1_grand_tour.gd`: one a journey where no existing trim fitted.
- Not committed, as asked: `todo.md`, `watch-along-design.md`, `companion-system-prompt.txt`, `companion-wrapup-prompt.txt`, `docs/promo-features.md`.
- The scratch worktree of this run was removed.

