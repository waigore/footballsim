class_name ResultEventList
extends Control

const NOTE_SIZE := 11


var _cards: Array = []
var _note: Label = null


func _init() -> void:
	name = "Results"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_note = Label.new()
	_note.name = "Note"
	_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_note.clip_text = true
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_theme_font_override("font", UiTheme.medium())
	_note.add_theme_font_size_override("font_size", NOTE_SIZE)
	_note.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_note)
	_note.visible = false


func settle(items: Array, fixture: Dictionary = {}, rooms: Array = []) -> void:
	var cards := 0
	var noted := false
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"event":
				var card := _card(cards)
				cards += 1
				card.position = rect.position
				card.size = rect.size
				card.visible = true
				card.show_result(fixture, [item.get("event", {})], rooms)
				var clip: Dictionary = item.get("clip", {})
				card.set_commentary(str(clip.get("commentary", "")),
					Vector2(rect.position.x + 14.0, rect.position.y + 32.0))
			"fixture":
				var card := _card(cards)
				cards += 1
				card.position = rect.position
				card.size = rect.size
				card.visible = true
				var fx: Dictionary = item["fixture"]
				if bool(item.get("played", false)):
					card.show_result(fx, fx.get("events", []), rooms)
				else:
					card.show_fixture(fx)
			"note":
				noted = true
				_note.text = str(item.get("label", ""))
				_note.position = Vector2(rect.position.x, rect.position.y + 14.0 - _ascent())
				_note.size = Vector2(maxf(rect.size.x, 0.0), float(NOTE_SIZE) * 1.4)
	_note.visible = noted
	_hide_from(_cards, cards)


func name_zones() -> Array:
	var out: Array = []
	for card in _cards:
		var node := card as ResultCard
		if not node.visible:
			continue
		for zone in node.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + node.position, rect.size)})
	return out


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _ascent() -> float:
	var font: Font = _note.get_theme_font("font")
	return font.get_ascent(NOTE_SIZE) if font != null else float(NOTE_SIZE)


func _card(index: int) -> ResultCard:
	while _cards.size() <= index:
		var card := ResultCard.new()
		card.name = "Card%d" % _cards.size()
		add_child(card)
		_cards.append(card)
	return _cards[index] as ResultCard