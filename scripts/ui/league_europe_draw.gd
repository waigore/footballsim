class_name LeagueEuropeDraw
extends RefCounted


const HEADER := LeagueChrome.HEADER
const ROW_H := 22.0
const ROW_TOUCH_H := 30.0
const POT_LINE := 14.0
const ACTION_W := 140.0

var cache := {}
var hints := DateHints.new()
var board := EuropeDrawBoard.new()


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var width := vp.x - 48.0
	var y := HEADER + 10.0
	var pots: Array = view.get("pots", [])
	var fixtures: Array = view.get("fixtures", [])
	var revealed := int(view.get("revealed", 0))
	var done := bool(view.get("done", false))
	var rail: float = width if touch else minf(460.0, width * 0.46)
	items.append_array(_pots(pots, 24.0, y, rail, touch))
	if touch:
		y += _pots_height(pots, rail, touch) + 12.0
	else:
		y += 12.0
	var x: float = 24.0 if touch else 24.0 + rail + 18.0
	var list_w: float = width if touch else width - rail - 18.0
	var shown: int = fixtures.size() if done else mini(revealed, fixtures.size())
	var h: float = ROW_TOUCH_H if touch else ROW_H
	h = maxf(h, ChromeRhythm.box_h(UiTypography.font(EuropeDrawBoard.ROW_SIZE),
		EuropeDrawBoard.ROW_SIZE) + 4.0)
	for i in range(shown):
		var row_rect := Rect2(x, y + float(i) * h, list_w, h - 1.0)
		items.append({"id": "", "kind": "draw_row", "fixture": fixtures[i],
			"rect": row_rect})
		var fx: Dictionary = fixtures[i]
		items.append({"id": EntityLabel.club_door(str(fx.get("home", ""))), "kind": "",
			"rect": Rect2(row_rect.position.x, row_rect.position.y, list_w * 0.42, h - 1.0)})
		items.append({"id": EntityLabel.club_door(str(fx.get("away", ""))), "kind": "",
			"rect": Rect2(row_rect.position.x + list_w * 0.52, row_rect.position.y,
				list_w * 0.42, h - 1.0)})
	if shown == 0:
		items.append({"id": "", "kind": "note", "rect": Rect2(x, y, list_w, 18.0),
			"label": "THE DRAW IS SETTLED — THE CEREMONY OPENS ONE PAIR AT A TIME"})
	items.append(LeagueExtra.back_item(touch))
	board.size = vp
	board.settle(items)
	var action: String = "OPEN " + str(view.get("short", "")) if done else "SKIP"
	items.append({"id": "europe:draw:open" if done else "europe:draw:skip",
		"kind": "button", "primary": true, "label": action, "pinned": true,
		"rect": LeagueExtra.primary_rect(vp, ACTION_W, touch)})
	return items


func draw_layer() -> Control:
	return board


func _pots(pots: Array, x: float, y: float, rail: float, touch: bool) -> Array:
	var out: Array = []
	if touch:
		var w: float = (rail - 8.0) * 0.5
		for i in range(pots.size()):
			var col := i % 2
			var row := i / 2
			out.append({"id": "", "kind": "draw_pot", "pot": pots[i], "index": i,
				"rect": Rect2(x + float(col) * (w + 8.0), y + float(row) * 86.0, w, 82.0)})
		return out
	var w: float = (rail - 10.0) * 0.5
	for i in range(pots.size()):
		var col := i % 2
		var row := i / 2
		out.append({"id": "", "kind": "draw_pot", "pot": pots[i], "index": i,
			"rect": Rect2(x + float(col) * (w + 10.0), y + float(row) * 152.0, w, 146.0)})
	return out


static func _pots_height(pots: Array, rail: float, touch: bool) -> float:
	var rows := ceili(float(pots.size()) / 2.0)
	return float(rows) * (86.0 if touch else 152.0)

# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var title := str(view.get("title", "DRAW"))
	var caption := "%s · %s" % [str(view.get("short", "")), str(view.get("stage", ""))]
	var right: float = LeagueExtra.primary_right(vp, ACTION_W, touch)
	LeagueExtra.header(c, vp, fonts, title, caption, right, true, touch)
	var fixtures: Array = view.get("fixtures", [])
	var revealed := int(view.get("revealed", 0))
	var done := bool(view.get("done", false))
	var action: String = "OPEN " + str(view.get("short", "")) if done else "SKIP"
	UiChrome.button(c, cache, LeagueExtra.primary_rect(vp, ACTION_W, touch), action,
		fonts["bold"], true)
	if done:
		UiChrome.text_r(c, vp.x - 24.0 - right, HEADER + 24.0,
			"DRAW SETTLED  ·  " + FixtureCalendar.day_label(str(view.get("date", ""))),
			&"caption", UiChrome.C_DIM, fonts["bold"])
	elif not fixtures.is_empty():
		var shown := mini(revealed, fixtures.size())
		UiChrome.text_r(c, vp.x - 24.0 - right, HEADER + 24.0,
			"REVEALING %d / %d" % [shown, fixtures.size()], &"caption", UiChrome.C_GOLD,
			fonts["bold"])
