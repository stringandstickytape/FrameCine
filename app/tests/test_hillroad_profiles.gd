extends "res://tests/env_builder_harness.gd"

## The hill roads' profiles (scripts/env/systems/hillroad_profiles.gd): every route has its baked file and a room,
## every plant, tree and thing a profile names is a card the system knows with its picture on disk, and every card's
## picture on disk is one the system knows (none is shipped unused).
##
## godot --headless --xr-mode off --path app --script res://tests/test_hillroad_profiles.gd

const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high", "trees_roadside",
		"specimens", "marsh"]


func run_tests() -> void:
	test_name = "test_hillroad_profiles"
	var used := {}
	for t: Array in [HillRoad.VERGE, HillRoad.FELL, HillRoad.PASTURE, HillRoad.TREES_LOW, HillRoad.TREES_HIGH,
			HillRoad.TREES_ROADSIDE]:
		for e: Array in t:
			used[str(e[0])] = true
	# Every profile: a route's own, and the others (a journey that never was on a real line: a room's `profile`).
	var names: Array = HillRoad.ROUTES.duplicate()
	for key: String in Profiles.ALL:
		if not names.has(key):
			names.append(key)
	for route: String in names:
		var prof: Dictionary = Profiles.ALL.get(route, {})
		if HillRoad.ROUTES.has(route):
			check("%s: its baked file is there" % route, FileAccess.file_exists(HillRoad.ROUTE_DIR + route + ".hill"))
			check("%s: has a profile or is Kirkstone" % route, route == "kirkstone" or not prof.is_empty())
		for sg: Dictionary in prof.get("sightings", []):
			used[str(sg["card"])] = true
			check("%s: the sighting %s is a card" % [route, sg["card"]], HillRoad.CARDS.has(str(sg["card"])))
		var unknown: Array[String] = []
		for table: String in TABLES:
			var total := 0.0
			for e: Array in prof.get(table, []):
				var key := str(e[0])
				used[key] = true
				total += float(e[1])
				if not HillRoad.CARDS.has(key) and not HillRoad.TREE_CARDS.has(key):
					unknown.append("%s in %s" % [key, table])
				if table.begins_with("trees") and not HillRoad.TREE_CARDS.has(key):
					unknown.append("%s in %s is not a tree" % [key, table])
			if table != "specimens" and prof.has(table):
				check("%s: %s's shares add up to one (%.2f)" % [route, table, total], absf(total - 1.0) < 0.011)
		check("%s: every card it names is known %s" % [route, unknown], unknown.is_empty())
	for key: String in used:
		check("the card %s has its picture" % key,
				FileAccess.file_exists(HillRoad.CARD_DIR + key + ".mtex")
				or FileAccess.file_exists(HillRoad.CARD_DIR + key + ".png"))
	var spare: Array[String] = []
	for f: String in DirAccess.get_files_at(HillRoad.CARD_DIR):
		if (f.ends_with(".mtex") and not used.has(f.trim_suffix(".mtex"))) \
				or (f.ends_with(".png") and not used.has(f.trim_suffix(".png"))):
			spare.append(f)
	check("no picture is shipped that no road uses %s" % [spare], spare.is_empty())
	var rooms := 0
	for f: String in DirAccess.get_files_at("res://environments"):
		if not f.ends_with(".env.json"):
			continue
		var doc: Dictionary = EnvDoc.load_file("res://environments/" + f)["doc"]
		for sysd: Dictionary in doc.get("systems", []):
			if str(sysd.get("system", "")) == "hillroad":
				var rp: Dictionary = sysd.get("params", {})
				check("%s: its route is one the system has" % f, HillRoad.ROUTES.has(str(rp.get("route", ""))))
				if str(rp.get("profile", "")) == "":
					rooms += 1
				else:
					check("%s: its profile %s is one there is" % [f, rp["profile"]], Profiles.ALL.has(str(rp["profile"])))
	check("a room of its own for every route (%d rooms, %d routes)" % [rooms, HillRoad.ROUTES.size()], rooms == HillRoad.ROUTES.size())
