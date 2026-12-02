extends "res://tests/env_builder_harness.gd"

## Sakura Blossom Line (app/environments/sakura_line.env.json; docs/environments/rooms/sakura_line.md): a spring train
## that never was on the Conwy Valley's line. Checked here: the document and its budget; the profile and every card
## it names; the blossom dusk; rafts of lanterns afloat on the water; the crane on the way out; the long tunnel as
## the curtain (night beyond it, changed in the dark, kept on the way back); the petals thicker in the show; the
## cabin's light eased; the two tellings; the stations' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_sakura_line.gd

const DOC := "res://environments/sakura_line.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens", "marsh"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_sakura_line"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["sakura"]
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
			cards.size() == 18 and missing.is_empty())
	for key: String in ["lantern_stone", "lantern_raft"]:
		check("%s shines with its own light" % key, float(HillRoad.GLOW.get(key, 0.0)) > 0.5)
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the railway is the room's \"motorway\", on the Conwy Valley's line with the blossom line's profile",
			hr != null and str(hr.params["route"]) == "conwy" and hr.profile() == prof and hr.rail() != null)
	if hr == null or hr.rail() == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured: %s; %d triangles, %d plants, %d trees" % [stats, hr.triangles, hr.plant_count, hr.tree_count])
	var over := EnvChecks.budget(stats, EnvChecks.limits_for(doc))
	check("within the budget with the hill road's allowance %s" % [over], over.is_empty())
	var fx: RefCounted = hr.fantasy()
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	var sky: Node = room.host.system("sky")
	var spans: Array = rail.get("_tunnel_spans")
	check("seven tunnels, the last the long one (%d)" % spans.size(), spans.size() == 7
			and float(spans[6][1]) - float(spans[6][0]) > 3000.0)
	if spans.size() != 7:
		return
	var dt := 1.0 / 30.0
	for i in 60:
		hr.tick(dt)
	check("Blossom dusk (%.2f): stage 0, no moon yet" % float(hr.day_level()), int(fx.stage) == 0
			and float(hr.day_level()) > 0.3 and float(sky.params["moon"]) < 0.1)
	var weather: Node = room.host.system("weather")
	check("petals on the air: a drift, not weather", weather != null and str(weather.params["falls"]) == "petals")
	# Rafts of lanterns on the water; the crane, once, on the way out; the cabin's light eased.
	var rafts := 0
	var fastest := 0.0
	var last := float(fx.light_level)
	var crane: Variant = null
	for km: float in [2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 14.0]:
		hr.act("jump_km", {"km": km})
		hr.plant_all_now()
		rafts = maxi(rafts, int(hr.sea_specimens))
		last = float(fx.light_level)
		for i in 600:
			hr.tick(dt)
			var l := float(fx.light_level)
			fastest = maxf(fastest, absf(l - last) / dt)
			last = l
			if crane == null and fx.sighting() != null:
				crane = fx.sighting()
	check("rafts of lanterns float on the river and the estuary (%d afloat near the train at the most)" % rafts, rafts >= 3)
	for i in 12000:
		if crane != null or int(fx.sightings_shown) > 0:
			break
		hr.tick(dt)
		if fx.sighting() != null:
			crane = fx.sighting()
	check("a crane stands by the line on the way out, once (%d shown)" % int(fx.sightings_shown),
			crane != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# The short tunnels are not curtains.
	hr.act("jump_km", {"km": (float(spans[5][1]) + 200.0) / 1000.0})
	for i in 60:
		hr.tick(dt)
	check("after the sixth tunnel: still the dusk (stage %d)" % int(fx.stage), int(fx.stage) == 0)
	# The long tunnel: night beyond it, changed in the dark.
	hr.act("jump_km", {"km": (float(spans[6][0]) + 1200.0) / 1000.0})
	var dark_at := -1.0
	var guard := 0.0
	while float(hr.get("_s")) < float(spans[6][1]) + 60.0 and guard < 600.0:
		hr.tick(dt)
		guard += dt
		if int(fx.stage) == 1 and dark_at < 0.0:
			dark_at = float(rail.tunnel_level())
	for i in 20:
		room.host.step(0.5)
	check("beyond the long tunnel: night (stage %d, day %.2f), changed in the tunnel's dark (its level then: %.2f)"
			% [int(fx.stage), float(hr.day_level()), dark_at], int(fx.stage) == 1 and float(hr.day_level()) < 0.3
			and dark_at > 0.9)
	check("a full moon five times its size, the stars out (moon %.2f, size %.1f, stars %.2f)" % [float(sky.params["moon"]),
			float(sky.params["moon_size"]), float(sky.params["stars"])], float(sky.params["moon"]) > 0.7
			and absf(float(sky.params["moon_size"]) - 5.0) < 0.1 and float(sky.params["stars"]) > 0.5
			and sky.get("_moon") != null)
	# The petals: thicker in the show.
	var film_petals := float(weather.params["intensity"])
	room.host.snapshot_override = PAUSED
	for i in 30:
		room.host.step(0.5)
	check("on a pause the petals come down thick (%.2f against %.2f in the film; show %.2f)" % [
			float(weather.params["intensity"]), film_petals, float(fx.show)], float(weather.params["intensity"]) > 0.9
			and film_petals < 0.4 and float(fx.show) > 0.95)
	room.host.snapshot_override = FILM
	for i in 30:
		room.host.step(0.5)
	# The way back: the night stays, all the way down the valley.
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 20.0})
	hr.set("_dir", -1.0)
	for i in 20:
		room.host.step(0.5)
	check("the way back (leg %d) at km 20: still the lanterns' night (stage %d, day %.2f)" % [int(fx.leg), int(fx.stage),
			float(hr.day_level())], int(fx.leg) == 1 and int(fx.stage) == 1 and float(hr.day_level()) < 0.3)
	# Spring morning.
	room.host.set_setting("time_of_day", "morning")
	for i in 20:
		room.host.step(0.5)
	check("Spring morning beyond the tunnel: full day (%.2f), no moon" % float(hr.day_level()),
			float(hr.day_level()) > 0.8 and float(sky.params["moon"]) < 0.1)
	# The stations' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the stations are the blossom line's own (%s)" % [names], names.has("Maplewood") and names.has("Moonslate")
			and not names.has("Betws-y-Coed") and not names.has("Llandudno"))
	check("the map's skin is blossom", str(room.host.system("route_map").params["skin"]) == "blossom")
	check("the trim is blossom", str(room.host.setting("trim")) == "blossom")
	# The sounds.
	for sound: String in ["valley_brook", "spring_birds", "nightingale", "bamboo_wind", "halt_bell"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["nightingale", "bamboo", "halt_bell"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
