class_name LeagueConmebolActions
extends RefCounted


static func open(screen: Object) -> void:
	if screen.season == null or screen.season.save == null:
		return
	var active := LeagueConmebol.active_ids(screen.season.save)
	if active.is_empty():
		return
	screen.state.europe = {"comp": "", "tab": "", "round": ""}
	LeagueDoors.go(screen, LeagueScreen.MODE_CONMEBOL)
	screen.refresh()


static func open_stage(screen: Object, competition_id: String) -> void:
	if competition_id == "":
		return
	screen.state.europe["comp"] = competition_id
	LeagueDoors.go(screen, LeagueScreen.MODE_CONMEBOL_STAGE)
	screen.refresh()


static func press(screen: Object, id: String) -> bool:
	if id.begins_with("conmebol:comp:"):
		open_stage(screen, id.substr(14))
		return true
	if id.begins_with("conmebol:tab:"):
		return true
	return false
