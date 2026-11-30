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
				_head_subs[heads - 1].text = line
				_head_at(heads - 1, rect)
			"tie":
				var card := _tie(ties)
				ties += 1
				card.position = rect.position
				card.size = rect.size
				card.show_tie(item["tie"] as Dictionary)
			"chip":
				var chip := _chip(chips)
				chips += 1
				chip.position = rect.position
				chip.size = rect.size
				chip.show_text(str(item.get("label", "")))
	_hide_from(_notes, notes)
	_hide_from(_bands, bands)
	_hide_from(_rules, bands)
	_hide_from(_heads, heads)
	_hide_from(_head_subs, heads)
	_hide_from(_head_rules, heads)
	_hide_from(_ties, ties)
	_hide_from(_chips, chips)


func _band_at(index: int, rect: Rect2, px: int, rule: bool) -> void:
	var label := _bands[index] as Label
	label.position = Vector2(rect.position.x, rect.position.y + 13.0 - _ascent(label, px))
	label.size = Vector2(maxf(rect.size.x, 0.0), float(px) * 1.4)
	var line := _rules[index] as ColorRect
	line.visible = rule
	line.position = Vector2(rect.position.x, rect.end.y - 4.0)
	line.size = Vector2(rect.size.x, 1.0)


func _head_at(index: int, rect: Rect2) -> void:
	var name_label := _heads[index] as Label
	name_label.position = Vector2(rect.position.x, rect.position.y + 12.0 - _ascent(name_label, HEAD_SIZE))
	name_label.size = Vector2(maxf(rect.size.x, 0.0), float(HEAD_SIZE) * 1.4)
	var sub := _head_subs[index] as Label
	sub.position = Vector2(rect.position.x, rect.position.y + 24.0 - _ascent(sub, HEAD_SUB_SIZE))
	sub.size = Vector2(maxf(rect.size.x, 0.0), float(HEAD_SUB_SIZE) * 1.4)
	var rule := _head_rules[index] as ColorRect
	rule.position = Vector2(rect.position.x, rect.position.y + 30.0)
	rule.size = Vector2(rect.size.x, 1.0)


func _note_at(label: Label, rect: Rect2, px: int) -> void:
	label.position = Vector2(rect.position.x, rect.position.y + 14.0 - _ascent(label, px))
	label.size = Vector2(maxf(rect.size.x, 0.0), float(px) * 1.4)


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _note(index: int) -> Label:
	while _notes.size() <= index:
		var label := _label("Note%d" % _notes.size(), NOTE_SIZE, false)
		label.add_theme_color_override("font_color", UiTheme.color(&"soft"))
		add_child(label)
		_notes.append(label)
	return _notes[index] as Label


func _band(index: int) -> Label:
	while _bands.size() <= index:
		var label := _label("Band%d" % _bands.size(), BAND_SIZE, true)
		add_child(label)
		_bands.append(label)
		var rule := _rule("BandRule%d" % _rules.size())
		_rules.append(rule)
	return _bands[index] as Label


func _head(index: int) -> Label:
	while _heads.size() <= index:
		var label := _label("Head%d" % _heads.size(), HEAD_SIZE, true)
		label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		add_child(label)
		_heads.append(label)
		var sub := _label("HeadSub%d" % _head_subs.size(), HEAD_SUB_SIZE, false)
		sub.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		add_child(sub)
		_head_subs.append(sub)
		_head_rules.append(_rule("HeadRule%d" % _head_rules.size()))
	return _heads[index] as Label


func _rule(node_name: String) -> ColorRect:
	var line := ColorRect.new()
	line.name = node_name
	line.color = UiTheme.color(&"border")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	return line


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
