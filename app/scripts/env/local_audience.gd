extends Node
## A local overlay, off on every launch. Room documents and network sessions have no audience data.
const Owl := preload("res://scripts/env/owl_mesh.gd")
const Comfort := preload("res://scripts/comfort/accessibility.gd")
const LIMIT := 16
const STEP := 1.0 / 24.0
var main: Node3D
var mode := 0
var places: Array[Transform3D] = []
var bodies: MultiMeshInstance3D
var heads: MultiMeshInstance3D
var _wait := 0.0
var _last_pose := Vector3(-1, -1, -1)
var moving := 0
var _room: Node3D


func _ready() -> void:
	main.environment_changed.connect(func(_id: String, _scale: float) -> void:
		if main.env != _room:
			reseat())
	main.features.seat.changed.connect(func(_seat: int) -> void: reseat())
	set_process(false)


func available() -> bool:
	return main.env != null and main.env.get("host") != null and main.env.host.system("hall") != null \
			and main.env.host.system("hall").get("L") != null and main.env.doc.get("room", {}).get("category") == "cinema" \
			and main.env.host.system("hall").get_script().resource_path.ends_with("/auditorium.gd")


func select(value: int) -> void:
	mode = clampi(value, 0, 2)
	reseat()


func reseat() -> void:
	for batch in [bodies, heads]:
		if is_instance_valid(batch):
			batch.visible = false
			batch.queue_free()
	bodies = null
	heads = null
	_room = main.env
	places.clear()
	set_process(false)
	if not mode or not available():
		return
	var hall: Node = _room.host.system("hall")
	var viewer: Vector3 = main.features.seat.seat_transform(main.features.seat.seat).origin
	var chairs: Array = hall.L.seat_transforms()
	var width := int(hall.L.per_row)
	var screen: Vector3 = _room.get_screen_anchor().origin
	var half := float(_room.doc.screen.size[0]) * 0.5
	var seats: Node = _room.host.system("seats")
	# Only aisle seats, clear of the viewer and outside the horizontal edges of the picture.
	for i in chairs.size():
		if i % width not in [0, width - 1]:
			continue
		if seats != null and (i in seats.params.get("broken", []) or i in seats.params.get("up", [])):
			continue
		var pos: Vector3 = chairs[i].origin
		var u := clampf((viewer.z - pos.z) / maxf(viewer.z - screen.z, 0.1), 0.0, 1.0)
		if pos.distance_to(viewer) < 1.8 or absf(pos.x - lerpf(viewer.x, screen.x, u)) < half * u + 0.85:
			continue
		places.append(chairs[i])
		if places.size() == LIMIT:
			break
	if places.is_empty():
		return
	bodies = _batch(false)
	heads = _batch(true)
	_wait = 0.0
	_last_pose = Vector3(-1, -1, -1)
	set_process(true)
	_process(STEP)


func _batch(head: bool) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = "OwlHeads" if head else "OwlBodies"
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Owl.make(head)
	mm.instance_count = places.size()
	node.multimesh = mm
	_room.add_child(node)
	return node


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not is_instance_valid(heads):
		return
	_wait = maxf(_wait + STEP, 0.0)
	var p: Node = main.player
	var t: float = p.get_position() if p.has_source() else 0.0
	var duration: float = p.get_duration() if p.has_source() else 0.0
	var credits := -1.0
	if duration >= _room.host.timeline.CREDITS_MIN_FILM:
		credits = duration - minf(duration * 0.1, 60.0 * float(_room.host.timeline.credits_minutes))
	if _room.host.timeline.state == "ended":
		t = duration
		credits = duration - 60.0
	var motion := 0.0 if Comfort.reduced else float(_room.host.setting("motion"))
	if _last_pose == Vector3(t, credits, motion):
		return
	_last_pose = Vector3(t, credits, motion)
	pose(t, credits, motion)


## A deterministic pose on pause, rewind or seek. Leave one pair at a time over the first
## minute of credits, stepping into the aisle and heading towards the back of the room.
func pose(t: float, credits: float, motion: float) -> void:
	moving = 0
	var remaining := places.size()
	var span := clampf(credits * 0.1, 0.5, 55.0)
	for i in places.size():
		var index := places.size() - 1 - i
		var away := 0.0
		if credits >= 0.0:
			away = clampf((t - credits - span * float(i) / places.size()) / minf(3.4, span / places.size()), 0.0, 1.0)
		if away >= 1.0 or (motion == 0.0 and away > 0.0):
			remaining -= 1
			continue
		var seat := places[index]
		var phase := float(index * 47 % 17)
		var settling := 1.0 - smoothstep(phase * 0.8, phase * 0.8 + 3.0, t)
		var turn := sin(PI * clampf((fmod(t + phase * 13.0, 53.0) - 49.0) / 4.0, 0.0, 1.0))
		var sway := 0.0
		if mode == 2:
			sway = sin(t * 2.8 + phase * 0.18) * smoothstep(0.0, 1.8, fmod(t + phase, 15.0)) \
					* (1.0 - smoothstep(5.0, 7.0, fmod(t + phase, 15.0)))
		if motion > 0.0 and (settling > 0.0 or turn > 0.0 or absf(sway) > 0.001 or away > 0.0):
			moving += 1
		var side := signf(seat.origin.x)
		var step_out := smoothstep(0.0, 0.6, away)
		var depart := smoothstep(0.5, 1.0, away)
		var root := seat.translated_local(Vector3(side * step_out * 0.63,
				0.48 + motion * (0.04 * settling + 0.05 * sin(away * PI * 6.0)) - 0.42 * smoothstep(0.22, 0.6, away), -0.04 + 1.25 * depart))
		root.basis *= Basis(Vector3.UP, -side * PI * (step_out + depart) * 0.5)
		root.basis *= Basis(Vector3.BACK, motion * (0.045 * sway + 0.06 * settling * side))
		var head := root.translated_local(Vector3(0, 0.7, 0))
		head.basis *= Basis(Vector3.UP, motion * side * (0.33 * turn + 0.42 * settling))
		head.basis *= Basis(Vector3.RIGHT, motion * (0.07 * sway - 0.12 * turn))
		bodies.multimesh.set_instance_transform(index, root)
		heads.multimesh.set_instance_transform(index, head)
		var light := lerpf(0.19, 0.42, settling * motion) * (1.0 - smoothstep(0.75, 1.0, away))
		var paint := Color(1.0, 0.86 + 0.14 * (index % 2), 0.74 + 0.13 * (index % 3)) * light
		paint.a = 1.0
		bodies.multimesh.set_instance_color(index, paint)
		heads.multimesh.set_instance_color(index, paint)
	heads.multimesh.visible_instance_count = remaining
	bodies.multimesh.visible_instance_count = remaining
