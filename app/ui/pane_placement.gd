extends RefCounted

## Saved windows follow the new viewing position and heading, ignoring head tilt.
## Only geometry is stored. A placement cannot start a stream or launch an app.
const SECTION := "window_positions"
const LIMIT := 32


static func _frame(head: Node3D) -> Transform3D:
	var forward := -head.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	return Transform3D(Basis.looking_at(forward.normalized(), Vector3.UP), head.global_position)


static func save(settings: RefCounted, key: String, head: Node3D, pane: Node3D) -> void:
	if head == null or settings == null or key.is_empty():
		return
	var data := capture(head, pane)
	if data.is_empty():
		settings.set_value(SECTION, key, null)
		return
	var keys: PackedStringArray = settings.get_keys(SECTION)
	if keys.size() >= LIMIT and not keys.has(key):
		settings.set_value(SECTION, keys[0], null)
	settings.set_value(SECTION, key, data)


static func capture(head: Node3D, pane: Node3D) -> Dictionary:
	if head == null:
		return {}
	var pose := _frame(head).affine_inverse() * pane.global_transform
	return {"pose": pose, "width": pane.width} if _valid(pose) else {}


static func restore(settings: RefCounted, key: String, head: Node3D, pane: Node3D) -> bool:
	if head == null or settings == null or key.is_empty():
		return false
	return apply(head, pane, settings.get_value(SECTION, key, {}))


static func apply(head: Node3D, pane: Node3D, data: Variant) -> bool:
	if head == null:
		return false
	if not data is Dictionary or not data.get("pose") is Transform3D or not _valid(data["pose"]):
		return false
	var width: Variant = data.get("width")
	if not (width is float or width is int) or not is_finite(width) or width <= 0.0:
		return false
	pane.set_width(width)
	var pose: Transform3D = data["pose"]
	pane.global_transform = _frame(head) * pose.orthonormalized()
	return true


static func _valid(pose: Transform3D) -> bool:
	var distance := pose.origin.length()
	return pose.is_finite() and distance >= 0.2 and distance <= 7.0 and pose.origin.z < 0.0 \
			and absf(pose.basis.determinant() - 1.0) < 0.01 and pose.basis.z.dot(-pose.origin) > 0.0


static func clear(settings: RefCounted) -> void:
	for key: String in settings.get_keys(SECTION):
		settings.set_value(SECTION, key, null)
