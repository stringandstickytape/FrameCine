extends "res://tests/env_builder_harness.gd"

## The touring coach's lounge as a road room's cabin (scripts/env/systems/kit/m1_grand_tour.gd, variant tour_bus;
## tools/gt_blender/tour_bus.py): the Cabin setting builds it in every road room, and with it the room's screen,
## its rain glass, its route map and the road system's ride height take the coach's values.
##
## godot --headless --xr-mode off --path app --script res://tests/test_cabin_tour_bus.gd

const HillRoad := preload("res://scripts/env/systems/hillroad.gd")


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
			road = road or str(sysd.get("system", "")) == "hillroad"
		if not road:
			continue
		rooms += 1
		var cabin := {}
		for st: Dictionary in doc.get("settings", []):
			if str(st.get("name", "")) == "cabin":
				cabin = st
		check("%s: the coach is one of its cabins" % f, (cabin.get("choices", []) as Array).has("tour_bus"))
	check("every road room was looked at (%d)" % rooms, rooms == HillRoad.ROUTES.size())
	var r: Dictionary = EnvDoc.load_file("res://environments/snake_pass.env.json")
	check("the room reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	room.host.auto = false
	await process_frame
	var car_screen: Dictionary = room.get_default_screen()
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
			absf(float(screen["width"]) - 1.9) < 0.01 and absf(float(screen["distance"]) - 2.6) < 0.02)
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
	room.host.set_setting("cabin", "gt_2004")
	await process_frame
	var back: Dictionary = room.get_default_screen()
	check("back in the car the screen is the car's again", absf(float(back["width"]) - float(car_screen["width"])) < 0.001)
	room.queue_free()
	await process_frame
