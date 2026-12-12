extends SceneTree

## Real tablet, local test-pattern source and a stand-in for the speech recogniser.
const I18n := preload("res://scripts/i18n.gd")
const Transcriber := preload("res://scripts/voice/transcriber.gd")
const Catalogue := preload("res://ui/settings_catalogue.gd")
const W := preload("res://ui/pane_widgets.gd")

class Speech extends RefCounted:
	var last := -1

	func ready() -> bool:
		return true

	func transcribe(id: int, _pcm: PackedByteArray, final: bool) -> bool:
		last = id
		return final

var main: Node3D
var pane: Node
var finder: Node
var checks := 0
var failures := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	main.open_path("stub://flat_mono")
	main.set_environment("void")
	main.ui.show_panel()
	pane = main.ui.ui
	finder = pane.finder
	await _frames(3)
	pane._find.pressed.emit()
	await _frames(3)
	check("keyboard fits", finder.form.size.x <= finder.size.x and finder.form.size.y <= finder.size.y)
	check("search takes voice while open", main.ui.voice_route() == "settings")
	await _type("sleep")
	check("sleep opens timer", pane.current_tab == pane.Tab.ROOM and pane.section_shown() == "Sleep timer")
	check("voice released", main.ui.voice_route() != "settings")
	await _type("battery")
	check("battery has its own status", pane.current_tab == pane.Tab.SYSTEM and pane.section_shown() == "Battery"
			and pane.system._battery_status.text != "")
	await _type("sharpness")
	check("sharpness opens the real slider", pane.current_tab == pane.Tab.PICTURE and pane.section_shown() == "Picture"
			and W.slider_of(pane.picture._rows["pc_sharpen"]).has_focus())
	await _type("dialogue")
	check("dialogue explains centre channel or missing support", pane.current_tab == pane.Tab.SOUND
			and ("centre-channel" in pane.toast_text() or "lacks" in pane.toast_text()))
	await _type("rain")
	check("rain explains room dependency", pane.current_tab == pane.Tab.SOUND and "rainy weather" in pane.toast_text())
	await _type("Volume")
	check("a control found through metadata", W.slider_of(pane.sound._volume).has_focus())
	await _type("never a setting")
	check("miss keeps search open", finder.visible and finder.results.visible)
	finder.close()
	main.set_environment("mushroom_hollow")
	await _frames(3)
	await _type("rain")
	check("Rain selects weather in a room with weather", pane.current_tab == pane.Tab.ROOM
			and pane.section_shown() == "Current" and pane.toast_text() == "Weather")
	var weather: Control = pane.room._this_room_controls["weather"]
	check("focus rain without changing the weather", weather.get_meta("choices").get_child(2).has_focus()
			and main.features.room_settings.value("weather") == "clear")
	await _type("s")
	check("ambiguous query gives a list", finder.results.visible and finder.results.get_child_count() > 2)
	finder.close()
	I18n.set_language("zh_CN")
	await _frames(3)
	for pair in [["雨", "Weather"], ["对白", "Dialogue boost"], ["电池", "Battery"], ["清晰度", "Sharpen"], ["睡眠", "Sleep timer"]]:
		var hits := Catalogue.search(pane, pair[0])
		check("translated " + pair[1], not hits.is_empty() and hits[0]["title"] == pair[1])
	await _type("睡眠")
	check("translated navigation", pane.section_shown() == "Sleep timer")
	I18n.set_language("en")
	var old: Object = Transcriber.backend
	var speech := Speech.new()
	Transcriber.backend = speech
	var clip := PackedByteArray()
	clip.resize(60)
	var data := {"wav_b64": Marshalls.raw_to_base64(clip)}
	finder.start()
	finder.send_event("voice_clip", data)
	Transcriber.emit_done(speech.last, "Battery.", true)
	await _frames(3)
	check("voice with punctuation opens battery", not finder.visible and pane.section_shown() == "Battery")
	finder.start()
	finder.send_event("voice_clip", data)
	finder.close()
	finder.start()
	Transcriber.emit_done(speech.last, "Sleep.", true)
	await _frames(3)
	check("late transcript ignored after closing", finder.visible and pane.section_shown() == "Battery")
	finder.send_event("voice_clip", data)
	finder.form.get_field().text = "typed"
	Transcriber.emit_done(speech.last, "Sleep.", true)
	await _frames(3)
	check("typing takes precedence over a transcript", finder.visible and finder.form.get_field().text == "typed")
	main.ui.hide_panel()
	check("hiding closes search", not finder.visible)
	Transcriber.backend = old
	await _pins()
	# Let the Linux output detection callback finish before the scene is freed.
	var end := Time.get_ticks_msec() + 3000
	while main.features.speakers._detect_task >= 0 and Time.get_ticks_msec() < end:
		await process_frame
	print("test_settings_search: %d checks, %s" % [checks, "all passed" if failures == 0 else "%d FAILED" % failures])
	quit(failures)


func _pins() -> void:
	main.ui.show_panel()
	pane.show_tab(pane.Tab.QUICK)
	pane.quick.pages.get_child(1).pressed.emit()
	await _frames(3)
	var pins: Node = pane.quick.pins
	check("empty pins available beside playback", pins.is_visible_in_tree() and pins.ids.is_empty())
	var sharp := "Picture/Picture/Sharpen"
	var volume := "Sound/Level and timing/Volume"
	var speed := "Sound/Speed/Speed"
	var ticks := "System/Controllers/Haptic ticks"
	pins.get_child(0).get_child(0).pressed.emit()
	var picker := false
	for c in pins.get_children():
		if c.get_meta("pin_id", "") == sharp:
			c.pressed.emit()
			picker = true
			break
	check("picker adds Sharpen", picker and pins.controls.has(sharp))
	pins.pin(volume)
	pins.pin(speed)
	pins.pin(ticks)
	pins.pin(volume)
	pins.pin("unknown")
	check("slider, speed and toggle, no duplicates or unknowns", pins.ids == PackedStringArray([sharp, volume, speed, ticks]))
	if pins.controls.size() != 4:
		print("pins available: ", pins.controls.keys())
		return
	W.slider_of(pins.controls[volume]).value = 53
	check("pin adjusts live volume", is_equal_approx(main.volume, 0.53) and W.slider_of(pane.sound._volume).value == 53)
	main.set_volume(0.42)
	pane.tick()
	check("outside change updates pin", W.slider_of(pins.controls[volume]).value == 42)
	pane.sound._volume.hide()
	pane.tick()
	check("temporarily unavailable control keeps its place", pins.ids.has(volume) and not pins.controls.has(volume))
	pane.sound._volume.show()
	pane.tick()
	check("control returns when available again", pins.controls.has(volume))
	var before := bool(main.features.haptics.enabled)
	pins.controls[ticks].button_pressed = not before
	check("pin changes haptics", main.features.haptics.enabled != before)
	pins.controls[speed].get_child(4).pressed.emit()
	pane.tick()
	check("pinned choice reaches the player", is_equal_approx(main.features.speed.speed, 1.5)
			and pins.controls[speed].get_child(4).button_pressed)
	main.features.speed.reset()
	pins.get_child(0).get_child(1).pressed.emit()
	pins.get_child(1).get_child(2).pressed.emit()
	check("move down", pins.ids[0] == volume and pins.ids[1] == sharp)
	pins.get_child(3).get_child(1).pressed.emit()
	check("move up", pins.ids[1] == speed and pins.ids[2] == sharp)
	pins.get_child(3).get_child(3).pressed.emit()
	check("remove", not pins.ids.has(sharp))
	pins.get_child(0).get_child(0).pressed.emit()
	var restored := preload("res://ui/pinned_settings.gd").new()
	restored.bind(pane)
	check("order survives reloading preferences", restored.ids == PackedStringArray([volume, speed, ticks]))
	restored.free()
	var weather := "Room/Current/Weather/mushroom_hollow/weather"
	pins.pin(weather)
	check("weather pin for this room", pins.controls.has(weather))
	if pins.controls.has(weather):
		pins.controls[weather].get_child(2).pressed.emit()
		check("room pin controls the active room", main.features.room_settings.value("weather") == "rain")
	await _frames(3)
	check("pins fit the tablet", pins.get_combined_minimum_size().x <= pane.quick.size.x)
	main.set_environment("void")
	await _frames(3)
	pane.tick()
	check("other room keeps the pin without a stale control", pins.ids.has(weather) and not pins.controls.has(weather))
	I18n.set_language("zh_CN")
	pane.show_tab(pane.Tab.SOUND)
	pane.show_tab(pane.Tab.QUICK)
	await _frames(3)
	check("language and tab changes preserve pins", pins.controls.has(volume) and pins.controls.has(ticks)
			and pins.controls[ticks].atr("Haptic ticks") != "Haptic ticks")
	I18n.set_language("en")
	pane.quick.pages.get_child(0).pressed.emit()
	check("back to playback", not pins.visible and pane.quick.audio.is_visible_in_tree())


func _type(query: String) -> void:
	finder.start()
	var field: LineEdit = finder.form.get_field()
	field.text = query
	field.text_submitted.emit(query)
	await _frames(4)


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
