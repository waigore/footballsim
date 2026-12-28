class_name LeagueEuropeBody
extends Control


const NOTE_SIZE := 12
const TEXT_INSET := 16.0

var _cards: Array = []
var _captions: Array = []
var _chips: Array = []
var _notes: Array = []

var strip := PlanRowStrip.new()


func _init() -> void:
	name = "EuropeBody"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(strip)


func settle(items: Array, vp: Vector2) -> void:
	var used := {"card": 0, "caption": 0, "chip": 0, "note": 0}
	var plan: Array = []
	for item in items:
		var kind := str(item.get("kind", ""))
		var rect: Rect2 = item["rect"]
		match kind:
			"row", "league_head", "chip":
				plan.append(item)
			"europe_card":
				var card: EuropeCard = _card(used["card"])
				used["card"] += 1
				card.show_card(rect, item["card"])
			"caption":
				var cap: SectionCaption = _caption(used["caption"])
				used["caption"] += 1
				var box := Rect2(rect.position + Vector2(TEXT_INSET, 0.0),
					Vector2(maxf(rect.size.x - TEXT_INSET, 0.0), rect.size.y))
				cap.show_caption(box, str(item.get("label", "")))
			"draw_chip":
				var chip: AccentChip = _chip(used["chip"])
				used["chip"] += 1
				chip.show_chip(rect, "RUN THE DRAW  ·  " + str(item.get("label", "")))
			"note":
				var note: Label = _note(used["note"])
				used["note"] += 1
				note.text = str(item.get("label", ""))
				note.position = rect.position + Vector2(TEXT_INSET, 0.0)
				note.size = Vector2(maxf(rect.size.x - TEXT_INSET, 0.0),
					float(NOTE_SIZE) * 1.4)
				note.visible = true
	BoardPool.hide_tail(_cards, used["card"])
	BoardPool.hide_tail(_captions, used["caption"])
	BoardPool.hide_tail(_chips, used["chip"])
	BoardPool.hide_tail(_notes, used["note"])
	strip.position = Vector2.ZERO
	strip.size = Vector2(vp.x, maxf(size.y, vp.y))
	strip.settle(plan)


func name_zones() -> Array:
	return strip.name_zones()


func _card(index: int) -> EuropeCard:
	while _cards.size() <= index:
		var card := EuropeCard.new()
		card.name = "Card%d" % _cards.size()
		add_child(card)
		_cards.append(card)
	var out: EuropeCard = _cards[index]
	return out


func _caption(index: int) -> SectionCaption:
	while _captions.size() <= index:
		var cap := SectionCaption.new()
		cap.name = "Caption%d" % _captions.size()
		add_child(cap)
		_captions.append(cap)
	var out: SectionCaption = _captions[index]
	return out


func _chip(index: int) -> AccentChip:
	while _chips.size() <= index:
		var chip := AccentChip.new()
		chip.name = "Chip%d" % _chips.size()
		add_child(chip)
		_chips.append(chip)
	var out: AccentChip = _chips[index]
	return out


func _note(index: int) -> Label:
	while _notes.size() <= index:
		var note := Label.new()
		note.name = "Note%d" % _notes.size()
		note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		note.clip_text = true
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.add_theme_font_override("font", UiTheme.medium())
		note.add_theme_font_size_override("font_size", ChromeDensity.read_size(NOTE_SIZE))
		note.add_theme_color_override("font_color", UiTheme.color(&"soft"))
		add_child(note)
		_notes.append(note)
	var out: Label = _notes[index]
	return out
