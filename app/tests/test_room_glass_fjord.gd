extends "res://tests/env_builder_harness.gd"

## Glass Fjord & Aurora Line (app/environments/glass_fjord.env.json; docs/environments/rooms/glass_fjord.md): an arctic
## train that never was on the Cambrian Coast's line. Checked here: the document and its budget; the profile and
## every card it names; snow lying; the ringed moon; the aurora, a thread at first, blooming beyond the fourth
## tunnel and full beyond the fifth, each changed in the dark and kept on the way back; the sea's own light;
## icebergs in the sea; the stag on the way out; the ice crystals in the show only; the cabin's light eased; the
## two tellings; the stations' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_glass_fjord.gd

const DOC := "res://environments/glass_fjord.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens", "marsh"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_glass_fjord"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["fjord"]
	var missing: Array[String] = []
	var cards := {}
	for table: String in TABLES:
		for e: Array in prof.get(table, []):
			cards[str(e[0])] = true
	for sg: Dictionary in prof["sightings"]:
		cards[str(sg["card"])] = true
	for key: String in cards:
		if not (HillRoad.CARDS.has(key) or HillRoad.TREE_CARDS.has(key)) \
				or not FileAccess.file_exists(HillRoad.CARD_DIR + key + ".mtex"):
			missing.append(key)
	check("every card of the profile is known and packed (%d cards; missing %s)" % [cards.size(), missing],
			cards.size() >= 13 and missing.is_empty())
	for key: String in ["ice_spire", "ice_shards", "iceberg"]:
		check("%s has a light of its own" % key, float(HillRoad.GLOW.get(key, 0.0)) > 0.5)
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the railway is the room's \"motorway\", on the Cambrian Coast's line with the fjord's profile",
			hr != null and str(hr.params["route"]) == "cambrian" and hr.profile() == prof and hr.rail() != null)
	if hr == null or hr.rail() == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured: %s; %d triangles, %d plants, %d trees" % [stats, hr.triangles, hr.plant_count, hr.tree_count])
	# The Cambrian Coast line is 93 km: counted whole (every strip's land and plants, seen or not), it is over the
	# headset's count of draws in its own room too (3008). What is asked here: no more than that room, and the rest
	# of the budget kept. The draws in view from the seat are printed by tests/journey_render.gd.
	var over := EnvChecks.budget(stats, EnvChecks.limits_for(doc))
	var rest: Array = []
	for o: String in over:
		if not o.begins_with("draws"):
			rest.append(o)
	check("no more draws than the Cambrian Coast room counted whole (%d against 3008); the rest of the budget kept %s"
			% [int(stats["draws"]), rest], int(stats["draws"]) <= 3008 and rest.is_empty())
	var fx: RefCounted = hr.fantasy()
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	var sky: Node = room.host.system("sky")
	var spans: Array = rail.get("_tunnel_spans")
	check("five tunnels (%d)" % spans.size(), spans.size() == 5)
	if spans.size() != 5:
		return
	check("snow lies", float(prof["snow"]) > 0.9)
	var dt := 1.0 / 30.0
	for i in 20:
		room.host.step(0.5)
	var thread := float(sky.params["aurora"])
	check("Blue twilight (%.2f): stage 0, a thread of aurora (%.2f), the sea dark (%.2f)" % [float(hr.day_level()), thread,
			float(fx.sea_light)], int(fx.stage) == 0 and float(hr.day_level()) < 0.5 and thread > 0.05 and thread < 0.4
			and float(fx.sea_light) < 0.01)
	check("a ringed moon eleven degrees across over the sea in the west", float(sky.params["moon_ringed"]) > 0.5
			and absf(float(sky.params["moon_size"]) - 11.0) < 0.1 and float(sky.params["moon"]) > 0.5
			and sky.get("_moon") != null)
	# The curtains: the fourth and the fifth tunnels.
	hr.act("jump_km", {"km": (float(spans[2][1]) + 60.0) / 1000.0})
	for i in 30:
		hr.tick(dt)
	check("after the third tunnel: still stage 0", int(fx.stage) == 0)
	var want_stage := [1, 2]
	var want_sea := [0.4, 0.7]
	var auroras: Array[float] = [thread]
	for n in 2:
		var sp: Array = spans[3 + n]
		hr.act("jump_km", {"km": (float(sp[0]) - 400.0) / 1000.0})
		var dark_at := -1.0
		var guard := 0.0
		var before := int(fx.stage)
		while float(hr.get("_s")) < float(sp[1]) + 60.0 and guard < 400.0:
			hr.tick(dt)
			guard += dt
			if int(fx.stage) != before and dark_at < 0.0:
				dark_at = float(rail.tunnel_level())
		for i in 20:
			room.host.step(0.5)
		auroras.append(float(sky.params["aurora"]))
		check("beyond tunnel %d: stage %d, the aurora %.2f, the sea's light %.2f; changed in the dark (%.2f)" % [4 + n,
				int(fx.stage), auroras[-1], float(fx.sea_light), dark_at], int(fx.stage) == int(want_stage[n])
				and auroras[-1] > auroras[-2] + 0.1 and absf(float(fx.sea_light) - float(want_sea[n])) < 0.02
				and dark_at > 0.9)
	# Icebergs in the sea; the stag, once, on the way out; the cabin's light eased.
	var bergs := 0
	var fastest := 0.0
	var last := float(fx.light_level)
	var stag: Variant = null
	for km: float in [44.0, 48.0, 52.0, 56.0, 60.0]:
		hr.act("jump_km", {"km": km})
		hr.plant_all_now()
		bergs = maxi(bergs, int(hr.sea_specimens))
		last = float(fx.light_level)
		for i in 600:
			hr.tick(dt)
			var l := float(fx.light_level)
			fastest = maxf(fastest, absf(l - last) / dt)
			last = l
			if stag == null and fx.sighting() != null:
				stag = fx.sighting()
	check("icebergs stand in the sea (%d near the train at the most)" % bergs, bergs >= 3)
	for i in 12000:
		if stag != null or int(fx.sightings_shown) > 0:
			break
		hr.tick(dt)
		if fx.sighting() != null:
			stag = fx.sighting()
	check("a white stag stands by the line on the way out, once (%d shown)" % int(fx.sightings_shown),
			int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# The ice crystals: in the show, not in the film.
	for i in 20:
		room.host.step(0.5)
	var motes: Node = hr.get("_motes_mmi")
	check("no ice crystals in the air in the film", motes != null and not motes.visible)
	room.host.snapshot_override = PAUSED
	for i in 20:
		room.host.step(0.5)
	check("ice crystals in the air on a pause (show %.2f)" % float(fx.show), motes != null and motes.visible
			and float(fx.show) > 0.95)
	room.host.snapshot_override = FILM
	# The way back: the aurora stays.
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 8.0})
	hr.set("_dir", -1.0)
	for i in 20:
		room.host.step(0.5)
	check("the way back (leg %d) at km 8: the full aurora still (stage %d, %.2f)" % [int(fx.leg), int(fx.stage),
			float(sky.params["aurora"])], int(fx.leg) == 1 and int(fx.stage) == 2 and float(sky.params["aurora"]) > auroras[1])
	# Polar night.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("Polar night: no moon (%.2f), the Milky Way (%.2f)" % [float(sky.params["moon"]), float(sky.params["milky_way"])],
			float(sky.params["moon"]) < 0.05 and float(sky.params["milky_way"]) > 0.5)
	# The stations' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the stations are the fjord's own (%s)" % [names], names.has("Aurora Bridge") and names.has("Northlight")
			and not names.has("Barmouth") and not names.has("Pwllheli"))
	check("the map's skin is frost", str(room.host.system("route_map").params["skin"]) == "frost")
	check("the trim is glacier", str(room.host.setting("trim")) == "glacier")
	# The sounds.
	for sound: String in ["mountain_wind", "harbour_lap", "lake_ice", "wind_chimes"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["ice", "chimes", "lap"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
