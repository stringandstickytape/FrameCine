extends VBoxContainer

const W := preload("res://ui/pane_widgets.gd")
const Mix := preload("res://scripts/env/room_mix.gd")
var mix: Mix
var screen: Node
var listen: Button
var store: Button
var load_mix: Button
var slots: HFlowContainer
var rows := {}
var slot := "A"
var _confirm := false


func bind(app: Node) -> void:
	mix = app.features.env_audio.mix
	screen = app.screen
	listen = W.toggle("Screen off", screen.set_listen_only)
	add_child(W.flow([listen, W.button("Reset mix", mix.reset)]))
	add_child(W.help("Playback continues while the main picture is hidden. Tap again to bring it back."))
	slots = W.choices(["A", "B", "C"], _select)
	store = W.button("Save mix", _save)
	load_mix = W.button("Load mix", func() -> void: mix.recall(slot))
	add_child(slots)
	slots.add_child(store)
	slots.add_child(load_mix)
	add_child(W.help("Save three mixes to use across rooms. Each slider scales the sound already in the room."))
	var labels := ["Weather", "Machinery", "Distant activity and fire", "Animals", # i18n
			"Room music", "Reverberation", "Occasional events"] # i18n
	for i in Mix.CHANNELS.size():
		_row(Mix.CHANNELS[i], labels[i])
	add_child(W.help("Calls and bells follow both their category and the events slider."))
	visibility_changed.connect(sync)
	mix.changed.connect(sync)


func _row(channel: String, label: String) -> void:
	var row := W.slider_row(label, 0.0, 100.0, 5.0, func(v: float) -> String: return "%d %%" % roundi(v),
			func(v: float) -> void: mix.set_gain(channel, v / 100.0))
	add_child(row)
	rows[channel] = row


func _select(index: int) -> void:
	slot = Mix.SLOTS[index]
	sync()


func _save() -> void:
	if mix.exists(slot) and not _confirm:
		_confirm = true
		store.text = tr("Replace mix?")
		return
	mix.save(slot)


func sync() -> void:
	_confirm = false
	store.text = tr("Save mix")
	W.set_on(listen, screen.listen_only)
	W.set_choice(slots, Mix.SLOTS.find(slot))
	load_mix.disabled = not mix.exists(slot)
	for channel: String in rows:
		W.set_slider(rows[channel], Mix.gain(channel) * 100.0)
