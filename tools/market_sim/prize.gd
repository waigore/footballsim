extends RefCounted


static func _seed_uefa_table(season: LeagueSeason) -> void:
	var clubs := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 4;")
	if clubs.size() < 2:
		return
	for i in range(clubs.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO league_table (club_id, competition_id, played, won, drawn, "
			+ "lost, gf, ga, points) VALUES (?, 'UCL', 6, ?, 0, 0, ?, 0, ?);",
			[str((clubs[i] as Dictionary)["id"]), 6 - i, 12 - i * 2, (6 - i) * 3])
	PLRepository.shared().invalidate()


static func run(options: Dictionary) -> Dictionary:
	var seed_value := int(options.get("seed", "7511"))
	var currency := str(options.get("currency", "GBP"))
	var season := LeagueSeason.create("Ledger Prize", "generated", "fixture_days", seed_value,
		["PL"], true, ["England"], true)
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var date := season.save.current_date()
	var shapes := {}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	var league := MarketFinanceFlows.season_end(season.save, season.save.season_index())
	shapes[MarketPrize.LEAGUE] = league
	var cup := LeaguePrizeSettle.cup_round("FAC", "R1", date)
	shapes[MarketPrize.CUP] = cup
	var shield := LeaguePrizeSettle.cup_round("CS", "F", date)
	shapes[MarketPrize.SUPERCUP] = shield
	_seed_uefa_table(season)
	var place := LeaguePrizeSettle.uefa_place("UCL", date)
	shapes[MarketPrize.UEFA] = place
	var field := PLRepository.shared().table("UCL")
	var win := 0
	if field.size() >= 2:
		var home := str((field[0] as Dictionary)["club_id"])
		var away := str((field[1] as Dictionary)["club_id"])
		if LeaguePrizeSettle.uefa_win("UCL", "UCL-LP-probe", home, away, 2, 0, date):
			win = 1
	var lines := PLDatabase.rows(
		"SELECT counterparty, COUNT(*) AS n, SUM(amount) AS total FROM club_ledger "
		+ "WHERE kind = 'prize' GROUP BY counterparty ORDER BY counterparty;")
	MarketSandbox.say("prize: league paid %d, cup round %d, supercup %d, UEFA place %d, win %d"
		% [league, cup, shield, place, win])
	for line in lines:
		MarketSandbox.say("  %-18s %3d line(s)  %s" % [str(line["counterparty"]),
			int(line["n"]), MarketCurrency.format_units(int(line["total"]), currency)])
	var duplicates := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM (SELECT club_id, counterparty, season_index, COUNT(*) AS c "
		+ "FROM club_ledger WHERE kind = 'prize' GROUP BY club_id, counterparty, season_index "
		+ "HAVING c > 1);").get("n", 0))
	var twins := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'commercial' "
		+ "AND counterparty LIKE 'tv:%';").get("n", 0))
	MarketSandbox.say("  duplicate crowns %d; competition TV twin lines %d"
		% [duplicates, twins])
	var ok := league > 0 and cup > 0 and shield > 0 and place > 0 and win > 0 \
		and duplicates == 0 and twins == 0
	season.close()
	return {"ok": ok, "currency": currency, "shapes": shapes, "uefa_win": win,
		"duplicates": duplicates, "tv_twins": twins,
		"tags": lines.size()}
