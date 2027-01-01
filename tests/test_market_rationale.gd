extends GdToolsTest

const DATE := "2026-08-20"
const SEED := 6150

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("market_rationale_2995")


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
	return str(PLDatabase.row( "SELECT c.id FROM club c WHERE c.competition_id = ? AND c.stub = 0 AND EXISTS " + "(SELECT 1 FROM player p WHERE p.club_id = c.id) ORDER BY c.id LIMIT 1 OFFSET ?;", [competition_id, offset]).get("id", ""))


func _best_buyer() -> String:
	return str(PLDatabase.row( "SELECT c.id FROM club c JOIN club_finance f ON f.club_id = c.id " + "WHERE c.competition_id = 'PL' AND c.stub = 0 ORDER BY f.reputation DESC, " + "f.cash DESC, c.id LIMIT 1;").get("id", ""))


func _player_at(club_id: String, offset: int = 0) -> String:
	return str(PLDatabase.row( "SELECT id FROM player WHERE club_id = ? AND roster = 'senior' " + "ORDER BY ovr DESC, id LIMIT 1 OFFSET ?;", [club_id, offset]).get("id", ""))


func _fund(club_id: String, cash: int = 900000000) -> void:
	PLDatabase.execute("UPDATE club_finance SET cash = ?, wage_budget = MAX(wage_budget, "
		+ "100000000) WHERE club_id = ?;", [cash, club_id])
	MarketNeeds.forget(club_id)


func _player_row(player_id: String) -> Dictionary:
	return PLDatabase.row("SELECT id, name, pos, age, ovr, club_id FROM player WHERE id = ?;", [player_id])


func _deal_row(deal_id: String) -> Dictionary:
	if deal_id == "":
		return {}
	return PLDatabase.row("SELECT * FROM deal WHERE id = ?;", [deal_id])


func _valid(raw: String, track: String, context: String) -> Dictionary:
	var found := ConstraintRationale.problems(raw)
	assert_true(found.is_empty(), "%s: the snapshot is invalid (%s): %s" % [context, str(found), raw])
	var snap := MarketRationale.parse(raw)
	assert_eq(str(snap.get("track", "")), track, "%s: the track is wrong" % context)
	return snap


func _seed_value(season) -> int:
	return absi(int(str(season.save.meta.get("seed", "0"))))


func _sign_drift_deal(save, buyer: String) -> void:
	PLDatabase.execute("UPDATE club_finance SET cash = cash - 25000000 WHERE club_id = ?;",
		[buyer])
	MarketNeeds.forget(buyer)


func _war_terms(player_id: String, fee: int, rationale: String, kind: String = "permanent",
		extra: Dictionary = {}) -> Dictionary:
	var wage := int(MarketContracts.active_of_player(player_id).get("wage", 5000))
	var terms := {
		"kind": kind, "fee": fee, "wage": maxi(wage, 5000), "years": 2,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0, "rationale": rationale,
	}
	for key in extra:
		terms[key] = extra[key]
	return terms


func test_the_builder_produces_valid_v1_snapshots_for_every_track() -> void:
	var season = _fresh("builder")
	var buyer := _best_buyer()
	var seller := _club("PL", 2)
	var player_id := _player_at(seller)
	var player := _player_row(player_id)
	var pos := str(player.get("pos", ""))
	var ovr := int(player.get("ovr", 0))
	PLDatabase.execute("INSERT OR REPLACE INTO player_development (player_id, potential, "
		+ "peak_age, curve_seed, base_ovr) VALUES (?, 88, 27.0, 1, 60);", [player_id])
	var rng_state = season.rng.state
	for track in MarketRationale.TRACKS:
		var fee := 2_500_000
		var weekly := 5000
		var extra := {}
		if track == MarketRationale.DEV_LOAN:
			fee = 0
			extra = {"ask": 0, "why": "non_eu", "parent_median": 74, "linked_feeder": true}
		elif track == MarketRationale.FREE_AGENT_TOPUP:
			fee = 0
			weekly = 1200
			extra = {"ask": 0}
		elif track == MarketRationale.OPTION_EXERCISE:
			extra = {"ask": fee, "kind": "obligation", "trigger_kind": "appearances_n"}
		var raw := MarketRationale.build(track, buyer, player_id, DATE, fee, weekly, extra)
		var snap := _valid(raw, track, "track %s" % track)
		assert_eq(raw, MarketRationale.build(track, buyer, player_id, DATE, fee, weekly, extra), "the %s snapshot is not deterministic" % track)
		assert_eq(int(snap.get("v", 0)), 1, "the version is not one")
		var player_block: Dictionary = snap.get("player", {})
		assert_eq(str(player_block.get("pos", "")), pos, "the player position drifted")
		assert_eq(str(player_block.get("group", "")), MarketNeeds.group_of(pos), "the player group drifted")
		assert_eq(int(player_block.get("pot", -1)), 88, "the development potential was not used")
		assert_true(int(player_block.get("value", 0)) > 0, "the valuation is missing")
		assert_true(player_block.get("listed", true) == false, "an unmarked player read listed")
		var group: Dictionary = snap.get("buyer_group", {})
		var incumbents: Array = group.get("incumbents", [])
		assert_lte(incumbents.size(), 4, "more than four incumbents")
		for i in range(incumbents.size()):
			var row: Dictionary = incumbents[i]
			assert_ne(str(row.get("id", "")), player_id, "the target is his own incumbent")
			if i > 0:
				var prev: Dictionary = incumbents[i - 1]
				var ordered := int(prev["ovr"]) > int(row["ovr"]) \
					or (int(prev["ovr"]) == int(row["ovr"]) and int(prev["age"]) < int(row["age"])) \
					or (int(prev["ovr"]) == int(row["ovr"]) and int(prev["age"]) == int(row["age"]) \
						and str(prev["id"]) < str(row["id"]))
				assert_true(ordered, "the incumbents are not sorted")
		if track == MarketRationale.PROSPECT:
			var prospect: Dictionary = snap.get("prospect", {})
			assert_eq(int(prospect.get("pot_gap", -999)), int(player_block["pot"]) - int(group["league_median"]), "the prospect gap is wrong")
			assert_true(MarketRationale.WEIGHT_KINDS.has(str(prospect.get("weight_kind", ""))), "the scouting weight kind is unknown")
			assert_true(snap.has("prospect"), "the prospect track lost its block")
		else:
			assert_false(snap.has("prospect"), "%s carries a prospect block" % track)
		if track == MarketRationale.DEV_LOAN:
			var loan: Dictionary = snap.get("loan", {})
			assert_eq(str(loan.get("why", "")), "non_eu", "the loan trigger drifted")
			assert_eq(int(loan.get("parent_median", -1)), 74, "the parent median drifted")
			assert_true(bool(loan.get("linked_feeder", false)), "the loan lost its feeder flag")
		elif track == MarketRationale.OPTION_EXERCISE:
			var loan: Dictionary = snap.get("loan", {})
			assert_eq(str(loan.get("kind", "")), "obligation", "the buy-out kind drifted")
			assert_eq(str(loan.get("trigger_kind", "")), "appearances_n", "the buy-out trigger drifted")
		else:
			assert_false(snap.has("loan"), "%s carries a loan block" % track)
		assert_false(snap.has("release_clause"), "%s carries an unrequested release clause block" % track)
		var finance: Dictionary = snap.get("finance", {})
		assert_eq(int(finance.get("fee", -1)), fee, "the fee drifted")
		assert_eq(int(finance.get("weekly_wage", -1)), weekly, "the weekly wage drifted")
		var before := int(finance.get("budget_before", -1))
		assert_gte(before, 0, "the budget before is negative")
		var share := 0
		if fee > 0 and before > 0:
			share = clampi(int(round(float(fee) * 100.0 / float(before))), 0, 999)
		elif fee > 0:
			share = 999
		assert_eq(int(finance.get("budget_share_pct", -1)), share, "the budget share drifted")
		assert_gte(int(finance.get("wage_room_before", -2)), -1, "the wage room is below uncapped")
	assert_eq(season.rng.state, rng_state, "the builder consumed the season RNG")
	PLDatabase.execute("INSERT OR REPLACE INTO market_shed (player_id, club_id, "
		+ "competition_id, season_index, date) VALUES (?, ?, 'PL', 0, ?);",
		[player_id, seller, DATE])
	var marked := MarketRationale.parse(MarketRationale.build(MarketRationale.SHED_TARGET, buyer, player_id, DATE, 2_500_000, 5000))
	assert_true(bool((marked.get("player", {}) as Dictionary).get("listed", false)), "a marked player did not read listed")


func test_shortlist_track_prefers_shed_then_depth_then_quality() -> void:
	var shortage := {"median": 70, "groups": {"MID": {"depth": 4, "required": 6, "best": 80,
		"severity": 0.4}}}
	assert_eq(MarketRationale.shortlist_track(shortage, "MID", true), MarketRationale.SHED_TARGET, "a shed mark did not win")
	assert_eq(MarketRationale.shortlist_track(shortage, "MID", false), MarketRationale.SQUAD_DEPTH, "a depth shortage did not win")
	var quality := {"median": 70, "groups": {"MID": {"depth": 5, "required": 6, "best": 60,
		"severity": 0.4}}}
	assert_eq(MarketRationale.shortlist_track(quality, "MID", false), MarketRationale.QUALITY_UPGRADE, "a dominant quality gap did not win")
	var full := {"median": 70, "groups": {"MID": {"depth": 7, "required": 6, "best": 60,
		"severity": 0.4}}}
	assert_eq(MarketRationale.shortlist_track(full, "MID", false), MarketRationale.QUALITY_UPGRADE, "a full group did not upgrade")


func test_ai_deals_and_bids_freeze_a_valid_rationale() -> void:
	for track in [MarketRationale.SQUAD_DEPTH, MarketRationale.QUALITY_UPGRADE,
			MarketRationale.SHED_TARGET, MarketRationale.PROSPECT]:
		var season = _fresh("ai_" + track)
		var buyer := _best_buyer()
		var target := _sellable_pick(buyer)
		assert_false(target.is_empty(), "no sellable target for %s" % track)
		var seller := str(target["seller"])
		var player_id := str(target["player"])
		_fund(buyer)
		PLDatabase.execute("UPDATE player_contract SET wage = 100 WHERE player_id = ?;",
			[player_id])
		PLDatabase.execute("UPDATE player_development SET potential = 90 WHERE player_id = ?;",
			[player_id])
		if track == MarketRationale.SHED_TARGET:
			PLDatabase.execute("INSERT OR REPLACE INTO market_shed (player_id, club_id, "
				+ "competition_id, season_index, date) VALUES (?, ?, 'PL', 0, ?);",
				[player_id, seller, DATE])
		MarketNeeds.forget(buyer)
		var player := _player_row(player_id)
		var contract := MarketContracts.active_of_player(player_id)
		var pick := {"player": player, "player_id": player_id, "seller": seller,
			"contract": contract, "value": MarketValuation.value(player, contract, DATE),
			"willing": track == MarketRationale.SHED_TARGET}
		var out := MarketAi._deal(season.save, DATE, buyer, pick, 0.4, 500000000, 77, track)
		assert_false(out.is_empty(), "%s: the AI deal did nothing" % track)
		var war_id := str(out.get("war", ""))
		var deal_id := str(out.get("deal", ""))
		var raw := ""
		if war_id != "":
			var bid := MarketWarRecords.active_bid(war_id, buyer)
			assert_false(bid.is_empty(), "%s: the war lost its bid" % track)
			raw = str(bid.get("rationale", ""))
		elif deal_id != "":
			raw = str(_deal_row(deal_id).get("rationale", ""))
		var snap := _valid(raw, track, "ai %s" % track)
		if track == MarketRationale.SHED_TARGET:
			assert_true(bool((snap.get("player", {}) as Dictionary).get("listed", false)), "the shed target lost its listed flag")


func test_the_prospect_attempt_beats_a_shed_mark() -> void:
	var season = _fresh("prospect_over_shed")
	var buyer := _club("PL")
	_fund(buyer)
	var profile := MarketNeeds.profile(buyer)
	var median := int(profile.get("median", 0))
	var candidates := MarketProspects.candidates(DATE, buyer, median, 9)
	assert_true(not candidates.is_empty(), "the fixture listed no prospects")
	var target := str(candidates[0])
	PLDatabase.execute("UPDATE player_contract SET wage = 100 WHERE player_id = ?;", [target])
	PLDatabase.execute("INSERT OR REPLACE INTO market_shed (player_id, club_id, competition_id, "
		+ "season_index, date) VALUES (?, ?, '', 0, ?);", [target, buyer, DATE])
	MarketNeeds.forget(buyer)
	TestClubLinksFixture.set_prospect_share(1.0)
	var verdict := MarketAi._attempt(season.save, DATE, buyer, 9)
	TestClubLinksFixture.set_prospect_share(0.25)
	assert_false(verdict.is_empty(), "the prospect attempt did nothing")
	var raw := ""
	if str(verdict.get("war", "")) != "":
		var bid := MarketWarRecords.active_bid(str(verdict["war"]), buyer)
		raw = str(bid.get("rationale", ""))
	elif str(verdict.get("deal", "")) != "":
		raw = str(_deal_row(str(verdict["deal"])).get("rationale", ""))
	var snap := _valid(raw, MarketRationale.PROSPECT, "prospect over shed")
	assert_true(bool((snap.get("player", {}) as Dictionary).get("listed", false)), "the shed-marked prospect lost its listed flag")


func test_first_option_invocation_builds_a_fresh_snapshot_for_the_parent() -> void:
	var season = _fresh("first_option")
	var parent := _club("PL", 0)
	var rival := _club("PL", 1)
	var seller := _club("PL", 2)
	var player := _player_at(seller)
	_fund(parent)
	_fund(rival)
	ClubLinks.forge(parent, seller, ClubLinks.AFFILIATION, {"first_option": 1}, DATE)
	var wage := int(MarketContracts.active_of_player(player).get("wage", 5000))
	var rival_rationale := MarketRationale.build(MarketRationale.SQUAD_DEPTH, rival, player, DATE, 6_000_000, wage)
	var opened := MarketWars.open(season.save, rival, player, _war_terms(player, 6_000_000, rival_rationale), DATE)
	assert_true(bool(opened.get("ok", false)), "the war did not open")
	var war_id := str(opened.get("war", ""))
	var rival_bid := MarketWarRecords.active_bid(war_id, rival)
	var parent_bid := MarketWarRecords.active_bid(war_id, parent)
	assert_false(parent_bid.is_empty(), "the parent club did not invoke its option")
	var parent_raw := str(parent_bid.get("rationale", ""))
	var snap := _valid(parent_raw, MarketRationale.FIRST_OPTION, "first option")
	assert_ne(parent_raw, str(rival_bid.get("rationale", "")), "the parent inherited the rival's rationale")
	assert_eq(int(parent_bid.get("fee", 0)), int(rival_bid.get("fee", 0)), "the parent did not meet the lead")
	var pos := str(_player_row(player).get("pos", ""))
	assert_eq(str((snap.get("buyer_group", {}) as Dictionary).get("group", "")), MarketNeeds.group_of(pos), "the parent snapshot named the wrong group")
	var raised := MarketWars.raise(war_id, rival, {"fee": 8_000_000}, DATE)
	assert_true(bool(raised.get("ok", false)), "the rival could not raise")
	ClubLinkWars.meet(MarketWarRecords.load(war_id), DATE)
	var matched := MarketWarRecords.active_bid(war_id, parent)
	assert_eq(int(matched.get("fee", 0)), 8_000_000, "the parent did not match the lead")
	assert_eq(str(matched.get("rationale", "")), parent_raw, "matching a bid overwrote the frozen rationale")


func test_war_settlement_copies_the_winning_rationale_verbatim_into_a_deal() -> void:
	var season = _fresh("war_to_deal")
	var buyer := _club("PL", 1)
	var seller := _club("PL", 2)
	var player := _player_at(seller)
	_fund(buyer)
	var wage := int(MarketContracts.active_of_player(player).get("wage", 5000))
	var rationale := MarketRationale.build(MarketRationale.QUALITY_UPGRADE, buyer, player, DATE, 12_000_000, wage,
		{"release_clause": 12_000_000, "clause_capped": true})
	var opened := MarketWars.open(season.save, buyer, player, _war_terms(player, 12_000_000, rationale), DATE)
	assert_true(bool(opened.get("ok", false)), "the war did not open")
	var war_id := str(opened.get("war", ""))
	var bid := MarketWarRecords.active_bid(war_id, buyer)
	var bid_id := str(bid.get("id", ""))
	var frozen := str(bid.get("rationale", ""))
	var frozen_snap := _valid(frozen, MarketRationale.QUALITY_UPGRADE, "war to deal")
	var frozen_clause: Dictionary = frozen_snap.get("release_clause", {})
	assert_eq(int(frozen_clause.get("amount", -1)), 12_000_000, "the frozen clause amount drifted")
	assert_true(bool(frozen_clause.get("met", false)), "the frozen clause met flag was lost")
	assert_true(bool(frozen_clause.get("capped", false)), "the frozen clause capped flag was lost")
	MarketWars.raise(war_id, buyer, {"fee": 15_000_000}, DATE)
	var raised := MarketWarRecords.active_bid(war_id, buyer)
	assert_eq(str(raised.get("rationale", "")), frozen, "a raise overwrote the rationale")
	_squad_and_budget_drift(buyer, player)
	var settled := MarketWars.force(war_id, bid_id, DATE)
	var after_war := MarketWarRecords.load(war_id)
	assert_eq(str(after_war.get("state", "")), MarketWarRecords.SETTLED, "the war did not seal: %s" % JSON.stringify(settled))
	var deal_id := str(after_war.get("winner_deal_id", ""))
	assert_true(deal_id != "", "the war lost its winning deal")
	var deal := _deal_row(deal_id)
	assert_eq(str(deal.get("state", "")), "signed", "the deal did not sign")
	assert_eq(str(deal.get("rationale", "")), frozen, "the deal lost the winning rationale")
	var terms: Variant = JSON.parse_string(str(deal.get("deal_terms", "{}")))
	assert_true(terms is Dictionary, "the deal terms stopped parsing")
	assert_false((terms as Dictionary).has("rationale"), "the rationale is stored twice")
	assert_true(bool((terms as Dictionary).get("ai", false)), "an AI deal lost its marker")
	MarketWarRecords.set_bid(bid_id, {"rationale": "{}"})
	var path := PLDatabase.current_path()
	PLDatabase.close()
	assert_true(PLDatabase.open_path(path), "the save did not reopen")
	assert_eq(str(_deal_row(deal_id).get("rationale", "")), frozen, "the rationale did not survive save and reload")
	var deal_report := TestClubLinksFixture.scan("deal", deal_id)
	for item in deal_report.get("breaches", []):
		assert_ne(str((item as Dictionary).get("id", "")).left(5), "C-RAT", "the deal scan flagged a rationale breach: %s" % str(item))
	var world_report := TestClubLinksFixture.scan("world")
	for item in world_report.get("breaches", []):
		assert_ne(str((item as Dictionary).get("id", "")).left(5), "C-RAT", "the world scan flagged a rationale breach: %s" % str(item))


func test_a_loan_war_settlement_copies_the_rationale_into_the_loan() -> void:
	var season = _fresh("war_to_loan")
	var buyer := _club("PL", 1)
	var seller := _club("PL", 2)
	var player := _player_at(seller)
	_fund(buyer)
	var wage := maxi(int(MarketContracts.active_of_player(player).get("wage", 5000)), 5000)
	var rationale := MarketRationale.build(MarketRationale.SQUAD_DEPTH, buyer, player, DATE, 0, wage)
	var terms := {"kind": "loan", "fee": 0, "loan_fee": 0, "buy_fee": 0,
		"obligation_kind": "none", "wage": wage, "years": 1, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0, "rationale": rationale}
	var opened := MarketWars.open(season.save, buyer, player, terms, DATE)
	assert_true(bool(opened.get("ok", false)), "the loan war did not open: %s" % str(opened.get("reason", "")))
	var war_id := str(opened.get("war", ""))
	var bid := MarketWarRecords.active_bid(war_id, buyer)
	var bid_id := str(bid.get("id", ""))
	var frozen := str(bid.get("rationale", ""))
	var settled := MarketWars.force(war_id, bid_id, DATE)
	var after_war := MarketWarRecords.load(war_id)
	assert_eq(str(after_war.get("state", "")), MarketWarRecords.SETTLED, "the loan war did not seal: %s" % JSON.stringify(settled))
	var loan_id := str(after_war.get("winner_deal_id", ""))
	var loan := MarketLoanRecords.load(loan_id)
	assert_eq(str(loan.get("status", "")), MarketLoanRecords.ACTIVE, "the loan did not seal")
	assert_eq(str(loan.get("rationale", "")), frozen, "the loan lost the winning rationale")


func test_dev_loan_and_option_exercise_record_loan_rationales() -> void:
	var season = _fresh("dev_loan_rationale")
	var lender := _club("PL", 0)
	var squad: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
			+ "ORDER BY ovr DESC, id;", [lender]):
		squad.append(str(row.get("id", "")))
	PLDatabase.execute("UPDATE player SET age = 26 WHERE club_id = ?;", [lender])
	var surplus := str(squad[squad.size() - 1])
	PLDatabase.execute("UPDATE player SET age = 19, ovr = 67 WHERE id = ?;", [surplus])
	var lent := MarketAiLoans.lend(season.save, DATE, lender, 9)
	assert_true(bool(lent.get("ok", false)), "the development loan failed: %s" % JSON.stringify(lent))
	var loan := PLDatabase.row("SELECT * FROM player_loan WHERE player_id = ? AND status = " + "'active';", [surplus])
	var raw := str(loan.get("rationale", ""))
	var snap := _valid(raw, MarketRationale.DEV_LOAN, "dev loan")
	var loan_block: Dictionary = snap.get("loan", {})
	assert_eq(str(loan_block.get("why", "")), str(lent.get("why", "")), "the loan trigger drifted")
	assert_eq(int(loan_block.get("parent_median", -1)), MarketLoanBack.squad_median(lender), "the parent median drifted")
	assert_false(bool(loan_block.get("linked_feeder", true)), "it invented a feeder link")
	var finance: Dictionary = snap.get("finance", {})
	assert_eq(int(finance.get("fee", -1)), 0, "a free development loan carried a fee")
	assert_eq(int(finance.get("weekly_wage", -1)), int(loan.get("wage_loanee", -2)), "the weekly wage is not the borrower's share")
	assert_eq(int((snap.get("player", {}) as Dictionary).get("ask", -1)), 0, "a development loan kept a seller ask")

	season = _fresh("option_rationale")
	var parent := _club("PL", 0)
	var loanee := _club("PL", 1)
	var player_id := _player_at(parent)
	_fund(loanee)
	var contract := MarketContracts.active_of_player(player_id)
	var wage := int(contract.get("wage", 5000))
	var proposed := MarketLoans.propose(season.save, parent, loanee, player_id, { "wage": wage, "wage_loanee": wage, "start_date": DATE, "end_date": "2027-05-31", "fee": 0, "option_kind": "option", "buy_fee": 2_000_000, "trigger_kind": "", "trigger_value": ""}, DATE)
	var loan_id := str(proposed.get("loan", ""))
	assert_true(loan_id != "", "the option loan did not propose")
	var sealed := MarketLoans.seal(loan_id, DATE)
	assert_true(bool(sealed.get("ok", false)), "the option loan did not seal")
	var exercised := MarketLoans.exercise_option(loan_id, DATE)
	assert_eq(str(exercised.get("state", "")), MarketLoanRecords.CONVERTED, "the option did not convert: %s" % str(exercised.get("reason", "")))
	var deal := _deal_row(str(exercised.get("deal", "")))
	var option_snap := _valid(str(deal.get("rationale", "")), MarketRationale.OPTION_EXERCISE, "option exercise")
	assert_eq(str((option_snap.get("loan", {}) as Dictionary).get("kind", "")), "option", "the option buy-out lost its kind")
	assert_eq(int((option_snap.get("player", {}) as Dictionary).get("ask", -1)), 2_000_000, "the option ask is not the buy fee")
	assert_eq(int((option_snap.get("finance", {}) as Dictionary).get("fee", -1)), 2_000_000, "the option fee is not the buy fee")


func test_daily_war_tick_spares_prospect_and_first_option_bids() -> void:
	var outcomes := [
		{"name": "prospect_alone", "track": MarketRationale.PROSPECT, "fee": 6_000_000,
			"rival": false, "cash": 900000000, "expect": "active"},
		{"name": "prospect_over_ceiling", "track": MarketRationale.PROSPECT, "fee": 6_000_000,
			"rival": true, "cash": 900000000, "expect": "withdrawn"},
		{"name": "option_alone", "track": MarketRationale.FIRST_OPTION, "fee": 6_000_000,
			"rival": false, "cash": 900000000, "expect": "active"},
		{"name": "option_can_match", "track": MarketRationale.FIRST_OPTION, "fee": 6_000_000,
			"rival": true, "cash": 900000000, "expect": "active"},
		{"name": "option_cannot_match", "track": MarketRationale.FIRST_OPTION, "fee": 6_000_000,
			"rival": true, "cash": 1000, "expect": "withdrawn"},
		{"name": "legacy_zero_need", "track": "", "fee": 6_000_000, "rival": false,
			"cash": 900000000, "expect": "withdrawn"},
		{"name": "depth_zero_need", "track": MarketRationale.SQUAD_DEPTH, "fee": 6_000_000,
			"rival": false, "cash": 900000000, "expect": "withdrawn"},
	]
	for spec in outcomes:
		var season = _fresh("tick_" + str(spec["name"]))
		var buyer := _club("PL", 0)
		var rival := _club("PL", 1)
		var seller := _club("PL", 2)
		var picked := _zero_need_player(buyer)
		assert_false(picked.is_empty(), "the fixture has no zero-need group")
		var player_id := str(picked["player"])
		var wage := maxi(int(MarketContracts.active_of_player(player_id).get("wage", 5000)), 5000)
		_fund(buyer, int(spec["cash"]))
		_fund(rival, 900000000)
		var track := str(spec["track"])
		var rationale := "{}"
		if track != "":
			rationale = MarketRationale.build(track, buyer, player_id, DATE,
				int(spec["fee"]), wage)
		var opened := MarketWars.open(season.save, buyer, player_id, _war_terms(player_id, int(spec["fee"]), rationale), DATE)
		assert_true(bool(opened.get("ok", false)), "%s: the war did not open" % str(spec["name"]))
		var war_id := str(opened.get("war", ""))
		var rival_fee := int(spec["fee"]) * 2
		if bool(spec["rival"]):
			var joined := MarketWars.join(war_id, rival, _war_terms(player_id, rival_fee, ""), DATE)
			assert_true(bool(joined.get("ok", false)), "%s: the rival did not join" % str(spec["name"]))
		var count: int = 2 if bool(spec["rival"]) else 1
		var day := TestClubLinksFixture.tick_day(_seed_value(season), war_id, count, 0, DATE)
		MarketWarSettle.tick_bid(MarketWarRecords.load(war_id), day)
		var bid := MarketWarRecords.active_bid(war_id, buyer)
		var state: String = "active" if not bid.is_empty() else "withdrawn"
		assert_eq(state, str(spec["expect"]), "%s: the bid ended %s" % [str(spec["name"]), state])


func test_a_legacy_save_migrates_the_rationale_columns_to_empty() -> void:
	var season = _fresh("legacy_rationale")
	for table in ["market_bid", "deal", "player_loan"]:
		PLDatabase.execute("ALTER TABLE %s DROP COLUMN rationale;" % table)
		assert_false(LeagueSaveSchema.columns(table).has("rationale"), "%s kept its rationale column" % table)
	LeagueSaveMigrate.ensure(season.save)
	for table in ["market_bid", "deal", "player_loan"]:
		assert_true(LeagueSaveSchema.columns(table).has("rationale"), "%s did not gain its rationale column" % table)
	for table in ["market_bid", "deal", "player_loan"]:
		PLDatabase.execute("ALTER TABLE %s DROP COLUMN rationale;" % table)
	LeagueSaveMigrate.run()
	for table in ["market_bid", "deal", "player_loan"]:
		assert_true(LeagueSaveSchema.columns(table).has("rationale"), "run() did not add the %s rationale column" % table)
	var world_report := TestClubLinksFixture.scan("world")
	for item in world_report.get("breaches", []):
		assert_ne(str((item as Dictionary).get("id", "")).left(5), "C-RAT", "a migrated save flagged a rationale breach: %s" % str(item))


func test_the_rationale_plants_are_caught_and_the_control_holds() -> void:
	for plant in ["rationale_bad_track", "rationale_missing_ai", "rationale_war_mismatch",
			"rationale_bad_clause"]:
		var expected := str(MarketPlants.expected(MarketPlants.plant(plant))[0])
		var out := MarketSandbox.run("constraints", {"plant": plant, "seed": "7591"})
		assert_true(bool(out.get("ok", false)), "%s was missed: %s" % [plant, str(out.get("reason", ""))])
		assert_true(bool(out.get("caught", false)), "%s did not catch %s" % [plant, expected])
		assert_eq(str(out.get("expected", "")), expected, "%s named another id" % plant)
	var control := MarketSandbox.run("constraints", {"plant": "control_noop", "seed": "7591"})
	assert_true(bool(control.get("ok", false)), "the control plant reported a catch")


func test_release_clause_block_is_frozen_only_when_positive_and_consistent() -> void:
	var season = _fresh("clause_builder")
	var rng_state = season.rng.state
	var buyer := _best_buyer()
	var seller := _club("PL", 2)
	var player_id := _player_at(seller)
	var capped_raw := MarketRationale.build(MarketRationale.SQUAD_DEPTH, buyer, player_id,
		DATE, 5_500_000, 5000, {"release_clause": 5_500_000, "clause_capped": true})
	var capped := _valid(capped_raw, MarketRationale.SQUAD_DEPTH, "clause capped")
	var block: Dictionary = capped.get("release_clause", {})
	assert_eq(int(block.get("amount", 0)), 5_500_000, "the clause amount drifted")
	assert_true(bool(block.get("met", false)), "a fee equal to the clause did not meet it")
	assert_true(bool(block.get("capped", false)), "the capped flag was lost")
	var unmet_raw := MarketRationale.build(MarketRationale.SQUAD_DEPTH, buyer, player_id,
		DATE, 5_000_000, 5000, {"release_clause": 5_500_000, "clause_capped": false})
	var unmet := _valid(unmet_raw, MarketRationale.SQUAD_DEPTH, "clause unmet")
	var unmet_block: Dictionary = unmet.get("release_clause", {})
	assert_false(bool(unmet_block.get("met", true)), "a fee below the clause claimed it met it")
	assert_false(bool(unmet_block.get("capped", true)), "an uncapped fee claimed a cap")
	var absent := _valid(MarketRationale.build(MarketRationale.SQUAD_DEPTH, buyer, player_id,
		DATE, 5_500_000, 5000, {"release_clause": 0, "clause_capped": true}),
		MarketRationale.SQUAD_DEPTH, "clause absent")
	assert_false(absent.has("release_clause"), "a zero clause wrote a release clause block")
	var base := capped.duplicate(true)
	var cases := [
		[{"release_clause": "bad"}, 1],
		[{"release_clause": {"amount": 0, "met": true, "capped": false}}, 1],
		[{"release_clause": {"amount": 5_500_000, "met": "yes", "capped": false}}, 1],
		[{"release_clause": {"amount": 5_500_000, "met": true, "capped": "no"}}, 1],
		[{"release_clause": {"amount": 5_500_000, "met": false, "capped": false}}, 1],
		[{"release_clause": {"amount": 4_000_000, "met": true, "capped": true}}, 1],
	]
	for case in cases:
		var probe := base.duplicate(true)
		for key in (case[0] as Dictionary):
			probe[key] = (case[0] as Dictionary)[key]
		assert_eq(ConstraintRationale.problems(JSON.stringify(probe)).size(), int(case[1]),
			"wrong problem count for %s" % str(case[0]))
	assert_eq(season.rng.state, rng_state, "the builder consumed the season RNG")


func test_ai_deal_freezes_the_release_clause_context() -> void:
	var season = _fresh("ai_clause_capped")
	var buyer := _best_buyer()
	var target := _sellable_pick(buyer)
	assert_false(target.is_empty(), "no sellable target for the clause deal")
	var seller := str(target["seller"])
	var player_id := str(target["player"])
	_fund(buyer)
	PLDatabase.execute("UPDATE player_contract SET wage = 100 WHERE player_id = ?;",
		[player_id])
	var player := _player_row(player_id)
	var contract := MarketContracts.active_of_player(player_id)
	var worth := MarketValuation.value(player, contract, DATE)
	var clause := maxi(int(worth / 4), 1)
	PLDatabase.execute("UPDATE player_contract SET release_clause = ? WHERE player_id = ?;",
		[clause, player_id])
	contract = MarketContracts.active_of_player(player_id)
	MarketNeeds.forget(buyer)
	var pick := {"player": player, "player_id": player_id, "seller": seller,
		"contract": contract, "value": worth, "willing": false}
	var out := MarketAi._deal(season.save, DATE, buyer, pick, 0.4, 500000000, 77,
		MarketRationale.SQUAD_DEPTH)
	assert_false(out.is_empty(), "the capped AI deal did nothing")
	var snap := _valid(_frozen_rationale(out, buyer), MarketRationale.SQUAD_DEPTH, "ai clause capped")
	var block: Dictionary = snap.get("release_clause", {})
	assert_eq(int(block.get("amount", 0)), clause, "the AI deal lost its clause amount")
	assert_true(bool(block.get("met", false)), "the capped AI deal did not meet the clause")
	assert_true(bool(block.get("capped", false)), "the capped AI deal lost its capped flag")
	var finance: Dictionary = snap.get("finance", {})
	assert_eq(int(finance.get("fee", -1)), clause, "the capped AI fee is not the clause")

	season = _fresh("ai_clause_unmet")
	buyer = _best_buyer()
	target = _sellable_pick(buyer)
	seller = str(target["seller"])
	player_id = str(target["player"])
	_fund(buyer)
	PLDatabase.execute("UPDATE player_contract SET wage = 100 WHERE player_id = ?;",
		[player_id])
	player = _player_row(player_id)
	contract = MarketContracts.active_of_player(player_id)
	worth = MarketValuation.value(player, contract, DATE)
	clause = worth * 10
	PLDatabase.execute("UPDATE player_contract SET release_clause = ? WHERE player_id = ?;",
		[clause, player_id])
	contract = MarketContracts.active_of_player(player_id)
	MarketNeeds.forget(buyer)
	pick = {"player": player, "player_id": player_id, "seller": seller,
		"contract": contract, "value": worth, "willing": false}
	out = MarketAi._deal(season.save, DATE, buyer, pick, 0.4, 500000000, 77,
		MarketRationale.SQUAD_DEPTH)
	assert_false(out.is_empty(), "the unmet AI deal did nothing")
	snap = _valid(_frozen_rationale(out, buyer), MarketRationale.SQUAD_DEPTH, "ai clause unmet")
	block = snap.get("release_clause", {})
	assert_eq(int(block.get("amount", 0)), clause, "the unmet AI deal lost its clause amount")
	assert_false(bool(block.get("met", true)), "an ordinary AI fee claimed to meet the clause")
	assert_false(bool(block.get("capped", true)), "an ordinary AI fee claimed a cap")


func test_malformed_snapshots_report_every_broken_field() -> void:
	var low := {"budget_before": -1, "fee": -1, "budget_share_pct": 1000, "wage_room_before": -5, "weekly_wage": -1}
	var cases := [
		[{"v": 2, "track": "squad_depth", "player": {"age": -1}, "buyer_group": {"depth": -1, "incumbents": [1, {}]}, "finance": low, "prospect": {}, "loan": {}}, 28],
		[{"v": 1, "track": "prospect", "buyer_group": {"severity": 2, "incumbents": [1, 2, 3, 4, 5]}, "finance": {}}, 14],
		[{"v": 1, "track": "prospect", "prospect": {"weight": 0}}, 6],
		[{"v": 1, "track": "dev_loan", "loan": {}}, 6],
		[{"v": 1, "track": "dev_loan"}, 4],
		[{"v": 1, "track": "option_exercise", "loan": {}}, 5],
		[{"v": 1, "track": "option_exercise"}, 4],
		[[1], 1],
	]
	for case in cases:
		var found := ConstraintRationale.problems(JSON.stringify(case[0]))
		assert_eq(found.size(), case[1], "wrong problem count for %s: %s" % [str(case[0]), str(found)])


func _frozen_rationale(out: Dictionary, buyer: String) -> String:
	var war_id := str(out.get("war", ""))
	var deal_id := str(out.get("deal", ""))
	if war_id != "":
		return str(MarketWarRecords.active_bid(war_id, buyer).get("rationale", ""))
	if deal_id != "":
		return str(_deal_row(deal_id).get("rationale", ""))
	return ""


func _sellable_pick(buyer: String) -> Dictionary:
	var best := {}
	var best_mult := 999.0
	for raw in PLDatabase.rows(
			"SELECT c.id AS id FROM club c WHERE c.competition_id = 'PL' AND c.stub = 0 "
			+ "AND EXISTS (SELECT 1 FROM player p WHERE p.club_id = c.id) ORDER BY c.id;"):
		var seller := str((raw as Dictionary).get("id", ""))
		if seller == buyer:
			continue
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
				+ " AND age > 21 ORDER BY ovr DESC, id;", [seller]):
			var player_id := str((row as Dictionary).get("id", ""))
			var player := _player_row(player_id)
			var contract := MarketContracts.active_of_player(player_id)
			var pot := maxi(DevelopmentView.potential(player_id,
				int(player.get("ovr", 0))), 90)
			var worth := MarketValuation.value(player, contract, DATE, pot)
			var pricing := MarketSellerPricing.evaluate(player, seller, buyer, worth, false, pot)
			if not (pricing.get("factors", []) as Array).is_empty():
				continue
			var mult := float(pricing.get("refusal_mult", 2.0))
			if mult < best_mult:
				best_mult = mult
				best = {"seller": seller, "player": player_id}
	return best


func _squad_and_budget_drift(buyer: String, target: String) -> void:
	PLDatabase.execute("UPDATE club_finance SET cash = cash - 25000000 WHERE club_id = ?;",
		[buyer])
	PLDatabase.execute("UPDATE player SET age = age + 3 WHERE club_id = ? AND id <> ?;",
		[buyer, target])
	MarketNeeds.forget(buyer)


func _zero_need_player(buyer: String) -> Dictionary:
	var profile := MarketNeeds.profile(buyer)
	var groups: Dictionary = profile.get("groups", {})
	for group in groups:
		var row: Dictionary = groups[group]
		if float(row.get("severity", 1.0)) != 0.0:
			continue
		for candidate in PLDatabase.rows(
				"SELECT p.id FROM player p JOIN club c ON c.id = p.club_id WHERE p.club_id <> ? "
				+ "AND c.competition_id = 'PL' AND p.roster = 'senior' "
				+ "AND NOT EXISTS (SELECT 1 FROM market_war w WHERE w.player_id = p.id "
				+ "AND w.state = 'open') ORDER BY p.ovr DESC, p.id;", [buyer]):
			var player_id := str(candidate.get("id", ""))
			var pos := str(_player_row(player_id).get("pos", ""))
			if MarketNeeds.group_of(pos) == str(group):
				return {"player": player_id, "group": str(group)}
	return {}



func _sp_top_club(competition_id: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT c.id FROM club c JOIN club_finance f ON f.club_id = c.id "
		+ "WHERE c.competition_id = ? AND c.stub = 0 ORDER BY f.reputation DESC, c.id "
		+ "LIMIT 1 OFFSET ?;", [competition_id, offset]).get("id", ""))


func _sp_player(player_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT id, pos, age, ovr, club_id, homegrown_club_id FROM player WHERE id = ?;",
		[player_id])


func _sp_contract(player_id: String) -> Dictionary:
	return MarketContracts.active_of_player(player_id)


func _sp_squad_ids(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
			+ " ORDER BY id;", [club_id]):
		out.append(str((row as Dictionary).get("id", "")))
	return out


func _sp_reset_reputation(competition_id: String) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = 50, in_arrears = 0 WHERE club_id IN "
		+ "(SELECT id FROM club WHERE competition_id = ?);", [competition_id])
	MarketNeeds.invalidate()


func _sp_set_rep(club_id: String, reputation: int) -> void:
	PLDatabase.execute("UPDATE club_finance SET reputation = ? WHERE club_id = ?;",
		[reputation, club_id])
	MarketNeeds.invalidate()


func _sp_set_rich(club_id: String, cash_share: float = 1.0, in_arrears: int = 0) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET cash = CAST(revenue_base * ? AS INTEGER), in_arrears = ? "
		+ "WHERE club_id = ?;", [cash_share, in_arrears, club_id])
	MarketNeeds.invalidate()


func _sp_fund(club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET cash = 900000000, wage_budget = MAX(wage_budget, 100000000), "
		+ "in_arrears = 0 WHERE club_id = ?;", [club_id])
	MarketNeeds.invalidate()


func _sp_pick(player: Dictionary, worth: int, potential: int, willing: bool = false) -> Dictionary:
	var player_id := str(player.get("id", ""))
	return {"player": player, "player_id": player_id, "seller": str(player.get("club_id", "")),
		"contract": _sp_contract(player_id), "value": worth, "potential": potential,
		"willing": willing}


func _sp_fee(out: Dictionary, buyer: String) -> int:
	var war_id := str(out.get("war", ""))
	if war_id != "":
		return int(MarketWarRecords.active_bid(war_id, buyer).get("fee", 0))
	var deal_id := str(out.get("deal", ""))
	if deal_id != "":
		return int(PLDatabase.row("SELECT fee FROM deal WHERE id = ?;", [deal_id]).get("fee", 0))
	return 0


func _sp_rationale(out: Dictionary, buyer: String) -> String:
	var war_id := str(out.get("war", ""))
	if war_id != "":
		return str(MarketWarRecords.active_bid(war_id, buyer).get("rationale", ""))
	var deal_id := str(out.get("deal", ""))
	if deal_id != "":
		return str(PLDatabase.row("SELECT rationale FROM deal WHERE id = ?;",
			[deal_id]).get("rationale", ""))
	return ""


func _build_wonderkid_seller(seller: String) -> String:
	var ids := _sp_squad_ids(seller)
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
	var ids := _sp_squad_ids(seller)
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
	var ids := _sp_squad_ids(club)
	var player := _sp_player(str(ids[0]))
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
	var player := _sp_player(target)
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
	var player := _sp_player(target)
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
	_sp_set_rich(seller, 1.0)
	MarketNeeds.invalidate()
	var player := _sp_player(target)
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
	var club := _sp_top_club("PL", 0)
	PLDatabase.execute("UPDATE club_finance SET reputation = 85 WHERE club_id = ?;", [club])
	_sp_set_rich(club, 1.0, 1)
	assert_false(MarketSellerPricing.is_wealthy_seller(club), "an in-arrears club read wealthy")
	_sp_set_rich(club, 0.10, 0)
	assert_false(MarketSellerPricing.is_wealthy_seller(club), "thin cash read wealthy")
	_sp_set_rich(club, 0.20, 0)
	assert_true(MarketSellerPricing.is_wealthy_seller(club), "a rich club read poor")
	PLDatabase.execute("UPDATE club_finance SET reputation = 60 WHERE club_id = ?;", [club])
	MarketNeeds.invalidate()
	assert_false(MarketSellerPricing.is_wealthy_seller(club), "a small club read wealthy")


func test_domestic_rivals_need_a_shared_league() -> void:
	var season = _fresh("rivals")
	_sp_reset_reputation("PL")
	_sp_set_rep("ENG-ARS1", 90)
	_sp_set_rep("ENG-TOT1", 88)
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
	_sp_reset_reputation("PL")
	_sp_set_rep("ENG-MCI1", 90)
	_sp_set_rep("ENG-CHE1", 60)
	assert_false(MarketSellerPricing.is_domestic_rival("ENG-MCI1", "ENG-CHE1"),
		"a wide reputation gap read as a rival")
	_sp_set_rep("ENG-CHE1", 80)
	assert_true(MarketSellerPricing.is_domestic_rival("ENG-MCI1", "ENG-CHE1"),
		"two top-six clubs close in reputation are not rivals")
	for club in ["ENG-MUN1", "ENG-LIV1", "ENG-EVE1", "ENG-NEW1", "ENG-ARS1", "ENG-TOT1"]:
		_sp_set_rep(str(club), 85)
	_sp_set_rep("ENG-CHE1", 84)
	assert_false(MarketSellerPricing.is_domestic_rival("ENG-MCI1", "ENG-CHE1"),
		"a club ranked outside the top six read as a domestic rival")


func test_the_buyer_agnostic_ask_ignores_a_single_rival() -> void:
	var season = _fresh("war_ask")
	var seller := _club("PL", 1)
	var target := _build_wonderkid_seller(seller)
	var buyer := _sp_top_club("PL", 0)
	_sp_reset_reputation("PL")
	_sp_set_rep(buyer, 90)
	_sp_set_rep(seller, 84)
	_sp_set_rich(seller, 1.0)
	var player := _sp_player(target)
	var contract := _sp_contract(target)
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
	var buyer := _sp_top_club("PL", 0)
	var ids := _sp_squad_ids(seller)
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
	_sp_fund(buyer)
	_sp_reset_reputation("PL")
	_sp_set_rep(buyer, 90)
	_sp_set_rep(seller, 60)
	_sp_set_rich(seller, 0.0)
	MarketNeeds.invalidate()
	var player := _sp_player(target)
	var worth := 20_000_000
	var pricing := MarketSellerPricing.evaluate(player, seller, buyer, worth, false, 86)
	assert_true((pricing.get("factors", []) as Array).has("key_star"),
		"the star lost his key star factor: %s" % str(pricing))
	assert_gte(int(pricing.get("refusal_floor", 0)), int(round(float(worth) * 1.30)),
		"the protected refusal floor fell below 1.30x worth")
	var low := MarketAi._deal(season.save, DATE, buyer, _sp_pick(player, worth, 86), 0.25,
		500_000_000, 77, MarketRationale.SQUAD_DEPTH)
	assert_eq(low, {}, "a low-need club prised a protected star away")
	var high := MarketAi._deal(season.save, DATE, buyer, _sp_pick(player, worth, 86), 1.0,
		500_000_000, 77, MarketRationale.SQUAD_DEPTH)
	assert_false(high.is_empty(), "a high-need club could not stretch for a star")
	assert_eq(_sp_fee(high, buyer), int(pricing.get("refusal_floor", 0)),
		"the stretch bid did not land on the refusal floor")


func test_the_dbg_bu3e9_stacked_factors_are_refused() -> void:
	var season = _fresh("bu3e9")
	var seller := _club("PL", 1)
	var buyer := _sp_top_club("PL", 0)
	var target := _build_wonderkid_seller(seller)
	_sp_fund(buyer)
	_sp_reset_reputation("PL")
	_sp_set_rep(buyer, 90)
	_sp_set_rep(seller, 84)
	_sp_set_rich(seller, 1.0)
	MarketNeeds.invalidate()
	var player := _sp_player(target)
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
	var out := MarketAi._deal(season.save, DATE, buyer, _sp_pick(player, worth, 99), 1.0,
		500_000_000, 77, MarketRationale.SQUAD_DEPTH)
	assert_eq(out, {}, "the AI prised the stacked wonderkid away: %s" % str(out))


func test_an_unlisted_fringe_player_refuses_below_his_ask() -> void:
	var season = _fresh("fringe_refusal")
	var seller := _club("PL", 1)
	var target := _make_fringe_squad(seller)
	PLDatabase.execute("UPDATE club_finance SET reputation = 55 WHERE club_id = ?;", [seller])
	_sp_set_rich(seller, 0.0)
	MarketNeeds.invalidate()
	var player := _sp_player(target)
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
	var buyer := _sp_top_club("PL", 0)
	var target := _make_fringe_squad(seller)
	_sp_fund(buyer)
	_sp_reset_reputation("PL")
	_sp_set_rep(buyer, 90)
	_sp_set_rep(seller, 60)
	_sp_set_rich(seller, 0.0)
	MarketNeeds.invalidate()
	var player := _sp_player(target)
	var out := MarketAi._deal(season.save, DATE, buyer, _sp_pick(player, 5_000_000, 60), 0.5,
		500_000_000, 77, MarketRationale.QUALITY_UPGRADE)
	assert_false(out.is_empty(), "the ordinary AI deal did nothing")
	var raw := _sp_rationale(out, buyer)
	assert_true(raw != "", "the deal froze no rationale")
	assert_eq(ConstraintRationale.problems(raw), [],
		"the frozen pricing block is invalid: %s" % raw)
	var snap := MarketRationale.parse(raw)
	var block: Dictionary = snap.get("pricing", {})
	assert_false(block.is_empty(), "the rationale lost its pricing block")
	for key in ["base_value", "potential_mult", "ask_mult", "refusal_floor", "factors"]:
		assert_true(block.has(key), "the pricing block lost %s" % key)
	assert_eq(int(block.get("base_value", -1)),
		MarketValuation.base_value(player, _sp_contract(target), DATE),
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
