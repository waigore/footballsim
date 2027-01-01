class_name MarketContractReview
extends RefCounted


static var _medians := {}


static func run(save: LeagueSave, season_index: int, date: String,
		comps: Array = []) -> Dictionary:
	var out := {"expired": 0, "exercised": 0, "renewed": 0, "forgotten": 0}
	if save == null or not save.ensure_open() or not MarketContracts.available() or date == "":
		return out
	_medians.clear()
	out["forgotten"] = _forget_missing()
	var sql := (
		"SELECT c.player_id, c.club_id, c.start_date, c.end_date, c.wage, c.option_years, "
		+ "c.declined, p.ovr, p.pos, p.role, p.age, p.extras, "
		+ "COALESCE(d.potential, 0) AS dev_potential "
		+ "FROM player_contract c JOIN player p ON p.id = c.player_id "
		+ "LEFT JOIN player_development d ON d.player_id = p.id "
		+ "WHERE c.status = 'active' AND c.end_date <> '' AND c.end_date < ? "
		+ "AND p.club_id = c.club_id")
	var bindings: Array = [date]
	if not comps.is_empty():
		var marks := PackedStringArray()
		for raw in comps:
			marks.append("?")
			bindings.append(str(raw))
		sql += (" AND p.club_id IN (SELECT id FROM club WHERE competition_id IN (%s))"
			% ",".join(marks))
	var rows := PLDatabase.rows(sql
		+ " ORDER BY c.club_id, p.ovr DESC, c.player_id;", bindings)
	if rows.is_empty():
		return out
	var by_club := {}
	for row in rows:
		var club_id := str(row["club_id"])
		if not by_club.has(club_id):
			by_club[club_id] = []
		(by_club[club_id] as Array).append(row)
	var seed := int(str(save.meta.get("seed", "0")))
	var low := MarketClauses.top_rowid()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	MarketClauses.arm_marker(save)
	for club_id in by_club:
		var counts := _review_club(str(club_id), by_club[club_id], season_index, date, seed)
		for key in counts:
			out[key] = int(out.get(key, 0)) + int(counts[key])
	PLDatabase.transaction("COMMIT;")
	MarketFinance.invalidate()
	MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	return out


static func _review_club(club_id: String, expiring: Array, season_index: int,
		date: String, seed: int) -> Dictionary:
	var out := {"expired": 0, "exercised": 0, "renewed": 0}
	var club := PLRepository.shared().club_row(club_id)
	var median := _median(str(club.get("competition_id", "")))
	var xi := _xi_ids(club_id)
	for row in expiring:
		var player_id := str(row["player_id"])
		var wanted := xi.has(player_id) or int(row["ovr"]) >= median
		if int(row["declined"]) == 1:
			_expire(row, season_index)
			out["expired"] = int(out["expired"]) + 1
			continue
		if wanted and int(row["option_years"]) > 0:
			_exercise(row)
			out["exercised"] = int(out["exercised"]) + 1
			continue
		if wanted:
			_renew(row, season_index, date, club, seed)
			out["renewed"] = int(out["renewed"]) + 1
			continue
		_expire(row, season_index)
		out["expired"] = int(out["expired"]) + 1
	return out


static func _exercise(row: Dictionary) -> void:
	var wage := int(row["wage"])
	var step := MarketRules.number("contract", "option_step", 0.1)
	var raised := int(round(float(wage) * (1.0 + step)))
	var room := MarketDealRules.wage_headroom(str(row["club_id"]), str(row["player_id"]))
	if room >= 0 and raised * 52 > room:
		raised = wage
	PLDatabase.execute(
		"UPDATE player_contract SET end_date = ?, wage = ?, option_years = MAX(option_years - 1, 0) "
		+ "WHERE player_id = ? AND start_date = ?;",
		[FixtureCalendar.add_years(str(row["end_date"]), 1),
			raised, str(row["player_id"]), str(row["start_date"])])


static func _renew(row: Dictionary, season_index: int, date: String, club: Dictionary,
		seed: int) -> void:
	var player_id := str(row["player_id"])
	var club_id := str(row["club_id"])
	var years := maxi(MarketRules.count("contract", "renewal_years", 2), 1)
	var end := FixtureCalendar.add_days(FixtureCalendar.add_years(date, years), -1)
	var ovr := int(row.get("ovr", 0))
	var facts := {"id": player_id, "pos": str(row.get("pos", row.get("role", ""))),
		"role": str(row.get("role", "")), "ovr": ovr, "age": int(row.get("age", 0))}
	var potential := MarketClauses.resolve_potential(ovr, int(row.get("dev_potential", 0)),
		row.get("extras", null))
	var clause := MarketClauses.price(facts, club, date, end, seed, potential)
	PLDatabase.execute(
		"UPDATE player_contract SET status = 'renewed' WHERE player_id = ? AND start_date = ?;",
		[player_id, str(row["start_date"])])
	PLDatabase.execute(
		"INSERT INTO player_contract (player_id, club_id, season_index, start_date, end_date, "
		+ "wage, signing_bonus, agent_fee, release_clause, option_years, status, deal_id, declined) "
		+ "VALUES (?, ?, ?, ?, ?, ?, 0, 0, ?, 0, 'active', '', 0);",
		[player_id, club_id, season_index, date, end, int(row["wage"]), clause])


static func _expire(row: Dictionary, season_index: int) -> void:
	var player_id := str(row["player_id"])
	var club_id := str(row["club_id"])
	var competition_id := PLRepository.competition_of(club_id)
	PLDatabase.execute(
		"UPDATE player_contract SET status = 'expired' WHERE player_id = ? AND start_date = ?;",
		[player_id, str(row["start_date"])])
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ? AND club_id = ?;",
		[player_id, club_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, competition_id, "
		+ "kind, from_date, to_date) VALUES (?, ?, ?, ?, 'spell', ?, ?);",
		[player_id, season_index, club_id, competition_id, str(row["start_date"]),
			str(row["end_date"])])
	PLDatabase.execute("DELETE FROM league_absence WHERE player_id = ?;", [player_id])
	PLDatabase.execute("DELETE FROM league_discipline WHERE player_id = ?;", [player_id])
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")


static func _forget_missing() -> int:
	if not MarketContracts.available():
		return 0
	var doomed := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_contract "
		+ "WHERE player_id NOT IN (SELECT id FROM player);").get("n", 0))
	if doomed <= 0:
		return 0
	PLDatabase.execute(
		"DELETE FROM player_contract WHERE player_id NOT IN (SELECT id FROM player);")
	return doomed


static func _median(competition_id: String) -> int:
	if competition_id == "":
		return 0
	var key := "%s|%s" % [PLDatabase.current_path(), competition_id]
	if _medians.has(key):
		return int(_medians[key])
	var rows := PLDatabase.rows(
		"SELECT p.ovr FROM player p JOIN club cl ON cl.id = p.club_id "
		+ "WHERE cl.competition_id = ?" + PlayerRoster.senior() + " ORDER BY p.ovr;",
		[competition_id])
	var value := 0
	if not rows.is_empty():
		value = int(rows[int(rows.size() / 2)].get("ovr", 0))
	_medians[key] = value
	return value


static func _xi_ids(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
		+ " ORDER BY ovr DESC, id LIMIT 11;", [club_id]):
		out.append(str(row["id"]))
	return out
