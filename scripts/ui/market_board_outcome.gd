class_name MarketBoardOutcome
extends RefCounted


# gd-tools: no cover start
static func outcome_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	BoardPool.at(panel, rect, UiTheme.color(&"panel_light"), 9, UiTheme.color(&"border"))
	var sold := bool(item.get("sold", false))
	var route: Rect2 = item.get("route_rect", rect)
	var metrics: Rect2 = item.get("metrics_rect", rect)
	route.position -= rect.position
	metrics.position -= rect.position
	_paint_route(panel, item, route, sold)
	_paint_metrics(panel, item, metrics, sold)
	_paint_outcome_rationale(panel, rect, item, sold)
	_paint_body(panel, rect, item, sold)


static func _paint_outcome_rationale(panel: Panel, rect: Rect2, item: Dictionary,
		sold: bool) -> void:
	var label := panel.get_node("Rationale") as Label
	var text := str(item.get("rationale", ""))
	label.visible = sold and text != ""
	if not label.visible:
		return
	var local: Rect2 = item.get("rationale_rect", Rect2())
	local.position -= rect.position
	WikiText.style(label, &"meta", false,
		UiTheme.color(&"soft"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = false
	label.text = text
	label.position = local.position
	label.size = local.size


static func _paint_route(panel: Panel, item: Dictionary, route: Rect2, sold: bool) -> void:
	var seller_flag := panel.get_node("SellerFlag") as TextureRect
	var buyer_flag := panel.get_node("BuyerFlag") as TextureRect
	var seller := panel.get_node("Seller") as Label
	var buyer := panel.get_node("Buyer") as Label
	var arrow := panel.get_node("Arrow") as Label
	var seller_tex: Texture2D = item.get("seller_flag", null) as Texture2D
	var buyer_tex: Texture2D = item.get("buyer_flag", null) as Texture2D
	seller.visible = sold
	buyer.visible = sold
	arrow.visible = sold
	seller_flag.visible = sold and seller_tex != null
	buyer_flag.visible = sold and buyer_tex != null
	if not sold:
		return
	var route_font: Font = UiTypography.font(MarketBoardLayout.ROUTE_SIZE)
	var route_px: float = float(UiTypography.size(MarketBoardLayout.ROUTE_SIZE))
	var box := EntityLabel.flag_box(minf(route_px, MarketBoardLayout.FLAG_CAP))
	var route_baseline: float = route.position.y + ChromeRhythm.row_baseline(route.size.y,
		route_font, MarketBoardLayout.ROUTE_SIZE)
	seller_flag.texture = seller_tex
	seller_flag.size = box
	seller_flag.position = Vector2(route.position.x,
		route.position.y + (route.size.y - box.y) * 0.5)
	var seller_gap: float = box.x + MarketBoardLayout.FLAG_GAP if seller_tex != null \
		else 0.0
	var name_x := route.position.x + seller_gap
	var arrow_w: float = UiChrome.text_width(route_font, "→", MarketBoardLayout.ROUTE_SIZE)
	var arrow_room: float = arrow_w * 0.5 + MarketBoardLayout.FLAG_GAP
	var seller_room := maxf(route.size.x * 0.5 - seller_gap - arrow_room, 0.0)
	WikiText.style(seller, MarketBoardLayout.ROUTE_SIZE, true, UiTheme.color(&"text"))
	WikiText.fill(seller, ChromeRhythm.fit(str(item.get("seller_name", "")), route_font,
		MarketBoardLayout.ROUTE_SIZE, seller_room), Vector2(name_x, route_baseline),
		seller_room)
	var buyer_gap: float = box.x + MarketBoardLayout.FLAG_GAP if buyer_tex != null else 0.0
	var buyer_room := maxf(route.size.x * 0.5 - buyer_gap - arrow_room, 0.0)
	var buyer_text := ChromeRhythm.fit(str(item.get("buyer_name", "")), route_font,
		MarketBoardLayout.ROUTE_SIZE, buyer_room)
	var buyer_w: float = UiChrome.text_width(route_font, buyer_text,
		MarketBoardLayout.ROUTE_SIZE)
	buyer_flag.texture = buyer_tex
	buyer_flag.size = box
	buyer_flag.position = Vector2(route.end.x - buyer_w - buyer_gap,
		route.position.y + (route.size.y - box.y) * 0.5)
	WikiText.style(buyer, MarketBoardLayout.ROUTE_SIZE, true, UiTheme.color(&"gold"))
	WikiText.right(buyer, buyer_text, route.end.x, route_baseline)
	WikiText.style(arrow, MarketBoardLayout.ROUTE_SIZE, true, UiTheme.color(&"dim"))
	WikiText.center(arrow, "→", route.position.x + route.size.x * 0.5, route_baseline)


static func _paint_metrics(panel: Panel, item: Dictionary, metrics: Rect2,
		sold: bool) -> void:
	var band := panel.get_node("Metrics") as Label
	var delta := panel.get_node("Delta") as Label
	var metrics_text := str(item.get("metrics", ""))
	var delta_text := str(item.get("delta", ""))
	band.visible = sold and metrics_text != ""
	delta.visible = sold and delta_text != ""
	if not sold:
		return
	var metrics_font: Font = UiTypography.font(MarketBoardLayout.METRICS_SIZE)
	var box := ChromeRhythm.box_h(metrics_font, MarketBoardLayout.METRICS_SIZE)
	var span := box * 2.0 + ChromeRhythm.CLEAR
	var top := metrics.position.y + maxf((metrics.size.y - span) * 0.5, 0.0)
	var first_base := top + ChromeRhythm.ascent(metrics_font, MarketBoardLayout.METRICS_SIZE)
	var second_base := top + box + ChromeRhythm.CLEAR \
		+ ChromeRhythm.ascent(metrics_font, MarketBoardLayout.METRICS_SIZE)
	WikiText.style(band, MarketBoardLayout.METRICS_SIZE, true, UiTheme.color(&"text"))
	WikiText.fill(band, ChromeRhythm.fit(metrics_text, metrics_font,
		MarketBoardLayout.METRICS_SIZE, metrics.size.x),
		Vector2(metrics.position.x, first_base), metrics.size.x)
	WikiText.style(delta, MarketBoardLayout.METRICS_SIZE, true, UiTheme.color(&"gold"))
	WikiText.fill(delta, ChromeRhythm.fit(delta_text, metrics_font,
		MarketBoardLayout.METRICS_SIZE, metrics.size.x),
		Vector2(metrics.position.x, second_base), metrics.size.x)


static func _paint_body(panel: Panel, rect: Rect2, item: Dictionary, sold: bool) -> void:
	var body := panel.get_node("Body") as Label
	body.visible = not sold
	if sold:
		return
	WikiText.style(body, &"meta", false, UiTheme.color(&"soft"))
	WikiText.fill(body, str(item.get("body", "")),
		Vector2(16.0, ChromeRhythm.row_baseline(rect.size.y,
			UiTypography.font(&"meta"), &"meta")),
		rect.size.x - 32.0)


static func package_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	BoardPool.at(panel, rect, UiTheme.color(&"panel_light"), 9, UiTheme.color(&"border"))
	var caption := panel.get_node("Caption") as Label
	var fee := panel.get_node("Fee") as Label
	var line := panel.get_node("Line") as Label
	var foot := panel.get_node("Foot") as Label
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
		var role: StringName = row[1]
		WikiText.style(label, role, true, UiTheme.color(row[3]))
		WikiText.fill(label, ChromeRhythm.fit(str(row[2]), UiTypography.font(role), role, room),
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
	WikiText.label(panel, "Rationale", MarketBoardLayout.METRICS_SIZE, false,
		UiTheme.color(&"soft"))
	parent.add_child(panel)
	return panel
