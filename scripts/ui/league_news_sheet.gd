class_name LeagueNewsSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "MARKET NEWS"


func _init() -> void:
	board.note_size = 11


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		_touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	var feed: Array = view.get("feed", [])
	if feed.is_empty():
		lane.note(items, "The window has not moved yet.")
	for item in feed:
		var row: Dictionary = item
		lane.row(items, {"id": LeagueMarketView.news_door(row), "kind": "market_row",
			"row": row, "right": str(row.get("kind", "")).to_upper()})


func _chrome_meta(view: Dictionary) -> String:
	return "%d ITEMS" % int(view.get("count", 0))
