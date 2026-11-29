extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_arrears_599")
var CACHE_DIR := TestScratch.dir("cache_market_arrears_599")
const SEED := 6599
const DATE := "2026-08-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_arrears_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the arrears pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the arrears pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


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
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _outsider(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age >= 21 " +
		"ORDER BY ovr DESC, id LIMIT 1;", [club_id]).get("id", ""))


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


func _propose(season: LeagueSeason, from: String, to: String, player: String,
		terms: Dictionary, date: String = DATE) -> String:
	var out := MarketDeals.propose(season.save, from, to, player, terms, date)
	assert_true(str(out.get("deal", "")) != "", "the deal was not proposed")
	return str(out.get("deal", ""))


func test_a_red_month_reads_in_arrears_and_a_black_one_clears_it() -> void:
	var season := _fresh("Arrears Flag")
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
	var season := _fresh("Arrears Gate")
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
	var season := _fresh("Arrears Deal")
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
	var season := _fresh("Arrears Obligation")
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
	var season := _fresh("Arrears Completeness")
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
	var season := _fresh("Arrears Renewal")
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
	var season := _fresh("Arrears Forced Conversion")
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
	var season := _fresh("Arrears Penalty")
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
