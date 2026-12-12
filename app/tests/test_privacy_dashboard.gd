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
	main.set_environment("void")
	main.ui.show_panel()
	var pane: Node = main.ui.ui
	pane.show_tab(pane.Tab.SYSTEM)
	pane.show_section("Privacy")
	for i in 6:
		await process_frame
	var page: Node = pane.system.privacy_page
	page.refresh()
	check(page.is_visible_in_tree(), "System Privacy")
	check("GitHub" in page.services.text and "Share files" in page.services.text, "service summary")
	check("Anthropic" in page.providers.text and "OpenAI" in page.providers.text and "Google Gemini" in page.providers.text, "defaults before enabling")
	check("No API key" not in page.providers.text and page.providers.text.count("Off") == 4, "off before keys")
	var label: String = page.names([{"name": "Study PC", "connected": true, "address": "private address", "id": "private id", "token": "secret"}])
	check(label == "Study PC (connected)", "names only")
	f.companion.set_setting("companion_provider", "openai")
	f.companion.set_setting("notes_provider", "openai")
	f.companion.set_setting("prepare", true)
	await process_frame
	page.refresh()
	check("Anthropic" not in page.providers.text and page.providers.text.count("OpenAI") == 3, "provider changes")
	check("Google Gemini" in pane.system.companion_row._recipients.text, "preparation disclosure")
	f.update.base_url = "https://example.invalid?token=secret"
	page.refresh()
	check("Custom update server" in page.services.text and "secret" not in page.services.text, "hide server credentials")
	f.update.base_url = preload("res://scripts/update/update_core.gd").DEFAULT_BASE_URL
	f.companion.set_setting("companion_provider", "anthropic")
	page.refresh()
	pane.system.ensure_control_visible(page.providers)
	for i in 5:
		await process_frame
	if DisplayServer.get_name() != "headless" and OS.has_environment("OUTPUT_SHOT"):
		await RenderingServer.frame_post_draw
		main.ui.panel.viewport.get_texture().get_image().save_png(OS.get_environment("OUTPUT_SHOT"))
	print("test_privacy_dashboard: %d passed, %d failed" % [count - failed, failed])
	quit(int(failed > 0))
