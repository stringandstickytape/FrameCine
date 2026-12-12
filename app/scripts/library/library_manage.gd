extends RefCounted

## The tablet imports one film or episode at a time. Metadata corrections live alongside
## the video so external NFOs (including fields the player never reads) stay intact.
const Index := preload("res://scripts/library/library_index.gd")
const Fetch := preload("res://scripts/assistant/assistant_fetch.gd")
const Hosts := preload("res://scripts/net/network_hosts.gd")
const Lister := preload("res://scripts/net/directory_lister.gd")
const Factory := preload("res://scripts/video/video_source_factory.gd")
const Moves := preload("res://scripts/play/moved_media.gd")
const FileKey := preload("res://scripts/play/file_key.gd")
const Store := preload("res://scripts/config_store.gd")
const CAPTIONS := ["srt", "ass", "ssa", "vtt", "sub", "idx", "sup"]
const ART := ["jpg", "jpeg", "png", "webp"]


static func supported(path: String) -> bool:
	if not Factory.is_video_file(path) or path.contains("/../") or path.contains("/./"):
		return false
	if Hosts.is_smb(path):
		return not Hosts.find_host(Hosts.host_of(path)).is_empty()
	return Moves.local(path) and not Index.in_music(path)


static func defaults(path: String) -> Dictionary:
	var stem := path.get_file().get_basename()
	var info := Index.details_for(path) if Index.is_inside(path) else {}
	var numbers := Index.episode_numbers(path.get_file())
	var tv: bool = info.get("kind", "") == "episode" or (info.is_empty() and numbers[1] >= 0)
	var title := Index._title_in_name(stem) if tv else Index._clean_name(stem)
	var show := stem
	if numbers[1] >= 0:
		show = RegEx.create_from_string("(?i)s[0-9]{1,3}e[0-9]{1,4}.*").sub(stem, "").rstrip(" .-_")
	if show == stem or show == "":
		show = path.get_base_dir().get_file()
	var year := int(info.get("year", Index._folder_year(stem)))
	return {"source": path, "stem": stem, "tv": tv, "show": info.get("show", show),
			"title": info.get("title", title if title != "" else stem), "plot": info.get("plot", ""),
			"year": str(year) if year > 0 else "", "season": str(info.get("season", numbers[0] if tv else 1)),
			"episode": str(info.get("episode", numbers[1] if tv else 1)), "nearby": true}


static func validate(d: Dictionary) -> String:
	if not supported(d.source) or str(d.title).strip_edges() == "":
		return "A video and a title are required." # i18n
	if d.tv:
		if str(d.show).strip_edges() == "" or not str(d.season).is_valid_int() or not str(d.episode).is_valid_int() \
				or int(d.season) < 0 or int(d.episode) < 0 or int(d.season) > 999 or int(d.episode) > 9999:
			return "Enter a show, season and episode number." # i18n
	elif d.year != "" and (not str(d.year).is_valid_int() or int(d.year) < 1000 or int(d.year) > 9999):
		return "Use a four-digit year or leave it empty." # i18n
	return ""


static func destination(d: Dictionary) -> String:
	var ext: String = "." + d.source.get_extension()
	if d.tv:
		var show := Fetch.clean_name(d.show)
		var stem := Fetch.clean_name("%s - S%02dE%02d - %s" % [show.left(48), int(d.season), int(d.episode), d.title])
		return "%s/%s/Season %02d/%s" % [Index.TV_SHOWS, show, int(d.season), Fetch.clean_name(stem + ext)]
	var film := Fetch.clean_name(d.title + (" (%s)" % d.year if d.year != "" else ""))
	return "%s/%s/%s" % [Index.MOVIES, film, Fetch.clean_name(film + ext)]


## Never traverse a linked subfolder in the Library or write through a linked destination.
static func safe(path: String) -> bool:
	if not path.begins_with(Index.root() + "/") or path.simplify_path() != path:
		return false
	var folder := Index.root()
	for name in path.trim_prefix(folder + "/").split("/"):
		if name.is_empty() or name.begins_with(".") or name.contains("\\"):
			return false
		var dir := DirAccess.open(folder)
		if dir != null and dir.is_link(name):
			return false
		folder = folder.path_join(name)
	return true


static func _xml(kind: String, fields: Dictionary) -> PackedByteArray:
	var xml := "<%s>\n" % kind
	for field: String in fields:
		xml += "<%s>%s</%s>\n" % [field, str(fields[field]).xml_escape(), field]
	return (xml + "</%s>\n" % kind).to_utf8_buffer()


## The suffix carried with a video, including language tags and forced subtitles.
static func suffix(file: String, base: String) -> String:
	if not file.begins_with(base) or file != file.get_file() or file.contains("\\"):
		return ""
	var tail := file.substr(base.length())
	var ext := file.get_extension().to_lower()
	if ext in CAPTIONS and tail.begins_with(".") and not tail.contains(".."):
		return tail
	if ext in ART and tail.get_basename().to_lower() in ["-poster", "-thumb", "-fanart", ""]:
		return tail
	return tail if tail.to_lower() in [".nfo", ".framecine.json"] else ""


## Worker-only. A single listing of the selected folder, with no recursion.
static func companions(d: Dictionary, to: String, listing: Dictionary) -> Array[Dictionary]:
	var source: String = d.source
	var base := source.get_file().get_basename()
	var items: Array[Dictionary] = []
	var used := {}
	for item: Dictionary in listing.get("entries", []):
		var file := str(item.get("name", ""))
		if item.get("is_dir", false) or file != Fetch.clean_name(file):
			continue
		var ext := file.get_extension().to_lower()
		var tail := suffix(file, base)
		var dest := ""
		if ext in CAPTIONS and tail != "":
			dest = to.get_basename() + tail
		elif ext in ART:
			var name := file.get_basename().to_lower()
			if d.tv:
				if tail != "":
					dest = to.get_basename() + "-thumb." + ext
				elif name in ["poster", "fanart"]:
					dest = to.get_base_dir().get_base_dir().path_join(name + "." + ext)
			elif name in ["poster", "folder", "fanart"] or tail != "":
				dest = to.get_base_dir().path_join(("fanart" if name.ends_with("fanart") else "poster") + "." + ext)
		if dest == "" or used.has(dest) or FileAccess.file_exists(Index.root().path_join(dest)):
			continue
		used[dest] = true
		items.append({"from": source.get_base_dir().path_join(file), "to": dest})
	return items


static func plan(d: Dictionary, to: String) -> Dictionary:
	var items: Array[Dictionary] = [{"from": d.source, "to": to}]
	var fields := {"title": d.title, "plot": d.plot}
	if d.tv:
		fields.merge({"season": int(d.season), "episode": int(d.episode), "showtitle": d.show})
		var show := to.get_base_dir().get_base_dir().path_join("tvshow.nfo")
		if not FileAccess.file_exists(Index.root().path_join(show)):
			items.append({"to": show, "data": _xml("tvshow", {"title": d.show})})
	elif d.year != "":
		fields.year = d.year
	items.append({"to": to.get_basename() + ".nfo", "data": _xml("episodedetails" if d.tv else "movie", fields)})
	if d.nearby:
		var listing := Lister.list(str(d.source).get_base_dir())
		if listing.get("error", "") != "" or listing.get("simulated", false):
			return {"error": "Cannot list nearby files. Retry or turn off artwork and subtitles."}
		items.append_array(companions(d, to, listing))
	return {"items": items}


static func edit(main: Node, d: Dictionary) -> String:
	var error := validate(d)
	if error != "":
		return error
	var source: String = d.source
	if not safe(source) or not FileAccess.file_exists(source):
		return "Select an existing Library file." # i18n
	var stem: String = d.stem
	if stem == "" or stem != Fetch.clean_name(stem):
		return "Use a plain filename without the extension." # i18n
	var original := source.get_file().get_basename()
	var folder := source.get_base_dir()
	var target := folder.path_join(stem + "." + source.get_extension())
	var sidecar := folder.path_join(stem + ".framecine.json")
	if not safe(sidecar) or not safe(sidecar + ".tmp") or FileAccess.file_exists(sidecar + ".tmp"):
		return "Cannot write corrections here." # i18n
	if (FileAccess.file_exists(sidecar) and original != stem) or (FileAccess.file_exists(
			source.get_basename() + ".framecine.json") and Index.corrections(source).is_empty()):
		return "The destination already exists." # i18n
	var edit_data := {"format": "FrameCine1", "title": d.title, "plot": d.plot}
	if d.tv:
		edit_data.merge({"kind": "episode", "season": str(d.season), "episode": str(d.episode)})
	else:
		edit_data.merge({"kind": "movie", "year": str(d.year) if d.year != "" else "0"})
	var data := JSON.stringify(edit_data).to_utf8_buffer()
	if data.size() > 65536:
		return "Please shorten the description." # i18n
	if original != stem:
		error = _rename(main, source, target)
		if error != "":
			return error
		d.source = target
	if Store._replace(sidecar, data) != OK:
		return "Could not save the details. Check free space." # i18n
	main.refresh_library_title(target)
	return ""


static func _rename(main: Node, source: String, target: String) -> String:
	if main.current_path in [source, target]:
		return "Stop playback before renaming this file." # i18n
	var folder := source.get_base_dir()
	var pairs := {source: target}
	for file in DirAccess.get_files_at(folder):
		var tail := suffix(file, source.get_file().get_basename())
		if tail != "":
			pairs[folder.path_join(file)] = target.get_basename() + tail
	for path: String in pairs:
		if not safe(path) or not safe(pairs[path]) or FileAccess.file_exists(pairs[path]) \
				or DirAccess.dir_exists_absolute(pairs[path]):
			return "The destination already exists." # i18n
	var old := FileKey.key(source)
	var key := FileKey.key_for_size(target, FileKey.size_of(source))
	var moved: Array[String] = []
	var problem := "Could not rename the video and its nearby files." # i18n
	for path: String in pairs:
		if DirAccess.rename_absolute(path, pairs[path]) != OK:
			break
		moved.append(path)
	if moved.size() == pairs.size():
		var record: Dictionary = Moves.snapshot(main.settings).get(old, {})
		if not record.is_empty():
			record.path = target
		if Moves.relocate(main, source, target, old, key, record) == "restored":
			for i in main.playlist.size():
				if main.playlist[i] == source:
					main.playlist[i] = target
			return ""
		problem = "The new name already has history, bookmarks or settings." # i18n
	moved.reverse()
	for path in moved:
		if FileAccess.file_exists(path) or DirAccess.rename_absolute(pairs[path], path) != OK:
			return "Could not undo a partial rename. Check the Library folder." # i18n
	return problem
