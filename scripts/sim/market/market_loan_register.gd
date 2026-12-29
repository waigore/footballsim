class_name MarketLoanRegister
extends RefCounted


static func apply(loan: Dictionary) -> bool:
	var player_id := str(loan.get("player_id", ""))
	var loanee := str(loan.get("loanee_club_id", ""))
	var parent := str(loan.get("parent_club_id", ""))
	var index := int(loan.get("season_index", 0))
	var competition_id := competition_of(loanee)
	MarketRegistrationGate.close(player_id, parent, str(loan.get("id", "")))
	var verdict := MarketRegistrationGate.register(player_id, loanee, competition_id, "loan",
		str(loan.get("id", "")), index)
	var moved := bool(verdict.get("ok", false)) \
		and PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [loanee, player_id]) \
		and MarketContracts.rehome(player_id, loanee) >= 0
	if moved:
		PLDatabase.execute(
			"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
			+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	return moved


static func close(player_id: String, club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE player_registration SET state = 'closed', reason = 'returned' "
		+ "WHERE club_id = ? AND state <> 'closed' AND player_id = ?;",
		[club_id, player_id])


static func mark(player_id: String, club_id: String, index: int) -> void:
	var competition_id := competition_of(club_id)
	if competition_id == "":
		return
	MarketRegistrationGate.verify(player_id, club_id, competition_id, "permanent", "", index)


static func competition_of(club_id: String) -> String:
	return PLRepository.competition_of(club_id)
