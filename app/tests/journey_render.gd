extends SceneTree

## Pictures of a journey room's moments (the journeys that never were: docs/fantasy-journeys-ideas.md), one for each
## entry of a list. Not a test (no test_ prefix): the pictures are judged by eye.
## JOURNEY_SHOTS: a JSON file {"doc": "res://environments/<room>.env.json", "tag": "<prefix>", "shots": [...]}.
## A shot: {"name", "settings": {name: value}, "km": where on the line, "back": true (the return leg), "leg": n (the journey's leg: 2 is a later run), "stage": n (the journey's stage, as a real way back keeps it),
##   "state": "pre" | "film" | "paused" | "credits", "run": seconds driven before the picture, "sun": true (then on
##   to where the sun is on the train),
##   "look": [x, y, z] (from the seat; default ahead) or "sighting" (drives until one stands, then looks at it),
##   "eye": [x, y, z], "fov": degrees}
## "start": {name: value}: settings given before anything is drawn.
## ENV_SHOTS: where the pictures go.
## VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a godot --xr-mode off --path app --script
##   res://tests/journey_render.gd

const RoomRender := preload("res://tests/room_render.gd")
const EnvDoc := preload("res://scripts/env/env_doc.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("JOURNEY_SHOTS")))
	var r: Dictionary = EnvDoc.load_file(str(plan["doc"]))
	var doc: Dictionary = r["doc"]
	var tag := str(plan.get("tag", "journey"))
	var amb := float(doc["room"].get("ambient", 0.14))
	var vc := await RoomRender.open(self, doc, 95.0)
	var cam: Camera3D = vc[1]
	cam.far = 9000.0
	var room: Node = vc[2]
	var host: Node = room.host
	# Settings from the start (a cabin: changing one later is slow under a software renderer).
	for k: String in plan.get("start", {}):
		host.set_setting(k, plan["start"][k])
	var hr: Node = host.system("motorway")
	var sc := Vector3(float(doc["screen"]["center"][0]), float(doc["screen"]["center"][1]), float(doc["screen"]["center"][2]))
	for shot: Dictionary in plan["shots"]:
		for k: String in shot.get("settings", {}):
			host.set_setting(k, shot["settings"][k])
		host.step(0.05)
		var fx: RefCounted = hr.fantasy()
		# "leg": n (0 the way out, 1 the way back, 2 a later run out...): the journey turned that many times.
		var want_leg := int(shot.get("leg", -1))
		var back := bool(shot.get("back", false)) or (want_leg >= 0 and want_leg % 2 == 1)
		if shot.has("km"):
			while want_leg >= 0 and int(fx.leg) < want_leg:
				fx.turned()
			if back and int(fx.leg) % 2 == 0:
				fx.turned()
			hr.set("_dir", -1.0 if back else 1.0)
			hr.act("jump_km", {"km": float(shot["km"])})
			hr.set("_dir", -1.0 if back else 1.0)
		if shot.has("stage"):
			# The stage a real journey would be in by here (a way back keeps the last one it reached).
			fx.stage = int(shot["stage"])
			hr.set("_look_due", true)
		var state := str(shot.get("state", "film"))
		match state:
			"pre":
				RoomRender.set_light(sc, amb)
				RenderingServer.global_shader_parameter_set("screen_glow", 0.0)
				host.snapshot_override = {"open": false}
			"paused":
				RoomRender.set_light(sc, amb * 0.6)
				RenderingServer.global_shader_parameter_set("screen_glow", 0.6)
				host.snapshot_override = {"open": true, "playing": false, "position": 600.0, "duration": 6000.0}
			"credits":
				RoomRender.set_light(sc, amb * 0.6)
				RenderingServer.global_shader_parameter_set("screen_glow", 0.3)
				host.snapshot_override = {"open": true, "playing": true, "position": 5990.0, "duration": 6000.0,
						"credits": true}
			_:
				RoomRender.set_light(sc, amb * 0.35)
				RenderingServer.global_shader_parameter_set("screen_glow", 0.92)
				host.snapshot_override = {"open": true, "playing": true, "position": 600.0, "duration": 6000.0}
		hr.plant_near_now(15)
		var steps := int(float(shot.get("run", 12.0)) / 0.1)
		for i in steps:
			host.step(0.1)
			if i % 10 == 0:
				await process_frame
		if bool(shot.get("sun", false)):
			# On to where the sun is on the train.
			for i in 900:
				if float(fx.sun_reach) > 0.9:
					break
				host.step(0.1)
		var eye := Vector3(0.0, 1.15, 0.0)
		if shot.has("eye"):
			eye = Vector3(float(shot["eye"][0]), float(shot["eye"][1]), float(shot["eye"][2]))
		var look := Vector3(0.0, 1.1, -3.0)
		if shot.get("look") is Array:
			look = Vector3(float(shot["look"][0]), float(shot["look"][1]), float(shot["look"][2]))
		elif str(shot.get("look", "")) == "sighting":
			var found := false
			for i in 6000:
				host.step(0.1)
				if fx.sighting() != null:
					var at: Vector3 = (hr.car_pose()["transform"] as Transform3D).affine_inverse() * ((fx.sighting() as Vector3) - Vector3(float(hr.get("_rebase_x")), 0.0, float(hr.get("_rebase_z"))))
					if at.length() < float(shot.get("within", 45.0)) or at.z > -6.0:
						look = at + Vector3(0.0, float(shot.get("lift", 0.5)), 0.0)
						found = true
						print("%s: the sighting at %s (room), %.0f m" % [shot["name"], at, at.length()])
						break
				if i % 20 == 0:
					await process_frame
			if not found:
				print("%s: NO SIGHTING" % shot["name"])
		hr.plant_near_now(15)
		host.step(0.02)
		cam.fov = float(shot.get("fov", 95.0))
		await process_frame
		await RoomRender.shot(self, vc, eye, look, "%s_%s" % [tag, shot["name"]])
		# What the view from the seat costs: the draw calls and triangles of the picture's own viewport.
		var vp_rid: RID = (vc[0] as SubViewport).get_viewport_rid() if vc[0] is SubViewport else get_root().get_viewport_rid()
		print("%s: km %.1f, leg %d, show %.2f, light %.2f, state %s; %d draws, %d triangles in view" % [shot["name"],
				float(hr.current_km()), int(fx.leg), float(fx.show), float(fx.light_level), state,
				RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	await RoomRender.close(self, vc)
	quit()
