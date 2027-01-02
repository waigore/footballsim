class_name FastMarketWrite
extends RefCounted


const META_KEY := "fast_market_done"
const CONTRACT_COLUMNS := ["player_id", "club_id", "season_index", "start_date", "end_date",
	"wage", "signing_bonus", "agent_fee", "release_clause", "option_years", "status",
	"deal_id", "declined"]
const HISTORY_COLUMNS := ["player_id", "season_index", "club_id", "competition_id", "kind",
	"from_date", "to_date"]


static func commit(save: LeagueSave, state: Dictionary, moves: Array, clubs: Dictionary,
		assoc: String, window: Dictionary, seed: int, day: String, markers: Dictionary) -> bool:
	var window_id := str(window.get("window_id", ""))
	var marker_key := "%s|%s" % [assoc, window_id]
	var next_markers := markers.duplicate(true)
	next_markers[marker_key] = moves.size()
	if moves.is_empty():
		PLDatabase.transaction("BEGIN TRANSACTION;")
		var marked := save.put_meta(META_KEY, JSON.stringify(next_markers))
		if not marked:
			PLDatabase.transaction("ROLLBACK;")
			save.reload()
			return false
		PLDatabase.transaction("COMMIT;")
		markers[marker_key] = 0
		return true
	var built := _rows(save, state, moves, clubs, assoc, window_id, seed, day)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if not save.meta.has(MarketClauses.MARKER_KEY) and not MarketClauses.arm_marker(save):
		PLDatabase.transaction("ROLLBACK;")
		save.reload()
		return false
	var ok := _update_players(moves)
	var ids: Array = []
	for raw in moves:
		ids.append(str((raw as Dictionary).get("player_id", "")))
	if ok and not ids.is_empty():
		var marks := ConstraintCommon.marks(ids.size())
		ok = PLDatabase.execute("UPDATE player_contract SET status = 'moved' WHERE "
			+ "status = 'active' AND player_id IN (" + marks + ");", ids)
	if ok:
		ok = PLDatabase.insert_many("player_contract", CONTRACT_COLUMNS, built["contracts"])
	if ok and not (built["history"] as Array).is_empty():
		ok = PLDatabase.insert_many("player_history", HISTORY_COLUMNS, built["history"],
			"REPLACE")
	var abs_ids: Array = []
	var disc_ids: Array = []
	for raw in moves:
		var move: Dictionary = raw
		if bool(move.get("abs", false)):
			abs_ids.append(str(move.get("player_id", "")))
		if bool(move.get("disc", false)):
			disc_ids.append(str(move.get("player_id", "")))
	if ok and not abs_ids.is_empty():
		ok = PLDatabase.execute("DELETE FROM league_absence WHERE player_id IN ("
			+ ConstraintCommon.marks(abs_ids.size()) + ");", abs_ids)
	if ok and not disc_ids.is_empty():
		ok = PLDatabase.execute("DELETE FROM league_discipline WHERE player_id IN ("
			+ ConstraintCommon.marks(disc_ids.size()) + ");", disc_ids)
	var gen := int(str(save.meta.get("fast_roster_gen", "0"))) + 1
	var marker_text := JSON.stringify(next_markers)
	if ok:
		ok = PLDatabase.execute("INSERT INTO save_meta (key, value) VALUES ('fast_market_done', ?), "
			+ "('fast_roster_gen', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
			[marker_text, str(gen)])
	if not ok:
		PLDatabase.transaction("ROLLBACK;")
		save.reload()
		return false
	PLDatabase.transaction("COMMIT;")
	save.meta[META_KEY] = marker_text
	save.meta["fast_roster_gen"] = str(gen)
	markers[marker_key] = moves.size()
	_invalidate()
	return true


static func _rows(save: LeagueSave, state: Dictionary, moves: Array, clubs: Dictionary,
		assoc: String, window_id: String, seed: int, day: String) -> Dictionary:
	var contracts: Array = []
	var history: Array = []
	var season_index := save.season_index()
	var player_facts: Dictionary = state.get("player_facts", {})
	if player_facts.is_empty() and not moves.is_empty():
		player_facts = _player_facts(moves)
	var buyers := {}
	for raw in moves:
		var move: Dictionary = raw
		var buyer := str(move.get("to_club", ""))
		if not buyers.has(buyer):
			buyers[buyer] = []
		(buyers[buyer] as Array).append(move)
		if str(move.get("from_club", "")) != "":
			history.append([str(move["player_id"]), season_index, str(move["from_club"]),
				str(move["from_competition"]), "spell", str(move["start_date"]), day])
	for buyer in buyers.keys():
		var club: Dictionary = clubs.get(str(buyer), {})
		var comp := str(club.get("competition_id", ""))
		var squad: Array = []
		var squad_map: Dictionary = (state["club_squad"] as Dictionary).get(str(buyer), {})
		for pid in squad_map.keys():
			squad.append({"id": str(pid), "ovr": int(squad_map[pid])})
		var budget := MarketWages.wage_budget(club)
		var wages: Dictionary = MarketWages.allocate(squad, budget)
		wages = MarketSalaryCap.fit(comp, wages)
		var fallback := maxi(1, int(round(float(budget) * 0.96 / 52.0
			/ maxf(1.0, float(squad.size())))))
		for raw in (buyers[buyer] as Array):
			var move: Dictionary = raw
			var pid := str(move.get("player_id", ""))
			var wage := int(wages.get(pid, fallback))
			if wage <= 0:
				wage = fallback
			var years := 2 + int(floorf(MarketSeed.unit(seed,
				"%s|%s|%s|term" % [assoc, window_id, pid], 7) * 3.0))
			var end_date := FixtureCalendar.add_days(FixtureCalendar.add_years(day, years), -1)
			var held: Dictionary = player_facts.get(pid, {})
			var ovr := int(held.get("ovr", 0))
			var player := {"id": pid, "pos": str(held.get("pos", held.get("role", ""))),
				"role": str(held.get("role", "")), "ovr": ovr,
				"age": int(held.get("age", 0))}
			var potential := MarketClauses.resolve_potential(ovr,
				int(held.get("dev_potential", 0)), held.get("extras", null))
			var clause := MarketClauses.price(player, club, day, end_date, seed, potential)
			contracts.append([pid, str(move["to_club"]), season_index, day, end_date, wage,
				0, 0, clause, 0, "active", "", 0])
	return {"contracts": contracts, "history": history}


static func _player_facts(moves: Array) -> Dictionary:
	var ids: Array = []
	for raw in moves:
		ids.append(str((raw as Dictionary).get("player_id", "")))
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT p.id, p.pos, p.role, p.ovr, p.age, p.extras, "
			+ "COALESCE(d.potential, 0) AS dev_potential FROM player p "
			+ "LEFT JOIN player_development d ON d.player_id = p.id WHERE", "p.id", ids):
		out[str(row["id"])] = row
	return out


static func _update_players(moves: Array) -> bool:
	var club_case := "CASE id"
	var num_case := "CASE id"
	var ord_case := "CASE id"
	var club_binds: Array = []
	var num_binds: Array = []
	var ord_binds: Array = []
	var ids: Array = []
	for raw in moves:
		var move: Dictionary = raw
		var pid := str(move.get("player_id", ""))
		club_case += " WHEN ? THEN ?"
		club_binds.append(pid)
		club_binds.append(str(move.get("to_club", "")))
		num_case += " WHEN ? THEN ?"
		num_binds.append(pid)
		num_binds.append(int(move.get("number", 0)))
		ord_case += " WHEN ? THEN ?"
		ord_binds.append(pid)
		ord_binds.append(int(move.get("ord", 0)))
		ids.append(pid)
	var sql := ("UPDATE player SET club_id = " + club_case + " ELSE club_id END, "
		+ "number = " + num_case + " ELSE number END, ord = " + ord_case
		+ " ELSE ord END, squad = 'sub' WHERE id IN ("
		+ ConstraintCommon.marks(ids.size()) + ");")
	var binds: Array = club_binds + num_binds + ord_binds + ids
	return PLDatabase.execute(sql, binds)


static func _invalidate() -> void:
	MarketShortlist.reset()
	PLRepository.shared().invalidate()
