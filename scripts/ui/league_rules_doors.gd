class_name LeagueRulesDoors
extends RefCounted


const DEFAULT := {"target": "", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}


static func press(screen: Object, id: String) -> bool:
	if id.begins_with("europe:rank:"):
		open(screen, id.substr(12))
		return true
	if id.begins_with("rules:competition:"):
		open(screen, id.substr(18))
		return true
	if id == "rules:open" or id == "rules:qualification":
		open(screen, "")
		return true
	if id == "rules:back":
		LeagueDoors.go_back(screen)
		return true
	if id.begins_with("rules:focus:"):
		focus(screen, id.substr(12))
		return true
	if id.begins_with("rules:rank:"):
		step(screen, id.substr(11))
		return true
	if id.begins_with("rules:cup:"):
		cycle_cup(screen, id.substr(10))
		return true
	if id == "rules:playoff":
		cycle_playoff(screen)
		return true
	if id == "rules:reset":
		reset(screen)
		return true
	return false


static func open(screen: Object, target: String) -> void:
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
	state["target"] = resolved
	if str(state.get("club_id", "")) == "":
		var rows: Array = CompetitionProjection.project(screen.season, resolved).get("rows", [])
		if not rows.is_empty():
			state["club_id"] = str((rows[0] as Dictionary).get("club_id", ""))
			state["rank"] = int((rows[0] as Dictionary).get("position", 1))
	LeagueDoors.go(screen, screen.MODE_RULES)
	screen.refresh()


static func _default_target(screen: Object, save: LeagueSave) -> String:
	if screen.mode == screen.MODE_TABLE and screen.book != null:
		var tab := str(screen.book.table.league_tab)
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
	if save != null and not save.actives.is_empty():
		return str(save.actives[0])
	return "PL"


static func focus(screen: Object, club_id: String) -> void:
	var state: Dictionary = screen.state.rules
	state["club_id"] = club_id
	state["rank"] = _position(screen, club_id)
	screen.refresh()


static func step(screen: Object, direction: String) -> void:
	var state: Dictionary = screen.state.rules
	var rows: Array = CompetitionProjection.project(screen.season, str(state["target"])).get(
		"rows", [])
	var size := rows.size()
	if size == 0:
		return
	var rank := int(state.get("rank", 0))
	if rank <= 0:
		rank = _position(screen, str(state.get("club_id", "")))
	rank += -1 if direction == "down" else 1
	state["rank"] = clampi(rank, 1, size)
	screen.refresh()


static func cycle_cup(screen: Object, cup: String) -> void:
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


static func cycle_playoff(screen: Object) -> void:
	var state: Dictionary = screen.state.rules
	var mode := str(state.get("playoff", ""))
	if mode == "":
		state["playoff"] = "focus"
	elif mode == "focus":
		state["playoff"] = "other"
	else:
		state["playoff"] = ""
	screen.refresh()


static func reset(screen: Object) -> void:
	var state: Dictionary = screen.state.rules
	state["cups"] = {}
	state["playoff"] = ""
	screen.refresh()


static func _position(screen: Object, club_id: String) -> int:
	if club_id == "" or screen.season == null:
		return 1
	var rows: Array = CompetitionProjection.project(screen.season,
		str(screen.state.rules.get("target", ""))).get("rows", [])
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == club_id:
			return int((row as Dictionary).get("position", 1))
	return 1
