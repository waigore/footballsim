class_name LeagueConmebolActions
extends RefCounted

const ACTION_AUTHORITY := {
	"conmebol:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func open(screen: Object) -> void:
	LeagueContinentalDoors.open_region(screen, "conmebol:")


static func press(screen: Object, id: String) -> bool:
	return LeagueContinentalDoors.press_region(screen, id, "conmebol:")
