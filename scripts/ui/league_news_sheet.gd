class_name LeagueNewsSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP

var hints := DateHints.new()

var board := MarketBoard.new()


func _init() -> void:
	board.note_size = 11


func settle(items: Array, vp: Vector2) -> void:
	board.settle(items, vp)


func body_board() -> Control:
	return board


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	var y := HEADER + 12.0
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
	return items

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "MARKET NEWS", "%d ITEMS" % int(view.get("count", 0)),
		0.0, true, bool(view.get("touch", false)))

# gd-tools: no cover end
