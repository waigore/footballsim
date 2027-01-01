extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_ai_450")
var CACHE_DIR := TestScratch.dir("cache_market_ai_450")
const SEED := 4501
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"

var opened: Array = []
var pristine := ""


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestMarketFixture.create("_ai_pristine", "generated", "", SEED, ["PL"], false)
	assert_not_null(built, "the AI pristine season was not created")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	pristine = ""
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	assert_true(pristine != "", "the AI pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketTick.invalidate()
	MarketShortlist.reset()
	return season


func test_the_band_table_matches_at_every_boundary() -> void:
	var pairs := [[85, 90000000], [84, 45000000], [80, 45000000], [79, 22000000],
		[75, 22000000], [74, 10000000], [70, 10000000], [69, 4500000], [65, 4500000],
		[64, 1800000], [60, 1800000], [59, 400000]]
	for pair in pairs:
		assert_eq(MarketValuation.band_value(int(pair[0])), int(pair[1]),
			"OVR %d sits in the wrong band" % int(pair[0]))


func test_age_contract_and_position_multipliers_move_the_price() -> void:
	assert_eq(MarketValuation.age_mult(20), 1.15, "a 20-year-old loses the youth premium")
	assert_eq(MarketValuation.age_mult(27), 1.00, "the peak years are not neutral")
	assert_eq(MarketValuation.age_mult(40), 0.25, "an old player keeps his peak price")
	assert_eq(MarketValuation.contract_mult(4), 1.10, "a long deal loses its premium")
	assert_eq(MarketValuation.contract_mult(0), 0.55, "an expiring deal keeps its price")
	assert_eq(MarketValuation.position_mult("ST"), 1.12, "a striker is not worth a premium")
	assert_eq(MarketValuation.position_mult("UNKNOWN"), 1.00, "an unknown position fell through")
	var player := {"ovr": 77, "age": 24, "pos": "ST", "season": {}}
	var contract := {"end_date": CalendarArithmetic.add_days(CalendarArithmetic.add_years(
		"2026-08-15", 2), -1)}
	var worth := MarketValuation.value(player, contract, "2026-08-15")
	var expected := int(round(22000000.0 * 1.00 * 1.00 * 1.12))
	assert_eq(worth, expected, "the value did not multiply the band by every factor")


func test_form_moves_the_value_inside_its_band() -> void:
	var plain := {"ovr": 77, "age": 24, "pos": "ST", "season": {}}
	var hot := {"ovr": 77, "age": 24, "pos": "ST",
		"season": {"matches": 20, "goals": 20, "assists": 4}}
	var contract := {"end_date": "2028-08-14"}
	assert_eq(MarketValuation.value(plain, contract, "2026-08-15"),
		MarketValuation.value(plain, contract, "2026-08-15"), "valuation is not deterministic")
	assert_gt(MarketValuation.value(hot, contract, "2026-08-15"),
		MarketValuation.value(plain, contract, "2026-08-15"), "a hot scorer is worth no more")
	var cold := {"ovr": 77, "age": 24, "pos": "ST", "season": {"matches": 20, "goals": 0}}
	assert_lt(MarketValuation.value(cold, contract, "2026-08-15"),
		MarketValuation.value(plain, contract, "2026-08-15"), "a cold forward keeps his price")


func test_the_weekly_wage_floors_and_rounds() -> void:
	assert_eq(MarketValuation.weekly_wage(10000000, 0), 22000, "ten million reads the wrong wage")
	var floored := MarketValuation.weekly_wage(1000000, 100000)
	assert_eq(floored, 105000, "the current wage floor was not applied")
	assert_eq(floored % 10, 0, "the wage is not on its step")


func test_potential_splits_market_value_from_base_value_and_wage() -> void:
	var contract := {"end_date": "2029-08-19"}
	var date := "2026-08-20"
	var prospect := {"ovr": 81, "age": 18, "pos": "ST", "season": {}}
	var base := MarketValuation.base_value(prospect, contract, date)
	assert_eq(base, 60858000, "the prospect base value moved with potential")
	assert_eq(MarketValuation.value(prospect, contract, date, 99), 100415700,
		"the potential-adjusted value is wrong")
	var split := MarketValuation.breakdown(prospect, contract, date, 99)
	assert_eq(int(split.get("base_value", 0)), base, "the breakdown base differs")
	assert_eq(int(split.get("value", 0)), 100415700, "the breakdown value differs")
	assert_almost_eq(float(split.get("potential_mult", 0.0)), 1.65, 0.0001,
		"the breakdown multiplier differs")
	assert_eq(int(split.get("potential_gap", 0)), 18, "the breakdown gap differs")
	assert_true(bool(split.get("has_potential_premium", false)), "the premium flag is missing")
	assert_eq(int(split.get("potential", 0)), 99, "the breakdown potential differs")
	assert_eq(MarketValuation.weekly_wage(base, 0), 133890, "the wage is not base-anchored")
	assert_lt(MarketValuation.weekly_wage(base, 0),
		MarketValuation.weekly_wage(int(split.get("value", 0)), 0),
		"the wage followed the potential-adjusted value")
	var age_bands := [[19, 1.0], [20, 0.75], [21, 0.75], [22, 0.45], [23, 0.45]]
	for pair in age_bands:
		var expected := clampf(1.0 + 10.0 * 0.04 * float(pair[1]), 1.0, 1.65)
		assert_almost_eq(MarketValuation.potential_mult(int(pair[0]), 70, 80), expected, 0.0001,
			"age %d reads the wrong potential weight" % int(pair[0]))
	assert_almost_eq(MarketValuation.potential_mult(18, 81, 99), 1.65, 0.0001,
		"the potential multiplier did not cap")
	assert_eq(MarketValuation.potential_mult(24, 70, 90), 1.0, "an older player sells on potential")
	assert_eq(MarketValuation.potential_mult(18, 81, 83), 1.0, "a two-point gap earns a premium")
	assert_almost_eq(MarketValuation.potential_mult(18, 81, 84), 1.12, 0.0001,
		"a three-point gap earns no premium")
	var legacy := {"ovr": 81, "age": 18, "pos": "ST", "season": {}}
	assert_eq(MarketValuation.value(legacy, contract, date),
		MarketValuation.base_value(legacy, contract, date), "a legacy dict gained a premium")
	var carried := {"ovr": 81, "age": 18, "pos": "ST", "season": {}, "potential": 99}
	assert_eq(MarketValuation.value(carried, contract, date), 100415700,
		"the player dictionary potential was ignored")
	assert_true(bool(MarketValuation.breakdown(legacy, contract, date).get(
		"has_potential_premium", true)) == false, "a legacy player shows a premium")
	assert_eq(MarketValuation.base_value({"ovr": 0, "age": 18, "pos": "ST"}, contract, date),
		MarketValuation.value({"ovr": 0, "age": 18, "pos": "ST"}, contract, date, 99),
		"a valueless player gained a premium")


func test_ai_picks_carry_base_value_and_potential() -> void:
	var season = _fresh("AI Pick Split")
	var seller := _seller_club()
	var buyer := _buyer_club(0, seller)
	MarketSandbox.fund_wage_room()
	var player_id := _clause_player(seller, 0)
	var player := PLRepositoryPlayers.shared().player(player_id)
	var contract := MarketContracts.active_of_player(player_id)
	var pot := DevelopmentView.potential(player_id, int(player.get("ovr", 0)))
	var pick := MarketAi._pick_from([player_id], DATE, buyer, 1_000_000_000)
	assert_eq(str(pick.get("player_id", "")), player_id, "the pick did not resolve the player")
	assert_eq(int(pick.get("value", 0)),
		MarketValuation.value(player, contract, DATE, pot), "the pick value ignores potential")
	assert_eq(int(pick.get("base_value", 0)),
		MarketValuation.base_value(player, contract, DATE), "the pick base value is wrong")
	assert_eq(int(pick.get("potential", 0)), pot, "the pick lost its potential")


func test_the_ui_value_equals_the_ai_valuation() -> void:
	var season = _fresh("AI Parity")
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = "
		+ "(SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1) "
		+ "ORDER BY ovr DESC LIMIT 1;").get("id", ""))
	assert_true(player_id != "", "no player to value")
	var player := PLRepositoryPlayers.shared().player(player_id)
	var contract := MarketContracts.active_of_player(player_id)
	var pot := DevelopmentView.potential(player_id, int(player.get("ovr", 0)))
	var ai_value := MarketValuation.value(player, contract, season.save.current_date(), pot)
	var page := WikiModel.page(WikiModel.PLAYER, player_id)
	var shown := ""
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for item in (block as Dictionary).get("items", []):
			if str(item[0]) == "VALUE":
				shown = str(item[1])
	assert_true(shown != "", "the player page carries no value")
	assert_eq(shown, MarketCurrency.format(ai_value), "the page value differs from the AI's")


func test_budget_is_cash_above_the_reserve() -> void:
	var season = _fresh("AI Budget")
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var finance := MarketFinance.club(club_id)
	var reserve := int(round(float(finance.get("revenue_base", 0))
		* MarketRules.number("need", "reserve_share", 0.10)))
	assert_eq(MarketNeeds.budget(club_id), int(finance.get("cash", 0)) - reserve,
		"the budget is not cash above the reserve")
	assert_true(MarketNeeds.budget(club_id) > 0, "a funded club has no budget")


func test_a_short_group_raises_a_need_and_a_full_one_does_not() -> void:
	var season = _fresh("AI Needs")
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var profile := MarketNeeds.profile(club_id)
	assert_false(profile.is_empty(), "the club has no need profile")
	assert_true(int(profile.get("median", 0)) > 0, "the tier median was not read")
	var groups: Dictionary = profile.get("groups", {})
	assert_eq(groups.size(), 4, "the profile does not group every position")
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? AND pos IN "
			+ "('ST') OR (club_id = ? AND pos IN ('RW','LW'));", [club_id, club_id]):
		PLDatabase.execute("UPDATE player SET pos = 'GK' WHERE id = ?;", [str(row["id"])])
	MarketNeeds.invalidate()
	var after := MarketNeeds.profile(club_id)
	assert_gt(float((after["groups"] as Dictionary)["ATT"]["severity"]), 0.0,
		"an empty attack raised no need")
	var wants := MarketNeeds.wants(after)
	assert_gt(wants.size(), 0, "the needs produced no want")
	assert_eq(str(wants[0]["group"]), "ATT", "the emptiest group is not the first want")


func test_the_shortlist_reads_about_fifty_not_the_whole_world() -> void:
	var season = _fresh("AI Shortlist")
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var profile := MarketNeeds.profile(club_id)
	var ids := MarketShortlist.candidates(season.save, DATE, club_id, "MID",
		int(profile.get("median", 0)) + 8)
	assert_gt(ids.size(), 0, "the shortlist found no midfielder")
	assert_lte(ids.size(), MarketRules.count("ai", "shortlist_cap", 50),
		"the shortlist is wider than its cap")
	var seen := {}
	for id in ids:
		assert_false(seen.has(str(id)), "the shortlist repeats a player")
		seen[str(id)] = true
	assert_eq(MarketShortlist.candidates(season.save, DATE, club_id, "MID",
		int(profile.get("median", 0)) + 8), ids, "the same date built another shortlist")


func test_a_market_day_signs_a_deal_for_a_wanting_club() -> void:
	var season = _fresh("AI Deal")
	_empty_the_attack(_club())
	var before := _signed_count()
	for i in range(60):
		MarketAi.run_day(season.save, CalendarArithmetic.add_days(DATE, i))
	assert_gt(_signed_count(), before, "a wanting club signed nobody all window")
	var row := PLDatabase.row("SELECT * FROM deal WHERE state = 'signed' ORDER BY rowid LIMIT 1;")
	assert_false(row.is_empty(), "no deal reached the table")
	var player_club := str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[str(row.get("player_id", ""))]).get("club_id", ""))
	assert_eq(player_club, str(row.get("to_club_id", "")), "the signed player is not at his buyer")
	assert_true(int(row.get("fee", 0)) > 0, "the deal moved no fee")
	assert_eq(int(row.get("wage", 0)) % 10, 0, "the wage is off its step")


func test_a_closed_window_stops_the_ai() -> void:
	var season = _fresh("AI Closed")
	_empty_the_attack(_club())
	var before := _signed_count()
	for i in range(12):
		MarketAi.run_day(season.save, CalendarArithmetic.add_days(CLOSED, i))
	assert_eq(_signed_count(), before, "a closed window signed a deal")


func test_the_market_never_consumes_the_season_rng() -> void:
	var season = _fresh("AI RNG")
	var state = season.rng.state
	_empty_the_attack(_club())
	for i in range(10):
		MarketTick.step(season.save, CalendarArithmetic.add_days(DATE, i))
	assert_eq(season.rng.state, state, "a market tick moved the season RNG")


func test_a_full_season_transcript_is_deterministic() -> void:
	var first := _transcript("AI Transcript A")
	var second := _transcript("AI Transcript B")
	assert_gte(first.size(), 1, "the AI signed no deals through the summer window")
	assert_eq(first.size(), second.size(), "the same seed signed a different number of deals")
	assert_eq(first, second, "the same seed produced a different transcript")


func test_a_completeness_top_up_refills_a_thin_squad() -> void:
	_fresh("AI Complete")
	var club_id := _club()
	var donor := _club_at(1)
	for i in range(14):
		_release_one(donor)
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ?;", [club_id]).get("n", 0))
	assert_true(before > 0, "the club has no players to thin")
	for i in range(before):
		_release_one(club_id)
	MarketNeeds.invalidate()
	var thin := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ?;", [club_id]).get("n", 0))
	assert_lt(thin, 11, "the club was not thinned below eleven")
	assert_true(MarketContracts.free_agent_count() > 0, "no free agents to top up from")
	var signed := MarketCompleteness.ensure_club(club_id, DATE)
	assert_gt(signed, 0, "the top-up signed nobody")
	var after := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ?;", [club_id]).get("n", 0))
	assert_gt(after, thin, "the top-up did not grow the squad")
	var need := MarketCompleteness.shortfall(club_id)
	assert_eq(int(need.get("players", 0)), 0, "the club is still short of eleven")
	assert_eq(int(need.get("keepers", 0)), 0, "the club still has no goalkeeper")


func test_the_ai_flag_can_be_switched_off_for_a_save() -> void:
	var season = _fresh("AI Off")
	assert_true(MarketTick.enabled(season.save), "a new save does not run the AI")
	season.save.put_meta(MarketTick.AI_KEY, "off")
	season.save.reload()
	assert_false(MarketTick.enabled(season.save), "the off switch did not take")


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))


func _club_at(index: int) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET ?;",
		[index]).get("id", ""))


func _empty_the_attack(club_id: String) -> void:
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE club_id = ? AND pos IN "
		+ "('ST','RW','LW','CAM');", [club_id])
	MarketNeeds.invalidate()
	MarketShortlist.reset()


func _release_one(club_id: String) -> void:
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr ASC LIMIT 1;", [club_id])
	var player_id := str(row.get("id", ""))
	if player_id == "":
		return
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
	PLDatabase.execute(
		"UPDATE player_contract SET status = 'expired' WHERE player_id = ? "
		+ "AND status = 'active';", [player_id])


func _signed_count() -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM deal WHERE state = 'signed';").get("n", 0))


func _over_wage_budget() -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_finance f WHERE f.wage_budget > 0 AND f.wage_budget "
		+ "< (SELECT COALESCE(SUM(c.wage), 0) * 52 FROM player_contract c "
		+ "WHERE c.club_id = f.club_id AND c.status = 'active');").get("n", 0))


func test_the_ai_never_signs_a_club_past_its_wage_budget() -> void:
	var season = _fresh("AI Wage Ceiling")
	_empty_the_attack(_club())
	var before := _over_wage_budget()
	for i in range(45):
		MarketAi.run_day(season.save, CalendarArithmetic.add_days(DATE, i))
	assert_gt(_signed_count(), 0, "the AI signed nobody under the ceiling")
	assert_eq(_over_wage_budget(), before, "an AI day put a club past its wage budget")


func _transcript(name: String) -> Array:
	var season = _fresh(name)
	var guard := 0
	var stop_on := "2026-09-05"
	while season.save.status() != "complete" and season.save.current_date() < stop_on and guard < 80:
		TestSeasonMint.fast_advance(season)
		guard += 1
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT player_id, from_club_id, to_club_id, fee, state FROM deal ORDER BY opened_on, id;"):
		out.append("%s|%s|%s|%d|%s" % [str(row.get("player_id", "")),
			str(row.get("from_club_id", "")), str(row.get("to_club_id", "")),
			int(row.get("fee", 0)), str(row.get("state", ""))])
	return out


func _seller_club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id DESC LIMIT 1;"
		).get("id", ""))


func _buyer_club(offset: int, seller: String) -> String:
	return str(PLDatabase.row(
		"SELECT f.club_id FROM club_finance f JOIN club c ON c.id = f.club_id "
		+ "WHERE c.stub = 0 AND f.club_id <> ? ORDER BY f.reputation DESC, f.club_id "
		+ "LIMIT 1 OFFSET ?;", [seller, offset]).get("club_id", ""))


func _clause_player(seller: String, clause: int) -> String:
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr ASC, id "
		+ "LIMIT 1;", [seller]).get("id", ""))
	if player_id != "":
		PLDatabase.execute(
			"UPDATE player_contract SET release_clause = ? WHERE player_id = ? "
			+ "AND status = 'active';", [clause, player_id])
	return player_id


func _active_contract(player_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM player_contract WHERE player_id = ? AND status = 'active' "
		+ "ORDER BY start_date DESC LIMIT 1;", [player_id])


func _deal_pick(player_id: String, worth: int) -> Dictionary:
	var player := PLDatabase.row("SELECT * FROM player WHERE id = ?;", [player_id])
	return {"player": player, "player_id": player_id,
		"seller": str(player.get("club_id", "")), "contract": _active_contract(player_id),
		"value": worth, "willing": true}


func _ordinary_fee(player_id: String, worth: int, severity_value: float, seed_value: int) -> int:
	var bid_mult := 0.94 + 0.16 * MarketAi._unit(seed_value, DATE, player_id, 2)
	var ceiling := MarketNeeds.need_ceiling(severity_value)
	return int(round(float(worth) * minf(bid_mult, ceiling)))


func test_ai_opening_fee_is_capped_at_a_lower_release_clause() -> void:
	var season = _fresh("AI Clause Cap")
	MarketSandbox.fund_wage_room()
	var seller := _seller_club()
	var buyer := _buyer_club(0, seller)
	var player := _clause_player(seller, 1_000_000)
	var worth := 60_000_000
	assert_gt(_ordinary_fee(player, worth, 1.0, 77), 1_000_000,
		"the probe ordinary fee is not above the clause")
	var out := MarketAi._deal(season.save, DATE, buyer, _deal_pick(player, worth), 1.0,
		1_000_000_000, 77)
	var war_id := str(out.get("war", ""))
	assert_true(war_id != "", "the capped bid did not open a war: %s" % str(out))
	var bid := MarketWarRecords.active_bid(war_id, buyer)
	assert_eq(int(bid.get("fee", 0)), 1_000_000, "the opening bid passed the release clause")
	assert_eq(int(bid.get("clause_met", 0)), 1, "a bid at the clause is not marked clause met")


func test_the_budget_cap_stays_below_a_higher_release_clause() -> void:
	var season = _fresh("AI Clause Budget")
	MarketSandbox.fund_wage_room()
	var seller := _seller_club()
	var buyer := _buyer_club(0, seller)
	var player := _clause_player(seller, 50_000_000)
	var out := MarketAi._deal(season.save, DATE, buyer, _deal_pick(player, 100_000_000), 1.0,
		10_000_000, 77)
	var war_id := str(out.get("war", ""))
	assert_true(war_id != "", "the budget-capped bid did not open a war: %s" % str(out))
	var bid := MarketWarRecords.active_bid(war_id, buyer)
	assert_eq(int(bid.get("fee", 0)), 8_500_000, "the budget cap did not bind first")
	assert_eq(int(bid.get("clause_met", 0)), 0, "a below-clause bid is marked clause met")


func test_no_clause_and_a_higher_clause_keep_the_ordinary_fee() -> void:
	var first = _fresh("AI Clause None")
	MarketSandbox.fund_wage_room()
	var seller := _seller_club()
	var buyer := _buyer_club(0, seller)
	var worth := 20_000_000
	var player := _clause_player(seller, 0)
	var expected := _ordinary_fee(player, worth, 0.5, 77)
	var none := MarketAi._deal(first.save, DATE, buyer, _deal_pick(player, worth), 0.5,
		1_000_000_000, 77)
	var none_bid := MarketWarRecords.active_bid(str(none.get("war", "")), buyer)
	assert_eq(int(none_bid.get("fee", 0)), expected, "a player with no clause changed fee")
	var second = _fresh("AI Clause Higher")
	MarketSandbox.fund_wage_room()
	player = _clause_player(seller, expected + 5_000_000)
	var higher := MarketAi._deal(second.save, DATE, buyer, _deal_pick(player, worth), 0.5,
		1_000_000_000, 77)
	var higher_bid := MarketWarRecords.active_bid(str(higher.get("war", "")), buyer)
	assert_eq(int(higher_bid.get("fee", 0)), expected, "a clause above the fee cut the bid")
	assert_eq(int(higher_bid.get("clause_met", 0)), 0, "an unmet higher clause reads met")


func test_a_joining_ai_bid_may_pass_the_clause_when_a_rival_already_met_it() -> void:
	var season = _fresh("AI Clause Rival")
	MarketSandbox.fund_wage_room()
	var seller := _seller_club()
	var first := _buyer_club(0, seller)
	var second := _buyer_club(1, seller)
	var player := _clause_player(seller, 1_000_000)
	var worth := 20_000_000
	var expected := _ordinary_fee(player, worth, 1.0, 77)
	assert_gt(expected, 1_000_000, "the probe ordinary fee is not above the clause")
	var opened := MarketAi._deal(season.save, DATE, first, _deal_pick(player, worth), 1.0,
		1_000_000_000, 77)
	var war_id := str(opened.get("war", ""))
	assert_true(war_id != "", "the first club did not open a war: %s" % str(opened))
	assert_eq(int(MarketWarRecords.active_bid(war_id, first).get("fee", 0)), 1_000_000,
		"the opening bid did not stop at the clause")
	var joined := MarketAi._deal(season.save, DATE, second, _deal_pick(player, worth), 1.0,
		1_000_000_000, 77)
	assert_eq(str(joined.get("action", "")), "joined", "the second club did not join")
	var bid := MarketWarRecords.active_bid(war_id, second)
	assert_eq(int(bid.get("fee", 0)), expected, "the join ignored a rival at the clause")
	assert_eq(int(bid.get("clause_met", 0)), 1, "a clause-met join is not marked")
	var third = _fresh("AI Clause No Rival")
	MarketSandbox.fund_wage_room()
	_clause_player(seller, 1_000_000)
	var other := _buyer_club(1, seller)
	var below := {"kind": "permanent", "fee": 500_000,
		"wage": maxi(int(_active_contract(player).get("wage", 0)), 2000),
		"years": 3, "agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var live := MarketWars.open(third.save, first, player, below, DATE)
	var live_id := str(live.get("war", ""))
	assert_true(live_id != "", "the below-clause war did not open: %s" % str(live))
	var capped := MarketAi._deal(third.save, DATE, other, _deal_pick(player, worth), 1.0,
		1_000_000_000, 77)
	assert_eq(str(capped.get("action", "")), "joined", "the join beneath the clause failed")
	var capped_bid := MarketWarRecords.active_bid(live_id, other)
	assert_eq(int(capped_bid.get("fee", 0)), 1_000_000,
		"a join with no rival at the clause passed it")
	assert_eq(int(capped_bid.get("clause_met", 0)), 1, "a join at the clause is not marked met")
