extends RefCounted

## M1 Grand Tour — 2004 British Grand Tourer interior (app/environments/m1_grand_tour.env.json;
## docs/environments/rooms/m1_grand_tour.md). Built by Gemini 4 Neon Extra High.
## Sculpted in Blender (res://environments/m1_grand_tour/gt_2004_interior.glb, CC0 1.0) into 8 VR-optimised
## material groups with metre-scale automotive UVs and baked 24-ray BVH crevice/contact ambient occlusion
## in vertex colours (COLOR_0), wired onto FrameCine's house, clearcoat/chrome reflection, and lamp shaders:
##   - Sleek curved GT saloon greenhouse: slim raked A/B/C pillars, seamless trapezoidal side windows with
##     chrome daylight-opening brightwork & rubber seals, sculpted power-domed GT bonnet & wing mirrors
##   - Iconic twin-wing stitched-hide & book-matched burr-walnut dashboard flowing into sweeping walnut door cards
##   - Four gleaming knurled-chrome bullseye vents + turned-chrome organ-stop pull plungers
##   - Central chrome-bezel analogue clock (`PieceClock`, live system time, zero watch branding)
##   - Hooded RHD 4-gauge chrome-ringed instrument binnacle with live animated speedo/tacho needles & 4-spoke
##     charcoal leather steering wheel (unbranded hub!), alloy shift paddles & drilled sport pedals
##   - Sloping burr-walnut centre waterfall with 4+4 chrome-rimmed soft keys framing a LIVE SYNCED auxiliary
##     `DashScreen` (mirrors `Flat.material_override` directly — 1 quad, 2 tris, 1 draw, zero extra SubViewports!)
##   - Natural automotive-position reclined cobra front bucket seats (strictly empty!) + plush 3-across rear bench
##     (dead-centre seat at (0, 0, 0)) + seatback-mounted walnut-backed rear cinema screen
##   - Animated twin front wipers + wet laminated windscreen with live swept clear-arc mask
##   - Three instant live-switchable coachbuilt trims: Saddle & Burr Walnut, Charcoal & Dark Walnut, Oxblood & Dark Walnut
##   - Zero trademarks/logos, zero people, static tinted mirrors only, zero live lights.

const MaterialLibrary := preload("res://scripts/env/material_library.gd")
const Reflect := preload("res://scripts/env/systems/kit/reflect.gd")
const WINDSCREEN_SHADER := preload("res://shaders/env_gt_windscreen.gdshader")
const WINDOW_REFLECT_SHADER := preload("res://shaders/env_cabin_window_reflect.gdshader")

## The cabins, by the kit's `variant` (the room's Cabin setting): the same body, glass and anchors, so the rain panes,
## the windscreen and the wipers fit both (tools/gt_blender has the scripts that made them).
const GLB_PATHS := {
	"gt_2004": "res://environments/m1_grand_tour/gt_2004_interior.glb",
	"saloon": "res://environments/m1_grand_tour/saloon_2020s_interior.glb",
	# A touring coach's lounge (tools/gt_blender/tour_bus.py): a body of its own, so a room maps its screen, its
	# panes and the road system's ride height by the same setting.
	"tour_bus": "res://environments/m1_grand_tour/tour_bus_interior.glb",
	# A railway carriage (tools/gt_blender/rail_saloon.py): a first-class open saloon, the viewer in a window seat
	# on its left, so the body is not about the seat's middle (the room's cabin has centre_x).
	"rail_saloon": "res://environments/m1_grand_tour/rail_saloon_interior.glb",
	# A private sleeping car (tools/gt_blender/rail_sleeper.py): the viewer sits up in a wide bed against the right
	# wall, the screen in a walnut cabinet at its foot; the body is not about the viewer either (centre_x).
	"rail_sleeper": "res://environments/m1_grand_tour/rail_sleeper_interior.glb",
}
## The windscreen the app draws in each cabin: [width at the foot, at the head, height up the slope, bow], and the
## wiper arms' length (m).
const WINDSCREENS := {"tour_bus": [2.24, 2.24, 1.12, 0.06], "rail_saloon": [0.02, 0.02, 0.02, 0.0],
		"rail_sleeper": [0.02, 0.02, 0.02, 0.0]}
const WIPER_ARMS := {"tour_bus": 0.95, "rail_saloon": 0.01, "rail_sleeper": 0.01}
## The lamps' stand-ins for the bake, where a cabin is not the car's size: [place, strength]. The coach's are low,
## under the warm lines in its sills, over the lounge's sofas and the dinette: no light from the ceiling.
const LAMPS := {"tour_bus": [[Vector3(-1.0, 0.74, -1.0), 0.4], [Vector3(1.0, 0.74, -1.0), 0.4],
		[Vector3(-0.95, 0.74, -4.0), 0.3], [Vector3(0.95, 0.74, -4.0), 0.3]],
		"rail_saloon": [[Vector3(0.93, 2.1, 3.2), 0.5], [Vector3(0.93, 2.1, 0.6), 0.6], [Vector3(0.93, 2.1, -2.0), 0.6],
		[Vector3(0.93, 2.1, -4.8), 0.5], [Vector3(0.93, 2.1, -8.0), 0.45]],
		# Over the bed, between its foot and the cabinet, over the armchairs, the settee and the far end.
		"rail_sleeper": [[Vector3(-0.15, 2.2, 0.3), 0.55], [Vector3(-0.625, 2.25, -1.85), 0.5], [Vector3(-1.1, 2.25, -4.3), 0.5],
		[Vector3(-0.625, 2.25, -6.6), 0.45], [Vector3(-0.625, 2.25, -9.0), 0.45]]}
## The middle screen in each cabin's dash (m).
const DASH_SCREENS := {"gt_2004": Vector2(0.156, 0.088), "saloon": Vector2(0.21, 0.118), "tour_bus": Vector2(0.23, 0.13),
		"rail_saloon": Vector2(0.02, 0.012), "rail_sleeper": Vector2(0.02, 0.012)}
const PIECES: Array[String] = ["gt_2004_cabin", "gt_2004_dash"]

const DOME_WARM := Color(1.0, 0.88, 0.68)
const COVE_COOL := Color(0.86, 0.92, 1.0)

## The coach's low lights (tools/gt_blender/tour_bus.py, low_lights()): a warm line in each sill (GT_mat_dome, the house
## lamps: out for the film) and toe strips at the foot of the furniture (GT_mat_cove) whose light the rig draws on the
## floor. The toe strips are warm before the film and fade to a low blue while it plays (the user, 2026-12-02: "low
## downlighting", "tasteful blue strip downlights at low light when watching a movie").
const BUS_SILL := Color(1.0, 0.78, 0.52)
const BUS_TOE_WARM := Color(1.0, 0.70, 0.42)
const BUS_TOE_FILM := Color(0.18, 0.40, 1.0)
## The toe strips' glow and their light on the floor: [before the film, in it].
const BUS_TOE_ENERGY := Vector2(1.5, 1.1)
const BUS_POOL_ENERGY := Vector2(0.10, 0.095)
## Seconds the toe strips take to change between the two.
const BUS_FILM_FADE := 4.0
const FLOOR_GLOW_SHADER := preload("res://shaders/env_floor_glow.gdshader")
const PAINT_TEMPEST := Color(0.11, 0.145, 0.185)

## Three British coachbuilt trims (live-applied to GT_mat_hide and GT_mat_walnut without rebuilding!).
const TRIMS := {
	"saddle":   {"hide": Color(0.77, 0.67, 0.53), "walnut": Color(0.28, 0.125, 0.055)},
	"charcoal": {"hide": Color(0.14, 0.16, 0.21), "walnut": Color(0.18, 0.092, 0.055)},
	"oxblood":  {"hide": Color(0.46, 0.10, 0.12), "walnut": Color(0.20, 0.095, 0.058)},
	"linen":    {"hide": Color(0.92, 0.92, 0.90), "walnut": Color(0.16, 0.085, 0.05)},
	# The journeys that never were (docs/fantasy-journeys-ideas.md), each its own.
	"russet":   {"hide": Color(0.58, 0.27, 0.12), "walnut": Color(0.30, 0.15, 0.06)},
	"ivory":    {"hide": Color(0.90, 0.86, 0.74), "walnut": Color(0.42, 0.27, 0.11)},
	"midnight": {"hide": Color(0.10, 0.14, 0.30), "walnut": Color(0.15, 0.08, 0.05)},
	"moss":     {"hide": Color(0.13, 0.24, 0.20), "walnut": Color(0.12, 0.08, 0.06)},
	"amberwood": {"hide": Color(0.44, 0.27, 0.11), "walnut": Color(0.16, 0.11, 0.06)},
	"lacquer":  {"hide": Color(0.36, 0.07, 0.08), "walnut": Color(0.07, 0.06, 0.06)},
	"brass":    {"hide": Color(0.16, 0.20, 0.17), "walnut": Color(0.42, 0.27, 0.10)},
	"adobe":    {"hide": Color(0.62, 0.36, 0.22), "walnut": Color(0.26, 0.15, 0.09)},
	"ermine":   {"hide": Color(0.84, 0.85, 0.90), "walnut": Color(0.50, 0.43, 0.36)},
	"meadow":   {"hide": Color(0.80, 0.80, 0.66), "walnut": Color(0.60, 0.46, 0.28)},
	"garnet":   {"hide": Color(0.36, 0.07, 0.09), "walnut": Color(0.12, 0.09, 0.08)},
	"regolith": {"hide": Color(0.66, 0.67, 0.70), "walnut": Color(0.17, 0.17, 0.19)},
	"basalt":   {"hide": Color(0.085, 0.085, 0.095), "walnut": Color(0.36, 0.13, 0.04)},
	"rust":     {"hide": Color(0.46, 0.20, 0.12), "walnut": Color(0.70, 0.68, 0.64)},
	"marble": {"hide": Color(0.84, 0.8, 0.72), "walnut": Color(0.4, 0.34, 0.2)},
	"fern": {"hide": Color(0.1, 0.26, 0.16), "walnut": Color(0.36, 0.24, 0.14)},
	"pearl": {"hide": Color(0.86, 0.88, 0.9), "walnut": Color(0.08, 0.42, 0.46)},
	"neon": {"hide": Color(0.07, 0.07, 0.1), "walnut": Color(0.46, 0.06, 0.34)},
	"gentian": {"hide": Color(0.12, 0.16, 0.42), "walnut": Color(0.5, 0.4, 0.24)},
	"buttercup": {"hide": Color(0.78, 0.62, 0.16), "walnut": Color(0.24, 0.4, 0.16)},
	"lagoon":   {"hide": Color(0.10, 0.34, 0.38), "walnut": Color(0.40, 0.34, 0.26)},
	"glacier":  {"hide": Color(0.60, 0.66, 0.88), "walnut": Color(0.30, 0.26, 0.24)},
	"blossom":  {"hide": Color(0.80, 0.50, 0.56), "walnut": Color(0.40, 0.24, 0.17)},
}

## A variant's own slot materials: [library, colour, repeats of the mesh's UV, roughness scale, normal strength,
## reflects]. The sleeping car (tools/gt_blender/rail_sleeper.py): its hues are in its vertex colours.
const SLOT_LIBS := {"rail_sleeper": {
	"GT_mat_hide": ["velvet", Color(0.92, 0.92, 0.92), 3.0, 1.0, 0.55, false],
	"GT_mat_walnut": ["walnut_veneer", Color(0.34, 0.15, 0.075), 2.0, 0.4, 0.6, false],
	"GT_mat_soft_trim": ["linen", Color(0.95, 0.94, 0.9), 3.0, 1.0, 0.5, false],
	"GT_mat_hard_trim": ["white_marble", Color(0.93, 0.92, 0.9), 2.0, 0.45, 0.3, false],
	"GT_mat_metal": ["brass", Color(0.86, 0.66, 0.30), 2.2, 0.3, 0.2, true],
	"GT_mat_paint": ["plush_carpet", Color(0.9, 0.9, 0.9), 3.0, 1.0, 0.7, false],
}}

## Static immutable geometry & anchor cache parsed once from the CC0 .glb so room rebuilds take < 2 ms!
static var _glb_cache: Dictionary = {}


static func build(piece: String, c: Object, _xf: Transform3D, _size: Vector3, _e: Dictionary) -> void:
	match piece:
		"gt_2004_cabin":
			_build_cabin(c)
		"gt_2004_dash":
			_build_dash_and_live(c)


static func _variant(c: Object) -> String:
	var v := str((c.kit.params as Dictionary).get("variant", ""))
	return v if GLB_PATHS.has(v) else "gt_2004"


static func _load_glb(variant: String) -> Dictionary:
	if _glb_cache.has(variant):
		return _glb_cache[variant]
	var GLB_PATH: String = GLB_PATHS[variant]
	var bytes := FileAccess.get_file_as_bytes(GLB_PATH)
	if bytes.is_empty():
		push_error("m1_grand_tour: missing GLB asset at %s" % GLB_PATH)
		return {}
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_error("m1_grand_tour: failed to parse %s (err=%d)" % [GLB_PATH, err])
		return {}
	var scene := doc.generate_scene(state)
	if scene == null:
		push_error("m1_grand_tour: generate_scene returned null for %s" % GLB_PATH)
		return {}
	var meshes := {}
	var anchors := {}
	_collect_nodes(scene, Transform3D.IDENTITY, meshes, anchors)
	scene.free()
	_glb_cache[variant] = {"meshes": meshes, "anchors": anchors}
	return _glb_cache[variant]


static func _collect_nodes(node: Node, parent_xf: Transform3D, meshes: Dictionary, anchors: Dictionary) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var slot := _canonical_slot(node.name)
		meshes[slot] = {"mesh": (node as MeshInstance3D).mesh, "xf": xf}
	elif node is Node3D and not node.name.begins_with("GT_") and node.get_child_count() == 0:
		anchors[str(node.name)] = xf
	for child in node.get_children():
		_collect_nodes(child, xf, meshes, anchors)


static func _canonical_slot(raw: String) -> String:
	for k: String in ["GT_mat_hide", "GT_mat_walnut", "GT_mat_soft_trim", "GT_mat_hard_trim",
			"GT_mat_metal", "GT_mat_paint", "GT_mat_dome", "GT_mat_cove"]:
		if raw.begins_with(k):
			return k
	return raw


static func _house_uv_ao(c: Object, lib_id: String, col: Color, uv_repeat: Vector2,
		rough_scale := 0.9, norm_str := 0.6, ao_str := 0.45,
		reflect_metal := -1.0, reflect_amount := 0.0, reflect_rough := 0.14, reflect_flat := true) -> ShaderMaterial:
	var light: Node = c.kit._light
	var d := {"library": lib_id, "color": [col.r, col.g, col.b]}
	var m: ShaderMaterial = light.from_param(d, reflect_metal >= 0.0)
	m.set_shader_parameter("use_mesh_uv", true)
	m.set_shader_parameter("uv_repeat", uv_repeat)
	m.set_shader_parameter("instance_tint", true)
	m.set_shader_parameter("roughness_scale", rough_scale)
	m.set_shader_parameter("normal_strength", norm_str)
	m.set_shader_parameter("ao_strength", ao_str)
	if reflect_metal >= 0.0:
		Reflect.make(m, reflect_metal, reflect_amount, reflect_rough, reflect_flat)
		c.kit._reflect.append(m)
	return m


static func _mats(c: Object) -> Dictionary:
	var room: Node = c.room
	if room.has_meta("gt_mats"):
		return room.get_meta("gt_mats")
	var light: Node = c.kit._light
	var bus := _variant(c) == "tour_bus"
	var m := {
		"GT_mat_hide": _house_uv_ao(c, "brown_leather", TRIMS["saddle"]["hide"], Vector2(4.4, 4.4), 0.84, 0.34, 0.40),
		"GT_mat_walnut": _house_uv_ao(c, "walnut_veneer", TRIMS["saddle"]["walnut"], Vector2(2.4, 2.4), 0.36, 0.65, 0.85, 0.0, 0.38, 0.14, false),
		"GT_mat_soft_trim": _house_uv_ao(c, "black_leather", Color.WHITE, Vector2(3.6, 3.6), 0.92, 0.32, 0.35),
		"GT_mat_hard_trim": _house_uv_ao(c, "dark_metal", Color.WHITE, Vector2(2.0, 2.0), 0.85, 0.25, 0.35),
		"GT_mat_metal": _house_uv_ao(c, "brushed_steel", Color.WHITE, Vector2(2.2, 2.2), 0.25, 0.20, 0.15, 0.96, 0.88, 0.10, true),
		"GT_mat_paint": _house_uv_ao(c, "dark_metal", PAINT_TEMPEST, Vector2(1.5, 1.5), 0.32, 0.12, 0.20, 0.18, 0.78, 0.12, true),
		# The coach's: its sill lines go out with the house lamps; its toe strips the rig keeps at a level of their own.
		"GT_mat_dome": light.lamp_material(BUS_SILL, 1.6, 1.0, "house") if bus
				else light.lamp_material(DOME_WARM, 1.45, 0.85, "house"),
		"GT_mat_cove": light.lamp_material(BUS_TOE_WARM, BUS_TOE_ENERGY.x, 0.0, "accent") if bus
				else light.lamp_material(COVE_COOL, 1.15, 0.30, "accent"),
	}
	# A variant whose model carries its own hues in its vertex colours (the sleeping car's velvets, linen, marble,
	# brass and carpet): each slot's own library material at a plain colour, and no trim to switch.
	var own: Dictionary = SLOT_LIBS.get(_variant(c), {})
	for slot: String in own:
		var e: Array = own[slot]
		m[slot] = _house_uv_ao(c, str(e[0]), e[1], Vector2(float(e[2]), float(e[2])), float(e[3]), float(e[4]), 0.4,
				0.96 if bool(e[5]) else -1.0, 0.8, 0.16, true)
	if not own.is_empty():
		m["no_trim"] = true
	# Aliases for trim live-switching in GtLiveRig
	m["hide"] = m["GT_mat_hide"]
	m["walnut"] = m["GT_mat_walnut"]
	room.set_meta("gt_mats", m)
	return m


static func _build_cabin(c: Object) -> void:
	var data := _load_glb(_variant(c))
	if data.is_empty():
		return
	var mats := _mats(c)
	var holder := GtInteriorHolder.new()
	holder.setup(data["meshes"], mats)
	c.halls.append(holder)

	# Warm subtle top-down cabin stand-in lamps (0 live lights — shader stand-ins + hidden bake lights!)
	if LAMPS.has(_variant(c)):
		for l: Array in LAMPS[_variant(c)]:
			c.lamps.append([l[0], DOME_WARM, l[1]])
		return
	c.lamps.append([Vector3(0.0, 1.40, -1.28), DOME_WARM, 0.55])
	c.lamps.append([Vector3(0.0, 1.44, -0.18), DOME_WARM, 0.50])


static func _build_dash_and_live(c: Object) -> void:
	var variant := _variant(c)
	var data := _load_glb(variant)
	if data.is_empty():
		return
	var anchors: Dictionary = data["anchors"]
	var mats := _mats(c)
	var is_rail := variant == "rail_saloon" or variant == "rail_sleeper"

	# 1. Live System-Time Central Chrome Analogue Clock (road vehicles only; railways have no dash clock).
	if not is_rail:
		var clk_xf: Transform3D = anchors.get("ClockAnchor", Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0.0, 0.942, -1.708)))
		var clk_n: Vector3 = clk_xf.basis.z.normalized()
		var clk_u: Vector3 = clk_xf.basis.x.normalized() * 0.0255
		var clk_v: Vector3 = clk_xf.basis.y.normalized() * 0.0255
		c.clocks.append([clk_xf.origin + clk_n * 0.002, clk_u, clk_v, clk_n])

	# 2. Live Rig (car/coach cockpit gauges, DashScreen & wipers; railway night/tunnel side-window reflections).
	var rig := GtLiveRig.new()
	rig.name = "GtLiveRig"
	rig.variant = variant
	rig.dash_screen_size = DASH_SCREENS[variant]
	rig.windscreen = WINDSCREENS.get(variant, rig.windscreen)
	rig.wiper_arm = float(WIPER_ARMS.get(variant, rig.wiper_arm))
	rig.light = c.kit._light
	rig.film_accent = c.kit.color_param("accent_film")
	rig.setup_rig(c.room, mats, anchors)
	c.halls.append(rig)


# --- Static Holder for the 8-draw Blender GLB Interior --------------------------------------------------------------

class GtInteriorHolder extends RefCounted:
	var _meshes: Dictionary
	var _mats: Dictionary

	func setup(meshes: Dictionary, mats: Dictionary) -> void:
		_meshes = meshes
		_mats = mats

	func finish(kit: Node) -> void:
		var root := Node3D.new()
		root.name = "GtInterior"
		kit.own(root)
		for slot: String in _meshes:
			var entry: Dictionary = _meshes[slot]
			var mi := MeshInstance3D.new()
			mi.name = slot
			mi.mesh = entry["mesh"] as Mesh
			mi.transform = entry["xf"] as Transform3D
			mi.material_override = _mats.get(slot, _mats["GT_mat_hard_trim"])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)

	func tick(_delta: float) -> void:
		pass


# --- Live GT Cockpit Rig (DashScreen mirror, animated front wipers, live gauges & instant trim tinting!) ------------

class GtLiveRig extends Node3D:
	var _room: Node
	var _mats: Dictionary
	var _dash_screen: MeshInstance3D
	var _dash_standby_mat: StandardMaterial3D
	var _windscreen_mat: ShaderMaterial
	var _wiper_l: Node3D
	var _wiper_r: Node3D
	var _needle_speedo: Node3D
	var _needle_tacho: Node3D
	var _window_reflect_mat: ShaderMaterial
	var _window_reflects: Array[MeshInstance3D] = []
	var _wiper_base := 0.42
	var _wiper_arc := 1.62
	var _last_trim := ""
	var _time := 0.0
	var _base_hide_tint := Color.WHITE
	var _base_walnut_tint := Color.WHITE
	var demo_film_mat: Material = null
	## The light system (the toe strips' group level).
	var light: Node = null
	## The coach's toe strips' glow, and their light on the floor; how far they are into the film's blue (0..1).
	var _toe_mat: ShaderMaterial
	var _pool_mat: ShaderMaterial
	var _film := 0.0
	## The toe strips' colour while the film plays (the kit's accent_film).
	var film_accent := BUS_TOE_FILM
	var variant := "gt_2004"
	var dash_screen_size := Vector2(0.156, 0.088)
	var windscreen: Array = [1.60, 1.38, 0.84, 0.05]
	var wiper_arm := 0.56

	func finish(kit: Node) -> void:
		kit.own(self)
		var hm := _mats["hide"] as ShaderMaterial
		var wm := _mats["walnut"] as ShaderMaterial
		if hm != null and hm.get_shader_parameter("tint") is Color:
			_base_hide_tint = hm.get_shader_parameter("tint")
		if wm != null and wm.get_shader_parameter("tint") is Color:
			_base_walnut_tint = wm.get_shader_parameter("tint")
		tick(0.0)

	func setup_rig(room: Node, mats: Dictionary, anchors: Dictionary) -> void:
		_room = room
		_mats = mats
		var is_rail := variant == "rail_saloon" or variant == "rail_sleeper"
		if is_rail:
			_build_rail_window_reflections()
			return

		# 1. Twin Synced Auxiliary DashScreen (1 quad, 2 tris, 1 draw — mirrors `Flat.material_override`!)
		_dash_standby_mat = StandardMaterial3D.new()
		_dash_standby_mat.albedo_color = Color(0.025, 0.032, 0.044)
		_dash_standby_mat.roughness = 0.12
		_dash_standby_mat.emission_enabled = true
		_dash_standby_mat.emission = Color(0.04, 0.07, 0.12)
		_dash_standby_mat.emission_energy_multiplier = 0.55

		var ds_xf: Transform3D = anchors.get("DashScreenAnchor",
				Transform3D(Basis(Vector3.RIGHT, -0.50), Vector3(0.0, 0.770, -1.619)))
		var dsq := QuadMesh.new()
		dsq.size = dash_screen_size
		_dash_screen = MeshInstance3D.new()
		_dash_screen.name = "DashScreen"
		_dash_screen.mesh = dsq
		_dash_screen.material_override = _dash_standby_mat
		_dash_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dash_screen.transform = Transform3D(ds_xf.basis, ds_xf.origin + ds_xf.basis.z * 0.002)
		add_child(_dash_screen)

		# 2. Live Glowing Amber-Red Speedometer & Tachometer Needles mounted on exact Binnacle Pivots!
		var needle_mat := StandardMaterial3D.new()
		needle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		needle_mat.albedo_color = Color(1.0, 0.28, 0.10)
		var nm := BoxMesh.new()
		nm.size = Vector3(0.0042, 0.043, 0.0028)

		var tacho_xf: Transform3D = anchors.get("TachoPivot",
				Transform3D(Basis(Vector3.RIGHT, -0.175), Vector3(0.326, 0.944, -1.819)))
		var tacho_mount := Node3D.new()
		tacho_mount.transform = Transform3D(tacho_xf.basis, tacho_xf.origin + tacho_xf.basis.z * 0.002)
		add_child(tacho_mount)
		_needle_tacho = Node3D.new()
		_needle_tacho.name = "TachoNeedle"
		var nt_m := MeshInstance3D.new()
		nt_m.mesh = nm
		nt_m.material_override = needle_mat
		nt_m.position = Vector3(0.0, 0.017, 0.0)
		nt_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_needle_tacho.add_child(nt_m)
		tacho_mount.add_child(_needle_tacho)

		var speedo_xf: Transform3D = anchors.get("SpeedoPivot",
				Transform3D(Basis(Vector3.RIGHT, -0.175), Vector3(0.554, 0.944, -1.819)))
		var speedo_mount := Node3D.new()
		speedo_mount.transform = Transform3D(speedo_xf.basis, speedo_xf.origin + speedo_xf.basis.z * 0.002)
		add_child(speedo_mount)
		_needle_speedo = Node3D.new()
		_needle_speedo.name = "SpeedoNeedle"
		var ns_m := MeshInstance3D.new()
		ns_m.mesh = nm
		ns_m.material_override = needle_mat
		ns_m.position = Vector3(0.0, 0.017, 0.0)
		ns_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_needle_speedo.add_child(ns_m)
		speedo_mount.add_child(_needle_speedo)

		# 3. Raked Laminated Windscreen Pane (`env_gt_windscreen.gdshader` — wet rain + live wiped dry-arc mask!)
		var ws_xf: Transform3D = anchors.get("WindscreenAnchor",
				Transform3D(Basis(Vector3.RIGHT, 0.772), Vector3(0.0, 1.202, -1.780)))
		var wsq := _windscreen_mesh(float(windscreen[0]), float(windscreen[1]), float(windscreen[2]), float(windscreen[3]))
		_windscreen_mat = ShaderMaterial.new()
		_windscreen_mat.shader = WINDSCREEN_SHADER
		var ws_mi := MeshInstance3D.new()
		ws_mi.name = "WindscreenGlass"
		ws_mi.mesh = wsq
		ws_mi.material_override = _windscreen_mat
		ws_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ws_mi.transform = ws_xf
		ws_mi.add_to_group("env_see_through")
		add_child(ws_mi)

		# 4. Twin Physical Animated Front Wiper Arms mounted cleanly outside bottom windscreen cowl!
		var w_mat := StandardMaterial3D.new()
		w_mat.albedo_color = Color(0.045, 0.048, 0.055)
		w_mat.roughness = 0.45
		var arm_m := BoxMesh.new()
		arm_m.size = Vector3(wiper_arm, 0.015, 0.013)
		var l_axf: Transform3D = anchors.get("WiperLeftPivot",
				Transform3D(ws_xf.basis, Vector3(-0.38, 0.925, -2.085)))
		var r_axf: Transform3D = anchors.get("WiperRightPivot",
				Transform3D(ws_xf.basis, Vector3(0.24, 0.925, -2.085)))
		for idx in 2:
			var axf: Transform3D = l_axf if idx == 0 else r_axf
			var mount := Node3D.new()
			mount.transform = axf
			add_child(mount)
			var piv := Node3D.new()
			piv.name = "WiperLeft" if idx == 0 else "WiperRight"
			var blade := MeshInstance3D.new()
			blade.mesh = arm_m
			blade.material_override = w_mat
			blade.position = Vector3(wiper_arm * 0.5, 0.0, 0.0)
			blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piv.add_child(blade)
			mount.add_child(piv)
			if idx == 0:
				_wiper_l = piv
			else:
				_wiper_r = piv

		# Per-variant windscreen shader wiper parameters aligned with the physical glass & pivots.
		if variant == "tour_bus":
			_build_bus_pools()
			var ws_w := (float(windscreen[0]) + float(windscreen[1])) * 0.5
			var ws_h := maxf(float(windscreen[2]), 0.01)
			var ws_aspect := ws_w / ws_h
			var ws_inv := ws_xf.affine_inverse()
			var lp_l := ws_inv * l_axf.origin
			var lp_r := ws_inv * r_axf.origin
			var uv_l := Vector2(lp_l.x / ws_h + 0.5 * ws_aspect, 0.5 - lp_l.y / ws_h)
			var uv_r := Vector2(lp_r.x / ws_h + 0.5 * ws_aspect, 0.5 - lp_r.y / ws_h)
			var r_out := clampf(wiper_arm / ws_h, 0.2, 1.2)
			var r_in := clampf(r_out * 0.16, 0.05, 0.3)
			_wiper_base = 0.14
			_wiper_arc = 1.60
			_windscreen_mat.set_shader_parameter("aspect", ws_aspect)
			_windscreen_mat.set_shader_parameter("wiper_l", uv_l)
			_windscreen_mat.set_shader_parameter("wiper_r", uv_r)
			_windscreen_mat.set_shader_parameter("wiper_r_in", r_in)
			_windscreen_mat.set_shader_parameter("wiper_r_out", r_out)
			_windscreen_mat.set_shader_parameter("wiper_arc", _wiper_arc)
			_windscreen_mat.set_shader_parameter("wiper_base", _wiper_base)
		else:
			_wiper_base = 0.42
			_wiper_arc = 1.62
			_windscreen_mat.set_shader_parameter("aspect", 2.15)
			_windscreen_mat.set_shader_parameter("wiper_l", Vector2(0.54, 1.05))
			_windscreen_mat.set_shader_parameter("wiper_r", Vector2(1.48, 1.05))
			_windscreen_mat.set_shader_parameter("wiper_r_in", 0.14)
			_windscreen_mat.set_shader_parameter("wiper_r_out", 0.84)
			_windscreen_mat.set_shader_parameter("wiper_arc", _wiper_arc)
			_windscreen_mat.set_shader_parameter("wiper_base", _wiper_base)

	## The coach's toe strips' light on the floor (shaders/env_floor_glow.gdshader: added over the floor, never
	## baked, one draw): a pool along each strip, falling off away from it, and a round one under the lounge's table.
	## The strips are tools/gt_blender/tour_bus.py's low_lights() (Blender x, y, z is x, z, -y here).
	func _build_bus_pools() -> void:
		_toe_mat = _mats.get("GT_mat_cove") as ShaderMaterial
		var h := 0.016   # over the rug (12 mm) as well as the boards
		# [start, along (length and way), out (width and way)]
		var pools: Array = [
			[Vector3(-0.62, h, -0.272), Vector3(1.24, 0, 0), Vector3(0, 0, -0.42)],
			[Vector3(-0.608, h, -0.27), Vector3(0, 0, -1.98), Vector3(0.38, 0, 0)],
			[Vector3(0.608, h, -0.27), Vector3(0, 0, -1.98), Vector3(-0.38, 0, 0)],
			[Vector3(-0.643, h * 0.2, -5.32), Vector3(0, 0, -1.16), Vector3(0.34, 0, 0)],
			[Vector3(0.708, h * 0.2, -5.52), Vector3(0, 0, -0.86), Vector3(-0.34, 0, 0)],
			[Vector3(-0.65, h * 0.2, -6.488), Vector3(0.33, 0, 0), Vector3(0, 0, 0.3)],
			[Vector3(0.32, h * 0.2, -6.488), Vector3(0.89, 0, 0), Vector3(0, 0, 0.3)],
		]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		for p: Array in pools:
			var o: Vector3 = p[0]
			var a: Vector3 = p[1]
			var w: Vector3 = p[2]
			var l := a.length()
			_pool_quad(st, [o, o + a, o + a + w, o + w], [Vector2(0, 0), Vector2(l, 0), Vector2(l, 1), Vector2(0, 1)],
					Vector2(l, 0.0))
		# Under the table (its top 0.6 x 1.0 m): a halo round its edges.
		var c := Vector3(0.0, h, -1.36)
		var hx := 0.46
		var hz := 0.66
		_pool_quad(st, [c + Vector3(-hx, 0, hz), c + Vector3(hx, 0, hz), c + Vector3(hx, 0, -hz), c + Vector3(-hx, 0, -hz)],
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Vector2(0.0, 1.0))
		_pool_mat = ShaderMaterial.new()
		_pool_mat.shader = FLOOR_GLOW_SHADER
		var mi := MeshInstance3D.new()
		mi.name = "ToeGlow"
		mi.mesh = st.commit()
		mi.material_override = _pool_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)

	static func _pool_quad(st: SurfaceTool, at: Array, uv: Array, uv2: Vector2) -> void:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.set_uv2(uv2)
			st.add_vertex(at[k])

	## The toe strips and their pools: warm before the film, a low blue while it plays (faded over BUS_FILM_FADE).
	func _tick_bus_lights(delta: float, host: Node) -> void:
		var playing := false
		if host != null and host.get("timeline") != null:
			playing = str(host.timeline.state) in ["starting", "playing", "credits"]
		_film = move_toward(_film, 1.0 if playing else 0.0, delta / BUS_FILM_FADE) if delta > 0.0 \
				else (1.0 if playing else 0.0)
		var k := smoothstep(0.0, 1.0, _film)
		var col := BUS_TOE_WARM.lerp(film_accent, k)
		var group := float(light.call("_group_level", "accent")) if light != null else 1.0
		if _toe_mat != null:
			_toe_mat.set_shader_parameter("colour", col)
			_toe_mat.set_shader_parameter("energy", lerpf(BUS_TOE_ENERGY.x, BUS_TOE_ENERGY.y, k) * group)
		if _pool_mat != null:
			_pool_mat.set_shader_parameter("colour", col)
			_pool_mat.set_shader_parameter("energy", lerpf(BUS_POOL_ENERGY.x, BUS_POOL_ENERGY.y, k) * group)

	## How far the coach's toe strips are into the film's blue (tests).
	func film_level() -> float:
		return _film

	## Subtle night/tunnel warm interior reflection quads along railway side windows (hidden in daylight: 0 overdraw).
	func _build_rail_window_reflections() -> void:
		var sleeper := variant == "rail_sleeper"
		var panes: Array = [
			["WindowReflectLeft", Vector3(-2.170, 1.385, -5.1), Vector2(9.2, 1.13), 90.0],
			["WindowReflectRight", Vector3(0.920, 1.385, -5.1), Vector2(9.2, 1.13), -90.0],
		] if sleeper else [
			["WindowReflectLeft", Vector3(-0.422, 1.30, -1.5), Vector2(9.5, 1.0), 90.0],
			["WindowReflectRight", Vector3(2.282, 1.30, -1.5), Vector2(9.5, 1.0), -90.0],
		]
		var sz := panes[0][2] as Vector2
		_window_reflect_mat = ShaderMaterial.new()
		_window_reflect_mat.shader = WINDOW_REFLECT_SHADER
		_window_reflect_mat.set_shader_parameter("strength", 0.0)
		_window_reflect_mat.set_shader_parameter("warm_colour",
				Vector3(1.0, 0.78, 0.48) if sleeper else Vector3(0.95, 0.80, 0.56))
		_window_reflect_mat.set_shader_parameter("aspect", sz.x / maxf(sz.y, 0.01))
		var q := QuadMesh.new()
		q.size = sz
		for e: Array in panes:
			var mi := MeshInstance3D.new()
			mi.name = str(e[0])
			mi.mesh = q
			mi.material_override = _window_reflect_mat
			mi.position = e[1] as Vector3
			mi.rotation = Vector3(0.0, deg_to_rad(float(e[3])), 0.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.visible = false
			mi.add_to_group("env_see_through")
			add_child(mi)
			_window_reflects.append(mi)

	## A windscreen in its own plane (x across, y up the slope, +z towards the cabin): wider at the foot than at the
	## head, its edges `bow` nearer the cabin than its middle. UV as a QuadMesh's (0, 0 at the top left).
	static func _windscreen_mesh(foot: float, head: float, height: float, bow: float) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var across := 12
		var up := 4
		for iy in up + 1:
			var v := float(iy) / up
			var w := lerpf(head, foot, v)
			for ix in across + 1:
				var u := float(ix) / across
				var e := u * 2.0 - 1.0
				st.set_normal(Vector3(-e * bow * 2.0, 0.0, 1.0).normalized())
				st.set_uv(Vector2(u, v))
				st.add_vertex(Vector3(e * w * 0.5, (0.5 - v) * height, e * e * bow - bow * 0.5))
		for iy in up:
			for ix in across:
				var a := iy * (across + 1) + ix
				for k: int in [a, a + 1, a + across + 2, a, a + across + 2, a + across + 1]:
					st.add_index(k)
		return st.commit()

	func tick(delta: float) -> void:
		_time += delta
		var host: Node = _room.get("host") if is_instance_valid(_room) else null

		# A. Instant coachbuilt trim tinting (saddle / charcoal / oxblood)
		var trim := "saddle"
		if host != null and host.get("settings") is Dictionary:
			trim = str((host.settings as Dictionary).get("trim", "saddle"))
		if trim != _last_trim and TRIMS.has(trim) and not _mats.has("no_trim"):
			_last_trim = trim
			var td: Dictionary = TRIMS[trim]
			var s0: Dictionary = TRIMS["saddle"]
			var h_c: Color = td["hide"]
			var w_c: Color = td["walnut"]
			var h0: Color = s0["hide"]
			var w0: Color = s0["walnut"]
			var ht := Color(_base_hide_tint.r * (h_c.r / maxf(h0.r, 0.01)),
					_base_hide_tint.g * (h_c.g / maxf(h0.g, 0.01)),
					_base_hide_tint.b * (h_c.b / maxf(h0.b, 0.01)))
			var wt := Color(_base_walnut_tint.r * (w_c.r / maxf(w0.r, 0.01)),
					_base_walnut_tint.g * (w_c.g / maxf(w0.g, 0.01)),
					_base_walnut_tint.b * (w_c.b / maxf(w0.b, 0.01)))
			(_mats["hide"] as ShaderMaterial).set_shader_parameter("tint", ht)
			(_mats["walnut"] as ShaderMaterial).set_shader_parameter("tint", wt)

		if _pool_mat != null:
			_tick_bus_lights(delta, host)

		# B. Twin Live Video Screen Mirror (`DashScreen` mirrors `Flat.material_override` directly!)
		if _dash_screen != null:
			var synced := false
			if demo_film_mat != null:
				if _dash_screen.material_override != demo_film_mat:
					_dash_screen.material_override = demo_film_mat
				synced = true
			elif host != null and host.has_method("main_node"):
				var m_node: Node = host.call("main_node")
				if m_node != null and m_node.get("screen") != null:
					var flat := (m_node.screen as Node).get_node_or_null("Flat") as MeshInstance3D
					if flat != null and flat.material_override != null and flat.is_visible_in_tree():
						if _dash_screen.material_override != flat.material_override:
							_dash_screen.material_override = flat.material_override
						synced = true
			if not synced and _dash_screen.material_override != _dash_standby_mat:
				_dash_screen.material_override = _dash_standby_mat

		# C. Live Motorway / Railway Telemetry -> Needles, Wipers, Wet Windscreen & Railway Window Reflections!
		var mph := 0.0
		var rain := 0.0
		var wet := 0.0
		var wphase := 0.0
		var day_l := 0.55
		var mw: Node = host.system("motorway") if host != null and host.has_method("system") else null
		if mw != null:
			mph = float(mw.call("speed_mph"))
			rain = float(mw.call("rain_level"))
			wet = float(mw.call("wet_level"))
			wphase = float(mw.call("wiper_phase"))
			day_l = float(mw.call("day_level"))

		if _needle_speedo != null and _needle_tacho != null:
			# 200 mph speedometer arc (-130 deg at 0 mph -> +130 deg at 200 mph; 70 mph = -39 deg!)
			var speedo_deg := lerpf(-130.0, 130.0, clampf(mph / 200.0, 0.0, 1.0))
			# 7000 rpm tachometer arc (700 rpm idle = -104 deg -> 1780 rpm cruise @ 70 mph = -64 deg!)
			var rpm := lerpf(700.0, 1780.0, clampf(mph / 70.0, 0.0, 1.0))
			var tacho_deg := lerpf(-130.0, 130.0, clampf(rpm / 7000.0, 0.0, 1.0))
			_needle_speedo.rotation.z = -deg_to_rad(speedo_deg)
			_needle_tacho.rotation.z = -deg_to_rad(tacho_deg)

		if _wiper_l != null and _wiper_r != null:
			# Physical front wiper arm sweep synced 1:1 with `env_gt_windscreen.gdshader`!
			var cyc := fposmod(wphase, 1.0)
			var s_pos := smoothstep(0.04, 0.46, cyc) if cyc < 0.5 else (1.0 - smoothstep(0.54, 0.96, cyc))
			var w_lo := _wiper_base if variant == "tour_bus" else 0.14
			var w_hi := (_wiper_base + _wiper_arc) if variant == "tour_bus" else 2.24
			var w_ang := lerpf(w_lo, w_hi, s_pos) if rain > 0.06 else 0.10
			_wiper_l.rotation.z = w_ang
			_wiper_r.rotation.z = w_ang

		if _windscreen_mat != null:
			_windscreen_mat.set_shader_parameter("rain", rain)
			_windscreen_mat.set_shader_parameter("wet", wet)
			_windscreen_mat.set_shader_parameter("wiper_phase", wphase)
			_windscreen_mat.set_shader_parameter("day_level", day_l)
			_windscreen_mat.set_shader_parameter("speed_mph", mph)
			_windscreen_mat.set_shader_parameter("time_sec", _time)

		if _window_reflect_mat != null:
			var daylight := -1.0
			if host != null and host.get("signals") != null:
				var sv: Dictionary = host.signals.values
				if sv.has("journey.daylight"):
					daylight = float(sv["journey.daylight"])
			if daylight < 0.0:
				var tunnel := 0.0
				if mw != null and mw.has_method("rail"):
					var rail_obj: Variant = mw.call("rail")
					if rail_obj != null and rail_obj.has_method("tunnel_level"):
						tunnel = float(rail_obj.call("tunnel_level"))
				daylight = smoothstep(0.03, 0.85, day_l) * (1.0 - tunnel)
			var strength := 1.0 - smoothstep(0.15, 0.70, daylight)
			var show := strength > 0.005
			_window_reflect_mat.set_shader_parameter("strength", strength if show else 0.0)
			for mi: MeshInstance3D in _window_reflects:
				if is_instance_valid(mi):
					mi.visible = show
