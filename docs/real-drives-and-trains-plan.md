# Real Drives and Real Train Rides: improvement plan

Written 2026-12-01 against `51f994c`. It follows the review in `docs/real-drives-and-trains-improvements.md` and
the two rounds of comment on it. This is a plan, not a record: nothing in it is built yet.

Status words used below:

- **checked**: the claim about the code was read in the source at `51f994c`.
- **not checked**: taken from the review as written.
- **judge on the headset**: the result is a matter of look, sound or comfort that only a worn headset settles.

## Rules that every item must keep

1. The seat does not move. The world moves past a fixed seat, and that is why the rides are comfortable. Nothing
   may jolt, sway or tilt the view. A prop inside the cabin may move.
2. No foveation. It was removed on 2026-11-23 (`docs/decisions.md` D22, revised): late frames showed flipped patches
   and it cost more GPU time than none.
3. Memory is not a constraint; the headset is the only target. Do not lower asset quality to save RAM. Load time,
   package size and frame time are fair reasons.
4. No frame rate has been measured worn for any of these rooms. Every performance figure in the review is an
   estimate. A performance item with a real risk waits for a measurement (phase 3).
5. No people, no brands, no upstream engine changes.

## Phase 1: small fixes

Each of these is small and has no dependency on the others.

### 1.1 The wheel beats at speed

Reported by the user on the headset: acceptable at low speed, like a programmed snare drum at high speed.

Cause (checked, `app/scripts/env/systems/hillroad_rail.gd` `step()`, and `tools/train_samples/make.py`):

- `train_knock.wav` is the mean of many recorded knocks, so its attack is smeared and every hit is the same sound.
- Each 18.29 m joint fires it four times: two axles 2.6 m apart, then the far bogie's two. At 125 mph the two axle
  hits are 46 ms apart and there are about 12 hits a second.
- The level rises with speed and reaches its top at 24 m/s (54 mph).
- The room's `joints` bed varies pitch by 4% only.

Plan:

- Cut several single knocks from the recording (six to eight), not their mean, and play them in rotation with a
  small level variation per hit.
- Fade the regular beat out between about 50 and 75 mph. Fast main lines are welded rail and have no joint beat.
  Above that, only an occasional irregular knock (a weld, points), at random distances.
- Raise the running sound to carry the speed where the beat fades.
- Consider a per-route setting in the profile (jointed or welded), so a branch line keeps its beat at its own top
  speed and the main line loses it sooner.

Judge on the headset: 20, 45, 90 and 125 mph on Durham to Berwick; 40 mph on the Conwy Valley.

### 1.2 The map shows real names on the fantasy line

Checked: `route_map.gd` draws `places()`, and `hillroad.gd` `places()` returns the baked town names. On Night Train
to Evermere the map shows the real Welsh towns. On a railway the map should show the line's stations, with the
profile's `station_names` applied (the same renaming `hillroad_rail.gd` `setup()` does). The fuller railway map is
item 4.5.

### 1.3 M1 verge grass

Checked: `app/shaders/env_roadway_land.gdshader` line 159 ends in `* 0.0`, so the mown-strip mix is always 1 and the
verge is one flat green within 30 m of the centre line. Fix the blend so the mown colour fades out with distance from
the paving edge and the tussock noise shows. Judge on the headset that the verge does not shimmer.

### 1.4 Road markings on the hill roads

Checked: `app/shaders/env_hillroad_road.gdshader` lines 29 and 30 use hard `step()` for the edge and centre lines.
With no MSAA they crawl. Use `fwidth()`-filtered edges. The same for sleepers, platform lines and brick courses
(`env_hillroad_track`, `_house`, `_wall`) is not checked line by line; do it where a hard `step()` draws a thin
line.

### 1.5 Headlight early-out

Checked: `hill_beams()` in `env_hillroad_light.gdshaderinc` has no early return. Return zero when the headlights are
off. The gain is probably small; it costs nothing.

### 1.6 Split the ruins out of the house shader

Checked: `app/shaders/env_hillroad_house.gdshader` has `cull_disabled` and `depth_prepass_alpha` and a `discard`
for the ruins branch only (`UV2.x > 1.5`), so every ordinary building pays for them. Give ruins their own shader and
material; make houses opaque with back-face culling. Check that no house mesh relies on two-sided faces (roof
undersides, open ends) before turning culling on.

## Phase 2: trials to judge on the headset

Each is cheap to build and may be rejected.

### 2.1 Sun disc

Checked: `sky.gd` has a `sun_disc` setting, default 0, and the shader draws a disc and corona. It is a room-file
change. Try it on one drive and one railway first. The risk is a disc that does not agree with the direction the
land is lit from; check that before doing all rooms.

### 2.2 Crown lighting on tree cards

Not checked beyond the mip lines: the review says the card normal is a fixed up vector. Trial: a rounded normal
across the card and a little light through the crown against the sun. The risk is trees that look like lit
balloons. Judge at golden hour and at noon.

### 2.3 Mip bias on cards

Checked: `env_hillroad_card.gdshaderinc` samples trees at -0.5 and low plants at -1.0. This is shimmer against blur.
Try -0.25 and 0. Best judged together with 5.2, which changes the mipmaps.

## Phase 3: measure

Worn readings, with a film playing, at each room's default speed and at its top speed:

- Frame time and dropped frames on Durham to Berwick (2.69 M line triangles, 17 thousand buildings), Cambrian Coast,
  Hope Valley, and one hill drive.
- Load time for each of those rooms from the room list to the first moving frame.
- The same after 1.6, to learn what the house split gave.

Phase 5 is ordered by these numbers. If Durham to Berwick holds its frame rate and loads in an acceptable time, 5.4
is dropped.

## Phase 4: the larger visual work

In order.

### 4.1 Water

Checked: `_mat_water` in `hillroad.gd` is the land shader with a flat colour. The sea, estuaries and lakes are matte
and still. New `env_hillroad_water.gdshader`: unshaded, no screen copy; sky reflection that strengthens at grazing
angles; two scrolling ripple layers that fade with distance; a glitter streak towards the sun or moon; a paler
shallow band at the shore. It must take the room's haze, night and weather like the land does. Rooms that gain most:
Dawlish Sea Wall, Cambrian Coast, Durham to Berwick, Exmoor Coast, North Norfolk, and the lake drives.

### 4.2 Your own train on curves

Two or three carriages ahead and behind the seat, placed along the line, so that a curve shows the train. They must
follow the tunnel light and must not be visible through the cabin walls. Check the seat's carriage does not
double with the cabin.

### 4.3 The passing train

Checked: `_build_passer()` makes plain boxes, and they are hidden by `day[...] > 0.3` at tunnel mouths. Add a cab
end to the first and last car, head and tail lights, bogies, a pantograph where the line has wires, and a per-car
light level so a train enters a tunnel and does not vanish.

### 4.4 Level crossings

Checked: the baker (`tools/hill_route/Program.cs`) writes `crossings` for every `railway=level_crossing` node within
8 m of the line; nothing draws them. Those nodes are vehicle crossings (public roads and private farm tracks), not
footpaths. Counts in the review (not checked): Cambrian 82, Berwick 61, Conwy 28, Heart of Wales 14, Dawlish 9,
Hope 4.

- Baker: record each crossing's kind (public road with barriers; private or farm) from the node's and the road's
  tags, the road's bearing, and merge nodes within about 15 m. All railways are baked again.
- Draw two kinds: a public crossing with a deck, barriers and lamps, and a short road stub; a farm crossing with
  boards and gates.
- A crossing's bell is a sound to add, quiet, as it passes.

### 4.5 A railway map

After 1.2: calling and passing stations shown differently, the next stop and the time to it, tunnels and viaducts
marked, and a station chosen with the laser to jump there.

### 4.6 Window reflections at night and in tunnels

A faint reflection of the warm cabin in the panes when the daylight falls. It is a new blended layer over every
pane, the costliest kind of pixel in VR, so it comes after the measurements and is off in daylight. Judge whether
it gets in the way of the view or of the film.

### 4.7 Signals that change

Red after the train passes; yellow on the approach to a station where the train calls; green shortly before it
leaves.

### 4.8 Hill roads at night and in the wet

- Twin dipped beams like the M1's, and markings and posts that shine back.
- Wet tarmac that reflects the sky at grazing angles, with darker wheel tracks.
- Oncoming cars light the road with one additive quad on the ground per car (not a loop in the road shader).
- Bend chevrons where the road curves sharply; verge marker posts.

### 4.9 Smaller things

- Haze that warms towards the sun, and low mist in valleys (touches every lit shader; judge on several rooms).
- A dark band at the foot of walls, houses, platforms and piers; a soft dark patch under vehicles and the passing
  train.
- A steel span for the large river and estuary bridges (Barmouth is drawn as a stone causeway today).
- The touring coach on the M1: `roadway.gd` has a fixed `SEAT_OVER_ROAD` (checked); give it a ride height.
- Windscreen rain that streaks with speed.
- Gulls on the coast routes; motes on the two enchanted rooms.
- A departure board or a lantern at stations.

## Phase 5: performance and size

Ordered by phase 3.

### 5.1 Station name boards

Not checked: the review says each board makes its own material and three meshes. Share one material and merge the
boards into the station's mesh.

### 5.2 Card pictures packed ahead of time

Checked: 111 PNGs, 171 MB, in `app/environments/flora/cards`; trees are resized to 1536 pixels and mipmapped on the
CPU at room load. Pack them ahead with the existing `.mtex` tool, with mipmaps that keep the cut-out's coverage.
The reasons are load time and package size. Start at ASTC 4x4. It goes ahead only if the trees look the same on the
headset beside the current ones.

### 5.3 Fewer draws for low plants

Not checked: the review says one draw per species per strip (90 to 120 draws). Pack the low-plant cards into one
texture array, as the trees are.

### 5.4 Long routes built as they come

Checked: only cards and houses set a visibility range; the whole line is built at setup. If phase 3 shows a
problem: set ranges on track, land and lineside chunks first (small), and only then consider building distant
chunks later on the worker thread (large, with a real risk of hitches and missing pieces).

### 5.5 Less per-frame work

- `room_inv` is set on every lit material each frame (checked). Use a global uniform.
- Skip the planter's update where a route has no planted chunks (not checked that this is every route).
- Trim the empty margins of card quads.

## Rejected

- Eye-tracked foveation (rule 2).
- Any jolt or sway of the view from the rail joints (rule 1).
- Rain ripple rings in puddles: a cost on every road pixel for a small effect.
- Oncoming headlight positions as a uniform array in the road shader: replaced by the quad in 4.8.

## Questions for reviewers

1. Is the welded-rail rule in 1.1 right for each line, or should the profile say which lines are jointed?
2. 1.6: does any house mesh rely on two-sided faces?
3. 4.1: is there a cheaper or better-looking way to do the sea without a screen copy on this GPU?
4. 4.4: which tags separate a public crossing from a farm crossing reliably in the baked data?
5. Is anything in phase 4 in the wrong order for the effort it takes?
6. What is missing: something a passenger or a driver would notice that this plan does not have?
