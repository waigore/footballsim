class_name LeagueBlock
extends RefCounted


const BASE := 36.0

const LINE := 15.0
const TIGHT_BASE := 32.0
const TIGHT_LINE := 14.0
const GUTTER := 16.0
const INSET := LeagueReportCompact.NAME_INSET


static func columns(rect: Rect2) -> Dictionary:
	var place := LeagueReportCompact.bands(rect)
	var away_w: float = float(place["away_w"])
	return {
		"home_x": place["home_x"],
		"away_x": float(place["away_r"]) - away_w,
		"mid_x": place["score_x"],
		"home_w": place["home_w"],
		"away_w": away_w,
	}


static func score_x(rect: Rect2, centered: bool = false) -> float:
	if centered:
		return float(LeagueReportCompact.bands(rect)["score_x"])
	return rect.end.x - 12.0


static func report_of(fixture: Dictionary) -> Dictionary:
	return {"fixture": fixture, "events": fixture.get("events", [])}


static func height(fixture: Dictionary, tight: bool = false) -> float:
	if str(fixture.get("status", "")) != "played":
		return 0.0
	var sides := LeagueRoundup.sides(report_of(fixture))
	var rows := maxi((sides["home"] as Array).size(), (sides["away"] as Array).size())
	return (TIGHT_BASE if tight else BASE) + float(rows) * (TIGHT_LINE if tight else LINE)
