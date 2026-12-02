extends "res://tests/env_builder_harness.gd"

## The journeys that never were (docs/fantasy-journeys-ideas.md): every one of the twenty-four has a moment on the
## way out, a moment on the way back and a moment kept for the later runs (the third leg on). A moment is a
## sighting (a card the system knows, packed) or a stage (a change in a tunnel's dark that the later runs keep).
## One room is then driven through three legs: the way out shows the first sighting only, the way back the second
## only, a later run the third only.
##
## godot --headless --xr-mode off --path app --script res://tests/test_journey_moments.gd

const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const Fantasy := preload("res://scripts/env/systems/hillroad_fantasy.gd")
const JOURNEYS: Array[String] = ["amber", "cloudsea", "lanternsea", "lumen", "sakura", "fjord", "hollow", "lanternpass",
		"coral", "clockwork", "canyon", "winterglass", "solarpunk", "saltflat", "lunar", "caldera", "mars", "archipelago",
		"aqueduct", "jungle", "rim", "neon", "skywhale", "giantmeadow"]
## The Cloud-Sea's way out is its climb through the cloud in Blea Moor tunnel (a stage), not a sighting.
const OUT_IS_A_STAGE: Array[String] = ["cloudsea"]
## Two sway as a plant does, as made: the jellyfish and the dust devil.
const DRIFTS: Array[String] = ["jellyfish", "dust_devil"]
const DOC := "res://environments/obsidian_caldera.env.json"
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_journey_moments"
	check("twenty-four journeys", JOURNEYS.size() == 24)
	for key: String in JOURNEYS:
		check("%s is a profile" % key, Profiles.ALL.has(key))
		if not Profiles.ALL.has(key):
			continue
		var prof: Dictionary = Profiles.ALL[key]
		var by_leg := {"out": [], "back": [], "later": [], "all": []}
		for sg: Dictionary in prof.get("sightings", []):
			var card := str(sg["card"])
			(by_leg[str(sg.get("legs", "back"))] as Array).append(card)
			check("%s: the sighting %s is a card the system knows, packed" % [key, card], HillRoad.CARDS.has(card)
					and FileAccess.file_exists(HillRoad.CARD_DIR + card + ".mtex"))
			check("%s: the sighting %s stands still (a solid card), or is one that drifts" % [key, card],
					HillRoad.SOLID.has(card) or DRIFTS.has(card))
		var stages: Dictionary = prof.get("stages", {})
		var has_stage: bool = (stages.get("curtains", []) as Array).size() > 0
		check("%s: a moment on the way out (%s)" % [key, by_leg["out"]], not (by_leg["out"] as Array).is_empty()
				or not (by_leg["all"] as Array).is_empty() or (OUT_IS_A_STAGE.has(key) and has_stage))
		check("%s: a moment on the way back (%s)" % [key, by_leg["back"]], not (by_leg["back"] as Array).is_empty())
		check("%s: a moment for the later runs (%s)" % [key, by_leg["later"]], not (by_leg["later"] as Array).is_empty())
		var all_cards := {}
		for leg: String in by_leg:
			for c: String in by_leg[leg]:
				all_cards[c] = true
		check("%s: each moment is its own card" % key, all_cards.size() == (prof.get("sightings", []) as Array).size())
	# A ride chosen after the Cloud-Sea has none of its sea of cloud: the land's shaders read the sea from a global,
	# which outlives the room (every ride after it was drowned in cloud on the headset, 2026-12-02).
	var cloud: Node3D = EnvRoom.new()
	cloud.doc = EnvDoc.load_file("res://environments/cloud_sea.env.json")["doc"]
	root.add_child(cloud)
	await process_frame
	cloud.host.auto = false
	cloud.host.snapshot_override = FILM
	cloud.host.step(0.05)
	cloud.host.step(0.05)
	var deck: Variant = Fantasy.deck_sent
	check("the Cloud-Sea tells the land's shaders of its cloud (%s)" % [deck], deck is Vector4 and (deck as Vector4).y > 0.5)
	await done(cloud)
	# One room through three legs.
	var r := EnvDoc.load_file(DOC)
	check("the room reads", (r["errors"] as Array).is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	hr.plant_all_now()
	room.host.step(0.05)
	deck = Fantasy.deck_sent
	check("the next ride has no sea of cloud (%s)" % [deck], deck is Vector4 and (deck as Vector4).y < 0.5)
	await process_frame
	var fx: RefCounted = hr.fantasy()
	var list: Array = (Profiles.ALL["caldera"] as Dictionary)["sightings"]
	var want := {0: "out", 1: "back", 2: "later", 3: "later"}
	var dt := 1.0 / 30.0
	for leg in 4:
		if leg > 0:
			fx.turned()
		var dir := -1.0 if leg % 2 == 1 else 1.0
		hr.set("_dir", dir)
		hr.act("jump_km", {"km": 1.0 if dir > 0.0 else 9.0})
		hr.set("_dir", dir)
		var shown: Array[String] = []
		for i in 24000:
			hr.tick(dt)
			if fx.sighting() != null:
				for k: int in (fx.get("_sight_done") as Dictionary):
					var card := str((list[k] as Dictionary)["card"])
					if not shown.has(card):
						shown.append(card)
			if float(hr.get("_s")) < 600.0 and dir < 0.0:
				break
			if shown.size() > 0 and fx.sighting() == null:
				break
		var legs_shown: Array[String] = []
		for sg: Dictionary in list:
			if shown.has(str(sg["card"])):
				legs_shown.append(str(sg["legs"]))
		check("leg %d of the Obsidian Caldera shows its own sighting only (%s: %s)" % [leg, want[leg], shown],
				int(fx.leg) == leg and legs_shown == [want[leg]])
	done(room)
