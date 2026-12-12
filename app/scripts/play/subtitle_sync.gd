extends RefCounted

## Each mark pairs a cue's original start with the media clock at the first spoken word.
## The estimate replaces any existing correction, so repeated previews cannot add it twice.
const MAX_DELAY := 30.0
const MIN_SPAN := 60.0
const MAX_MARKS := 24
var marks: Array[Vector2] = []


func mark(cue: float, heard: float) -> bool:
	if not is_finite(cue) or not is_finite(heard) or heard < 0 or absf(heard - cue) > MAX_DELAY or marks.size() >= MAX_MARKS:
		return false
	for pair in marks:
		if absf(pair.x - cue) < 0.001:
			return false
	marks.append(Vector2(cue, heard))
	return true


static func _median(values: Array[float]) -> float:
	values.sort()
	var i := values.size() >> 1
	return values[i] if values.size() % 2 else (values[i - 1] + values[i]) * 0.5


## Fit delay against the playback clock. A median of long-baseline slopes
## limits the influence of reaction time and avoids magnifying nearby taps.
func estimate(drift: bool) -> Dictionary:
	if marks.size() < 3:
		return {}
	var start := INF
	var end := -INF
	var slope := 0.0
	if drift:
		var slopes: Array[float] = []
		for a in marks:
			start = minf(start, a.y)
			end = maxf(end, a.y)
			for b in marks:
				if b.y - a.y >= MIN_SPAN:
					slopes.append(((b.y - b.x) - (a.y - a.x)) / (b.y - a.y))
		if slopes.is_empty():
			return {}
		slope = _median(slopes)
		if absf(slope) > 0.1:
			return {}
	else:
		start = 0.0
		end = 0.0
	var offsets: Array[float] = []
	for pair in marks:
		offsets.append(pair.y - pair.x - slope * (pair.y - start))
	var first := _median(offsets)
	var last := first + slope * (end - start)
	if maxf(absf(first), absf(last)) > MAX_DELAY:
		return {}
	return {"delay": snappedf(first, 0.01), "last": snappedf(last, 0.01), "start": start, "end": end}


static func valid(fit: Dictionary) -> bool:
	for key in ["delay", "last", "start", "end"]:
		if not (fit.get(key) is float or fit.get(key) is int) or not is_finite(float(fit[key])):
			return false
	if maxf(absf(fit.delay), absf(fit.last)) > MAX_DELAY or fit.start < 0.0:
		return false
	if fit.start == fit.end:
		return fit.delay == fit.last
	return fit.end - fit.start >= MIN_SPAN and absf(fit.last - fit.delay) <= 0.1 * (fit.end - fit.start) + 0.01


## Outside the measured interval keep the nearest correction. Extrapolating
## could otherwise move captions many seconds away at the ends of a film.
static func at(t: float, base: float, fit: Dictionary) -> float:
	if fit.is_empty() or fit.end <= fit.start:
		return base
	return lerpf(base, fit.last, clampf((t - fit.start) / (fit.end - fit.start), 0.0, 1.0))
