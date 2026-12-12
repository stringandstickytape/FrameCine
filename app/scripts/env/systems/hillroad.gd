extends "res://scripts/env/systems/env_system.gd"

const Comfort := preload("res://scripts/comfort/accessibility.gd")

## A real road over real land, the car travelling along it (docs/environments/hillroad.md): seven routes, each one
## baked file (tools/hill_route): the road's line every 5 m, the land at two grains (10 m near the road, 60 m
## beyond), the land's colour and cover, the lakes, the places along the way and the map's buildings by the road.
## What differs from road to road is in hillroad_profiles.gd.
##
## What is here: the land to 6 km either side, the road with its verges, dry-stone walls where the profile has them,
## lakes and a sea as flat water, a causeway where the road crosses water, the map's buildings as houses (and a
## garden's ruins), the car on the left of the road. Everything that grows is a card: one picture on two crossed
## quads that become one quad facing the eye with distance; ground cover on the verge, the bank and the open ground
## to 340 m, trees by the road, in the fields and in the map's woods. A stretch of road is planted as the car nears
## it and let go behind it, on a worker thread.
## Time of day and weather as roadway.gd has them (the same settings: morning to night or with the film; clear,
## overcast, fog, rain, storm or mixed along the road): the sky, the sun and the sky's light on everything here, the
## air's haze, wet ground and tarmac, the car's dipped beams after dark and in murk, rain and wipers through the
## room's weather system and the cabin kit, a storm's sheet lightning and thunder. Season: a cast on the cards.
## Oncoming traffic (hillroad_traffic.gd): cars and vans in the other lane.
## What is not: signs.
##
## The viewer's seat stays at the room's origin; the land moves and turns under the car (as roadway.gd). The car
## slows for bends (never more than `bend_g` across), its body follows the road's heading with a damped spring, and
## `tilt` is how much of the road's slope the car takes (1: all of it, 0: the cabin stays level).
##
## For the cabin kit (it asks for the system "motorway"): speed_mph(), rain_level(), wet_level(), wiper_phase(),
## day_level(). Signals: journey.speed, journey.progress. Also car_pose(), car_rates(), current_km(), road_length().
## For the route map (route_map.gd): outline(), places(), waters(), ground(), land_box(), going_forward().

const EnvChecks := preload("res://scripts/env/env_checks.gd")
const ProcCache := preload("res://scripts/env/proc_cache.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const HillTraffic := preload("res://scripts/env/systems/hillroad_traffic.gd")
const Rail := preload("res://scripts/env/systems/hillroad_rail.gd")
const Fantasy := preload("res://scripts/env/systems/hillroad_fantasy.gd")
const LAND_SHADER := preload("res://shaders/env_hillroad_land.gdshader")
const ROAD_SHADER := preload("res://shaders/env_hillroad_road.gdshader")
const WALL_SHADER := preload("res://shaders/env_hillroad_wall.gdshader")
const HOUSE_SHADER := preload("res://shaders/env_hillroad_house.gdshader")
const RUIN_SHADER := preload("res://shaders/env_hillroad_ruin.gdshader")
const WATER_SHADER := preload("res://shaders/env_hillroad_water.gdshader")
const DECK_SHADER := preload("res://shaders/env_hillroad_deck.gdshader")
const CARD_SHADER := preload("res://shaders/env_hillroad_card.gdshader")
const CARD_ARRAY_SHADER := preload("res://shaders/env_hillroad_card_array.gdshader")
const TREE_SHADER := preload("res://shaders/env_hillroad_tree.gdshader")
const GLOW_SHADER := preload("res://shaders/env_hillroad_glow.gdshader")
const TRACK_SHADER := preload("res://shaders/env_hillroad_track.gdshader")
const Planter := preload("res://scripts/env/systems/roadway/planter.gd")
const FloraLibrary := preload("res://scripts/env/flora/flora_library.gd")

const MTEX_HEADER := 32
const HILL_GLOBALS := {
	"hill_sun_dir": Vector4(0.3, 0.6, 0.7, 11000.0),
	"hill_sun_colour": Vector4(0.8, 0.74, 0.62, 0.0),
	"hill_sky_colour": Vector4(0.27, 0.32, 0.39, 0.0),
	"hill_haze_colour": Vector4(0.66, 0.73, 0.8, 0.0),
	"hill_env": Vector4(0.0, 0.0, 0.0, 0.0),
	"hill_beam_at": Vector4(0.0, 0.65, -2.1, 0.93),
	"hill_viewer_world": Vector4(0.0, 1.2, 0.0, 1.0),
	"hill_sun_world": Vector4(0.3, 0.6, 0.7, 0.25),
	"hill_deck": Vector4(0.0, 0.0, 0.0, 0.0),
	"hill_stage": Vector4(0.0, 0.0, 0.0, 0.0),
	"hill_room_inv_x": Vector4(1.0, 0.0, 0.0, 0.0),
	"hill_room_inv_y": Vector4(0.0, 1.0, 0.0, 0.0),
	"hill_room_inv_z": Vector4(0.0, 0.0, 1.0, 0.0),
	# The journey's place for shaders (hillroad_fantasy.gd): x metres along the line, y the way it goes, z its
	# speed, w the wave's front; and x the leg, y the show's level, z seconds, w the wave's level.
	"hill_journey": Vector4(0.0, 1.0, 0.0, 0.0),
	"hill_journey_b": Vector4(0.0, 0.0, 0.0, 0.0),
}

const ROUTE_DIR := "res://environments/routes/"
const ROUTES: Array[String] = ["kirkstone", "snake", "fosse", "exmoor", "moors", "llanberis", "newforest", "hartside",
		"norfolk", "wye", "settle", "hope", "dawlish", "cambrian", "conwy", "berwick", "heartwales", "bernina"]
## What differs by route (anything not given is Kirkstone's, the constants below): the height dry-stone walls stop
## at, and what grows. Snake Pass is peat moor: heather and moor grass, little bracken, conifer plantations in the
## valleys either side.
const PROFILES := Profiles.ALL
const MPH := 0.44704
const ROAD_HALF := 2.75
## Houses (the map's buildings within a few hundred metres of the road, tools/hill_route): a box with a pitched
## roof each, its walls and roof one of these (a route's profile may give its own): the Lake District's grey stone
## and whitewash under slate.
const HOUSE_WALLS := [[0.44, 0.44, 0.42, 1.0], [0.36, 0.37, 0.38, 1.0], [0.80, 0.78, 0.72, 0.0], [0.50, 0.47, 0.42, 1.0]]
const HOUSE_ROOFS := [[0.25, 0.27, 0.30], [0.21, 0.22, 0.25], [0.30, 0.29, 0.30]]
const HOUSE_REACH := 2600.0
const HOUSE_CELL := 400.0
## The car keeps left: its middle this far left of the road's.
const CAR_LEFT := 1.3
const SEAT_OVER_ROAD := 0.32
const ACCEL := 1.2
const BRAKE := 2.2
const BODY_YAW_OMEGA := 4.0
const BODY_PITCH_OMEGA := 2.2
const REBASE_M := 1200.0
const CAMERA_FAR := 12500.0
const HAZE_FAR := 11000.0
## Dry-stone walls either side of the road below this height above the sea (the open fell above has none).
const WALL_BELOW := 385.0
const WALL_IN := 3.4
const WALL_OUT := 3.9
const WALL_HEIGHT := 1.25
const FAR_CHUNK := 40
const STRIP_CHUNK := 80
## Road furniture (chevrons, verge posts) in chunks of this many points, each hidden past FURNITURE_REACH metres.
const FURNITURE_CHUNK := 400
const FURNITURE_REACH := 1600.0
const END_MARGIN := 40.0
const TIME_MODES: Array[String] = ["morning", "afternoon", "golden", "dusk", "night", "progress"]
const WEATHER_MODES: Array[String] = ["mixed", "clear", "overcast", "fog", "rain", "fog_rain", "storm"]
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const SEASON_PHASE := {"spring": 0.31, "summer": 0.55, "autumn": 0.785, "winter": 0.04}
## The ground cover's cast by the season (the cards are summer's pictures).
const SEASON_TINT := {"spring": Vector3(0.95, 1.04, 0.88), "summer": Vector3(1.0, 1.0, 1.0),
		"autumn": Vector3(1.16, 0.9, 0.62), "winter": Vector3(0.9, 0.76, 0.56)}
## Land cover classes (tools/hill_route Cover).
const MEADOW := 1
const HEATH := 2
const ROCK := 3
const SCRUB := 4
const BUILT := 5
const WOOD := 6
## How far from the car a chunk of trees, and of low plants, is handed to the planter (and taken back a little later).
const TREE_REACH := 3000.0
const LOW_REACH := 420.0
## Trees in woods stand about this far apart; woods are planted this far from the road.
const WOOD_GRID := 13.0
const WOOD_FROM_ROAD := 900.0
const WIND_ABS := Vector3(0.62, 0.0, -0.78)
## Ground cover is drawn as cards: one picture of the plant (made by an image model, with its own transparency;
## tools/flora/generate_card.py) on two crossed quads, one quad facing the eye from a few metres off. None of it is
## the flora library's (the owner, 2026-11-29: the library's low-plant impostors are too coarse beside these).
## Each: [width, height] of the card, metres. A picture is square and as wide as the card; a card lower than it is
## wide (a drift of heather or grass seen from the side, a bramble mound) uses the picture's lower part.
## Small plants are not worth a card each (the owner): grass and heather are drifts.
const CARD_DIR := "res://environments/flora/cards/"
const CARDS := {"bracken": [1.5, 1.5], "bracken_b": [1.0, 1.0], "bracken_c": [1.45, 1.45], "rushes": [1.0, 1.0],
		"foxglove": [1.6, 1.6], "cow_parsley": [1.25, 1.25], "nettle": [1.15, 1.15], "dock": [1.15, 1.15],
		"thistle": [1.25, 1.25], "meadowsweet": [1.35, 1.35], "gorse": [1.7, 1.7], "bramble": [2.8, 1.85],
		"heather_drift": [2.4, 0.86], "grass_drift": [2.6, 1.1],
		# A garden's borders.
		"lupin": [1.3, 1.3], "delphinium": [1.8, 1.8], "hollyhock": [2.1, 2.1], "rose_pink": [1.6, 1.6],
		"rose_red": [1.5, 1.5], "rose_white": [1.8, 1.8], "peony": [1.1, 1.1], "iris": [1.0, 1.0], "allium": [1.2, 1.2],
		"hydrangea": [1.6, 1.6], "poppy_oriental": [1.0, 1.0], "lavender_row": [3.0, 0.8], "catmint_row": [3.0, 0.7],
		"box_ball": [1.1, 1.1], "wisteria": [2.6, 2.6], "ivy_mound": [2.6, 1.5],
		# Meadow, wood, coast and moor.
		"poppy_drift": [3.0, 0.8], "daisy_drift": [3.0, 0.8], "cornflower_drift": [3.0, 0.8], "buttercup_drift": [3.0, 0.6],
		"bluebell_drift": [3.0, 0.5], "fern_wood": [1.2, 1.2], "rhododendron": [4.2, 3.0], "holly": [3.0, 3.0],
		"thrift_drift": [3.0, 0.4], "campion": [0.8, 0.8], "heather_bloom": [3.0, 0.6], "cotton_grass": [3.0, 0.6],
		"bilberry": [1.5, 0.6],
		# The Alps (the Bernina line).
		"alpenrose": [1.3, 0.9], "alpine_meadow_drift": [1.7, 0.8], "mountain_pine": [3.2, 2.6],
		# Things that stand about.
		"boulder": [2.6, 1.7], "boulder_b": [2.1, 1.1], "urn": [1.7, 1.7], "sundial": [1.2, 1.2],
		"column": [3.6, 3.6],
		# A winter fell.
		"snow_tussock": [1.3, 1.3], "bracken_snow": [1.3, 1.3], "rushes_snow": [1.3, 1.3], "heather_snow": [1.4, 1.0],
		"boulder_snow": [2.2, 2.2], "snow_pole": [3.0, 3.0],
		# A salt-marsh coast.
		"reed_bed": [2.4, 2.4], "sea_lavender_drift": [1.6, 0.7], "marsh_grass_drift": [2.0, 1.0],
		"barley_drift": [2.0, 1.0], "alexanders": [1.3, 1.3], "mallow": [1.1, 1.1], "hedge_row": [2.4, 2.0],
		"boat": [6.0, 4.6],
		# An enchanted forest.
		"mushroom_cluster": [1.3, 1.3], "mushroom_blue": [0.9, 0.9], "lantern_flower": [1.3, 1.3], "glow_fern": [1.1, 1.1],
		"moon_lily": [1.3, 1.3], "star_moss_drift": [3.0, 0.7], "crystal": [1.8, 1.8], "standing_stone": [3.0, 3.0],
		"stone_arch": [5.0, 5.0],
		# An amber autumn valley (the journeys that never were: docs/fantasy-journeys-ideas.md).
		"bracken_rust": [1.5, 1.5], "fern_gold": [1.2, 1.2], "leaf_drift": [3.0, 0.8], "toadstools": [0.7, 0.7],
		"grass_gold_drift": [2.4, 1.5], "rosehip": [1.9, 1.9], "bramble_autumn": [2.8, 1.85], "dogwood_red": [1.7, 1.7],
		"stag": [2.5, 2.5], "fox": [0.8, 0.8], "stone_mossy": [3.2, 3.2],
		# A railway above a sea of cloud.
		"grass_silver_drift": [2.2, 2.2], "meadow_gold_drift": [2.6, 1.4], "edelweiss_drift": [1.0, 0.85],
		"heather_white": [1.3, 1.1], "thistle_silver": [1.2, 1.2], "cotton_gold": [0.9, 0.9], "cairn": [2.4, 2.4],
		"chime_post": [3.0, 3.0], "sky_whale": [60.0, 60.0],
		# The Lantern Sea Express.
		"lantern_post": [5.0, 5.0], "lantern_boat": [5.0, 4.0], "lantern_raft": [3.2, 1.3],
		"lantern_stone": [2.2, 2.2], "lantern_ship": [46.0, 46.0],
		# The Bioluminescent Exoplanet Drive.
		"lumen_fan": [1.8, 1.8], "lumen_bulbs": [1.6, 1.6], "lumen_spiral": [1.5, 1.5], "lumen_moss_drift": [2.6, 1.0],
		"lumen_reed_drift": [2.2, 2.2], "lumen_cups": [1.6, 1.2], "lumen_tendril": [2.4, 2.4], "lumen_pillar": [5.0, 5.0],
		"lumen_grazer": [4.4, 4.4],
		# The Sakura Blossom Line.
		"azalea_pink": [1.6, 1.6], "azalea_white": [1.4, 1.4], "iris_violet_drift": [1.8, 1.8], "petal_drift": [2.6, 0.6],
		"sasa_drift": [1.8, 1.0], "moss_rock": [1.8, 1.8], "wood_gate": [5.0, 5.0], "crane": [1.9, 1.9],
		# The Glass Fjord & Aurora Line.
		"ice_spire": [9.0, 9.0], "ice_shards": [2.4, 2.4], "obsidian_rock": [3.4, 3.4], "iceberg": [16.0, 16.0],
		"frost_stag": [2.6, 2.6],
		# The Mushroom Hollow Road.
		"shroom_amber_cluster": [1.5, 1.5], "shroom_teal_tall": [1.9, 1.9], "shroom_shelf_stump": [2.6, 2.6],
		"moss_glow_drift": [2.4, 0.8], "fern_dusk_drift": [1.6, 1.6], "hollow_owl": [1.1, 1.1],
		# The Paper-Lantern Mountain Pass.
		"lantern_pole_red": [3.4, 3.4], "lantern_pole_gold": [3.4, 3.4], "wayside_shrine": [2.4, 2.4],
		"fern_rain_drift": [2.2, 0.9], "white_fox": [0.9, 0.9],
		# The Coral Highway.
		"coral_fan": [3.0, 3.0], "coral_brain": [2.6, 2.6], "anemone_drift": [2.4, 1.0], "seagrass_drift": [2.0, 1.2],
		"tube_sponges": [2.0, 2.0], "manta_ray": [9.0, 9.0], "jellyfish": [4.0, 4.0],
		# The Midnight Clockwork Express.
		"lamp_gas": [5.0, 5.0], "astrolabe": [7.0, 7.0], "clock_tower": [22.0, 22.0], "gear_half": [6.0, 6.0],
		"grass_bronze_drift": [2.2, 1.3], "thistle_brass": [1.5, 1.5], "brass_stag": [2.6, 2.6],
		# The Red Canyon Road.
		"sandstone_arch": [16.0, 16.0], "sandstone_spire": [14.0, 14.0], "obelisk_ruin": [6.0, 6.0],
		"sage_drift": [2.2, 1.2], "agave": [2.4, 2.4], "cactus_bloom": [1.0, 1.0], "red_grass_drift": [1.8, 1.3],
		"canyon_ibex": [2.2, 2.2],
		# The Winter Glass Kingdom.
		"ice_castle": [44.0, 44.0], "ice_arch": [9.0, 9.0], "ice_lamp": [1.7, 1.7], "reindeer": [2.4, 2.4],
		# The Solarpunk Valley Road.
		"wind_turbine": [70.0, 70.0], "eco_house": [14.0, 14.0], "glass_dome": [11.0, 11.0],
		"lavender_drift": [2.4, 1.2], "white_stork": [1.6, 1.6],
		# The Salt Flats of a Dying Star.
		"salt_spire": [12.0, 12.0], "salt_ridge_drift": [3.0, 0.8], "salt_crystals": [2.2, 1.4], "brass_dish": [16.0, 16.0],
		"shrub_red_salt": [1.4, 1.4], "flamingo": [1.7, 1.7],
		# The Lunar Mare.
		"moon_boulder": [3.6, 3.6], "moon_rocks_drift": [3.0, 0.5], "beacon_mast": [7.0, 7.0],
		"habitat_dome": [10.0, 10.0], "solar_array": [9.0, 9.0], "lunar_rover": [3.4, 3.4],
		# The Obsidian Caldera.
		"lava_vent": [12.0, 12.0], "basalt_columns": [9.0, 9.0], "obsidian_shard": [4.6, 4.6],
		"ember_grass_drift": [2.2, 1.1], "lava_pool_drift": [3.6, 0.9], "fire_lily": [1.3, 1.3], "salamander": [2.0, 2.0],
		# The Martian Canyon.
		"mars_boulder": [3.4, 3.4], "mars_rocks_drift": [3.0, 0.7], "mars_mesa": [70.0, 70.0],
		"mars_greenhouse": [12.0, 12.0], "mars_habitat": [9.0, 9.0], "mars_mast": [7.0, 7.0], "dust_devil": [16.0, 16.0],
		# The Starlight Archipelago.
		"lighthouse_white": [34.0, 34.0], "sea_stack": [28.0, 28.0], "island_pines": [22.0, 22.0],
		"star_grass_drift": [2.4, 1.2], "sea_thrift_night": [1.0, 1.0], "fishing_boat_lamp": [8.0, 8.0],
		"star_whale": [26.0, 26.0],
		# The Ancient Aqueduct Road.
		"aqueduct_arches": [70.0, 70.0], "marble_colonnade": [14.0, 14.0], "column_broken": [5.0, 5.0], "rosemary_drift": [2.2, 1.1], "goat_white": [1.9, 1.9],
		# The Petrified Jungle.
		"orchid_lantern": [1.7, 1.7], "fern_emerald_drift": [2.6, 1.3], "horsetail_drift": [2.6, 1.7], "petrified_trunk": [7.0, 7.0], "stone_idol": [5.0, 5.0], "dragonfly_giant": [3.0, 3.0],
		# The Rim Road.
		"relay_pylon": [14.0, 14.0], "relay_dish": [9.0, 9.0], "habitat_white": [12.0, 12.0], "grass_emerald_drift": [2.4, 1.2], "flower_cyan_drift": [2.4, 1.2], "sea_bird_white": [1.8, 1.8],
		# The Neon Rain Express.
		"tower_cyan": [60.0, 60.0], "tower_magenta": [50.0, 50.0], "tower_amber": [44.0, 44.0], "neon_sign_post": [9.0, 9.0], "street_lamp_cyan": [8.0, 8.0], "fern_wet_drift": [2.4, 1.2], "umbrella_stall": [5.0, 5.0], "holo_koi": [14.0, 14.0],
		# Sky-Whale Canyon.
		"gorge_whale": [44.0, 44.0], "cliff_shrine": [5.0, 5.0], "prayer_flags": [8.0, 8.0], "moss_emerald_drift": [2.4, 1.2], "gentian_drift": [2.2, 1.1], "mountain_goat": [2.0, 2.0],
		# The Giant's Meadow.
		"giant_clover_drift": [7.0, 3.5], "giant_buttercup": [6.0, 6.0], "giant_toadstool": [16.0, 16.0], "giant_snail": [6.0, 6.0], "giant_ladybird": [12.0, 12.0], "giant_acorn": [4.4, 4.4],
		# The journeys' return and later-run sightings.
		"amber_owl": [1.6, 1.6], "cloud_eagle": [2.6, 2.6], "lantern_heron": [2.2, 2.2], "lantern_seal": [2.2, 2.2],
		"lumen_drifter": [5.0, 5.0], "lumen_strider": [6.0, 6.0], "sakura_fox": [1.6, 1.6], "sakura_deer": [2.2, 2.2],
		"fjord_fox": [1.5, 1.5], "fjord_owl": [1.6, 1.6], "hollow_hedgehog": [1.3, 1.3], "hollow_badger": [1.8, 1.8],
		"pass_crane": [2.4, 2.4], "pass_deer": [2.2, 2.2], "sea_turtle": [3.4, 3.4], "brass_owl": [2.2, 2.2],
		"brass_fox": [1.8, 1.8], "canyon_tortoise": [1.4, 1.4], "canyon_coyote": [1.8, 1.8], "winter_hare": [1.3, 1.3],
		"ice_swan": [2.2, 2.2], "meadow_hare": [1.4, 1.4], "white_balloon": [22.0, 22.0], "salt_llama": [2.4, 2.4],
		"salt_fox": [1.3, 1.3], "lunar_lander": [5.0, 5.0], "lunar_telescope": [5.0, 5.0], "fire_bird": [2.4, 2.4],
		"ember_goat": [2.2, 2.2], "mars_rover": [3.0, 3.0], "mars_lander": [6.0, 6.0], "star_seal": [2.0, 2.0],
		"star_swan": [2.0, 2.0], "marble_tortoise": [1.4, 1.4], "hoopoe_capital": [1.6, 1.6], "butterfly_giant": [3.0, 3.0],
		"feather_runner": [2.2, 2.2], "white_deer": [2.4, 2.4], "ring_drone": [3.0, 3.0], "neon_cat": [1.8, 1.8],
		"neon_drone": [3.0, 3.0], "whale_calf": [22.0, 22.0], "giant_bumblebee": [7.0, 7.0], "giant_grasshopper": [9.0, 9.0]}
## Cards of stone: they do not sway, and a far one is not drawn larger to stand for its neighbours.
const SOLID: Array[String] = ["boulder", "boulder_b", "urn", "sundial", "column", "boulder_snow", "snow_pole", "boat",
		"crystal", "standing_stone", "stone_arch", "windmill", "stag", "fox", "stone_mossy", "aqueduct",
		"cairn", "chime_post", "sky_whale", "lantern_post", "lantern_boat", "lantern_raft", "lantern_stone",
		"lantern_ship", "lumen_pillar", "lumen_grazer", "moss_rock", "wood_gate",
		"crane", "ice_spire", "ice_shards", "obsidian_rock", "iceberg", "frost_stag",
		"shroom_shelf_stump", "hollow_owl", "lantern_pole_red", "lantern_pole_gold", "wayside_shrine", "white_fox",
		"coral_brain", "manta_ray", "lamp_gas", "astrolabe", "clock_tower", "gear_half", "brass_stag",
		"sandstone_arch", "sandstone_spire", "obelisk_ruin", "agave", "cactus_bloom", "canyon_ibex",
		"ice_castle", "ice_arch", "ice_lamp", "reindeer", "wind_turbine", "eco_house", "glass_dome", "white_stork",
		"salt_spire", "salt_crystals", "brass_dish", "flamingo",
		"moon_boulder", "moon_rocks_drift", "moon_spire", "beacon_mast", "habitat_dome", "solar_array", "lunar_rover",
		"lava_vent", "basalt_columns", "obsidian_shard", "lava_pool_drift", "salamander",
		"mars_boulder", "mars_rocks_drift", "mars_mesa", "mars_spire", "mars_greenhouse", "mars_habitat", "mars_mast",
		"lighthouse_white", "sea_stack", "island_pines", "fishing_boat_lamp", "star_whale",
		"aqueduct_arches", "marble_colonnade", "column_broken", "goat_white",
		"petrified_trunk", "stone_idol", "dragonfly_giant",
		"relay_pylon", "relay_dish", "habitat_white", "sea_bird_white",
		"tower_cyan", "tower_magenta", "tower_amber", "neon_sign_post", "street_lamp_cyan", "umbrella_stall", "holo_koi",
		"gorge_whale", "cliff_shrine", "prayer_flags", "mountain_goat",
		"giant_toadstool", "giant_snail", "giant_ladybird", "giant_acorn",
		"amber_owl", "cloud_eagle", "lantern_heron", "lantern_seal", "lumen_drifter", "lumen_strider",
		"sakura_fox", "sakura_deer", "fjord_fox", "fjord_owl", "hollow_hedgehog", "hollow_badger",
		"pass_crane", "pass_deer", "sea_turtle", "brass_owl", "brass_fox", "canyon_tortoise",
		"canyon_coyote", "winter_hare", "ice_swan", "meadow_hare", "white_balloon", "salt_llama",
		"salt_fox", "lunar_lander", "lunar_telescope", "fire_bird", "ember_goat", "mars_rover",
		"mars_lander", "star_seal", "star_swan", "marble_tortoise", "hoopoe_capital", "butterfly_giant",
		"feather_runner", "white_deer", "ring_drone", "neon_cat", "neon_drone", "whale_calf",
		"giant_bumblebee", "giant_grasshopper"]
## Cards that shine with their own light after dark (an enchanted forest): how strongly. The bright parts of the
## picture are what shine.
const GLOW := {"mushroom_cluster": 1.0, "mushroom_blue": 1.1, "lantern_flower": 1.0, "glow_fern": 0.8, "moon_lily": 0.8,
		"star_moss_drift": 0.9, "crystal": 1.0, "standing_stone": 0.7, "stone_arch": 0.8, "tree_ancient": 0.9,
		"tree_silver": 0.8, "tree_mushroom": 1.0, "tree_willow_glow": 0.8, "tree_blossom_glow": 0.6,
		"lantern_post": 1.2, "lantern_boat": 1.1, "lantern_raft": 1.1, "lantern_stone": 1.0, "lantern_ship": 1.0,
		"tree_pine_lantern": 1.1,
		"lumen_fan": 1.1, "lumen_bulbs": 1.2, "lumen_spiral": 1.1, "lumen_moss_drift": 1.2, "lumen_reed_drift": 1.2,
		"lumen_cups": 1.1, "lumen_tendril": 1.1, "lumen_pillar": 1.0, "lumen_grazer": 1.0, "tree_lumen_umbrella": 1.2,
		"tree_lumen_spire": 1.2, "tree_lumen_coral": 1.2,
		"ice_spire": 0.7, "ice_shards": 0.7, "iceberg": 0.6,
		"shroom_amber_cluster": 1.2, "shroom_teal_tall": 1.2, "shroom_shelf_stump": 1.0, "moss_glow_drift": 1.1,
		"fern_dusk_drift": 0.6, "tree_willow_roots": 1.0, "tree_shroom_giant": 1.2, "tree_oak_hollow": 1.0,
		"hollow_owl": 0.8,
		"lantern_pole_red": 1.2, "lantern_pole_gold": 1.2, "wayside_shrine": 1.0,
		"kelp_tall": 0.3, "kelp_glow": 0.8, "coral_spire": 0.6, "coral_fan": 0.6, "coral_brain": 0.5,
		"anemone_drift": 0.7, "tube_sponges": 0.5, "jellyfish": 1.0,
		"lamp_gas": 1.3, "astrolabe": 0.5, "clock_tower": 0.6, "tree_fir_night": 0.25, "tree_copperleaf": 0.35,
		"brass_stag": 1.3,
		"ice_castle": 0.9, "ice_arch": 0.4, "ice_lamp": 1.3, "tree_fir_lights": 0.6,
		"salt_spire": 0.25, "salt_crystals": 0.3,
		"beacon_mast": 1.2, "habitat_dome": 0.7, "lunar_rover": 0.3,
		"lava_vent": 1.3, "obsidian_shard": 0.3, "ember_grass_drift": 0.7, "lava_pool_drift": 1.4, "fire_lily": 0.6,
		"salamander": 0.7, "tree_charred": 0.6,
		"mars_greenhouse": 0.6, "mars_habitat": 0.6, "mars_mast": 0.9,
		"lighthouse_white": 1.0, "star_grass_drift": 0.6, "fishing_boat_lamp": 1.6, "sea_stack": 0.35, "island_pines": 0.35, "star_whale": 0.8,
		"tree_pine_star": 0.5,
		"orchid_lantern": 0.7,
		"relay_pylon": 0.5, "relay_dish": 0.3, "habitat_white": 0.4,
		"tower_cyan": 1.0, "tower_magenta": 1.0, "tower_amber": 0.9, "neon_sign_post": 1.3, "street_lamp_cyan": 1.1, "tree_neon_wire": 0.9, "fern_wet_drift": 0.25, "umbrella_stall": 1.0, "holo_koi": 1.3,
		"gorge_whale": 1.0, "cliff_shrine": 0.5,
		"lantern_heron": 0.6, "lantern_seal": 0.6, "lumen_drifter": 1.2, "lumen_strider": 1.0, "fjord_fox": 0.3,
		"fjord_owl": 0.3, "hollow_hedgehog": 1.2, "hollow_badger": 1.2, "pass_crane": 0.6, "pass_deer": 0.6,
		"brass_owl": 0.9, "brass_fox": 0.9, "winter_hare": 0.6, "ice_swan": 0.8, "lunar_lander": 0.3,
		"lunar_telescope": 0.4, "fire_bird": 1.2, "ember_goat": 1.5, "mars_rover": 0.2, "mars_lander": 0.2,
		"star_seal": 0.6, "star_swan": 0.8, "butterfly_giant": 0.3, "ring_drone": 0.6, "neon_cat": 1.0,
		"neon_drone": 1.2, "whale_calf": 1.0}
## The trees are cards too (the owner, 2026-11-29: the cards are better than the library's impostors): [the card's
## side, metres]. A tree's picture is square, the tree standing in its middle from the bottom edge to its top.
## Each is whole to TREE_REACH, never thinned, and is one quad from further off than a small plant is.
const TREE_CARDS := {"tree_sitka": 23.0, "tree_larch": 19.0, "tree_pine": 17.0, "tree_birch": 13.0,
		"tree_rowan": 7.5, "tree_oak": 15.0, "tree_hawthorn": 6.0, "tree_ash": 17.0, "tree_sycamore": 17.0,
		"tree_alder": 14.0,
		"tree_cherry": 7.5, "tree_magnolia": 6.5, "tree_laburnum": 7.5, "tree_willow": 13.0, "tree_cedar": 21.0,
		"tree_yew": 4.5, "tree_copper_beech": 19.0, "tree_cypress": 12.0, "tree_beech": 21.0, "tree_redwood": 40.0,
		"tree_douglas": 35.0, "tree_holly": 8.5, "tree_apple": 5.5, "tree_lime": 23.0, "tree_chestnut": 19.0,
		"tree_spruce_snow": 22.0, "tree_pine_snow": 16.0, "tree_bare_snow": 16.0, "tree_birch_snow": 12.0,
		"tree_hawthorn_snow": 5.5, "tree_larch_snow": 18.0,
		"tree_arolla": 15.0, "tree_norway_spruce": 28.0,
		"tree_corsican_pine": 22.0, "tree_poplar": 22.0, "windmill": 18.0,
		"tree_ancient": 30.0, "tree_silver": 18.0, "tree_mushroom": 10.0, "tree_willow_glow": 14.0,
		"tree_blossom_glow": 8.0, "tree_dark_fir": 26.0,
		"tree_maple_crimson": 12.0, "tree_beech_autumn": 22.0, "tree_birch_gold": 14.0, "tree_oak_autumn": 16.0,
		"tree_larch_gold": 20.0, "tree_aspen_gold": 17.0, "tree_rowan_autumn": 8.0, "tree_cherry_autumn": 9.0,
		"aqueduct": 26.0,
		"tree_pine_wind": 11.0, "tree_birch_silver": 12.0, "tree_rowan_white": 7.0,
		"tree_pine_lantern": 11.0,
		"tree_lumen_umbrella": 12.0, "tree_lumen_spire": 13.0, "tree_lumen_coral": 11.0,
		"tree_sakura_pink": 11.0, "tree_sakura_white": 12.0, "tree_sakura_weeping": 10.0, "tree_maple_fresh": 8.0,
		"tree_bamboo_grove": 10.0, "tree_pine_cloud": 8.0,
		"tree_pine_crystal": 15.0, "tree_spruce_crystal": 16.0, "tree_birch_ice": 11.0,
		"tree_willow_roots": 13.0, "tree_shroom_giant": 12.0, "tree_oak_hollow": 17.0,
		"tree_cedar_dark": 20.0, "tree_cedar_tall": 26.0,
		"kelp_tall": 16.0, "kelp_glow": 13.0, "coral_spire": 9.0,
		"tree_fir_night": 22.0, "tree_copperleaf": 13.0,
		"tree_juniper_twisted": 7.0, "tree_palm_oasis": 13.0, "tree_cottonwood_gold": 14.0,
		"tree_fir_lights": 17.0, "tree_orchard": 7.0, "tree_dead_white": 8.0,
		"moon_spire": 11.0, "tree_charred": 9.0, "mars_spire": 13.0,
		"tree_pine_star": 10.0,
		"tree_olive": 7.0, "tree_stone_pine": 16.0,
		"tree_fern_giant": 9.0, "tree_jungle_giant": 30.0, "tree_cycad": 6.0,
		"tree_umbrella": 12.0, "tree_blue_palm": 10.0,
		"tree_neon_wire": 7.0,
		"tree_mossy_pine": 13.0, "tree_rhododendron": 6.0,
		"tree_giant_daisy": 26.0, "tree_giant_dandelion": 30.0, "tree_giant_grass": 22.0, "tree_giant_foxglove": 28.0}
const TREE_LOD := [70.0, 130.0]
## Every tree is one kind of plant to a chunk ("trees": one draw), its picture a layer of one array of pictures,
## TREE_PIXELS a side; which layer and how large ride with each tree.
const TREES_KEY := "trees"
const TREE_PIXELS := 1536
## A chunk's cards are drawn while the car is within this of its middle.
const CARD_REACH := 760.0
## Ground cover is planted out to this far from the road, in this many tries a road point and side.
const FIELD_TO := 340.0
const FIELD_SLOTS := 340
const TREES_LOW := [["tree_oak", 0.34], ["tree_ash", 0.2], ["tree_sycamore", 0.16], ["tree_birch", 0.12],
		["tree_alder", 0.12], ["tree_rowan", 0.06]]
const TREES_HIGH := [["tree_birch", 0.3], ["tree_oak", 0.18], ["tree_rowan", 0.14], ["tree_hawthorn", 0.12],
		["tree_pine", 0.14], ["tree_larch", 0.12]]
const TREES_ROADSIDE := [["tree_hawthorn", 0.35], ["tree_ash", 0.2], ["tree_sycamore", 0.2], ["tree_oak", 0.15],
		["tree_birch", 0.1]]
## Ground cover (every one a card, CARDS): on the verge, on the fell, in pasture.
const VERGE := [["cow_parsley", 0.22], ["nettle", 0.16], ["dock", 0.14], ["foxglove", 0.14], ["thistle", 0.12],
		["meadowsweet", 0.12], ["bracken_b", 0.1]]
const FELL := [["bracken", 0.28], ["bracken_b", 0.12], ["bracken_c", 0.1], ["heather_drift", 0.2],
		["grass_drift", 0.15], ["rushes", 0.1], ["gorse", 0.05]]
const PASTURE := [["grass_drift", 0.35], ["rushes", 0.2], ["bracken_b", 0.1], ["dock", 0.1], ["thistle", 0.1],
		["nettle", 0.08], ["bramble", 0.07]]

var _root: Node3D
var _world: Node3D
var _chunks: Array = []
var _mat_land: ShaderMaterial
var _mat_road: ShaderMaterial
var _mat_house: ShaderMaterial
var _mat_ruin: ShaderMaterial
# The houses: [x, z, half length, half depth, bearing, the land's height] each, and which stand in each 20 m cell
# (in_house()).
var _houses: Array = []
var _house_cells := {}
var house_count := 0
## Where the ruins stand, kilometres along the road (a test's, a picture's).
var ruin_km: Array[float] = []
var _mat_water: ShaderMaterial
var _mat_sea: ShaderMaterial
## The sea of cloud's plane (a profile's `cloud_sea`), or null.
var _deck: MeshInstance3D
var _mat_lake: ShaderMaterial
var _mat_wall: ShaderMaterial
static var _land_pictures := {}
static var _hill_globals_made := false
static var _astc4 := -1
static var _card_img_cache := {}
static var _card_px_cache := {}
static var _card_cache_mutex := Mutex.new()
var _planter: Planter
var _traffic: Node3D
var _traffic_density := -1.0
# The route's profile (PROFILES), Kirkstone's unless the route gives its own.
var _wall_below := WALL_BELOW
var _fell: Array = FELL
var _pasture: Array = PASTURE
var _verge: Array = VERGE
var _trees_low: Array = TREES_LOW
var _trees_high: Array = TREES_HIGH
var _trees_roadside: Array = TREES_ROADSIDE
var _fell_above := 250.0
var _bank: Array = []
var _wood_floor: Array = []
var _field_share: Array = [0.6, 0.3, 0.0]
var _tree_high_above := 220.0
var _roadside_trees := 0.035
# How much room a low plant keeps: no two stand nearer than this share of their cards' widths added (0: none kept).
var _spacing := 0.0
# Snow lying (0..1); the ground below this height is marsh and grows that table; a fill light the land always has
# (an enchanted forest is never black); a twilight sky of the profile's own colours.
var _snow := 0.0
var _marsh_below := -1000.0
var _marsh: Array = []
var _fill := Vector3.ZERO
var _twilight: Array = []
var _specimens: Array = []
var _ruins := 0.0
var _land_mix: Array = []
# The trees and ground-cover cards this route grows, grouped by native pixel size (1024 vs 1536) into Texture2DArray buckets.
var _tree_layer := {}
var _tree_buckets := {}
var _tree_slot := {}
var _card_buckets := {}
var _card_slot := {}
var _bucket_images := {}
# Where the drive begins and turns round at the low end, metres along the line.
var _from := END_MARGIN
# Half the paving's width, and how much wider that is than ROAD_HALF (walls, verge plants and the car's place in
# its lane move out with it).
var _road_half := ROAD_HALF
## A railway (the route's file has "rail"): the line's own builder and its stops (hillroad_rail.gd), or null.
var _rail: RefCounted
## The journey's place, legs, light and moments (hillroad_fantasy.gd).
var _fx: RefCounted
## The profile's looks: what a time of day is here ({time mode: {...}}; see _look_for()).
var _looks := {}
## How far left of the line's middle the vehicle is (a car keeps to its lane; a train is on its track).
var _lane := CAR_LEFT
var _accel := ACCEL
var _brake := BRAKE
## Where the way ends (metres along): the vehicle turns back there.
var _to := 0.0
var _widen := 0.0
# The sea's level (a route on a coast), or -1000: none.
var _sea := -1000.0
# Valley floor base altitude (metres) for low-lying mist.
var _mist_base_y := 0.0
# How the houses look here: walls [r, g, b, how much coursed stone shows] and roofs [r, g, b].
var _house_walls: Array = HOUSE_WALLS
var _house_roofs: Array = HOUSE_ROOFS
## Every material of this system that takes the light (shaders/env_hillroad_light.gdshaderinc).
var _lit: Array[ShaderMaterial] = []
var _look := {}
var _sun_abs := Vector3(-0.55, 0.62, 0.56)
var _sun_col := Color(1.0, 0.95, 0.86)
var _sun_strength := 1.5
var _fill_col := Color(0.72, 0.82, 1.0)
var _fill_e := 0.85
var _fog_lin := Color(0.27, 0.42, 0.6)
var _drive_time := 0.0
var _day_level := 0.75
var _wet_level := 0.0
var _rain_level := 0.0
var _fog_density := 0.03
var _headlight_now := 0.0
var _wiper_phase := 0.0
var _lightning := 0.0
var _lightning_timer := 2.0
var _next_lightning := 9.0
var _thunder_delay := -1.0
var _rng := RandomNumberGenerator.new()
var _sent := {"rain": -1.0, "wet": -1.0, "fog": -1.0, "lightning": -1.0, "dusk": -1.0, "age": 0.0}
var _look_due := true
var looks_sent := 0
var _card_mats := {}
var _card_mesh := {}
var card_count := 0
var _tree_pictures: Array[Image] = []
# Card pictures the worker has read and no material has taken yet (under _tree_mutex), and whether it has read them.
var _card_pictures := {}
var _cards_loaded := false
var _tree_loaded := false
var _tree_mutex := Mutex.new()
## Held while the card and tree pictures are read (_load_card_pictures, _load_tree_pictures).
var _card_load_mutex := Mutex.new()
var _tree_load_mutex := Mutex.new()
var tree_count := 0
var _strip_queue: Array = []
# A stretch (its first point) -> 1 in the queue or being planned, 2 planted; and what a planted one holds:
# [its nodes, cards, trees, triangles].
var _strip_state := {}
var _strip_nodes := {}
# The lakes, for in_water(): [box, ring, the water's level] each.
var _waters: Array = []
const WATER_SHORE := 40.0
# The land's corner and size, for its colour's coordinates (read once from the file's head).
var _uv_from := Vector2.ZERO
# The far land's chunks the worker makes ([ci, cj, nx, nz, ox, oz] each), and what _grid_arrays() needs for them.
var _far_later: Array = []
var _far_skip := {}
var _far_per_tile := 0
var _uv_span := Vector2.ZERO
## In the queue of stretches to plant: the woods (one piece of work for the whole route).
const WOODS := -1
## A stretch is planted when the car comes within STRIP_PLANT of its middle and let go beyond STRIP_DROP (its cards
## are drawn to CARD_REACH).
const STRIP_PLANT := 1150.0
const STRIP_DROP := 1500.0
## And the houses' meshes.
const HOUSES := -2
## And the far land beyond FAR_NOW of the start (the first thing the worker does).
const FAR := -3
## A railway's line beyond what build() made (hillroad_rail.gd, "The line built a stretch at a time").
const RAIL := -4
## The near land's super-tiles beyond NEAR_NOW of the start (_build_near()), NEAR_BATCH a turn.
const NEAR := -5
## The lakes' sheets (_build_lakes()).
const LAKES := -6
var _lakes_later := false
const NEAR_NOW := 1200.0
const NEAR_BATCH := 3
var _near_later: Array = []
var _near_holes := {}
var _near_grp := 2
const FAR_NOW := 4500.0
var _strip_task_id := -1
var _rail_guard := 0
var _strip_done: Array = []
var _strip_mutex := Mutex.new()
var strips_planted := 0
var _far_h := PackedFloat32Array()
var _near_h := {}
var _edge := PackedFloat32Array()
var _cover := PackedByteArray()
var _road_cells := {}
## [k, origin, flora, centre x, centre z, reach, shown]
var _plant_chunks: Array = []
var _stream_in := 0.0
var plant_count := 0
## How many things have been planted standing in the sea (tests).
var sea_specimens := 0
var _head := {}
var _n := 0
var _step := 5.0
var _px := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _py := PackedFloat32Array()
var _heading := PackedFloat32Array()
var _kappa := PackedFloat32Array()
var _length := 0.0

var _s := 0.0
var _dir := 1.0
var _speed := 0.0
var _started := false
var _yaw := 0.0
var _yaw_v := 0.0
var _path_h := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _rates := Vector3.ZERO
var _body_reset := true
var _car_xf := Transform3D()
var _rebase_x := 0.0
var _rebase_z := 0.0
var _glow_bearing_sent := -999.0
var _sun_alt_sent := -999.0
var _sun_disc_sent := -999.0
var _camera_far_was := {}
var triangles := 0
# 1-draw ambient life: coastal gulls and magical twilight motes.
var _birds_mmi: MultiMeshInstance3D
var _birds_buf := PackedFloat32Array()
var _birds_data: Array = []
var _motes_mmi: MultiMeshInstance3D
var _motes_mat: ShaderMaterial
var _motes_buf := PackedFloat32Array()
var _motes_data: Array = []
var _motes_when := "dark"
var _motes_span := 90.0
var _motes_rise := 0.0
var _motes_level := 1.35


static func spec() -> Dictionary:
	return {
		"kind": "journey",
		"moves_viewer": false,
		"description": "A real road over real land, the car travelling along it (ten bundled routes: Kirkstone "
				+ "Pass, Snake Pass, the Fosse Way as a garden, the Exmoor coast, the North York Moors, Llanberis Pass, "
				+ "the New Forest, Hartside in snow, the North Norfolk coast, the Wye Valley as an enchanted forest): the land, road, walls, lakes and sea from open data, the map's buildings as houses, "
				+ "woods where the map has them, plants and trees as picture cards, time of day and weather.",
		"params": {
			"route": {"type": "enum", "values": ROUTES, "default": "kirkstone", "description": "which bundled route"},
			"profile": {"type": "string", "max": 40, "default": "",
					"description": "what is drawn on the route's land (hillroad_profiles.gd): the route's own if not "
					+ "given; another for a journey that never was on a real line (amber on the Wye's road)"},
			"direction": {"type": "enum", "values": ["north", "south"], "default": "north", "live": true,
					"description": "which way along the route"},
			"cruise_mph": {"type": "float", "min": 5.0, "max": 125.0, "default": 30.0, "live": true,
					"description": "the speed on the straights"},
			"bend_g": {"type": "float", "min": 0.5, "max": 4.0, "default": 2.0, "live": true,
					"description": "the most sideways acceleration in a bend, m/s2: the car slows to keep to it"},
			"tilt": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "how much of the road's slope the car takes: 1 all of it, 0 the cabin stays level"},
			"speed_scale": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "the speed's part of the cruise (bind it to comfort.motion)"},
			"time_mode": {"type": "enum", "values": TIME_MODES, "default": "afternoon", "live": true,
					"description": "a fixed time of day, or progress: golden hour to night across the film"},
			"weather_mode": {"type": "enum", "values": WEATHER_MODES, "default": "clear", "live": true,
					"description": "a fixed weather, or mixed: it changes along the road"},
			"flicker_allowed": {"type": "bool", "default": true, "live": true,
					"description": "whether a thunderstorm's sheet lightning shows (a slow swell, never a flash)"},
			"headlights": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "how bright the car's own beams are when dusk, night, fog or rain calls for them"},
			"ride_height": {"type": "float", "min": 0.1, "max": 2.5, "default": SEAT_OVER_ROAD,
					"description": "the cabin floor's height over the road, metres (a car 0.32, a coach's deck 1.2)"},
			"service": {"type": "enum", "values": ["all", "stopping", "fast"], "default": "all", "live": true,
					"description": "a railway: which stations the train calls at (all of them, or the route's own "
					+ "stopping or fast service: hillroad_profiles.gd \"services\")"},
			"pace": {"type": "enum", "values": ["line", "film"], "default": "line", "live": true,
					"description": "a railway: line, the train keeps the cruise speed; film, it cruises at the speed "
					+ "(0.4 to 1.5 times the cruise, 90 mph at most) that brings it into a terminus a minute before the "
					+ "film ends, by one run of the line or several"},
			"seat_left": {"type": "float", "min": -2.0, "max": 2.0, "default": 0.0,
					"description": "a railway: how far left of its track's middle the seat is, metres (a window seat on the left of a carriage 0.93)"},
			"lamps_ahead": {"type": "float", "min": 0.5, "max": 12.0, "default": 2.1,
					"description": "how far ahead of the seat the vehicle's headlamps are, metres"},
			"traffic": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.5, "live": true,
					"description": "how much comes the other way (0: an empty road)"},
			"season": {"type": "enum", "values": SEASONS, "default": "summer", "live": true,
					"description": "the time of year: the trees' leaves, a cast on the ground cover"},
		},
		"actions": {"jump_km": "goes to a place on the route (args: km)"},
		"cost": {"draws": 260, "triangles": 700000, "lights": 0, "particles": 0, "texture_mb": 4},
	}


## A windscreen on a moving road: it keeps none of the limits for scenery that goes by but the Motion setting.
static func comfort_for(_p: Dictionary) -> Array:
	return []


## Registers the 11 global hillroad shader uniforms when the project settings do not already declare them.
static func _ensure_hill_globals() -> void:
	if _hill_globals_made:
		return
	for gname: String in HILL_GLOBALS:
		if not ProjectSettings.has_setting("shader_globals/" + gname):
			RenderingServer.global_shader_parameter_add(gname, RenderingServer.GLOBAL_VAR_TYPE_VEC4, HILL_GLOBALS[gname])
	_hill_globals_made = true


## Whether the active GPU (or headless mode) supports native ASTC 4x4 sampling (queried once on main thread).
static func _has_astc4() -> bool:
	if _astc4 == -1:
		var rd := RenderingServer.get_rendering_device()
		var usage := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
		if rd == null:
			_astc4 = 1
		else:
			_astc4 = 1 if (rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK, usage)
					and rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_SRGB_BLOCK, usage)) else 0
	return _astc4 == 1


static func _astc_size(w: int, h: int, block: int) -> int:
	var total := 0
	while true:
		total += ceili(float(w) / block) * ceili(float(h) / block) * 16
		if w == 1 and h == 1:
			break
		w = maxi(1, w >> 1)
		h = maxi(1, h >> 1)
	return total


## Native square pixel width of a card (.mtex or .png header only, cached across rooms).
static func _card_pixels(key: String) -> int:
	_card_cache_mutex.lock()
	var cached: Variant = _card_px_cache.get(key)
	_card_cache_mutex.unlock()
	if cached != null:
		return int(cached)
	var px := 1024
	var f := FileAccess.open(CARD_DIR + key + ".mtex", FileAccess.READ)
	if f != null:
		var head := f.get_buffer(20)
		f.close()
		if head.size() >= 20 and head.slice(0, 4).get_string_from_ascii() == "MTEX":
			px = head.decode_u32(12)
	else:
		var fp := FileAccess.open(CARD_DIR + key + ".png", FileAccess.READ)
		if fp != null:
			var head := fp.get_buffer(24)
			fp.close()
			if head.size() >= 24 and head[0] == 0x89 and head[1] == 0x50:
				px = (head[16] << 24) | (head[17] << 16) | (head[18] << 8) | head[19]
	_card_cache_mutex.lock()
	_card_px_cache[key] = px
	_card_cache_mutex.unlock()
	return px


## Groups the current route's tree cards and ground-cover cards into native-resolution Texture2DArray buckets (1024 / 1536).
func _init_card_buckets() -> void:
	_tree_layer = {}
	_tree_buckets = {}
	_tree_slot = {}
	_card_buckets = {}
	_card_slot = {}
	for table: Array in [_trees_low, _trees_high, _trees_roadside, _specimens]:
		for e: Array in table:
			var k := str(e[0])
			if TREE_CARDS.has(k) and not _tree_slot.has(k):
				var px := _card_pixels(k)
				var bkey := "trees_%d" % px
				if not _tree_buckets.has(bkey):
					_tree_buckets[bkey] = []
				var list: Array = _tree_buckets[bkey]
				var layer_idx := list.size()
				list.append(k)
				_tree_slot[k] = [bkey, layer_idx]
				_tree_layer[k] = layer_idx
	var sight_cards: Array = []
	for sg: Dictionary in profile().get("sightings", []):
		sight_cards.append([str(sg.get("card", ""))])
	for table: Array in [_verge, _bank, _fell, _pasture, _wood_floor, _specimens, _marsh, sight_cards]:
		for e: Array in table:
			var k := str(e[0])
			if CARDS.has(k) and not _card_slot.has(k):
				var px := _card_pixels(k)
				var base := "cards_%d" % px
				var bkey := base
				var part := 0
				while _card_buckets.has(bkey) and (_card_buckets[bkey] as Array).size() >= 64:
					part += 1
					bkey = "%s_%d" % [base, part]
				if not _card_buckets.has(bkey):
					_card_buckets[bkey] = []
				var list: Array = _card_buckets[bkey]
				var layer_idx := list.size()
				list.append(k)
				_card_slot[k] = [bkey, layer_idx]


func setup() -> void:
	_ensure_hill_globals()
	_has_astc4()
	_root = Node3D.new()
	_root.name = "HillRoad"
	own(_root)
	_world = Node3D.new()
	_world.name = "HillWorld"
	_root.add_child(_world)
	var route := str(params.get("route", "kirkstone"))
	if not ROUTES.has(route):
		route = "kirkstone"
	var path := ROUTE_DIR + route + ".hill"
	var prof := profile()
	_looks = prof.get("looks", {})
	_wall_below = float(prof.get("wall_below", WALL_BELOW))
	_fell = prof.get("fell", FELL)
	_pasture = prof.get("pasture", PASTURE)
	_verge = prof.get("verge", VERGE)
	_trees_low = prof.get("trees_low", TREES_LOW)
	_trees_high = prof.get("trees_high", TREES_HIGH)
	_trees_roadside = prof.get("trees_roadside", TREES_ROADSIDE)
	_fell_above = float(prof.get("fell_above", 250.0))
	_bank = prof.get("bank", [])
	_wood_floor = prof.get("wood_floor", [])
	_field_share = prof.get("field_share", [0.6, 0.3, 0.3])
	_tree_high_above = float(prof.get("tree_high_above", 220.0))
	_roadside_trees = float(prof.get("roadside_trees", 0.035))
	_spacing = float(prof.get("spacing", 0.0))
	_snow = float(prof.get("snow", 0.0))
	_marsh_below = float(prof.get("marsh_below", -1000.0))
	_marsh = prof.get("marsh", [])
	var fill: Array = prof.get("fill", [])
	_fill = Vector3(float(fill[0]), float(fill[1]), float(fill[2])) if fill.size() >= 3 else Vector3.ZERO
	_twilight = prof.get("twilight", [])
	_specimens = prof.get("specimens", [])
	_ruins = float(prof.get("ruins", 0.0))
	_land_mix = prof.get("land_mix", [])
	_init_card_buckets()
	_from = float(prof.get("from", END_MARGIN))
	_road_half = float(prof.get("road_half", ROAD_HALF))
	_widen = _road_half - ROAD_HALF
	_sea = float(prof.get("sea", -1000.0))
	_house_walls = prof.get("house_walls", HOUSE_WALLS)
	_house_roofs = prof.get("house_roofs", HOUSE_ROOFS)
	if not _load(path):
		push_warning("hillroad: %s did not load" % path)
		return
	_dir = -1.0 if str(params.get("direction", "north")) == "south" else 1.0
	_to = _length - END_MARGIN
	_s = _from if _dir > 0.0 else _to
	_rng.seed = 19590101
	if _rail != null:
		# A train: it begins standing at the line's first station (its last, going south), and has no traffic.
		var ends: Vector2 = _rail.ends()
		_s = ends.x if _dir > 0.0 else ends.y
		_from = maxf(ends.x - 150.0, END_MARGIN)
		_to = minf(ends.y + 150.0, _length - END_MARGIN)
		_accel = Rail.ACCEL
		_brake = Rail.BRAKE * 1.3
		_rail.stand_at(_s, 8.0)
	else:
		_traffic = HillTraffic.new()
		_traffic.name = "HillTraffic"
		_world.add_child(_traffic)
		_traffic.call("setup", self)
	_fx = Fantasy.new()
	_fx.setup(self)
	_build_ambient(route)
	_step_weather(0.0)
	_update_car(0.0)
	_place()
	_want_strips()
	_reset_traffic()


## What is drawn on the route's land: the profile asked for, or the route's own.
func profile() -> Dictionary:
	var key := str(params.get("profile", ""))
	if key == "" or not PROFILES.has(key):
		key = str(params.get("route", "kirkstone"))
	return PROFILES.get(key, {})


## The profile's own account of a time of day (its "looks"): {} where it has none.
func _look_for(tm: String) -> Dictionary:
	var l: Variant = _looks.get(tm, {})
	var look: Dictionary = l if l is Dictionary else {}
	# The journey's stage (which side of a curtain tunnel it is on) has its own say over the look.
	var st: Dictionary = _fx.stage_now() if _fx != null else {}
	if st.has("look") or st.has("looks"):
		look = look.duplicate()
		look.merge(st.get("look", {}), true)
		look.merge((st.get("looks", {}) as Dictionary).get(tm, {}), true)
	return look


## The journey's place, legs, light and moments (tests, the cabin kit).
func fantasy() -> RefCounted:
	return _fx


func _reset_traffic() -> void:
	if _traffic == null:
		return
	_traffic_density = clampf(float(params.get("traffic", 0.5)), 0.0, 1.0)
	_traffic.call("reset", _s, _dir, _traffic_density)


## The cruise speed the film's length last gave a railway (pace "film"; tests and the dev link), mph.
var paced_mph := 0.0
## Pacing: the train is in at a terminus and stands there till the film ends.
var pace_hold := false
var _pace_cruise := 0.0
var _pace_wait := 0.0
var _running_base_db := NAN

## A railway's calling points from the route's profile and the service asked for.
func _set_service() -> void:
	if _rail == null:
		return
	var names: Array = (profile().get("services", {}) as Dictionary).get(str(params.get("service", "all")), [])
	_rail.calls = {}
	for nm: String in names:
		_rail.calls[nm] = true


func _param_changed(param: String, _value: Variant) -> void:
	if param == "service":
		_set_service()
	if param == "traffic" and _n > 0:
		_reset_traffic()
	if param == "seat_left" and _rail != null:
		_lane = float(params.get("seat_left", 0.0))
		_look_due = true
	if param in ["time_mode", "weather_mode", "season", "headlights"]:
		_look_due = true
	if param == "direction" and _n > 0:
		var d := -1.0 if str(params.get("direction", "north")) == "south" else 1.0
		if d != _dir:
			_dir = d
			_body_reset = true


signal map_selected(metres: float)
var timetable := {}


func act(action: String, args: Dictionary) -> void:
	if action == "jump_km" and _n > 0:
		if not timetable.is_empty():
			map_selected.emit(float(args.get("km", 0.0)) * 1000.0)
			return
		_s = clampf(float(args.get("km", 0.0)) * 1000.0, _from, _to)
		_body_reset = true
		if _rail != null:
			_rail.stand_at(_s, 0.0)
		_update_car(0.0)
		_place()
		_rail_here()
		# The stretches to plant, nearest the new place first; those left behind let go.
		_want_strips()
		_reset_traffic()
		if _fx != null:
			_fx.jumped()


# --- The file -----------------------------------------------------------------------------------------------------------

## The route's file as last read: its head and its bytes unpacked (tens of megabytes, and a twentieth of a second
## or more to unpack for a long line). One is kept: the room chosen again in a run, or built again for a setting.
static var _file_kept: Array = []


func _load(path: String) -> bool:
	if _file_kept.is_empty() or str(_file_kept[0]) != path 			or int(_file_kept[1]) != FileAccess.get_modified_time(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.size() < 16 or bytes.slice(0, 4).get_string_from_ascii() != "HILL":
			return false
		var json_len := bytes.decode_u32(8)
		var parsed: Variant = JSON.parse_string(bytes.slice(12, 12 + json_len).get_string_from_utf8())
		if not parsed is Dictionary:
			return false
		var raw_len := bytes.decode_u32(12 + json_len)
		var unpacked := bytes.slice(16 + json_len).decompress(raw_len, FileAccess.COMPRESSION_DEFLATE)
		if unpacked.size() != raw_len:
			return false
		_file_kept = [path, FileAccess.get_modified_time(path), parsed, unpacked]
	_head = (_file_kept[2] as Dictionary).duplicate(true)
	var raw: PackedByteArray = _file_kept[3]
	var off: Dictionary = _head["offsets"]
	_n = int(_head["points"])
	_step = float(_head["step"])
	_length = (_n - 1) * _step
	var line := raw.slice(int(off["line"]), int(off["line"]) + _n * 12).to_float32_array()
	_px.resize(_n)
	_pz.resize(_n)
	_py.resize(_n)
	for i in _n:
		_px[i] = line[i * 3]
		_pz[i] = line[i * 3 + 1]
		_py[i] = line[i * 3 + 2]
	_heading.resize(_n)
	_kappa.resize(_n)
	for i in _n:
		var a := maxi(i - 1, 0)
		var b := mini(i + 1, _n - 1)
		_heading[i] = atan2(_px[b] - _px[a], -(_pz[b] - _pz[a]))
	for i in _n:
		var a := maxi(i - 2, 0)
		var b := mini(i + 2, _n - 1)
		_kappa[i] = wrapf(_heading[b] - _heading[a], -PI, PI) / maxf((b - a) * _step, 1.0)
	var edge := raw.slice(int(off["edge"]), int(off["edge"]) + _n * 8).to_float32_array()
	_edge = edge
	var cw := int(_head["colour_w"])
	var ch := int(_head["colour_h"])
	_cover = raw.slice(int(off["cover"]), int(off["cover"]) + cw * ch) if off.has("cover") else PackedByteArray()
	for i in _n:
		var key := Vector2i(floori(_px[i] / 50.0), floori(_pz[i] / 50.0))
		# Taken out, added to and put back: a packed array in a dictionary is not changed in place.
		var cell: PackedInt32Array = _road_cells.get(key, PackedInt32Array())
		cell.append(i)
		_road_cells[key] = cell
	if _head.get("rail") is Dictionary and not (_head["rail"] as Dictionary).is_empty():
		_rail = Rail.new()
		_rail.setup(self)
		if off.has("sides"):
			_rail.read_sides(raw, int(off["sides"]))
		if off.has("beside") and off.has("wider"):
			_rail.read_beside(raw, int(off["beside"]), int(off["wider"]))
		_lane = float(params.get("seat_left", 0.0))
		_set_service()
	_make_materials(raw, off)
	_build_far(raw, off)
	_build_near(raw, off)
	_compute_mist_base_y()
	if _rail != null:
		_rail.build()
	else:
		_build_strip(edge)
	_build_lakes(raw, off)
	_build_sea()
	_build_deck()
	_read_houses(raw, off)
	_place_ruins()
	if _rail == null:
		_build_furniture()
	_build_plants()
	if _planter == null:
		_later_now()
	return true


## Minimum valley floor altitude near the road (for low-lying valley mist in hill_env.w).
func _compute_mist_base_y() -> void:
	if _sea > -500.0:
		_mist_base_y = _sea
		return
	var samples: Array[float] = []
	var stride := maxi(_n / 120, 1)
	for i in range(0, _n, stride):
		samples.append(_py[i])
		var hd := _heading[i]
		var rx := cos(hd)
		var rz := sin(hd)
		for off: float in [-180.0, 180.0]:
			samples.append(ground(_px[i] + rx * off, _pz[i] + rz * off))
	if samples.is_empty():
		_mist_base_y = 0.0
		return
	samples.sort()
	_mist_base_y = samples[mini(int(samples.size() * 0.05), samples.size() - 1)]


func _make_materials(raw: PackedByteArray, off: Dictionary) -> void:
	var route := str(params.get("route", "kirkstone"))
	var cw := int(_head["colour_w"])
	var ch := int(_head["colour_h"])
	# Drawn a texel at a time: kept between runs (the file's own length and the road's tell one route from another).
	# (And in memory for this run, _land_pictures: the disk is asked once a picture, as every generator does.)
	var key := "hillroad.gd:land:%s:%d:%d" % [route, raw.size(), _n]
	if not _land_pictures.has(key):
		_land_pictures[key] = ProcCache.image(key, func() -> Image:
				var im := Image.create_from_data(cw, ch, false, Image.FORMAT_RGB8,
						_deepen(raw.slice(int(off["colour"]), int(off["colour"]) + cw * ch * 3)))
				im.generate_mipmaps()
				return im)
	var img: Image = _land_pictures[key]
	var tex := ImageTexture.create_from_image(img)
	_mat_land = ShaderMaterial.new()
	_mat_land.shader = LAND_SHADER
	_mat_land.set_shader_parameter("land_tex", tex)
	_mat_road = ShaderMaterial.new()
	_mat_road.shader = ROAD_SHADER
	_mat_road.set_shader_parameter("width", _road_half * 2.0)
	_mat_house = ShaderMaterial.new()
	_mat_house.shader = HOUSE_SHADER
	_mat_ruin = ShaderMaterial.new()
	_mat_ruin.shader = RUIN_SHADER
	_mat_lake = ShaderMaterial.new()
	_mat_lake.shader = WATER_SHADER
	var magical := route in ["wye", "enchanted", "heartwales"]
	_mat_lake.set_shader_parameter("deep_colour", Vector3(0.025, 0.075, 0.105) if magical else Vector3(0.035, 0.065, 0.095))
	_mat_lake.set_shader_parameter("shallow_colour", Vector3(0.07, 0.175, 0.20) if magical else Vector3(0.09, 0.145, 0.165))
	_mat_lake.set_shader_parameter("ripple_scale", 0.65)
	_mat_lake.set_shader_parameter("is_sea", 0.0)
	_mat_water = _mat_lake
	_mat_sea = ShaderMaterial.new()
	_mat_sea.shader = WATER_SHADER
	_mat_sea.set_shader_parameter("deep_colour", Vector3(0.035, 0.09, 0.125) if route == "norfolk" else Vector3(0.025, 0.085, 0.145))
	_mat_sea.set_shader_parameter("shallow_colour", Vector3(0.09, 0.18, 0.195) if route == "norfolk" else Vector3(0.075, 0.195, 0.245))
	_mat_sea.set_shader_parameter("ripple_scale", 1.1)
	_mat_sea.set_shader_parameter("is_sea", 1.0)
	# A profile's own water ("water": {"deep": [r, g, b], "shallow": [r, g, b]}; "sea_water" the same for the sea).
	for wk: Array in [["water", _mat_lake], ["sea_water", _mat_sea]]:
		var wd: Dictionary = profile().get(str(wk[0]), {})
		for ck: String in ["deep", "shallow"]:
			if wd.has(ck):
				var c: Array = wd[ck]
				(wk[1] as ShaderMaterial).set_shader_parameter(ck + "_colour", Vector3(float(c[0]), float(c[1]), float(c[2])))
	_mat_wall = ShaderMaterial.new()
	_mat_wall.shader = WALL_SHADER
	_mat_wall.set_shader_parameter("height", WALL_HEIGHT)
	var prof := profile()
	if prof.has("wall_stone"):
		var ws: Array = prof["wall_stone"]
		_mat_wall.set_shader_parameter("stone_dark", Vector3(float(ws[0]), float(ws[1]), float(ws[2])))
		_mat_wall.set_shader_parameter("stone_light", Vector3(float(ws[3]), float(ws[4]), float(ws[5])))
	_mat_wall.set_shader_parameter("ivy", float(prof.get("wall_ivy", 0.0)))
	_mat_land.set_shader_parameter("snow_above", float(prof.get("snow_above", 100000.0)))
	for m: ShaderMaterial in [_mat_land, _mat_road, _mat_lake, _mat_sea, _mat_wall, _mat_house, _mat_ruin]:
		_light_material(m)


## The baked colour is a pale grey-green everywhere: more of its own colour, and the map's land cover over it.
func _deepen(rgb: PackedByteArray) -> PackedByteArray:
	var tints := {MEADOW: [Vector3(0.30, 0.42, 0.18), 0.45], HEATH: [Vector3(0.36, 0.33, 0.20), 0.5],
			ROCK: [Vector3(0.42, 0.42, 0.41), 0.6], SCRUB: [Vector3(0.24, 0.30, 0.15), 0.6],
			BUILT: [Vector3(0.40, 0.38, 0.35), 0.5], WOOD: [Vector3(0.13, 0.21, 0.10), 0.8]}
	var has_cover := _cover.size() * 3 == rgb.size()
	var mix_to := Vector3.ZERO
	var mix_amount := 0.0
	if _land_mix.size() == 4:
		mix_to = Vector3(float(_land_mix[0]), float(_land_mix[1]), float(_land_mix[2]))
		mix_amount = float(_land_mix[3])
	for i in rgb.size() / 3:
		var c := Vector3(rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]) / 255.0
		var luma := c.x * 0.3 + c.y * 0.59 + c.z * 0.11
		c = (Vector3(luma, luma, luma) + (c - Vector3(luma, luma, luma)) * 1.8) * 0.85
		if mix_amount > 0.0 and (not has_cover or _cover[i] != BUILT):
			c = c.lerp(mix_to * (0.75 + 0.5 * luma / 0.5), mix_amount)
		if has_cover and _cover[i] != 0:
			var t: Array = tints[int(_cover[i])]
			c = c.lerp(t[0], float(t[1]) * (1.0 - mix_amount * 0.5))
		rgb[i * 3] = int(clampf(c.x, 0.0, 1.0) * 255.0)
		rgb[i * 3 + 1] = int(clampf(c.y, 0.0, 1.0) * 255.0)
		rgb[i * 3 + 2] = int(clampf(c.z, 0.0, 1.0) * 255.0)
	return rgb


func _add(mesh: ArrayMesh, ox: float, oz: float, name_str: String, vis_end := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_str
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The land is no part of the cabin's lightmap bake (room_bake.gd takes every mesh that does not say so).
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	_world.add_child(mi)
	mi.position = Vector3(ox - _rebase_x, 0.0, oz - _rebase_z)
	_chunks.append([mi, ox, oz])
	return mi


func _uv(x: float, z: float) -> Vector2:
	if _uv_span == Vector2.ZERO:
		_uv_from = Vector2(float(_head["x0"]), float(_head["z0"]))
		_uv_span = Vector2(float(_head["far_w"]), float(_head["far_h"])) * float(_head["far_cell"])
	return Vector2((x - _uv_from.x) / _uv_span.x, (z - _uv_from.y) / _uv_span.y)


## A square grid of heights as a mesh: `h` holds (nx + 1) rows of (nz + 1)... row-major, `stride` values a row,
## from (i0, j0); cells for which skip[cell] is set are left out. Vertices are metres from (ox, oz).
func _grid(h: PackedFloat32Array, stride: int, rows: int, i0: int, j0: int, nx: int, nz: int, cell: float, ox: float,
		oz: float, skip: Dictionary, per_tile: int, holes := {}) -> ArrayMesh:
	var arrays := _grid_arrays(h, stride, rows, i0, j0, nx, nz, cell, ox, oz, skip, per_tile, holes)
	if arrays.is_empty():
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mat_land)
	triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return mesh


## _grid()'s arrays ([] when every cell is left out). Reads only its arguments and the land's corner, so it may run
## on a worker thread. `holes`: cells (Vector2i, from the grid's corner) left out one by one (a tunnel's mouth).
func _grid_arrays(h: PackedFloat32Array, stride: int, rows: int, i0: int, j0: int, nx: int, nz: int, cell: float,
		ox: float, oz: float, skip: Dictionary, per_tile: int, holes := {}) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var w := nx + 1
	var uv0 := _uv_from
	var uvk := Vector2(1.0 / _uv_span.x, 1.0 / _uv_span.y)
	verts.resize(w * (nz + 1))
	norms.resize(w * (nz + 1))
	uvs.resize(w * (nz + 1))
	for j in nz + 1:
		var gj := j0 + j
		for i in nx + 1:
			var gi := i0 + i
			var y := h[gj * stride + gi]
			var hl := h[gj * stride + maxi(gi - 1, 0)]
			var hr := h[gj * stride + mini(gi + 1, stride - 1)]
			var hu := h[maxi(gj - 1, 0) * stride + gi]
			var hd := h[mini(gj + 1, rows - 1) * stride + gi]
			var k := j * w + i
			verts[k] = Vector3(i * cell, y, j * cell)
			norms[k] = Vector3(hl - hr, 2.0 * cell, hu - hd).normalized()
			uvs[k] = Vector2((ox + i * cell - uv0.x) * uvk.x, (oz + j * cell - uv0.y) * uvk.y)
	for j in nz:
		for i in nx:
			if per_tile > 0 and skip.has(Vector2i((i0 + i) / per_tile, (j0 + j) / per_tile)):
				continue
			if not holes.is_empty() and holes.has(Vector2i(i0 + i, j0 + j)):
				continue
			var a := j * w + i
			idx.append_array(PackedInt32Array([a, a + 1, a + w, a + 1, a + w + 1, a + w]))
	if idx.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays


func _heights(raw: PackedByteArray, at: int, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var unit := float(_head.get("height_unit", 0.1))
	for i in count:
		out[i] = raw.decode_u16(at + i * 2) * unit
	return out


func _near_set(raw: PackedByteArray, off: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t in int(_head["tiles"]):
		out.append(Vector2i(raw.decode_u16(int(off["near_index"]) + t * 4), raw.decode_u16(int(off["near_index"]) + t * 4 + 2)))
	return out


func _build_far(raw: PackedByteArray, off: Dictionary) -> void:
	var fw := int(_head["far_w"])
	var fh := int(_head["far_h"])
	var cell := float(_head["far_cell"])
	var per_tile := int(roundf(float(_head["tile_cells"]) * float(_head["fine_cell"]) / cell))
	var h := _heights(raw, int(off["far"]), (fw + 1) * (fh + 1))
	_far_h = h
	var skip := {}
	for t: Vector2i in _near_set(raw, off):
		skip[t] = true
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	_uv(0.0, 0.0)
	var at := clampi(int((_from if str(params.get("direction", "north")) != "south" else _length - END_MARGIN) / _step),
			0, _n - 1)
	var start := Vector2(_px[at], _pz[at])
	for cj in range(0, fh, FAR_CHUNK):
		for ci in range(0, fw, FAR_CHUNK):
			var nx := mini(FAR_CHUNK, fw - ci)
			var nz := mini(FAR_CHUNK, fh - cj)
			var ox := x0 + ci * cell
			var oz := z0 + cj * cell
			# The land within FAR_NOW of where the drive begins is made now; the rest by the worker, at once after.
			var mid := Vector2(ox + nx * cell * 0.5, oz + nz * cell * 0.5)
			if mid.distance_to(start) > FAR_NOW:
				_far_later.append([ci, cj, nx, nz, ox, oz])
				continue
			var mesh := _grid(h, fw + 1, fh + 1, ci, cj, nx, nz, cell, ox, oz, skip, per_tile)
			if mesh != null:
				_add(mesh, ox, oz, "Far_%d_%d" % [ci, cj])
	_far_skip = skip
	_far_per_tile = per_tile


func _build_near(raw: PackedByteArray, off: Dictionary) -> void:
	var cells := int(_head["tile_cells"])
	var fine := float(_head["fine_cell"])
	var side := cells + 1
	var tile := cells * fine
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var tiles := _near_set(raw, off)
	# A railway's tunnels: the cells at their mouths are left out (hillroad_rail.gd holes), by tile.
	var holes := {}
	if _rail != null:
		for c: Vector2i in _rail.holes:
			var t := Vector2i(floori(float(c.x) / cells), floori(float(c.y) / cells))
			if not holes.has(t):
				holes[t] = {}
			holes[t][c - t * cells] = true
	_near_holes = holes
	# Group adjacent near tiles into super-tiles (2x2 on normal routes, 4x4 on >40 km lines) so long routes stay well
	# under the headset draw budget while keeping per-tile heights in _near_h unchanged.
	var grp := 4 if _length > 40000.0 else 2
	_near_grp = grp
	# Every tile's heights now (ground() reads them from the first frame); its mesh with its super-tile's.
	var groups := {}
	for t in tiles.size():
		var tc := tiles[t]
		_near_h[tc] = _heights(raw, int(off["near"]) + t * side * side * 2, side * side)
		var gk := Vector2i(floori(float(tc.x) / grp), floori(float(tc.y) / grp))
		if not groups.has(gk):
			groups[gk] = []
		(groups[gk] as Array).append(tc)
	# The super-tiles within NEAR_NOW of where the drive begins are made now; the rest by the worker, nearest the
	# car first, before anything else it does (_plan_near()). Until one is made its fill is not either, and the far
	# land has no cells there: a gap in the middle distance, for the worker's first moments at most.
	var at := clampi(int((_from if str(params.get("direction", "north")) != "south" else _length - END_MARGIN) / _step),
			0, _n - 1)
	if _rail != null:
		var ends: Vector2 = _rail.ends()
		at = clampi(int((ends.y if str(params.get("direction", "north")) == "south" else ends.x) / _step), 0, _n - 1)
	var start := Vector2(_px[at], _pz[at])
	var span := grp * tile
	for gk: Vector2i in groups:
		var lo := Vector2(x0 + gk.x * span, z0 + gk.y * span)
		if _rect_off(start, lo, span) <= NEAR_NOW:
			_keep_near(_near_group(gk, groups[gk]))
		else:
			_near_later.append([gk, groups[gk], lo])


## How far a point is from a square (its low corner, its side); 0 inside it.
static func _rect_off(p: Vector2, lo: Vector2, span: float) -> float:
	return Vector2(maxf(maxf(lo.x - p.x, p.x - lo.x - span), 0.0), maxf(maxf(lo.y - p.y, p.y - lo.y - span), 0.0)).length()


## One super-tile of the near land: [its key, its arrays, its fill's arrays] (the fill: those cells at the far land's
## coarseness, shown once the super-tile is past its reach; without it a hole opened in the hillside there). Reads
## only what setup made, so it may run on a worker thread.
func _near_group(gk: Vector2i, list: Array) -> Array:
	var cells := int(_head["tile_cells"])
	var fine := float(_head["fine_cell"])
	var side := cells + 1
	var tile := cells * fine
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var grp := _near_grp
	var fw := int(_head["far_w"])
	var fh := int(_head["far_h"])
	var far_cell := float(_head["far_cell"])
	var per_tile := int(roundf(cells * fine / far_cell))
	var b := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
	var fill := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
	for tc: Vector2i in list:
		var ox := x0 + tc.x * tile
		var oz := z0 + tc.y * tile
		var arr := _grid_arrays(_near_h[tc], side, side, 0, 0, cells, cells, fine, ox, oz, {}, 0, _near_holes.get(tc, {}))
		if arr.is_empty():
			continue
		var shift := Vector3((tc.x - gk.x * grp) * tile, 0.0, (tc.y - gk.y * grp) * tile)
		var fi := tc.x * per_tile
		var fj := tc.y * per_tile
		if per_tile > 0 and fi >= 0 and fj >= 0 and fi + per_tile <= fw and fj + per_tile <= fh:
			var farr := _grid_arrays(_far_h, fw + 1, fh + 1, fi, fj, per_tile, per_tile, far_cell, ox, oz, {}, 0)
			if not farr.is_empty():
				_append_shifted(fill, farr, shift)
		_append_shifted(b, arr, shift)
	return [gk, b, fill]


func _keep_near(r: Array) -> void:
	var gk: Vector2i = r[0]
	var b: Array = r[1]
	var bi: PackedInt32Array = b[3]
	if bi.is_empty():
		return
	var grp := _near_grp
	var tile := int(_head["tile_cells"]) * float(_head["fine_cell"])
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var vis := 3600.0 if grp >= 4 else 3200.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b[0]
	arrays[Mesh.ARRAY_NORMAL] = b[1]
	arrays[Mesh.ARRAY_TEX_UV] = b[2]
	arrays[Mesh.ARRAY_INDEX] = bi
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mat_land)
	triangles += bi.size() / 3
	_add(mesh, x0 + gk.x * grp * tile, z0 + gk.y * grp * tile, "Near_%d_%d" % [gk.x, gk.y], vis)
	var f: Array = r[2]
	if not (f[3] as PackedInt32Array).is_empty():
		var farrays := []
		farrays.resize(Mesh.ARRAY_MAX)
		farrays[Mesh.ARRAY_VERTEX] = f[0]
		farrays[Mesh.ARRAY_NORMAL] = f[1]
		farrays[Mesh.ARRAY_TEX_UV] = f[2]
		farrays[Mesh.ARRAY_INDEX] = f[3]
		var fmesh := ArrayMesh.new()
		fmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, farrays)
		fmesh.surface_set_material(0, _mat_land)
		# Not in `triangles`: drawn only where its near super-tile is not.
		var fmi := _add(fmesh, x0 + gk.x * grp * tile, z0 + gk.y * grp * tile, "NearFill_%d_%d" % [gk.x, gk.y])
		fmi.custom_aabb = mesh.get_aabb()
		fmi.visibility_range_begin = vis
		fmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## The worker's turn at the near land: the NEAR_BATCH super-tiles nearest the car. [NEAR, [_near_group()s]].
func _plan_near() -> Array:
	var at := clampi(int(_s / _step), 0, _n - 1)
	var car := Vector2(_px[at], _pz[at])
	var span := _near_grp * int(_head["tile_cells"]) * float(_head["fine_cell"])
	_near_later.sort_custom(func(x: Array, y: Array) -> bool:
		return _rect_off(car, x[2], span) < _rect_off(car, y[2], span))
	var out: Array = []
	for k in mini(NEAR_BATCH, _near_later.size()):
		var e: Array = _near_later.pop_front()
		out.append(_near_group(e[0], e[1]))
	return [NEAR, out]


## Appends a grid's arrays to a bucket [vertices, normals, uvs, indices], its vertices moved by `shift`.
static func _append_shifted(b: Array, arr: Array, shift: Vector3) -> void:
	var bv: PackedVector3Array = b[0]
	var base := bv.size()
	var av: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for k in av.size():
		bv.append(av[k] + shift)
	var bn: PackedVector3Array = b[1]
	bn.append_array(arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	var bu: PackedVector2Array = b[2]
	bu.append_array(arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
	var bi: PackedInt32Array = b[3]
	for i: int in arr[Mesh.ARRAY_INDEX] as PackedInt32Array:
		bi.append(i + base)
	b[0] = bv
	b[1] = bn
	b[2] = bu
	b[3] = bi


## The road's own strip: the paving, and a verge either side down (or up) to the land 16 m out. Inside a tight bend
## the verge is drawn in so its rows never cross.
func _build_strip(edge: PackedFloat32Array) -> void:
	var offs := [-16.0, -9.0, -_road_half, _road_half, 9.0, 16.0]
	for c0 in range(0, _n - 1, STRIP_CHUNK):
		var c1 := mini(c0 + STRIP_CHUNK, _n - 1)
		var ox := float(_px[c0])
		var oz := float(_pz[c0])
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		for i in range(c0, c1 + 1):
			var hd := _heading[i]
			var right := Vector3(cos(hd), 0.0, sin(hd))
			var road_y := float(_py[i])
			var radius := 0.7 / maxf(absf(_kappa[i]), 0.0001)
			for r in 6:
				var o: float = offs[r]
				# The inside of the bend is the side the heading turns towards.
				if signf(o) == signf(_kappa[i]):
					o = signf(o) * minf(absf(o), maxf(radius, _road_half))
				var y := road_y
				if r == 0 or r == 1 or r == 4 or r == 5:
					var land := edge[i * 2] if r < 2 else edge[i * 2 + 1]
					# The land's own bench at 16 m (tools/hill_route Height()), a little under it.
					var outer := land + (road_y - 1.2 - land) * 0.552 - 0.4
					y = outer if (r == 0 or r == 5) else lerpf(road_y, outer, 0.5)
				var p := Vector3(_px[i] - ox, 0.0, _pz[i] - oz) + right * o
				verts.append(Vector3(p.x, y, p.z))
				norms.append(Vector3.UP)
				uvs.append(_uv(_px[i] + right.x * o, _pz[i] + right.z * o) if (r < 2 or r > 3)
						else Vector2(0.0 if r == 2 else 1.0, i * _step))
		var mesh := ArrayMesh.new()
		# Verges (rows 0-1-2 and 3-4-5), then the paving (rows 2-3) with its own UVs: the paving's rows are
		# written again so their UVs can differ from the verge's.
		var v_idx := PackedInt32Array()
		var count := c1 - c0
		for k in count:
			var a := k * 6
			for r: int in [0, 1, 3, 4]:
				# Front faces are clockwise from above: along the road first, then across it.
				v_idx.append_array(PackedInt32Array([a + r, a + 6 + r, a + r + 1, a + r + 1, a + 6 + r, a + 6 + r + 1]))
		var v_uvs := uvs.duplicate()
		for k in count + 1:
			for r: int in [2, 3]:
				var i := c0 + k
				var hd := _heading[i]
				v_uvs[k * 6 + r] = _uv(_px[i] + cos(hd) * offs[r], _pz[i] + sin(hd) * offs[r])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = v_uvs
		arrays[Mesh.ARRAY_INDEX] = v_idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _mat_land)
		var r_idx := PackedInt32Array()
		for k in count:
			var a := k * 6 + 2
			r_idx.append_array(PackedInt32Array([a, a + 6, a + 1, a + 1, a + 6, a + 7]))
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = r_idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(1, _mat_road)
		triangles += (v_idx.size() + r_idx.size()) / 3
		_add(mesh, ox, oz, "Road_%d" % c0, 3000.0)
		var wall_mesh := ArrayMesh.new()
		var w_tris := _add_walls(wall_mesh, c0, c1, ox, oz, edge)
		if w_tris > 0:
			triangles += w_tris
			_add(wall_mesh, ox, oz, "Wall_%d" % c0, 2200.0)


## Dry-stone walls on both verges for the points c0..c1 (none where the road is on the open fell). Returns triangles added.
func _add_walls(mesh: ArrayMesh, c0: int, c1: int, ox: float, oz: float, edge: PackedFloat32Array) -> int:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in range(c0, c1 + 1):
		var hd := _heading[i]
		var right := Vector3(cos(hd), 0.0, sin(hd))
		var road_y := float(_py[i])
		for sd: float in [-1.0, 1.0]:
			var land := edge[i * 2] if sd < 0.0 else edge[i * 2 + 1]
			var outer := land + (road_y - 1.2 - land) * 0.552 - 0.4
			var y9 := lerpf(road_y, outer, 0.5)
			var foot_in := lerpf(road_y, y9, (WALL_IN - ROAD_HALF) / (9.0 - _road_half)) - 0.3
			var foot_out := lerpf(road_y, y9, (WALL_OUT - ROAD_HALF) / (9.0 - _road_half)) - 0.3
			var top := maxf(foot_in, foot_out) + 0.3 + WALL_HEIGHT
			var p_in := Vector3(_px[i] - ox, 0.0, _pz[i] - oz) + right * (sd * (WALL_IN + _widen))
			var p_out := Vector3(_px[i] - ox, 0.0, _pz[i] - oz) + right * (sd * (WALL_OUT + _widen))
			var along := i * _step
			# The face to the road, the cap, the face to the land: two points each.
			verts.append_array(PackedVector3Array([Vector3(p_in.x, foot_in, p_in.z), Vector3(p_in.x, top, p_in.z),
					Vector3(p_in.x, top, p_in.z), Vector3(p_out.x, top, p_out.z),
					Vector3(p_out.x, top, p_out.z), Vector3(p_out.x, foot_out, p_out.z)]))
			norms.append_array(PackedVector3Array([right * -sd, right * -sd, Vector3.UP, Vector3.UP, right * sd, right * sd]))
			uvs.append_array(PackedVector2Array([Vector2(along, 0.0), Vector2(along, 1.0), Vector2(along, 1.0),
					Vector2(along, 1.0), Vector2(along, 1.0), Vector2(along, 0.0)]))
	for k in c1 - c0:
		if _py[c0 + k] > _wall_below or _py[c0 + k + 1] > _wall_below:
			continue
		for sd in 2:
			for f in 3:
				var a := k * 12 + sd * 6 + f * 2
				idx.append_array(PackedInt32Array([a, a + 1, a + 12, a + 1, a + 13, a + 12]))
	if idx.is_empty():
		return 0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _mat_wall)
	return idx.size() / 3


func _build_lakes(raw: PackedByteArray, off: Dictionary) -> void:
	var at := int(off["lakes"])
	for l in int(_head["lakes"]):
		var level := raw.decode_float(at)
		var count := raw.decode_u32(at + 4)
		var pts := raw.slice(at + 8, at + 8 + count * 8).to_float32_array()
		at += 8 + count * 8
		if count < 3:
			continue
		# Kept for in_water(): the ring where it lies, its box, its level. (As before, a ring that will not
		# triangulate is no water; that is found out with the mesh, _plan_lakes(), and such rings are rare.)
		var whole := PackedVector2Array()
		var box := Rect2(pts[0], pts[1], 0.0, 0.0)
		for i in count:
			var q := Vector2(pts[i * 2], pts[i * 2 + 1])
			whole.append(q)
			box = box.expand(q)
		_waters.append([box.grow(WATER_SHORE), whole, level + 0.5])
	# The sheets themselves (each ring cut into triangles) are the worker's first work.
	_lakes_later = not _waters.is_empty()


## The lakes' sheets, in 4 km squares: [LAKES, [[ox, oz, arrays, name], ...]]. Reads only what setup made, so it may
## run on a worker thread.
func _plan_lakes() -> Array:
	var buckets := {}
	for w: Array in _waters:
		var whole: PackedVector2Array = w[1]
		# (The sea's own entry has no ring: _build_sea().)
		if whole.size() < 3:
			continue
		var level := float(w[2])
		var ox := whole[0].x
		var oz := whole[0].y
		var ring := PackedVector2Array()
		for q: Vector2 in whole:
			ring.append(q - Vector2(ox, oz))
		var tri := Geometry2D.triangulate_polygon(ring)
		if tri.is_empty():
			continue
		var bk := Vector2i(floori(ox / 4000.0), floori(oz / 4000.0))
		if not buckets.has(bk):
			buckets[bk] = [ox, oz, PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
		var b: Array = buckets[bk]
		var box_x := float(b[0])
		var box_z := float(b[1])
		var verts: PackedVector3Array = b[2]
		var norms: PackedVector3Array = b[3]
		var uvs: PackedVector2Array = b[4]
		var idxs: PackedInt32Array = b[5]
		var base := verts.size()
		for p: Vector2 in ring:
			verts.append(Vector3(p.x + ox - box_x, level, p.y + oz - box_z))
			norms.append(Vector3.UP)
			uvs.append(Vector2(p.x + ox, p.y + oz))
		for ti: int in tri:
			idxs.append(ti + base)
		b[2] = verts
		b[3] = norms
		b[4] = uvs
		b[5] = idxs
	var out: Array = []
	for bk: Vector2i in buckets:
		var b: Array = buckets[bk]
		if (b[5] as PackedInt32Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b[2]
		arrays[Mesh.ARRAY_NORMAL] = b[3]
		arrays[Mesh.ARRAY_TEX_UV] = b[4]
		arrays[Mesh.ARRAY_INDEX] = b[5]
		out.append([float(b[0]), float(b[1]), arrays, "Water_%d_%d" % [bk.x, bk.y]])
	return [LAKES, out]


func _keep_lakes(r: Array) -> void:
	_lakes_later = false
	for e: Array in r[1]:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e[2])
		mesh.surface_set_material(0, _mat_lake)
		triangles += ((e[2] as Array)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_add(mesh, float(e[0]), float(e[1]), str(e[3]))


## Everything left for the worker made now, on this thread: a route with no planting has no worker (_build_plants()).
func _later_now() -> void:
	if _lakes_later:
		_keep_lakes(_plan_lakes())
	while not _near_later.is_empty():
		for e: Array in _plan_near()[1]:
			_keep_near(e)
	if _rail != null:
		_rail.build_near(0.0, INF)


## A coast's sea: one sheet over the whole of the land at the sea's level (the land stands through it).
func _build_sea() -> void:
	if _sea < -500.0:
		return
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var w := float(_head["far_w"]) * float(_head["far_cell"])
	var h := float(_head["far_h"]) * float(_head["far_cell"])
	# Well past the land's edge: the sea goes to the horizon.
	var out := 14000.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-out, _sea, -out), Vector3(w + out, _sea, -out),
			Vector3(w + out, _sea, h + out), Vector3(-out, _sea, h + out)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(-out, -out), Vector2(w + out, -out),
			Vector2(w + out, h + out), Vector2(-out, h + out)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mat_sea)
	triangles += 2
	_add(mesh, x0, z0, "Sea")
	# Nothing grows at or under the sea's level anywhere.
	_waters.append([Rect2(-1.0e7, -1.0e7, 2.0e7, 2.0e7), PackedVector2Array(), _sea])


## A sea of cloud (the profile's `cloud_sea`): one plane over the whole land and far past it, its height the
## journey's (hillroad_fantasy.gd: under the line where the journey is above the cloud, a lid over it where below).
func _build_deck() -> void:
	var cs: Dictionary = profile().get("cloud_sea", {})
	if cs.is_empty():
		return
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var w := float(_head["far_w"]) * float(_head["far_cell"])
	var d := float(_head["far_h"]) * float(_head["far_cell"])
	var out := 14000.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-out, 0.0, -out), Vector3(w + out, 0.0, -out),
			Vector3(w + out, 0.0, d + out), Vector3(-out, 0.0, d + out)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = DECK_SHADER
	for k: String in ["top_colour", "shade_colour", "under_colour"]:
		if cs.has(k.trim_suffix("_colour")):
			var c: Array = cs[k.trim_suffix("_colour")]
			mat.set_shader_parameter(k, Vector3(float(c[0]), float(c[1]), float(c[2])))
	mesh.surface_set_material(0, mat)
	triangles += 2
	_deck = _add(mesh, x0, z0, "CloudSea")
	_deck.visible = false


## Helper: appends one front-facing CW quad (bl, br, tr, tl viewed from outside) into road-furniture arrays.
static func _furn_quad(bl: Vector3, br: Vector3, tr: Vector3, tl: Vector3, n: Vector3,
		u0: float, u1: float, v0: float, v1: float, uv2: Vector2, col: Color,
		verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array,
		uv2s: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> void:
	var k := verts.size()
	verts.append_array(PackedVector3Array([bl, br, tr, tl]))
	norms.append_array(PackedVector3Array([n, n, n, n]))
	uvs.append_array(PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]))
	uv2s.append_array(PackedVector2Array([uv2, uv2, uv2, uv2]))
	cols.append_array(PackedColorArray([col, col, col, col]))
	idx.append_array(PackedInt32Array([k, k + 3, k + 2, k, k + 2, k + 1]))


static func _furn_box(c: Vector3, half: Vector3, uv2: Vector2, col: Color,
		verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array,
		uv2s: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> void:
	var x0 := c.x - half.x
	var x1 := c.x + half.x
	var y0 := c.y - half.y
	var y1 := c.y + half.y
	var z0 := c.z - half.z
	var z1 := c.z + half.z
	_furn_quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3(0, 0, 1), 0, 1, 0, 1, uv2, col, verts, norms, uvs, uv2s, cols, idx)
	_furn_quad(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(0, 0, -1), 0, 1, 0, 1, uv2, col, verts, norms, uvs, uv2s, cols, idx)
	_furn_quad(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(1, 0, 0), 0, 1, 0, 1, uv2, col, verts, norms, uvs, uv2s, cols, idx)
	_furn_quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(-1, 0, 0), 0, 1, 0, 1, uv2, col, verts, norms, uvs, uv2s, cols, idx)
	_furn_quad(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(0, 1, 0), 0, 1, 0, 1, uv2, col, verts, norms, uvs, uv2s, cols, idx)


func _make_chevron_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var post_col := Color(0.24, 0.25, 0.26, 1.0)
	var post_uv2 := Vector2(2.0, 0.0)
	# Two slim grey posts supporting the board.
	_furn_box(Vector3(-0.48, 0.45, 0.0), Vector3(0.032, 0.72, 0.032), post_uv2, post_col, verts, norms, uvs, uv2s, cols, idx)
	_furn_box(Vector3(0.48, 0.45, 0.0), Vector3(0.032, 0.72, 0.032), post_uv2, post_col, verts, norms, uvs, uv2s, cols, idx)
	# Double-sided UK black-and-white chevron board: +Z points right (>>>), -Z points left (<<<).
	var bx := 0.78
	var y0 := 0.72
	var y1 := 1.18
	var bz := 0.025
	_furn_quad(Vector3(-bx, y0, bz), Vector3(bx, y0, bz), Vector3(bx, y1, bz), Vector3(-bx, y1, bz),
			Vector3(0, 0, 1), 0.0, 2.0, 0.0, 1.0, Vector2(1.0, 1.0), Color.WHITE, verts, norms, uvs, uv2s, cols, idx)
	_furn_quad(Vector3(bx, y0, -bz), Vector3(-bx, y0, -bz), Vector3(-bx, y1, -bz), Vector3(bx, y1, -bz),
			Vector3(0, 0, -1), 0.0, 2.0, 0.0, 1.0, Vector2(1.0, -1.0), Color.WHITE, verts, norms, uvs, uv2s, cols, idx)
	# Top and side trims.
	_furn_quad(Vector3(-bx, y1, bz), Vector3(bx, y1, bz), Vector3(bx, y1, -bz), Vector3(-bx, y1, -bz),
			Vector3(0, 1, 0), 0, 1, 0, 1, post_uv2, post_col, verts, norms, uvs, uv2s, cols, idx)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, _mat_road)
	return m


func _make_verge_post_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	# White rural verge marker post with dark cap and red (+Z nearside) / white (-Z offside) retroreflectors.
	_furn_box(Vector3(0.0, 0.34, 0.0), Vector3(0.055, 0.48, 0.042), Vector2(2.0, 0.08), Color(0.86, 0.86, 0.83, 1.0),
			verts, norms, uvs, uv2s, cols, idx)
	_furn_box(Vector3(0.0, 0.84, 0.0), Vector3(0.058, 0.04, 0.045), Vector2(2.0, 0.0), Color(0.10, 0.11, 0.12, 1.0),
			verts, norms, uvs, uv2s, cols, idx)
	# Retroreflective strips just below the dark cap.
	var rx := 0.044
	var ry0 := 0.62
	var ry1 := 0.77
	var rz := 0.045
	_furn_quad(Vector3(-rx, ry0, rz), Vector3(rx, ry0, rz), Vector3(rx, ry1, rz), Vector3(-rx, ry1, rz),
			Vector3(0, 0, 1), 0, 1, 0, 1, Vector2(3.0, 0.0), Color(0.95, 0.14, 0.10, 1.0), verts, norms, uvs, uv2s, cols, idx)
	_furn_quad(Vector3(rx, ry0, -rz), Vector3(-rx, ry0, -rz), Vector3(-rx, ry1, -rz), Vector3(rx, ry1, -rz),
			Vector3(0, 0, -1), 0, 1, 0, 1, Vector2(3.0, 0.0), Color(0.95, 0.95, 0.92, 1.0), verts, norms, uvs, uv2s, cols, idx)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, _mat_road)
	return m


## UK bend chevron boards on the outer edge of sharp bends and red/white verge reflector posts along rural stretches
## (in "env_outside", retroreflective under dipped beams): a MultiMesh of each per FURNITURE_CHUNK points of road,
## anchored at its first point (float precision stays local) and hidden past FURNITURE_REACH, so a long route does not
## draw every post along it each frame.
func _build_furniture() -> void:
	if _n < 4:
		return
	# [point index, transform in the land's frame] each.
	var chev_xfs: Array = []
	var chev_at := {}
	var last_chev := -100
	for i in range(2, _n - 2):
		if absf(_kappa[i]) <= 0.0085 or i - last_chev < 3:
			continue
		# Outer edge of the bend: left (-1) on a right bend (+kappa), right (+1) on a left bend (-kappa).
		var sd := -1.0 if _kappa[i] > 0.0 else 1.0
		var hd := _heading[i]
		var right := Vector3(cos(hd), 0.0, sin(hd))
		var o := _road_half + 0.72
		var wx := _px[i] + right.x * sd * o
		var wz := _pz[i] + right.z * sd * o
		if in_water(wx, wz, 1.0e9) or in_house(wx, wz, 1.2) or road_distance(wx, wz, i, 12) < _road_half + 0.35:
			continue
		var wy := _verge_y(i, sd, o)
		var yaw := -hd if _kappa[i] > 0.0 else -hd + PI
		chev_xfs.append([i, Transform3D(Basis(Vector3.UP, yaw), Vector3(wx, wy, wz))])
		chev_at[Vector2i(i, int(sd))] = true
		last_chev = i
	var post_xfs: Array = []
	var post_step := maxi(int(roundf(45.0 / _step)), 1)
	for i in range(post_step, _n - 2, post_step):
		var hd := _heading[i]
		var right := Vector3(cos(hd), 0.0, sin(hd))
		var o := _road_half + 0.55
		for sd: float in [-1.0, 1.0]:
			if chev_at.has(Vector2i(i, int(sd))) or chev_at.has(Vector2i(i - 1, int(sd))) or chev_at.has(Vector2i(i + 1, int(sd))):
				continue
			var wx := _px[i] + right.x * sd * o
			var wz := _pz[i] + right.z * sd * o
			if cover_at(wx, wz) == BUILT or in_water(wx, wz, 1.0e9) or in_house(wx, wz, 1.0) \
					or road_distance(wx, wz, i, 12) < _road_half + 0.3:
				continue
			var wy := _verge_y(i, sd, o)
			var yaw := -hd if sd < 0.0 else -hd + PI
			post_xfs.append([i, Transform3D(Basis(Vector3.UP, yaw), Vector3(wx, wy, wz))])
	for spec_item: Array in [["RoadChevrons", _make_chevron_mesh(), chev_xfs], ["VergePosts", _make_verge_post_mesh(), post_xfs]]:
		var mesh: ArrayMesh = spec_item[1]
		var groups := {}
		for e: Array in spec_item[2]:
			var c0 := int(e[0]) / FURNITURE_CHUNK * FURNITURE_CHUNK
			if not groups.has(c0):
				groups[c0] = []
			(groups[c0] as Array).append(e[1])
		for c0: int in groups:
			_add_furniture("%s_%d" % [spec_item[0], c0], mesh, groups[c0], float(_px[c0]), float(_pz[c0]))


## One chunk of road furniture: a MultiMesh of `xfs` (the land's frame) anchored at (ox, oz).
func _add_furniture(node_name: String, mesh: ArrayMesh, xfs: Array, ox: float, oz: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var buf := PackedFloat32Array()
	buf.resize(xfs.size() * 12)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for k in xfs.size():
		var t: Transform3D = xfs[k]
		t.origin -= Vector3(ox, 0.0, oz)
		var b := k * 12
		buf[b] = t.basis.x.x; buf[b + 1] = t.basis.y.x; buf[b + 2] = t.basis.z.x; buf[b + 3] = t.origin.x
		buf[b + 4] = t.basis.x.y; buf[b + 5] = t.basis.y.y; buf[b + 6] = t.basis.z.y; buf[b + 7] = t.origin.y
		buf[b + 8] = t.basis.x.z; buf[b + 9] = t.basis.y.z; buf[b + 10] = t.basis.z.z; buf[b + 11] = t.origin.z
		lo = lo.min(t.origin)
		hi = hi.max(t.origin)
	mm.buffer = buf
	mm.custom_aabb = AABB(lo, hi - lo).grow(2.0)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.visibility_range_end = FURNITURE_REACH
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.add_to_group("env_outside")
	_world.add_child(mmi)
	mmi.position = Vector3(ox - _rebase_x, 0.0, oz - _rebase_z)
	_chunks.append([mmi, ox, oz])
	var tris_each := (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	triangles += tris_each * xfs.size()


## 1-draw ambient life: 18 distant circling gulls on coastal routes, 48 drifting twilight motes on magical routes.
func _build_ambient(route: String) -> void:
	if _sea > -500.0:
		# 4-triangle V-wing gull silhouette (72 tris total in 1 draw call).
		var mat := ShaderMaterial.new()
		mat.shader = TRACK_SHADER
		mat.set_shader_parameter("other_at", -3.4)
		var gcol := Color(0.7, 1.0, 0.5, 1.0)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
			Vector3(0.0, 0.0, -0.35), Vector3(0.0, 0.0, 0.25),
			Vector3(-0.55, 0.14, -0.05), Vector3(-1.10, 0.02, 0.16),
			Vector3(0.55, 0.14, -0.05), Vector3(1.10, 0.02, 0.16),
		])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
			Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
		])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO,
		])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([gcol, gcol, gcol, gcol, gcol, gcol])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 2, 3, 1, 0, 1, 4, 4, 1, 5])
		var gmesh := ArrayMesh.new()
		gmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		gmesh.surface_set_material(0, mat)
		var count := 18
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = gmesh
		mm.instance_count = count
		_birds_buf.resize(count * 12)
		_birds_data = []
		for i in count:
			_birds_data.append([
				(_rand(i, 1, 7400) - 0.5) * 420.0,
				(_rand(i, 2, 7400) - 0.5) * 420.0,
				lerpf(42.0, 120.0, _rand(i, 3, 7400)),
				lerpf(0.11, 0.21, _rand(i, 4, 7400)) * (-1.0 if (i % 2 == 0) else 1.0),
				_rand(i, 5, 7400) * TAU,
				lerpf(28.0, 72.0, _rand(i, 6, 7400)),
			])
		_birds_mmi = MultiMeshInstance3D.new()
		_birds_mmi.name = "AmbientBirds"
		_birds_mmi.multimesh = mm
		_birds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_birds_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_birds_mmi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 2000, 8000))
		_birds_mmi.add_to_group("env_outside")
		_world.add_child(_birds_mmi)
		triangles += count * 4
	var motes: Dictionary = profile().get("motes", {})
	if motes.is_empty() and route in ["wye", "enchanted", "heartwales"] and str(params.get("profile", "")) in ["", route]:
		motes = {"count": 48}
	_motes_when = str(motes.get("when", "dark"))
	_motes_span = float(motes.get("span", 90.0))
	_motes_rise = float(motes.get("rise", 0.0))
	if not motes.is_empty():
		# Drifting motes of light (2 triangles each, one draw): an enchanted forest's gold and blue after dark, or
		# what the profile asks ("motes": {count, colours [[r, g, b, a], ...], low, high, size, span, rise m/s,
		# when: dark, day or always, level}).
		_motes_mat = ShaderMaterial.new()
		_motes_mat.shader = GLOW_SHADER
		_motes_mat.set_shader_parameter("intensity", 0.0)
		_motes_mat.set_shader_parameter("fade_near", _motes_span * 0.39)
		_motes_mat.set_shader_parameter("fade_far", _motes_span * 1.05)
		_motes_level = float(motes.get("level", 1.35))
		var m_size := float(motes.get("size", 1.0))
		var m_low := float(motes.get("low", 1.0))
		var m_high := float(motes.get("high", 5.5))
		var m_cols: Array = motes.get("colours", [])
		var m_arr := []
		m_arr.resize(Mesh.ARRAY_MAX)
		m_arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([
			Vector3(-0.14, -0.14, 0.0) * m_size, Vector3(0.14, -0.14, 0.0) * m_size,
			Vector3(0.14, 0.14, 0.0) * m_size, Vector3(-0.14, 0.14, 0.0) * m_size,
		])
		m_arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		m_arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		m_arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 3, 2, 0, 2, 1])
		var mmesh := ArrayMesh.new()
		mmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m_arr)
		mmesh.surface_set_material(0, _motes_mat)
		var count := clampi(int(motes.get("count", 48)), 1, 400)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mmesh
		mm.instance_count = count
		_motes_buf.resize(count * 16)
		_motes_data = []
		for i in count:
			var warm := _rand(i, 7, 7500) < 0.62
			var col := Color(1.0, 0.84, 0.36, 0.92) if warm else Color(0.42, 0.86, 1.0, 0.90)
			if not m_cols.is_empty():
				var mc: Array = m_cols[int(_rand(i, 8, 7500) * m_cols.size()) % m_cols.size()]
				col = Color(float(mc[0]), float(mc[1]), float(mc[2]), float(mc[3]) if mc.size() > 3 else 0.9)
			_motes_data.append([
				(_rand(i, 1, 7500) - 0.5) * _motes_span,
				(_rand(i, 2, 7500) - 0.5) * _motes_span,
				lerpf(m_low, m_high, _rand(i, 3, 7500)),
				lerpf(0.28, 0.58, _rand(i, 4, 7500)),
				_rand(i, 5, 7500) * TAU,
				col,
			])
		_motes_mmi = MultiMeshInstance3D.new()
		_motes_mmi.name = "AmbientMotes"
		_motes_mmi.multimesh = mm
		_motes_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_motes_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_motes_mmi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 2000, 8000))
		_motes_mmi.visible = false
		_motes_mmi.add_to_group("env_outside")
		_world.add_child(_motes_mmi)
		triangles += count * 2


func _update_ambient() -> void:
	var open_sky: float = 1.0 - (float(_rail.tunnel_level()) if _rail != null else 0.0)
	var car_abs_x := _car_xf.origin.x + _rebase_x
	var car_abs_z := _car_xf.origin.z + _rebase_z
	if _birds_mmi != null:
		var show_birds := _day_level > 0.14 and open_sky > 0.5
		_birds_mmi.visible = show_birds
		if show_birds:
			var base_y := maxf(_car_xf.origin.y, _sea)
			var span := 440.0
			for i in _birds_data.size():
				var d: Array = _birds_data[i]
				var cx := car_abs_x + fposmod(float(d[0]) - car_abs_x + span * 0.5, span) - span * 0.5
				var cz := car_abs_z + fposmod(float(d[1]) - car_abs_z + span * 0.5, span) - span * 0.5
				var rad := float(d[2])
				var spd := float(d[3])
				var ang := float(d[4]) + _drive_time * spd
				var wx := cx + cos(ang) * rad - _rebase_x
				var wz := cz + sin(ang) * rad - _rebase_z
				var wy := base_y + float(d[5]) + sin(ang * 2.0 + float(i)) * 3.0
				var yaw := -(ang + (PI * 0.5 if spd > 0.0 else -PI * 0.5))
				var sc := lerpf(0.85, 1.35, fposmod(float(i) * 0.37, 1.0))
				var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, 0.18 * signf(spd)) * Basis.from_scale(Vector3(sc, sc, sc))
				var k := i * 12
				_birds_buf[k] = b.x.x; _birds_buf[k + 1] = b.y.x; _birds_buf[k + 2] = b.z.x; _birds_buf[k + 3] = wx
				_birds_buf[k + 4] = b.x.y; _birds_buf[k + 5] = b.y.y; _birds_buf[k + 6] = b.z.y; _birds_buf[k + 7] = wy
				_birds_buf[k + 8] = b.x.z; _birds_buf[k + 9] = b.y.z; _birds_buf[k + 10] = b.z.z; _birds_buf[k + 11] = wz
			_birds_mmi.multimesh.buffer = _birds_buf
	if _motes_mmi != null:
		var shine_now := (1.0 - smoothstep(0.25, 0.8, _day_level)) * open_sky
		if _motes_when == "always":
			shine_now = open_sky
		elif _motes_when == "day":
			shine_now = smoothstep(0.2, 0.6, _day_level) * open_sky
		elif _motes_when == "show":
			shine_now = open_sky * (float(_fx.show) if _fx != null else 0.0)
		var show_motes := shine_now > 0.04
		_motes_mmi.visible = show_motes
		if show_motes:
			_motes_mat.set_shader_parameter("intensity", shine_now * _motes_level)
			var span := _motes_span
			var bb := _car_xf.basis
			for i in _motes_data.size():
				var d: Array = _motes_data[i]
				var ph := float(d[4]) + _drive_time * float(d[3])
				var ax := car_abs_x + fposmod(float(d[0]) - car_abs_x + span * 0.5, span) - span * 0.5 + sin(ph * 0.7) * 1.4
				var az := car_abs_z + fposmod(float(d[1]) - car_abs_z + span * 0.5, span) - span * 0.5 + cos(ph * 0.6) * 1.4
				var gy := ground(ax, az)
				var wy := gy + float(d[2]) + sin(ph * 1.3) * 0.65
				if _motes_rise != 0.0:
					# Rising (a lantern let go, a spark): up through its own height's span, and round again.
					wy = gy + fposmod(float(d[2]) + _drive_time * _motes_rise * (0.6 + 0.8 * float(d[3])), 26.0)
				# Keep motes outside the vehicle cabin envelope.
				var dx := ax - car_abs_x
				var dz := az - car_abs_z
				if dx * dx + dz * dz < 16.0:
					wy += 3.5
				var pulse := 0.55 + 0.45 * sin(ph * 1.9)
				var sc := 0.75 + 0.55 * pulse
				var b := bb * Basis.from_scale(Vector3(sc, sc, sc))
				var col: Color = d[5]
				var k := i * 16
				_motes_buf[k] = b.x.x; _motes_buf[k + 1] = b.y.x; _motes_buf[k + 2] = b.z.x; _motes_buf[k + 3] = ax - _rebase_x
				_motes_buf[k + 4] = b.x.y; _motes_buf[k + 5] = b.y.y; _motes_buf[k + 6] = b.z.y; _motes_buf[k + 7] = wy
				_motes_buf[k + 8] = b.x.z; _motes_buf[k + 9] = b.y.z; _motes_buf[k + 10] = b.z.z; _motes_buf[k + 11] = az - _rebase_z
				_motes_buf[k + 12] = col.r; _motes_buf[k + 13] = col.g; _motes_buf[k + 14] = col.b; _motes_buf[k + 15] = col.a * pulse
			_motes_mmi.multimesh.buffer = _motes_buf


## The houses' places from the file (their meshes are made by the worker, _plan_houses()).
func _read_houses(raw: PackedByteArray, off: Dictionary) -> void:
	var count := int(_head.get("buildings", 0))
	if count == 0 or not off.has("buildings"):
		return
	# Six numbers a building, or eight: its height (0: not known) and its kind too (tools/hill_route).
	var per := int(_head.get("building_floats", 6))
	var f := raw.slice(int(off["buildings"]), int(off["buildings"]) + count * per * 4).to_float32_array()
	for b in count:
		var at := b * per
		# By a railway: none on the formation, the platforms or the cutting's sides (a station's own buildings are
		# the railway's, hillroad_rail.gd).
		if _rail != null:
			# One search for the nearest point and how far it is (as _near_point() and road_distance() give).
			var cx := floori(f[at] / 50.0)
			var cz := floori(f[at + 1] / 50.0)
			var best := 1e18
			var near := 0
			for ca in range(cx - 1, cx + 2):
				for cb in range(cz - 1, cz + 2):
					var cell: Variant = _road_cells.get(Vector2i(ca, cb))
					if cell == null:
						continue
					for i: int in cell:
						var d := (_px[i] - f[at]) * (_px[i] - f[at]) + (_pz[i] - f[at + 1]) * (_pz[i] - f[at + 1])
						if d < best:
							best = d
							near = i
			var wide: float = maxf(_rail.wide(near, -1.0), _rail.wide(near, 1.0))
			if (sqrt(best) if best < 1e17 else 1e9) < minf(f[at + 2], f[at + 3]) + 14.0 + wide:
				continue
		var h := [f[at], f[at + 1], f[at + 2], f[at + 3], f[at + 4], f[at + 5]]
		if per >= 8 and (f[at + 6] > 0.0 or f[at + 7] > 0.0):
			# [.., not a ruin, no ruin's height, the map's height, the map's kind]
			h.append_array([0.0, 0.0, f[at + 6], f[at + 7]])
		_add_house(h)


## A garden's ruins (the profile's "ruins" a kilometre): roofless shells set back from the road, a long nave and a
## tower by it, or a cottage's four walls; into the houses' list as kind 1, with their walls' height.
func _place_ruins() -> void:
	if _ruins <= 0.0:
		return
	var every := maxi(int(1000.0 / _ruins / _step), 20)
	for i in range(every, _n - every, every):
		var k := i + int((_rand(i, 1, 9100) - 0.5) * every * 0.6)
		var sd := -1.0 if _rand(i, 2, 9100) < 0.5 else 1.0
		var hd := _heading[k]
		var right := Vector3(cos(hd), 0.0, sin(hd))
		var o := lerpf(34.0, 130.0, _rand(i, 3, 9100))
		var x := _px[k] + right.x * sd * o
		var z := _pz[k] + right.z * sd * o
		if road_distance(x, z) < 26.0 or in_house(x, z, 30.0) or in_water(x, z, ground(x, z)):
			continue
		var ang := hd + (_rand(i, 4, 9100) - 0.5) * 1.2
		var big := _rand(i, 5, 9100) < 0.6
		var hu := lerpf(11.0, 17.0, _rand(i, 6, 9100)) if big else lerpf(4.0, 6.5, _rand(i, 6, 9100))
		var hv := lerpf(4.2, 5.6, _rand(i, 7, 9100)) if big else lerpf(2.8, 3.6, _rand(i, 7, 9100))
		var high := lerpf(8.5, 12.0, _rand(i, 8, 9100)) if big else lerpf(3.6, 5.2, _rand(i, 8, 9100))
		_add_house([x, z, hu, hv, ang, ground(x, z), 1.0, high])
		ruin_km.append(k * _step / 1000.0)
		if big:
			# A tower at one end, a little to the side.
			var u := Vector2(cos(ang), sin(ang))
			var tx := x + u.x * (hu + 3.2)
			var tz := z + u.y * (hu + 3.2)
			if road_distance(tx, tz) > 20.0:
				_add_house([tx, tz, 3.2, 3.2, ang, ground(tx, tz), 1.0, high * lerpf(1.3, 1.7, _rand(i, 9, 9100))])


func _add_house(h: Array) -> void:
	var b := _houses.size()
	_houses.append(h)
	var r := maxf(float(h[2]), float(h[3])) + 1.5
	for cx in range(floori((float(h[0]) - r) / 20.0), floori((float(h[0]) + r) / 20.0) + 1):
		for cz in range(floori((float(h[1]) - r) / 20.0), floori((float(h[1]) + r) / 20.0) + 1):
			var key := Vector2i(cx, cz)
			var cell: PackedInt32Array = _house_cells.get(key, PackedInt32Array())
			cell.append(b)
			_house_cells[key] = cell
	house_count = _houses.size()


## Whether a place is inside a house or within `margin` of its walls.
func in_house(x: float, z: float, margin := 1.5) -> bool:
	var cell: Variant = _house_cells.get(Vector2i(floori(x / 20.0), floori(z / 20.0)))
	if cell == null:
		return false
	for b: int in cell:
		var h: Array = _houses[b]
		var dx := x - float(h[0])
		var dz := z - float(h[1])
		var ca := cos(float(h[4]))
		var sa := sin(float(h[4]))
		if absf(dx * ca + dz * sa) < float(h[2]) + margin and absf(-dx * sa + dz * ca) < float(h[3]) + margin:
			return true
	return false


## The far land left for the worker (_build_far()): [FAR, [[arrays, ox, oz, name], ...]].
func _plan_far() -> Array:
	var fw := int(_head["far_w"])
	var fh := int(_head["far_h"])
	var cell := float(_head["far_cell"])
	var out: Array = []
	for e: Array in _far_later:
		var arrays := _grid_arrays(_far_h, fw + 1, fh + 1, int(e[0]), int(e[1]), int(e[2]), int(e[3]), cell, float(e[4]),
				float(e[5]), _far_skip, _far_per_tile)
		if not arrays.is_empty():
			out.append([arrays, float(e[4]), float(e[5]), "Far_%d_%d" % [int(e[0]), int(e[1])]])
	return [FAR, out]


## A town's buildings' colours: brick, a works' cladding, an office block's concrete.
const TOWN_BRICK := [[0.44, 0.21, 0.16], [0.37, 0.18, 0.14], [0.50, 0.29, 0.21], [0.47, 0.41, 0.33], [0.30, 0.17, 0.14]]
const TOWN_WORKS := [[0.50, 0.52, 0.53], [0.34, 0.40, 0.44], [0.42, 0.45, 0.38], [0.58, 0.56, 0.50], [0.40, 0.22, 0.17]]
const TOWN_OFFICE := [[0.60, 0.59, 0.56], [0.48, 0.50, 0.52], [0.66, 0.62, 0.55], [0.36, 0.38, 0.41]]

## The houses' meshes, a HOUSE_CELL square at a time: [HOUSES, [[house_arrays, ruin_arrays, ox, oz, triangles], ...]].
## Ordinary buildings and ruins are kept on separate surfaces so buildings stay opaque with back-face culling. Reads
## only what setup made, so it may run on a worker thread.
func _plan_houses() -> Array:
	var cells := {}
	for b in _houses.size():
		var h: Array = _houses[b]
		var key := Vector2i(floori(float(h[0]) / HOUSE_CELL), floori(float(h[1]) / HOUSE_CELL))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(b)
	var out: Array = []
	for key: Vector2i in cells:
		var ox := (key.x + 0.5) * HOUSE_CELL
		var oz := (key.y + 0.5) * HOUSE_CELL
		var h_verts := PackedVector3Array()
		var h_norms := PackedVector3Array()
		var h_uvs := PackedVector2Array()
		var h_uv2s := PackedVector2Array()
		var h_cols := PackedColorArray()
		var h_idx := PackedInt32Array()
		var r_verts := PackedVector3Array()
		var r_norms := PackedVector3Array()
		var r_uvs := PackedVector2Array()
		var r_uv2s := PackedVector2Array()
		var r_cols := PackedColorArray()
		var r_idx := PackedInt32Array()
		for b: int in cells[key]:
			var h: Array = _houses[b]
			var is_ruin := h.size() > 7 and float(h[6]) > 0.5
			if is_ruin:
				_house(b, ox, oz, r_verts, r_norms, r_uvs, r_uv2s, r_cols, r_idx)
			else:
				_house(b, ox, oz, h_verts, h_norms, h_uvs, h_uv2s, h_cols, h_idx)
		var h_arrays := []
		if not h_idx.is_empty():
			h_arrays.resize(Mesh.ARRAY_MAX)
			h_arrays[Mesh.ARRAY_VERTEX] = h_verts
			h_arrays[Mesh.ARRAY_NORMAL] = h_norms
			h_arrays[Mesh.ARRAY_TEX_UV] = h_uvs
			h_arrays[Mesh.ARRAY_TEX_UV2] = h_uv2s
			h_arrays[Mesh.ARRAY_COLOR] = h_cols
			h_arrays[Mesh.ARRAY_INDEX] = h_idx
		var r_arrays := []
		if not r_idx.is_empty():
			r_arrays.resize(Mesh.ARRAY_MAX)
			r_arrays[Mesh.ARRAY_VERTEX] = r_verts
			r_arrays[Mesh.ARRAY_NORMAL] = r_norms
			r_arrays[Mesh.ARRAY_TEX_UV] = r_uvs
			r_arrays[Mesh.ARRAY_TEX_UV2] = r_uv2s
			r_arrays[Mesh.ARRAY_COLOR] = r_cols
			r_arrays[Mesh.ARRAY_INDEX] = r_idx
		out.append([h_arrays, r_arrays, ox, oz, (h_idx.size() + r_idx.size()) / 3])
	return [HOUSES, out]


## One flat piece of a house, wound clockwise from outside (Godot front face): four corners (a, b along the foot;
## c above b, d above a), or three (d == c). For CW triangles in Godot, (c - a) x (b - a) is the outward normal.
## u0, u1: UV.x at a and b; v0, v1: metres over the floor at the foot and the top. part: 0 wall, 1 roof.
static func _house_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, u1: float, v0: float, v1: float,
		part: float, seed: float, col: Color, verts: PackedVector3Array, norms: PackedVector3Array,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> void:
	var n := (c - a).cross(b - a).normalized()
	var k := verts.size()
	verts.append_array(PackedVector3Array([a, b, c, d]))
	norms.append_array(PackedVector3Array([n, n, n, n]))
	uvs.append_array(PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]))
	uv2s.append_array(PackedVector2Array([Vector2(part, seed), Vector2(part, seed), Vector2(part, seed), Vector2(part, seed)]))
	cols.append_array(PackedColorArray([col, col, col, col]))
	idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))


## House b into a cell's arrays (places are metres from the cell's middle): four walls from under the lowest ground
## to the eaves, two gables, a roof of two slopes with a little overhang, a chimney on a dwelling.
func _house(b: int, ox: float, oz: float, verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array,
		uv2s: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> void:
	var h: Array = _houses[b]
	var hu := float(h[2])
	var hv := float(h[3])
	var ang := float(h[4])
	# The long side is u.
	if hv > hu:
		var t := hu
		hu = hv
		hv = t
		ang += PI * 0.5
	var u := Vector3(cos(ang), 0.0, sin(ang))
	var v := Vector3(-sin(ang), 0.0, cos(ang))
	var cx := float(h[0])
	var cz := float(h[1])
	var lo := INF
	var hi := -INF
	for su: float in [-1.0, 1.0]:
		for sv: float in [-1.0, 1.0]:
			var g := ground(cx + u.x * hu * su + v.x * hv * sv, cz + u.z * hu * su + v.z * hv * sv)
			lo = minf(lo, g)
			hi = maxf(hi, g)
	var seed := _rand(b, 11, 900)
	var bay_of := 2.7
	# The floor is at the higher ground (a house on a slope is cut into it a little).
	var floor_y := lerpf(lo, hi, 0.7)
	var ruin := h.size() > 7 and float(h[6]) > 0.5
	var shed := (hv < 2.4 or hu < 3.0) and not ruin
	var big := hu * hv > 130.0
	var eaves := 2.3 if shed else (lerpf(5.6, 7.4, seed) if big else (2.9 if _rand(b, 12, 900) < 0.22 else 5.3))
	var ridge := minf(hv * (0.32 if big else 0.72), 4.6)
	# A wall's part: 0 a house's; a ruin's is 2 and its height in hundredths (the shader breaks its top).
	var wall_part := 0.0
	if ruin:
		eaves = float(h[7])
		ridge = minf(hv * 0.9, 5.0) if hu > 8.0 else 0.0
		wall_part = 2.0 + eaves / 100.0
		bay_of = 3.6
	var wall: Array = _house_walls[int(_rand(b, 13, 900) * _house_walls.size()) % _house_walls.size()]
	var roof: Array = _house_roofs[int(_rand(b, 14, 900) * _house_roofs.size()) % _house_roofs.size()]
	# A town's building, by what the map says of it (tools/hill_route: its height, its kind) and its size: 4 a
	# brick block with a flat roof, 5 a works or a warehouse under a shallow metal roof, 6 an office block. The
	# shader draws each kind's wall (env_hillroad_house.gdshader); the wall's part carries its height.
	var town := 0
	var roof_part := 1.0
	if h.size() > 9 and not ruin:
		var map_h := float(h[8])
		var map_kind := int(h[9])
		var area := 4.0 * hu * hv
		if map_h > 15.0 and map_kind != 4:
			# Nothing so high is a shed.
			town = 6 if (_rand(b, 17, 900) < 0.5 or map_h > 30.0) else 4
		elif map_kind == 4 or (map_kind == 0 and area > 1500.0):
			town = 5
		elif map_kind == 5:
			town = 6 if (map_h > 12.0 or area > 800.0) else 4
		elif map_kind == 3 or map_kind == 6:
			town = 4
		elif map_h > 11.0:
			town = 6 if _rand(b, 17, 900) < 0.4 else 4
		elif map_kind == 0 and area > 420.0:
			town = 4
		if town != 0:
			shed = false
			big = true
			if town == 5:
				ridge = minf(hv * 0.14, 3.0)
				eaves = maxf((map_h if map_h > 0.0 else lerpf(6.5, 10.5, seed)) - ridge, 4.0)
				bay_of = 6.0
				wall = TOWN_WORKS[int(_rand(b, 13, 900) * TOWN_WORKS.size()) % TOWN_WORKS.size()]
				roof = [0.40, 0.42, 0.44]
				roof_part = 8.0
			else:
				ridge = 0.0
				eaves = map_h if map_h > 0.0 else (lerpf(9.0, 16.0, seed) if town == 6 else lerpf(6.5, 12.5, seed))
				bay_of = 3.2 if town == 6 else 3.0
				var table: Array = TOWN_OFFICE if town == 6 else TOWN_BRICK
				wall = table[int(_rand(b, 13, 900) * table.size()) % table.size()]
				roof = [0.22, 0.22, 0.23]
				roof_part = 7.0
			eaves = clampf(eaves, 3.5, 140.0)
			wall_part = float(town) + eaves / 1000.0
		elif map_h > 2.5 and map_h < 11.0 and not shed:
			# A house whose height the map gives.
			eaves = maxf(map_h - ridge * 0.6, 2.6)
	var tone := lerpf(0.88, 1.08, _rand(b, 15, 900))
	var wc := Color(float(wall[0]) * tone, float(wall[1]) * tone, float(wall[2]) * tone, float(wall[3]) if wall.size() > 3 else 1.0)
	var rc := Color(float(roof[0]) * tone, float(roof[1]) * tone, float(roof[2]) * tone, 0.0)
	var c := Vector3(cx - ox, 0.0, cz - oz)
	var foot := lo - 0.6
	var y0 := foot
	var y1 := floor_y + eaves
	# Windows: UV.x counts them along a wall (whole numbers at the piers between), none on a shed.
	var bay := bay_of
	for side in 4:
		var along := u if side % 2 == 0 else v
		var out := (v if side == 0 else (-v if side == 2 else (u if side == 1 else -u)))
		var half := hu if side % 2 == 0 else hv
		var depth := hv if side % 2 == 0 else hu
		# Seen from outside, a runs to b left to right.
		var dir := along if (side == 0 or side == 3) else -along
		if side == 1:
			dir = v
		elif side == 3:
			dir = -v
		elif side == 0:
			dir = -u
		else:
			dir = u
		var a := c + out * depth - dir * half
		var bb := c + out * depth + dir * half
		var bays := 0.0 if shed else floorf(2.0 * half / bay)
		_house_quad(Vector3(a.x, y0, a.z), Vector3(bb.x, y0, bb.z), Vector3(bb.x, y1, bb.z), Vector3(a.x, y1, a.z),
				0.0, bays, y0 - floor_y, eaves, wall_part, seed, wc, verts, norms, uvs, uv2s, cols, idx)
		if side % 2 == 1 and ridge > 0.0:
			# A gable over a short wall.
			var top := c + out * depth + Vector3(0.0, y1 + ridge, 0.0)
			_house_quad(Vector3(a.x, y1, a.z), Vector3(bb.x, y1, bb.z), Vector3(top.x, top.y, top.z),
					Vector3(top.x, top.y, top.z), 0.0, 0.0, eaves, eaves + ridge, (wall_part if town != 0 else 0.0) if not ruin else 3.0, seed, wc,
					verts, norms, uvs, uv2s, cols, idx)
	if ruin:
		return
	# The roof: two slopes from the eaves (a little out past the walls) to the ridge, both wound CW from above.
	var over := 0.3
	for sv: float in [-1.0, 1.0]:
		var e0 := c + v * (sv * (hv + over)) - u * (hu + over)
		var e1 := c + v * (sv * (hv + over)) + u * (hu + over)
		var r0 := c - u * (hu + over)
		var r1 := c + u * (hu + over)
		var drop := ridge * over / maxf(hv, 0.5)
		var slope := Vector2(hv + over, ridge + drop).length()
		if sv < 0.0:
			_house_quad(Vector3(e0.x, y1 - drop, e0.z), Vector3(e1.x, y1 - drop, e1.z), Vector3(r1.x, y1 + ridge, r1.z),
					Vector3(r0.x, y1 + ridge, r0.z), 0.0, 2.0 * hu, 0.0, slope, roof_part, seed, rc, verts, norms, uvs, uv2s, cols, idx)
		else:
			_house_quad(Vector3(e1.x, y1 - drop, e1.z), Vector3(e0.x, y1 - drop, e0.z), Vector3(r0.x, y1 + ridge, r0.z),
					Vector3(r1.x, y1 + ridge, r1.z), 0.0, 2.0 * hu, 0.0, slope, roof_part, seed, rc, verts, norms, uvs, uv2s, cols, idx)
	if not shed and not big:
		# A chimney at one end of the ridge, capped at its top so back-face culling leaves no open tube.
		var end := -1.0 if _rand(b, 16, 900) < 0.5 else 1.0
		var m := c + u * (end * (hu - 0.55))
		var q := 0.32
		var cy0 := y1 + ridge - 0.5
		var cy1 := y1 + ridge + 0.95
		for side in 4:
			var out2 := [v, u, -v, -u][side] as Vector3
			var dir2 := [-u, v, u, -v][side] as Vector3
			var a2 := m + out2 * q - dir2 * q
			var b2 := m + out2 * q + dir2 * q
			_house_quad(Vector3(a2.x, cy0, a2.z), Vector3(b2.x, cy0, b2.z), Vector3(b2.x, cy1, b2.z),
					Vector3(a2.x, cy1, a2.z), 0.0, 0.0, 20.0, 21.0, 0.0, seed, wc, verts, norms, uvs, uv2s, cols, idx)
		var c00 := m + (-u - v) * q
		var c10 := m + (u - v) * q
		var c11 := m + (u + v) * q
		var c01 := m + (-u + v) * q
		_house_quad(Vector3(c00.x, cy1, c00.z), Vector3(c10.x, cy1, c10.z), Vector3(c11.x, cy1, c11.z),
				Vector3(c01.x, cy1, c01.z), 0.0, 0.0, 20.0, 21.0, 0.0, seed, wc, verts, norms, uvs, uv2s, cols, idx)


## Whether a place is water, or shore within a hand of the water's level (nothing is planted there): inside a
## lake's ring, or within WATER_SHORE of one and no higher than the water. y: the land's height there.
## The water's level at a place: a lake's or a river's where the place is in one, the sea's where the land is under
## it, else -1000.
func water_level_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	for w: Array in _waters:
		if (w[1] as PackedVector2Array).size() >= 3 and (w[0] as Rect2).has_point(p) 				and Geometry2D.is_point_in_polygon(p, w[1]):
			return float(w[2]) - 0.5
	if _sea > -500.0 and ground(x, z) < _sea - 0.1:
		return _sea
	return -1000.0


func in_water(x: float, z: float, y: float) -> bool:
	var p := Vector2(x, z)
	for w: Array in _waters:
		if not (w[0] as Rect2).has_point(p):
			continue
		if Geometry2D.is_point_in_polygon(p, w[1]):
			return true
		if y < float(w[2]) + 0.25:
			return true
	return false


# --- Plants -------------------------------------------------------------------------------------------------------------

## The land's height at a place: the near grid where there is one, else the far grid.
func ground(x: float, z: float) -> float:
	var x0 := float(_head["x0"])
	var z0 := float(_head["z0"])
	var cells := int(_head["tile_cells"])
	var fine := float(_head["fine_cell"])
	var tile := cells * fine
	var t := Vector2i(floori((x - x0) / tile), floori((z - z0) / tile))
	if _near_h.has(t):
		var h: PackedFloat32Array = _near_h[t]
		var fx := clampf((x - x0 - t.x * tile) / fine, 0.0, cells - 0.001)
		var fz := clampf((z - z0 - t.y * tile) / fine, 0.0, cells - 0.001)
		var i := int(fx)
		var j := int(fz)
		var w := cells + 1
		return lerpf(lerpf(h[j * w + i], h[j * w + i + 1], fx - i), lerpf(h[(j + 1) * w + i], h[(j + 1) * w + i + 1], fx - i), fz - j)
	var cell := float(_head["far_cell"])
	var fw := int(_head["far_w"])
	var fh := int(_head["far_h"])
	var gx := clampf((x - x0) / cell, 0.0, fw - 0.001)
	var gz := clampf((z - z0) / cell, 0.0, fh - 0.001)
	var gi := int(gx)
	var gj := int(gz)
	var fw1 := fw + 1
	return lerpf(lerpf(_far_h[gj * fw1 + gi], _far_h[gj * fw1 + gi + 1], gx - gi),
			lerpf(_far_h[(gj + 1) * fw1 + gi], _far_h[(gj + 1) * fw1 + gi + 1], gx - gi), gz - gj)


## The map's land cover at a place (0 where it says nothing).
func cover_at(x: float, z: float) -> int:
	if _cover.is_empty():
		return 0
	var cw := int(_head["colour_w"])
	var cell := float(_head["colour_cell"])
	var i := clampi(int((x - float(_head["x0"])) / cell), 0, cw - 1)
	var j := clampi(int((z - float(_head["z0"])) / cell), 0, int(_head["colour_h"]) - 1)
	return int(_cover[j * cw + i])


## Metres to the nearest point of the road's line (1e9 when none is within about 50 m), leaving out the points
## within `but` of the index `own` (the stretch a roadside plant belongs to).
func road_distance(x: float, z: float, own := -1000, but := 0) -> float:
	var cx := floori(x / 50.0)
	var cz := floori(z / 50.0)
	var best := 1e18
	for a in range(cx - 1, cx + 2):
		for b in range(cz - 1, cz + 2):
			var cell: Variant = _road_cells.get(Vector2i(a, b))
			if cell == null:
				continue
			for i: int in cell:
				if absi(i - own) <= but:
					continue
				var d := (_px[i] - x) * (_px[i] - x) + (_pz[i] - z) * (_pz[i] - z)
				if d < best:
					best = d
	return sqrt(best) if best < 1e17 else 1e9


## The road's point nearest a place (within 50 to 100 m), or 0.
func _near_point(x: float, z: float) -> int:
	var cx := floori(x / 50.0)
	var cz := floori(z / 50.0)
	var best := 1e18
	var at := 0
	for a in range(cx - 1, cx + 2):
		for b in range(cz - 1, cz + 2):
			var cell: Variant = _road_cells.get(Vector2i(a, b))
			if cell == null:
				continue
			for i: int in cell:
				var d := (_px[i] - x) * (_px[i] - x) + (_pz[i] - z) * (_pz[i] - z)
				if d < best:
					best = d
					at = i
	return at


static func _rand(a: int, b: int, salt: int) -> float:
	return float(hash(Vector3i(a, b, salt)) & 0xFFFFFF) / 16777216.0


static func _pick(table: Array, r: float) -> String:
	var acc := 0.0
	for e: Array in table:
		acc += float(e[1])
		if r < acc:
			return str(e[0])
	return str(table[table.size() - 1][0])


## One plant into a chunk's plan (plan: key -> [buffer, lowest corner, highest corner]; places are metres from the
## chunk's origin), with a yaw, a size and the library's per-plant data from its seed.
func _put(plan: Dictionary, key: String, x: float, y: float, z: float, seed: float, size_from := 0.8, size_to := 1.2) -> void:
	var sc := lerpf(size_from, size_to, fposmod(seed * 13.7, 1.0))
	var layer := 0.0
	var extra := (fposmod(seed * 57.1, 1.0) - 0.5) * 0.06
	if TREE_CARDS.has(key):
		extra = -1.0 if SOLID.has(key) else float(GLOW.get(key, 0.0))
		# A tree: its size in its scale (the card is a metre square), its native-size bucket & layer with it.
		var slot: Variant = _tree_slot.get(key)
		sc *= float(TREE_CARDS[key])
		if slot is Array:
			layer = float((slot as Array)[1])
			key = str((slot as Array)[0])
		else:
			layer = float(_tree_layer.get(key, 0))
			key = TREES_KEY
	elif CARDS.has(key):
		var slot: Variant = _card_slot.get(key)
		if slot is Array:
			layer = float((slot as Array)[1])
			key = str((slot as Array)[0])
	if not plan.has(key):
		plan[key] = [PackedFloat32Array(), Vector3.INF, -Vector3.INF]
	var e: Array = plan[key]
	var a := seed * TAU * 7.0
	var c := cos(a) * sc
	var sn := sin(a) * sc
	var buf: PackedFloat32Array = e[0]
	buf.append_array(PackedFloat32Array([c, 0.0, sn, x, 0.0, sc, 0.0, y, -sn, 0.0, c, z,
			seed, (fposmod(seed * 31.3, 1.0) - 0.5) * 0.3, extra, layer]))
	e[0] = buf
	var p := Vector3(x, y, z)
	e[1] = (e[1] as Vector3).min(p)
	e[2] = (e[2] as Vector3).max(p)
	plant_count += 1


## A card's picture from its .mtex (ASTC 4x4 with coverage-preserving mips, falling back to .png), cached across rooms.
static func _read_card(key: String) -> Image:
	_card_cache_mutex.lock()
	var cached: Variant = _card_img_cache.get(key)
	_card_cache_mutex.unlock()
	if cached is Image:
		return cached as Image
	var img: Image = null
	var mtex_path := CARD_DIR + key + ".mtex"
	if FileAccess.file_exists(mtex_path):
		var bytes := FileAccess.get_file_as_bytes(mtex_path)
		if bytes.size() >= MTEX_HEADER and bytes.slice(0, 4).get_string_from_ascii() == "MTEX" and bytes.decode_u32(4) == 1:
			var block := bytes.decode_u32(8) & 0xFFFF
			var w := bytes.decode_u32(12)
			var h := bytes.decode_u32(16)
			var size := bytes.decode_u32(28)
			var fmt := Image.FORMAT_ASTC_4x4 if block == 4 else Image.FORMAT_ASTC_8x8
			if (block == 4 or block == 8) and bytes.size() == MTEX_HEADER + size and size == _astc_size(w, h, block):
				if block == 4 and _has_astc4():
					img = Image.create_from_data(w, h, true, fmt, bytes.slice(MTEX_HEADER))
				else:
					# GPU without ASTC: decompress top level and rebuild mipmaps (engine CPU decompressor stops on odd mips).
					var top := ceili(float(w) / block) * ceili(float(h) / block) * 16
					img = Image.create_from_data(w, h, false, fmt, bytes.slice(MTEX_HEADER, MTEX_HEADER + top))
					img.decompress()
					if img.get_format() != Image.FORMAT_RGBA8:
						img.convert(Image.FORMAT_RGBA8)
					img.generate_mipmaps()
				img.set_meta("frame_bytes", size)
	if img == null:
		var png_path := CARD_DIR + key + ".png"
		if FileAccess.file_exists(png_path):
			img = Image.new()
			if img.load_png_from_buffer(FileAccess.get_file_as_bytes(png_path)) != OK:
				img = null
			else:
				if img.get_format() != Image.FORMAT_RGBA8:
					img.convert(Image.FORMAT_RGBA8)
				img.generate_mipmaps()
				img.set_meta("frame_bytes", img.get_data_size())
	if img != null:
		_card_cache_mutex.lock()
		_card_img_cache[key] = img
		_card_cache_mutex.unlock()
	return img


## Builds a Texture2DArray from same-dimension bucket images (native ASTC 4x4 on headset, zero resize).
static func _make_texture_array(imgs: Array[Image]) -> Texture2DArray:
	if imgs.is_empty():
		return null
	var fmt := imgs[0].get_format()
	var mixed := false
	for im: Image in imgs:
		if im.get_format() != fmt:
			mixed = true
			break
	var ready: Array[Image] = imgs
	if mixed:
		ready = []
		for im: Image in imgs:
			var cp := im.duplicate() as Image
			if cp.is_compressed():
				cp.decompress()
			if cp.get_format() != Image.FORMAT_RGBA8:
				cp.convert(Image.FORMAT_RGBA8)
			if not cp.has_mipmaps():
				cp.generate_mipmaps()
			ready.append(cp)
	var total_bytes := 0
	for im: Image in imgs:
		total_bytes += int(im.get_meta("frame_bytes", im.get_data_size()))
	var arr := Texture2DArray.new()
	arr.create_from_images(ready)
	arr.set_meta("frame_bytes", total_bytes)
	return arr


## The pictures of every ground-cover card this road's tables name (including _marsh), read once by the worker. The
## load's own mutex is held to the end: a material asked for on the main thread meanwhile waits for these pictures
## rather than reading them all again itself.
func _load_card_pictures() -> void:
	_card_load_mutex.lock()
	if not _cards_loaded:
		var keys := {}
		for table: Array in [_verge, _bank, _fell, _pasture, _wood_floor, _specimens, _marsh]:
			for e: Array in table:
				if CARDS.has(str(e[0])):
					keys[str(e[0])] = true
		for key: String in keys:
			var img := _read_card(key)
			if img != null:
				_tree_mutex.lock()
				_card_pictures[key] = img
				_tree_mutex.unlock()
		for bkey: String in _card_buckets:
			var out := _bucket_pictures(bkey, _card_buckets[bkey])
			_tree_mutex.lock()
			_bucket_images[bkey] = out
			_tree_mutex.unlock()
		_cards_loaded = true
	_card_load_mutex.unlock()


## The trees' pictures by native-resolution bucket (1024 / 1536, zero resize), read once by the worker or on demand
## (its own mutex held to the end, as the cards').
func _load_tree_pictures() -> void:
	_tree_load_mutex.lock()
	if not _tree_loaded:
		for bkey: String in _tree_buckets:
			var out := _bucket_pictures(bkey, _tree_buckets[bkey])
			_tree_mutex.lock()
			_bucket_images[bkey] = out
			_tree_mutex.unlock()
		_tree_loaded = true
	_tree_load_mutex.unlock()


## A bucket's native square size from its key (trees_1536, cards_1024, cards_1024_1).
static func _bucket_pixels(bkey: String) -> int:
	var parts := bkey.split("_")
	var px := int(parts[1]) if parts.size() > 1 else 0
	return px if px > 0 else 1024


## A bucket's pictures in its layers' order. A card that does not load gets a clear stand-in of the bucket's size: the
## cards after it keep their layers, and the array's pictures stay one size.
func _bucket_pictures(bkey: String, list: Array) -> Array[Image]:
	var out: Array[Image] = []
	var px := _bucket_pixels(bkey)
	for k: String in list:
		var img := _read_card(k)
		if img == null:
			push_warning("hillroad: the card %s did not load" % k)
			img = Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
			img.generate_mipmaps()
		out.append(img)
	return out


## A card plant's or pooled bucket's material and mesh (two quads crossed at its foot), made once.
func _card(key: String) -> ArrayMesh:
	if _card_mesh.has(key):
		return _card_mesh[key]
	var is_tree_bucket := _tree_buckets.has(key)
	var is_card_bucket := _card_buckets.has(key)
	var mat := ShaderMaterial.new()
	var wd := 1.0
	var h := 1.0
	var season := str(params.get("season", "summer"))
	if not SEASON_TINT.has(season):
		season = "summer"
	if is_tree_bucket:
		_load_tree_pictures()
		_tree_mutex.lock()
		var imgs: Array[Image] = _bucket_images.get(key, [] as Array[Image])
		_bucket_images.erase(key)
		_tree_mutex.unlock()
		if imgs.is_empty():
			imgs = _bucket_pictures(key, _tree_buckets[key])
		if imgs.is_empty():
			_card_mesh[key] = null
			return null
		var arr := _make_texture_array(imgs)
		mat.shader = TREE_SHADER
		mat.set_shader_parameter("cards", arr)
		mat.set_shader_parameter("lod_near", TREE_LOD[0])
		mat.set_shader_parameter("lod_far", TREE_LOD[1])
		# Never thinned, and no larger for being far.
		mat.set_shader_parameter("thin_near", 1.0e6)
		mat.set_shader_parameter("thin_far", 2.0e6)
		mat.set_shader_parameter("sway", 0.12)
		mat.set_shader_parameter("foot_shade", 0.82)
		mat.set_shader_parameter("width", wd)
		mat.set_shader_parameter("height", h)
	elif is_card_bucket:
		_load_card_pictures()
		_tree_mutex.lock()
		var imgs: Array[Image] = _bucket_images.get(key, [] as Array[Image])
		_bucket_images.erase(key)
		_tree_mutex.unlock()
		var keys_list: Array = _card_buckets[key]
		if imgs.is_empty():
			imgs = _bucket_pictures(key, keys_list)
		if imgs.is_empty():
			_card_mesh[key] = null
			return null
		var arr := _make_texture_array(imgs)
		mat.shader = CARD_ARRAY_SHADER
		mat.set_shader_parameter("cards", arr)
		mat.set_shader_parameter("lod_near", 25.0)
		mat.set_shader_parameter("lod_far", 40.0)
		var dims: Array[Vector4] = []
		var flags: Array[Vector4] = []
		dims.resize(64)
		flags.resize(64)
		var def_dim := Vector4(1.5, 1.5, 0.04, 0.55)
		var def_flag := Vector4(90.0, 380.0, 0.0, 1.0)
		for i in 64:
			if i < keys_list.size():
				var ck := str(keys_list[i])
				var cw := float(CARDS[ck][0])
				var ch := float(CARDS[ck][1])
				var solid := SOLID.has(ck)
				var sw := 0.0 if solid else 0.04
				var fs := 0.8 if solid else 0.55
				var tn := 1.0e6 if solid else 90.0
				var tf := 2.0e6 if solid else 380.0
				var gl := float(GLOW.get(ck, 0.0))
				dims[i] = Vector4(cw, ch, sw, fs)
				flags[i] = Vector4(tn, tf, gl, ch / maxf(cw, 0.001))
			else:
				dims[i] = def_dim
				flags[i] = def_flag
		mat.set_shader_parameter("card_dims", dims)
		mat.set_shader_parameter("card_flags", flags)
	else:
		# Single-card fallback if requested directly by species key.
		_tree_mutex.lock()
		var img: Image = _card_pictures.get(key)
		_card_pictures.erase(key)
		_tree_mutex.unlock()
		if img == null:
			img = _read_card(key)
		if img == null:
			push_warning("hillroad: the card %s did not load" % key)
			_card_mesh[key] = null
			return null
		var tex := ImageTexture.create_from_image(img)
		tex.set_meta("frame_bytes", int(img.get_meta("frame_bytes", img.get_data_size())))
		mat.shader = CARD_SHADER
		mat.set_shader_parameter("card", tex)
		wd = float(CARDS[key][0])
		h = float(CARDS[key][1])
		mat.set_shader_parameter("glow", float(GLOW.get(key, 0.0)))
		if SOLID.has(key):
			mat.set_shader_parameter("sway", 0.0)
			mat.set_shader_parameter("thin_near", 1.0e6)
			mat.set_shader_parameter("thin_far", 2.0e6)
			mat.set_shader_parameter("foot_shade", 0.8)
		mat.set_shader_parameter("width", wd)
		mat.set_shader_parameter("height", h)
	mat.set_shader_parameter("tint", SEASON_TINT[season])
	_light_material(mat)
	_card_mats[key] = mat
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for q in 2:
		var across := Vector3(0.5 * wd, 0.0, 0.0) if q == 0 else Vector3(0.0, 0.0, 0.5 * wd)
		var b := verts.size()
		verts.append_array(PackedVector3Array([-across, across, across + Vector3(0, h, 0), -across + Vector3(0, h, 0)]))
		uvs.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		# Which quad (the shader turns the first to the eye and narrows the second away, beyond a few metres).
		uv2s.append_array(PackedVector2Array([Vector2(q, 0), Vector2(q, 0), Vector2(q, 0), Vector2(q, 0)]))
		norms.append_array(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]))
		idx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	_card_mesh[key] = mesh
	return mesh


## Registers a material that reads global hillroad lighting (kept for compatibility with hillroad_rail.gd).
func _light_material(m: ShaderMaterial) -> void:
	_lit.append(m)


## A chunk's plants of one card or tree bucket as one MultiMesh, drawn while the car is near.
func _add_cards(key: String, e: Array, ox: float, oz: float) -> void:
	var mesh := _card(key)
	if mesh == null:
		return
	var is_tree := _tree_buckets.has(key) or key == TREES_KEY
	var buf: PackedFloat32Array = e[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var lo: Vector3 = e[1]
	var hi: Vector3 = e[2]
	mm.custom_aabb = AABB(lo, hi - lo).grow(20.0 if is_tree else 4.0)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Cards_%s_%d" % [key, _chunks.size()]
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = TREE_REACH if is_tree else CARD_REACH
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	# Scenery outside the car that goes by: no ray check reads it (env_checks.gd OUTSIDE).
	mmi.add_to_group("env_outside")
	_world.add_child(mmi)
	# Put where it stands now: a stretch planted later comes after the land's origin has moved.
	mmi.position = Vector3(ox - _rebase_x, 0.0, oz - _rebase_z)
	_chunks.append([mmi, ox, oz])
	card_count += mm.instance_count
	if is_tree:
		tree_count += mm.instance_count
	triangles += mm.instance_count * 4


func _keep(plan: Dictionary, k: int, ox: float, oz: float, cx: float, cz: float, reach: float) -> void:
	for key: String in plan.keys():
		if _card_buckets.has(key) or _tree_buckets.has(key) or CARDS.has(key) or key == TREES_KEY:
			_add_cards(key, plan[key], ox, oz)
			plan.erase(key)
	if plan.is_empty():
		return
	var flora := {}
	for key: String in plan:
		var e: Array = plan[key]
		flora[key] = [e[0], AABB(e[1], (e[2] as Vector3) - (e[1] as Vector3))]
	_plant_chunks.append([k, PackedFloat64Array([ox, 0.0, oz]), flora, cx, cz, reach, false])


## The road's own strip's height `o` metres out from the road's middle at point i on a side (-1 left, 1 right), o
## up to 16.
func _verge_y(i: int, sd: float, o: float) -> float:
	var road_y := float(_py[i])
	var land := _edge[i * 2] if sd < 0.0 else _edge[i * 2 + 1]
	var outer := land + (road_y - 1.2 - land) * 0.552 - 0.4
	var y9 := lerpf(road_y, outer, 0.5)
	if o > 9.0:
		return lerpf(y9, outer, clampf((o - 9.0) / 7.0, 0.0, 1.0))
	return lerpf(road_y, y9, clampf((o - _road_half) / (9.0 - _road_half), 0.0, 1.0))


func _build_plants() -> void:
	if _cover.is_empty():
		return
	_planter = Planter.new()
	_planter.name = "Plants"
	_world.add_child(_planter)
	# Impostors alone, and about five times the ground cover a mesh planting would have (the owner, 2026-11-29).
	_planter.impostor_only = true
	_planter.setup("medium")
	var keys: Array = []
	for table: Array in [_trees_low, _trees_high, _trees_roadside, _verge, _fell, _pasture]:
		for e: Array in table:
			if FloraLibrary.has(str(e[0])) and not keys.has(str(e[0])):
				keys.append(str(e[0]))
	_planter.preload_plants(keys)
	# By the road (the verge, the bank beyond the wall, the ground out to FIELD_TO, a tree here and there): planned
	# a stretch at a time on a worker thread, nearest the car first, as the car comes within STRIP_PLANT of each,
	# and let go once it is STRIP_DROP behind (_want_strips()). Nothing is planned while the room is built (the
	# viewer waits for that). The woods and the houses are one piece of work each for the whole road.
	if not _far_later.is_empty():
		_strip_queue.append(FAR)
	if _rail != null and _rail.jobs_left():
		_strip_queue.append(RAIL)
	if not _near_later.is_empty():
		_strip_queue.append(NEAR)
	if _lakes_later:
		_strip_queue.append(LAKES)
	_strip_queue.append(WOODS)
	if not _houses.is_empty():
		_strip_queue.append(HOUSES)


## The map's woods within WOOD_FROM_ROAD of the road, and a tree here and there in the fields, in 600 m tiles:
## [WOODS, [[plan, ox, oz], ...], the tile's side]. Reads only what setup made, so it may run on a worker thread.
func _plan_woods() -> Array:
	var out: Array = []
	var tile := 600.0
	var tiles := {}
	var span := int(ceilf(WOOD_FROM_ROAD / tile))
	for i in range(0, _n, 20):
		var t := Vector2i(floori(_px[i] / tile), floori(_pz[i] / tile))
		for a in range(-span, span + 1):
			for b in range(-span, span + 1):
				tiles[t + Vector2i(a, b)] = true
	var per := int(tile / WOOD_GRID)
	for t: Vector2i in tiles:
		var ox := t.x * tile
		var oz := t.y * tile
		var plan := {}
		for b in per:
			for a in per:
				var gx := t.x * per + a
				var gz := t.y * per + b
				var x := ox + (a + _rand(gx, gz, 200)) * WOOD_GRID
				var z := oz + (b + _rand(gx, gz, 201)) * WOOD_GRID
				var cov := cover_at(x, z)
				var wood := cov == WOOD
				# In the open: one place in about 150 below 300 m (a field tree), none on rock or in a village.
				if not wood and (cov == ROCK or cov == BUILT or cov == HEATH or _rand(gx, gz, 202) > 0.0065):
					continue
				if road_distance(x, z) < 26.0:
					continue
				var y := ground(x, z)
				if (not wood and y > 300.0) or in_water(x, z, y) or in_house(x, z, 3.0):
					continue
				_put(plan, _pick(_trees_high if y > _tree_high_above else _trees_low, _rand(gx, gz, 203)), x - ox, y - 0.2, z - oz,
						_rand(gx, gz, 204), 0.75, 1.2)
		if not plan.is_empty():
			out.append([plan, ox, oz])
	return [WOODS, out, tile]


## Whether a low plant of this kind and size has room at (x, z) among those already placed in this stretch (`taken`:
## a 6 m cell -> [x, z, reach, ...]), and its place taken if so. Plants set by chance alone stand in stacks: the same
## pixels drawn many times over for nothing seen (the owner, in the headset, 2026-11-29).
func _room(taken: Dictionary, key: String, x: float, z: float, size: float) -> bool:
	if _spacing <= 0.0:
		return true
	var reach := _spacing * size * (float(CARDS[key][0]) if CARDS.has(key) else 1.0)
	var cx := int(floorf(x / 6.0))
	var cz := int(floorf(z / 6.0))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cell: Variant = taken.get(Vector2i(cx + dx, cz + dz))
			if cell == null:
				continue
			var list: PackedFloat32Array = cell
			for k in range(0, list.size(), 3):
				var gap := reach + list[k + 2]
				var ex := list[k] - x
				var ez := list[k + 1] - z
				if ex * ex + ez * ez < gap * gap:
					return false
	var here := Vector2i(cx, cz)
	var mine: PackedFloat32Array = taken.get(here, PackedFloat32Array())
	mine.append(x)
	mine.append(z)
	mine.append(reach)
	taken[here] = mine
	return true


## One stretch of road's plants (the points c0 to c0 + STRIP_CHUNK): [c0, low plants' plan, trees' plan]. Reads
## only what setup made, so it may run on a worker thread.
func _plan_strip(c0: int) -> Array:
	var c1 := mini(c0 + STRIP_CHUNK, _n - 1)
	var ox := float(_px[c0])
	var oz := float(_pz[c0])
	var low := {}
	var trees := {}
	var taken := {}
	for i in range(c0, c1):
		if absf(_kappa[i]) > 1.0 / 14.0:
			continue
		var hd := _heading[i]
		var right := Vector3(cos(hd), 0.0, sin(hd))
		var alt := float(_py[i])
		# Over water (a causeway): nothing grows beside the road.
		if in_water(_px[i], _pz[i], 1.0e9):
			continue
		# By a railway nothing grows on the formation; in a tunnel or on a bridge only the land's own cover.
		var railway := _rail != null
		var rail_kind: int = _rail.kind_at(i) if railway else 0
		for side in 2:
			var sd := -1.0 if side == 0 else 1.0
			var walled := alt <= _wall_below
			# A railway's formation is wider where more tracks run beside ours.
			var rw: float = _rail.wide(i, sd) if railway else 0.0
			# The verge between the paving and the wall (or the open fell's edge).
			for n in (0 if railway else 5):
				if _rand(i, side, 1 + n * 200) > 0.9:
					continue
				var o := _widen + (lerpf(2.95, 3.25, _rand(i, side, 2 + n * 200)) if walled else lerpf(3.0, 4.4, _rand(i, side, 2 + n * 200)))
				var along := (_rand(i, side, 3 + n * 200) - 0.5) * _step
				var x := _px[i] + right.x * sd * o - right.z * along
				var z := _pz[i] + right.z * sd * o + right.x * along
				var what_v := _pick(_verge, _rand(i, side, 4 + n * 200))
				if road_distance(x, z, i, 14) > 5.0 and _room(taken, what_v, x, z, 0.8):
					_put(low, what_v, x - ox, _verge_y(i, sd, o), z - oz,
							_rand(i, side, 5 + n * 200), 0.6, 1.0)
			# Beyond the wall, on the verge's bank: thick.
			for n in (0 if rail_kind != 0 else 16):
				if _rand(i, side, 6000 + n) > 0.85:
					continue
				var o := lerpf(4.4 + _widen, 9.0, _rand(i, side, 6100 + n))
				if railway:
					o = rw + lerpf(10.6, 16.0, _rand(i, side, 6100 + n))
				var along := (_rand(i, side, 6200 + n) - 0.5) * _step
				var cov_b := cover_at(_px[i] + right.x * sd * o, _pz[i] + right.z * sd * o)
				var table: Array = _bank
				if table.is_empty():
					table = _fell if (alt > _fell_above - 20.0 or cov_b == HEATH) else _pasture
				var what := _pick(table, _rand(i, side, 6300 + n))
				# A wide card stands clear of the wall whichever way it is turned.
				if CARDS.has(what) and float(CARDS[what][0]) > 2.0:
					o = maxf(o, WALL_OUT + _widen + float(CARDS[what][0]) * 0.5 + 0.2)
				var x := _px[i] + right.x * sd * o - right.z * along
				var z := _pz[i] + right.z * sd * o + right.x * along
				if road_distance(x, z, i, 14) < minf(o, 9.0 + rw) - 0.5 or in_house(x, z) or not _room(taken, what, x, z, 1.0):
					continue
				_put(low, what, x - ox, _rail.side_y(i, sd, o, x, z) - 0.05 if railway else _verge_y(i, sd, minf(o, 15.9)), z - oz,
						_rand(i, side, 6400 + n))
			# The things that stand about (a garden's urns and statues): one in so many points each.
			for k in _specimens.size():
				var sp: Array = _specimens[k]
				if _rand(i, side, 8000 + k) * float(sp[1]) > 1.0:
					continue
				var o_s := lerpf(float(sp[2]) + _widen, float(sp[3]) + _widen, _rand(i, side, 8100 + k))
				var sx := _px[i] + right.x * sd * o_s
				var sz := _pz[i] + right.z * sd * o_s
				if road_distance(sx, sz, i, 14) < o_s - 1.0 or in_house(sx, sz, 2.0):
					continue
				var sy := _verge_y(i, sd, o_s) if o_s < 16.0 else ground(sx, sz)
				if sp.size() > 4 and str(sp[4]) == "sea":
					# A thing that stands in the sea (a lantern's post by a sea wall): only where the sea is.
					# (Or on the wet sand at its edge.)
					var sg := ground(sx, sz)
					if _sea < -500.0 or sg > _sea + 0.5:
						continue
					sy = maxf(_sea, sg) + 0.05
					sea_specimens += 1
				elif sp.size() > 4 and str(sp[4]) == "water":
					# A thing that floats (a raft of lanterns on a river): on a lake's or a river's water, or the sea.
					var wl := water_level_at(sx, sz)
					if wl < -900.0:
						continue
					sy = wl + 0.05
					sea_specimens += 1
				elif in_water(sx, sz, 1.0e9):
					continue
				_put(trees if TREE_CARDS.has(str(sp[0])) else low, str(sp[0]), sx - ox, sy - 0.05, sz - oz,
						_rand(i, side, 8200 + k), 0.92, 1.08)
			# A tree by the road, more of them through a wood.
			var o_tree := lerpf(5.6 + _widen, 8.6, _rand(i, side, 50))
			if railway:
				o_tree = rw + lerpf(16.0, 26.0, _rand(i, side, 50))
			var tx := _px[i] + right.x * sd * o_tree
			var tz := _pz[i] + right.z * sd * o_tree
			var chance := 0.3 if cover_at(tx, tz) == WOOD else (_roadside_trees if alt < 300.0 else 0.0)
			if _rand(i, side, 51) < chance and road_distance(tx, tz, i, 14) > 10.0 and not in_house(tx, tz, 3.0):
				_put(trees, _pick(_trees_roadside, _rand(i, side, 52)), tx - ox,
						(_rail.side_y(i, sd, o_tree, tx, tz) if railway else _verge_y(i, sd, o_tree)) - 0.15, tz - oz, _rand(i, side, 53), 0.7, 1.05)
			# The ground from the bank to FIELD_TO with no gap, thickest near the road: bracken, moor grass,
			# rushes and heather on the fell; tufts, rushes and weeds in pasture. Out to 16 m the road's own strip
			# may be what shows, so a plant there stands on the higher of it and the land.
			for n in FIELD_SLOTS:
				var r := _rand(i, side, 1000 + n)
				var o := (11.0 + rw if railway else 9.0) + (FIELD_TO - 9.0) * pow(r, 1.6)
				# Thinner towards the far edge, so the cover ends in scattered plants and not along a line.
				if _rand(i, side, 7000 + n) < smoothstep(0.55, 1.0, o / FIELD_TO):
					continue
				# Scattered along the road's way by more the further out it is: the lines straight out from the road's
				# points fan apart on a bend, and plants kept to them stand in rows.
				var along := (_rand(i, side, 2000 + n) - 0.5) * (_step + o * 0.5)
				var x := _px[i] + right.x * sd * o - right.z * along
				var z := _pz[i] + right.z * sd * o + right.x * along
				var cov := cover_at(x, z)
				var fell := cov == HEATH or cov == SCRUB or (cov == 0 and alt > _fell_above)
				var wooded := cov == WOOD
				if wooded and _wood_floor.is_empty():
					continue
				var share := float(_field_share[2]) if wooded else (float(_field_share[0]) if fell else float(_field_share[1]))
				# Low ground by the sea is marsh where the profile has one.
				var marsh := false
				if not _marsh.is_empty() and not wooded and cov != BUILT:
					marsh = ground(x, z) < _marsh_below
					if marsh:
						share = float(_field_share[0])
				if cov == BUILT or (cov == ROCK and not marsh) or _rand(i, side, 3000 + n) > share:
					continue
				# No nearer any stretch of the road than it is to its own (a bend's other leg).
				if road_distance(x, z) < minf(o, 24.0) - 1.5:
					continue
				var y := ground(x, z)
				if railway and o < 27.0 + rw:
					y = _rail.side_y(i, sd, o, x, z)
				if in_water(x, z, y if o >= 16.0 else 1.0e9) or in_house(x, z):
					continue
				if o < 16.0 and not railway:
					y = maxf(y, _verge_y(i, sd, o))
				# Further out the plants are fewer and each stands for more: larger.
				var big := 1.0 + o / 260.0
				var what_f := _pick(_marsh if marsh else (_wood_floor if wooded else (_fell if fell else _pasture)), _rand(i, side, 4000 + n))
				if not _room(taken, what_f, x, z, big):
					continue
				_put(low, what_f, x - ox, y - 0.05, z - oz,
						_rand(i, side, 5000 + n), 0.8 * big, 1.2 * big)
	return [c0, low, trees]


func _keep_strip(r: Array) -> void:
	var c0 := int(r[0])
	if c0 == LAKES:
		_keep_lakes(r)
		return
	if c0 == NEAR:
		for e: Array in r[1]:
			_keep_near(e)
		if not _near_later.is_empty():
			_strip_queue.push_front(NEAR)
		return
	if c0 == RAIL:
		# Its meshes are made a few a frame (_plant_more()); the next stretches wait their turn in the queue.
		if _rail.jobs_left():
			_strip_queue.insert(mini(1, _strip_queue.size()), RAIL)
		return
	if c0 == FAR:
		for e: Array in r[1]:
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e[0])
			mesh.surface_set_material(0, _mat_land)
			triangles += ((e[0] as Array)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			_add(mesh, float(e[1]), float(e[2]), str(e[3]))
		_far_later.clear()
		return
	if c0 == HOUSES:
		for e: Array in r[1]:
			var mesh := ArrayMesh.new()
			var h_arr: Array = e[0]
			var r_arr: Array = e[1]
			if not h_arr.is_empty():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, h_arr)
				mesh.surface_set_material(mesh.get_surface_count() - 1, _mat_house)
			if not r_arr.is_empty():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r_arr)
				mesh.surface_set_material(mesh.get_surface_count() - 1, _mat_ruin)
			if mesh.get_surface_count() == 0:
				continue
			triangles += int(e[4])
			_add(mesh, float(e[2]), float(e[3]), "Houses_%d" % _chunks.size(), 2800.0)
		return
	if c0 == WOODS:
		var tile := float(r[2])
		var k := 20000
		for w: Array in r[1]:
			_keep(w[0], k, float(w[1]), float(w[2]), float(w[1]) + tile * 0.5, float(w[2]) + tile * 0.5, TREE_REACH)
			k += 1
		return
	if int(_strip_state.get(c0, 0)) != 1:
		# Let go while it was being planned (the car jumped away).
		return
	var mid := mini(c0 + STRIP_CHUNK / 2, _n - 1)
	var before := _chunks.size()
	var counts := [card_count, tree_count, triangles, plant_count]
	_keep(r[1], c0 / STRIP_CHUNK, _px[c0], _pz[c0], _px[mid], _pz[mid], LOW_REACH)
	_keep(r[2], 10000 + c0 / STRIP_CHUNK, _px[c0], _pz[c0], _px[mid], _pz[mid], TREE_REACH)
	var nodes: Array = []
	for k in range(before, _chunks.size()):
		nodes.append((_chunks[k] as Array)[0])
	_strip_nodes[c0] = [nodes, card_count - int(counts[0]), tree_count - int(counts[1]), triangles - int(counts[2])]
	_strip_state[c0] = 2
	strips_planted += 1


## Which stretches of the road should be planted now: those within STRIP_PLANT of the car join the queue (nearest
## first, the woods and houses after the nearest), those beyond STRIP_DROP are let go.
func _want_strips() -> void:
	if _planter == null:
		return
	var car := Vector2(_car_xf.origin.x + _rebase_x, _car_xf.origin.z + _rebase_z)
	var dist := {}
	for c0 in range(0, _n - 1, STRIP_CHUNK):
		var mid := mini(c0 + STRIP_CHUNK / 2, _n - 1)
		var d := Vector2(_px[mid], _pz[mid]).distance_to(car)
		dist[c0] = d
		var state := int(_strip_state.get(c0, 0))
		if d < STRIP_PLANT and state == 0:
			_strip_state[c0] = 1
			_strip_queue.append(c0)
		elif d > STRIP_DROP and state != 0:
			_drop_strip(c0)
	# The stretch the car is on first, then the whole road's woods and houses, then the rest by distance.
	dist[FAR] = -1.0
	dist[NEAR] = -2.0
	dist[LAKES] = -3.0
	# The line's next stretches: after the plants right beside the train, before those further off.
	dist[RAIL] = 200.0
	_strip_queue.sort_custom(func(x: int, y: int) -> bool:
		return float(dist.get(x, 300.0)) < float(dist.get(y, 300.0)))


## A stretch's plants let go (the car has left it behind), or taken off the queue.
func _drop_strip(c0: int) -> void:
	_strip_queue.erase(c0)
	_strip_state.erase(c0)
	if not _strip_nodes.has(c0):
		return
	var e: Array = _strip_nodes[c0]
	_strip_nodes.erase(c0)
	for nd: Node in e[0]:
		for k in range(_chunks.size() - 1, -1, -1):
			if (_chunks[k] as Array)[0] == nd:
				_chunks.remove_at(k)
				break
		nd.queue_free()
	card_count -= int(e[1])
	tree_count -= int(e[2])
	triangles -= int(e[3])
	strips_planted -= 1


func _plan(c0: int) -> Array:
	if c0 == WOODS:
		return _plan_woods()
	if c0 == HOUSES:
		return _plan_houses()
	if c0 == FAR:
		return _plan_far()
	if c0 == RAIL:
		_rail.build_batch(_s)
		return [RAIL]
	if c0 == NEAR:
		return _plan_near()
	if c0 == LAKES:
		return _plan_lakes()
	return _plan_strip(c0)


func _strip_task(c0: int) -> void:
	# The far land first, with nothing before it; the pictures before the first plants.
	if c0 > FAR:
		_load_tree_pictures()
		_load_card_pictures()
	var r := _plan(c0)
	_strip_mutex.lock()
	_strip_done = r
	_strip_mutex.unlock()


## One stretch is planned at a time; a finished one is taken in and the next begun.
func _plant_more() -> void:
	if _rail != null:
		_rail.take_pending()
		_rail_guard += 1
		if _rail_guard >= 20:
			_rail_guard = 0
			_rail_here()
	if _strip_task_id >= 0:
		if not WorkerThreadPool.is_task_completed(_strip_task_id):
			return
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
		_strip_mutex.lock()
		var r := _strip_done
		_strip_done = []
		_strip_mutex.unlock()
		if not r.is_empty():
			_keep_strip(r)
	if not _strip_queue.is_empty():
		var c0: int = _strip_queue.pop_front()
		_strip_task_id = WorkerThreadPool.add_task(_strip_task.bind(c0), false, "hill road plants")


## A railway's line under and about the train, if the worker has not reached it (a jump along the line): the
## worker's turn is waited for and the stretches built at once.
func _rail_here(all := false) -> void:
	if _rail == null or not (all or _rail.needs_now(_s)):
		return
	if _strip_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
		_strip_mutex.lock()
		var r := _strip_done
		_strip_done = []
		_strip_mutex.unlock()
		if not r.is_empty():
			_keep_strip(r)
	_rail.build_near(_s, INF if all else float(_rail.BUILD_NOW))


## The nearest `count` pieces of the queue planted now, on this thread (a picture taken off the headset).
func plant_near_now(count := 9) -> void:
	if _strip_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
		if not _strip_done.is_empty():
			_keep_strip(_strip_done)
			_strip_done = []
	if _rail != null:
		_rail.build_near(_s, 3400.0)
	_want_strips()
	for k in count:
		if _strip_queue.is_empty():
			return
		_keep_strip(_plan(int(_strip_queue.pop_front())))


## Everything that should be planted where the car is planted now, on this thread (tests).
func plant_all_now() -> void:
	if _strip_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
		if not _strip_done.is_empty():
			_keep_strip(_strip_done)
			_strip_done = []
	if _rail != null:
		_rail.build_near(_s, INF)
	_want_strips()
	while not _strip_queue.is_empty():
		var c0 := int(_strip_queue.pop_front())
		_keep_strip(_plan(c0))


## Chunks of plants come to the planter as the car nears them and go back when it has left.
func _stream_plants(car_x: float, car_z: float) -> void:
	for c: Array in _plant_chunks:
		var d := Vector2(float(c[3]) - car_x, float(c[4]) - car_z).length()
		if not c[6] and d < float(c[5]):
			_planter.add_chunk(int(c[0]), c[1], c[2])
			c[6] = true
		elif c[6] and d > float(c[5]) * 1.12 + 60.0:
			_planter.remove_chunk(int(c[0]))
			c[6] = false


# --- The drive ----------------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	if Comfort.reduced:
		delta = 0.0
		_speed = 0.0
	if _n == 0:
		return
	var dt := clampf(delta, 0.0, 0.2)
	_drive_time += dt
	_step_weather(dt)
	var motion := clampf(float(params.get("speed_scale", 1.0)), 0.0, 1.0)
	if Comfort.reduced or motion < EnvChecks.FLOW_MOTION_FLOOR:
		motion = 0.0
	var state := "preshow"
	if host != null and host.get("timeline") != null:
		state = str(host.timeline.state)
	var cruise := float(params.get("cruise_mph", 30.0)) * MPH
	var turned := false
	if not timetable.is_empty() and _rail != null:
		var jump: bool = absf(_s - timetable.metres) > 12.0 or _dir != timetable.dir
		_s = timetable.metres
		_dir = timetable.dir
		_speed = timetable.speed if motion > 0.0 and state != "paused" else 0.0
		if jump:
			_body_reset = true
			_look_due = true
			_rail.stand_at(_s, 0.0)
			_want_strips()
			if _fx != null:
				_fx.jumped()
		_rail.step(dt, _s, _dir, _speed, false, timetable)
	else:
		if _rail != null and str(params.get("pace", "line")) == "film" and host != null and host.signals != null:
			# The film's time left, from its place and how far through it is.
			var fv: Dictionary = host.signals.values
			var through := float(fv.get("film.progress", 0.0))
			var gone := float(fv.get("film.minutes", 0.0)) * 60.0
			if through > 0.0005 and through < 1.0 and gone > 0.5:
				var left := gone / through - gone
				_pace_wait -= dt
				if _pace_wait <= 0.0:
					_pace_wait = 0.5
					_pace_cruise = _rail.pace_speed(cruise, _s, _dir, left - 60.0, cruise * 0.4,
							minf(cruise * 1.5, 90.0 * MPH), float(params.get("bend_g", 2.0)))
				cruise = _pace_cruise
				paced_mph = cruise / MPH
				# In at a terminus with the film nearly over: the train stands there to the end.
				pace_hold = left < 180.0 and _rail.at_end()
			else:
				pace_hold = false
		else:
			pace_hold = false
			_pace_wait = 0.0
		var want := 0.0 if state == "paused" else cruise * motion
		# Slow for the bends ahead, each in time: the speed a bend allows, and what the brakes take off on the way to
		# it (so a tight bend after a fast straight is met at its own speed, not a little over).
		var bend := float(params.get("bend_g", 2.0))
		var ahead := int(ceilf((_speed * _speed / (2.0 * _brake) + _speed * 1.0 + 12.0) / _step))
		var i0 := clampi(int(_s / _step), 0, _n - 1)
		for k in ahead + 1:
			var kap := absf(_kappa[clampi(i0 + int(_dir) * k, 0, _n - 1)])
			if kap > 0.0005:
				var room := maxf(k * _step - 8.0, 0.0)
				want = minf(want, sqrt(bend / kap + 2.0 * _brake * 0.8 * room))
		# A train slows to stand at each station.
		if _rail != null:
			want = _rail.want_speed(want, _s, _dir)
		if not _started:
			_speed = want
			_started = true
		else:
			_speed = move_toward(_speed, want, (_brake if want < _speed else _accel) * dt)
		_s += _dir * _speed * dt
		# At an end the car is turned round (a cut, not a manoeuvre) and drives back.
		if _s > _to:
			_s = _to
			_dir = -1.0
			_body_reset = true
			turned = true
		elif _s < _from:
			_s = _from
			_dir = 1.0
			_body_reset = true
			turned = true
		# A train stands at its stations; having stood at the line's end it goes back the way it came.
		if _rail != null and _rail.step(dt, _s, _dir, _speed, state != "paused" and motion > 0.0 and not pace_hold) == 1:
			_dir = -_dir
			_body_reset = true
			turned = true
	if _rail != null:
		_rail.step_passer(dt, _s, _dir, state != "paused" and motion > 0.0)
		if _rail.has_method("passing_pos_room"):
			var pp: Dictionary = _rail.call("passing_pos_room")
			if bool(pp.get("active", false)):
				var passing_bed: Node = host.system("passing") if host != null else null
				if passing_bed != null and passing_bed.has_method("set_at"):
					passing_bed.call("set_at", Vector3(float(pp["x"]), 1.4, float(pp["z"])))
		if _rail.has_method("take_crossing_bell") and bool(_rail.call("take_crossing_bell")):
			var bell_bed: Node = host.system("crossing_bell") if host != null else null
			if bell_bed != null and bell_bed.has_method("act"):
				bell_bed.call("act", "play", {})
		for e: String in _rail.take_events():
			var sb: Node = host.system(e) if host != null else null
			if sb != null and sb.has_method("act"):
				sb.call("act", "play", {})
		# The wheels over the rail joints: the room's "joints" bed where it is a one-shot (a knock).
		var knock: Node = host.system("joints") if host != null else null
		for level: float in _rail.take_knocks():
			if knock != null and knock.has_method("act"):
				knock.call("act", "play", {"gain_db": level})
		# Where the regular joint beat fades out at speed, lift the running bed to carry the pace.
		var run_bed: Node = host.system("running") if host != null else null
		if run_bed != null and run_bed.has_method("set_param"):
			var cur_db := float((run_bed.get("params") as Dictionary).get("gain_db", 0.0))
			if is_nan(_running_base_db):
				_running_base_db = cur_db
			var want_db := clampf(_running_base_db + float(_rail.running_boost_db()), -30.0, 6.0)
			if absf(want_db - cur_db) > 0.05:
				run_bed.call("set_param", "gain_db", want_db)
	if turned and _fx != null:
		_fx.turned()
	if _traffic != null:
		if turned:
			_reset_traffic()
		# The traffic's time runs with the car's: held by a paused film, slowed by the Motion setting.
		_traffic.call("step", dt, _s, _dir, 0.0 if state == "paused" else motion)
	_update_car(dt)
	_place()
	if _fx != null:
		_fx.step(dt, state)
	if _planter != null:
		_plant_more()
		_stream_in -= dt
		if _stream_in <= 0.0:
			_stream_in = 0.5
			if not _plant_chunks.is_empty():
				_stream_plants(_car_xf.origin.x + _rebase_x, _car_xf.origin.z + _rebase_z)
			_want_strips()
		if not _plant_chunks.is_empty():
			var wg := _world.global_transform.basis * WIND_ABS if _world.is_inside_tree() else WIND_ABS
			FloraLibrary.set_wind(Vector2(wg.x, wg.z), clampf(0.3 + _rain_level * 0.5, 0.0, 1.0), dt)
	if host != null and host.signals != null:
		var vals: Dictionary = host.signals.values
		vals["journey.speed"] = clampf(_speed / maxf(cruise, 0.1), 0.0, 1.0)
		vals["journey.progress"] = clampf(_s / maxf(_length, 1.0), 0.0, 1.0)
		# The day that reaches the cabin: the hour's and the weather's, none in a tunnel.
		vals["journey.daylight"] = smoothstep(0.03, 0.85, _day_level) * (1.0 - _rail.tunnel_level() if _rail != null else 1.0)
		if _rail != null:
			vals["journey.tunnel"] = _rail.tunnel_level()
			vals["journey.bridge"] = _rail.bridge_level()
			vals["journey.station"] = 1.0 if _rail.dwell > 0.0 else 0.0
			vals["journey.passing"] = _rail.passing_level()
		if host.system("weather") == null:
			vals["weather.rain"] = _rain_level
			vals["weather.wet"] = _wet_level


func _at(s: float) -> Vector3:
	var f := clampf(s / _step, 0.0, _n - 1.001)
	var i := int(f)
	var t := f - i
	return Vector3(lerpf(_px[i], _px[i + 1], t), lerpf(_py[i], _py[i + 1], t), lerpf(_pz[i], _pz[i + 1], t))


func _update_car(dt: float) -> void:
	var f := clampf(_s / _step, 0.0, _n - 1.001)
	var i := int(f)
	var h := lerp_angle(_heading[i], _heading[i + 1], f - i) + (PI if _dir < 0.0 else 0.0)
	var front := _at(_s + _dir * 1.4)
	var back := _at(_s - _dir * 1.4)
	var pitch := atan2(front.y - back.y, 2.8) * clampf(float(params.get("tilt", 1.0)), 0.0, 1.0)
	if _body_reset or dt <= 0.0:
		_yaw = h
		_path_h = h
		_pitch = pitch
		_yaw_v = 0.0
		_pitch_v = 0.0
		_body_reset = false
	else:
		var w := BODY_YAW_OMEGA
		var target_yaw := _yaw + wrapf(h - _yaw, -PI, PI)
		var path_rate := wrapf(h - _path_h, -PI, PI) / dt
		_path_h = h
		_yaw_v += (w * w * (target_yaw - _yaw) + 2.0 * w * (path_rate - _yaw_v)) * dt
		_yaw += _yaw_v * dt
		var wp := BODY_PITCH_OMEGA
		_pitch_v += (wp * wp * (pitch - _pitch) - 2.0 * wp * _pitch_v) * dt
		_pitch += _pitch_v * dt
	_rates = Vector3(rad_to_deg(_yaw_v), rad_to_deg(_pitch_v), 0.0)
	var p := _at(_s)
	# Left of the road's middle, looking along the way the car goes.
	var left := -Vector3(cos(h), 0.0, sin(h))
	var x := p.x + left.x * (_lane + _widen * 0.5)
	var z := p.z + left.z * (_lane + _widen * 0.5)
	if absf(x - _rebase_x) > REBASE_M or absf(z - _rebase_z) > REBASE_M:
		_rebase_x = x
		_rebase_z = z
		for c: Array in _chunks:
			(c[0] as Node3D).position = Vector3(float(c[1]) - _rebase_x, 0.0, float(c[2]) - _rebase_z)
		if _planter != null:
			_planter.rebased(PackedFloat64Array([_rebase_x, 0.0, _rebase_z]))
	var basis := Basis(Vector3.UP, -_yaw) * Basis(Vector3.RIGHT, _pitch)
	var road_pt := Vector3(x - _rebase_x, p.y, z - _rebase_z)
	_car_xf = Transform3D(basis, road_pt + basis * Vector3(0.0, float(params.get("ride_height", SEAT_OVER_ROAD)), 0.0))


func _place() -> void:
	if _world == null:
		return
	_ensure_hill_globals()
	_world.transform = _car_xf.affine_inverse()
	_ensure_far()
	_follow_sky()
	if _planter != null:
		if not _plant_chunks.is_empty():
			var rebase := PackedFloat64Array([_rebase_x, 0.0, _rebase_z])
			_planter.update(_car_xf.origin, rebase)
		if _traffic != null or not _plant_chunks.is_empty():
			# The plants' and vehicles' own outdoor lighting globals, updated only when used.
			_planter.set_light(_sun_abs, _sun_col, _sun_strength, _fill_col, _fill_e)
			RenderingServer.global_shader_parameter_set("env_air_fog",
					Vector4(_fog_lin.r, _fog_lin.g, _fog_lin.b, 3.912 / visibility()))
	if _traffic != null:
		_traffic.call("set_look", clampf(1.0 - smoothstep(0.12, 0.55, _day_level), 0.0, 1.0), _headlight_now,
				clampf((1.0 - _day_level) * 1.1 + _fog_density * 0.9, 0.0, 1.2), _wet_level)
		_traffic.call("draw", _rebase_x, _rebase_z, _car_xf.origin, quality_step())
	# Global world->room inverse (3 affine rows), cyclopean viewer world pos, and world-space sun direction.
	var inv := (_root.global_transform if _root.is_inside_tree() else Transform3D()).affine_inverse()
	RenderingServer.global_shader_parameter_set("hill_room_inv_x",
			Vector4(inv.basis.x.x, inv.basis.y.x, inv.basis.z.x, inv.origin.x))
	RenderingServer.global_shader_parameter_set("hill_room_inv_y",
			Vector4(inv.basis.x.y, inv.basis.y.y, inv.basis.z.y, inv.origin.y))
	RenderingServer.global_shader_parameter_set("hill_room_inv_z",
			Vector4(inv.basis.x.z, inv.basis.y.z, inv.basis.z.z, inv.origin.z))
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var vpos := cam.global_position if cam != null else (_root.global_transform * Vector3(0.0, 1.2, 0.0) if _root.is_inside_tree() else Vector3(0.0, 1.2, 0.0))
	RenderingServer.global_shader_parameter_set("hill_viewer_world", Vector4(vpos.x, vpos.y, vpos.z, _day_level))
	var sw := (_world.global_transform.basis * _sun_abs).normalized() if _world.is_inside_tree() else (_car_xf.basis.inverse() * _sun_abs).normalized()
	var sun_warmth := clampf((1.0 - _sun_abs.y * 1.4) * smoothstep(0.05, 0.45, _day_level) * (1.0 - _rain_level * 0.6), 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("hill_sun_world", Vector4(sw.x, sw.y, sw.z, sun_warmth))
	_update_ambient()


func _ensure_far() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and cam.far < CAMERA_FAR:
		_camera_far_was[cam.get_instance_id()] = cam.far
		cam.far = CAMERA_FAR


func _exit_tree() -> void:
	_strip_queue.clear()
	if _strip_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_strip_task_id)
		_strip_task_id = -1
	# The air back to clear for the next room's plants and vehicles.
	RenderingServer.global_shader_parameter_set("env_air_fog", Vector4(0.6, 0.65, 0.7, 0.0))
	for id: int in _camera_far_was:
		var cam := instance_from_id(id) as Camera3D
		if cam != null:
			cam.far = float(_camera_far_was[id])
	_camera_far_was.clear()


## The sky stays where it is in the world; the car turns under it (as roadway.gd).
func _follow_sky() -> void:
	var sky_sys: Node = host.system("sky") if host != null else null
	if sky_sys == null:
		return
	var facing := float(sky_sys.get("params").get("facing", 15.0)) if sky_sys.get("params") is Dictionary else 15.0
	# The sky's own frame has the room's front facing `facing`; turned to the compass, then by the car, the whole
	# sky (clouds and stars too) stays where it is in the world while the car turns under it.
	sky_sys.call("set_turn", _car_xf.basis.inverse() * Basis(Vector3.UP, -deg_to_rad(facing)))
	var b := fposmod(rad_to_deg(atan2(_sun_abs.x, -_sun_abs.z)), 360.0)
	if absf(wrapf(b - _glow_bearing_sent, -180.0, 180.0)) > 0.5:
		_glow_bearing_sent = b
		sky_sys.call("set_param", "glow_bearing", b)
	var alt := clampf(rad_to_deg(asin(clampf(_sun_abs.y, -1.0, 1.0))), -10.0, 45.0)
	if absf(alt - _sun_alt_sent) > 0.25:
		_sun_alt_sent = alt
		sky_sys.call("set_param", "sun_altitude", alt)
	var sun_disc := clampf(smoothstep(0.02, 0.35, _day_level) * (1.0 - _rain_level * 0.85)
			* (1.0 - clampf(_fog_density * 2.5, 0.0, 1.0))
			* (1.0 - (float(_rail.tunnel_level()) if _rail != null else 0.0)), 0.0, 1.0)
	sun_disc *= float(_look_for(str(params.get("time_mode", "afternoon"))).get("sun_disc", 1.0))
	if absf(sun_disc - _sun_disc_sent) > 0.02:
		_sun_disc_sent = sun_disc
		sky_sys.call("set_param", "sun_disc", sun_disc)


# --- Time of day, weather, the look (as roadway.gd's) --------------------------------------------------------------------

func _step_weather(dt: float) -> void:
	var tm := str(params.get("time_mode", "afternoon"))
	var film_prog := 0.0
	if host != null and host.signals != null:
		film_prog = float(host.signals.values.get("film.progress", 0.0))
	var hour := 14.2
	var dusk := 0.0
	var sun_hour := 14.2
	match tm:
		"morning":
			hour = 8.4
			dusk = 0.04
			sun_hour = 8.4
		"golden":
			hour = 18.7
			dusk = 0.36
			sun_hour = 17.45
		"dusk":
			hour = 20.6
			dusk = 0.84
			sun_hour = 18.4
		"night":
			hour = 22.8
			dusk = 1.0
			sun_hour = 23.0
		"progress":
			var p := film_prog
			if p <= 0.005:
				p = pingpong(_drive_time / 1200.0, 1.0)
			hour = lerpf(17.8, 22.8, p)
			dusk = smoothstep(0.08, 0.78, p)
			sun_hour = lerpf(17.0, 19.0, p)
	# The profile's own account of this time of day (a journey that never was: its tellings).
	var lk := _look_for(tm)
	hour = float(lk.get("hour", hour))
	dusk = float(lk.get("dusk", dusk))
	sun_hour = float(lk.get("sun_hour", sun_hour))
	if not timetable.is_empty():
		hour = timetable.hour
		dusk = smoothstep(16.5, 19.5, hour)
		# The sky shader uses a midsummer sun. Put its disc on the horizon at the scheduled sunset.
		sun_hour = hour + 2.15 * smoothstep(15.0, 18.0, hour)
	var wm := str(params.get("weather_mode", "clear"))
	if _fx != null and _fx.stage_now().has("weather"):
		wm = str(_fx.stage_now()["weather"])
	# A telling that is itself a wet one (the look's "weather": "rain"): the room's weather is on top of it.
	if str(lk.get("weather", "")) == "rain":
		if wm == "clear":
			wm = "rain"
		elif wm == "fog":
			wm = "fog_rain"
	var fair := wm == "clear"
	var target_rain := 0.0
	var target_wet := 0.0
	var target_fog := 0.04
	var clouds := 0.48
	var is_storm := false
	match wm:
		"clear":
			target_fog = 0.025
			clouds = 0.24
		"overcast":
			target_wet = 0.18
			target_fog = 0.085
			clouds = 0.78
		"fog":
			target_rain = 0.05
			target_wet = 0.35
			target_fog = 0.48
			clouds = 0.86
		"rain":
			target_rain = 0.72
			target_wet = 0.92
			target_fog = 0.19
			clouds = 0.88
		"fog_rain":
			# Rain in fog: the fog a little thinner than fog alone (the rain washes it), still some 250 m.
			target_rain = 0.72
			target_wet = 0.95
			target_fog = 0.42
			clouds = 0.92
		"storm":
			target_rain = 1.0
			target_wet = 1.0
			target_fog = 0.28
			clouds = 0.96
			is_storm = true
		"mixed":
			# It changes along the road, and the pass's top is in the cloud more often than the valleys.
			var w_phase := sin(_s * 0.0011 + 3.4) * 0.5 + 0.5
			var high := smoothstep(300.0, 450.0, _at(_s).y) if _n > 0 else 0.0
			target_rain = smoothstep(0.58, 0.92, w_phase) * 0.78
			target_wet = smoothstep(0.45, 0.82, w_phase) * 0.88
			target_fog = 0.04 + high * 0.1 + target_rain * 0.12
			clouds = 0.36 + w_phase * 0.52
	# The journey's stage may give its own weather (a drizzle under the cloud: "rain", "wet", "fog", "clouds").
	var stage: Dictionary = _fx.stage_now() if _fx != null else {}
	# In fair weather they are the stage's own; in the room's weather the stage cannot make it drier or clearer.
	if fair:
		target_rain = float(stage.get("rain", target_rain))
		target_wet = float(stage.get("wet", target_wet))
		if stage.has("fog"):
			target_fog = float(stage["fog"])
		if stage.has("clouds"):
			clouds = float(stage["clouds"])
	else:
		target_rain = maxf(target_rain, float(stage.get("rain", 0.0)))
		target_wet = maxf(target_wet, float(stage.get("wet", 0.0)))
		target_fog = maxf(target_fog, float(stage.get("fog", 0.0)))
		clouds = maxf(clouds, float(stage.get("clouds", 0.0)))
	# The look's own air, in fair weather: how thick, and how much cloud. In the room's weather: no thinner than it.
	if fair and not stage.has("fog"):
		target_fog = float(lk.get("fog", target_fog))
		clouds = float(lk.get("clouds", clouds))
	elif not fair:
		target_fog = maxf(target_fog, float(lk.get("fog", 0.0)))
		clouds = maxf(clouds, float(lk.get("clouds", 0.0)))
	if dt > 0.0:
		_rain_level = move_toward(_rain_level, target_rain, dt * 0.35)
		_wet_level = move_toward(_wet_level, target_wet, dt * 0.25)
		_fog_density = move_toward(_fog_density, target_fog, dt * 0.25)
	else:
		_rain_level = target_rain
		_wet_level = target_wet
		_fog_density = target_fog
	if _rain_level > 0.08 and dt > 0.0:
		_wiper_phase = fposmod(_wiper_phase + dt * lerpf(0.55, 0.95, _rain_level), 1.0)
	elif _rain_level <= 0.08:
		_wiper_phase = move_toward(_wiper_phase, 0.0, dt * 0.8)
	if is_storm and bool(params.get("flicker_allowed", true)) and dt > 0.0:
		_lightning_timer += dt
		if _lightning_timer >= _next_lightning:
			_lightning_timer = 0.0
			_next_lightning = _rng.randf_range(11.0, 18.0)
			_thunder_delay = _rng.randf_range(2.2, 3.8)
		_lightning = 0.0
		if _lightning_timer < 1.15:
			_lightning = smoothstep(0.0, 0.25, _lightning_timer) * (1.0 - smoothstep(0.28, 1.15, _lightning_timer))
		if _thunder_delay > 0.0:
			_thunder_delay -= dt
			if _thunder_delay <= 0.0:
				var sb: Node = host.system("thunder_roll") if host != null else null
				if sb != null:
					sb.call("act", "play", {})
	else:
		_lightning = move_toward(_lightning, 0.0, dt * 2.5) if dt > 0.0 else 0.0
	var storm_dim := 1.0 - (0.42 if is_storm else _rain_level * 0.26)
	_day_level = clampf((1.0 - dusk * 0.92) * storm_dim, 0.06, 1.0)
	_headlight_now = float(params.get("headlights", 1.0)) * clampf(
			smoothstep(0.55, 0.14, _day_level) + _fog_density * 1.4 + _rain_level * 0.65, 0.0, 1.0)
	# The room's rain ("weather"), and a drift it may have beside it ("drift": leaves, petals; weather.gd lead()).
	for w_id: String in ["weather", "drift"]:
		var w_sys: Node = host.system(w_id) if host != null else null
		if w_sys != null and w_sys.has_method("lead"):
			# The rain is out of doors: lit by the day, and none falls in a railway's tunnel.
			var sky_now := Vector3(_fill_col.r, _fill_col.g, _fill_col.b) * (0.12 + 0.75 * _day_level)
			var open_sky: float = 1.0 - _rail.tunnel_level() if _rail != null else 1.0
			w_sys.call("lead", _rain_level * open_sky, _wet_level, sky_now * open_sky, open_sky)
	_sent["age"] = float(_sent["age"]) + dt
	if _look_due or absf(_rain_level - float(_sent["rain"])) > 0.004 or absf(_wet_level - float(_sent["wet"])) > 0.004 \
			or absf(_fog_density - float(_sent["fog"])) > 0.003 or absf(_lightning - float(_sent["lightning"])) > 0.002 \
			or absf(dusk - float(_sent["dusk"])) > 0.002 or float(_sent["age"]) > 0.5:
		_sent = {"rain": _rain_level, "wet": _wet_level, "fog": _fog_density, "lightning": _lightning, "dusk": dusk,
				"age": 0.0}
		_look_due = false
		_send_look(tm, hour, dusk, clouds, storm_dim, sun_hour)


## How far one sees (m), from the weather's haze: 25 km clear, 150 m in fog (roadway.gd's table).
func visibility() -> float:
	var table: Array = [[0.025, 25000.0], [0.085, 8000.0], [0.19, 1800.0], [0.28, 900.0], [0.48, 150.0]]
	var f := _fog_density
	if f <= table[0][0]:
		return table[0][1]
	for i in table.size() - 1:
		var a: Array = table[i]
		var b: Array = table[i + 1]
		if f <= float(b[0]):
			var t := (f - float(a[0])) / (float(b[0]) - float(a[0]))
			return exp(lerpf(log(float(a[1])), log(float(b[1])), t))
	return table[table.size() - 1][1]


## The sun's direction in the land's frame (x east, y up, z south) at a solar hour, at the pass in midsummer.
static func sun_direction(sun_hour: float) -> Vector3:
	var lat := deg_to_rad(54.5)
	var decl := deg_to_rad(21.0)
	var ha := deg_to_rad(15.0 * (sun_hour - 12.0))
	var alt := asin(sin(lat) * sin(decl) + cos(lat) * cos(decl) * cos(ha))
	var az := atan2(sin(ha), cos(ha) * sin(lat) - tan(decl) * cos(lat)) + PI
	return Vector3(sin(az) * cos(alt), sin(alt), -cos(az) * cos(alt)).normalized()


static func _rgb(c: Color) -> Array:
	return [c.r, c.g, c.b]


static func _col3(v: Variant) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]))


## The sky's parameters a look gives that cloud hides: its value is for an open sky.
const SKY_DIMMED: Array[String] = ["stars", "milky_way", "moon", "aurora", "afterglow", "meteors"]


## The sky's colours to the sky system, and this system's own light to its materials and the plants.
func _send_look(tm: String, hour: float, dusk: float, clouds: float, storm_dim: float, sun_hour: float) -> void:
	looks_sent += 1
	var sky_top := Color(0.14, 0.34, 0.64).lerp(Color(0.05, 0.07, 0.13), dusk)
	var sky_low := Color(0.56, 0.68, 0.80).lerp(Color(0.12, 0.13, 0.17), dusk)
	var sun_col := Color(1.0, 0.95, 0.86)
	if tm == "golden" or (tm == "progress" and dusk > 0.15 and dusk < 0.72):
		sky_top = Color(0.14, 0.24, 0.48).lerp(Color(0.07, 0.09, 0.18), dusk)
		sky_low = Color(0.92, 0.56, 0.30).lerp(Color(0.22, 0.16, 0.18), dusk)
		sun_col = Color(1.0, 0.68, 0.36)
	elif tm == "dusk":
		sky_top = Color(0.06, 0.09, 0.20)
		sky_low = Color(0.32, 0.22, 0.24)
		sun_col = Color(0.86, 0.44, 0.24)
	elif tm == "night":
		sky_top = Color(0.03, 0.04, 0.09)
		sky_low = Color(0.09, 0.095, 0.13)
		sun_col = Color(0.24, 0.28, 0.42)
	elif tm == "morning":
		sun_col = Color(1.0, 0.90, 0.76)
	var lk := _look_for(tm)
	if lk.has("top"):
		sky_top = _col3(lk["top"])
	if lk.has("low"):
		sky_low = _col3(lk["low"])
	if lk.has("sun"):
		sun_col = _col3(lk["sun"])
	# A profile's own twilight (an enchanted forest's violet and teal), by how dark it is.
	if _twilight.size() >= 2:
		var tw := smoothstep(0.3, 0.8, dusk)
		var dim := 0.55 if tm == "night" else 1.0
		sky_top = sky_top.lerp(Color(float(_twilight[0][0]), float(_twilight[0][1]), float(_twilight[0][2])) * dim, tw)
		sky_low = sky_low.lerp(Color(float(_twilight[1][0]), float(_twilight[1][1]), float(_twilight[1][2])) * dim, tw)
	var grey_sky := Color(0.46, 0.50, 0.54).lerp(Color(0.10, 0.11, 0.14), dusk) * storm_dim
	if lk.has("low"):
		# A world with its own sky: its cloud and murk keep some of that sky's colour (a rust murk, a violet one).
		var own := sky_low
		var lum := maxf(own.get_luminance(), 0.02)
		var cast := Color(clampf(own.r / lum, 0.55, 1.6), clampf(own.g / lum, 0.55, 1.6), clampf(own.b / lum, 0.55, 1.6))
		grey_sky = grey_sky.lerp(grey_sky * cast, 0.7)
	var overcast := clampf(clouds * 0.55 + _fog_density * 0.85 + _rain_level * 0.35, 0.0, 0.85)
	sky_top = sky_top.lerp(grey_sky * 0.72, overcast)
	sky_low = sky_low.lerp(grey_sky * 1.05, overcast)
	var night_dim := lerpf(0.3, 1.0, smoothstep(0.06, 0.5, _day_level))
	night_dim *= lerpf(1.0, lerpf(0.5, 1.0, smoothstep(0.06, 0.5, _day_level)), overcast)
	sky_top *= night_dim
	sky_low *= night_dim
	if _lightning > 0.01:
		sky_top = sky_top.lerp(Color(0.55, 0.64, 0.84), _lightning * 0.65)
		sky_low = sky_low.lerp(Color(0.62, 0.68, 0.80), _lightning * 0.55)
	var fog_col := sky_low.lerp(Color(0.56, 0.59, 0.62) * (0.20 + 0.80 * _day_level) * night_dim, _fog_density * 0.65)
	var sky_sys: Node = host.system("sky") if host != null else null
	if sky_sys != null:
		var open_sky := clampf(1.0 - overcast * 1.25, 0.0, 1.0)
		var dark := smoothstep(0.55, 0.95, dusk)
		var glow_level := (0.04 if tm == "night" else lerpf(0.0, 0.55, smoothstep(0.1, 0.6, dusk))) * (1.0 - overcast * 0.8)
		var cloud_glow := Color(1.0, 0.62, 0.32).lerp(Color(0.72, 0.80, 1.0), clampf(_lightning * 2.0, 0.0, 1.0))
		var sets := {
			"hour": hour, "dusk": dusk, "clouds": clouds,
			"stars": dark * open_sky, "milky_way": 0.08 * dark * open_sky, "moon": 0.38 * open_sky * dark,
			"afterglow": 0.30 if tm in ["golden", "dusk"] else (0.2 * smoothstep(0.1, 0.5, dusk) if tm == "progress" else 0.0),
			"glow": [0.92, 0.54, 0.28] if tm in ["golden", "dusk", "progress"] else _rgb(sky_low),
			"twilight_zenith": _rgb(sky_top), "twilight_horizon": _rgb(sky_low),
			"night_zenith": _rgb(sky_top * 0.72), "night_horizon": _rgb(sky_low * 0.82),
			"cloud_colour": _rgb(grey_sky * 0.88 if overcast > 0.3 else Color(0.74, 0.76, 0.8).lerp(grey_sky, dusk)),
			"cloud_glow": _rgb(cloud_glow),
			"cloud_glow_level": clampf(glow_level + _lightning * 0.85, 0.0, 1.0),
			"ground": _rgb(fog_col * 0.9),
		}
		# The look's own sky: any of the sky system's parameters, as they are in fair weather.
		var own_sky: Dictionary = lk.get("sky", {})
		for k: String in own_sky:
			var v: Variant = own_sky[k]
			sets[k] = float(v) * open_sky if (v is float or v is int) and k in SKY_DIMMED else v
		if sky_sys.has_method("set_params"):
			sky_sys.call("set_params", sets)
		else:
			for k: String in sets:
				sky_sys.call("set_param", k, sets[k])
	# This system's own light: the sun where the hour puts it (none below the horizon), the sky's fill, the air.
	_sun_abs = sun_direction(sun_hour)
	var sun_up := smoothstep(-0.02, 0.12, _sun_abs.y)
	var sun_power := sun_up * (1.0 - overcast * 0.92) * storm_dim * (0.8 if tm == "golden" else 1.0) \
			* float(lk.get("sun_power", 1.0))
	var sun_lin := sun_col.srgb_to_linear()
	var top_lin := sky_top.srgb_to_linear()
	var low_lin := sky_low.srgb_to_linear()
	var day := smoothstep(0.06, 0.9, _day_level)
	# A blue sky lights the land at about a third of the sun's strength; a grey one is most of the light; after
	# dark a faint moonlit grey.
	var amb := lerpf(0.75, 1.7, overcast) * day
	var sky_fill := Vector3(top_lin.r * 0.45 + low_lin.r * 0.55, top_lin.g * 0.45 + low_lin.g * 0.55,
			top_lin.b * 0.45 + low_lin.b * 0.55) * amb + Vector3(0.012, 0.014, 0.02) + _fill
	if lk.has("fill"):
		sky_fill += Vector3(float(lk["fill"][0]), float(lk["fill"][1]), float(lk["fill"][2]))
	_fog_lin = fog_col.srgb_to_linear()
	var vis := visibility()
	var sun_light := Vector3(sun_lin.r, sun_lin.g, sun_lin.b) * (0.86 * sun_power)
	var haze_far := clampf(vis * 0.9, 120.0, HAZE_FAR)
	var beam_at := Vector3(0.0, 0.97 - float(params.get("ride_height", SEAT_OVER_ROAD)),
			-float(params.get("lamps_ahead", 2.1)))
	var carriage_x := float(params.get("seat_left", 0.93)) if _rail != null else 0.0
	var shine_level := 1.0 - smoothstep(0.25, 0.8, _day_level)
	var mist_time := 0.55 if tm == "morning" else (0.40 if tm in ["dusk", "golden"] else (0.28 * dusk if tm == "progress" else 0.10))
	mist_time = float(lk.get("mist", mist_time))
	var mist_strength := clampf(mist_time * (0.45 + 0.55 * _day_level) + _fog_density * 1.1 + _wet_level * 0.25, 0.0, 0.85)
	_look = {
		"sun_dir": _sun_abs,
		"sun_colour": sun_light,
		"sky_colour": sky_fill,
		"haze_colour": Vector3(_fog_lin.r, _fog_lin.g, _fog_lin.b),
		"haze_far": haze_far,
		"wet": _wet_level,
		"head": _headlight_now,
		"lightning": _lightning,
		"snow": _snow,
		"beam_at": beam_at,
		"shine": shine_level,
	}
	_ensure_hill_globals()
	RenderingServer.global_shader_parameter_set("hill_sun_dir", Vector4(_sun_abs.x, _sun_abs.y, _sun_abs.z, haze_far))
	RenderingServer.global_shader_parameter_set("hill_sun_colour", Vector4(sun_light.x, sun_light.y, sun_light.z, _wet_level))
	RenderingServer.global_shader_parameter_set("hill_sky_colour", Vector4(sky_fill.x, sky_fill.y, sky_fill.z, _headlight_now))
	RenderingServer.global_shader_parameter_set("hill_haze_colour", Vector4(_fog_lin.r, _fog_lin.g, _fog_lin.b, _lightning))
	RenderingServer.global_shader_parameter_set("hill_env", Vector4(_snow, shine_level, mist_strength, _mist_base_y))
	RenderingServer.global_shader_parameter_set("hill_beam_at", Vector4(beam_at.x, beam_at.y, beam_at.z, carriage_x))
	var season := str(params.get("season", "summer"))
	if not SEASON_PHASE.has(season):
		season = "summer"
	for key: String in _card_mats:
		(_card_mats[key] as ShaderMaterial).set_shader_parameter("tint", SEASON_TINT[season])
	# Outdoor flora/vehicle globals, kept in sync when used.
	_sun_col = sun_col
	_sun_strength = 1.75 * sun_power
	var fill_e := maxf(maxf(sky_fill.x, sky_fill.y), maxf(sky_fill.z, 0.0001))
	_fill_col = Color(sky_fill.x / fill_e, sky_fill.y / fill_e, sky_fill.z / fill_e).linear_to_srgb()
	_fill_e = fill_e * 1.3
	if _traffic != null or not _plant_chunks.is_empty():
		RenderingServer.global_shader_parameter_set("env_wet", _wet_level)
	if not _plant_chunks.is_empty():
		FloraLibrary.set_wet(_wet_level)
		FloraLibrary.set_season(float(SEASON_PHASE[season]))


# --- For the cabin kit, the tests and the dev link ---------------------------------------------------------------------

func speed_mph() -> float:
	return _speed / MPH


func rain_level() -> float:
	return _rain_level


func wet_level() -> float:
	return _wet_level


func wiper_phase() -> float:
	return _wiper_phase


func day_level() -> float:
	return _day_level


func lightning_glow() -> float:
	return _lightning


func current_km() -> float:
	return _s / 1000.0


## The land there is, as a box of (x east, z south) metres.
func land_box() -> Rect2:
	return Rect2(float(_head["x0"]), float(_head["z0"]), float(_head["far_w"]) * float(_head["far_cell"]),
			float(_head["far_h"]) * float(_head["far_cell"]))


## Whether the car is driving the line the way it was drawn (the direction "north"), or back along it.
func going_forward() -> bool:
	return _dir >= 0.0


## The places along the way, in order: [name, kind (city, town, village, hamlet, peak, saddle), metres along,
## metres to the side, x, z] each (tools/hill_route). On a railway, returns the line's stations with any
## profile station_names applied (termini and fast stops first so the map never drops them).
func places() -> Array:
	if _rail != null and not (_rail.stations as Array).is_empty():
		var out: Array = []
		var sts: Array = _rail.stations
		var services: Dictionary = profile().get("services", {})
		var fast: Array = services.get("fast", [])
		var stopping: Array = services.get("stopping", [])
		for k in sts.size():
			var st: Array = sts[k]
			var nm := str(st[0])
			var pt := clampi(int(st[1]), 0, _n - 1)
			var kind := "town" if (k == 0 or k == sts.size() - 1 or fast.has(nm)) else ("village" if stopping.has(nm) else "hamlet")
			out.append([nm, kind, float(pt) * _step, 0.0, float(_px[pt]), float(_pz[pt])])
		return out
	var renamed: Dictionary = profile().get("place_names", {})
	if renamed.is_empty():
		return _head.get("places", [])
	var named: Array = []
	for p: Variant in _head.get("places", []):
		if not (p is Array) or (p as Array).is_empty():
			continue
		var nm := str(renamed.get(str(p[0]), renamed.get("*", str(p[0]))))
		if nm == "":
			continue
		var q: Array = (p as Array).duplicate()
		q[0] = nm
		named.append(q)
	return named


## The road's line as the map draws it: every `every`-th point, (x east, z south) in metres.
func outline(every := 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, _n, maxi(every, 1)):
		out.append(Vector2(_px[i], _pz[i]))
	if _n > 0:
		out.append(Vector2(_px[_n - 1], _pz[_n - 1]))
	return out


## The lakes' shores as the map draws them: a ring of (x, z) each.
func waters() -> Array:
	var out: Array = []
	for w: Array in _waters:
		if not (w[1] as PackedVector2Array).is_empty():
			out.append(w[1])
	return out


func road_length() -> float:
	return _length


## {"s", "yaw", "pitch", "transform"}: the car in the land's frame (metres from the last rebase).
func car_pose() -> Dictionary:
	return {"s": _s, "yaw": _yaw, "pitch": _pitch, "transform": _car_xf}


## Degrees a second: yaw, pitch, roll.
func car_rates() -> Vector3:
	return _rates


## The road's gradient (rise over run) and bend radius (m, signed; huge when straight) at s.
func road_at(s: float) -> Dictionary:
	var i := clampi(int(s / _step), 1, _n - 2)
	var f := clampf(s / _step, 0.0, _n - 1.001)
	var j := int(f)
	return {"grade": (_py[i + 1] - _py[i - 1]) / (2.0 * _step), "radius": 1.0 / (_kappa[i] if absf(_kappa[i]) > 0.00001 else 0.00001),
			"position": _at(s), "heading": lerp_angle(_heading[j], _heading[j + 1], f - j)}


## The road's curvature at s (1 / metres, signed).
func curve_at(s: float) -> float:
	return _kappa[clampi(int(s / _step), 0, _n - 1)]


## How far from the road's middle a vehicle drives, to its own left.
func lane_offset() -> float:
	return _lane + _widen * 0.5


## The sea's elevation in metres, or -1000 when the route has no sea.
func sea_level() -> float:
	return _sea


## The railway (hillroad_rail.gd) when the route is one, or null.
func rail() -> RefCounted:
	return _rail


## The oncoming traffic (hillroad_traffic.gd), or null.
func traffic() -> Node:
	return _traffic
