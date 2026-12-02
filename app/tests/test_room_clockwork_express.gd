extends "res://tests/env_builder_harness.gd"

## Midnight Clockwork Express (app/environments/clockwork_express.env.json;
## docs/environments/rooms/clockwork_express.md): a night train that never was on the Hope Valley's line. Checked
## here: the document and its budget against the Hope Valley room's own; the profile and every card it names; the
## gaslights' own light; the gaslight evening; the brass stag on the way out; the two long tunnels as curtains (a
## great moon beyond the first, midnight beyond the second, each changed in the dark, kept on the way back); the
## sparks in the show; the cabin's light eased; the two tellings; the stations' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_clockwork_express.gd

const DOC := "res://environments/clockwork_express.env.json"
const BASE := "res://environments/hope_valley.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens", "marsh"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_clockwork_express"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["clockwork"]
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
			cards.size() == 12 and missing.is_empty())
	check("the gas lamps shine with their own light", float(HillRoad.GLOW.get("lamp_gas", 0.0)) > 0.5)
	# The Hope Valley room's own count, to compare (the line is 70 km: its whole-line count is over the limit too).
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
	check("the railway is the room's \"motorway\", on the Hope Valley's line with the clockwork profile",
			hr != null and str(hr.params["route"]) == "hope" and hr.profile() == prof and hr.rail() != null)
	if hr == null or hr.rail() == null:
		return
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured: %s; %d triangles, %d plants, %d trees; the Hope Valley room: %d draws" % [stats, hr.triangles,
			hr.plant_count, hr.tree_count, base_draws])
	check("no more draws than the Hope Valley room's own plus a tenth (%d against %d)" % [int(stats.get("draws", 0)),
			base_draws], int(stats.get("draws", 0)) <= int(float(base_draws) * 1.1))
	var fx: RefCounted = hr.fantasy()
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	var sky: Node = room.host.system("sky")
	var spans: Array = rail.get("_tunnel_spans")
	check("eight tunnels, the fourth and the fifth long (%d)" % spans.size(), spans.size() == 8
			and float(spans[3][1]) - float(spans[3][0]) > 3000.0 and float(spans[4][1]) - float(spans[4][0]) > 3000.0)
	if spans.size() != 8:
		return
	var dt := 1.0 / 30.0
	for i in 60:
		hr.tick(dt)
	check("Gaslight evening (%.2f): stage 0, no moon yet" % float(hr.day_level()), int(fx.stage) == 0
			and float(hr.day_level()) < 0.6 and float(sky.params["moon"]) < 0.1)
	var motes: Node = hr.get("_motes_mmi")
	check("no sparks in the film", motes == null or not motes.visible)
	# The short tunnels are not curtains.
	hr.act("jump_km", {"km": (float(spans[2][1]) + 200.0) / 1000.0})
	for i in 60:
		hr.tick(dt)
	check("after the third tunnel: still the evening (stage %d)" % int(fx.stage), int(fx.stage) == 0)
	# The first long tunnel: a great moon beyond it, changed in the dark.
	hr.act("jump_km", {"km": (float(spans[3][0]) + 3000.0) / 1000.0})
	var dark_at := -1.0
	var guard := 0.0
	while float(hr.get("_s")) < float(spans[3][1]) + 60.0 and guard < 900.0:
		hr.tick(dt)
		guard += dt
		if int(fx.stage) == 1 and dark_at < 0.0:
			dark_at = float(rail.tunnel_level())
	for i in 20:
		room.host.step(0.5)
	check("beyond the first long tunnel: moonrise (stage %d, day %.2f), changed in the tunnel's dark (its level then: %.2f)"
			% [int(fx.stage), float(hr.day_level()), dark_at], int(fx.stage) == 1 and float(hr.day_level()) < 0.3
			and dark_at > 0.9)
	check("a full moon nine times its size (moon %.2f, size %.1f)" % [float(sky.params["moon"]),
			float(sky.params["moon_size"])], float(sky.params["moon"]) > 0.7
			and absf(float(sky.params["moon_size"]) - 9.0) < 0.1 and sky.get("_moon") != null)
	# The brass stag, once, on the way out; the cabin's light eased.
	var fastest := 0.0
	var last := float(fx.light_level)
	var stag: Variant = null
	for i in 30000:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if fx.sighting() != null:
			stag = fx.sighting()
			break
		if float(hr.get("_s")) > float(spans[4][0]) - 400.0:
			break
	check("a brass stag stands by the line on the way out, once (%d shown)" % int(fx.sightings_shown),
			stag != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# The sparks: in the show.
	room.host.snapshot_override = PAUSED
	for i in 30:
		room.host.step(0.5)
	motes = hr.get("_motes_mmi")
	check("on a pause the sparks rise (show %.2f)" % float(fx.show), motes != null and motes.visible
			and float(fx.show) > 0.95)
	room.host.snapshot_override = FILM
	for i in 30:
		room.host.step(0.5)
	# The second long tunnel: midnight.
	hr.act("jump_km", {"km": (float(spans[4][0]) + 2000.0) / 1000.0})
	guard = 0.0
	while float(hr.get("_s")) < float(spans[4][1]) + 60.0 and guard < 900.0:
		hr.tick(dt)
		guard += dt
	for i in 20:
		room.host.step(0.5)
	check("beyond the second long tunnel: midnight (stage %d), the stars thick (%.2f), the moon six times its size (%.1f)"
			% [int(fx.stage), float(sky.params["stars"]), float(sky.params["moon_size"])], int(fx.stage) == 2
			and float(sky.params["stars"]) > 0.9 and absf(float(sky.params["moon_size"]) - 6.0) < 0.1)
	# The way back: midnight stays.
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 20.0})
	hr.set("_dir", -1.0)
	for i in 20:
		room.host.step(0.5)
	check("the way back (leg %d) at km 20: still midnight (stage %d)" % [int(fx.leg), int(fx.stage)],
			int(fx.leg) == 1 and int(fx.stage) == 2)
	# The small hours.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("The small hours beyond the second tunnel: first light (afterglow %.2f), the moon low" % float(
			sky.params["afterglow"]), float(sky.params["afterglow"]) > 0.3 and float(sky.params["moon"]) > 0.3)
	# The stations' names.
	var names: Array[String] = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the stations are the express's own (%s)" % [names], names.has("Brasswick") and names.has("Midnight Terminus")
			and not names.has("Sheffield") and not names.has("Stockport") and not names.has("Edale"))
	check("the map's skin is ember", str(room.host.system("route_map").params["skin"]) == "ember")
	check("the trim is brass", str(room.host.setting("trim")) == "brass")
	# The sounds.
	for sound: String in ["clock_tick", "tower_chime", "night_crickets"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["clock", "chime"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)
