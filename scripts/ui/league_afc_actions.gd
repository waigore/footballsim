class_name LeagueAfcActions
extends RefCounted


static func open(screen: Object) -> void:
	if screen.season == null or screen.season.save == null:
		return
	if LeagueAfc.active_ids(screen.season.save).is_empty():
		return
	screen.state.europe = {"comp": "", "tab": "", "round": ""}
	LeagueDoors.go(screen, LeagueModes.MODE_AFC)
	screen.refresh()


static func open_stage(screen: Object, competition_id: String) -> void:
	if competition_id == "":
		return
	screen.state.europe["comp"] = competition_id
	LeagueDoors.go(screen, LeagueModes.MODE_AFC_STAGE)
	screen.refresh()


static func press(screen: Object, id: String) -> bool:
	if id.begins_with("afc:comp:"):
		open_stage(screen, id.substr(9))
		return true
	if id.begins_with("afc:tab:"):
		screen.state.europe["tab"] = id.substr(8)
		screen.refresh()
		return true
	return false
