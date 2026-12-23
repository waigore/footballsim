extends GdToolsTest

const DATE := "2026-08-20"
const CLOSED := "2026-12-20"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("market_ai_loans_2256")


func after_all() -> void:
	MarketRules._rules = {}
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketTick.invalidate()
	PLDatabase.execute("DELETE FROM club_link;")
	return season


func _club(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT c.id FROM club c WHERE c.competition_id = ? AND c.stub = 0 AND EXISTS "
		+ "(SELECT 1 FROM player p WHERE p.club_id = c.id) ORDER BY c.id LIMIT 1;",
		[competition_id]).get("id", ""))


func _squad(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
			+ "ORDER BY ovr DESC, id;", [club_id]):
		out.append(str(row.get("id", "")))
	return out


func _make_surplus(club_id: String) -> String:
	var ids := _squad(club_id)
	PLDatabase.execute("UPDATE player SET age = 26 WHERE club_id = ?;", [club_id])
	var player_id := str(ids[ids.size() - 1])
	PLDatabase.execute("UPDATE player SET age = 19, ovr = 67 WHERE id = ?;", [player_id])
	return player_id


func test_a_young_squad_filler_is_the_surplus_pick() -> void:
	_fresh("dev_loan_surplus")
	var club := _club("PL")
	var player_id := _make_surplus(club)
	var pick := MarketAiLoans.candidate(club, "PL")
	assert_eq(str(pick.get("id", "")), player_id, "the young squad filler was not picked")
	assert_eq(str(pick.get("why", "")), MarketAiLoans.SURPLUS, "the pick named the wrong reason")
	PLDatabase.execute("UPDATE player SET age = 26 WHERE id = ?;", [player_id])
	assert_true(MarketAiLoans.candidate(club, "PL").is_empty(), "a senior filler was loaned")
	assert_true(MarketAiLoans.candidate("", "PL").is_empty(), "a blank club lent a player")


func test_a_club_over_its_non_eu_cap_lends_one_out() -> void:
	_fresh("dev_loan_non_eu")
	var club := _club("LL")
	var cap := MarketEligibility.non_eu_cap("ESP", "LL")
	assert_gte(cap, 0, "La Liga lost its non-EU cap")
	var ids := _squad(club)
	PLDatabase.execute("UPDATE player SET age = 26, nationality = 'Spain' WHERE club_id = ?;",
		[club])
	for i in range(cap + 1):
		PLDatabase.execute("UPDATE player SET nationality = 'Japan' WHERE id = ?;", [str(ids[i])])
	var pick := MarketAiLoans.candidate(club, "LL")
	assert_eq(str(pick.get("why", "")), MarketAiLoans.NON_EU, "the cap overflow was not lent")
	assert_true(ids.slice(0, cap + 1).has(str(pick.get("id", ""))), "a non-capped player was lent")
	PLDatabase.execute("UPDATE player SET nationality = 'Spain' WHERE id = ?;", [str(ids[0])])
	assert_true(MarketAiLoans.candidate(club, "LL").is_empty(), "a club at its cap lent a player")


func test_linked_feeders_come_before_bridge_leagues() -> void:
	_fresh("dev_loan_destination")
	var club := _club("PL")
	var feeder := _club("BSA")
	var bridge := MarketAiLoans.destination(club, 70, 9, DATE)
	assert_ne(bridge, "", "no bridge club took a 70-rated loanee")
	var league := str(MarketDealRules.club_row(bridge).get("competition_id", ""))
	assert_true((MarketRules.section("pipeline").get("bridge_leagues", []) as Array).has(league),
		"%s is not in a bridge league" % bridge)
	assert_eq(MarketAiLoans.destination(club, 70, 9, DATE), bridge, "the pick is not seeded")
	assert_eq(MarketAiLoans.destination(club, 1, 9, DATE), "", "a weak loanee found a bridge club")
	ClubLinks.forge(club, feeder, ClubLinks.PACT, {}, DATE)
	assert_eq(MarketAiLoans.destination(club, 70, 9, DATE), bridge, "a pact with no loans won")
	ClubLinks.forge(club, _club("APD"), ClubLinks.AFFILIATION, {}, DATE)
	assert_eq(MarketAiLoans.destination(club, 70, 9, DATE), _club("APD"),
		"the affiliated feeder did not come first")


func test_the_wage_split_follows_the_link() -> void:
	_fresh("dev_loan_wage")
	var club := _club("PL")
	var feeder := _club("BSA")
	assert_eq(MarketAiLoans.loanee_share(club, feeder, 10000), 5000, "the default split moved")
	ClubLinks.forge(club, feeder, ClubLinks.AFFILIATION, {"loan_wage_parent": 90}, DATE)
	assert_eq(MarketAiLoans.loanee_share(club, feeder, 10000), 1000, "the link's split was ignored")
	assert_eq(MarketAiLoans.loanee_share(feeder, club, 10000), 5000, "the feeder took the split")


func test_a_development_loan_goes_through_the_loan_engine() -> void:
	var season = _fresh("dev_loan_end_to_end")
	var club := _club("PL")
	var player_id := _make_surplus(club)
	var out := MarketAiLoans.lend(season.save, DATE, club, 9)
	assert_true(bool(out.get("ok", false)), "the loan failed: %s" % JSON.stringify(out))
	assert_eq(str(out.get("why", "")), MarketAiLoans.SURPLUS, "the loan lost its reason")
	var loan := PLDatabase.row("SELECT * FROM player_loan WHERE player_id = ? AND status = "
		+ "'active';", [player_id])
	assert_eq(str(loan.get("parent_club_id", "")), club, "the loan lost its parent")
	assert_ne(str(loan.get("loanee_club_id", "")), "", "the loan has no loanee")
	assert_eq(int(loan.get("wage_parent", 0)) + int(loan.get("wage_loanee", 0)),
		int(MarketDealRecords.active_contract(player_id).get("wage", 0)), "the wage leaked")
	assert_true(MarketAiLoans.candidate(club, "PL").is_empty(), "the loaned player was lent twice")


func test_the_daily_pass_respects_windows_and_the_rate() -> void:
	var season = _fresh("dev_loan_daily")
	assert_eq(MarketAiLoans.run_day(season.save, CLOSED), 0, "a closed window lent players")
	assert_eq(MarketAiLoans.run_day(null, DATE), 0, "a missing save lent players")
	var pipeline: Dictionary = MarketRules.section("pipeline")
	pipeline["dev_loan_rate"] = 0.0
	assert_eq(MarketAiLoans.run_day(season.save, DATE), 0, "a zero rate lent players")
	pipeline["dev_loan_rate"] = 1.0
	_make_surplus(_club("PL"))
	var made := MarketAiLoans.run_day(season.save, DATE)
	pipeline["dev_loan_rate"] = 0.01
	assert_gt(made, 0, "a full rate lent nobody")
