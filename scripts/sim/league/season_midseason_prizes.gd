class_name SeasonMidseasonPrizes
extends RefCounted


static func cup_round(state: Dictionary, cid: String, rid: String, index: int,
		round_count: int, ties: Dictionary, date: String) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	var shape := MarketPrize.SUPERCUP if LeagueCup.kind(cid) == "supercup" else MarketPrize.CUP
	var clubs := tie_clubs(ties)
	var pot := MarketPrize.cup_round_pot(cid, shape, index, round_count)
	var share := MarketPrize.share(pot, clubs.size())
	for club in clubs:
		flush.add_prize(str(club), date, share, MarketPrize.tag(cid, rid))
	if index < round_count - 1:
		return
	var winner := ""
	var keys: Array = []
	for key in ties.keys():
		keys.append(int(key))
	keys.sort()
	for key in keys:
		var found := str((ties[str(key)] as Dictionary).get("winner_club_id", ""))
		if found != "":
			winner = found
	flush.add_prize(winner, date, MarketPrize.cup_champion(cid, shape),
		MarketPrize.tag(cid, "champion"))


static func continental(state: Dictionary, cid: String, rid: String, confederation: String,
		table: bool, ties: Dictionary, fixtures: Array, date: String) -> void:
	if confederation == LeagueContinental.UEFA:
		_uefa(state, cid, rid, ties, date)
	elif confederation == LeagueContinental.CONMEBOL:
		_conmebol(state, cid, rid, ties, fixtures, date)
	else:
		_afc(state, cid, rid, table, ties, fixtures, date)


static func _uefa(state: Dictionary, cid: String, rid: String, ties: Dictionary,
		date: String) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	if rid == LeagueUefa.LEAGUE_STAGE:
		flush.flush_tables(cid)
		var rows := PLRepository.shared().table(cid)
		for i in range(rows.size()):
			var club := str((rows[i] as Dictionary).get("club_id", ""))
			flush.add_prize(club, date, MarketPrize.uefa_place(cid, i + 1, rows.size()),
				MarketPrize.tag(cid, "place:%d" % (i + 1)))
		return
	var clubs := tie_clubs(ties)
	if clubs.is_empty():
		return
	var share := MarketPrize.share(MarketPrize.uefa_round_pot(cid, rid), clubs.size())
	for club in clubs:
		flush.add_prize(str(club), date, share, MarketPrize.tag(cid, rid))


static func _conmebol(state: Dictionary, cid: String, rid: String, ties: Dictionary,
		fixtures: Array, date: String) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	if rid == LeagueConmebol.GROUP_STAGE:
		var per := MarketPrize.conmebol_group_participation(cid)
		for club in fixture_clubs(fixtures):
			flush.add_prize(str(club), date, per, MarketPrize.tag(cid, rid))
		return
	var clubs := tie_clubs(ties)
	var share := MarketPrize.share(MarketPrize.conmebol_round_pot(cid, rid), clubs.size())
	for club in clubs:
		flush.add_prize(str(club), date, share, MarketPrize.tag(cid, rid))
	if rid != "F":
		return
	var winner := last_winner(ties)
	flush.add_prize(winner, date, MarketPrize.conmebol_champion(cid),
		MarketPrize.tag(cid, "champion"))


static func _afc(state: Dictionary, cid: String, rid: String, table: bool,
		ties: Dictionary, fixtures: Array, date: String) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	if table:
		var amount := LeagueAfcPrize.amount(cid, "participation")
		for club in fixture_clubs(fixtures):
			flush.add_prize(str(club), date, amount, MarketPrize.tag(cid, "participation"))
		return
	if LeagueAfcPrize.REACH.has(rid):
		var reach := LeagueAfcPrize.amount(cid, rid)
		for club in tie_clubs(ties):
			flush.add_prize(str(club), date, reach, MarketPrize.tag(cid, rid))
		return
	if rid != LeagueAfc.FINAL:
		return
	var keys: Array = []
	for key in ties.keys():
		keys.append(int(key))
	keys.sort()
	var winner := ""
	var runner := ""
	for key in keys:
		var tie: Dictionary = ties[str(key)]
		var found := str(tie.get("winner_club_id", ""))
		if found == "":
			continue
		var home := str(tie.get("home_club_id", ""))
		var away := str(tie.get("away_club_id", ""))
		winner = found
		runner = away if found == home else home
	flush.add_prize(winner, date, LeagueAfcPrize.amount(cid, "champion"),
		MarketPrize.tag(cid, "champion"))
	flush.add_prize(runner, date, LeagueAfcPrize.amount(cid, "runner_up"),
		MarketPrize.tag(cid, "runner_up"))


static func tie_clubs(ties: Dictionary) -> Array:
	var out: Array = []
	for value in ties.values():
		var tie: Dictionary = value
		for key in ["home_club_id", "away_club_id"]:
			var club := str(tie.get(key, ""))
			if club != "" and not out.has(club):
				out.append(club)
	return out


static func fixture_clubs(fixtures: Array) -> Array:
	var out: Array = []
	for raw in fixtures:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			if club != "" and not out.has(club):
				out.append(club)
	return out


static func last_winner(ties: Dictionary) -> String:
	var keys: Array = []
	for key in ties.keys():
		keys.append(int(key))
	keys.sort()
	var winner := ""
	for key in keys:
		var found := str((ties[str(key)] as Dictionary).get("winner_club_id", ""))
		if found != "":
			winner = found
	return winner
