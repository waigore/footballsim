class_name PlanRowStrip
extends Control

var _rows: Array = []
var _cards: Array = []
var _chips: Array = []
var _heads: Array = []
var _head_hovers: Array = []
var _head_hits: Array = []
var _hl_heads: Array = []
var _headlines: Array = []
var _notes: Array = []
var _suggests: Array = []
var _lead := 0.0
var _trail := 0.0


func _init() -> void:
	name = "Plan"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	_lead = LeaguePlanRows.list_lead(_plan_rows(items))
	_trail = LeaguePlanRows.chip_trail()
	var used := {"row": 0, "card": 0, "chip": 0, "head": 0, "note": 0, "suggest": 0,
		"headline": 0, "hl_head": 0}
	_head_hits.clear()
	for item in items:
		var kind := str(item.get("kind", ""))
		var rect: Rect2 = item["rect"]
		if _settle_headline(item, used):
			continue
		match kind:
			"league_head":
				var head_index := int(used["head"])
				var head := _head(head_index)
				used["head"] += 1
				head.position = rect.position
				head.size = rect.size
				head.visible = true
				var clickable := bool(item.get("clickable", false))
				LeagueHeadHover.place(self, _head_hovers, head_index, rect, clickable,
					_head_hits)
				var text := LeagueExtra.league_head_text(str(item.get("competition", "")),
					int(item.get("matchday", 1)), str(item.get("stage", "")))
				head.text = text + ("  ›" if clickable else "")
			"row":
				if bool(item.get("compact", false)):
					var card := _card(used["card"])
					used["card"] += 1
					card.position = rect.position
					card.size = rect.size
					card.visible = true
					card.set_ink("home", item.get("home_ink", UiTheme.color(&"text")) as Color)
					card.set_ink("away", item.get("away_ink", UiTheme.color(&"text")) as Color)
					card.show_result(item["fixture"], _lead, _trail,
						float(item.get("base_h", -1.0)))
					continue
				var row := _row(used["row"])
				used["row"] += 1
				row.position = rect.position
				var base_h := float(item.get("base_h", -1.0))
				row.size = Vector2(rect.size.x, base_h if base_h > 0.0 else rect.size.y)
				row.visible = true
				var fx: Dictionary = item["fixture"]
				row.set_ink("home", item.get("home_ink", UiTheme.color(&"text")) as Color)
				row.set_ink("away", item.get("away_ink", UiTheme.color(&"text")) as Color)
				row.show_fixture(fx, fx.get("events", []), false, _lead, _trail)
				row.size = rect.size
				_attach_row_tag(row, fx, base_h)
			"chip":
				if not (item.get("fixture") is Dictionary):
					_suggest_at(_suggest_box(used["suggest"]), rect, str(item.get("label", "")),
						int(item.get("text_size", 0)))
					used["suggest"] += 1
					continue
				var chip := _chip(used["chip"])
				used["chip"] += 1
				chip.position = rect.position
				chip.size = rect.size
				chip.visible = true
				chip.setup(int((item["fixture"] as Dictionary).get("watched", 0)) == 1,
					bool(item.get("followed", false)))
				if bool((item["fixture"] as Dictionary).get("live", false)):
					chip.text = "LIVE"
			"hint", "empty":
				_note_at(_note(used["note"]), rect, kind, str(item.get("label", "")))
				used["note"] += 1
	BoardPool.hide_tail(_rows, used["row"])
	BoardPool.hide_tail(_cards, used["card"])
	BoardPool.hide_tail(_chips, used["chip"])
	BoardPool.hide_tail(_heads, used["head"])
	for i in range(int(used["head"]), _head_hovers.size()):
		(_head_hovers[i] as Control).visible = false
	BoardPool.hide_tail(_hl_heads, used["hl_head"])
	BoardPool.hide_tail(_headlines, used["headline"])
	BoardPool.hide_tail(_notes, used["note"])
	BoardPool.hide_tail(_suggests, used["suggest"])


func _note_at(label: Label, rect: Rect2, kind: String, text: String) -> void:
	label.visible = true
	var px := 11 if kind == "hint" else 12
	label.add_theme_font_override("font", UiTheme.bold() if kind == "hint" else UiTheme.medium())
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	label.add_theme_color_override("font_color",
		UiTheme.color(&"dim") if kind == "hint" else UiTheme.color(&"soft"))
	WikiText.fill(label, text, Vector2(rect.position.x, rect.position.y + 14.0), rect.size.x)
	label.size = rect.size


func _plan_rows(items: Array) -> Array:
	var rows: Array = []
	for item in items:
		if str(item.get("kind", "")) != "row":
			continue
		var fx = item.get("fixture", {})
		if fx is Dictionary:
			rows.append(fx)
	return rows


func _gutter(items: Array) -> float:
	return LeaguePlanRows.gutter(_plan_rows(items))


func _suggest_at(panel: Panel, rect: Rect2, text: String, text_size: int = 0) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.color(&"panel_light")
	box.set_corner_radius_all(6)
	box.border_color = UiTheme.color(&"gold")
	box.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", box)
	var label := panel.get_node("Text") as Label
	if text_size <= 0:
		text_size = ChromeDensity.read_size(10)
		label.add_theme_font_size_override("font_size", text_size)
		WikiText.center(label, text, rect.size.x * 0.5,
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), 10))
		return
	text_size = ChromeDensity.read_size(text_size)
	label.add_theme_font_size_override("font_size", text_size)
	WikiText.center(label, text, rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), text_size))


func _suggest_box(index: int) -> Panel:
	while _suggests.size() <= index:
		var panel := Panel.new()
		panel.name = "Suggest" if _suggests.is_empty() else "Suggest%d" % _suggests.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = false
		var label := WikiText.label(panel, "Text", 10, true, UiTheme.color(&"gold"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_suggests.append(panel)
	return _suggests[index]


func _note(index: int) -> Label:
	while _notes.size() <= index:
		var label := WikiText.label(self, "Note%d" % _notes.size(), 11, true,
			UiTheme.color(&"dim"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_notes.append(label)
	return _notes[index] as Label


func _head(index: int) -> Label:
	while _heads.size() <= index:
		var head := Label.new()
		head.name = "Head%d" % _heads.size()
		head.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		head.clip_text = true
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_font_override("font", UiTheme.bold())
		head.add_theme_font_size_override("font_size", 10)
		head.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		add_child(head)
		_heads.append(head)
	return _heads[index]


func _attach_row_tag(row: PlanRow, fx: Dictionary, base_h: float) -> void:
	var tag := str(fx.get("storyline_tag", ""))
	var pill := row.get_node_or_null("StoryTag") as StoryPill
	if tag == "":
		if pill != null:
			pill.visible = false
		return
	if pill == null:
		pill = StoryPill.new()
		pill.name = "StoryTag"
		row.add_child(pill)
	pill.show_tag(tag)
	var bold := UiTheme.bold()
	var name_px := LeagueReportCompact.name_px()
	var baseline := 15.0
	if str(fx.get("status", "")) != "played":
		var line_h: float = base_h if base_h > 0.0 else row.size.y
		baseline = ChromeRhythm.row_baseline(line_h, bold, LeagueReportCompact.NAME_SIZE) \
			if line_h > 0.0 else 0.0
	var places := row.bands()
	pill.position = Vector2(float(places["home_x"]),
		baseline + ChromeRhythm.descent(bold, name_px) + 8.0)


func _settle_headline(item: Dictionary, used: Dictionary) -> bool:
	var kind := str(item.get("kind", ""))
	if kind != "headline_head" and kind != "headline" and kind != "headline_chip":
		return false
	var rect: Rect2 = item["rect"]
	if kind == "headline_head":
		var hl_head := _hl_head(used["hl_head"])
		used["hl_head"] += 1
		hl_head.position = rect.position
		hl_head.size = rect.size
		hl_head.visible = true
		hl_head.text = str(item.get("label", ""))
		return true
	if kind == "headline":
		var card := _headline(used["headline"])
		used["headline"] += 1
		card.position = rect.position
		card.size = rect.size
		card.visible = true
		card.show_entry(item["entry"], bool(item.get("hub", false)),
			item.get("home_ink", UiTheme.color(&"text")) as Color,
			item.get("away_ink", UiTheme.color(&"text")) as Color,
			bool(item.get("touch", false)))
		return true
	var hchip := _chip(used["chip"])
	used["chip"] += 1
	hchip.position = rect.position
	hchip.size = rect.size
	hchip.visible = true
	var hfx: Dictionary = item["fixture"]
	hchip.setup(int(hfx.get("watched", 0)) == 1, false)
	if bool(hfx.get("live", false)):
		hchip.text = "LIVE"
	return true


func _hl_head(index: int) -> Label:
	while _hl_heads.size() <= index:
		var head := Label.new()
		head.name = "HlHead%d" % _hl_heads.size()
		head.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		head.clip_text = true
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_font_override("font", UiTheme.bold())
		head.add_theme_font_size_override("font_size", 10)
		head.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		add_child(head)
		_hl_heads.append(head)
	return _hl_heads[index]


func _headline(index: int) -> HeadlineCard:
	while _headlines.size() <= index:
		var card := HeadlineCard.new()
		card.name = "Headline%d" % _headlines.size()
		add_child(card)
		_headlines.append(card)
	return _headlines[index] as HeadlineCard


func _row(index: int) -> PlanRow:
	while _rows.size() <= index:
		var row := PlanRow.new()
		row.name = "Row%d" % _rows.size()
		add_child(row)
		_rows.append(row)
	return _rows[index]


func _card(index: int) -> PlanCompactCard:
	while _cards.size() <= index:
		var card := PlanCompactCard.new()
		card.name = "Card%d" % _cards.size()
		add_child(card)
		_cards.append(card)
	return _cards[index] as PlanCompactCard


func _chip(index: int) -> PlanChip:
	while _chips.size() <= index:
		var chip := PlanChip.new()
		chip.name = "Chip%d" % _chips.size()
		add_child(chip)
		_chips.append(chip)
	return _chips[index]


func set_mouse(p: Vector2) -> void:
	for chip in _chips:
		var node := chip as PlanChip
		node.set_hover(node.visible and Rect2(node.position, node.size).has_point(p))
	LeagueHeadHover.move(_head_hits, p)


func name_zones() -> Array:
	var out: Array = []
	for row in _rows:
		var node := row as PlanRow
		if not node.visible:
			continue
		for zone in node.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + node.position, rect.size)})
	for row in _cards:
		var node := row as PlanCompactCard
		if not node.visible:
			continue
		for zone in node.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + node.position, rect.size)})
	for row in _headlines:
		var card := row as HeadlineCard
		if not card.visible:
			continue
		for zone in card.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + card.position, rect.size)})
	return out
