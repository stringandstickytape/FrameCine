extends RefCounted
## Reversible railway timetable. Positions in metres, times in seconds from departure.
## Keep acceleration and speed bounded even if the film would require an impossible trip.
const LIMIT := 35.0
const ACCEL := 0.8
const STOP := 18.0
const TRANSFER := 45.0
var runs: Array[Dictionary] = []
var minimum := 0.0
var duration := 0.0


func build(lines: Dictionary, legs: Array, seconds: float) -> bool:
	runs.clear()
	minimum = 0.0
	duration = 0.0
	if legs.is_empty() or legs.size() > 8 or not is_finite(seconds) or seconds <= 0:
		return false
	var distance := 0.0
	var last := ""
	for i in legs.size():
		var leg: Variant = legs[i]
		if not leg is Dictionary or not lines.has(leg.get("room")):
			return false
		var line: Dictionary = lines[leg.room]
		var a: int = line.names.find(leg.get("origin", ""))
		var b: int = line.names.find(leg.get("dest", ""))
		if a < 0 or b < 0 or a == b or (i > 0 and last != leg.origin):
			return false
		last = leg.dest
		var dir := signi(b - a)
		var calls := {leg.origin: true, leg.dest: true}
		var start := a
		for end in range(a + dir, b + dir, dir):
			if end != b and not leg.get("local", true):
				continue
			calls[line.names[end]] = true
			var p := float(line.metres[start])
			var q := float(line.metres[end])
			var length := absf(p - q)
			if length < 1.0:
				return false
			var speed := minf(LIMIT, sqrt(length * ACCEL))
			var ramp := speed / ACCEL
			var travel := length / speed + ramp
			var dwell := STOP if end != b else (TRANSFER if i < legs.size() - 1 else 0.0)
			runs.append({"leg": i, "a": p, "b": q, "dir": dir, "stop": end, "calls": calls,
					"ramp": ramp, "travel": travel, "dwell": dwell})
			minimum += travel + dwell
			distance += length
			start = end
	if seconds < minimum:
		return false
	for r in runs:
		r.start = duration
		var length := absf(r.b - r.a)
		r.travel += (seconds - minimum) * length / distance
		r.speed = length / (r.travel - r.ramp)
		duration += r.travel + r.dwell
	duration = seconds
	return true


func sample(seconds: float) -> Dictionary:
	var t := clampf(seconds, 0.0, duration)
	for r in runs:
		var at: float = t - r.start
		if at >= r.travel + r.dwell and not is_same(r, runs.back()):
			continue
		var left := maxf(0.0, r.travel - at)
		var v: float = r.speed
		var s: float = r.a + r.dir * v * (at - 0.5 * r.ramp)
		if at < r.ramp:
			v *= at / r.ramp
			s = r.a + r.dir * 0.5 * v * at
		elif left <= r.ramp:
			v *= left / r.ramp
			s = r.b - r.dir * 0.5 * v * left
		var stood := left < 0.00001
		return {"leg": r.leg, "metres": s, "speed": v, "dir": r.dir, "calls": r.calls,
				"station": r.stop if stood else -1, "dwell": maxf(0.0, r.travel + r.dwell - at) if stood else 0.0}
	return {}


## Invert the monotone part of the active leg for a tap on the carriage map.
func time_at(leg: int, metres: float) -> float:
	var best := INF
	var result := 0.0
	for r in runs:
		if r.leg != leg:
			continue
		var length := absf(r.b - r.a)
		var x := clampf((metres - r.a) * r.dir, 0.0, length)
		var diff := absf(metres - (r.a + x * r.dir))
		if diff >= best:
			continue
		best = diff
		var ramp_distance: float = 0.5 * r.speed * r.ramp
		var t: float = x / r.speed + 0.5 * r.ramp
		if x <= ramp_distance:
			t = sqrt(2.0 * x * r.ramp / r.speed)
		elif length - x <= ramp_distance:
			t = r.travel - sqrt(2.0 * (length - x) * r.ramp / r.speed)
		result = r.start + t
	return result
