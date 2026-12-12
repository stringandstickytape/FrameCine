extends SceneTree

var main: Node3D
var count := 0
var failed := 0


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.read_only = true
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func _run() -> void:
	await process_frame
	var f: Node = main.features
	var mix: RefCounted = f.env_audio.mix
	var M := preload("res://scripts/env/room_mix.gd")
	var beds := preload("res://scripts/env/systems/sound_bed.gd")
	var top := float(beds.spec().params.gain_db.max)
	for name: String in beds.SOUNDS:
		if name != "silence":
			var db := float(beds.LEVELS.get(name, 0.0))
			check(db <= f.env_audio.LEVEL_TARGET_DB - 12.0 and db + top < f.env_audio.LEVEL_TARGET_DB - 2.0, name)
	main.set_environment("snowed_in_cabin")
	var host: Node = main.env.host
	var wind: Node = host.system("wind")
	var fire: Node = host.system("hearth")
	var acoustics: Node = host.system("acoustics")
	var wet: float = acoustics.reverb().wet
	var before: float = wind.designed_db()
	var base: float = fire.designed_db()
	check(M.gain("weather") == 1.0 and not main.screen.listen_only, "defaults")
	mix.set_gain("weather", 0.5)
	check(absf(wind.designed_db() - before + 6.02) < 0.01, "weather -6 dB")
	check(fire.designed_db() == base, "independent fire")
	fire.external_gain = 0.5
	mix.set_gain("distance", 0.5)
	check(absf(fire.designed_db() - base + 12.04) < 0.02, "preserve burn-down")
	mix.set_gain("animals", 0.5)
	mix.set_gain("events", 0.5)
	check(M.sound_gain("tawny_owl") == 0.25 and M.sound_gain("crickets") == 0.5, "calls versus loops")
	check(M.sound_gain("wind") == 0.5 and M.sound_gain("projector") == 1.0, "mechanical loop")
	mix.set_gain("reverb", 0.5)
	check(wet > 0 and is_equal_approx(acoustics.reverb().wet, wet * 0.5), "wet signal")
	mix.save("A")
	mix.set_gain("machinery", 0.0)
	mix.set_gain("reverb", 0.0)
	mix.save("B")
	check(M.sound_gain("projector") == 0 and acoustics.reverb().wet == 0, "silence")
	mix.reset()
	check(M.sound_gain("bird") == 1.0 and is_equal_approx(acoustics.reverb().wet, wet), "reset")
	mix.recall("A")
	check(M.gain("machinery") == 1.0 and M.gain("weather") == 0.5, "first mix intact")
	var voice: Node = f.env_audio.play("bird", -10)
	check(voice != null and absf(voice.volume_db + 22.04) < 0.02, "animal call")
	mix.set_gain("events", 0)
	check(voice.volume_db < -100, "live event mute")
	mix.recall("B")
	mix.load_active(main.settings)
	check(M.gain("machinery") == 0.0 and mix.exists("A"), "active and saved settings")
	main.set_environment("shopfront_1906")
	host = main.env.host
	check(host.system("acoustics").reverb().wet == 0.0, "room change")
	var piano: Node = host.system("piano")
	piano._fade = 1.0
	var music: float = piano.designed_db()
	mix.set_gain("music", 0.25)
	check(absf(piano.designed_db() - music + 12.04) < 0.02, "attenuate piano")
	main.open_path("stub://flat_sbs")
	for i in 6:
		await process_frame
	check(main.screen.is_shown(), "screen on")
	main.screen.set_listen_only(true)
	main.screen.set_shown(true)
	check(not main.screen.is_shown() and not main.screen.get_node("Flat").visible and main.player.is_playing(), "listen during film")
	main.screen.set_listen_only(false)
	check(main.screen.is_shown(), "restore playing picture")
	main.screen.set_shown(false)
	main.screen.set_listen_only(true)
	main.screen.set_listen_only(false)
	check(not main.screen.is_shown(), "respect stopped screen")
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.SOUND)
	pane.show_section("Room mixer")
	for i in 5:
		await process_frame
	var panel: Node = pane.sound.mixer
	check(panel.is_visible_in_tree() and panel.rows.size() == 7, "seven controls")
	if OS.get_environment("OUTPUT_SHOT") != "":
		await RenderingServer.frame_post_draw
		main.ui.panel.viewport.get_texture().get_image().save_png(OS.get_environment("OUTPUT_SHOT"))
	panel._save()
	check(panel._confirm, "confirm overwrite")
	panel._select(2)
	check(not panel._confirm and panel.load_mix.disabled, "empty slot cancels overwrite")
	mix.reset()
	main.set_environment("void")
	await process_frame
	print("test_room_mix: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
