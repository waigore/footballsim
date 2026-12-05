class_name LeagueBoardSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP

var hints := DateHints.new()

var board := MarketBoard.new()


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = [LeagueExtra.back_item(touch)]
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	_layout(items, vp, view, HEADER + 12.0, row_h, touch)
	return items


func settle(items: Array, vp: Vector2) -> void:
	board.settle(items, vp)


func body_board() -> Control:
	return board


func _layout(_items: Array, _vp: Vector2, _view: Dictionary, _start: float,
		_row_h: float, _touch: bool) -> void:
	pass


func _chrome_title(_view: Dictionary) -> String:
	return ""


func _chrome_meta(_view: Dictionary) -> String:
	return str(_view.get("date", ""))

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, _chrome_title(view), _chrome_meta(view), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
