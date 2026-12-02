extends "res://tests/env_builder_harness.gd"

## Paper-Lantern Mountain Pass (app/environments/lantern_pass.env.json; docs/environments/rooms/lantern_pass.md): a
## night drive that never was on the Snake Pass's line. Checked here: the document and its budget; the profile and
## every card it names; the lanterns' own light, and that they stand close by the road all the way; the fox on the
## way out; the sky lanterns in the show only; the cabin's light eased; the two tellings (mist: dry; rain: the
## road's weather is rain); the places' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_lantern_pass.gd

const DOC := "res://environments/lantern_pass.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_lantern_pass"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["lanternpass"]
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
			cards.size() == 15 and missing.is_empty())
	for key: String in ["lantern_stone", "lantern_pole_red", "lantern_pole_gold", "wayside_shrine"]:
		if float(HillRoad.GLOW.get(key, 0.0)) < 0.9:
			dull.append(key)
	check("every lantern shines with its own light (not: %s)" % [dull], dull.is_empty())
	var sp: Array = prof["specimens"][0]
	check("stone lanterns mark the road's edge: one in %d points a side, %.1f to %.1f m from its middle" % [int(sp[1]),
			float(sp[2]), float(sp[3])], str(sp[0]) == "lantern_stone" and int(sp[1]) <= 4 and float(sp[3]) < 5.0)
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the road is the room's \"motorway\", on the Snake Pass with the lantern pass's profile",
			hr != null and str(hr.params["route"]) == "snake" and hr.profile() == prof and hr.rail() == null)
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
	check("Mountain mist (%.2f): night, a moon, the road's weather clear (%s)" % [float(hr.day_level()),
			str(hr.params["weather_mode"])], float(hr.day_level()) < 0.4 and float(sky.params["sun_disc"]) < 0.01
			and float(sky.params["moon"]) > 0.5 and str(hr.params["weather_mode"]) == "clear"
			and float(hr.rain_level()) < 0.01)
	check("the headlights are on", float(hr.params["headlights"]) > 0.5)
	# The cabin's light, eased; the fox, once, on the way out.
	var fastest := 0.0
	var last := float(fx.light_level)
	var fox: Variant = null
	hr.act("jump_km", {"km": 2.0})
	for i in 24000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			fox = fx.sighting()
			break
	check("a white fox sits by the road on the way out, once (%d shown)" % int(fx.sightings_shown),
			fox != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	if fox != null:
		var g: Vector3 = fox
		var at := int(float(fx.get("_sight_at")) / 5.0)
		var off := Vector2(g.x - float(hr.get("_px")[at]), g.z - float(hr.get("_pz")[at])).length()
		check("6 to 16 m from the road (%.0f m)" % off, off > 5.0 and off < 18.0)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# The spores: in the show, not in the film.
	for i in 20:
		room.host.step(0.5)
	var motes: Node = hr.get("_motes_mmi")
	var film_light := float(fx.light_level)
	check("no sky lanterns in the film", motes != null and not motes.visible)
	room.host.snapshot_override = PAUSED
	for i in 20:
		room.host.step(0.5)
	check("sky lanterns rise on a pause (show %.2f); the cabin's light %.2f against %.2f in the film" % [float(fx.show),
			float(fx.light_level), film_light], motes != null and motes.visible and float(fx.show) > 0.95
			and float(fx.light_level) >= film_light)
	room.host.snapshot_override = FILM
	# Soft rain.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("Soft rain: the telling is a wet one whatever the weather setting (%s): it rains (%.2f), no moon (%.2f)" % [
			str(hr.params["weather_mode"]), float(hr.rain_level()), float(sky.params["moon"])],
			str(hr.params["weather_mode"]) == "clear" and float(hr.rain_level()) > 0.6 and float(sky.params["moon"]) < 0.1)
	# The places' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the places are the pass's own (%s)" % [names], names.has("Fox Pass") and not names.has("Glossop")
			and names.size() <= 2)
	check("the map's skin is ember", str(room.host.system("route_map").params["skin"]) == "ember")
	check("the trim is lacquer", str(room.host.setting("trim")) == "lacquer")
	# The sounds.
	for sound: String in ["mountain_wind", "bamboo_wind", "halt_bell"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["bamboo", "far_bell"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
