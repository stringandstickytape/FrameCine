extends "res://tests/env_builder_harness.gd"

## Mushroom Hollow Road (app/environments/mushroom_hollow.env.json; docs/environments/rooms/mushroom_hollow.md): a
## twilight drive that never was on the New Forest drives' line. Checked here: the document and its budget; the
## profile and every card it names, each glowing; the wake (the mushrooms' glow away from the car: dim on the way
## out, more once the car has been up the road); the owl on the way out; the spores in the show only; the cabin's
## light eased; the two tellings; the places' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_mushroom_hollow.gd

const DOC := "res://environments/mushroom_hollow.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_mushroom_hollow"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["hollow"]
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
		if float(HillRoad.GLOW.get(key, 0.0)) < 0.5:
			dull.append(key)
	check("every card of the profile is known and packed (%d cards; missing %s)" % [cards.size(), missing],
			cards.size() == 12 and missing.is_empty())
	check("every card glows with its own light (not: %s)" % [dull], dull.is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the road is the room's \"motorway\", on the New Forest drives with the hollow's profile",
			hr != null and str(hr.params["route"]) == "newforest" and hr.profile() == prof and hr.rail() == null)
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
	check("Mushroom twilight (%.2f): no sun's disc, mist low" % float(hr.day_level()), float(hr.day_level()) < 0.4
			and float(sky.params["sun_disc"]) < 0.01)
	check("the headlights are on", float(hr.params["headlights"]) > 0.5)
	# The wake.
	check("the wake: away from the car the plants keep %.2f of their glow on the way out" % float(fx.glow_base),
			int(fx.wave_mode) == 3 and absf(float(fx.glow_base) - 0.3) < 0.001)
	# The cabin's light, eased; the owl, once, on the way out.
	var fastest := 0.0
	var last := float(fx.light_level)
	var owl: Variant = null
	hr.act("jump_km", {"km": 2.0})
	for i in 24000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			owl = fx.sighting()
			break
	check("an owl sits by the road on the way out, once (%d shown)" % int(fx.sightings_shown),
			owl != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	if owl != null:
		var g: Vector3 = owl
		var at := int(float(fx.get("_sight_at")) / 5.0)
		var off := Vector2(g.x - float(hr.get("_px")[at]), g.z - float(hr.get("_pz")[at])).length()
		check("6 to 16 m from the road (%.0f m)" % off, off > 5.0 and off < 18.0)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# The spores: in the show, not in the film.
	for i in 20:
		room.host.step(0.5)
	var motes: Node = hr.get("_motes_mmi")
	var film_light := float(fx.light_level)
	check("no spores in the film", motes != null and not motes.visible)
	room.host.snapshot_override = PAUSED
	for i in 20:
		room.host.step(0.5)
	check("spores swirl on a pause (show %.2f); the cabin's light %.2f against %.2f in the film" % [float(fx.show),
			float(fx.light_level), film_light], motes != null and motes.visible and float(fx.show) > 0.95
			and float(fx.light_level) >= film_light)
	room.host.snapshot_override = FILM
	# The way back: the wood remembers.
	fx.turned()
	hr.set("_dir", -1.0)
	for i in 30:
		hr.tick(dt)
	check("the way back (leg %d): the wood remembers, the plants keep %.2f of their glow" % [int(fx.leg), float(fx.glow_base)],
			int(fx.leg) == 1 and int(fx.wave_mode) == 3 and absf(float(fx.glow_base) - 0.55) < 0.001)
	# Owl-light.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("Owl-light: full night (%.2f), the stars out (%.2f)" % [float(hr.day_level()), float(sky.params["stars"])],
			float(hr.day_level()) < 0.25 and float(sky.params["stars"]) > 0.6)
	# The places' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the places are the hollow's own (%s)" % [names], names.has("Mosshade") and not names.has("Mogshade Hill")
			and names.size() <= 3)
	check("the map's skin is night", str(room.host.system("route_map").params["skin"]) == "night")
	check("the trim is amberwood", str(room.host.setting("trim")) == "amberwood")
	# The sounds.
	for sound: String in ["night_crickets", "owl_hoots", "leaves_rustle"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["owl", "leaves"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
