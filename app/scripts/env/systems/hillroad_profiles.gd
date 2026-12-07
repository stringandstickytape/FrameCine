extends RefCounted

## What differs from one hill road to the next (scripts/env/systems/hillroad.gd reads ALL[route]; anything a route
## does not give is Kirkstone's, the system's own constants): where the drive starts, how wide the paving is, where
## walls stand and what they are built of, what grows on the verge, the bank, the open ground and under trees, which
## trees, what the houses are built of, and the things that stand about (a garden's urns, a ruin).
##
## Keys:
##   from              metres along the line the drive begins at and turns round at (past a junction in a town)
##   road_half         half the paving's width, metres
##   sea               the sea's level, metres (a coast)
##   wall_below        dry-stone walls line the road below this height; none above it (-1000: no walls at all)
##   wall_stone        [dark r, g, b, light r, g, b] of the walls' stones
##   wall_ivy          0..1: how much of the walls ivy covers
##   fell_above        open ground the map gives no cover for is fell above this height, pasture below
##   verge, bank, fell, pasture, wood_floor     [[card, share], ...]: between paving and wall; beyond the wall to
##                     9 m; open ground on the fell and in pasture; under the map's woods (none if not given)
##   field_share       [fell, pasture, wood]: the part of the open ground's places that are planted
##   trees_low, trees_high, trees_roadside      [[tree card, share], ...]
##   tree_high_above   woods are trees_high above this height (default 220)
##   roadside_trees    the chance of a tree by the road at each point and side outside a wood (default 0.035)
##   spacing           the room a low plant keeps: none stands nearer another than this share of the two cards'
##                     widths added (default 0: set by chance alone, thick and overlapping, as bracken grows)
##   specimens         [[card, one in this many road points, nearest metres from the road's middle, furthest], ...]
##                     (a fifth element: "sea" stands it in the sea, "water" floats it on a lake, a river or the sea)
##   ruins             roofless shells a kilometre, 30 to 150 m from the road
##   house_walls       [[r, g, b, how much coursed stone shows], ...]; house_roofs [[r, g, b], ...]
##   land_mix          [r, g, b, amount]: the land's colour drawn towards this
##   snow              0..1: snow lying on the land, the walls' caps, the roofs and the road's edges
##   snow_above        snow lies the year round on the land above this height, metres (a high mountain line)
##   marsh_below, marsh   ground lower than this (metres) is marsh and grows this table (a salt-marsh coast)
##   fill              [r, g, b]: light the land has at any hour (an enchanted forest is never black)
##   twilight          [[r, g, b] overhead, [r, g, b] at the horizon]: the sky's own colours at dusk and night
##   services          a railway's: {"stopping": [station, ...], "fast": [...]}, the calling points between its ends
##   station_names     a railway's: {the map's name: the name written}, for a line that never was
##   rail_single       a railway of one track (true): no second track or train on it, a bore for one track
##   rail_gauge        a railway's gauge, metres (default 1.435; a metre-gauge mountain line: 1.0)
##   rail_walls        false: no wall beside a railway (default: a dry-stone wall each side, brick in a town)
##   rail_masonry      [dark r, g, b, light r, g, b]: a railway built of one stone: its viaducts (in a town too), its
##                     tunnels' linings and its platforms' faces in blocks of it, not brick
##   rail_track        a railway's track: "welded" (fast main line: regular joint beat fades out 35-55 mph),
##                     "mixed" (default: fades 50-75 mph), or "jointed" (branch line: keeps beat up to 65-85 mph)
##
## A profile is the route's own (its key the route's name) or another's, asked for by the road system's `profile`:
## a journey that never was on a real line ("amber" on the Wye's road). Keys for those (hillroad_fantasy.gd):
##   looks             {time mode: {...}}: what a time of day is here (the room's tellings). hour, dusk, sun_hour (the
##                     hour the light comes from: the sun's place, or a moon's); top, low, sun ([r, g, b]: the sky
##                     overhead and at the horizon, the light's colour); sun_power, sun_disc (0: no disc drawn);
##                     fog, clouds, mist (in fair weather); fill ([r, g, b] added to the land's light); sky ({the sky
##                     system's own parameters})
##   motes             {count, colours [[r, g, b, a], ...], low, high, size, span, rise, when (dark, day, always),
##                     level}: drifting lights
##   cabin_light       {sun: share, always, bridge, tunnel, station, dark, wave, show: [r, g, b, level]}: the light
##                     outside as the cabin has it
##   sightings         [{card, legs (out, back, later: from the third leg on, all), credits, side (-1 left of the way it goes, 1 right, 0 either), near, far, rise,
##                     from, to (shares of the line), scale}]: a rare thing by the line, once a leg
##   sightings         a land sighting's "lift": metres it hangs above the ground (a ray gliding, a jellyfish)
##                     a land sighting's "low": true puts it where the land is the furthest below the line (its
##                     "rise" is then the least drop, in metres): a thing that hangs over a valley
##   wake              {base, base_back}: the glowing cards flare where the car is and fade behind it (a ribbon in
##                     the side and rear windows); elsewhere they keep `base` of their glow, `base_back` after the
##                     first leg
##   wave              {speed, least, ahead, back ("behind"), behind, lights (true: the glowing cards are lit by
##                     it), unlit (their glow where it has not come)}: a wave that runs ahead of the journey
##   stages            {later_from (the leg from which "later" holds: 2), curtains: [tunnels, counted from 1 along the line], later ("last": from the third leg the
##                     journey stays in its last stage), list: [{...} for each stage]}: what changes in the dark of
##                     a curtain tunnel. A stage: deck (sea, lid, none), weather (a weather mode), rain, wet, fog,
##                     clouds, sea_light (0..1: the sea's own light), look ({...} over every look), looks ({time mode: {...}})
##   cloud_sea         {level (m), margin (m under the line at the least), lid (m over the line where it is a lid),
##                     spectre, spectre_film (its share in the film), top, shade, under ([r, g, b])}: a sea of cloud
##   water, sea_water  {deep: [r, g, b], shallow: [r, g, b]}
##   place_names       a road's: {the map's name: the name written; "": left out; "*": for every other}
const ALL := {
	"snake": {
		"wall_below": 300.0,
		# Past the junction in Glossop the line begins at (a right-angle turn).
		"from": 150.0,
		"road_half": 3.3,
		"fell": [["heather_drift", 0.42], ["grass_drift", 0.3], ["rushes", 0.12], ["bracken_c", 0.08], ["bracken_b", 0.05],
				["gorse", 0.03]],
		"pasture": [["grass_drift", 0.4], ["rushes", 0.2], ["bracken", 0.12], ["thistle", 0.1], ["nettle", 0.08],
				["dock", 0.05], ["bramble", 0.05]],
		# The plantations of the Woodlands valley and the Snake: spruce and larch, a few pines; birch and rowan at
		# their edges. Below, the valley's own oak, sycamore and alder.
		"trees_high": [["tree_sitka", 0.48], ["tree_larch", 0.2], ["tree_pine", 0.12], ["tree_birch", 0.12],
				["tree_rowan", 0.08]],
		"trees_low": [["tree_sitka", 0.2], ["tree_larch", 0.1], ["tree_oak", 0.2], ["tree_birch", 0.14],
				["tree_sycamore", 0.14], ["tree_ash", 0.1], ["tree_alder", 0.12]],
		"trees_roadside": [["tree_hawthorn", 0.3], ["tree_rowan", 0.2], ["tree_birch", 0.2], ["tree_sycamore", 0.15],
				["tree_oak", 0.15]],
		"fell_above": 260.0,
		# Millstone grit, dark with a century of soot, under stone slates.
		"wall_stone": [0.16, 0.15, 0.14, 0.38, 0.35, 0.30],
		"house_walls": [[0.34, 0.31, 0.27, 1.0], [0.42, 0.38, 0.32, 1.0], [0.29, 0.27, 0.25, 1.0]],
		"house_roofs": [[0.26, 0.26, 0.27], [0.31, 0.29, 0.26]],
	},
	# The Garden Drive: the Fosse Way's line and heights over the Cotswolds (long, straight and easy), and on it a
	# garden that never was. Honey limestone walls under ivy, deep flower borders, shrub roses and lavender behind
	# them, flowering meadows beyond, specimen trees, urns and statues, and the roofless shells of old buildings.
	"fosse": {
		"from": 200.0,
		"road_half": 3.1,
		"wall_below": 9999.0,
		"fell_above": 9999.0,
		"wall_stone": [0.46, 0.38, 0.24, 0.84, 0.72, 0.48],
		"wall_ivy": 0.4,
		"verge": [["lupin", 0.14], ["delphinium", 0.1], ["hollyhock", 0.1], ["peony", 0.1], ["iris", 0.1], ["allium", 0.1],
				["poppy_oriental", 0.1], ["foxglove", 0.1], ["campion", 0.08], ["cow_parsley", 0.08]],
		"bank": [["rose_pink", 0.16], ["rose_red", 0.1], ["rose_white", 0.12], ["hydrangea", 0.12], ["lavender_row", 0.16],
				["delphinium", 0.08], ["hollyhock", 0.08], ["catmint_row", 0.08], ["ivy_mound", 0.05], ["box_ball", 0.05]],
		"pasture": [["poppy_drift", 0.2], ["daisy_drift", 0.2], ["cornflower_drift", 0.16], ["buttercup_drift", 0.16],
				["lavender_row", 0.12], ["grass_drift", 0.12], ["rose_pink", 0.015], ["rose_white", 0.015],
				["rhododendron", 0.01]],
		"wood_floor": [["bluebell_drift", 0.55], ["fern_wood", 0.25], ["rhododendron", 0.12], ["foxglove", 0.08]],
		"field_share": [0.5, 0.5, 0.35],
		"trees_low": [["tree_cherry", 0.16], ["tree_magnolia", 0.08], ["tree_laburnum", 0.08], ["tree_copper_beech", 0.12],
				["tree_cedar", 0.1], ["tree_lime", 0.12], ["tree_chestnut", 0.12], ["tree_oak", 0.12], ["tree_willow", 0.1]],
		"trees_high": [["tree_copper_beech", 0.2], ["tree_lime", 0.2], ["tree_chestnut", 0.2], ["tree_oak", 0.2],
				["tree_cedar", 0.1], ["tree_cherry", 0.1]],
		"tree_high_above": 200.0,
		"trees_roadside": [["tree_cherry", 0.26], ["tree_apple", 0.14], ["tree_laburnum", 0.12], ["tree_magnolia", 0.12],
				["tree_yew", 0.12], ["tree_cypress", 0.12], ["tree_willow", 0.12]],
		"roadside_trees": 0.11,
		"spacing": 0.3,
		"specimens": [["urn", 55, 4.6, 6.5], ["sundial", 260, 5.0, 9.0], ["column", 210, 10.0, 34.0],
				["wisteria", 90, 4.8, 7.5], ["box_ball", 40, 4.4, 5.4], ["tree_yew", 120, 5.4, 7.0]],
		"ruins": 1.3,
		"house_walls": [[0.80, 0.68, 0.44, 1.0], [0.74, 0.64, 0.44, 1.0], [0.84, 0.74, 0.52, 1.0]],
		"house_roofs": [[0.46, 0.41, 0.31], [0.41, 0.37, 0.29]],
		"land_mix": [0.20, 0.36, 0.12, 0.6],
	},
	# The A39 along the Exmoor coast, from the top of Porlock Hill (its hairpins are left out: the drive begins
	# above them) over the moor's edge with the Bristol Channel below, and down Countisbury Hill to Lynmouth.
	"exmoor": {
		"from": 3300.0,
		"road_half": 3.1,
		"sea": 0.6,
		"wall_below": 220.0,
		"fell_above": 250.0,
		"wall_stone": [0.30, 0.20, 0.17, 0.58, 0.44, 0.38],
		"verge": [["campion", 0.2], ["foxglove", 0.18], ["cow_parsley", 0.2], ["bracken_b", 0.22], ["thistle", 0.1],
				["nettle", 0.1]],
		"fell": [["heather_bloom", 0.3], ["gorse", 0.2], ["bracken", 0.16], ["bracken_c", 0.08], ["grass_drift", 0.14],
				["bilberry", 0.06], ["thrift_drift", 0.06]],
		"pasture": [["grass_drift", 0.34], ["buttercup_drift", 0.16], ["bracken_b", 0.12], ["gorse", 0.1], ["campion", 0.1],
				["thistle", 0.08], ["bramble", 0.1]],
		"wood_floor": [["fern_wood", 0.5], ["bluebell_drift", 0.3], ["holly", 0.1], ["bramble", 0.1]],
		"trees_low": [["tree_oak", 0.42], ["tree_ash", 0.16], ["tree_beech", 0.14], ["tree_sycamore", 0.12], ["tree_holly", 0.08],
				["tree_rowan", 0.08]],
		"trees_high": [["tree_hawthorn", 0.3], ["tree_rowan", 0.25], ["tree_oak", 0.25], ["tree_pine", 0.1], ["tree_birch", 0.1]],
		"trees_roadside": [["tree_hawthorn", 0.45], ["tree_beech", 0.2], ["tree_ash", 0.15], ["tree_rowan", 0.2]],
		# White render and red sandstone under slate.
		"house_walls": [[0.86, 0.84, 0.79, 0.0], [0.56, 0.39, 0.31, 1.0], [0.80, 0.76, 0.67, 0.0]],
		"house_roofs": [[0.25, 0.26, 0.29], [0.30, 0.29, 0.30]],
	},
	# The Settle and Carlisle line (a railway: hillroad_rail.gd) up Ribblesdale and over to Dentdale and Garsdale:
	# limestone pasture and hay meadows below, moor grass, rushes and heather above, grey stone under stone slates.
	"settle": {
		"from": 40.0,
		"wall_below": 2000.0,
		"fell_above": 320.0,
		"wall_stone": [0.26, 0.26, 0.25, 0.56, 0.55, 0.51],
		"fell": [["grass_drift", 0.34], ["rushes", 0.22], ["heather_drift", 0.16], ["cotton_grass", 0.1], ["bracken_b", 0.1],
				["bilberry", 0.08]],
		"pasture": [["grass_drift", 0.4], ["buttercup_drift", 0.2], ["rushes", 0.12], ["thistle", 0.1], ["dock", 0.08],
				["cow_parsley", 0.1]],
		"bank": [["grass_drift", 0.3], ["cow_parsley", 0.2], ["bracken_b", 0.14], ["thistle", 0.1], ["foxglove", 0.1],
				["bramble", 0.08], ["dock", 0.08]],
		"field_share": [0.5, 0.3, 0.2],
		"trees_low": [["tree_ash", 0.3], ["tree_sycamore", 0.28], ["tree_hawthorn", 0.2], ["tree_oak", 0.12], ["tree_birch", 0.1]],
		"trees_high": [["tree_sitka", 0.4], ["tree_larch", 0.25], ["tree_rowan", 0.2], ["tree_hawthorn", 0.15]],
		"tree_high_above": 300.0,
		"trees_roadside": [["tree_hawthorn", 0.4], ["tree_ash", 0.3], ["tree_sycamore", 0.2], ["tree_rowan", 0.1]],
		"roadside_trees": 0.02,
		"house_walls": [[0.50, 0.49, 0.46, 1.0], [0.42, 0.42, 0.40, 1.0], [0.80, 0.79, 0.74, 0.0]],
		"house_roofs": [[0.30, 0.30, 0.31], [0.26, 0.27, 0.29]],
	},
	# The Bernina line (a railway, one metre-gauge track), St. Moritz to Tirano: larch, spruce and Swiss stone pine
	# in the Engadin, alpenrose, gentians and boulders on the pass, hay meadows and chestnuts down the Val Poschiavo;
	# granite viaducts and tunnels, no lineside walls, white houses under stone roofs, snow the year round above 2800 m.
	"bernina": {
		"from": 40.0,
		"rail_single": true,
		"rail_gauge": 1.0,
		"rail_track": "jointed",
		"rail_walls": false,
		"rail_masonry": [0.30, 0.29, 0.27, 0.56, 0.54, 0.50],
		"snow_above": 2800.0,
		"wall_below": -1000.0,
		"fell_above": 2050.0,
		"fell": [["grass_drift", 0.46], ["alpenrose", 0.09], ["gentian_drift", 0.03], ["cotton_grass", 0.1], ["bilberry", 0.1],
				["boulder", 0.08], ["boulder_b", 0.07], ["mountain_pine", 0.05], ["edelweiss_drift", 0.02]],
		"pasture": [["grass_drift", 0.5], ["alpine_meadow_drift", 0.24], ["buttercup_drift", 0.1], ["daisy_drift", 0.08],
				["campion", 0.08]],
		"bank": [["grass_drift", 0.44], ["alpine_meadow_drift", 0.18], ["alpenrose", 0.06], ["bilberry", 0.1], ["fern_wood", 0.08],
				["boulder", 0.07], ["mountain_pine", 0.05], ["gentian_drift", 0.02]],
		"wood_floor": [["bilberry", 0.4], ["fern_wood", 0.24], ["alpenrose", 0.16], ["boulder", 0.12], ["boulder_b", 0.08]],
		"field_share": [0.6, 0.3, 0.1],
		# Below 1150 m (the lower Val Poschiavo, the Valtellina): chestnut and broadleaves among the spruce.
		"trees_low": [["tree_chestnut", 0.3], ["tree_norway_spruce", 0.2], ["tree_birch", 0.15], ["tree_ash", 0.15],
				["tree_sycamore", 0.1], ["tree_larch", 0.1]],
		"trees_high": [["tree_larch", 0.4], ["tree_norway_spruce", 0.26], ["tree_arolla", 0.26], ["tree_pine", 0.08]],
		"tree_high_above": 1150.0,
		"trees_roadside": [["tree_larch", 0.5], ["tree_arolla", 0.2], ["tree_birch", 0.3]],
		"roadside_trees": 0.015,
		# White and cream render, grey stone; stone slabs and weathered tiles.
		"house_walls": [[0.88, 0.86, 0.80, 0.0], [0.82, 0.76, 0.66, 0.0], [0.55, 0.52, 0.48, 1.0]],
		"house_roofs": [[0.36, 0.35, 0.34], [0.30, 0.29, 0.28], [0.42, 0.31, 0.25]],
		"services": {
			"stopping": ["Pontresina", "Morteratsch", "Bernina Diavolezza", "Ospizio Bernina", "Alp Grüm", "Cavaglia",
					"Poschiavo", "Le Prese", "Miralago", "Brusio", "Campocologno"],
			"fast": ["Pontresina", "Ospizio Bernina", "Alp Grüm", "Poschiavo"],
		},
	},
	# The sea wall (a railway), Exeter to Newton Abbot: the Exe's marshes and reeds, red sandstone cliffs and walls,
	# thrift and sea lavender by the shore, Devon's red earth and white render.
	"dawlish": {
		"from": 40.0,
		"sea": 0.7,
		"wall_below": 2000.0,
		"fell_above": 2000.0,
		"wall_stone": [0.34, 0.15, 0.11, 0.62, 0.34, 0.26],
		"fell": [["gorse", 0.3], ["thrift_drift", 0.25], ["grass_drift", 0.25], ["bracken_b", 0.2]],
		"pasture": [["grass_drift", 0.4], ["buttercup_drift", 0.14], ["marsh_grass_drift", 0.12], ["rushes", 0.1], ["thistle", 0.08],
				["dock", 0.06], ["cow_parsley", 0.1]],
		"bank": [["grass_drift", 0.22], ["thrift_drift", 0.16], ["sea_lavender_drift", 0.12], ["alexanders", 0.14], ["bramble", 0.14],
				["mallow", 0.1], ["gorse", 0.12]],
		"field_share": [0.6, 0.25, 0.15],
		"trees_low": [["tree_oak", 0.3], ["tree_sycamore", 0.22], ["tree_ash", 0.18], ["tree_willow", 0.12], ["tree_pine", 0.1],
				["tree_hawthorn", 0.08]],
		"trees_high": [["tree_pine", 0.4], ["tree_oak", 0.3], ["tree_hawthorn", 0.3]],
		"tree_high_above": 120.0,
		"trees_roadside": [["tree_sycamore", 0.3], ["tree_hawthorn", 0.3], ["tree_pine", 0.2], ["tree_ash", 0.2]],
		"roadside_trees": 0.03,
		# White and cream render, red sandstone and brick, under slate.
		"house_walls": [[0.86, 0.84, 0.79, 0.0], [0.56, 0.33, 0.26, 1.0], [0.82, 0.76, 0.64, 0.0]],
		"house_roofs": [[0.25, 0.26, 0.29], [0.30, 0.29, 0.30]],
		"services": {
			"stopping": ["Starcross", "Dawlish Warren", "Dawlish", "Teignmouth"],
			"fast": ["Dawlish", "Teignmouth"],
		},
	},
	# The Lantern Sea Express: the sea wall line's own track, tunnels and stations (as "dawlish") at night, the sea a
	# dark mirror under the stars. Lanterns stand on posts in the water along the wall and light in a wave that
	# runs ahead of the train; each of the headland tunnels opens on a richer sea. Two tellings: Festival night
	# (a great full moon) and New moon.
	"lanternsea": {
		"from": 40.0,
		"sea": 0.7,
		"wall_below": 2000.0,
		"fell_above": 2000.0,
		"wall_stone": [0.34, 0.15, 0.11, 0.62, 0.34, 0.26],
		"fell": [["gorse", 0.3], ["thrift_drift", 0.25], ["grass_drift", 0.25], ["bracken_b", 0.2]],
		"pasture": [["grass_drift", 0.4], ["buttercup_drift", 0.14], ["marsh_grass_drift", 0.12], ["rushes", 0.1], ["thistle", 0.08],
				["dock", 0.06], ["cow_parsley", 0.1]],
		"bank": [["grass_drift", 0.22], ["thrift_drift", 0.16], ["sea_lavender_drift", 0.12], ["alexanders", 0.14], ["bramble", 0.14],
				["mallow", 0.1], ["gorse", 0.12]],
		"field_share": [0.6, 0.25, 0.15],
		"trees_low": [["tree_oak", 0.3], ["tree_sycamore", 0.22], ["tree_ash", 0.18], ["tree_willow", 0.12], ["tree_pine", 0.1],
				["tree_hawthorn", 0.08]],
		"trees_high": [["tree_pine", 0.4], ["tree_oak", 0.3], ["tree_hawthorn", 0.3]],
		"tree_high_above": 120.0,
		"trees_roadside": [["tree_pine_lantern", 0.4], ["tree_pine", 0.3], ["tree_sycamore", 0.15], ["tree_hawthorn", 0.15]],
		"roadside_trees": 0.05,
		# White and cream render, red sandstone and brick, under slate.
		"house_walls": [[0.86, 0.84, 0.79, 0.0], [0.56, 0.33, 0.26, 1.0], [0.82, 0.76, 0.64, 0.0]],
		"house_roofs": [[0.25, 0.26, 0.29], [0.30, 0.29, 0.30]],
		"station_names": {"Exeter St Davids": "Emberquay", "Exeter St Thomas": "Candlewick Halt", "Marsh Barton": "Marshlight Halt",
				"Starcross": "Starwater", "Dawlish Warren": "Glimmer Sands", "Dawlish": "Lanternmouth",
				"Teignmouth": "Tidelight", "Newton Abbot": "Moonhaven"},
		"services": {
			"stopping": ["Starwater", "Glimmer Sands", "Lanternmouth", "Tidelight"],
			"fast": ["Lanternmouth", "Tidelight"],
		},
		# Lanterns on posts in the sea by the wall, lantern boats and rafts of floating lanterns further out, stone
		# lanterns by the line.
		"specimens": [["lantern_post", 4, 9.0, 24.0, "sea"], ["lantern_raft", 36, 14.0, 70.0, "sea"],
				["lantern_boat", 70, 28.0, 110.0, "sea"], ["lantern_stone", 80, 6.0, 9.5]],
		"sea_water": {"deep": [0.004, 0.010, 0.030], "shallow": [0.012, 0.030, 0.070]},
		"looks": {
			# Festival night: a great full moon low over the sea (the light is the moon's: a crescent would be lit
			# from its own side). The room's sky must have "moon" over 0 for the Moon to be built at all., its road of light on the water.
			"dusk": {"hour": 23.0, "sun_hour": 6.3, "dusk": 0.93, "top": [0.02, 0.03, 0.09], "low": [0.08, 0.10, 0.22],
					"sun": [0.76, 0.83, 1.0], "sun_power": 0.5, "sun_disc": 0.0, "fog": 0.03, "clouds": 0.12, "mist": 0.2,
					"fill": [0.014, 0.018, 0.03],
					"sky": {"moon": 1.0, "moon_bearing": 81.0, "moon_altitude": 19.4, "moon_size": 6.0, "moon_phase": 1.0,
							"stars": 0.9, "milky_way": 0.4, "afterglow": 0.0}},
			# New moon: no moon; the lanterns and the stars are all the light there is.
			"night": {"hour": 23.6, "sun_hour": 6.3, "dusk": 1.0, "top": [0.008, 0.012, 0.04], "low": [0.04, 0.055, 0.13],
					"sun": [0.6, 0.7, 1.0], "sun_power": 0.16, "sun_disc": 0.0, "fog": 0.03, "clouds": 0.06, "mist": 0.2,
					"fill": [0.01, 0.013, 0.024],
					"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 0.95, "afterglow": 0.0}},
		},
		# The lanterns light in a wave that runs ahead of the train as it pulls out, and go out behind it on the way
		# back.
		"wave": {"speed": 2.6, "least": 24.0, "ahead": 900.0, "back": "behind", "behind": 220.0, "lights": true,
				"unlit": 0.03},
		# The headland tunnels as blinks: after the first, lines of cold light on the swell; after the third, more of
		# the sea glowing; after the fifth, the whole sea alight and a thousand lanterns riding on it.
		# Once alight the sea stays alight: all the way back along the sea wall.
		"stages": {"curtains": [1, 3, 5], "later": "last", "later_from": 1,
				"list": [{"sea_light": 0.0}, {"sea_light": 0.42}, {"sea_light": 0.7}, {"sea_light": 1.0}]},
		"cabin_light": {"sun": 0.3, "wave": [1.0, 0.74, 0.38, 0.5], "station": [1.0, 0.8, 0.5, 0.25],
				"show": [1.0, 0.70, 0.35, 0.2]},
		# Sky lanterns: they rise when the film is not the thing to look at (the pause, the credits).
		"motes": {"count": 140, "colours": [[1.0, 0.62, 0.25, 0.95], [1.0, 0.76, 0.4, 0.9], [1.0, 0.5, 0.3, 0.9]],
				"low": 3.0, "high": 40.0, "size": 1.8, "span": 120.0, "rise": 0.5, "when": "show", "level": 1.6},
		"sightings": [
			# A grey heron standing on a stone with a small glowing paper lantern at its feet: once, on the way back.
			{"card": "lantern_heron", "legs": "back", "side": 0.0, "near": 8.0, "far": 20.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A seal resting on a rock beside a small glowing paper lantern: once, on a later run (the third leg on).
			{"card": "lantern_seal", "legs": "later", "side": 0.0, "near": 8.0, "far": 20.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 2.4},
			# A lantern-hung ship far out, once: on the way out.
			{"card": "lantern_ship", "legs": "out", "credits": true, "on": "sea", "side": 0.0, "near": 350.0, "far": 900.0,
					"sink": 0.3, "from": 0.3, "to": 0.95},
		],
	},
	# The Cambrian Coast (a railway), Machynlleth to Pwllheli: salt marsh and reeds on the estuaries, gorse and thrift
	# on the cliffs, sheep pasture under grey stone walls, grey stone and white render under slate.
	"cambrian": {
		"from": 40.0,
		"sea": 0.7,
		"rail_track": "jointed",
		"wall_below": 2000.0,
		"fell_above": 180.0,
		"wall_stone": [0.25, 0.26, 0.27, 0.55, 0.56, 0.55],
		"fell": [["gorse", 0.26], ["bracken_b", 0.24], ["heather_drift", 0.2], ["grass_drift", 0.2], ["rushes", 0.1]],
		"pasture": [["grass_drift", 0.4], ["rushes", 0.16], ["marsh_grass_drift", 0.12], ["buttercup_drift", 0.12], ["thistle", 0.08],
				["dock", 0.06], ["cow_parsley", 0.06]],
		"bank": [["grass_drift", 0.24], ["gorse", 0.18], ["thrift_drift", 0.16], ["bramble", 0.14], ["bracken_b", 0.12],
				["marsh_grass_drift", 0.1], ["foxglove", 0.06]],
		"field_share": [0.55, 0.25, 0.15],
		"trees_low": [["tree_oak", 0.3], ["tree_sycamore", 0.2], ["tree_ash", 0.16], ["tree_hawthorn", 0.14], ["tree_birch", 0.1],
				["tree_pine", 0.1]],
		"trees_high": [["tree_sitka", 0.4], ["tree_larch", 0.2], ["tree_birch", 0.2], ["tree_rowan", 0.2]],
		"tree_high_above": 200.0,
		"trees_roadside": [["tree_hawthorn", 0.4], ["tree_sycamore", 0.25], ["tree_oak", 0.2], ["tree_pine", 0.15]],
		"roadside_trees": 0.02,
		"house_walls": [[0.42, 0.42, 0.42, 1.0], [0.84, 0.83, 0.79, 0.0], [0.50, 0.48, 0.45, 1.0]],
		"house_roofs": [[0.22, 0.24, 0.28], [0.26, 0.26, 0.30]],
		"services": {
			"stopping": ["Dovey Junction", "Aberdyfi", "Tywyn", "Llwyngwril", "Fairbourne", "Barmouth", "Dyffryn Ardudwy", "Harlech",
					"Talsarnau", "Penrhyndeudraeth", "Minffordd", "Porthmadog", "Criccieth", "Penychain"],
			"fast": ["Tywyn", "Barmouth", "Harlech", "Porthmadog", "Criccieth"],
		},
	},
	# The Glass Fjord & Aurora Line: the Cambrian Coast line's own track, tunnels, bridges and stations in an arctic
	# that never was. Snow to the water's edge, pines and birches cased in ice, spires of blue ice, boulders of black
	# glass, icebergs in a still sea, a ringed pale moon. The rock galleries by the estuary are the curtain: out of
	# the fourth the aurora blooms and the sea takes its light; past the fifth, more. Two tellings: Blue twilight and
	# Polar night.
	"fjord": {
		"from": 375.0,
		"sea": 0.7,
		"rail_track": "jointed",
		"snow": 1.0,
		"wall_below": -1000.0,
		"fell_above": 200.0,
		"verge": [["snow_tussock", 0.58], ["rushes_snow", 0.32], ["ice_shards", 0.1]],
		"bank": [["snow_tussock", 0.46], ["rushes_snow", 0.22], ["heather_snow", 0.14], ["ice_shards", 0.06],
				["boulder_snow", 0.06], ["obsidian_rock", 0.06]],
		"fell": [["snow_tussock", 0.52], ["heather_snow", 0.28], ["obsidian_rock", 0.05], ["boulder_snow", 0.08],
				["ice_shards", 0.07]],
		"pasture": [["snow_tussock", 0.56], ["rushes_snow", 0.26], ["ice_shards", 0.1], ["obsidian_rock", 0.08]],
		"field_share": [0.2, 0.14, 0.0],
		"trees_low": [["tree_pine_crystal", 0.34], ["tree_birch_ice", 0.3], ["tree_spruce_crystal", 0.26],
				["tree_bare_snow", 0.1]],
		"trees_high": [["tree_spruce_crystal", 0.5], ["tree_pine_crystal", 0.35], ["tree_birch_ice", 0.15]],
		"tree_high_above": 120.0,
		"trees_roadside": [["tree_birch_ice", 0.4], ["tree_pine_crystal", 0.35], ["tree_spruce_crystal", 0.25]],
		"roadside_trees": 0.07,
		# Spires of ice by the line; icebergs in the sea.
		"specimens": [["ice_spire", 90, 16.0, 60.0], ["iceberg", 40, 90.0, 420.0, "sea"]],
		# Dark timber and pale stone under snow.
		"house_walls": [[0.26, 0.22, 0.22, 1.0], [0.70, 0.74, 0.80, 0.0], [0.36, 0.34, 0.36, 1.0]],
		"house_roofs": [[0.80, 0.84, 0.90], [0.72, 0.78, 0.86]],
		"water": {"deep": [0.01, 0.04, 0.08], "shallow": [0.04, 0.12, 0.18]},
		"sea_water": {"deep": [0.01, 0.04, 0.08], "shallow": [0.05, 0.14, 0.20]},
		"station_names": {"Machynlleth": "Frosthaven", "Dovey Junction": "Glass Junction", "Penhelyg": "Rime Halt",
				"Aberdyfi": "Icemouth", "Tywyn": "Palewater", "Tonfanau": "Shardness", "Llwyngwril": "Whitecliff",
				"Fairbourne": "Fairfrost", "Morfa Mawddach": "Mirror Sands", "Barmouth": "Aurora Bridge",
				"Llanaber": "Stillwater", "Talybont": "Cold Ford", "Dyffryn Ardudwy": "Silverglen",
				"Llanbedr": "Hoarfrost", "Pensarn": "Bluefloe", "Llandanwg": "Seal Rock", "Harlech": "Glasskeep",
				"Tygwyn": "Snowlight Halt", "Talsarnau": "Tidefrost", "Llandecwyn": "Crystal Halt",
				"Penrhyndeudraeth": "Two Waters", "Minffordd": "Wayside", "Porthmadog": "Port Boreal",
				"Criccieth": "Castle Rime", "Penychain": "Icicle Point", "Abererch": "Paleshore",
				"Pwllheli": "Northlight"},
		"services": {
			"stopping": ["Glass Junction", "Icemouth", "Palewater", "Whitecliff", "Fairfrost", "Aurora Bridge", "Silverglen",
					"Glasskeep", "Tidefrost", "Two Waters", "Wayside", "Port Boreal", "Castle Rime", "Icicle Point"],
			"fast": ["Palewater", "Aurora Bridge", "Glasskeep", "Port Boreal", "Castle Rime"],
		},
		"looks": {
			# Blue twilight: the sun long down, a band of pale green-gold low in the north, a ringed pale moon over the
			# sea in the west; a first thread of aurora.
			"dusk": {"hour": 22.4, "sun_hour": 16.6, "dusk": 0.80, "top": [0.04, 0.08, 0.22], "low": [0.22, 0.38, 0.52],
					"sun": [0.72, 0.84, 1.0], "sun_power": 0.42, "sun_disc": 0.0, "fog": 0.03, "clouds": 0.1, "mist": 0.3,
					"fill": [0.03, 0.045, 0.075],
					"sky": {"moon": 1.0, "moon_bearing": 255.0, "moon_altitude": 21.0, "moon_size": 11.0, "moon_phase": 1.0,
							"stars": 0.7, "milky_way": 0.3, "afterglow": 0.25, "aurora": 0.22, "aurora_bearing": 320.0}},
			# Polar night: no moon; the stars, the Milky Way and the aurora are the light.
			"night": {"hour": 23.6, "sun_hour": 20.0, "dusk": 1.0, "top": [0.01, 0.02, 0.07], "low": [0.05, 0.10, 0.16],
					"sun": [0.62, 0.9, 0.84], "sun_power": 0.26, "sun_disc": 0.0, "fog": 0.03, "clouds": 0.05, "mist": 0.2,
					"fill": [0.02, 0.035, 0.05],
					"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 0.9, "afterglow": 0.0, "aurora": 0.35,
							"aurora_bearing": 320.0}},
		},
		# The curtains: the fourth tunnel (the last of the rock galleries by the first estuary) and the fifth.
		"stages": {"curtains": [4, 5], "later": "last", "later_from": 1,
				"list": [{"sea_light": 0.0},
					{"sea_light": 0.4, "looks": {"dusk": {"sky": {"moon": 1.0, "moon_bearing": 255.0, "moon_altitude": 21.0,
							"moon_size": 11.0, "moon_phase": 1.0, "stars": 0.7, "milky_way": 0.3, "afterglow": 0.2,
							"aurora": 0.7, "aurora_bearing": 320.0}},
						"night": {"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 0.9, "afterglow": 0.0, "aurora": 0.8,
							"aurora_bearing": 320.0}}}},
					{"sea_light": 0.7, "looks": {"dusk": {"sky": {"moon": 1.0, "moon_bearing": 255.0, "moon_altitude": 21.0,
							"moon_size": 11.0, "moon_phase": 1.0, "stars": 0.75, "milky_way": 0.35, "afterglow": 0.15,
							"aurora": 1.0, "aurora_bearing": 320.0}},
						"night": {"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 0.95, "afterglow": 0.0, "aurora": 1.0,
							"aurora_bearing": 320.0}}}}]},
		"cabin_light": {"sun": 0.5, "station": [1.0, 0.76, 0.5, 0.25], "show": [0.4, 1.0, 0.7, 0.3]},
		# Ice crystals in the air ("diamond dust"), in the show.
		"motes": {"count": 110, "colours": [[0.8, 0.95, 1.0, 0.8], [0.7, 1.0, 0.88, 0.7], [0.9, 0.86, 1.0, 0.7]],
				"low": 0.5, "high": 14.0, "size": 0.3, "span": 60.0, "rise": 0.1, "when": "show", "level": 1.3},
		"sightings": [
			# A white arctic fox sitting on snow: once, on the way back.
			{"card": "fjord_fox", "legs": "back", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A snowy owl perched on a block of clear ice: once, on a later run (the third leg on).
			{"card": "fjord_owl", "legs": "later", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A white stag with antlers of ice, by the line, once: on the way out.
			{"card": "frost_stag", "legs": "out", "credits": true, "side": 0.0, "near": 14.0, "far": 40.0, "rise": 0.0,
					"from": 0.2, "to": 0.9, "scale": 1.0},
		],
	},
	# The Conwy Valley (a railway), Llandudno to Blaenau Ffestiniog: the estuary's marsh, oak woods and bracken up the
	# valley, heather and rock above, blue-grey slate in every wall and roof.
	"conwy": {
		"from": 40.0,
		"sea": 0.7,
		"rail_track": "jointed",
		"wall_below": 2000.0,
		"fell_above": 200.0,
		"wall_stone": [0.20, 0.22, 0.27, 0.46, 0.49, 0.56],
		"fell": [["heather_drift", 0.3], ["bracken_b", 0.26], ["grass_drift", 0.18], ["bilberry", 0.12], ["rushes", 0.08],
				["gorse", 0.06]],
		"pasture": [["grass_drift", 0.42], ["buttercup_drift", 0.16], ["rushes", 0.14], ["thistle", 0.08], ["dock", 0.08],
				["cow_parsley", 0.12]],
		"bank": [["grass_drift", 0.22], ["bracken_b", 0.2], ["bramble", 0.16], ["foxglove", 0.14], ["fern_wood", 0.12],
				["cow_parsley", 0.1], ["gorse", 0.06]],
		"wood_floor": [["fern_wood", 0.4], ["bluebell_drift", 0.25], ["bracken_b", 0.2], ["bramble", 0.15]],
		"field_share": [0.55, 0.3, 0.25],
		"trees_low": [["tree_oak", 0.36], ["tree_ash", 0.18], ["tree_birch", 0.18], ["tree_sycamore", 0.14], ["tree_hawthorn", 0.14]],
		"trees_high": [["tree_sitka", 0.4], ["tree_larch", 0.25], ["tree_birch", 0.2], ["tree_rowan", 0.15]],
		"tree_high_above": 220.0,
		"trees_roadside": [["tree_oak", 0.35], ["tree_birch", 0.25], ["tree_ash", 0.2], ["tree_hawthorn", 0.2]],
		"roadside_trees": 0.06,
		"house_walls": [[0.36, 0.38, 0.42, 1.0], [0.82, 0.81, 0.78, 0.0], [0.44, 0.44, 0.45, 1.0]],
		"house_roofs": [[0.20, 0.22, 0.27], [0.24, 0.25, 0.30]],
		"services": {
			"stopping": ["Deganwy", "Llandudno Junction", "North Llanrwst", "Llanrwst", "Betws-y-Coed", "Dolwyddelan"],
			"fast": ["Llandudno Junction", "Betws-y-Coed"],
		},
	},
	# The Sakura Blossom Line: the Conwy Valley line's own track, tunnels, bridges and stations in a spring that never
	# was. Hillsides in pink and white blossom, bamboo, maples in new leaf, azaleas and irises by the line, petals
	# on the air; rafts of paper lanterns on the river. Out: a soft spring dusk. Through the long tunnel at the
	# line's end night falls, and the way back is the lanterns' night. Two tellings: Blossom dusk and Spring morning.
	"sakura": {
		"from": 40.0,
		"sea": 0.7,
		"rail_track": "jointed",
		"wall_below": -1000.0,
		"fell_above": 260.0,
		"fell": [["sasa_drift", 0.5], ["petal_drift", 0.2], ["moss_rock", 0.14], ["azalea_white", 0.08],
				["azalea_pink", 0.05], ["iris_violet_drift", 0.03]],
		"pasture": [["sasa_drift", 0.4], ["petal_drift", 0.34], ["moss_rock", 0.1], ["iris_violet_drift", 0.07],
				["azalea_white", 0.05], ["azalea_pink", 0.04]],
		"bank": [["sasa_drift", 0.36], ["petal_drift", 0.24], ["azalea_white", 0.1], ["azalea_pink", 0.08],
				["iris_violet_drift", 0.1], ["moss_rock", 0.12]],
		"wood_floor": [["sasa_drift", 0.4], ["petal_drift", 0.3], ["moss_rock", 0.16], ["azalea_white", 0.14]],
		"field_share": [0.5, 0.36, 0.3],
		"trees_low": [["tree_sakura_pink", 0.34], ["tree_sakura_white", 0.22], ["tree_sakura_weeping", 0.12],
				["tree_maple_fresh", 0.14], ["tree_bamboo_grove", 0.12], ["tree_pine_cloud", 0.06]],
		"trees_high": [["tree_sakura_white", 0.3], ["tree_pine_cloud", 0.25], ["tree_sakura_pink", 0.25],
				["tree_bamboo_grove", 0.2]],
		"tree_high_above": 220.0,
		"trees_roadside": [["tree_sakura_pink", 0.36], ["tree_sakura_weeping", 0.24], ["tree_sakura_white", 0.2],
				["tree_maple_fresh", 0.2]],
		"roadside_trees": 0.12,
		# Stone lanterns and timber gates by the line; rafts of paper lanterns on the river and the estuary.
		"specimens": [["lantern_stone", 60, 12.0, 20.0], ["wood_gate", 260, 14.0, 30.0],
				["lantern_raft", 9, 16.0, 120.0, "water"]],
		# Pale plaster and dark timber under grey tiles.
		"house_walls": [[0.88, 0.85, 0.78, 0.0], [0.30, 0.22, 0.17, 1.0], [0.80, 0.76, 0.68, 0.0]],
		"house_roofs": [[0.22, 0.24, 0.27], [0.28, 0.28, 0.30]],
		"land_mix": [0.30, 0.42, 0.26, 0.45],
		"water": {"deep": [0.03, 0.10, 0.09], "shallow": [0.10, 0.22, 0.18]},
		"sea_water": {"deep": [0.03, 0.10, 0.10], "shallow": [0.10, 0.22, 0.19]},
		"station_names": {"Llandudno": "Hanamachi", "Deganwy": "Tidegate", "Llandudno Junction": "Willow Junction",
				"Glan Conwy": "Heron Reach", "Tal-y-Cafn": "Plum Ferry", "Dolgarrog": "Jade Falls",
				"North Llanrwst": "Petal Halt", "Llanrwst": "Blossom Bridge", "Betws-y-Coed": "Maplewood",
				"Pont-y-Pant": "Mossy Steps", "Dolwyddelan": "Lantern Hollow", "Roman Bridge": "Old Stone Bridge",
				"Blaenau Ffestiniog": "Moonslate"},
		"services": {
			"stopping": ["Tidegate", "Willow Junction", "Petal Halt", "Blossom Bridge", "Maplewood", "Lantern Hollow"],
			"fast": ["Willow Junction", "Maplewood"],
		},
		"looks": {
			# Blossom dusk: the sun just down in the north-west, the sky rose and pale gold, mist on the river.
			"dusk": {"hour": 20.6, "sun_hour": 19.6, "dusk": 0.42, "top": [0.34, 0.36, 0.60], "low": [0.99, 0.72, 0.66],
					"sun": [1.0, 0.72, 0.62], "sun_power": 0.85, "fog": 0.06, "clouds": 0.3, "mist": 0.8,
					"fill": [0.07, 0.055, 0.07],
					"sky": {"afterglow": 0.5, "glow": [1.0, 0.56, 0.5]}},
			# Spring morning: a low sun in the east through the river's mist.
			"morning": {"hour": 6.4, "sun_hour": 6.0, "dusk": 0.08, "top": [0.46, 0.60, 0.80], "low": [0.99, 0.86, 0.80],
					"sun": [1.0, 0.88, 0.76], "sun_power": 0.95, "fog": 0.2, "clouds": 0.3, "mist": 1.0,
					"sky": {"afterglow": 0.2, "glow": [1.0, 0.8, 0.7]}},
		},
		# The long tunnel at the line's end (the seventh) is the curtain: out of it, at dusk, night has fallen and
		# the lanterns are lit; the morning's mist has lifted. Once changed it stays: the way back is the other form.
		"stages": {"curtains": [7], "later": "last", "later_from": 1,
				"list": [{}, {"sea_light": 0.0, "looks": {
					"dusk": {"hour": 22.6, "sun_hour": 5.4, "dusk": 0.95, "top": [0.03, 0.04, 0.12], "low": [0.16, 0.12, 0.24],
							"sun": [0.80, 0.84, 1.0], "sun_power": 0.34, "sun_disc": 0.0, "fog": 0.04, "clouds": 0.15,
							"mist": 0.5, "fill": [0.02, 0.018, 0.03],
							"sky": {"moon": 1.0, "moon_bearing": 70.5, "moon_altitude": 11.9, "moon_size": 5.0,
									"moon_phase": 1.0, "stars": 0.8, "milky_way": 0.3, "afterglow": 0.0}},
					"morning": {"hour": 9.0, "sun_hour": 8.6, "dusk": 0.0, "top": [0.30, 0.52, 0.86],
							"low": [0.86, 0.90, 0.96], "sun": [1.0, 0.96, 0.88], "sun_power": 1.1, "fog": 0.02,
							"clouds": 0.25, "mist": 0.2}}}]},
		"cabin_light": {"sun": 0.8, "station": [1.0, 0.72, 0.5, 0.25], "show": [1.0, 0.7, 0.72, 0.15]},
		# Petals caught in the low light, near the line.
		"motes": {"count": 80, "colours": [[1.0, 0.80, 0.86, 0.6], [1.0, 0.90, 0.92, 0.55], [1.0, 0.72, 0.80, 0.5]],
				"low": 0.6, "high": 6.0, "size": 0.45, "span": 60.0, "when": "always", "level": 0.6},
		"sightings": [
			# A red fox sitting among fallen cherry petals: once, on the way back.
			{"card": "sakura_fox", "legs": "back", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A spotted sika deer standing among fallen cherry petals: once, on a later run (the third leg on).
			{"card": "sakura_deer", "legs": "later", "side": 0.0, "near": 10.0, "far": 24.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.5},
			# A crane standing by the water, once: on the way out.
			{"card": "crane", "legs": "out", "credits": true, "side": 0.0, "near": 12.0, "far": 30.0, "rise": 0.0,
					"from": 0.1, "to": 0.8, "scale": 1.3},
		],
	},
	# The East Coast main line (a railway), Durham to Berwick: barley and pasture behind hawthorn hedges, buff
	# sandstone walls and farms, Tyneside's brick, dunes and marsh grass by the sea.
	"berwick": {
		"from": 40.0,
		"sea": 0.7,
		"rail_track": "welded",
		"wall_below": 2000.0,
		"fell_above": 2000.0,
		"wall_stone": [0.36, 0.31, 0.22, 0.66, 0.60, 0.46],
		"fell": [["grass_drift", 0.4], ["gorse", 0.25], ["bracken_b", 0.2], ["thistle", 0.15]],
		"pasture": [["barley_drift", 0.3], ["grass_drift", 0.3], ["poppy_drift", 0.06], ["buttercup_drift", 0.1], ["thistle", 0.08],
				["dock", 0.06], ["cow_parsley", 0.1]],
		"bank": [["grass_drift", 0.26], ["cow_parsley", 0.18], ["bramble", 0.16], ["hedge_row", 0.12], ["nettle", 0.1],
				["marsh_grass_drift", 0.1], ["gorse", 0.08]],
		"field_share": [0.6, 0.3, 0.15],
		"trees_low": [["tree_ash", 0.26], ["tree_sycamore", 0.26], ["tree_oak", 0.2], ["tree_hawthorn", 0.18], ["tree_pine", 0.1]],
		"trees_high": [["tree_pine", 0.4], ["tree_sitka", 0.3], ["tree_birch", 0.3]],
		"tree_high_above": 200.0,
		"trees_roadside": [["tree_hawthorn", 0.4], ["tree_ash", 0.25], ["tree_sycamore", 0.25], ["tree_pine", 0.1]],
		"roadside_trees": 0.03,
		"house_walls": [[0.62, 0.56, 0.44, 1.0], [0.50, 0.26, 0.20, 1.0], [0.56, 0.52, 0.44, 1.0]],
		"house_roofs": [[0.26, 0.27, 0.30], [0.42, 0.24, 0.18]],
		"services": {
			"stopping": ["Chester-le-Street", "Newcastle", "Cramlington", "Morpeth", "Alnmouth"],
			"fast": ["Newcastle", "Alnmouth"],
		},
	},
	# The Night Train to Evermere (a railway that never was) on the Heart of Wales line, Llandovery to Llandrindod:
	# the enchanted forest's plants, trees, stones and twilight (as "wye"), the stations under invented names.
	"heartwales": {
		"from": 40.0,
		"rail_track": "jointed",
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"wall_stone": [0.14, 0.17, 0.16, 0.34, 0.40, 0.36],
		"wall_ivy": 0.55,
		"bank": [["glow_fern", 0.2], ["fern_wood", 0.18], ["lantern_flower", 0.14], ["moon_lily", 0.12],
				["mushroom_cluster", 0.12], ["star_moss_drift", 0.14], ["ivy_mound", 0.06], ["crystal", 0.04]],
		"pasture": [["star_moss_drift", 0.34], ["bluebell_drift", 0.2], ["fern_wood", 0.16], ["moon_lily", 0.1],
				["glow_fern", 0.1], ["mushroom_blue", 0.06], ["crystal", 0.04]],
		"wood_floor": [["star_moss_drift", 0.26], ["fern_wood", 0.24], ["glow_fern", 0.16], ["bluebell_drift", 0.16],
				["mushroom_cluster", 0.1], ["mushroom_blue", 0.08]],
		"field_share": [0.4, 0.4, 0.4],
		"spacing": 0.3,
		"trees_low": [["tree_ancient", 0.2], ["tree_dark_fir", 0.26], ["tree_silver", 0.14], ["tree_mushroom", 0.1],
				["tree_willow_glow", 0.1], ["tree_blossom_glow", 0.08], ["tree_beech", 0.12]],
		"trees_high": [["tree_dark_fir", 0.5], ["tree_ancient", 0.2], ["tree_silver", 0.15], ["tree_beech", 0.15]],
		"tree_high_above": 200.0,
		"trees_roadside": [["tree_mushroom", 0.24], ["tree_blossom_glow", 0.2], ["tree_willow_glow", 0.18],
				["tree_silver", 0.2], ["tree_ancient", 0.18]],
		"roadside_trees": 0.07,
		"specimens": [["standing_stone", 130, 14.0, 24.0], ["stone_arch", 420, 18.0, 40.0], ["crystal", 150, 12.0, 18.0]],
		"ruins": 0.8,
		"house_walls": [[0.36, 0.38, 0.36, 1.0], [0.42, 0.40, 0.36, 1.0]],
		"house_roofs": [[0.16, 0.20, 0.22], [0.20, 0.18, 0.24]],
		"land_mix": [0.05, 0.16, 0.13, 0.7],
		"fill": [0.035, 0.055, 0.08],
		"twilight": [[0.26, 0.16, 0.56], [0.22, 0.62, 0.70]],
		"station_names": {"Llandovery": "Lanternwick", "Cynghordy": "Mothlight Halt", "Sugar Loaf": "Starfall Summit",
				"Llanwrtyd": "Hollow Oak", "Llangammarch": "Fernhollow Halt", "Garth": "Silverwater",
				"Cilmeri": "Stonecircle Halt", "Builth Road": "Moonbridge Road", "Llandrindod": "Evermere"},
		"services": {
			"stopping": ["Starfall Summit", "Hollow Oak", "Silverwater", "Moonbridge Road"],
			"fast": ["Hollow Oak"],
		},
	},
	# The Hope Valley line (a railway), Sheffield to Manchester: gritstone edges and bracken above Grindleford and
	# Hathersage, limestone pasture by Hope, the peat and heather of Kinder over Edale, then the red brick of
	# Stockport and Manchester.
	"hope": {
		"from": 40.0,
		"rail_track": "welded",
		"wall_below": 2000.0,
		"fell_above": 330.0,
		"wall_stone": [0.24, 0.22, 0.19, 0.50, 0.46, 0.39],
		"fell": [["heather_drift", 0.3], ["bracken_b", 0.24], ["grass_drift", 0.2], ["bilberry", 0.12], ["cotton_grass", 0.08],
				["rushes", 0.06]],
		"pasture": [["grass_drift", 0.42], ["buttercup_drift", 0.18], ["thistle", 0.1], ["dock", 0.08], ["nettle", 0.1],
				["cow_parsley", 0.12]],
		"bank": [["grass_drift", 0.26], ["bramble", 0.18], ["cow_parsley", 0.14], ["nettle", 0.12], ["bracken_b", 0.12],
				["foxglove", 0.1], ["dock", 0.08]],
		"field_share": [0.55, 0.3, 0.15],
		"trees_low": [["tree_sycamore", 0.28], ["tree_oak", 0.24], ["tree_ash", 0.2], ["tree_birch", 0.16], ["tree_hawthorn", 0.12]],
		"trees_high": [["tree_birch", 0.35], ["tree_rowan", 0.25], ["tree_larch", 0.2], ["tree_sitka", 0.2]],
		"tree_high_above": 280.0,
		"trees_roadside": [["tree_sycamore", 0.3], ["tree_birch", 0.3], ["tree_ash", 0.2], ["tree_hawthorn", 0.2]],
		"roadside_trees": 0.05,
		"house_walls": [[0.42, 0.37, 0.30, 1.0], [0.46, 0.22, 0.17, 1.0], [0.36, 0.33, 0.29, 1.0]],
		"house_roofs": [[0.24, 0.25, 0.27], [0.28, 0.27, 0.27]],
		# The calling points of the two services (the first and last stations are always called at).
		"services": {
			"stopping": ["Dore and Totley", "Grindleford", "Hathersage", "Bamford", "Hope", "Edale", "Chinley", "Stockport",
					"Manchester Piccadilly"],
			"fast": ["Stockport", "Manchester Piccadilly"],
		},
	},
	# The A169 over the North York Moors in August, the heather in flower: Pickering, the Hole of Horcum,
	# Fylingdales Moor, Blue Bank down to Sleights.
	"moors": {
		"from": 1700.0,
		"road_half": 3.4,
		"wall_below": 150.0,
		"fell_above": 170.0,
		"wall_stone": [0.36, 0.30, 0.20, 0.66, 0.57, 0.40],
		"fell": [["heather_bloom", 0.62], ["cotton_grass", 0.08], ["bilberry", 0.08], ["grass_drift", 0.1], ["bracken_b", 0.06],
				["rushes", 0.06]],
		"pasture": [["grass_drift", 0.36], ["buttercup_drift", 0.18], ["thistle", 0.1], ["dock", 0.08], ["nettle", 0.08],
				["rushes", 0.1], ["bramble", 0.1]],
		"field_share": [0.75, 0.3, 0.0],
		"trees_low": [["tree_oak", 0.26], ["tree_ash", 0.2], ["tree_sycamore", 0.2], ["tree_birch", 0.12], ["tree_larch", 0.12],
				["tree_pine", 0.1]],
		"trees_high": [["tree_sitka", 0.4], ["tree_larch", 0.25], ["tree_pine", 0.2], ["tree_birch", 0.1], ["tree_rowan", 0.05]],
		"tree_high_above": 150.0,
		"trees_roadside": [["tree_hawthorn", 0.4], ["tree_ash", 0.2], ["tree_sycamore", 0.2], ["tree_rowan", 0.2]],
		# Honey sandstone under red pantiles.
		"house_walls": [[0.64, 0.54, 0.37, 1.0], [0.58, 0.50, 0.38, 1.0], [0.70, 0.60, 0.42, 1.0]],
		"house_roofs": [[0.62, 0.30, 0.20], [0.55, 0.28, 0.20], [0.27, 0.27, 0.29]],
	},
	# The A4086 from Capel Curig up to Pen-y-Pass and down the Pass of Llanberis between the Glyderau and Snowdon to
	# the lakes: rock, scree and boulders by the road, slate walls, slate everything.
	"llanberis": {
		"from": 250.0,
		"road_half": 3.0,
		"wall_below": 9999.0,
		"fell_above": 150.0,
		"wall_stone": [0.15, 0.16, 0.19, 0.40, 0.41, 0.44],
		"verge": [["foxglove", 0.2], ["bracken_b", 0.2], ["rushes", 0.15], ["thistle", 0.12], ["nettle", 0.1], ["dock", 0.1],
				["cow_parsley", 0.13]],
		"bank": [["boulder_b", 0.22], ["bracken", 0.2], ["heather_drift", 0.18], ["grass_drift", 0.2], ["rushes", 0.1],
				["boulder", 0.1]],
		"fell": [["boulder", 0.13], ["boulder_b", 0.17], ["heather_drift", 0.2], ["grass_drift", 0.22], ["bracken", 0.12],
				["rushes", 0.1], ["bilberry", 0.06]],
		"pasture": [["grass_drift", 0.36], ["rushes", 0.2], ["boulder_b", 0.1], ["bracken_b", 0.12], ["thistle", 0.08],
				["foxglove", 0.07], ["gorse", 0.07]],
		"field_share": [0.5, 0.3, 0.0],
		"trees_low": [["tree_oak", 0.36], ["tree_birch", 0.2], ["tree_rowan", 0.14], ["tree_ash", 0.12], ["tree_alder", 0.1],
				["tree_holly", 0.08]],
		"trees_high": [["tree_sitka", 0.3], ["tree_larch", 0.16], ["tree_birch", 0.2], ["tree_rowan", 0.2], ["tree_oak", 0.14]],
		"trees_roadside": [["tree_rowan", 0.35], ["tree_hawthorn", 0.3], ["tree_birch", 0.2], ["tree_ash", 0.15]],
		"house_walls": [[0.31, 0.32, 0.34, 1.0], [0.85, 0.84, 0.81, 0.0], [0.39, 0.38, 0.37, 1.0]],
		"house_roofs": [[0.20, 0.21, 0.25], [0.24, 0.24, 0.28]],
	},
	# The New Forest's ornamental drives: Bolderwood's old beeches and oaks, the tall redwoods and Douglas firs of
	# Rhinefield with rhododendrons under them, open heath between; no walls, a narrow road.
	"newforest": {
		"from": 500.0,
		"road_half": 2.5,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["fern_wood", 0.26], ["foxglove", 0.16], ["cow_parsley", 0.14], ["bracken_b", 0.3],
				["nettle", 0.07], ["campion", 0.07]],
		"bank": [["rhododendron", 0.2], ["holly", 0.14], ["bracken", 0.2], ["fern_wood", 0.2], ["bluebell_drift", 0.16],
				["bramble", 0.1]],
		"fell": [["heather_bloom", 0.34], ["heather_drift", 0.14], ["gorse", 0.2], ["grass_drift", 0.16], ["bracken", 0.16]],
		"pasture": [["grass_drift", 0.4], ["bracken", 0.2], ["buttercup_drift", 0.14], ["gorse", 0.12], ["bramble", 0.14]],
		"wood_floor": [["bluebell_drift", 0.34], ["fern_wood", 0.26], ["bracken", 0.16], ["holly", 0.1], ["rhododendron", 0.1],
				["foxglove", 0.04]],
		"field_share": [0.6, 0.3, 0.4],
		"trees_low": [["tree_beech", 0.3], ["tree_oak", 0.26], ["tree_douglas", 0.12], ["tree_redwood", 0.06], ["tree_holly", 0.1],
				["tree_birch", 0.08], ["tree_pine", 0.08]],
		"trees_high": [["tree_pine", 0.5], ["tree_birch", 0.3], ["tree_oak", 0.2]],
		"tree_high_above": 9999.0,
		"trees_roadside": [["tree_beech", 0.24], ["tree_oak", 0.2], ["tree_redwood", 0.16], ["tree_douglas", 0.2],
				["tree_holly", 0.1], ["tree_birch", 0.1]],
		"roadside_trees": 0.06,
		# Red brick and white render under clay tile and slate.
		"house_walls": [[0.60, 0.36, 0.28, 1.0], [0.85, 0.83, 0.79, 0.0], [0.55, 0.34, 0.27, 1.0]],
		"house_roofs": [[0.50, 0.28, 0.20], [0.27, 0.27, 0.29]],
	},
	# The A686 over Hartside in the North Pennines in deep winter: Melmerby in the Eden valley, the hairpins up the
	# scarp to the summit at 580 m, the long fall over the fell to Alston. Snow lying, the road ploughed.
	"hartside": {
		"from": 250.0,
		"road_half": 3.2,
		"snow": 1.0,
		"wall_below": 420.0,
		"fell_above": 330.0,
		"wall_stone": [0.20, 0.19, 0.19, 0.44, 0.42, 0.40],
		"verge": [["snow_tussock", 0.45], ["rushes_snow", 0.3], ["bracken_snow", 0.25]],
		"bank": [["snow_tussock", 0.4], ["bracken_snow", 0.25], ["rushes_snow", 0.2], ["heather_snow", 0.13], ["boulder_snow", 0.02]],
		"fell": [["snow_tussock", 0.47], ["heather_snow", 0.32], ["rushes_snow", 0.18], ["boulder_snow", 0.03]],
		"pasture": [["snow_tussock", 0.5], ["rushes_snow", 0.25], ["bracken_snow", 0.25]],
		"field_share": [0.16, 0.12, 0.0],
		"spacing": 0.5,
		"trees_low": [["tree_bare_snow", 0.4], ["tree_birch_snow", 0.2], ["tree_spruce_snow", 0.15], ["tree_pine_snow", 0.15],
				["tree_larch_snow", 0.1]],
		"trees_high": [["tree_spruce_snow", 0.5], ["tree_larch_snow", 0.25], ["tree_pine_snow", 0.25]],
		"tree_high_above": 300.0,
		"trees_roadside": [["tree_hawthorn_snow", 0.4], ["tree_bare_snow", 0.3], ["tree_birch_snow", 0.3]],
		"specimens": [["snow_pole", 14, 4.3, 4.6]],
		# Red Eden sandstone below, grey Pennine stone above, under slate.
		"house_walls": [[0.52, 0.34, 0.28, 1.0], [0.44, 0.42, 0.40, 1.0], [0.84, 0.83, 0.80, 0.0]],
		"house_roofs": [[0.26, 0.27, 0.30], [0.30, 0.30, 0.31]],
	},
	# The A149 along the North Norfolk coast in July: Brancaster, the Burnhams, Holkham, Wells, Stiffkey, Blakeney,
	# Cley. Flat land under a great sky: salt marsh and reed to seaward, barley and poppies inland, flint villages,
	# pines on the dunes, a windmill now and then.
	"norfolk": {
		"from": 200.0,
		"road_half": 3.1,
		"sea": 0.9,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["alexanders", 0.26], ["cow_parsley", 0.2], ["poppy_oriental", 0.12], ["mallow", 0.18], ["thistle", 0.1],
				["nettle", 0.14]],
		"bank": [["hedge_row", 0.5], ["reed_bed", 0.14], ["alexanders", 0.12], ["bramble", 0.12], ["grass_drift", 0.12]],
		"pasture": [["barley_drift", 0.56], ["poppy_drift", 0.14], ["grass_drift", 0.16], ["daisy_drift", 0.06],
				["cornflower_drift", 0.04], ["gorse", 0.04]],
		"fell": [["gorse", 0.3], ["grass_drift", 0.4], ["bramble", 0.15], ["heather_drift", 0.15]],
		"marsh_below": 3.2,
		"marsh": [["sea_lavender_drift", 0.36], ["marsh_grass_drift", 0.36], ["reed_bed", 0.24], ["rushes", 0.04]],
		"wood_floor": [["bracken", 0.4], ["fern_wood", 0.3], ["bramble", 0.3]],
		"field_share": [0.7, 0.62, 0.2],
		"spacing": 0.22,
		"trees_low": [["tree_corsican_pine", 0.3], ["tree_pine", 0.16], ["tree_oak", 0.2], ["tree_ash", 0.1], ["tree_willow", 0.1],
				["tree_poplar", 0.08], ["tree_sycamore", 0.06]],
		"trees_high": [["tree_corsican_pine", 0.5], ["tree_pine", 0.3], ["tree_oak", 0.2]],
		"tree_high_above": 9999.0,
		"trees_roadside": [["tree_hawthorn", 0.3], ["tree_oak", 0.24], ["tree_poplar", 0.14], ["tree_ash", 0.12],
				["tree_corsican_pine", 0.2]],
		"roadside_trees": 0.03,
		"specimens": [["windmill", 900, 40.0, 160.0], ["boat", 420, 7.0, 16.0]],
		# Knapped flint with red brick, under orange pantiles.
		"house_walls": [[0.50, 0.49, 0.47, 1.0], [0.62, 0.38, 0.28, 1.0], [0.58, 0.56, 0.52, 1.0], [0.86, 0.84, 0.78, 0.0]],
		"house_roofs": [[0.66, 0.33, 0.20], [0.58, 0.30, 0.20], [0.60, 0.36, 0.24]],
	},
	# The Cloud-Sea Sky Railway: the Settle and Carlisle line's own track, tunnels, viaducts and stations (as
	# "settle"), and over its valleys a sea of cloud. South of Blea Moor tunnel (the line's second) the train is under
	# the cloud, in a grey drizzle; in the tunnel's dark the journey's stage changes and the train comes out above
	# the cloud, in the sun: silver-gold meadows, wind-bent pines, cairns, the valleys an ocean of slow billows, and
	# on it, away from the sun, the train's own shadow in a ring of colour. Two tellings: Dawn and Moonrise.
	"cloudsea": {
		"from": 40.0,
		"wall_below": 300.0,
		"fell_above": 320.0,
		"wall_stone": [0.42, 0.41, 0.38, 0.74, 0.72, 0.66],
		"fell": [["grass_silver_drift", 0.34], ["meadow_gold_drift", 0.16], ["heather_white", 0.16], ["cotton_gold", 0.14],
				["edelweiss_drift", 0.1], ["thistle_silver", 0.1]],
		"pasture": [["grass_silver_drift", 0.4], ["meadow_gold_drift", 0.3], ["buttercup_drift", 0.1], ["thistle_silver", 0.1],
				["cotton_gold", 0.1]],
		"bank": [["grass_silver_drift", 0.3], ["meadow_gold_drift", 0.22], ["heather_white", 0.18], ["thistle_silver", 0.1],
				["edelweiss_drift", 0.1], ["cow_parsley", 0.1]],
		"field_share": [0.5, 0.3, 0.2],
		"trees_low": [["tree_birch_silver", 0.35], ["tree_rowan_white", 0.25], ["tree_pine_wind", 0.2], ["tree_ash", 0.1],
				["tree_hawthorn", 0.1]],
		"trees_high": [["tree_pine_wind", 0.5], ["tree_birch_silver", 0.3], ["tree_rowan_white", 0.2]],
		"tree_high_above": 300.0,
		"trees_roadside": [["tree_birch_silver", 0.4], ["tree_rowan_white", 0.3], ["tree_pine_wind", 0.3]],
		"roadside_trees": 0.02,
		"specimens": [["cairn", 240, 9.0, 40.0], ["chime_post", 520, 6.5, 11.0]],
		# Ivory walls under pale slate and old gold.
		"house_walls": [[0.86, 0.83, 0.74, 1.0], [0.78, 0.76, 0.70, 1.0], [0.92, 0.90, 0.84, 0.0]],
		"house_roofs": [[0.44, 0.46, 0.50], [0.62, 0.52, 0.30]],
		"land_mix": [0.60, 0.59, 0.44, 0.42],
		"station_names": {"Settle": "Lowmere", "Horton-in-Ribblesdale": "Greywater", "Ribblehead": "Rainhead",
				"Dent": "Skyreach", "Garsdale": "Sunhaven"},
		"looks": {
			# Dawn: the sun low in the east-north-east (the right of a train going north), the sky clear.
			"morning": {"hour": 5.6, "sun_hour": 5.15, "dusk": 0.15, "top": [0.20, 0.36, 0.68], "low": [0.95, 0.84, 0.74],
					"sun": [1.0, 0.86, 0.66], "sun_power": 1.0, "fog": 0.03, "clouds": 0.1, "mist": 0.0,
					"sky": {"afterglow": 0.4, "glow": [1.0, 0.7, 0.4]}},
			# Moonrise: a great full moon where the dawn's sun stood, the cloud silver under it.
			"night": {"hour": 22.6, "sun_hour": 5.15, "dusk": 0.9, "top": [0.03, 0.05, 0.14], "low": [0.15, 0.19, 0.33],
					"sun": [0.74, 0.82, 1.0], "sun_power": 0.6, "sun_disc": 0.0, "fog": 0.03, "clouds": 0.08, "mist": 0.0,
					"fill": [0.02, 0.024, 0.035],
					"sky": {"moon": 1.0, "moon_bearing": 67.5, "moon_altitude": 9.9, "moon_size": 5.0, "moon_phase": 1.0,
							"stars": 1.0, "milky_way": 0.5, "afterglow": 0.0}},
		},
		"stages": {
			"curtains": [2],
			"later": "last",
			"list": [
				# Under the cloud: a lid of grey, a drizzle, no sun.
				{"deck": "lid", "rain": 0.3, "wet": 0.75, "fog": 0.2, "clouds": 1.0, "looks": {
					"morning": {"top": [0.40, 0.43, 0.48], "low": [0.55, 0.57, 0.60], "sun": [0.70, 0.72, 0.76],
							"sun_power": 0.35, "sun_disc": 0.0, "sky": {"afterglow": 0.0}},
					"night": {"top": [0.02, 0.025, 0.04], "low": [0.06, 0.07, 0.09], "sun_power": 0.15,
							"sky": {"moon": 0.0, "stars": 0.0, "milky_way": 0.0}}}},
				# Above it.
				{"deck": "sea"},
			],
		},
		"cloud_sea": {"level": 320.0, "margin": 26.0, "lid": 120.0, "spectre": 1.0, "spectre_film": 0.6},
		"cabin_light": {"sun": 1.0},
		"sightings": [
			# A golden eagle perched on a cairn of stones: once, on a later run (the third leg on).
			{"card": "cloud_eagle", "legs": "later", "side": 0.0, "near": 9.0, "far": 22.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A whale's back in the cloud, far off, once: on the way back, or in the credits.
			{"card": "sky_whale", "legs": "back", "credits": true, "on": "deck", "side": 0.0, "near": 320.0, "far": 1000.0,
					"sink": 4.0, "from": 0.02, "to": 0.98},
		],
	},
	# The Amber Autumn Valley: the Wye road's line and heights (as "wye"), and on it a valley at the height of an
	# autumn that does not end: beech, oak and maple in copper, russet and crimson, gold birch and larch, rust
	# bracken, drifts of fallen leaves, mossy standing stones, the arches of an aqueduct far off. Its three
	# tellings are a golden hour, a misty morning and a harvest moon; the low sun finds the cabin where the valley
	# lets it; a fox sits by the road on the way out, a stag stands on a ridge on the way back.
	# The Bioluminescent Exoplanet Drive: the Kirkstone road's own line over the pass and down to the lake, on a
	# world that never was: an indigo night under a ringed gas giant, the land dark, its plants glowing blue, cyan
	# and violet. They flare where the car's beams sweep them and fade behind it (the wake). Two tellings: Deep
	# night (the giant high in the east) and Violet dusk (the giant low, the sky's edge violet).
	"lumen": {
		"from": 40.0,
		"road_half": 2.9,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["lumen_moss_drift", 0.3], ["lumen_reed_drift", 0.22], ["lumen_cups", 0.18], ["lumen_bulbs", 0.16],
				["lumen_spiral", 0.14]],
		"bank": [["lumen_fan", 0.22], ["lumen_spiral", 0.2], ["lumen_bulbs", 0.18], ["lumen_tendril", 0.16],
				["lumen_cups", 0.12], ["lumen_reed_drift", 0.12]],
		"pasture": [["lumen_moss_drift", 0.36], ["lumen_reed_drift", 0.26], ["lumen_fan", 0.14], ["lumen_bulbs", 0.12],
				["lumen_tendril", 0.12]],
		"wood_floor": [["lumen_moss_drift", 0.34], ["lumen_spiral", 0.3], ["lumen_cups", 0.2], ["lumen_bulbs", 0.16]],
		"fell": [["lumen_moss_drift", 0.4], ["lumen_reed_drift", 0.3], ["lumen_fan", 0.16], ["lumen_tendril", 0.14]],
		"field_share": [0.34, 0.34, 0.4],
		"spacing": 0.3,
		"trees_low": [["tree_lumen_umbrella", 0.4], ["tree_lumen_coral", 0.36], ["tree_lumen_spire", 0.24]],
		"trees_high": [["tree_lumen_spire", 0.6], ["tree_lumen_coral", 0.4]],
		"tree_high_above": 300.0,
		"trees_roadside": [["tree_lumen_umbrella", 0.4], ["tree_lumen_coral", 0.34], ["tree_lumen_spire", 0.26]],
		"roadside_trees": 0.08,
		"specimens": [["lumen_pillar", 120, 8.0, 40.0]],
		# Dark stone houses with cold lit windows (an outpost's).
		"house_walls": [[0.16, 0.17, 0.22, 1.0], [0.12, 0.13, 0.18, 1.0], [0.20, 0.20, 0.26, 0.0]],
		"house_roofs": [[0.08, 0.09, 0.13], [0.10, 0.10, 0.15]],
		"land_mix": [0.05, 0.06, 0.12, 0.85],
		"water": {"deep": [0.004, 0.02, 0.05], "shallow": [0.01, 0.06, 0.10]},
		"looks": {
			# Deep night: the ringed giant high in the east, its light blue-white on the land.
			"night": {"hour": 23.5, "sun_hour": 7.5, "dusk": 1.0, "top": [0.012, 0.012, 0.06], "low": [0.06, 0.05, 0.17],
					"sun": [0.62, 0.72, 1.0], "sun_power": 0.34, "sun_disc": 0.0, "fog": 0.03, "clouds": 0.05, "mist": 0.35,
					"fill": [0.012, 0.014, 0.03],
					"sky": {"moon": 1.0, "moon_ringed": 1.0, "moon_bearing": 95.5, "moon_altitude": 30.0, "moon_size": 25.0,
							"moon_phase": 1.0, "stars": 1.0, "milky_way": 0.8, "afterglow": 0.0}},
			# Violet dusk: the giant low and vast in the east-north-east, the sky's edge violet.
			"dusk": {"hour": 22.2, "sun_hour": 5.4, "dusk": 0.9, "top": [0.03, 0.02, 0.10], "low": [0.24, 0.10, 0.34],
					"sun": [0.72, 0.66, 1.0], "sun_power": 0.4, "sun_disc": 0.0, "fog": 0.04, "clouds": 0.1, "mist": 0.6,
					"fill": [0.018, 0.014, 0.034],
					"sky": {"moon": 1.0, "moon_ringed": 1.0, "moon_bearing": 70.5, "moon_altitude": 11.9, "moon_size": 30.0,
							"moon_phase": 1.0, "stars": 0.8, "milky_way": 0.5, "afterglow": 0.3, "glow": [0.5, 0.2, 0.7]}},
		},
		# The wake: the plants keep 14 % of their glow till the car comes; 40 % once it has been up the road.
		"wake": {"base": 0.14, "base_back": 0.4},
		# The lake at the road's end glows.
		"stages": {"curtains": [], "list": [{"sea_light": 0.62}]},
		# Spores: they swirl round the car when the film is not the thing to look at.
		"motes": {"count": 110, "colours": [[0.3, 0.9, 1.0, 0.9], [0.62, 0.42, 1.0, 0.85], [0.4, 1.0, 0.8, 0.8]],
				"low": 0.4, "high": 9.0, "size": 0.35, "span": 46.0, "rise": 0.25, "when": "show", "level": 1.5},
		"cabin_light": {"sun": 0.25, "dark": [0.30, 0.62, 1.0, 0.2], "show": [0.55, 0.42, 1.0, 0.25]},
		"sightings": [
			# An alien creature like a floating bell with long trailing tendrils: once, on the way back.
			{"card": "lumen_drifter", "legs": "back", "side": 0.0, "near": 12.0, "far": 30.0, "rise": -3.0,
					"lift": 3.0, "from": 0.1, "to": 0.9, "scale": 1.0},
			# A tall thin four-legged alien creature with a glowing cyan crest and spots along its back: once, on a later run (the third leg on).
			{"card": "lumen_strider", "legs": "later", "side": 0.0, "near": 14.0, "far": 34.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.0},
			# A tall grazer with glowing flanks, standing by the road, once: on the way out.
			{"card": "lumen_grazer", "legs": "out", "credits": true, "side": 0.0, "near": 18.0, "far": 60.0, "rise": 1.0,
					"from": 0.2, "to": 0.85, "scale": 1.0},
		],
		"place_names": {"Ambleside": "Lowglow", "Kirkstone Pass": "Starfall Pass", "Hartsop": "Deepviolet",
				"Patterdale": "Glimmerdale", "Glenridding": "Tidelume", "*": ""},
	},
	# The Mushroom Hollow Road: the New Forest drives' line and heights (as "newforest"), and on them an old wood at
	# deep twilight where the mushrooms are the lamps: amber and turquoise caps, stumps tiered with glowing brackets,
	# moss dotted with spore lights, willows with embers in their roots, mushrooms as tall as trees, hollow oaks lit
	# from inside. The headlights wake them (the Exoplanet Drive's wake); the wood remembers on the way back.
	# Two tellings: Mushroom twilight and Owl-light.
	"hollow": {
		"from": 500.0,
		"road_half": 2.5,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["moss_glow_drift", 0.34], ["fern_dusk_drift", 0.28], ["shroom_amber_cluster", 0.2],
				["shroom_teal_tall", 0.18]],
		"bank": [["fern_dusk_drift", 0.3], ["moss_glow_drift", 0.24], ["shroom_amber_cluster", 0.18],
				["shroom_teal_tall", 0.16], ["shroom_shelf_stump", 0.12]],
		"pasture": [["moss_glow_drift", 0.42], ["fern_dusk_drift", 0.3], ["shroom_teal_tall", 0.14],
				["shroom_amber_cluster", 0.14]],
		"wood_floor": [["fern_dusk_drift", 0.32], ["moss_glow_drift", 0.3], ["shroom_amber_cluster", 0.16],
				["shroom_teal_tall", 0.12], ["shroom_shelf_stump", 0.1]],
		"fell": [["moss_glow_drift", 0.5], ["fern_dusk_drift", 0.34], ["shroom_teal_tall", 0.16]],
		"field_share": [0.6, 0.4, 0.5],
		"spacing": 0.3,
		"trees_low": [["tree_oak_hollow", 0.34], ["tree_willow_roots", 0.3], ["tree_shroom_giant", 0.2],
				["tree_ancient", 0.16]],
		"trees_high": [["tree_oak_hollow", 0.5], ["tree_shroom_giant", 0.3], ["tree_willow_roots", 0.2]],
		"tree_high_above": 9999.0,
		"trees_roadside": [["tree_willow_roots", 0.34], ["tree_oak_hollow", 0.3], ["tree_shroom_giant", 0.36]],
		"roadside_trees": 0.1,
		# Dark timber and thatch.
		"house_walls": [[0.22, 0.17, 0.13, 1.0], [0.30, 0.26, 0.20, 0.0], [0.18, 0.15, 0.13, 1.0]],
		"house_roofs": [[0.20, 0.16, 0.10], [0.16, 0.14, 0.10]],
		"land_mix": [0.05, 0.10, 0.06, 0.75],
		"water": {"deep": [0.01, 0.04, 0.04], "shallow": [0.03, 0.10, 0.09]},
		"looks": {
			# Mushroom twilight: the last green-blue light through the trees, mist low on the road.
			"dusk": {"hour": 21.8, "sun_hour": 5.4, "dusk": 0.86, "top": [0.03, 0.07, 0.12], "low": [0.12, 0.24, 0.24],
					"sun": [0.62, 0.86, 0.84], "sun_power": 0.36, "sun_disc": 0.0, "fog": 0.07, "clouds": 0.2, "mist": 1.0,
					"fill": [0.016, 0.03, 0.028],
					"sky": {"moon": 0.0, "stars": 0.5, "milky_way": 0.2, "afterglow": 0.3, "glow": [0.3, 0.7, 0.6]}},
			# Owl-light: full night, a thin moon, the mushrooms all the light there is.
			"night": {"hour": 23.6, "sun_hour": 6.4, "dusk": 1.0, "top": [0.008, 0.016, 0.03], "low": [0.03, 0.06, 0.07],
					"sun": [0.6, 0.78, 0.9], "sun_power": 0.2, "sun_disc": 0.0, "fog": 0.06, "clouds": 0.1, "mist": 0.8,
					"fill": [0.01, 0.016, 0.018],
					"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 0.7, "afterglow": 0.0}},
		},
		# The wake: the mushrooms keep 30 % of their glow till the car comes; 55 % once it has been up the road.
		"wake": {"base": 0.3, "base_back": 0.55},
		# Spores: they drift round the car when the film is not the thing to look at.
		"motes": {"count": 120, "colours": [[1.0, 0.72, 0.3, 0.9], [0.3, 1.0, 0.85, 0.85], [1.0, 0.86, 0.5, 0.8]],
				"low": 0.3, "high": 7.0, "size": 0.3, "span": 40.0, "rise": 0.3, "when": "show", "level": 1.5},
		"cabin_light": {"sun": 0.25, "dark": [0.4, 1.0, 0.8, 0.16], "show": [1.0, 0.7, 0.3, 0.25]},
		"sightings": [
			# A hedgehog beside two small softly glowing mushrooms: once, on the way back.
			{"card": "hollow_hedgehog", "legs": "back", "side": 0.0, "near": 3.0, "far": 5.0, "rise": -3.0,
					"lift": 1.0, "from": 0.1, "to": 0.9, "scale": 2.4},
			# A badger beside a softly glowing mushroom: once, on a later run (the third leg on).
			{"card": "hollow_badger", "legs": "later", "side": 0.0, "near": 7.0, "far": 14.0, "rise": -3.0,
					"lift": 0.5, "from": 0.1, "to": 0.9, "scale": 2.2},
			# An owl on a stump by the road, once: on the way out.
			{"card": "hollow_owl", "legs": "out", "credits": true, "side": 0.0, "near": 6.0, "far": 16.0, "rise": 0.0,
					"from": 0.2, "to": 0.85, "scale": 1.0},
		],
		"place_names": {"Mogshade Hill": "Mosshade", "Bolderwood Hill": "Boletewood", "Acres Down": "Sporefall",
				"*": ""},
	},
	# The Paper-Lantern Mountain Pass: the Snake Pass's line and heights (as "snake"), and on them a mountain road at
	# night marked on every bend by stone lanterns, with poles of crimson and gold paper lanterns, wayside shrines,
	# dark cedars, bamboo and wet ferns. Two tellings: Soft rain and Mountain mist. Sky lanterns in the show.
	"lanternpass": {
		"from": 150.0,
		"road_half": 3.3,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["fern_rain_drift", 0.6], ["sasa_drift", 0.4]],
		"bank": [["fern_rain_drift", 0.5], ["sasa_drift", 0.42], ["moss_rock", 0.08]],
		"pasture": [["sasa_drift", 0.5], ["fern_rain_drift", 0.4], ["moss_rock", 0.1]],
		"wood_floor": [["fern_rain_drift", 0.6], ["moss_rock", 0.2], ["sasa_drift", 0.2]],
		"fell": [["sasa_drift", 0.56], ["fern_rain_drift", 0.3], ["moss_rock", 0.14]],
		"field_share": [0.5, 0.4, 0.34],
		"trees_low": [["tree_cedar_dark", 0.4], ["tree_cedar_tall", 0.26], ["tree_bamboo_grove", 0.18],
				["tree_pine_cloud", 0.1], ["tree_maple_fresh", 0.06]],
		"trees_high": [["tree_cedar_tall", 0.5], ["tree_cedar_dark", 0.36], ["tree_pine_cloud", 0.14]],
		"tree_high_above": 380.0,
		"trees_roadside": [["tree_cedar_dark", 0.5], ["tree_cedar_tall", 0.3], ["tree_bamboo_grove", 0.2]],
		"roadside_trees": 0.09,
		# The lanterns: stone ones close by the road's edge all the way (they mark the bends), poles of paper lanterns
		# a little further out, a shrine now and then.
		"specimens": [["lantern_stone", 3, 3.9, 4.3], ["lantern_pole_red", 9, 4.4, 6.0],
				["lantern_pole_gold", 13, 4.6, 7.0], ["wayside_shrine", 120, 6.0, 10.0]],
		# Dark timber and pale plaster under grey tiles.
		"house_walls": [[0.24, 0.18, 0.14, 1.0], [0.72, 0.68, 0.60, 0.0], [0.20, 0.16, 0.14, 1.0]],
		"house_roofs": [[0.16, 0.17, 0.19], [0.20, 0.20, 0.22]],
		"land_mix": [0.05, 0.09, 0.07, 0.6],
		"water": {"deep": [0.01, 0.03, 0.05], "shallow": [0.03, 0.08, 0.10]},
		"looks": {
			# Soft rain: a dark wet night, cloud on the tops.
			"night": {"hour": 23.2, "sun_hour": 6.0, "dusk": 1.0, "top": [0.012, 0.016, 0.03], "low": [0.05, 0.06, 0.09],
					"sun": [0.6, 0.68, 0.9], "sun_power": 0.16, "sun_disc": 0.0, "fog": 0.09, "clouds": 0.9, "mist": 0.8,
					"fill": [0.012, 0.014, 0.02], "weather": "rain",
					"sky": {"moon": 0.0, "stars": 0.0, "milky_way": 0.0, "afterglow": 0.0}},
			# Mountain mist: a dry night, a half moon through thin cloud, mist in the valleys.
			"dusk": {"hour": 22.4, "sun_hour": 5.6, "dusk": 0.94, "top": [0.02, 0.03, 0.07], "low": [0.10, 0.11, 0.18],
					"sun": [0.78, 0.82, 1.0], "sun_power": 0.3, "sun_disc": 0.0, "fog": 0.07, "clouds": 0.35, "mist": 1.0,
					"fill": [0.016, 0.018, 0.03],
					"sky": {"moon": 1.0, "moon_bearing": 150.0, "moon_altitude": 34.0, "moon_size": 2.4, "moon_phase": 1.0,
							"stars": 0.6, "milky_way": 0.2, "afterglow": 0.0}},
		},
		# Sky lanterns: they rise round the road when the film is not the thing to look at.
		"motes": {"count": 120, "colours": [[1.0, 0.56, 0.22, 0.95], [1.0, 0.76, 0.36, 0.9], [1.0, 0.36, 0.24, 0.9]],
				"low": 2.0, "high": 30.0, "size": 1.4, "span": 90.0, "rise": 0.5, "when": "show", "level": 1.6},
		"cabin_light": {"sun": 0.25, "dark": [1.0, 0.62, 0.3, 0.2], "show": [1.0, 0.56, 0.26, 0.3]},
		"sightings": [
			# A white crane standing in the rain beside a small glowing paper lantern: once, on the way back.
			{"card": "pass_crane", "legs": "back", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A small dark mountain deer standing beside a small glowing stone lantern: once, on a later run (the third leg on).
			{"card": "pass_deer", "legs": "later", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A white fox sitting by the road, once: on the way out.
			{"card": "white_fox", "legs": "out", "credits": true, "side": 0.0, "near": 6.0, "far": 16.0, "rise": 0.0,
					"from": 0.2, "to": 0.85, "scale": 1.0},
		],
		"place_names": {"Glossop": "Lanterngate", "Snake Pass": "Fox Pass", "*": ""},
	},
	# The Coral Highway (the Sunken Forest): the Exmoor coast road's line and heights (as "exmoor"), and on them a
	# road along a sea bed's shelf: kelp as tall as trees, coral spires and fans, brain corals, anemones, sponges, sea
	# grass; teal water for air, thick with haze; plankton rising; a manta ray, a jellyfish. The real sea below the
	# road is the abyss, with its own cold light. Two tellings: Sunlit shallows and The abyss.
	"coral": {
		"from": 3300.0,
		"road_half": 3.1,
		"sea": 0.6,
		"wall_below": -1000.0,
		"fell_above": 250.0,
		"verge": [["seagrass_drift", 0.5], ["anemone_drift", 0.3], ["tube_sponges", 0.2]],
		"bank": [["seagrass_drift", 0.42], ["anemone_drift", 0.26], ["coral_fan", 0.1], ["tube_sponges", 0.14],
				["coral_brain", 0.08]],
		"fell": [["seagrass_drift", 0.5], ["coral_brain", 0.16], ["anemone_drift", 0.18], ["coral_fan", 0.16]],
		"pasture": [["seagrass_drift", 0.54], ["anemone_drift", 0.22], ["tube_sponges", 0.14], ["coral_fan", 0.1]],
		"wood_floor": [["seagrass_drift", 0.4], ["anemone_drift", 0.3], ["coral_fan", 0.3]],
		"field_share": [0.4, 0.3, 0.3],
		"trees_low": [["kelp_tall", 0.4], ["kelp_glow", 0.3], ["coral_spire", 0.3]],
		"trees_high": [["coral_spire", 0.5], ["kelp_tall", 0.3], ["kelp_glow", 0.2]],
		"tree_high_above": 300.0,
		"trees_roadside": [["kelp_tall", 0.4], ["kelp_glow", 0.34], ["coral_spire", 0.26]],
		"roadside_trees": 0.09,
		# A drowned village's stone.
		"house_walls": [[0.20, 0.30, 0.30, 1.0], [0.26, 0.36, 0.34, 1.0], [0.16, 0.26, 0.28, 1.0]],
		"house_roofs": [[0.10, 0.22, 0.22], [0.14, 0.26, 0.24]],
		"land_mix": [0.20, 0.34, 0.32, 0.8],
		"water": {"deep": [0.0, 0.04, 0.06], "shallow": [0.02, 0.12, 0.14]},
		"sea_water": {"deep": [0.0, 0.03, 0.06], "shallow": [0.01, 0.10, 0.14]},
		"looks": {
			# Sunlit shallows: the light comes down green-gold from above; teal haze close in.
			"afternoon": {"hour": 12.5, "sun_hour": 12.5, "dusk": 0.25, "top": [0.03, 0.30, 0.36], "low": [0.06, 0.40, 0.42],
					"sun": [0.70, 1.0, 0.86], "sun_power": 0.7, "sun_disc": 0.0, "fog": 0.34, "clouds": 0.0, "mist": 0.6,
					"fill": [0.03, 0.10, 0.11],
					"sky": {"moon": 0.0, "stars": 0.0, "milky_way": 0.0, "afterglow": 0.0}},
			# The abyss: deep water; the corals' own light, and the car's beams.
			"night": {"hour": 23.5, "sun_hour": 12.5, "dusk": 1.0, "top": [0.0, 0.03, 0.06], "low": [0.01, 0.07, 0.10],
					"sun": [0.4, 0.8, 0.9], "sun_power": 0.16, "sun_disc": 0.0, "fog": 0.2, "clouds": 0.0, "mist": 0.5,
					"fill": [0.008, 0.02, 0.028],
					"sky": {"moon": 0.0, "stars": 0.0, "milky_way": 0.0, "afterglow": 0.0}},
		},
		"stages": {"curtains": [], "list": [{"sea_light": 0.5}]},
		# Plankton: points of pale light that rise, all the time.
		"motes": {"count": 110, "colours": [[0.7, 1.0, 0.95, 0.7], [0.5, 0.95, 1.0, 0.6], [0.9, 1.0, 0.8, 0.6]],
				"low": 0.4, "high": 12.0, "size": 0.22, "span": 50.0, "rise": 0.4, "when": "always", "level": 0.9},
		"cabin_light": {"sun": 0.5, "dark": [0.3, 0.9, 0.9, 0.2], "show": [0.4, 1.0, 0.9, 0.3]},
		"sightings": [
			# A green sea turtle swimming: once, on a later run (the third leg on).
			{"card": "sea_turtle", "legs": "later", "side": 0.0, "near": 14.0, "far": 30.0, "rise": -3.0,
					"lift": 3.5, "from": 0.1, "to": 0.9, "scale": 2.0},
			# A manta ray gliding over the shelf, once: on the way out.
			{"card": "manta_ray", "legs": "out", "credits": true, "side": 0.0, "near": 22.0, "far": 70.0, "rise": 0.0,
					"lift": 7.0, "from": 0.2, "to": 0.85, "scale": 1.0},
			# A great jellyfish by the road, once: on the way back.
			{"card": "jellyfish", "legs": "back", "side": 0.0, "near": 9.0, "far": 26.0, "rise": 0.0, "lift": 3.0,
					"from": 0.15, "to": 0.85, "scale": 1.0},
		],
		"place_names": {"Porlock": "Pearl Gate", "Oare": "Kelpstead", "Lynmouth": "Coralmouth", "*": ""},
	},
	# The Midnight Clockwork Express: the Hope Valley line's track and heights (as "hope"), and on them a night
	# train through a valley of brass and gaslight: gas lamps by the line, copper-leaved trees, firs with sparks in
	# them, great cogs half sunk in the moss, astrolabes, clock towers with lit faces. Two tunnels are curtains:
	# beyond the first long one a great moon has risen; beyond the second it is midnight, the stars thick. Two
	# tellings: Gaslight evening and The small hours.
	"clockwork": {
		"from": 40.0,
		"rail_track": "jointed",
		"wall_below": -1000.0,
		"fell_above": 330.0,
		"fell": [["grass_bronze_drift", 0.62], ["thistle_brass", 0.2], ["moss_rock", 0.18]],
		"pasture": [["grass_bronze_drift", 0.72], ["thistle_brass", 0.2], ["moss_rock", 0.08]],
		"bank": [["grass_bronze_drift", 0.6], ["thistle_brass", 0.26], ["moss_rock", 0.14]],
		"wood_floor": [["grass_bronze_drift", 0.7], ["moss_rock", 0.3]],
		"field_share": [0.5, 0.32, 0.18],
		"trees_low": [["tree_copperleaf", 0.5], ["tree_fir_night", 0.5]],
		"trees_high": [["tree_fir_night", 0.8], ["tree_copperleaf", 0.2]],
		"tree_high_above": 280.0,
		"trees_roadside": [["tree_copperleaf", 0.55], ["tree_fir_night", 0.45]],
		"roadside_trees": 0.07,
		# Gas lamps beside the line; cogs, astrolabes and clock towers further off.
		"specimens": [["lamp_gas", 8, 7.0, 10.0], ["gear_half", 150, 14.0, 40.0], ["astrolabe", 420, 18.0, 50.0],
				["clock_tower", 520, 40.0, 140.0]],
		# Soot-dark brick and warm stone under slate.
		"house_walls": [[0.30, 0.20, 0.15, 1.0], [0.40, 0.33, 0.24, 1.0], [0.22, 0.18, 0.16, 1.0]],
		"house_roofs": [[0.14, 0.15, 0.18], [0.20, 0.14, 0.10]],
		"land_mix": [0.20, 0.17, 0.10, 0.6],
		"water": {"deep": [0.01, 0.02, 0.05], "shallow": [0.06, 0.07, 0.12]},
		"station_names": {"Sheffield": "Brasswick", "Dore and Totley": "Cogsworth Road", "Grindleford": "Pendulum Halt",
				"Hathersage": "Lamplighters", "Bamford": "Mainspring", "Hope": "Escapement", "Edale": "Orrery Vale",
				"Chinley": "Chimeley", "Hazel Grove": "Copper Grove", "Woodsmoor": "Flywheel Moor",
				"Davenport": "Ratchet Lane", "Stockport": "Great Viaduct", "Heaton Chapel": "Bell Chapel",
				"Levenshulme": "Tinkers Halt", "Ardwick": "Foundry Sidings", "Manchester Piccadilly": "Meridian Central",
				"Manchester Oxford Road": "Midnight Terminus"},
		"services": {
			"stopping": ["Cogsworth Road", "Pendulum Halt", "Lamplighters", "Mainspring", "Escapement", "Orrery Vale",
					"Chimeley", "Great Viaduct", "Meridian Central"],
			"fast": ["Great Viaduct", "Meridian Central"],
		},
		"looks": {
			# Gaslight evening: the last of a brass-coloured dusk in the north-west.
			"dusk": {"hour": 21.2, "sun_hour": 20.2, "dusk": 0.6, "top": [0.07, 0.09, 0.22], "low": [0.72, 0.44, 0.22],
					"sun": [1.0, 0.66, 0.36], "sun_power": 0.5, "sun_disc": 0.0, "fog": 0.06, "clouds": 0.25, "mist": 0.6,
					"fill": [0.045, 0.035, 0.03],
					"sky": {"moon": 0.0, "stars": 0.25, "afterglow": 0.6, "glow": [1.0, 0.6, 0.25]}},
			# The small hours: night from the first.
			"night": {"hour": 1.5, "sun_hour": 6.0, "dusk": 1.0, "top": [0.012, 0.016, 0.05], "low": [0.07, 0.07, 0.14],
					"sun": [0.82, 0.86, 1.0], "sun_power": 0.26, "sun_disc": 0.0, "fog": 0.04, "clouds": 0.1, "mist": 0.5,
					"fill": [0.016, 0.016, 0.026],
					"sky": {"moon": 1.0, "moon_bearing": 250.0, "moon_altitude": 24.0, "moon_size": 4.0, "moon_phase": 0.8,
							"stars": 0.8, "milky_way": 0.3, "afterglow": 0.0}},
		},
		# Totley tunnel (the fourth) and Cowburn tunnel (the fifth) are curtains. Once changed it stays.
		"stages": {"curtains": [4, 5], "later": "last", "later_from": 1,
				"list": [{}, {"looks": {
					# Moonrise: a great amber moon low over the valley.
					"dusk": {"hour": 22.6, "sun_hour": 5.6, "dusk": 0.95, "top": [0.02, 0.03, 0.09], "low": [0.16, 0.11, 0.12],
							"sun": [1.0, 0.82, 0.6], "sun_power": 0.34, "sun_disc": 0.0, "fog": 0.05, "clouds": 0.15,
							"mist": 0.6, "fill": [0.024, 0.02, 0.022],
							"sky": {"moon": 1.0, "moon_bearing": 255.0, "moon_altitude": 9.0, "moon_size": 9.0,
									"moon_phase": 1.0, "stars": 0.6, "milky_way": 0.15, "afterglow": 0.0}},
					"night": {"hour": 2.5, "sun_hour": 6.0, "dusk": 1.0, "top": [0.01, 0.014, 0.05], "low": [0.06, 0.07, 0.15],
							"sun": [0.82, 0.86, 1.0], "sun_power": 0.3, "sun_disc": 0.0, "fog": 0.04, "clouds": 0.05,
							"mist": 0.6, "fill": [0.016, 0.018, 0.03],
							"sky": {"moon": 1.0, "moon_bearing": 262.0, "moon_altitude": 14.0, "moon_size": 6.0,
									"moon_phase": 0.8, "stars": 1.0, "milky_way": 0.6, "afterglow": 0.0}}}},
				{"looks": {
					# Midnight: the moon high and silver, the stars thick.
					"dusk": {"hour": 0.0, "sun_hour": 6.0, "dusk": 1.0, "top": [0.008, 0.012, 0.045], "low": [0.06, 0.07, 0.15],
							"sun": [0.84, 0.88, 1.0], "sun_power": 0.36, "sun_disc": 0.0, "fog": 0.03, "clouds": 0.05,
							"mist": 0.4, "fill": [0.018, 0.02, 0.032],
							"sky": {"moon": 1.0, "moon_bearing": 285.0, "moon_altitude": 26.0, "moon_size": 6.0,
									"moon_phase": 1.0, "stars": 1.0, "milky_way": 0.7, "afterglow": 0.0}},
					# First light: a thin brass line in the north-east, the moon going down.
					"night": {"hour": 4.4, "sun_hour": 5.2, "dusk": 0.8, "top": [0.03, 0.05, 0.14], "low": [0.50, 0.34, 0.22],
							"sun": [1.0, 0.76, 0.52], "sun_power": 0.4, "sun_disc": 0.0, "fog": 0.06, "clouds": 0.15,
							"mist": 0.9, "fill": [0.03, 0.028, 0.03],
							"sky": {"moon": 0.6, "moon_bearing": 290.0, "moon_altitude": 6.0, "moon_size": 6.0,
									"moon_phase": 0.8, "stars": 0.35, "milky_way": 0.1, "afterglow": 0.5,
									"glow": [1.0, 0.62, 0.3]}}}}]},
		"cabin_light": {"sun": 0.3, "dark": [1.0, 0.72, 0.4, 0.2], "station": [1.0, 0.76, 0.44, 0.3],
				"show": [1.0, 0.7, 0.36, 0.3]},
		# Sparks from the gaslights and the works, in the show.
		"motes": {"count": 90, "colours": [[1.0, 0.72, 0.3, 0.8], [1.0, 0.85, 0.5, 0.7], [1.0, 0.56, 0.2, 0.7]],
				"low": 0.5, "high": 9.0, "size": 0.2, "span": 50.0, "rise": 0.5, "when": "show", "level": 1.0},
		"sightings": [
			# A mechanical owl made of brass with glowing amber eyes: once, on the way back.
			{"card": "brass_owl", "legs": "back", "side": 0.0, "near": 8.0, "far": 16.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 2.6},
			# A mechanical fox made of copper and brass with glowing amber eyes: once, on a later run (the third leg on).
			{"card": "brass_fox", "legs": "later", "side": 0.0, "near": 8.0, "far": 16.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 2.0},
			# A great stag of brass clockwork (twice a stag's size, lit from within) by the line, once: on the way out.
			{"card": "brass_stag", "legs": "out", "credits": true, "side": 0.0, "near": 9.0, "far": 18.0, "rise": 0.0,
					"from": 0.25, "to": 0.85, "scale": 2.4},
		],
	},
	# The Red Canyon Road: the Llanberis Pass road's line and heights (as "llanberis"), and on them a desert
	# canyon: red sandstone, twisted junipers, sage and golden grass, agaves and cactus in flower; arches, spires
	# and broken obelisks; cottonwoods and palms low down by turquoise water. An ibex on a rock. Two tellings:
	# Golden hour and Desert stars.
	"canyon": {
		"from": 250.0,
		"road_half": 3.0,
		"wall_below": -1000.0,
		"fell_above": 150.0,
		"verge": [["red_grass_drift", 0.56], ["sage_drift", 0.4], ["cactus_bloom", 0.04]],
		"bank": [["sage_drift", 0.48], ["red_grass_drift", 0.38], ["agave", 0.08], ["cactus_bloom", 0.06]],
		"fell": [["sage_drift", 0.52], ["red_grass_drift", 0.36], ["agave", 0.07], ["cactus_bloom", 0.05]],
		"pasture": [["red_grass_drift", 0.56], ["sage_drift", 0.38], ["cactus_bloom", 0.03], ["agave", 0.03]],
		"wood_floor": [["red_grass_drift", 0.6], ["sage_drift", 0.4]],
		"field_share": [0.3, 0.2, 0.0],
		"trees_low": [["tree_cottonwood_gold", 0.5], ["tree_palm_oasis", 0.3], ["tree_juniper_twisted", 0.2]],
		"trees_high": [["tree_juniper_twisted", 1.0]],
		"tree_high_above": 200.0,
		"trees_roadside": [["tree_juniper_twisted", 0.6], ["tree_cottonwood_gold", 0.4]],
		"roadside_trees": 0.04,
		"specimens": [["sandstone_spire", 70, 24.0, 90.0], ["sandstone_arch", 160, 30.0, 110.0],
				["obelisk_ruin", 220, 9.0, 30.0]],
		# Adobe and pale stone under flat clay roofs.
		"house_walls": [[0.76, 0.52, 0.36, 0.0], [0.66, 0.42, 0.28, 1.0], [0.84, 0.70, 0.54, 0.0]],
		"house_roofs": [[0.50, 0.28, 0.18], [0.42, 0.25, 0.17]],
		"land_mix": [0.66, 0.31, 0.17, 0.85],
		"water": {"deep": [0.02, 0.20, 0.24], "shallow": [0.16, 0.56, 0.54]},
		"looks": {
			# Golden hour: a low sun in the west-north-west, the rock on fire.
			"golden": {"hour": 19.4, "sun_hour": 19.0, "dusk": 0.2, "top": [0.22, 0.38, 0.72], "low": [0.99, 0.70, 0.42],
					"sun": [1.0, 0.70, 0.42], "sun_power": 1.25, "fog": 0.035, "clouds": 0.12, "mist": 0.0,
					"fill": [0.10, 0.06, 0.05],
					"sky": {"moon": 0.0, "afterglow": 0.5, "glow": [1.0, 0.58, 0.3]}},
			# Desert stars: a clear moonless night, the Milky Way over the canyon.
			"night": {"hour": 23.5, "sun_hour": 6.0, "dusk": 1.0, "top": [0.012, 0.018, 0.06], "low": [0.10, 0.07, 0.10],
					"sun": [0.80, 0.84, 1.0], "sun_power": 0.14, "sun_disc": 0.0, "fog": 0.02, "clouds": 0.0, "mist": 0.0,
					"fill": [0.012, 0.011, 0.014],
					"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 1.0, "afterglow": 0.25, "glow": [0.9, 0.4, 0.3]}},
		},
		# Dust in the low light, near the road, all the time.
		"motes": {"count": 70, "colours": [[1.0, 0.82, 0.56, 0.4], [1.0, 0.72, 0.44, 0.35]],
				"low": 0.3, "high": 5.0, "size": 0.16, "span": 40.0, "rise": 0.1, "when": "always", "level": 0.5},
		"cabin_light": {"sun": 0.9, "dark": [1.0, 0.6, 0.36, 0.12], "show": [1.0, 0.62, 0.36, 0.25]},
		"sightings": [
			# A desert tortoise on a flat red rock: once, on the way back.
			{"card": "canyon_tortoise", "legs": "back", "side": 0.0, "near": 5.0, "far": 9.0, "rise": -3.0,
					"lift": 1.2, "from": 0.1, "to": 0.9, "scale": 2.6},
			# A coyote sitting on a red rock: once, on a later run (the third leg on).
			{"card": "canyon_coyote", "legs": "later", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.7},
			# An ibex standing on its rock, once: on the way out.
			{"card": "canyon_ibex", "legs": "out", "credits": true, "side": 0.0, "near": 8.0, "far": 16.0, "rise": 0.0,
					"from": 0.15, "to": 0.85, "scale": 2.2},
		],
		"place_names": {"Capel Curig": "Cottonwood Wells", "Pen-y-Pass": "Echo Summit", "Nant Peris": "Arch Rock",
				"Llanberis": "Mirror Oasis", "*": ""},
	},
	# The Winter Glass Kingdom: the Hartside road's line and heights (as "hartside"), snow lying, and on it a
	# kingdom of ice: lanterns of ice with a candle in each beside the road, arches of ice, firs hung with lights,
	# castles of blue ice far off with gold in their windows. A reindeer. Two tellings: Diamond night and Blue hour.
	"winterglass": {
		"from": 250.0,
		"road_half": 3.2,
		"snow": 1.0,
		"wall_below": -1000.0,
		"fell_above": 330.0,
		"verge": [["snow_tussock", 0.64], ["rushes_snow", 0.32], ["ice_shards", 0.04]],
		"bank": [["snow_tussock", 0.54], ["rushes_snow", 0.2], ["heather_snow", 0.22], ["ice_shards", 0.04]],
		"fell": [["snow_tussock", 0.52], ["heather_snow", 0.3], ["rushes_snow", 0.155], ["ice_shards", 0.025]],
		"pasture": [["snow_tussock", 0.64], ["rushes_snow", 0.32], ["ice_shards", 0.04]],
		"field_share": [0.16, 0.12, 0.0],
		"spacing": 0.5,
		"trees_low": [["tree_fir_lights", 0.4], ["tree_spruce_snow", 0.3], ["tree_birch_snow", 0.3]],
		"trees_high": [["tree_spruce_snow", 0.5], ["tree_fir_lights", 0.3], ["tree_pine_snow", 0.2]],
		"tree_high_above": 300.0,
		"trees_roadside": [["tree_fir_lights", 0.5], ["tree_birch_snow", 0.5]],
		"roadside_trees": 0.08,
		"specimens": [["ice_lamp", 5, 4.2, 4.7], ["ice_arch", 150, 9.0, 24.0], ["ice_spire", 110, 16.0, 60.0],
				["ice_castle", 240, 150.0, 420.0]],
		# Pale stone and blue ice.
		"house_walls": [[0.70, 0.78, 0.86, 0.0], [0.56, 0.66, 0.78, 0.0], [0.84, 0.86, 0.90, 0.0]],
		"house_roofs": [[0.80, 0.84, 0.90], [0.62, 0.70, 0.82]],
		"looks": {
			# Diamond night: a high full moon on the snow, the stars thick.
			"night": {"hour": 23.5, "sun_hour": 12.0, "dusk": 1.0, "top": [0.01, 0.02, 0.07], "low": [0.08, 0.11, 0.22],
					"sun": [0.78, 0.86, 1.0], "sun_power": 0.5, "sun_disc": 0.0, "fog": 0.02, "clouds": 0.05, "mist": 0.2,
					"fill": [0.03, 0.04, 0.065],
					"sky": {"moon": 1.0, "moon_bearing": 150.0, "moon_altitude": 38.0, "moon_size": 3.0, "moon_phase": 1.0,
							"stars": 1.0, "milky_way": 0.5, "afterglow": 0.0}},
			# Blue hour: the sun just down, the snow blue, a rose line in the south-west.
			"dusk": {"hour": 16.6, "sun_hour": 15.8, "dusk": 0.5, "top": [0.10, 0.18, 0.44], "low": [0.92, 0.62, 0.66],
					"sun": [0.72, 0.80, 1.0], "sun_power": 0.75, "sun_disc": 0.0, "fog": 0.05, "clouds": 0.2, "mist": 0.5,
					"fill": [0.06, 0.075, 0.12],
					"sky": {"moon": 0.6, "moon_bearing": 110.0, "moon_altitude": 14.0, "moon_size": 3.0, "moon_phase": 1.0,
							"stars": 0.3, "afterglow": 0.6, "glow": [1.0, 0.56, 0.6]}},
		},
		# Ice dust in the air, glittering, near the road, all the time.
		"motes": {"count": 110, "colours": [[0.9, 0.96, 1.0, 0.8], [0.7, 0.86, 1.0, 0.7], [1.0, 1.0, 1.0, 0.8]],
				"low": 0.3, "high": 7.0, "size": 0.12, "span": 44.0, "rise": -0.15, "when": "always", "level": 0.9},
		"cabin_light": {"sun": 0.4, "dark": [0.6, 0.76, 1.0, 0.2], "show": [1.0, 0.8, 0.56, 0.3]},
		"sightings": [
			# A white mountain hare sitting upright on snow: once, on the way back.
			{"card": "winter_hare", "legs": "back", "side": 0.0, "near": 6.0, "far": 14.0, "rise": -3.0,
					"lift": 0.4, "from": 0.1, "to": 0.9, "scale": 2.6},
			# A swan carved from clear ice: once, on a later run (the third leg on).
			{"card": "ice_swan", "legs": "later", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A reindeer in the snow, once: on the way out.
			{"card": "reindeer", "legs": "out", "credits": true, "side": 0.0, "near": 8.0, "far": 18.0, "rise": 0.0,
					"from": 0.15, "to": 0.85, "scale": 1.5},
		],
		"place_names": {"Melmerby": "Frostgate", "Hartside": "Crown Pass", "Alston": "Glasshaven", "*": ""},
	},
	# The Solarpunk Valley Road: the Fosse Way's line and heights (as "fosse"), and on them a green valley of a
	# kinder future: lavender and poppies by the road, orchards and poplars, white terraced houses with gardens on
	# every balcony, glass garden domes, tall white wind turbines on the skyline. A stork. Two tellings: Summer
	# morning and Golden evening.
	"solarpunk": {
		"from": 200.0,
		"road_half": 3.1,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["lavender_drift", 0.3], ["poppy_drift", 0.22], ["grass_drift", 0.3], ["buttercup_drift", 0.18]],
		"bank": [["grass_drift", 0.36], ["lavender_drift", 0.26], ["poppy_drift", 0.2], ["buttercup_drift", 0.18]],
		"fell": [["grass_drift", 0.5], ["buttercup_drift", 0.26], ["poppy_drift", 0.24]],
		"pasture": [["grass_drift", 0.44], ["poppy_drift", 0.2], ["buttercup_drift", 0.2], ["lavender_drift", 0.16]],
		"wood_floor": [["grass_drift", 0.7], ["buttercup_drift", 0.3]],
		"field_share": [0.5, 0.5, 0.35],
		"spacing": 0.4,
		"trees_low": [["tree_orchard", 0.4], ["tree_poplar", 0.3], ["tree_oak", 0.2], ["tree_birch", 0.1]],
		"trees_high": [["tree_poplar", 0.5], ["tree_oak", 0.3], ["tree_birch", 0.2]],
		"trees_roadside": [["tree_orchard", 0.5], ["tree_poplar", 0.5]],
		"roadside_trees": 0.07,
		"specimens": [["eco_house", 80, 14.0, 40.0], ["glass_dome", 110, 14.0, 44.0],
				["wind_turbine", 45, 140.0, 520.0]],
		# White walls under dark solar roofs.
		"house_walls": [[0.92, 0.92, 0.88, 0.0], [0.86, 0.88, 0.84, 0.0], [0.94, 0.90, 0.82, 0.0]],
		"house_roofs": [[0.10, 0.14, 0.24], [0.14, 0.18, 0.28]],
		"land_mix": [0.30, 0.52, 0.22, 0.35],
		"water": {"deep": [0.03, 0.22, 0.30], "shallow": [0.20, 0.56, 0.58]},
		"looks": {
			# Summer morning: a clear sun in the east, a few high clouds.
			"morning": {"hour": 8.6, "sun_hour": 8.4, "dusk": 0.0, "top": [0.22, 0.50, 0.92], "low": [0.80, 0.90, 0.98],
					"sun": [1.0, 0.97, 0.90], "sun_power": 1.25, "fog": 0.012, "clouds": 0.22, "mist": 0.15},
			# Golden evening: a low sun in the west-north-west.
			"golden": {"hour": 19.6, "sun_hour": 19.3, "dusk": 0.18, "top": [0.28, 0.46, 0.80], "low": [0.99, 0.80, 0.52],
					"sun": [1.0, 0.80, 0.52], "sun_power": 1.1, "fog": 0.03, "clouds": 0.2, "mist": 0.3,
					"sky": {"afterglow": 0.4, "glow": [1.0, 0.68, 0.36]}},
		},
		# Pollen and thistledown in the sun, near the road, all the time.
		"motes": {"count": 70, "colours": [[1.0, 0.98, 0.84, 0.5], [1.0, 1.0, 1.0, 0.45]],
				"low": 0.4, "high": 5.0, "size": 0.14, "span": 40.0, "rise": 0.12, "when": "always", "level": 0.5},
		"cabin_light": {"sun": 1.0, "show": [1.0, 0.94, 0.8, 0.2]},
		"sightings": [
			# A brown hare sitting upright among wildflowers: once, on the way back.
			{"card": "meadow_hare", "legs": "back", "side": 0.0, "near": 6.0, "far": 14.0, "rise": -3.0,
					"lift": 0.5, "from": 0.1, "to": 0.9, "scale": 2.6},
			# A white and leaf-green hot-air balloon with a wicker basket: once, on a later run (the third leg on).
			{"card": "white_balloon", "legs": "later", "side": 0.0, "near": 60.0, "far": 180.0, "rise": -3.0,
					"lift": 30.0, "from": 0.1, "to": 0.9, "scale": 1.0},
			# A white stork in the grass, once: on the way out.
			{"card": "white_stork", "legs": "out", "credits": true, "side": 0.0, "near": 8.0, "far": 18.0, "rise": 0.0,
					"from": 0.15, "to": 0.85, "scale": 1.5},
		],
		"place_names": {"Stow-on-the-Wold": "Sunmarket", "Bourton-on-the-Water": "Watermeadows",
				"Northleach": "Orchard Cross", "Fossebridge": "Greenbridge", "Fosse Cross": "Windrow", "*": ""},
	},
	# The Salt Flats of a Dying Star: the North Norfolk coast road's line and heights (as "norfolk": flat), and on
	# them a white salt flat under a crimson sun: salt ridges and crystals, red salt shrubs, bleached dead trees,
	# spires of pink salt and ruined brass dishes far off; the sea is a still dark mirror. The road is mirror-wet.
	# A flamingo. Two tellings: Blood sun and Mirror of stars.
	"saltflat": {
		"from": 200.0,
		"road_half": 3.1,
		"sea": 0.9,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["salt_ridge_drift", 0.74], ["salt_crystals", 0.16], ["shrub_red_salt", 0.1]],
		"bank": [["salt_ridge_drift", 0.7], ["salt_crystals", 0.18], ["shrub_red_salt", 0.12]],
		"pasture": [["salt_ridge_drift", 0.8], ["salt_crystals", 0.12], ["shrub_red_salt", 0.08]],
		"fell": [["salt_ridge_drift", 0.7], ["salt_crystals", 0.2], ["shrub_red_salt", 0.1]],
		"marsh_below": 3.2,
		"marsh": [["salt_ridge_drift", 0.6], ["shrub_red_salt", 0.3], ["salt_crystals", 0.1]],
		"wood_floor": [["salt_ridge_drift", 0.8], ["salt_crystals", 0.2]],
		"field_share": [0.3, 0.3, 0.1],
		"spacing": 0.4,
		"trees_low": [["tree_dead_white", 1.0]],
		"trees_high": [["tree_dead_white", 1.0]],
		"tree_high_above": 9999.0,
		"trees_roadside": [["tree_dead_white", 1.0]],
		"roadside_trees": 0.012,
		"specimens": [["salt_spire", 60, 30.0, 160.0], ["brass_dish", 260, 60.0, 220.0]],
		# Salt-white ruins.
		"house_walls": [[0.86, 0.80, 0.78, 0.0], [0.74, 0.66, 0.64, 0.0], [0.90, 0.86, 0.84, 0.0]],
		"house_roofs": [[0.50, 0.36, 0.34], [0.42, 0.30, 0.30]],
		"land_mix": [0.90, 0.86, 0.86, 0.94],
		"water": {"deep": [0.03, 0.01, 0.02], "shallow": [0.16, 0.06, 0.07]},
		"sea_water": {"deep": [0.03, 0.01, 0.02], "shallow": [0.18, 0.06, 0.07]},
		"looks": {
			# Blood sun: a crimson sun on the western horizon, the salt rose-red.
			"dusk": {"hour": 20.9, "sun_hour": 20.2, "dusk": 0.4, "top": [0.16, 0.05, 0.14], "low": [0.98, 0.26, 0.14],
					"sun": [1.0, 0.30, 0.20], "sun_power": 1.0, "sun_disc": 1.0, "fog": 0.03, "clouds": 0.1, "mist": 0.0,
					"fill": [0.09, 0.04, 0.05],
					"sky": {"moon": 0.0, "stars": 0.2, "milky_way": 0.1, "afterglow": 1.0, "glow": [1.0, 0.22, 0.12]}},
			# Mirror of stars: the star gone; the Milky Way; a pale companion moon six times the Moon's size.
			"night": {"hour": 0.5, "sun_hour": 6.0, "dusk": 1.0, "top": [0.01, 0.012, 0.04], "low": [0.12, 0.04, 0.06],
					"sun": [1.0, 0.7, 0.66], "sun_power": 0.3, "sun_disc": 0.0, "fog": 0.015, "clouds": 0.0, "mist": 0.0,
					"fill": [0.03, 0.022, 0.028],
					"sky": {"moon": 0.5, "moon_bearing": 285.0, "moon_altitude": 7.0, "moon_size": 6.0, "moon_phase": 1.0,
							"stars": 1.0, "milky_way": 1.0, "afterglow": 0.3, "glow": [0.9, 0.2, 0.14]}},
		},
		# The road is mirror-wet all the way; the still sea has a faint light of its own.
		"stages": {"curtains": [], "list": [{"wet": 0.9, "sea_light": 0.15}]},
		"cabin_light": {"sun": 0.6, "dark": [1.0, 0.36, 0.3, 0.14], "show": [1.0, 0.4, 0.3, 0.25]},
		# Salt dust lifting, in the show.
		"motes": {"count": 90, "colours": [[1.0, 0.86, 0.84, 0.6], [1.0, 0.7, 0.66, 0.5]],
				"low": 0.3, "high": 8.0, "size": 0.14, "span": 50.0, "rise": 0.3, "when": "show", "level": 0.9},
		"sightings": [
			# A white llama standing on the salt: once, on the way back.
			{"card": "salt_llama", "legs": "back", "side": 0.0, "near": 9.0, "far": 22.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A small pale desert fox with large ears: once, on a later run (the third leg on).
			{"card": "salt_fox", "legs": "later", "side": 0.0, "near": 6.0, "far": 14.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.8},
			# A flamingo standing on one leg in the brine, once: on the way out.
			{"card": "flamingo", "legs": "out", "credits": true, "side": 0.0, "near": 8.0, "far": 18.0, "rise": -2.0,
					"from": 0.15, "to": 0.85, "scale": 1.5},
		],
		"place_names": {"Brancaster": "Brinegate", "Burnham Market": "Old Dish", "Wells-next-the-Sea": "Mirror Wells",
				"Blakeney": "Garnet Spit", "Cley next the Sea": "Last Light", "*": ""},
	},
	# The Lunar Mare: the North York Moors road's line and heights (as "moors"), and on them the Moon: grey
	# dust, boulders, pinnacles of rock (as "trees", solid: they do not sway), no plant anywhere; beacon masts by
	# the road, habitat domes and solar arrays; a black sky with the Earth in it (the room's sky has `earth`). A
	# rover. Two tellings: Lunar day and Earthlight.
	"lunar": {
		"from": 1700.0,
		"road_half": 3.4,
		"wall_below": -1000.0,
		"fell_above": 170.0,
		"verge": [["moon_rocks_drift", 1.0]],
		"bank": [["moon_rocks_drift", 0.86], ["moon_boulder", 0.14]],
		"fell": [["moon_rocks_drift", 0.8], ["moon_boulder", 0.2]],
		"pasture": [["moon_rocks_drift", 0.92], ["moon_boulder", 0.08]],
		"wood_floor": [["moon_rocks_drift", 0.7], ["moon_boulder", 0.3]],
		"field_share": [0.2, 0.2, 0.0],
		"spacing": 0.5,
		"trees_low": [["moon_spire", 1.0]],
		"trees_high": [["moon_spire", 1.0]],
		"trees_roadside": [["moon_spire", 1.0]],
		"roadside_trees": 0.01,
		"specimens": [["beacon_mast", 12, 5.0, 7.0], ["habitat_dome", 150, 16.0, 50.0], ["solar_array", 130, 14.0, 44.0]],
		# White habitat panels.
		"house_walls": [[0.86, 0.86, 0.88, 0.0], [0.74, 0.75, 0.78, 0.0], [0.90, 0.88, 0.84, 0.0]],
		"house_roofs": [[0.70, 0.71, 0.74], [0.56, 0.50, 0.30]],
		"land_mix": [0.42, 0.42, 0.44, 1.0],
		"water": {"deep": [0.05, 0.05, 0.06], "shallow": [0.16, 0.16, 0.17]},
		"looks": {
			# Lunar day: a hard white sun in a black sky, the stars out, no air.
			"afternoon": {"hour": 15.5, "sun_hour": 15.5, "dusk": 0.0, "top": [0.0, 0.0, 0.0], "low": [0.0, 0.0, 0.004],
					"sun": [1.0, 0.99, 0.96], "sun_power": 1.5, "sun_disc": 1.0, "fog": 0.0, "clouds": 0.0, "mist": 0.0,
					"fill": [0.02, 0.02, 0.024],
					"sky": {"moon": 0.0, "stars": 0.8, "milky_way": 0.5, "afterglow": 0.0}},
			# Earthlight: the sun below the rim; the land lit blue by the Earth.
			"night": {"hour": 23.0, "sun_hour": 9.0, "dusk": 1.0, "top": [0.0, 0.0, 0.0], "low": [0.0, 0.002, 0.008],
					"sun": [0.56, 0.72, 1.0], "sun_power": 0.5, "sun_disc": 0.0, "fog": 0.0, "clouds": 0.0, "mist": 0.0,
					"fill": [0.012, 0.016, 0.03],
					"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 1.0, "afterglow": 0.0}},
		},
		"cabin_light": {"sun": 0.5, "dark": [0.5, 0.66, 1.0, 0.16], "show": [0.6, 0.74, 1.0, 0.28]},
		"sightings": [
			# A small landing craft on four legs wrapped in gold foil: once, on the way back.
			{"card": "lunar_lander", "legs": "back", "side": 0.0, "near": 14.0, "far": 36.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.2},
			# A silver telescope dish on a tripod with a small lit panel: once, on a later run (the third leg on).
			{"card": "lunar_telescope", "legs": "later", "side": 0.0, "near": 14.0, "far": 36.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.2},
			# A rover at work by the road, once: on the way out.
			{"card": "lunar_rover", "legs": "out", "credits": true, "side": 0.0, "near": 8.0, "far": 18.0, "rise": -2.0,
					"from": 0.15, "to": 0.85, "scale": 1.3},
		],
		"place_names": {"Pickering": "Stillwater Base", "Lockton": "Rille Crossing", "Sleights": "Earthrise Station",
				"*": ""},
	},
	# The Obsidian Caldera: the Kirkstone Pass road's line and heights (as "kirkstone"), and on them a volcano's
	# floor at night: charcoal land, ember grass, charred trees with fire in their bark, pools and vents of lava,
	# basalt columns, shards of obsidian; the lakes are lava. Embers rise all the time. A salamander. Two tellings:
	# Ember night and Ash dusk.
	"caldera": {
		"road_half": 3.3,
		"wall_below": -1000.0,
		"fell_above": 260.0,
		"verge": [["ember_grass_drift", 0.8], ["fire_lily", 0.14], ["lava_pool_drift", 0.06]],
		"bank": [["ember_grass_drift", 0.74], ["fire_lily", 0.12], ["obsidian_shard", 0.08], ["lava_pool_drift", 0.06]],
		"fell": [["ember_grass_drift", 0.76], ["obsidian_shard", 0.14], ["lava_pool_drift", 0.1]],
		"pasture": [["ember_grass_drift", 0.82], ["fire_lily", 0.1], ["lava_pool_drift", 0.08]],
		"wood_floor": [["ember_grass_drift", 0.8], ["fire_lily", 0.2]],
		"field_share": [0.3, 0.25, 0.0],
		"spacing": 0.4,
		"trees_low": [["tree_charred", 1.0]],
		"trees_high": [["tree_charred", 1.0]],
		"trees_roadside": [["tree_charred", 1.0]],
		"roadside_trees": 0.04,
		"specimens": [["lava_vent", 70, 30.0, 130.0], ["basalt_columns", 90, 12.0, 40.0]],
		# Black stone.
		"house_walls": [[0.10, 0.10, 0.11, 1.0], [0.14, 0.12, 0.12, 1.0], [0.08, 0.08, 0.09, 1.0]],
		"house_roofs": [[0.06, 0.06, 0.07], [0.20, 0.08, 0.04]],
		"land_mix": [0.075, 0.07, 0.075, 0.95],
		"water": {"deep": [0.85, 0.22, 0.02], "shallow": [1.0, 0.55, 0.1]},
		"looks": {
			# Ember night: no moon; the sky's foot glows; the land is lit by its own fire.
			"night": {"hour": 23.5, "sun_hour": 6.0, "dusk": 1.0, "top": [0.02, 0.012, 0.016], "low": [0.42, 0.12, 0.04],
					"sun": [1.0, 0.5, 0.26], "sun_power": 0.3, "sun_disc": 0.0, "fog": 0.06, "clouds": 0.4, "mist": 0.3,
					"fill": [0.05, 0.02, 0.012],
					"sky": {"moon": 0.0, "stars": 0.25, "milky_way": 0.0, "afterglow": 0.8, "glow": [1.0, 0.3, 0.08]}},
			# Ash dusk: a dull red sun through ash.
			"dusk": {"hour": 20.6, "sun_hour": 19.8, "dusk": 0.45, "top": [0.16, 0.13, 0.14], "low": [0.80, 0.36, 0.16],
					"sun": [1.0, 0.5, 0.3], "sun_power": 0.7, "fog": 0.09, "clouds": 0.6, "mist": 0.4,
					"fill": [0.07, 0.045, 0.04],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.8, "glow": [1.0, 0.36, 0.14]}},
		},
		# Embers rising, all the time.
		"motes": {"count": 120, "colours": [[1.0, 0.5, 0.12, 0.9], [1.0, 0.72, 0.24, 0.8], [1.0, 0.32, 0.08, 0.8]],
				"low": 0.3, "high": 10.0, "size": 0.16, "span": 46.0, "rise": 0.7, "when": "always", "level": 0.9},
		"cabin_light": {"sun": 0.4, "dark": [1.0, 0.42, 0.14, 0.2], "show": [1.0, 0.46, 0.16, 0.34]},
		"sightings": [
			# A bird with feathers of glowing orange and gold fire: once, on the way back.
			{"card": "fire_bird", "legs": "back", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A black goat with horns that glow like embers: once, on a later run (the third leg on).
			{"card": "ember_goat", "legs": "later", "side": 0.0, "near": 6.0, "far": 10.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.8},
			# A great fire salamander on its rock, once: on the way out.
			{"card": "salamander", "legs": "out", "credits": true, "side": 0.0, "near": 7.0, "far": 16.0, "rise": -2.0,
					"from": 0.15, "to": 0.85, "scale": 1.6},
		],
		"place_names": {"Ambleside": "Cinderfoot", "Troutbeck": "Slagbeck", "Patterdale": "Emberdale",
				"Glenridding": "Lavaside", "Windermere": "Ashmere", "*": ""},
	},
	# The Martian Canyon: the Snake Pass road's line and heights (as "snake"), and on them Mars: rust-red dust,
	# dark boulders, wind-carved pinnacles (as "trees", solid), no plant outside the greenhouses; weather masts by
	# the road, habitat modules, greenhouse tunnels; mesas far off. A dust devil. Two tellings: Butterscotch noon
	# and Blue sunset (on Mars the sky round the setting sun is blue).
	"mars": {
		"from": 150.0,
		"road_half": 3.3,
		"wall_below": -1000.0,
		"fell_above": 260.0,
		"verge": [["mars_rocks_drift", 1.0]],
		"bank": [["mars_rocks_drift", 0.86], ["mars_boulder", 0.14]],
		"fell": [["mars_rocks_drift", 0.8], ["mars_boulder", 0.2]],
		"pasture": [["mars_rocks_drift", 0.92], ["mars_boulder", 0.08]],
		"wood_floor": [["mars_rocks_drift", 0.7], ["mars_boulder", 0.3]],
		"field_share": [0.2, 0.2, 0.0],
		"spacing": 0.5,
		"trees_low": [["mars_spire", 1.0]],
		"trees_high": [["mars_spire", 1.0]],
		"trees_roadside": [["mars_spire", 1.0]],
		"roadside_trees": 0.012,
		"specimens": [["mars_mast", 14, 5.0, 7.0], ["mars_habitat", 150, 14.0, 44.0], ["mars_greenhouse", 130, 14.0, 44.0],
				["mars_mesa", 110, 220.0, 700.0]],
		# White habitat panels, dusted red.
		"house_walls": [[0.82, 0.76, 0.72, 0.0], [0.70, 0.62, 0.58, 0.0], [0.86, 0.80, 0.74, 0.0]],
		"house_roofs": [[0.62, 0.50, 0.44], [0.50, 0.36, 0.30]],
		"land_mix": [0.56, 0.25, 0.14, 1.0],
		"water": {"deep": [0.20, 0.09, 0.05], "shallow": [0.40, 0.20, 0.12]},
		"looks": {
			# Butterscotch noon: a small pale sun in a tan sky, dust in the air.
			"afternoon": {"hour": 13.0, "sun_hour": 13.0, "dusk": 0.0, "top": [0.56, 0.44, 0.32], "low": [0.82, 0.64, 0.46],
					"sun": [1.0, 0.90, 0.78], "sun_power": 1.0, "sun_disc": 0.6, "fog": 0.05, "clouds": 0.0, "mist": 0.0,
					"fill": [0.09, 0.06, 0.045],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.0}},
			# Blue sunset: the sky dark tan above, cold blue round the low sun.
			"dusk": {"hour": 18.6, "sun_hour": 18.3, "dusk": 0.4, "top": [0.16, 0.13, 0.12], "low": [0.34, 0.46, 0.66],
					"sun": [0.70, 0.82, 1.0], "sun_power": 0.7, "sun_disc": 0.6, "fog": 0.06, "clouds": 0.0, "mist": 0.0,
					"fill": [0.045, 0.04, 0.045],
					"sky": {"moon": 0.0, "stars": 0.3, "afterglow": 0.8, "glow": [0.4, 0.6, 1.0]}},
		},
		# Fine dust in the air near the road, all the time.
		"motes": {"count": 70, "colours": [[1.0, 0.76, 0.56, 0.35], [0.95, 0.62, 0.42, 0.3]],
				"low": 0.3, "high": 6.0, "size": 0.15, "span": 44.0, "rise": 0.1, "when": "always", "level": 0.5},
		"cabin_light": {"sun": 0.8, "dark": [0.6, 0.72, 1.0, 0.14], "show": [1.0, 0.7, 0.5, 0.25]},
		"sightings": [
			# A small six-wheeled rover with a solar panel deck and a camera mast: once, on the way back.
			{"card": "mars_rover", "legs": "back", "side": 0.0, "near": 9.0, "far": 22.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.4},
			# A silver landing craft on three legs with a dusty hull: once, on a later run (the third leg on).
			{"card": "mars_lander", "legs": "later", "side": 0.0, "near": 16.0, "far": 44.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.2},
			# A dust devil walking over the plain, once: on the way out.
			{"card": "dust_devil", "legs": "out", "credits": true, "side": 0.0, "near": 24.0, "far": 70.0, "rise": -5.0,
					"from": 0.15, "to": 0.85, "scale": 1.0},
		],
		"place_names": {"Glossop": "Rustgate", "Snake Pass": "Dust Devil Pass", "Bamford": "Greenhouse Row", "*": ""},
	},
	# The Starlight Archipelago: the North Norfolk coast road's line and heights (as "norfolk"), and on them a
	# chain of low islands under the stars: silver sea grass with starlight in it, thrift, wind-bent pines; white
	# lighthouses with their lanterns lit; and in the sea, which has a light of its own, sea stacks, pine islets
	# and fishing boats each with one lamp. A whale whose back is full of stars. Two tellings: Starlight and
	# Lamplighting.
	"archipelago": {
		"from": 200.0,
		"road_half": 3.1,
		"sea": 2.6,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["star_grass_drift", 0.8], ["sea_thrift_night", 0.2]],
		"bank": [["star_grass_drift", 0.8], ["sea_thrift_night", 0.2]],
		"pasture": [["star_grass_drift", 0.86], ["sea_thrift_night", 0.14]],
		"fell": [["star_grass_drift", 0.86], ["sea_thrift_night", 0.14]],
		"marsh_below": 3.2,
		"marsh": [["star_grass_drift", 1.0]],
		"wood_floor": [["star_grass_drift", 1.0]],
		"field_share": [0.4, 0.35, 0.1],
		"spacing": 0.3,
		"trees_low": [["tree_pine_star", 1.0]],
		"trees_high": [["tree_pine_star", 1.0]],
		"tree_high_above": 9999.0,
		"trees_roadside": [["tree_pine_star", 1.0]],
		"roadside_trees": 0.03,
		"specimens": [["lighthouse_white", 320, 50.0, 200.0], ["sea_stack", 26, 120.0, 520.0, "sea"],
				["island_pines", 22, 100.0, 460.0, "sea"], ["fishing_boat_lamp", 14, 40.0, 220.0, "sea"]],
		# Whitewashed stone under dark slate.
		"house_walls": [[0.80, 0.82, 0.86, 0.0], [0.60, 0.64, 0.70, 0.0], [0.72, 0.74, 0.80, 0.0]],
		"house_roofs": [[0.12, 0.14, 0.20], [0.16, 0.18, 0.24]],
		"land_mix": [0.10, 0.20, 0.22, 0.7],
		"water": {"deep": [0.0, 0.03, 0.07], "shallow": [0.02, 0.10, 0.16]},
		"sea_water": {"deep": [0.0, 0.03, 0.08], "shallow": [0.02, 0.10, 0.18]},
		"looks": {
			# Starlight: no moon; the Milky Way; the sea's own light.
			"night": {"hour": 0.5, "sun_hour": 6.0, "dusk": 1.0, "top": [0.008, 0.014, 0.05], "low": [0.04, 0.07, 0.16],
					"sun": [0.74, 0.84, 1.0], "sun_power": 0.26, "sun_disc": 0.0, "fog": 0.02, "clouds": 0.0, "mist": 0.2,
					"fill": [0.016, 0.022, 0.04],
					"sky": {"moon": 0.0, "stars": 1.0, "milky_way": 1.0, "afterglow": 0.0}},
			# Lamplighting: the last of a green-gold dusk in the north-west, the first stars.
			"dusk": {"hour": 21.6, "sun_hour": 20.6, "dusk": 0.6, "top": [0.05, 0.10, 0.26], "low": [0.50, 0.62, 0.50],
					"sun": [0.9, 0.9, 0.8], "sun_power": 0.5, "sun_disc": 0.0, "fog": 0.04, "clouds": 0.15, "mist": 0.4,
					"fill": [0.04, 0.05, 0.065],
					"sky": {"moon": 0.0, "stars": 0.5, "milky_way": 0.2, "afterglow": 0.6, "glow": [0.8, 0.9, 0.5]}},
		},
		"stages": {"curtains": [], "list": [{"sea_light": 0.7}]},
		# Points of light over the grass, in the show.
		"motes": {"count": 100, "colours": [[0.8, 0.92, 1.0, 0.8], [0.6, 0.8, 1.0, 0.7], [1.0, 1.0, 0.9, 0.7]],
				"low": 0.3, "high": 6.0, "size": 0.13, "span": 44.0, "rise": 0.15, "when": "show", "level": 1.0},
		"cabin_light": {"sun": 0.3, "dark": [0.5, 0.7, 1.0, 0.16], "show": [0.6, 0.78, 1.0, 0.28]},
		"sightings": [
			# A seal on a rock: once, on the way back.
			{"card": "star_seal", "legs": "back", "side": 0.0, "near": 7.0, "far": 16.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.7},
			# A white swan whose feathers shine softly with points of starlight: once, on a later run (the third leg on).
			{"card": "star_swan", "legs": "later", "side": 0.0, "near": 7.0, "far": 16.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.7},
			# A whale's tail rising from the sea, its skin full of stars, once: on the way out.
			{"card": "star_whale", "legs": "out", "credits": true, "on": "sea", "side": 0.0, "near": 80.0, "far": 300.0,
					"sink": 1.5, "from": 0.1, "to": 0.9, "scale": 1.6},
		],
		"place_names": {"Brancaster": "First Light", "Holkham": "Pinehold", "Wells-next-the-Sea": "Lanternquay",
				"Blakeney": "Whale Sound", "Cley next the Sea": "Star Haven", "*": ""},
	},
	# The Ancient Aqueduct Road: the Llanberis Pass road's line and heights (as "llanberis"), and on them a
	# sun-bleached classical hill country: golden grass and poppies, rosemary, olives, cypresses and stone pines;
	# broken columns by the road, colonnades, and far off the tiers of an aqueduct. A white goat on a marble block.
	# Two tellings: Golden afternoon and Rose evening.
	"aqueduct": {
		"from": 250.0,
		"road_half": 3.0,
		"wall_below": -1000.0,
		"fell_above": 150.0,
		"verge": [["grass_gold_drift", 0.7], ["rosemary_drift", 0.3]],
		"bank": [["grass_gold_drift", 0.6], ["rosemary_drift", 0.34], ["column_broken", 0.06]],
		"fell": [["grass_gold_drift", 0.7], ["rosemary_drift", 0.3]],
		"pasture": [["grass_gold_drift", 0.8], ["rosemary_drift", 0.2]],
		"wood_floor": [["grass_gold_drift", 0.6], ["rosemary_drift", 0.4]],
		"field_share": [0.3, 0.25, 0.0],
		"spacing": 0.45,
		"trees_low": [["tree_olive", 0.6], ["tree_cypress", 0.25], ["tree_stone_pine", 0.15]],
		"trees_high": [["tree_stone_pine", 0.5], ["tree_cypress", 0.3], ["tree_olive", 0.2]],
		"trees_roadside": [["tree_cypress", 0.7], ["tree_olive", 0.3]],
		"roadside_trees": 0.07,
		"specimens": [["marble_colonnade", 140, 14.0, 50.0], ["aqueduct_arches", 90, 160.0, 520.0]],
		# Pale stone and lime wash under terracotta.
		"house_walls": [[0.90, 0.84, 0.72, 0.0], [0.84, 0.74, 0.60, 0.0], [0.94, 0.90, 0.82, 0.0]],
		"house_roofs": [[0.70, 0.36, 0.22], [0.62, 0.32, 0.20]],
		"land_mix": [0.66, 0.56, 0.32, 0.8],
		"water": {"deep": [0.03, 0.22, 0.30], "shallow": [0.16, 0.50, 0.52]},
		"looks": {
			# Golden afternoon: high sun, a deep blue sky, heat.
			"afternoon": {"hour": 15.5, "sun_hour": 15.5, "dusk": 0.0, "top": [0.16, 0.36, 0.74], "low": [0.78, 0.80, 0.78],
					"sun": [1.0, 0.93, 0.76], "sun_power": 1.1, "fog": 0.03, "clouds": 0.08, "mist": 0.0,
					"fill": [0.10, 0.09, 0.07],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.0}},
			# Rose evening: the stone turned rose and gold.
			"dusk": {"hour": 19.6, "sun_hour": 19.4, "dusk": 0.4, "top": [0.22, 0.26, 0.52], "low": [0.98, 0.62, 0.46],
					"sun": [1.0, 0.62, 0.40], "sun_power": 0.8, "fog": 0.04, "clouds": 0.2, "mist": 0.1,
					"fill": [0.09, 0.06, 0.06],
					"sky": {"moon": 0.0, "stars": 0.05, "afterglow": 0.9, "glow": [1.0, 0.5, 0.36]}},
		},
		# Thistledown and gold dust in the low light, in the show.
		"motes": {"count": 70, "colours": [[1.0, 0.92, 0.66, 0.6], [1.0, 1.0, 0.92, 0.5]],
				"low": 0.3, "high": 5.0, "size": 0.12, "span": 40.0, "rise": 0.12, "when": "show", "level": 0.8},
		"cabin_light": {"sun": 1.0, "dark": [1.0, 0.8, 0.6, 0.1], "show": [1.0, 0.82, 0.56, 0.24]},
		"sightings": [
			# A tortoise on a fallen block of marble: once, on the way back.
			{"card": "marble_tortoise", "legs": "back", "side": 0.0, "near": 6.0, "far": 14.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.8},
			# A hoopoe bird with its crest raised: once, on a later run (the third leg on).
			{"card": "hoopoe_capital", "legs": "later", "side": 0.0, "near": 6.0, "far": 14.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.8},
			# A white goat on a block of marble by the road, once: on the way out.
			{"card": "goat_white", "legs": "out", "credits": true, "side": 0.0, "near": 7.0, "far": 16.0, "rise": -2.0,
					"from": 0.15, "to": 0.85, "scale": 1.7},
		],
		"place_names": {"Capel Curig": "Fontana", "Pen-y-Pass": "Col of the Winds", "Nant Peris": "Olivetum",
				"Llanberis": "Aquae Clarae", "*": ""},
	},
	# The Petrified Jungle: the Wye Valley road's line and heights (as "wye"), and on them a primeval jungle
	# gorge: giant buttressed trees hung with lianas, tree ferns and cycads, emerald ferns and horsetails, orchids
	# that glow like lanterns; fallen trunks turned to banded stone, and old carved stones. A giant dragonfly.
	# Two tellings: Emerald morning and Lantern dusk.
	"jungle": {
		"from": 150.0,
		"road_half": 2.9,
		"wall_below": 9999.0,
		"fell_above": 9999.0,
		"verge": [["fern_emerald_drift", 0.6], ["horsetail_drift", 0.28], ["orchid_lantern", 0.12]],
		"bank": [["fern_emerald_drift", 0.64], ["horsetail_drift", 0.2], ["orchid_lantern", 0.16]],
		"fell": [["fern_emerald_drift", 0.8], ["horsetail_drift", 0.2]],
		"pasture": [["fern_emerald_drift", 0.7], ["horsetail_drift", 0.3]],
		"wood_floor": [["fern_emerald_drift", 0.74], ["orchid_lantern", 0.26]],
		"field_share": [0.5, 0.45, 0.3],
		"spacing": 0.3,
		"trees_low": [["tree_fern_giant", 0.5], ["tree_cycad", 0.25], ["tree_jungle_giant", 0.25]],
		"trees_high": [["tree_jungle_giant", 0.6], ["tree_fern_giant", 0.4]],
		"trees_roadside": [["tree_fern_giant", 0.6], ["tree_cycad", 0.4]],
		"roadside_trees": 0.3,
		"specimens": [["petrified_trunk", 60, 7.0, 22.0], ["stone_idol", 110, 7.0, 20.0]],
		# Mossed stone.
		"house_walls": [[0.36, 0.40, 0.34, 1.0], [0.44, 0.44, 0.38, 1.0], [0.30, 0.36, 0.30, 1.0]],
		"house_roofs": [[0.16, 0.26, 0.16], [0.24, 0.22, 0.18]],
		"land_mix": [0.07, 0.24, 0.10, 0.7],
		"water": {"deep": [0.02, 0.16, 0.12], "shallow": [0.14, 0.42, 0.30]},
		"looks": {
			# Emerald morning: a green light through mist, the sun soft.
			"morning": {"hour": 8.5, "sun_hour": 8.5, "dusk": 0.0, "top": [0.34, 0.56, 0.52], "low": [0.72, 0.86, 0.72],
					"sun": [0.90, 1.0, 0.80], "sun_power": 0.8, "fog": 0.12, "clouds": 0.3, "mist": 0.8,
					"fill": [0.06, 0.10, 0.07],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.0}},
			# Lantern dusk: deep green dark; the orchids are the light.
			"dusk": {"hour": 20.8, "sun_hour": 20.2, "dusk": 0.75, "top": [0.03, 0.08, 0.10], "low": [0.20, 0.34, 0.26],
					"sun": [0.7, 0.9, 0.7], "sun_power": 0.35, "sun_disc": 0.0, "fog": 0.10, "clouds": 0.3, "mist": 0.7,
					"fill": [0.03, 0.05, 0.04],
					"sky": {"moon": 0.0, "stars": 0.3, "afterglow": 0.4, "glow": [0.5, 0.9, 0.5]}},
		},
		# Fireflies and drifting spores near the road, all the time.
		"motes": {"count": 90, "colours": [[0.86, 1.0, 0.5, 0.8], [1.0, 0.84, 0.5, 0.7], [0.7, 1.0, 0.8, 0.6]],
				"low": 0.3, "high": 6.0, "size": 0.12, "span": 40.0, "rise": 0.1, "when": "always", "level": 0.8},
		"cabin_light": {"sun": 0.6, "dark": [0.6, 1.0, 0.6, 0.14], "show": [1.0, 0.8, 0.5, 0.26]},
		"sightings": [
			# A giant butterfly with iridescent blue wings resting on a mossy stone: once, on the way back.
			{"card": "butterfly_giant", "legs": "back", "side": 0.0, "near": 7.0, "far": 15.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.5},
			# A small feathered dinosaur with green and russet plumage: once, on a later run (the third leg on).
			{"card": "feather_runner", "legs": "later", "side": 0.0, "near": 7.0, "far": 16.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A giant dragonfly at rest by the road, once: on the way out.
			{"card": "dragonfly_giant", "legs": "out", "credits": true, "side": 0.0, "near": 7.0, "far": 15.0, "rise": -2.0,
					"lift": 1.2, "from": 0.15, "to": 0.85, "scale": 1.5},
		],
		"place_names": {"St Arvans": "Stonewood Gate", "Tintern": "Fernhold", "Brockweir": "Cycad Ford",
				"Llandogo": "Orchid Falls", "Whitebrook": "Lianabrook", "Redbrook": "Amberford", "Monmouth": "The Old Stones",
				"*": ""},
	},
	# The Rim Road: the Exmoor coast road's line and heights (as "exmoor"), and on them the rim of a made world:
	# emerald clifftop turf with white and cyan flowers, umbrella trees and blue palms, above a turquoise ocean;
	# white relay pylons by the road, dishes and low white habitats. A white sea bird on a rock. Two tellings:
	# Bright noon and Long evening.
	"rim": {
		"from": 3300.0,
		"road_half": 3.1,
		"sea": 0.6,
		"wall_below": -1000.0,
		"fell_above": 250.0,
		"verge": [["grass_emerald_drift", 0.7], ["flower_cyan_drift", 0.3]],
		"bank": [["grass_emerald_drift", 0.66], ["flower_cyan_drift", 0.34]],
		"fell": [["grass_emerald_drift", 0.8], ["flower_cyan_drift", 0.2]],
		"pasture": [["grass_emerald_drift", 0.76], ["flower_cyan_drift", 0.24]],
		"wood_floor": [["grass_emerald_drift", 0.7], ["flower_cyan_drift", 0.3]],
		"field_share": [0.3, 0.25, 0.0],
		"spacing": 0.4,
		"trees_low": [["tree_umbrella", 0.6], ["tree_blue_palm", 0.4]],
		"trees_high": [["tree_umbrella", 1.0]],
		"trees_roadside": [["tree_blue_palm", 0.7], ["tree_umbrella", 0.3]],
		"roadside_trees": 0.06,
		"specimens": [["relay_pylon", 30, 6.0, 9.0], ["relay_dish", 160, 14.0, 44.0], ["habitat_white", 150, 16.0, 50.0]],
		# White shell panels.
		"house_walls": [[0.92, 0.94, 0.95, 0.0], [0.84, 0.88, 0.90, 0.0], [0.96, 0.96, 0.94, 0.0]],
		"house_roofs": [[0.80, 0.84, 0.86], [0.10, 0.46, 0.50]],
		"land_mix": [0.12, 0.52, 0.26, 0.7],
		"water": {"deep": [0.0, 0.30, 0.40], "shallow": [0.16, 0.72, 0.70]},
		"sea_water": {"deep": [0.0, 0.32, 0.46], "shallow": [0.14, 0.74, 0.74]},
		"looks": {
			# Bright noon: a clean deep sky, a white sun.
			"afternoon": {"hour": 12.5, "sun_hour": 12.5, "dusk": 0.0, "top": [0.10, 0.34, 0.80], "low": [0.70, 0.88, 0.94],
					"sun": [1.0, 0.98, 0.94], "sun_power": 1.15, "fog": 0.02, "clouds": 0.12, "mist": 0.0,
					"fill": [0.08, 0.10, 0.11],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.0}},
			# Long evening: violet above, a cyan-gold band at the sea's edge, the first stars, the pylons' rings lit.
			"dusk": {"hour": 20.4, "sun_hour": 20.0, "dusk": 0.55, "top": [0.10, 0.10, 0.36], "low": [0.50, 0.80, 0.80],
					"sun": [0.9, 0.86, 0.8], "sun_power": 0.6, "fog": 0.03, "clouds": 0.15, "mist": 0.1,
					"fill": [0.05, 0.06, 0.09],
					"sky": {"moon": 0.01, "stars": 0.5, "milky_way": 0.4, "afterglow": 0.8, "glow": [0.5, 0.9, 0.8]}},
		},
		# Bright points drifting in from the sea, in the show.
		"motes": {"count": 70, "colours": [[0.7, 1.0, 1.0, 0.7], [1.0, 1.0, 1.0, 0.6]],
				"low": 0.3, "high": 6.0, "size": 0.12, "span": 42.0, "rise": 0.12, "when": "show", "level": 0.8},
		"cabin_light": {"sun": 1.0, "dark": [0.6, 0.9, 1.0, 0.12], "show": [0.6, 0.94, 1.0, 0.26]},
		"sightings": [
			# A white deer with pale blue antlers standing in grass: once, on the way back.
			{"card": "white_deer", "legs": "back", "side": 0.0, "near": 9.0, "far": 20.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			# A sleek white hovering machine with a glowing cyan ring: once, on a later run (the third leg on).
			{"card": "ring_drone", "legs": "later", "side": 0.0, "near": 10.0, "far": 24.0, "rise": -3.0,
					"lift": 3.0, "from": 0.1, "to": 0.9, "scale": 1.4},
			# A great white sea bird on a rock by the road, once: on the way out.
			{"card": "sea_bird_white", "legs": "out", "credits": true, "side": 0.0, "near": 7.0, "far": 16.0, "rise": -2.0,
					"from": 0.15, "to": 0.85, "scale": 1.6},
		],
		"place_names": {"Porlock": "Anchorhead", "Oare": "Greenshelf", "Lynmouth": "Farpoint", "*": ""},
	},
	# The Neon Rain Express: the Durham to Berwick line and its heights (as "berwick"), and on them a city that
	# never ends, at night, in steady rain: towers of lit windows in cyan, magenta and amber; cyan street lamps
	# beside the line, poles of neon shapes, lantern-lit stalls, small trees strung with lights, wet weeds; the sea
	# takes the city's light. A great koi of light swims in the air. Two tellings: Midnight rain and Blue hour.
	"neon": {
		"from": 40.0,
		"sea": 0.7,
		"rail_track": "welded",
		"wall_below": -1000.0,
		"fell_above": 2000.0,
		"fell": [["fern_wet_drift", 1.0]],
		"pasture": [["fern_wet_drift", 1.0]],
		"bank": [["fern_wet_drift", 1.0]],
		"wood_floor": [["fern_wet_drift", 1.0]],
		"field_share": [0.3, 0.2, 0.1],
		"spacing": 0.6,
		"trees_low": [["tree_neon_wire", 1.0]],
		"trees_high": [["tree_neon_wire", 1.0]],
		"tree_high_above": 2000.0,
		"trees_roadside": [["tree_neon_wire", 1.0]],
		"roadside_trees": 0.05,
		# Cyan lamps and neon poles beside the line; stalls; the towers further off, many.
		"specimens": [["street_lamp_cyan", 9, 7.0, 10.0], ["neon_sign_post", 40, 9.0, 18.0], ["umbrella_stall", 110, 10.0, 26.0],
				["tower_amber", 34, 50.0, 220.0], ["tower_magenta", 40, 60.0, 260.0], ["tower_cyan", 46, 70.0, 320.0]],
		# Dark concrete and glass.
		"house_walls": [[0.10, 0.11, 0.14, 0.0], [0.14, 0.12, 0.16, 0.0], [0.08, 0.10, 0.12, 0.0]],
		"house_roofs": [[0.05, 0.06, 0.08], [0.10, 0.06, 0.10]],
		"land_mix": [0.03, 0.035, 0.05, 0.92],
		"water": {"deep": [0.02, 0.01, 0.05], "shallow": [0.30, 0.06, 0.30]},
		"sea_water": {"deep": [0.01, 0.02, 0.06], "shallow": [0.06, 0.30, 0.36]},
		"station_names": {"Durham": "Lowtown", "Chester-le-Street": "Canal Street", "Newcastle": "Neon Central",
				"Manors": "Arcade", "Cramlington": "Sodium Yards", "Morpeth": "Umbrella Market", "Pegswood": "Wire Garden",
				"Widdrington": "Signal Row", "Acklington": "Rainlight Halt", "Alnmouth": "Harbour Lights",
				"Chathill": "Last Lamp", "Berwick-upon-Tweed": "Skyline Terminus"},
		"services": {
			"stopping": ["Canal Street", "Neon Central", "Sodium Yards", "Umbrella Market", "Harbour Lights"],
			"fast": ["Neon Central", "Harbour Lights"],
		},
		"looks": {
			# Midnight rain: the cloud lit from below, magenta and violet.
			"night": {"hour": 0.2, "sun_hour": 6.0, "dusk": 1.0, "top": [0.03, 0.02, 0.07], "low": [0.34, 0.10, 0.30],
					"sun": [0.8, 0.7, 1.0], "sun_power": 0.28, "sun_disc": 0.0, "fog": 0.08, "clouds": 1.0, "mist": 0.5,
					"fill": [0.03, 0.02, 0.045],
					"sky": {"moon": 0.0, "stars": 0.0, "milky_way": 0.0, "afterglow": 0.7, "glow": [1.0, 0.25, 0.8]}},
			# Blue hour: the last cold light, the signs just lit.
			"dusk": {"hour": 21.4, "sun_hour": 20.6, "dusk": 0.65, "top": [0.05, 0.08, 0.20], "low": [0.24, 0.30, 0.50],
					"sun": [0.7, 0.8, 1.0], "sun_power": 0.45, "sun_disc": 0.0, "fog": 0.07, "clouds": 1.0, "mist": 0.5,
					"fill": [0.04, 0.045, 0.07],
					"sky": {"moon": 0.0, "stars": 0.0, "milky_way": 0.0, "afterglow": 0.6, "glow": [0.3, 0.7, 1.0]}},
		},
		# The land is wet; the sea takes the city's light.
		"stages": {"curtains": [], "list": [{"sea_light": 0.35, "wet": 1.0}]},
		# Lit drops and haze in the air, in the show.
		"motes": {"count": 110, "colours": [[0.3, 1.0, 1.0, 0.8], [1.0, 0.3, 0.9, 0.8], [1.0, 0.7, 0.3, 0.7]],
				"low": 0.5, "high": 9.0, "size": 0.12, "span": 44.0, "rise": -0.2, "when": "show", "level": 1.0},
		"cabin_light": {"sun": 0.3, "dark": [0.9, 0.3, 1.0, 0.2], "show": [0.3, 0.95, 1.0, 0.32]},
		"sightings": [
			# A white cat sitting under a small glowing translucent magenta umbrella: once, on the way back.
			{"card": "neon_cat", "legs": "back", "side": 0.0, "near": 10.0, "far": 34.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 2.0},
			# A hovering machine with four rotors and glowing cyan and magenta lights: once, on a later run (the third leg on).
			{"card": "neon_drone", "legs": "later", "side": 0.0, "near": 10.0, "far": 24.0, "rise": -3.0,
					"lift": 5.0, "from": 0.1, "to": 0.9, "scale": 1.6},
			# A great koi of light swims in the air over the city, once: on the way out.
			{"card": "holo_koi", "legs": "out", "credits": true, "side": 0.0, "near": 20.0, "far": 60.0, "rise": 0.0,
					"lift": 9.0, "from": 0.05, "to": 0.9, "scale": 1.0},
		],
	},
	# Sky-Whale Canyon: the Settle and Carlisle line and its heights (as "settle"), and on them a high green
	# gorge country: emerald moss and gentians, mossed pines, rhododendrons in violet flower, small lamp-lit
	# shrines on the rocks, poles of plain cloth flags by the line. Blea Moor tunnel (the line's second) is a
	# curtain: beyond it the light has turned to violet-gold twilight, and a great pale whale hangs in the air
	# over the valley. On the way back a white goat stands by the line. Two tellings: Golden evening and Misty dawn.
	"skywhale": {
		"from": 40.0,
		"wall_below": -1000.0,
		"fell_above": 320.0,
		"fell": [["moss_emerald_drift", 0.6], ["gentian_drift", 0.4]],
		"pasture": [["moss_emerald_drift", 0.56], ["gentian_drift", 0.44]],
		"bank": [["moss_emerald_drift", 0.6], ["gentian_drift", 0.4]],
		"wood_floor": [["moss_emerald_drift", 1.0]],
		"field_share": [0.5, 0.3, 0.2],
		"spacing": 0.4,
		"trees_low": [["tree_rhododendron", 0.5], ["tree_mossy_pine", 0.5]],
		"trees_high": [["tree_mossy_pine", 1.0]],
		"tree_high_above": 300.0,
		"trees_roadside": [["tree_rhododendron", 0.6], ["tree_mossy_pine", 0.4]],
		"roadside_trees": 0.05,
		"specimens": [["prayer_flags", 60, 7.0, 11.0], ["cliff_shrine", 150, 9.0, 30.0]],
		# Whitewashed stone under dark shingle.
		"house_walls": [[0.86, 0.84, 0.78, 1.0], [0.62, 0.58, 0.52, 1.0], [0.80, 0.76, 0.66, 0.0]],
		"house_roofs": [[0.20, 0.18, 0.20], [0.40, 0.18, 0.14]],
		"land_mix": [0.12, 0.40, 0.20, 0.6],
		"water": {"deep": [0.02, 0.18, 0.20], "shallow": [0.20, 0.52, 0.50]},
		"station_names": {"Settle": "Mossgate", "Horton-in-Ribblesdale": "Flag Bridge", "Ribblehead": "Whale Watch",
				"Dent": "Cloudrest", "Garsdale": "High Shrine"},
		"looks": {
			# Golden evening: a low gold sun, mist in the valleys.
			"dusk": {"hour": 19.6, "sun_hour": 19.3, "dusk": 0.3, "top": [0.24, 0.36, 0.62], "low": [0.98, 0.78, 0.50],
					"sun": [1.0, 0.80, 0.52], "sun_power": 0.95, "fog": 0.05, "clouds": 0.25, "mist": 0.7,
					"fill": [0.08, 0.07, 0.06],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.7, "glow": [1.0, 0.7, 0.36]}},
			# Misty dawn: grey-green, the sun not yet through.
			"morning": {"hour": 5.8, "sun_hour": 5.4, "dusk": 0.2, "top": [0.42, 0.50, 0.56], "low": [0.78, 0.82, 0.76],
					"sun": [0.9, 0.94, 0.86], "sun_power": 0.55, "sun_disc": 0.0, "fog": 0.14, "clouds": 0.6, "mist": 1.0,
					"fill": [0.07, 0.08, 0.075],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.2, "glow": [0.9, 0.9, 0.7]}},
		},
		# Blea Moor tunnel is a curtain. Once changed it stays.
		"stages": {"curtains": [2], "later": "last", "later_from": 1,
				"list": [{}, {"looks": {
					# Violet-gold twilight: the whales' hour.
					"dusk": {"hour": 20.8, "sun_hour": 20.3, "dusk": 0.6, "top": [0.14, 0.10, 0.36], "low": [0.92, 0.60, 0.50],
							"sun": [1.0, 0.70, 0.60], "sun_power": 0.6, "sun_disc": 0.0, "fog": 0.05, "clouds": 0.2,
							"mist": 0.8, "fill": [0.06, 0.05, 0.075],
							"sky": {"moon": 0.01, "stars": 0.4, "milky_way": 0.2, "afterglow": 1.0, "glow": [1.0, 0.6, 0.5]}},
					# The mist has burned off: a clear bright morning.
					"morning": {"hour": 7.6, "sun_hour": 7.6, "dusk": 0.0, "top": [0.18, 0.40, 0.76], "low": [0.80, 0.90, 0.92],
							"sun": [1.0, 0.95, 0.84], "sun_power": 1.0, "fog": 0.03, "clouds": 0.15, "mist": 0.3,
							"fill": [0.09, 0.10, 0.10],
							"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.0}}}}]},
		# Drifting seeds in the low light, in the show.
		"motes": {"count": 80, "colours": [[1.0, 0.92, 0.7, 0.7], [0.9, 0.8, 1.0, 0.6]],
				"low": 0.5, "high": 7.0, "size": 0.12, "span": 44.0, "rise": 0.12, "when": "show", "level": 0.9},
		"cabin_light": {"sun": 1.0, "dark": [0.8, 0.6, 1.0, 0.14], "show": [1.0, 0.8, 0.6, 0.26]},
		"sightings": [
			# A small translucent pale whale calf with long trailing fins: once, on a later run (the third leg on).
			{"card": "whale_calf", "legs": "later", "side": 0.0, "near": 90.0, "far": 200.0, "low": true, "rise": 5.0,
					"lift": 16.0, "from": 0.72, "to": 0.97, "scale": 1.5},
			# A great pale whale in the air over the valley, once: on the way out, beyond the tunnel.
			{"card": "gorge_whale", "legs": "out", "credits": true, "side": 0.0, "near": 130.0, "far": 260.0, "rise": 5.0,
					"low": true, "lift": 20.0, "from": 0.72, "to": 0.97, "scale": 1.7},
			# A white goat on a rock by the line, once: on the way back.
			{"card": "mountain_goat", "legs": "back", "side": 0.0, "near": 8.0, "far": 18.0, "rise": -2.0,
					"from": 0.1, "to": 0.9, "scale": 1.7},
		],
	},
	# The Giant's Meadow: the Fosse Way's line and heights (as "fosse"), and on them a summer meadow seen from
	# a mouse's height: daisies, dandelion clocks, foxgloves and grass blades as tall as great trees, clover and
	# buttercups the size of bushes, toadstools like pavilions, acorns like boulders, a snail the size of a van.
	# Dandelion seeds drift over the road all the time. A ladybird climbs a stalk. Two tellings: High summer and
	# Dewy morning.
	"giantmeadow": {
		"from": 200.0,
		"road_half": 3.1,
		"wall_below": -1000.0,
		"fell_above": 9999.0,
		"verge": [["giant_clover_drift", 0.8], ["giant_buttercup", 0.2]],
		"bank": [["giant_clover_drift", 0.7], ["giant_buttercup", 0.24], ["giant_acorn", 0.06]],
		"fell": [["giant_clover_drift", 0.8], ["giant_buttercup", 0.2]],
		"pasture": [["giant_clover_drift", 0.74], ["giant_buttercup", 0.26]],
		"wood_floor": [["giant_clover_drift", 0.9], ["giant_acorn", 0.1]],
		"field_share": [0.5, 0.5, 0.35],
		"spacing": 0.9,
		"trees_low": [["tree_giant_grass", 0.4], ["tree_giant_daisy", 0.25], ["tree_giant_dandelion", 0.2],
				["tree_giant_foxglove", 0.15]],
		"trees_high": [["tree_giant_grass", 0.5], ["tree_giant_foxglove", 0.3], ["tree_giant_daisy", 0.2]],
		"trees_roadside": [["tree_giant_dandelion", 0.4], ["tree_giant_daisy", 0.35], ["tree_giant_grass", 0.25]],
		"roadside_trees": 0.2,
		"specimens": [["giant_toadstool", 80, 12.0, 44.0], ["giant_snail", 260, 8.0, 22.0]],
		# Acorn-brown and straw: the houses of small folk.
		"house_walls": [[0.62, 0.46, 0.28, 0.0], [0.80, 0.72, 0.50, 0.0], [0.52, 0.38, 0.24, 0.0]],
		"house_roofs": [[0.78, 0.16, 0.12], [0.44, 0.30, 0.16]],
		"land_mix": [0.22, 0.46, 0.14, 0.6],
		"water": {"deep": [0.06, 0.26, 0.36], "shallow": [0.40, 0.70, 0.74]},
		"looks": {
			# High summer: a warm low sun through the stalks.
			"afternoon": {"hour": 17.5, "sun_hour": 17.5, "dusk": 0.1, "top": [0.20, 0.44, 0.82], "low": [0.92, 0.90, 0.72],
					"sun": [1.0, 0.92, 0.70], "sun_power": 1.05, "fog": 0.03, "clouds": 0.15, "mist": 0.1,
					"fill": [0.10, 0.10, 0.07],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.2, "glow": [1.0, 0.8, 0.5]}},
			# Dewy morning: cool and misty, the sun pale.
			"morning": {"hour": 6.4, "sun_hour": 6.2, "dusk": 0.1, "top": [0.36, 0.52, 0.72], "low": [0.86, 0.90, 0.86],
					"sun": [1.0, 0.96, 0.86], "sun_power": 0.8, "fog": 0.09, "clouds": 0.3, "mist": 0.9,
					"fill": [0.08, 0.09, 0.085],
					"sky": {"moon": 0.0, "stars": 0.0, "afterglow": 0.3, "glow": [1.0, 0.86, 0.7]}},
		},
		# Dandelion seeds and pollen drift over the road, all the time; more in the show.
		"motes": {"count": 130, "colours": [[1.0, 1.0, 0.96, 0.85], [1.0, 0.9, 0.5, 0.7], [1.0, 1.0, 1.0, 0.7]],
				"low": 0.5, "high": 14.0, "size": 0.22, "span": 50.0, "rise": 0.06, "when": "always", "level": 0.7},
		"cabin_light": {"sun": 1.0, "dark": [1.0, 0.9, 0.6, 0.1], "show": [1.0, 0.9, 0.56, 0.24]},
		"sightings": [
			# A huge bumblebee on a huge pink clover flower: once, on the way back.
			{"card": "giant_bumblebee", "legs": "back", "side": 0.0, "near": 5.0, "far": 9.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 0.5},
			# A huge green grasshopper clinging to a thick grass stem: once, on a later run (the third leg on).
			{"card": "giant_grasshopper", "legs": "later", "side": 0.0, "near": 7.0, "far": 12.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 0.7},
			# A ladybird the size of a car climbs a stalk by the road, once: on the way out.
			{"card": "giant_ladybird", "legs": "out", "credits": true, "side": 0.0, "near": 9.0, "far": 20.0, "rise": 0.0,
					"from": 0.15, "to": 0.85, "scale": 1.0},
		],
		"place_names": {"Stow-on-the-Wold": "Cloverholm", "Bourton-on-the-Water": "Dewpond",
				"Northleach": "Buttercup Cross", "Fossebridge": "Snail Bridge", "Fosse Cross": "Dandelion Down", "*": ""},
	},
	"amber": {
		"from": 150.0,
		"road_half": 2.9,
		"wall_below": 9999.0,
		"fell_above": 9999.0,
		"wall_stone": [0.20, 0.18, 0.13, 0.50, 0.45, 0.33],
		"wall_ivy": 0.3,
		"verge": [["leaf_drift", 0.26], ["fern_gold", 0.2], ["bracken_rust", 0.2], ["grass_gold_drift", 0.16],
				["dogwood_red", 0.1], ["toadstools", 0.08]],
		"bank": [["bracken_rust", 0.24], ["fern_gold", 0.16], ["bramble_autumn", 0.16], ["rosehip", 0.14],
				["dogwood_red", 0.12], ["leaf_drift", 0.12], ["ivy_mound", 0.06]],
		"pasture": [["grass_gold_drift", 0.46], ["bracken_rust", 0.2], ["leaf_drift", 0.1], ["rosehip", 0.08],
				["bramble_autumn", 0.08], ["heather_drift", 0.08]],
		"wood_floor": [["leaf_drift", 0.4], ["fern_gold", 0.24], ["bracken_rust", 0.2], ["toadstools", 0.08],
				["holly", 0.08]],
		"field_share": [0.4, 0.4, 0.4],
		"spacing": 0.3,
		"trees_low": [["tree_beech_autumn", 0.24], ["tree_oak_autumn", 0.2], ["tree_maple_crimson", 0.16],
				["tree_birch_gold", 0.14], ["tree_aspen_gold", 0.08], ["tree_cherry_autumn", 0.08], ["tree_pine", 0.06],
				["tree_holly", 0.04]],
		"trees_high": [["tree_larch_gold", 0.4], ["tree_birch_gold", 0.2], ["tree_oak_autumn", 0.15], ["tree_pine", 0.15],
				["tree_rowan_autumn", 0.1]],
		"tree_high_above": 140.0,
		"trees_roadside": [["tree_maple_crimson", 0.24], ["tree_birch_gold", 0.2], ["tree_cherry_autumn", 0.16],
				["tree_rowan_autumn", 0.16], ["tree_beech_autumn", 0.14], ["tree_aspen_gold", 0.1]],
		"roadside_trees": 0.1,
		"specimens": [["stone_mossy", 150, 5.0, 12.0], ["aqueduct", 520, 70.0, 170.0]],
		"ruins": 0.5,
		# Honey stone under russet tiles.
		"house_walls": [[0.70, 0.58, 0.38, 1.0], [0.62, 0.52, 0.36, 1.0], [0.82, 0.76, 0.62, 0.0]],
		"house_roofs": [[0.50, 0.26, 0.16], [0.42, 0.24, 0.17], [0.30, 0.26, 0.22]],
		"land_mix": [0.36, 0.26, 0.09, 0.62],
		"water": {"deep": [0.05, 0.07, 0.07], "shallow": [0.17, 0.16, 0.10]},
		"looks": {
			# Golden hour: the sun low in the west-north-west, the valley in warm haze.
			"golden": {"hour": 19.2, "sun_hour": 19.1, "dusk": 0.3, "top": [0.20, 0.31, 0.55], "low": [0.99, 0.68, 0.36],
					"sun": [1.0, 0.68, 0.32], "sun_power": 1.25, "fog": 0.05, "clouds": 0.3, "mist": 0.5,
					"sky": {"afterglow": 0.45, "glow": [1.0, 0.6, 0.26]}},
			# A misty morning: the sun low in the east through the river's mist.
			"morning": {"hour": 6.0, "sun_hour": 5.6, "dusk": 0.1, "top": [0.50, 0.56, 0.64], "low": [0.98, 0.84, 0.68],
					"sun": [1.0, 0.84, 0.62], "sun_power": 0.95, "fog": 0.27, "clouds": 0.42, "mist": 1.0,
					"sky": {"afterglow": 0.25, "glow": [1.0, 0.78, 0.5]}},
			# Harvest moon: the light is a great moon's, low in the east (where the sun stands at half past five).
			"dusk": {"hour": 21.4, "sun_hour": 5.4, "dusk": 0.86, "top": [0.06, 0.07, 0.17], "low": [0.34, 0.20, 0.17],
					"sun": [1.0, 0.74, 0.48], "sun_power": 0.5, "sun_disc": 0.0, "fog": 0.04, "clouds": 0.2, "mist": 0.45,
					"fill": [0.02, 0.018, 0.02],
					"sky": {"moon": 1.0, "moon_bearing": 70.5, "moon_altitude": 11.9, "moon_size": 6.5, "moon_phase": 1.0,
							"stars": 0.7, "milky_way": 0.15, "afterglow": 0.2, "glow": [0.9, 0.5, 0.26]}},
		},
		# Gold dust in the low light: by day, slow, a few metres up.
		"motes": {"count": 90, "colours": [[1.0, 0.82, 0.42, 0.55], [1.0, 0.70, 0.30, 0.5], [1.0, 0.92, 0.66, 0.45]],
				"low": 0.8, "high": 7.0, "size": 0.5, "span": 70.0, "when": "always", "level": 0.7},
		"cabin_light": {"sun": 0.9},
		"sightings": [
			# A tawny owl perched on a mossy stump among fallen leaves: once, on a later run (the third leg on).
			{"card": "amber_owl", "legs": "later", "side": 0.0, "near": 7.0, "far": 16.0, "rise": -3.0,
					"from": 0.1, "to": 0.9, "scale": 1.6},
			{"card": "fox", "legs": "out", "side": 0.0, "near": 7.0, "far": 14.0, "rise": 1.0, "from": 0.2, "to": 0.7,
					"scale": 1.15},
			{"card": "stag", "legs": "back", "credits": true, "side": 0.0, "near": 55.0, "far": 140.0, "rise": 4.0,
					"from": 0.15, "to": 0.85, "scale": 1.7},
		],
		"place_names": {"St Arvans": "Russetgate", "Tintern": "Amberwell", "Brockweir": "Copperbeech", "Llandogo": "Goldenfall",
				"Whitebrook": "Fernbrook", "Redbrook": "Rowanford", "Monmouth": "Harvest End", "*": ""},
	},
	# The Enchanted Forest: the A466's line and heights up the Wye Valley's gorge from St Arvans past Tintern to
	# Monmouth, and on it a forest that never was, at an endless dusk: immense old trees, mushrooms as tall as
	# trees, plants that shine with their own light, standing stones, ruins. Nothing here is the real valley's but
	# the road, the river and the hills.
	"wye": {
		"from": 150.0,
		"road_half": 2.9,
		"wall_below": 9999.0,
		"fell_above": 9999.0,
		"wall_stone": [0.14, 0.17, 0.16, 0.34, 0.40, 0.36],
		"wall_ivy": 0.55,
		"verge": [["mushroom_cluster", 0.2], ["mushroom_blue", 0.2], ["glow_fern", 0.2], ["lantern_flower", 0.14],
				["moon_lily", 0.12], ["fern_wood", 0.14]],
		"bank": [["glow_fern", 0.2], ["fern_wood", 0.18], ["lantern_flower", 0.14], ["moon_lily", 0.12],
				["mushroom_cluster", 0.12], ["star_moss_drift", 0.14], ["ivy_mound", 0.06], ["crystal", 0.04]],
		"pasture": [["star_moss_drift", 0.34], ["bluebell_drift", 0.2], ["fern_wood", 0.16], ["moon_lily", 0.1],
				["glow_fern", 0.1], ["mushroom_blue", 0.06], ["crystal", 0.04]],
		"wood_floor": [["star_moss_drift", 0.26], ["fern_wood", 0.24], ["glow_fern", 0.16], ["bluebell_drift", 0.16],
				["mushroom_cluster", 0.1], ["mushroom_blue", 0.08]],
		"field_share": [0.4, 0.4, 0.4],
		"spacing": 0.3,
		"trees_low": [["tree_ancient", 0.2], ["tree_dark_fir", 0.26], ["tree_silver", 0.14], ["tree_mushroom", 0.1],
				["tree_willow_glow", 0.1], ["tree_blossom_glow", 0.08], ["tree_beech", 0.12]],
		"trees_high": [["tree_dark_fir", 0.5], ["tree_ancient", 0.2], ["tree_silver", 0.15], ["tree_beech", 0.15]],
		"tree_high_above": 140.0,
		"trees_roadside": [["tree_mushroom", 0.24], ["tree_blossom_glow", 0.2], ["tree_willow_glow", 0.18],
				["tree_silver", 0.2], ["tree_ancient", 0.18]],
		"roadside_trees": 0.09,
		"specimens": [["standing_stone", 130, 5.0, 11.0], ["stone_arch", 420, 9.0, 26.0], ["crystal", 150, 4.6, 7.0]],
		"ruins": 0.8,
		"house_walls": [[0.36, 0.38, 0.36, 1.0], [0.42, 0.40, 0.36, 1.0]],
		"house_roofs": [[0.16, 0.20, 0.22], [0.20, 0.18, 0.24]],
		"land_mix": [0.05, 0.16, 0.13, 0.7],
		"fill": [0.035, 0.055, 0.08],
		"twilight": [[0.26, 0.16, 0.56], [0.22, 0.62, 0.70]],
	},
}
