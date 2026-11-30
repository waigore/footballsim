class_name LeagueBlock
extends RefCounted


const BASE := 36.0

const LINE := 15.0
const TIGHT_BASE := 32.0
const TIGHT_LINE := 14.0
const GUTTER := 16.0
const INSET := 10.0


static func columns(rect: Rect2) -> Dictionary:
	var mid := rect.position.x + rect.size.x * 0.5
	var away_x := mid + GUTTER * 0.5
	return {
		"home_x": rect.position.x + INSET,
		"away_x": away_x,
		"mid_x": mid,
		"home_w": maxf(rect.size.x * 0.5 - INSET - GUTTER, 60.0),
		"away_w": maxf(rect.end.x - away_x - INSET, 60.0),
	}


static func score_x(rect: Rect2, centered: bool = false) -> float:
	if centered:
		return float(columns(rect)["mid_x"])
	return rect.end.x - 12.0


static func report_of(fixture: Dictionary) -> Dictionary:
	return {"fixture": fixture, "events": fixture.get("events", [])}


static func height(fixture: Dictionary, tight: bool = false) -> float:
	if str(fixture.get("status", "")) != "played":
		return 0.0
	var sides := LeagueRoundup.sides(report_of(fixture))
	var rows := maxi((sides["home"] as Array).size(), (sides["away"] as Array).size())
	return (TIGHT_BASE if tight else BASE) + float(rows) * (TIGHT_LINE if tight else LINE)
