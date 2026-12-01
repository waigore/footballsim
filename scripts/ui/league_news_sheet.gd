class_name LeagueNewsSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP

var cache := {}

var hints := DateHints.new()

var _board: MarketBoard = null


func board() -> MarketBoard:
	if _board == null:
		_board = MarketBoard.new()
	_board.flavour = MarketBoard.Flavour.NEWS
	return _board


func settle(items: Array, _vp: Vector2) -> void:
	board().settle(items)


func layer() -> Control:
	return board()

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
		items.append({"id": door, "kind": "market_row",
			"row": row, "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP
	return items

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "MARKET NEWS", "%d ITEMS" % int(view.get("count", 0)),
		0.0, true, bool(view.get("touch", false)))

# gd-tools: no cover end
