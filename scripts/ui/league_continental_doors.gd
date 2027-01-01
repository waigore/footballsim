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


static func open_region(screen: Object, prefix: String) -> void:
	open(screen, _region_ids(screen, prefix), _region_mode(prefix, false))


static func open_stage_region(screen: Object, competition_id: String, prefix: String) -> void:
	open_stage(screen, competition_id, _region_mode(prefix, true))


static func press_region(screen: Object, id: String, prefix: String) -> bool:
	return press(screen, id, prefix, _region_mode(prefix, true), prefix == "afc:")


static func _region_ids(screen: Object, prefix: String) -> Array:
	var save := save_of(screen)
	if prefix == "afc:":
		return LeagueAfc.active_ids(save)
	return LeagueConmebol.active_ids(save)


static func _region_mode(prefix: String, stage: bool) -> String:
	if prefix == "afc:":
		return LeagueScreen.MODE_AFC_STAGE if stage else LeagueScreen.MODE_AFC
	return LeagueScreen.MODE_CONMEBOL_STAGE if stage else LeagueScreen.MODE_CONMEBOL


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
