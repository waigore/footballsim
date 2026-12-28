class_name LeagueMarketScroll
extends RefCounted


static func target(scroll: float, top: float, usable_h: float, row: Rect2,
		strip: Rect2) -> float:
	var lo := minf(row.position.y, strip.position.y)
	var hi := maxf(row.end.y, strip.end.y)
	var view_top := top + scroll
	var view_bottom := view_top + usable_h
	if lo >= view_top - 0.01 and hi <= view_bottom + 0.01:
		return scroll
	if hi - lo <= usable_h + 0.01:
		if lo < view_top:
			return lo - top
		return hi - usable_h - top
	if strip.end.y > view_bottom + 0.01:
		var next_scroll := strip.end.y - usable_h - top
		if strip.position.y < top + next_scroll - 0.01:
			return strip.position.y - top
		return next_scroll
	if strip.position.y < view_top - 0.01:
		return strip.position.y - top
	return scroll


static func reveal(screen: Object, row_id: String) -> void:
	if screen == null or row_id == "":
		return
	var body: Variant = screen.get("body")
	if body == null or not (body is LeagueBody):
		return
	reveal_body(body as LeagueBody, row_id)


static func reveal_body(body: LeagueBody, row_id: String) -> void:
	if body == null or row_id == "":
		return
	var row := Rect2()
	var found_row := false
	var strip := Rect2()
	var found_strip := false
	for item in body.content:
		var entry: Dictionary = item
		var id := str(entry.get("id", ""))
		var rect: Rect2 = entry.get("rect", Rect2())
		if id == row_id:
			row = rect
			found_row = true
		elif id.begins_with(MarketMenu.ACT):
			strip = strip.merge(rect) if found_strip else rect
			found_strip = true
	if not found_row or not found_strip:
		return
	var reserve: float = float((body.scroll_metrics["axes"]["v"] as Dictionary).get(
		"reserve", 0.0))
	var usable := maxf(body.size.y - reserve, 1.0)
	var at := target(body.scroll, LeagueBody.TOP, usable, row, strip)
	body.scroll_to(clampf(at, 0.0, body.max_scroll()))
