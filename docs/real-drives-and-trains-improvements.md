# Real Drives & Real Train Rides — Visual, Shader, Feature & Performance Review

*Reviewed against `HEAD` (`51f994c`), covering all 11 Real Drives (`m1_grand_tour` on `roadway.gd` plus the 10 `hillroad.gd` routes) and all 7 Real Train Rides (`settle_carlisle`, `hope_valley`, `dawlish_sea_wall`, `cambrian_coast`, `conwy_valley`, `durham_berwick`, `night_train_evermere`), targeting Steam Frame (Snapdragon 8 Gen 3 / Adreno 750 Turnip, Godot 4.7 Mobile renderer, 2160×2160 per eye, `msaa_3d = 0`).*

---

## Context & Strengths

The underlying architecture is already very strong for standalone VR:

- **Stationary seat + rigid world transform with rebasing** (`roadway.gd` & `hillroad.gd`) keeps VR comfort solid and floating-point precision tight near the viewer.
- **Custom unshaded outdoor lighting** (`env_outdoor.gdshaderinc`, `env_roadway_light.gdshaderinc`, `env_hillroad_light.gdshaderinc`) avoids Godot's multi-pass `DirectionalLight3D` cost on Adreno.
- **Crossed-quad to camera-facing billboard morph** (`env_hillroad_card.gdshaderinc`) and **tunnel carriage-window light patches** (`env_hillroad_tunnel.gdshader`) are clever, low-cost VR solutions.

Below are the highest-leverage improvements across visuals, shaders, features, and Steam Frame performance.

---

## 1. Visual Upgrades

### 1.1 Dedicated Water for Coasts, Estuaries, and Lakes
In `app/scripts/env/systems/hillroad.gd`, `_mat_water` currently reuses `app/shaders/env_hillroad_land.gdshader` with `flat_mix = 1.0`. This renders the sea and lakes on **Dawlish Sea Wall, Cambrian Coast, Exmoor Coast, North Norfolk, Durham–Berwick, Kirkstone (Ullswater), Llanberis, and Snake Pass (Ladybower)** as flat, matte, unrippled polygons.

- **Recommendation:** Replace `_mat_water` with a dedicated unshaded water shader (`env_hillroad_water.gdshader`) featuring Fresnel sky reflection, distance-damped scrolling ripple normals, a directional sun/moon glitter streak, and subtle shoreline foam/shallow-water tinting. On Dawlish and Cambrian in particular, this will transform the entire atmosphere.

### 1.2 Bring Hillroad Paving & Headlights Up to M1 `roadway` Quality
Compared with `app/shaders/env_roadway_road.gdshader` and `app/shaders/env_roadway_light.gdshaderinc`, `app/shaders/env_hillroad_road.gdshader` and `app/shaders/env_hillroad_light.gdshaderinc` have several noticeable rough edges:

- **Aliased road markings:** Edge and centre lines use hard `step()` calls, which stair-step and crawl in VR at `msaa_3d = 0`. Replace with `fwidth()`-filtered smoothsteps (`smoothstep(half_w + fw, half_w - fw, abs(...))`).
- **Flat wet tarmac:** Wetness adds only a flat `sky_colour * (0.12 * wet)` term instead of Fresnel grazing sky/sun reflections and darker, polished wheel tracks like `env_roadway_road.gdshader`.
- **Single centred headlight:** `hill_beams()` is a single cyclops cone at `beam_at` with no retroreflection. Porting `roadway`'s twin asymmetric UK dipped beams (raised on the nearside) plus retroreflection on road markings, snow poles, and verge markers will make night and dusk hill drives far more authentic.

### 1.3 Fix M1 Verge Grass Bug (`env_roadway_land.gdshader`)
In `app/shaders/env_roadway_land.gdshader` (lines 278–281):

```glsl
if (custom0.a < 30.0) {
    // The mown strip by the road.
    grass = mix(grass, vec3(0.33, 0.44, 0.19), 1.0 - smoothstep(0.0, 4.0, custom0.a - 0.0) * 0.0);
}
```

Because of `* 0.0`, the mix factor is always `1.0`, wiping out all procedural tussock noise and turning the entire verge within 30 m of the motorway centreline into a uniform flat green. Fixing the blend expression (and computing distance from the paving edge rather than `0.0`) restores near-field verge texture immediately.

### 1.4 Grounding Objects Without Real-Time Shadows
Running `shadows_disabled` is the right performance call for Adreno, but in bright daylight vehicles, houses, walls, and passing trains can look slightly detached from the ground:

- **Vehicle & passing-train contact shadows:** Add a single cheap dark quad (`depth_draw_never`, soft radial falloff) hugging the tarmac/ballast beneath each vehicle in `app/scripts/env/systems/roadway/traffic.gd` and `app/scripts/env/systems/hillroad_traffic.gd`, and under the passing train carriages in `app/scripts/env/systems/hillroad_rail.gd`.
- **Cheap base ambient occlusion:** Darken the bottom ~0.35 m of dry-stone walls (`env_hillroad_wall.gdshader`), house foundations (`env_hillroad_house.gdshader`), platform risers, and viaduct piers in the fragment shader (`smoothstep(0.0, 0.35, UV.y)`).
- **Enable the Sun disc already in `env_sky.gdshader`:** `app/shaders/env_sky.gdshader` already implements `sun_disc` + `sun_altitude` with a soft corona, but neither `hillroad.gd` nor `roadway.gd` enables it in `_send_look()`. Enabling it for clear/morning/golden drives ties sky lighting, terrain shading, and wet specular highlights together.

### 1.5 Passing Train & Tunnel/Night Window Reflections
- **Passing train (`hillroad_rail.gd` `_build_passer()`):** Currently four identical rectangular boxes with no cab front, no headlights/tail lights, no bogies, and no pantograph under overhead wires, and carriages pop invisible at tunnel mouths (`mi.visible = day[...] > 0.3`). Add a sloped cab nose on the leading/trailing cars, glowing headlights & red tail lights (with halo quads), a livery stripe, and a per-car `daylight` parameter so trains smoothly enter tunnels instead of vanishing.
- **Carriage window reflections at night & in tunnels:** When `journey.daylight` drops (night or inside Blea Moor / Totley / Cowburn tunnels), real train windows become faint mirrors of the warm interior. Adding a lightweight reflection pass on carriage panes (warm interior gradient + Fresnel, scaled by `1.0 - daylight`, skipped in daylight) makes tunnels and night rides feel much more convincing and cozy.

---

## 2. Shaders to Build or Upgrade

| Shader | Target Files | What It Adds |
|---|---|---|
| **Coastal & Lake Water** | New `env_hillroad_water.gdshader` | Unshaded, `cull_back`, no screen-copy; two distance-damped scrolling ripple normals, Fresnel sky/horizon reflection, directional sun/moon glitter streak, subtle shore foam & shallow tint. |
| **Aerial Perspective + Valley Height Fog** | `env_hillroad_light.gdshaderinc`, `env_roadway_light.gdshaderinc` | Sun-aligned Mie in-scattering (warming haze toward `sun_dir`) plus low-altitude valley mist below ridge/road height — huge depth boost on Kirkstone, Snake Pass, Settle–Carlisle, Conwy Valley, and Evermere (~4 extra ALU ops). |
| **Tarmac Puddles & Rain Ripples** | `env_roadway_road.gdshader`, `env_hillroad_road.gdshader` | Low-frequency world-space puddle mask modulated by `wet` (`roughness -> 0` sharp sky/streetlamp mirror in puddles, matte-damp elsewhere) with subtle expanding rain-ripple rings when `rain > 0.2`. |
| **3D Crown Lighting on Foliage Cards** | `env_hillroad_card.gdshaderinc` | Replace the fixed `vec3(0.0, 0.9, 0.0)` normal with a synthesized cylindrical/spherical normal across `(UV.x - 0.5, 0.6 - UV.y)` + subtle backlit sun rim translucency (`pow(max(dot(-view, sun_dir), 0.0), 4.0)`), giving 2D tree/bush cards convincing 3D volume at golden hour. |
| **Tunnel Wet-Brick Specular** | `env_hillroad_tunnel.gdshader` | Reuse the existing `damp` streak mask to add grazing wet highlights from the moving carriage window light patches (`cabin`) as they glide along the brick bore. |
| **Derivative-Filtered Masonry & Sleepers** | `env_hillroad_track.gdshader`, `env_hillroad_house.gdshader`, `env_hillroad_wall.gdshader` | Replace sharp `step()` patterns (sleepers, platform safety lines, brick courses, cladding ribs, mullions) with `fwidth()`-filtered smoothsteps to eliminate VR moiré at `msaa_3d = 0`. |
| **Oncoming Headlight Pools (Night)** | `env_roadway_road.gdshader`, `env_hillroad_road.gdshader` | Pass the nearest 4–6 oncoming vehicles' positions (`uniform vec4 oncoming_pos[6]`, gated by `head > 0.1`) so passing cars sweep bright pools and wet reflections across the asphalt as they approach. |

---

## 3. Features & Immersion to Add

### 3.1 Render Already-Baked Level Crossings (Zero Re-Bake Needed)
`tools/hill_route/Program.cs` already extracts and writes `railHead["crossings"]` into the `.hill` route files, and `hillroad_rail.gd` does not draw them yet:

| Route | Baked Level Crossings |
|---|---:|
| `cambrian` | 82 |
| `berwick` | 61 |
| `conwy` | 28 |
| `heartwales` | 14 |
| `dawlish` | 9 |
| `hope` | 4 |

Rendering timber/concrete deck planks across the rails, red-and-white barriers, flashing amber/red wig-wag lamps, a short road stub, and an occasional waiting car from `VehicleLibrary` unlocks nearly 200 real-world railway features immediately.

### 3.2 Railway-Specific Immersion
- **Visible leading/trailing carriages of your own train:** Instance 2–3 exterior carriages ahead and behind the viewer along `_pt(s ± k * 23.0)` so looking out the window on curved viaducts and coastal walls (Ribblehead, Dawlish, Barmouth, Conwy) shows your own train curving through the landscape.
- **Railway-aware Route Map (`app/scripts/env/systems/route_map.gd`):**
  - Currently displays generic OSM `places()` on railways too, rather than actual stations.
  - On **Night Train to Evermere**, `places()` shows raw OSM town names (`Llandovery`, `Llandrindod`) instead of the profile's `station_names` (`Lanternwick`, `Evermere`).
  - Add a railway mode showing calling vs. passing stations, next stop + ETA / dwell countdown, tunnel/viaduct markers, profile `station_names`, and click-a-station jump support.
- **Dynamic railway signals:** Flip signals to red after the train passes them, and show yellow approaching a calling station (clearing to green shortly before departure).
- **Bridge & station variety:** Add steel truss/girder bridges for major estuary/river crossings (Barmouth, Newcastle), support skewed road overbridges (baking OSM crossing angles into `over`), and add a subtle amber LED departure board or rural hanging lantern at stations.
- **Subtle rail-joint suspension impulse:** Tie `hillroad_rail.gd`'s exact axle-over-joint timing (`knocks`) to a tiny damped vertical/roll micro-jolt or subtle table-lamp sway (scaled by `comfort.motion`, zero at high comfort).

### 3.3 Real Drives Immersion
- **Enable Touring Coach cabin on M1 Grand Tour:** `roadway.gd` currently hardcodes `SEAT_OVER_ROAD = 0.32`. Exposing `ride_height` and `lamps_ahead` parameters (matching `hillroad.gd`) unlocks the panoramic `tour_bus` lounge for the M1.
- **Hillroad signage & roadside cues:** Procedural UK bend chevron boards (`>>>`) where `abs(_kappa[i])` exceeds a threshold, reflective verge marker posts, cattle grids at `wall_below` moorland transitions, and milestones improve speed perception and night readability.
- **Speed-coupled windscreen rain (`env_gt_windscreen.gdshader`):** Beads currently fall straight down even at 70 mph (`g.y += time_sec * speed`). Coupling drop speed and upward/outward airstream streak direction to `speed_mph()` makes velocity felt in rain, and boosting bead specular at night near headlights/streetlamps adds rich rainy-night bokeh without a screen copy.
- **Subtle environmental life:** Distant soaring seabirds/gulls (1-draw MultiMesh flock) on coastal routes (Dawlish, Exmoor, Norfolk, Cambrian), and faint firefly/spore motes on Enchanted Forest and Night Train to Evermere.

---

## 4. Performance Improvements (Steam Frame / Adreno 750 / Turnip)

### 4.1 Convert the 111 Hillroad Card PNGs to Pre-Mipped ASTC `.mtex` (Top Perf Win)
- `app/environments/flora/cards/*.png` currently takes **170.5 MB on disk** as uncompressed-at-runtime PNGs.
- In `hillroad.gd` `_load_tree_pictures()`, each tree PNG is decoded on CPU, converted to `RGBA8`, cubic-resized to **`1536×1536`**, and mipmapped on CPU. That consumes **~12.6 MB of uncompressed VRAM per tree species** (~90–140 MB per route for the tree `Texture2DArray` alone, plus all ground-cover cards), hurting Adreno texture cache hit rates and causing multi-second card pop-in on room load.
- **Fix:** Reuse the existing ASTC `.mtex` pipeline (`tools/flora/flora_pack.cpp`) to pre-pack cards as **ASTC 6×6 (or 4×4)** with pre-generated **alpha-coverage-preserving mipmaps** (1024×1024 for trees, 512×512 for ground cover). Expect **~6–10× less VRAM & bandwidth**, ~8–10× smaller disk footprint, and instant load without CPU resize/mipmap stalls.

### 4.2 Split Ruins Out of `env_hillroad_house.gdshader` to Restore Early-Z / LRZ
- `app/shaders/env_hillroad_house.gdshader` enables `depth_prepass_alpha`, `cull_disabled`, and `discard` solely for the `ruins` branch (`UV2.x > 1.5`).
- On Adreno 750, `discard` disables LRZ / early-Z culling and `depth_prepass_alpha` submits every building twice — including **17,245 buildings on `berwick`** and **11,954 on `hope`**.
- **Fix:** Move ruins to a separate `env_hillroad_ruin.gdshader` material, and make standard houses opaque with `cull_back`, no `discard`, and no `depth_prepass_alpha`.

### 4.3 Pool Hillroad Ground-Cover Cards into a `Texture2DArray`
- Trees already use a single `Texture2DArray` (`TREES_KEY`), but ground-cover cards in `_add_cards()` create **one `MultiMeshInstance3D` per species per 400 m strip** (~15–20 species × ~6 active strips = **90–120 draw calls**).
- Packing active low-plant cards into a `Texture2DArray` (passing per-layer width, height, sway, solid, and glow in a small uniform table indexed by `INSTANCE_CUSTOM.a`) collapses those 90–120 draws down to **1 draw per strip** (or **1 pooled draw total**).

### 4.4 Stream & Distance-Cull Long Routes (`berwick`, `cambrian`, `hope`)
- `hillroad.gd` builds all near terrain tiles (`_build_near`), all road/track chunks (`_build_strip` / `_rail.build()`), all lineside/wire chunks, all bridges, all overbridges, and all stations for the **entire route** synchronously on the main thread during `setup()`, and `_add()` never sets `visibility_range_end`.
- On `berwick` (131.9 km), this leaves ~1,000+ persistent `MeshInstance3D` nodes in `_chunks` (repositioned on every 1.2 km rebase and frustum-culled every frame), plus a monolithic `_plan_houses()` pass over 17,245 buildings.
- **Fix:**
  - Set `visibility_range_end` on `Track_*`, `Road_*`, `Near_*`, `Over_*` (~2.0–3.5 km) and `Lineside_*` / `Wires_*` (~800–1200 m).
  - Lazy-build track, near terrain, rail furniture, and house chunks beyond ~3 km on the worker thread (extending the existing `_far_later` pattern), nearest-first.
  - Fix `_name_board()` in `hillroad_rail.gd`: currently allocates a brand-new `StandardMaterial3D` and 3 `BoxMesh`es per board (~160 unshared materials on Cambrian's 27 stations). Merge board geometry & posts into the station's `Surf` mesh with shared materials (or atlas station names so they also take haze and night/tunnel lighting).

### 4.5 Shader & Per-Frame CPU Optimizations
- **Reduce negative mip bias on cards:** `env_hillroad_card.gdshaderinc` uses `-1.0` bias for low plants and `-0.5` for trees, which thrashes Adreno's texture cache and causes alpha-cutout shimmer at `msaa_3d = 0`. Use `0.0` (or `-0.25` max) combined with alpha-preserving mipmaps in the offline packer.
- **Early-out `hill_beams()` when headlights are off:** Add `if (head <= 0.001) return vec3(0.0);` in `env_hillroad_light.gdshaderinc` so daylight drives and all railways (where `headlights = 0.0`) skip headlight math on every terrain, card, tree, wall, track, and house pixel.
- **Move `hillroad` lighting uniforms to `global uniform`s:** `hillroad.gd` currently updates `room_inv` on every `_lit` material (~20–35 materials) every single frame even though `_root` doesn't move, and pushes 11 uniforms per material in `_send_look()`. Global uniforms eliminate this churn completely.
- **Skip unused `Planter` work in `hillroad.gd`:** Since all 17 `hillroad` routes use cards (`_plant_chunks` is empty), skip `_planter.update()` and `_stream_plants()` when empty, keeping only the global outdoor-light uniform update needed by `HillTraffic`.
- **Cut alpha-cutout overdraw:**
  - In `app/shaders/env_flora_impostor.gdshader`, place an explicit `if (alpha < 0.5) discard;` immediately after sampling `albedo_atlas` so empty quad pixels are guaranteed to skip `textureGrad(normal_atlas, ...)`, seasonal colour math, and `env_outdoor_lit()`.
  - Trim transparent margins on hillroad cards (tight bounding UV crop or 6-vertex octagon mesh per card) to eliminate 35–55% of wasted transparent fragment work.
- **Eye-tracked foveation:** `app/project.godot` currently has `openxr/foveation_level=0` and `foveation_eye_tracked=false`. Once stable on Steam Frame, Real Drives and Train Rides are ideal candidates because peripheral foliage and terrain dominate fragment cost while the viewer looks at the cinema screen or straight ahead.

---

## 5. Recommended Priority Roadmap

### Phase 1 — Quick, High-Confidence Wins
1. Fix the `* 0.0` verge grass bug in `env_roadway_land.gdshader`.
2. Split ruins out of `env_hillroad_house.gdshader` to restore opaque `cull_back` + early-Z/LRZ for all regular buildings.
3. Add `if (head <= 0.001)` early-out in `env_hillroad_light.gdshaderinc`, explicit early `discard` before `normal_atlas` in `env_flora_impostor.gdshader`, and `visibility_range_end` on hillroad/rail chunks.
4. Enable `sun_disc` + `sun_altitude` in `env_sky.gdshader` from `hillroad.gd` and `roadway.gd`.

### Phase 2 — Highest Visual & Immersion Impact
1. Build `env_hillroad_water.gdshader` for all coastal routes and lakes.
2. Upgrade `env_hillroad_road.gdshader` (`fwidth` anti-aliased lines, Fresnel wet sheen, twin asymmetric dipped beams) and add 3D crown normal lighting to `env_hillroad_card.gdshaderinc`.
3. Render the already-baked railway level crossings, upgrade the passing train (cab, lights, smooth tunnel entry), and add subtle night/tunnel carriage window reflections.
4. Make `route_map.gd` railway-aware (stations, calling points, next stop/ETA, Evermere `station_names`) and expose `ride_height` in `roadway.gd` for the M1 Touring Coach.

### Phase 3 — Major Steam Frame Performance & Scale Upgrades
1. Convert the 170.5 MB of card PNGs to pre-mipped ASTC `.mtex` with alpha-coverage-preserving mipmaps.
2. Pack hillroad ground-cover cards into a `Texture2DArray` (matching trees) and move `hillroad` lighting uniforms to `global uniform`s.
3. Stream near terrain, track/road chunks, rail furniture, and house cells on long routes (`berwick`, `cambrian`, `hope`) and share/merge station name-board geometry.
