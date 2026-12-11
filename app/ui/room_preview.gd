extends VBoxContainer

## A silent, offline view. The preview never instantiates a room or attaches to the player.
const W := preload("res://ui/pane_widgets.gd")
const Images := preload("res://scripts/library/library_images.gd")
const EnvLibrary := preload("res://scripts/env/env_library.gd")
const SIZE := Vector2i(1792, 448)
const FOLDER := "res://ui/room_panoramas"
const SHADER := preload("res://shaders/room_panorama.gdshader")

signal closed(enter_id: String)

var id := ""
var _images := Images.new()
var _view := TextureRect.new()
var _material := ShaderMaterial.new()
var _turn: VBoxContainer
var _name: Label
var _about: Label
var _credit: Label
var _missing: Label
var _enter: Button
var _cancel: Button


func bind(tab: ScrollContainer) -> void:
	hide()
	_images.prepared = true
	_images.texture_limit = 2
	tab.add_child(_images)
	_cancel = W.button("Cancel", close)
	_enter = W.button("Enter room", func() -> void: close(true))
	_name = W.ellipsis(W.label("", &"AccentLabel"))
	W.content(_name)
	add_child(W.hbox([_cancel, _name, _enter]))
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.resized.connect(func() -> void: _view.custom_minimum_size.y = roundf(_view.size.x * 0.5))
	_material.shader = SHADER
	_view.material = _material
	add_child(_view)
	_turn = W.slider_row("Look around", -180, 180, 1, func(v: float) -> String: return "%d°" % int(v),
			func(v: float) -> void: _material.set_shader_parameter("yaw", deg_to_rad(v)))
	_turn.remove_meta("setting")
	add_child(_turn)
	_missing = W.help("No panorama for this room.")
	add_child(_missing)
	_about = W.label("")
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	W.content(_about)
	add_child(_about)
	_credit = W.help("")
	W.content(_credit)
	add_child(_credit)


static func path_for(room: String) -> String:
	return FOLDER.path_join(room.replace(":", "_") + ".jpg")


func open(room: String, title: String, personal: bool) -> void:
	id = room
	refresh(title, personal)
	_material.set_shader_parameter("yaw", 0.0)
	W.set_slider(_turn, 0)
	_turn.hide()
	_view.hide()
	_missing.visible = personal or room == "passthrough" or not FileAccess.file_exists(path_for(room))
	show()
	if not _missing.visible:
		_images.request(path_for(room), SIZE, _loaded.bind(room))


func refresh(title: String, personal: bool) -> void:
	_name.text = title
	var about := "" if personal else EnvLibrary.description_of(id)
	_about.visible = about != ""
	_about.text = tr(about) if about != "" else ""
	_credit.visible = not personal
	_credit.text = "" if personal else tr("Built by %s") % EnvLibrary.builder_of(id)


func _loaded(texture: Texture2D, room: String) -> void:
	if room == id:
		_view.texture = texture
		_view.show()
		_turn.show()


func close(enter := false) -> void:
	var selected := id
	id = ""
	_images.forget_waiting()
	_view.texture = null
	hide()
	closed.emit(selected if enter else "")
