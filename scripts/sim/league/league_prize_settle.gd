class_name LeaguePrizeSettle
extends RefCounted


static func cup_round(competition_id: String, round_id: String, date: String) -> int:
	if competition_id == "" or round_id == "" or date == "":
		return 0
	var shape := MarketPrize.SUPERCUP if LeagueCup.kind(competition_id) == "supercup" \
		else MarketPrize.CUP
	var rounds := LeagueCup.rounds(competition_id)
	var index := LeagueCup.round_index(competition_id, round_id)
	if index < 0:
		return 0
	var clubs := _participants(competition_id, round_id)
	if clubs.is_empty():
		return 0
	var pot := MarketPrize.cup_round_pot(competition_id, shape, index, rounds.size())
	var posted := _pay_each(clubs, pot, MarketPrize.tag(competition_id, round_id), date)
	if index >= rounds.size() - 1:
		var winner := LeagueTieStore.winner_of(competition_id, round_id)
		if winner != "" and MarketPrize.pay(winner, date,
				MarketPrize.cup_champion(competition_id, shape),
				MarketPrize.tag(competition_id, "champion"), MarketPrize.season_index()):
			posted += 1
	return posted


static func uefa_round(competition_id: String, round_id: String, date: String) -> int:
	if competition_id == "" or round_id == "" or date == "":
		return 0
	var clubs := _participants(competition_id, round_id)
	if clubs.is_empty():
		return 0
	var pot := MarketPrize.uefa_round_pot(competition_id, round_id)
	return _pay_each(clubs, pot, MarketPrize.tag(competition_id, round_id), date)


static func uefa_win(competition_id: String, fixture_id: String, home: String, away: String,
		home_goals: int, away_goals: int, date: String) -> bool:
	if home_goals == away_goals:
		return false
	var won := home if home_goals > away_goals else away
	return MarketPrize.pay(won, date,
		MarketPrize.uefa_win(competition_id),
		MarketPrize.tag(competition_id, "win:%s" % fixture_id), MarketPrize.season_index())


static func uefa_place(competition_id: String, date: String) -> int:
	if competition_id == "" or date == "":
		return 0
	var rows := PLRepository.shared().table(competition_id)
	if rows.is_empty():
		return 0
	var clubs := rows.size()
	var season_index := MarketPrize.season_index()
	var posted := 0
	for i in range(clubs):
		var club_id := str((rows[i] as Dictionary).get("club_id", ""))
		var place := i + 1
		if MarketPrize.pay(club_id, date, MarketPrize.uefa_place(competition_id, place, clubs),
				MarketPrize.tag(competition_id, "place:%d" % place), season_index):
			posted += 1
	return posted


static func conmebol_round(competition_id: String, round_id: String, date: String) -> int:
	if competition_id == "" or round_id == "" or date == "":
		return 0
	var posted := 0
	var season_index := MarketPrize.season_index()
	if round_id == LeagueConmebol.GROUP_STAGE:
		var per_club := MarketPrize.conmebol_group_participation(competition_id)
		if per_club > 0:
			for club_id in _group_participants(competition_id):
				if MarketPrize.pay(str(club_id), date, per_club,
						MarketPrize.tag(competition_id, round_id), season_index):
					posted += 1
		return posted
	var clubs := _participants(competition_id, round_id)
	if clubs.is_empty():
		return 0
	var pot := MarketPrize.conmebol_round_pot(competition_id, round_id)
	posted += _pay_each(clubs, pot, MarketPrize.tag(competition_id, round_id), date)
	if round_id == "F":
		var winner := LeagueTieStore.winner_of(competition_id, round_id)
		var bonus := MarketPrize.conmebol_champion(competition_id)
		if winner != "" and bonus > 0 and MarketPrize.pay(winner, date, bonus,
				MarketPrize.tag(competition_id, "champion"), season_index):
			posted += 1
	return posted


static func conmebol_win(competition_id: String, fixture_id: String, home: String, away: String,
		home_goals: int, away_goals: int, date: String) -> bool:
	if home_goals == away_goals:
		return false
	var bonus := MarketPrize.conmebol_win(competition_id)
	if bonus <= 0:
		return false
	var won := home if home_goals > away_goals else away
	return MarketPrize.pay(won, date, bonus,
		MarketPrize.tag(competition_id, "win:%s" % fixture_id), MarketPrize.season_index())


static func _group_participants(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, LeagueConmebol.GROUP_STAGE]):
		var club_id := str(row.get("member_id", ""))
		if club_id != "":
			out.append(club_id)
	return out


static func _participants(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM cup_tie WHERE competition_id = ? "
			+ "AND round_id = ? ORDER BY tie_index;", [competition_id, round_id]):
		for key in ["home_club_id", "away_club_id"]:
			var club_id := str(row.get(key, ""))
			if club_id != "" and not out.has(club_id):
				out.append(club_id)
	return out


static func _pay_each(clubs: Array, pot: int, counterparty: String, date: String) -> int:
	var amount := MarketPrize.share(pot, clubs.size())
	if amount <= 0:
		return 0
	var season_index := MarketPrize.season_index()
	var posted := 0
	for club_id in clubs:
		if MarketPrize.pay(str(club_id), date, amount, counterparty, season_index):
			posted += 1
	return posted
