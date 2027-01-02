class_name LeagueCupDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"cup:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cupbracket:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cupdraw:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cupmatch:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cupround:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cups:filter:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"skiptodraw": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func nav(screen: Object, pose: String) -> bool:
	if pose != "cups":
		return false
	LeagueDoors.go(screen, LeagueScreen.MODE_CUPS)
	screen.refresh()
	return true


static var ROUTES := {
	"cup:": Callable(LeagueCupDoors, "open_cup"),
	"cupround:": Callable(LeagueCupDoors, "_open_at").bind(LeagueScreen.MODE_CUP, true),
	"cupbracket:": Callable(LeagueCupDoors, "_open_at").bind(LeagueScreen.MODE_BRACKET, false),
	"cupdraw:": Callable(LeagueCupDoors, "open_draw"),
	"skiptodraw": Callable(LeagueCupDoors, "_skip_draw"),
	"cupmatch:": Callable(LeagueCupDoors, "_open_match"),
	"cups:filter:": Callable(LeagueCupDoors, "_filter"),
}


static func _filter(screen: Object, rest: String) -> bool:
	if not ["all", "full", "fast"].has(rest):
		return true
	if screen.mode == LeagueScreen.MODE_CUP or screen.mode == LeagueScreen.MODE_BRACKET:
		screen.sheets.cup.detail_filter = rest
	else:
		screen.sheets.cups.detail_filter = rest
	screen.refresh()
	return true


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func _skip_draw(screen: Object, _rest: String) -> bool:
	LeagueCupDrawSheet.settle_all(screen)
	screen.refresh()
	return true


static func _open_match(screen: Object, rest: String) -> bool:
	screen.pages.show_report(rest)
	return true


static func split(payload: String) -> Array:
	var parts := payload.split(":")
	return [str(parts[0]), str(parts[1]) if parts.size() > 1 else ""]


static func _open_at(screen: LeagueScreen, payload: String, mode: String, pin: bool) -> bool:
	var parts := split(payload)
	if str(parts[0]) == "":
		return true
	screen.state.cup_focus = str(parts[0])
	if pin or str(parts[1]) != "":
		screen.state.cups_round = str(parts[1])
	screen.state.draw_state = {"shown": 0, "clock": 0.0}
	LeagueDoors.go(screen, mode)
	screen.refresh()
	return true


static func open_cup(screen: LeagueScreen, competition_id: String) -> bool:
	if competition_id == "":
		return true
	screen.state.cup_focus = competition_id
	screen.state.cups_round = ""
	screen.state.draw_state = {"shown": 0, "clock": 0.0}
	LeagueDoors.go(screen, LeagueScreen.MODE_CUP)
	screen.refresh()
	return true


static func open_draw(screen: LeagueScreen, payload: String) -> bool:
	var parts := split(payload)
	screen.state.cup_focus = str(parts[0])
	if screen.state.cup_focus == "":
		return true
	screen.state.cups_round = str(parts[1])
	if str(screen.state.cups_round) == "":
		screen.state.cups_round = LeagueCupState.stage(screen.state.cup_focus)
	var drawn := LeagueCupView.draw(screen.season, screen.state.cup_focus, screen.state.cups_round)
	var pairs := (drawn.get("pairs", []) as Array).size()
	screen.state.draw_state = {"shown": pairs if bool(drawn.get("seen", false)) else 0,
		"clock": 0.0}
	LeagueDoors.go(screen, LeagueScreen.MODE_CUP_DRAW)
	screen.refresh()
	return true


static func tick(screen: LeagueScreen, delta: float) -> bool:
	if screen.mode != LeagueScreen.MODE_CUP_DRAW:
		return false
	if LeagueCupDrawSheet.tick(screen, delta):
		screen.refresh()
		return true
	return false


static func leave_draw(screen: LeagueScreen) -> void:
	if screen.state.cup_focus == "":
		return
	LeagueCupDrawSheet.settle_all(screen)
	LeagueCupView.mark_draw_seen(screen.season, screen.state.cup_focus, str(screen.state.cups_round))
