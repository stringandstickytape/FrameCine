extends SceneTree

## Tests for the notice of a decoder fault on VP9 (scripts/play/hw_video.gd) in the real main scene: nothing is said
## while the engine reports no fault; when it reports one, the viewer is told once, the status and the System row's
## Details keep it, and the two texts say what to do.
## Run: godot --headless --xr-mode off --path app --script res://tests/test_hw_video_fault.gd

const HwVideoRow := preload("res://ui/hw_video_row.gd")

var _failures := 0
var _checks := 0
var main: Node3D


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	main.settings.read_only = true
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	for i in 5:
		await process_frame
	var hw: Node = main.features.hwvideo
	_check("the feature is there", hw != null)
	main.open_path("stub://flat_mono")
	await create_timer(2.5).timeout
	_check("nothing said while the decoder is well", not hw.vp9_fault_told and hw.vp9_fault_notice == ""
			and str(hw.status()["vp9_off_reason"]) == "")
	_check("the row says whether VP9 is in hardware", HwVideoRow.details_text(hw.status()).contains("VP9")
			and not HwVideoRow.details_text(hw.status()).contains("failed"))
	var changes := [0]
	hw.changed.connect(func() -> void: changes[0] += 1)
	hw.test_vp9_off_reason = "The hardware decoder failed on VP9 earlier in this run."
	await create_timer(hw.FAULT_CHECK_SECONDS + 0.5).timeout
	_check("the fault is seen within a second, and the row is told", hw.vp9_fault_told and changes[0] == 1)
	_check("the notice waits for the film to settle", hw.vp9_fault_notice == "")
	await create_timer(hw.FAULT_SETTLE_SECONDS + 0.5).timeout
	# The film on the screen is a test pattern, not a hardware source in software: the "no picture" text.
	_check("the viewer is told what to do (%s)" % hw.vp9_fault_notice.replace("\n", " / "),
			hw.vp9_fault_notice == hw.vp9_fault_text(false) and hw.vp9_fault_notice.contains("FrameCine")
			and hw.vp9_fault_notice.contains("firmware bug") and hw.vp9_fault_notice.count("\n") == 2)
	_check("the other text says the film goes on in software", hw.vp9_fault_text(true).contains("software")
			and hw.vp9_fault_text(true).contains("4K at 30 fps") and hw.vp9_fault_text(true) != hw.vp9_fault_text(false))
	_check("the status keeps the reason", str(hw.status()["vp9_off_reason"]) != "")
	_check("and so do the row's Details", HwVideoRow.details_text(hw.status()).contains("failed"))
	var told: String = hw.vp9_fault_notice
	await create_timer(hw.FAULT_CHECK_SECONDS + hw.FAULT_SETTLE_SECONDS + 0.5).timeout
	_check("once only", hw.vp9_fault_notice == told and changes[0] == 1 and not hw.is_processing())
	await _footer()
	print("test_hw_video_fault: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


## The panel's footer cuts a line that is too long for it: every line of the notices fits, in each language, and
## the footer shows the lines one after another.
func _footer() -> void:
	var hw: Node = main.features.hwvideo
	var rec: Node = main.features.decoder_recovery
	main.ui.show_panel()
	await create_timer(1.0).timeout
	var label: Label = main.ui.ui._toast_label
	main.ui.ui.show_toast("x")
	await process_frame
	await process_frame
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	for lang: String in ["en", "zh_CN"]:
		TranslationServer.set_locale(lang)
		var lines: Array = Array(hw.vp9_fault_text(true).split("\n")) + Array(hw.vp9_fault_text(false).split("\n"))
		lines.append(rec.tr("The video decoder keeps stopping on this video."))
		lines.append(rec.tr("This can be a headset firmware bug."))
		for line: String in lines:
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			_check("fits the footer in %s (%.0f of %.0f): %s" % [lang, w, label.size.x, line], w <= label.size.x - 8.0)
	TranslationServer.set_locale("en")
	main.ui.notify("First line.\nSecond line.\nThird line.", 1.5)
	await create_timer(0.2).timeout
	_check("the footer shows the first line", main.ui.ui.toast_text() == "First line.")
	await create_timer(0.5).timeout
	_check("then the second", main.ui.ui.toast_text() == "Second line.")
	await create_timer(0.5).timeout
	_check("then the third", main.ui.ui.toast_text() == "Third line.")
	await create_timer(1.0).timeout
	_check("and then nothing", main.ui.ui.toast_text() == "")
	main.ui.notify("One.\nTwo.", 1.0)
	await create_timer(0.2).timeout
	main.ui.notify("Another notice.")
	await create_timer(0.6).timeout
	_check("a newer notice is not written over", main.ui.ui.toast_text() == "Another notice.")


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: " + what)
