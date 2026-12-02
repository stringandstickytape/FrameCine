extends "res://tests/env_builder_harness.gd"

## Cloud-Sea Sky Railway (app/environments/cloud_sea.env.json; docs/environments/rooms/cloud_sea.md): a railway that
## never was on the Settle and Carlisle's line. Checked here: the document and its budget; the profile and every
## card it names; the journey's stages (under the cloud south of Blea Moor tunnel, above it north of it, the change
## in the tunnel's dark; from the third leg, above it both ways); the sea of cloud's height (a lid over the line, a
## sea under it) and the spectre's levels; the weather under the cloud; the sun in the cabin out of the tunnel; the
## whale in the cloud on the way back; the two tellings; the stations' names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_cloud_sea.gd

const DOC := "res://environments/cloud_sea.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens"]


func run_tests() -> void:
	test_name = "test_room_cloud_sea"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var prof: Dictionary = Profiles.ALL["cloudsea"]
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
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	var hr: Node = room.host.system("motorway")
	check("the railway is the room's \"motorway\", on the Settle line with the cloud sea's profile",
			hr != null and str(hr.params["route"]) == "settle" and hr.profile() == prof and hr.rail() != null)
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
	var blea: Array = spans[1]
	check("Blea Moor tunnel is the line's second, over 2 km (%.0f m)" % (float(blea[1]) - float(blea[0])),
			spans.size() == 3 and float(blea[1]) - float(blea[0]) > 2000.0)
	var dt := 1.0 / 30.0
	# Under the cloud at the start: a lid over the line, a drizzle, no sun's disc.
	for i in 600:
		hr.tick(dt)
	var line_y := float(hr.get("_py")[int(float(hr.get("_s")) / 5.0)])
	check("at Lowmere the journey is under the cloud: stage 0, a lid %.0f m over the line" % (float(fx.deck_y) - line_y),
			int(fx.stage) == 0 and not bool(fx.deck_sea) and float(fx.deck_y) - line_y > 80.0)
	check("a drizzle falls (%.2f), the land is wet (%.2f), no spectre" % [float(hr.rain_level()), float(hr.wet_level())],
			float(hr.rain_level()) > 0.2 and float(hr.rain_level()) < 0.45 and float(hr.wet_level()) > 0.5
			and float(fx.spectre) == 0.0)
	check("no sun's disc under the cloud", float(room.host.system("sky").params["sun_disc"]) < 0.01)
	var grey_light := float(fx.light_level)
	# Into the tunnel: the stage changes at its middle, in the dark.
	hr.act("jump_km", {"km": (float(blea[0]) + 200.0) / 1000.0})
	for i in 30:
		hr.tick(dt)
	check("in the tunnel's south half: still stage 0, in the dark (%.2f)" % float(rail.tunnel_level()),
			int(fx.stage) == 0 and float(rail.tunnel_level()) > 0.95)
	var mid := (float(blea[0]) + float(blea[1])) * 0.5
	hr.act("jump_km", {"km": (mid - 30.0) / 1000.0})
	var changed_dark := -1.0
	var top_light := 0.0
	var fastest := 0.0
	var last := float(fx.light_level)
	var out_at := -1.0
	var t := 0.0
	while t < 240.0:
		hr.tick(dt)
		t += dt
		if changed_dark < 0.0 and int(fx.stage) == 1:
			changed_dark = float(rail.tunnel_level())
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		if float(rail.tunnel_level()) < 0.02 and out_at < 0.0 and int(fx.stage) == 1:
			out_at = t
		if out_at >= 0.0:
			top_light = maxf(top_light, l)
			if t - out_at > 40.0:
				break
	check("the stage changes in the dark (the tunnel's level then: %.2f)" % changed_dark, changed_dark > 0.95)
	line_y = float(hr.get("_py")[int(float(hr.get("_s")) / 5.0)])
	check("out of the tunnel the journey is above the cloud: a sea %.0f m under the line" % (line_y - float(fx.deck_y)),
			int(fx.stage) == 1 and bool(fx.deck_sea) and line_y - float(fx.deck_y) >= 25.9
			and float(fx.deck_y) <= 320.01)
	check("the drizzle has stopped (%.2f) and the sun's disc is back" % float(hr.rain_level()),
			float(hr.rain_level()) < 0.02 and float(room.host.system("sky").params["sun_disc"]) > 0.5)
	print("  the light in the cabin: %.2f under the cloud, up to %.2f in the 40 s after the tunnel, at most %.2f a second" % [
			grey_light, top_light, fastest])
	check("the sun floods the cabin out of the tunnel (%.2f against %.2f under the cloud)" % [top_light, grey_light],
			top_light > 0.5 and top_light > grey_light + 0.3)
	check("eased: never faster than 0.75 of its range a second (%.2f)" % fastest, fastest < 0.75)
	# How much of the way above the cloud the sun is on the train (the fells to the east hide it for stretches).
	var lit_t := 0.0
	var all_t := 0.0
	hr.act("jump_km", {"km": (float(blea[1]) + 100.0) / 1000.0})
	while float(hr.get("_s")) < float(spans[2][0]) - 100.0 and all_t < 600.0:
		hr.tick(dt)
		all_t += dt
		if float(fx.sun_reach) > 0.5:
			lit_t += dt
	print("  Blea Moor to Rise Hill: the sun on the train %.0f %% of %.0f s" % [100.0 * lit_t / maxf(all_t, 1.0), all_t])
	check("the sun is on the train for a good part of the way above the cloud (%.0f %%)" % (100.0 * lit_t / maxf(all_t, 1.0)),
			lit_t / maxf(all_t, 1.0) > 0.3)
	# A place in the sun for the spectre's levels.
	hr.act("jump_km", {"km": (float(blea[1]) + 100.0) / 1000.0})
	for i in 9000:
		hr.tick(dt)
		if float(fx.sun_reach) > 0.9:
			break
	# The spectre: at its share in the film, full on a pause.
	room.host.snapshot_override = {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
	for i in 30:
		room.host.step(0.5)
	var in_film := float(fx.spectre)
	room.host.snapshot_override = {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}
	for i in 30:
		room.host.step(0.5)
	var sun_on := float(fx.sun_reach)
	check("the spectre: %.2f in the film, %.2f on a pause, with the sun on the train (%.2f)" % [in_film, float(fx.spectre), sun_on],
			sun_on > 0.5 and absf(in_film - 0.6 * sun_on) < 0.03 and absf(float(fx.spectre) - sun_on) < 0.03)
	check("the sun is on the right of a train going north (the spectre is out of the left window)",
			_sun_side(hr) > 0.3)
	room.host.snapshot_override = {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
	# The way back: the whale's back in the cloud, once; then down through the tunnel into the grey.
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 32.0})
	hr.set("_dir", -1.0)
	var whale: Variant = null
	for i in 20000:
		hr.tick(dt)
		if fx.sighting() != null:
			whale = fx.sighting()
			break
		if int(fx.stage) == 0:
			break
	check("a whale's back stands in the cloud on the way back (leg %d)" % int(fx.leg), whale != null and int(fx.leg) == 1)
	if whale != null:
		var w: Vector3 = whale
		var off := Vector2(w.x - float(hr.get("_px")[int(float(fx.get("_sight_at")) / 5.0)]),
				w.z - float(hr.get("_pz")[int(float(fx.get("_sight_at")) / 5.0)])).length()
		check("far off (%.0f m), where the land is under the cloud (%.0f m under)" % [off, float(fx.deck_y) - float(hr.ground(w.x, w.z))],
				off > 300.0 and off < 1050.0 and float(hr.ground(w.x, w.z)) < float(fx.deck_y) - 9.9)
	hr.act("jump_km", {"km": (float(blea[0]) - 300.0) / 1000.0})
	hr.set("_dir", -1.0)
	for i in 900:
		hr.tick(dt)
	check("south of the tunnel on the way back: under the cloud again, the drizzle back (%.2f)" % float(hr.rain_level()),
			int(fx.stage) == 0 and not bool(fx.deck_sea) and float(hr.rain_level()) > 0.2)
	# From the third leg: once above, the journey stays above; the cloud goes down under the line with it.
	fx.turned()
	check("the third leg (leg %d)" % int(fx.leg), int(fx.leg) == 2)
	hr.set("_dir", 1.0)
	hr.act("jump_km", {"km": (float(blea[1]) + 300.0) / 1000.0})
	for i in 60:
		hr.tick(dt)
	check("north of the tunnel on the third leg: above", int(fx.stage) == 1)
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 12.0})
	hr.set("_dir", -1.0)
	for i in 900:
		hr.tick(dt)
	line_y = float(hr.get("_py")[int(float(hr.get("_s")) / 5.0)])
	check("the fourth leg south of the tunnel: still above, no drizzle (%.2f), the cloud %.0f m under the line" % [
			float(hr.rain_level()), line_y - float(fx.deck_y)],
			int(fx.stage) == 1 and float(hr.rain_level()) < 0.02 and absf(line_y - float(fx.deck_y) - 26.0) < 3.0)
	# Moonrise: night, a great moon, no sun's disc, the cloud lit by it.
	room.host.set_setting("time_of_day", "night")
	for i in 20:
		room.host.step(0.5)
	check("Moonrise: night (%.2f), a moon five times its size, the stars out" % float(hr.day_level()),
			float(hr.day_level()) < 0.3 and float(room.host.system("sky").params["moon_size"]) > 4.5
			and float(room.host.system("sky").params["sun_disc"]) < 0.01
			and float(room.host.system("sky").params["stars"]) > 0.5)
	# The stations' names.
	var names: Array = (rail.stations as Array).map(func(st: Array) -> String: return str(st[0]))
	check("the stations carry the sky railway's names %s" % [names],
			names == ["Lowmere", "Greywater", "Rainhead", "Skyreach", "Sunhaven"])
	check("the map's skin is frost", str(room.host.system("route_map").params["skin"]) == "frost")
	# The sounds.
	var w2 := EnvSynth.stream("wind_chimes")
	check("the wind chimes' recording reads", w2 != null and w2.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) == "chimes":
			check("the chimes are not heard over the film (%.0f dB in it)" % float(sysd["params"]["film_db"]),
					float(sysd["params"]["film_db"]) <= -30.0)
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) == "cloud_wind":
			check("the cloud's wind follows the stage", EnvDoc.is_binding(sysd["params"]["level"])
					and str(sysd["params"]["level"]["bind"]) == "journey.stage")
	done(room)


## The sun's place by the train: over 0, on the right of the way it goes.
static func _sun_side(hr: Node) -> float:
	var i := int(float(hr.get("_s")) / 5.0)
	var hd := float(hr.get("_heading")[i])
	var right := Vector3(cos(hd), 0.0, sin(hd)) * float(hr.get("_dir"))
	return right.dot(hr.get("_sun_abs") as Vector3)
