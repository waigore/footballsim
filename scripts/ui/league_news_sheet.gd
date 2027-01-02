class_name LeagueNewsSheet
extends LeagueBoardSheet


const FEED_PAGE := 25


func _chrome_title(_view: Dictionary) -> String:
	return "MARKET NEWS"


func _init() -> void:
	board.note_size = &"label"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		_touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	var feed: Array = view.get("page", {}).get("rows", view.get("feed", []))
	if feed.is_empty():
		lane.note(items, "The window has not moved yet.")
	var starred: Dictionary = (view.get("page", {}) as Dictionary).get("starred", {})
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(feed.size()):
		var row: Dictionary = feed[i]
		if col == 0:
			row_top = y
		var box := Rect2(float(xs[col]), y, cell_w, lane.row_h)
		items.append({"id": LeagueMarketView.news_door(row),
			"kind": "market_row", "row": row,
			"right": MarketNews.kind_label(str(row.get("kind", ""))),
			"pinned": starred.has(str(row.get("player_id", ""))), "rect": box})
		name_lead(box, str(row.get("player_name", "")), str(row.get("player_id", "")))
		col += 1
		if col >= cols or i == feed.size() - 1:
			y = row_top + lane.row_h + lane.gap
			col = 0
	lane.y = y
	LeagueMarketPager.band(items, lane, view.get("page", {}), "tpage:feed",
		bool(view.get("touch", false)))


func _chrome_meta(view: Dictionary) -> String:
	return "%d ITEMS" % int(view.get("count", 0))
