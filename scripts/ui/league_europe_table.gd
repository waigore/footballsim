class_name LeagueEuropeTable
extends RefCounted


const KINDS := ["eu_legend", "eu_head", "eu_row"]

const ROW_H := 22.0
const ROW_TOUCH_H := 44.0

const MIN_ROW_W := 404.0
const MIN_CLUB_W := 60.0


static func line_h() -> float:
	return maxf(18.0, ceilf(ChromeRhythm.box_h(
		UiTheme.medium(), EuropeChromeParts.NOTE_SIZE)) + 4.0)


static func head_h() -> float:
	return maxf(18.0, ceilf(ChromeRhythm.box_h(
		UiTypography.font(EuropeChromeParts.TABLE_NAME_SIZE),
		EuropeChromeParts.TABLE_NAME_SIZE)) + 4.0)


static func layout(vp: Vector2, view: Dictionary, y: float) -> Array:
	var touch := bool(view.get("touch", false))
	var rows: Array = view.get("table", [])
	var row_w: float = maxf(vp.x - 48.0, MIN_ROW_W)
	var out: Array = []
	out.append({"id": "", "kind": "eu_legend",
		"label": "PTS · GD · GF · AWAY GF · WINS · AWAY WINS · OPPONENTS · DISCIPLINE · COEFFICIENT",
		"rect": Rect2(24.0, y, row_w, line_h())})
	y += line_h()
	if rows.is_empty():
		out.append({"id": "", "kind": "note",
			"label": "THE LEAGUE PHASE OPENS AFTER THE PLAY-OFF ROUND",
			"rect": Rect2(24.0, y, row_w, line_h())})
		return out
	var h: float = ROW_TOUCH_H if touch else ROW_H
	h = maxf(h, ChromeRhythm.box_h(UiTypography.font(EuropeChromeParts.TABLE_NAME_SIZE),
		EuropeChromeParts.TABLE_NAME_SIZE) + 4.0)
	var hh: float = head_h()
	var gap: float = 2.0
	out.append({"id": "", "kind": "eu_head", "sticky": true,
		"table_end": y + hh + gap + float(rows.size()) * h,
		"rect": Rect2(24.0, y, row_w, hh)})
	y += hh + gap
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var position := int(row.get("position", i + 1))
		out.append({"id": "club:" + str(row.get("club_id", "")), "kind": "eu_row", "row": row,
			"zone": LeagueUefaLeaguePhase.zone(position),
			"interested": interest.has(str(row.get("club_id", ""))),
			"rect": Rect2(24.0, y + float(i) * h, row_w, h - 1.0)})
	return out
