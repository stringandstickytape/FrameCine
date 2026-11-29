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
##   ruins             roofless shells a kilometre, 30 to 150 m from the road
##   house_walls       [[r, g, b, how much coursed stone shows], ...]; house_roofs [[r, g, b], ...]
##   land_mix          [r, g, b, amount]: the land's colour drawn towards this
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
}
