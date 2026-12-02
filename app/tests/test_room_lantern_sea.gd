extends "res://tests/env_builder_harness.gd"

## Lantern Sea Express (app/environments/lantern_sea.env.json; docs/environments/rooms/lantern_sea.md): a night train
## that never was on the sea wall's line. Checked here: the document and its budget; the profile and every card it
## names; lanterns standing in the sea; the wave that lights them (ahead on the way out, behind on the way back,
## all lit from the third leg); the sea's own light, richer after the first, third and fifth tunnels, changed in the
## dark; the ship on the way out; the cabin's light eased; the sky lanterns in the show only; the two tellings; the
## stations' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_lantern_sea.gd

const DOC := "res://environments/lantern_sea.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens", "marsh"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
const PAUSED := {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_room_lantern_sea"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["lanternsea"]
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
	check("every card of the profile is known and packed (%d cards; missing %s)" % [cards.size(), missing], missing.is_empty())
	for key: String in ["lantern_post", "lantern_boat", "lantern_raft", "lantern_stone", "lantern_ship", "tree_pine_lantern"]:
		check("%s shines with its own light" % key, float(HillRoad.GLOW.get(key, 0.0)) > 0.5)
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	check("the railway is the room's \"motorway\", on the sea wall's line with the lantern sea's profile",
			hr != null and str(hr.params["route"]) == "dawlish" and hr.profile() == prof and hr.rail() != null)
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
	var spans: Array = rail.get("_tunnel_spans")
	check("five tunnels through the headlands (%d)" % spans.size(), spans.size() == 5)
	if spans.size() != 5:
		return
	var dt := 1.0 / 30.0
	# Night; at the start no wave, the lanterns dim, the sea dark.
	check("night (%.2f), no sun's disc" % float(hr.day_level()), float(hr.day_level()) < 0.3
			and float(room.host.system("sky").params["sun_disc"]) < 0.01)
	check("Festival night: a full moon six times its size", float(room.host.system("sky").params["moon_size"]) > 5.5
			and float(room.host.system("sky").params["moon"]) > 0.5)
	for i in 30:
		hr.tick(dt)
	var g := _stage(fx)
	check("at Emberquay: stage 0, the sea dark (%.2f), the lanterns wait for the wave (mode %.0f, %.2f unlit)" % [g.w, g.y, g.z],
			int(fx.stage) == 0 and g.w < 0.01 and g.y == 1.0 and g.z < 0.1)
	# Away from the station: the wave runs ahead.
	var t := 0.0
	var lead := 0.0
	var fastest := 0.0
	var last := float(fx.light_level)
	while t < 150.0:
		hr.tick(dt)
		t += dt
		lead = maxf(lead, (float(fx.wave_front) - float(hr.get("_s"))) * float(hr.get("_dir")))
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
	check("the wave of light sets out and runs ahead of the train (up to %.0f m, level %.2f)" % [lead, float(fx.wave_level)],
			lead > 300.0 and lead <= 900.5 and float(fx.wave_level) > 0.95)
	check("the cabin's light is eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# The tunnels: the sea's light after the first, the third and the fifth, each changed in the dark.
	var want := [0.42, 0.42, 0.7, 0.7, 1.0]
	var stages := [1, 1, 2, 2, 3]
	var list: Array = prof["stages"]["list"]
	var ship: Variant = null
	hr.act("jump_km", {"km": (float(spans[0][0]) - 1500.0) / 1000.0})
	for k in 5:
		var sp: Array = spans[k]
		var before := int(fx.stage)
		var dark_at := -1.0
		var guard := 0.0
		while float(hr.get("_s")) < float(sp[1]) + 30.0 and guard < 400.0:
			hr.tick(dt)
			guard += dt
			if int(fx.stage) != before and dark_at < 0.0:
				dark_at = float(rail.tunnel_level())
			if ship == null and fx.sighting() != null:
				ship = fx.sighting()
		check("after tunnel %d (%.0f m): stage %d, its sea's light %.2f" % [k + 1, float(sp[1]) - float(sp[0]), int(fx.stage),
				float(list[int(fx.stage)]["sea_light"])],
				int(fx.stage) == int(stages[k]) and absf(float(list[int(fx.stage)]["sea_light"]) - float(want[k])) < 0.01)
		if int(stages[k]) != before:
			check("  changed in the tunnel's dark (its level then: %.2f)" % dark_at, dark_at > 0.9)
	for i in 300:
		hr.tick(dt)
	g = _stage(fx)
	check("west of the tunnels the whole sea is alight (%.2f)" % g.w, g.w > 0.97)
	# By the sea wall: lanterns in the sea.
	hr.plant_all_now()
	check("by the sea wall lanterns stand in the sea (%d things planted in it)" % int(hr.sea_specimens), int(hr.sea_specimens) > 40)
	# The ship: once, on the way out, in the sea.
	for i in 6000:
		if ship != null or int(fx.sightings_shown) > 0:
			break
		hr.tick(dt)
		if fx.sighting() != null:
			ship = fx.sighting()
	check("a lantern-hung ship stands off shore on the way out, once (%d shown)" % int(fx.sightings_shown),
			ship != null and int(fx.leg) == 0 and int(fx.sightings_shown) == 1)
	if ship != null:
		var w: Vector3 = ship
		check("in the sea (the ground there %.1f m, the sea %.1f m)" % [float(hr.ground(w.x, w.z)), float(hr.get("_sea"))],
				float(hr.ground(w.x, w.z)) < float(hr.get("_sea")))
	# The sky lanterns: in the show, not in the film.
	for i in 20:
		room.host.step(0.5)
	var motes: Node = hr.get("_motes_mmi")
	check("no sky lanterns in the film", motes != null and not motes.visible)
	room.host.snapshot_override = PAUSED
	for i in 20:
		room.host.step(0.5)
	check("sky lanterns rise on a pause (show %.2f)" % float(fx.show), motes != null and motes.visible and float(fx.show) > 0.95)
	room.host.snapshot_override = FILM
	# The way back: the lanterns go out behind the train; the sea stays alight till the tunnels.
	fx.turned()
	hr.set("_dir", -1.0)
	for i in 60:
		hr.tick(dt)
	g = _stage(fx)
	check("the way back (leg %d): the lanterns go out behind the train (mode %.0f)" % [int(fx.leg), g.y], int(fx.leg) == 1 and g.y == 2.0)
	hr.act("jump_km", {"km": (float(spans[0][0]) - 600.0) / 1000.0})
	hr.set("_dir", -1.0)
	for i in 300:
		hr.tick(dt)
	g = _stage(fx)
	check("east of the tunnels on the way back: the sea stays alight (stage %d, %.2f)" % [int(fx.stage), g.w],
			int(fx.stage) == 3 and g.w > 0.97)
	# From the third leg: every lantern lit, the sea alight all the way.
	fx.turned()
	hr.set("_dir", 1.0)
	hr.act("jump_km", {"km": 26.0})
	for i in 200:
		hr.tick(dt)
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 10.0})
	hr.set("_dir", -1.0)
	for i in 300:
		hr.tick(dt)
	g = _stage(fx)
	check("the fourth leg, east of the tunnels: every lantern lit (mode %.0f), the sea alight (%.2f)" % [g.y, g.w],
			int(fx.leg) == 3 and g.y == 0.0 and g.w > 0.97)
	# New moon.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("New moon: no moon, the stars and the Milky Way", float(room.host.system("sky").params["moon"]) < 0.01
			and float(room.host.system("sky").params["stars"]) > 0.9 and float(room.host.system("sky").params["milky_way"]) > 0.8)
	# The stations' names.
	var names: Array = (rail.stations as Array).map(func(st: Array) -> String: return str(st[0]))
	check("the stations carry the lantern sea's names %s" % [names],
			names == ["Emberquay", "Candlewick Halt", "Marshlight Halt", "Starwater", "Glimmer Sands", "Lanternmouth",
			"Tidelight", "Moonhaven"])
	check("the map's skin is night", str(room.host.system("route_map").params["skin"]) == "night")
	check("the trim is midnight", str(room.host.setting("trim")) == "midnight")
	# The sounds.
	for sound: String in ["sea_wall_waves", "harbour_lap", "halt_bell"]:
		var st := EnvSynth.stream(sound)
		check("the recording %s reads" % sound, EnvSynth.RECORDED.has(sound) and st != null and st.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["lap", "halt_bell", "chimes"]:
			check("%s is not heard over the film (%.0f dB in it)" % [str(sysd["id"]), float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	done(room)


## What the shaders have of the stage (`hill_stage`): the stage eased, the wave's mode, the unlit glow, the sea's light.
static func _stage(fx: RefCounted) -> Vector4:
	return Vector4(float(fx.stage_eased), float(fx.wave_mode), float((fx.prof["wave"] as Dictionary).get("unlit", 0.0)),
			float(fx.sea_light))
