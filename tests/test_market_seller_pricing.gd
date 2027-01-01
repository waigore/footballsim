extends GdToolsTest

const DATE := "2026-08-20"
const SEED := 6207

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("market_seller_pricing_3110", SEED)


func after_all() -> void:
	MarketProspects.reset()
	TestClubLinksFixture.reset_rules()
	MarketNeeds.invalidate()
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season = TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketNeeds.invalidate()
	MarketProspects.reset()
	MarketShortlist.reset()
	MarketTick.invalidate()
	PLDatabase.execute("DELETE FROM club_link;")
	PLDatabase.execute("DELETE FROM market_shed;")
	return season


func _club(competition_id: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT c.id FROM club c WHERE c.competition_id = ? AND c.stub = 0 AND EXISTS "
		+ "(SELECT 1 FROM player p WHERE p.club_id = c.id) ORDER BY c.id LIMIT 1 OFFSET ?;",
		[competition_id, offset]).get("id", ""))


func _top_club(competition_id: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT c.id FROM club c JOIN club_finance f ON f.club_id = c.id "
		+ "WHERE c.competition_id = ? AND c.stub = 0 ORDER BY f.reputation DESC, c.id "
		+ "LIMIT 1 OFFSET ?;", [competition_id, offset]).get("id", ""))


func _player(player_id: String) -> Dictionary:
	return PLRepository.shared().player(player_id)


func _contract(player_id: String) -> Dictionary:
	return MarketContracts.active_of_player(player_id)


func _squad_ids(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
			+ " ORDER BY id;", [club_id]):
		out.append(str((row as Dictionary).get("id", "")))
	return out


func _reset_league_reputation(competition_id: String) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = 50, in_arrears = 0 WHERE club_id IN "
		+ "(SELECT id FROM club WHERE competition_id = ?);", [competition_id])
	MarketNeeds.invalidate()


func _set_rep(club_id: String, reputation: int) -> void:
	PLDatabase.execute("UPDATE club_finance SET reputation = ? WHERE club_id = ?;",
		[reputation, club_id])
	MarketNeeds.invalidate()


func _set_rich(club_id: String, cash_share: float = 1.0, in_arrears: int = 0) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET cash = CAST(revenue_base * ? AS INTEGER), in_arrears = ? "
		+ "WHERE club_id = ?;", [cash_share, in_arrears, club_id])
	MarketNeeds.invalidate()


func _fund(club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET cash = 900000000, wage_budget = MAX(wage_budget, 100000000), "
		+ "in_arrears = 0 WHERE club_id = ?;", [club_id])
	MarketNeeds.invalidate()


func _deal_pick(player: Dictionary, worth: int, potential: int, willing: bool = false) -> Dictionary:
	var player_id := str(player.get("id", ""))
	return {"player": player, "player_id": player_id, "seller": str(player.get("club_id", "")),
		"contract": _contract(player_id), "value": worth, "potential": potential,
		"willing": willing}


func _deal_fee(out: Dictionary, buyer: String) -> int:
	var war_id := str(out.get("war", ""))
	if war_id != "":
		return int(MarketWarRecords.active_bid(war_id, buyer).get("fee", 0))
	var deal_id := str(out.get("deal", ""))
	if deal_id != "":
		return int(PLDatabase.row("SELECT fee FROM deal WHERE id = ?;", [deal_id]).get("fee", 0))
	return 0


func _deal_rationale(out: Dictionary, buyer: String) -> String:
	var war_id := str(out.get("war", ""))
	if war_id != "":
		return str(MarketWarRecords.active_bid(war_id, buyer).get("rationale", ""))
	var deal_id := str(out.get("deal", ""))
	if deal_id != "":
		return str(PLDatabase.row("SELECT rationale FROM deal WHERE id = ?;",
			[deal_id]).get("rationale", ""))
	return ""


func _build_wonderkid_seller(seller: String) -> String:
	var ids := _squad_ids(seller)
	assert_gte(ids.size(), 9, "the seller squad is too small for the probe")
	for index in range(ids.size()):
		var pid := str(ids[index])
		if index < 5:
			PLDatabase.execute(
				"UPDATE player SET pos = 'GK', ovr = ?, age = 27 WHERE id = ?;",
				[86 - index, pid])
		elif index < 7:
			PLDatabase.execute(
				"UPDATE player SET pos = 'CM', ovr = ?, age = 27 WHERE id = ?;",
				[84 - (index - 5), pid])
		else:
			PLDatabase.execute(
				"UPDATE player SET pos = 'GK', ovr = 60, age = 27 WHERE id = ?;", [pid])
	var target := str(ids[7])
	PLDatabase.execute(
		"UPDATE player SET pos = 'CM', ovr = 81, age = 18, homegrown_club_id = ? WHERE id = ?;",
		[seller, target])
	PLDatabase.execute(
		"UPDATE player_contract SET release_clause = 0, wage = 100 WHERE player_id = ?;",
		[target])
	PLDatabase.execute("INSERT OR REPLACE INTO player_development (player_id, potential, "
		+ "peak_age, curve_seed, base_ovr) VALUES (?, 99, 27.0, 1, 60);", [target])
	MarketNeeds.invalidate()
	return target


func _make_fringe_squad(seller: String) -> String:
	var ids := _squad_ids(seller)
	for index in range(ids.size()):
		PLDatabase.execute("UPDATE player SET pos = 'CM', ovr = ?, age = 27 WHERE id = ?;",
			[70 + (index % 8), str(ids[index])])
	var target := str(ids[ids.size() - 1])
	PLDatabase.execute("UPDATE player SET ovr = 60, age = 27 WHERE id = ?;", [target])
	PLDatabase.execute("INSERT OR REPLACE INTO player_development (player_id, potential, "
		+ "peak_age, curve_seed, base_ovr) VALUES (?, 60, 27.0, 1, 60);", [target])
	PLDatabase.execute("UPDATE player_contract SET release_clause = 0, wage = 100 "
		+ "WHERE player_id = ?;", [target])
	MarketNeeds.invalidate()
	return target


func test_the_factor_codes_stay_in_canonical_order() -> void:
	assert_eq(MarketSellerPricing.FACTORS, ["homegrown_prospect", "prized_prospect",
		"key_star", "wealthy_seller", "domestic_rival"], "the pricing factors moved")


func test_listed_bypass_clears_factors_and_refusal() -> void:
	var season = _fresh("listed")
	var club := _club("PL", 1)
	var ids := _squad_ids(club)
	var player := _player(str(ids[0]))
	var worth := 20_000_000
	var listed := MarketSellerPricing.evaluate(player, club, "", worth, true, 99)
	assert_eq(listed.get("factors", []), [], "a listed player carried pricing factors")
	assert_eq(int(listed.get("refusal_floor", -1)), 0, "a listed player carried a refusal floor")
	assert_eq(float(listed.get("refusal_mult", -1.0)), 0.0,
		"a listed player kept a refusal multiplier")
	assert_true(float(listed.get("ask_mult", 2.0)) <= 1.0, "a listed player asked above worth")
	assert_eq(int(listed.get("ask", -1)),
		int(round(float(worth) * float(listed.get("ask_mult", 0.0)))),
		"the listed ask does not follow its multiplier")


func test_a_homegrown_wonderkid_avoids_the_surplus_discount() -> void:
	var season = _fresh("homegrown")
	var seller := _club("PL", 1)
	var target := _build_wonderkid_seller(seller)
	var player := _player(target)
	var worth := 60_000_000
	var pricing := MarketSellerPricing.evaluate(player, seller, "", worth, false, 99)
	var factors: Array = pricing.get("factors", [])
	assert_true(factors.has("homegrown_prospect"),
		"the wonderkid lost the homegrown factor: %s" % str(factors))
	assert_false(factors.has("prized_prospect"),
		"the player was credited as both prospect codes")
	assert_true(float(pricing.get("ask_mult", 0.0)) >= 1.0,
		"the protected wonderkid took a surplus discount: %s" % str(pricing))
	assert_gte(int(pricing.get("refusal_floor", 0)), int(round(float(worth) * 1.30)),
		"the homegrown refusal floor fell below 1.30x worth")


func test_a_prized_prospect_outside_his_homegrown_club_is_not_homegrown() -> void:
	var season = _fresh("prized")
	var seller := _club("PL", 1)
	var target := _build_wonderkid_seller(seller)
	PLDatabase.execute("UPDATE player SET homegrown_club_id = 'OTHER-CLUB' WHERE id = ?;",
		[target])
	var player := _player(target)
	var pricing := MarketSellerPricing.evaluate(player, seller, "", 40_000_000, false, 95)
	var factors: Array = pricing.get("factors", [])
	assert_true(factors.has("prized_prospect"), "the prospect lost his prized factor")
	assert_false(factors.has("homegrown_prospect"), "the player read as homegrown elsewhere")
	assert_false(factors.has("key_star"), "the prospect read as a key star: %s" % str(factors))
	assert_eq(factors.find("prized_prospect"), 0, "the prized factor is out of canonical order")


func test_a_wealthy_club_halves_the_fringe_surplus_discount() -> void:
	var season = _fresh("wealthy_fringe")
	var seller := _club("PL", 1)
	var target := _make_fringe_squad(seller)
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = 80, in_arrears = 0 WHERE club_id = ?;", [seller])
	_set_rich(seller, 1.0)
	MarketNeeds.invalidate()
	var player := _player(target)
	var rich := MarketSellerPricing.evaluate(player, seller, "", 10_000_000, false, 60)
	PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;", [seller])
	MarketNeeds.invalidate()
	var poor := MarketSellerPricing.evaluate(player, seller, "", 10_000_000, false, 60)
	assert_false((rich.get("factors", []) as Array).has("wealthy_seller"),
		"a fringe regular outside the top ranks took the wealthy factor")
	assert_gt(float(rich.get("ask_mult", 0.0)), float(poor.get("ask_mult", 0.0)),
		"the wealthy fringe player kept the full surplus discount")


func test_arrears_or_thin_cash_do_not_make_a_wealthy_seller() -> void:
	var season = _fresh("wealthy_gate")
	var club := _top_club("PL", 0)
	PLDatabase.execute("UPDATE club_finance SET reputation = 85 WHERE club_id = ?;", [club])
	_set_rich(club, 1.0, 1)
	assert_false(MarketSellerPricing.is_wealthy_seller(club), "an in-arrears club read wealthy")
	_set_rich(club, 0.10, 0)
	assert_false(MarketSellerPricing.is_wealthy_seller(club), "thin cash read wealthy")
	_set_rich(club, 0.20, 0)
	assert_true(MarketSellerPricing.is_wealthy_seller(club), "a rich club read poor")
	PLDatabase.execute("UPDATE club_finance SET reputation = 60 WHERE club_id = ?;", [club])
	MarketNeeds.invalidate()
	assert_false(MarketSellerPricing.is_wealthy_seller(club), "a small club read wealthy")


func test_domestic_rivals_need_a_shared_league() -> void:
	var season = _fresh("rivals")
	_reset_league_reputation("PL")
	_set_rep("ENG-ARS1", 90)
	_set_rep("ENG-TOT1", 88)
	assert_true(MarketSellerPricing.is_domestic_rival("ENG-ARS1", "ENG-TOT1"),
		"a same-league derby pair is not a rival")
	assert_true(MarketSellerPricing.is_domestic_rival("ENG-TOT1", "ENG-ARS1"),
		"rival detection is not symmetric")
	assert_false(MarketSellerPricing.is_domestic_rival("ENG-ARS1", "ENG-ARS1"),
		"a club rivalled itself")
	assert_false(MarketSellerPricing.is_domestic_rival("ENG-ARS1", "ESP-RMA1"),
		"clubs in different leagues read as domestic rivals")
	assert_false(MarketSellerPricing.is_domestic_rival("ENG-AVL1", "ENG-WOL1"),
		"a cross-division derby read as a domestic league rival")
	_reset_league_reputation("PL")
	_set_rep("ENG-MCI1", 90)
	_set_rep("ENG-CHE1", 60)
	assert_false(MarketSellerPricing.is_domestic_rival("ENG-MCI1", "ENG-CHE1"),
		"a wide reputation gap read as a rival")
	_set_rep("ENG-CHE1", 80)
	assert_true(MarketSellerPricing.is_domestic_rival("ENG-MCI1", "ENG-CHE1"),
		"two top-six clubs close in reputation are not rivals")
	for club in ["ENG-MUN1", "ENG-LIV1", "ENG-EVE1", "ENG-NEW1", "ENG-ARS1", "ENG-TOT1"]:
		_set_rep(str(club), 85)
	_set_rep("ENG-CHE1", 84)
	assert_false(MarketSellerPricing.is_domestic_rival("ENG-MCI1", "ENG-CHE1"),
		"a club ranked outside the top six read as a domestic rival")


func test_the_buyer_agnostic_ask_ignores_a_single_rival() -> void:
	var season = _fresh("war_ask")
	var seller := _club("PL", 1)
	var target := _build_wonderkid_seller(seller)
	var buyer := _top_club("PL", 0)
	_reset_league_reputation("PL")
	_set_rep(buyer, 90)
	_set_rep(seller, 84)
	_set_rich(seller, 1.0)
	var player := _player(target)
	var contract := _contract(target)
	var pot := MarketSellerPricing.resolve_potential(player, -1)
	var worth := MarketValuation.value(player, contract, DATE, pot)
	var baseline := MarketSellerPricing.evaluate(player, seller, "", worth, false, pot)
	var with_buyer := MarketSellerPricing.evaluate(player, seller, buyer, worth, false, pot)
	assert_false((baseline.get("factors", []) as Array).has("domestic_rival"),
		"the buyer-agnostic ask carried a rival surcharge")
	assert_true((with_buyer.get("factors", []) as Array).has("domestic_rival"),
		"the rival buyer lost his surcharge")
	assert_gt(int(with_buyer.get("ask", 0)), int(baseline.get("ask", 0)),
		"the rival buyer did not raise the ask")
	var terms := {"kind": "permanent", "fee": int(baseline.get("ask", 0)), "wage": 5000,
		"years": 2, "agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var opened_war := MarketWarBids.open(season.save, buyer, target, terms, DATE)
	assert_true(bool(opened_war.get("ok", false)), "the war did not open: %s" % str(opened_war))
	var war := MarketWarRecords.load(str(opened_war.get("war", "")))
	assert_eq(int(war.get("ask", 0)), int(baseline.get("ask", 0)),
		"the war ask picked up a single buyers rival surcharge")


func test_a_protected_player_needs_high_severity_to_stretch() -> void:
	var season = _fresh("protected_stretch")
	var seller := _club("PL", 1)
	var buyer := _top_club("PL", 0)
	var ids := _squad_ids(seller)
	for index in range(ids.size()):
		PLDatabase.execute("UPDATE player SET pos = 'GK', ovr = ?, age = 27 WHERE id = ?;",
			[60 + (index % 5), str(ids[index])])
	var target := str(ids[0])
	PLDatabase.execute(
		"UPDATE player SET pos = 'ST', ovr = 86, age = 27 WHERE id = ?;", [target])
	PLDatabase.execute("INSERT OR REPLACE INTO player_development (player_id, potential, "
		+ "peak_age, curve_seed, base_ovr) VALUES (?, 86, 27.0, 1, 60);", [target])
	PLDatabase.execute("UPDATE player_contract SET release_clause = 0, wage = 100 "
		+ "WHERE player_id = ?;", [target])
	_fund(buyer)
	_reset_league_reputation("PL")
	_set_rep(buyer, 90)
	_set_rep(seller, 60)
	_set_rich(seller, 0.0)
	MarketNeeds.invalidate()
	var player := _player(target)
	var worth := 20_000_000
	var pricing := MarketSellerPricing.evaluate(player, seller, buyer, worth, false, 86)
	assert_true((pricing.get("factors", []) as Array).has("key_star"),
		"the star lost his key star factor: %s" % str(pricing))
	assert_gte(int(pricing.get("refusal_floor", 0)), int(round(float(worth) * 1.30)),
		"the protected refusal floor fell below 1.30x worth")
	var low := MarketAi._deal(season.save, DATE, buyer, _deal_pick(player, worth, 86), 0.25,
		500_000_000, 77, MarketRationale.SQUAD_DEPTH)
	assert_eq(low, {}, "a low-need club prised a protected star away")
	var high := MarketAi._deal(season.save, DATE, buyer, _deal_pick(player, worth, 86), 1.0,
		500_000_000, 77, MarketRationale.SQUAD_DEPTH)
	assert_false(high.is_empty(), "a high-need club could not stretch for a star")
	assert_eq(_deal_fee(high, buyer), int(pricing.get("refusal_floor", 0)),
		"the stretch bid did not land on the refusal floor")


func test_the_dbg_bu3e9_stacked_factors_are_refused() -> void:
	var season = _fresh("bu3e9")
	var seller := _club("PL", 1)
	var buyer := _top_club("PL", 0)
	var target := _build_wonderkid_seller(seller)
	_fund(buyer)
	_reset_league_reputation("PL")
	_set_rep(buyer, 90)
	_set_rep(seller, 84)
	_set_rich(seller, 1.0)
	MarketNeeds.invalidate()
	var player := _player(target)
	var worth := 60_000_000
	var pricing := MarketSellerPricing.evaluate(player, seller, buyer, worth, false, 99)
	assert_eq(pricing.get("factors", []),
		["homegrown_prospect", "wealthy_seller", "domestic_rival"],
		"the wonderkid did not collect the stacked factors")
	assert_almost_eq(float(pricing.get("ask_mult", 0.0)), 1.92, 0.001,
		"the stacked asking multiplier drifted")
	assert_almost_eq(float(pricing.get("refusal_mult", 0.0)), 1.824, 0.001,
		"the stacked refusal multiplier drifted")
	assert_gt(float(pricing.get("refusal_floor", 0)), float(worth) * 1.60,
		"the stacked refusal floor is not above the overpay cap")
	var out := MarketAi._deal(season.save, DATE, buyer, _deal_pick(player, worth, 99), 1.0,
		500_000_000, 77, MarketRationale.SQUAD_DEPTH)
	assert_eq(out, {}, "the AI prised the stacked wonderkid away: %s" % str(out))


func test_an_unlisted_fringe_player_refuses_below_his_ask() -> void:
	var season = _fresh("fringe_refusal")
	var seller := _club("PL", 1)
	var target := _make_fringe_squad(seller)
	PLDatabase.execute("UPDATE club_finance SET reputation = 55 WHERE club_id = ?;", [seller])
	_set_rich(seller, 0.0)
	MarketNeeds.invalidate()
	var player := _player(target)
	var pricing := MarketSellerPricing.evaluate(player, seller, "", 10_000_000, false, 60)
	assert_eq(pricing.get("factors", []), [], "the fringe player carried unexpected factors")
	assert_lt(int(pricing.get("refusal_floor", 0)), int(pricing.get("ask", 0)),
		"an unprotected fringe player refused at or above his ask")
	assert_almost_eq(float(pricing.get("refusal_mult", 0.0)),
		maxf(float(pricing.get("ask_mult", 0.0)) - 0.12, 0.75), 0.0001,
		"the fringe refusal multiplier drifted from ask minus 0.12")


func test_the_rationale_freezes_the_pricing_block() -> void:
	var season = _fresh("frozen_pricing")
	var seller := _club("PL", 1)
	var buyer := _top_club("PL", 0)
	var target := _make_fringe_squad(seller)
	_fund(buyer)
	_reset_league_reputation("PL")
	_set_rep(buyer, 90)
	_set_rep(seller, 60)
	_set_rich(seller, 0.0)
	MarketNeeds.invalidate()
	var player := _player(target)
	var out := MarketAi._deal(season.save, DATE, buyer, _deal_pick(player, 5_000_000, 60), 0.5,
		500_000_000, 77, MarketRationale.QUALITY_UPGRADE)
	assert_false(out.is_empty(), "the ordinary AI deal did nothing")
	var raw := _deal_rationale(out, buyer)
	assert_true(raw != "", "the deal froze no rationale")
	assert_eq(ConstraintRationale.problems(raw), [],
		"the frozen pricing block is invalid: %s" % raw)
	var snap := MarketRationale.parse(raw)
	var block: Dictionary = snap.get("pricing", {})
	assert_false(block.is_empty(), "the rationale lost its pricing block")
	for key in ["base_value", "potential_mult", "ask_mult", "refusal_floor", "factors"]:
		assert_true(block.has(key), "the pricing block lost %s" % key)
	assert_eq(int(block.get("base_value", -1)),
		MarketValuation.base_value(player, _contract(target), DATE),
		"the frozen base value drifted")
	var war_id := str(out.get("war", ""))
	if war_id != "":
		var bid := MarketWarRecords.active_bid(war_id, buyer)
		assert_eq(str(bid.get("rationale", "")), raw, "the war bid did not freeze the rationale")
		var settled := MarketWars.force(war_id, str(bid.get("id", "")), DATE)
		var after := MarketWarRecords.load(war_id)
		var deal_id := str(after.get("winner_deal_id", ""))
		if deal_id != "":
			var deal := PLDatabase.row("SELECT rationale FROM deal WHERE id = ?;", [deal_id])
			assert_eq(str(deal.get("rationale", "")), raw,
				"settlement rewrote the frozen pricing block: %s" % str(settled))
