extends SceneTree

## Render only the rooms that ship. No user environments, actual films or headset camera.
## godot --xr-mode off --path app --script res://tools/room_cards.gd -- [room_id ...]
## ROOM_PANORAMAS=1 renders four horizontal cube faces. ROOM_CARDS overrides the output folder.

const Main := preload("res://scripts/main.gd")
const Library := preload("res://scripts/env/env_library.gd")
const Showrooms := preload("res://scripts/env/showrooms.gd")
const Render := preload("res://tests/room_render.gd")
const SIZE := Vector2i(384, 216)
const FACE := 448


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Render.has_renderer():
		push_error("Room cards require a renderer. Use xvfb-run with Vulkan on a headless build host.")
		quit(1)
		return
	var panorama := OS.get_environment("ROOM_PANORAMAS") == "1"
	var out := OS.get_environment("ROOM_CARDS")
	if out == "":
		out = "res://ui/room_panoramas" if panorama else "res://ui/room_cards"
	DirAccess.make_dir_recursive_absolute(out)
	var only := OS.get_cmdline_user_args()
	var entries := Main.ENVIRONMENTS + Library.BUILT_IN + Library.document_rooms() + Showrooms.environments()
	var count := 0
	var failures := 0
	for e: Array in entries:
		var id := str(e[0])
		if id == "passthrough" or Library.is_hidden(id) or (not only.is_empty() and not only.has(id)):
			continue
		var path := out.path_join(id.replace(":", "_") + ".jpg")
		if OS.get_environment("ROOM_CARDS_SKIP") == "1" and FileAccess.file_exists(path):
			continue
		print("Drawing ", id)
		var start := Time.get_ticks_msec()
		var vc := Render.viewport(self, 90.0, Vector2i.ONE * FACE * 2) if panorama else Render.viewport(self, 82.0, SIZE * 2)
		vc[1].far = 9000.0
		var room := Library.instantiate(e)
		vc[0].add_child(room)
		var anchor: Transform3D = room.get_screen_anchor()
		var width := float(room.default_screen_width)
		var size := Vector2(width, width * 9.0 / 16.0)
		room.on_screen_changed(anchor, size)
		Render.set_light(anchor.origin, room.ambient_level)
		Render.stand_in(room, anchor, size)
		if "host" in room and room.host != null:
			room.host.auto = false
			room.host.snapshot_override = {"open": true, "playing": true, "position": 600.0, "duration": 6000.0}
			for step in 16:
				room.host.step(0.1)
		# main.gd's XR default seat, expressed in the room's space.
		var flat := Vector3(anchor.origin.x, 0.0, anchor.origin.z)
		var eye := Vector3.UP * (Main.ROOM_EYE_HEIGHT + Main.SEAT_RISE)
		eye += flat.normalized() * minf(flat.length() * Main.SEAT_NEARER, Main.SEAT_NEARER_MAX)
		# Turn the head, keeping the seat. The window distinguishes journeys in the same
		# carriage. The showrooms lay their exhibits out around the viewer.
		var look := anchor.origin
		var category := Library.category_of(id)
		if category in ["drive", "train", "journey"]:
			look = eye + (look - eye).rotated(Vector3.UP, deg_to_rad(-34.0))
		elif Showrooms.is_showroom(id) and not id.begins_with("showroom:sky"):
			look = eye + Vector3.RIGHT
		elif category == "tv":
			# Television interiors have bright walls very close to the screen.
			vc[0].get_child(0).environment.tonemap_exposure = 0.38
			if id == "pillow_fort_1993":
				# Look a little lower under the fort's sheet.
				look.y -= 0.28
		var img: Image
		if panorama:
			# Front, right, back, left. Stay level to keep the four edges coincident.
			img = Image.create_empty(FACE * 4, FACE, false, Image.FORMAT_RGB8)
			var front := flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
			for i in 4:
				var face := await Render.capture(self, vc, eye, eye + front.rotated(Vector3.UP, -i * PI / 2.0))
				face.resize(FACE, FACE, Image.INTERPOLATE_LANCZOS)
				img.blit_rect(face, Rect2i(0, 0, FACE, FACE), Vector2i(i * FACE, 0))
		else:
			img = await Render.capture(self, vc, eye, look)
			img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		if img.save_jpg(path, 0.82 if panorama else 0.9) != OK:
			push_error("Cannot write " + path)
			failures += 1
		else:
			count += 1
			print("Saved ", id, " in ", Time.get_ticks_msec() - start, " ms")
		await Render.close(self, vc)
	print("Rendered %d cards, %d failed" % [count, failures])
	quit(failures)
