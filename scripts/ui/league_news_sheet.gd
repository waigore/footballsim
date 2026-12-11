class_name LeagueNewsSheet
extends LeagueBoardSheet


const FEED_PAGE := 25


func _chrome_title(_view: Dictionary) -> String:
	return "MARKET NEWS"


func _init() -> void:
	board.note_size = 11


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		_touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	var feed: Array = view.get("page", {}).get("rows", view.get("feed", []))
	if feed.is_empty():
		lane.note(items, "The window has not moved yet.")
	var starred: Dictionary = (view.get("page", {}) as Dictionary).get("starred", {})
	for item in feed:
		var row: Dictionary = item
		var box := lane.row(items, {"id": LeagueMarketView.news_door(row),
			"kind": "market_row", "row": row,
			"right": str(row.get("kind", "")).to_upper(),
			"pinned": starred.has(str(row.get("player_id", "")))})
		name_lead(box, str(row.get("player_name", "")), str(row.get("player_id", "")))
	LeagueMarketPager.band(items, lane, view.get("page", {}), "tpage:feed",
		bool(view.get("touch", false)))


func _chrome_meta(view: Dictionary) -> String:
	return "%d ITEMS" % int(view.get("count", 0))
