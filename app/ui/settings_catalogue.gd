extends RefCounted

## Rebuilt on demand from the real controls, including cards detached from the tablet.
## English source keys stay stable across menu language changes. Never index the user's media.

const W := preload("res://ui/pane_widgets.gd")
const ALIASES := {
	"Dialogue boost": ["Dialogue", "Dialog", "Voices"], # i18n
	"Sharpen": ["Sharpness"], # i18n
	"Sleep timer": ["Sleep"], # i18n
	"Battery": ["Power"], # i18n
	"Size": ["Screen size"], # i18n
}


static func entries(pane: Node) -> Dictionary:
	var out := {}
	for index in range(1, pane.tabs.size()):
		if index == pane.Tab.QUICK:
			continue
		var box: VBoxContainer = pane.tabs[index].box
		var cards := W.cards(box)
		if not cards.is_empty():
			for card: Control in cards:
				var section := W.card_section(card)
				_add(out, pane, index, section, section, card.get_child(0), [], true)
				_walk(out, pane, index, section, card.get_child(0), true)
		else:
			var section := W.GENERAL
			for child: Control in box.get_children():
				var title := W.section_title(child)
				if title != "":
					section = title
					_add(out, pane, index, section, section, child, [], true)
				_walk(out, pane, index, section, child, true)
	return out


static func _walk(out: Dictionary, pane: Node, index: int, section: String, c: Control, shown: bool) -> void:
	shown = shown and c.visible
	if c.has_meta("setting"):
		var title := str(c.get_meta("setting"))
		if title != "":
			_add(out, pane, index, section, title, c, c.get_meta("terms", []), false, shown)
		return
	if c.has_meta("choice_names"):
		var parent := c.get_parent()
		var title := section
		if parent is HBoxContainer and parent.get_child(0) is Label:
			title = parent.get_child(0).text
		elif section not in ["Speed", "Sleep timer"]:
			# An unlabelled group does not get to replace the entry for its whole section.
			return
		_add(out, pane, index, section, title, c, [], false, shown)
		return
	if c is Container:
		for child in c.get_children():
			if child is Control:
				_walk(out, pane, index, section, child, shown)


static func _add(out: Dictionary, pane: Node, tab: int, section: String, title: String, control: Control,
		terms: Array, heading := false, shown := true) -> void:
	var key := str(pane.TAB_NAMES[tab]) + "/" + section + "/" + title
	if control.has_meta("room_setting"):
		key += "/" + str(pane.app.env_id) + "/" + str(control.get_meta("room_setting"))
	if out.has(key) and not out[key]["heading"]:
		return
	var words := [title]
	words.append_array(ALIASES.get(title, []))
	words.append_array(terms)
	out[key] = {"id": key, "tab": tab, "section": section, "title": title, "control": control,
			"heading": heading, "shown": shown and control.visible, "words": words}


static func _normal(text: String) -> String:
	return text.strip_edges().to_lower().rstrip(" .?!,。！？，")


static func search(pane: Node, query: String) -> Array[Dictionary]:
	var q := _normal(query)
	var found: Array[Dictionary] = []
	if q == "":
		return found
	for e: Dictionary in entries(pane).values():
		var rank := 0
		for word: String in e["words"]:
			for form in [word, TranslationServer.translate(word)]:
				var s := _normal(form)
				if s == q:
					rank = 4
				elif s.begins_with(q):
					rank = maxi(rank, 2)
				elif s.contains(q):
					rank = maxi(rank, 1)
		if e["title"] == "Environment sound" and q in ["rain", _normal(TranslationServer.translate("Rain"))]:
			# A room with an actual Rain option wins. Else explain how to hear the room.
			rank = maxi(rank, 3)
		if rank > 0:
			e["rank"] = rank
			found.append(e)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rank"] > b["rank"])
	return found
