extends GdToolsTest


const SEED := 6150
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"
const SHARED_SEED := "7043"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	MarketSandbox.set_quiet(true)
	TestMarketFixture.open("market_deals", SEED)
	assert_true(TestMarketFixture.ready(), "the deals pristine was not minted")
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	pristine_ready = false
	TestMarketFixture.close()
	MarketSandbox.set_quiet(false)


func _fresh(name: String):
	assert_true(pristine_ready, "the deals pristine season was never snapped")
	var season := TestSeasonMint.restore(TestMarketFixture.save_dir(), name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	assert_true(bool(MarketWindows.state(DATE, "ENG").get("open", false)),
		"the summer window is not open on %s" % DATE)
	assert_false(bool(MarketWindows.state(CLOSED, "ENG").get("open", false)),
		"the window is open on %s" % CLOSED)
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
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
		+ "ORDER BY ovr DESC, id LIMIT 1;", [club_id]).get("id", ""))


func _player_club(player_id: String) -> String:
	return str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player_id]).get("club_id", ""))


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _ledger_lines() -> int:
	return _count("SELECT COUNT(*) AS n FROM club_ledger;")


func _market_day() -> String:
	return str(PLDatabase.row("SELECT value FROM save_meta WHERE key = 'market_day';").get(
		"value", ""))


func _terms(player_id: String, overrides: Dictionary = {}) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var terms := {
		"fee": 5_000_000, "wage": int(contract.get("wage", 5000)), "years": 4,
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


func test_every_light_verb_is_byte_identical_on_a_repeat() -> void:
	for verb in ["clauses", "clearance", "ffp", "ledger", "loan", "windows"]:
		_repeats(verb, _verb_options(verb))


func test_the_season_verb_is_byte_identical_on_a_repeat() -> void:
	_repeats("season", _verb_options("season"))


func _repeats(verb: String, options: Dictionary) -> void:
	var first := MarketSandbox.transcript(verb, options)
	var second := MarketSandbox.transcript(verb, options)
	assert_eq(first, second, "the %s verb changed its transcript between runs" % verb)


func _verb_options(verb: String) -> Dictionary:
	if verb == "season":
		return {"seasons": "1", "seed": SHARED_SEED}
	return {"seed": SHARED_SEED}


func test_an_open_window_signs_a_domestic_deal() -> void:
	var season = _fresh("Deal Sign")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var cash_from := MarketFinance.cash(from)
	var cash_to := MarketFinance.cash(to)
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED,
		"the deal was not agreed: %s" % str(agreed.get("reason", "")))
	var done := MarketDeals.seal(deal, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the deal did not sign: %s" % str(done.get("reason", "")))
	assert_eq(str(done.get("registration", "")), "registered",
		"the commit module did not report registration")
	assert_eq(_player_club(player), to, "the player did not move")
	assert_eq(MarketFinance.cash(to), cash_to - 5_000_000, "the buyer did not pay the fee")
	assert_eq(MarketFinance.cash(from), cash_from + 5_000_000, "the seller was not paid")
	var contract := MarketDealRecords.active_contract(player)
	assert_eq(str(contract.get("club_id", "")), to, "the contract is not at the buyer")
	assert_eq(int(contract.get("wage", 0)), int(_terms(player)["wage"]), "the wage was not written")
	var registration := MarketDealRecords.registration(player, _competition(to))
	assert_eq(str(registration.get("state", "")), "registered", "the registration is not live")
	assert_gte(_count("SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ?;", [deal]), 3,
		"the timeline lost its steps")
	assert_eq(_market_day(), DATE, "the market day was not stamped")


func test_the_deal_board_names_a_mover_and_lists_free_agents() -> void:
	var season = _fresh("Deal Board")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal_id := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal_id, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED, "the board deal did not agree")
	var done := MarketDeals.seal(deal_id, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the board deal did not sign")
	var movers := MarketDealRecords.signed_movers(season.save.season_index(), 5)
	assert_false(movers.is_empty(), "the board lost its signed movers")
	var named := false
	for row in movers:
		assert_eq(str(row.get("player_name", "")),
			PLRepositoryDoors.shared().player_name(str(row.get("player_id", ""))),
			"a mover row lost the player name door")
		if str(row.get("id", "")) == str(done.get("deal", "")):
			named = true
			assert_eq(str(row.get("to_name", "")), PLRepositoryDoors.shared().club_name(to),
				"the mover lost the buyer name")
	assert_true(named, "the fresh signing is missing from the board")
	var released := _player_at(_club_in("PL", 2))
	PLDatabase.execute(
		"UPDATE player_contract SET status = 'expired' WHERE player_id = ? AND status = 'active';",
		[released])
	var agents := MarketDealRecords.free_agents(50)
	assert_false(agents.is_empty(), "the board lost its free agents")
	var listed := false
	for row in agents:
		assert_true(str(row.get("last_club", "")) != "", "a free agent lost his last club")
		if str(row.get("id", "")) == released:
			listed = true
	assert_true(listed, "the released player is missing from the free-agent board")


func test_a_closed_window_refuses_the_deal() -> void:
	var season = _fresh("Deal Window")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var ledger := _ledger_lines()
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var deal := _propose(season, from, to, player, _terms(player), CLOSED)
	var agreed := MarketDeals.agree(deal, CLOSED)
	assert_false(bool(agreed.get("ok", false)), "a closed window agreed a deal")
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.FAILED, "the deal stayed live")
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.WINDOW_CLOSED,
		"the refusal does not name the window")
	assert_eq(_ledger_lines(), ledger, "a refused deal wrote a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "a refused deal moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "a refused deal moved the seller's cash")


func test_a_player_who_is_not_at_the_club_refuses() -> void:
	var season = _fresh("Deal Club")
	var wrong := _club_in("PL", 1)
	var to := _club_in("PL", 2)
	var player := _player_at(_club_in("PL", 0))
	var agreed := MarketDeals.agree(_propose(season, wrong, to, player, _terms(player)), DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.NOT_AT_CLUB,
		"the engine moved a player who was not there")
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.FAILED, "the deal stayed live")


func test_a_live_deal_refuses_a_second() -> void:
	var season = _fresh("Deal Live")
	var from := _club_in("PL", 0)
	var player := _player_at(from)
	var first := _propose(season, from, _club_in("PL", 1), player, _terms(player))
	assert_eq(str(MarketDeals.agree(first, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the first deal did not agree")
	var second := _propose(season, from, _club_in("PL", 2), player, _terms(player))
	var agreed := MarketDeals.agree(second, DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.LIVE_DEAL,
		"two live deals were allowed")
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.FAILED, "the second deal stayed live")


func test_incomplete_terms_refuse() -> void:
	var season = _fresh("Deal Terms")
	var from := _club_in("PL", 0)
	var player := _player_at(from)
	var agreed := MarketDeals.agree(
		_propose(season, from, _club_in("PL", 1), player, _terms(player, {"wage": 0})), DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.TERMS,
		"a wage-less deal was allowed")


func test_a_pay_cut_needs_consent_and_god_can_force_it() -> void:
	var season = _fresh("Deal Consent")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 0))
	var cut := _terms(player, {"wage": maxi(wage - 1000, 1)})
	var refused := MarketDeals.agree(_propose(season, from, to, player, cut), DATE)
	assert_eq(str(refused.get("reason", "")), MarketDealRules.CONSENT,
		"a pay cut signed without consent")
	var forced := MarketDeals.force(_propose(season, from, to, player, cut), DATE)
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"god could not force the deal: %s" % str(forced.get("reason", "")))
	assert_eq(_player_club(player), to, "a forced deal did not move the player")


func test_cash_refuses_a_deal_the_buyer_cannot_pay() -> void:
	var season = _fresh("Deal Cash")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var fee := MarketFinance.cash(to) + 1_000_000
	var ledger := _ledger_lines()
	var agreed := MarketDeals.agree(_propose(season, from, to, player,
		_terms(player, {"fee": fee})), DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.NO_CASH,
		"the engine spent money the buyer does not hold")
	assert_eq(_ledger_lines(), ledger, "a refused deal wrote a ledger line")


func test_ffp_refuses_a_deal_over_the_headroom() -> void:
	var season = _fresh("Deal FFP")
	var buyer := ""
	var fee := 0
	var seller := _club_in("PL", 0)
	for club in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
		var club_id := str(club["id"])
		if club_id == seller:
			continue
		var player := _player_at(seller)
		var wage := int(MarketDealRecords.active_contract(player).get("wage", 0))
		var over := MarketFinance.ffp_headroom(club_id) - wage * 52 + 1
		if over > 0 and MarketFinance.can_afford(club_id, over):
			buyer = club_id
			fee = over
			break
	assert_true(buyer != "", "no club was within reach of an FFP breach")
	var agreed := MarketDeals.agree(_propose(season, seller, buyer, _player_at(seller),
		_terms(_player_at(seller), {"fee": fee, "years": 1})), DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.FFP, "the deal passed its FFP line")
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.FAILED, "the deal stayed live")


func test_the_list_refuses_with_its_own_code() -> void:
	var season = _fresh("Deal List")
	var from := _club_in("PL", 0)
	var player := _player_at(from)
	var agreed := MarketDeals.agree(_propose(season, from, _club_in("PL", 1), player,
		_terms(player)), DATE, {"list": "refuse"})
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.LIST, "the list refusal has no code")


func test_a_failed_clearance_moves_nothing() -> void:
	var season = _fresh("Deal Clearance")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var ledger := _ledger_lines()
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var deal := _propose(season, from, to, player, _terms(player, {"fee": 500_000}))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"an association change did not wait for clearance")
	var failed := MarketDeals.resolve_clearance(deal, str(agreed.get("clears_on", DATE)),
		{"clearance": "fail"})
	assert_eq(str(failed.get("state", "")), MarketDealRecords.FAILED, "a failed clearance signed")
	assert_eq(str(failed.get("reason", "")), MarketDealRules.CLEARANCE,
		"the failure does not name clearance")
	assert_eq(_ledger_lines(), ledger, "a failed clearance wrote a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "a failed clearance moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "a failed clearance moved the seller's cash")
	assert_ne(str(MarketDealRecords.active_contract(player).get("club_id", "")), to,
		"a failed clearance wrote a contract")
	assert_eq(_player_club(player), from, "a failed clearance moved the player")


func test_a_refused_registration_leaves_him_ineligible() -> void:
	var season = _fresh("Deal Registration")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var cash_to := MarketFinance.cash(to)
	var deal := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree")
	var done := MarketDeals.seal(deal, DATE, {"registration": "refuse"})
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"a refused registration voided the deal: %s" % str(done.get("reason", "")))
	assert_eq(MarketFinance.cash(to), cash_to - 5_000_000, "the fee did not move")
	var registration := MarketDealRecords.registration(player, _competition(to))
	assert_eq(str(registration.get("state", "")), "ineligible",
		"the refused player reads as registered")
	assert_eq(str(registration.get("reason", "")), MarketDealRules.LIST,
		"the registration does not carry its reason")


func test_an_injected_fault_rolls_back_every_write() -> void:
	var season = _fresh("Deal Fault")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var ledger := _ledger_lines()
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var day := _market_day()
	var deal := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree")
	var done := MarketDeals.seal(deal, DATE, {"fault": "contract"})
	assert_false(bool(done.get("ok", true)), "a faulted commit reported success")
	assert_true(bool(done.get("rolled_back", false)), "the fault did not roll back")
	assert_eq(_ledger_lines(), ledger, "the rolled-back commit left a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "the rolled-back commit moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "the rolled-back commit moved the seller's cash")
	assert_eq(_market_day(), day, "the rolled-back commit stamped the market day")
	assert_ne(str(MarketDealRecords.active_contract(player).get("club_id", "")), to,
		"the rolled-back commit wrote a contract")
	assert_eq(str(MarketDealRecords.load(deal).get("state", "")), MarketDealRecords.AGREED,
		"the rolled-back deal lost its state")


func test_an_injected_pre_signed_fault_closes_the_crash_window() -> void:
	var season = _fresh("Deal Pre Signed")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var ledger := _ledger_lines()
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var day := _market_day()
	var contracts := _count("SELECT COUNT(*) AS n FROM player_contract WHERE club_id = ?;", [to])
	var deal := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree")
	var done := MarketDeals.seal(deal, DATE, {"fault": "pre_signed"})
	assert_false(bool(done.get("ok", true)), "a faulted commit reported success")
	assert_true(bool(done.get("rolled_back", false)), "the fault did not roll back")
	assert_eq(str(done.get("state", "")), MarketDealRecords.AGREED,
		"a pre-signed rollback lost the agreed state")
	assert_eq(_ledger_lines(), ledger, "the rolled-back commit left a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "the rolled-back commit moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "the rolled-back commit moved the seller's cash")
	assert_eq(_market_day(), day, "the rolled-back commit stamped the market day")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_contract WHERE club_id = ?;", [to]),
		contracts, "the rolled-back commit wrote a contract")
	assert_eq(_player_club(player), from, "the rolled-back commit moved the player")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_registration WHERE deal_id = ?;", [deal]), 0,
		"the rolled-back commit wrote a registration")
	assert_eq(str(MarketDealRecords.load(deal).get("signed_on", "")), "",
		"the rolled-back commit stamped signed_on")


func test_a_registration_write_failure_rolls_back_the_whole_commit() -> void:
	var season = _fresh("Deal Registration Write")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var ledger := _ledger_lines()
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var day := _market_day()
	var deal := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree")
	MarketRegistrationGate.force_write_failure = true
	var done := MarketDeals.seal(deal, DATE)
	MarketRegistrationGate.force_write_failure = false
	assert_false(bool(done.get("ok", true)), "a failed registration write committed")
	assert_true(bool(done.get("rolled_back", false)),
		"a failed registration write did not roll back")
	assert_eq(str(done.get("reason", "")), "registration", "the rollback does not name the write")
	assert_eq(_ledger_lines(), ledger, "the rolled-back commit left a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "the rolled-back commit moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "the rolled-back commit moved the seller's cash")
	assert_eq(_market_day(), day, "the rolled-back commit stamped the market day")
	assert_eq(_player_club(player), from, "the rolled-back commit moved the player")
	assert_eq(_count("SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? AND state = 'signed';",
		[deal]), 0, "the rolled-back commit wrote a signed event")
	assert_eq(_count("SELECT COUNT(*) AS n FROM market_news WHERE deal_id = ?;", [deal]), 0,
		"the rolled-back commit wrote the news projection")


func test_a_second_seal_is_a_duplicate_that_moves_nothing() -> void:
	var season = _fresh("Deal Repeat Seal")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree")
	assert_eq(str(MarketDeals.seal(deal, DATE).get("state", "")), MarketDealRecords.SIGNED,
		"the deal did not sign")
	var ledger := _ledger_lines()
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var again := MarketDeals.seal(deal, DATE)
	assert_true(bool(again.get("duplicate", false)), "a repeat seal was not read as a duplicate")
	assert_eq(_ledger_lines(), ledger, "a repeat seal wrote a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "a repeat seal moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "a repeat seal moved the seller's cash")
	assert_eq(_player_club(player), to, "a repeat seal moved the player again")


func test_the_signed_write_sits_inside_one_transaction() -> void:
	var source := FileAccess.get_file_as_string("res://scripts/sim/market/market_deal_commit.gd")
	assert_true(source != "", "the commit module could not be read")
	var begin := source.find("BEGIN TRANSACTION;")
	var commit := source.find("COMMIT;")
	var state := source.find("write_state(deal_id, MarketDealRecords.SIGNED")
	var event := source.find("event(deal_id, date, MarketDealRecords.SIGNED")
	var news := source.find("MarketNews.on_state")
	assert_eq(source.count("BEGIN TRANSACTION;"), 1, "the commit opens more than one transaction")
	assert_eq(source.count("COMMIT;"), 1, "the commit closes more than one transaction")
	assert_gt(state, begin, "the signed write sits outside the transaction")
	assert_gt(event, begin, "the signed event sits outside the transaction")
	assert_gt(commit, state, "the signed write lands after COMMIT")
	assert_gt(commit, event, "the signed event lands after COMMIT")
	assert_gt(news, commit, "the news projection runs before COMMIT")


func test_a_mid_season_move_keeps_the_old_line_and_the_history() -> void:
	var season = _fresh("Deal History")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals) VALUES (?, 'PL', ?, 0, 7, 3);", [player, from])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, "
		+ "grade, days_left) VALUES (?, 'PL', ?, 'injury', 'knock', 4);", [player, from])
	var deal := _propose(season, from, to, player, _terms(player))
	MarketDeals.agree(deal, DATE)
	var done := MarketDeals.seal(deal, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the move did not sign")
	var old := PLDatabase.row(
		"SELECT apps, goals FROM league_player_stat WHERE player_id = ? AND club_id = ?;",
		[player, from])
	assert_eq(int(old.get("apps", 0)), 7, "the old club's stat line was dropped")
	var absence := PLDatabase.row(
		"SELECT club_id FROM league_absence WHERE player_id = ?;", [player])
	assert_eq(str(absence.get("club_id", "")), to, "the injury did not re-home")
	var spell := PLDatabase.row(
		"SELECT to_date FROM player_history WHERE player_id = ? AND club_id = ? AND kind = 'spell';",
		[player, from])
	assert_eq(str(spell.get("to_date", "")), DATE, "the history row was not written")


func test_a_mover_keeps_his_number_when_it_is_free() -> void:
	var season = _fresh("Deal Number")
	var pair := _number_pair()
	var from := str(pair.get("from", ""))
	var to := str(pair.get("to", ""))
	var keeper := str(pair.get("keeper", ""))
	var mover := str(pair.get("mover", ""))
	assert_true(from != "" and keeper != "" and mover != "", "the number test found no pair")
	var keep_number := int(PLDatabase.row("SELECT number FROM player WHERE id = ?;", [keeper]).get(
		"number", 0))
	var kept := _seal_player(season, from, to, keeper)
	assert_eq(str(kept.get("state", "")), MarketDealRecords.SIGNED, "the keeper did not move")
	assert_eq(int(PLDatabase.row("SELECT number FROM player WHERE id = ?;", [keeper]).get(
		"number", 0)), keep_number, "the mover lost his free shirt")
	var before := int(PLDatabase.row("SELECT number FROM player WHERE id = ?;", [mover]).get(
		"number", 0))
	var moved := _seal_player(season, from, to, mover)
	assert_eq(str(moved.get("state", "")), MarketDealRecords.SIGNED, "the second mover did not sign")
	var after := int(PLDatabase.row("SELECT number FROM player WHERE id = ?;", [mover]).get(
		"number", 0))
	assert_ne(after, before, "a taken number was not replaced")
	assert_between(after, 1, 99, "the new number is off the shirt list")


func _seal_player(season, from: String, to: String, player: String) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player)
	var terms := _terms(player, {"wage": int(contract.get("wage", 1)), "fee": 100_000})
	var deal := _propose(season, from, to, player, terms)
	MarketDeals.agree(deal, DATE)
	return MarketDeals.seal(deal, DATE)


func _number_pair() -> Dictionary:
	var clubs := PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;")
	for i in range(clubs.size()):
		for j in range(clubs.size()):
			if i == j:
				continue
			var from := str(clubs[i]["id"])
			var to := str(clubs[j]["id"])
			var taken := {}
			for row in PLDatabase.rows("SELECT number FROM player WHERE club_id = ?;", [to]):
				taken[int(row["number"])] = true
			var keeper := ""
			var mover := ""
			for row in PLDatabase.rows(
					"SELECT id, number FROM player WHERE club_id = ? AND roster = 'senior' "
					+ "ORDER BY number;", [from]):
				if taken.has(int(row["number"])):
					if mover == "":
						mover = str(row["id"])
				elif keeper == "":
					keeper = str(row["id"])
			if keeper != "" and mover != "":
				return {"from": from, "to": to, "keeper": keeper, "mover": mover}
	return {}


func test_god_can_block_a_deal_and_the_engine_keeps_the_veto() -> void:
	var season = _fresh("Deal Block")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree")
	var blocked := MarketDeals.block(deal, DATE, "not this window")
	assert_eq(str(blocked.get("state", "")), MarketDealRecords.BLOCKED, "the veto did not land")
	var again := _propose(season, from, to, player, _terms(player))
	var refused := MarketDeals.agree(again, DATE)
	assert_eq(str(refused.get("reason", "")), MarketDealRules.BLOCKED,
		"the engine forgot the veto for this window")
	assert_eq(str(refused.get("state", "")), MarketDealRecords.FAILED, "the vetoed deal stayed live")


func test_the_player_page_reads_the_transfer_block() -> void:
	var season = _fresh("Deal Page")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	MarketDeals.agree(deal, DATE)
	var done := MarketDeals.seal(deal, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the move did not sign")
	var page := WikiPlayer.page(player)
	var items := _transfer_items(page)
	assert_false(items.is_empty(), "the player page has no transfer block")
	assert_eq(str(items.get("STATE", "")), MarketDealCopy.state(MarketDealRecords.SIGNED),
		"the page does not read the state the deal reached")
	assert_eq(str(items.get("TO", "")).to_upper(),
		str(PLRepositoryDoors.shared().club(to).get("name", "")).to_upper(), "the page names the wrong buyer")
	var refused_player := _player_at(_club_in("PL", 3))
	var refused := MarketDeals.agree(_propose(season, _club_in("PL", 3), _club_in("PL", 4),
		refused_player, _terms(refused_player)), CLOSED)
	assert_eq(str(refused.get("reason", "")), MarketDealRules.WINDOW_CLOSED, "the deal did not fail")
	var failed_items := _transfer_items(WikiPlayer.page(refused_player))
	assert_eq(str(failed_items.get("REASON", "")), MarketDealCopy.reason(MarketDealRules.WINDOW_CLOSED),
		"the page does not name the reason the deal failed")


func test_the_engine_refuses_a_deal_it_does_not_have() -> void:
	var season = _fresh("Deal Empty")
	assert_eq(str(MarketDeals.negotiate("", DATE).get("reason", "")), "no_deal",
		"an empty deal negotiated")
	assert_eq(str(MarketDeals.agree("", DATE).get("reason", "")), "no_deal", "an empty deal agreed")
	assert_eq(str(MarketDeals.seal("", DATE).get("reason", "")), "no_deal", "an empty deal sealed")
	assert_eq(str(MarketDeals.block("", DATE).get("reason", "")), "no_deal", "an empty deal blocked")
	assert_eq(str(MarketDeals.force("", DATE).get("reason", "")), "no_deal", "an empty deal forced")
	assert_eq(str(MarketDeals.rewrite("", {}, DATE).get("reason", "")), "no_deal",
		"an empty deal was rewritten")
	assert_eq(str(MarketDeals.resolve_clearance("", DATE).get("reason", "")), "no_deal",
		"an empty deal cleared")
	assert_eq(str(MarketDeals.propose(season.save, "", "", "", {}, DATE).get("reason", "")),
		"terms_incomplete", "an empty proposal was written")
	assert_true(MarketDealRecords.load("").is_empty(), "an empty deal loaded a row")
	assert_false(MarketDealRecords.update("", {"fee": 1}), "an empty deal updated")
	assert_false(MarketDealRecords.set_state("", MarketDealRecords.AGREED, DATE),
		"an empty deal changed state")
	assert_false(MarketDealRecords.event("", DATE, MarketDealRecords.AGREED), "an empty event")
	assert_true(MarketDealRecords.events("").is_empty(), "an empty deal listed events")
	assert_true(MarketDealRecords.live_for("").is_empty(), "an empty player had a live deal")
	assert_true(MarketDealRecords.last_for("").is_empty(), "an empty player had a deal")
	assert_false(MarketDealRecords.vetoed("", "", ""), "an empty veto fired")
	assert_true(MarketDealRecords.active_contract("").is_empty(), "an empty player held a contract")
	assert_true(MarketDealRecords.registration("", "").is_empty(), "an empty registration read")


func test_negotiate_rewrite_and_the_timeline() -> void:
	var season = _fresh("Deal Timeline")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.negotiate(deal, DATE).get("state", "")), MarketDealRecords.NEGOTIATING,
		"the deal did not move into talks")
	var rewritten := MarketDeals.rewrite(deal, _terms(player, {"fee": 7_000_000}), DATE)
	assert_eq(str(rewritten.get("state", "")), MarketDealRecords.AGREED,
		"a rewritten deal did not re-run the pipeline")
	assert_eq(int(MarketDealRecords.load(deal).get("fee", 0)), 7_000_000, "the new fee was not kept")
	assert_eq(str(MarketDeals.seal(deal, DATE).get("state", "")), MarketDealRecords.SIGNED,
		"the rewritten deal did not seal")
	assert_eq(str(MarketDeals.seal(deal, DATE).get("state", "")), MarketDealRecords.SIGNED,
		"a repeat seal lost the deal")
	assert_true(bool(MarketDeals.seal(deal, DATE).get("duplicate", false)),
		"a repeat seal was not read as a duplicate")
	var states: Array = []
	for step in MarketDealRecords.events(deal):
		states.append(str(step.get("state", "")))
	assert_in(MarketDealRecords.NEGOTIATING, states, "the timeline lost the talks")
	assert_in(MarketDealRecords.SIGNED, states, "the timeline lost the signing")
	assert_eq(str(MarketDeals.rewrite(deal, _terms(player), DATE).get("state", "")),
		MarketDealRecords.SIGNED, "a signed deal was rewritten")


func test_a_free_agent_signs_outside_the_window() -> void:
	var season = _fresh("Deal Free Agent")
	var to := _club_in("PL", 1)
	var seller := _club_in("PL", 0)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr LIMIT 1;",
		[seller]).get("id", ""))
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	PLDatabase.execute("UPDATE player_contract SET status = 'expired' WHERE player_id = ?;",
		[player])
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player])
	var terms := {"fee": 0, "wage": wage, "years": 2, "agent_fee": 0, "signing_bonus": 0}
	var deal := _propose(season, "", to, player, terms, CLOSED)
	assert_eq(str(MarketDeals.agree(deal, CLOSED).get("state", "")), MarketDealRecords.AGREED,
		"the free-agent exception did not open the closed window")
	var done := MarketDeals.seal(deal, CLOSED)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the free agent did not sign: %s" % str(done.get("reason", "")))
	assert_eq(_player_club(player), to, "the free agent did not move")
	var registration := MarketDealRecords.registration(player, _competition(to))
	assert_eq(str(registration.get("state", "")), "registered", "the free agent is not registered")
	assert_eq(_ledger_lines(), 0, "a free signing wrote a fee line")


func _wage_pair() -> Dictionary:
	var buyer := ""
	var room := -1
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
		var head := MarketDealRules.wage_headroom(str(row["id"]))
		if head > room:
			room = head
			buyer = str(row["id"])
	var cheapest := PLDatabase.row(
		"SELECT p.id, p.club_id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'PL' AND p.club_id <> ? AND p.roster = 'senior' "
		+ "ORDER BY p.ovr ASC, p.id LIMIT 1;", [buyer])
	return {"from": str(cheapest.get("club_id", "")), "to": buyer,
		"player": str(cheapest.get("id", "")), "room": room}


func test_the_wage_budget_refuses_a_deal_that_would_pass_it() -> void:
	var season = _fresh("Deal Wage Ceiling")
	var pair := _wage_pair()
	var from := str(pair["from"])
	var to := str(pair["to"])
	var player := str(pair["player"])
	var room := int(pair["room"])
	assert_true(room >= 0, "the buying club has no wage budget")
	var cash_before := MarketFinance.cash(to)
	var lines_before := _ledger_lines()
	var terms := _terms(player, {"wage": room / 52 + 1000})
	var deal := _propose(season, from, to, player, terms)
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.FAILED,
		"an over-budget deal agreed")
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.WAGE_BUDGET,
		"the refusal has the wrong code")
	assert_true(str(agreed.get("detail", "")).begins_with("the wage bill"),
		"the refusal lost its detail")
	assert_eq(MarketFinance.cash(to), cash_before, "the refusal moved cash")
	assert_eq(_ledger_lines(), lines_before, "the refusal wrote a ledger line")
	assert_eq(_player_club(player), from, "the refused player moved")


func test_the_wage_budget_rechecks_at_the_seal() -> void:
	var season = _fresh("Deal Wage Seal")
	var pair := _wage_pair()
	var player := str(pair["player"])
	var deal := _propose(season, str(pair["from"]), str(pair["to"]), player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"a deal inside the budget did not agree")
	PLDatabase.execute("UPDATE club_finance SET wage_budget = 1 WHERE club_id = ?;",
		[str(pair["to"])])
	var sealed := MarketDeals.seal(deal, DATE)
	assert_eq(str(sealed.get("state", "")), MarketDealRecords.FAILED,
		"the seal skipped the wage budget")
	assert_eq(str(sealed.get("reason", "")), MarketDealRules.WAGE_BUDGET,
		"the seal lost the reason")
	assert_eq(_player_club(player), str(pair["from"]), "a refused seal moved him")


func test_force_signs_over_the_wage_budget_and_stamps_the_override() -> void:
	var season = _fresh("Deal Wage Forced")
	var pair := _wage_pair()
	var player := str(pair["player"])
	var terms := _terms(player, {"wage": int(pair["room"]) / 52 + 1000})
	var deal := _propose(season, str(pair["from"]), str(pair["to"]), player, terms)
	var done := MarketDeals.force(deal, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"force did not sign over the budget")
	assert_eq(str(MarketDealRecords.load(deal).get("god", "")), "force",
		"the force was not stamped on the deal")
	assert_eq(_count("SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? "
		+ "AND reason = 'wage_budget_override';", [deal]), 1,
		"the override was not stamped in the commit")
	assert_eq(_player_club(player), str(pair["to"]), "the forced player did not move")


func test_an_obligation_skips_the_wage_budget() -> void:
	var verdict := MarketDealRules.wage_budget({"kind": "loan_converted",
		"obligation": true, "wage": 99_000_000, "to_club_id": "NOWHERE"}, {})
	assert_true(bool(verdict.get("ok", false)), "an obligation read the wage budget")
	assert_eq(str(verdict.get("detail", "")), "obligation", "the skip has no note")


func test_sealed_checks_read_the_signing_state_not_seller_membership() -> void:
	var season = _fresh("Deal Sealed")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal_id := _propose(season, from, to, player, _terms(player))
	assert_eq(str(MarketDeals.agree(deal_id, DATE).get("state", "")),
		MarketDealRecords.AGREED, "the sealed probe deal did not agree")
	assert_eq(str(MarketDeals.seal(deal_id, DATE).get("state", "")),
		MarketDealRecords.SIGNED, "the sealed probe deal did not sign")
	var deal := MarketDealRecords.load(deal_id)
	var sealed := {"sealed": true}
	var club := MarketDealRules.check("club", deal, DATE, sealed)
	assert_true(bool(club.get("ok", false)),
		"a signed deal failed the sealed club check: %s" % str(club.get("code", "")))
	assert_eq(str(club.get("detail", "")), "sealed", "the sealed club check lost its note")
	var live_club := MarketDealRules.check("club", deal, DATE)
	assert_eq(str(live_club.get("code", "")), MarketDealRules.NOT_AT_CLUB,
		"the pre-sign club check no longer requires the seller")
	assert_eq(str(MarketDealRules.check("window", deal, DATE, sealed).get("detail", "")),
		"sealed", "the sealed window check did not pass")
	assert_true(bool(MarketDealRules.check("terms", deal, DATE, sealed).get("ok", false)),
		"the sealed terms check failed a sealed deal")
	for name in ["consent", "cash", "wage_budget", "ffp", "list"]:
		var verdict := MarketDealRules.check(str(name), deal, DATE, sealed)
		assert_true(bool(verdict.get("ok", false)), "the sealed %s check failed" % str(name))
		assert_eq(str(verdict.get("detail", "")), "at signing",
			"the sealed %s check lost its note" % str(name))
	var other_from := _club_in("PL", 2)
	var other_player := _player_at(other_from)
	var blocked := _propose(season, other_from, _club_in("PL", 3), other_player,
		_terms(other_player))
	MarketDeals.block(blocked, DATE)
	assert_eq(str(MarketDealRecords.load(blocked).get("state", "")),
		MarketDealRecords.BLOCKED, "the block probe did not block")
	assert_eq(_player_club(other_player), other_from, "a blocked deal moved the player")
	var failed := _propose(season, other_from, _club_in("PL", 3), other_player,
		_terms(other_player), CLOSED)
	MarketDeals.agree(failed, CLOSED)
	assert_eq(str(MarketDealRecords.load(failed).get("state", "")),
		MarketDealRecords.FAILED, "the closed-window probe did not fail")
	assert_eq(_player_club(other_player), other_from, "a failed deal moved the player")


func test_sealed_force_overrides_show_their_notes() -> void:
	var season = _fresh("Deal Sealed Force")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal_id := _propose(season, from, to, player, _terms(player))
	var done := MarketDeals.force(deal_id, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the forced probe did not sign: %s" % str(done.get("reason", "")))
	var deal := MarketDealRecords.load(deal_id)
	assert_eq(str(deal.get("god", "")), "force", "the forced probe lost its god stamp")
	var sealed := {"sealed": true}
	for pair in [["wage_budget", "wage_budget_override"], ["ffp", "ffp_override"],
			["list", "arrears_override"]]:
		var verdict := MarketDealRules.check(str(pair[0]), deal, DATE, sealed)
		assert_true(bool(verdict.get("ok", false)),
			"the sealed forced %s check failed" % str(pair[0]))
		assert_eq(str(verdict.get("detail", "")), str(pair[1]),
			"the sealed forced %s check lost its override note" % str(pair[0]))
	for name in ["consent", "cash"]:
		var verdict := MarketDealRules.check(str(name), deal, DATE, sealed)
		assert_eq(str(verdict.get("detail", "")), "at signing",
			"the sealed forced %s check lost its signing note" % str(name))


func test_a_player_cannot_join_a_club_whose_generated_manager_shares_his_name() -> void:
	var season = _fresh("Market Name Clash")
	var seller := _club_in("PL", 0)
	var buyer := _club_in("PL", 1)
	JobAppoint.sack(season.save, buyer, DATE, "performance")
	var caretaker_id := str(JobSeat.row(buyer).get("caretaker_id", ""))
	assert_ne(caretaker_id, "", "the vacancy has no caretaker")
	var player := PLDatabase.row(
		"SELECT id, name FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id LIMIT 1;",
		[seller])
	var player_id := str(player.get("id", ""))
	var player_name := str(player.get("name", ""))
	JobPeople.update(caretaker_id, {"name": "  %s " % player_name.to_upper(), "generated": 1})
	var deal := {"player_id": player_id, "from_club_id": seller, "to_club_id": buyer}
	var refused := MarketDealRules.club(deal)
	assert_false(bool(refused.get("ok", true)), "a permanent transfer ignored the manager name")
	assert_eq(str(refused.get("code", "")), "name_clash", "the deal named another reason")
	assert_eq(MarketDealCopy.reason("name_clash"), "SHARES THE MANAGER'S NAME",
		"the deal copy lost its words")
	assert_eq(LeagueInterestNewsCopy.short_reason("name_clash"), "shares the manager's name",
		"the news copy lost its words")
	var terms := {"wage": 1000, "start_date": DATE, "end_date": "2026-11-20",
		"option_kind": "none", "trigger_kind": ""}
	var loan := MarketLoanRules.validate(season.save, seller, buyer, player_id, terms, DATE,
		"", false)
	assert_false(bool(loan.get("ok", true)), "a loan start ignored the manager name")
	assert_eq(str(loan.get("code", "")), "name_clash", "the loan named another reason")
	JobPeople.update(caretaker_id, {"generated": 0})
	var allowed := MarketDealRules.club(deal)
	assert_true(bool(allowed.get("ok", false)),
		"a non-generated manager blocked the transfer: %s" % str(allowed))


func test_a_deal_rationale_is_write_once() -> void:
	var season = _fresh("Deal Rationale Write Once")
	var seller := _club_in("PL", 0)
	var buyer := _club_in("PL", 1)
	var player := _player_at(seller)
	var frozen := '{"v":1,"track":"squad_depth"}'
	var deal := _propose(season, seller, buyer, player, _terms(player, {"rationale": frozen}))
	assert_eq(str(MarketDealRecords.load(deal).get("rationale", "")), frozen,
		"the proposed deal lost its rationale")
	assert_false(MarketDealRecords.update(deal, {"rationale": "{}"}),
		"the deal update accepted a rationale write")
	assert_eq(str(MarketDealRecords.load(deal).get("rationale", "")), frozen,
		"the deal update overwrote the rationale")
	var terms: Variant = JSON.parse_string(
		str(MarketDealRecords.load(deal).get("deal_terms", "{}")))
	assert_false(terms is Dictionary and (terms as Dictionary).has("rationale"),
		"the terms stored the rationale twice")


func _transfer_items(page: Dictionary) -> Dictionary:
	var wanted := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section" \
				and str(row.get("text", "")) == "TRANSFER":
			wanted = true
			continue
		if wanted and str(row.get("k", "")) == "kv":
			var out := {}
			for item in row.get("items", []):
				var pair: Array = item
				out[str(pair[0])] = pair[1]
			return out
	return {}
