class_name LeagueConmebolActions
extends RefCounted

const ACTION_AUTHORITY := {
	"conmebol:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func open(screen: Object) -> void:
	LeagueContinentalDoors.open(screen,
		LeagueConmebol.active_ids(LeagueContinentalDoors.save_of(screen)),
		LeagueScreen.MODE_CONMEBOL)


static func open_stage(screen: Object, competition_id: String) -> void:
	LeagueContinentalDoors.open_stage(screen, competition_id, LeagueScreen.MODE_CONMEBOL_STAGE)


static func press(screen: Object, id: String) -> bool:
	return LeagueContinentalDoors.press(screen, id, "conmebol:", LeagueScreen.MODE_CONMEBOL_STAGE, false)
