extends Node
## A journey owns the train's position and clock only while its room is open.
signal changed
const Library := preload("res://scripts/env/env_library.gd")
const Profiles := preload("res://scripts/env/systems/hillroad_profiles.gd")
const Schedule := preload("res://scripts/env/journey_schedule.gd")
const Comfort := preload("res://scripts/comfort/accessibility.gd")
const Checks := preload("res://scripts/env/env_checks.gd")
const WEATHER := ["clear", "overcast", "rain", "fog", "storm"]
const SEATS := ["rail_saloon", "rail_sleeper"]
var main: Node3D
var lines := {}
var schedule := Schedule.new()
var trip := {}
var elapsed := 0.0
var leg := -1
var error := ""
var _layer := {}
var _road: Node
var _media := ""
var _last := 0.0
var _saved := 0.0


func _ready() -> void:
	process_priority = -5
	main.playback_ended.connect(_ended)


func discover() -> void:
	if not lines.is_empty():
		return
	for entry: Array in Library.document_rooms():
		if Library.category_of(entry[0]) != "train" or main.features.assets.blocks(entry):
			continue
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(entry[2]))
		for system: Dictionary in doc.systems:
			if system.system != "hillroad":
				continue
			var p: Dictionary = system.params
			var route := str(p.route)
			var profile: Dictionary = Profiles.ALL.get(p.get("profile", route), {})
			var line := _stations(route, profile.get("station_names", {}))
			if line.is_empty():
				continue
			line.entry = entry
			lines[entry[0]] = line


static func _stations(route: String, aliases: Dictionary) -> Dictionary:
	if not route.is_valid_identifier():
		return {}
	var f := FileAccess.open("res://environments/routes/%s.hill" % route, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "HILL":
		return {}
	f.seek(8)
	var size := f.get_32()
	if size > f.get_length() - 12 or size > 8388608:
		return {}
	var data: Variant = JSON.parse_string(f.get_buffer(size).get_string_from_utf8())
	if not data is Dictionary or not data.has("rail"):
		return {}
	var names: Array[String] = []
	var metres: Array[float] = []
	for stop: Array in data.rail.stations:
		names.append(aliases.get(stop[0], stop[0]))
		metres.append(float(stop[1]) * float(data.step))
	return {"names": names, "metres": metres} if names.size() > 1 else {}


func connections(origin: String) -> Array:
	var out := []
	for id: String in lines:
		if origin == "" or lines[id].names.has(origin):
			out.append(id)
	return out


func saved() -> Dictionary:
	var data: Variant = main.settings.get_value("journey", "resume", {})
	return data if data is Dictionary else {}


func start(plan: Dictionary) -> bool:
	discover()
	error = tr("Check your stations and available trains.")
	if leg >= 0 or main.features.real_windows.marking or not plan.get("legs") is Array \
			or not WEATHER.has(plan.get("weather")) or not SEATS.has(plan.get("seat")) \
			or not plan.get("departure") in [8, 12, 15, 17] or not plan.get("arrival") in [18, 22]:
		return false
	var clock := Schedule.new()
	var seconds := float(plan.get("seconds", 0.0))
	if not clock.build(lines, plan.legs, seconds):
		if seconds < clock.minimum:
			error = tr("Allow at least %d minutes or shorten the journey.") % ceili(clock.minimum / 60.0)
		return false
	var at := float(plan.get("elapsed", 0.0))
	if not is_finite(at) or at < 0.0 or at >= seconds:
		return false
	if plan.get("film", false) and main.features.remaining() <= 0:
		error = tr("Open a film first or choose a fixed duration.")
		return false
	_media = main.current_path
	_last = main.player.get_position() if plan.get("film", false) else 0.0
	main.features.personal_rooms.leave()
	trip = plan.duplicate(true)
	schedule = clock
	error = ""
	seek(at)
	if leg < 0:
		return false
	save()
	return true


func _board(index: int) -> void:
	var part: Dictionary = trip.legs[index]
	var line: Dictionary = lines[part.room]
	var forward: bool = line.names.find(part.dest) > line.names.find(part.origin)
	var node: Node3D = Library.instantiate(line.entry)
	if node == null:
		error = tr("Check your stations and available trains.")
		leave()
		return
	node.set_meta("journey", true)
	_layer = {"room:" + part.room: {"direction": "north" if forward else "south",
			"weather": trip.weather, "carriage": trip.seat, "pace": "line", "route_map": true, "time_of_day": "progress"}}
	main.settings.room_layer = _layer
	leg = index
	main.use_environment(node, part.room)
	_road = main.env.host.system("motorway")
	if _road == null or _road.rail() == null:
		error = tr("Check your stations and available trains.")
		leave()
		return
	_road.map_selected.connect(_map)
	changed.emit()


func seek(at: float) -> void:
	elapsed = clampf(at, 0.0, schedule.duration)
	var frame := schedule.sample(elapsed)
	if frame.is_empty():
		return
	if leg != frame.leg:
		_board(frame.leg)
	if leg < 0:
		return
	frame.hour = lerpf(trip.departure, trip.arrival, elapsed / schedule.duration)
	_road.timetable = frame
	if elapsed >= schedule.duration:
		main.settings.set_value("journey", "resume", null)
		changed.emit()


func _map(metres: float) -> void:
	if leg >= 0:
		seek(schedule.time_at(leg, metres))
		save()


func _ended() -> void:
	if leg >= 0 and trip.film and main.current_path == _media and not _held():
		seek(schedule.duration)


func _held() -> bool:
	return Comfort.reduced or float(_road.params.get("speed_scale", 1.0)) < Checks.FLOW_MOTION_FLOOR


func _process(delta: float) -> void:
	if leg < 0:
		return
	if trip.film:
		if main.current_path != _media or not main.player.has_source():
			return
		var now: float = main.player.get_position()
		delta = now - _last
		_last = now
	elif main.env.host.timeline.state == "paused":
		return
	if _held() or delta == 0.0 or (elapsed >= schedule.duration and delta > 0.0):
		return
	seek(elapsed + delta)
	if absf(elapsed - _saved) >= 30.0:
		save()


func save() -> void:
	if leg < 0 or elapsed >= schedule.duration:
		return
	_saved = elapsed
	trip.elapsed = elapsed
	main.settings.set_value("journey", "resume", trip.duplicate(true))


func leave() -> void:
	if leg < 0:
		return
	save()
	leg = -1
	_road = null
	if is_same(main.settings.room_layer, _layer):
		main.settings.room_layer = {}
	trip = {}
	changed.emit()


func finish(keep: bool) -> void:
	if leg >= 0:
		var room: String = main.env_id
		leave()
		if not keep:
			main.settings.set_value("journey", "resume", null)
		main.settings.save_if_dirty()
		main.set_environment(room)
		changed.emit()
