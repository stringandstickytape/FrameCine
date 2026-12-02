extends "res://tests/env_builder_harness.gd"

## The rides' weather (docs/environments/hillroad.md, "Light and weather"): every car and train ride on a baked road
## or line has the setting Weather with clear, fog, rain, fog and rain, and thunderstorm, bound to the road's
## weather, with the rain's and the thunder's sound beds; the one without is the Coral Highway (under the sea).
## Then on one journey that never was (the Giant's Meadow) and on one with a drift (Amber Autumn Valley): what each
## choice gives.
## godot --headless --xr-mode off --path app --script res://tests/test_ride_weather.gd

const FIVE: Array[String] = ["clear", "fog", "rain", "fog_rain", "storm"]
const UNDER_THE_SEA: Array[String] = ["coral_highway"]
const FILM := {"open": true, "playing": true, "position": 300.0, "duration": 6000.0}


func run_tests() -> void:
	test_name = "test_ride_weather"
	var rides := 0
	var lacking: Array[String] = []
	var dir := DirAccess.open("res://environments")
	for f: String in dir.get_files():
		if not f.ends_with(".env.json"):
			continue
		var id := f.trim_suffix(".env.json")
		var doc: Dictionary = EnvDoc.load_file("res://environments/" + f)["doc"]
		var road := {}
		var ids := {}
		var rain_falls := false
		for s: Dictionary in doc.get("systems", []):
			ids[str(s.get("id", ""))] = true
			if str(s.get("id", "")) == "motorway" and str(s.get("system", "")) in ["hillroad", "roadway"]:
				road = s
			if str(s.get("id", "")) == "weather" and str(s.get("system", "")) == "weather" \
					and str((s["params"] as Dictionary).get("falls", "rain")) in ["rain", "snow"]:
				rain_falls = true
		if road.is_empty():
			continue
		var setting := {}
		for st: Dictionary in doc.get("settings", []):
			if str(st.get("name", "")) == "weather":
				setting = st
		if id in UNDER_THE_SEA:
			check("%s is under the sea: no Weather setting" % id, setting.is_empty())
			continue
		rides += 1
		var why := ""
		var choices: Array = setting.get("choices", [])
		for c: String in FIVE:
			if not choices.has(c):
				why += " no choice %s;" % c
		if (setting.get("labels", []) as Array).size() != choices.size():
			why += " labels;"
		var wm: Variant = (road["params"] as Dictionary).get("weather_mode")
		if not (wm is Dictionary and str((wm as Dictionary).get("bind", "")) == "setting.weather"
				and not (wm as Dictionary).has("map")):
			why += " the road's weather is not the setting;"
		var fl: Variant = (road["params"] as Dictionary).get("flicker_allowed")
		if not (fl is Dictionary and str((fl as Dictionary).get("bind", "")) == "setting.flicker"):
			why += " the lightning does not follow Flickering lights;"
		if not rain_falls:
			why += " no rain or snow system;"
		for bed: String in ["rain_roof", "rain_glass", "rain_drops", "thunder_roll"]:
			if not ids.has(bed):
				why += " no %s;" % bed
		if why != "":
			lacking.append(id + ":" + why)
	check("every ride has the five weathers, the rain's beds and the thunder's (%d rides; not: %s)" % [rides, lacking],
			rides >= 41 and lacking.is_empty())
	await _one("giants_meadow", false)
	await _one("amber_autumn", true)


## One room through the five choices.
func _one(id: String, drift: bool) -> void:
	var doc: Dictionary = EnvDoc.load_file("res://environments/%s.env.json" % id)["doc"]
	var room: Node3D = EnvRoom.new()
	room.doc = doc
	root.add_child(room)
	await process_frame
	room.host.auto = false
	room.host.snapshot_override = FILM
	var hr: Node = room.host.system("motorway")
	var weather: Node = room.host.system("weather")
	check("%s: the road and its rain" % id, hr != null and weather != null and not weather.is_drift())
	if hr == null or weather == null:
		return
	var got := {}
	var swell := 0.0
	for c: String in FIVE:
		room.host.set_setting("weather", c)
		var peak := 0.0
		for i in 240:
			room.host.step(0.25)
			peak = maxf(peak, float(hr.lightning_glow()))
		got[c] = [float(hr.rain_level()), float(hr.visibility()), float(room.host.signals.values.get("weather.rain", -1.0))]
		if c == "storm":
			swell = peak
	print("  %s: %s; the storm's swell %.2f" % [id, got, swell])
	check("%s clear: dry, far to see" % id, got["clear"][0] < 0.01 and got["clear"][1] > 1500.0 and got["clear"][2] < 0.01)
	check("%s fog: near enough dry, under 200 m to see" % id, got["fog"][0] < 0.1 and got["fog"][1] < 200.0)
	check("%s rain: it rains, the channel has it (%.2f), over a kilometre to see" % [id, got["rain"][2]],
			got["rain"][0] > 0.6 and got["rain"][2] > 0.6 and got["rain"][1] > 1000.0)
	check("%s fog and rain: it rains as hard, and under 400 m to see" % id,
			got["fog_rain"][0] > 0.6 and got["fog_rain"][1] < 400.0 and got["fog_rain"][1] > got["fog"][1])
	check("%s thunderstorm: the hardest rain, and the lightning's slow swell (%.2f)" % [id, swell],
			got["storm"][0] > 0.95 and swell > 0.5)
	room.host.set_setting("flicker", false)
	var steady := 0.0
	for i in 240:
		room.host.step(0.25)
		steady = maxf(steady, float(hr.lightning_glow()))
	check("%s: with Flickering lights off the storm has no lightning (%.2f)" % [id, steady], steady < 0.01)
	if drift:
		var d: Node = room.host.system("drift")
		check("%s: its drift falls beside the rain (%.2f), and is not the rain's channel" % [id,
				float(d.drift_amount()) if d != null else -1.0], d != null and d.is_drift() and float(d.drift_amount()) > 0.02
				and float(room.host.signals.values.get("weather.rain", 0.0)) > 0.9)
	room.queue_free()
	await process_frame
