extends VBoxContainer

const W := preload("res://ui/pane_widgets.gd")
const Screenings := preload("res://scripts/env/period_screenings.gd")
var rooms := Screenings.new()
var info := W.label("", &"AccentLabel")
var dates: VBoxContainer
var choice: HFlowContainer
var options := W.vbox()
var episode := false
var year := 1983
var _file := ""
var _detected := 0


func bind(app: Node) -> void:
	rooms.main = app
	W.content(info)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(info)
	dates = W.slider_row("Programme year", 1888, 2099, 1, func(v: float) -> String: return str(int(v)), _year)
	add_child(dates)
	add_child(W.label("Picture treatment"))
	choice = W.choices(["Clean picture", "Light effects", "Period effects"], rooms.picture)
	add_child(choice)
	add_child(W.help("Clean keeps the room and your normal picture. Period effects also use the set’s speaker when available."))
	add_child(options)
	visibility_changed.connect(sync)
	app.file_opened.connect(func(_path: String) -> void: sync())


func sync() -> void:
	if not is_visible_in_tree():
		return
	rooms.discover(rooms.main)
	if _file != rooms.main.current_path:
		_file = rooms.main.current_path
		var details := Screenings.programme(_file)
		_detected = details.year
		episode = details.episode
		year = _detected if _detected else 1983
	W.set_slider(dates, year)
	W.set_choice(choice, rooms.mode)
	_year(year)


func _year(v: float) -> void:
	year = int(v)
	info.text = tr("Programme dated %d") % _detected if _detected else tr("Date unknown · choose a year")
	for child in options.get_children():
		options.remove_child(child)
		child.queue_free()
	for id: String in rooms.suggestions(year, episode):
		var open := W.button("", _open.bind(id))
		W.content(open)
		open.text = tr(rooms.entries[id][1])
		open.clip_text = true
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		options.add_child(open)


func _open(id: String) -> void:
	if not rooms.choose(id):
		info.text = tr("Room unavailable")
