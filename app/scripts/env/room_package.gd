extends RefCounted
## A single data file for rooms built from stock assets. Never mount archives, evaluate
## scripts, or extract sender-supplied paths. Derive the plan and dependencies again on read.
const Schema := preload("res://scripts/assistant/room_schema.gd")
const Checks := preload("res://scripts/env/env_checks.gd")
const Materials := preload("res://scripts/env/material_library.gd")
const Objects := preload("res://scripts/assistant/object_library.gd")
const Recipes := preload("res://scripts/dev/recipes.gd")
const Room := preload("res://scripts/assistant/assistant_room.gd")
const Library := preload("res://scripts/env/env_library.gd")
const DIR := "user://room_exchange"
const EXT := ".framecine-room.json"
const LIMIT := 1024 * 1024
const FORMAT := "FrameCineRoom1"
const BEDS := ["rain_leaves", "crickets", "fire"]
var main: Node
var bases := {}
var error := ""


func discover(app: Node) -> void:
	main = app
	bases.clear()
	for entry: Array in app.all_environments():
		var id: String = entry[0]
		var path: String = entry[2]
		if path.begins_with("res://environments/") and (path.ends_with(".env.json") or id in ["void", "dim_room", "cinema"]) \
				and not Library.is_hidden(id) and not app.features.assets.blocks(entry):
			bases[id] = entry
	DirAccess.make_dir_recursive_absolute(DIR)


static func unique(label: String) -> String:
	var stem := Recipes.clean_name(label).left(34)
	if stem == "":
		return ""
	for i in 1000:
		var name := stem if i == 0 else "%s %d" % [stem, i + 1]
		if not FileAccess.file_exists(Room.json_path(name)) and not DirAccess.dir_exists_absolute(Room.files_dir(name)) \
				and not FileAccess.file_exists(Recipes.path_of(name)):
			return name
	return ""


static func ambience(sound: String) -> Array:
	if not sound in BEDS:
		return []
	return [{"system": "sound_bed", "id": "studio_bed", "params": {"sound": sound, "place": "around"}}]


static func plan(doc: Dictionary) -> Array:
	var out := []
	for part: Dictionary in doc.get("parts", []):
		var p: Array = part.get("position", [0, 0, 0])
		var size: Variant = part.get("scale", 1)
		var width := float(size[0]) if size is Array else float(size)
		var depth := float(size[2]) if size is Array else float(size)
		var yaw := float(part.get("rotation", [0, 0, 0])[1])
		out.append([str(part.name), str(part.get("object", "")), p[0], p[2], width, depth, yaw])
	return out


static func _dependencies(value: Variant, materials: Array) -> bool:
	if value is Array:
		for child: Variant in value:
			if not _dependencies(child, materials):
				return false
	elif value is Dictionary:
		for key: String in value:
			if key in ["texture", "image", "model", "base_model", "widget", "action", "effect"] or key.ends_with("_file"):
				return false
			if key == "library_material":
				var id := str(value[key])
				var entry := Materials.entry(id)
				if entry.is_empty() or entry.get("user", false):
					return false
				if not materials.has(id):
					materials.append(id)
			if not _dependencies(value[key], materials):
				return false
	return true


func inspect(doc: Dictionary) -> Dictionary:
	error = tr("Select an installed base room.")
	if not bases.has(doc.get("base")):
		return {}
	error = tr("Only built-in objects, bundled materials and studio sounds can travel.")
	for key: String in doc:
		if not key in ["schema", "name", "base", "parts", "recolour", "light", "screen", "systems", "seats", "default_seat"]:
			return {}
	var systems: Variant = doc.get("systems", [])
	if not systems is Array or not doc.get("parts", []) is Array:
		return {}
	if not systems.is_empty():
		var trusted := false
		for sound: String in BEDS:
			if systems == ambience(sound):
				trusted = true
		if not trusted:
			return {}
	var objects := []
	var materials := []
	if not _dependencies(doc, materials):
		return {}
	for part: Variant in doc.get("parts", []):
		if not part is Dictionary or part.has("type") or not Objects.is_builtin(str(part.get("object", ""))):
			return {}
		if not objects.has(part.object):
			objects.append(part.object)
	error = tr("Room validation failed.")
	if not Schema.validate(doc, "new").ok or not Schema.layout_errors(doc).is_empty():
		return {}
	if not Checks.no_people(doc).is_empty() or not Checks.comfort(doc).is_empty():
		return {}
	var credits := ["FrameCine built-in objects and environments · environments/CREDITS.md"]
	var base: Array = bases[doc.base]
	if base[2].ends_with(".env.json"):
		var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base[2]))
		credits.append_array(source.get("credits", []))
	for id: String in materials:
		credits.append({"material": id, "source": Materials.entry(id).get("source", {})})
	error = ""
	return {"format": FORMAT, "room": doc.duplicate(true), "preview": plan(doc),
			"dependencies": {"base": doc.base, "objects": objects, "materials": materials, "systems": systems},
			"credits": credits}


func write(doc: Dictionary) -> String:
	var data := inspect(doc)
	if data.is_empty():
		return ""
	data.performance = Checks.measure(main.env)
	var bytes := JSON.stringify(data, "", true, true).to_utf8_buffer()
	error = tr("Could not write the room package.")
	if bytes.size() > LIMIT:
		return ""
	var file := "room-%s-%d%s" % [Time.get_datetime_string_from_system().replace(":", ""), Time.get_ticks_usec(), EXT]
	var path := DIR.path_join(file)
	if FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path + ".part", FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.flush()
	var ok := f.get_error() == OK and f.get_length() == bytes.size()
	f.close()
	if not ok or DirAccess.rename_absolute(path + ".part", path) != OK:
		return ""
	error = ""
	return file


func read(file: String) -> Dictionary:
	error = tr("Invalid room package.")
	if not file.is_valid_filename() or not file.ends_with(EXT):
		return {}
	var f := FileAccess.open(DIR.path_join(file), FileAccess.READ)
	if f == null or f.get_length() > LIMIT:
		return {}
	var parser := JSON.new()
	if parser.parse(f.get_as_text()) != OK:
		return {}
	var data: Variant = parser.data
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("room") is Dictionary:
		return {}
	var checked := inspect(data.room)
	if checked.is_empty():
		return {}
	if data.get("dependencies") != checked.dependencies or data.get("preview") != checked.preview \
			or not data.get("performance") is Dictionary or not data.get("credits") is Array:
		error = tr("Invalid room package.")
		return {}
	# The sender's measurements are advisory. The editor enforces its own limits on import.
	checked.performance = {}
	for key in ["draws", "triangles", "particles", "lights", "texture_mb"]:
		var v: Variant = data.performance.get(key)
		if not (v is int or v is float) or not is_finite(float(v)) or v < 0 or v > 1e9:
			error = tr("Invalid room package.")
			return {}
		checked.performance[key] = v
	return checked


func files() -> Array:
	var out := []
	for file in DirAccess.get_files_at(DIR):
		if file.ends_with(EXT):
			out.push_front(file)
	return out


func install(data: Dictionary) -> Dictionary:
	if not data.get("room") is Dictionary or inspect(data.room).is_empty() or main.features.personal_rooms.active != "":
		return {"ok": false, "error": tr("Room validation failed.")}
	var d: Dictionary = data.room.duplicate(true)
	d.name = unique(d.get("name", "Studio"))
	if d.name.is_empty():
		return {"ok": false, "error": tr("Choose another room name.")}
	var editor := Objects.editor_for(main.get_tree())
	var result: Dictionary = await editor.apply("new", d, "Studio")
	if result.has("save_error"):
		return {"ok": false, "error": result.save_error}
	return result
