class_name LeaguePulseDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"pulse:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pulse:cat:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pulse:lens:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pulse:teams": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static var ROUTES := {
	"pulse:teams": func(screen: Object, _rest: String) -> bool:
		LeagueDoors.go(screen, LeagueScreen.MODE_INTEREST)
		screen.refresh()
		return true,
	"pulse:lens:": func(screen: Object, rest: String) -> bool:
		if rest == WorldPulse.LENS_WORLD or rest == WorldPulse.LENS_MY_TEAMS:
			screen.set_meta("pulse_lens", rest)
		screen.refresh()
		return true,
	"pulse:cat:": func(screen: Object, rest: String) -> bool:
		if WorldPulse.CATEGORIES.has(rest):
			screen.set_meta("pulse_category", rest)
		screen.refresh()
		return true,
}


static func press(screen: Object, id: String) -> bool:
	if not id.begins_with("pulse:"):
		return false
	if str(screen.mode) != LeagueScreen.MODE_PULSE:
		return false
	return DoorRoutes.press(ROUTES, screen, id)
