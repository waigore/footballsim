class_name CupList
extends Control

const NOTE_SIZE := 12
const CHIP_SIZE := 9


var _note: Label = null
var _cards: Array = []
var _chips: Array = []
var _chip_labels: Array = []


func _init() -> void:
	name = "Cups"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_note = _label("Note", NOTE_SIZE, false)
	_note.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_note)


func settle(items: Array) -> void:
	var cards := 0
	var chips := 0
	var noted := false
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"note":
				noted = true
				_note.text = str(item.get("label", ""))
				var note_y: float = rect.position.y + 14.0 - _ascent(_note, NOTE_SIZE)
				_note.position = Vector2(rect.position.x, note_y)
				_note.size = Vector2(maxf(rect.size.x, 0.0), float(NOTE_SIZE) * 1.4)
			"cup_card":
				var card := _card(cards)
				cards += 1
				card.visible = true
				card.position = rect.position
				card.size = rect.size
				card.show_cup(item["cup"] as Dictionary)
			"chip":
				var chip := _chip(chips)
				chips += 1
				chip.visible = true
				chip.position = rect.position
				chip.size = rect.size
				var chip_text := _chip_labels[chips - 1] as Label
				chip_text.text = str(item.get("label", ""))
				chip_text.position = Vector2.ZERO
				chip_text.size = rect.size
	_note.visible = noted
	_hide_from(_cards, cards)
	_hide_from(_chips, chips)


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _card(index: int) -> CupCard:
	while _cards.size() <= index:
		var card := CupCard.new()
		card.name = "Card%d" % _cards.size()
		add_child(card)
		_cards.append(card)
	return _cards[index] as CupCard


func _chip(index: int) -> Panel:
	while _chips.size() <= index:
		var chip := Panel.new()
		chip.name = "Chip%d" % _chips.size()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = UiTheme.color(&"gold").darkened(0.15)
		box.border_color = UiTheme.color(&"gold")
		box.set_border_width_all(1)
		box.set_corner_radius_all(5)
		box.content_margin_left = 0.0
		box.content_margin_right = 0.0
		box.content_margin_top = 0.0
		box.content_margin_bottom = 0.0
		chip.add_theme_stylebox_override("panel", box)
		add_child(chip)
		var label := _label("ChipText%d" % _chips.size(), CHIP_SIZE, true)
		label.add_theme_color_override("font_color", UiTheme.color(&"ink"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.add_child(label)
		_chips.append(chip)
		_chip_labels.append(label)
	return _chips[index] as Panel


func _ascent(label: Label, px: int) -> float:
	var font: Font = label.get_theme_font("font")
	return font.get_ascent(px) if font != null else float(px)


func _label(node_name: String, px: int, bold: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	label.add_theme_font_size_override("font_size", px)
	return label
