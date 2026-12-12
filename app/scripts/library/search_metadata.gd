extends RefCounted

## Worker-only. Index text from local sidecars without loading images or following external links.
const Index := preload("res://scripts/library/library_index.gd")
const Nfo := preload("res://scripts/library/library_nfo.gd")
const FIELDS := ["title", "showtitle", "name", "artist", "album", "originaltitle", "sorttitle", "tagline",
		"genre", "studio", "year", "aired", "premiered", "plot", "outline", "biography", "review"]


static func _text(info: Dictionary) -> String:
	var parts := PackedStringArray()
	for field in FIELDS:
		if info.has(field):
			parts.append(str(info[field]))
	for e: Dictionary in info.get("episodes", []):
		parts.append(str(e.get("title", "")))
		parts.append(str(e.get("plot", "")))
	return " ".join(parts).left(24000)


static func _read(dir: DirAccess, name: String) -> Dictionary:
	if dir.is_link(name) or not dir.file_exists(name):
		return {}
	return Nfo.read(dir.get_current_dir().path_join(name))


static func folder(dir: DirAccess, parent: Dictionary) -> Dictionary:
	var out := {"title": "", "context": str(parent.get("context", "")), "text": "",
			"show": str(parent.get("show", "")), "artist": str(parent.get("artist", "")), "movie": {}}
	for name in ["tvshow.nfo", "artist.nfo", "album.nfo", "movie.nfo"]:
		var info := _read(dir, name)
		if info.is_empty():
			continue
		var title := str(info.get("title", info.get("name", "")))
		out.title = title
		out.text = _text(info)
		match name:
			"tvshow.nfo": out.show = title
			"artist.nfo": out.artist = title
			"movie.nfo": out.movie = info
		break
	out.context = (out.context + " " + dir.get_current_dir().get_file() + " " + out.title).right(1500)
	return out


static func media(dir: DirAccess, name: String, parent: Dictionary) -> Dictionary:
	var base := name.get_basename()
	var info := _read(dir, base + ".nfo")
	if info.is_empty() and not parent.movie.is_empty():
		info = parent.movie.duplicate()
	var correction := base + ".framecine.json"
	if not dir.is_link(correction) and dir.file_exists(correction):
		var edit := Index.corrections(dir.get_current_dir().path_join(name))
		if not edit.is_empty():
			info.merge(edit, true)
			info.erase("episodes")
			info.erase("outline")
	var title := str(info.get("title", name))
	if info.has("episodes"):
		var titles := PackedStringArray()
		for episode: Dictionary in info.episodes:
			if episode.has("title"):
				titles.append(episode.title)
		if not titles.is_empty():
			title = " / ".join(titles)
	var show := str(info.get("showtitle", parent.show))
	var artist := str(info.get("artist", parent.artist))
	if show != "":
		var label := ""
		if Nfo.number(info, "episode") >= 0:
			label = " S%02dE%02d" % [maxi(0, Nfo.number(info, "season")), Nfo.number(info, "episode")]
		if not title.begins_with(show):
			title = show + label + " · " + title
	elif artist != "" and not title.begins_with(artist):
		title = artist + " · " + title
	return {"title": title, "text": parent.context + " " + _text(info)}
