class_name WikiTabs
extends RefCounted


const ORDER := {
	"team": ["OVERVIEW", "SQUAD", "LISTS", "TRANSFERS", "NETWORK", "MATCHES"],
	"player": ["PROFILE", "STATS", "CONTRACT", "HISTORY"],
	"league": ["TABLE", "LEADERS", "CLUBS", "RESULTS"],
	"cup": ["DRAW", "BRACKET", "FIXTURES", "RESULTS"],
	"manager": ["PROFILE", "CAREER", "SPELLS", "HONOURS"],
}

const RULES := {
	"team": [
		["SQUAD", "SQUAD"], ["ACADEMY", "SQUAD"],
		["TRANSFERS", "TRANSFERS"], ["LIVE INTEREST", "TRANSFERS"],
		["NETWORK", "NETWORK"], ["PIPELINE FLOW", "NETWORK"],
		["SEASON SCORERS", "MATCHES"], ["RESULTS", "MATCHES"],
		["NEXT FIXTURES", "MATCHES"], ["IN FOOTBALLSIM", "MATCHES"],
		["SEASON", "OVERVIEW"], ["HONOURS", "OVERVIEW"], ["FINANCES", "OVERVIEW"],
		["UEFA COEFFICIENT", "OVERVIEW"], ["CONMEBOL RANKING", "OVERVIEW"],
		["AFC ORDER", "OVERVIEW"], ["POSITION", "OVERVIEW"],
		["TACTICAL PROFILE", "OVERVIEW"],
	],
	"player": [
		["CAREER BY CLUB", "HISTORY"], ["TRANSFER HISTORY", "HISTORY"],
		["CAREER", "STATS"], ["SEASON", "STATS"], ["FORM", "STATS"],
		["MATCH BY MATCH", "STATS"], ["IN FOOTBALLSIM", "STATS"],
		["ATTRIBUTES", "PROFILE"], ["CARD", "PROFILE"], ["DEVELOPMENT", "PROFILE"],
		["EXAMPLE CURVES", "PROFILE"],
		["CONTRACT", "CONTRACT"], ["VALUE", "CONTRACT"], ["LOAN", "CONTRACT"],
		["IN DEMAND", "CONTRACT"], ["TRANSFER", "CONTRACT"],
	],
	"league": [
		["LEAGUE TABLE", "TABLE"], ["PREMIERS AND CHAMPIONS", "TABLE"],
		["TOP SCORERS", "LEADERS"], ["FOOTBALLSIM", "LEADERS"],
		["IN FOOTBALLSIM", "LEADERS"],
		["CLUB INDEX", "CLUBS"], ["LATEST RESULTS", "RESULTS"],
	],
	"cup": [
		["THE DRAW", "DRAW"], ["BRACKET", "BRACKET"], ["FIXTURES AHEAD", "FIXTURES"],
		["LATEST RESULTS", "RESULTS"],
	],
	"manager": [
		["TEMPERAMENT", "PROFILE"], ["PREFERRED LEVERS", "PROFILE"],
		["CAREER", "CAREER"], ["SPELLS", "SPELLS"], ["HONOURS", "HONOURS"],
	],
}


static func desktop(vp: Vector2) -> bool:
	return vp.x >= 720.0 and not HudLayout.is_compact(vp)


static func order_for(page: String) -> Array:
	return (ORDER.get(page, []) as Array).duplicate()


static func first_tab_id(page: String) -> String:
	var order := order_for(page)
	return str(order[0]) if not order.is_empty() else ""


static func tabs_for(page: Dictionary) -> Array:
	var kind := str(page.get("page", ""))
	var order := order_for(kind)
	if order.is_empty():
		return []
	var buckets := {}
	for id in order:
		buckets[str(id)] = []
	var blocks: Array = page.get("blocks", [])
	var current := str(order[0])
	var seen := false
	for i in range(blocks.size()):
		var block: Dictionary = blocks[i]
		var bkind := str(block.get("k", ""))
		if bkind == "section":
			seen = true
			current = section_tab(kind, str(block.get("text", "")), current)
			if not order.has(current):
				current = str(order[0])
		elif bkind == "chips" and _trailing_chips(blocks, i):
			current = "PROFILE" if order.has("PROFILE") else str(order[0])
		elif not seen:
			current = str(order[0])
		(buckets[current] as Array).append(block)
	var out: Array = []
	for id in order:
		var list: Array = buckets[str(id)]
		if not list.is_empty():
			out.append({"id": str(id), "blocks": list})
	return out


static func section_tab(page: String, text: String, previous: String) -> String:
	if page == "team" and text.contains(" LIST  ·  "):
		return "LISTS"
	var rules: Array = RULES.get(page, [])
	for raw in rules:
		var pair: Array = raw
		if text.begins_with(str(pair[0])):
			return str(pair[1])
	return previous


static func active_for(page: Dictionary, requested: String, on_desktop: bool) -> String:
	if not on_desktop:
		return ""
	var tabs := tabs_for(page)
	if tabs.size() < 2:
		return ""
	for raw in tabs:
		if str((raw as Dictionary).get("id", "")) == requested:
			return requested
	var kind := str(page.get("page", ""))
	var first := str((tabs[0] as Dictionary).get("id", ""))
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) != "section":
			continue
		var tab := section_tab(kind, str(block.get("text", "")), first)
		for entry in tabs:
			if str((entry as Dictionary).get("id", "")) == tab:
				return tab
		return first
	return first


static func blocks_for(page: Dictionary, tab_id: String) -> Array:
	if tab_id == "":
		return page.get("blocks", [])
	for raw in tabs_for(page):
		var entry: Dictionary = raw
		if str(entry.get("id", "")) == tab_id:
			return entry.get("blocks", [])
	return page.get("blocks", [])


static func _trailing_chips(blocks: Array, index: int) -> bool:
	if str((blocks[index] as Dictionary).get("k", "")) != "chips":
		return false
	for i in range(index, blocks.size()):
		if str((blocks[i] as Dictionary).get("k", "")) != "chips":
			return false
	return true


static func paint_bar(screen: Object, view: WikiChromeView, vp: Vector2) -> void:
	var tabs := tabs_for(screen.page_data)
	if tabs.size() < 2:
		return
	var bar := WikiNavBand.band_rect_at(screen, vp)
	var palette: Dictionary = screen.page_data.get("palette", WikiClubPalette.neutral())
	var themed := bool(palette.get("themed", false))
	var accent: Color = palette.get("active", UiTokens.C_GOLD) if themed else UiTokens.C_GOLD
	view.fill(Rect2(0.0, bar.position.y, vp.x, bar.size.y),
		Color(0.012, 0.020, 0.026, 0.985))
	var body_w: float = ResponsiveGrid.usable_width(vp)
	var x0: float = ResponsiveGrid.MARGIN
	var tab_role: StringName = &"body"
	var tab_px := UiTypography.size(tab_role)
	var font: Font = UiTypography.font(tab_role)
	var widths: Array = []
	var total := 0.0
	for raw in tabs:
		var label := str((raw as Dictionary).get("id", ""))
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, tab_px).x + 28.0
		widths.append(w)
		total += w
	if total > body_w and total > 0.0:
		var ratio := body_w / total
		for i in range(widths.size()):
			widths[i] = float(widths[i]) * ratio
	var active := active_for(screen.page_data, str(screen.current().get("tab", "")), true)
	var x := x0
	for i in range(tabs.size()):
		var id := str((tabs[i] as Dictionary).get("id", ""))
		var w := float(widths[i])
		var rect := Rect2(x, bar.position.y, w, bar.size.y)
		var hovered := rect.has_point(screen.mouse)
		var on := id == active
		var focused := int(screen.tab_focus) == i and int(screen.tab_focus) >= 0
		if on or hovered or focused:
			view.panel(Rect2(rect.position.x + 4.0, rect.position.y + 4.0,
				maxf(rect.size.x - 8.0, 1.0), maxf(rect.size.y - 10.0, 1.0)),
				Color(accent, 0.14) if on else WikiRowPaint.chip(hovered), 4,
				Color(accent, 0.55) if (on or focused) else Color(1, 1, 1, 0.10), 1)
		if on:
			view.fill(Rect2(rect.position.x, rect.end.y - 3.0, rect.size.x, 3.0), accent)
		var ink: Color = accent if on else (WikiChrome.TEXT if hovered else WikiChrome.DIM)
		view.text_center(rect.get_center().x, rect.position.y + rect.size.y * 0.64,
			WikiChrome.fit(font, id, tab_role, w - 16.0), tab_role, true, ink)
		screen.buttons.append({"id": "tab:%s" % id, "rect": rect})
		x += w
	view.line(Vector2(x0, bar.end.y - 0.5), Vector2(x0 + body_w, bar.end.y - 0.5),
		Color(1, 1, 1, 0.10), 1.0)
