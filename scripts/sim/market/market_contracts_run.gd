class_name MarketContractsRun
extends RefCounted


const SQUAD_CHUNK := 64
const REG_CHUNK := 4
const STEP_BUDGET_USEC := 8000


static func begin(save: LeagueSave, start_date: String = "") -> Dictionary:
	var state := {"phase": "squads", "done": false, "contracts": 0, "clubs": 0,
		"start": start_date, "seed": 0, "save": save, "club_rows": [], "squads": {},
		"potentials": {}, "squad_index": 0, "club_index": 0, "reg_index": 0, "au_index": 0,
		"au_rows": [], "result": {"ok": false, "reason": "no_save", "contracts": 0}, "low": 0}
	if save == null or not save.ensure_open() or not MarketContracts.available():
		state["done"] = true
		return state
	var existing := MarketContracts.active_count()
	if existing > 0:
		state["done"] = true
		state["result"] = {"ok": true, "skipped": true, "contracts": existing, "clubs": 0}
		return state
	var start := start_date
	if start == "":
		start = save.current_date()
	if start == "":
		start = str(save.rules.get("season_start", ""))
	if start == "":
		start = "2026-08-15"
	state["start"] = start
	state["seed"] = int(str(save.meta.get("seed", "0")))
	state["club_rows"] = PLDatabase.rows(
		"SELECT id, competition_id, capacity, country FROM club ORDER BY id;")
	var has_dev := PLDatabase.table_exists("player_development")
	var facts := PLDatabase.row(
		"SELECT COALESCE(MAX(rowid), 0) AS n, "
		+ ("EXISTS(SELECT 1 FROM player_development) AS dev" if has_dev else "0 AS dev")
		+ " FROM player_contract;")
	state["low"] = int(facts.get("n", 0))
	state["has_development"] = int(facts.get("dev", 0)) > 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if not save.meta.has(MarketClauses.MARKER_KEY) \
			and not MarketClauses.set_marker(save, int(state.get("low", 0))):
		PLDatabase.transaction("ROLLBACK;")
		state["done"] = true
		state["result"] = {"ok": false, "reason": "no_marker", "contracts": 0}
		return state
	return state


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	var phase := str(state["phase"])
	if phase == "squads":
		_squads(state, budget_usec)
		return false
	if phase == "loop":
		_insert(state, budget_usec)
		return false
	if phase == "homegrown":
		PLDatabase.execute(
			"UPDATE player SET homegrown_club_id = club_id WHERE homegrown_club_id = '' "
			+ "AND club_id <> '';")
		state["phase"] = "registrations"
		return false
	if phase == "registrations":
		_registrations(state, budget_usec)
		return false
	if phase == "australia":
		_australia(state, budget_usec)
		return false
	PLDatabase.transaction("COMMIT;")
	MarketFinance.invalidate()
	MarketConstraints.after_creation(int(state.get("low", 0)), MarketClauses.top_rowid(),
		int(state.get("seed", 0)))
	state["result"] = {"ok": true, "skipped": false, "contracts": int(state["contracts"]),
		"clubs": int(state["clubs"]), "start": str(state["start"])}
	state["done"] = true
	return true


static func _squads(state: Dictionary, _budget_usec: int) -> void:
	var clubs: Array = state["club_rows"]
	var index := int(state["squad_index"])
	if index < clubs.size():
		var stop := mini(index + SQUAD_CHUNK, clubs.size())
		var chunk: Array = []
		for i in range(index, stop):
			chunk.append(str((clubs[i] as Dictionary)["id"]))
		var marks := ConstraintCommon.marks(chunk.size())
		var squads: Dictionary = state["squads"]
		var rows := PLDatabase.rows(
			"SELECT id, ovr, club_id, pos, role, age, extras FROM player "
			+ "WHERE club_id IN (" + marks + ")"
			+ PlayerRoster.senior() + " ORDER BY club_id, id;", chunk)
		for row in rows:
			var club_id := str(row.get("club_id", ""))
			if not squads.has(club_id):
				squads[club_id] = []
			(squads[club_id] as Array).append(row)
		if bool(state.get("has_development", false)):
			var potentials: Dictionary = state["potentials"]
			for pot_row in PLDatabase.rows(
					"SELECT d.player_id, d.potential FROM player_development d "
					+ "WHERE d.player_id IN (SELECT p.id FROM player p WHERE p.club_id IN ("
					+ marks + ")" + PlayerRoster.senior() + ") AND d.potential > 0;", chunk):
				potentials[str(pot_row.get("player_id", ""))] = int(pot_row.get("potential", 0))
		index = stop
	state["squad_index"] = index
	if index >= clubs.size():
		state["phase"] = "loop"


static func _insert(state: Dictionary, budget_usec: int) -> void:
	var clubs: Array = state["club_rows"]
	var squads: Dictionary = state["squads"]
	var seed := int(state["seed"])
	var start := str(state["start"])
	var started := Time.get_ticks_usec()
	var index := int(state["club_index"])
	var count := int(state["contracts"])
	var filled := int(state["clubs"])
	while index < clubs.size():
		var club: Dictionary = clubs[index]
		var club_id := str(club["id"])
		var squad: Array = squads.get(club_id, [])
		if not squad.is_empty():
			var wages := MarketSalaryCap.fit(str(club.get("competition_id", "")),
				MarketWages.allocate(squad, MarketWages.wage_budget(club)))
			count += MarketContracts._insert_squad(club, squad, wages, seed, start,
				state["potentials"])
			filled += 1
		index += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["club_index"] = index
	state["contracts"] = count
	state["clubs"] = filled
	if index >= clubs.size():
		state["phase"] = "homegrown"
		state["squads"] = {}


static func _registrations(state: Dictionary, _budget_usec: int) -> void:
	var save: LeagueSave = state["save"]
	var full: Array = save.full_actives()
	var season_index := save.season_index()
	var index := int(state["reg_index"])
	if index < full.size():
		var stop := mini(index + REG_CHUNK, full.size())
		var chunk: Array = full.slice(index, stop)
		var marks := ConstraintCommon.marks(chunk.size())
		var sql := "INSERT OR REPLACE INTO player_registration (player_id, competition_id, "
		sql += "club_id, kind, state, reason, deal_id, season_index, u21_exempt, "
		sql += "homegrown_club_id) SELECT p.id, c.competition_id, p.club_id, 'permanent', "
		sql += "'registered', '', '', ?, CASE WHEN p.age > 0 AND p.age < 21 THEN 1 ELSE 0 END, "
		sql += "p.homegrown_club_id FROM player p JOIN club c ON c.id = p.club_id "
		sql += "WHERE c.competition_id IN (" + marks + ")" + PlayerRoster.senior() + ";"
		PLDatabase.execute(sql, [season_index] + chunk)
		index = stop
	state["reg_index"] = index
	if index >= full.size():
		state["phase"] = "australia"


static func _australia(state: Dictionary, budget_usec: int) -> void:
	var save: LeagueSave = state["save"]
	if not state.has("au_loaded"):
		state["au_loaded"] = true
		var leagues: Array = []
		for raw in save.full_actives():
			if MarketAustralia.applies(str(raw)):
				leagues.append(str(raw))
		if leagues.is_empty():
			state["phase"] = "finish"
			return
		state["au_rows"] = PLDatabase.select_in(
			"SELECT id, competition_id FROM club WHERE stub = 0 AND", "competition_id",
			leagues, " ORDER BY id;")
	var rows: Array = state["au_rows"]
	var start := str(state["start"])
	var index := int(state["au_index"])
	if index >= rows.size():
		state["phase"] = "finish"
		return
	var rep: Variant = state.get("au_rep", null)
	if rep == null:
		var row: Dictionary = rows[index]
		rep = MarketRepairRun.begin(str(row["id"]), str(row["competition_id"]), start)
		state["au_rep"] = rep
	if not MarketRepairRun.step(rep, budget_usec):
		return
	state.erase("au_rep")
	index += 1
	state["au_index"] = index
	if index >= rows.size():
		state["phase"] = "finish"
