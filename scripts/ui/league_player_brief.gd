class_name LeaguePlayerBrief
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP


var hints := DateHints.new()


static func has_updates(season: LeagueSeason) -> bool:
	if season == null or season.record == null:
		return false
	return season.record.player_interest.has_pending_updates()


static func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var lane := SheetLane.new(vp, HEADER + 16.0, ROW_H, GAP)
	var rows: Array = view.get("updates", [])
	for row in rows:
		var head := "%s · %d · %s" % [str(row.get("player_name", "")),
			int(row.get("age", 0)), str(row.get("last_club_name", ""))]
		lane.row(items, {"id": "", "kind": "note", "label": head})
		lane.row(items, {"id": "", "kind": "caption", "label": "RETIRED · REMOVED FROM SHORTLIST"})
	var door_h: float = UiChrome.tap_h(LeagueExtra.ROW_H, touch)
	var band := lane.rect(door_h)
	items.append({"id": "pbrief:continue", "kind": "button", "label": "CONTINUE",
		"primary": true, "pinned": true,
		"rect": Rect2(band.end.x - 200.0, band.position.y, 200.0, door_h)})
	items.append({"id": "pbrief:open", "kind": "button", "label": "PLAYERS OF INTEREST",
		"rect": Rect2(band.end.x - 420.0, band.position.y, 210.0, door_h)})
	return items

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "PLAYERS OF INTEREST · SEASON UPDATE",
		"%d RETIRED" % (view.get("updates", []) as Array).size(), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
