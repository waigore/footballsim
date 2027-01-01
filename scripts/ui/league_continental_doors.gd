class_name LeagueContinentalDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"comp:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tab:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func save_of(screen: Object) -> LeagueSave:
	if screen.season == null:
		return null
	return screen.season.save


static func open(screen: Object, active: Array, mode: String) -> void:
	if active.is_empty():
		return
	screen.state.europe = {"comp": "", "tab": "", "round": ""}
	LeagueDoors.go(screen, mode)
	screen.refresh()


static func open_stage(screen: Object, competition_id: String, mode: String) -> void:
	if competition_id == "":
		return
	screen.state.europe["comp"] = competition_id
	LeagueDoors.go(screen, mode)
	screen.refresh()


static func press(screen: Object, id: String, prefix: String, stage_mode: String,
		keeps_tab: bool) -> bool:
	if id.begins_with(prefix + "comp:"):
		open_stage(screen, id.substr(prefix.length() + 5), stage_mode)
		return true
	if not id.begins_with(prefix + "tab:"):
		return false
	if keeps_tab:
		screen.state.europe["tab"] = id.substr(prefix.length() + 4)
		screen.refresh()
	return true
