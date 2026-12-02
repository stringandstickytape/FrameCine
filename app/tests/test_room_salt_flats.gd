extends "res://tests/env_builder_harness.gd"

## Salt Flats of a Dying Star (app/environments/salt_flats.env.json; docs/environments/rooms/salt_flats.md): a drive that never was over a salt flat on the North Norfolk coast road's line.
## Checked here: the document and its budget; the profile and every card it names; the first telling's light; the
## motes; the sighting on the way out; the cabin's light eased; the second telling; the places' names; the map's
## skin and the trim; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_salt_flats.gd

const DOC := "res://environments/salt_flats.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens", "marsh"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_salt_flats"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["saltflat"]
	var missing: Array[String] = []
	var dull: Array[String] = []
	var cards := {}
	for table: String in TABLES:
		for e: Array in prof.get(table, []):
			cards[str(e[0])] = true
	for sg: Dictionary in prof.get("sightings", []):
		cards[str(sg["card"])] = true
	for key: String in cards:
		if not (HillRoad.CARDS.has(key) or HillRoad.TREE_CARDS.has(key)) \
				or not FileAccess.file_exists(HillRoad.CARD_DIR + key + ".mtex"):
			missing.append(key)
	check("every card of the profile is known and packed (%d cards; missing %s)" % [cards.size(), missing],
			cards.size() == 7 and missing.is_empty())
	for key: String in []:
		if float(HillRoad.GLOW.get(key, 0.0)) < 0.5:
			dull.append(key)
	check("no card needs a strong light of its own (not: %s)" % [dull], dull.is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the road is the room's \"motorway\", on the North Norfolk coast road with the profile saltflat",
			hr != null and str(hr.params["route"]) == "norfolk" and hr.profile() == prof and hr.rail() == null)
	if hr == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured: %s; %d triangles, %d plants, %d trees" % [stats, hr.triangles, hr.plant_count, hr.tree_count])
	var over := EnvChecks.budget(stats, EnvChecks.limits_for(doc))
	check("within the budget with the hill road's allowance %s" % [over], over.is_empty())
	var fx: RefCounted = hr.fantasy()
	var sky: Node = room.host.system("sky")
	var dt := 1.0 / 30.0
	for i in 60:
		hr.tick(dt)
	for i in 10:
		room.host.step(0.5)
	check("Blood sun: a strong afterglow (%.2f), the sun's disc (%.2f), the road wet (%.2f) (day %.2f)" % [float(sky.params["afterglow"]), float(sky.params["sun_disc"]), float(hr.get("_wet_level")), float(hr.day_level())], float(sky.params["afterglow"]) > 0.7 and float(hr.get("_wet_level")) > 0.5)
	var motes_mode := "show"
	var motes0: Node = hr.get("_motes_mmi")
	if motes_mode == "always":
		check("salt dust lifts: all the time (in the film too)", motes0 != null and motes0.visible)
	elif motes_mode == "show":
		check("salt dust lifts: not in the film", motes0 == null or not motes0.visible)
	# The cabin's light, eased; the sighting, once, on the way out.
	var fastest := 0.0
	var last := float(fx.light_level)
	var seen: Variant = null
	hr.act("jump_km", {"km": 4.0})
	for i in 30000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			seen = fx.sighting()
			break
	check("a flamingo stands by the road on the way out, once (%d shown)" % int(fx.sightings_shown),
			seen != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	if seen != null:
		var g: Vector3 = seen
		var at := int(float(fx.get("_sight_at")) / float(hr.get("_step")))
		var off := Vector2(g.x - float(hr.get("_px")[at]), g.z - float(hr.get("_pz")[at])).length()
		check("8.0 to 18.0 m from the road (%.0f m)" % off, off > 8.0 - 2.0
				and off < 18.0 + 2.0)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	if motes_mode == "show":
		room.host.snapshot_override = PAUSED
		for i in 30:
			room.host.step(0.5)
		var motes1: Node = hr.get("_motes_mmi")
		check("salt dust lifts: on a pause (show %.2f)" % float(fx.show), motes1 != null and motes1.visible
				and float(fx.show) > 0.95)
		room.host.snapshot_override = FILM
		for i in 30:
			room.host.step(0.5)
	# The second telling.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("Mirror of stars: night, the Milky Way, a moon six times its size (day %.2f)" % float(hr.day_level()), float(hr.day_level()) < 0.25 and float(sky.params["milky_way"]) > 0.9 and absf(float(sky.params["moon_size"]) - 6.0) < 0.1)
	# The places' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the places are the journey's own (%s)" % [names], names.has("Brinegate") and not names.has("Brancaster")
			and names.size() <= 5)
	check("the map's skin is ember", str(room.host.system("route_map").params["skin"]) == "ember")
	check("the trim is garnet", str(room.host.setting("trim")) == "garnet")
	# The sounds.
	for sound: String in ["desert_wind", "lake_ice"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["crust"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
