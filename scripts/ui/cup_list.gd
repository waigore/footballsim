class_name CupList
extends Control

const NOTE_SIZE := &"meta"


var _note: Label = null
var _cards: Array = []
var _chips: Array = []
var _captions: Array = []


func _init() -> void:
	name = "Cups"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_note = WikiText.label(self, "Note", NOTE_SIZE, false, UiTheme.color(&"soft"))


func settle(items: Array) -> void:
	var cards := 0
	var chips := 0
	var captions := 0
	var noted := false
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"note":
				noted = true
				_note.text = str(item.get("label", ""))
				var note_y: float = rect.position.y + 14.0 - WikiText.ascent(_note, NOTE_SIZE)
				_note.position = Vector2(rect.position.x, note_y)
				_note.size = Vector2(maxf(rect.size.x, 0.0),
					float(UiTypography.size(NOTE_SIZE)) * 1.4)
			"caption":
				var caption := _caption(captions)
				captions += 1
				caption.visible = true
				caption.text = str(item.get("label", ""))
				caption.position = Vector2(rect.position.x,
					rect.position.y + 12.0 - WikiText.ascent(caption, &"caption"))
				caption.size = Vector2(maxf(rect.size.x, 0.0),
					float(UiTypography.size(&"caption")) * 1.4)
			"cup_card":
				var card := _card(cards)
				cards += 1
				card.visible = true
				card.position = rect.position
				card.size = rect.size
				card.show_cup(item["cup"] as Dictionary,
					item.get("club", {}) as Dictionary)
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
	BoardPool.hide_tail(_captions, captions)


func _caption(index: int) -> Label:
	return WikiNodePool.borrow(_captions, self, "Caption", index, func() -> Control:
		var label := WikiText.new_label(&"caption", true, UiTheme.color(&"gold"))
		label.add_theme_font_override("font", UiTheme.bold())
		return label) as Label


func _card(index: int) -> CupCard:
	return WikiNodePool.borrow(_cards, self, "Card", index,
		func() -> Control: return CupCard.new()) as CupCard


func _chip(index: int) -> ChipPill:
	return WikiNodePool.borrow(_chips, self, "Chip", index,
		func() -> Control: return ChipPill.new()) as ChipPill
