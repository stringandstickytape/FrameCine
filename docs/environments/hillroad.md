# The hill road system and the route map

Part of the environments engine: [`docs/environments.md`](../environments.md) has the design and says where each part is.

`app/scripts/env/systems/hillroad.gd`, kind `journey` (`moves_viewer: false`): a real road over real land, the car
driving along it. Ten rooms use it, each a different road (below). In a room the system's id is `motorway`, as the
M1's is: the cabin kit asks for that id for the speed, the rain and the wipers.

`app/scripts/env/systems/route_map.gd`, kind `screen`: a small lit map of the road in the cabin with the car's place
on it. It works with this system and with `roadway` (the M1).

## The idea

One baked file a route (`app/environments/routes/<route>.hill`, made by `tools/hill_route`) holds the road's line every
5 m, the land round it at two grains (10 m within 130 m of the road, 60 m beyond, to 6 km), the land's colour, the
map's land cover (wood, heath, meadow, rock, scrub, built ground), the lakes, the places along the way and the map's
buildings within 260 m of the road. The viewer's seat stays at the room's origin; the land moves and turns under the
car as one rigid transform (as `roadway.gd`), rebased every 1.2 km.

Everything that grows is a **card**: one picture of a plant, a tree or a stone thing (from an image model, with a
transparent background: `tools/flora/generate_card.py`, `tools/flora/finish_card.py`) on two crossed quads. From 25 m
to 40 m off (70 m to 130 m for a tree) the second quad narrows to nothing and the first turns about the plant's own
upright to face the eye, so far plants are one quad each and nothing is seen to change. Ground cover thins with
distance (one in five by 380 m, the ones that stay drawn larger). All the trees of a route are layers of one array of
pictures, so a wood of many kinds is one draw.

## The routes

| Route | Room | The road | Its character |
|---|---|---|---|
| `kirkstone` | Kirkstone Pass | The Struggle from Ambleside, the A592 to Ullswater, 14.6 km | steep and twisting: bracken fell, dry-stone walls, the lake |
| `snake` | Snake Pass | the A57 from Glossop to Ladybower, 21.6 km | peat moor, heather and moor grass, spruce and larch plantations, a causeway over the reservoir |
| `fosse` | Garden Drive | the Fosse Way (A429) from Stow-on-the-Wold to Cirencester, 26.7 km | a real road's line and heights, long and easy, through an invented garden: flower borders, roses, lavender, blossom trees, ivy on honey stone, ruins, urns |
| `exmoor` | Exmoor Coast | the A39 from the top of Porlock Hill to Lynmouth, 15 km | gorse and heather above sea cliffs; the sea |
| `moors` | North York Moors | the A169 from Pickering to Sleights, 25.5 km | open moor, the heather in flower |
| `llanberis` | Llanberis Pass | the A4086 from Capel Curig to Llanberis, 17 km | rock, scree and boulders, slate walls, the lakes |
| `hartside` | Hartside in Snow | the A686 from Melmerby over Hartside to Alston, 17 km | deep winter: snow lying on the land, the walls and the roofs, the road ploughed, bare and snow-laden trees, snow poles, falling snow for rain |
| `norfolk` | North Norfolk Coast | the A149 from Brancaster to Cley, 30 km | flat land and a great sky: salt marsh and reed beds to seaward, barley and poppies inland, flint villages, pines, a windmill now and then |
| `wye` | Enchanted Forest | the A466 up the Wye Valley from St Arvans to Monmouth, 21 km | a real road's line and heights through an invented forest at an endless dusk: immense old trees, mushrooms as tall as trees, plants that shine with their own light, standing stones, ruins |
| `newforest` | New Forest Drives | the Bolderwood and Rhinefield ornamental drives to Brockenhurst, 12.5 km | old beeches and oaks, tall redwoods and Douglas firs, rhododendrons, bluebells, heath; no walls |

What differs from road to road is one table, `app/scripts/env/systems/hillroad_profiles.gd` (its header lists the
keys): where the drive begins, the paving's width, a sea, where walls stand and their stone and ivy, what grows on the
verge, the bank, the open ground and under trees, which trees, the houses' stone and roofs, and the things that stand
about (urns, a sundial, a broken column, ruins). Three keys make a whole look: `snow` (snow lying on the land but
its steepest slopes, on the walls' caps and the roofs, ploughed to the road's edges; the room's weather system then
drops snow for rain), `marsh_below` with `marsh` (low ground by the sea grows its own table), and `fill` with
`twilight` (a light the land always has and the sky's own colours at dusk, for a forest that is never black).

A card named in `GLOW` (`hillroad.gd`) shines with its own light after dark: the bright parts of its picture are
added to what the sun and sky give it, not by day. A tree's glow rides with it in the tree array.

## What is drawn

- **The land:** the far grid in chunks and the near tiles, lit by the sun and sky in the land's own frame, hazed with
  distance; its colour the baked one deepened by the land cover. The land more than 4.5 km from where the drive begins
  is meshed by the worker, so the room opens quickly.
- **The road:** paving with its lines, a verge either side to the land 16 m out, dry-stone walls below a height the
  profile gives. Where the line crosses water the bake lifts the road 4.5 m over it on a causeway with 4 % ramps.
- **Water:** the lakes as flat sheets at their own level; a sea for a coast.
- **Plants:** on the verge, on the bank beyond the wall, over the open ground to 340 m either side, under the map's
  woods if the profile has a woodland floor, and trees by the road, in the fields and in the map's woods to 900 m.
  Nothing is planted on water, in a house or on the road.
- **Houses:** each of the map's buildings as a box with a pitched roof and a chimney, its stone, windows, doors and
  slates drawn in the shader; some windows are lit after dark. A profile's **ruins** are the same boxes without roofs,
  their tops broken and their windows open pointed arches, ivy climbing them.
- **Light and weather:** time of day, weather and season as the M1 has them, the car's dipped beams, wet tarmac, a
  storm's sheet lightning (a slow swell, never a flash).

## Streaming

A stretch of 400 m of road is planted when the car comes within 1150 m of its middle and let go beyond 1500 m, on a
worker thread, nearest first; the woods, the houses and the far land are one piece of work each for the whole road.
So a 27 km road costs what a short one does, and the room's counts in the checks are of about 2.5 km of road.

A profile's `spacing` keeps low plants apart (none nearer another than that share of the two cards' widths added):
the garden has it, so its borders are plants side by side and not stacks of the same pixels; without it plants are
set by chance alone, thick and overlapping, as bracken grows.

## The drive and comfort

The car slows for the bends ahead in time (never more than the Cornering speed setting across, 2 m/s2 by default),
its body follows the road's heading with a damped spring, and Follow the hill sets how much of the road's slope the
cabin takes. Speed, cornering and tilt are room settings; the Motion comfort setting scales the speed. At an end of
the road the car is turned round (a cut) and drives back.

## The cabins

The room's **Cabin** setting chooses what the viewer rides in: the M1's 2004 grand tourer, its modern saloon, or
the lounge of a touring coach (`tools/gt_blender/tour_bus.py`, `environments/m1_grand_tour/tour_bus_interior.glb`).
The coach is a body of its own: 2.44 m wide inside and 8 m long, its deck 1.2 m over the road, glass all round and
none of it tinted. The viewer sits in the middle of the rear sofa of a U-shaped lounge with a low table; a 1.52 m
screen hangs across the coach 2.6 m ahead; beyond it are a dinette, a galley and the driver's place under a tall
windscreen. The film's speakers are modelled in it and the film's channels stand on them (the document's `acoustics.by_setting`,
`docs/environments/sound.md`). So the same setting, through a map in the room's document, also chooses the cabin builder's size and
screen, the weather's rain glass and the boxes the rain falls through, the route map's place (on the table) and
the road system's `ride_height` and `lamps_ahead`. The Cabin trim setting colours the sofas and the woodwork as it
does the cars' seats. The M1 room does not have the coach yet (its road system has its own seat height).

## The route map

A panel between the front seats, below the film: the land's relief and lakes drawn once from the road system's own
data, north at the top; the road over it, the part driven in amber and the part ahead pale; the car a ringed dot that
breathes slowly; the towns and villages along the way named; two lines of words: what is next and how far, and how far
the car has come of the whole. The panel takes the road's shape (tall for a road that runs north, wide for one that
runs east) within the size the room gives. It dims to 40 % while the film plays; the room setting **Route map**
switches it off. For the M1 the places are London, Leeds and the service areas.

It is a window as the others are: while the UI is shown (X) it has a title bar, and the trigger on the bar takes hold
of it; it goes where the laser goes, the stick (held) makes it bigger or smaller and brings it nearer or further, and
**Put back** beside it returns it to the room's own place. With the UI hidden it has no bar and stays put. Where it
was left is kept for each room (`[route_map]` in the settings). Moved in front of the film, it is drawn over it.

The trigger on the map itself goes there: the car is set down at the place on the road nearest the laser (the road
system's `jump_km`), with the UI shown or hidden. A press further from the road than a tenth of the map's width does
nothing.

A road system serves it with `outline()`, `road_length()`, `current_km()`, `going_forward()`, and, where it has them,
`places()`, `waters()`, `ground(x, z)` and `land_box()`.

## Baking a route

```
dotnet run --project tools/hill_route -c Release -- <data folder> app/environments/routes/<route>.hill <route> [dry]
```

The data folder holds an OpenStreetMap extract of Great Britain, a 30 m elevation model of England and Wales and its
land-cover colours (none of it is in this repository; the header of `tools/hill_route/Program.cs` names the files).
A route is a few places in the tool's switch, joined by the shortest way along the roads; a place snaps to a named
road number where one is within 400 m. `dry` stops once the road is found and prints the roads' names, its length,
its steepest slope, its tightest bend and the places along it: check those before a full bake. Scotland is outside the
elevation model.

## Files

| File | What it is |
|---|---|
| `app/scripts/env/systems/hillroad.gd` | the system |
| `app/scripts/env/systems/hillroad_profiles.gd` | what differs from road to road |
| `app/scripts/env/systems/route_map.gd`, `app/shaders/env_route_map.gdshader` | the route map |
| `app/shaders/env_hillroad_*.gdshader`, `env_hillroad_light.gdshaderinc`, `env_hillroad_card.gdshaderinc` | land, road, wall, house, card and tree shaders and their shared light |
| `app/environments/routes/*.hill` | the baked routes (0.5 to 1.1 MB each) |
| `app/environments/flora/cards/*.png` | the cards' pictures |
| `tools/hill_route/` | the bake |
| `tools/flora/generate_card.py`, `finish_card.py` | a card's picture from an image model, cropped and cleaned |
| `app/tests/test_room_<room>.gd`, `test_route_map.gd` | the tests |

## Not done

Road signs, finer land than the 30 m model gives, bridges as bridges (a causeway stands in), and
compressed card pictures (they are PNG: about 115 MB in all).
