extends RefCounted

## Track yaw and pitch only. Small movements leave the text at rest. In turn
## mode a glance must last before the band moves, then the band follows until
## the viewer settles so a continuous turn doesn't cause repeated jumps.
const MODES := ["original", "follow", "turn"]
const FOLLOW_ZONE := deg_to_rad(6.0)
const TURN_ZONE := deg_to_rad(21.0)
const TURN_DELAY := 0.15
const SETTLED := deg_to_rad(1.0)
const TAU_SECONDS := 0.15
const MAX_RATE := deg_to_rad(120.0)
const PITCH_LIMIT := deg_to_rad(85.0)

var angles := Vector2.ZERO
var turn_zone := TURN_ZONE
var _placed := false
var _moving := false
var _away := 0.0


func reset() -> void:
	_placed = false
	_moving = false
	_away = 0.0


func update(mode: String, forward: Vector3, delta: float) -> bool:
	# At the poles the projected forward vector has no reliable heading.
	var yaw := angles.x if _placed else 0.0
	if Vector2(forward.x, forward.z).length_squared() > 0.0025:
		yaw = atan2(forward.x, -forward.z)
	var pitch := clampf(asin(clampf(forward.y, -1.0, 1.0)), -PITCH_LIMIT, PITCH_LIMIT)
	if not _placed:
		angles = Vector2(yaw, pitch)
		_placed = true
		return true
	var error := Vector2(wrapf(yaw - angles.x, -PI, PI), pitch - angles.y)
	var distance := error.length()
	# A hitch or returning from the dashboard shouldn't consume the dwell time.
	var dt := clampf(delta, 0.0, 0.05)
	if not _moving:
		if mode == "turn":
			_away = _away + dt if distance >= turn_zone else 0.0
			_moving = _away >= TURN_DELAY
		else:
			_moving = distance >= FOLLOW_ZONE
		if not _moving:
			return false
		_away = 0.0
	if distance < SETTLED:
		_moving = false
		return false
	angles += (error * (1.0 - exp(-dt / TAU_SECONDS))).limit_length(MAX_RATE * dt)
	angles.x = wrapf(angles.x, -PI, PI)
	return true


func basis(forward: Vector3) -> Basis:
	if not _placed:
		update("follow", forward, 0.0)
	return Basis(Vector3.UP, -angles.x) * Basis(Vector3.RIGHT, angles.y)
