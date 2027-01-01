class_name LeagueMarketNewsRows
extends RefCounted


const LAST := 50


static func rows(view: Dictionary) -> Array:
	var out: Array = []
	for raw in view.get("news", []):
		var row: Dictionary = raw
		var id := int(row.get("id", 0))
		if id <= 0:
			continue
		var copy: Dictionary = NewsCopy.compose(row)
		out.append({"id": "news:open:%d" % id, "kind": "step",
			"row": {"date": FixtureCalendar.day_label(str(row.get("date", ""))),
				"label": str(copy.get("headline", ""))}})
		if out.size() >= LAST:
			break
	return out


static func append(items: Array, lane: SheetLane, view: Dictionary, row_h: float) -> void:
	if not view.has("news"):
		return
	lane.caption(items, "RELATED NEWS")
	var built := rows(view)
	if built.is_empty():
		lane.note(items, "NO NEWS COVERAGE YET", 22.0, 6.0)
		return
	for raw in built:
		lane.row(items, raw, row_h, 2.0)
	lane.skip(8.0)
