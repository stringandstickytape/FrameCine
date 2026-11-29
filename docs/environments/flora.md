# Flora: British roadside plants

`app/environments/flora/` holds 45 plants for the rebuilt M1 Grand Tour's world (and any room that wants a
hedge, a wood or a verge): about a dozen trees, hedge shrubs, scrub, verge grass and tall herbs, a dozen verge
flowers and the arable set. They come from the owner's own plant library (their game's
plant assets, published here by them; `app/environments/CREDITS.md`, "Flora").

## The set

| Kind | Ids |
|---|---|
| tree | `oak_a` (open-grown), `oak_b` (field oak: a second geometry), `ash`, `beech`, `birch_a`, `birch_b` (forked), `hawthorn`, `maple` (Norway maple), `sycamore`, `alder` and `willow` (both `wet_ground`), `scots_pine`, `wild_cherry` |
| hedge | `hedge_hawthorn_a`, `hedge_hawthorn_b`, `hedge_blackthorn` |
| shrub | `buddleia` (cuttings, bridges) |
| scrub | `bramble`, `bramble_patch`, `gorse`, `gorse_patch` |
| grass | `verge_grass_a`, `verge_grass_b`, `rough_grass`, `wildflower_grass` |
| herb | `tall_herb` (field-margin tall herbs), `bracken` |
| flower | `cow_parsley`, `oxeye_daisy`, `buttercup`, `dandelion`, `knapweed`, `ragwort`, `rosebay_willowherb`, `poppy`, `cowslip`, `dock`, `nettle`, `thistle` |
| crop | `crop_young`, `crop_ripe`, `rape_flowering`, `stubble`, `ley_grass` |
| litter | `woodland_floor` |

Wanted but not in the library (or not ours to publish): field maple (Norway maple stands in), elder, hazel (only a
Turkish hazel), dog rose, spruce or larch for plantations (only Scots pine and a Lawson cypress), poplar (the
library's Lombardy poplar has bark from an asset store, so it is left out, as are its radiata pine and other trees
with store textures).

Tree and hedge plants are one geometry each (two for oak and birch, two hedge hawthorns); a patch plant is one of
the library's seeded variants. Plant them with random yaw, a uniform scale of 0.8 to 1.2 and the per-instance
brightness offset for variety.

## The files

- `flora.json`: per plant `id`, `name`, `kind`, `wind` (tree, shrub, herb, grass, none), `size` [x, y, z] metres
  (the mesh's bounds), `base_y`, `slots` (one material each: role bark, twigs, leaf or flower; cut-out or not;
  its texture), `lods` (mesh file, triangles, surfaces, bounds, `max_distance`: the far end of the LOD in metres),
  `impostor` (atlas, normal atlas, mode `hemi_octa` (5 x 5 views over the hemisphere) or `elevation4` (four
  elevations from +Z), frame pixels, `size`: the square each frame shows, `center_y`, `max_distance`), `season`
  (the library's phenology: habit, bud burst, full leaf, autumn start, leaf fall start, bare as year phases, the
  spring tint and the autumn ramp), `origin` (library species and variant, how the mesh and textures were made),
  `ground_tint` and `summary_colour` (the colour of a field of it from afar), and `wet_ground` for wet-ground trees.
  Also `excluded`: plants the exporter left out, and why.
- `meshes/<id>_lod<n>.fmesh`: four LODs a plant. Little endian: `FMSH`, version 1, surface count, raw size,
  packed size, AABB min and max (f32); then the payload packed with zlib (`PackedByteArray.decompress()` with
  `COMPRESSION_DEFLATE`). Per surface: slot, vertex count, index count (u32), positions (3 f32), normals (3 f32),
  UVs (2 f32), custom (4 u8: wind weight, canopy occlusion, card random, dead-leaf flag), indices (u32). Loading
  is `to_vector3_array()` and friends: no per-vertex script.
- `textures/*.mtex`, `impostors/*.mtex`: the material library's `.mtex` (docs/materials.md) with the block size in
  its header: ASTC 4 x 4 for anything cut out by alpha (leaf, twig and flower cards; impostor colour), ASTC 8 x 8
  for opaque bark and the impostors' normals. Every mip level is in the file; the headset samples the blocks as
  they are. A GPU without ASTC (a PC, the software renderer) gets the top level decompressed and mipmaps made.
  Flag 4 says alpha is used.

A tree has no mesh LODs and no slots: it is its impostor alone (`lods` and `slots` empty; the owner, 2026-11-29:
the impostors are more than good enough in the headset), so `lod_count(id)` is 0 and `mesh(id, 0)` is its quad.

About 62 MB in all. On the headset the whole set's
textures take about 70 MB of GPU memory when every plant is loaded.

## The exporter

`tools/flora/export_flora.py --library GAME_ROOT` (or `FLORA_LIBRARY`) reads the set (`tools/flora/m1_set.json`)
and writes the folder. It needs Python 3 with Pillow 11 (it decodes the library's BC7 DDS atlases), NumPy and
SciPy, and the packer `tools/flora/make-packer.sh` builds (`~/src/flora_pack/flora_pack`, against the engine fork's
own ASTC encoder; on Windows it runs in WSL). `--only id,id` re-exports some plants and keeps the rest of the
manifest. The output is the same for the same library and set.

What it does to the library's data:

- Provenance first: the tree pipeline's records (each texture source's generator sidecar or source record), the
  species' authoring records (texture prompts) and the library's texture ledger. A plant with any file whose
  record names a licence other than public domain is left out and listed under `excluded`.
- Meshes: the library's `plant-meshbin-v2` LODs as they are (no re-simplifying: the chain LOD0 to LOD3 then the
  impostor is enough). Each surface is put the engine's way round (clockwise front faces, by its vertex normals:
  the library's patch generator winds the other way, which culled the bramble's canes from outside and lit
  ground cards from below); a patch's down-facing ground cards are turned over. Surfaces sharing a texture and cut-out mode are merged (live and dead leaf cards become one
  draw; a vertex flag tints the dead ones). Leaf normals are bent for lighting a crown as a whole: a tree's or
  shrub's 65 % out from an ellipsoid round its leaves, a patch's half way to up. With the cards' own normals a
  crown was a scatter of near-black flakes, and much darker than its impostor.
- Textures: the library's own PNGs (not its BC7 DDS). Cut-outs: alpha remapped so the library's per-material
  cut-off sits at 0.5, colour bled into the transparent texels, mip levels filtered in linear light weighted by
  alpha, each level's alpha scaled to keep the cut-out's coverage (leaves do not thin away with distance).
- Impostors: the tree tier is the library's high one (256-pixel frames, 5 x 5 frames, 1280 square a tree);
  shrubs and scrub its 128 (or 64) hemi-octahedral tier; low plants its four-elevation tier. Taken from a
  species' own atlas page, decoded from BC7, written as ASTC with the same coverage-keeping mips. Leaf-on only:
  the library's bare and blossom tiles are not exported (the season thins and tints the leaf-on tile instead).
- LOD distances: the impostor starts where its frame's texels meet the headset's pixels (20 a degree:
  `capture size * 1146 / frame pixels`, at least 60 m for a tree); the mesh LODs end at 22, 40, 65 and 100 % of
  that. An oak: LOD0 to 38 m, LOD1 to 69, LOD2 to 112, LOD3 to 172, then the impostor to the view's end. A LOD
  that has dropped its leaves (the library's bramble keeps only canes from LOD2) is marked `leafless` and its range
  closed, so the impostor follows the last leafy LOD. Low plants'
  impostors end at three times their start, shrubs' at eight; past that the ground's colour (`ground_tint`) should
  carry them.

## The run-time library

`app/scripts/env/flora/flora_library.gd` (static; preload it). Its header is the reference; in short:

- `species(kind)`, `ids()`, `info(id)`, `lod_count(id)`, `triangles(id, lod)`, `lod_distances(id)`,
  `lod_for_distance(id, d)`.
- `mesh(id, lod)`: an ArrayMesh with its materials, shared; `lod == lod_count(id)` is the impostor's quad.
- `impostor(id)`: `{mesh, material, size, center_y, mode, frames, frame_pixels}`.
- `make_multimesh(id, lod, transforms, custom)`: one MultiMeshInstance3D (no shadows) with a culling box round its
  transforms. Each transform's origin is the plant's base on the ground.
- Per instance (`INSTANCE_CUSTOM`, neutral at zero): r a seed, g a brightness offset, b a season offset in years,
  a a dithered fade for cross-fading two LODs over a band.
- `set_wind(direction, strength, delta)`, `set_season(year_phase)`, `set_wet(amount)`: global uniforms
  (`flora_wind`, `flora_season`, `flora_wet`) the library makes on first use when the project does not declare
  them.

Shaders: `app/shaders/env_flora.gdshader` (cut-out cards, alpha scissor at 0.5; the library makes the opaque bark
form by defining `FLORA_OPAQUE`, which also drops every discard so the tiler keeps its early depth test) and
`app/shaders/env_flora_impostor.gdshader`. Both are lit by the scene's own lights and ambient (Lambert diffuse,
Schlick GGX specular, `BACKLIGHT` for leaf translucency, the library's canopy occlusion as ambient occlusion): no
sun of their own. The impostor quad turns to the eye about the plant's centre in the plant's own space (never
rolling with the head), shows the nearest captured view, and dithers to the next view only across the middle of
each step. The season thins deciduous leaves card by card (meshes) or texel by texel (impostors) from each
species' own calendar and turns them along the library's autumn ramps. Wind sways with the vertex wind weight
squared (trunks stay put) and flutters cards along their normals. Both include `shaders/env_air.gdshaderinc` (since
2026-11-28): fog from the global `env_air_fog` (colour, extinction per metre), which a room with air sets (the
roadway); 0, the default, is clear air. A loaded texture carries its ASTC size in the meta `frame_bytes`, so
`env_checks.gd measure()` counts the headset's memory under any GPU. The globals `flora_wind`, `flora_season`,
`flora_wet` (and `env_wet`, `env_air_fog`) are declared in `project.godot` `[shader_globals]`.

## Tests and pictures

`app/tests/test_flora_library.gd` loads every plant, every LOD and impostor, checks triangles and bounds against
the manifest, LOD order, the MultiMesh helper and the folder's size. Pictures are made with a scratch script (not
committed): a specimen strip a plant (each LOD and the impostor, a 1.8 m figure, noon and dusk) and a verge seen
from a car's seat.
