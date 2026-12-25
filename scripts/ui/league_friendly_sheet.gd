class_name LeagueFriendlySheet
extends RefCounted


const HEADER := LeagueChrome.HEADER
const TIE_H := 44.0
const ROW_H := 22.0
const ROW_TOUCH_H := 44.0
const META_H := 18.0
const BANNER_H := 22.0
const TABLE_KINDS := ["eu_legend", "eu_head", "eu_row", "eu_group", "caption", "eu_caption"]

var hints := DateHints.new()
var names := InterestNames.new()
var board := LeagueFriendlyBoard.new()
var _view := {}
var _standings: Array = []


static func tie_height(touch: bool) -> float:
	return maxf(TIE_H, UiChrome.TAP_H) if touch else TIE_H


static func caption(view: Dictionary) -> String:
	if str(view.get("winner", "")) != "":
		return "WINNER  %s" % str(view["winner"])
	return str(view.get("caption", ""))


func friendly_layer() -> Control:
	return board


func layout(vp: Vector2, view: Dictionary) -> Array:
	_view = view
	_standings = []
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var width := vp.x - 48.0
	var y := HEADER + 10.0
	if bool(view.get("inactive", false)):
		items.append({"id": "", "kind": "note",
			"label": "THIS FRIENDLY TOURNAMENT IS NOT IN THIS SAVE.",
			"rect": Rect2(24.0, y, width, META_H)})
		items.append(LeagueExtra.back_item(touch))
		return items
	y = _overview(items, view, width, y)
	if str(view.get("shape", "")) == LeagueFriendlyView.TABLE:
		y = _table_items(items, view, vp, y, touch)
		items.append({"id": "", "kind": "eu_group", "label": "FIXTURES & RESULTS",
			"rect": Rect2(24.0, y, maxf(width, LeagueEuropeTable.MIN_ROW_W), META_H)})
		y += 22.0
	y = _rounds(items, view, view.get("rounds", []) as Array, width, y, touch)
	items.append(LeagueExtra.back_item(touch))
	for item in items:
		if TABLE_KINDS.has(str((item as Dictionary).get("kind", ""))):
			_standings.append(item)
	return items


func settle(items: Array, vp: Vector2) -> void:
	names.clear()
	var table := str(_view.get("shape", "")) == LeagueFriendlyView.TABLE
	var parts := {"table": table, "strip": [], "standings": _standings if table else []}
	for item in items:
		if not table or not TABLE_KINDS.has(str((item as Dictionary).get("kind", ""))):
			(parts["strip"] as Array).append(item)
	board.names = names
	board.size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	board.settle(parts, _view, vp)
	for zone in board.name_zones():
		names.add(zone["rect"] as Rect2, str(zone["club_id"]))
	for item in (parts["standings"] as Array):
		if str((item as Dictionary).get("kind", "")) != "eu_row":
			continue
		var row: Dictionary = item["row"]
		var rect: Rect2 = item["rect"]
		names.add(Rect2(rect.position.x + 40.0, rect.position.y,
			maxf(rect.size.x - 40.0, 12.0), rect.size.y), str(row.get("club_id", "")))


func _overview(items: Array, view: Dictionary, width: float, y: float) -> float:
	var host_line := str(view.get("host_line", ""))
	if host_line != "":
		items.append({"id": "", "kind": "note", "label": host_line,
			"rect": Rect2(24.0, y, width, META_H)})
		y += 22.0
	if bool(view.get("complete", false)) and str(view.get("winner", "")) != "":
		items.append({"id": "", "kind": "field",
			"label": "WINNER  %s" % str(view.get("winner", "")).to_upper(),
			"rect": Rect2(24.0, y, width, BANNER_H)})
		y += 28.0
	var scoring := str(view.get("scoring_note", ""))
	if scoring != "":
		items.append({"id": "", "kind": "note", "label": scoring,
			"rect": Rect2(24.0, y, width, META_H)})
		y += 22.0
	return y


func _table_items(items: Array, view: Dictionary, vp: Vector2, y: float,
		touch: bool) -> float:
	var rows: Array = view.get("table", [])
	if rows.is_empty():
		return y
	var row_w: float = maxf(vp.x - 48.0, LeagueEuropeTable.MIN_ROW_W)
	var step: float = ROW_TOUCH_H if touch else ROW_H
	items.append({"id": "", "kind": "eu_group", "label": "STANDINGS",
		"rect": Rect2(24.0, y, row_w, META_H)})
	y += 22.0
	items.append({"id": "", "kind": "eu_head", "sticky": true,
		"table_end": y + 20.0 + float(rows.size()) * step,
		"rect": Rect2(24.0, y, row_w, META_H)})
	y += 20.0
	for raw in rows:
		var row: Dictionary = raw
		var club_id := str(row.get("club_id", ""))
		items.append({"id": EntityLabel.club_door(club_id), "kind": "eu_row", "row": row,
			"zone": "", "interested": false, "rect": Rect2(24.0, y, row_w, step)})
		y += step
	return y + 10.0


func _rounds(items: Array, view: Dictionary, rounds: Array, width: float, y: float,
		touch: bool) -> float:
	var row_h := tie_height(touch)
	var table := str(view.get("shape", "")) == LeagueFriendlyView.TABLE
	var row_w: float = maxf(width, LeagueEuropeTable.MIN_ROW_W) if table else width
	for raw in rounds:
		var row: Dictionary = raw
		items.append({"id": "", "kind": "round", "round": row,
			"rect": Rect2(24.0, y, row_w, META_H)})
		y += 22.0
		var ties: Array = row.get("ties", [])
		if ties.is_empty():
			items.append({"id": "", "kind": "note",
				"label": "TIES ARE DRAWN WHEN THE PREVIOUS ROUND SETTLES.",
				"rect": Rect2(24.0, y, row_w, META_H)})
			y += 24.0
		for raw_tie in ties:
			var tie: Dictionary = raw_tie
			var played := str(tie.get("played_fixture", ""))
			items.append({"id": ("match:" + played) if played != "" else "",
				"kind": "tie", "tie": tie,
				"rect": Rect2(24.0, y, row_w, row_h)})
			y += row_h + 3.0
		y += 8.0
	return y


# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, str(view.get("name", "FRIENDLY CUP")),
		caption(view), 0.0, true, bool(view.get("touch", false)))

# gd-tools: no cover end
