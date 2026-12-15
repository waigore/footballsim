extends RefCounted

## The ledger verb: a fixed clock, no deals. Posts a season's commercial lines,
## wage lines, a fee's amortisation and the end-of-season prize curve, then
## prints the kinds the ledger holds and what the club page would read.


static func run(options: Dictionary) -> Dictionary:
	if str(options.get("amort", "")).to_lower() in ["1", "true", "yes"]:
		return _walk_amortisation(options)
	if str(options.get("arrears", "")).to_lower() in ["1", "true", "yes"]:
		return _walk_arrears(options)
	var seed_value := int(options.get("seed", "7311"))
	var clubs := maxi(int(options.get("clubs", "20")), 2)
	var currency := str(options.get("currency", "GBP"))
	var competitions := ["PL"]
	if clubs > 20:
		competitions.append("CH")
	var season: LeagueSeason = MarketSandbox.open_cached("ledger", seed_value, competitions)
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
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE status <> 'played';")
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	var gate_through := str(PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id IN ('PL', 'CH');").get(
		"d", start))
	MarketFinanceFlows.tick_gates(season.save, gate_through)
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
	var season: LeagueSeason = MarketSandbox.open_cached("ledger_arrears", seed_value, ["PL"])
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
	var season: LeagueSeason = MarketSandbox.open_cached("ledger_amort", seed_value, ["PL"])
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

