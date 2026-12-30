class_name MarketFinanceRun
extends RefCounted


const STEP_BUDGET_USEC := 3000
const MAX_BINDS := 700


static func begin(save: LeagueSave) -> Dictionary:
	var state := {"done": false, "save": save, "rows": [], "index": 0, "written": 0,
		"values": [], "binds": [], "date": "", "season_index": 0, "phase": "rows",
		"last_id": "", "result": {"ok": false, "reason": "no_save", "clubs": 0}}
	if save == null or not save.ensure_open() or not MarketFinance.available():
		state["done"] = true
		return state
	if int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM club_finance;").get("n", 0)) > 0:
		state["done"] = true
		state["result"] = {"ok": true, "skipped": true, "clubs": 0}
		return state
	state["date"] = save.current_date()
	state["season_index"] = save.season_index()
	state["phase"] = "rows"
	state["last_id"] = ""
	return state


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	if str(state["phase"]) == "rows":
		var last_id := str(state.get("last_id", ""))
		var page := PLDatabase.rows(
			"SELECT * FROM club WHERE id > ? ORDER BY id LIMIT 400;", [last_id])
		var all_rows: Array = state["rows"]
		all_rows.append_array(page)
		if page.is_empty():
			state["phase"] = "loop"
		else:
			state["last_id"] = str((page[page.size() - 1] as Dictionary).get("id", ""))
			if page.size() < 400:
				state["phase"] = "loop"
		return false
	var save: LeagueSave = state["save"]
	var rows: Array = state["rows"]
	var full: Array = save.full_actives()
	var date := str(state["date"])
	var season_index := int(state["season_index"])
	var started := Time.get_ticks_usec()
	var index := int(state["index"])
	var values: Array = state["values"]
	var binds: Array = state["binds"]
	var written := int(state["written"])
	while index < rows.size():
		var club: Dictionary = rows[index]
		index += 1
		var cid := str(club.get("competition_id", ""))
		if not full.has(cid):
			continue
		var revenue := MarketWages.revenue_anchor(club)
		var clubs := int(save.rules_for(cid).get("clubs", 20))
		values.append("(?, ?, ?, ?, ?, ?, ?)")
		binds.append_array([str(club["id"]), MarketPurse.opening(revenue, cid, clubs),
			MarketPurse.reputation(revenue, 0, clubs), revenue,
			MarketWages.wage_budget(club), date, season_index])
		written += 1
		if binds.size() >= MAX_BINDS:
			break
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["index"] = index
	state["written"] = written
	if not values.is_empty():
		MarketFinance.bootstrap_insert(values, binds)
		state["values"] = []
		state["binds"] = []
	if index < rows.size():
		return false
	state["result"] = {"ok": true, "skipped": false, "clubs": written}
	state["done"] = true
	return true
