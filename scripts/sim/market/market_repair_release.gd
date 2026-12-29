class_name MarketRepairRelease
extends RefCounted


const PLAYABLE := 11


static func release(club_id: String, player_id: String, competition_id: String,
		date: String = "") -> Dictionary:
	if club_id == "" or player_id == "" or not MarketContracts.available():
		return {"ok": false, "code": "no_player"}
	var contract := MarketDealRecords.active_contract(player_id)
	if contract.is_empty() or str(contract.get("club_id", "")) != club_id:
		return {"ok": false, "code": "not_at_club"}
	if not release_legal(club_id, player_id, competition_id):
		return {"ok": false, "code": "not_safe", "payoff": 0}
	var payoff := payoff_of(contract, date)
	if payoff > MarketFinance.cash(club_id):
		return {"ok": false, "code": "no_cash", "payoff": payoff}
	var index := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if payoff > 0:
		MarketFinance.post_in_season(club_id, date, index, MarketFinance.KIND_RELEASE, -payoff,
			"release", player_id, "")
	PLDatabase.execute(
		"UPDATE player_contract SET status = 'released' WHERE player_id = ? AND start_date = ?;",
		[player_id, str(contract.get("start_date", ""))])
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
	PLDatabase.execute(
		"UPDATE player_registration SET state = 'closed', reason = 'released' "
		+ "WHERE player_id = ?;", [player_id])
	var history_competition := PLRepository.competition_of(club_id)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, competition_id, "
		+ "kind, from_date, to_date) VALUES (?, ?, ?, ?, 'released', ?, ?);",
		[player_id, index, club_id, history_competition,
			str(contract.get("start_date", "")), date])
	MarketRepairMarks.unmark_available(player_id)
	PLDatabase.transaction("COMMIT;")
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	MarketFinance.invalidate()
	MarketNews.listing(MarketNews.RELEASED, club_id, player_id, history_competition, date,
		MarketWages.money(payoff))
	return {"ok": true, "code": "ok", "payoff": payoff, "club_id": club_id,
		"competition_id": history_competition}


static func release_legal(club_id: String, player_id: String, competition_id: String) -> bool:
	var row := MarketRepair.row_of(club_id, competition_id, player_id)
	if competition_id != "" and not row.is_empty() \
			and not MarketRepairFloors.shed_safe(club_id, competition_id, row):
		return false
	var left := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND id <> ?"
		+ PlayerRoster.senior() + ";",
		[club_id, player_id]).get("n", 0))
	if left < PLAYABLE:
		return false
	return true


static func payoff_of(contract: Dictionary, date: String) -> int:
	var wage := int(contract.get("wage", 0))
	if wage <= 0:
		return 0
	var end := str(contract.get("end_date", ""))
	if end == "" or date == "":
		return wage * 52
	var days := FixtureCalendar.days_from(end) - FixtureCalendar.days_from(date)
	return maxi(days, 0) / 7 * wage
