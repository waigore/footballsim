class_name YouthIntakeRun
extends RefCounted


const STEP_BUDGET_USEC := 6000


static func begin(save: LeagueSave, season_index: int, date: String,
		competitions: Array = []) -> Dictionary:
	var state := {"done": false, "save": save, "season_index": season_index, "date": date,
		"seed": 0, "scoped": not competitions.is_empty(), "competitions": competitions,
		"full": [], "rows": [], "index": 0, "clubs": 0, "players": 0, "by_club": {},
		"grades": {}, "phase": "names",
		"result": {"ok": false, "reason": "no_save", "clubs": 0, "players": 0}}
	if save == null or not save.ensure_open():
		state["done"] = true
		return state
	if date == "":
		date = save.current_date()
		state["date"] = date
	state["seed"] = int(str(save.meta.get("seed", "0")))
	state["full"] = save.full_actives()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	return state


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	var phase := str(state["phase"])
	if phase == "names":
		YouthIntake.names()
		state["grades"] = YouthIntake.grades_map()
		state["phase"] = "rows"
		return false
	if phase == "rows":
		var last_id := str(state.get("last_id", ""))
		var page := PLDatabase.rows(
			"SELECT * FROM club WHERE id > ? ORDER BY id LIMIT 400;", [last_id])
		var rows: Array = state["rows"]
		rows.append_array(page)
		if page.is_empty():
			state["phase"] = "loop"
		else:
			state["last_id"] = str((page[page.size() - 1] as Dictionary).get("id", ""))
			if page.size() < 400:
				state["phase"] = "loop"
		return false
	var rows: Array = state["rows"]
	var index := int(state["index"])
	var started := Time.get_ticks_usec()
	var scoped := bool(state["scoped"])
	var competitions: Array = state["competitions"]
	var full: Array = state["full"]
	var save: LeagueSave = state["save"]
	var seed := int(state["seed"])
	var season_index := int(state["season_index"])
	var date := str(state["date"])
	var clubs := int(state["clubs"])
	var players := int(state["players"])
	var by_club: Dictionary = state["by_club"]
	var grades: Dictionary = state["grades"]
	while index < rows.size():
		var club: Dictionary = rows[index]
		index += 1
		var cid := str(club.get("competition_id", ""))
		if scoped and not competitions.has(cid):
			continue
		if not scoped and not full.has(cid):
			continue
		if int(club.get("stub", 0)) == 1:
			continue
		var club_id := str(club["id"])
		var count := YouthIntake.intake_count(club_id, seed, season_index)
		var made := YouthIntake._club(save, club, count, seed, season_index, date, grades)
		if made > 0:
			clubs += 1
			players += made
			by_club[club_id] = made
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["index"] = index
	state["clubs"] = clubs
	state["players"] = players
	if index < rows.size():
		return false
	PLDatabase.transaction("COMMIT;")
	MarketFinance.invalidate()
	PLRepository.shared().invalidate()
	state["result"] = {"ok": true, "clubs": clubs, "players": players, "by_club": by_club,
		"date": date}
	state["done"] = true
	return true
