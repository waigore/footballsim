class_name LeaguePlanRows
extends RefCounted


const KICK_SIZE := 10

const CHIP_W := 68.0

const CHIP_INSET := 72.0


static func token(fixture: Dictionary) -> String:
	var kick := str(fixture.get("kickoff_time", ""))
	if kick != "":
		return kick
	return "FT" if str(fixture.get("status", "")) == "played" else ""


static func kick_lead(kickoff: String, font: Font) -> float:
	if kickoff == "":
		return 0.0
	return maxf(LeagueReportCompact.KICK_INSET * 2.0
		+ InterestNames.width(font, kickoff, KICK_SIZE)
		- LeagueReportCompact.NAME_INSET, 0.0)


static func gutter(plan: Array) -> float:
	var widest := 0.0
	for fx in plan:
		var text := token(fx as Dictionary)
		widest = maxf(widest, kick_lead(text, UiTheme.bold()))
		widest = maxf(widest, kick_lead(text, UiTheme.medium()))
	return widest


static func chip_trail() -> float:
	return CHIP_INSET + 4.0 - LeagueReportCompact.NAME_INSET


static func chip_rect(cell: Rect2) -> Rect2:
	return Rect2(cell.end.x - CHIP_INSET, cell.position.y + 2.0, CHIP_W, cell.size.y - 4.0)


static func band(rect: Rect2, lead: float = 0.0, trail: float = 0.0) -> Dictionary:
	return LeagueReportCompact.bands(rect, lead, trail)


static func clubs_x(rect: Rect2, kickoff: String, font: Font) -> float:
	return float(band(rect, kick_lead(kickoff, font))["home_x"])
