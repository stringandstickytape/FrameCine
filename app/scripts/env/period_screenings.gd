extends RefCounted

const Index := preload("res://scripts/library/library_index.gd")
const Nfo := preload("res://scripts/library/library_nfo.gd")
const Moves := preload("res://scripts/play/moved_media.gd")
const Library := preload("res://scripts/env/env_library.gd")
const Room := preload("res://scripts/env/env_room.gd")
const Travel := preload("res://scripts/env/time_travel.gd")
const CINEMAS := {1906: "shopfront_1906", 1928: "atmospheric_1928", 1937: "streamline_1937",
		1958: "drive_in_1958", 1962: "screening_room_1962", 1974: "palace_of_culture_1974",
		1983: "screen_3_1983", 2015: "cinema"}
var main: Node
var theatres := {}
var televisions := {}
var entries := {}
var mode := 0


## Local edits, broadcast or premiere date, then an explicit year in the name.
## Never access a remote share just to display a suggestion.
static func programme(path: String) -> Dictionary:
	var episode := int(Index.episode_numbers(path.get_file())[1]) >= 0
	var year := 0
	if Moves.local(path):
		var edit := Index.corrections(path)
		var nfo := Nfo.read(path.get_basename() + ".nfo")
		if nfo.is_empty() and not episode:
			nfo = Nfo.read(path.get_base_dir().path_join(Index.MOVIE_NFO))
		episode = episode or edit.get("kind") == "episode" or nfo.get("kind") == "episodedetails"
		year = int(edit.get("year", Nfo.year(nfo)))
	if year < 1888 or year > 2099:
		year = 0
		if not path.contains("://") or path.begins_with("smb://"):
			var match_year := RegEx.create_from_string("(?:^|[ ._(\\[-])((?:18[89]|19[0-9]|20[0-9])[0-9])(?:$|[ ._)\\]-])")
			for name in [path.get_file().get_basename(), path.get_base_dir().get_file()]:
				var found := match_year.search(name)
				if found != null and int(found.get_string(1)) >= 1888:
					year = int(found.get_string(1))
					break
	return {"episode": episode, "year": year}


func discover(app: Node) -> void:
	main = app
	entries.clear()
	theatres.clear()
	televisions.clear()
	for entry: Array in app.all_environments():
		var id: String = entry[0]
		if not entry[2].ends_with(".env.json") or Library.is_hidden(id):
			continue
		if CINEMAS.values().has(id):
			theatres[CINEMAS.find_key(id)] = id
		elif id.begins_with("tv_") and Library.category_of(id) == "tv" and id != "tv_future":
			televisions[2015 if id == "tv_today" else Travel.year_of(id)] = id
		elif id != "pillow_fort_1993":
			continue
		entries[id] = entry


static func closest(rooms: Dictionary, year: int) -> String:
	var best := 0
	for y: int in rooms:
		if best == 0 or absi(year - y) < absi(year - best) or (absi(year - y) == absi(year - best) and y < best):
			best = y
	return rooms.get(best, "")


func suggestions(year: int, episode: bool) -> Array:
	var tv := closest(televisions, year)
	var cinema := closest(theatres, year)
	var ids := [tv, cinema] if episode else [cinema, tv]
	if year >= 1988 and year <= 1999 and entries.has("pillow_fort_1993"):
		ids.append("pillow_fort_1993")
	return ids.filter(func(id: String) -> bool: return id != "")


func choose(id: String) -> bool:
	if not entries.has(id) or main.features.assets.blocks(entries[id]) or main.features.real_windows.marking:
		return false
	var node: Node3D = Library.instantiate(entries[id])
	# Keep the shared document clean. A cinema with no projection effect gets a print for this visit.
	node.doc = Room.load_doc(node.document).duplicate(true)
	if node.doc.is_empty():
		node.free()
		return false
	var has_print := false
	for system: Dictionary in node.doc.systems:
		if system.system == "presentation":
			has_print = true
			break
	if not has_print:
		node.doc.systems.append({"system": "presentation", "params": {"preset": "worn_print"}})
	node.set_meta("period_picture", mode)
	main.features.time_travel.stop()
	main.use_environment(node, id)
	return true


func picture(level: int) -> void:
	mode = clampi(level, 0, 2)
	if main.env != null and main.env.has_meta("period_picture"):
		main.env.set_meta("period_picture", mode)
		for p: Node in main.env.host.order:
			if p.has_method("refresh_period"):
				p.refresh_period()
