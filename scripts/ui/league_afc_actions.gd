class_name LeagueAfcActions
extends RefCounted

const ACTION_AUTHORITY := {
	"afc:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func open(screen: Object) -> void:
	LeagueContinentalDoors.open(screen,
		LeagueAfc.active_ids(LeagueContinentalDoors.save_of(screen)), LeagueScreen.MODE_AFC)


static func open_stage(screen: Object, competition_id: String) -> void:
	LeagueContinentalDoors.open_stage(screen, competition_id, LeagueScreen.MODE_AFC_STAGE)


static func press(screen: Object, id: String) -> bool:
	return LeagueContinentalDoors.press(screen, id, "afc:", LeagueScreen.MODE_AFC_STAGE, true)
