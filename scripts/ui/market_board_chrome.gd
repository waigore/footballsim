class_name MarketBoardChrome
extends RefCounted


const PAD_X := 14.0
const PAD_Y := 8.0
const NAME_SIZE := 13
const VALUE_SIZE := 15
const NOTE_SIZE := 9


static func card_height(min_h: float, touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.stack_pitch(min_h, PAD_Y, UiTheme.bold(), NAME_SIZE,
		NOTE_SIZE), touch)


static func text_at(label: Label, rect: Rect2, kind: String, item: Dictionary,
		note_size: int) -> void:
	var px := note_size
	var ink: Color = UiTheme.color(&"soft")
	var bold := false
	if kind == "caption":
		px = 10
		ink = UiTheme.color(&"dim")
		bold = true
	elif kind == "title":
		px = 16
		ink = UiTheme.color(&"gold")
		bold = true
	var font: Font = UiTheme.bold() if bold else UiTheme.medium()
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	label.add_theme_color_override("font_color", ink)
	label.visible = true
	var base: float = ChromeRhythm.row_baseline(rect.size.y, font, px)
	var text := str(item.get("label", ""))
	if str(item.get("align", "")) == "right":
		WikiText.right(label, text, rect.position.x + rect.size.x, rect.position.y + base)
		return
	var flag: Texture2D = item.get("flag", null) as Texture2D
	var lead: float = EntityLabel.flag_at(label.get_parent(), 0,
		Vector2(rect.position.x, rect.position.y + base - float(px) * 1.15), float(px), flag)
	EntityLabel.settle_flags(label.get_parent(), 1 if flag != null else 0)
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
	label.visible = true
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(15 if primary else 12))
	label.add_theme_color_override("font_color", ink)
	WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
		15 if primary else 12, rect), rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), 15 if primary else 12))


static func field_at(field: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = field["panel"]
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), 6, UiTheme.color(&"gold")))
	var value := str(item.get("value", ""))
	var label: Label = field["value"]
	var ink: Color = UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim")
	var px: int = ChromeDensity.read_size(12)
	WikiText.style(label, px, true, ink)
	var baseline: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), 12)
	WikiText.fill(label, value if value != "" else str(item.get("hint", "")),
		Vector2(12.0, baseline), maxf(rect.size.x - 24.0, 0.0))


static func card_at(card: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = card["panel"]
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var lead := bool(item.get("lead", false))
	var picked := bool(item.get("selected", false))
	var live := bool(item.get("live", true))
	var fill: Color = UiTheme.color(&"panel_light")
	var edge: Color = UiTheme.color(&"border")
	var width := 0
	if lead:
		fill = UiTheme.color(&"gold").darkened(0.74)
	if lead or picked:
		edge = UiTheme.color(&"gold")
		width = 1
	if not live:
		fill = UiTheme.color(&"panel")
	panel.add_theme_stylebox_override("panel", BoardPool.plate(fill, 9, edge, width))
	var icon: TextureRect = card["icon"]
	var tex: Texture2D = item.get("flag", null) as Texture2D
	var h: float = clampf(rect.size.y * 0.3, 10.0, 18.0)
	var box := EntityLabel.flag_box(h)
	icon.texture = tex
	icon.position = Vector2(PAD_X, 13.0)
	icon.size = box
	icon.visible = tex != null
	var ink: Color = UiTheme.color(&"text") if live else UiTheme.color(&"dim")
	var value_ink: Color = UiTheme.color(&"gold") if live else UiTheme.color(&"dim")
	var bold := UiTheme.bold()
	var lines: Array = ChromeRhythm.stack_baselines(rect.size.y, PAD_Y, bold, NAME_SIZE, NOTE_SIZE)
	var gap := 0.0
	if tex != null:
		gap = box.x + 8.0
	var name_x := PAD_X + gap
	var value := str(item.get("value", ""))
	var value_w: float = UiChrome.text_width(bold, value, VALUE_SIZE)
	var name: Label = card["name"]
	WikiText.style(name, ChromeDensity.read_size(NAME_SIZE), true, ink)
	var name_room: float = maxf(rect.size.x - name_x - value_w - PAD_X - 12.0, 0.0)
	WikiText.fill(name, ChromeRhythm.fit(str(item.get("name", "")), bold, NAME_SIZE, name_room),
		Vector2(name_x, float(lines[0])), name_room)
	var value_label: Label = card["value"]
	WikiText.style(value_label, ChromeDensity.read_size(VALUE_SIZE), true, value_ink)
	WikiText.right(value_label, value, rect.size.x - PAD_X, float(lines[0]))
	var note: Label = card["note"]
	var note_ink: Color = UiTheme.color(&"gold") if lead else UiTheme.color(&"dim")
	WikiText.style(note, ChromeDensity.read_size(NOTE_SIZE), true, note_ink)
	var note_room: float = maxf(rect.size.x - name_x - PAD_X, 0.0)
	WikiText.fill(note, ChromeRhythm.fit(str(item.get("note", "")), bold, NOTE_SIZE, note_room),
		Vector2(name_x, float(lines[1])), note_room)
	value_label.visible = value != ""
	note.visible = str(item.get("note", "")) != ""


# gd-tools: no cover start
static func outcome_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel_light"), 9, UiTheme.color(&"border")))
	var sold := bool(item.get("sold", false))
	var route: Rect2 = item.get("route_rect", rect)
	var metrics: Rect2 = item.get("metrics_rect", rect)
	route.position -= rect.position
	metrics.position -= rect.position
	var seller_flag := panel.get_node("SellerFlag") as TextureRect
	var buyer_flag := panel.get_node("BuyerFlag") as TextureRect
	var seller := panel.get_node("Seller") as Label
	var buyer := panel.get_node("Buyer") as Label
	var arrow := panel.get_node("Arrow") as Label
	var band := panel.get_node("Metrics") as Label
	var delta := panel.get_node("Delta") as Label
	var body := panel.get_node("Body") as Label
	var box := EntityLabel.flag_box(16.0)
	var baseline := route.position.y + route.size.y * 0.5 + 5.0
	var seller_tex: Texture2D = item.get("seller_flag", null) as Texture2D
	var buyer_tex: Texture2D = item.get("buyer_flag", null) as Texture2D
	var buyer_name := str(item.get("buyer_name", ""))
	var metrics_text := str(item.get("metrics", ""))
	var delta_text := str(item.get("delta", ""))
	seller.visible = sold
	buyer.visible = sold
	arrow.visible = sold
	band.visible = sold and metrics_text != ""
	delta.visible = sold and delta_text != ""
	body.visible = not sold
	seller_flag.visible = sold and seller_tex != null
	buyer_flag.visible = sold and buyer_tex != null
	if sold:
		seller_flag.texture = seller_tex
		seller_flag.size = box
		seller_flag.position = Vector2(route.position.x,
			route.position.y + (route.size.y - box.y) * 0.5)
		var name_x := route.position.x + (box.x + 6.0 if seller_tex != null else 0.0)
		WikiText.style(seller, 13, true, UiTheme.color(&"text"))
		WikiText.fill(seller, str(item.get("seller_name", "")), Vector2(name_x, baseline),
			maxf(route.size.x * 0.5 - (name_x - route.position.x), 0.0))
		var buyer_w := UiChrome.text_width(UiTheme.bold(), buyer_name, 13)
		buyer_flag.texture = buyer_tex
		buyer_flag.size = box
		buyer_flag.position = Vector2(route.end.x - buyer_w - box.x - (6.0 if buyer_tex != null else 0.0),
			route.position.y + (route.size.y - box.y) * 0.5)
		WikiText.style(buyer, 13, true, UiTheme.color(&"gold"))
		WikiText.right(buyer, buyer_name, route.end.x, baseline)
		WikiText.style(arrow, 13, true, UiTheme.color(&"dim"))
		WikiText.center(arrow, "→", route.position.x + route.size.x * 0.5, baseline)
		WikiText.style(band, 12, true, UiTheme.color(&"text"))
		WikiText.fill(band, metrics_text, Vector2(metrics.position.x, metrics.position.y + 18.0),
			metrics.size.x)
		WikiText.style(delta, 12, true, UiTheme.color(&"gold"))
		WikiText.right(delta, delta_text, metrics.end.x, metrics.position.y + 18.0)
	if not sold:
		WikiText.style(body, ChromeDensity.read_size(12), false, UiTheme.color(&"soft"))
		WikiText.fill(body, str(item.get("body", "")),
			Vector2(16.0, ChromeRhythm.row_baseline(rect.size.y, UiTheme.medium(), 12)),
			rect.size.x - 32.0)


# gd-tools: no cover start
static func package_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel_light"), 9, UiTheme.color(&"border")))
	var caption := panel.get_node("Caption") as Label
	var fee := panel.get_node("Fee") as Label
	var line := panel.get_node("Line") as Label
	var foot := panel.get_node("Foot") as Label
	WikiText.style(caption, 10, true, UiTheme.color(&"dim"))
	WikiText.fill(caption, str(item.get("caption", "PACKAGE")), Vector2(14.0, 18.0),
		maxf(rect.size.x - 28.0, 0.0))
	WikiText.style(fee, 20, true, UiTheme.color(&"gold"))
	WikiText.fill(fee, str(item.get("fee", "")), Vector2(14.0, 48.0),
		maxf(rect.size.x - 28.0, 0.0))
	WikiText.style(line, 12, true, UiTheme.color(&"text"))
	WikiText.fill(line, str(item.get("line", "")), Vector2(14.0, 70.0),
		maxf(rect.size.x - 28.0, 0.0))
	WikiText.style(foot, 9, true, UiTheme.color(&"dim"))
	WikiText.fill(foot, str(item.get("foot", "")), Vector2(14.0, 86.0),
		maxf(rect.size.x - 28.0, 0.0))


static func make_package(parent: Control, index: int) -> Panel:
	var panel := Panel.new()
	panel.name = "Package%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WikiText.label(panel, "Caption", 10, true, UiTheme.color(&"dim"))
	WikiText.label(panel, "Fee", 20, true, UiTheme.color(&"gold"))
	WikiText.label(panel, "Line", 12, true, UiTheme.color(&"text"))
	WikiText.label(panel, "Foot", 9, true, UiTheme.color(&"dim"))
	parent.add_child(panel)
	return panel
# gd-tools: no cover end


static func make_outcome(parent: Control, index: int) -> Panel:
	var panel := Panel.new()
	panel.name = "Outcome%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seller_flag := TextureRect.new()
	seller_flag.name = "SellerFlag"
	seller_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seller_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seller_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(seller_flag)
	var buyer_flag := TextureRect.new()
	buyer_flag.name = "BuyerFlag"
	buyer_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buyer_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	buyer_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(buyer_flag)
	WikiText.label(panel, "Seller", 13, true, UiTheme.color(&"text"))
	WikiText.label(panel, "Buyer", 13, true, UiTheme.color(&"gold"))
	WikiText.label(panel, "Arrow", 13, true, UiTheme.color(&"dim"))
	WikiText.label(panel, "Metrics", 12, true, UiTheme.color(&"text"))
	WikiText.label(panel, "Delta", 12, true, UiTheme.color(&"gold"))
	WikiText.label(panel, "Body", 12, false, UiTheme.color(&"soft"))
	parent.add_child(panel)
	return panel

# gd-tools: no cover end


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
	var name := WikiText.label(panel, "Name", NAME_SIZE, true, UiTheme.color(&"text"))
	var value := WikiText.label(panel, "Value", VALUE_SIZE, true, UiTheme.color(&"gold"))
	var note := WikiText.label(panel, "Note", NOTE_SIZE, true, UiTheme.color(&"dim"))
	parent.add_child(panel)
	return {"panel": panel, "icon": icon, "name": name, "value": value, "note": note}


static func make_field(parent: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "Field%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var value := WikiText.label(panel, "Value", 12, true, UiTheme.color(&"text"))
	value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	parent.add_child(panel)
	return {"panel": panel, "value": value}


static func make_door(parent: Control, index: int) -> Panel:
	var door := Panel.new()
	door.name = "Door%d" % index
	door.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := WikiText.label(door, "Text", 12, true, UiTheme.color(&"text"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	parent.add_child(door)
	return door
