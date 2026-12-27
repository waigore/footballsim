class_name MarketBoardChrome
extends RefCounted


static func text_at(label: Label, rect: Rect2, kind: String, item: Dictionary,
		note_size: int) -> void:
	var px := note_size
	var ink: Color = UiTheme.color(&"soft")
	var bold := false
	if kind == "caption":
		px = SheetLane.CAPTION_SIZE
		ink = UiTheme.color(&"dim")
		bold = true
	elif kind == "title":
		px = SheetLane.TITLE_SIZE
		ink = UiTheme.color(&"gold")
		bold = true
	var font: Font = UiTheme.bold() if bold else UiTheme.medium()
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	label.add_theme_color_override("font_color", ink)
	label.visible = true
	var base: float = maxf(16.0 if kind == "title" else 14.0, ChromeRhythm.ascent(font, px))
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
	BoardPool.at(panel, rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"gold"))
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
	var bold := UiTheme.bold()
	var lines: Array = ChromeRhythm.stack_baselines(rect.size.y, MarketBoardLayout.PAD_Y, bold,
		MarketBoardLayout.NAME_SIZE, MarketBoardLayout.NOTE_SIZE)
	var name_top: float = float(lines[0]) \
		- ChromeRhythm.ascent(bold, MarketBoardLayout.NAME_SIZE)
	var box := EntityLabel.flag_box(clampf(float(
		ChromeDensity.read_size(MarketBoardLayout.NAME_SIZE)), 10.0,
		MarketBoardLayout.FLAG_CAP))
	icon.texture = tex
	icon.position = Vector2(MarketBoardLayout.PAD_X,
		name_top + (ChromeRhythm.box_h(bold, MarketBoardLayout.NAME_SIZE) - box.y) * 0.5)
	icon.size = box
	icon.visible = tex != null
	var ink: Color = UiTheme.color(&"text") if live else UiTheme.color(&"dim")
	var value_ink: Color = UiTheme.color(&"gold") if live else UiTheme.color(&"dim")
	var gap: float = box.x + ChromeRhythm.CLEAR if tex != null else 0.0
	var name_x := MarketBoardLayout.PAD_X + gap
	var value := str(item.get("value", ""))
	var value_w: float = UiChrome.text_width(bold, value, MarketBoardLayout.VALUE_SIZE)
	var fee_gap: float = MarketBoardLayout.FEE_GAP if value != "" else 0.0
	var name_room: float = maxf(rect.size.x - name_x - value_w \
		- MarketBoardLayout.PAD_X - fee_gap, 0.0)
	var name: Label = card["name"]
	WikiText.style(name, ChromeDensity.read_size(MarketBoardLayout.NAME_SIZE), true, ink)
	WikiText.fill(name, ChromeRhythm.fit(str(item.get("name", "")), bold,
		MarketBoardLayout.NAME_SIZE, name_room),
		Vector2(name_x, float(lines[0])), name_room)
	var value_label: Label = card["value"]
	WikiText.style(value_label, ChromeDensity.read_size(MarketBoardLayout.VALUE_SIZE), true,
		value_ink)
	WikiText.right(value_label, value, rect.size.x - MarketBoardLayout.PAD_X, float(lines[0]))
	var note: Label = card["note"]
	var note_room := maxf(rect.size.x - name_x - MarketBoardLayout.PAD_X, 0.0)
	var note_ink: Color = UiTheme.color(&"gold") if lead else UiTheme.color(&"dim")
	WikiText.style(note, ChromeDensity.read_size(MarketBoardLayout.NOTE_SIZE), true, note_ink)
	WikiText.fill(note, ChromeRhythm.fit(str(item.get("note", "")), bold,
		MarketBoardLayout.NOTE_SIZE, note_room),
		Vector2(name_x, float(lines[1])), note_room)
	value_label.visible = value != ""
	note.visible = str(item.get("note", "")) != ""


# gd-tools: no cover start
static func outcome_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	BoardPool.at(panel, rect, UiTheme.color(&"panel_light"), 9, UiTheme.color(&"border"))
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
	var bold := UiTheme.bold()
	var route_px: int = ChromeDensity.read_size(MarketBoardLayout.ROUTE_SIZE)
	var metrics_px: int = ChromeDensity.read_size(MarketBoardLayout.METRICS_SIZE)
	var box := EntityLabel.flag_box(minf(float(route_px), MarketBoardLayout.FLAG_CAP))
	var route_baseline: float = route.position.y + ChromeRhythm.row_baseline(route.size.y, bold,
		MarketBoardLayout.ROUTE_SIZE)
	var metrics_baseline: float = metrics.position.y \
		+ ChromeRhythm.row_baseline(metrics.size.y, bold, MarketBoardLayout.METRICS_SIZE)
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
		var seller_gap: float = box.x + MarketBoardLayout.FLAG_GAP if seller_tex != null \
			else 0.0
		var name_x := route.position.x + seller_gap
		var seller_room := maxf(route.size.x * 0.5 - seller_gap, 0.0)
		WikiText.style(seller, route_px, true, UiTheme.color(&"text"))
		WikiText.fill(seller, ChromeRhythm.fit(str(item.get("seller_name", "")), bold,
			MarketBoardLayout.ROUTE_SIZE, seller_room), Vector2(name_x, route_baseline),
			seller_room)
		var buyer_gap: float = box.x + MarketBoardLayout.FLAG_GAP if buyer_tex != null else 0.0
		var buyer_room := maxf(route.size.x * 0.5 - buyer_gap, 0.0)
		var buyer_text := ChromeRhythm.fit(buyer_name, bold, MarketBoardLayout.ROUTE_SIZE,
			buyer_room)
		var buyer_w: float = UiChrome.text_width(bold, buyer_text,
			MarketBoardLayout.ROUTE_SIZE)
		buyer_flag.texture = buyer_tex
		buyer_flag.size = box
		buyer_flag.position = Vector2(route.end.x - buyer_w - buyer_gap,
			route.position.y + (route.size.y - box.y) * 0.5)
		WikiText.style(buyer, route_px, true, UiTheme.color(&"gold"))
		WikiText.right(buyer, buyer_text, route.end.x, route_baseline)
		WikiText.style(arrow, route_px, true, UiTheme.color(&"dim"))
		WikiText.center(arrow, "→", route.position.x + route.size.x * 0.5, route_baseline)
		WikiText.style(band, metrics_px, true, UiTheme.color(&"text"))
		var delta_w := 0.0
		if delta_text != "":
			delta_w = UiChrome.text_width(bold, delta_text,
				MarketBoardLayout.METRICS_SIZE) + ChromeRhythm.CLEAR
		var band_room := maxf(metrics.size.x - delta_w, 0.0)
		WikiText.fill(band, ChromeRhythm.fit(metrics_text, bold,
			MarketBoardLayout.METRICS_SIZE, band_room),
			Vector2(metrics.position.x, metrics_baseline), band_room)
		WikiText.style(delta, metrics_px, true, UiTheme.color(&"gold"))
		WikiText.right(delta, delta_text, metrics.end.x, metrics_baseline)
	if not sold:
		WikiText.style(body, ChromeDensity.read_size(12), false, UiTheme.color(&"soft"))
		WikiText.fill(body, str(item.get("body", "")),
			Vector2(16.0, ChromeRhythm.row_baseline(rect.size.y, UiTheme.medium(), 12)),
			rect.size.x - 32.0)


static func package_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	BoardPool.at(panel, rect, UiTheme.color(&"panel_light"), 9, UiTheme.color(&"border"))
	var caption := panel.get_node("Caption") as Label
	var fee := panel.get_node("Fee") as Label
	var line := panel.get_node("Line") as Label
	var foot := panel.get_node("Foot") as Label
	var bold := UiTheme.bold()
	var room := maxf(rect.size.x - MarketBoardLayout.PAD_X * 2.0, 0.0)
	var bases: Array = MarketBoardLayout.package_baselines(rect.size.y)
	var rows: Array = [
		[caption, MarketBoardLayout.PACKAGE_CAPTION_SIZE,
			str(item.get("caption", "PACKAGE")), &"dim"],
		[fee, MarketBoardLayout.PACKAGE_FEE_SIZE, str(item.get("fee", "")), &"gold"],
		[line, MarketBoardLayout.PACKAGE_LINE_SIZE, str(item.get("line", "")), &"text"],
		[foot, MarketBoardLayout.PACKAGE_FOOT_SIZE, str(item.get("foot", "")), &"dim"],
	]
	for i in range(rows.size()):
		var row: Array = rows[i]
		var label := row[0] as Label
		var size := int(row[1])
		WikiText.style(label, ChromeDensity.read_size(size), true, UiTheme.color(row[3]))
		WikiText.fill(label, ChromeRhythm.fit(str(row[2]), bold, size, room),
			Vector2(MarketBoardLayout.PAD_X, float(bases[i])), room)


static func make_package(parent: Control, index: int) -> Panel:
	var panel := Panel.new()
	panel.name = "Package%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WikiText.label(panel, "Caption", MarketBoardLayout.PACKAGE_CAPTION_SIZE, true,
		UiTheme.color(&"dim"))
	WikiText.label(panel, "Fee", MarketBoardLayout.PACKAGE_FEE_SIZE, true,
		UiTheme.color(&"gold"))
	WikiText.label(panel, "Line", MarketBoardLayout.PACKAGE_LINE_SIZE, true,
		UiTheme.color(&"text"))
	WikiText.label(panel, "Foot", MarketBoardLayout.PACKAGE_FOOT_SIZE, true,
		UiTheme.color(&"dim"))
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
	WikiText.label(panel, "Seller", MarketBoardLayout.ROUTE_SIZE, true,
		UiTheme.color(&"text"))
	WikiText.label(panel, "Buyer", MarketBoardLayout.ROUTE_SIZE, true,
		UiTheme.color(&"gold"))
	WikiText.label(panel, "Arrow", MarketBoardLayout.ROUTE_SIZE, true,
		UiTheme.color(&"dim"))
	WikiText.label(panel, "Metrics", MarketBoardLayout.METRICS_SIZE, true,
		UiTheme.color(&"text"))
	WikiText.label(panel, "Delta", MarketBoardLayout.METRICS_SIZE, true,
		UiTheme.color(&"gold"))
	WikiText.label(panel, "Body", MarketBoardLayout.METRICS_SIZE, false,
		UiTheme.color(&"soft"))
	parent.add_child(panel)
	return panel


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
	var name := WikiText.label(panel, "Name", MarketBoardLayout.NAME_SIZE, true,
		UiTheme.color(&"text"))
	var value := WikiText.label(panel, "Value", MarketBoardLayout.VALUE_SIZE, true,
		UiTheme.color(&"gold"))
	var note := WikiText.label(panel, "Note", MarketBoardLayout.NOTE_SIZE, true,
		UiTheme.color(&"dim"))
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
