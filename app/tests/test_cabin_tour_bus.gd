extends "res://tests/env_builder_harness.gd"

## The touring coach's lounge as a road room's cabin (scripts/env/systems/kit/m1_grand_tour.gd, variant tour_bus;
## tools/gt_blender/tour_bus.py): the Cabin setting builds it in every road room, and with it the room's screen,
## its rain glass, its route map and the road system's ride height take the coach's values.
##
## godot --headless --xr-mode off --path app --script res://tests/test_cabin_tour_bus.gd

const HillRoad := preload("res://scripts/env/systems/hillroad.gd")


## The routes that are railways.
const RAILWAYS: Array[String] = ["settle", "hope", "dawlish", "cambrian", "conwy", "berwick", "heartwales"]


func run_tests() -> void:
	test_name = "test_cabin_tour_bus"
	var rooms := 0
	for f: String in DirAccess.get_files_at("res://environments"):
		if not f.ends_with(".env.json"):
			continue
		var r: Dictionary = EnvDoc.load_file("res://environments/" + f)
		var doc: Dictionary = r["doc"]
		var road := false
		for sysd: Dictionary in doc.get("systems", []):
			# A road room: not a railway's (its cabin is a carriage; test_room_settle_carlisle.gd).
			road = road or (str(sysd.get("system", "")) == "hillroad"
					and not RAILWAYS.has(str((sysd.get("params", {}) as Dictionary).get("route", ""))))
		if not road:
			continue
		rooms += 1
		var cabin := {}
		for st: Dictionary in doc.get("settings", []):
			if str(st.get("name", "")) == "cabin":
				cabin = st
		check("%s: the coach is one of its cabins" % f, (cabin.get("choices", []) as Array).has("tour_bus"))
	# One line may carry more than one room (a journey that never was on a real line).
	check("every road room was looked at (%d)" % rooms, rooms >= HillRoad.ROUTES.size() - RAILWAYS.size())
	var r: Dictionary = EnvDoc.load_file("res://environments/snake_pass.env.json")
	check("the room reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	room.host.auto = false
	await process_frame
	var car_screen: Dictionary = room.get_default_screen()
	var car_sound: Dictionary = room.get_sound_room()
	var car_y := ((room.host.system("motorway").call("car_pose") as Dictionary)["transform"] as Transform3D).origin.y
	room.host.set_setting("cabin", "tour_bus")
	await process_frame
	var interior := room.find_child("GtInterior", true, false)
	check("the coach's model is built", interior != null and interior.get_child_count() >= 6)
	var box := AABB()
	if interior != null:
		for c: Node in interior.get_children():
			if c is MeshInstance3D:
				var b: AABB = (c as MeshInstance3D).transform * (c as MeshInstance3D).mesh.get_aabb()
				box = b if box.size == Vector3.ZERO else box.merge(b)
	check("it is a coach's size (%.1f m long, %.1f m wide, %.1f m high)" % [box.size.z, box.size.x, box.size.y],
			box.size.z > 7.5 and box.size.x > 2.4 and box.size.x < 2.8 and box.size.y > 2.0)
	var screen: Dictionary = room.get_default_screen()
	check("the screen is the coach's: large and further off (%.2f m at %.2f m; the car's %.2f m at %.2f m)" % [float(screen["width"]),
			float(screen["distance"]), float(car_screen["width"]), float(car_screen["distance"])],
			absf(float(screen["width"]) - 1.52) < 0.01 and absf(float(screen["distance"]) - 2.6) < 0.02)
	# The film's speakers are the coach's own: the fronts by the screen at the ear's height, the surrounds beside
	# and behind the rear sofa, all inside the body; the car's are at its doors.
	var sound: Dictionary = room.get_sound_room()
	var sp: Dictionary = sound.get("speakers", {})
	var car_sp: Dictionary = car_sound.get("speakers", {})
	check("the speakers are the coach's (seven; the fronts %.1f m ahead, the car's %.1f m)" % [-(sp.get("FL", Vector3.ZERO) as Vector3).z,
			-(car_sp.get("FL", Vector3.ZERO) as Vector3).z], sp.size() == 7 and absf((sp["FL"] as Vector3).z + 2.58) < 0.01
			and absf((sp["FC"] as Vector3).x) < 0.01 and (sp["SL"] as Vector3).x < -1.0 and (sp["BR"] as Vector3).z > 0.4
			and (car_sp["FL"] as Vector3).z > -1.5)
	var inside := true
	for ch: String in sp:
		var q: Vector3 = sp[ch]
		inside = inside and absf(q.x) < 1.22 and q.z < 0.62 and q.z > -7.4 and q.y > 0.9 and q.y < 1.4
	check("every speaker is inside the body, near the ear's height", inside)
	check("the lounge's own acoustics (rt60 %.2f s; the car's %.2f s)" % [float(sound["rt60"]), float(car_sound["rt60"])],
			absf(float(sound["rt60"]) - 0.22) < 0.001 and absf(float(car_sound["rt60"]) - 0.15) < 0.001)
	var road: Node = room.host.system("motorway")
	var bus_y := ((road.call("car_pose") as Dictionary)["transform"] as Transform3D).origin.y
	check("the deck rides higher over the road than the car's floor (%.2f m more)" % (bus_y - car_y), absf((bus_y - car_y) - 0.88) < 0.05)
	var weather: Node = room.host.system("weather")
	var panes: Array = weather.get("params")["panes"]
	check("the rain glass is the coach's (%d panes, the side ones %.1f m long)" % [panes.size(), float(panes[0]["size"][0])],
			panes.size() == 3 and float(panes[0]["size"][0]) > 7.0)
	var wipers := room.find_child("WiperLeft", true, false)
	check("the windscreen and its wipers are ahead of the driver's place", wipers != null
			and (wipers as Node3D).global_position.z < -7.0 and room.find_child("WindscreenGlass", true, false) != null)
	# Lit low (2026-12-02): toe strips whose light lies on the floor, warm before the film and a low blue in it.
	var rig := room.find_child("GtLiveRig", true, false)
	var toe: ShaderMaterial = (room.get_meta("gt_mats") as Dictionary).get("GT_mat_cove")
	check("the toe strips' light is drawn on the floor", room.find_child("ToeGlow", true, false) != null and rig != null)
	var warm: Color = toe.get_shader_parameter("colour")
	check("before the film the toe strips are warm (%s)" % warm, warm.r > warm.b and float(rig.call("film_level")) < 0.01)
	room.host.snapshot_override = {"open": true, "playing": true, "position": 0.5, "duration": 6000.0}
	for i in 24:
		room.host.step(0.5)
	var blue: Color = toe.get_shader_parameter("colour")
	check("in the film they are blue and still lit (%s, energy %.2f)" % [blue, float(toe.get_shader_parameter("energy"))],
			float(rig.call("film_level")) > 0.99 and blue.b > blue.r * 3.0 and float(toe.get_shader_parameter("energy")) > 0.5)
	room.host.snapshot_override = {"open": false}
	for i in 12:
		room.host.step(0.5)
	check("after it they are warm again", float(rig.call("film_level")) < 0.01)
	room.host.set_setting("cabin", "gt_2004")
	await process_frame
	var back: Dictionary = room.get_default_screen()
	check("back in the car the screen is the car's again", absf(float(back["width"]) - float(car_screen["width"])) < 0.001)
	room.queue_free()
	await process_frame
