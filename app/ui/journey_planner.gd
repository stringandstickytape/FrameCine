extends VBoxContainer

const PaneStyle := preload("res://ui/pane_style.gd")
const W := preload("res://ui/pane_widgets.gd")
const Planner := preload("res://scripts/env/journey_planner.gd")
const TIMES := [8, 12, 15, 17]
const LENGTHS := [120, 150, 180, 0, 60, 90]
var planner: Planner
var legs := []
var departure := 2
var sunset := true
var sleeper := false
var sky := 0
var length := 0
var status: Label
var _message := ""
var _second := -1


func bind(feature: Planner) -> void:
	planner = feature
	visibility_changed.connect(sync)
	planner.changed.connect(sync)


func _process(_delta: float) -> void:
	if is_visible_in_tree() and planner.leg >= 0 and _second != int(planner.elapsed):
		_live()


func _live() -> void:
	_second = int(planner.elapsed)
	var t := planner.trip
	var part: Dictionary = t.legs[planner.leg]
	var frame := planner.schedule.sample(planner.elapsed)
	if planner.elapsed >= t.seconds:
		status.text = tr("Arrived at %s") % part.dest
	else:
		status.text = tr("%s → %s · %.1f km · %d min left") % [part.origin, part.dest,
				frame.metres / 1000.0, ceili((t.seconds - planner.elapsed) / 60.0)]


func _add(id: String, origin: String) -> void:
	var names: Array = planner.lines[id].names
	var a: String = names[0] if origin == "" else origin
	legs.append({"room": id, "origin": a, "dest": names.back() if a != names.back() else names.front(), "local": true})


func _button(text: String, action: Callable) -> Button:
	var b := W.button("", action)
	W.content(b)
	b.text = text
	return b


func _cycle(field: String) -> void:
	var part: Dictionary = legs.back()
	var names: Array = planner.lines[part.room].names
	match field:
		"room":
			var from: String = legs[-2].dest if legs.size() > 1 else ""
			var ids := planner.connections(from)
			legs.pop_back()
			_add(ids[(ids.find(part.room) + 1) % ids.size()], from)
		"origin", "dest":
			var n := names.find(part[field])
			var other: String = part.dest if field == "origin" else part.origin
			while true:
				n = (n + 1) % names.size()
				if names[n] != other:
					part[field] = names[n]
					break
		"swap":
			var first: String = part.origin
			part.origin = part.dest
			part.dest = first
		"local": part.local = not part.local
		"departure": departure = (departure + 1) % TIMES.size()
		"sunset": sunset = not sunset
		"seat": sleeper = not sleeper
		"sky": sky = (sky + 1) % Planner.WEATHER.size()
		"duration": length = (length + 1) % LENGTHS.size()
		"connect": _add(part.room, part.dest)
		"undo": legs.pop_back()
	_message = ""
	sync()


func _start(resume: bool) -> void:
	var film: bool = LENGTHS[length] == 0
	var plan := {"legs": legs, "departure": TIMES[departure], "arrival": 18 if sunset else 22,
			"seat": Planner.SEATS[int(sleeper)], "weather": Planner.WEATHER[sky], "film": film,
			"seconds": planner.main.features.remaining() if film else LENGTHS[length] * 60.0}
	if not planner.start(planner.saved() if resume else plan):
		_message = planner.error
		sync()


func sync() -> void:
	if not is_visible_in_tree():
		return
	for child in get_children():
		remove_child(child)
		child.queue_free()
	status = W.label("", &"AccentLabel")
	W.content(status)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	if planner.leg >= 0:
		_live()
		var actions := W.flow()
		if planner.elapsed < planner.schedule.duration:
			actions.add_child(W.button("Save for tomorrow", planner.finish.bind(true)))
		actions.add_child(W.button("End journey", planner.finish.bind(false)))
		add_child(actions)
		add_child(W.help("Tap the carriage map to move along this leg. The film keeps its place."))
		return
	planner.discover()
	if planner.lines.is_empty():
		status.text = tr("Install train rooms to plan a journey.")
		return
	if legs.is_empty():
		_add("bernina_line" if planner.lines.has("bernina_line") else planner.lines.keys()[0], "")
	var part: Dictionary = legs.back()
	var line: Dictionary = planner.lines[part.room]
	var path := PackedStringArray([legs[0].origin])
	for p: Dictionary in legs:
		path.append(p.dest)
	status.text = " → ".join(path)
	var row := W.flow()
	add_child(row)
	var train := _button(tr(line.entry[1]), _cycle.bind("room"))
	train.disabled = legs.size() > 1 and planner.connections(part.origin).size() < 2
	row.add_child(train)
	if legs.size() == 1:
		row.add_child(W.button("Reverse", _cycle.bind("swap")))
	row.add_child(_button(tr("All stops") if part.local else tr("Nonstop"), _cycle.bind("local")))
	var a := _button(tr("From %s") % part.origin, _cycle.bind("origin"))
	a.disabled = legs.size() > 1
	add_child(W.flow([a, _button(tr("To %s") % part.dest, _cycle.bind("dest"))]))
	var map := Control.new()
	map.custom_minimum_size.y = 32
	map.draw.connect(_draw_map.bind(map, line, part))
	add_child(map)
	var connections := W.flow()
	if legs.size() < 8:
		connections.add_child(W.button("Add connection", _cycle.bind("connect")))
	if legs.size() > 1:
		connections.add_child(W.button("Remove leg", _cycle.bind("undo")))
	add_child(connections)
	var skies := [tr("Clear"), tr("Overcast"), tr("Rain"), tr("Fog"), tr("Storm")]
	add_child(W.flow([_button(tr("Depart %02d:00") % TIMES[departure], _cycle.bind("departure")),
			_button(tr("Arrive at sunset") if sunset else tr("Arrive at night"), _cycle.bind("sunset")),
			_button(skies[sky], _cycle.bind("sky"))]))
	add_child(W.flow([_button(tr("Sleeper · right") if sleeper else tr("Window · left"), _cycle.bind("seat")),
			_button(tr("Fit remaining film") if LENGTHS[length] == 0 else tr("%d min") % LENGTHS[length], _cycle.bind("duration"))]))
	var actions := W.flow([W.button("Start journey", _start.bind(false))])
	if not planner.saved().is_empty():
		actions.add_child(W.button("Continue journey", _start.bind(true)))
	add_child(actions)
	if _message != "":
		add_child(W.help(_message))
	else:
		add_child(W.help("Tap any option to cycle. Add a leg to continue from your destination."))


func _draw_map(map: Control, line: Dictionary, part: Dictionary) -> void:
	var points: Array = line.metres
	var a: int = line.names.find(part.origin)
	var b: int = line.names.find(part.dest)
	var left := Vector2(12, 16)
	var span := Vector2(map.size.x - 24, 0)
	var accent := status.get_theme_color("font_color")
	var muted := PaneStyle.opacity(accent, 0.35)
	map.draw_line(left, left + span, muted, 3.0, true)
	var dots := PackedVector2Array()
	for metres: float in points:
		dots.append(left + span * inverse_lerp(points[0], points[-1], metres))
	map.draw_line(dots[a], dots[b], accent, 4.0, true)
	for i in points.size():
		var stop: bool = part.local and i > mini(a, b) and i < maxi(a, b)
		map.draw_circle(dots[i], 8.0 if i in [a, b] else 4.0, accent if stop or i in [a, b] else muted, true, -1, true)
	map.draw_circle(dots[a], 4.0, PaneStyle.color(&"accent_ink"))
