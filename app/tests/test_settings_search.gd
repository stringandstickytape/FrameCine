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
	print("test_settings_search: %d checks, %s" % [checks, "all passed" if failures == 0 else "%d FAILED" % failures])
	quit(failures)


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
