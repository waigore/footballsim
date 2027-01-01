class_name LeagueReportActions
extends RefCounted

const ACTION_AUTHORITY := {
	"match:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"resultinterest": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"resultleague:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func press(screen: Object, id: String) -> bool:
	if id.begins_with("match:"):
		screen.pages.show_report(id.substr(6))
		return true
	if id.begins_with(LeagueReportFilters.ALL_CHIP):
		var comp := id.substr(LeagueReportFilters.ALL_CHIP.length())
		screen.state.report_filter["league"] = "" \
			if str(screen.state.report_filter.get("league", "")) == comp else comp
		screen.refresh()
		return true
	if id == LeagueReportFilters.INTEREST_CHIP:
		screen.state.report_filter["interest"] = not bool(screen.state.report_filter.get("interest", false))
		screen.refresh()
		return true
	return false


static func reset(screen: LeagueScreen) -> void:
	screen.state.report_filter = {"league": "", "interest": false}
