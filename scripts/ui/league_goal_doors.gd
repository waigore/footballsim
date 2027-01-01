class_name LeagueGoalDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"goal:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func press(screen: Object, id: String) -> bool:
	if not id.begins_with("goal:"):
		return false
	play(screen, int(id.substr(5)))
	return true


static func play(screen, index: int) -> void:
	if screen.mode != screen.MODE_REPORT or screen.clip_loading or not has_clip(screen, index):
		return
	var fixture: Dictionary = screen.state.report.get("fixture", {})
	screen.goal_highlight_requested.emit(str(fixture.get("id", "")), index)


static func has_clip(screen, index: int) -> bool:
	for row in screen.state.report.get("highlights", []):
		if int(row.get("goal_index", -1)) == index:
			return true
	return false
