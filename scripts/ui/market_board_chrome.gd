class_name MarketBoardChrome
extends RefCounted


static func text_at(label: Label, rect: Rect2, kind: String, item: Dictionary,
		note_size: Variant = &"caption", flag_index: int = 0) -> void:
	var role: StringName = &"caption"
	if note_size is StringName or note_size is String:
		role = StringName(note_size)
	var ink: Color = UiTheme.color(&"dim")
	if kind == "caption":
		role = &"caption"
		ink = UiTheme.color(&"dim")
	elif kind == "title":
		role = &"subhead"
		ink = UiTheme.color(&"gold")
	var font: Font = UiTypography.font(role)
	WikiText.style(label, role, false, ink)
	label.add_theme_color_override("font_color", ink)
	label.visible = true
	var wrapped := bool(item.get("wrap", false)) and kind == "note"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrapped \
		else TextServer.AUTOWRAP_OFF
	label.clip_text = not wrapped
	if wrapped:
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var px: float = float(UiTypography.size(role))
	var base: float = maxf(16.0 if kind == "title" else 14.0, ChromeRhythm.ascent(font, role))
	var text := str(item.get("label", ""))
	if str(item.get("align", "")) == "right":
		EntityLabel.flag_at(label.get_parent(), flag_index, Vector2.ZERO, px, null)
		WikiText.right(label, text, rect.position.x + rect.size.x, rect.position.y + base)
		return
	var flag: Texture2D = item.get("flag", null) as Texture2D
	var lead := 0.0
	if kind == "title":
		lead = EntityLabel.heading_flag_at(label.get_parent(), flag_index,
			rect.position.x, rect.position.y + base, font, px, flag)
	else:
		lead = EntityLabel.flag_at(label.get_parent(), flag_index,
			Vector2(rect.position.x, rect.position.y + base - px * 1.15), px, flag)
	if wrapped:
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.position = Vector2(rect.position.x + lead, rect.position.y)
		label.size = Vector2(maxf(rect.size.x - lead, 0.0), rect.size.y)
		label.text = text
		return
	WikiText.fill(label, text, Vector2(rect.position.x + lead, rect.position.y + base),
		maxf(rect.size.x - lead, 0.0))


static func door_at(door: Panel, rect: Rect2, item: Dictionary) -> void:
	door.position = rect.position
	door.size = rect.size
	door.visible = true
	var primary := bool(item.get("primary", false)) and not bool(item.get("disabled", false))
	var enabled := not bool(item.get("disabled", false))
	var fill: Color = UiTheme.color(&"panel_light")
	var edge: Color = Color(0, 0, 0, 0)
	var width := 0
	var ink: Color = UiTheme.color(&"text")
	if not enabled:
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
	var label := door.get_node("Text") as Label
	var role: StringName = &"lead" if primary else &"meta"
	label.visible = true
	UiTypography.apply(label, role)
	label.add_theme_color_override("font_color", ink)
	var font: Font = UiTypography.font(role)
	WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), font, role, rect),
		rect.size.x * 0.5, ChromeRhythm.row_baseline(rect.size.y, font, role))


static func field_at(field: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = field["panel"]
	BoardPool.at(panel, rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"gold"))
	var value := str(item.get("value", ""))
	var label: Label = field["value"]
	var ink: Color = UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim")
	var role: StringName = &"meta"
	WikiText.style(label, role, true, ink)
	var baseline: float = ChromeRhythm.row_baseline(rect.size.y,
		UiTypography.font(role), role)
	WikiText.fill(label, value if value != "" else str(item.get("hint", "")),
		Vector2(12.0, baseline), maxf(rect.size.x - 24.0, 0.0))


static func card_at(card: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = card["panel"]
	var lead := bool(item.get("lead", false))
	var picked := bool(item.get("selected", false))
	var live := bool(item.get("live", true))
	var fill: Color = UiTheme.color(&"panel_light")
	var edge: Color = UiTheme.color(&"border")
	var width := 0
	if lead:
		fill = UiTheme.color(&"gold").darkened(0.74)
	if picked and live:
		width = 2
	elif lead:
		width = 1
	if width > 0:
		edge = UiTheme.color(&"gold")
	if not live:
		fill = UiTheme.color(&"panel")
	BoardPool.at(panel, rect, fill, 9, edge, width)
	var icon: TextureRect = card["icon"]
	var tex: Texture2D = item.get("flag", null) as Texture2D
	var name_font: Font = UiTypography.font(MarketBoardLayout.NAME_SIZE)
	var value_font: Font = UiTypography.font(MarketBoardLayout.VALUE_SIZE)
	var note_font: Font = UiTypography.font(MarketBoardLayout.NOTE_SIZE)
	var mark_lead := BoardPool.mark_lead(card, item, rect, MarketBoardLayout.PAD_X, picked)
	var note_text := str(item.get("note", ""))
	var rationale_text := str(item.get("rationale", ""))
	var layout := _card_lines(rect, name_font, mark_lead, note_text, rationale_text)
	var lines: Array = layout["lines"]
	var name_top: float = float(lines[0]) \
		- ChromeRhythm.ascent(name_font, MarketBoardLayout.NAME_SIZE)
	var box := EntityLabel.flag_box(clampf(float(
		UiTypography.size(MarketBoardLayout.NAME_SIZE)), 10.0,
		MarketBoardLayout.FLAG_CAP))
	icon.texture = tex
	icon.position = Vector2(MarketBoardLayout.PAD_X + mark_lead,
		name_top + (ChromeRhythm.box_h(name_font, MarketBoardLayout.NAME_SIZE) - box.y) * 0.5)
	icon.size = box
	icon.visible = tex != null
	var ink: Color = UiTheme.color(&"text") if live else UiTheme.color(&"dim")
	var value_ink: Color = UiTheme.color(&"gold") if live else UiTheme.color(&"dim")
	var gap: float = box.x + ChromeRhythm.CLEAR if tex != null else 0.0
	var name_x := MarketBoardLayout.PAD_X + mark_lead + gap
	var value := str(item.get("value", ""))
	var value_w: float = UiChrome.text_width(value_font, value, MarketBoardLayout.VALUE_SIZE)
	var fee_gap: float = MarketBoardLayout.FEE_GAP if value != "" else 0.0
	var name_room: float = maxf(rect.size.x - name_x - value_w \
		- MarketBoardLayout.PAD_X - fee_gap, 0.0)
	var name: Label = card["name"]
	WikiText.style(name, MarketBoardLayout.NAME_SIZE, true, ink)
	WikiText.fill(name, ChromeRhythm.fit(str(item.get("name", "")), name_font,
		MarketBoardLayout.NAME_SIZE, name_room),
		Vector2(name_x, float(lines[0])), name_room)
	var value_label: Label = card["value"]
	WikiText.style(value_label, MarketBoardLayout.VALUE_SIZE, true, value_ink)
	WikiText.right(value_label, value, rect.size.x - MarketBoardLayout.PAD_X, float(lines[0]))
	var body_x := MarketBoardLayout.PAD_X + mark_lead
	var body_room := maxf(rect.size.x - MarketBoardLayout.PAD_X * 2.0 - mark_lead, 0.0)
	_paint_card_note(card, note_font, note_text, body_x, float(lines[1]), body_room,
		float(layout["note_box"]), lead)
	value_label.visible = value != ""
	_paint_card_rationale(card, rect, note_font, mark_lead, rationale_text, lines,
		float(layout["box"]))


static func _paint_card_note(card: Dictionary, note_font: Font, text: String, x: float,
		baseline: float, room: float, note_box: float, lead: bool) -> void:
	var note: Label = card["note"]
	note.visible = text != ""
	if text == "":
		return
	var note_ink: Color = UiTheme.color(&"gold") if lead else UiTheme.color(&"dim")
	WikiText.style(note, MarketBoardLayout.NOTE_SIZE, true, note_ink)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.clip_text = false
	note.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	note.position = Vector2(x,
		baseline - ChromeRhythm.ascent(note_font, MarketBoardLayout.NOTE_SIZE))
	note.size = Vector2(room, note_box)
	note.text = text


static func _card_lines(rect: Rect2, name_font: Font, mark_lead: float, note_text: String,
		rationale_text: String) -> Dictionary:
	var note_font: Font = UiTypography.font(MarketBoardLayout.NOTE_SIZE)
	var name_box := ChromeRhythm.box_h(name_font, MarketBoardLayout.NAME_SIZE)
	var note_box := ChromeRhythm.box_h(note_font, MarketBoardLayout.NOTE_SIZE)
	var room := maxf(rect.size.x - MarketBoardLayout.PAD_X * 2.0 - mark_lead, 1.0)
	var note_lines := maxi(WikiWrap.lines(note_font, note_text,
		UiTypography.size(MarketBoardLayout.NOTE_SIZE), room), 1)
	var note_total := float(note_lines) * note_box
	var rationale_total := 0.0
	if rationale_text != "":
		rationale_total = float(WikiWrap.lines(note_font, rationale_text,
			UiTypography.size(&"caption"), room)) * ChromeRhythm.box_h(note_font,
			UiTypography.size(&"caption"))
	var span := name_box + ChromeRhythm.CLEAR + note_total
	if rationale_text != "":
		span += ChromeRhythm.CLEAR + rationale_total
	var top := maxf((rect.size.y - span) * 0.5, MarketBoardLayout.PAD_Y)
	var ascent_name := ChromeRhythm.ascent(name_font, MarketBoardLayout.NAME_SIZE)
	var ascent_note := ChromeRhythm.ascent(note_font, MarketBoardLayout.NOTE_SIZE)
	var lines: Array = [top + ascent_name,
		top + name_box + ChromeRhythm.CLEAR + ascent_note]
	if rationale_text != "":
		lines.append(top + name_box + ChromeRhythm.CLEAR + note_total + ChromeRhythm.CLEAR
			+ ascent_note)
	return {"box": rationale_total, "note_box": note_total, "lines": lines}


static func _paint_card_rationale(card: Dictionary, rect: Rect2, note_font: Font,
		mark_lead: float, text: String, lines: Array, box: float) -> void:
	var rationale: Label = card["rationale"]
	rationale.visible = text != ""
	if text == "":
		return
	WikiText.style(rationale, &"caption", true, UiTheme.color(&"soft"))
	rationale.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rationale.clip_text = false
	rationale.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	rationale.position = Vector2(MarketBoardLayout.PAD_X + mark_lead,
		float(lines[2]) - ChromeRhythm.ascent(note_font, MarketBoardLayout.NOTE_SIZE))
	rationale.size = Vector2(maxf(rect.size.x - MarketBoardLayout.PAD_X * 2.0 - mark_lead, 0.0),
		box)
	rationale.text = text


static func make_card(parent: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "Card%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.name = "Flag"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(icon)
	var mark := BoardPool.make_mark(panel)
	var name := WikiText.label(panel, "Name", MarketBoardLayout.NAME_SIZE, true,
		UiTheme.color(&"text"))
	var value := WikiText.label(panel, "Value", MarketBoardLayout.VALUE_SIZE, true,
		UiTheme.color(&"gold"))
	var note := WikiText.label(panel, "Note", MarketBoardLayout.NOTE_SIZE, true,
		UiTheme.color(&"dim"))
	var rationale := WikiText.label(panel, "Rationale", MarketBoardLayout.NOTE_SIZE, true,
		UiTheme.color(&"soft"))
	rationale.visible = false
	parent.add_child(panel)
	return {"panel": panel, "icon": icon, "mark": mark, "name": name, "value": value,
		"note": note, "rationale": rationale}


static func make_field(parent: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "Field%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var value := WikiText.label(panel, "Value", &"meta", true, UiTheme.color(&"text"))
	value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	parent.add_child(panel)
	return {"panel": panel, "value": value}
