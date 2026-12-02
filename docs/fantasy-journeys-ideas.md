# Fantasy Journey Ideas (Real Road & Rail Skeletons)

A design guide and catalogue of fantasy drive and train ride concepts built on **real-world OSM road/rail routes and DEM height data**, where everything painted on top—terrain palette, water/lava/cloud-sea shaders, sky/moons/aurora, `.mtex` flora & landmark cards, weather particles, ambient 1-draw life, station names, cabin light sweeps, and sound beds—is pure fantasy.

Every concept obeys FrameCine's standing ride rules:
- **Stationary seat:** smooth real-world railway/road geometry; no camera jolt, sway, or tilt.
- **No people, no real brands/trademarks:** wildlife and silhouettes only; geographic rail lines are noted strictly as terrain/heightmap references, never as ride names. Station and ride names are invented, and checked against published fiction before they ship.
- **Steam Frame friendly:** unshaded spatial shaders, ASTC 4×4 `.mtex` cards in `Texture2DArray` pools (at most 64 cards a pool), no screen-copy water, and 1-draw MultiMesh ambient life.
- **Comfort (`scripts/env/env_checks.gd`):** nothing crosses the eye faster than `FLOW_MAX_DEG` (20°/s), nothing passes nearer than `FLOW_NEAREST` (3 m) to the seat's line, nothing moves within `FLOW_CLEAR_DEG` (10°) of the picture's edges, and no brightness changes faster than the photosensitivity ceiling. Every moment below needs a steady form for when Motion or Flickering lights is turned down.
- **Route data cost:** an existing `.hill` bake costs zero map prep (see "The bakes we have"); any new route needs fresh OSM + DEM extraction through `tools/hill_route` and attribution in `app/environments/CREDITS.md`.

---

## Four Rules for Every Journey

A palette is pleasant for ten minutes; a journey people remember has **moments**. Every fantasy journey should be built around these four rules before adding more biomes:

1. **One big moment, per leg.** Give each journey a signature reveal it is built around. Real tunnels make perfect theatrical curtains—you enter in one world or weather and emerge into another. **Journeys loop** (see "Journeys loop" below), so the reveal needs an outbound form, a return form and a rule for later runs.
2. **Quiet while the film plays; a show when it doesn't—for the ear as well as the eye.** While watching, motion stays slow, rare, and peripheral so it never competes with the screen. Big set pieces wait for `preshow`, `paused`, `intermission`, and `credits`—and with `pace: film`, the finale and arrival land right as the credits roll. **Sound moments follow the same rule:** a whistle answering a whistle, a whale call or temple bells never play over dialogue; they wait for the same states, or sit under the Environment bus's ducking. Each effect therefore has two levels: its level in the film and its level in the show.
3. **The world lights the cabin.** A passing lantern's glow sweeping across the seats, aurora tinting the ceiling, or sunlight flooding the sleeper out of a tunnel sells "being there" more than anything outside the glass. Keep transitions gently eased (~1.5–2 s for tunnel bursts, soft roll on passing lamps) within the photosensitivity ceiling.
4. **Something to keep (Postcards).** Quietly save a souvenir screenshot ("postcard") to the headset's local Pictures library at the journey's big moment—building a private shoebox of trips over time (never shared, optional setting toggle). Trigger captures only during `preshow`, `paused`, or `credits` (or via a lightweight async path) so GPU readback never drops a frame during playback. A caption (the invented station's name, the telling, the date) makes it a postcard and not a screenshot.

### Journeys loop

The bakes are short beside a film: `settle.hill` is 33.4 km, about twenty minutes at line speed, and `pace: film` chooses "the line run once, or there and back, or more" (`hillroad_rail.gd`, `pace_speed()`). A two-hour film is two or three runs each way. Left alone, the big moment becomes a theme-park reset every forty minutes, half the time backwards. So each journey states:

- **Outbound:** the reveal as designed.
- **Return:** its mirror, a moment of its own (sinking back through the cloud deck; the lanterns going out behind the train one by one).
- **Run three onwards:** the quiet form only (the look without the choreography), or the next telling's variation. The full reveal comes back for the last leg, timed to the credits.
- **Direction:** a reveal that only reads one way (the sun's side, a tunnel's order) fixes the room's first direction; the Direction setting is then hidden or re-labelled.

---

## Small Touches That Apply Everywhere

- **Rare sightings:** a fox sitting on a quiet platform, deer at dawn, or a distant sky-whale once per journey. Rarity makes sightings memorable, and wildlife keeps the no-people rule. Scheduled from the journey's seed and the leg, so a sighting is not repeated on the way back.
- **Call and response:** a passing fantasy train sounds its whistle and yours answers back, warm carriage windows gliding past (`journey.passing` already says when the other train goes by; the whistles only outside the film, rule 2).
- **Weather with a story:** drive into a passing shower and come out into a real anti-solar rainbow (placed opposite the sun direction in the sky/haze).
- **The night-sleeper arc:** dusk → stars → deep-night aurora → soft dawn at arrival, stretched smoothly across the film's length (bound to `film.progress`, not to the runs).
- **Something to touch:** point the laser at a passing or station lantern and pull the trigger to release it into the sky—a two-second delight. **A conscious UX call, not a default:** the app's rule is explicit selection and no silent remaps, so this is only on when the user enables it or the lantern is clearly hover-highlighted, and it never takes the trigger from play/pause or a panel.
- **The journey remembers:** persist your last station or milepost so next time you can resume from where you got off.
- **Pause is a place:** on pause the world's show level rises over a few seconds (rule 2) and settles again on resume; a pause is when the room may be looked at.

---

## Shared Building Blocks (Build These First)

Three pieces unlock almost the whole catalogue. Names are proposals.

1. **A global journey position for shaders** (`hill_journey_pos`: metres along `s`, direction, speed, and a free-running `wave_front`). One global, set each frame by the road system. The lantern wave, the bioluminescent wake, a station's petal flurry and the gust through the turbines all read it, with no per-object CPU state.
2. **A tunnel-curtain cue that knows the leg.** Cues can already fire on a signal (`when: {signal: ...}` in a room's `cues`), and `journey.tunnel` exists, so swapping sky, weather and `_sea` in the dark may be data only. **To confirm:** that a cue can tell outbound from return and one tunnel from another; if not, add `journey.leg` and `journey.tunnel_index` signals.
3. **Outside light sweeping the cabin.** A small system that takes "the light outside at the seat" (a passing lantern, the aurora's colour, a lava glow, sun after a tunnel) and drives the light system's fill and glow colour, smoothed to the photosensitivity ceiling. The passing-beam shaders and the bias light are the starting points.

Each moment also gets a test hook (a value a test can read, as the coach's `film_level()`) and a render at the moment (`tests/room_render.gd`).

---

## Sounds: What Exists, What Is New

`app/environments/sounds/` holds only the CC0 **recordings** (rain, trains). Most ambience is **synthesised** in `scripts/env/env_synth.gd` (`NAMES`) and is ready now; a synth can later be replaced by a CC0 recording under the same name.

- **Ready now (synth):** `cloud_wind`, `wind`, `ocean_surf`, `water_lap`, `bubbles`, `drips`, `fountain`, `whale`, `deep_hum`, `hum`, `cavern_hum`, `ice_creak`, `fire`, `thunder_roll`, `rain_leaves`, `rain_roof`, `cicadas`, `crickets`, `tawny_owl`, `scops_owl`, `bird`, `temple_bell`, `church_bell`, `three_bells`, `chime`, `giant_clock`, `grand_clock`, `bamboo_clack`, `train_whistle`, `foghorn`, `rover_drive`.
- **Ready now (recorded):** the rain set (`rain_soft`, `rain_hard`, `rain_panel`) and the train set (`train_running`, `train_wheels`, `train_tunnel`, `train_idle`, `train_horn`, `train_doors`, `train_knock`).
- **To make or source (new):** wind chimes (the `chime` is the cinema's, not a wind chime), rustling leaves and a leaf gust, lava crackle and a low volcanic rumble (`fire` and `rumble` are starting points), a softer "fantasy" whistle for the passing train, a solar-wind tone (from `hum`/`deep_hum`), a synth pad for the Rim Road, a clockwork tick-and-chime for the Midnight Clockwork Express, a maglev's cabin tone.

Each journey's entry should list its beds under these three headings.

---

## The Bakes We Have (Zero Map Prep)

Seventeen `.hill` files are in `app/environments/`: `berwick`, `cambrian`, `conwy`, `dawlish`, `exmoor`, `fosse`, `hartside`, `heartwales`, `hope`, `kirkstone`, `llanberis`, `moors`, `newforest`, `norfolk`, `settle`, `snake`, `wye`. Nearly every idea in the catalogue can be tried on one of them before any new extraction:

| Idea | Bake to try first | Why |
|---|---|---|
| Lantern Sea Express | `dawlish` (or `cambrian`) | sea wall, short headland tunnels |
| Cloud-Sea Sky Railway | `settle` | high viaducts, Blea Moor tunnel (2.4 km) |
| Sakura Blossom Line | `conwy` | river valley, villages |
| Bioluminescent Exoplanet Drive | `llanberis` or `kirkstone` | mountain pass at night |
| Amber Autumn Valley | `wye` or `conwy` | wooded river valley; the autumn season tint exists |
| Glass Fjord & Aurora Line | `cambrian` | coast and estuaries |
| Winter Glass Kingdom | `hartside` (road) or `settle` (rail) | high, bare, already has a winter room |
| Salt Flats of a Dying Star | `norfolk` or `fosse` | flat |
| Lunar Mare, Obsidian Caldera, Martian Canyon | `hartside`, `snake` or `moors` | bare moor; little to hide |
| Mushroom Hollow Road | `newforest` or `wye` | under trees |
| Neon Rain Express | `hope` | urban ends, wires, long tunnels |
| Solarpunk Wind-Valley Express | `settle` or `heartwales` | open dales, viaducts |
| Starlight Archipelago Causeway | `norfolk` or `exmoor` | coast road (a true island causeway needs a new bake) |

---

## The Five Quick Prototypes (Reusing Existing UK Routes)

Each reuses an already-baked `.hill` file and pairs a distinct look with a choreographed moment for each leg.

### 1. The Lantern Sea Express *(reuses `dawlish.hill` or `cambrian.hill`)*
- **Look:** Mirror-midnight starlit sea (`env_hillroad_water.gdshader`), wooden lantern posts rising straight out of the water along the sea wall (no nearer than 3 m to the seat's line), oversized crescent moon, renamed coastal halts.
- **Outbound:** As the train pulls out, the lanterns ignite one by one in a **wave of light running ahead of the train**. The wave needs its own front, `wave_front`, moving faster than the train (a `smoothstep` on `lantern_s - wave_front`; a step on `lantern_s - train_s` would only light each lantern as you reach it). Warm gold washes softly across the seats. The moon's glitter path always points at the seat, as real moonlight does.
- **The tunnels as blinks:** the real line has a run of short tunnels through the headlands (to check in the bake). Each is a blink that opens on a richer scene: lanterns; then lanterns and a glowing tide line; then the whole sea alight.
- **Return:** the lanterns go out one by one behind the train, leaving the stars. **Last leg / credits:** sky lanterns lift from the final halt.
- **Sounds:** ready: `ocean_surf`, `water_lap`, `temple_bell` (at halts, outside the film). New: none needed.

### 2. Cloud-Sea Sky Railway *(reuses `settle.hill`)*
- **Look:** Valley floors under a luminous ocean of drifting cloud (`_sea` raised to mid-valley, the water shader as a cloud deck), stone viaducts above it, silver-gold highland meadows, ivory-and-gold passing trains.
- **Outbound:** start in cool grey drizzle under a low lid of cloud, enter Blea Moor tunnel, and **come out above the cloud sea into warm sunlight flooding the cabin** (eased over ~1.8 s). The tunnel is 2.4 km, about 90 s of dark: time to swap the sky, the weather and the sea's level unseen (building block 2). Before the tunnel the deck must be a lid overhead, not a sea below: two states, not one raised `_sea`.
- **The spectre:** out of the left window a **Brocken spectre**: the train's own dark shadow on the cloud, with a small rainbow ring (a glory, a few degrees across) round it. Both are needed; the shadow is what says "that is us". Computed in the cloud-sea shader from the anti-solar direction (`dot(-view_dir, hill_sun_world)`), no extra mesh. The viewer's window seat is on the saloon's left, so the sun must be on the right and low: northbound that is the east, so this is a **dawn** journey (to check against the bake's heading).
- **Return:** the train sinks back through the deck: the light greys, wisps pass the windows, drizzle below. **Run three onwards:** above the cloud both ways, no drizzle, the spectre only.
- **Sounds:** ready: `cloud_wind`, `rain_soft` (below the deck), `train_tunnel`. New: wind chimes at halts.

### 3. The Sakura Blossom Line *(reuses `conwy.hill`)*
- **Look:** Perpetual soft spring dusk, hillsides in pale pink and white blossom cards, jade river mist, warm lantern-lit village houses.
- **The petals:** at speed they **streak past the glass**; only below about 10 mph do they **settle on the window and slide slowly down** (`env_rain_pane.gdshader` with a petal mode), which ties the effect to station stops. At each departure a breeze shakes a flurry from the platform trees.
- **Outbound / last leg:** arrival at dusk, paper lanterns floating down the river. **Return:** the river's lanterns have gathered in the pools below each bridge (`journey.bridge`).
- **Sounds:** ready: `bamboo_clack`, `wind`, `water_lap`. New: wind chimes, a leaf-and-petal gust.

### 4. Bioluminescent Exoplanet Drive *(reuses `llanberis.hill` or `kirkstone.hill`)*
- **Look:** Deep indigo alien night under a 25° ringed gas-giant moon (`moon_size = 25`), dark valleys lit by electric-blue, violet, and cyan glowing flora cards.
- **The wake:** plants flare where the beams sweep them and fade behind the car, **a ribbon in the side and rear windows**. From the global chainage, `exp(-behind_m / L)` with `L` of 80–120 m (35 m is under three seconds at 30 mph: a flash, not a ribbon), the hue drifting cyan → violet as it fades. No per-plant CPU state.
- **Outbound:** the wake. **Return:** the valley remembers: a faint afterglow where the car went up. **Pause:** luminous spores swirl softly round the windows.
- **Sounds:** ready: `crickets`, `deep_hum`, `wind`. New: soft night chimes.

### 5. The Amber Autumn Valley *(reuses `wye.hill` or `conwy.hill`)*
- **Look:** Eternal golden hour: the hill roads' autumn season tint already exists (`SEASON_TINT`), so this is mostly a palette, golden valley mist, and falling leaves in place of rain particles. The cheapest of the five.
- **Outbound:** round a bend the low sun comes straight down the valley and the cabin fills with gold (building block 3). **Return:** a rare stag on a misty ridge. **Pause:** a slow fall of leaves past the glass.
- **Sounds:** ready: `tawny_owl`, `wind`, `rain_leaves`. New: rustling leaves, a leaf gust.

---

## More Opportunities

- **A fantasy route map.** The route map window (`route_map.gd`, `env_route_map.gdshader`) is something people look straight at. Per journey: a palette (parchment, night-blue, chart green), hand-lettered invented station names, a flourish in the margin (a sea serpent, a compass rose). Palette and labels only; the map's geometry is the bake's.
- **Tunnel interiors.** The tunnel has its own shader (`env_hillroad_tunnel.gdshader`): a glow-worm ceiling, a crystal vein, a lava tube's glow, not black. The Hope Valley line's long tunnels (the real Totley is 5.7 km, some three minutes; to check in `hope.hill`) are otherwise minutes of nothing.
- **The film colours the world.** `film.colour` and `film.quiet` exist (the sky's aurora is already meant to bind to `film.quiet`). Lanterns and glowing plants drift toward the film's colour over 30 s or more; the aurora swells in quiet scenes.
- **Cabin accents per journey.** The touring coach's toe strips turn blue for a film (`m1_grand_tour.gd`, `BUS_TOE_FILM`). Made a room parameter, a journey sets its own: lantern gold, spore cyan, lava orange, frost white.
- **Tellings, not time of day.** In place of the generic Time of day setting, two or three named variants per journey (Lantern Sea: "New moon", "Festival night"; Cloud-Sea: "Dawn", "Moonrise"). They also give run three onwards something new (see "Journeys loop").
- **Cabins.** The nearest thing to the eye is the cabin: the saloon and the sleeper in the journey's trim (brass and mahogany for the Clockwork Express, pale ash and white for the Rim Road), and one small thing on the table (a lantern, a snow globe) that answers the world outside.

---

## Full World Catalogue (24 Ideas)

*(Each entry gives the bake to try first and, where it would be better later, a real skeleton that needs `tools/hill_route` and a credit in `app/environments/CREDITS.md`.)*

### Biomes & High Fantasy

1. **The Lantern Sea Express** *(Rail — coastal sea wall & causeways)* — *See Quick Prototype #1.* Later skeletons: Rømø / Sylt causeway (Germany) or Venice lagoon causeway.
2. **Cloud-Sea Sky Railway** *(Rail — high mountain viaducts & tunnels)* — *See Quick Prototype #2.* Later skeletons: Bernina Pass line (Switzerland) or Flåm valley line (Norway).
3. **The Glass Fjord & Aurora Line** *(Rail — deep coastal fjords)*
   - **Try first on:** `cambrian`. **Later:** Ofoten line (Narvik–Kiruna) or Rauma line (Norway).
   - **Look & moment:** Perpetual arctic twilight with vivid `aurora` tinting the carriage ceiling, oversized pale-blue ringed moon, obsidian cliffs veined with ice, frost-crystal pines, `ice_creak` + `wind`; emerging from rock galleries straight into an aurora curtain bloom. The aurora bound to `film.quiet`.
4. **The Amber Autumn Valley** *(Rail or Road — wooded river gorge)* — *See Quick Prototype #5.* Later skeletons: West Highland line (Scotland) or Black Forest line (Germany).
5. **The Giant's Meadow** *(Road — rolling country lane)*
   - **Try first on:** `fosse` or `moors`.
   - **Look & technical note:** Macro-scale world of 30-metre dandelions, clover, buttercups, and toadstool canopies with golden pollen motes. **Requires real 3D meshes (or high-res tiled bark/petal materials), not 1024/1536 px cards**, which would look blurry at 30 m scale.
   - **Moment:** a dandelion clock lets go as the car passes under it, its seeds drifting across the road in the low sun.
6. **The Sunken Forest / Coral Highway** *(Road — carved coastal cliff road)*
   - **Try first on:** `exmoor`. **Later:** Amalfi Coast (Italy) or Chapman's Peak Drive (South Africa).
   - **Look & moment:** Abyssal teal caustic sky/haze, glass-smooth seabed shelf, glowing kelp forests and coral spires, slow distant manta rays and jellyfish, `deep_hum`, `bubbles`, and a rare `whale` call across the abyss (outside the film).

### Volcanic, Desert & Ancient Worlds

7. **The Obsidian Caldera Line** *(Rail — volcanic highlands & tunnels)*
   - **Try first on:** `settle` or, as a road, `snake` / `hartside`. **Later:** Mount Etna's circum-volcanic line (Sicily) or the Aso / Hisatsu lines (Kyushu).
   - **Look & moment:** Charcoal basalt terrain, glowing magma channels (emissive cracks in the water shader), rising ember sparks, fumarole mist, dark-iron bridges; crossing a lava gorge viaduct (`journey.bridge`) bathes the cabin walls in warm orange glow. A tunnel here is a lava tube.
8. **The Red Canyon Express** *(Rail — deep river gorge)*
   - **Try first on:** `conwy` or `wye` (road). **Later:** Glenwood Canyon (Colorado) or Copper Canyon (Mexico).
   - **Look & moment:** Terracotta mesas, sandstone arches, turquoise oasis pools far below, ruined obelisks and floating sandstone shards on the rims, double-sunset afterglow, `cicadas` & `wind`. **Moment:** the sunset line climbs the canyon wall as the floor falls into shade, then the second sun sets and the stars come out at once.
9. **The Salt Flats of a Dying Star** *(Road — flat basin ringed by mountains)*
   - **Try first on:** `norfolk` or `fosse`. **Later:** US-50 Nevada basin or Salar de Uyuni (Bolivia).
   - **Look & moment:** Mirror-wet crystalline salt flats (`wet = 0.9`) reflecting an oversized crimson sun and detailed Milky Way, sparse crystal spires and ruined brass dishes on the horizon. **Moment:** the sun meets its own reflection; then the stars are below the car as well as above it.
10. **The Ancient Aqueduct Road** *(Road — sweeping mountain ridge)*
    - **Try first on:** `kirkstone`. **Later:** Transfăgărășan lower sweep (Romania) or Grossglockner approach (Austria).
    - **Look & moment:** Sun-bleached marble colonnades, cypress groves, distant aqueduct arches spanning golden valleys, warm dust motes, `cicadas` and distant bells. **Moment:** the road passes under the aqueduct and the sun's shafts through its arches sweep the cabin, the arches spaced so the sweeps come under one a second.
11. **The Petrified Jungle** *(Road — steep lush gorge)*
    - **Try first on:** `llanberis` or `wye`. **Later:** Hana Highway (Maui) or Milford Road (New Zealand).
    - **Look & moment:** Primeval giant tree ferns, ancient canopy silhouettes, glowing orchid lanterns, emerald valley mist, tropical rain on the roof (`rain_roof`) clearing into a bright mountain rainbow.

### Sci-Fi, Retro-Future & Off-World

12. **The Rim Road (Arch of Heaven)** *(Road — sweeping coastal plateau)*
    - **Try first on:** `exmoor` or `norfolk`. **Later:** Big Sur's coast road (California) or the Atlantic Ocean Road (Norway).
    - **Look & moment:** Emerald cliffs and turquoise ocean beneath a colossal lit planetary ring arching across the entire sky dome, sleek white-and-cyan relay pylons, matte-white & neon-trim oncoming cruisers; sunset glint sweeping up the sky-arch during credits.
13. **The Lunar Mare Maglev** *(Rail — cratered highland plateau)*
    - **Try first on:** `settle`, or `hartside` / `moors` as a rover's road (`rover_drive` exists). **Later:** Qinghai–Tibet plateau line or the Andean Altiplano line (Peru).
    - **Look & moment:** Crisp grey regolith with zero atmospheric haze, `space` sky with Earth hanging large overhead (`earth_detail = true`), silver twin-rail guideway, distant blinking beacons. **Moment:** **Earth revealed past a dark crater ridge** (not an Earthrise: from the Moon's surface Earth does not rise; the land uncovers it).
14. **The Martian Canyon Sleeper** *(Rail — red desert gorge & plains)*
    - **Try first on:** `heartwales` or `settle`. **Later:** Durango–Silverton canyon line (Colorado) or Pilbara line (Western Australia).
    - **Look & moment:** Rusty ochre terrain, butterscotch dusk sky with a small blue-haloed sunset (`sun_disc` + `afterglow`), weathered habitat domes and solar arrays, low `wind` outside the sleeping car. **Moment:** a dust devil far off across the plain; after dark, Earth as the evening star.
15. **Neon Rain Express** *(Rail — dense urban + coastal viaducts)*
    - **Try first on:** `hope` (urban ends, wires, long tunnels).
    - **Look & moment:** Permanent midnight rainstorm (`wet = 1.0`), rain-slicked dark towers laced with glowing cyan/magenta/amber window grids and abstract geometric signs (no real brands); passing towers paint slow shifts of coloured light across the carriage (within the photosensitivity ceiling: washes, not flashes). The long tunnels lined with light strips.
16. **Bioluminescent Exoplanet Drive** *(Road — mountain forest pass)* — *See Quick Prototype #4.* Later skeletons: Blue Ridge Parkway (USA) or North Coast 500 (Scotland).
17. **Solarpunk Wind-Valley Express** *(Rail — sunny rolling dales & viaducts)*
    - **Try first on:** `settle` or `heartwales`.
    - **Look & moment:** Sunlit terraced white eco-villages with glass roofs and hanging gardens, slender cream wind turbines along every ridge, poppy & lavender meadows, sparkling streams. **Moment:** a gust crosses the valley as a visible wave, through the grass and then the turbines one after another (from `hill_journey_pos`).

### Whimsical, Cozy & Storybook Worlds

18. **The Midnight Clockwork Express** *(Rail — alpine tunnels & stone viaducts)*
    - **Try first on:** `settle` with `rail_sleeper`. **Later:** Semmering mountain line (Austria).
    - **Look & moment:** Warm brass-and-mahogany storybook night, amber gas-lantern stations, giant brass astrolabes and silhouette clockwork towers on distant ridges, golden sparks drifting past the sleeper's windows, a chime across the valley at intermission (`giant_clock`, `grand_clock` exist).
19. **The Sakura Blossom Line** *(Rail — river valleys & hillside villages)* — *See Quick Prototype #3.* Later skeletons: Sagano valley or Tadami river line (Japan).
20. **The Winter Glass Kingdom** *(Rail — snowbound mountain pass)*
    - **Try first on:** `settle`, or `hartside` as a road. **Later:** Bergen mountain line (Finse plateau, Norway).
    - **Look & moment:** Diamond-glittering snow (`snow = 1.0`), mirror-ice lakes, translucent ice spires and frosted pines, soft snow past warm glowing carriage windows, northern lights overhead. **Moment:** on pause, **frost ferns creep across the window** from its corners (a frost mode of the rain pane); on resume they melt away.
21. **The Mushroom Hollow Road** *(Road — winding wooded valley)*
    - **Try first on:** `newforest` or `wye`.
    - **Look & moment:** Twilight moss carpet, glowing turquoise and amber mushroom groves, gnarled glowing willow roots, mist pooling low on the tarmac, `tawny_owl` & `crickets`; headlights waking pools of bioluminescent spores (the Exoplanet Drive's wake, warmer and shorter).
22. **The Paper-Lantern Mountain Pass** *(Road — terraced mountain pass)*
    - **Try first on:** `kirkstone` or `hartside`. **Later:** Hakone / Irohazaka (Japan) or Trollstigen's gentler lower sweep (Norway).
    - **Look & moment:** Misty night mountain road marked on every bend by warm glowing stone lanterns and floating crimson/gold paper lanterns instead of metal chevrons (the chevron MultiMesh's places, another mesh), dark cedar silhouettes, soft mountain rain, and trigger-released sky lanterns (see "Something to touch").
23. **The Starlight Archipelago Causeway** *(Road — island-hopping bridges)*
    - **Try first on:** `norfolk` or `exmoor`. **Later:** Florida Keys causeway or Lofoten E10 (Norway).
    - **Look & moment:** Bioluminescent sea glowing electric blue along shoreline ripples, low bridges lit by floating star-orbs, a deep Milky Way sky. **Moment:** the meteor shower (`meteors`) peaks at the credits, each streak mirrored in the water.
24. **The Sky-Whale Canyon** *(Rail — sweeping highland valley)*
    - **Try first on:** `settle` or `heartwales`. **Later:** Oberalp / Rhine Gorge mountain line (Switzerland).
    - **Look & moment:** Golden-violet twilight over misty emerald gorges, mossy cliff shrines, and a rare once-per-journey sighting of enormous translucent sky-whales gliding silently high above the valley, with a distant reverberant `whale` call on a viaduct (outside the film, or ducked).
