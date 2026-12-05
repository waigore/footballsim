class_name LeaguePlanRows
extends RefCounted


const KICK_SIZE := 10

const CHIP_W := 68.0

const CHIP_INSET := 72.0

const STATUS_SIZE := KICK_SIZE


static func status_text(fixture: Dictionary) -> String:
	if bool(fixture.get("live", false)):
		return "LIVE"
	if str(fixture.get("status", "")) != "played":
		return ""
	var reason := str(fixture.get("result_kind", ""))
	if reason == MatchFloor.REASON_SIDE:
		return "FORFEIT"
	if reason == MatchFloor.REASON_BOTH:
		return "VOID"
	return "FT"


static func token(fixture: Dictionary) -> String:
	var status := status_text(fixture)
	if status != "":
		return status
	return str(fixture.get("kickoff_time", ""))


static func status_ink(fixture: Dictionary) -> StringName:
	var reason := str(fixture.get("result_kind", ""))
	if reason != "":
		return &"soft"
	return &"gold"


static func kick_lead(kickoff: String, font: Font) -> float:
	if kickoff == "":
		return 0.0
	return maxf(LeagueReportCompact.KICK_INSET * 2.0
		+ InterestNames.width(font, kickoff, STATUS_SIZE)
		- LeagueReportCompact.NAME_INSET, 0.0)


static func reserves(fixture: Dictionary) -> Array:
	var out: Array = [""]
	var status := status_text(fixture)
	if status != "":
		out.append(status)
	var kick := str(fixture.get("kickoff_time", ""))
	if kick != "":
		out.append(kick)
	return out


static func gutter(plan: Array) -> float:
	var widest := 0.0
	for fx in plan:
		for token_text in reserves(fx as Dictionary):
			var text := str(token_text)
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
