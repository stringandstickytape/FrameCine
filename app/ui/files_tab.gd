extends HBoxContainer

## The Files tab (docs/ui-design.md): the places column, a breadcrumb, and the folder's rows with name, duration,
## resume marker and mode chip. One click opens (no double clicks with a laser). The add-host and web-page forms with
## the on-pane keyboard take the list's place (and the pane hides its seek bar and transport meanwhile, signal
## form_shown).
##
## Places: test patterns, Network (saved SMB hosts), Browser (web pages and desktop windows), home, the device user's
## home, removable media under /run/media, /mnt/*, drive letters on a desktop. Listing runs on a WorkerThreadPool task
## (network shares and slow mounts never block the frame); late answers for a folder the user already left are
## dropped. Virtual folders: "stub://" (test patterns), "network://" (saved hosts, and hosts found on the LAN, #49),
## "browser://" (the URL form, saved pages, the desktop's windows; scripts/video/window_video_source.gd), "queue://"
## (the play queue, #78), "favourites://" (#76), "search://" (#76: favourites, history, queue and the last local
## folder), "android://" (the apps in ~/Android; scripts/android/) and "pc://" (a paired PC's windows, ui/pc_place.gd). The Library (~/Videos/Library, made on first use) is a real folder, drawn by ui/library_view.gd as posters,
## seasons and episodes where its NFOs say what things are, and listed like any other where they don't.

const StubVideoSource := preload("res://scripts/video/stub_video_source.gd")
const VideoSourceFactory := preload("res://scripts/video/video_source_factory.gd")
const MediaServers := preload("res://scripts/net/media_servers.gd")
const LiveStream := preload("res://scripts/play/live_stream.gd")
const Search := preload("res://scripts/play/favourites_search.gd")
const SavedQueuesForm := preload("res://ui/saved_queues_form.gd")
const DownloadsForm := preload("res://ui/downloads_form.gd")
const LibraryForm := preload("res://ui/library_form.gd")
const Manage := preload("res://scripts/library/library_manage.gd")
const MovedMedia := preload("res://scripts/play/moved_media.gd")
const DirectoryLister := preload("res://scripts/net/directory_lister.gd")
const NetworkHosts := preload("res://scripts/net/network_hosts.gd")
const HostForm := preload("res://ui/host_form.gd")
const UrlForm := preload("res://ui/url_form.gd")
const WindowVideoSource := preload("res://scripts/video/window_video_source.gd")
const WebPages := preload("res://scripts/net/web_pages.gd")
const BrowserChoice := preload("res://scripts/video/browser_choice.gd")
const AssistantFetch := preload("res://scripts/assistant/assistant_fetch.gd")
const LibraryIndex := preload("res://scripts/library/library_index.gd")
const LibraryImages := preload("res://scripts/library/library_images.gd")
const LibraryView := preload("res://ui/library_view.gd")
const SavedPlaces := preload("res://scripts/net/saved_places.gd")
const AgentTerminal := preload("res://scripts/agents/agent_terminal.gd")
const Lepton := preload("res://scripts/android/lepton.gd")
const SearchForm := preload("res://ui/search_form.gd")
const HostDiscovery := preload("res://scripts/net/host_discovery.gd")
const VideoMode := preload("res://scripts/video_mode.gd")
const W := preload("res://ui/pane_widgets.gd")
const PcPlace := preload("res://ui/pc_place.gd")
const PaneStyle := preload("res://ui/pane_style.gd")
const ScrollMemory := preload("res://ui/scroll_memory.gd")

signal file_selected(path: String)
signal folder_changed(path: String)
## "Stop showing" on the Browser place: the app closes the window source.
signal close_requested
## A form (host, web page) took the list's place, or left it.
signal form_shown(on: bool)
## The list changed (for the footer's item count).
signal listing_changed

const HOME_FOLDER := "home://"
const BROWSE_FOLDER := "browse://"
const PATTERNS_FOLDER := "stub://"
const NETWORK_FOLDER := "network://"
const BROWSER_FOLDER := "browser://"
## An agent on the headset: agent://claude, agent://codex (scripts/agents/).
const AGENT_PREFIX := "agent://"
## The Android apps in ~/Android (scripts/android/): one click runs one on the big screen.
const ANDROID_FOLDER := "android://"
const QUEUE_FOLDER := "queue://"
## The PC's windows (scripts/pc/pc_windows.gd, docs/pc-windows.md): one click opens one as a pane.
const PC_FOLDER := "pc://"
const FAVOURITES_FOLDER := "favourites://"
const SEARCH_FOLDER := "search://"
## Media servers on the LAN (UPnP/DLNA, scripts/net/media_servers.gd): upnp:// lists the servers, then their folders.
const MEDIA_SERVERS_FOLDER := "upnp://"
const DISCOVERY_SECONDS := 3.0
## The headset user's home (a place of its own when the app runs as another user).
const DEVICE_HOME := "/home/steamos"
## The Repeat button's words for the queue's repeat ("off", "one", "all").
const REPEAT_TEXTS := {"off": "Repeat: off", "one": "Repeat: one", "all": "Repeat: all"} # i18n

## scripts/main.gd, for the resume markers (main.features.resume); may be null.
var app: Node
var current := ""
## The path on screen (set by the UI layer): the Browser place offers to stop showing a window, the row is marked.
var active_path := ""
var active_title := ""
var _places_scroll: ScrollContainer
var _places_box: VBoxContainer
var _places_rule: VSeparator
## The places column is wanted (set_places_column(): the tablet lists the places beside the tabs instead).
var _places_shown := true
var _path_label: Label
var _add_button: Button
var _edit_button: Button
var _list_scroll: ScrollContainer
var _list: VBoxContainer
## The view (VIEWS): "details" (rows with their extras; the Library with pictures and plots), "list" (dense rows) or
## "grid" (tiles; the Library's posters and thumbnails). ui/pane_ui.gd keeps it in the settings.
var view := "details"
const VIEWS: Array[String] = ["details", "list", "grid"]
## The grid view's tile, pane pixels (the names wrap to two lines).
const TILE := Vector2(180, 96)
## The flow of tiles being filled (the grid view), or null: a row that is not a tile ends it.
var _tiles: HFlowContainer
var _form: HostForm
var _url_form: UrlForm
## Per list row: {"kind": "dir"|"file"|"up"|"host"|"add"|"url"|"page"|"window"|"stop"|"none", "path": String,
## "index": int, "button": Button or null}
var _rows: Array[Dictionary] = []
## _system_dir()'s answers.
static var _system_dirs := {}
var _request := 0
var _tasks: Array[int] = []
var _busy := false
var _edit_hosts := false
var _edit_pages := false
var _edit_queue := false
var _edit_favourites := false
var _search_form: SearchForm
var _query := ""
var _library_view: LibraryView
var _library_images: Node
## The list shows the library's view (else a plain folder).
var _library_shown := false
var _series: Array = []
var episode_queue: Array[String] = []
var _search_results: Array = []
var _search_pending := false
var _search_folder_results: Array = []
## The last real (local) folder shown: the Search place walks it.
var _last_local := ""
var _scroll_memory: ScrollMemory
var _discovery: Node
var _found: Array[Dictionary] = []
var _queue_bar: HFlowContainer
var _saved_queues: SavedQueuesForm
var _saved_button: Button
var _next_button: Button
var _append_button: Button
var _shuffle: Button
var _repeat: Button
var _continuous: Button
var _gapless: Button
## Picture in picture (#87): armed, the next video picked plays in the screen's corner instead.
var _in_corner: Button
var _favourite_folder: Button
var _history_button: Button
var _history_panel: VBoxContainer
var _history_title: Label
var _mark_watched: Button
var _mark_unwatched: Button
var _remove_continue: Button
var _history_path := ""
var _manage_button: Button
var _library_form: LibraryForm
var _history_size := 0
var _downloads: DownloadsForm
var _downloads_button: Button
var _move_button: Button
var _move_note: Label
var _proposal := {}
var _probe_id := 0


func _ready() -> void:
	add_theme_constant_override("separation", PaneStyle.constant(&"gap"))
	_places_scroll = ScrollContainer.new()
	_places_scroll.custom_minimum_size = Vector2(PaneStyle.constant(&"places_width"), 0)
	_places_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_places_scroll)
	_places_box = VBoxContainer.new()
	_places_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_places_box.add_theme_constant_override("separation", 0)
	_places_scroll.add_child(_places_box)
	_places_rule = VSeparator.new()
	add_child(_places_rule)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	var bar := W.hbox()
	right.add_child(bar)
	# A path, a title, or a heading the code translated itself (docs/i18n.md).
	_path_label = W.ellipsis(W.label("", &"MutedLabel"))
	W.content(_path_label)
	bar.add_child(_path_label)
	_add_button = W.button("Add host", func() -> void: _show_form(-1, {}))
	bar.add_child(_add_button)
	_edit_button = W.button("Edit hosts", Callable())
	_edit_button.toggle_mode = true
	_edit_button.toggled.connect(func(on: bool) -> void:
		match current:
			BROWSER_FOLDER:
				_edit_pages = on
			QUEUE_FOLDER:
				_edit_queue = on
			FAVOURITES_FOLDER:
				_edit_favourites = on
			_:
				_edit_hosts = on
		_refresh())
	bar.add_child(_edit_button)
	_favourite_folder = W.button("Favourite", Callable())
	_favourite_folder.toggle_mode = true
	_favourite_folder.toggled.connect(func(_on: bool) -> void:
		if _library() != null:
			_library().toggle_favourite(current, true))
	bar.add_child(_favourite_folder)
	_in_corner = W.toggle("In corner", func(_on: bool) -> void: pass)
	bar.add_child(_in_corner)
	_history_button = W.toggle("Manage", _history_mode)
	_history_button.visible = false
	bar.add_child(_history_button)
	_downloads_button = W.button("Offline downloads", func() -> void:
		_history_mode(false)
		_set_list_visible(false)
		_downloads.open(app)
		form_shown.emit(true))
	bar.add_child(_downloads_button)
	_saved_button = W.button("Saved queues", func() -> void:
		_set_list_visible(false)
		_saved_queues.open(_queue())
		form_shown.emit(true))
	_history_panel = VBoxContainer.new()
	_history_panel.visible = false
	right.add_child(_history_panel)
	_history_title = W.ellipsis(W.label("", &"AccentLabel"))
	W.content(_history_title)
	_history_panel.add_child(_history_title)
	_mark_watched = W.button("Mark watched", func() -> void: _change_history("watched"))
	_mark_unwatched = W.button("Mark unwatched", func() -> void: _change_history("unwatched"))
	_remove_continue = W.button("Remove from Continue watching", func() -> void: _change_history("hide"))
	_move_note = W.label("", &"MutedLabel")
	W.content(_move_note)
	_move_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_move_note.max_lines_visible = 3
	_move_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_history_panel.add_child(_move_note)
	_move_button = W.button("Check for moves", _check_move)
	_manage_button = W.button("Add to Library", _show_library_form)
	_next_button = W.button("Play next", _queue_selection.bind(true))
	_append_button = W.button("Append to queue", _queue_selection.bind(false))
	_history_panel.add_child(W.flow([_next_button, _append_button, _manage_button, _mark_watched, _mark_unwatched, _remove_continue, _move_button,
			W.button("Cancel", func() -> void: _history_mode(false))]))
	listing_changed.connect(func() -> void:
		_history_button.visible = resume_data() != null and _rows.any(_can_mark)
		if not _history_button.visible:
			_history_mode(false))
	_queue_bar = W.flow()
	_shuffle = W.toggle("Shuffle", func(on: bool) -> void: _queue().set_shuffle(on))
	_repeat = W.button("Repeat: off", func() -> void:
		_queue().cycle_repeat()
		_refresh())
	_continuous = W.toggle("Play on", func(on: bool) -> void: _queue().set_continuous(on))
	_gapless = W.toggle("Gapless", func(on: bool) -> void:
		var g: Node = _feature("gapless")
		if g != null:
			g.set_enabled(on))
	_queue_bar.add_child(_shuffle)
	_queue_bar.add_child(_repeat)
	_queue_bar.add_child(_continuous)
	_queue_bar.add_child(_gapless)
	_queue_bar.add_child(_saved_button)
	_queue_bar.add_child(W.button("Clear upcoming", func() -> void:
		_queue().clear_upcoming()
		_refresh()))
	right.add_child(_queue_bar)
	_list_scroll = ScrollContainer.new()
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_list_scroll)
	if app != null:
		_scroll_memory = ScrollMemory.new()
		_scroll_memory.bind(_list_scroll, app.settings)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 0)
	_list_scroll.add_child(_list)

	_form = HostForm.new()
	_form.visible = false
	_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form.saved.connect(func(index: int, entry: Dictionary) -> void:
		save_host(index, entry)
		_hide_form())
	_form.deleted.connect(func(index: int) -> void:
		delete_host(index)
		_hide_form())
	_form.cancelled.connect(_hide_form)
	add_child(_form)
	_url_form = UrlForm.new()
	_url_form.visible = false
	_url_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_url_form.open_requested.connect(func(text: String) -> void:
		# A media URL (udp://, http(s) ending in a video or music name) plays in the player as it is; anything else is
		# a web page (WebPages.normalized() adds https:// when needed).
		if LiveStream.is_media_url(text):
			_hide_form()
			file_selected.emit(text.strip_edges())
			return
		var u := WebPages.normalized(text)
		WebPages.set_last_url(u)
		_hide_form()
		file_selected.emit(WindowVideoSource.browser_path(u)))
	_url_form.play_requested.connect(func(text: String) -> void:
		_hide_form()
		file_selected.emit(text.strip_edges()))
	_url_form.save_requested.connect(func(text: String) -> void:
		WebPages.add_page(text)
		_hide_form())
	_url_form.remove_requested.connect(func(u: String) -> void:
		WebPages.remove_page(u)
		_hide_form())
	_url_form.cancelled.connect(_hide_form)
	add_child(_url_form)
	_search_form = SearchForm.new()
	_search_form.visible = false
	_search_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_search_form.search_requested.connect(func(q: String) -> void:
		_hide_form(false)
		_run_search(q))
	_search_form.cancelled.connect(_hide_form)
	add_child(_search_form)
	_library_form = LibraryForm.new()
	_library_form.visible = false
	_library_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_library_form.closed.connect(func(saved: bool) -> void:
		_hide_form(false)
		if saved and _library_form.editing:
			_refresh())
	add_child(_library_form)
	_downloads = DownloadsForm.new()
	_downloads.visible = false
	_downloads.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_downloads.closed.connect(_hide_form)
	add_child(_downloads)
	_saved_queues = SavedQueuesForm.new()
	_saved_queues.visible = false
	_saved_queues.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saved_queues.closed.connect(_hide_form)
	add_child(_saved_queues)
	_build_places()
	var refresh_if := func(place: String) -> void:
		if current == place and not is_form_open():
			_refresh()
	if _queue() != null:
		_queue().changed.connect(refresh_if.bind(QUEUE_FOLDER))
	if _library() != null:
		_library().favourites_changed.connect(refresh_if.bind(FAVOURITES_FOLDER))
		_library().favourites_changed.connect(func() -> void: refresh_place(HOME_FOLDER))
	if app != null and app.has_signal("environment_changed"):
		app.environment_changed.connect(func(id: String, _light: float) -> void:
			if current == HOME_FOLDER and id != _home_room:
				_refresh())
	if _android() != null:
		_android().changed.connect(refresh_if.bind(ANDROID_FOLDER))
	# A card or a USB drive was mounted (scripts/play/drives.gd): it is a place now.
	if app != null and app.get("features") != null and app.features.get("drives") != null:
		app.features.drives.changed.connect(_build_places)


func _build_places() -> void:
	for c in _places_box.get_children():
		c.queue_free()
	var group := -1
	for place in places_in_order():
		var p: String = place["path"]
		# A small gap between the groups (place_group()).
		if group >= 0 and int(place["group"]) != group:
			var gap := Control.new()
			gap.custom_minimum_size.y = PaneStyle.constant(&"gap")
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_places_box.add_child(gap)
		group = int(place["group"])
		var b := W.button(place["label"], func() -> void:
			open_folder(p)
			# An agent's entry: a running one comes up on the controller; else the list offers how to start it.
			if p.begins_with(AGENT_PREFIX) and get_tree().current_scene.local_agents.is_running(
					p.trim_prefix(AGENT_PREFIX)):
				get_tree().current_scene.local_agents.open_agent(p.trim_prefix(AGENT_PREFIX))
				_refresh(), &"PlaceButton")
		b.custom_minimum_size.y = PaneStyle.constant(&"row_height")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.toggle_mode = true
		b.set_meta("path", p)
		# The app's own places translate their names; a drive, a share, a folder the viewer added or an agent keeps its.
		if not is_named_place(p):
			W.content(b)
		_places_box.add_child(b)
	_mark_place()


## The language changed (ui/pane_ui.gd): the places and the list are built again in it.
func sync() -> void:
	_build_places()
	if not is_form_open():
		_refresh()


## A place the app names itself (get_places(): the lines marked i18n, the Library, what an assistant fetched): its
## name is a key. Anything else is named by its folder, its drive or the viewer: content.
static func is_named_place(path: String) -> bool:
	if path in [HOME_FOLDER, PATTERNS_FOLDER, NETWORK_FOLDER, MEDIA_SERVERS_FOLDER, BROWSER_FOLDER, QUEUE_FOLDER, FAVOURITES_FOLDER,
			SEARCH_FOLDER, ANDROID_FOLDER, PC_FOLDER]:
		return true
	return path != "" and path in [LibraryIndex.root(), _home(), DEVICE_HOME, _system_dir(OS.SYSTEM_DIR_MOVIES),
			_system_dir(OS.SYSTEM_DIR_DOWNLOADS), AssistantFetch.folder()]


func _mark_place() -> void:
	for b in _places_box.get_children():
		if b is Button and b.has_meta("path"):
			(b as Button).set_pressed_no_signal(is_current_place(b.get_meta("path")))


## The place's list is on show, or a folder inside it (inside the Library only its own place, not the Videos folder
## it sits in).
func is_current_place(p: String) -> bool:
	return p == current or (p != "" and not p.ends_with("://") and current.begins_with(p.trim_suffix("/") + "/")
			and (p == LibraryIndex.root() or not LibraryIndex.is_inside(current)))


## The places column on the left, or not (a layout that lists the places elsewhere).
func set_places_column(on: bool) -> void:
	_places_shown = on
	_places_scroll.visible = on and not is_form_open()
	_places_rule.visible = _places_scroll.visible


## The view (VIEWS): the listing is drawn again in it.
func set_view(v: String) -> void:
	if v == view or not v in VIEWS:
		return
	view = v
	if not is_form_open():
		_refresh()


## The places column's width (pixels): scaled with the text on the tablet (ui/pane_ui.gd).
func set_places_width(px: float) -> void:
	_places_scroll.custom_minimum_size.x = px


## The places in order, in groups (the user, 2026-11-06: in the order they were made, not the obvious one): the
## viewer's films (Library, Search, Favourites, Queue), the headset's folders (Videos and Downloads first, then home,
## drives and the rest), the network (shares, media servers), apps (Browser, Android apps), the assistants, and the
## test patterns last. Each has "group" (place_group()), and the column leaves a gap where the group changes.
static func places_in_order() -> Array[Dictionary]:
	var places := get_places()
	var keyed: Array = []
	for i in places.size():
		var p: Dictionary = places[i].duplicate()
		p["group"] = place_group(str(p["path"]))
		keyed.append([p["group"], _place_rank(str(p["path"])), i, p])
	keyed.sort_custom(func(a: Array, b: Array) -> bool:
		for k in 3:
			if a[k] != b[k]:
				return a[k] < b[k]
		return false)
	var out: Array[Dictionary] = []
	for k: Array in keyed:
		out.append(k[3])
	return out


## A place's group in the column: 0 the viewer's films, 1 the headset's folders, 2 the network, 3 apps, 4 the
## assistants, 5 the test patterns.
static func place_group(path: String) -> int:
	if path in [HOME_FOLDER, LibraryIndex.root(), SEARCH_FOLDER, FAVOURITES_FOLDER, QUEUE_FOLDER]:
		return 0
	if path in [NETWORK_FOLDER, MEDIA_SERVERS_FOLDER]:
		return 2
	if path in [BROWSER_FOLDER, ANDROID_FOLDER, PC_FOLDER]:
		return 3
	if path.begins_with(AGENT_PREFIX):
		return 4
	if path == PATTERNS_FOLDER:
		return 5
	return 1


## Within a group: the named places in this order, the rest after them as get_places() lists them.
static func _place_rank(path: String) -> int:
	var named: Array[String] = [HOME_FOLDER, LibraryIndex.root(), SEARCH_FOLDER, FAVOURITES_FOLDER, QUEUE_FOLDER,
			_system_dir(OS.SYSTEM_DIR_MOVIES), _system_dir(OS.SYSTEM_DIR_DOWNLOADS), NETWORK_FOLDER,
			MEDIA_SERVERS_FOLDER, BROWSER_FOLDER, ANDROID_FOLDER, PC_FOLDER]
	var i := named.find(path)
	return i if i >= 0 else named.size()


## [{label, path}] in display order; only places that exist. The labels stay English (an assistant and the dev link
## read them); the places column translates the app's own (is_named_place()).
static func get_places() -> Array[Dictionary]:
	# Offered before it exists: opening it makes it.
	var out: Array[Dictionary] = [{"label": "Home", "path": HOME_FOLDER}, # i18n
			{"label": LibraryIndex.FOLDER_NAME, "path": LibraryIndex.root()},
			{"label": "Test patterns", "path": PATTERNS_FOLDER}, # i18n
			{"label": "Network", "path": NETWORK_FOLDER}, {"label": "Media servers", "path": MEDIA_SERVERS_FOLDER}, # i18n
			{"label": "Browser", "path": BROWSER_FOLDER}, # i18n
			{"label": "Queue", "path": QUEUE_FOLDER}, {"label": "Favourites", "path": FAVOURITES_FOLDER}, # i18n
			{"label": "Search", "path": SEARCH_FOLDER}] # i18n
	for id: String in AgentTerminal.AGENTS:
		out.append({"label": str(AgentTerminal.AGENTS[id]["name"]), "path": AGENT_PREFIX + id})
	out.append({"label": "Android apps", "path": ANDROID_FOLDER}) # i18n
	out.append({"label": "PC windows", "path": PC_FOLDER}) # i18n
	var seen := {}
	var add := func(label: String, p: String) -> void:
		if p != "" and not seen.has(p) and DirAccess.dir_exists_absolute(p):
			seen[p] = true
			out.append({"label": label, "path": p})
	add.call("Home folder", _home()) # i18n
	add.call("Device home", DEVICE_HOME) # i18n
	add.call("Videos", _system_dir(OS.SYSTEM_DIR_MOVIES)) # i18n
	add.call("Downloads", _system_dir(OS.SYSTEM_DIR_DOWNLOADS)) # i18n
	# What an assistant fetched (scripts/assistant/assistant_fetch.gd), once there is anything.
	add.call(AssistantFetch.FOLDER_NAME, AssistantFetch.folder())
	# Folders the viewer added (an assistant's add_place, confirmed): scripts/net/saved_places.gd.
	for p: Dictionary in SavedPlaces.places:
		add.call(str(p["label"]), str(p["path"]))
	# Removable media: /run/media/<label> and /run/media/<user>/<label>.
	for d in _subdirs("/run/media"):
		var sub := _subdirs(d)
		if sub.is_empty() or d.get_file() in ["mmcblk0p1", "sdcard"]:
			add.call(d.get_file(), d)
		else:
			for s in sub:
				add.call(s.get_file(), s)
	for d in _subdirs("/mnt"):
		add.call("mnt/" + d.get_file(), d)
	if OS.get_name() == "Windows":
		for i in DirAccess.get_drive_count():
			var drive := DirAccess.get_drive_name(i)
			add.call(drive, drive + "/")
	return out


static func _home() -> String:
	var home := OS.get_environment("HOME")
	return home if home != "" else OS.get_environment("USERPROFILE").replace("\\", "/")


## OS.get_system_dir(), asked once: on Linux each call runs xdg-user-dir (about 45 ms on the headset), and the
## places are listed on every change of place.
static func _system_dir(which: OS.SystemDir) -> String:
	if not _system_dirs.has(which):
		_system_dirs[which] = OS.get_system_dir(which)
	return _system_dirs[which]


static func _subdirs(p: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(p):
		return out
	for d in DirAccess.get_directories_at(p):
		out.append(p.path_join(d))
	return out


static func is_video_file(p: String) -> bool:
	return VideoSourceFactory.is_video_file(p)


## What a folder lists: videos and pictures (#22: JPEG, PNG, WebP, JPS, MPO open like videos).
static func is_media_file(p: String) -> bool:
	return VideoSourceFactory.is_media_file(p)


static func _is_virtual(p: String) -> bool:
	return p in [HOME_FOLDER, BROWSE_FOLDER, PATTERNS_FOLDER, NETWORK_FOLDER, BROWSER_FOLDER, QUEUE_FOLDER, FAVOURITES_FOLDER, SEARCH_FOLDER,
			ANDROID_FOLDER, PC_FOLDER] or p.begins_with(AGENT_PREFIX)


func open_folder(p: String) -> void:
	if p == LibraryIndex.root():
		LibraryIndex.ensure_root()
	if p == "" or (not _is_virtual(p) and not NetworkHosts.is_smb(p) and not MediaServers.is_upnp(p)
			and not DirAccess.dir_exists_absolute(p)):
		# The first real folder (Home), else the test patterns.
		p = PATTERNS_FOLDER
		for place in get_places():
			if not _is_virtual(place["path"]) and place["path"] != LibraryIndex.root():
				p = place["path"]
				break
	_history_mode(false)
	current = p
	if not _is_virtual(p) and not NetworkHosts.is_smb(p) and not MediaServers.is_upnp(p):
		_last_local = p
		if app != null:
			app.settings.set_value("browser", "last_folder", p)
	_edit_button.set_pressed_no_signal(false)
	_edit_hosts = false
	_edit_pages = false
	_edit_queue = false
	_edit_favourites = false
	_hide_form(false)
	_mark_place()
	_refresh()
	folder_changed.emit(current)


## The video files of the folder on show, in list order (the playlist when one of them is opened).
func get_video_paths() -> Array[String]:
	var out: Array[String] = []
	for row in _rows:
		if row["kind"] == "file":
			out.append(row["path"])
	return out


func series_options() -> Dictionary:
	var options := {}
	for key in ["display", "specials", "spoilers"]:
		options[key] = app != null and bool(app.settings.get_value("television", key, false))
	return options


func _resume_series(path: String) -> void:
	var prefix := LibraryIndex.root().path_join(LibraryIndex.TV_SHOWS) + "/"
	var show := prefix + path.trim_prefix(prefix).get_slice("/", 0)
	var id := _request
	var me: WeakRef = weakref(self)
	var options := series_options()
	_busy = true
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var sequence := LibraryIndex.series(show, options)
		var tab: Object = me.get_ref()
		if tab != null:
			tab.call_deferred("_resume_ready", id, path, sequence), false, "continue show"))


func _resume_ready(id: int, path: String, sequence: Array) -> void:
	_reap_tasks()
	if id == _request:
		_busy = false
		play_episode(path, sequence)


func play_episode(path: String, sequence: Array, sleep_count := 0, resume := true) -> void:
	var specials: bool = series_options().specials
	var only_specials := false
	var paths: Array[String] = []
	for e: Dictionary in sequence:
		if e.path == path:
			only_specials = e.special and not specials
			paths.append(path)
		elif not paths.is_empty() and (specials or e.special == only_specials):
			if not resume_data().entry_by_key(e.key).get("finished", false):
				paths.append(e.path)
	episode_queue = paths
	file_selected.emit(path)
	episode_queue = []
	if app.current_path == path and app.player.has_source():
		if resume:
			app.features.resume.accept_current_opening()
		if sleep_count > 0 and paths.size() > 0:
			app.features.sleep.start_end_of_file(mini(sleep_count, paths.size()))


func is_busy() -> bool:
	return _busy


func is_form_open() -> bool:
	return _form.visible or _url_form.visible or _search_form.visible or _library_form.visible or _downloads.visible or _saved_queues.visible


## "24 items", "3 folders, 12 videos"; "" while loading.
func count_text() -> String:
	if _busy:
		return ""
	var dirs := 0
	var files := 0
	for row in _rows:
		match row["kind"]:
			"dir", "host":
				dirs += 1
			"file", "page", "window", "queued", "favourite", "result", "android_app", "watch", "room", "browse":
				files += 1
	# In the menus' language (the footer shows it as it is; docs/i18n.md).
	if dirs > 0 and files > 0:
		return tr("%d folders, %d items") % [dirs, files]
	if dirs > 0:
		return tr_n("%d folder", "%d folders", dirs) % dirs
	return tr_n("%d item", "%d items", files) % files


func _refresh() -> void:
	_downloads_button.visible = current == LibraryIndex.root()
	_saved_button.visible = current == QUEUE_FOLDER and _queue() != null
	_add_button.visible = current == NETWORK_FOLDER
	_edit_button.visible = (current == NETWORK_FOLDER and not NetworkHosts.hosts.is_empty()) \
			or (current == BROWSER_FOLDER and not WebPages.pages.is_empty()) \
			or (current == QUEUE_FOLDER and _queue() != null) \
			or (current == FAVOURITES_FOLDER and _library() != null and not _library().favourites().is_empty())
	_edit_button.text = {BROWSER_FOLDER: "Edit pages", QUEUE_FOLDER: "Edit queue", # i18n
			FAVOURITES_FOLDER: "Edit favourites"}.get(current, "Edit hosts") # i18n
	_queue_bar.visible = current == QUEUE_FOLDER and _queue() != null
	_favourite_folder.visible = not _is_virtual(current) and _library() != null
	_in_corner.visible = _feature("pip") != null and current not in [HOME_FOLDER, BROWSE_FOLDER, NETWORK_FOLDER, BROWSER_FOLDER, PATTERNS_FOLDER,
			ANDROID_FOLDER, PC_FOLDER, QUEUE_FOLDER, FAVOURITES_FOLDER, SEARCH_FOLDER] and current != LibraryIndex.root()
	if not _in_corner.visible:
		_in_corner.set_pressed_no_signal(false)
	if _favourite_folder.visible:
		_favourite_folder.set_pressed_no_signal(_library().is_favourite(current))
	if current == HOME_FOLDER:
		_list_home()
		return
	if current == BROWSE_FOLDER:
		_clear(tr("Browse everything"))
		for place in places_in_order():
			var p := str(place["path"])
			if p != HOME_FOLDER:
				_add_row(tr(place["label"]) if is_named_place(p) else place["label"], {"kind": "dir", "path": p})
		listing_changed.emit()
		return
	if current.begins_with(AGENT_PREFIX):
		_list_agent(current.trim_prefix(AGENT_PREFIX))
		return
	if current == ANDROID_FOLDER:
		_list_android()
		return
	if current == PC_FOLDER:
		_clear(tr("PC windows"))
		var place := PcPlace.new()
		_list.add_child(place)
		place.bind(_feature("pc_windows"))
		listing_changed.emit()
		return
	if current == BROWSER_FOLDER:
		_list_browser()
		return
	if current == QUEUE_FOLDER:
		_list_queue()
		return
	if current == FAVOURITES_FOLDER:
		_list_favourites()
		return
	if current == SEARCH_FOLDER:
		_list_search()
		return
	if current == PATTERNS_FOLDER:
		_clear(tr("Test patterns (generated, no decoder)"))
		for pattern in StubVideoSource.list_patterns():
			_add_row(tr(str(pattern["label"])), {"kind": "file", "path": pattern["path"]})
		listing_changed.emit()
		return
	if current == NETWORK_FOLDER:
		_clear(tr("Network: pick a host to edit") if _edit_hosts else tr("Network (SMB)"))
		for i in NetworkHosts.hosts.size():
			var h := NetworkHosts.hosts[i]
			var user := str(h["user"])
			# The host's label, address and user are the viewer's: only "Edit:" is translated.
			var shown := NetworkHosts.root_path(h)
			if str(h.get("label", "")) != "":
				shown = "%s  %s" % [h["label"], shown]
			if user != "":
				shown += "   (%s)" % user
			_add_row(tr("Edit: %s") % shown if _edit_hosts else shown,
					{"kind": "host", "path": NetworkHosts.root_path(h), "index": i})
		_add_row(tr("+ Add host..."), {"kind": "add", "path": ""})
		if _discovery != null:
			_add_row(tr("Looking for hosts on this network..."), {"kind": "none", "path": ""})
		else:
			_add_row(tr("Find hosts on this network"), {"kind": "discover", "path": ""})
		for h in _found:
			var target := str(h.get("name", "")) if str(h.get("name", "")) != "" else str(h.get("address", ""))
			_add_row(tr("Found: %s   (%s)") % [target, h.get("address", "")], {"kind": "found", "path": "smb://" + target,
					"host": h})
		if not DirectoryLister.has_media_browser():
			_add_row(tr("(simulated: this engine build has no MediaBrowser yet)"), {"kind": "none", "path": ""})
		listing_changed.emit()
		return
	if LibraryIndex.is_inside(current):
		_start_library(current)
		return
	_start_listing(current)


var _home_room := ""


func open_home() -> void:
	open_folder(HOME_FOLDER)


func _list_home() -> void:
	_request += 1
	_clear(tr("Home"))
	var resume := _feature("resume")
	if resume != null and resume.mode != "off":
		var history: Array[Dictionary] = resume.recent_entries()
		var shown := {}
		for e in history:
			var path := str(e["path"])
			if path == "" or path.begins_with(PATTERNS_FOLDER) or shown.has(path):
				continue
			shown[path] = true
			if e["finished"] or e.get("hidden", false) or float(e["position"]) <= 0.0 or _missing_local(path):
				continue
			if _rows.is_empty():
				_list.add_child(W.section("Continue watching"))
			var title := str(e["title"]) if e["title"] != "" else path.get_file()
			_add_row(W.short_clock(e["position"]) + "    " + title, {"kind": "watch", "path": path, "resume": true})
			if _rows.size() == 5:
				break
		# An episode opened only briefly may not have reached the resume threshold yet.
		var episode := str(app.settings.get_value("resume", "last_episode", ""))
		if episode.is_absolute_path() and not episode.contains("://") and not shown.has(episode) \
				and not _missing_local(episode) and not history.any(func(e: Dictionary) -> bool:
					return e["path"] == episode and (e["finished"] or e.get("hidden", false))):
			_add_row(tr("Last episode: %s") % episode.get_file().get_basename(),
					{"kind": "watch", "path": episode, "resume": true})
		var prefix := LibraryIndex.root().path_join(LibraryIndex.TV_SHOWS) + "/"
		if history.any(func(e: Dictionary) -> bool: return e["finished"] and str(e["path"]).begins_with(prefix)):
			var id := _request
			var at := _list.get_child_count()
			var options := series_options()
			var me: WeakRef = weakref(self)
			_tasks.append(WorkerThreadPool.add_task(func() -> void:
				var episodes := LibraryIndex.next_episodes(history, 3, options)
				var tab: Object = me.get_ref()
				if tab != null:
					tab.call_deferred("_home_episodes", id, at, episodes), false, "next episodes"))
	_add_row(tr("Browse everything"), {"kind": "browse", "path": BROWSE_FOLDER})
	var last := str(app.settings.get_value("browser", "last_folder", "")) if app != null else ""
	_last_local = ""
	if last.is_absolute_path() and not last.contains("://") and DirAccess.dir_exists_absolute(last):
		_last_local = last
		_add_row(tr("Last folder: %s") % _last_local.get_file(), {"kind": "dir", "path": _last_local})
	if _library() != null:
		var first := true
		for fav: Dictionary in _library().favourites():
			if fav.get("is_dir", false):
				if first:
					_list.add_child(W.section("Favourite places"))
					first = false
				_add_row(fav["title"], {"kind": "favourite", "path": fav["path"], "is_dir": true})
	if app != null:
		_home_room = app.env_id
		var names := {}
		for room: Array in app.get_environment_list():
			names[room[0]] = room[1]
		var count := 0
		for id: String in app.settings.get_value("view", "recent_rooms", PackedStringArray()):
			if id == _home_room or not names.has(id):
				continue
			if count == 0:
				_list.add_child(W.section("Recent rooms"))
			_add_row(tr(names[id]), {"kind": "room", "path": id})
			count += 1
			if count == 3:
				break
	listing_changed.emit()


static func _missing_local(path: String) -> bool:
	return path.is_absolute_path() and not path.contains("://") and not FileAccess.file_exists(path)


func _home_episodes(id: int, at: int, episodes: Array[Dictionary]) -> void:
	_reap_tasks()
	if current != HOME_FOLDER or id != _request or episodes.is_empty():
		return
	var heading := W.section("Next episodes")
	_list.add_child(heading)
	_list.move_child(heading, at)
	for e in episodes:
		_add_row(e["title"], {"kind": "watch", "path": e["path"], "sequence": e.sequence})
		at += 1
		_list.move_child(_rows.back()["button"], at)
	listing_changed.emit()


## The Browser place: open a page, the saved pages, the desktop's windows (listed on the spot: a local X server
## answers in well under a millisecond), and stopping the window on show.
func _list_browser() -> void:
	_clear(tr("Browser: pick a page to edit") if _edit_pages else tr("Browser (web pages and desktop windows)"))
	if WindowVideoSource.is_window_path(active_path):
		_add_row(tr("Stop showing: %s") % (active_title if active_title != ""
				else WindowVideoSource.describe_path(active_path)), {"kind": "stop", "path": active_path})
	_add_row(tr("+ Open a web page or a stream..."), {"kind": "url", "path": ""})
	# Which browser opens the pages, when more than one is installed (scripts/video/browser_choice.gd): the row
	# switches to the next. Each has its own profile and sign-ins. The names are the programs' own.
	if BrowserChoice.installed().size() > 1:
		_add_row(tr("Browser: %s (press to change)") % BrowserChoice.current()["name"],
				{"kind": "browser_choice", "path": ""})
	for u in WebPages.pages:
		_add_row(tr("Edit: %s") % u if _edit_pages else u,
				{"kind": "page", "path": WindowVideoSource.browser_path(u), "url": u})
	_add_row(tr("Desktop windows"), {"kind": "none", "path": ""})
	var listing := WindowVideoSource.list_desktop_windows()
	# The windows' titles and classes are theirs; an error stays as the window source words it (English).
	if listing["error"] != "":
		_add_row("(%s)" % listing["error"], {"kind": "none", "path": ""})
	elif (listing["windows"] as Array).is_empty():
		_add_row(tr("(no windows)"), {"kind": "none", "path": ""})
	for w: Dictionary in listing["windows"]:
		var title: String = w["title"] if w["title"] != "" else tr("(untitled)")
		_add_row("%s   (%s, %dx%d)" % [title, w["class"] if w["class"] != "" else w["instance"], w["width"], w["height"]],
				{"kind": "window", "path": WindowVideoSource.window_path(w["id"])})
	listing_changed.emit()


func _clear(title: String) -> void:
	if is_instance_valid(_scroll_memory):
		_scroll_memory.reset()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	_tiles = null
	_library_shown = false
	_series = []
	_path_label.text = title
	_busy = false
	_list_scroll.scroll_vertical = 0


## Lists a folder on a worker thread. Media servers too (rediscover: look for servers again first).
func _start_listing(p: String, rediscover := false) -> void:
	_request += 1
	var id := _request
	_clear(p)
	_busy = true
	_path_label.text = tr("%s   (loading...)") % p
	var upnp := MediaServers.is_upnp(p)
	_add_row(tr("Looking for media servers on this network...") if upnp and (p == MEDIA_SERVERS_FOLDER or rediscover)
			else tr("Loading..."), {"kind": "none", "path": ""})
	listing_changed.emit()
	# The worker holds the tab only weakly; the tab waits for its workers before it goes (_wait_tasks).
	var me: WeakRef = weakref(self)
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		if rediscover:
			MediaServers.discover(DISCOVERY_SECONDS)
		var result := MediaServers.list(p) if upnp else DirectoryLister.list(p)
		var tab: Object = me.get_ref()
		if tab != null:
			tab.call_deferred("_on_listed", id, p, result), false, "list " + p))


## A folder of the Library, read on a worker thread as any listing: its NFOs on the way, none of it on the frame.
func _start_library(p: String) -> void:
	_request += 1
	var id := _request
	_clear(tr("%s   (loading...)") % tr(LibraryIndex.FOLDER_NAME))
	_busy = true
	listing_changed.emit()
	var me: WeakRef = weakref(self)
	var options := series_options()
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var data := LibraryIndex.read(p)
		if data.view in ["show", "season"] and p.begins_with(LibraryIndex.root().path_join(LibraryIndex.TV_SHOWS) + "/"):
			var show := p if data.view == "show" else p.get_base_dir()
			data.sequence = LibraryIndex.series(show, options)
			data.episodes = data.sequence.filter(func(e: Dictionary) -> bool: return str(e.path).get_base_dir() == p)
		var tab: Object = me.get_ref()
		if tab != null:
			tab.call_deferred("_on_library_read", id, p, data), false, "library " + p))


func _on_library_read(id: int, p: String, data: Dictionary) -> void:
	_reap_tasks()
	if id != _request or p != current:
		return
	if data["view"] == "plain":
		_start_listing(p)
		return
	# The Library's home is named by the app; a shelf, a show or a film by its folder or its NFO (content).
	_clear(tr(LibraryIndex.FOLDER_NAME) if data["view"] == "home" else str(data["title"]))
	_library_shown = true
	if _library_images == null:
		_library_images = LibraryImages.new()
		_library_images.name = "LibraryImages"
		add_child(_library_images)
		_library_view = LibraryView.new(self, _library_images)
	_series = data.get("sequence", [])
	_library_view.draw(data)
	_recall_folder(p)
	listing_changed.emit()


## The view may have changed under it (a copy finished).
func refresh_library() -> void:
	if LibraryIndex.is_inside(current) and not is_form_open():
		_refresh()


func add_library_control(c: Control) -> void:
	_list.add_child(c)


func add_library_up(parent: String) -> void:
	_add_row("..", {"kind": "up", "path": parent})


func add_library_folder(folder_name: String, path: String) -> void:
	_add_row(folder_name + "/", {"kind": "dir", "path": path})


func set_library_title(text: String) -> void:
	_path_label.text = text


## A row of the Library's own making: a poster or an episode. `parent` is the grid it sits in.
func add_library_row(b: Button, row: Dictionary, parent: Control = null) -> void:
	_tiles = null
	row["library"] = true
	# Titles, episode numbers and the marks: content, or words ui/library_view.gd translated.
	W.content(b)
	b.set_meta("text", row["text"])
	b.set_pressed_no_signal(row["kind"] == "file" and row["path"] == active_path)
	var index := _rows.size()
	b.pressed.connect(func() -> void: _on_row_pressed(index))
	(parent if parent != null else _list).add_child(b)
	row["button"] = b
	_rows.append(row)


func resume_data() -> Object:
	return app.features.resume if app != null and app.get("features") != null else null


func _on_listed(id: int, p: String, result: Dictionary) -> void:
	_reap_tasks()
	if id != _request or p != current:
		return  # The user has moved on.
	# A media server's entries carry their own paths (folders upnp://..., videos the server's http:// URLs) and parent.
	var upnp := MediaServers.is_upnp(p)
	var heading := tr("Media servers") if p == MEDIA_SERVERS_FOLDER else p
	_clear(tr("%s   (simulated)") % heading if result.get("simulated", false) else heading)
	var parent := str(result.get("parent", "")) if upnp else _parent_of(p)
	if parent != "":
		_add_row("..", {"kind": "up", "path": parent})
	var error: String = result.get("error", "")
	if error != "":
		if NetworkHosts.is_smb(p):
			_add_row(tr("Can't open the network folder"), {"kind": "none", "path": ""})
			_add_row(tr("Reconnect"), {"kind": "dir", "path": p})
			_add_row(tr("Browse files"), {"kind": "dir", "path": HOME_FOLDER})
			var issue := preload("res://scripts/play/media_issue.gd")
			var info := W.label(issue.safe_error(error), &"MutedLabel")
			info.name = "NetworkError"
			W.content(info)
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.visible = false
			_list.add_child(W.toggle("Technical details", func(on: bool) -> void: info.visible = on))
			_list.add_child(info)
		else:
			_add_row("(%s)" % error, {"kind": "none", "path": ""})
	if p == MEDIA_SERVERS_FOLDER:
		_add_row(tr("Look again for media servers"), {"kind": "rediscover", "path": ""})
	var shown := 0
	for e: Dictionary in result["entries"]:
		var full := str(e["path"]) if upnp and e.has("path") else _join(p, e["name"])
		if e["is_dir"]:
			_add_row(str(e["name"]) + "/", {"kind": "dir", "path": full})
			shown += 1
		elif upnp or is_media_file(e["name"]):
			_add_row(e["name"], {"kind": "file", "path": full, "size": int(e.get("size", 0)),
					"duration": float(e.get("duration", 0.0))})
			shown += 1
	if shown == 0 and error == "":
		_add_row(tr("(no folders, videos or pictures here)"), {"kind": "none", "path": ""})
	if error == "":
		_recall_folder(p)
	listing_changed.emit()


func _recall_folder(path: String) -> void:
	if is_instance_valid(_scroll_memory):
		_scroll_memory.recall("folder/" + view + "/" + path)


## A listing still running when the tab goes (the app quits early) would call back into a freed tab and crash the
## app: wait for them first. A media server's discovery can take a few seconds.
func _exit_tree() -> void:
	_wait_tasks()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait_tasks()


func _wait_tasks() -> void:
	for t in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()


## Waits on (frees) the listing tasks that have finished.
func _reap_tasks() -> void:
	for i in range(_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_tasks[i])
			_tasks.remove_at(i)


static func _join(folder: String, entry_name: String) -> String:
	return folder.trim_suffix("/") + "/" + entry_name if NetworkHosts.is_smb(folder) else folder.path_join(entry_name)


## Up: smb://host/share/dir -> smb://host/share -> smb://host -> network://; local as usual.
static func _parent_of(p: String) -> String:
	if NetworkHosts.is_smb(p):
		var rest := p.trim_prefix("smb://").trim_suffix("/")
		return NETWORK_FOLDER if not rest.contains("/") else "smb://" + rest.get_base_dir()
	var parent := p.get_base_dir()
	return parent if parent != p and parent != "" else ""


## A row: a RowButton whose content is name, resume marker, duration (or size) and mode chip. Rows that do nothing
## ("none") are a plain muted line.
## An agent's entry: a running one is on the controller already (the place's button); here, what it's doing, how to
## start it (briefed on the player, or plain: it just starts and waits), and the big screen.
func _list_agent(id: String) -> void:
	var a: Dictionary = AgentTerminal.AGENTS.get(id, {})
	var agents: Node = get_tree().current_scene.get("local_agents") if get_tree().current_scene != null else null
	if a.is_empty() or agents == null:
		_clear(tr("No such agent"))
		return
	_clear(str(a["name"]))
	var running: bool = agents.is_running(id)
	var state := tr("Running in its terminal") if running else tr("Not running")
	if not AgentTerminal.installed(id):
		state = tr("Not installed")
	_add_row(state, {"kind": "none", "path": ""})
	if not running and not AgentTerminal.installed(id):
		# Not there: one way on, the install card (it downloads the agent and starts it).
		_add_row(tr("Install"), {"kind": "agent_install", "path": id})
		listing_changed.emit()
		return
	if running:
		_add_row(tr("Show the window"), {"kind": "agent_pane", "path": id})
		_add_row(tr("Restart, briefed on the player"), {"kind": "agent_restart", "path": id})
		_add_row(tr("Restart plain, no briefing"), {"kind": "agent_restart_plain", "path": id})
	else:
		_add_row(tr("Start, briefed on the player"), {"kind": "agent_pane", "path": id})
		_add_row(tr("Start plain, no briefing"), {"kind": "agent_plain", "path": id})
	if agents.active == id and agents.pane_shown():
		_add_row(tr("Hide the window (it keeps working)"), {"kind": "agent_hide", "path": id})
	_add_row(tr("Put it on the big screen"), {"kind": "agent_screen", "path": id})
	listing_changed.emit()


## The Android apps: a row each, what is missing in plain words, and while one starts or runs, its step and the way out.
## Rebuilt on each step (the `changed` signal), so the rows are the card's steps as well.
func _list_android() -> void:
	var apps := _android()
	_clear(tr("Android apps"))
	if apps == null:
		return
	Lepton.ensure_folder()
	# An app's name is its folder's (content); the lines about it are in the menus' language.
	var missing := Lepton.missing(true)
	for line in missing:
		_add_row(line, {"kind": "none", "path": ""})
	var state_line: String = apps.status_line(true)
	if state_line != "":
		_add_row(state_line, {"kind": "none", "path": ""})
	if apps.state == apps.State.STARTING:
		_add_row(tr("Cancel"), {"kind": "android_cancel", "path": ""})
	elif apps.state == apps.State.RUNNING:
		_add_row(tr("Stop %s") % apps.label(), {"kind": "android_stop", "path": ""})
	var list := Lepton.apps()
	if list.is_empty():
		for line in Lepton.how_to_add(true):
			_add_row(line, {"kind": "none", "path": ""})
	for a: Dictionary in list:
		if bool(a["spaces"]):
			_add_row(tr("%s: its APK's file name has spaces, so it can't run yet") % a["label"],
					{"kind": "none", "path": ""})
		elif not apps.is_app(a["name"]) and missing.is_empty():
			_add_row(str(a["label"]), {"kind": "android_app", "path": a["name"]})
	listing_changed.emit()


## `text` as shown: a name (content), or words the caller translated (docs/i18n.md). Never translated here, so a file
## called "Room" stays "Room".
func _add_row(text: String, row: Dictionary) -> void:
	row["text"] = text
	var h := PaneStyle.constant(&"row_height")
	if row["kind"] == "none":
		_tiles = null
		var l := W.ellipsis(W.label(text, &"MutedLabel"))
		W.content(l)
		l.custom_minimum_size = Vector2(0, h)
		_list.add_child(l)
		row["button"] = null
		_rows.append(row)
		return
	var b := Button.new()
	b.theme_type_variation = &"RowButton"
	b.toggle_mode = true
	W.content(b)
	b.set_pressed_no_signal(row["kind"] == "file" and row["path"] == active_path)
	b.set_meta("text", text)
	var extras: Array[Control] = []
	if row["kind"] == "file":
		extras = _row_extras(row)
	elif row["kind"] == "result" and row.has("origin"):
		extras.append(W.label(row.origin, &"ChipLabel"))
	if row.get("multiple_sources", false):
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lines.offset_left = 12
		lines.offset_right = -12
		lines.offset_top = 4
		b.add_child(lines)
		var heading := W.ellipsis(W.label(text))
		W.content(heading)
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(heading)
		var origin := W.ellipsis(extras[0] as Label)
		origin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(origin)
		b.custom_minimum_size.y = maxf(h * 2, lines.get_combined_minimum_size().y + 8)
		_list.add_child(b)
	elif view == "grid" and row["kind"] in ["file", "dir"]:
		# A tile: the name over two lines, the extras along the bottom.
		b.custom_minimum_size = TILE
		var content := VBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 10
		content.offset_right = -10
		content.offset_top = 6
		content.offset_bottom = -6
		b.add_child(content)
		var name_label := W.ellipsis(W.label(text, &"AccentLabel" if b.button_pressed else &""))
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.max_lines_visible = 2
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		name_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_label)
		var foot := W.hbox()
		foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for extra in extras:
			extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
			foot.add_child(extra)
		content.add_child(foot)
		if _tiles == null:
			_tiles = W.flow()
			_list.add_child(_tiles)
		_tiles.add_child(b)
	else:
		_tiles = null
		b.custom_minimum_size = Vector2(0, h * 0.75 if view == "list" else h)
		var content := W.hbox()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 12
		content.offset_right = -12
		b.add_child(content)
		var name_label := W.ellipsis(W.label(text, &"AccentLabel" if b.button_pressed else &""))
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_label)
		for extra in extras:
			extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
			content.add_child(extra)
		_list.add_child(b)
	var index := _rows.size()
	b.pressed.connect(func() -> void: _on_row_pressed(index))
	row["button"] = b
	_rows.append(row)


## Resume marker ("0:42 ▶", accent; the font has no ▸), duration or size (muted), mode chip.
func _row_extras(row: Dictionary) -> Array[Control]:
	var out: Array[Control] = []
	var path: String = row["path"]
	var duration := 0.0
	if app != null and app.get("features") != null and app.features.resume != null:
		var entry: Dictionary = app.features.resume.entry_for(path)
		duration = float(entry.get("duration", 0.0))
		var pos := float(entry.get("position", 0.0))
		if pos <= 0.0 and entry.get("watched", false):
			out.append(W.label(tr("Watched"), &"AccentLabel"))
		if pos > 0.0:
			out.append(W.label("%s ▶" % W.short_clock(pos), &"AccentLabel"))
	if duration <= 0.0:
		duration = float(row.get("duration", 0.0))
	if duration > 0.0:
		out.append(W.label(W.short_clock(duration), &"MutedLabel"))
	elif int(row.get("size", 0)) > 0:
		out.append(W.label(_size_text(int(row["size"])), &"MutedLabel"))
	var chip := chip_text(VideoMode.guess(path.get_file()))
	if path.begins_with("stub://"):
		chip = ""
	if VideoSourceFactory.is_image_file(path):
		chip = (tr("PICTURE %s") % chip).strip_edges() if chip != "" else tr("PICTURE")
	elif VideoSourceFactory.is_music_file(path):
		chip = tr("MUSIC")
	if chip != "":
		out.append(W.label(chip, &"ChipLabel"))
	return out


## The mode chip: what isn't plain flat 2D ("SBS", "180 SBS", "360 TB", "FISHEYE", "DUAL 360"), or "". In the menus'
## language.
static func chip_text(m: VideoMode) -> String:
	var parts: Array[String] = []
	match m.projection:
		VideoMode.Proj.EQUIRECT_180:
			parts.append("180")
		VideoMode.Proj.EQUIRECT_360:
			parts.append("360")
		VideoMode.Proj.FISHEYE:
			parts.append(TranslationServer.translate("FISHEYE"))
		VideoMode.Proj.DUAL_FISHEYE:
			parts.append(TranslationServer.translate("DUAL 360"))
	match m.layout:
		VideoMode.Layout.SBS:
			parts.append(TranslationServer.translate("SBS"))
		VideoMode.Layout.TB:
			parts.append(TranslationServer.translate("TB"))
	return " ".join(parts)


static func _size_text(n: int) -> String:
	if n <= 0:
		return ""
	if n >= 1e9:
		return "%.1f GB" % (n / 1e9)
	return "%.0f MB" % (n / 1e6)


func _can_mark(row: Dictionary) -> bool:
	return row["kind"] in ["file", "watch", "favourite", "result"] and row.get("path", "") != "" and not row.get("is_dir", false)


func _history_mode(on: bool) -> void:
	_history_button.set_pressed_no_signal(on)
	_history_path = ""
	_reset_probe()
	_history_panel.visible = on
	if on:
		_in_corner.set_pressed_no_signal(false)
		_history_title.text = tr("Select a title to manage")
		_mark_watched.visible = false
		_mark_unwatched.visible = false
		_remove_continue.visible = false
		_manage_button.visible = false
		_next_button.visible = false
		_append_button.visible = false


func _select_history(row: Dictionary) -> void:
	_history_path = row["path"]
	_history_size = int(row.get("size", 0))
	_reset_probe()
	_history_title.text = row["text"]
	_next_button.visible = _queue() != null and app.current_path != _history_path
	_append_button.visible = _next_button.visible and not _history_path in app.playlist
	_manage_button.visible = Manage.supported(_history_path)
	_manage_button.text = tr("Edit Library details") if LibraryIndex.is_inside(_history_path) else tr("Add to Library")
	var entry: Dictionary = resume_data().entry_for(_history_path)
	_mark_unwatched.visible = app.settings.privacy == "" and bool(entry.get("watched", false))
	_mark_watched.visible = app.settings.privacy == "" and not _mark_unwatched.visible
	_remove_continue.visible = bool(row.get("resume", false)) or (float(entry.get("position", 0.0)) > 0.0
			and not entry.get("hidden", false))


func _reset_probe() -> void:
	_probe_id += 1
	_proposal = {}
	_move_button.visible = app.settings.privacy == "" and MovedMedia.local(_history_path)
	_move_button.disabled = false
	_move_button.text = tr("Check for moves")
	_move_note.visible = false


func _check_move() -> void:
	var path := _history_path
	if not MovedMedia.local(path) or _move_button.disabled:
		return
	if _proposal.get("state") in ["known", "changed"]:
		app.settings.set_value(MovedMedia.INDEX, _proposal.key, null)
		_reset_probe()
		_move_note.text = tr("Fingerprint forgotten. Watch history is unchanged.")
		_move_note.visible = true
		return
	_probe_id += 1
	var id := _probe_id
	var records := MovedMedia.snapshot(app.settings)
	_move_note.visible = true
	_move_note.text = tr("Checking the selected file…")
	_move_button.disabled = true
	var me: WeakRef = weakref(self)
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var result := MovedMedia.probe(path, records)
		var tab: Object = me.get_ref()
		if tab != null:
			tab.call_deferred("_move_checked", id, result), false, "check selected media"))


func _move_checked(id: int, result: Dictionary) -> void:
	_reap_tasks()
	if id != _probe_id or not is_inside_tree():
		return
	_move_button.disabled = false
	_move_note.visible = true
	var state: String = result.state
	if not _proposal.is_empty():
		if result != _proposal:
			state = "retry"
		elif state == "match":
			state = MovedMedia.apply(app, result)
		elif state in ["new", "copy"]:
			app.settings.set_value(MovedMedia.INDEX, result.key, result.record)
			state = "saved"
	_proposal = result
	match state:
		"known", "changed":
			_move_note.text = tr("This path already has a fingerprint.") if state == "known" else tr("The file has changed. Forget its old fingerprint before saving another.")
			_move_button.text = tr("Forget fingerprint")
		"new", "copy":
			_move_note.text = tr("Save a fingerprint before moving this file. Check again at the new path.") if state == "new" else tr("The original still exists. Saving this copy too will make future matches ambiguous.")
			_move_button.text = tr("Remember file")
		"match":
			var previous := str(result.previous)
			_move_note.text = tr("Restore history and file settings from %s?") % previous.get_file() \
					+ "\n" + previous.get_base_dir()
			_move_button.text = tr("Restore history")
		_:
			_move_button.visible = false
			_move_note.text = str({
				"ambiguous": tr("Several files match. Nothing was changed."),
				"conflict": tr("This file already has history or settings. Nothing was changed."),
				"playing": tr("Stop playback before restoring this file."),
				"bookmarks": tr("Could not copy bookmarks without risking existing marks."),
				"retry": tr("The match changed. Select the file again."),
				"saved": tr("Fingerprint saved. Check for moves after renaming or moving the file."),
				"restored": tr("History and file settings restored."),
			}.get(state, tr("Could not read the selected file.")))
			if state == "restored":
				_history_mode(false)
				app.ui.notify(tr("History and file settings restored."))


func _queue_selection(next: bool) -> void:
	var path := _history_path
	_history_mode(false)
	if path == "" or _queue() == null:
		return
	if next:
		_queue().play_next(path)
	else:
		_queue().append(path)
	app.ui.ui.show_toast(tr("Queued next: %s") % path.get_file() if next else tr("Queued: %s") % path.get_file())


func _change_history(action: String) -> void:
	var path := _history_path
	_history_mode(false)
	if path == "":
		return
	if action == "hide":
		resume_data().remove_from_continue(path)
	else:
		resume_data().mark_watched(path, action == "watched")


func _on_row_pressed(index: int) -> void:
	if index < 0 or index >= _rows.size() or _busy:
		return
	var row := _rows[index]
	var b: Button = row.get("button")
	if b != null:
		b.set_pressed_no_signal(row["kind"] == "file" and row["path"] == active_path)
	if _history_button.button_pressed and _can_mark(row):
		_select_history(row)
		return
	match row["kind"]:
		"watch":
			if row.has("sequence"):
				play_episode(row.path, row.sequence)
				return
			if row.path.begins_with(LibraryIndex.root().path_join(LibraryIndex.TV_SHOWS) + "/"):
				_resume_series(row.path)
				return
			file_selected.emit(row["path"])
			if row.get("resume", false) and app.current_path == row["path"]:
				app.features.resume.accept_current_opening()
		"room":
			app.ui.ui.edits.choose_room(row["path"])
		"dir", "up", "browse":
			open_folder(row["path"])
		"host":
			if _edit_hosts:
				_show_form(row["index"], NetworkHosts.hosts[row["index"]])
			else:
				open_folder(row["path"])
		"add":
			_show_form(-1, {})
		"file", "window":
			if _open_in_corner(row["path"]):
				return
			if not _series.is_empty():
				play_episode(row.path, _series, 0, false)
				return
			file_selected.emit(row["path"])
		"url":
			_show_url_form(WebPages.last_url, false)
		"page":
			if _edit_pages:
				_show_url_form(row["url"], true)
			else:
				WebPages.set_last_url(row["url"])
				file_selected.emit(row["path"])
		"stop":
			close_requested.emit()
		"browser_choice":
			# For the pages opened from now on; a page on show stays in the browser that opened it.
			BrowserChoice.next()
			_list_browser()
		"discover":
			start_discovery()
		"rediscover":
			_start_listing(MEDIA_SERVERS_FOLDER, true)
		"found":
			# Open it; "Add host" with the name filled in saves it (credentials, share).
			var h: Dictionary = row["host"]
			var target := str(h.get("name", "")) if str(h.get("name", "")) != "" else str(h.get("address", ""))
			_show_form(-1, {"host": target})
		"queued":
			if not _edit_queue:
				_queue().jump(int(row["index"]))
		"favourite":
			if _edit_favourites:
				_library().remove_favourite(row["path"])
				_refresh()
			elif bool(row.get("is_dir", false)):
				open_folder(row["path"])
			else:
				file_selected.emit(row["path"])
		"agent_pane":
			get_tree().current_scene.local_agents.open_agent(row["path"])
			_refresh()
		"agent_plain":
			get_tree().current_scene.local_agents.open_agent(row["path"], true)
			_refresh()
		"agent_install":
			get_tree().current_scene.local_agents.install_agent(row["path"])
		"agent_restart":
			get_tree().current_scene.local_agents.restart_agent(row["path"])
		"agent_restart_plain":
			get_tree().current_scene.local_agents.restart_agent(row["path"], true)
		"agent_hide":
			get_tree().current_scene.local_agents.hide_pane()
			_refresh()
		"agent_screen":
			get_tree().current_scene.local_agents.show_on_screen(row["path"])
		"android_app":
			_android().start_app(row["path"])
		"android_cancel":
			_android().cancel()
		"android_stop":
			_android().stop_app()
		"add_favourite":
			_library().add_favourite(active_path, active_title, false)
			_refresh()
		"result":
			if bool(row.get("is_dir", false)):
				open_folder(row["path"])
			else:
				file_selected.emit(row["path"])
		"query":
			_show_search_form()


func _show_library_form() -> void:
	var path := _history_path
	_history_mode(false)
	_set_list_visible(false)
	_library_form.open(app, path, _history_size)
	form_shown.emit(true)


func _show_form(index: int, entry: Dictionary) -> void:
	_set_list_visible(false)
	_form.visible = true
	_form.edit(index, entry)
	form_shown.emit(true)


func _show_url_form(url: String, saved_page: bool) -> void:
	_set_list_visible(false)
	_url_form.visible = true
	_url_form.edit(url, saved_page)
	form_shown.emit(true)


func _set_list_visible(on: bool) -> void:
	for c in get_children():
		if c is Control and c != _form and c != _url_form and c != _search_form and c != _library_form and c != _downloads and c != _saved_queues:
			(c as Control).visible = on and (_places_shown or not (c == _places_scroll or c == _places_rule))


func _hide_form(refresh := true) -> void:
	var was := is_form_open()
	_form.visible = false
	_url_form.visible = false
	_search_form.visible = false
	_library_form.visible = false
	_downloads.visible = false
	_saved_queues.visible = false
	_set_list_visible(true)
	if was:
		form_shown.emit(false)
	if refresh and current in [NETWORK_FOLDER, BROWSER_FOLDER, SEARCH_FOLDER]:
		_edit_hosts = false
		_edit_pages = false
		_edit_button.set_pressed_no_signal(false)
		_refresh()


## The host form's Save (and the files commands' host_add, host_edit): adds (index -1) or replaces a saved host. New
## credentials: the next listing logs in afresh. A renamed host loses its old credentials.
static func save_host(index: int, entry: Dictionary) -> void:
	var old_host := str(NetworkHosts.hosts[index]["host"]) if index >= 0 and index < NetworkHosts.hosts.size() else ""
	NetworkHosts.save_host(index, entry)
	var new_host := str(entry.get("host", "")).strip_edges().trim_prefix("smb://").trim_suffix("/")
	DirectoryLister.forget_host(old_host, old_host.to_lower() != new_host.to_lower())
	DirectoryLister.forget_host(new_host)


## The host form's Delete host (and host_remove): the host and its credentials go.
static func delete_host(index: int) -> void:
	if index >= 0 and index < NetworkHosts.hosts.size():
		DirectoryLister.forget_host(str(NetworkHosts.hosts[index]["host"]), true)
	NetworkHosts.remove_host(index)


## A command changed what a place lists (hosts, pages): the list follows if that place is on show.
func refresh_place(place: String) -> void:
	if current == place and not is_form_open():
		_refresh()


## The last local folder shown: the Search place walks it.
func last_local_folder() -> String:
	return _last_local


func get_url_form() -> UrlForm:
	return _url_form


func get_form() -> HostForm:
	return _form


## The row button whose text begins with `starts`, or null (tests, focus).
func row_button(starts: String) -> Button:
	for row in _rows:
		var b: Button = row.get("button")
		if b != null and str(b.get_meta("text")).strip_edges().begins_with(starts.strip_edges()):
			return b
	return null


## The rows' texts in order (tests).
func row_texts() -> Array[String]:
	var out: Array[String] = []
	for row in _rows:
		out.append(str(row["text"]))
	return out


func list_scroll() -> ScrollContainer:
	return _list_scroll


## The UI layer tells the browser what is on screen; the Browser place lists "Stop showing" for a window, and the
## playing file's row is marked.
func set_active(p: String, title: String) -> void:
	active_path = p
	active_title = title
	if is_form_open():
		return
	if current == BROWSER_FOLDER:
		_refresh()
		return
	for row in _rows:
		var b: Button = row.get("button")
		if b != null and row["kind"] == "file":
			b.set_pressed_no_signal(row["path"] == p)
			if row.get("library", false):
				if row.has("title_label"):
					(row["title_label"] as Label).theme_type_variation = &"AccentLabel" if row["path"] == p else &""
				continue
			var name_label := b.get_child(0).get_child(0) as Label
			name_label.theme_type_variation = &"AccentLabel" if row["path"] == p else &""


## The resume markers changed (a file was played): rebuild the rows of a local or share folder in place.
func refresh_markers() -> void:
	if _library_shown:
		_library_view.update_marks()
		return
	if current != BROWSER_FOLDER and current != NETWORK_FOLDER and not is_form_open() and not _busy:
		var scroll := _list_scroll.scroll_vertical
		if current in [HOME_FOLDER, PATTERNS_FOLDER]:
			_refresh()
		else:
			_rebuild_rows()
		_list_scroll.set_deferred("scroll_vertical", scroll)


func _rebuild_rows() -> void:
	var old := _rows.duplicate()
	var title := _path_label.text
	_clear(title)
	for row: Dictionary in old:
		var r := row.duplicate()
		r.erase("button")
		_add_row(str(r["text"]), r)
	if not _is_virtual(current):
		_recall_folder(current)
	listing_changed.emit()


## "In corner" armed and a video picked: it plays in the screen's corner (#87); the switch goes off. False otherwise
## (or for a file the corner can't show: it opens as usual).
func _open_in_corner(path: String) -> bool:
	if not _in_corner.button_pressed:
		return false
	_in_corner.set_pressed_no_signal(false)
	var pip: Node = _feature("pip")
	if pip == null or not pip.can_show(path):
		return false
	return bool(pip.open(path))


func _feature(feature_name: String) -> Node:
	return app.features.get(feature_name) if app != null and app.get("features") != null else null


func _android() -> Node:
	return app.get("android_apps") if app != null else null


func _queue() -> Node:
	return app.features.queue if app != null and app.get("features") != null else null


func _library() -> Node:
	return app.features.library if app != null and app.get("features") != null else null


## The Network place's "Find hosts": NetBIOS and mDNS for DISCOVERY_SECONDS (scripts/net/host_discovery.gd, #49).
func start_discovery() -> void:
	if _discovery != null:
		return
	_found.clear()
	_discovery = HostDiscovery.new()
	_discovery.name = "HostDiscovery"
	add_child(_discovery)
	_discovery.host_found.connect(func(h: Dictionary) -> void:
		for known in _found:
			if known.get("address") == h.get("address"):
				return
		_found.append(h)
		if current == NETWORK_FOLDER and not is_form_open():
			_refresh())
	_discovery.finished.connect(func(_hosts: Array) -> void:
		_discovery.queue_free()
		_discovery = null
		if current == NETWORK_FOLDER and not is_form_open():
			_refresh())
	if not _discovery.start(DISCOVERY_SECONDS):
		_discovery.queue_free()
		_discovery = null
	_refresh()


## In edit mode the label is the drag handle. The separate buttons also work with stick focus.
func _queue_controls(b: Button, i: int, total: int, playing: bool) -> void:
	var line := W.hbox()
	_list.remove_child(b)
	line.add_child(b)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.toggle_mode = false
	b.set_meta("queue_drag", true)
	b.set_drag_forwarding(func(_at: Vector2) -> Variant:
		var preview := W.label("")
		W.content(preview)
		preview.text = str(b.get_meta("text")).left(34)
		b.set_drag_preview(preview)
		return {"source": i, "list": _request},
		func(_at: Vector2, value: Variant) -> bool:
			return value is Dictionary and value.get("list") == _request and value.has("source"),
		func(_at: Vector2, value: Variant) -> void:
			_queue().move(value.source, i))
	var up := W.button("Up", func() -> void: _queue().move(i, i - 1))
	var down := W.button("Down", func() -> void: _queue().move(i, i + 1))
	var remove := W.button("Remove", func() -> void: _queue().remove(i))
	up.disabled = i == 0
	down.disabled = i == total - 1
	remove.disabled = playing
	line.add_child(up)
	line.add_child(down)
	line.add_child(remove)
	_list.add_child(line)


## A normal row jumps to that file.
func _list_queue() -> void:
	var q := _queue()
	_clear(tr("Drag to reorder") if _edit_queue else tr("Queue"))
	if q == null:
		return
	_shuffle.set_pressed_no_signal(bool(q.shuffle))
	_continuous.set_pressed_no_signal(bool(q.continuous))
	var g: Node = _feature("gapless")
	_gapless.visible = g != null
	if g != null:
		_gapless.set_pressed_no_signal(bool(g.enabled))
	# A fixed text (REPEAT_TEXTS): the button translates it.
	_repeat.text = str(REPEAT_TEXTS.get(str(q.repeat), "Repeat: %s" % str(q.repeat)))
	var items: Array = q.items()
	if items.is_empty():
		_add_row(tr("(nothing queued: open a file from a folder)"), {"kind": "none", "path": ""})
	for i in items.size():
		var it: Dictionary = items[i]
		var current_item := bool(it.get("current", false))
		var title := str(it.get("title", ""))
		if current_item:
			title = tr("Playing: %s") % title
		_add_row(title, {"kind": "queued", "path": it.get("path", ""), "index": i})
		if _edit_queue:
			_queue_controls(_rows.back().button, i, items.size(), current_item)
	listing_changed.emit()


## Favourites (#76): folders and files the user starred. "Favourite" on a folder's bar adds it; the playing file is
## added here.
func _list_favourites() -> void:
	var lib := _library()
	_clear(tr("Favourites: pick one to remove") if _edit_favourites else tr("Favourites"))
	if lib == null:
		return
	if active_path != "" and not lib.is_favourite(active_path) and not WindowVideoSource.is_window_path(active_path):
		_add_row(tr("+ Add the playing file"), {"kind": "add_favourite", "path": active_path})
	var favs: Array = lib.favourites()
	if favs.is_empty():
		_add_row(tr("(no favourites yet: open a folder and press Favourite)"), {"kind": "none", "path": ""})
	for f: Dictionary in favs:
		var is_dir := bool(f.get("is_dir", false))
		var title := str(f.get("title", "")) if str(f.get("title", "")) != "" else str(f.get("path", "")).get_file()
		title += "/" if is_dir else ""
		_add_row(tr("Remove: %s") % title if _edit_favourites else title,
				{"kind": "favourite", "path": f.get("path", ""), "is_dir": is_dir})
	listing_changed.emit()


## Search (#76): the query row opens the form; results from search_known at once, then the local Library and last folder.
func _list_search() -> void:
	_clear(tr("Search: %s") % _query if _query != "" else tr("Search"))
	_add_row(tr("Search: %s") % (_query if _query != "" else tr("type a name...")), {"kind": "query", "path": ""})
	var names := {"favourite": tr("Favourite"), "history": tr("History"), "queue": tr("Queue"),
			"folder": tr("Local folder"), "library": tr("Library")}
	var results := Search.combine(_search_results, _search_folder_results)
	for r: Dictionary in results:
		var origins := PackedStringArray()
		for source in r.sources:
			origins.append(names.get(source, source))
		var is_dir := bool(r.get("is_dir", false))
		_add_row("%s%s" % [str(r.get("title", str(r.path).get_file())), "/" if is_dir else ""],
				{"kind": "result", "path": r.path, "is_dir": is_dir, "origin": " · ".join(origins), "multiple_sources": origins.size() > 1})
	if _search_pending:
		_add_row(tr("Searching..."), {"kind": "none", "path": ""})
	elif _query != "" and results.is_empty():
		_add_row(tr("(nothing found yet)"), {"kind": "none", "path": ""})
	listing_changed.emit()


func _show_search_form() -> void:
	_set_list_visible(false)
	_search_form.visible = true
	_search_form.edit(_query)
	form_shown.emit(true)


func _run_search(q: String) -> void:
	_query = q
	var lib := _library()
	_search_results = lib.search_known(q) if lib != null else []
	_search_folder_results = []
	_search_pending = lib != null and q.strip_edges() != ""
	if lib != null:
		if not lib.folder_results.is_connected(_on_folder_results):
			lib.folder_results.connect(_on_folder_results)
		lib.search_folder(_last_local, q, true)
	if current == SEARCH_FOLDER:
		_refresh()


func _on_folder_results(q: String, results: Array) -> void:
	if q != _query:
		return
	_search_pending = false
	_search_folder_results = results
	if current == SEARCH_FOLDER and not is_form_open():
		_refresh()


## Opens the Search place with a query already run (the files commands' search).
func search_for(q: String) -> void:
	_run_search(q)
	open_folder(SEARCH_FOLDER)


func get_search_form() -> SearchForm:
	return _search_form
