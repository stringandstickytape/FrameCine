extends "res://tests/env_builder_harness.gd"

## Sky-Whale Canyon (app/environments/sky_whale_canyon.env.json; docs/environments/rooms/sky_whale_canyon.md): a
## train that never was through a high green gorge country, on the Settle and Carlisle line. Checked here: the
## document and its budget against the Settle and Carlisle room's own; the profile and every card it names; the
## golden evening; Blea Moor tunnel as a curtain (violet twilight beyond it, changed in the dark, kept on the way
## back); the whale in the air beyond it, once; the seeds in the show; the cabin's light eased; the goat on the way
## back; Misty dawn; the stations' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_sky_whale_canyon.gd

const DOC := "res://environments/sky_whale_canyon.env.json"
const BASE := "res://environments/settle_carlisle.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens", "marsh"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_sky_whale_canyon"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["skywhale"]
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
			cards.size() == 9 and missing.is_empty())
	check("the whale and the shrines' lamps shine", float(HillRoad.GLOW.get("gorge_whale", 0.0)) > 0.5
			and float(HillRoad.GLOW.get("cliff_shrine", 0.0)) > 0.3)
	# The Settle and Carlisle room's own count, to compare (the line is 70 km: its whole-line count is over the limit too).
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
	check("the railway is the room's \"motorway\", on the Settle and Carlisle line with the skywhale profile",
			hr != null and str(hr.params["route"]) == "settle" and hr.profile() == prof and hr.rail() != null)
	if hr == null or hr.rail() == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured: %s; %d triangles, %d plants, %d trees; the Settle and Carlisle room: %d draws" % [stats, hr.triangles,
			hr.plant_count, hr.tree_count, base_draws])
	check("no more draws than the Settle and Carlisle room's own plus a tenth (%d against %d)" % [int(stats.get("draws", 0)),
			base_draws], int(stats.get("draws", 0)) <= int(float(base_draws) * 1.1))
	var fx: RefCounted = hr.fantasy()
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	var sky: Node = room.host.system("sky")
	var spans: Array = rail.get("_tunnel_spans")
	check("the line has its tunnels, the second long (%d)" % spans.size(), spans.size() >= 2
			and float(spans[1][1]) - float(spans[1][0]) > 1500.0)
	if spans.size() < 2:
		return
	var dt := 1.0 / 30.0
	for i in 60:
		hr.tick(dt)
	for i in 20:
		room.host.step(0.5)
	check("Golden evening (%.2f): stage 0, day, no stars" % float(hr.day_level()), int(fx.stage) == 0
			and float(hr.day_level()) > 0.5 and float(sky.params["stars"]) < 0.05)
	var motes: Node = hr.get("_motes_mmi")
	check("no seeds in the film", motes == null or not motes.visible)
	check("no whale before the tunnel", fx.sighting() == null and int(fx.sightings_shown) == 0)
	# Blea Moor tunnel: violet twilight beyond it, changed in the dark.
	hr.act("jump_km", {"km": (float(spans[1][0]) + (float(spans[1][1]) - float(spans[1][0])) * 0.5) / 1000.0})
	var dark_at := -1.0
	var guard := 0.0
	while float(hr.get("_s")) < float(spans[1][1]) + 60.0 and guard < 900.0:
		hr.tick(dt)
		guard += dt
		if int(fx.stage) == 1 and dark_at < 0.0:
			dark_at = float(rail.tunnel_level())
	for i in 20:
		room.host.step(0.5)
	check("beyond Blea Moor tunnel: violet twilight (stage %d, stars %.2f), changed in the tunnel's dark (its level then: %.2f)"
			% [int(fx.stage), float(sky.params["stars"]), dark_at], int(fx.stage) == 1
			and float(sky.params["stars"]) > 0.3 and dark_at > 0.9)
	# The whale, once, on the way out; the cabin's light eased.
	var fastest := 0.0
	var last := float(fx.light_level)
	var whale: Variant = null
	for i in 40000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			whale = fx.sighting()
			break
	check("a great whale hangs in the air beyond the tunnel on the way out, once (%d shown)" % int(fx.sightings_shown),
			whale != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	var sp: Vector3 = fx.get("_sight_pos")
	var drop: float = float(hr.ground(hr.get("_px")[int(float(fx.get("_sight_at")) / float(hr.get("_step")))],
			hr.get("_pz")[int(float(fx.get("_sight_at")) / float(hr.get("_step")))])) - sp.y
	print("  the whale's place is %.1f m below the land at the line" % drop)
	check("the whale hangs over the low side: the land at its place is below the line (%.1f m)" % drop, drop > 2.0)
	room.host.snapshot_override = PAUSED
	for i in 30:
		room.host.step(0.5)
	motes = hr.get("_motes_mmi")
	check("on a pause seeds drift in the light (show %.2f)" % float(fx.show), motes != null and motes.visible
			and float(fx.show) > 0.95)
	room.host.snapshot_override = FILM
	for i in 30:
		room.host.step(0.5)
	# The way back: twilight stays.
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 8.0})
	hr.set("_dir", -1.0)
	for i in 20:
		room.host.step(0.5)
	check("the way back (leg %d) at km 8: still twilight (stage %d)" % [int(fx.leg), int(fx.stage)],
			int(fx.leg) == 1 and int(fx.stage) == 1)
	room.host.set_setting("time_of_day", "morning")
	for i in 20:
		room.host.step(0.5)
	check("Misty dawn beyond the tunnel: a clear morning (%.2f), no stars" % float(hr.day_level()),
			float(hr.day_level()) > 0.7 and float(sky.params["stars"]) < 0.05)
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the stations are the canyon's own (%s)" % [names], names.has("Mossgate") and names.has("High Shrine")
			and names.has("Whale Watch") and not names.has("Settle") and not names.has("Ribblehead")
			and not names.has("Garsdale"))
	check("the map's skin is parchment", str(room.host.system("route_map").params["skin"]) == "parchment")
	check("the trim is gentian", str(room.host.setting("trim")) == "gentian")
	for sound: String in ["mountain_wind", "whale_song", "wind_chimes"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["whale", "chimes"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
