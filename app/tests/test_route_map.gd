extends "res://tests/env_builder_harness.gd"

## The route map (scripts/env/systems/route_map.gd): in a hill road room and in the M1 it builds a panel shaped to
## the road, names places along it, follows the car, dims while the film plays and goes dark when switched off.
##
## godot --headless --xr-mode off --path app --script res://tests/test_route_map.gd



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
		room.host.set_setting("route_map", false)
		for i in 10:
			room.host.step(0.5)
		check("%s: dark when switched off" % id, float(mat.get_shader_parameter("level")) < 0.01
				and not (panel.get_parent() as Node3D).visible)
		room.queue_free()
		await process_frame
