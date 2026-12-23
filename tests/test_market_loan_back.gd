extends GdToolsTest

const DATE := "2026-09-01"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("market_loan_back_2256")


func after_all() -> void:
	FeederNetworkConstraints.clear()
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club_in(country: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT c.id FROM club c WHERE c.country = ? AND c.stub = 0 AND EXISTS (SELECT 1 FROM "
		+ "player p WHERE p.club_id = c.id) ORDER BY c.id LIMIT 1 OFFSET ?;",
		[country, offset]).get("id", ""))


func _prospect(club_id: String, offset: int = 0) -> String:
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr, id "
		+ "LIMIT 1 OFFSET ?;", [club_id, offset]).get("id", ""))
	PLDatabase.execute("UPDATE player SET age = 19, date_of_birth = '2007-02-01' WHERE id = ?;",
		[player_id])
	return player_id


func _fill_loans_into(club_id: String) -> void:
	for i in range(6):
		PLDatabase.execute("INSERT INTO player_loan (id, player_id, parent_club_id, "
			+ "loanee_club_id, season_index, start_date, end_date, status) "
			+ "VALUES (?, ?, 'ghost', ?, 0, '2026-08-01', '2027-05-01', 'active');",
			["fill-%s-%d" % [club_id, i], "fill-%d" % i, club_id])


func _holders(player_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT club_id FROM player_contract WHERE player_id = ? "
			+ "AND status = 'active';", [player_id]):
		out.append(str(row.get("club_id", "")))
	return out


func _club_of(player_id: String) -> String:
	return str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id]).get(
		"club_id", ""))


func test_young_upward_prospects_ask_for_a_loan_back() -> void:
	_fresh("loan_back_wants")
	var brazil := _club_in("BRA")
	var england := _club_in("ENG")
	assert_true(brazil != "" and england != "", "the fixture lost a nation")
	assert_true(MarketLoanBack.wants({"age": 19, "ovr": 30}, brazil, england),
		"a raw upward teenager was not loaned back")
	assert_true(MarketLoanBack.wants({"age": 17, "ovr": 99}, brazil, england),
		"an under-18 signing was not loaned back")
	assert_false(MarketLoanBack.wants({"age": 19, "ovr": 99}, brazil, england),
		"a first-team-ready teenager was loaned back")
	assert_false(MarketLoanBack.wants({"age": 24, "ovr": 30}, brazil, england),
		"a senior signing was loaned back")
	assert_false(MarketLoanBack.wants({"age": 19, "ovr": 30}, england, brazil),
		"a downward sale was loaned back")
	var median := MarketLoanBack.squad_median(england)
	assert_true(median > 0, "the buyer squad had no median")
	assert_true(MarketLoanBack.wants({"age": 19, "ovr": median - 1}, brazil, england),
		"a teenager below the buyer squad median was not loaned back")
	assert_false(MarketLoanBack.wants({"age": 19, "ovr": median}, brazil, england),
		"a teenager at the buyer squad median was loaned back")
	var prospect := str(PLDatabase.row("SELECT id FROM player WHERE club_id = ? LIMIT 1;",
		[brazil]).get("id", ""))
	PLDatabase.execute("UPDATE player SET age = 18, ovr = ? WHERE id = ?;", [median - 5, prospect])
	PLRepository.shared().invalidate()
	var won := MarketWarSettle.terms_of({"id": "war:x", "player_id": prospect,
		"from_club_id": brazil, "kind": "permanent"}, {"buyer_id": england, "fee": 1})
	assert_true(bool(won.get("loan_back", false)), "a won war dropped the loan-back term")
	assert_false(MarketLoanBack.requested({"deal_terms": "{}"}), "empty terms asked for one")
	assert_true(MarketLoanBack.requested({"deal_terms": "{\"loan_back\":true}"}),
		"flagged terms were not read")


func test_the_loan_runs_to_the_season_end_or_the_eighteenth_birthday() -> void:
	_fresh("loan_back_until")
	var brazil := _club_in("BRA")
	var low := FixtureCalendar.add_days(DATE, 28)
	var high := FixtureCalendar.add_days(DATE, 330)
	var adult := MarketLoanBack.until(brazil, {"age": 19, "date_of_birth": "2007-02-01"}, DATE)
	assert_true(adult >= low and adult <= high, "the loan left its band: %s" % adult)
	assert_eq(adult, MarketLoanBack.until(brazil, {"age": 19}, DATE), "until is not stable")
	var minor := MarketLoanBack.until(brazil, {"age": 17, "date_of_birth": "2009-03-15"}, DATE)
	assert_eq(minor, "2027-03-15" if adult < "2027-03-15" else adult,
		"an under-18 came back before his birthday")
	var late := MarketLoanBack.until(brazil, {"age": 16, "date_of_birth": "2010-12-01"}, DATE)
	assert_eq(late, high, "a long minority ran past the loan ceiling")


func test_force_buy_and_loan_back_commits_both_halves() -> void:
	var season = _fresh("loan_back_force")
	var brazil := _club_in("BRA")
	var england := _club_in("ENG")
	var player_id := _prospect(brazil)
	var out := MarketLoanBack.buy(season.save, brazil, england, player_id, 2_000_000, DATE)
	var deal_id := str(out.get("deal", ""))
	assert_eq(str(out.get("state", "")), "signed",
		"the forced loan-back did not sign: %s" % str(out.get("reason", "")))
	assert_eq(_holders(player_id), [england], "the buyer does not hold the only contract")
	assert_eq(_club_of(player_id), brazil, "the player did not go back to the seller")
	var back := MarketLoanBack.of_player(player_id)
	assert_eq(str(back.get("deal_id", "")), deal_id, "no loan-back record was written")
	assert_eq(str(back.get("status", "")), "active", "the return loan is idle")
	var loan := PLDatabase.row("SELECT * FROM player_loan WHERE id = ?;",
		[str(back.get("loan_id", ""))])
	assert_eq(str(loan.get("parent_club_id", "")), england, "the loan parent is not the buyer")
	assert_eq(str(loan.get("loanee_club_id", "")), brazil, "the loanee is not the seller")
	assert_eq(int(loan.get("wage_loanee", -1)), 0, "the seller pays part of a loan-back wage")
	var stop := MarketLoanObligations.season_end(season.save)
	PLDatabase.execute("UPDATE player_loan SET end_date = ? WHERE id = ?;",
		[FixtureCalendar.add_days(stop, 60), str(back.get("loan_id", ""))])
	assert_false(MarketLoans.due(season.save, FixtureCalendar.add_days(stop, 1)).has(
		str(back.get("loan_id", ""))), "the season end cut a loan-back short")
	assert_eq(FeederPipelineChecks.loan_back(), [], "the loan-back breached C-FEED-03")
	assert_eq(str(MarketLoanBack.force(deal_id, DATE).get("state", "")), "signed",
		"a repeat force broke the signed deal")
	assert_eq(MarketLoanBack.of_player(""), {}, "a blank player found a loan-back")
	assert_false(bool(MarketLoanBack.force("ghost", DATE).get("ok", true)), "a ghost deal signed")


func test_a_refused_return_loan_rolls_back_the_sale() -> void:
	var season = _fresh("loan_back_rollback")
	var brazil := _club_in("BRA")
	var england := _club_in("ENG")
	var player_id := _prospect(brazil)
	var before := _holders(player_id)
	_fill_loans_into(brazil)
	var out := MarketLoanBack.buy(season.save, brazil, england, player_id, 2_000_000, DATE)
	assert_ne(str(out.get("state", "")), "signed", "a half loan-back signed")
	assert_eq(_holders(player_id), before, "the rolled-back sale moved the contract")
	assert_eq(_club_of(player_id), brazil, "the rolled-back sale moved the player")
	assert_eq(MarketLoanBack.of_player(player_id), {}, "a rolled-back loan-back left a record")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM player_loan WHERE player_id = ?;",
		[player_id]).get("n", -1)), 0, "a rolled-back loan-back left a loan")
	assert_eq(FeederPipelineChecks.loan_back(), [], "the rollback breached C-FEED-03")
	assert_false(bool(MarketLoanBack.buy(season.save, brazil, brazil, player_id, 1, DATE).get(
		"ok", true)), "a club bought its own player back")


func test_seeded_loan_back_fuzz_stays_green_and_replays() -> void:
	var first := _fuzz("loan_back_fuzz_a", 2256)
	assert_gt(first.size(), 0, "the fuzz signed no loan-back")
	assert_eq(_fuzz("loan_back_fuzz_b", 2256), first, "the seeded fuzz did not replay")


func _fuzz(name: String, seed_value: int) -> Array:
	var season = _fresh(name)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var sellers := [_club_in("BRA"), _club_in("ARG"), _club_in("BRA", 1)]
	var buyers := [_club_in("ENG"), _club_in("ESP"), _club_in("POR")]
	for step in range(6):
		var seller := str(sellers[rng.randi_range(0, sellers.size() - 1)])
		var buyer := str(buyers[rng.randi_range(0, buyers.size() - 1)])
		var player_id := _prospect(seller, step)
		if rng.randi_range(0, 3) == 0:
			_fill_loans_into(seller)
		MarketLoanBack.buy(season.save, seller, buyer, player_id, rng.randi_range(1, 9) * 500_000,
			DATE)
		var report := FeederNetworkConstraints.scan("network")
		assert_true(bool(report.get("ok", false)), "step %d breached %s" % [step,
			JSON.stringify(report.get("breaches"))])
	return PLDatabase.rows("SELECT player_id, buyer_club_id, seller_club_id, until "
		+ "FROM deal_loan_back ORDER BY player_id;")
