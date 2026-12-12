extends RefCounted

## The Library place (docs/library.md): a view of the folder ~/Videos/Library, laid out as Kodi and Jellyfin expect. No
## database: each view is read from the folder when it opens, and network shares are never scanned.
##
##   <root>/TV Shows/<Show> (<Year>)/tvshow.nfo, poster.jpg, fanart.jpg
##   <root>/TV Shows/<Show> (<Year>)/Season 01/<Show> - S01E01 - <Title>.<ext>, .nfo, -thumb.jpg
##   <root>/Movies/<Title> (<Year>)/<Title> (<Year>).<ext>, .nfo, poster.jpg, fanart.jpg
##   <root>/Music Videos/<Artist>/<Track>/<any name>.<ext>         a track: one file, or several versions of it
##   <root>/Music Videos/<Artist>/<Album> (<Year>)/01 - <Title>.<ext>   an album: a file a track
##   <root>/Music Videos/<Artist>/<Artist> - <Track>.<ext>         a track with no folder of its own (Kodi's way)
##   (optional there: artist.nfo, album.nfo, <file>.nfo, poster.jpg or folder.jpg, fanart.jpg, <file>-thumb.jpg)
## Music videos need no NFO: the folders say what they are. Which of an artist's folders is an album and which a
## track with versions is worked out from the files (_is_album()).
##
## read() runs on a worker thread (the file tab's): it reads the NFOs and the folders, and touches nothing shared. What
## it gives is plain data; ui/library_view.gd draws it. A folder with no NFO is a plain folder, listed as any other.
##
##   read(path) -> {view: home | shelf | show | season | movie | plain, title, parent, ...}
##       (an artist is a "show" whose card's kind is "artist": its albums and its tracks with versions are the rows,
##       its other tracks the files; an album or a track's versions is a "season")
##   title_for(path), details_for(path): what the player shows for a file of the library
##   playlist_for(path): the file's folder in playing order (videos only: posters and thumbnails sit beside them)

const LibraryNfo := preload("res://scripts/library/library_nfo.gd")
const VideoSourceFactory := preload("res://scripts/video/video_source_factory.gd")
const FileKey := preload("res://scripts/play/file_key.gd")

const FOLDER_NAME := "Library" # i18n
const TV_SHOWS := "TV Shows"
const MOVIES := "Movies"
const MUSIC_VIDEOS := "Music Videos"
const ARTIST_NFO := "artist.nfo"
const ALBUM_NFO := "album.nfo"
const SHOW_NFO := "tvshow.nfo"
const MOVIE_NFO := "movie.nfo"
const IMAGES := ["jpg", "jpeg", "png", "webp"]

## Tests: another folder.
static var root_override := ""
static var _root := ""


static func root() -> String:
	if root_override != "":
		return root_override
	if _root == "":
		var videos := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
		if videos == "":
			videos = OS.get_environment("HOME").path_join("Videos")
		_root = videos.path_join(FOLDER_NAME)
	return _root


## Makes the folders the first time the place opens.
static func ensure_root() -> bool:
	return DirAccess.make_dir_recursive_absolute(root().path_join(TV_SHOWS)) == OK \
			and DirAccess.make_dir_recursive_absolute(root().path_join(MOVIES)) == OK \
			and DirAccess.make_dir_recursive_absolute(music_root()) == OK


static func music_root() -> String:
	return root().path_join(MUSIC_VIDEOS)


## Inside an artist's folder of the music videos (the artist's folder itself, or deeper).
static func in_music(path: String) -> bool:
	return path.begins_with(music_root() + "/")


static func is_inside(path: String) -> bool:
	return path != "" and (path == root() or path.begins_with(root() + "/"))


# --- The views -------------------------------------------------------------------------------------------------------

static func read(path: String) -> Dictionary:
	var p := path.trim_suffix("/")
	if p == root():
		return _home(p)
	if p.get_base_dir() == root() and p.get_file() in [TV_SHOWS, MOVIES]:
		return _shelf(p)
	if p == music_root():
		return _music_shelf(p)
	if p.get_base_dir() == music_root():
		return _artist(p)
	if p.get_base_dir().get_base_dir() == music_root() and not _videos(p).is_empty():
		return _music_folder(p)
	if FileAccess.file_exists(p.path_join(SHOW_NFO)):
		return _show(p)
	if FileAccess.file_exists(p.get_base_dir().path_join(SHOW_NFO)):
		return _season(p)
	var film := _film(p)
	if not film.is_empty():
		return {"view": "movie", "title": film["title"], "parent": p.get_base_dir(), "film": film}
	return {"view": "plain", "title": p.get_file(), "parent": p.get_base_dir()}


static func _home(p: String) -> Dictionary:
	var shows: Dictionary = _shelf(p.path_join(TV_SHOWS))
	var films: Dictionary = _shelf(p.path_join(MOVIES))
	var music: Dictionary = _music_shelf(music_root())
	var plain: Array = (shows["plain"] as Array) + (films["plain"] as Array) + (music["plain"] as Array)
	for d: String in _folders(p):
		if not d.get_file() in [TV_SHOWS, MOVIES, MUSIC_VIDEOS]:
			plain.append({"name": d.get_file(), "path": d})
	return {"view": "home", "title": FOLDER_NAME, "parent": "", "shows": shows["cards"], "films": films["cards"],
			"artists": music["cards"], "plain": plain,
			"files": (_episodes(p) + (shows["files"] as Array) + (films["files"] as Array) + (music["files"] as Array))}


## One of the two top folders: its shows and films as cards. A folder with neither NFO stays a plain folder.
static func _shelf(p: String) -> Dictionary:
	var cards: Array = []
	var plain: Array = []
	for d: String in _folders(p):
		var card := _show_card(d) if FileAccess.file_exists(d.path_join(SHOW_NFO)) else _film(d)
		if card.is_empty():
			plain.append({"name": d.get_file(), "path": d})
		else:
			cards.append(card)
	cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["sort"]).naturalnocasecmp_to(str(b["sort"])) < 0)
	return {"view": "shelf", "title": p.get_file(), "parent": p.get_base_dir(), "cards": cards, "plain": plain,
			"files": _episodes(p)}


static func _show_card(d: String) -> Dictionary:
	var nfo := LibraryNfo.read(d.path_join(SHOW_NFO))
	var title := str(nfo.get("title", _clean_name(d.get_file())))
	var keys: Array = []
	for season: String in [d] + _folders(d):
		for f: String in _videos(season):
			keys.append(_key(f))
	var y := LibraryNfo.year(nfo)
	return {"kind": "show", "path": d, "title": title, "sort": _sort_name(nfo, title),
			"year": y if y > 0 else _folder_year(d.get_file()), "plot": str(nfo.get("plot", "")),
			"genre": nfo.get("genre", []), "poster": _image(d, "poster"), "fanart": _image(d, "fanart"), "keys": keys}


## Tablet corrections take precedence without rewriting an external NFO.
static func corrections(video: String) -> Dictionary:
	var f := FileAccess.open(video.get_basename() + ".framecine.json", FileAccess.READ)
	if f == null or f.get_length() > 65536:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary or d.get("format") != "FrameCine1" or not d.get("title") is String \
			or not d.get("plot") is String:
		return {}
	if d.get("kind") == "episode" and str(d.get("season", "")).is_valid_int() and str(d.get("episode", "")).is_valid_int():
		return d
	if d.get("kind") == "movie" and str(d.get("year", "")).is_valid_int():
		return d
	return {}


## A film's card: a video in the folder with an NFO or a saved correction.
static func _film(d: String) -> Dictionary:
	var vids := _videos(d)
	if vids.is_empty():
		return {}
	var nfo := {}
	var video := ""
	for v: String in vids:
		nfo = LibraryNfo.read(v.get_basename() + ".nfo")
		if nfo.get("kind", "") == "movie":
			video = v
			break
	if video == "":
		nfo = LibraryNfo.read(d.path_join(MOVIE_NFO))
		video = vids[0]
		if nfo.get("kind", "") != "movie" and corrections(video).is_empty():
			return {}
	var edit := corrections(video)
	if edit.get("kind") == "movie":
		nfo.merge(edit, true)
		nfo.erase("sorttitle")
		nfo.erase("premiered")
		nfo.erase("aired")
	var title := str(nfo.get("title", _clean_name(d.get_file())))
	var y := LibraryNfo.year(nfo)
	return {"kind": "movie", "path": d, "title": title, "sort": _sort_name(nfo, title),
			"year": y if y > 0 or not edit.is_empty() else _folder_year(d.get_file()), "plot": str(nfo.get("plot", "")),
			"tagline": str(nfo.get("tagline", "")), "genre": nfo.get("genre", []),
			"runtime": maxi(LibraryNfo.number(nfo, "runtime"), 0), "video": video, "keys": [_key(video)],
			"poster": _image(d, "poster"), "fanart": _image(d, "fanart")}


static func _show(p: String) -> Dictionary:
	var card := _show_card(p)
	var nfo := LibraryNfo.read(p.path_join(SHOW_NFO))
	var named: Dictionary = nfo.get("named_seasons", {})
	var seasons: Array = []
	for d: String in _folders(p):
		var vids := _videos(d)
		if vids.is_empty():
			continue
		var n := _season_number(d.get_file())
		var keys: Array = []
		for f: String in vids:
			keys.append(_key(f))
		seasons.append({"path": d, "number": n, "title": str(named.get(n, _season_title(d.get_file(), n))),
				"keys": keys})
	seasons.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["number"]) != int(b["number"]):
			# Specials (season 0) go after the seasons, as most people expect them.
			return (int(a["number"]) if int(a["number"]) != 0 else 99999) \
					< (int(b["number"]) if int(b["number"]) != 0 else 99999)
		return str(a["title"]).naturalnocasecmp_to(str(b["title"])) < 0)
	return {"view": "show", "title": card["title"], "parent": p.get_base_dir(), "card": card, "seasons": seasons,
			"episodes": _episodes(p)}


static func _season(p: String) -> Dictionary:
	var show_dir := p.get_base_dir()
	var nfo := LibraryNfo.read(show_dir.path_join(SHOW_NFO))
	var show := str(nfo.get("title", _clean_name(show_dir.get_file())))
	var n := _season_number(p.get_file())
	var named: Dictionary = nfo.get("named_seasons", {})
	return {"view": "season", "title": str(named.get(n, _season_title(p.get_file(), n))), "number": n, "show": show,
			"parent": show_dir, "fanart": _image(show_dir, "fanart"), "episodes": _episodes(p, show)}


## The videos of a folder with what their NFOs and names say, in episode order.
static func _episodes(dir: String, show := "") -> Array:
	var out: Array = []
	for f: String in _videos(dir):
		out.append(_episode(f, show))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if [a["season"], a["episode"]] != [b["season"], b["episode"]]:
			return _order(a) < _order(b)
		return str(a["path"]).naturalnocasecmp_to(str(b["path"])) < 0)
	return out


## Numbers first in order, then the files that have none.
static func _order(e: Dictionary) -> int:
	return 1 << 40 if int(e["episode"]) < 0 else int(e["season"]) * 100000 + int(e["episode"])


static func _episode(f: String, show := "") -> Dictionary:
	var nfo := LibraryNfo.read(f.get_basename() + ".nfo")
	var edit := corrections(f)
	if edit.get("kind") == "episode":
		nfo.merge(edit, true)
		nfo.erase("episodes")
		nfo.erase("outline")
	var from_name := episode_numbers(f.get_file())
	var season := LibraryNfo.number(nfo, "season")
	var episode := LibraryNfo.number(nfo, "episode")
	if season < 0 or episode < 0:
		season = from_name[0]
		episode = from_name[1]
	var titles: PackedStringArray = []
	var last := episode
	for e: Dictionary in nfo.get("episodes", [nfo]):
		if str(e.get("title", "")) != "":
			titles.append(str(e["title"]))
		last = maxi(last, LibraryNfo.number(e, "episode"))
	var title := " / ".join(titles)
	if title == "":
		title = _title_in_name(f.get_basename().get_file())
	var label := ""
	if episode >= 0:
		label = "S%02dE%02d" % [maxi(season, 0), episode]
		if last > episode:
			label += "-E%02d" % last
	return {"path": f, "season": season, "episode": episode, "label": label, "title": title, "show": show,
			"display_season": LibraryNfo.number(nfo, "displayseason"), "display_episode": LibraryNfo.number(nfo, "displayepisode"),
			"plot": LibraryNfo.summary(nfo), "aired": str(nfo.get("aired", nfo.get("premiered", ""))),
			"runtime": maxi(LibraryNfo.number(nfo, "runtime"), 0), "thumb": _image_named(f.get_basename() + "-thumb"),
			"key": _key(f)}


# --- Music videos ------------------------------------------------------------------------------------------------------

## The artists as cards. A folder with no video anywhere in it stays a plain folder.
static func _music_shelf(p: String) -> Dictionary:
	var cards: Array = []
	var plain: Array = []
	for d: String in _folders(p):
		var card := _artist_card(d)
		if (card["keys"] as Array).is_empty():
			plain.append({"name": d.get_file(), "path": d})
		else:
			cards.append(card)
	cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["sort"]).naturalnocasecmp_to(str(b["sort"])) < 0)
	var files: Array = []
	for f: String in _videos(p):
		files.append(_music_file(f, "", f.get_basename().get_file(), -1))
	return {"view": "shelf", "title": p.get_file(), "parent": p.get_base_dir(), "cards": cards, "plain": plain,
			"files": files}


static func _artist_name(d: String) -> String:
	var nfo := LibraryNfo.read(d.path_join(ARTIST_NFO))
	return str(nfo.get("name", nfo.get("title", d.get_file())))


static func _artist_card(d: String) -> Dictionary:
	var nfo := LibraryNfo.read(d.path_join(ARTIST_NFO))
	var title := str(nfo.get("name", nfo.get("title", d.get_file())))
	var keys: Array = []
	for folder: String in [d] + _folders(d):
		for f: String in _videos(folder):
			keys.append(_key(f))
	var poster := _image(d, "poster")
	for stem: String in ["folder", "artist", "thumb"]:
		if poster == "":
			poster = _image(d, stem)
	return {"kind": "artist", "path": d, "title": title, "sort": _sort_name(nfo, title), "year": 0,
			"plot": str(nfo.get("biography", nfo.get("plot", ""))), "genre": nfo.get("genre", []), "poster": poster,
			"fanart": _image(d, "fanart"), "keys": keys}


## An artist's page: the albums (by year, then name) and the tracks that have several versions as rows; the tracks
## with one file, in a folder of their own or loose in the artist's, as files by title.
static func _artist(p: String) -> Dictionary:
	var card := _artist_card(p)
	var artist := str(card["title"])
	var albums: Array = []
	var versioned: Array = []
	var tracks: Array = []
	for d: String in _folders(p):
		var vids := _videos(d)
		if vids.is_empty():
			continue
		var keys: Array = []
		for f: String in vids:
			keys.append(_key(f))
		if _is_album(d, vids, artist):
			var nfo := LibraryNfo.read(d.path_join(ALBUM_NFO))
			var y := LibraryNfo.year(nfo)
			albums.append({"path": d, "number": -1, "title": str(nfo.get("title", _clean_name(d.get_file()))),
					"year": y if y > 0 else _folder_year(d.get_file()), "keys": keys, "unit": "video"})
		elif vids.size() > 1:
			versioned.append({"path": d, "number": -1, "title": d.get_file(), "year": 0, "keys": keys, "unit": "version"})
		else:
			var e := _music_file(vids[0], artist, d.get_file(), -1)
			if str(e["thumb"]) == "":
				for stem: String in ["thumb", "poster", "folder"]:
					if str(e["thumb"]) == "":
						e["thumb"] = _image(d, stem)
			tracks.append(e)
	for f: String in _videos(p):
		tracks.append(_music_file(f, artist, _track_title(f.get_basename().get_file(), artist, "")[1], -1))
	albums.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["year"]) != int(b["year"]):
			return int(a["year"]) < int(b["year"])
		return str(a["title"]).naturalnocasecmp_to(str(b["title"])) < 0)
	versioned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["title"]).naturalnocasecmp_to(str(b["title"])) < 0)
	tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["title"]).naturalnocasecmp_to(str(b["title"])) < 0)
	for a: Dictionary in albums:
		if int(a["year"]) > 0:
			a["title"] = "%s (%d)" % [a["title"], a["year"]]
	return {"view": "show", "title": artist, "parent": p.get_base_dir(), "card": card, "seasons": albums + versioned,
			"episodes": tracks, "albums": albums.size(), "tracks": versioned.size() + tracks.size()}


## An album's tracks in their order, or a track's versions by name.
static func _music_folder(p: String) -> Dictionary:
	var artist_dir := p.get_base_dir()
	var artist := _artist_name(artist_dir)
	var vids := _videos(p)
	var album := _is_album(p, vids, artist)
	var folder := _clean_name(p.get_file()) if album else p.get_file()
	var out: Array = []
	for f: String in vids:
		var stem := f.get_basename().get_file()
		if album:
			var t := _track_title(stem, artist, folder)
			out.append(_music_file(f, artist, str(t[1]), int(t[0])))
		else:
			out.append(_music_file(f, artist, _version_name(stem, artist, folder), -1))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["episode"]) != int(b["episode"]):
			return _order(a) < _order(b)
		return str(a["path"]).naturalnocasecmp_to(str(b["path"])) < 0)
	var title := str(LibraryNfo.read(p.path_join(ALBUM_NFO)).get("title", folder)) if album else folder
	return {"view": "season", "title": title, "number": -1, "show": artist, "parent": artist_dir,
			"fanart": _image(artist_dir, "fanart"), "episodes": out, "album": album}


## A music video as the views' rows have a file: its number in an album as the label, the title given unless its own
## NFO has one.
static func _music_file(f: String, artist: String, title: String, number: int) -> Dictionary:
	var nfo := LibraryNfo.read(f.get_basename() + ".nfo")
	var n := LibraryNfo.number(nfo, "track")
	if n < 0:
		n = number
	return {"path": f, "season": 0 if n >= 0 else -1, "episode": n, "label": "%02d" % n if n >= 0 else "",
			"title": str(nfo.get("title", title)), "show": artist, "plot": LibraryNfo.summary(nfo),
			"aired": str(nfo.get("premiered", "")), "runtime": maxi(LibraryNfo.number(nfo, "runtime"), 0),
			"thumb": _image_named(f.get_basename() + "-thumb"), "key": _key(f)}


## Whether an artist's folder is an album (a file a track) and not one track's versions: it has an album.nfo; or its
## files carry different track numbers; or, of several files, not every name has the folder's own name in it (a
## track's versions are named after the track; an album's tracks are not named after the album).
static func _is_album(d: String, vids: Array[String], artist: String) -> bool:
	if FileAccess.file_exists(d.path_join(ALBUM_NFO)):
		return true
	if vids.size() < 2:
		return false
	var folder := _clean_name(d.get_file())
	var numbers := {}
	var named := 0
	for f: String in vids:
		var stem := f.get_basename().get_file()
		var n := int(_track_title(stem, artist, folder)[0])
		if n >= 0:
			numbers[n] = true
		if _plain(stem).contains(_plain(folder)):
			named += 1
	if numbers.size() >= maxi(2, (vids.size() + 1) / 2):
		return true
	return named < vids.size()


## [the track's number or -1, its title] from a file's name: "Artist - Album - 03 - Title", "03 - Title",
## "03. Title", "1-03 Title", "Artist - Title".
static func _track_title(stem: String, artist: String, album: String) -> Array:
	var s := stem.strip_edges()
	for lead: String in [artist, album, artist]:
		if lead != "" and s.to_lower().begins_with(lead.to_lower()):
			var rest := s.substr(lead.length()).strip_edges()
			if rest.begins_with("-") or rest.begins_with("\u2013") or rest.begins_with("_"):
				s = rest.substr(1).strip_edges()
	var m := RegEx.create_from_string("^(?:\\d{1,2}-)?(\\d{1,3})(?:\\s*[-._)]\\s*|\\s+)(\\S.*)$").search(s)
	if m != null:
		return [m.get_string(1).to_int(), m.get_string(2).strip_edges()]
	return [-1, s]


## What a version of a track is called: its file's name without the artist and the track ("Live at the Dome",
## "Official Video"); the track's own name for the one that says no more.
static func _version_name(stem: String, artist: String, track: String) -> String:
	var s := str(_track_title(stem, artist, "")[1])
	var at := s.to_lower().find(track.to_lower())
	if at >= 0 and track != "":
		var rest := (s.substr(0, at) + " " + s.substr(at + track.length())).strip_edges()
		rest = RegEx.create_from_string("^[\\s\\-_.,:]+|[\\s\\-_.,:]+$").sub(rest, "", true)
		if rest.begins_with("(") and rest.ends_with(")") and rest.count("(") == 1:
			rest = rest.substr(1, rest.length() - 2).strip_edges()
		if rest.begins_with("[") and rest.ends_with("]") and rest.count("[") == 1:
			rest = rest.substr(1, rest.length() - 2).strip_edges()
		return rest if rest != "" else track
	return s


## A name for comparing: lower case, letters and digits only.
static func _plain(s: String) -> String:
	return RegEx.create_from_string("[^\\p{L}\\p{N}]+").sub(s.to_lower(), "", true)


## {artist, title, album, track, version} for a file of the music videos, {} for another.
static func _music_details(path: String) -> Dictionary:
	if not in_music(path):
		return {}
	var dir := path.get_base_dir()
	var stem := path.get_basename().get_file()
	if dir == music_root():
		return {}
	if dir.get_base_dir() == music_root():
		var a := _artist_name(dir)
		var e := _music_file(path, a, str(_track_title(stem, a, "")[1]), -1)
		return {"kind": "musicvideo", "artist": a, "title": e["title"], "album": "", "track": -1, "version": "",
				"plot": e["plot"]}
	if dir.get_base_dir().get_base_dir() != music_root():
		return {}
	var artist := _artist_name(dir.get_base_dir())
	var vids := _videos(dir)
	if _is_album(dir, vids, artist):
		var folder := _clean_name(dir.get_file())
		var t := _track_title(stem, artist, folder)
		var e := _music_file(path, artist, str(t[1]), int(t[0]))
		return {"kind": "musicvideo", "artist": artist, "title": e["title"],
				"album": str(LibraryNfo.read(dir.path_join(ALBUM_NFO)).get("title", folder)), "track": e["episode"],
				"version": "", "plot": e["plot"]}
	var version := _version_name(stem, artist, dir.get_file()) if vids.size() > 1 else ""
	var own := _music_file(path, artist, dir.get_file(), -1)
	return {"kind": "musicvideo", "artist": artist, "title": dir.get_file() if version != "" else own["title"],
			"album": "", "track": -1, "version": "" if version == dir.get_file() else version, "plot": own["plot"]}


## What plays after a music video: an album in its order; else the artist's tracks by title, each track with
## versions by the one given if it is one of them, by its first otherwise.
static func _music_playlist(path: String) -> Array[String]:
	var dir := path.get_base_dir()
	var artist_dir := dir if dir.get_base_dir() == music_root() else dir.get_base_dir()
	var artist := _artist_name(artist_dir)
	if dir != artist_dir and _is_album(dir, _videos(dir), artist):
		var out: Array[String] = []
		for e: Dictionary in _music_folder(dir)["episodes"]:
			out.append(str(e["path"]))
		return out
	var entries: Array = []
	for d: String in _folders(artist_dir):
		var vids := _videos(d)
		if vids.is_empty() or _is_album(d, vids, artist):
			continue
		entries.append([d.get_file(), path if vids.has(path) else vids[0]])
	for f: String in _videos(artist_dir):
		entries.append([str(_track_title(f.get_basename().get_file(), artist, "")[1]), f])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]).naturalnocasecmp_to(str(b[0])) < 0)
	var tracks: Array[String] = []
	for e: Array in entries:
		tracks.append(str(e[1]))
	return tracks


# --- A file of the library -------------------------------------------------------------------------------------------

## {kind, title, show, season, episode, label, year, plot} for a file in the library, or {} when nothing says more than
## its name. Reads one or two small files: called once when a file opens.
static func details_for(path: String) -> Dictionary:
	if not is_inside(path) or path == root():
		return {}
	if in_music(path):
		return _music_details(path)
	var dir := path.get_base_dir()
	var show_dir := ""
	if FileAccess.file_exists(dir.path_join(SHOW_NFO)):
		show_dir = dir
	elif FileAccess.file_exists(dir.get_base_dir().path_join(SHOW_NFO)):
		show_dir = dir.get_base_dir()
	if show_dir != "":
		var e := _episode(path)
		var nfo := LibraryNfo.read(path.get_basename() + ".nfo")
		var show := str(nfo.get("showtitle", ""))
		if show == "":
			show = str(LibraryNfo.read(show_dir.path_join(SHOW_NFO)).get("title", _clean_name(show_dir.get_file())))
		if e["label"] == "" and e["title"] == "":
			return {}
		return {"kind": "episode", "title": e["title"], "show": show, "season": e["season"], "episode": e["episode"],
				"label": e["label"], "plot": e["plot"]}
	var film := _film(dir)
	if film.is_empty() or film["video"] != path:
		return {}
	return {"kind": "movie", "title": film["title"], "year": film["year"], "plot": film["plot"]}


## What the overlay and /state call a file of the library: "Show S01E02: Title", "Title (2001)"; "" for its file name.
static func title_for(path: String) -> String:
	var d := details_for(path)
	match str(d.get("kind", "")):
		"episode":
			var name := " ".join(PackedStringArray([d["show"], d["label"]])).strip_edges()
			return "%s: %s" % [name, d["title"]] if str(d["title"]) != "" else name
		"movie":
			return "%s (%d)" % [d["title"], d["year"]] if int(d["year"]) > 0 else str(d["title"])
		"musicvideo":
			# "Artist: Track (Live at the Dome)".
			var track := "%s (%s)" % [d["title"], d["version"]] if str(d["version"]) != "" else str(d["title"])
			return "%s: %s" % [d["artist"], track]
	return ""


## A single show's order, read on a worker. Keep each physical file once even for double bills.
## Unplaced specials sort last. Display numbers can put a special between regular episodes.
static func series(show: String, options: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if show.get_base_dir() != root().path_join(TV_SHOWS) or show.simplify_path() != show:
		return result
	var dirs := _folders(show)
	dirs.push_front(show)
	for dir in dirs:
		var folder := _season_number(dir.get_file()) if dir != show else -1
		for e: Dictionary in _episodes(dir):
			var season := int(e.season) if e.season >= 0 else folder
			e.special = season == 0 or folder == 0
			var number := int(e.episode)
			if options.get("display", false):
				if e.display_season >= 0:
					season = e.display_season
				if e.display_episode >= 0:
					number = e.display_episode
			e.sort_season = season if season > 0 else (100001 if e.special else 100000)
			e.sort_episode = number if number >= 0 else 100000
			result.append(e)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.sort_season != b.sort_season:
			return a.sort_season < b.sort_season
		if a.sort_episode != b.sort_episode:
			return a.sort_episode < b.sort_episode
		return str(a.path).naturalnocasecmp_to(b.path) < 0)
	return result


## Only look in shows the viewer has watched. Skip through watched episodes, including over season
## boundaries. A partially watched episode already has a place in Continue watching.
static func next_episodes(history: Array[Dictionary], limit := 3, options := {}) -> Array[Dictionary]:
	var prefix := root().path_join(TV_SHOWS) + "/"
	var entries := {}
	for entry in history:
		entries[entry["key"]] = entry
	var seen := {}
	var out: Array[Dictionary] = []
	for entry in history:
		var path := str(entry["path"])
		if not path.begins_with(prefix) or path.simplify_path() != path:
			continue
		var relative := path.trim_prefix(prefix)
		if relative.count("/") not in [1, 2]:
			continue
		var show := prefix + relative.get_slice("/", 0)
		if seen.has(show) or not FileAccess.file_exists(path) or _key(path) != entry["key"]:
			continue
		seen[show] = true
		if not entry["finished"]:
			continue
		var sequence := series(show, options)
		var after := false
		for e in sequence:
			if e.special and not options.get("specials", false):
				continue
			if not after:
				after = e.path == path
				continue
			var mark: Dictionary = entries.get(e.key, {})
			if mark.get("finished", false):
				continue
			if float(mark.get("position", 0.0)) == 0.0:
				var title := title_for(e.path)
				out.append({"path": e.path, "title": title if title != "" else str(e.path).get_file(),
						"sequence": sequence})
			break
		if out.size() >= limit:
			break
	return out


## The videos of the file's folder: episodes by the numbers in their names, others by name.
static func playlist_for(path: String) -> Array[String]:
	if in_music(path) and path.get_base_dir() != music_root():
		return _music_playlist(path)
	return _ordered_videos(path.get_base_dir())


static func _ordered_videos(dir: String) -> Array[String]:
	var vids := _videos(dir)
	var key := func(f: String) -> int:
		var n: Array = episode_numbers(f.get_file())
		return 1 << 40 if n[1] < 0 else maxi(n[0], 0) * 100000 + n[1]
	vids.sort_custom(func(a: String, b: String) -> bool:
		var ka: int = key.call(a)
		var kb: int = key.call(b)
		return ka < kb if ka != kb else a.naturalnocasecmp_to(b) < 0)
	return vids


# --- Names ------------------------------------------------------------------------------------------------------------

## [season, episode] in a file's name (S01E02, s1e2), [-1, -1] without them.
static func episode_numbers(file_name: String) -> Array:
	var re := RegEx.create_from_string("(?i)(?:^|[^a-z0-9])s(\\d{1,3})e(\\d{1,4})")
	var m := re.search(file_name)
	return [m.get_string(1).to_int(), m.get_string(2).to_int()] if m != null else [-1, -1]


## "Show - S01E02 - The Title" -> "The Title"; "" when the numbers are all it has; a name without numbers is its own.
static func _title_in_name(stem: String) -> String:
	var m := RegEx.create_from_string("(?i)(?:^|[^a-z0-9])s\\d{1,3}e\\d{1,4}(?:-?e\\d{1,4})*\\s*-\\s*(.+)$").search(stem)
	if m != null:
		return m.get_string(1).strip_edges()
	return "" if episode_numbers(stem)[1] >= 0 else stem


## "Show (2001)" -> "Show".
static func _clean_name(folder: String) -> String:
	var re := RegEx.create_from_string("\\s*\\((?:19|20)\\d\\d\\)\\s*$")
	return re.sub(folder, "").strip_edges()


static func _folder_year(folder: String) -> int:
	var m := RegEx.create_from_string("\\(((?:19|20)\\d\\d)\\)\\s*$").search(folder)
	return m.get_string(1).to_int() if m != null else 0


## A sort title, or the title without a leading "The ".
static func _sort_name(nfo: Dictionary, title: String) -> String:
	return str(nfo.get("sorttitle", title.trim_prefix("The ")))


## "Season 01" -> 1, "Specials" -> 0, anything else -1.
static func _season_number(folder: String) -> int:
	if folder.to_lower() == "specials":
		return 0
	var m := RegEx.create_from_string("(?i)^(?:season|series)\\s*(\\d+)$").search(folder.strip_edges())
	return m.get_string(1).to_int() if m != null else -1


static func _season_title(folder: String, n: int) -> String:
	if n > 0:
		return "Season %d" % n
	return "Specials" if n == 0 else folder


# --- Files ------------------------------------------------------------------------------------------------------------

static func _folders(dir: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	d.include_hidden = false
	for name in d.get_directories():
		out.append(dir.path_join(name))
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


static func _videos(dir: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	d.include_hidden = false
	for name in d.get_files():
		if VideoSourceFactory.is_video_file(name):
			out.append(dir.path_join(name))
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


static func _image(dir: String, stem: String) -> String:
	return _image_named(dir.path_join(stem))


static func _image_named(stem_path: String) -> String:
	for ext: String in IMAGES:
		if FileAccess.file_exists(stem_path + "." + ext):
			return stem_path + "." + ext
	return ""


## The resume data's key, worked out here without FileKey's cache of sizes: that cache belongs to the main thread.
static func _key(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return FileKey.key_for_size(path, f.get_length() if f != null else -1)
