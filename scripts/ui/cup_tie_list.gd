class_name CupTieList
extends Control

const NOTE_SIZE := 11
const FIELD_SIZE := 10
const BAND_SIZE := 10
const HEAD_SIZE := 10
const HEAD_SUB_SIZE := 9


var _notes: Array = []
var _bands: Array = []
var _rules: Array = []
var _heads: Array = []
var _head_subs: Array = []
var _head_rules: Array = []
var _ties: Array = []
var _chips: Array = []


func _init() -> void:
	name = "CupRounds"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var notes := 0
	var bands := 0
	var heads := 0
	var ties := 0
	var chips := 0
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"note":
				var note := _note(notes)
				notes += 1
				note.text = str(item.get("label", ""))
				_note_at(note, rect, NOTE_SIZE)
			"field":
				var field := _band(bands)
				bands += 1
				field.text = str(item.get("label", ""))
				field.add_theme_color_override("font_color", UiTheme.color(&"gold"))
				_band_at(bands - 1, rect, FIELD_SIZE, false)
			"round":
				var band := _band(bands)
				bands += 1
				var row: Dictionary = item["round"]
				band.text = LeagueCupSheet.round_caption(row)
				band.add_theme_color_override("font_color",
					UiTheme.color(&"gold") if bool(row.get("selected", false))
					else UiTheme.color(&"dim"))
				_band_at(bands - 1, rect, BAND_SIZE, true)
			"col_head", "round_head":
				var head := _head(heads)
				heads += 1
				var round_row: Dictionary = item["round"]
				head.text = str(round_row.get("name", ""))
				var line: String = FixtureCalendar.day_label(str(round_row.get("date", "")))
				var count := int(round_row.get("count", 0))
				if count > 0:
					line += "  ·  %d TIES" % count
				var venue := str(round_row.get("venue", ""))
				if venue != "":
					line += "  ·  NEUTRAL %s" % venue.get_slice(",", 0).to_upper()
				_head_subs[heads - 1].text = line
				_head_at(heads - 1, rect)
			"tie":
				var card := _tie(ties)
				ties += 1
				card.visible = true
				card.position = rect.position
				card.size = rect.size
				card.show_tie(item["tie"] as Dictionary)
			"chip":
				var chip := _chip(chips)
				chips += 1
				chip.visible = true
				chip.position = rect.position
				chip.size = rect.size
				chip.show_text(str(item.get("label", "")))
	BoardPool.hide_tail(_notes, notes)
	BoardPool.hide_tail(_bands, bands)
	BoardPool.hide_tail(_rules, bands)
	BoardPool.hide_tail(_heads, heads)
	BoardPool.hide_tail(_head_subs, heads)
	BoardPool.hide_tail(_head_rules, heads)
	BoardPool.hide_tail(_ties, ties)
	BoardPool.hide_tail(_chips, chips)


func name_zones() -> Array:
	var out: Array = []
	for card in _ties:
		var node := card as CupTieCard
		if not node.visible:
			continue
		for zone in node.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + node.position, rect.size)})
	return out


func _band_at(index: int, rect: Rect2, px: int, rule: bool) -> void:
	var label := _bands[index] as Label
	label.visible = true
	label.position = Vector2(rect.position.x, rect.position.y + 13.0 - WikiText.ascent(label, px))
	label.size = Vector2(maxf(rect.size.x, 0.0), float(px) * 1.4)
	var line := _rules[index] as ColorRect
	line.visible = rule
	line.position = Vector2(rect.position.x, rect.end.y - 4.0)
	line.size = Vector2(rect.size.x, 1.0)


func _head_at(index: int, rect: Rect2) -> void:
	var name_label := _heads[index] as Label
	name_label.visible = true
	name_label.position = Vector2(rect.position.x,
		rect.position.y + 12.0 - WikiText.ascent(name_label, HEAD_SIZE))
	name_label.size = Vector2(maxf(rect.size.x, 0.0), float(HEAD_SIZE) * 1.4)
	var sub := _head_subs[index] as Label
	sub.visible = true
	sub.position = Vector2(rect.position.x, rect.position.y + 24.0 - WikiText.ascent(sub, HEAD_SUB_SIZE))
	sub.size = Vector2(maxf(rect.size.x, 0.0), float(HEAD_SUB_SIZE) * 1.4)
	var rule := _head_rules[index] as ColorRect
	rule.visible = true
	rule.position = Vector2(rect.position.x, rect.position.y + 30.0)
	rule.size = Vector2(rect.size.x, 1.0)


func _note_at(label: Label, rect: Rect2, px: int) -> void:
	label.visible = true
	label.position = Vector2(rect.position.x, rect.position.y + 14.0 - WikiText.ascent(label, px))
	label.size = Vector2(maxf(rect.size.x, 0.0), float(px) * 1.4)


func _note(index: int) -> Label:
	while _notes.size() <= index:
		var label := WikiText.label(self, "Note%d" % _notes.size(), NOTE_SIZE, false,
			UiTheme.color(&"soft"))
		_notes.append(label)
	return _notes[index] as Label


func _band(index: int) -> Label:
	while _bands.size() <= index:
		var label := WikiText.new_label(BAND_SIZE, true, Color.WHITE)
		label.name = "Band%d" % _bands.size()
		add_child(label)
		_bands.append(label)
		BoardPool.rule(_rules, self, _rules.size(), "BandRule", UiTheme.color(&"border"))
	return _bands[index] as Label


func _head(index: int) -> Label:
	while _heads.size() <= index:
		var label := WikiText.label(self, "Head%d" % _heads.size(), HEAD_SIZE, true,
			UiTheme.color(&"gold"))
		_heads.append(label)
		var sub := WikiText.label(self, "HeadSub%d" % _head_subs.size(), HEAD_SUB_SIZE, false,
			UiTheme.color(&"dim"))
		_head_subs.append(sub)
		BoardPool.rule(_head_rules, self, _head_rules.size(), "HeadRule",
			UiTheme.color(&"border"))
	return _heads[index] as Label


func _tie(index: int) -> CupTieCard:
	while _ties.size() <= index:
		var card := CupTieCard.new()
		card.name = "Tie%d" % _ties.size()
		add_child(card)
		_ties.append(card)
	return _ties[index] as CupTieCard


func _chip(index: int) -> ChipPill:
	while _chips.size() <= index:
		var chip := ChipPill.new()
		chip.name = "Chip%d" % _chips.size()
		add_child(chip)
		_chips.append(chip)
	return _chips[index] as ChipPill
