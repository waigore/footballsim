class_name InterestSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP
const FIELD_H := LeagueExtra.FIELD_H
const REMOVE_W := 88.0
const REMOVE_INSET := 96.0

var cache := {}

var hints := DateHints.new()

var strip := InterestBoard.new()

var names := InterestNames.new()

var live := false


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(vp.x, maxf(vp.y, 1.0))
	strip.settle(items, live)


func row_lane(vp: Vector2, view: Dictionary, field_id: String, placeholder: String) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = [LeagueExtra.back_item(touch)]
	var row_h: float = 48.0 if touch else ROW_H
	var lane := SheetLane.new(vp, HEADER + 10.0, row_h, GAP)
	lane.row(items, {"id": field_id, "kind": "field",
		"value": str(view.get("query", "")), "placeholder": placeholder}, field_h(touch), 8.0)
	return items


static func field_h(touch: bool) -> float:
	return UiChrome.tap_h(FIELD_H, touch)


func remove_rect(box: Rect2, row: float, touch: bool) -> Rect2:
	var door_h: float = InterestRows.remove_height(ROW_H - 8.0, touch)
	return Rect2(box.end.x - REMOVE_INSET, box.position.y + (row - door_h) * 0.5,
		REMOVE_W, door_h)


# gd-tools: no cover start

func chrome_header(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		title: String, meta: String) -> void:
	LeagueExtra.header(c, vp, fonts, title, meta, 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
