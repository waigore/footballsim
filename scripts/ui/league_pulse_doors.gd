class_name LeaguePulseDoors
extends RefCounted


static var ROUTES := {
	"pulse:teams": func(screen: Object, _rest: String) -> bool:
		screen.state.interest_query = ""
		LeagueDoors.go(screen, LeagueScreen.MODE_INTEREST)
		screen.refresh()
		return true,
	"pulse:lens:": func(screen: Object, rest: String) -> bool:
		if rest == WorldPulse.LENS_WORLD or rest == WorldPulse.LENS_MY_TEAMS:
			screen.state.pulse_lens = rest
		screen.refresh()
		return true,
	"pulse:cat:": func(screen: Object, rest: String) -> bool:
		if WorldPulse.CATEGORIES.has(rest):
			screen.state.pulse_category = rest
		screen.refresh()
		return true,
}


static func press(screen: Object, id: String) -> bool:
	if not id.begins_with("pulse:"):
		return false
	if str(screen.mode) != LeagueScreen.MODE_PULSE:
		return false
	if ROUTES.has(id):
		return bool((ROUTES[id] as Callable).call(screen, ""))
	for token in ROUTES:
		var key := str(token)
		if key.ends_with(":") and id.begins_with(key):
			return bool((ROUTES[token] as Callable).call(screen, id.substr(key.length())))
	return false
