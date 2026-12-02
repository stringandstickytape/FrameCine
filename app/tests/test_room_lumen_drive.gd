extends "res://tests/env_builder_harness.gd"

## Bioluminescent Exoplanet Drive (app/environments/lumen_drive.env.json; docs/environments/rooms/lumen_drive.md): a
## night drive that never was on the Kirkstone road's line. Checked here: the document and its budget; the profile
## and every card it names, each glowing; the ringed giant in the sky; the wake (the plants' glow away from the car:
## dim on the way out, more once the car has been up the road); the lake's own light; the grazer on the way out;
## the spores in the show only; the cabin's light eased; the two tellings; the places' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_lumen_drive.gd

const DOC := "res://environments/lumen_drive.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_lumen_drive"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["lumen"]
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
			cards.size() == 14 and missing.is_empty())
	check("every card glows with its own light (not: %s)" % [dull], dull.is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the road is the room's \"motorway\", on the Kirkstone road with the exoplanet's profile",
			hr != null and str(hr.params["route"]) == "kirkstone" and hr.profile() == prof and hr.rail() == null)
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
	check("Deep night (%.2f): no sun's disc, the stars out" % float(hr.day_level()), float(hr.day_level()) < 0.3
			and float(sky.params["sun_disc"]) < 0.01 and float(sky.params["stars"]) > 0.9)
	check("a ringed giant 25 degrees across, 30 degrees up in the east", float(sky.params["moon_ringed"]) > 0.5
			and absf(float(sky.params["moon_size"]) - 25.0) < 0.1 and float(sky.params["moon"]) > 0.9
			and absf(float(sky.params["moon_altitude"]) - 30.0) < 0.5 and sky.get("_moon") != null)
	var sun: Vector3 = hr.get("_sun_abs")
	var md := Vector3(sin(deg_to_rad(95.5)) * cos(deg_to_rad(30.0)), sin(deg_to_rad(30.0)),
			-cos(deg_to_rad(95.5)) * cos(deg_to_rad(30.0)))
	check("the land's light comes from where the giant stands (%.1f degrees off)" % rad_to_deg(sun.angle_to(md)),
			rad_to_deg(sun.angle_to(md)) < 2.0)
	check("the headlights are on", float(hr.params["headlights"]) > 0.5)
	# The wake.
	check("the wake: away from the car the plants keep %.2f of their glow on the way out" % float(fx.glow_base),
			int(fx.wave_mode) == 3 and absf(float(fx.glow_base) - 0.14) < 0.001)
	check("the lake glows (%.2f)" % float(fx.sea_light), absf(float(fx.sea_light) - 0.62) < 0.01)
	# The cabin's light, eased; the grazer, once, on the way out.
	var fastest := 0.0
	var last := float(fx.light_level)
	var grazer: Variant = null
	hr.act("jump_km", {"km": 3.0})
	for i in 24000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			grazer = fx.sighting()
			break
	check("a grazer stands by the road on the way out, once (%d shown)" % int(fx.sightings_shown),
			grazer != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	if grazer != null:
		var g: Vector3 = grazer
		var at := int(float(fx.get("_sight_at")) / 5.0)
		var off := Vector2(g.x - float(hr.get("_px")[at]), g.z - float(hr.get("_pz")[at])).length()
		check("18 to 60 m from the road (%.0f m)" % off, off > 17.0 and off < 62.0)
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
	# The way back: the valley remembers.
	fx.turned()
	hr.set("_dir", -1.0)
	for i in 30:
		hr.tick(dt)
	check("the way back (leg %d): the valley remembers, the plants keep %.2f of their glow" % [int(fx.leg), float(fx.glow_base)],
			int(fx.leg) == 1 and int(fx.wave_mode) == 3 and absf(float(fx.glow_base) - 0.4) < 0.001)
	# Violet dusk.
	room.host.set_setting("time_of_day", "dusk")
	for i in 20:
		room.host.step(0.5)
	check("Violet dusk: the giant low (%.0f degrees up) and 30 degrees across" % float(sky.params["moon_altitude"]),
			float(sky.params["moon_altitude"]) < 15.0 and absf(float(sky.params["moon_size"]) - 30.0) < 0.1
			and float(sky.params["moon_ringed"]) > 0.5)
	# The places' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the places are the exoplanet's own (%s)" % [names], names.has("Lowglow") and not names.has("Ambleside")
			and names.size() <= 5)
	check("the map's skin is lumen", str(room.host.system("route_map").params["skin"]) == "lumen")
	check("the trim is midnight", str(room.host.setting("trim")) == "midnight")
	# The sounds.
	for sound: String in ["night_crickets", "mountain_wind", "wind_chimes"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["world_hum", "chimes"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
