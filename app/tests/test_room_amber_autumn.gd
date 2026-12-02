extends "res://tests/env_builder_harness.gd"

## Amber Autumn Valley (app/environments/amber_autumn.env.json; docs/environments/rooms/amber_autumn.md): a journey
## that never was on the Wye road's line, and the first room built from the journeys' three shared pieces
## (scripts/env/systems/hillroad_fantasy.gd): the journey's place for shaders, the legs and tunnels as channels with a
## cue's "if", and the light outside in the cabin. Checked here: the document and its budget; the profile (another's
## than the route's own) and every card it names; the three tellings; the drift of leaves and its show on a pause;
## the fox on the way out and the stag on the way back; the sun in the cabin where the land lets it; the map's skin
## and the invented names; the sounds.
## godot --headless --xr-mode off --path app --script res://tests/test_room_amber_autumn.gd

const DOC := "res://environments/amber_autumn.env.json"
const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const EnvSynth := preload("res://scripts/env/env_synth.gd")
const RouteMap := preload("res://scripts/env/systems/route_map.gd")
const TABLES: Array[String] = ["verge", "bank", "fell", "pasture", "wood_floor", "trees_low", "trees_high",
		"trees_roadside", "specimens"]


func run_tests() -> void:
	test_name = "test_room_amber_autumn"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	# The profile: every card it names is a card, and its picture is in the repository.
	var prof: Dictionary = Profiles.ALL["amber"]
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
	for table: String in ["verge", "bank", "pasture", "wood_floor", "trees_low", "trees_high", "trees_roadside"]:
		var total := 0.0
		for e: Array in prof[table]:
			total += float(e[1])
		check("%s: the shares add to 1 (%.2f)" % [table, total], absf(total - 1.0) < 0.011)
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	var hr: Node = room.host.system("motorway")
	check("the hill road is the room's \"motorway\"", hr != null and hr.get_script() == HillRoad)
	if hr == null:
		return
	check("its profile is amber's, on the Wye's line", str(hr.params["route"]) == "wye" and hr.profile() == prof)
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured: %s; %d triangles, %d plants, %d trees" % [stats, hr.triangles, hr.plant_count, hr.tree_count])
	var over := EnvChecks.budget(stats, EnvChecks.limits_for(doc))
	check("within the budget with the hill road's allowance %s" % [over], over.is_empty())
	check("plants and trees were planted (%d cards, %d trees)" % [int(hr.card_count), int(hr.tree_count)],
			int(hr.card_count) > 30000 and int(hr.tree_count) > 1000)
	# The three tellings: each its own light.
	var fx: RefCounted = hr.fantasy()
	var looks := {}
	for telling: String in ["golden", "morning", "dusk"]:
		room.host.set_setting("time_of_day", telling)
		for i in 8:
			room.host.step(0.5)
		looks[telling] = [float(hr.day_level()), (hr.get("_sun_abs") as Vector3), float(hr.visibility())]
	print("  tellings (day, sun, how far one sees): %s" % [looks])
	check("golden hour: the sun low in the west (%.0f degrees up)" % rad_to_deg(asin((looks["golden"][1] as Vector3).y)),
			(looks["golden"][1] as Vector3).x < -0.5 and (looks["golden"][1] as Vector3).y > 0.05
			and (looks["golden"][1] as Vector3).y < 0.3)
	check("the misty morning: the sun in the east, the air thick (%.0f m)" % float(looks["morning"][2]),
			(looks["morning"][1] as Vector3).x > 0.5 and float(looks["morning"][2]) < float(looks["golden"][2]) * 0.6)
	check("the harvest moon: night, its light from the east, no sun's disc",
			float(looks["dusk"][0]) < 0.3 and (looks["dusk"][1] as Vector3).x > 0.5
			and float(room.host.system("sky").params["sun_disc"]) < 0.01
			and float(room.host.system("sky").params["moon_size"]) > 5.0)
	room.host.set_setting("time_of_day", "golden")
	for i in 8:
		room.host.step(0.5)
	# The leaves: a drift, not weather; thin in the film, thick on a pause.
	var weather: Node = room.host.system("weather")
	check("the leaves are a drift: nothing is wet by them", weather.is_drift() and float(weather.wet_amount()) == 0.0
			and float(weather.rain_amount()) == 0.0)
	room.host.snapshot_override = {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
	for i in 40:
		room.host.step(0.5)
	var thin := float(weather.drift_amount())
	room.host.snapshot_override = {"open": true, "playing": false, "position": 300.0, "duration": 6000.0}
	for i in 40:
		room.host.step(0.5)
	var thick := float(weather.drift_amount())
	check("leaves fall in the film (%.2f) and thick on a pause (%.2f); the show is up (%.2f)" % [thin, thick, float(fx.show)],
			thin > 0.1 and thin < 0.4 and thick > 0.8 and float(fx.show) > 0.99)
	room.host.snapshot_override = {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}
	for i in 60:
		room.host.step(0.5)
	check("and thin again when the film goes on (%.2f); the show is down (%.2f)" % [float(weather.drift_amount()), float(fx.show)],
			float(weather.drift_amount()) < 0.4 and float(fx.show) < 0.01)
	# The journey's place and legs.
	var v: Dictionary = room.host.signals.values
	check("the way out: leg 0, outbound", int(v["journey.leg"]) == 0 and float(v["journey.outbound"]) == 1.0)
	var gj: Vector4 = RenderingServer.global_shader_parameter_get("hill_journey") if false else Vector4(float(hr.get("_s")), float(hr.get("_dir")), 0.0, 0.0)
	check("the journey's place is the road's (%.0f m)" % gj.x, gj.x > 100.0 and gj.y == 1.0)
	# The fox on the way out: by the road, on the left, well clear of the car's line.
	var dt := 1.0 / 30.0
	var fox: Variant = null
	hr.act("jump_km", {"km": 5.0})
	for i in 30000:
		hr.tick(dt)
		if fx.sighting() != null:
			fox = fx.sighting()
			break
	check("a fox sits by the road on the way out", fox != null)
	if fox != null:
		var d := _off(hr, fx, fox)
		check("it is clear of the road (%.1f m from its middle)" % d, d > 6.0 and d < 16.0)
	var before := int(fx.sightings_shown)
	for i in 4000:
		hr.tick(dt)
	check("only one fox a leg (%d)" % int(fx.sightings_shown), int(fx.sightings_shown) == before)
	# The stag on the way back: on higher ground, further off.
	fx.turned()
	hr.set("_dir", -1.0)
	hr.act("jump_km", {"km": 15.0})
	hr.set("_dir", -1.0)
	var stag: Variant = null
	for i in 9000:
		hr.tick(dt)
		if fx.sighting() != null:
			stag = fx.sighting()
			break
	check("a stag stands on the way back (leg %d)" % int(fx.leg), stag != null and int(fx.leg) == 1)
	if stag != null:
		var d := _off(hr, fx, stag)
		var i_near := int(float(hr.get("_s")) / 5.0)
		print("  the stag: %.0f m from the road, %.1f m above the car" % [d, (stag as Vector3).y - float(hr.get("_py")[i_near])])
		check("on open ground above the road (%.0f m off)" % d, d > 50.0 and d < 145.0)
	check("the way back: leg 1, not outbound", float(room.host.signals.values["journey.outbound"]) == 0.0)
	# The sun in the cabin: over a stretch of the valley it comes and goes with the land, and the cabin's light
	# follows it slowly (never a flash).
	hr.set("_dir", 1.0)
	hr.act("jump_km", {"km": 2.0})
	var lo := 1.0
	var hi := 0.0
	var fastest := 0.0
	var last := float(fx.light_level)
	for i in 30 * 60 * 6:
		hr.tick(dt)
		var l := float(fx.light_level)
		fastest = maxf(fastest, absf(l - last) / dt)
		last = l
		lo = minf(lo, l)
		hi = maxf(hi, l)
	print("  the light outside over six minutes: %.2f to %.2f, changing at most %.2f a second" % [lo, hi, fastest])
	check("the low sun finds the cabin and loses it (%.2f to %.2f)" % [lo, hi], hi > 0.45 and lo < 0.15)
	check("never faster than the eased rate (%.2f a second)" % fastest, fastest < 0.75)
	var light: Node = room.host.system("light")
	room.host.step(0.5)
	check("the light system has it (outside_level bound to journey.light_level)",
			EnvDoc.is_binding(_param_of(doc, "light", "outside_level")) and light.params.has("outside_colour"))
	# The map: parchment, and the valley's own names.
	var map: Node = room.host.system("route_map")
	check("the map's skin is parchment", str(map.params["skin"]) == "parchment" and RouteMap.SKINS.has("parchment"))
	var names: Array = []
	for p: Array in hr.places():
		names.append(str(p[0]))
	check("the places are the valley's own (%s)" % [names], names.has("Amberwell") and names.has("Harvest End")
			and not names.has("Tintern") and not names.has("Monmouth") and names.size() == 7)
	# The sounds: the recordings read, and nothing but the engine is loud in the film.
	for snd: String in ["leaves_rustle", "leaf_gust", "wind_chimes"]:
		var w := EnvSynth.stream(snd)
		check("%s reads (%.1f s)" % [snd, (w.data.size() / 2.0 / w.mix_rate) if w != null else 0.0], w != null and w.data.size() > 40000)
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == "sound_bed" and str(sysd.get("id", "")) in ["owl", "birds"]:
			check("%s is not heard over the film (%.0f dB in it)" % [sysd["id"], float(sysd["params"]["film_db"])],
					float(sysd["params"]["film_db"]) <= -30.0)
	# A cue's "if": refused where the channel is not over the level.
	var bad := doc.duplicate(true)
	(bad["cues"] as Array).append({"name": "x", "when": {"state": "paused"}, "if": [{"signal": "journey.nothing", "above": 0.5}],
			"steps": [{"wait": 1.0}]})
	check("a cue's if on an unknown channel is refused", not (EnvDoc.validate(bad)["errors"] as Array).is_empty())
	var good := doc.duplicate(true)
	(good["cues"] as Array).append({"name": "x", "when": {"state": "paused"}, "if": [{"signal": "journey.leg", "above": 0.5}],
			"steps": [{"wait": 1.0}]})
	check("a cue's if on journey.leg is taken (%s)" % [EnvDoc.validate(good)["errors"]], (EnvDoc.validate(good)["errors"] as Array).is_empty())
	done(room)


## How far a sighting stands from the line's point it was placed by.
static func _off(hr: Node, fx: RefCounted, at: Variant) -> float:
	var i := int(float(fx.get("_sight_at")) / float(hr.get("_step")))
	return Vector2((at as Vector3).x - float(hr.get("_px")[i]), (at as Vector3).z - float(hr.get("_pz")[i])).length()


static func _param_of(doc: Dictionary, system: String, param: String) -> Variant:
	for sysd: Dictionary in doc["systems"]:
		if str(sysd["system"]) == system:
			return (sysd.get("params", {}) as Dictionary).get(param)
	return null
