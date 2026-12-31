class_name MarketFFPSanctions
extends RefCounted


static func book(club_id: String, competition_id: String, points: int, reason: String,
		date: String, season: int = -1) -> bool:
	if club_id == "" or competition_id == "" or points <= 0:
		return false
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	PLDatabase.execute(
		"DELETE FROM season_penalty WHERE club_id = ? AND season_index = ? "
		+ "AND competition_id <> ? AND applied = 0;", [club_id, index, competition_id])
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO season_penalty (club_id, competition_id, season_index, points, "
		+ "reason, booked_on, applied, voided, voided_on, god) "
		+ "VALUES (?, ?, ?, ?, ?, ?, 0, 0, '', '');",
		[club_id, competition_id, index, points, reason, date])


static func book_breach(club_id: String, competition_id: String, date: String,
		season: int = -1) -> bool:
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	if not MarketFFPMeasure.sanctioned(club_id, index):
		return false
	return book(club_id, competition_id, MarketFFPMeasure.deduction_points(), MarketFFP.BREACH,
		date, index + 1)


static func pending(club_id: String, competition_id: String, season: int = -1) -> Dictionary:
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	return PLDatabase.row(
		"SELECT * FROM season_penalty WHERE club_id = ? AND competition_id = ? "
		+ "AND season_index = ? AND applied = 0 AND voided = 0;",
		[club_id, competition_id, index])


static func pending_for(club_id: String, season: int = -1) -> Dictionary:
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	return PLDatabase.row(
		"SELECT * FROM season_penalty WHERE club_id = ? AND season_index = ? "
		+ "AND applied = 0 AND voided = 0 ORDER BY competition_id LIMIT 1;",
		[club_id, index])


static func pending_points(club_id: String) -> int:
	var index := MarketFFPMeasure.season_index() + 1
	var row := pending_for(club_id, index)
	return int(row.get("points", 0))


static func apply_at_table_start(competition_id: String, season: int = -1) -> int:
	if competition_id == "":
		return 0
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	var binds: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM season_penalty WHERE competition_id = ? AND season_index = ? "
			+ "AND applied = 0 AND voided = 0 ORDER BY club_id;", [competition_id, index]):
		binds.append([str(row["club_id"]), competition_id, index])
	PLDatabase.update_many(
		"UPDATE season_penalty SET applied = 1 WHERE club_id = ? AND competition_id = ? "
		+ "AND season_index = ?;", binds)
	return binds.size()


static func apply_all(save: LeagueSave, competitions: Array = []) -> int:
	if save == null:
		return 0
	var index := save.season_index()
	var applied := 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM season_penalty WHERE season_index = ? "
			+ "AND applied = 0 AND voided = 0 ORDER BY club_id;", [index]):
		var club_id := str(row.get("club_id", ""))
		var league := PLRepository.competition_of(club_id)
		if league == "" or not MarketEligibility.is_domestic(league):
			continue
		if not competitions.is_empty() and not competitions.has(league):
			continue
		applied += _apply_club(club_id, league, index)
	PLDatabase.transaction("COMMIT;")
	return applied


static func _apply_club(club_id: String, competition_id: String, index: int) -> int:
	var applied := 0
	var mismatched: Array = []
	var found := PLDatabase.rows(
		"SELECT * FROM season_penalty WHERE club_id = ? AND season_index = ? "
		+ "AND voided = 0 ORDER BY rowid;", [club_id, index])
	for row in found:
		if int(row.get("applied", 0)) == 0:
			applied += 1
		var row_competition := str(row.get("competition_id", ""))
		if row_competition != competition_id:
			mismatched.append(row_competition)
	if found.is_empty():
		return applied
	if not mismatched.is_empty():
		var last_comp := str(mismatched[mismatched.size() - 1])
		var last_unique := mismatched.count(last_comp) == 1
		var drop: Array = [competition_id]
		for comp in mismatched:
			if last_unique and str(comp) == last_comp:
				continue
			if not drop.has(str(comp)):
				drop.append(str(comp))
		var binds: Array = [club_id, index]
		binds.append_array(drop)
		PLDatabase.execute(
			"DELETE FROM season_penalty WHERE club_id = ? AND season_index = ? "
			+ "AND competition_id IN (" + ",".join(MarketPurse.marks(drop.size())) + ");",
			binds)
		if last_unique:
			PLDatabase.execute(
				"UPDATE season_penalty SET competition_id = ? WHERE club_id = ? "
				+ "AND competition_id = ? AND season_index = ?;",
				[competition_id, club_id, last_comp, index])
	PLDatabase.execute(
		"UPDATE season_penalty SET applied = 1 WHERE club_id = ? AND competition_id = ? "
		+ "AND season_index = ?;", [club_id, competition_id, index])
	return applied


static func settle(save: LeagueSave, date: String) -> Dictionary:
	if save == null:
		return {"booked": 0, "voided": 0}
	var played := save.season_index()
	var target := played + 1
	var points := MarketFFPMeasure.deduction_points()
	var booked := 0
	var voided := 0
	var by_competition := _club_ids_by_competition(save.full_actives())
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in save.full_actives():
		if not MarketEligibility.is_domestic(str(competition_id)):
			continue
		for club_id in (by_competition.get(str(competition_id), []) as Array):
			var league := PLRepository.competition_of(club_id)
			if MarketFFPMeasure.sanctioned(club_id, played) and league != "":
				if book(club_id, league, points, MarketFFP.BREACH, date, target):
					booked += 1
				MarketNews.ffp(MarketNews.FFP_BOOK, club_id, points, date, target)
			elif league != "" and MarketSalaryCap.persists(club_id, league):
				if book(club_id, league, points, MarketSalaryCap.SALARY, date, target):
					booked += 1
			else:
				voided += _void(club_id, target, date)
	PLDatabase.transaction("COMMIT;")
	sync_state(save, played, date)
	return {"booked": booked, "voided": voided}


static func _void(club_id: String, season: int, date: String) -> int:
	return PLDatabase.execute(
		"UPDATE season_penalty SET voided = 1, voided_on = ? "
		+ "WHERE club_id = ? AND season_index = ? AND applied = 0 AND voided = 0;",
		[date, club_id, season])


static func clear_pending(club_id: String, season: int, date: String) -> Dictionary:
	if club_id == "":
		return {"ok": false, "reason": "no_club"}
	var row := pending_for(club_id, season)
	if row.is_empty():
		return {"ok": false, "reason": "no_pending"}
	var points := int(row.get("points", MarketFFPMeasure.deduction_points()))
	var written := PLDatabase.execute(
		"UPDATE season_penalty SET voided = 1, voided_on = ?, god = 'clear' "
		+ "WHERE club_id = ? AND season_index = ? AND applied = 0 AND voided = 0;",
		[date, club_id, season])
	if not written:
		return {"ok": false, "reason": "write_failed"}
	MarketNews.ffp(MarketNews.FFP_CLEAR, club_id, points, date)
	return {"ok": true, "points": points, "season": season}


static func tick(save: LeagueSave, date: String) -> Dictionary:
	if save == null:
		return {"embargoed": 0, "announced": 0}
	var index := save.season_index()
	if MarketFFPMeasure.monitored(index):
		return {"embargoed": 0, "announced": 0, "monitored": true}
	var embargoed := 0
	var by_competition := _club_ids_by_competition(save.full_actives())
	for competition_id in save.full_actives():
		if not MarketEligibility.is_domestic(str(competition_id)):
			continue
		for club_id in (by_competition.get(str(competition_id), []) as Array):
			if MarketFFPMeasure.sanctioned(club_id, index):
				embargoed += 1
	var announced := sync_state(save, index, date)
	return {"embargoed": embargoed, "announced": announced}


static func sync_state(save: LeagueSave, season: int, date: String) -> int:
	if save == null:
		return 0
	var announced := 0
	var by_competition := _state_rows_by_competition(save.full_actives())
	var binds: Array = []
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in save.full_actives():
		if not MarketEligibility.is_domestic(str(competition_id)):
			continue
		for row in (by_competition.get(str(competition_id), []) as Array):
			var club_id := str(row.get("id", ""))
			var state := derived_state(club_id, season)
			var previous := _token(str(row.get("ffp_state", "")))
			if previous != state:
				announced += _announce(club_id, previous, state, date, season)
			binds.append(["%d:%s" % [season, state], club_id])
	PLDatabase.update_many(
		"UPDATE club_finance SET ffp_state = ? WHERE club_id = ?;", binds)
	PLDatabase.transaction("COMMIT;")
	return announced


static func _club_ids_by_competition(competitions: Array) -> Dictionary:
	var out := {}
	var ids: Array = []
	for competition_id in competitions:
		ids.append(str(competition_id))
	for row in PLDatabase.select_in("SELECT id, competition_id FROM club WHERE",
			"competition_id", ids, " AND stub = 0 ORDER BY id"):
		var cid := str(row.get("competition_id", ""))
		if not out.has(cid):
			out[cid] = []
		(out[cid] as Array).append(str(row.get("id", "")))
	return out


static func _state_rows_by_competition(competitions: Array) -> Dictionary:
	var out := {}
	var ids: Array = []
	for competition_id in competitions:
		ids.append(str(competition_id))
	for row in PLDatabase.select_in(
			"SELECT c.id AS id, c.competition_id AS competition_id, "
			+ "COALESCE(f.ffp_state, '') AS ffp_state FROM club c "
			+ "LEFT JOIN club_finance f ON f.club_id = c.id WHERE",
			"c.competition_id", ids, " AND c.stub = 0 ORDER BY c.id"):
		var cid := str(row.get("competition_id", ""))
		if not out.has(cid):
			out[cid] = []
		(out[cid] as Array).append(row)
	return out


static func _announce(club_id: String, previous: String, state: String, date: String,
		season: int) -> int:
	if state == MarketFFP.BREACH and previous != MarketFFP.BREACH:
		return 1 if MarketNews.ffp(MarketNews.FFP_EMBARGO, club_id, 0, date, season) else 0
	if previous == MarketFFP.BREACH and state != MarketFFP.BREACH:
		return 1 if MarketNews.ffp(MarketNews.FFP_LIFT, club_id, 0, date, season) else 0
	return 0


static func derived_state(club_id: String, season: int = -1) -> String:
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	if MarketFFPMeasure.monitored(index):
		return MarketFFP.COMPLIANT
	return MarketFFP.BREACH if MarketFFPMeasure.sanctioned(club_id, index) \
		else MarketFFP.COMPLIANT


static func league_of(club_id: String) -> String:
	return PLRepository.competition_of(club_id)


static func stored_state(club_id: String) -> String:
	return str(PLDatabase.row("SELECT ffp_state FROM club_finance WHERE club_id = ?;",
		[club_id]).get("ffp_state", ""))


static func _token(state: String) -> String:
	var parts := state.split(":", true, 1)
	return str(parts[1]) if parts.size() > 1 else ""
