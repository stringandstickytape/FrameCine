extends "res://scripts/env/systems/env_system.gd"

## The light system (docs/environments.md, "The systems"): how a built room is lit, without a live light. The screen is
## the main light: every surface takes the film's spill. Builders ask it for their materials and lamps:
##
##   library(id, colour, options, instanced) -> ShaderMaterial   a library material on the house shader
##                (MaterialLibrary option "house": the maps' colour, normals and roughness, scaled by the house
##                lights' level, plus as emission a warm hemisphere fill, the film's spill and, until a lightmap is
##                baked, stand-in lamps). instanced: a MultiMesh's (never baked: it keeps its fill and lamps)
##   lamp_material(colour, energy, follows_house, group) -> ShaderMaterial   a light source's own glow
##                (room_lamp.gdshader: emission only, so a bake takes it as an emitter); group: house, steps, stage,
##                signs, booth, accent; the live parameters scale each group
##   add_lamp(position, colour_energy, cone_cos)   a stand-in lamp (a soft point light in the shader, no shadows)
##   add_bake_light(light)        a real light for the lightmap bake only (hidden: LightmapGI bakes hidden lights)
## The bake (scripts/env/room_bake.gd) reaches it through the room: bake_lights(), set_baking(on), set_baked(on);
## a LightmapGI added to the room is noticed by itself. The house level scales a lightmap too (it is in ALBEDO), so the
## house lights still go down when the film starts. Moved here from environments/cinema.gd (the room as code).

const MaterialLibrary := preload("res://scripts/env/material_library.gd")
const Procedural := preload("res://scripts/env/systems/kit/procedural.gd")
const LAMP_SHADER := preload("res://shaders/room_lamp.gdshader")
## The shader takes at most this many stand-in lamps.
const MAX_LAMPS := 8

static func spec() -> Dictionary:
	return {
		"kind": "light",
		"description": "How a built room is lit without a live light: library materials on the house shader (a warm "
				+ "fill, the film's spill, stand-in lamps until a lightmap is baked on the headset), the lamps' own "
				+ "glow by group, and the hidden lights the bake uses.",
		"params": {
			"fill_top": {"type": "vec3", "min": 0.0, "max": 4.0, "default": [1.1, 0.88, 0.7],
					"description": "the hemisphere fill from above (the house lights' bounce before a bake), linear RGB"},
			"fill_bottom": {"type": "vec3", "min": 0.0, "max": 4.0, "default": [0.32, 0.25, 0.21],
					"description": "the fill from below"},
			"baked_fill": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.15,
					"description": "how much of the fill stays once a lightmap is on"},
			"daylight": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					"description": "how much of the fill is there now (a carriage's daylight: none in a tunnel, "
					+ "little at night; bind it to journey.daylight)"},
			"outside_colour": {"type": "color", "default": [0.0, 0.0, 0.0], "live": true,
					"description": "the light outside that reaches in (a low sun round a bend, a lantern, an aurora, "
					+ "a lava glow): its colour (bind it to journey.light)"},
			"outside_level": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.0, "live": true, "brightness": true,
					"description": "how much of it (bind it to journey.light_level, smoothed)"},
			"outside_gain": {"type": "float", "min": 0.0, "max": 3.0, "default": 0.6,
					"description": "how strongly the light outside lights the cabin at its full level"},
			"spill": {"type": "float", "min": 0.0, "max": 6.0, "default": 3.0,
					"description": "how much the surfaces catch the screen's light (the unlit rooms' is 1)"},
			"lamp_colour": {"type": "color", "default": [1.0, 0.68, 0.42],
					"description": "the stand-in lamps' colour"},
			"lamp_energy": {"type": "float", "min": 0.0, "max": 8.0, "default": 2.6,
					"description": "the stand-in lamps' energy"},
			"lamp_range": {"type": "float", "min": 0.5, "max": 20.0, "default": 6.0,
					"description": "metres a stand-in lamp reaches"},
			"lamp_cone_deg": {"type": "float", "min": 5.0, "max": 90.0, "default": 42.0,
					"description": "the stand-in lamps' cones' half angle (up and down)"},
			"house_lamps": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true, "brightness": true,
					"description": "the house lamps' glow (sconces, ceiling cans): the ritual takes it down"},
			"step_lights": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true, "brightness": true,
					"description": "the aisle steps' and the stage's glow"},
			"signs": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true, "brightness": true,
					"description": "the exit signs' and the booth's glow"},
			"accent": {"type": "float", "min": 0.0, "max": 2.0, "default": 1.0, "live": true, "brightness": true,
					"description": "accent lamps' glow (group accent)"},
			"glow_colour": {"type": "color", "default": [1.0, 1.0, 1.0], "live": true,
					"description": "a colour the house, step and stage lamps' glow goes to by glow_mix (a cue moves "
					+ "it: the Streamline's changing cove)"},
			"glow_mix": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.0, "live": true,
					"description": "0: the lamps' own colours; 1: glow_colour"},
			"dimmed_level": {"type": "float", "min": -1.0, "max": 1.0, "default": -1.0, "live": true,
					"brightness": true, "description": "the room light's level while the film plays (light follows "
					+ "playback); -1: the app's own (the Room tab's Dimmed to)"},
			"bake": {"type": "bool", "default": true,
					"description": "the room is lit by a lightmap baked on the headset (its hidden bake lights)"},
			# Caustics: since 2026-11-08, for the Bathysphere ("go nuts on the bathysphere", the user, 2026-11-08).
			"caustics": {"type": "float", "min": 0.0, "max": 1.0, "default": 0.0, "live": true, "brightness": true,
					"description": "caustics: the light of a water's surface above, focused into a slowly drifting "
					+ "web on whatever faces up (a dome under shallow water); 0: none. Light from outside: the house "
					+ "lights do not dim it"},
			"caustic_colour": {"type": "color", "default": [0.55, 0.85, 1.0], "live": true,
					"description": "the caustics' light"},
			"caustic_scale": {"type": "float", "min": 0.3, "max": 6.0, "default": 1.6,
					"description": "metres a caustic cell spans"},
			"caustic_speed": {"type": "float", "min": 0.0, "max": 1.0, "default": 1.0, "live": true,
					# "when": only a room whose caustics are on offers the Motion setting for them.
					"motion": {"max": 1.0, "when": "caustics"},
					"description": "how fast the caustics drift (1: a point changes about once in four seconds)"},
		},
		"provides": ["bake"],
		"cost": {"draws": 0, "triangles": 0, "lights": 0, "particles": 0, "texture_mb": 0},
	}


## Each group's live parameter.
const GROUPS := {"house": "house_lamps", "steps": "step_lights", "stage": "step_lights", "signs": "signs",
		"booth": "signs", "accent": "accent"}

var _static_materials: Array[ShaderMaterial] = []
var _seat_materials: Array[ShaderMaterial] = []
## [material, energy as designed, group, colour as designed]
var _lamp_materials: Array = []
## The groups glow_colour and glow_mix colour.
const GLOW_GROUPS: Array[String] = ["house", "steps", "stage"]
## [position (room frame), colour x energy, cone cosine]
var _lamps: Array = []
var _bake_root: Node3D
var _baked := false
var _baking := false
var _lightmap: Node
var _lightmap_seen := false


func setup() -> void:
	_bake_root = Node3D.new()
	_bake_root.name = "BakeLights"
	own(_bake_root)
	room.child_entered_tree.connect(_on_child_entered)
	room.child_exiting_tree.connect(_on_child_exiting)


func _fill_top() -> Color:
	var v: Array = params["fill_top"]
	return Color(v[0], v[1], v[2])


func _fill_bottom() -> Color:
	var v: Array = params["fill_bottom"]
	return Color(v[0], v[1], v[2])


## A library material on the house shader, this room's own copy (its lamps and bake state are set on it).
func library(material_id: String, colour: Color, options := {}, instanced := false) -> ShaderMaterial:
	var o := options.duplicate()
	o.merge({"colour": colour, "spill": float(params["spill"]), "house": {"sky_top": _fill_top(),
			"sky_bottom": _fill_bottom()}})
	var shared := MaterialLibrary.get_material(material_id, o)
	var m: ShaderMaterial
	if shared != null:
		m = shared.duplicate() as ShaderMaterial
	else:
		# Without the library (a broken install): a plain lit colour on the same shader's terms.
		m = ShaderMaterial.new()
		m.shader = MaterialLibrary.SHADER_HOUSE
		m.set_shader_parameter("tint", colour)
	# The fill again, as vectors: duplicate() loses a Color set on a vec3 uniform.
	_set_fill(m, float(params["baked_fill"]) if _baked and not instanced else 1.0)
	m.set_shader_parameter("house_reference", float(room.get("ambient_level")))
	m.set_shader_parameter("contact_strength", 0.0)
	_set_caustics(m)
	(_seat_materials if instanced else _static_materials).append(m)
	return m


## The caustics' uniforms on a house material (only once a room asks for them: the map is made then).
func _set_caustics(m: ShaderMaterial) -> void:
	var k := float(params.get("caustics", 0.0))
	m.set_shader_parameter("caustics", k)
	if k <= 0.0 and m.get_shader_parameter("caustic_map") == null:
		return
	m.set_shader_parameter("caustic_map", Procedural.caustic_map())
	m.set_shader_parameter("caustic_colour", color_param("caustic_colour"))
	m.set_shader_parameter("caustic_scale", float(params["caustic_scale"]))
	m.set_shader_parameter("caustic_speed", float(params["caustic_speed"]))


## A material parameter ({library, color, tiling, ...}) as a house material.
func from_param(m: Dictionary, instanced := false) -> ShaderMaterial:
	var o := {}
	for k: String in ["tiling", "pleats", "pleat_depth", "spill"]:
		if m.has(k):
			o[k] = float(m[k])
	if m.has("tint"):
		o["tint"] = RoomSchemaRef.to_color(m["tint"])
	return library(str(m.get("library", "felt")), RoomSchemaRef.to_color(m.get("color", "#808080")), o, instanced)


func _set_fill(m: ShaderMaterial, k: float) -> void:
	k *= clampf(float(params.get("daylight", 1.0)), 0.0, 1.0)
	var t := _fill_top()
	var b := _fill_bottom()
	# The light outside comes in at the windows, whatever the day is: the lower parts get less of it.
	var oc := color_param("outside_colour")
	var o := Vector3(oc.r, oc.g, oc.b) * (clampf(float(params.get("outside_level", 0.0)), 0.0, 1.0)
			* float(params.get("outside_gain", 0.6)))
	m.set_shader_parameter("sky_top", Vector3(t.r, t.g, t.b) * k + o)
	m.set_shader_parameter("sky_bottom", Vector3(b.r, b.g, b.b) * k + o * 0.55)


func lamp_material(colour: Color, energy: float, follows_house: float, group := "accent") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LAMP_SHADER
	m.set_shader_parameter("follows_house", follows_house)
	m.set_shader_parameter("house_reference", float(room.get("ambient_level")))
	_lamp_materials.append([m, energy, group, colour])
	m.set_shader_parameter("colour", _shown_colour(colour, group))
	m.set_shader_parameter("energy", energy * _group_level(group))
	return m


## A lamp's colour as shown: its own, or toward glow_colour by glow_mix (the house, step and stage groups).
func _shown_colour(colour: Color, group: String) -> Color:
	var mix := float(params.get("glow_mix", 0.0))
	if mix <= 0.0 or not (group in GLOW_GROUPS):
		return colour
	return colour.lerp(color_param("glow_colour"), clampf(mix, 0.0, 1.0))


func _group_level(group: String) -> float:
	return float(params.get(GROUPS.get(group, "accent"), 1.0))


## A stand-in lamp until a lightmap is baked (the shader's soft point lights; MAX_LAMPS at most). Returns its index
## (-1: no room for it), for set_lamp().
func add_lamp(at: Vector3, colour_energy: Color, cone_cos: float) -> int:
	if _lamps.size() < MAX_LAMPS:
		_lamps.append([at, colour_energy, cone_cos])
		return _lamps.size() - 1
	return -1


## A stand-in lamp's colour and energy changed (a live brightness: the domestic fairy lights' glow).
func set_lamp(i: int, colour_energy: Color) -> void:
	if i >= 0 and i < _lamps.size():
		_lamps[i][1] = colour_energy
		place_lamps()


func lamp_colour() -> Color:
	return color_param("lamp_colour")


## A real light for the bake only: static, with shadows, hidden.
func add_bake_light(l: Light3D) -> void:
	l.light_bake_mode = Light3D.BAKE_STATIC if bool(params["bake"]) else Light3D.BAKE_DISABLED
	l.shadow_enabled = true
	l.visible = false
	_bake_root.add_child(l)


func _param_changed(param: String, _value: Variant) -> void:
	if param in GROUPS.values():
		for e: Array in _lamp_materials:
			(e[0] as ShaderMaterial).set_shader_parameter("energy", float(e[1]) * _group_level(str(e[2])))
	elif param in ["glow_colour", "glow_mix"]:
		for e: Array in _lamp_materials:
			(e[0] as ShaderMaterial).set_shader_parameter("colour", _shown_colour(e[3], str(e[2])))
	elif param in ["daylight", "outside_colour", "outside_level"]:
		for m in _static_materials:
			_set_fill(m, float(params["baked_fill"]) if _baked else 1.0)
		for m in _seat_materials:
			_set_fill(m, 1.0)
	elif param in ["caustics", "caustic_colour", "caustic_speed"]:
		for m in _static_materials + _seat_materials:
			_set_caustics(m)


## A group's lamp colour as shown now (tests).
func group_colour(group: String) -> Color:
	for e: Array in _lamp_materials:
		if e[2] == group:
			return (e[0] as ShaderMaterial).get_shader_parameter("colour")
	return Color.BLACK


## The lamps' glow by group, as shown now (tests).
func group_energy(group: String) -> float:
	for e: Array in _lamp_materials:
		if e[2] == group:
			return float((e[0] as ShaderMaterial).get_shader_parameter("energy"))
	return 0.0


# --- Bake hooks --------------------------------------------------------------------------------------------------------

func bake_lights() -> Node3D:
	return _bake_root


## While LightmapGI.bake() renders the surfaces: their colour at the designed level only, the lamps' glow as it is.
func set_baking(on: bool) -> void:
	_baking = on
	for m in _static_materials + _seat_materials:
		m.set_shader_parameter("bake_pass", on)
	for e: Array in _lamp_materials:
		(e[0] as ShaderMaterial).set_shader_parameter("bake_pass", on)


## A lightmap is on the room (or gone again): the static surfaces drop the stand-in lamps and most of the fill.
func set_baked(on: bool) -> void:
	_baked = on
	place_lamps()
	for m in _static_materials:
		_set_fill(m, float(params["baked_fill"]) if on else 1.0)


func is_baked() -> bool:
	return _baked


func _on_child_entered(n: Node) -> void:
	if n is LightmapGI:
		_lightmap = n


func _on_child_exiting(n: Node) -> void:
	if n == _lightmap:
		_lightmap = null


## The stand-in lamps' places in the world (the room moves when a seat is chosen); none on baked surfaces.
func place_lamps() -> void:
	if not room.is_inside_tree():
		return
	var pos := PackedVector4Array()
	var col := PackedVector4Array()
	var reach := float(params["lamp_range"])
	for l: Array in _lamps:
		var p: Vector3 = room.global_transform * Vector3(l[0])
		var c: Color = l[1]
		pos.append(Vector4(p.x, p.y, p.z, reach))
		col.append(Vector4(c.r, c.g, c.b, float(l[2])))
	while pos.size() < MAX_LAMPS:
		pos.append(Vector4.ZERO)
		col.append(Vector4.ZERO)
	for m in _static_materials + _seat_materials:
		var live := not (_baked and m in _static_materials)
		m.set_shader_parameter("lamp_position", pos)
		m.set_shader_parameter("lamp_colour", col)
		m.set_shader_parameter("lamp_count", _lamps.size() if live else 0)


func on_room_moved() -> void:
	place_lamps()


func tick(_delta: float) -> void:
	var has := _lightmap != null and (_lightmap as LightmapGI).light_data != null
	if has != _lightmap_seen:
		_lightmap_seen = has
		set_baked(has)


func static_materials() -> Array[ShaderMaterial]:
	return _static_materials


func seat_materials() -> Array[ShaderMaterial]:
	return _seat_materials


func lamp_count() -> int:
	return _lamps.size()
