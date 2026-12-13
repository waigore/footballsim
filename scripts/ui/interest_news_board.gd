class_name InterestNewsBoard
extends Control


const NOTE_SIZE := 12


var _note: Label = null
var _cards: Array = []
var _chips: Array = []


func _init() -> void:
	name = "InterestNews"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_note = WikiText.label(self, "Note", NOTE_SIZE, false, UiTheme.color(&"soft"))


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
				_note.position = Vector2(rect.position.x,
					rect.position.y + 14.0 - WikiText.ascent(_note, NOTE_SIZE))
				_note.size = Vector2(maxf(rect.size.x, 0.0), float(NOTE_SIZE) * 1.4)
			"interest_card":
				var card := _card(cards)
				cards += 1
				card.visible = true
				card.position = rect.position
				card.size = rect.size
				card.show_event(item["event"] as Dictionary)
			"chip":
				var chip := _chip(chips)
				chips += 1
				chip.visible = true
				chip.position = rect.position
				chip.size = rect.size
				chip.show_text(str(item.get("label", "")))
	_note.visible = noted
	BoardPool.hide_tail(_cards, cards)
	BoardPool.hide_tail(_chips, chips)


func _card(index: int) -> InterestNewsCard:
	while _cards.size() <= index:
		var card := InterestNewsCard.new()
		card.name = "Card%d" % _cards.size()
		add_child(card)
		_cards.append(card)
	return _cards[index] as InterestNewsCard


func _chip(index: int) -> ChipPill:
	while _chips.size() <= index:
		var chip := ChipPill.new()
		chip.name = "Chip%d" % _chips.size()
		add_child(chip)
		_chips.append(chip)
	return _chips[index] as ChipPill
