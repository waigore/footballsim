class_name DevelopmentBootstrapRun
extends RefCounted


const STEP_BUDGET_USEC := 4000
const COMP_CHUNK := 2
const FLUSH_ROWS := 300
const ACADEMY_CHUNK := 400


static func begin(save: LeagueSave) -> Dictionary:
	var state := {"done": false, "save": save, "phase": "index", "seed": 0, "full": [],
		"clubs": 0, "players": 0, "academy_rows": [], "academy_index": 0,
		"academy_out": [], "grades": {}, "comp_index": 0, "page": [], "page_index": 0,
		"development": [], "history": [], "ok": true, "academy_only": false,
		"result": {"ok": false, "reason": "no_save", "clubs": 0, "players": 0}}
	if save == null or not save.ensure_open():
		state["done"] = true
		return state
	if not PLDatabase.table_exists("club_academy"):
		state["done"] = true
		state["result"] = {"ok": false, "reason": "no_tables", "clubs": 0, "players": 0}
		return state
	state["seed"] = int(str(save.meta.get("seed", "0")))
	state["full"] = save.full_actives()
	var anchor := save.current_date()
	state["anchor"] = anchor
	state["month_key"] = anchor.substr(0, 7) if anchor != "" else "1970-01"
	PLDatabase.transaction("BEGIN TRANSACTION;")
	return state


static func begin_academy(save: LeagueSave) -> Dictionary:
	var state := begin(save)
	if not bool(state.get("done", false)):
		state["academy_only"] = true
	return state


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	var phase := str(state["phase"])
	if phase == "index":
		PLDatabase.execute(LeagueSaveDdlDevelopment.ROSTER_INDEX)
		state["academy_rows"] = PLDatabase.rows(
			"SELECT c.id, c.competition_id, f.reputation FROM club c "
			+ "JOIN club_finance f ON f.club_id = c.id WHERE c.stub = 0 ORDER BY c.id;")
		state["phase"] = "academy"
		return false
	if phase == "academy":
		_academy(state, budget_usec)
		if bool(state["academy_only"]) and str(state["phase"]) != "academy":
			_commit(state)
			return true
		return false
	if phase == "grades":
		state["grades"] = DevelopmentBootstrap._grades_map()
		state["phase"] = "players"
		return false
	if phase == "players":
		_players(state, budget_usec)
		return false
	_commit(state)
	return true


static func _commit(state: Dictionary) -> void:
	PLDatabase.transaction("COMMIT;")
	state["result"] = {"ok": bool(state["ok"]), "clubs": int(state["clubs"]),
		"players": int(state["players"])}
	state["done"] = true


static func _academy(state: Dictionary, budget_usec: int) -> void:
	var save: LeagueSave = state["save"]
	var seed := int(state["seed"])
	var full: Array = state["full"]
	var rows: Array = state["academy_rows"]
	var out: Array = state["academy_out"]
	var started := Time.get_ticks_usec()
	var index := int(state["academy_index"])
	while index < rows.size():
		var row: Dictionary = rows[index]
		index += 1
		var cid := str(row.get("competition_id", ""))
		if not full.has(cid):
			continue
		var grades := DevelopmentBootstrap.grades_for(str(row.get("id", "")),
			int(row.get("reputation", 0)), seed)
		out.append([str(row.get("id", "")), grades["facilities"], grades["coaching"],
			grades["mentoring"]])
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
		if out.size() >= ACADEMY_CHUNK:
			break
	state["academy_index"] = index
	if not out.is_empty():
		PLDatabase.insert_many("club_academy",
			["club_id", "facilities", "coaching", "mentoring"], out, "IGNORE")
		state["clubs"] = int(state["clubs"]) + out.size()
		state["academy_out"] = []
	if index >= rows.size():
		state["academy_rows"] = []
		state["phase"] = "grades"


static func _players(state: Dictionary, budget_usec: int) -> void:
	var page: Array = state["page"]
	var full: Array = state["full"]
	var comp_index := int(state["comp_index"])
	if page.is_empty():
		if comp_index >= full.size():
			if not (state["development"] as Array).is_empty():
				_flush(state)
				return
			state["phase"] = "finish"
			return
		_fetch_page(state, comp_index)
		return
	var started := Time.get_ticks_usec()
	var save: LeagueSave = state["save"]
	var seed := int(state["seed"])
	var academy: Dictionary = state["grades"]
	var development: Array = state["development"]
	var history: Array = state["history"]
	var page_index := int(state["page_index"])
	var players := int(state["players"])
	while page_index < page.size():
		var row: Dictionary = page[page_index]
		page_index += 1
		var subs := DevelopmentBootstrap._json(row.get("subs"))
		if subs.is_empty():
			continue
		var role := str(row.get("role", ""))
		var ovr := int(row.get("ovr", 1))
		var age := int(row.get("age", 24))
		var peak := DevelopmentSeed.peak_age(str(row.get("id", "")), role, seed)
		var potential := int(DevelopmentSeed.potential(ovr, peak, float(age), seed,
			str(row.get("id", ""))))
		if str(row.get("roster", "senior")) == "academy":
			var grades: Dictionary = academy.get(str(row.get("club_id", "")),
				{"facilities": 3, "coaching": 3, "mentoring": 3})
			potential = DevelopmentSeed.youth_potential(ovr, int(grades["facilities"]),
				int(grades["coaching"]), seed, str(row.get("id", "")),
				str(row.get("nationality", "")))
		development.append(DevelopmentBootstrap._development_row(save, seed, row, subs,
			potential, str(state["month_key"]), str(state["anchor"])))
		history.append([str(row.get("id", "")), str(state["month_key"]), float(age), ovr])
		players += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["page_index"] = page_index
	state["players"] = players
	if page_index >= page.size():
		state["page"] = []
		state["page_index"] = 0
	if development.size() >= FLUSH_ROWS:
		_flush(state)


static func _fetch_page(state: Dictionary, comp_index: int) -> void:
	var full: Array = state["full"]
	var stop := mini(comp_index + COMP_CHUNK, full.size())
	var chunk: Array = full.slice(comp_index, stop)
	var marks := ConstraintCommon.marks(chunk.size())
	state["page"] = PLDatabase.rows(
		"SELECT p.id, p.role, p.ovr, p.age, p.subs, p.date_of_birth, p.roster, p.club_id, "
		+ "p.nationality, c.competition_id FROM player p JOIN club c ON c.id = p.club_id "
		+ "LEFT JOIN player_development d ON d.player_id = p.id "
		+ "WHERE d.player_id IS NULL AND c.competition_id IN (" + marks + ");", chunk)
	state["page_index"] = 0
	state["comp_index"] = stop


static func _flush(state: Dictionary) -> void:
	var development: Array = state["development"]
	var history: Array = state["history"]
	if not development.is_empty():
		var ok := PLDatabase.insert_many("player_development",
			["player_id", "potential", "peak_age", "curve_seed", "dob_fallback", "base_ovr",
				"sub_exact", "sub_ceiling", "sub_floor"], development, "REPLACE")
		if not ok:
			state["ok"] = false
	if not history.is_empty():
		var ok_hist := PLDatabase.insert_many("player_development_history",
			["player_id", "month_key", "age_years", "ovr"], history, "REPLACE")
		if not ok_hist:
			state["ok"] = false
	state["development"] = []
	state["history"] = []
