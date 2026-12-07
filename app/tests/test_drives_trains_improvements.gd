extends "res://tests/env_builder_harness.gd"

## End-to-end verification of the 10 drive & train appearance, audio, UX, and performance improvements:
##   1. Stereo-safe cyclopean foliage cards, 3D crown shading & early discard
##   2. Clear-weather RainPane skip & speed-coupled windscreen / coach wiper alignment
##   3. Dedicated coastal/lake water shader & coastal sea on Route Map
##   4. Cabin daylight sync on all 11 drives, sleeper tunnel-light X alignment, no ghost car parts in trains
##   5. Viaduct downward arch soffits, anti-shimmer OHLE wires, passing train + own carriages, level crossings,
##      dynamic signals, merged station name boards
##   6. Railway bridge audio (journey.bridge), dynamic passing spatial audio, carriage-mapped rain points,
##      distance-locked tunnels
##   7. ASTC 4x4 .mtex cards, static cross-room card cache, _marsh preload
##   8. Global hill_* shader uniforms, pooled Texture2DArray ground cover, chunk visibility_range_end, draw budgets
##   9. M1 touring coach (tour_bus), hillroad traffic car-following + contact shadows / night headlamp pools
##  10. Sun disc, bend chevrons & verge posts, 1-draw ambient birds/motes, night-only carriage window reflections,
##      railway-native Route Map (next-stop status, unshaded bezel, station click snap)
##
## godot --headless --xr-mode off --path app --script res://tests/test_drives_trains_improvements.gd

const HillRoad := preload("res://scripts/env/systems/hillroad.gd")
const Rail := preload("res://scripts/env/systems/hillroad_rail.gd")
const Roadway := preload("res://scripts/env/systems/roadway.gd")
const WaterShader := preload("res://shaders/env_hillroad_water.gdshader")
const WireShader := preload("res://shaders/env_hillroad_wire.gdshader")
const CardArrayShader := preload("res://shaders/env_hillroad_card_array.gdshader")

const DRIVES := [
	"m1_grand_tour", "kirkstone_pass", "snake_pass", "garden_drive", "exmoor_coast",
	"north_york_moors", "llanberis_pass", "new_forest", "hartside_winter", "norfolk_coast", "enchanted_forest",
]
const TRAINS := [
	"settle_carlisle", "hope_valley", "dawlish_sea_wall", "cambrian_coast",
	"conwy_valley", "durham_berwick", "night_train_evermere", "bernina_line",
]


func run_tests() -> void:
	test_name = "test_drives_trains_improvements"
	_check_globals_and_assets()
	_check_room_docs()
	await _check_m1_coach_and_daylight()
	await _check_coastal_railway_and_map()
	await _check_hillroad_features_and_traffic()
	await _check_sleeper_and_night_reflections()


func _check_globals_and_assets() -> void:
	for g: String in ["hill_sun_dir", "hill_sun_colour", "hill_sky_colour", "hill_haze_colour", "hill_env",
			"hill_beam_at", "hill_viewer_world", "hill_sun_world", "hill_room_inv_x", "hill_room_inv_y", "hill_room_inv_z"]:
		check("global uniform %s declared in project.godot" % g, ProjectSettings.has_setting("shader_globals/" + g))
	var mtex_count := 0
	var png_count := 0
	for f: String in DirAccess.get_files_at(HillRoad.CARD_DIR):
		if f.ends_with(".mtex"):
			mtex_count += 1
		elif f.ends_with(".png"):
			png_count += 1
	# (111 when the check was written; the journeys that never were added theirs. None is left as a .png.)
	check("all the flora cards packed as .mtex (%d .mtex, %d .png)" % [mtex_count, png_count],
			mtex_count >= 111 and png_count == 0)
	var card_inc := FileAccess.get_file_as_string("res://shaders/env_hillroad_card.gdshaderinc")
	check("card shader uses cyclopean hill_viewer_world and flips own (not facing) with early discard",
			card_inc.contains("hill_viewer_world") and card_inc.contains("dot(own, facing)")
			and card_inc.contains("if (t.a < 0.45)"))


func _check_room_docs() -> void:
	for id: String in DRIVES:
		var r := EnvDoc.load_file("res://environments/%s.env.json" % id)
		var doc: Dictionary = r["doc"]
		var light_p := _sys_params(doc, "light", "")
		var dl: Variant = light_p.get("daylight", null)
		check("%s: light.daylight bound to journey.daylight" % id,
				dl is Dictionary and str((dl as Dictionary).get("bind", "")) == "journey.daylight")
	for id: String in TRAINS:
		var r := EnvDoc.load_file("res://environments/%s.env.json" % id)
		var doc: Dictionary = r["doc"]
		var bridge_p := _sys_params(doc, "sound_bed", "bridge")
		var b_lvl: Variant = bridge_p.get("level", null)
		check("%s: bridge sound bed uses rail_bridge bound to journey.bridge" % id,
				str(bridge_p.get("sound", "")) == "rail_bridge"
				and b_lvl is Dictionary and str((b_lvl as Dictionary).get("bind", "")) == "journey.bridge")
		var rg_p := _sys_params(doc, "sound_bed", "rain_glass")
		var pts: Variant = rg_p.get("points", null)
		check("%s: rain_glass points mapped by setting.carriage for rail_sleeper" % id,
				pts is Dictionary and str((pts as Dictionary).get("bind", "")) == "setting.carriage"
				and ((pts as Dictionary).get("map", {}) as Dictionary).has("rail_sleeper"))


func _sys_params(doc: Dictionary, sys_name: String, sys_id: String) -> Dictionary:
	for s: Variant in doc.get("systems", []):
		if s is Dictionary and str((s as Dictionary).get("system", "")) == sys_name:
			if sys_id == "" or str((s as Dictionary).get("id", "")) == sys_id:
				return (s as Dictionary).get("params", {})
	return {}


func _check_m1_coach_and_daylight() -> void:
	var r := EnvDoc.load_file("res://environments/m1_grand_tour.env.json")
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	room.host.auto = false
	await process_frame
	var rw: Node = room.host.system("motorway")
	var weather: Node = room.host.system("weather")
	room.host.set_setting("weather", "clear")
	for i in 12:
		room.host.step(0.5)
	check("M1 clear weather hides RainPane", weather.pane() != null and not (weather.pane() as Node3D).visible)
	room.host.set_setting("weather", "rain")
	for i in 12:
		room.host.step(0.5)
	check("M1 rain shows RainPane", weather.pane() != null and (weather.pane() as Node3D).visible)
	# Daylight sync on M1.
	room.host.set_setting("time_of_day", "afternoon")
	room.host.step(0.2)
	var day_sig := float(room.host.signals.values.get("journey.daylight", -1.0))
	room.host.set_setting("time_of_day", "night")
	room.host.step(0.2)
	var night_sig := float(room.host.signals.values.get("journey.daylight", -1.0))
	check("M1 publishes journey.daylight (afternoon %.2f > night %.2f)" % [day_sig, night_sig],
			day_sig > 0.7 and night_sig < 0.15)
	# Sun disc in clear afternoon.
	room.host.set_setting("time_of_day", "afternoon")
	room.host.set_setting("weather", "clear")
	for i in 12:
		room.host.step(0.5)
	var sky: Node = room.host.system("sky")
	check("M1 clear afternoon drives sky sun_disc > 0.4 (%.2f)" % float(sky.params.get("sun_disc", 0.0)),
			float(sky.params.get("sun_disc", 0.0)) > 0.4)
	# Touring coach on M1: compare height above tarmac at each pose's own chainage.
	var cp: Dictionary = rw.call("car_pose")
	var car_h := ((cp["transform"] as Transform3D).origin.y) - float(rw.route().road_level(float(cp["s"])))
	room.host.set_setting("cabin", "tour_bus")
	await process_frame
	rw = room.host.system("motorway")
	room.host.step(0.1)
	var bp: Dictionary = rw.call("car_pose")
	var bus_h := ((bp["transform"] as Transform3D).origin.y) - float(rw.route().road_level(float(bp["s"])))
	var ws := room.find_child("WindscreenGlass", true, false) as MeshInstance3D
	var ws_mat := ws.material_override as ShaderMaterial if ws != null else null
	check("M1 tour_bus raises deck (+%.2f m) and aligns coach windscreen aspect (%.2f)" % [
			bus_h - car_h, float(ws_mat.get_shader_parameter("aspect")) if ws_mat != null else -1.0],
			absf((bus_h - car_h) - 0.88) < 0.05 and ws_mat != null
			and absf(float(ws_mat.get_shader_parameter("aspect")) - 2.0) < 0.05)
	room.queue_free()
	await process_frame


func _check_coastal_railway_and_map() -> void:
	var r := EnvDoc.load_file("res://environments/dawlish_sea_wall.env.json")
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	room.host.auto = false
	await process_frame
	var hr: Node = room.host.system("motorway")
	var rail: RefCounted = hr.rail()
	if rail != null:
		rail.build_all()
	# No ghost car cockpit nodes in rail carriages.
	var ghosts := []
	for g: String in ["DashScreen", "SpeedoNeedle", "TachoNeedle", "WindscreenGlass", "WiperLeft", "WiperRight"]:
		if room.find_child(g, true, false) != null:
			ghosts.append(g)
	check("rail carriage has zero ghost car cockpit nodes (%s)" % [ghosts], ghosts.is_empty())
	# Dedicated water shader + sea_level() + coastal ambient birds.
	var sea_mi := room.find_child("Sea", true, false) as MeshInstance3D
	var sea_mat := sea_mi.mesh.surface_get_material(0) as ShaderMaterial if sea_mi != null and sea_mi.mesh != null else null
	check("Dawlish Sea uses dedicated env_hillroad_water.gdshader & sea_level() > -1",
			sea_mat != null and sea_mat.shader == WaterShader and float(hr.call("sea_level")) > -1.0)
	check("coastal route spawns 1-draw AmbientBirds", room.find_child("AmbientBirds", true, false) != null)
	# Railway upgrades: crossings, own carriages, dynamic signals, merged name boards (0 StandardMaterial3D boards),
	# distance culling, route_summary(), passing_pos_room().
	check("Dawlish renders baked OSM level crossings (%d)" % int(rail.crossings_count), int(rail.crossings_count) >= 1)
	check("own train carriages built (OwnCar_0..3) and in env_outside",
			room.find_child("OwnCar_0", true, false) != null
			and room.find_child("OwnCar_0", true, false).is_in_group("env_outside"))
	check("dynamic signals MultiMesh SignalAspects present", room.find_child("SignalAspects", true, false) != null)
	var std_boards := 0
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh != null and m.mesh.get_surface_count() > 0 and m.mesh.surface_get_material(0) is StandardMaterial3D \
				and (str(m.name).begins_with("Board") or str(m.name).begins_with("NameBoard")):
			std_boards += 1
	check("station name boards merged into Surf (0 StandardMaterial3D boards)", std_boards == 0)
	var track_mi := room.find_child("Track_0", true, false) as MeshInstance3D
	check("Track_0 has visibility_range_end > 1000 (%.0f)" % (track_mi.visibility_range_end if track_mi != null else 0.0),
			track_mi != null and track_mi.visibility_range_end > 1000.0)
	# Verify viaduct arch soffit downward normals via Surf.quad(keep_down=true).
	var surf = Rail.Surf.new()
	surf.quad(Vector3(0, 5, 0), Vector3(0, 5, -1), Vector3(1, 5, -1), Vector3(1, 5, 0),
			Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, 0.0, 1.0, true)
	check("Surf.quad(keep_down=true) preserves downward soffit normal (%s)" % surf.n[0], surf.n[0].y < -0.9)
	# Route summary & Route Map railway UI + unshaded bezel.
	var summary: Dictionary = rail.call("route_summary")
	check("rail.route_summary() reports stations, spans, and next_stop",
			(summary.get("stations", []) as Array).size() >= 3 and summary.has("next_stop"))
	var rm_case := room.find_child("RouteMapCase", true, false) as MeshInstance3D
	check("RouteMapCase uses unshaded material (not PBR StandardMaterial3D)",
			rm_case != null and not (rm_case.material_override is StandardMaterial3D))
	var rm_status := room.find_child("RouteMapStatus", true, false) as Label3D
	room.host.step(1.2)
	check("railway RouteMapStatus shows next stop or dwell (%s)" % (rm_status.text if rm_status != null else "null"),
			rm_status != null and (rm_status.text.begins_with("At ") or rm_status.text.begins_with("Next:")))
	# OHLE wire shader check on Hope Valley (electrified).
	room.queue_free()
	await process_frame
	var hv := EnvDoc.load_file("res://environments/hope_valley.env.json")
	var hv_room: Node3D = EnvRoom.new()
	hv_room.doc = hv["doc"]
	root.add_child(hv_room)
	hv_room.host.auto = false
	await process_frame
	# The wires far from the train are the worker's (hillroad_rail.gd, "The line built a stretch at a time").
	hv_room.host.system("motorway").rail().build_all()
	var wire_shader_ok := false
	for mi in hv_room.find_children("Wires_*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh != null:
			for s in m.mesh.get_surface_count():
				var sm := m.mesh.surface_get_material(s) as ShaderMaterial
				if sm != null and sm.shader == WireShader:
					wire_shader_ok = true
	check("electrified OHLE wires use anti-shimmer env_hillroad_wire.gdshader", wire_shader_ok)
	hv_room.queue_free()
	await process_frame


func _check_hillroad_features_and_traffic() -> void:
	var r := EnvDoc.load_file("res://environments/snake_pass.env.json")
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	room.host.auto = false
	await process_frame
	var hr: Node = room.host.system("motorway")
	hr.plant_all_now()
	room.host.step(0.05)
	await process_frame
	# Pooled Texture2DArray ground-cover cards.
	var has_pool := false
	for mmi in room.find_children("Cards_*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null:
			var sm := mm.mesh.surface_get_material(0) as ShaderMaterial
			if sm != null and sm.shader == CardArrayShader:
				has_pool = true
				break
	check("hillroad ground-cover cards pooled into env_hillroad_card_array.gdshader", has_pool)
	check("hillroad builds bend chevrons and verge posts",
			room.find_child("RoadChevrons_*", true, false) != null
			and room.find_child("VergePosts_*", true, false) != null)
	# Traffic contact shadows + night-only headlamp pools + car-following anti-clip.
	var shadows := room.find_child("HillTrafficShadows", true, false) as MultiMeshInstance3D
	var pools := room.find_child("HillTrafficHeadPools", true, false) as MultiMeshInstance3D
	room.host.set_setting("time_of_day", "afternoon")
	room.host.set_setting("weather", "clear")
	room.host.set_setting("traffic", 1.0)
	for i in 6:
		room.host.step(0.25)
	check("traffic contact shadows present & night head-pools hidden in clear afternoon",
			shadows != null and pools != null and not pools.visible)
	room.host.set_setting("time_of_day", "night")
	for i in 6:
		room.host.step(0.25)
	check("traffic night head-pools visible at night", pools != null and pools.visible)
	# Verify car-following keeps all oncoming vehicles safely separated over 5 minutes.
	var tr: Node = hr.call("traffic")
	var min_gap := INF
	for i in 1200:
		room.host.step(0.25)
		var vs: Array = tr.call("vehicles")
		for a in vs.size():
			for b in range(a + 1, vs.size()):
				var va: Dictionary = vs[a]
				var vb: Dictionary = vs[b]
				var ds := absf(float(va["s"]) - float(vb["s"]))
				var needed := (float(va.get("length", 4.5)) + float(vb.get("length", 4.5))) * 0.5
				min_gap = minf(min_gap, ds - needed)
	check("hillroad traffic car-following prevents oncoming collisions (min gap %.2f m)" % min_gap, min_gap > 5.0)
	room.queue_free()
	await process_frame


func _check_sleeper_and_night_reflections() -> void:
	var r := EnvDoc.load_file("res://environments/night_train_evermere.env.json")
	var room: Node3D = EnvRoom.new()
	room.doc = r["doc"]
	root.add_child(room)
	room.host.auto = false
	await process_frame
	room.host.step(0.2)
	var refl := room.find_child("WindowReflectLeft", true, false) as MeshInstance3D
	check("night train shows subtle window reflections at night", refl != null and refl.visible)
	check("Night Train to Evermere spawns AmbientMotes", room.find_child("AmbientMotes", true, false) != null)
	# Switch to clear afternoon: reflections hide cleanly!
	room.host.set_setting("time_of_day", "afternoon")
	room.host.set_setting("weather", "clear")
	for i in 12:
		room.host.step(0.3)
	check("carriage window reflections hide in daylight", refl != null and not refl.visible)
	# Switch to sleeper car: seat_left updates to -0.625 (and hill_beam_at.w when renderer active).
	room.host.set_setting("carriage", "rail_sleeper")
	for i in 4:
		room.host.step(0.1)
		await process_frame
	var hr: Node = room.host.system("motorway")
	var seat_l := float(hr.params["seat_left"])
	var beam: Variant = RenderingServer.global_shader_parameter_get("hill_beam_at")
	var beam_ok := not (beam is Vector4) or absf((beam as Vector4).w - (-0.625)) < 0.02
	check("sleeper carriage sets seat_left / tunnel carriage_x to -0.625 (%.3f)" % seat_l,
			absf(seat_l - (-0.625)) < 0.02 and beam_ok)
	room.queue_free()
	await process_frame
