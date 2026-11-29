class_name LeagueReportActions
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id.begins_with(LeagueReportSheet.ALL_CHIP):
		var comp := id.substr(LeagueReportSheet.ALL_CHIP.length())
		screen.state.report_filter["league"] = "" \
			if str(screen.state.report_filter.get("league", "")) == comp else comp
		screen.refresh()
		return true
	if id == LeagueReportSheet.INTEREST_CHIP:
		screen.state.report_filter["interest"] = not bool(screen.state.report_filter.get("interest", false))
		screen.refresh()
		return true
	return false


static func reset(screen: LeagueScreen) -> void:
	screen.state.report_filter = {"league": "", "interest": false}
