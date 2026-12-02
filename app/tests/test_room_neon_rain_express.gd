extends "res://tests/env_builder_harness.gd"

## Neon Rain Express (app/environments/neon_rain_express.env.json; docs/environments/rooms/neon_rain_express.md): a
## night train that never was through a city without end, on the Durham to Berwick line. Checked here: the document
## and its budget against the Durham to Berwick room's own; the profile and every card it names, each with a light
## of its own; the rain; Midnight rain; the wet land and the sea's light; the koi of light on the way out; the lit
## drops in the show; the cabin's light eased; Blue hour; the stations' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_neon_rain_express.gd

const DOC := "res://environments/neon_rain_express.env.json"
const BASE := "res://environments/durham_berwick.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens", "marsh"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_neon_rain_express"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["neon"]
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
			cards.size() == 11 and missing.is_empty())
	var dull: Array[String] = []
	for key: String in cards:
		if float(HillRoad.GLOW.get(key, 0.0)) < 0.2:
			dull.append(key)
	check("every card has a light of its own: it is night (%s)" % [dull], dull.is_empty())
	# The Durham to Berwick room's own count, to compare (the line is 70 km: its whole-line count is over the limit too).
	var base_draws := 0
	var rb := EnvDoc.load_file(BASE)
	var base_room: Node3D = EnvRoom.new()
	base_room.doc = rb["doc"]
	root.add_child(base_room)
	await process_frame
	var bh: Node = base_room.host.system("motorway")
	bh.plant_all_now()
	base_room.host.step(0.05)
	await process_frame
	base_draws = int(EnvChecks.measure(base_room).get("draws", 0))
	base_room.queue_free()
	await process_frame
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the railway is the room's \"motorway\", on the Durham to Berwick line with the neon profile",
			hr != null and str(hr.params["route"]) == "berwick" and hr.profile() == prof and hr.rail() != null)
	if hr == null or hr.rail() == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured: %s; %d triangles, %d plants, %d trees; the Durham to Berwick room: %d draws" % [stats, hr.triangles,
			hr.plant_count, hr.tree_count, base_draws])
	check("no more draws than the Durham to Berwick room's own plus a tenth (%d against %d)" % [int(stats.get("draws", 0)),
			base_draws], int(stats.get("draws", 0)) <= int(float(base_draws) * 1.1))
	var fx: RefCounted = hr.fantasy()
	var sky: Node = room.host.system("sky")
	var dt := 1.0 / 30.0
	for i in 60:
		hr.tick(dt)
	for i in 20:
		room.host.step(0.5)
	check("it rains: the road's weather is rain, and the room has the rain's beds", str(hr.params["weather_mode"]) == "rain"
			and room.host.system("weather") != null and room.host.system("rain_roof") != null)
	check("Midnight rain (%.2f): night, no stars" % float(hr.day_level()), float(hr.day_level()) < 0.3
			and float(sky.params["stars"]) < 0.05)
	check("the land is wet and the sea has light (%.2f)" % float(fx.sea_light), absf(float(fx.sea_light) - 0.35) < 0.01
			and float(hr.get("_wet_level")) > 0.5)
	var motes: Node = hr.get("_motes_mmi")
	check("no lit drops in the film", motes == null or not motes.visible)
	# The koi, once, on the way out; the cabin's light eased.
	hr.act("jump_km", {"km": 5.0})
	var fastest := 0.0
	var last := float(fx.light_level)
	var koi: Variant = null
	for i in 30000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			koi = fx.sighting()
			break
	check("a koi of light swims over the city on the way out, once (%d shown)" % int(fx.sightings_shown),
			koi != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	room.host.snapshot_override = PAUSED
	for i in 30:
		room.host.step(0.5)
	motes = hr.get("_motes_mmi")
	check("on a pause lit drops hang in the air (show %.2f)" % float(fx.show), motes != null and motes.visible
			and float(fx.show) > 0.95)
	room.host.snapshot_override = FILM
	for i in 30:
		room.host.step(0.5)
	room.host.set_setting("time_of_day", "dusk")
	for i in 20:
		room.host.step(0.5)
	check("Blue hour: more light than midnight, no stars (%.2f)" % float(hr.day_level()), float(hr.day_level()) > 0.1
			and float(sky.params["stars"]) < 0.05)
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the stations are the express's own (%s)" % [names], names.has("Lowtown") and names.has("Skyline Terminus")
			and names.has("Neon Central") and not names.has("Durham") and not names.has("Newcastle")
			and not names.has("Morpeth") and not names.has("Berwick-upon-Tweed"))
	check("the map's skin is lumen", str(room.host.system("route_map").params["skin"]) == "lumen")
	check("the trim is neon", str(room.host.setting("trim")) == "neon")
	for sound: String in ["city_night", "neon_buzz"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["buzz"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
