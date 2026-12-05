class_name LeagueNewsSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "MARKET NEWS"


func _init() -> void:
	board.note_size = 11


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		_touch: bool) -> void:
	var y := start
	var feed: Array = view.get("feed", [])
	if feed.is_empty():
		items.append({"id": "", "kind": "note", "label": "The window has not moved yet.",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
	for item in feed:
		var row: Dictionary = item
		var door := LeagueMarketView.news_door(row)
		items.append({"id": door, "kind": "market_row", "row": row,
			"right": str(row.get("kind", "")).to_upper(),
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP


func _chrome_meta(view: Dictionary) -> String:
	return "%d ITEMS" % int(view.get("count", 0))
