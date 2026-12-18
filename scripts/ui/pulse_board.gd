class_name PulseBoard
extends Control


var _card_layer: Control = null
var _notes: Array = []
var _chips: Array = []
var _buttons: Array = []
var _cards: Array = []


func _init() -> void:
	name = "PulseBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_card_layer = Control.new()
	_card_layer.name = "Cards"
	_card_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_card_layer)


func settle(items: Array) -> void:
	_card_layer.size = size
	var notes := 0
	var chips := 0
	var buttons := 0
	var cards := 0
	for raw in items:
		var item: Dictionary = raw
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"pulse_chip":
				var chip := _pill(_chips, chips, "Chip")
				chips += 1
				chip.position = rect.position
				chip.size = rect.size
				chip.show_pill(str(item.get("label", "")), bool(item.get("selected", false)),
					bool(item.get("touch", false)))
				chip.visible = true
			"pulse_button":
				var button := _pill(_buttons, buttons, "Button")
				buttons += 1
				button.position = rect.position
				button.size = rect.size
				button.show_pill(str(item.get("label", "")),
					bool(item.get("selected", false)), bool(item.get("touch", false)))
				button.visible = true
			"pulse_card":
				var card := _card(cards)
				cards += 1
				card.position = rect.position
				card.visible = true
				card.show_arc(item["arc"] as Dictionary, rect.size.x,
					bool(item.get("touch", false)))
			"note":
				var note := _note(notes)
				notes += 1
				note.position = rect.position
				note.size = rect.size
				note.text = str(item.get("label", ""))
				note.visible = true
	BoardPool.hide_tail(_notes, notes)
	BoardPool.hide_tail(_chips, chips)
	BoardPool.hide_tail(_buttons, buttons)
	BoardPool.hide_tail(_cards, cards)


func _pill(pool: Array, index: int, prefix: String) -> PulsePill:
	while pool.size() <= index:
		var pill := PulsePill.new()
		pill.name = "%s%d" % [prefix, pool.size()]
		add_child(pill)
		pool.append(pill)
	return pool[index] as PulsePill


func _note(index: int) -> Label:
	while _notes.size() <= index:
		var label := WikiText.label(self, "Note%d" % _notes.size(), 10, false,
			UiTheme.color(&"soft"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_notes.append(label)
	return _notes[index] as Label


func _card(index: int) -> PulseArcCard:
	while _cards.size() <= index:
		var card := PulseArcCard.new()
		card.name = "Card%d" % _cards.size()
		_card_layer.add_child(card)
		_cards.append(card)
	return _cards[index] as PulseArcCard
