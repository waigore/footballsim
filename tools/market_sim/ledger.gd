extends RefCounted

## The ledger verb: a fixed clock, no deals. Posts a season's commercial lines,
## wage lines, a fee's amortisation and the end-of-season prize curve, then
## prints the kinds the ledger holds and what the club page would read.


static func run(options: Dictionary) -> Dictionary:
	if str(options.get("amort", "")).to_lower() in ["1", "true", "yes"]:
		return _walk_amortisation(options)
	if str(options.get("arrears", "")).to_lower() in ["1", "true", "yes"]:
		return _walk_arrears(options)
	if str(options.get("prize", "")).to_lower() in ["1", "true", "yes"] \
			or str(options.get("verb", "")) == "prize":
		return _walk_prize(options)
	var seed_value := int(options.get("seed", "7311"))
	var clubs := maxi(int(options.get("clubs", "20")), 2)
	var currency := str(options.get("currency", "GBP"))
	var competitions := ["PL"]
	if clubs > 20:
		competitions.append("CH")
	var season := LeagueSeason.create("Ledger Sandbox", "generated", "fixture_days", seed_value,
		competitions, false)
	if season == null:
		return {"ok": false, "reason": "the save could not be created", "detail": LeagueSave.last_error}
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))
	var start := season.save.current_date()
	var finance := MarketFinance.club(club_id)
	MarketSandbox.say("ledger: %s opens on %s with %d finance rows" % [
		club_id, start, int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM club_finance;").get("n", 0))])
	MarketSandbox.say("won: cash %s, wage bill %s, budget %s, ffp %s" % [
		MarketCurrency.format(int(finance.get("cash", 0)), currency),
		MarketCurrency.format(MarketFinance.annual_wages(club_id), currency),
		MarketCurrency.format(int(finance.get("wage_budget", 0)), currency),
		MarketCurrency.format(MarketFinance.ffp_headroom(club_id), currency)])
	for i in range(12):
		MarketFinanceFlows.month(FixtureCalendar.add_days(start, 30 * (i + 1)))
	var posted := MarketFinance.post_amortisation(club_id, start, 40000000, 4, "")
	LeagueSeasonSim.fixture(season, season.record.fixtures.all(1)[0])
	MarketFinanceFlows.tick_gates(season.save, start)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE status <> 'played';")
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	season.save.set_status("complete")
	var paid := MarketFinanceFlows.season_end(season.save, season.save.season_index())
	var kinds: Array = []
	for row in PLDatabase.rows("SELECT DISTINCT kind FROM club_ledger ORDER BY kind;"):
		kinds.append(str(row["kind"]))
	var rows := int(PLDatabase.row("SELECT COUNT(*) AS n FROM club_ledger;").get("n", 0))
	var tail := MarketFinance.ledger_tail(club_id, 6)
	MarketSandbox.say("amortisation %s a season; prize paid to %d clubs; %d ledger rows" % [
		MarketCurrency.format(posted, currency), paid, rows])
	for line in tail:
		MarketSandbox.say("  %s  %-14s %s" % [str(line.get("date", "")),
			str(line.get("kind", "")).to_upper(),
			MarketCurrency.format_units(int(line.get("amount", 0)), currency)])
	var ok := posted > 0 and paid > 0 \
		and kinds.has(MarketFinance.KIND_WAGE) and kinds.has(MarketFinance.KIND_PRIZE) \
		and kinds.has(MarketFinance.KIND_AMORTISATION)
	var cash := MarketFinance.cash(club_id)
	season.close()
	return {
		"ok": ok,
		"currency": currency,
		"rows": rows,
		"kinds": kinds,
		"amortisation": posted,
		"prize_clubs": paid,
		"cash": cash,
	}


static func _walk_arrears(options: Dictionary) -> Dictionary:
	var seed_value := int(options.get("seed", "7511"))
	var season := LeagueSeason.create("Ledger Arrears", "generated", "fixture_days", seed_value,
		["PL"], false)
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))
	var start := season.save.current_date()
	var flags: Array = [MarketFinance.in_arrears(club_id)]
	var cash: Array = [MarketFinance.cash(club_id)]
	MarketSandbox.say("ledger --arrears: %s opens on %s with %d" % [
		club_id, start, int(cash[0])])
	MarketFinance.post(club_id, start, MarketFinance.KIND_WAGE,
		-MarketFinance.cash(club_id) - 1000, "arrears walk")
	MarketFinanceFlows.month(start)
	flags.append(MarketFinance.in_arrears(club_id))
	cash.append(MarketFinance.cash(club_id))
	MarketFinance.post(club_id, start, MarketFinance.KIND_COMMERCIAL,
		-MarketFinance.cash(club_id) + 10000000, "arrears walk")
	MarketFinanceFlows.month(start)
	flags.append(MarketFinance.in_arrears(club_id))
	cash.append(MarketFinance.cash(club_id))
	for i in range(flags.size()):
		MarketSandbox.say("  %s: cash %s, in arrears %s" % [start,
			MarketCurrency.format_units(int(cash[i])), str(bool(flags[i]))])
	var agrees := true
	for i in range(flags.size()):
		if bool(flags[i]) != (int(cash[i]) < 0):
			agrees = false
	var cleared: bool = not bool(flags[2]) and bool(flags[1]) and int(cash[2]) >= 0
	season.close()
	return {"ok": agrees and cleared, "arrears": flags, "cash": cash}


static func _walk_amortisation(options: Dictionary) -> Dictionary:
	var seed_value := int(options.get("seed", "7411"))
	var fee := int(options.get("fee", "40000000"))
	var years := maxi(int(options.get("years", "4")), 1)
	var season := LeagueSeason.create("Ledger Amortisation", "generated", "fixture_days",
		seed_value, ["PL"], false)
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))
	var start := season.save.current_date()
	var parts := MarketAmortisation.slices(fee, years)
	MarketSandbox.say("ledger --amort: %s over %d seasons from %s" % [
		MarketCurrency.format(fee), years, start])
	if parts.is_empty():
		season.close()
		return {"ok": fee <= 0, "amort": true, "slices": parts, "fee": fee, "total": 0}
	var deal := {
		"id": "deal:ledger:amort:1", "to_club_id": club_id, "from_club_id": "",
		"player_id": "", "fee": fee, "years": years,
		"season_index": int(season.save.season_index()),
	}
	MarketAmortisation.schedule(deal, start)
	var first := int(season.save.season_index())
	var posted: Array = []
	for offset in range(years):
		MarketAmortisation.post_due(club_id, first + offset, start)
		posted.append(int(PLDatabase.row(
			"SELECT COALESCE(SUM(amount), 0) AS total FROM club_ledger "
			+ "WHERE kind = ? AND deal_id = ? AND season_index = ?;",
			[MarketFinance.KIND_AMORTISATION, str(deal["id"]), first + offset]).get("total", 0)))
	var total := MarketAmortisation.posted_sum(str(deal["id"]))
	var expected := ""
	for value in parts:
		expected += ("" if expected == "" else " ") + str(value)
	MarketSandbox.say("  slices: %s (sum %d)" % [expected, total])
	season.close()
	return {
		"ok": total == fee, "amort": true, "fee": fee, "years": years,
		"slices": parts, "posted": posted, "total": total,
	}


static func _walk_prize(options: Dictionary) -> Dictionary:
	var seed_value := int(options.get("seed", "7511"))
	var season := LeagueSeason.create("Prize Sandbox", "generated", "fixture_days", seed_value,
		["PL"], true, [], true)
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var date := season.save.current_date()
	var index := season.save.season_index()
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE status <> 'played';")
	season.record.standings.recompute()
	var league := MarketFinanceFlows.season_end(season.save, index)
	var cup := 0
	var supercup := 0
	var cup_champions := 0
	for cid in LeagueCup.active_ids(season.save):
		LeagueCupState.start(season)
		var paid := _settle_cup(season, str(cid))
		if LeagueCup.kind(str(cid)) == "supercup":
			supercup += paid
		else:
			cup += paid
		if LeagueCupState.winner(str(cid)) != "":
			cup_champions += 1
	var uefa := 0
	for cid in LeagueUefa.active_ids(season.save):
		uefa += _settle_uefa(season, str(cid))
	var lines: Array = []
	for row in PLDatabase.rows(
			"SELECT counterparty, COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total "
			+ "FROM club_ledger WHERE kind = 'prize' GROUP BY counterparty "
			+ "ORDER BY counterparty;"):
		lines.append({"counterparty": str(row["counterparty"]), "lines": int(row["n"]),
			"total": int(row["total"])})
	var twin := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'commercial' "
		+ "AND counterparty LIKE 'tv:%';").get("n", 0))
	var duplicates := int(PLDatabase.row(
		"SELECT COALESCE(SUM(n - 1), 0) AS dupes FROM (SELECT COUNT(*) AS n FROM club_ledger "
		+ "WHERE kind = 'prize' GROUP BY club_id, counterparty, season_index);").get("dupes", 0))
	for entry in lines:
		MarketSandbox.say("  %-14s %3d lines  %s" % [str((entry as Dictionary)["counterparty"]),
			int((entry as Dictionary)["lines"]),
			MarketCurrency.format_units(int((entry as Dictionary)["total"]))])
	MarketSandbox.say("  duplicate crowns %d; competition TV twin lines %d" % [
		duplicates, twin])
	MarketSandbox.say("prize: league paid %d, cup round %d, supercup %d, UEFA %d, "
		% [league, cup, supercup, uefa])
	MarketSandbox.say("  %d payees, %d champions, %d duplicate crowns, %d TV twins" % [
		(lines as Array).size(), cup_champions, duplicates, twin])
	var ok := league > 0 and (lines as Array).size() > 0 and twin == 0 and duplicates == 0
	season.close()
	return {"ok": ok, "prize": true, "league": league, "cup": cup, "supercup": supercup,
		"uefa": uefa, "payees": (lines as Array).size(), "champions": cup_champions,
		"duplicates": duplicates, "tv_twins": twin, "lines": lines, "date": date}


static func _settle_cup(season: LeagueSeason, competition_id: String) -> int:
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize';").get("n", 0))
	var guard := 0
	while guard < 40:
		guard += 1
		if LeagueCupState.winner(competition_id) != "":
			break
		var round_id := LeagueCupState.stage(competition_id)
		if round_id == "":
			break
		var pending := 0
		for tie in PLDatabase.rows(
				"SELECT tie_index, home_club_id FROM cup_tie WHERE competition_id = ? "
				+ "AND round_id = ? AND winner_club_id = '';", [competition_id, round_id]):
			PLDatabase.execute(
				"UPDATE cup_tie SET home_goals = 3, away_goals = 0, winner_club_id = ? "
				+ "WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
				[str(tie["home_club_id"]), competition_id, round_id, int(tie["tie_index"])])
			pending += 1
		if pending == 0:
			break
		LeagueCupState.after_played(season, {"competition_id": competition_id,
			"stage": round_id, "id": "settle"})
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize';").get("n", 0)) - before


static func _settle_uefa(season: LeagueSeason, competition_id: String) -> int:
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize';").get("n", 0))
	LeagueUefaState.start(season)
	var guard := 0
	while guard < 160:
		guard += 1
		if LeagueUefa.has_stage(competition_id, "F") \
				and LeagueUefa.stage_complete(competition_id, "F"):
			break
		if _play_uefa_stage(season, competition_id) == 0:
			break
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize';").get("n", 0)) - before


static func _play_uefa_stage(season: LeagueSeason, competition_id: String) -> int:
	var round_id := ""
	for rid in LeagueUefa.round_ids(competition_id):
		if not LeagueUefa.has_stage(competition_id, str(rid)):
			return 0
		if LeagueUefa.stage_complete(competition_id, str(rid)):
			continue
		round_id = str(rid)
		break
	if round_id == "":
		return 0
	if round_id == LeagueUefa.LEAGUE_STAGE:
		var played := 0
		for row in PLDatabase.rows(
				"SELECT id FROM league_fixture WHERE competition_id = ? AND stage = ? "
				+ "AND status <> 'played';", [competition_id, LeagueUefa.LEAGUE_STAGE]):
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
				+ "WHERE id = ?;", [str(row["id"])])
			LeagueUefaState.after_played(season, {"competition_id": competition_id,
				"stage": LeagueUefa.LEAGUE_STAGE, "id": str(row["id"])})
			played += 1
		return played
	var count := 0
	for tie in PLDatabase.rows(
			"SELECT tie_index, home_club_id FROM cup_tie WHERE competition_id = ? "
			+ "AND round_id = ? AND winner_club_id = '';", [competition_id, round_id]):
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 3, away_goals = 0, winner_club_id = ? "
			+ "WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
			[str(tie["home_club_id"]), competition_id, round_id, int(tie["tie_index"])])
		count += 1
	if count > 0:
		LeagueUefaState.after_played(season, {"competition_id": competition_id,
			"stage": round_id, "id": "ko"})
	return count
