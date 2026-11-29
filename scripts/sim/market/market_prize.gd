class_name MarketPrize
extends RefCounted


static func league_placed(competition_id: String, club_id: String, place: int, clubs: int,
		date: String, season_index: int) -> int:
	return _pay(club_id, date, season_index,
		MarketPurse.prize(competition_id, place, clubs), "%s:%d" % [competition_id, place])


static func cup_round(competition_id: String, round_id: String, participants: Array,
		winner: String, final: bool, date: String, season_index: int) -> int:
	var pot := MarketPurse.cup_round_pot(competition_id)
	var share := _share(pot, participants)
	var paid := 0
	for club_id in participants:
		paid += _pay(str(club_id), date, season_index, share,
			"%s:%s" % [competition_id, round_id])
	if final and winner != "":
		paid += _pay(winner, date, season_index,
			MarketPurse.cup_champion(competition_id), "%s:champion" % competition_id)
	return paid


static func uefa_place(competition_id: String, table: Array, date: String,
		season_index: int) -> int:
	var paid := 0
	for i in range(table.size()):
		var club_id := str((table[i] as Dictionary).get("club_id", ""))
		paid += _pay(club_id, date, season_index,
			MarketPurse.uefa_place(competition_id, i + 1, table.size()),
			"%s:place:%d" % [competition_id, i + 1])
	return paid


static func uefa_win(competition_id: String, club_id: String, fixture_id: String,
		date: String, season_index: int) -> int:
	return _pay(club_id, date, season_index, MarketPurse.uefa_win(competition_id),
		"%s:win:%s" % [competition_id, fixture_id])


static func uefa_knockout(competition_id: String, round_id: String, participants: Array,
		date: String, season_index: int) -> int:
	var share := _share(MarketPurse.uefa_round_pot(competition_id, round_id), participants)
	var paid := 0
	for club_id in participants:
		paid += _pay(str(club_id), date, season_index, share,
			"%s:%s" % [competition_id, round_id])
	return paid


static func paid_to(club_id: String, competition_id: String) -> int:
	if club_id == "":
		return 0
	return int(PLDatabase.row(
		"SELECT COALESCE(SUM(amount), 0) AS total FROM club_ledger WHERE club_id = ? "
		+ "AND kind = ? AND counterparty LIKE ?;",
		[club_id, MarketFinance.KIND_PRIZE, competition_id + ":%"]).get("total", 0))


static func _share(pot: int, participants: Array) -> int:
	var seen := {}
	var unique: Array = []
	for club_id in participants:
		var key := str(club_id)
		if key == "" or seen.has(key):
			continue
		seen[key] = true
		unique.append(key)
	if unique.is_empty() or pot <= 0:
		return 0
	return int(round(float(pot) / float(unique.size())))


static func _pay(club_id: String, date: String, season_index: int, amount: int,
		counterparty: String) -> int:
	if club_id == "" or amount <= 0 or counterparty == "":
		return 0
	if not PLDatabase.row(
			"SELECT id FROM club_ledger WHERE club_id = ? AND kind = ? AND season_index = ? "
			+ "AND counterparty = ? LIMIT 1;",
			[club_id, MarketFinance.KIND_PRIZE, season_index, counterparty]).is_empty():
		return 0
	if not MarketFinance.post_in_season(club_id, date, season_index,
			MarketFinance.KIND_PRIZE, amount, counterparty):
		return 0
	return amount
