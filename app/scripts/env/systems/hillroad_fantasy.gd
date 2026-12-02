extends RefCounted

## What a journey that never was adds to a hill road (scripts/env/systems/hillroad.gd; docs/fantasy-journeys-ideas.md):
## the three shared pieces every such journey is built from, and the moments made of them. A road has one of these
## whatever its profile; a real road only uses its position and its light.
##
## 1. The journey's place for shaders: the global `hill_journey` (x: metres along the line, y: the way it goes, +1
##    or -1, z: its speed in m/s, w: the wave's front, metres along the line) and `hill_journey_b` (x: the leg, y: the
##    show's level 0..1, z: seconds since the journey began, w: the wave's level 0..1). A lantern that lights as a
##    wave passes, a plant that glows where the car has been, a gust through a valley: each reads these, and none
##    keeps a state of its own.
## 2. The legs and the tunnels as channels, so a cue can be a curtain: `journey.leg` (how many times the journey
##    has turned round), `journey.outbound` (1 on the way out, 0 on the way back), `journey.tunnel_index` (which
##    tunnel it is in, counted from 1 along the line, 0 in the open), `journey.show` (1 when the film is not the
##    thing to look at: before it, paused, the intermission, the credits, after it; eased), `journey.sun` (how much
##    of the sun reaches the cabin now). A cue's `if` keeps it to a leg or a tunnel (env_timeline.gd).
## 3. The light outside, in the cabin: `journey.light` (a colour) and `journey.light_level` (0..1). The sun where
##    the land lets it reach the seat (the hills' own shadows: it comes round a bend, or out of a tunnel, and the
##    cabin fills with it), and what a profile adds: a glow on a bridge, in a tunnel, at a station, always. A
##    room binds its light system's `outside_colour` and `outside_level` to them.
##
## A profile's keys for this (hillroad_profiles.gd lists them): looks, motes, cabin_light, sightings, water, wave.
##
## Rule 2 of the journeys (quiet while the film plays, a show when it does not) is `show`: what a moment draws
## while the film plays is its quiet form; `show` brings the rest.

const SHOW_STATES: Array[String] = ["preshow", "paused", "intermission", "credits", "ended"]
## Seconds the show takes to come up or go down (slow: it is seen at the edge of the eye).
const SHOW_SECONDS := 3.0
## The sun's way to the seat is looked along this far for a hill in it, in this many steps.
const SUN_REACH := 2400.0
const SUN_STEPS := 10
## Seconds the light in the cabin takes to follow what is outside (the photosensitivity ceiling's side of slow).
const LIGHT_SECONDS := 1.6
## A sighting is put out this far ahead and taken away this far behind.
const SIGHT_AHEAD := 900.0
const SIGHT_BEHIND := 500.0

var road: Node
var prof := {}
## The leg: 0 on the way out, 1 on the way back, 2 out again.
var leg := 0
var show := 0.0
var clock := 0.0
## The wave's front, metres along the line, and how far it has come up (0..1).
var wave_front := 0.0
var wave_level := 0.0
var _wave_on := false
## How much of the sun reaches the seat (0..1, eased), and the light outside as the cabin has it.
var sun_reach := 0.0
var light := Color(0, 0, 0)
var light_level := 0.0
var _first_dir := 1.0
var _was_dir := 0.0
var _was_dwell := 0.0
var _sun_due := 0.0
var _sun_open := 1.0
## Sightings: [{card, legs, side, from, to, high, credits}] from the profile; the one out now.
var _sight_node: Node3D
var _sight_pos := Vector3.ZERO
var _sight_at := -1.0e9
var _sight_done := {}
var sightings_shown := 0


## Which stage the journey is in (the profile's `stages`): how many of its curtain tunnels lie behind it, counted
## along the line. The look, the weather and the cloud's place change with it, in the dark of the tunnel.
var stage := 0
## The sea of cloud's height now (the land's frame), and whether it is a sea below (not a lid above).
var deck_y := 0.0
var deck_sea := false
## The Brocken spectre's strength on the cloud now (0: none).
var spectre := 0.0
## How the wave lights the glowing cards now: 0 all lit, 1 where its front has passed, 2 what it has not left behind.
var wave_mode := 0
## What a glowing card keeps of its glow away from the wave or the wake.
var glow_base := 0.0
## The sea's own light now (0..1; a stage's "sea_light").
var sea_light := 0.0


## What the global `hill_deck` was last given (the test: a headless run cannot read a global back).
static var deck_sent := Vector4.ZERO


func setup(p_road: Node) -> void:
	road = p_road
	prof = road.profile()
	_first_dir = road._dir
	_was_dir = road._dir
	wave_front = road._s
	# The globals a journey sets only where it has the thing are put back: they outlive the room, and a sea of
	# cloud left set drowned the land of every ride chosen after the Cloud-Sea (seen on the headset, 2026-12-02).
	deck_sent = Vector4.ZERO
	RenderingServer.global_shader_parameter_set("hill_deck", deck_sent)
	RenderingServer.global_shader_parameter_set("hill_stage", Vector4.ZERO)


## Whether the profile asks for anything of a journey that never was (a real road: no).
func fantastic() -> bool:
	for k: String in ["looks", "motes", "cabin_light", "sightings", "wave", "lanterns", "cloud_sea", "stages"]:
		if prof.has(k):
			return true
	return false


## The road turned round (a cut at an end of the road, a train leaving its terminus the other way).
func turned() -> void:
	leg += 1
	_sight_done.clear()
	_drop_sight()


## A jump to another place on the line: nothing of a moment carries over.
func jumped() -> void:
	wave_front = road._s
	wave_level = 0.0
	_drop_sight()


func outbound() -> bool:
	return leg % 2 == 0


## The stage's own account (the profile's `stages`.list[stage]): {} where there are none.
func stage_now() -> Dictionary:
	var list: Array = (prof.get("stages", {}) as Dictionary).get("list", [])
	if list.is_empty():
		return {}
	return list[clampi(stage, 0, list.size() - 1)]


# The stage is the journey's place: north of a curtain tunnel's middle is one more than south of it, so the change
# falls in the dark whichever way the train goes. From the third leg on ("later": "last") it only rises: the
# reveal is not played again, the journey stays in its last stage.
func _step_stage() -> void:
	var st: Dictionary = prof.get("stages", {})
	if st.is_empty() or road._rail == null:
		return
	var spans: Array = road._rail.get("_tunnel_spans")
	var n := 0
	for t: Variant in st.get("curtains", []):
		var k := int(t) - 1
		if k >= 0 and k < spans.size() and road._s > (float(spans[k][0]) + float(spans[k][1])) * 0.5:
			n += 1
	if leg >= int(st.get("later_from", 2)) and str(st.get("later", "")) == "last":
		n = maxi(n, stage)
	if n != stage:
		stage = n
		road._look_due = true


func _step_deck() -> void:
	var cs: Dictionary = prof.get("cloud_sea", {})
	var deck: MeshInstance3D = road._deck
	if cs.is_empty() or deck == null or road._n == 0:
		return
	var kind := str(stage_now().get("deck", "sea"))
	var line_y: float = road._at(road._s).y
	deck_sea = kind == "sea"
	deck.visible = kind != "none"
	if deck_sea:
		deck_y = minf(float(cs.get("level", 300.0)), line_y - float(cs.get("margin", 30.0)))
	else:
		deck_y = line_y + float(cs.get("lid", 130.0))
	deck.position.y = deck_y
	# The spectre: at its level in the film, full in the show.
	# Only where the sun is on the train (its shadow is what the ring is round).
	spectre = float(cs.get("spectre", 1.0)) * lerpf(float(cs.get("spectre_film", 1.0)), 1.0, show) * sun_reach 			if deck_sea else 0.0
	var world_y: float = deck.global_position.y if deck.is_inside_tree() else deck_y - line_y
	deck_sent = Vector4(world_y, 1.0 if deck.visible else 0.0, spectre, 0.0 if deck_sea else 1.0)
	RenderingServer.global_shader_parameter_set("hill_deck", deck_sent)


## The stage eased (shaders: a sea's own light comes up over a few seconds, out of sight or not).
var stage_eased := 0.0


# What shaders have of the stage and the wave (`hill_stage`): the stage eased; how the wave lights the glowing
# cards (the profile's wave "lights": true: where its front has passed on the way out, what it has not yet left
# behind on the way back, everything from the third leg); their glow where unlit; the sea's own light (a stage's
# "sea_light").
func _send_stage(dt: float) -> void:
	stage_eased = move_toward(stage_eased, float(stage), dt / 3.0) if dt > 0.0 else float(stage)
	var w: Dictionary = prof.get("wave", {})
	var mode := 0.0
	var unlit := float(w.get("unlit", 0.0))
	if bool(w.get("lights", false)) and leg < 2:
		mode = 1.0 if outbound() or str(w.get("back", "ahead")) != "behind" else 2.0
	# A wake (the profile's "wake": {base, base_back}): the glowing cards flare at the car and fade behind it; away
	# from it they keep `base` of their glow, `base_back` once the car has been up the road (the valley remembers).
	var wk: Dictionary = prof.get("wake", {})
	if not wk.is_empty():
		mode = 3.0
		unlit = float(wk.get("base", 0.15)) if leg == 0 else float(wk.get("base_back", 0.4))
	var list: Array = (prof.get("stages", {}) as Dictionary).get("list", [])
	sea_light = 0.0
	if not list.is_empty():
		var a: Dictionary = list[clampi(int(floor(stage_eased)), 0, list.size() - 1)]
		var b: Dictionary = list[clampi(int(ceil(stage_eased)), 0, list.size() - 1)]
		sea_light = lerpf(float(a.get("sea_light", 0.0)), float(b.get("sea_light", 0.0)), stage_eased - floor(stage_eased))
	wave_mode = int(mode)
	RenderingServer.global_shader_parameter_set("hill_stage", Vector4(stage_eased, mode, unlit, sea_light))
	glow_base = unlit


func step(dt: float, state: String) -> void:
	clock += dt
	_step_stage()
	_step_deck()
	_send_stage(dt)
	var want_show := 1.0 if state in SHOW_STATES else 0.0
	show = move_toward(show, want_show, dt / SHOW_SECONDS)
	_step_wave(dt)
	_step_sun(dt)
	_step_light(dt)
	_step_sightings()
	RenderingServer.global_shader_parameter_set("hill_journey", Vector4(road._s, road._dir, road._speed, wave_front))
	RenderingServer.global_shader_parameter_set("hill_journey_b", Vector4(float(leg), show, clock, wave_level))
	_was_dir = road._dir
	if road.host != null and road.host.signals != null:
		var v: Dictionary = road.host.signals.values
		v["journey.leg"] = float(leg)
		v["journey.outbound"] = 1.0 if outbound() else 0.0
		v["journey.tunnel_index"] = float(tunnel_index())
		v["journey.show"] = show
		v["journey.sun"] = sun_reach
		v["journey.light"] = light
		v["journey.light_level"] = light_level
		v["journey.wave"] = wave_level
		v["journey.stage"] = float(stage)


## Which tunnel the journey is in: 1 for the first along the line (whichever way it goes), 0 in the open.
func tunnel_index() -> int:
	var rail: RefCounted = road._rail
	if rail == null:
		return 0
	var spans: Array = rail.get("_tunnel_spans")
	for k in spans.size():
		if road._s >= float(spans[k][0]) and road._s <= float(spans[k][1]):
			return k + 1
	return 0


# --- The wave ----------------------------------------------------------------------------------------------------------

## A wave of light (or of anything) that runs ahead of the journey: its front leaves the seat when the journey
## pulls away from standing and runs on at `speed` times the journey's own speed (no slower than `least` m/s) until
## it is `ahead` metres in front, where it holds. On the way back (profile "back": "behind") the front follows
## `behind` metres after the seat: what it has passed goes out. A shader lights what the front has passed.
func _step_wave(dt: float) -> void:
	var w: Dictionary = prof.get("wave", {})
	if w.is_empty():
		return
	var d: float = road._dir
	var moving: bool = road._speed > 0.3
	var dwell := 0.0
	if road._rail != null:
		dwell = float(road._rail.dwell)
	if d != _was_dir:
		wave_front = road._s
		_wave_on = false
	# It sets out as the journey pulls away (a train from a station; a car when it first moves).
	if not _wave_on and moving and (dwell <= 0.0):
		_wave_on = true
		wave_front = road._s
	if dwell > 0.0 and not moving and road._rail != null and bool(road._rail.at_end()):
		_wave_on = false
	_was_dwell = dwell
	var ahead := float(w.get("ahead", 1800.0))
	if not outbound() and str(w.get("back", "ahead")) == "behind":
		# The way back: the front trails the seat; behind it the lights are out.
		wave_front = road._s - d * float(w.get("behind", 260.0))
		wave_level = move_toward(wave_level, 1.0 if _wave_on else 0.0, dt / 4.0)
		return
	if _wave_on:
		var speed := maxf(road._speed * float(w.get("speed", 2.6)), float(w.get("least", 24.0)))
		var lead: float = (wave_front - road._s) * d
		lead = minf(lead + (speed - road._speed) * dt, ahead)
		wave_front = road._s + d * maxf(lead, 0.0)
	else:
		wave_front = road._s
	wave_level = move_toward(wave_level, 1.0 if _wave_on else 0.0, dt / 4.0)


# --- The sun in the cabin ----------------------------------------------------------------------------------------------

## Whether the land lets the sun reach the seat: the way to the sun looked along for a hill in it. Looked at a few
## times a second; the cabin's light eases after it.
func _sun_clear() -> float:
	var sun: Vector3 = road._sun_abs
	if sun.y <= 0.01:
		return 0.0
	var at: Vector3 = road._at(road._s)
	var eye_y: float = at.y + float(road.params.get("ride_height", 0.3)) + 1.2
	var worst := 1.0
	for k in SUN_STEPS:
		var t := SUN_REACH * pow(float(k + 1) / float(SUN_STEPS), 1.6)
		var x := at.x + sun.x * t
		var z := at.z + sun.z * t
		var ray_y := eye_y + sun.y * t
		var g: float = road.ground(x, z)
		# A soft edge: the sun's disc is half a degree, and the land's grain is coarse.
		worst = minf(worst, smoothstep(-6.0 - t * 0.004, 4.0 + t * 0.004, ray_y - g))
		if worst <= 0.0:
			break
	return worst


func _step_sun(dt: float) -> void:
	_sun_due -= dt
	if _sun_due <= 0.0:
		_sun_due = 0.2
		_sun_open = _sun_clear()
	var tunnel := 0.0
	if road._rail != null:
		tunnel = float(road._rail.tunnel_level())
	var want: float = _sun_open * (1.0 - tunnel) * clampf(road._sun_strength / 1.2, 0.0, 1.0)
	sun_reach = move_toward(sun_reach, want, dt / LIGHT_SECONDS)


## The light outside as the cabin has it: the sun (the lower, the further it comes in at the windows), and the
## profile's own glows ("cabin_light": {"sun": how much, "always": [r, g, b, level], "bridge": [...],
## "tunnel": [...], "station": [...], "dark": [...] by how dark it is, "wave": [...] by the wave's level}).
func _step_light(dt: float) -> void:
	var cl: Dictionary = prof.get("cabin_light", {})
	var acc := Vector3.ZERO
	var sun_share := float(cl.get("sun", 0.5))
	if sun_share > 0.0:
		var low := 1.0 - smoothstep(0.25, 0.75, float(road._sun_abs.y))
		var sc: Color = road._sun_col
		acc += Vector3(sc.r, sc.g, sc.b) * (sun_reach * sun_share * (0.35 + 0.65 * low))
	var rail: RefCounted = road._rail
	var levels := {
		"always": 1.0,
		"bridge": float(rail.bridge_level()) if rail != null else 0.0,
		"tunnel": float(rail.tunnel_level()) if rail != null else 0.0,
		"station": 1.0 if rail != null and float(rail.dwell) > 0.0 else 0.0,
		"dark": 1.0 - smoothstep(0.25, 0.8, float(road._day_level)),
		"wave": wave_level,
		"show": show,
	}
	for k: String in levels:
		if cl.has(k) and float(levels[k]) > 0.0:
			var c: Array = cl[k]
			acc += Vector3(float(c[0]), float(c[1]), float(c[2])) * (float(c[3]) * float(levels[k]))
	var peak := maxf(maxf(acc.x, acc.y), maxf(acc.z, 0.0001))
	var want_level := clampf(peak, 0.0, 1.0)
	var want := Color(acc.x / peak, acc.y / peak, acc.z / peak) if peak > 0.001 else light
	var k2 := 1.0 - exp(-dt / LIGHT_SECONDS) if dt > 0.0 else 1.0
	light = light.lerp(want, k2)
	light_level = lerpf(light_level, want_level, k2)


# --- Sightings ---------------------------------------------------------------------------------------------------------

## A rare thing by the line, once a leg at most: a card (a stag on a ridge) stood on the land ahead, on the legs the
## profile gives ("out", "back", "all"; "credits": true brings it again as the film ends), where the land is open
## and higher than the line if "high". It stands still; the journey passes it.
func _step_sightings() -> void:
	var list: Array = prof.get("sightings", [])
	if list.is_empty() or road._n == 0:
		return
	if _sight_node != null:
		if (road._s - _sight_at) * road._dir > SIGHT_BEHIND:
			_drop_sight()
		return
	var credits := false
	if road.host != null and road.host.get("timeline") != null:
		credits = str(road.host.timeline.state) == "credits"
	for k in list.size():
		var s: Dictionary = list[k]
		if _sight_done.has(k):
			continue
		var legs := str(s.get("legs", "back"))
		var on_leg := legs == "all" or (legs == "out" and leg == 0) or (legs == "back" and leg == 1) \
				or (legs == "later" and leg >= 2)
		if not on_leg and not (credits and bool(s.get("credits", false))):
			continue
		# Along this part of the line only (shares of its length, counted the way the journey goes).
		var through: float = (road._s - road._from) / maxf(road._to - road._from, 1.0)
		if road._dir < 0.0:
			through = 1.0 - through
		if through < float(s.get("from", 0.3)) or through > float(s.get("to", 0.8)):
			continue
		if _place_sight(s):
			_sight_done[k] = true
			sightings_shown += 1
			return


func _place_sight(s: Dictionary) -> bool:
	var at_s: float = road._s + road._dir * SIGHT_AHEAD
	var i: int = clampi(int(at_s / road._step), 2, road._n - 3)
	if road._rail != null:
		for sp: Array in road._rail.get("_tunnel_spans"):
			if at_s >= float(sp[0]) - 150.0 and at_s <= float(sp[1]) + 150.0:
				return false
	var hd: float = road._heading[i]
	var right := Vector3(cos(hd), 0.0, sin(hd))
	if str(s.get("on", "land")) == "deck":
		return _place_on_deck(s, i, right, deck_y) if deck_sea and road._deck != null else false
	if str(s.get("on", "land")) == "sea":
		return _place_on_deck(s, i, right, road._sea) if road._sea > -500.0 else false
	# The side: -1 the left of the way the journey goes, 1 the right, 0 either (the left first).
	var sides: Array = [float(s.get("side", -1.0))]
	if float(sides[0]) == 0.0:
		sides = [-1.0, 1.0]
	var line_y: float = road._py[i]
	var best := Vector3.ZERO
	var best_rise := -1.0e9
	# "low": the place the furthest below the line (a thing that hangs over a valley), not the furthest above it.
	var low := bool(s.get("low", false))
	for sd: float in sides:
		var side: float = sd * road._dir
		for k in 8:
			var o := lerpf(float(s.get("near", 70.0)), float(s.get("far", 190.0)), float(k) / 7.0)
			var x: float = road._px[i] + right.x * side * o
			var z: float = road._pz[i] + right.z * side * o
			var g: float = road.ground(x, z)
			if road.in_water(x, z, g) or road.in_house(x, z, 6.0) or road.cover_at(x, z) == road.WOOD:
				continue
			# Seen from the seat, abeam and from 60 m before: no wood and no ground between (the eye 1.6 m over
			# the line, the thing's middle).
			var hidden := false
			for back: int in [0, 12]:
				var j: int = clampi(i - int(road._dir) * back, 0, road._n - 1)
				var ex: float = road._px[j]
				var ez: float = road._pz[j]
				var ey: float = road._py[j] + 1.6
				for t: float in [0.15, 0.3, 0.45, 0.6, 0.75, 0.9]:
					var mx: float = lerpf(ex, x, t)
					var mz: float = lerpf(ez, z, t)
					if o * t > 6.0 and road.cover_at(mx, mz) == road.WOOD:
						hidden = true
					if road.ground(mx, mz) > lerpf(ey, g + 0.5, t) - 0.2:
						hidden = true
			if hidden:
				continue
			var r: float = (line_y - g) if low else (g - line_y)
			if r > best_rise:
				best_rise = r
				best = Vector3(x, g, z)
		if best_rise >= float(s.get("rise", 3.0)):
			break
	if best_rise < float(s.get("rise", 3.0)):
		return false
	var key := str(s.get("card", ""))
	var sc := float(s.get("scale", 1.0))
	# A card as any other (one of its bucket's pictures), a chunk of its own: the land's rebasing moves it.
	var plan := {}
	road._put(plan, key, best.x, best.y + float(s.get("lift", 0.0)), best.z, 0.37, sc, sc)
	for bkey: String in plan:
		var before: int = road._chunks.size()
		road._add_cards(bkey, plan[bkey], 0.0, 0.0)
		if road._chunks.size() > before:
			_sight_node = road._chunks[before][0]
			_sight_node.name = "Sighting"
	if _sight_node == null:
		return false
	_sight_pos = best
	_sight_at = float(i) * road._step
	return true


# A thing in the sea of cloud (a whale's back) or in the sea (a ship): where the land is well under it, `near` to `far` metres
# from the line on the side asked for, its foot `sink` metres under the cloud's top. Only above the cloud.
func _place_on_deck(s: Dictionary, i: int, right: Vector3, level: float) -> bool:
	var sides: Array = [float(s.get("side", -1.0))]
	if float(sides[0]) == 0.0:
		sides = [-1.0, 1.0]
	for sd: float in sides:
		var side: float = sd * road._dir
		for k in 9:
			var o := lerpf(float(s.get("near", 400.0)), float(s.get("far", 900.0)), float(k) / 8.0)
			var x: float = road._px[i] + right.x * side * o
			var z: float = road._pz[i] + right.z * side * o
			var clear := true
			for t: float in [0.9, 1.0, 1.1]:
				if road.ground(lerpf(road._px[i], x, t), lerpf(road._pz[i], z, t)) > level - (10.0 if level == deck_y and deck_sea else 0.3):
					clear = false
			# Seen from the seat: no land between the line and its upper half.
			for t: float in [0.1, 0.25, 0.4, 0.55, 0.7, 0.8]:
				if road.ground(lerpf(road._px[i], x, t), lerpf(road._pz[i], z, t)) > lerpf(road._py[i] + 1.6, level + 6.0, t):
					clear = false
			if not clear:
				continue
			var key := str(s.get("card", ""))
			var sc := float(s.get("scale", 1.0))
			var plan := {}
			road._put(plan, key, x, level - float(s.get("sink", 2.0)), z, 0.37, sc, sc)
			for bkey: String in plan:
				var before: int = road._chunks.size()
				road._add_cards(bkey, plan[bkey], 0.0, 0.0)
				if road._chunks.size() > before:
					_sight_node = road._chunks[before][0]
					_sight_node.name = "Sighting"
			if _sight_node == null:
				return false
			_sight_pos = Vector3(x, level, z)
			_sight_at = float(i) * road._step
			return true
	return false


func _drop_sight() -> void:
	if _sight_node == null:
		return
	for k in road._chunks.size():
		if road._chunks[k][0] == _sight_node:
			road._chunks.remove_at(k)
			break
	_sight_node.queue_free()
	_sight_node = null


## Where the sighting stands (the land's own frame), or null: for a test or a render.
func sighting() -> Variant:
	if _sight_node == null:
		return null
	return _sight_pos
