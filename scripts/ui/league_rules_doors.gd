class_name LeagueRulesDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"europe:rank:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:competition:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:cup:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:focus:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:open": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:playoff": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:qualification": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:rank:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"rules:reset": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



const DEFAULT := {"target": "", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}


static var ROUTES := {
	"europe:rank:": Callable(LeagueRulesDoors, "open"),
	"rules:competition:": Callable(LeagueRulesDoors, "open"),
	"rules:open": Callable(LeagueRulesDoors, "open"),
	"rules:qualification": Callable(LeagueRulesDoors, "open"),
	"rules:back": Callable(LeagueRulesDoors, "_back"),
	"rules:focus:": Callable(LeagueRulesDoors, "focus"),
	"rules:rank:": Callable(LeagueRulesDoors, "step"),
	"rules:cup:": Callable(LeagueRulesDoors, "cycle_cup"),
	"rules:playoff": Callable(LeagueRulesDoors, "cycle_playoff"),
	"rules:reset": Callable(LeagueRulesDoors, "reset"),
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func _back(screen: Object, _rest: String) -> bool:
	LeagueDoors.go_back(screen)
	return true


static func open(screen: Object, target: String) -> bool:
	var save: LeagueSave = screen.season.save if screen.season != null else null
	var resolved := target
	if resolved == "":
		resolved = _default_target(screen, save)
	var state: Dictionary = screen.state.rules
	if str(state.get("target", "")) != resolved:
		state["cups"] = {}
		state["playoff"] = ""
		state["club_id"] = ""
		state["rank"] = 0
		state["active"] = false
	state["target"] = resolved
	if str(state.get("club_id", "")) == "":
		var rows: Array = CompetitionProjection.project(screen.season, resolved).get("rows", [])
		if not rows.is_empty():
			state["club_id"] = str((rows[0] as Dictionary).get("club_id", ""))
			state["rank"] = int((rows[0] as Dictionary).get("position", 1))
	LeagueDoors.go(screen, screen.MODE_RULES)
	screen.refresh()
	return true


static func _default_target(screen: Object, save: LeagueSave) -> String:
	if screen.mode == screen.MODE_TABLE:
		var tab := str(screen.sheets.book.table.league_tab)
		if tab != "":
			return tab
	if screen.mode == screen.MODE_EUROPE or screen.mode == screen.MODE_EUROPE_STAGE:
		var comp := str(screen.state.europe.get("comp", ""))
		if comp in ["UCL", "UEL", "UECL"]:
			return comp
	if screen.mode == screen.MODE_CONMEBOL or screen.mode == screen.MODE_CONMEBOL_STAGE:
		for cid in LeagueConmebol.IDS:
			if save != null and LeagueConmebol.active_ids(save).has(str(cid)):
				return str(cid)
	if screen.mode == screen.MODE_AFC or screen.mode == screen.MODE_AFC_STAGE:
		for cid in LeagueAfc.IDS:
			if save != null and LeagueAfc.active_ids(save).has(str(cid)):
				return str(cid)
	if save != null and not save.actives.is_empty():
		return str(save.actives[0])
	return "PL"


static func focus(screen: Object, club_id: String) -> bool:
	var state: Dictionary = screen.state.rules
	state["club_id"] = club_id
	state["rank"] = _position(screen, club_id)
	state["active"] = false
	screen.refresh()
	return true


static func step(screen: Object, direction: String) -> bool:
	var state: Dictionary = screen.state.rules
	var rows: Array = CompetitionProjection.project(screen.season, str(state["target"])).get(
		"rows", [])
	if rows.is_empty():
		return true
	var rank := int(state.get("rank", 0))
	if rank <= 0:
		rank = _position(screen, str(state.get("club_id", "")))
	var span: Vector2i = LeagueRulesSheet.rank_limits(rows, str(state.get("club_id", "")))
	var next: int = rank + (-1 if direction == "down" else 1)
	if next < span.x or next > span.y:
		return true
	state["rank"] = next
	state["active"] = true
	screen.refresh()
	return true


static func cycle_cup(screen: Object, cup: String) -> bool:
	var state: Dictionary = screen.state.rules
	var cups: Dictionary = state.get("cups", {})
	var mode := str(cups.get(cup, ""))
	if mode == "":
		cups[cup] = "cascade"
	elif mode == "cascade":
		cups[cup] = "focus"
	elif mode == "focus":
		cups[cup] = "outside"
	else:
		cups.erase(cup)
	state["cups"] = cups
	screen.refresh()
	return true


static func cycle_playoff(screen: Object, _rest: String = "") -> bool:
	var state: Dictionary = screen.state.rules
	var mode := str(state.get("playoff", ""))
	if mode == "":
		state["playoff"] = "focus"
	elif mode == "focus":
		state["playoff"] = "other"
	else:
		state["playoff"] = ""
	screen.refresh()
	return true


static func reset(screen: Object, _rest: String = "") -> bool:
	var state: Dictionary = screen.state.rules
	state["cups"] = {}
	state["playoff"] = ""
	state["active"] = false
	state["rank"] = _position(screen, str(state.get("club_id", "")))
	screen.refresh()
	return true


static func _position(screen: Object, club_id: String) -> int:
	if club_id == "" or screen.season == null:
		return 1
	var rows: Array = CompetitionProjection.project(screen.season,
		str(screen.state.rules.get("target", ""))).get("rows", [])
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == club_id:
			return int((row as Dictionary).get("position", 1))
	return 1
