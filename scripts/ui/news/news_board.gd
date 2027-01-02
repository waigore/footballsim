class_name NewsBoard
extends MarketBoard


var names := InterestNames.new()

var _heroes: Array = []
var _chips: Array = []
var _paras: Array = []


func name_zones() -> Array:
	return names.zones


func settle(items: Array, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	var used := {"row": 0, "label": 0, "door": 0, "field": 0, "hero": 0, "chip": 0, "para": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		match kind:
			"caption", "note", "title":
				_chrome_text(_label(used["label"]), rect, kind, item)
				used["label"] += 1
			"button":
				_button(_door(used["door"]), rect, item)
				used["door"] += 1
			"field":
				_field_item(_field(used["field"]), rect, item)
				used["field"] += 1
			"chip":
				_chip_item(_chip(used["chip"]), rect, item)
				used["chip"] += 1
			"news_hero", "news_card", "news_reader":
				_hero_item(_hero(used["hero"]), rect, item)
				used["hero"] += 1
			"news_title", "news_deck", "news_para":
				_para_item(_para(used["para"]), rect, kind, item)
				used["para"] += 1
			"news_row", "news_fact", "news_stage":
				NewsBoardRows.paint(_row(used["row"]), rect, kind, item)
				used["row"] += 1
	BoardPool.hide_tail(_labels, used["label"])
	BoardPool.hide_tail(_rows, used["row"])
	BoardPool.hide_tail(_doors, used["door"])
	_hide_fields(used["field"])
	BoardPool.hide_tail(_heroes, used["hero"])
	BoardPool.hide_tail(_chips, used["chip"])
	BoardPool.hide_tail(_paras, used["para"])


func _hide_fields(count: int) -> void:
	for i in range(count, _fields.size()):
		var panel: Panel = (_fields[i] as Dictionary)["panel"] as Panel
		panel.visible = false


func _label(index: int) -> Label:
	return WikiNodePool.borrow(_labels, self, "Text", index, func() -> Control:
		return WikiText.new_label(&"caption", false, UiTheme.color(&"dim"))) as Label


func _field(index: int) -> Dictionary:
	while _fields.size() <= index:
		var panel := Panel.new()
		panel.name = "Field%d" % _fields.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var value: Label = WikiText.label(panel, "Value", &"meta", false, UiTheme.color(&"text"))
		value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_fields.append({"panel": panel, "value": value})
	return _fields[index] as Dictionary


func _door(index: int) -> Panel:
	return WikiNodePool.borrow(_doors, self, "Door", index, func() -> Control:
		var door := Panel.new()
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label: Label = WikiText.label(door, "Text", &"body", false, UiTheme.color(&"text"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return door) as Panel


func _hero(index: int) -> NewsHeroCard:
	return WikiNodePool.borrow(_heroes, self, "Hero", index,
		func() -> Control: return NewsHeroCard.new()) as NewsHeroCard


func _chip(index: int) -> ChipPill:
	return WikiNodePool.borrow(_chips, self, "Chip", index,
		func() -> Control: return ChipPill.new()) as ChipPill


func _para(index: int) -> Label:
	return WikiNodePool.borrow(_paras, self, "Para", index, func() -> Control:
		var label := WikiText.new_label(&"meta", false, UiTheme.color(&"text"))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.clip_text = false
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return label) as Label


func _chrome_text(label: Label, rect: Rect2, kind: String, item: Dictionary) -> void:
	label.visible = true
	var role := &"caption"
	var ink: Color = UiTheme.color(&"dim")
	if kind == "note":
		ink = UiTheme.color(&"soft")
	elif kind == "title":
		role = &"label"
		ink = UiTheme.color(&"gold")
	WikiText.style(label, role, false, ink)
	var font: Font = label.get_theme_font("font")
	var baseline: float = ChromeRhythm.row_baseline(rect.size.y, font, role)
	var text := str(item.get("label", ""))
	if str(item.get("align", "")) == "right":
		WikiText.right(label, text, rect.end.x, rect.position.y + baseline)
		return
	WikiText.fill(label, text, Vector2(rect.position.x, rect.position.y + baseline), rect.size.x)


func _button(door: Panel, rect: Rect2, item: Dictionary) -> void:
	door.position = rect.position
	door.size = rect.size
	door.visible = true
	var disabled := bool(item.get("disabled", false))
	var primary := bool(item.get("primary", false)) and not disabled
	var fill: Color = UiTheme.color(&"panel_light")
	var edge := Color(0, 0, 0, 0)
	var width := 0
	var ink: Color = UiTheme.color(&"text")
	if disabled:
		fill = UiTheme.color(&"panel")
		edge = UiTheme.color(&"border")
		width = 1
		ink = Color(UiTheme.color(&"dim"), 0.55)
	elif primary:
		fill = UiTheme.color(&"gold")
		edge = Color(UiTheme.color(&"gold"), 0.85)
		width = 1
		ink = UiTheme.color(&"ink")
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(7)
	if width > 0:
		box.border_color = edge
		box.set_border_width_all(width)
	door.add_theme_stylebox_override("panel", box)
	var label: Label = door.get_node("Text") as Label
	label.visible = true
	var role := &"body"
	if disabled:
		role = &"caption"
	elif primary:
		role = &"lead"
	WikiText.style(label, role, true, ink)
	label.position = Vector2.ZERO
	label.size = rect.size
	label.text = str(item.get("label", ""))


func _field_item(field: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = field["panel"] as Panel
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	BoardPool.at(panel, Rect2(Vector2.ZERO, rect.size), UiTheme.color(&"panel"), 6,
		UiTheme.color(&"gold"))
	var value := str(item.get("value", ""))
	var label: Label = field["value"] as Label
	label.visible = true
	var ink: Color = UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim")
	WikiText.style(label, &"meta", false, ink)
	var px: int = label.get_theme_font_size("font_size")
	label.position = Vector2(12.0, rect.size.y * 0.5 - float(px) * 0.9)
	label.size = Vector2(maxf(rect.size.x - 24.0, 0.0), float(px) * 1.4)
	label.text = value if value != "" else str(item.get("hint", ""))


func _hero_item(card: NewsHeroCard, rect: Rect2, item: Dictionary) -> void:
	card.visible = true
	card.position = rect.position
	card.size = rect.size
	card.show_article(
		item.get("article", {}) as Dictionary,
		item.get("facts", {}) as Dictionary,
		item.get("copy", {}) as Dictionary,
		str(item.get("variant", "card")),
		str(item.get("currency", "")),
		bool(item.get("unread", false)),
		bool(item.get("touch", false)))
	for zone in card.name_zones():
		var local: Rect2 = zone["rect"] as Rect2
		names.add_entity(Rect2(card.position + local.position, local.size),
			str(zone.get("id", "")), str(zone.get("kind", InterestNames.CLUB)))


func _chip_item(chip: ChipPill, rect: Rect2, item: Dictionary) -> void:
	chip.visible = true
	chip.position = rect.position
	chip.size = rect.size
	chip.show_text(str(item.get("label", "")))
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(5)
	box.set_border_width_all(1)
	box.content_margin_left = 0.0
	box.content_margin_right = 0.0
	box.content_margin_top = 0.0
	box.content_margin_bottom = 0.0
	if bool(item.get("selected", false)):
		box.bg_color = UiTheme.color(&"gold")
		box.border_color = UiTheme.color(&"gold")
		chip.label.add_theme_color_override("font_color", UiTheme.color(&"ink"))
	else:
		box.bg_color = UiTheme.color(&"panel_light")
		box.border_color = UiTheme.color(&"border")
		chip.label.add_theme_color_override("font_color", UiTheme.color(&"text"))
	chip.add_theme_stylebox_override("panel", box)


func _para_item(label: Label, rect: Rect2, kind: String, item: Dictionary) -> void:
	label.visible = true
	label.position = rect.position
	label.size = rect.size
	var role := StringName(item.get("role", &"meta"))
	var ink: Color = UiTheme.color(&"text")
	if kind == "news_deck":
		ink = UiTheme.color(&"soft")
	WikiText.style(label, role, false, ink)
	label.text = str(item.get("text", ""))
