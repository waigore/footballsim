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
		if HeadlinePool.settle(item, used, self, _hl_heads, _headlines, "HlHead"):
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
				if bool(item.get("fast", false)):
					text += "  [FAST]"
				head.text = text + ("  ›" if clickable else "")
				_style_head(head)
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
				_place_chip(used, rect, item["fixture"] as Dictionary,
					bool(item.get("followed", false)))
			"headline_chip":
				_place_chip(used, rect, item["fixture"] as Dictionary, false)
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
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.position = rect.position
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
		text_size = UiTypography.size(&"caption")
	else:
		text_size = ChromeDensity.read_size(text_size)
	label.add_theme_font_size_override("font_size", text_size)
	var font := label.get_theme_font("font")
	var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x \
		if font != null else 0.0
	var baseline := ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), text_size)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.position = Vector2(rect.size.x * 0.5 - text_w * 0.5,
		baseline - ChromeRhythm.ascent(UiTheme.bold(), text_size))
	label.size = Vector2(text_w, ChromeRhythm.box_h(UiTheme.bold(), text_size))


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
	return WikiNodePool.borrow(_notes, self, "Note", index, func() -> Control:
		var label := WikiText.new_label(11, true, UiTheme.color(&"dim"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return label) as Label


func _head(index: int) -> Label:
	return WikiNodePool.borrow(_heads, self, "Head", index, func() -> Control:
		var head := Label.new()
		head.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		head.clip_text = true
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_font_override("font", UiTheme.bold())
		head.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		return head) as Label


func _style_head(head: Label) -> void:
	head.add_theme_font_override("font", UiTheme.bold())
	head.add_theme_font_size_override("font_size", UiTypography.size(LeaguePlanSheet.HEAD_SIZE))
	head.add_theme_color_override("font_color", UiTheme.color(&"gold"))


func _attach_row_tag(row: PlanRow, fx: Dictionary, base_h: float) -> void:
	var tag := str(fx.get("storyline_tag", ""))
	var auto := LeaguePlanSheet.auto_tag(fx)
	var pill := _pill(row, "StoryTag", tag)
	var auto_pill := _pill(row, "AutoTag", auto)
	if pill == null and auto_pill == null:
		var stale := row.get_node_or_null("StoryCue") as StoryCue
		if stale != null:
			stale.hide_cue()
		return
	var name_font := UiTypography.font(PlanRow.NAME_SIZE)
	var played := str(fx.get("status", "")) == "played"
	var line_h: float = base_h if base_h > 0.0 else row.size.y
	if played:
		line_h = minf(line_h, LeagueBlock.BASE)
	var y := StoryCue.subline_y(base_h, line_h, played, name_font, PlanRow.NAME_SIZE)
	var places := row.bands()
	var x := float(places["home_x"])
	var last_end := x
	if pill != null:
		pill.position = Vector2(x, y)
		last_end = x + StoryPill.width_for(tag)
		x = last_end + 6.0
	if auto_pill != null:
		auto_pill.position = Vector2(x, y)
		last_end = x + StoryPill.width_for(auto)
	x = last_end + StoryCue.GAP
	var right := row.size.x - LeagueReportCompact.NAME_INSET
	StoryCue.show_on(row, fx, x, y, right)


func _pill(row: PlanRow, node_name: String, tag: String) -> StoryPill:
	var pill := row.get_node_or_null(node_name) as StoryPill
	if tag == "":
		if pill != null:
			pill.visible = false
		return null
	if pill == null:
		pill = StoryPill.new()
		pill.name = node_name
		row.add_child(pill)
	pill.show_tag(tag)
	return pill


func _row(index: int) -> PlanRow:
	return WikiNodePool.borrow(_rows, self, "Row", index,
		func() -> Control: return PlanRow.new()) as PlanRow


func _card(index: int) -> PlanCompactCard:
	return WikiNodePool.borrow(_cards, self, "Card", index,
		func() -> Control: return PlanCompactCard.new()) as PlanCompactCard


func _place_chip(used: Dictionary, rect: Rect2, fixture: Dictionary, followed: bool) -> void:
	var chip := _chip(int(used["chip"]))
	used["chip"] = int(used["chip"]) + 1
	chip.position = rect.position
	chip.size = rect.size
	chip.visible = true
	chip.setup(int(fixture.get("watched", 0)) == 1, followed)
	if bool(fixture.get("live", false)):
		chip.text = "LIVE"


func _chip(index: int) -> PlanChip:
	return WikiNodePool.borrow(_chips, self, "Chip", index,
		func() -> Control: return PlanChip.new()) as PlanChip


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
	out.append_array(HeadlinePool.name_zones(_headlines))
	return out
