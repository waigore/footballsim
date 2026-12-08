class_name LeagueSideTable
extends RefCounted


const ROW_H := 19.0
const EUROPE_GAP := 6.0

const ROWS := 20


const CLUB_MIN := 100.0
const CLUB_SHARE := 0.24

var cache := {}


static func box(vp: Vector2, plan_right: float) -> Rect2:
	var tx := plan_right + 22.0
	return Rect2(tx, 0.0, vp.x - tx - 24.0, ROW_H)


static func places(box: Rect2) -> Dictionary:
	return LeagueColumns.of(box, LeagueColumns.COMPACT_COLS, CLUB_MIN, CLUB_SHARE)


static func layout(rows: Array, rules: Dictionary, interest: Dictionary, box: Rect2,
		top: float) -> Array:
	var items: Array = []
	var rail := places(box)
	var y := top
	for i in range(mini(rows.size(), ROWS)):
		if i == 6:
			y += EUROPE_GAP
		var row: Dictionary = rows[i]
		var club := str(row["club_id"])
		items.append({
			"id": "club:" + club, "kind": "table_row",
			"rect": Rect2(box.position.x, y, box.size.x, ROW_H), "row": row,
			"flag": EntityLabel.club_flag(club),
			"zone": LeagueTableChrome.zone_for(row, rules),
			"places": rail, "interested": interest.has(club),
		})
		y += ROW_H
	return items
