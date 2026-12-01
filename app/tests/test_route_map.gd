extends "res://tests/env_builder_harness.gd"

## The route map (scripts/env/systems/route_map.gd): in a hill road room and in the M1 it builds a panel shaped to
## the road, names places along it, follows the car, dims while the film plays and goes dark when switched off.
##
## godot --headless --xr-mode off --path app --script res://tests/test_route_map.gd



class FakeHand extends Node3D:
	func get_ray_origin() -> Vector3:
		return global_position

	func get_ray_direction() -> Vector3:
		return -global_basis.z

	func set_laser(_on: bool, _length := 3.0, _hit := false, _beam := Color(), _dot := Color()) -> void:
		pass


## The map as a window: its bar is found by a ray, the trigger there takes hold, it follows the hand, the stick sizes
## it, and "Put back" returns it.
func _window(id: String, rm: Node, win: Node3D, size: Vector2) -> void:
	rm.set("test_xr", true)
	var frame := win.get_node_or_null("Frame")
	check("%s: the window wears a frame" % id, frame != null and bool(frame.get("shown")))
	if frame == null:
		return
	var hand := FakeHand.new()
	root.add_child(hand)
	var bar_mid: Vector3 = win.global_transform * Vector3(-size.x * 0.2, size.y * 0.5 + float(frame.call("bar_height")) * 0.5, 0.0)
	var eye := win.global_transform * Vector3(0.0, 0.0, 0.6)
	hand.look_at_from_position(eye, bar_mid, Vector3.UP)
	var hit: Dictionary = rm.call("point_hit", hand, hand.get_ray_origin(), hand.get_ray_direction())
	check("%s: a ray at the bar is on the bar (%s)" % [id, hit], str(hit.get("part", "")) == "bar"
			and absf(float(hit.get("distance", 0.0)) - eye.distance_to(bar_mid)) < 0.01)
	# The trigger on the map goes there: at the place where the road is three quarters done.
	var road: Node = rm.get("_road")
	var line: PackedVector2Array = rm.get("_points")
	var want: Vector2 = rm.call("_to_uv", line[int(line.size() * 0.75)])
	hand.look_at_from_position(eye, win.global_transform * Vector3((want.x - 0.5) * size.x, (0.5 - want.y) * size.y, 0.0), Vector3.UP)
	var on_map: Dictionary = rm.call("point_hit", hand, hand.get_ray_origin(), hand.get_ray_direction())
	check("%s: a ray at the map is on the map (%s)" % [id, on_map], str(on_map.get("part", "")) == "map"
			and (on_map.get("uv", Vector2.ZERO) as Vector2).distance_to(want) < 0.02)
	rm.get("_aims")[hand] = on_map
	var total := float(road.call("road_length")) / 1000.0
	var used := bool(rm.call("on_trigger", hand, true))
	var km := float(road.call("current_km"))
	check("%s: the trigger on the map goes there (%.1f of %.1f km)" % [id, km, total], used and absf(km / total - 0.75) < 0.06)
	rm.call("on_trigger", hand, false)
	rm.get("_aims").erase(hand)
	hand.look_at_from_position(eye, bar_mid, Vector3.UP)
	rm.get("_aims")[hand] = hit
	var home := win.global_transform
	check("%s: the trigger on the bar takes hold" % id, bool(rm.call("on_trigger", hand, true)) and bool(rm.call("holding", hand)))
	hand.global_position += Vector3(0.4, 0.1, 0.0)
	rm.call("_hold", hand)
	var moved := win.global_position - home.origin
	check("%s: held, it goes with the hand (%.2f, %.2f, %.2f)" % [id, moved.x, moved.y, moved.z],
			moved.distance_to(Vector3(0.4, 0.1, 0.0)) < 0.02)
	check("%s: the stick, held, makes it bigger" % id, bool(rm.call("on_stick", hand, Vector2(1.0, 0.0), 0.5))
			and float(rm.call("window_scale")) > 1.2 and win.scale.x > 1.2)
	check("%s: the trigger up lets go" % id, bool(rm.call("on_trigger", hand, false)) and not bool(rm.call("holding", hand))
			and not bool(rm.call("on_stick", hand, Vector2(1.0, 0.0), 0.5)))
	frame.call("set_shown", false)
	hand.look_at_from_position(eye, bar_mid, Vector3.UP)
	check("%s: with the UI hidden there is no bar to take" % id,
			(rm.call("point_hit", hand, hand.get_ray_origin(), hand.get_ray_direction()) as Dictionary).is_empty())
	frame.call("set_shown", true)
	rm.call("put_back")
	check("%s: Put back returns it to the room's place" % id, win.global_transform.is_equal_approx(home))
	hand.queue_free()


func run_tests() -> void:
	test_name = "test_route_map"
	for id: String in ["kirkstone_pass", "snake_pass", "m1_grand_tour"]:
		var r: Dictionary = EnvDoc.load_file("res://environments/%s.env.json" % id)
		check("%s reads (%s)" % [id, r["errors"]], (r["errors"] as Array).is_empty())
		var room: Node3D = EnvRoom.new()
		room.doc = r["doc"]
		root.add_child(room)
		room.host.auto = false
		await process_frame
		var rm: Node = room.host.system("route_map")
		var road: Node = room.host.system("motorway")
		check("%s: the map and the road are there" % id, rm != null and road != null)
		if rm == null or road == null:
			room.queue_free()
			continue
		var panel := room.find_child("RouteMapPanel", true, false) as MeshInstance3D
		check("%s: a panel is built" % id, panel != null)
		if panel == null:
			room.queue_free()
			continue
		var size: Vector2 = (panel.mesh as QuadMesh).size
		var line: PackedVector2Array = road.call("outline")
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p: Vector2 in line:
			lo = lo.min(p)
			hi = hi.max(p)
		var tall := (hi.y - lo.y) > (hi.x - lo.x)
		check("%s: the panel takes the road's shape (%s, %.2f x %.2f m)" % [id, "tall" if tall else "wide", size.x, size.y],
				(size.y > size.x) == tall and size.x <= 0.3001 and size.y <= 0.2601)
		var labels := 0
		for c: Node in panel.get_parent().get_children():
			if c is Label3D and (c as Label3D).text != "":
				labels += 1
		check("%s: places are named on it (%d lines of words)" % [id, labels], labels >= 3)
		var mat := panel.material_override as ShaderMaterial
		var uv: Vector2 = mat.get_shader_parameter("car")
		check("%s: the car is on the panel (%.2f, %.2f)" % [id, uv.x, uv.y], uv.x > 0.02 and uv.x < 0.98 and uv.y > 0.02 and uv.y < 0.98)
		var before := float(mat.get_shader_parameter("progress"))
		for i in 240:
			room.host.step(0.5)
		var after := float(mat.get_shader_parameter("progress"))
		check("%s: it follows the car (%.4f to %.4f of the road)" % [id, before, after], absf(after - before) > 0.0005)
		check("%s: lit at full before the film" % id, is_equal_approx(float(mat.get_shader_parameter("level")), 1.0))
		_window(id, rm, panel.get_parent() as Node3D, size)
		room.host.set_setting("route_map", false)
		for i in 10:
			room.host.step(0.5)
		check("%s: dark when switched off" % id, float(mat.get_shader_parameter("level")) < 0.01
				and not (panel.get_parent() as Node3D).visible)
		room.queue_free()
		await process_frame
	await _rail_maps()


## Railways show their stations on the map, with any profile station_names applied: Night Train to Evermere must never
## leak the real Welsh place names from the underlying Heart of Wales bake.
func _rail_maps() -> void:
	for cfg: Array in [
		["night_train_evermere", ["Lanternwick", "Evermere"], ["Llandovery", "Llandrindod", "Builth", "Llanwrtyd", "Cynghordy", "Garth", "Cilmeri", "Llangammarch", "Sugar Loaf"]],
		["settle_carlisle", ["Settle", "Garsdale"], []],
	]:
		var id := str(cfg[0])
		var must_have: Array = cfg[1]
		var must_not: Array = cfg[2]
		var r: Dictionary = EnvDoc.load_file("res://environments/%s.env.json" % id)
		check("%s reads (%s)" % [id, r["errors"]], (r["errors"] as Array).is_empty())
		var room: Node3D = EnvRoom.new()
		room.doc = r["doc"]
		root.add_child(room)
		room.host.auto = false
		await process_frame
		var road: Node = room.host.system("motorway")
		var panel := room.find_child("RouteMapPanel", true, false) as MeshInstance3D
		check("%s: map panel built" % id, panel != null and road != null)
		if panel != null and road != null:
			var place_names: Array = (road.call("places") as Array).map(func(p: Array) -> String: return str(p[0]))
			var labels: Array[String] = []
			for c: Node in panel.get_parent().get_children():
				if c is Label3D and (c as Label3D).text != "":
					labels.append((c as Label3D).text)
			for nm: String in must_have:
				check("%s: map shows station %s (%s)" % [id, nm, labels], labels.has(nm))
			for bad: String in must_not:
				var leaked := place_names.any(func(s: String) -> bool: return s.contains(bad)) \
						or labels.any(func(s: String) -> bool: return s.contains(bad))
				check("%s: map does not leak real name %s" % [id, bad], not leaked)
		room.queue_free()
		await process_frame
