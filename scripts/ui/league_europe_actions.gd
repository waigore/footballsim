class_name LeagueEuropeActions
extends RefCounted

const ACTION_AUTHORITY := {
	"europe:comp:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"europe:draw:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"europe:draw:open": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"europe:draw:skip": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"europe:round:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"europe:tab:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



const STEP := 0.24


static func ids(screen: Object) -> Array:
	var save: LeagueSave = screen.season.save if screen.season != null else null
	return LeagueEurope.active_ids(save)


static func open(screen: Object) -> void:
	var active := ids(screen)
	if active.is_empty():
		return
	screen.state.europe = {"comp": str(active[0]), "tab": "", "round": ""}
	LeagueDoors.go(screen, LeagueScreen.MODE_EUROPE)
	screen.refresh()


static func open_stage(screen: Object, competition_id: String = "") -> void:
	var active := ids(screen)
	if active.is_empty():
		return
	var comp := competition_id
	if comp == "" or not active.has(comp):
		comp = str(active[0])
	screen.state.europe["comp"] = comp
	var stage := LeagueEurope.stage_of(comp)
	if LeagueEurope.KO_ROUNDS.has(stage):
		screen.state.europe["tab"] = "bracket"
	elif stage == LeagueUefa.LEAGUE_STAGE:
		screen.state.europe["tab"] = "table"
	else:
		screen.state.europe["tab"] = "qualifying"
	screen.state.europe["round"] = ""
	LeagueDoors.go(screen, LeagueScreen.MODE_EUROPE_STAGE)
	screen.refresh()


static func open_draw(screen: Object, competition_id: String, round_id: String) -> void:
	var save: LeagueSave = screen.season.save if screen.season != null else null
	var settled := LeagueEuropeDraws.seen(save, competition_id, round_id)
	var count := LeagueEuropeDraws.pairs(competition_id, round_id).size()
	screen.state.europe_draw = {"competition": competition_id, "round": round_id,
		"revealed": count if settled else 0, "done": settled, "t": 0.0}
	LeagueDoors.go(screen, LeagueScreen.MODE_EUROPE_DRAW)
	screen.refresh()


static var ROUTES := {
	"europe:comp:": func(screen: Object, rest: String) -> bool:
		open_stage(screen, rest)
		return true,
	"europe:tab:": func(screen: Object, rest: String) -> bool:
		screen.state.europe["tab"] = rest
		screen.refresh()
		return true,
	"europe:round:": func(screen: Object, rest: String) -> bool:
		screen.state.europe["round"] = rest
		screen.refresh()
		return true,
	"europe:draw:skip": func(screen: Object, _rest: String) -> bool:
		finish(screen)
		return true,
	"europe:draw:open": func(screen: Object, _rest: String) -> bool:
		var comp := str(screen.state.europe_draw.get("competition", ""))
		finish(screen)
		open_stage(screen, comp)
		return true,
	"europe:draw:": func(screen: Object, rest: String) -> bool:
		var parts := rest.split(":")
		if parts.size() >= 2:
			open_draw(screen, str(parts[0]), str(parts[1]))
		return true,
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func finish(screen: Object) -> void:
	var save: LeagueSave = screen.season.save if screen.season != null else null
	var competition_id := str(screen.state.europe_draw.get("competition", ""))
	var round_id := str(screen.state.europe_draw.get("round", ""))
	screen.state.europe_draw["revealed"] = LeagueEuropeDraws.pairs(competition_id, round_id).size()
	screen.state.europe_draw["done"] = true
	LeagueEuropeDraws.mark_seen(save, competition_id, round_id)
	screen.refresh()


static func tick(screen: Object, delta: float) -> bool:
	if screen.mode != LeagueScreen.MODE_EUROPE_DRAW:
		return false
	if bool(screen.state.europe_draw.get("done", false)):
		return false
	var competition_id := str(screen.state.europe_draw.get("competition", ""))
	var round_id := str(screen.state.europe_draw.get("round", ""))
	var count := LeagueEuropeDraws.pairs(competition_id, round_id).size()
	screen.state.europe_draw["t"] = float(screen.state.europe_draw.get("t", 0.0)) + delta
	var step := int(float(screen.state.europe_draw["t"]) / STEP)
	var revealed := int(screen.state.europe_draw.get("revealed", 0))
	if step <= revealed and revealed < count:
		return false
	if count == 0:
		screen.state.europe_draw["done"] = true
		screen.refresh()
		return true
	screen.state.europe_draw["revealed"] = mini(step, count)
	screen.refresh()
	return true
