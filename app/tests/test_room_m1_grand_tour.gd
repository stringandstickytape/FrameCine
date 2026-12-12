extends "res://tests/env_builder_harness.gd"

## M1 Grand Tour (app/environments/m1_grand_tour.env.json; docs/environments/roadway.md): the roadway
## system on the route round Watford Gap. Tests: the document's checks (schema, comfort, licences, names, people,
## sight lines; the budget with the roadway's own allowance, env_checks.gd SYSTEM_ALLOWANCE), the room in the
## viewer's list, the chunks built and freed over a 20 km drive with real plants and vehicles and no growth in nodes
## or objects, no gaps at chunk joins, signs from the plan at their places (rivers too), planting never on the road,
## any slip road or in front of a sign's face, traffic never touching the car or another vehicle over ten minutes at
## three densities and never changing speed in a step, articulated trains' parts coupled through bends, nothing
## appearing or vanishing near the car, the car's turning rates under the comfort limits, and the time of day,
## weather, direction, cabin, season and detail settings.
## godot --headless --xr-mode off --path app --script res://tests/test_room_m1_grand_tour.gd

const DOC := "res://environments/m1_grand_tour.env.json"
const Route := preload("res://scripts/env/systems/roadway/route_data.gd")
const XS := preload("res://scripts/env/systems/roadway/cross_section.gd")
const Builder := preload("res://scripts/env/systems/roadway/chunk_builder.gd")
const Plan := preload("res://scripts/env/systems/roadway/planting_plan.gd")
const Traffic := preload("res://scripts/env/systems/roadway/traffic.gd")
const Roadway := preload("res://scripts/env/systems/roadway.gd")
const FloraLibrary := preload("res://scripts/env/flora/flora_library.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")


func run_tests() -> void:
	test_name = "test_room_m1_grand_tour"
	var r := EnvDoc.load_file(DOC)
	check("the document reads (%s)" % [r["errors"]], (r["errors"] as Array).is_empty())
	var doc: Dictionary = r["doc"]
	if doc.is_empty():
		return
	var s := EnvChecks.static_checks(doc)
	for k: String in s:
		check("static check %s %s" % [k, s[k]], (s[k] as Array).is_empty())
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	var rw: Node = room.host.system("motorway")
	check("the roadway system is the room's \"motorway\" (the cabin kit reads it by that id)",
			rw != null and rw.get_script() == Roadway)
	room.host.set_setting("start_at", "watford_gap_j16")
	room.host.set_setting("time_of_day", "afternoon")
	room.host.set_setting("weather", "clear")
	rw.set_build_sync(true)
	room.host.step(0.05)
	await process_frame
	var stats := EnvChecks.measure(room)
	print("  measured at Watford Gap (every instance, in view or not): %s" % [stats])
	var over := EnvChecks.budget(stats, EnvChecks.limits_for(doc))
	check("within the budget with the roadway's allowance %s (%s)" % [over, EnvChecks.limits_for(doc)], over.is_empty())
	check("the room is in the viewer's list", not EnvLibrary.is_hidden("m1_grand_tour")
			and EnvLibrary.environments().any(func(e: Array) -> bool: return str(e[0]) == "m1_grand_tour"))
	var dome: ShaderMaterial = room.host.system("sky").call("material", "dome")
	check("the sky drawn beyond the land (its far: dome %.0f m)" % float(dome.get_shader_parameter("radius")),
			float(dome.get_shader_parameter("radius")) > 3000.0)
	var bad := EnvDoc.validate({"schema": 4, "name": "x", "room": {"hidden": "yes"}})
	check("room.hidden must be a bool", not (bad["errors"] as Array).is_empty())
	var blocked: Array = await EnvChecks.sight_line(self, room)
	check("a clear sight line from every seat %s" % [blocked], blocked.is_empty())
	var flow: Array = await EnvChecks.flow_clear(self, room)
	check("nothing that goes by shows beside the picture %s" % [flow], flow.is_empty())
	var layers: Dictionary = await EnvChecks.blend_layers(self, room)
	check("blend layers under budget (%s)" % [layers], float(layers["mean"]) <= EnvChecks.BLEND_BUDGET)
	for n: String in ["GtInterior", "WindscreenGlass", "SpeedoNeedle", "RoadWorld", "RoadwayHalos", "RoadwayHorizon"]:
		check("room has %s" % n, room.find_child(n, true, false) != null)
	_joins(rw)
	_signs(rw)
	_planting(rw)
	await _drive(room, rw)
	_traffic(rw)
	_coupling(rw)
	await _settings(room, rw)
	await done(room)


## No gaps at chunk joins: the paving's and the land's edge rows of neighbouring chunks (at every pairing of levels
## of detail) are the same points.
func _joins(rw: Node) -> void:
	var route: Route = rw.route()
	_route_for_tests = route
	var xs := XS.new(route)
	var b := Builder.new(route, xs)
	var j16 := float(route.junctions["16"])
	var worst := 0.0
	var pairs := 0
	for k0: int in [int((j16 - 1750.0) / Builder.CHUNK), int((j16 - 250.0) / Builder.CHUNK),
			int((j16 + 300.0) / Builder.CHUNK)]:
		for lods: Array in [[0, 0], [0, 1], [1, 2], [2, 0]]:
			var a := b.build(k0, int(lods[0]))
			var c := b.build(k0 + 1, int(lods[1]))
			for part: String in ["road", "land"]:
				var ea := _edge(a, part, float(a["s1"]))
				var ec := _edge(c, part, float(c["s0"]))
				for p: Vector3 in ea:
					var best := INF
					for q: Vector3 in ec:
						best = minf(best, p.distance_to(q))
					worst = maxf(worst, best)
			pairs += 1
	check("chunk joins meet: %d pairs, the widest gap %.4f m" % [pairs, worst], pairs > 0 and worst < 0.02)
	# Heading and level across joins: the route's own line, sampled each side of every join for 5 km.
	var worst_h := 0.0
	var worst_y := 0.0
	var s := j16 - 2500.0
	while s < j16 + 2500.0:
		var join := ceilf(s / Builder.CHUNK) * Builder.CHUNK
		worst_h = maxf(worst_h, absf(route.heading_at(join + 0.01) - route.heading_at(join - 0.01)))
		worst_y = maxf(worst_y, absf(route.road_level(join + 0.01) - route.road_level(join - 0.01)))
		s += Builder.CHUNK
	check("heading and level continuous at joins (%.6f rad, %.4f m)" % [worst_h, worst_y],
			worst_h < 0.0005 and worst_y < 0.005)


## A chunk's outermost row at s_edge, in absolute coordinates (the road's: UV.y; the land's: by its position).
func _edge(r: Dictionary, part: String, s_edge: float) -> Array:
	var kit = r[part]
	var o: PackedFloat64Array = r["origin"]
	var out: Array = []
	var base := floorf(float(r["s0"]) / 1000.0) * 1000.0
	var verts: PackedVector3Array = kit.verts
	var uvs: PackedVector2Array = kit.uvs
	var uv2: PackedVector2Array = kit.uv2s
	var cus: PackedFloat32Array = kit.custom
	for i in verts.size():
		var on_edge := false
		if part == "road":
			# The carriageways' own strips (not paint, not the slip roads): UV.y is metres from the kilometre.
			on_edge = absf(uvs[i].y - (s_edge - base)) < 0.001 and uv2[i].x < 3.5 and uvs[i].x < 30.0
		else:
			# The land's columns out to 600 m (CUSTOM0.a: metres from the middle); its UV is the absolute point.
			var p := verts[i] + Vector3(o[0], o[1], o[2])
			var near: Array = _nearest_s(r, p)
			on_edge = absf(float(near[0]) - s_edge) < 0.05 and cus[i * 4 + 3] < 600.0
		if on_edge:
			out.append(verts[i] + Vector3(o[0], o[1], o[2]))
	return out


## The chainage of an absolute point near a chunk (by stepping along the route's frame).
func _nearest_s(r: Dictionary, p: Vector3) -> Array:
	var route: Route = _route_for_tests
	var s := (float(r["s0"]) + float(r["s1"])) * 0.5
	for it in 5:
		var q := route.pose(s)
		s += (p.x - q[0]) * sin(q[3]) - (p.z - q[2]) * cos(q[3])
	return [s]


var _route_for_tests: Route


## Signs from the plan at their places: every sign of both directions within 3 km of J16 has its face in the chunk
## that holds its chainage, beside the road, river signs among them.
func _signs(rw: Node) -> void:
	var route: Route = rw.route()
	var xs := XS.new(route)
	var b := Builder.new(route, xs)
	var j16 := float(route.junctions["16"])
	var faces := {}   # key -> [s along the route of each face found]
	for k in range(int((j16 - 3000.0) / Builder.CHUNK), int((j16 + 3000.0) / Builder.CHUNK) + 1):
		var r := b.build(k, 2)
		var kit = r["signs"]
		var o: PackedFloat64Array = r["origin"]
		var verts: PackedVector3Array = kit.verts
		var uvs: PackedVector2Array = kit.uvs
		for f in range(0, verts.size(), 4):
			var c := (verts[f] + verts[f + 1] + verts[f + 2] + verts[f + 3]) * 0.25
			var uv0 := uvs[f]
			for key: String in route.atlas:
				var u: Vector4 = route.atlas[key]["uv"]
				if absf(u.x - uv0.x) < 1e-5 and absf(u.y + u.w - uv0.y) < 1e-5:
					var near := b.nearest(c.x + o[0], c.z + o[2])
					if not faces.has(key):
						faces[key] = []
					(faces[key] as Array).append(float(near[0]) if not near.is_empty() else -1.0)
	var want := 0
	var found := 0
	var rivers := 0
	for way: String in ["northbound", "southbound"]:
		for sg: Dictionary in rw.sign_schedule(way):
			var ss := float(sg["s"])
			if absf(ss - j16) > 2800.0 or str(sg["key"]) == "":
				continue
			want += 1
			var at: Array = faces.get(str(sg["key"]), [])
			if at.any(func(v: float) -> bool: return absf(v - ss) < 3.0):
				found += 1
				if str(sg["key"]).begins_with("river_"):
					rivers += 1
	check("signs from the plan stand where it puts them: %d of %d near J16, %d river signs" % [found, want, rivers],
			want > 10 and found == want and rivers >= 1)


## Planting near J16 (6 km, the near level): every plant off the paving and beyond the barrier line (but a planted
## reserve's), off any slip road, and nothing taller than the sign rule allows upstream of a verge sign's face; the
## plants are the library's; feet on the land mesh.
func _planting(rw: Node) -> void:
	var route: Route = rw.route()
	var xs := XS.new(route)
	var b := Builder.new(route, xs)
	var j16 := float(route.junctions["16"])
	var total := 0
	var on_road := 0
	var on_slip := 0
	var at_signs := 0
	var unknown := 0
	var floating := 0.0
	var keys := {}
	for k in range(int((j16 - 3000.0) / Builder.CHUNK), int((j16 + 3000.0) / Builder.CHUNK) + 1):
		var r := b.build(k, 0)
		var o: PackedFloat64Array = r["origin"]
		var zones: Array = b._sign_zones(float(r["s0"]) - 20.0, float(r["s1"]) + 200.0)
		var fl: Dictionary = r["flora"]
		for key: String in fl:
			var id := key.trim_suffix("@wood")
			keys[id] = true
			if not FloraLibrary.has(id):
				unknown += 1
				continue
			var hgt := float((FloraLibrary.info(id)["size"] as Array)[1])
			var buf: PackedFloat32Array = fl[key][0]
			for n in buf.size() / 16:
				var a := n * 16
				var p := Vector3(buf[a + 3] + o[0], buf[a + 7] + o[1], buf[a + 11] + o[2])
				var sc := Vector3(buf[a], buf[a + 4], buf[a + 8]).length()
				var near := b.nearest(p.x, p.z)
				if near.is_empty():
					continue
				total += 1
				var s := float(near[0])
				var x := float(near[1])
				var side := -1 if x < 0.0 else 1
				var sec: Dictionary = xs.section(s, side)
				if absf(x) > XS.RESERVE + 0.6 and absf(x) < float(sec["paved"]) + 2.0:
					on_road += 1
				var sl: Dictionary = sec["slip"]
				if not sl.is_empty() and absf(x) > float(sl["xin"]) - 1.5 and absf(x) < float(sl["xout"]) + 1.5:
					on_slip += 1
				# In front of a verge sign: on its side of the road, between the paving and beyond the sign.
				if hgt * sc > Plan.SIGN_CLEAR_H + 0.05 and absf(x) > float(sec["paved"]):
					for z: Array in zones:
						if int(z[2]) == side and s >= float(z[0]) + 2.5 and s <= float(z[1]) - 2.5 \
								and absf(x) <= float(z[3]) - 0.5:
							at_signs += 1
							if at_signs <= 3:
								print("  in front of a sign: %s at s %.1f x %.1f (zone %s)" % [key, s, x, z])
				# The feet, where the chunk's own land is (within its stretch, near the road).
				if s > float(r["s0"]) + 1.0 and s < float(r["s1"]) - 1.0 and absf(x) < 300.0:
					var ground := float(xs.surface_y(s, 0.0)) if absf(x) < XS.RESERVE else b.surface_height(s, x)
					var dy := absf(p.y - ground)
					if dy > floating:
						floating = dy
						if dy > 0.08:
							print("  feet off the land by %.3f: %s at s %.1f x %.1f" % [dy, key, s, x])
	check(("planting near J16: %d plants of %d kinds, none on the paving or inside the barrier line (%d), on a slip "
			+ "road (%d), in front of a sign (%d), unknown to the library (%d); feet on the land (%.3f m)") % [total,
			keys.size(), on_road, on_slip, at_signs, unknown, floating], total > 5000 and keys.size() >= 25
			and on_road == 0 and on_slip == 0 and at_signs == 0 and unknown == 0 and floating < 0.08)


## Articulated lorries and caravans: the trailer's kingpin (or hitch) on the part before it, through the bends near
## J16, as drawn.
func _coupling(rw: Node) -> void:
	var route: Route = rw.route()
	var xs := XS.new(route)
	var j16 := float(route.junctions["16"])
	var tr := Traffic.new()
	tr.setup(route, xs)
	tr.spawn_ahead = 2600.0
	var car_s := j16 - 3000.0
	tr.reset(car_s, -1, Roadway.CAR_LANE, 1.0)
	var worst := 0.0
	var trains := 0
	for i in 240:
		car_s += Traffic.CRUISE * 0.25
		tr.step(0.25, car_s)
		if i % 20 != 0:
			continue
		var p := route.pose(car_s)
		var rebase := PackedFloat64Array([p[0], p[1], p[2]])
		tr.draw(rebase, Vector3.ZERO)
		for v: Dictionary in tr.vehicles():
			var parts: Array = tr.parts(int(v["id"]))
			if parts.size() < 2:
				continue
			trains += 1
			var spec: Array = tr.train(int(v["cls"]), str(v["variant"]))["parts"]
			var on_prev: Vector3 = (spec[1]["offset"] as Vector3) + (spec[1]["pivot"] as Vector3) \
					- (spec[0]["offset"] as Vector3)
			var a: Vector3 = (parts[0][1] as Transform3D) * on_prev
			var c: Vector3 = (parts[1][1] as Transform3D) * (spec[1]["pivot"] as Vector3)
			worst = maxf(worst, a.distance_to(c))
	tr.free()
	check("trailers stay coupled: %d trains drawn, the widest kingpin gap %.4f m" % [trains, worst],
			trains > 20 and worst < 0.01)


## A 20 km drive: chunks built and freed with no growth in nodes or objects; the car's turning rates under the
## comfort limits.
func _drive(room: Node3D, rw: Node) -> void:
	var j16 := float(rw.junctions()["16"]) * 0.001
	rw.act("jump_km", {"km": j16 - 8.0})
	rw.set_build_sync(true)
	room.host.timeline.state = "playing" if room.host.timeline.get("state") != null else "playing"
	var start_km := float(rw.current_km())
	var samples: Array = []
	var max_rates := Vector3.ZERO
	var t := 0.0
	while float(rw.current_km()) < start_km + 20.0 and t < 1200.0:
		room.host.step(0.2)
		t += 0.2
		var r: Vector3 = rw.car_rates()
		max_rates = Vector3(maxf(max_rates.x, absf(r.x)), maxf(max_rates.y, absf(r.y)), maxf(max_rates.z, absf(r.z)))
		if int(t / 0.2) % 250 == 0:
			await process_frame
			samples.append([float(rw.current_km()) - start_km, _count_nodes(rw.world()),
					Performance.get_monitor(Performance.OBJECT_COUNT), (rw.chunk_info()["chunks"] as Dictionary).size()])
	print("  drive samples [km, nodes, objects, chunks]: %s" % [samples])
	var info: Dictionary = rw.chunk_info()
	check("the drive went 20 km (%.1f km in %.0f s)" % [float(rw.current_km()) - start_km, t],
			float(rw.current_km()) - start_km >= 19.9)
	check("chunks built and freed on the way (%d built, %d freed)" % [int(info["built"]), int(info["freed"])],
			int(info["built"]) > 60 and int(info["freed"]) > 50)
	if samples.size() >= 4:
		var early: Array = samples[1]
		var late: Array = samples[samples.size() - 1]
		check("no growth in the road world's nodes (%d at %.1f km, %d at %.1f km)" % [early[1], early[0], late[1],
				late[0]], int(late[1]) <= int(early[1]) * 1.25 + 20)
		check("no growth in objects (%d, %d)" % [early[2], late[2]], int(late[2]) <= int(early[2]) * 1.15 + 400)
		check("the same number of chunks (%d, %d)" % [early[3], late[3]], absi(int(late[3]) - int(early[3])) <= 3)
	check("the car turns gently: yaw %.2f, pitch %.2f, roll %.2f deg/s (limits %s, %s, %s)" % [max_rates.x,
			max_rates.y, max_rates.z, Roadway.MAX_YAW_RATE, Roadway.MAX_PITCH_RATE, Roadway.MAX_ROLL_RATE],
			max_rates.x < Roadway.MAX_YAW_RATE and max_rates.y < Roadway.MAX_PITCH_RATE
			and max_rates.z < Roadway.MAX_ROLL_RATE)


func _count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count_nodes(ch)
	return c


## Ten minutes of traffic at three densities, on its own: never touching the car or another vehicle; nothing new or
## gone nearer than 450 m.
func _traffic(rw: Node) -> void:
	var route: Route = rw.route()
	var xs := XS.new(route)
	var j16 := float(route.junctions["16"])
	for density: float in [0.2, 0.6, 1.0]:
		var tr := Traffic.new()
		tr.setup(route, xs)
		tr.spawn_ahead = 2600.0
		var car_s := j16 - 4000.0
		tr.reset(car_s, -1, Roadway.CAR_LANE, density)
		var touches := 0
		var car_touches := 0
		var popped := 0
		var known := {}
		for v: Dictionary in tr.vehicles():
			known[v["id"]] = true
		var dt := 0.25
		var steps := int(600.0 / dt)
		var peak := 0
		var speeds := {}
		var jump := 0.0
		for i in steps:
			car_s += Traffic.CRUISE * dt
			tr.step(dt, car_s)
			var list: Array = tr.vehicles()
			peak = maxi(peak, list.size())
			var seen := {}
			for v: Dictionary in list:
				seen[v["id"]] = true
				# No vehicle changes speed in a step faster than the model's hardest braking (8 m/s2).
				if speeds.has(v["id"]):
					jump = maxf(jump, absf(float(v["v"]) - float(speeds[v["id"]])) / dt)
				speeds[v["id"]] = float(v["v"])
				if not known.has(v["id"]) and absf(float(v["s"]) - car_s) < 450.0:
					popped += 1
			for id: int in known:
				if not seen.has(id) and known[id] is float and absf(float(known[id]) - car_s) < 450.0:
					popped += 1
			known = {}
			for v: Dictionary in list:
				known[v["id"]] = float(v["s"])
			if i % 4 == 0:
				for a in list.size():
					var va: Dictionary = list[a]
					if int(va["side"]) == -1 and absf(float(va["x"]) - XS.lane_x(-1, Roadway.CAR_LANE)) < (float(va["width"]) + 1.9) * 0.5 \
							and absf(float(va["s"]) - car_s) < (float(va["length"]) + Traffic.CAR_LENGTH) * 0.5:
						car_touches += 1
					for c in range(a + 1, list.size()):
						var vc: Dictionary = list[c]
						if int(va["side"]) != int(vc["side"]):
							continue
						if absf(float(va["x"]) - float(vc["x"])) < (float(va["width"]) + float(vc["width"])) * 0.5 \
								and absf(float(va["s"]) - float(vc["s"])) < (float(va["length"]) + float(vc["length"])) * 0.5:
							touches += 1
		tr.free()
		check(("traffic %.1f: ten minutes, up to %d vehicles, none touching the car (%d) or another (%d), none new "
				+ "within 450 m (%d), no speed changing faster than 8 m/s2 (%.2f)") % [density, peak, car_touches, touches,
				popped, jump], peak > 10 and car_touches == 0 and touches == 0 and popped == 0 and jump <= 8.01)


func _settings(room: Node3D, rw: Node) -> void:
	rw.set_build_sync(false)
	room.host.set_setting("start_at", "watford_gap_j16")
	room.host.set_setting("direction", "northbound")
	room.host.set_setting("time_of_day", "afternoon")
	room.host.step(0.1)
	var day := float(rw.day_level())
	room.host.set_setting("time_of_day", "night")
	room.host.step(0.1)
	check("night is darker than the afternoon (%.2f, %.2f)" % [day, float(rw.day_level())],
			float(rw.day_level()) < day - 0.4)
	room.host.set_setting("weather", "rain")
	for i in 10:
		room.host.step(0.2)
	check("rain rises in rain (%.2f)" % float(rw.rain_level()), float(rw.rain_level()) > 0.4)
	room.host.set_setting("weather", "fog")
	for i in 20:
		room.host.step(0.2)
	check("fog: the signals on, the view short (%.0f m)" % float(rw.view_distance()),
			bool(rw.matrix_active()) and float(rw.view_distance()) < 1000.0)
	room.host.set_setting("weather", "clear")
	for i in 30:
		room.host.step(0.25)
	check("clear: the view to %.0f m" % float(rw.view_distance()), float(rw.view_distance()) >= 2400.0)
	# Detail: the view, the plants' levels and density.
	var medium_bands: Array = rw.planter().bands("hedge_hawthorn_a")
	var tree_bands: Array = rw.planter().bands("oak_a")
	var first: int = rw._chunks.keys()[0]
	var chunk: Node = rw._chunks[first].node
	room.host.quality_step = 2
	rw._update_world()
	check("adaptive plants change without rebuilding the road", rw.planter().detail == "low"
			and room.host.setting("detail") == "medium" and rw._chunks[first].node == chunk)
	room.host.quality_step = 0
	rw._update_world()
	check("plant detail recovers at the same place", rw.planter().detail == "medium" and rw._chunks[first].node == chunk)
	room.host.set_setting("detail", "low")
	for i in 4:
		room.host.step(0.25)
	var low_bands: Array = rw.planter().bands("hedge_hawthorn_a")
	check("detail low: a shorter view (%.0f m), fewer levels for a hedge (%s against %s)" % [float(rw.view_distance()),
			low_bands, medium_bands], float(rw.view_distance()) <= 1800.0 and rw.planter().detail == "low"
			and low_bands.size() < medium_bands.size())
	# A tree is its impostor from the first metre at every detail (the library holds no tree meshes).
	check("detail medium: a tree is its impostor alone (%s)" % [tree_bands], tree_bands.size() == 1)
	room.host.set_setting("detail", "high")
	for i in 4:
		room.host.step(0.25)
	check("detail high: a tree is its impostor alone (%s)" % [rw.planter().bands("oak_a")],
			rw.planter().bands("oak_a").size() == 1 and rw.planter().bands("oak_a@wood").size() == 1)
	room.host.set_setting("detail", "medium")
	# Season: the time of year the plants show, and the verges' flowers (none of summer's in winter).
	room.host.set_setting("season", "winter")
	room.host.step(0.1)
	var phase := float(rw.season_phase())
	var b := Builder.new(rw.route(), XS.new(rw.route()))
	b.season = Plan.WINTER
	var j16 := float(rw.junctions()["16"])
	var summer_flowers := 0
	for k in range(int((j16 - 1500.0) / Builder.CHUNK), int((j16 + 1500.0) / Builder.CHUNK)):
		var fl: Dictionary = b.build(k, 0)["flora"]
		for key: String in ["poppy", "oxeye_daisy", "cow_parsley", "rape_flowering", "crop_ripe"]:
			if fl.has(key):
				summer_flowers += (fl[key][0] as PackedFloat32Array).size() / 16
	check("winter: the plants' year at %.2f, no summer flowers or crops near J16 (%d)" % [phase, summer_flowers],
			absf(phase - float(Roadway.SEASON_PHASE["winter"])) < 0.01 and summer_flowers == 0)
	room.host.set_setting("season", "summer")
	var km0 := float(rw.current_km())
	room.host.set_setting("direction", "southbound")
	room.host.step(0.1)
	var s0 := float(rw.current_km())
	for i in 10:
		room.host.step(0.2)
	check("southbound goes down the route (%.3f -> %.3f), on the other carriageway (x %.1f)" % [s0,
			float(rw.current_km()), float(rw.car_pose()["x"])], float(rw.current_km()) < s0 - 0.02
			and float(rw.car_pose()["x"]) > 0.0)
	room.host.set_setting("cabin", "saloon")
	room.host.step(0.1)
	await process_frame
	check("the saloon cabin with the road still there", room.host.system("motorway") != null
			and room.find_child("RoadWorld", true, false) != null)
	room.host.set_setting("cabin", "gt_2004")
	await process_frame
	rw = room.host.system("motorway")
	room.host.step(0.1)
	# Under a bridge: the rain beds dip.
	room.host.set_setting("direction", "northbound")
	room.host.set_setting("weather", "rain")
	var i := 10
	while int(rw.overbridge_kind(i)) == Route.BRIDGE_FOOT:
		i += 1
	rw.act("jump_km", {"km": float(rw.overbridge_km(i))})
	room.host.step(0.4)
	check("under a road bridge the rain beds dip (shelter %.2f)" % float(rw.bridge_shelter()),
			bool(rw.under_bridge()) and float(rw.bridge_shelter()) < 0.65)
	check("speed reads for the cabin (%.0f mph)" % float(rw.speed_mph()), float(rw.speed_mph()) > 30.0)
