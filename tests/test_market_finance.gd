extends GdToolsTest


const SEED := 6420

var opened: Array = []
var shared = null
var pristine_ready := false
var save_dir := ""


func before_all() -> void:
	save_dir = TestScratch.dir("saves_market_finance")
	PLDatabase.cache_dir = TestScratch.dir("cache_market_finance")
	TestScratch.save_dir = save_dir
	var built := TestMarketFixture.create("_finance_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the finance pristine season was not created")
	TestSeasonMint.snapshot(built, save_dir)
	built.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	shared = null
	pristine_ready = false
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fresh(name: String):
	assert_true(pristine_ready, "the finance pristine season was never snapped")
	var season := TestSeasonMint.restore(save_dir, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _shared():
	if shared != null and TestMarketFixture.active() == shared:
		return shared
	shared = _fresh("Finance Read")
	return shared


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))


func test_every_league_club_opens_solvent_and_inside_its_envelope() -> void:
	var season = _shared()
	var clubs := 0
	for row in PLDatabase.rows("SELECT * FROM club_finance ORDER BY club_id;"):
		var club_id := str(row["club_id"])
		clubs += 1
		assert_gte(int(row["cash"]), 0, "%s opens in debt" % club_id)
		assert_gte(int(row["revenue_base"]), 0, "%s has no revenue anchor" % club_id)
		assert_lte(MarketFinance.annual_wages(club_id), int(row["wage_budget"]),
			"%s pays more than its wage budget" % club_id)
		assert_lte(float(row["wage_budget"]),
			float(int(row["revenue_base"])) * 0.55 + 1.0,
			"%s budgets above 55%% of revenue" % club_id)
		assert_gte(MarketFinance.ffp_headroom(club_id), 0, "%s opens in FFP breach" % club_id)
	assert_eq(clubs, 20, "a Premier League save should fund twenty clubs")
	var club_id := _club()
	var cash := MarketFinance.cash(club_id)
	var again := MarketFinance.bootstrap(season.save)
	assert_true(bool(again.get("ok", false)), "a second bootstrap failed")
	assert_true(bool(again.get("skipped", false)), "a second bootstrap rewrote the envelope")
	assert_eq(MarketFinance.cash(club_id), cash, "a second bootstrap moved the cash")


func test_the_ledger_holds_every_kind_and_a_fee_amortises() -> void:
	var season = _fresh("Finance Kinds")
	var club_id := _club()
	var date = season.save.current_date()
	var before := MarketFinance.cash(club_id)
	assert_true(MarketFinance.post(club_id, date, MarketFinance.KIND_FEE, -5000000, "SELLER"),
		"a fee line did not post")
	assert_eq(MarketFinance.cash(club_id), before - 5000000, "cash did not follow the fee")
	for kind in [MarketFinance.KIND_AGENT, MarketFinance.KIND_PRIZE, MarketFinance.KIND_GATE,
			MarketFinance.KIND_COMMERCIAL, MarketFinance.KIND_WAGE, MarketFinance.KIND_SELL_ON,
			MarketFinance.KIND_SOLIDARITY, MarketFinance.KIND_TRAINING, MarketFinance.KIND_FFP,
			MarketFinance.KIND_RELEASE, MarketFinance.KIND_MANAGEMENT,
			MarketFinance.KIND_AFFILIATION]:
		MarketFinance.post(club_id, date, kind, 1000, "check")
	for kind in MarketFinance.KINDS:
		if kind == MarketFinance.KIND_AMORTISATION:
			continue
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ? AND kind = ?;",
			[club_id, kind])
		assert_gte(int(row.get("n", 0)), 1, "the ledger has no %s line" % kind)
	assert_false(MarketFinance.post(club_id, date, "nonsense", 1), "an unknown kind posted")
	assert_false(MarketFinance.post("", date, MarketFinance.KIND_GATE, 1), "a blank club posted")
	assert_eq(MarketFinance.amortisation(40000000, 4), 10000000,
		"forty million over four years is not ten a season")
	assert_eq(MarketFinance.amortisation(40000000), 10000000, "the default spread is not four years")
	var headroom := MarketFinance.ffp_headroom(club_id)
	var held := MarketFinance.cash(club_id)
	assert_eq(MarketFinance.post_amortisation(club_id, date, 40000000, 4, "player"),
		10000000, "the amortisation row posted the wrong amount")
	assert_eq(MarketFinance.cash(club_id), held, "amortisation moved cash")
	assert_eq(MarketFinance.ffp_headroom(club_id), headroom - 10000000,
		"amortisation did not bite the FFP measure")
	assert_eq(MarketFinance.amortisation_season(club_id), 10000000,
		"the season's amortisation sum is wrong")


func test_a_home_fixture_posts_its_gate_on_the_tick() -> void:
	var season = _fresh("Finance Gate")
	var fixture: Dictionary = season.record.fixtures.all(1, "PL")[0]
	var home := str(fixture["home_club_id"])
	LeagueSeasonSim.fixture(season, fixture)
	var ticked := str(fixture["kickoff"])
	assert_eq(MarketFinanceFlows.tick_gates(season.save, ticked), 1,
		"the tick did not post the one played home fixture")
	var line := PLDatabase.row(
		"SELECT amount FROM club_ledger WHERE club_id = ? AND kind = 'gate' LIMIT 1;", [home])
	assert_false(line.is_empty(), "a home fixture posted no gate")
	assert_gt(int(line.get("amount", 0)), 0, "the gate line is worth nothing")
	assert_eq(MarketFinanceFlows.tick_gates(season.save, ticked), 0,
		"the same fixture posted its gate twice")


func test_a_month_posts_commercial_and_wage_lines_for_every_club() -> void:
	var season = _fresh("Finance Month")
	var club_id := _club()
	var date = season.save.current_date()
	var cash := MarketFinance.cash(club_id)
	var posted := MarketFinanceFlows.month(date)
	assert_eq(posted, 20, "a month posted for %d clubs" % posted)
	var commercial := PLDatabase.row(
		"SELECT amount FROM club_ledger WHERE club_id = ? AND kind = 'commercial' "
		+ "ORDER BY id DESC LIMIT 1;", [club_id])
	var wage := PLDatabase.row(
		"SELECT amount FROM club_ledger WHERE club_id = ? AND kind = 'wage' "
		+ "ORDER BY id DESC LIMIT 1;", [club_id])
	assert_gt(int(commercial.get("amount", 0)), 0, "the commercial line is worth nothing")
	assert_lt(int(wage.get("amount", 0)), 0, "the wage line does not spend")
	assert_lt(MarketFinance.cash(club_id), cash + int(commercial.get("amount", 0)),
		"the month did not spend the wage bill")


func test_the_season_end_pays_prize_money_by_place() -> void:
	var season = _fresh("Finance Prize")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE status <> 'played';")
	season.record.standings.recompute()
	var paid := MarketFinanceFlows.season_end(season.save, 1)
	assert_eq(paid, 20, "the season end paid %d clubs" % paid)
	var rows := PLDatabase.rows(
		"SELECT amount FROM club_ledger WHERE kind = 'prize' ORDER BY amount DESC;")
	assert_eq(rows.size(), 20, "no prize lines were booked")
	assert_gt(int((rows[0] as Dictionary)["amount"]),
		int((rows[rows.size() - 1] as Dictionary)["amount"]),
		"the prize curve does not pay the champion more")
	for row in PLDatabase.rows("SELECT DISTINCT season_index FROM club_ledger;"):
		assert_eq(int(row["season_index"]), 1, "a season one line carries another season")


func test_money_is_one_pound_shown_in_three_currencies() -> void:
	assert_eq(MarketCurrency.format(12345678), "£12.3M", "millions read wrong in pounds")
	assert_eq(MarketCurrency.format(450000), "£450K", "thousands read wrong in pounds")
	assert_eq(MarketCurrency.format_units(12345678), "£12,345,678", "units read wrong")
	assert_eq(MarketCurrency.format(12345678, "EUR"), "€14.4M", "euros read wrong")
	assert_eq(MarketCurrency.format(12345678, "USD"), "$15.7M", "dollars read wrong")
	assert_eq(MarketCurrency.format(12345678, "AUD"), "A$24.7M", "australian dollars read wrong")
	assert_eq(MarketCurrency.format_units(12345678, "AUD"), "A$24,691,356",
		"australian dollar units read wrong")
	assert_eq(MarketCurrency.ordered_codes(), ["GBP", "EUR", "USD", "AUD"],
		"the configured currency order drifted")
	assert_eq(MarketCurrency.to_base(11700000, "EUR"), 10000000,
		"an entered euro fee converted wrong")
	assert_eq(MarketCurrency.to_base(12700000, "USD"), 10000000,
		"an entered dollar fee converted wrong")
	assert_eq(MarketCurrency.code_of("XXX"), "GBP", "an unknown code fell through")


func test_the_currency_setting_never_moves_a_stored_amount() -> void:
	var path := TestScratch.file("prefs_currency_442.cfg")
	Prefs._currency_cache = ""
	assert_true(Prefs.save_currency("EUR", path), "the currency setting did not save")
	assert_eq(Prefs.load_currency(path), "EUR", "the currency setting did not read back")
	var season = _shared()
	var club_id := _club()
	var budget := MarketFinance.wage_budget(club_id)
	var cash := MarketFinance.cash(club_id)
	Prefs.save_currency("USD", path)
	assert_eq(MarketFinance.wage_budget(club_id), budget, "the setting moved the budget")
	assert_eq(MarketFinance.cash(club_id), cash, "the setting moved the cash")
	Prefs._currency_cache = ""
	assert_true(Prefs.save_currency("GBP", path), "the setting did not reset")


func test_the_club_page_reads_cash_wages_ffp_and_the_ledger_tail() -> void:
	var season = _fresh("Finance Club Page")
	var club_id := _club()
	MarketFinance.post(club_id, season.save.current_date(), MarketFinance.KIND_COMMERCIAL,
		123000, "commercial")
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var sections: Array = []
	var labels: Array = []
	for block in page.get("blocks", []):
		var entry: Dictionary = block
		if str(entry.get("k", "")) == "section":
			sections.append(str(entry.get("text", "")))
		if str(entry.get("k", "")) == "kv":
			for item in entry.get("items", []):
				labels.append(str((item as Array)[0]))
	assert_true(sections.has("FINANCES"), "the club page has no finances block")
	for label in ["CASH", "WAGE BILL", "WAGE BUDGET", "FFP HEADROOM", "REPUTATION"]:
		assert_true(labels.has(label), "the club page lost the %s line" % label)
	var tables := 0
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) == "table":
			tables += 1
	assert_gte(tables, 1, "the club page shows no ledger tail")


func test_the_club_page_offers_no_currency_setting_door() -> void:
	Prefs._currency_cache = ""
	Prefs.save_currency("GBP")
	var season = _fresh("Finance Currency Doors")
	var club_id := _club()
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var ids: Array = []
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "door":
			continue
		for item in (block as Dictionary).get("items", []):
			ids.append(str((item as Dictionary).get("id", "")))
	for id in ids:
		assert_false(id.begins_with("currency:"), "the club page still offers %s" % id)
	assert_false(WikiDoors.ROUTES.has("currency:"), "the currency door route is still registered")
	assert_false(MarketCurrency.currencies().is_empty(), "no currency is configured")
	assert_true(Prefs.save_currency("GBP"), "the real currency setting did not reset")


func test_the_currency_switch_changes_only_the_symbol() -> void:
	var season = _fresh("Finance Currency Switch")
	var club_id := _club()
	var cash := MarketFinance.cash(club_id)
	var budget := MarketFinance.wage_budget(club_id)
	Prefs._currency_cache = ""
	Prefs.save_currency("GBP")
	var pounds := _page_cash(WikiModel.page(WikiModel.TEAM, club_id))
	assert_true(pounds.begins_with("£"), "the club page did not open in pounds: %s" % pounds)
	assert_true(Prefs.save_currency("EUR"), "the euro setting did not save")
	assert_eq(Prefs.load_currency(), "EUR", "the euro setting did not read back")
	var euros := _page_cash(WikiModel.page(WikiModel.TEAM, club_id))
	assert_true(euros.begins_with("€"), "the page did not re-display cash in euros: %s" % euros)
	assert_eq(MarketFinance.cash(club_id), cash, "the euro setting moved the stored cash")
	assert_eq(MarketFinance.wage_budget(club_id), budget, "the euro setting moved the budget")
	assert_true(Prefs.save_currency("GBP"), "the real currency setting did not reset")
	assert_eq(Prefs.load_currency(), "GBP", "the pound setting did not reset")


func _page_cash(page: Dictionary) -> String:
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for item in (block as Dictionary).get("items", []):
			if str((item as Array)[0]) == "CASH":
				return str((item as Array)[1])
	return ""


func test_a_deal_gets_the_same_ffp_verdict_in_every_currency() -> void:
	var season = _fresh("Finance Currency Verdict")
	var club_id := _club()
	var fee := 10000000
	Prefs._currency_cache = ""
	var headroom: Array = []
	var afford: Array = []
	var converted: Array = []
	for code in ["GBP", "EUR", "USD"]:
		Prefs.save_currency(str(code))
		headroom.append(MarketFinance.ffp_headroom(club_id))
		afford.append(MarketFinance.can_afford(club_id, fee))
		converted.append(MarketCurrency.to_base(
			int(round(MarketCurrency.shown(fee, str(code)))), str(code)))
	assert_eq(headroom[0], headroom[1], "the euro setting moved the FFP measure")
	assert_eq(headroom[0], headroom[2], "the dollar setting moved the FFP measure")
	assert_eq(afford[0], afford[1], "the euro setting changed the affordability verdict")
	assert_eq(afford[0], afford[2], "the dollar setting changed the affordability verdict")
	for base in converted:
		assert_eq(int(base), fee, "an entered fee did not convert back to the same base amount")
	assert_true(Prefs.save_currency("GBP"), "the real currency setting did not reset")


func test_reputation_is_bounded_and_recomputed_at_rollover() -> void:
	assert_eq(MarketPurse.reputation(0, 0, 0), 6, "an empty club reads no base reputation")
	assert_eq(MarketPurse.reputation(0, 1, 20), MarketPurse.reputation(0, 21, 20) + 12,
		"last place does not cost the twelve points a champion earns")
	assert_lte(MarketPurse.reputation(2147483647, 1, 20), 99, "reputation ran past its ceiling")
	assert_gte(MarketPurse.reputation(0, 20, 20), 1, "reputation ran below its floor")
	var season = _fresh("Finance Reputation")
	var club_id := _club()
	var clubs := 20
	var played = season.save.season_index()
	season.save.set_season(played + 1, "next")
	PLDatabase.execute("INSERT OR REPLACE INTO season_archive (season_index, competition_id, "
		+ "club_id, club_name, position, played, won, drawn, lost, gf, ga, points) "
		+ "VALUES (?, 'PL', ?, 'Club', 20, 0, 0, 0, 0, 0, 0, 0);", [played, club_id])
	assert_eq(MarketFinanceFlows.roll(season.save, season.save.current_date()), 20,
		"the rollover did not touch every funded club")
	var revenue := MarketFinance.revenue_base(club_id)
	assert_eq(MarketFinance.reputation(club_id),
		MarketPurse.reputation(revenue, 20, clubs),
		"the rollover recorded no last-place reputation")
	PLDatabase.execute("UPDATE season_archive SET position = 1 WHERE season_index = ? "
		+ "AND club_id = ?;", [played, club_id])
	MarketFinanceFlows.roll(season.save, season.save.current_date())
	assert_eq(MarketFinance.reputation(club_id),
		MarketPurse.reputation(revenue, 1, clubs),
		"the rollover did not recompute reputation from the archive")
	assert_between(MarketFinance.reputation(club_id), 0, 100,
		"reputation fell outside its 0-100 band")


func test_money_reads_a_club_s_affordability_and_reputation() -> void:
	var season = _shared()
	var club_id := _club()
	assert_true(MarketFinance.can_afford(club_id, MarketFinance.cash(club_id)),
		"a club cannot afford its own cash")
	assert_false(MarketFinance.can_afford(club_id, MarketFinance.cash(club_id) + 1),
		"a club can spend more than it holds")
	assert_gt(MarketFinance.reputation(club_id), 0, "a club holds no reputation")
	assert_eq(MarketFinance.ledger_tail(club_id).size(), 0, "a new save opens with ledger lines")
	assert_eq(MarketPurse.prize("PL", 0, 20), 0, "a prize was paid for no place")
	assert_eq(MarketPurse.prize("PL", 1, 0), 0, "a prize was paid in an empty league")
	assert_eq(MarketPurse.size("PL"), 20, "the prize curve does not read the table size")


func test_signed_and_blank_amounts_still_read() -> void:
	assert_eq(MarketCurrency.format(-450000), "-£450K", "a negative thousand reads wrong")
	assert_eq(MarketCurrency.format_units(-12345678), "-£12,345,678",
		"a negative amount reads wrong")
	assert_eq(MarketCurrency.format(0), "£0", "zero does not read")
	assert_true(Prefs.save_currency("XXX", TestScratch.file("prefs_currency_bad.cfg")),
		"an unknown currency was refused a save")
	Prefs._currency_cache = ""
	assert_true(Prefs.save_currency("GBP"), "the real setting did not reset")


func test_an_unfunded_club_reads_no_finances_block() -> void:
	var season = _shared()
	var cup_club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'FAC' ORDER BY id LIMIT 1;").get("id", ""))
	assert_true(cup_club != "", "the seed has no cup club")
	assert_true(MarketFinance.club(cup_club).is_empty(), "a cup club holds a finance row")
	var page := WikiModel.page(WikiModel.TEAM, cup_club)
	for block in page.get("blocks", []):
		assert_ne(str((block as Dictionary).get("text", "")), "FINANCES",
			"an unfunded club reads a finances block")


func test_the_isolated_ledger_run_posts_a_season_with_no_deal_engine() -> void:
	var script: Script = load("res://tools/market_sim/ledger.gd")
	assert_not_null(script, "the ledger verb is missing")
	var pounds: Dictionary = script.run({"seed": "7311", "clubs": "20", "currency": "GBP"})
	assert_true(bool(pounds.get("ok", false)), "the isolated ledger run failed")
	assert_gt(int(pounds.get("rows", 0)), 0, "the isolated run posted no ledger line")
	var kinds: Array = pounds.get("kinds", [])
	for kind in [MarketFinance.KIND_GATE, MarketFinance.KIND_WAGE, MarketFinance.KIND_PRIZE,
			MarketFinance.KIND_AMORTISATION]:
		assert_true(kinds.has(kind), "the isolated run posted no %s line" % kind)
	assert_gt(int(pounds.get("amortisation", 0)), 0, "the isolated run posted no amortisation")
	assert_gt(int(pounds.get("prize_clubs", 0)), 0, "the isolated run paid no prize")
	assert_false(kinds.has(MarketFinance.KIND_FEE), "the isolated run posted a deal's fee line")
	var euros: Dictionary = script.run({"seed": "7311", "clubs": "20", "currency": "EUR"})
	assert_eq(str(euros.get("currency", "")), "EUR", "the run did not read its currency flag")
	assert_eq(int(euros.get("cash", -1)), int(pounds.get("cash", -2)),
		"the currency flag moved the stored cash")
	assert_eq(int(euros.get("rows", -1)), int(pounds.get("rows", -2)),
		"the currency flag changed how many lines the run posted")

const DATE := "2026-08-20"

func _club_in(competition_id: String, index: int = 0) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [competition_id])
	if rows.is_empty():
		return ""
	return str(rows[clampi(index, 0, rows.size() - 1)]["id"])


func _competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
		+ "ORDER BY ovr DESC, id LIMIT 1;", [club_id]).get("id", ""))


func _outsider(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age >= 21 " +
		"AND roster = 'senior' ORDER BY ovr DESC, id LIMIT 1;", [club_id]).get("id", ""))


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _red(club_id: String) -> void:
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_FEE,
		-MarketFinance.cash(club_id) - 50_000_000, "seller")
	MarketFinanceFlows.month(DATE)


func _black(club_id: String) -> void:
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_COMMERCIAL,
		-MarketFinance.cash(club_id) + 50_000_000, "probe")
	MarketFinanceFlows.month(DATE)


func _release_one(club_id: String) -> void:
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr ASC LIMIT 1;", [club_id])
	var player_id := str(row.get("id", ""))
	if player_id == "":
		return
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
	PLDatabase.execute("UPDATE player_contract SET status = 'expired' WHERE player_id = ? "
		+ "AND status = 'active';", [player_id])


func _terms(player_id: String, overrides: Dictionary = {}) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var terms := {
		"fee": 5_000_000, "wage": int(contract.get("wage", 5000)), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
	}
	for key in overrides:
		terms[key] = overrides[key]
	return terms


func _propose(season, from: String, to: String, player: String,
		terms: Dictionary, date: String = DATE) -> String:
	var out := MarketDeals.propose(season.save, from, to, player, terms, date)
	assert_true(str(out.get("deal", "")) != "", "the deal was not proposed")
	return str(out.get("deal", ""))


func test_a_red_month_reads_in_arrears_and_a_black_one_clears_it() -> void:
	var season = _fresh("Arrears Flag")
	var club := _club_in("PL", 0)
	assert_false(MarketFinance.in_arrears(club), "a funded club opened in arrears")
	_red(club)
	assert_true(MarketFinance.in_arrears(club), "a red month left the club clear")
	assert_eq(MarketFinance.arrears_shortfall(club), -MarketFinance.cash(club),
		"the shortfall does not read the debt")
	for row in PLDatabase.rows("SELECT club_id, cash, in_arrears FROM club_finance;"):
		if int(row["cash"]) >= 0:
			assert_eq(int(row["in_arrears"]), 0, "%s reads arrears while solvent" % row["club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club)
	var read := ""
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for item in (block as Dictionary).get("items", []):
			if str((item as Array)[0]) == "IN ARREARS":
				read = str((item as Array)[1])
	assert_true(read.ends_with("SHORT"), "the club page does not read IN ARREARS with its shortfall")
	_black(club)
	assert_false(MarketFinance.in_arrears(club), "a recovered month kept the flag")
	var cleared := WikiModel.page(WikiModel.TEAM, club)
	for block in cleared.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for item in (block as Dictionary).get("items", []):
			assert_ne(str((item as Array)[0]), "IN ARREARS", "the club page kept IN ARREARS")


func test_the_gate_refuses_an_incoming_registration_while_in_arrears() -> void:
	var season = _fresh("Arrears Gate")
	var club := _club_in("PL", 3)
	var competition := _competition(club)
	var outsider := _outsider(club)
	assert_true(outsider != "", "the seed has no outsider to admit")
	_red(club)
	var blocked := MarketRegistrationGate.admit(outsider, club, competition)
	assert_false(bool(blocked.get("ok", true)), "an arrears club admitted a signing")
	assert_eq(str(blocked.get("code", "")), MarketDealRules.ARREARS,
		"the refusal lost its arrears code")
	_black(club)
	var cleared := MarketRegistrationGate.admit(outsider, club, competition)
	assert_true(bool(cleared.get("ok", false)),
		"the first clear tick did not reopen registration: %s" % str(cleared.get("code", "")))


func test_an_incoming_deal_is_refused_while_in_arrears_and_force_stamps_it() -> void:
	var season = _fresh("Arrears Deal")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	TestMarketFixture.fund_wage_room(season, 4)
	_red(to)
	MarketFinance.post(to, DATE, MarketFinance.KIND_COMMERCIAL, 80_000_000, "commercial")
	assert_true(MarketFinance.cash(to) > 0, "the club is still in the red")
	assert_true(MarketFinance.in_arrears(to), "the flag cleared before the month tick")
	var lines := _count("SELECT COUNT(*) AS n FROM club_ledger;")
	var cash := MarketFinance.cash(to)
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.ARREARS,
		"the arrears club agreed an incoming signing")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_ledger;"), lines,
		"a refused deal wrote a ledger line")
	assert_eq(MarketFinance.cash(to), cash, "a refused deal moved cash")
	var forced := MarketDeals.force(_propose(season, from, to, player, _terms(player)), DATE)
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"god could not force a signing past arrears: %s" % str(forced.get("reason", "")))
	assert_eq(str(forced.get("god", "")), "force", "the forced deal lost its god stamp")
	var deal_id := str(forced.get("deal", ""))
	assert_eq(_count("SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? "
		+ "AND reason = 'arrears_override';", [deal_id]), 1,
		"the force left no single arrears override row")
	MarketDeals.seal(deal_id, DATE)
	assert_eq(_count("SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? "
		+ "AND reason = 'arrears_override';", [deal_id]), 1,
		"a second seal wrote a second override row")


func test_an_obligation_conversion_is_refused_in_arrears_and_force_converts_it() -> void:
	var season = _fresh("Arrears Obligation")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var loan := MarketLoans.propose(season.save, parent, loanee, player, {
		"wage": int(MarketDealRecords.active_contract(player).get("wage", 5000)),
		"wage_loanee": int(MarketDealRecords.active_contract(player).get("wage", 5000)),
		"start_date": DATE, "end_date": "2027-05-31", "fee": 0, "option_kind": "none",
		"buy_fee": 3_000_000, "trigger_kind": "", "trigger_value": "",
	}, DATE)
	var loan_id := str(loan.get("loan", ""))
	assert_true(loan_id != "", "the loan was not proposed")
	assert_true(bool(MarketLoans.seal(loan_id, DATE).get("ok", false)),
		"the loan did not seal while the year was black")
	_red(loanee)
	var refused := MarketLoans.buy(loan_id, DATE)
	assert_eq(str(refused.get("reason", "")), MarketDealRules.ARREARS,
		"an obligation conversion signed past arrears")
	var deal := _propose(season, parent, loanee, player,
		_terms(player, {"kind": "loan_converted", "fee": 3_000_000}))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("reason", "")), MarketDealRules.ARREARS,
		"an obligation agreed past arrears")
	var forced := MarketDeals.force(_propose(season, parent, loanee, player,
		_terms(player, {"kind": "loan_converted", "fee": 3_000_000})), DATE)
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"god could not force the conversion: %s" % str(forced.get("reason", "")))
	assert_eq(_count("SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? "
		+ "AND reason = 'arrears_override';", [str(forced.get("deal", ""))]), 1,
		"the forced conversion left no arrears override row")


func test_completeness_fills_the_xi_while_in_arrears() -> void:
	var season = _fresh("Arrears Completeness")
	var club := _club_in("PL", 2)
	var donor := _club_in("PL", 4)
	for i in range(14):
		_release_one(donor)
	for i in range(int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player WHERE club_id = ?;", [club]).get("n", 0))):
		_release_one(club)
	MarketNeeds.invalidate()
	assert_lt(int(PLDatabase.row("SELECT COUNT(*) AS n FROM player WHERE club_id = ?;",
		[club]).get("n", 0)), MarketCompleteness.MINIMUM, "the club was not thinned")
	_red(club)
	assert_false(MarketFinance.can_afford(club, 0), "the club is not below zero")
	var signed := MarketCompleteness.ensure_club(club, DATE)
	assert_gt(signed, 0, "the top-up signed nobody while in arrears")
	var need := MarketCompleteness.shortfall(club)
	assert_eq(int(need.get("players", 0)), 0, "the XI is still short while in arrears")
	assert_true(MarketFinance.in_arrears(club), "the top-up quietly cleared the flag")


func test_a_renewal_still_completes_while_in_arrears() -> void:
	var season = _fresh("Arrears Renewal")
	var club := _club_in("PL", 5)
	var player := _player_at(club)
	PLDatabase.execute("UPDATE player_contract SET end_date = ? WHERE player_id = ? "
		+ "AND status = 'active';", ["2026-08-01", player])
	_red(club)
	var reviewed := MarketContractReview.run(season.save, season.save.season_index(), DATE)
	assert_gt(int(reviewed.get("renewed", 0)) + int(reviewed.get("exercised", 0)), 0,
		"no renewal ran while the club was in arrears")
	var active := MarketDealRecords.active_contract(player)
	assert_eq(str(active.get("club_id", "")), club, "the renewal moved him")
	assert_true(str(active.get("end_date", "")) > "2026-08-01", "the contract was not extended")


func test_a_forced_loan_conversion_sets_god_and_one_override() -> void:
	var season = _fresh("Arrears Forced Conversion")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var loan := MarketLoans.propose(season.save, parent, loanee, player, {
		"wage": wage, "wage_loanee": wage, "start_date": DATE, "end_date": "2027-05-31",
		"fee": 0, "option_kind": "none", "buy_fee": 3_000_000,
		"trigger_kind": "", "trigger_value": "",
	}, DATE)
	var loan_id := str(loan.get("loan", ""))
	assert_true(loan_id != "", "the loan was not proposed")
	assert_true(bool(MarketLoans.seal(loan_id, DATE).get("ok", false)),
		"the loan did not seal while the year was black")
	_red(loanee)
	var refused := MarketLoans.buy(loan_id, DATE)
	assert_eq(str(refused.get("reason", "")), MarketDealRules.ARREARS,
		"an obligation conversion signed past arrears")
	var forced := MarketLoans.buy(loan_id, DATE, {"force": true})
	assert_eq(str(forced.get("state", "")), MarketLoanRecords.CONVERTED,
		"god could not force the conversion: %s" % str(forced.get("reason", "")))
	var deal_id := str(forced.get("deal", ""))
	var deal := MarketDealRecords.load(deal_id)
	assert_eq(str(deal.get("state", "")), MarketDealRecords.SIGNED,
		"the forced conversion did not sign its deal")
	assert_eq(str(deal.get("god", "")), "force", "the forced conversion lost its god stamp")
	assert_eq(_count("SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? "
		+ "AND reason = 'arrears_override';", [deal_id]), 1,
		"the forced conversion left no arrears override row")


func test_a_red_month_books_no_points_deduction() -> void:
	var season = _fresh("Arrears Penalty")
	var club := _club_in("PL", 6)
	var before := _count("SELECT COUNT(*) AS n FROM season_penalty;")
	_red(club)
	_black(club)
	assert_eq(_count("SELECT COUNT(*) AS n FROM season_penalty;"), before,
		"a red month booked a points deduction")


func test_the_isolated_ledger_run_walks_the_arrears_flag() -> void:
	var script: Script = load("res://tools/market_sim/ledger.gd")
	assert_not_null(script, "the ledger verb is missing")
	var out: Dictionary = script.run({"arrears": "1", "seed": "7511"})
	assert_true(bool(out.get("ok", false)), "the isolated arrears walk failed")
	assert_eq(out.get("arrears", []), [false, true, false],
		"the walk did not read clear, then arrears, then clear")
	var cash: Array = out.get("cash", [])
	assert_eq(cash.size(), 3, "the walk printed %d readings" % cash.size())
	assert_gte(int(cash[2]), 0, "the recovered month left the club in the red")


func test_credit_cash_many_credits_every_club_once() -> void:
	var season = _fresh("Cash Batch")
	var a := _club_in("PL", 0)
	var b := _club_in("PL", 1)
	var before_a := int(PLDatabase.row(
		"SELECT cash FROM club_finance WHERE club_id = ?;", [a]).get("cash", 0))
	var before_b := int(PLDatabase.row(
		"SELECT cash FROM club_finance WHERE club_id = ?;", [b]).get("cash", 0))
	assert_true(MarketFinance.credit_cash_many({}), "an empty batch was not a no-op")
	assert_true(MarketFinance.credit_cash_many({
		a: {"amount": 120, "date": DATE}, b: {"amount": 80, "date": DATE},
	}), "the batched credit failed")
	var after_a := int(PLDatabase.row(
		"SELECT cash FROM club_finance WHERE club_id = ?;", [a]).get("cash", 0))
	var after_b := int(PLDatabase.row(
		"SELECT cash FROM club_finance WHERE club_id = ?;", [b]).get("cash", 0))
	assert_eq(after_a - before_a, 120, "the first club did not receive its batch credit")
	assert_eq(after_b - before_b, 80, "the second club did not receive its batch credit")
	assert_true(season != null, "the cash batch season was not created")


func test_the_rationale_copy_formats_every_amount_in_the_display_currency() -> void:
	var raw := '{"v":1,"track":"prospect","player":{"pos":"CM","group":"MID","age":18,"ovr":68,"pot":84,"value":45000000,"ask":51500000,"listed":false},"buyer_group":{"group":"MID","league_median":75,"depth":7,"required":6,"best_ovr":88,"severity":0.0,"incumbents":[]},"prospect":{"pot_gap":9,"weight_kind":"corridor","weight":1.5},"finance":{"budget_before":120000000,"fee":59200000,"budget_share_pct":49,"wage_room_before":18460000,"weekly_wage":62000}}'
	Prefs.save_currency("GBP")
	var gbp := JSON.stringify(MarketRationaleCopy.sections(raw))
	assert_true(gbp.contains("Available transfer budget %s"
		% MarketCurrency.format(120000000, "GBP")), "the pound budget left its currency")
	Prefs.save_currency("EUR")
	var eur := JSON.stringify(MarketRationaleCopy.sections(raw))
	assert_true(eur.contains("Available transfer budget %s"
		% MarketCurrency.format(120000000, "EUR")), "the euro budget left its currency")
	assert_true(eur.contains("Offer %s (49%% of budget)"
		% MarketCurrency.format(59200000, "EUR")), "the euro offer left its currency")
	assert_true(eur.contains("Player value %s" % MarketCurrency.format(45000000, "EUR")),
		"the euro valuation left its currency")
	assert_true(eur.contains("Asking price %s" % MarketCurrency.format(51500000, "EUR")),
		"the euro asking price left its currency")
	assert_true(eur.contains("Weekly wage room %s/wk"
		% MarketCurrency.format(int(round(18460000.0 / 52.0)), "EUR")),
		"the euro wage room left its currency")
	assert_true(eur.contains("Offered wage %s/wk" % MarketCurrency.format(62000, "EUR")),
		"the euro weekly wage left its currency")
	var clause_snap: Dictionary = JSON.parse_string(raw)
	clause_snap["release_clause"] = {"amount": 5_500_000, "met": false, "capped": false}
	var clause_raw := JSON.stringify(clause_snap)
	var clause_eur := JSON.stringify(MarketRationaleCopy.sections(clause_raw))
	assert_true(clause_eur.contains("Release clause %s" % MarketCurrency.format(5500000, "EUR")),
		"the euro release clause left its currency")
	assert_true(MarketRationaleCopy.compact(clause_raw, "Club", 5_500_000, false).contains(
		"Release clause met (%s)" % MarketCurrency.format(5500000, "EUR")),
		"the compact clause callout left its currency")
	Prefs.save_currency("USD")
	var usd := JSON.stringify(MarketRationaleCopy.sections(raw))
	assert_true(usd.contains("Available transfer budget %s"
		% MarketCurrency.format(120000000, "USD")), "the dollar budget left its currency")
	assert_true(usd.contains("Offered wage %s/wk" % MarketCurrency.format(62000, "USD")),
		"the dollar weekly wage left its currency")
	Prefs.save_currency("GBP")
	assert_ne(gbp, eur, "switching to the euro changed nothing")
	assert_ne(gbp, usd, "switching to the dollar changed nothing")
	var stored: Dictionary = JSON.parse_string(raw)
	assert_eq(int((stored["finance"] as Dictionary)["fee"]), 59200000,
		"the display currency altered the stored pounds")


func test_potential_premium_copy_formats_base_values_in_the_display_currency() -> void:
	var snap := {"v": 1, "track": "prospect",
		"player": {"pos": "CM", "group": "MID", "age": 18, "ovr": 68, "pot": 84,
			"value": 45_000_000, "ask": 51_500_000, "listed": false},
		"buyer_group": {"group": "MID", "league_median": 75, "depth": 6, "required": 6,
			"best_ovr": 72, "severity": 0.0, "incumbents": []},
		"finance": {"budget_before": 120_000_000, "fee": 59_200_000,
			"budget_share_pct": 49, "wage_room_before": 18_460_000, "weekly_wage": 62_000},
		"prospect": {"pot_gap": 9, "weight_kind": "corridor", "weight": 1.5},
		"pricing": {"base_value": 30_000_000, "potential_mult": 1.4,
			"factors": ["homegrown_prospect"]}}
	var raw := JSON.stringify(snap)
	var breakdown := {"has_potential_premium": true, "base_value": 30_000_000,
		"value": 45_000_000}
	var rendered: Array = []
	for currency in ["GBP", "EUR", "USD"]:
		Prefs.save_currency(str(currency))
		var base := MarketCurrency.format(30_000_000, str(currency))
		var sections := MarketRationaleCopy.sections(raw)
		var player_lines: Array = (sections[1] as Dictionary).get("lines", [])
		assert_true(player_lines.size() >= 1,
			"the premium player lines vanished in %s" % currency)
		assert_true(str(player_lines[0]).contains(
			"(includes youth potential; base %s)" % base),
			"the base value left %s" % currency)
		assert_true(MarketRationaleCopy.player_value_note(breakdown).contains(
			"(base value %s)" % base), "the player value note left %s" % currency)
		rendered.append(str(player_lines[0]))
	Prefs.save_currency("GBP")
	assert_ne(rendered[0], rendered[1], "switching to the euro changed nothing")
	assert_ne(rendered[0], rendered[2], "switching to the dollar changed nothing")
	var stored: Dictionary = JSON.parse_string(raw)
	assert_eq(int((stored["pricing"] as Dictionary)["base_value"]), 30_000_000,
		"the display currency altered the stored base value")
