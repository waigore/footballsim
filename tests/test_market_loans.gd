extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_loans_445")
var CACHE_DIR := TestScratch.dir("cache_market_loans_445")
const SEED := 6450
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonClock.create("_loans_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the loans pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeasonClock).close()
	opened.clear()
	pristine_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonClock:
	assert_true(pristine_ready, "the loans pristine season was never snapped")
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


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _free_slots(club_id: String, count: int) -> void:
	var low := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr, id LIMIT ?;",
		[club_id, maxi(count, 1)])
	for row in low:
		var player_id := str(row["id"])
		PLDatabase.execute("DELETE FROM player_registration WHERE player_id = ? AND club_id = ?;",
			[player_id, club_id])
		PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])


func _player_club(player_id: String) -> String:
	return str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player_id]).get("club_id", ""))


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _terms(player_id: String, overrides: Dictionary = {}) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var terms := {
		"wage": int(contract.get("wage", 5000)), "wage_loanee": int(contract.get("wage", 5000)),
		"start_date": DATE, "end_date": "2027-05-31", "fee": 0,
		"option_kind": "none", "buy_fee": 0, "trigger_kind": "", "trigger_value": "",
	}
	for key in overrides:
		terms[key] = overrides[key]
	return terms


func _loan(season: LeagueSeasonClock, parent: String, loanee: String, player: String,
		overrides: Dictionary = {}, date: String = DATE) -> Dictionary:
	var proposed := MarketLoans.propose(season.save, parent, loanee, player, _terms(player, overrides),
		date)
	var id := str(proposed.get("loan", ""))
	assert_true(id != "", "the loan was not proposed")
	return MarketLoans.seal(id, date)


func test_a_loan_moves_him_to_the_loanee_and_keeps_the_contract() -> void:
	var season := _fresh("Loan Register")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var contract_club := str(MarketDealRecords.active_contract(player).get("club_id", ""))
	var out := _loan(season, parent, loanee, player)
	assert_true(bool(out.get("ok", false)), "the loan did not seal: %s" % str(out.get("state", "")))
	assert_eq(_player_club(player), loanee, "player.club_id did not move to the loanee")
	assert_eq(str(MarketDealRecords.active_contract(player).get("club_id", "")), contract_club,
		"the parent lost the contract")
	var registration := MarketDealRecords.registration(player,
		str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [loanee]).get(
			"competition_id", "")))
	assert_eq(str(registration.get("kind", "")), "loan", "the registration is not a loan")
	assert_eq(str(registration.get("club_id", "")), loanee, "the registration is elsewhere")


func test_the_two_wage_shares_sum_to_the_weekly_wage() -> void:
	var season := _fresh("Loan Split")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var out := _loan(season, parent, loanee, player, {"wage": wage, "wage_loanee": wage / 2})
	assert_true(bool(out.get("ok", false)), "the split loan did not seal")
	var loan := MarketLoanRecords.load(str(out.get("loan", "")))
	assert_eq(int(loan.get("wage_parent", 0)) + int(loan.get("wage_loanee", 0)), wage,
		"the shares do not sum to the wage")
	assert_eq(int(loan.get("wage_loanee", 0)), wage / 2, "the loanee's share is wrong")


func test_the_caps_refuse_the_seventh_out() -> void:
	var season := _fresh("Loan Caps Out")
	var parent := _club_in("PL", 0)
	var squad := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 7;", [parent])
	assert_gte(squad.size(), 7, "the parent has too few players for the out-cap test")
	var lent := 0
	for i in range(6):
		var loanee := _club_in("PL", i + 1)
		if bool(_loan(season, parent, loanee, str(squad[i]["id"])).get("ok", false)):
			lent += 1
	assert_eq(lent, 6, "the parent did not lend its six")
	var seventh := MarketLoans.propose(season.save, parent, _club_in("PL", 7), str(squad[6]["id"]),
		_terms(str(squad[6]["id"])), DATE)
	assert_eq(str(MarketLoans.seal(str(seventh.get("loan", "")), DATE).get("reason", "")),
		"loan_cap_out", "a seventh loan out was allowed")


func test_the_in_cap_refuses_a_seventh_at_the_loanee() -> void:
	var season := _fresh("Loan In Cap")
	var recipient := _club_in("PL", 15)
	_free_slots(recipient, 3)
	var parents: Array = []
	for i in range(7):
		var parent := _club_in("PL", i)
		if parent != recipient:
			parents.append(parent)
	var taken := 0
	for i in range(6):
		var parent := str(parents[i])
		var out := _loan(season, parent, recipient, _player_at(parent))
		if bool(out.get("ok", false)):
			taken += 1
	assert_eq(taken, 6, "the loanee did not take its six")
	var extra := str(parents[6])
	var seventh := MarketLoans.propose(season.save, extra, recipient, _player_at(extra),
		_terms(_player_at(extra)), DATE)
	assert_eq(str(MarketLoans.seal(str(seventh.get("loan", "")), DATE).get("reason", "")),
		"loan_cap_in", "a seventh loan in was allowed")


func test_the_pair_cap_refuses_a_third_from_one_club() -> void:
	var season := _fresh("Loan Pair")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var squad := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 4;", [parent])
	var accepted := 0
	for i in range(2):
		if bool(_loan(season, parent, loanee, str(squad[i]["id"])).get("ok", false)):
			accepted += 1
	assert_eq(accepted, 2, "the pair's first two loans did not land")
	var third := MarketLoans.propose(season.save, parent, loanee, str(squad[2]["id"]),
		_terms(str(squad[2]["id"])), DATE)
	var refused := MarketLoans.seal(str(third.get("loan", "")), DATE)
	assert_eq(str(refused.get("reason", "")), MarketLoanRules.CAP_PAIR,
		"a third loan from one club was allowed")


func test_a_closed_window_refuses_the_loan() -> void:
	var season := _fresh("Loan Window")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var proposed := MarketLoans.propose(season.save, parent, loanee, player, _terms(player), CLOSED)
	var refused := MarketLoans.seal(str(proposed.get("loan", "")), CLOSED)
	assert_eq(str(refused.get("reason", "")), "window_closed", "a closed window loaned")
	assert_eq(_player_club(player), parent, "a refused loan moved the player")


func test_a_failed_registration_discards_the_loan() -> void:
	var season := _fresh("Loan Registration Fail")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var proposed := MarketLoans.propose(season.save, parent, loanee, player, _terms(player), DATE)
	var loan_id := str(proposed.get("loan", ""))
	MarketRegistrationGate.force_write_failure = true
	var refused := MarketLoans.seal(loan_id, DATE)
	MarketRegistrationGate.force_write_failure = false
	assert_eq(str(refused.get("reason", "")), "registration", "a failed write sealed the loan")
	assert_eq(str(refused.get("state", "")), "failed", "a failed registration kept the loan state")
	assert_true(MarketLoanRecords.load(loan_id).is_empty(), "the failed loan row survived")
	assert_eq(_player_club(player), parent, "a failed loan moved the player")


func test_an_appearance_trigger_converts_through_the_permanent_path() -> void:
	var season := _fresh("Loan Trigger")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {
		"option_kind": "obligation", "buy_fee": 3_000_000,
		"trigger_kind": "appearances_n", "trigger_value": "10"})
	assert_true(bool(out.get("ok", false)), "the obligation loan did not seal")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals) VALUES (?, 'PL', ?, 0, 10, 2);", [player, loanee])
	var fired := MarketLoans.fire_obligations(season.save, "2026-10-01")
	assert_eq(fired, 1, "the appearance trigger did not fire")
	var loan := MarketLoanRecords.load(str(out.get("loan", "")))
	assert_eq(str(loan.get("status", "")), MarketLoanRecords.CONVERTED, "the loan did not convert")
	assert_eq(_player_club(player), loanee, "the permanent move did not land")
	var deal := MarketDealRecords.load(str(loan.get("deal_id", "")))
	assert_eq(str(deal.get("state", "")), MarketDealRecords.SIGNED, "the buying deal did not sign")
	assert_eq(str(deal.get("kind", "")), "loan_converted", "the deal is not a converted loan")


func test_a_season_end_trigger_converts_and_return_writes_history() -> void:
	var season := _fresh("Loan Return")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var plain := _loan(season, parent, loanee, player)
	assert_true(bool(plain.get("ok", false)), "the plain loan did not seal")
	var returned := MarketLoans.return_loan(str(plain.get("loan", "")), "2027-05-31")
	assert_eq(str(returned.get("state", "")), MarketLoanRecords.RETURNED, "the loan did not return")
	assert_eq(_player_club(player), parent, "the return did not restore player.club_id")
	assert_eq(str(MarketDealRecords.active_contract(player).get("club_id", "")), parent,
		"the return moved the contract")
	var spell := PLDatabase.row(
		"SELECT to_date FROM player_history WHERE player_id = ? AND club_id = ? AND kind = 'loan';",
		[player, loanee])
	assert_eq(str(spell.get("to_date", "")), "2027-05-31", "the return wrote no history")


func test_a_loan_returns_on_its_end_date_while_fixtures_remain() -> void:
	var season := _fresh("Loan End Date")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {"end_date": "2027-01-31"})
	assert_true(bool(out.get("ok", false)), "the winter loan did not seal")
	var early := MarketLoans.review(season.save, "2027-01-30")
	assert_eq(int(early.get("returned", 0)), 0, "the loan returned before its end date")
	assert_eq(_player_club(player), loanee, "the loanee lost him before the end date")
	var on_day := MarketLoans.review(season.save, "2027-01-31")
	assert_eq(int(on_day.get("returned", 0)), 1, "the loan did not return on its end date")
	assert_eq(_player_club(player), parent, "the end date did not bring him home")


func test_a_loan_end_past_the_season_returns_at_the_season_end() -> void:
	var season := _fresh("Loan Season End")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {"end_date": "2027-07-01"})
	assert_true(bool(out.get("ok", false)), "the long loan did not seal")
	var stop := MarketLoanObligations.season_end(season.save)
	assert_true(stop != "", "the season has no end date")
	var before := MarketLoans.review(season.save, CalendarArithmetic.add_days(stop, -1))
	assert_eq(int(before.get("returned", 0)), 0, "the loan returned before the season end")
	var on_stop := MarketLoans.review(season.save, stop)
	assert_eq(int(on_stop.get("returned", 0)), 1, "the loan stayed past the season end")
	assert_eq(_player_club(player), parent, "the season-end backstop did not bring him home")


func test_a_same_day_season_end_buy_out_converts_instead_of_returning() -> void:
	var season := _fresh("Loan Same Day")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {
		"end_date": "2027-07-01", "option_kind": "obligation", "buy_fee": 2_000_000,
		"trigger_kind": "season_end", "trigger_value": ""})
	assert_true(bool(out.get("ok", false)), "the season-end obligation loan did not seal")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 0 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	var stop := MarketLoanObligations.season_end(season.save)
	var reviewed := MarketLoans.review(season.save, stop)
	assert_eq(int(reviewed.get("converted", 0)), 1, "the season-end buy-out did not fire")
	assert_eq(int(reviewed.get("returned", 0)), 0, "the loan returned instead of converting")
	var loan := MarketLoanRecords.load(str(out.get("loan", "")))
	assert_eq(str(loan.get("status", "")), MarketLoanRecords.CONVERTED,
		"the same-day buy-out did not sign")
	assert_eq(_player_club(player), loanee, "the conversion did not keep him at the loanee")


func test_god_can_recall_on_a_closed_window() -> void:
	var season := _fresh("Loan Recall")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player)
	assert_true(bool(out.get("ok", false)), "the recall loan did not seal")
	var recalled := MarketLoans.recall(str(out.get("loan", "")), CLOSED)
	assert_eq(str(recalled.get("state", "")), MarketLoanRecords.RETURNED,
		"the god recall did not return the loan")
	assert_eq(_player_club(player), parent, "the recalled player is still at the loanee")
	var loan := MarketLoanRecords.load(str(out.get("loan", "")))
	assert_eq(str(loan.get("return_reason", "")), "god_recall", "the recall left no god reason")


func test_a_recall_through_a_compulsory_buy_is_refused() -> void:
	var season := _fresh("Loan Recall Obligation")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {
		"option_kind": "obligation", "buy_fee": 2_000_000,
		"trigger_kind": "appearances_n", "trigger_value": "10"})
	assert_true(bool(out.get("ok", false)), "the obligation loan did not seal")
	var refused := MarketLoans.recall(str(out.get("loan", "")), DATE)
	assert_false(bool(refused.get("ok", true)), "the recall cut through the obligation")
	assert_eq(str(refused.get("reason", "")), "recall_obligation", "the recall named another reason")
	assert_eq(str(MarketLoanRecords.load(str(out.get("loan", ""))).get("status", "")),
		MarketLoanRecords.ACTIVE, "the refused recall changed the loan")


func test_a_parent_sale_while_loaned_is_refused() -> void:
	var season := _fresh("Loan Parent Sale")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player)
	assert_true(bool(out.get("ok", false)), "the sale loan did not seal")
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var third := _club_in("PL", 2)
	var terms := {"fee": 1_000_000, "wage": maxi(wage, 5000), "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var opened := MarketDeals.propose(season.save, parent, third, player, terms, DATE)
	var agreed := MarketDeals.agree(str(opened.get("deal", "")), DATE, {})
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.NOT_AT_CLUB,
		"the parent sold a player who is out on loan")


func test_a_loanee_sale_while_loaned_is_refused() -> void:
	var season := _fresh("Loan Loanee Sale")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player)
	assert_true(bool(out.get("ok", false)), "the sale loan did not seal")
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var third := _club_in("PL", 2)
	var terms := {"fee": 1_000_000, "wage": maxi(wage, 5000), "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var opened := MarketDeals.propose(season.save, loanee, third, player, terms, DATE)
	var agreed := MarketDeals.agree(str(opened.get("deal", "")), DATE, {})
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.NOT_AT_CLUB,
		"the loanee sold a player who is out on loan")
	assert_eq(_player_club(player), loanee, "the refused loanee sale moved the player")


func test_a_returned_loan_reopens_its_cap_slots() -> void:
	var season := _fresh("Loan Caps Reopen")
	var parent := _club_in("PL", 0)
	var squad := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 7;", [parent])
	assert_gte(squad.size(), 7, "the parent has too few players for the reopen test")
	var lent: Array = []
	for i in range(6):
		var out := _loan(season, parent, _club_in("PL", i + 1), str(squad[i]["id"]))
		assert_true(bool(out.get("ok", false)), "loan %d did not seal" % i)
		lent.append(str(out.get("loan", "")))
	assert_eq(MarketLoans.return_loan(str(lent[0]), DATE).get("state", ""),
		MarketLoanRecords.RETURNED, "the first loan did not return")
	var seventh := MarketLoans.propose(season.save, parent, _club_in("PL", 7),
		str(squad[6]["id"]), _terms(str(squad[6]["id"])), DATE)
	var sealed := MarketLoans.seal(str(seventh.get("loan", "")), DATE)
	assert_true(bool(sealed.get("ok", false)),
		"a returned loan kept the parent's out slot: %s" % str(sealed.get("reason", "")))


func test_an_obligation_with_negative_cash_still_commits() -> void:
	var season := _fresh("Loan Debt")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {
		"option_kind": "obligation", "buy_fee": 2_000_000,
		"trigger_kind": "season_end", "trigger_value": ""})
	assert_true(bool(out.get("ok", false)), "the season-end obligation loan did not seal")
	PLDatabase.execute("UPDATE club_finance SET cash = -1 WHERE club_id = ?;", [loanee])
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE status <> 'played';")
	var fired := MarketLoans.fire_obligations(season.save, "2027-05-24")
	assert_eq(fired, 1, "the obligation did not fire with the loanee in debt")
	assert_eq(_player_club(player), loanee, "the debt blocked the obligation")
	assert_lt(MarketFinance.cash(loanee), 0, "the deal did not let the cash go negative")


func test_an_option_never_auto_fires_from_a_trigger() -> void:
	var season := _fresh("Loan Option Auto")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {
		"option_kind": "option", "buy_fee": 1_000_000,
		"trigger_kind": "appearances_n", "trigger_value": "1"})
	assert_true(bool(out.get("ok", false)), "the option loan did not seal")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals) VALUES (?, 'PL', ?, 0, 5, 0);", [player, loanee])
	assert_eq(MarketLoans.fire_obligations(season.save, "2026-10-01"), 0,
		"an option auto-fired from its trigger")
	assert_eq(str(MarketLoanRecords.load(str(out.get("loan", ""))).get("status", "")),
		MarketLoanRecords.ACTIVE, "the option left the active list")


func test_an_obligation_needs_a_trigger() -> void:
	var season := _fresh("Loan Obligation Trigger")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var refused := MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"option_kind": "obligation", "buy_fee": 1_000_000,
			"trigger_kind": ""}), DATE)
	assert_eq(str(refused.get("code", "")), MarketLoanRules.BUY_TERMS,
		"an obligation without a trigger was allowed")


func test_a_trigger_on_a_none_loan_never_converts() -> void:
	var season := _fresh("Loan None Trigger")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {
		"buy_fee": 1_000_000, "trigger_kind": "season_end", "trigger_value": ""})
	assert_true(bool(out.get("ok", false)), "the plain loan with a trigger did not seal")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE status <> 'played';")
	assert_eq(MarketLoans.fire_obligations(season.save, "2027-05-24"), 0,
		"a loan with no buy path auto-converted")
	assert_eq(str(MarketLoanRecords.load(str(out.get("loan", ""))).get("status", "")),
		MarketLoanRecords.ACTIVE, "the plain loan left the active list")


func test_god_exercises_an_option_through_the_permanent_path() -> void:
	var season := _fresh("Loan Option")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	PLDatabase.execute("UPDATE club_finance SET cash = 100000000 WHERE club_id = ?;", [loanee])
	MarketSandbox.fund_wage_room()
	var out := _loan(season, parent, loanee, player, {
		"option_kind": "option", "buy_fee": 2_000_000, "trigger_kind": ""})
	assert_true(bool(out.get("ok", false)), "the option loan did not seal")
	var before := MarketFinance.cash(loanee)
	var exercised := MarketLoans.exercise_option(str(out.get("loan", "")), DATE)
	assert_eq(str(exercised.get("state", "")), MarketLoanRecords.CONVERTED,
		"god could not exercise the option")
	assert_eq(_player_club(player), loanee, "the option move did not land")
	var deal := MarketDealRecords.load(str(exercised.get("deal", "")))
	assert_eq(str(deal.get("kind", "")), "loan_option", "the option is not a loan_option deal")
	assert_eq(str(deal.get("state", "")), MarketDealRecords.SIGNED, "the option deal did not sign")
	assert_eq(MarketFinance.cash(loanee), before - 2_000_000,
		"the option did not pay the buy fee")


func test_an_option_pays_under_normal_cash_rules() -> void:
	var season := _fresh("Loan Option Poor")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {
		"option_kind": "option", "buy_fee": 2_000_000, "trigger_kind": ""})
	assert_true(bool(out.get("ok", false)), "the option loan did not seal")
	PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;", [loanee])
	var exercised := MarketLoans.exercise_option(str(out.get("loan", "")), DATE)
	assert_false(str(exercised.get("state", "")) == MarketLoanRecords.CONVERTED,
		"an option converted with no cash to pay the fee")
	assert_eq(str(exercised.get("reason", "")), MarketDealRules.NO_CASH,
		"the refused option named another reason")
	assert_eq(str(MarketLoanRecords.load(str(out.get("loan", ""))).get("status", "")),
		MarketLoanRecords.ACTIVE, "a refused option left the active list")


func test_the_market_ai_exercises_an_option_only_by_need() -> void:
	var season := _fresh("Loan Ai Option")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	PLDatabase.execute("UPDATE club_finance SET cash = 100000000 WHERE club_id = ?;", [loanee])
	MarketSandbox.fund_wage_room()
	var group := MarketNeeds.group_of(str(PLDatabase.row(
		"SELECT pos FROM player WHERE id = ?;", [player]).get("pos", "")))
	var need := int(MarketNeeds.required().get(group, 0))
	var squad := PLDatabase.rows("SELECT id FROM player WHERE club_id = ? AND id <> ? "
		+ "ORDER BY ovr DESC;", [loanee, player])
	var keep := maxi(need - 1, 0)
	for i in range(keep, squad.size()):
		var moved := str((squad[i] as Dictionary).get("id", ""))
		PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [moved])
	MarketNeeds.invalidate()
	var out := _loan(season, parent, loanee, player, {
		"option_kind": "option", "buy_fee": 2_000_000, "trigger_kind": ""})
	assert_true(bool(out.get("ok", false)), "the AI option loan did not seal")
	assert_true(MarketLoanObligations.need_positive(MarketLoanRecords.load(
		str(out.get("loan", "")))), "the loanee reads no need for the group")
	var exercised := MarketLoanObligations.exercise_options(season.save, DATE)
	assert_eq(exercised, 1, "the AI did not exercise the option it needs")
	assert_eq(str(MarketLoanRecords.load(str(out.get("loan", ""))).get("status", "")),
		MarketLoanRecords.CONVERTED, "the AI option did not convert")


func test_the_isolation_holds_without_the_ai_or_news_module() -> void:
	var season := _fresh("Loan Isolation")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player)
	assert_true(bool(out.get("ok", false)), "the loan did not seal")
	assert_eq(int(out.get("wage_parent", 0)) + int(out.get("wage_loanee", 0)),
		int(MarketDealRecords.active_contract(player).get("wage", 0)),
		"the sealed loan does not read back its split")
	assert_true(not MarketLoans.due(season.save, DATE).has(str(out.get("loan", ""))),
		"a fresh loan is already due")


func test_the_player_page_reads_the_loan() -> void:
	var season := _fresh("Loan Page")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	var out := _loan(season, parent, loanee, player, {"option_kind": "option", "buy_fee": 1_000_000})
	assert_true(bool(out.get("ok", false)), "the option loan did not seal")
	var blocks := WikiPlayerDeals.loan_blocks(player)
	assert_false(blocks.is_empty(), "the player page has no loan block")
	var items := _items(blocks)
	assert_eq(str(items.get("PARENT", "")).to_upper(),
		str(PLRepositoryDoors.shared().club(parent).get("name", "")).to_upper(), "the page names the wrong parent")
	assert_eq(str(items.get("BUY", "")).begins_with("OPTION"), true, "the buy term is wrong")


func _items(blocks: Array) -> Dictionary:
	var out := {}
	for block in blocks:
		var row: Dictionary = block
		if str(row.get("k", "")) != "kv":
			continue
		for item in row.get("items", []):
			var pair: Array = item
			out[str(pair[0])] = pair[1]
	return out


func test_the_engine_refuses_an_empty_loan() -> void:
	var season := _fresh("Loan Empty")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var player := _player_at(parent)
	assert_eq(str(MarketLoans.seal("", DATE).get("reason", "")), "no_loan", "an empty loan sealed")
	assert_eq(str(MarketLoans.return_loan("", DATE).get("reason", "")), "no_loan",
		"an empty loan returned")
	assert_eq(str(MarketLoans.buy("", DATE).get("reason", "")), "no_loan", "an empty loan bought")
	assert_eq(str(MarketLoans.trigger("", DATE).get("reason", "")), "no_loan",
		"an empty loan triggered")
	assert_eq(str(MarketLoans.propose(season.save, "", "", "", {}, DATE).get("reason", "")),
		MarketLoanRules.TERMS, "an empty loan was written")
	assert_eq(str(MarketLoans.propose(null, parent, loanee, player,
		{"wage": 1000, "wage_loanee": 1000}, "").get("reason", "")),
		"no_date", "a dateless loan was written")
	assert_true(MarketLoans.due(null, "").is_empty(), "a dateless due scan returned loans")
	assert_true(MarketLoanRecords.load("").is_empty(), "an empty loan loaded a row")
	assert_false(MarketLoanRecords.update("", {"fee": 1}), "an empty loan updated")
	assert_true(MarketLoanRecords.active_for("").is_empty(), "an empty player held a loan")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, parent, player, _terms(player), DATE)
		.get("code", "")), MarketLoanRules.TERMS, "a same-club loan was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"option_kind": "obligation", "buy_fee": 0}), DATE).get("code", "")),
		MarketLoanRules.BUY_TERMS, "an obligation without a fee was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"option_kind": "mystery"}), DATE).get("code", "")),
		MarketLoanRules.BUY_TERMS, "an unknown buy term was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"trigger_kind": "mystery"}), DATE).get("code", "")),
		MarketLoanRules.BUY_TERMS, "an unknown trigger was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"end_date": "2026-08-01"}), DATE).get("code", "")),
		MarketLoanRules.TERMS, "a backwards loan term was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"end_date": "2026-09-01"}), DATE).get("code", "")),
		MarketLoanRules.TERMS, "a short loan term was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"option_kind": "option", "buy_fee": -1}), DATE).get("code", "")),
		MarketLoanRules.BUY_TERMS, "a negative buy fee was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"wage": 0}), DATE).get("code", "")),
		MarketLoanRules.TERMS, "a zero wage was allowed")
	assert_eq(str(MarketLoanRules.validate(season.save, parent, loanee, player,
		_terms(player, {"end_date": "2030-01-01"}), DATE).get("code", "")),
		MarketLoanRules.TERMS, "an overlong loan term was allowed")
	var default_terms := _terms(player, {"end_date": "", "days": 180})
	default_terms["start_date"] = DATE
	var defaulted := MarketLoanRules.validate(season.save, parent, loanee, player, default_terms, DATE)
	assert_true(bool(defaulted.get("ok", false)), "the default term was refused")
	assert_eq(str(defaulted.get("end_date", "")), CalendarArithmetic.add_days(DATE, 180),
		"the default term is not 180 days")
	assert_true(MarketLoanRules._club("").is_empty(), "an empty club read a row")
	assert_true(bool(MarketLoanRules.validate(null, parent, loanee, player, _terms(player), DATE)
		.get("ok", false)), "a null season refused a valid loan")
	assert_eq(int(MarketLoanRecords.count_out("", 0)), 0, "an empty parent counted loans")
	assert_eq(int(MarketLoanRecords.count_in("", 0)), 0, "an empty loanee counted loans")
	assert_eq(int(MarketLoanRecords.count_pair("", "", 0)), 0, "an empty pair counted loans")
	assert_false(MarketLoans.triggered(null, {"trigger_kind": ""}, DATE),
		"an empty trigger kind fired")
	assert_false(MarketLoans.triggered(null, {
		"trigger_kind": "club_promoted", "loanee_club_id": loanee, "player_id": player}, DATE),
		"a null-season promotion trigger fired")
	assert_false(MarketLoans.triggered(season.save, {
		"trigger_kind": "league_position", "trigger_value": "0",
		"loanee_club_id": loanee, "player_id": player}, DATE),
		"a zero league-position trigger fired")
	assert_false(MarketLoans.triggered(season.save, {
		"trigger_kind": "league_position", "trigger_value": "1",
		"loanee_club_id": loanee, "player_id": player}, DATE),
		"an unmet league-position trigger fired")
	assert_false(MarketLoans.triggered(null, {
		"trigger_kind": "season_end", "loanee_club_id": loanee, "player_id": player}, DATE),
		"a null-season season-end trigger fired")
	assert_false(MarketLoans.triggered(season.save, {
		"trigger_kind": "unknown", "loanee_club_id": loanee, "player_id": player}, DATE),
		"an unknown trigger kind fired")
	assert_eq(MarketLoanRegister.competition_of(""), "",
		"an empty club still resolved a competition")
	MarketLoanRegister.mark("missing-player", "missing-club", 0)
	assert_false(MarketLoanRegister.apply({
		"player_id": "", "loanee_club_id": "", "parent_club_id": "", "id": "",
		"season_index": 0}), "an empty loan registration still applied")
	assert_eq(str(MarketLoans.recall("", DATE).get("reason", "")), "no_loan",
		"an empty loan recalled")
	assert_true(MarketLoanObligations.season_end(null) == "",
		"a null save still held a season end")
	assert_true(MarketLoanObligations.linked_payload(null).is_empty(),
		"a null save still held a linked payload")
	assert_false(MarketLoanObligations.season_over(null, DATE),
		"a null save still ended the season")
	assert_false(MarketLoanObligations.position_met("", 1),
		"an empty club still met a league position")
	assert_true(str(WikiPlayerDeals.buy_label("obligation", 2_000_000)).begins_with("OBLIGATION"),
		"the obligation buy label is wrong")
	assert_eq(WikiPlayerDeals.buy_label("none", 0), "NONE", "the plain buy label is wrong")
	assert_eq(WikiPlayerDeals.trigger_label("", ""), "—", "an empty trigger label is wrong")
	assert_eq(WikiPlayerDeals.trigger_label("season_end", ""), "SEASON_END",
		"a valueless trigger label is wrong")
	assert_eq(WikiPlayerDeals.trigger_label("league_position", "4"), "LEAGUE_POSITION 4",
		"a valued trigger label is wrong")


func test_position_and_promotion_triggers_share_one_season() -> void:
	var season := _fresh("Loan Triggers")
	var parent := _club_in("PL", 0)
	var loanee := _club_in("PL", 1)
	var squad := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 2;", [parent])
	assert_gte(squad.size(), 2, "the parent has too few players for the trigger pair")
	var position_player := str(squad[0]["id"])
	var promotion_player := str(squad[1]["id"])
	var position := _loan(season, parent, loanee, position_player, {
		"option_kind": "obligation", "buy_fee": 1_000_000,
		"trigger_kind": "league_position", "trigger_value": "99"})
	assert_true(bool(position.get("ok", false)), "the position loan did not seal")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 0 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	assert_eq(MarketLoans.fire_obligations(season.save, "2026-10-01"), 1,
		"the league-position trigger did not fire inside the top 99")
	assert_eq(_player_club(position_player), loanee, "the position move did not land")
	var promotion := _loan(season, parent, _club_in("PL", 2), promotion_player, {
		"option_kind": "obligation", "buy_fee": 1_000_000,
		"trigger_kind": "club_promoted", "trigger_value": ""})
	assert_true(bool(promotion.get("ok", false)), "the promotion loan did not seal")
	assert_eq(MarketLoans.fire_obligations(season.save, "2026-10-01"), 0,
		"a promotion fired before the season settled")
	season.save.put_meta(SeasonSettle.LINKED_KEY, JSON.stringify({
		"pyramid": {"links": [{"top": "PL", "bottom": "CH", "to_top": [_club_in("PL", 2)]}]}}))
	assert_eq(MarketLoans.fire_obligations(season.save, "2027-05-24"), 1,
		"a promotion did not fire from the settle payload")
	var manual_parent := _club_in("PL", 3)
	var manual_loanee := _club_in("PL", 4)
	var manual_player := _player_at(manual_parent)
	var manual := _loan(season, manual_parent, manual_loanee, manual_player, {
		"option_kind": "obligation", "buy_fee": 1_000_000, "trigger_kind": "season_end"})
	var loan_id := str(manual.get("loan", ""))
	assert_true(bool(manual.get("ok", false)), "the season-end loan did not seal")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played';")
	assert_eq(str(MarketLoans.trigger(loan_id, DATE).get("state", "")),
		MarketLoanRecords.CONVERTED, "the manual trigger failed")
	assert_true(bool(MarketLoans.trigger(loan_id, DATE).get("ok", false)),
		"a second trigger on a converted loan errored")
	assert_true(bool(MarketLoans.return_loan(loan_id, DATE).get("ok", false)),
		"returning a converted loan errored")
	assert_true(bool(MarketLoans.buy(loan_id, DATE).get("ok", false)),
		"buying a converted loan errored")


func test_the_loan_verb_runs_without_the_ai_or_news_module() -> void:
	var verb: Script = load("res://tools/market_sim/loan.gd")
	var out: Dictionary = verb.run({"seed": "7045", "trigger": "appearances_n=10"})
	assert_true(bool(out.get("ok", false)), "the loan verb did not settle: %s" % str(out))
	assert_true(bool(out.get("split_ok", false)), "the verb's split did not sum to the wage")
	assert_eq(int(out.get("fired", 0)), 1, "the verb did not fire the appearance obligation")
