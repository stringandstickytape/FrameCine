extends Node

## One scroll container can display many sections or folders. Wait for the new
## content to be laid out before applying a saved offset. Stale requests expire.
const SECTION := "scroll_positions"
const LIMIT := 64
var _scroll: ScrollContainer
var _settings: RefCounted
var _key := ""
var _context := ""
var _pending := 0


func bind(scroll: ScrollContainer, settings: RefCounted) -> void:
	_settings = settings
	_scroll = scroll
	# Keep the scroll container's public children limited to its content.
	scroll.add_child(self, false, Node.INTERNAL_MODE_BACK)
	scroll.get_v_scroll_bar().value_changed.connect(_moved)


func reset() -> void:
	_context = ""
	_key = ""
	_pending = 0


func recall(context: String) -> void:
	if _context == context:
		return
	_context = context
	_key = context.sha256_text()
	_pending = 3
	_scroll.scroll_vertical = 0
	set_process(true)


func _process(_delta: float) -> void:
	if _pending == 0:
		set_process(false)
		return
	if not _scroll.is_visible_in_tree():
		return
	_pending -= 1
	if _pending == 0:
		var offset: Variant = _settings.get_value(SECTION, _key, 0)
		if offset is int and offset > 0:
			_scroll.scroll_vertical = mini(offset, 10000000)
		set_process(false)


func _moved(value: float) -> void:
	if _key == "" or not _scroll.is_visible_in_tree():
		return
	# A settings search or a user can scroll before layout has settled.
	if _pending != 0:
		if value <= 0.0:
			return
		_pending = 0
	if value > 0.0 and not _settings.has_value(SECTION, _key):
		var keys: PackedStringArray = _settings.get_keys(SECTION)
		if keys.size() >= LIMIT:
			_settings.set_value(SECTION, keys[0], null)
	_settings.set_value(SECTION, _key, roundi(value) if value > 0.0 else null)
