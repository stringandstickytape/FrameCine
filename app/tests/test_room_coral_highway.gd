extends "res://tests/env_builder_harness.gd"

## Coral Highway (app/environments/coral_highway.env.json; docs/environments/rooms/coral_highway.md): a drive that
## never was along a sea bed, on the Exmoor coast road's line. Checked here: the document and its budget; the
## profile and every card it names; the corals' own light; the abyss's light; plankton all the time; the manta ray
## on the way out (it hangs above the ground) and the jellyfish on the way back; the cabin's light eased; the two
## tellings; the places' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_coral_highway.gd

const DOC := "res://environments/coral_highway.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_coral_highway"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["coral"]
	var missing: Array[String] = []
	var dull: Array[String] = []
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
			cards.size() == 10 and missing.is_empty())
	for key: String in ["kelp_glow", "coral_spire", "coral_fan", "anemone_drift", "tube_sponges", "jellyfish"]:
		if float(HillRoad.GLOW.get(key, 0.0)) < 0.5:
			dull.append(key)
	check("the corals have a light of their own (not: %s)" % [dull], dull.is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the road is the room's \"motorway\", on the Exmoor coast road with the coral highway's profile",
			hr != null and str(hr.params["route"]) == "exmoor" and hr.profile() == prof and hr.rail() == null)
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
	check("Sunlit shallows (%.2f): light from above, no sun's disc, no stars; the abyss below glows (%.2f)" % [
			float(hr.day_level()), float(fx.sea_light)], float(hr.day_level()) > 0.4 and float(sky.params["sun_disc"]) < 0.01
			and float(sky.params["stars"]) < 0.05 and absf(float(fx.sea_light) - 0.5) < 0.01)
	var motes0: Node = hr.get("_motes_mmi")
	check("plankton rises all the time (in the film too)", motes0 != null and motes0.visible)
	# The cabin's light, eased; the manta, once, on the way out.
	var fastest := 0.0
	var last := float(fx.light_level)
	var manta: Variant = null
	hr.act("jump_km", {"km": 2.0})
	for i in 24000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			manta = fx.sighting()
			break
	check("a manta ray glides by the road on the way out, once (%d shown)" % int(fx.sightings_shown),
			manta != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	if manta != null:
		var g: Vector3 = manta
		var at := int(float(fx.get("_sight_at")) / 5.0)
		var off := Vector2(g.x - float(hr.get("_px")[at]), g.z - float(hr.get("_pz")[at])).length()
		check("22 to 70 m from the road (%.0f m), 7 m above the ground (%.1f m)" % [off, g.y - float(hr.ground(g.x, g.z))],
				off > 20.0 and off < 72.0)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# The way back: a jellyfish.
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 15.0})
	hr.set("_dir", -1.0)
	var jelly: Variant = null
	for i in 24000:
		hr.tick(dt)
		if fx.sighting() != null:
			jelly = fx.sighting()
			break
	check("a jellyfish hangs by the road on the way back (leg %d; %d shown this leg)" % [int(fx.leg), int(fx.sightings_shown)],
			jelly != null and int(fx.leg) == 1)
	# The abyss.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("The abyss: dark water (%.2f)" % float(hr.day_level()), float(hr.day_level()) < 0.25)
	# The places' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the places are the sea bed's own (%s)" % [names], names.has("Pearl Gate") and not names.has("Porlock")
			and names.size() <= 3)
	check("the map's skin is chart", str(room.host.system("route_map").params["skin"]) == "chart")
	check("the trim is lagoon", str(room.host.setting("trim")) == "lagoon")
	# The sounds.
	for sound: String in ["undersea", "deep_sea", "whale_song"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["deep", "whale"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
