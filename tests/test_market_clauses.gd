extends GdToolsTest


const SEED := 6460
const DATE := "2026-08-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	TestMarketFixture.open("market_clauses", SEED)
	assert_true(TestMarketFixture.ready(), "the clauses pristine was not minted")
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	pristine_ready = false
	TestMarketFixture.close()


func _fresh(name: String):
	assert_true(pristine_ready, "the clauses pristine season was never snapped")
	var season := TestSeasonMint.restore(TestMarketFixture.save_dir(), name)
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


func _club_of(player_id: String) -> String:
	return str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player_id]).get("club_id", ""))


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


func _seal(season, from: String, to: String, player: String,
		terms: Dictionary, date: String = DATE) -> Dictionary:
	var deal := _propose(season, from, to, player, terms, date)
	MarketDeals.agree(deal, date)
	return MarketDeals.seal(deal, date)


func _transfer_items(page: Dictionary) -> Dictionary:
	var wanted := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section" and str(row.get("text", "")) == "TRANSFER":
			wanted = true
			continue
		if wanted and str(row.get("k", "")) == "kv":
			var out := {}
			for item in row.get("items", []):
				var pair: Array = item
				out[str(pair[0])] = pair[1]
			return out
	return {}


func test_a_fee_at_the_clause_signs_without_seller_consent() -> void:
	var season = _fresh("Clause Meets")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := ""
	var clause := 0
	for raw in PLDatabase.rows(
			"SELECT p.id FROM player p JOIN player_contract c ON c.player_id = p.id "
			+ "WHERE p.club_id = ? AND c.club_id = ? AND c.status = 'active' "
			+ "AND c.release_clause > 0 ORDER BY p.ovr DESC LIMIT 1;", [from, from]):
		player = str((raw as Dictionary).get("id", ""))
	if player == "":
		player = _player_at(from)
	clause = MarketAttribution.release_clause(player)
	assert_gt(clause, 0, "the seeded contract carries no clause")
	var cut := _terms(player, {"fee": clause, "wage": maxi(int(_terms(player)["wage"]) - 1000, 1)})
	var done := _seal(season, from, to, player, cut)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"a fee at the clause did not sign: %s" % str(done.get("reason", "")))
	assert_eq(_club_of(player), to, "the clause move did not land")


func test_a_fee_below_the_clause_still_needs_consent() -> void:
	var season = _fresh("Clause Miss")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var cut := _terms(player, {"fee": 5_000_000,
		"wage": maxi(int(_terms(player)["wage"]) - 1000, 1)})
	var deal := _propose(season, from, to, player, cut)
	var refused := MarketDeals.agree(deal, DATE)
	assert_eq(str(refused.get("reason", "")), MarketDealRules.CONSENT,
		"a below-clause pay cut signed without consent")
	assert_eq(_club_of(player), from, "a refused deal moved the player")


func test_a_second_permanent_sale_pays_the_sell_on() -> void:
	var season = _fresh("Sell On")
	var first := _club_in("PL", 0)
	var middle := _club_in("PL", 1)
	var last := _club_in("PL", 2)
	var player := _player_at(first)
	var sold := _seal(season, first, middle, player, _terms(player, {"sell_on": 0.1}))
	assert_eq(str(sold.get("state", "")), MarketDealRecords.SIGNED, "the first sale did not sign")
	var club_cash := MarketFinance.cash(first)
	var second := _seal(season, middle, last, player, _terms(player, {"fee": 8_000_000}))
	assert_eq(str(second.get("state", "")), MarketDealRecords.SIGNED, "the second sale did not sign")
	assert_eq(MarketFinance.cash(first), club_cash + 800_000,
		"the former club did not receive the ten percent sell-on")
	var line := PLDatabase.row(
		"SELECT amount FROM club_ledger WHERE club_id = ? AND kind = 'sell_on' "
		+ "ORDER BY id DESC LIMIT 1;", [first])
	assert_eq(int(line.get("amount", 0)), 800_000, "the former club's sell-on line is wrong")


func test_the_agent_and_bonus_post_to_the_ledger() -> void:
	var season = _fresh("Agent Bonus")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var cash := MarketFinance.cash(to)
	var deal := _propose(season, from, to, player,
		_terms(player, {"fee": 2_000_000, "agent_fee": 500_000, "signing_bonus": 300_000}))
	var cost := MarketAttribution.buyer_cost(MarketDealRecords.load(deal))
	MarketDeals.agree(deal, DATE)
	var done := MarketDeals.seal(deal, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the deal did not sign")
	assert_eq(MarketFinance.cash(to), cash - cost, "the buyer did not pay the full deal cost")
	var agent := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ? AND kind = 'agent' AND deal_id = ?;",
		[to, deal])
	assert_gte(int(agent.get("n", 0)), 2, "the ledger has no agent line and no bonus line on the deal")


func test_solidarity_spreads_five_percent_over_the_youth_spells() -> void:
	var season = _fresh("Solidarity")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var birth := str(PLDatabase.row("SELECT date_of_birth FROM player WHERE id = ?;",
		[player]).get("date_of_birth", ""))
	assert_true(birth != "", "the seeded player has no date of birth")
	PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [player])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'spell', ?, ?);",
		[player, from, _aged(birth, 13), _aged(birth, 17)])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'spell', ?, ?);",
		[player, to, _aged(birth, 17), _aged(birth, 21)])
	var shares := MarketAttribution.solidarity_shares(player, 10_000_000)
	assert_eq(shares.size(), 2, "the two eligible spells did not split the solidarity")
	var total := 0
	for row in shares:
		total += int((row as Dictionary).get("amount", 0))
	assert_eq(total, 500_000, "the shares do not sum to five percent of the fee")
	var done := _seal(season, from, to, player, _terms(player, {"fee": 10_000_000}))
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the deal did not sign")
	var paid := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'solidarity';")
	assert_gte(int(paid.get("n", 0)), 2, "the solidarity did not post both shares")


func test_training_compensation_is_charged_on_a_first_professional_move() -> void:
	var season = _fresh("Training")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	PLDatabase.execute("UPDATE player SET age = 18 WHERE id = ?;", [player])
	var birth := str(PLDatabase.row("SELECT date_of_birth FROM player WHERE id = ?;",
		[player]).get("date_of_birth", ""))
	var home := str(PLDatabase.row("SELECT homegrown_club_id FROM player WHERE id = ?;",
		[player]).get("homegrown_club_id", ""))
	assert_true(home != "", "the seeded player has no homegrown club")
	PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [player])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'spell', ?, ?);",
		[player, from, _aged(birth, 13), _aged(birth, 16)])
	if home == to:
		return
	var due := MarketAttribution.training_due(player, to, 4_000_000)
	assert_false(due.is_empty(), "a first professional move owed no training fee")
	var done := _seal(season, from, to, player, _terms(player, {"fee": 4_000_000}))
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the first move did not sign")
	assert_true(MarketAttribution.training_due(player, to, 4_000_000).is_empty(),
		"a second move was still charged training compensation")
	var line := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'training' AND club_id = ?;", [home])
	assert_gte(int(line.get("n", 0)), 1, "the homegrown club received no training fee")


func test_a_seeded_player_has_a_homegrown_club_and_no_invented_spells() -> void:
	var season = _fresh("Bootstrap Fiction")
	var rows := PLDatabase.rows(
		"SELECT id, club_id, homegrown_club_id FROM player ORDER BY club_id, id LIMIT 40;")
	for row in rows:
		assert_eq(str(row.get("homegrown_club_id", "")), str(row.get("club_id", "")),
			"a seeded player's homegrown club is not his seed club")
	var spells := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_history WHERE kind = 'spell';")
	assert_eq(int(spells.get("n", 0)), 0, "the seed invented career spells")


func test_the_inspector_itemises_fee_agent_bonus_sell_on_and_solidarity() -> void:
	var season = _fresh("Inspector")
	var first := _club_in("PL", 0)
	var middle := _club_in("PL", 1)
	var last := _club_in("PL", 2)
	var youth := _club_in("PL", 5)
	var player := _player_at(first)
	var birth := str(PLDatabase.row("SELECT date_of_birth FROM player WHERE id = ?;",
		[player]).get("date_of_birth", ""))
	PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [player])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'spell', ?, ?);",
		[player, youth, _aged(birth, 13), _aged(birth, 17)])
	var sold := _seal(season, first, middle, player,
		_terms(player, {"fee": 2_000_000, "sell_on": 0.1}))
	assert_eq(str(sold.get("state", "")), MarketDealRecords.SIGNED, "the first sale did not sign")
	var second := _seal(season, middle, last, player,
		_terms(player, {"fee": 8_000_000, "agent_fee": 150_000, "signing_bonus": 100_000}))
	assert_eq(str(second.get("state", "")), MarketDealRecords.SIGNED, "the second sale did not sign")
	var second_id := str(second.get("deal", ""))
	var extras := MarketAttribution.extras(MarketDealRecords.load(second_id))
	assert_false((extras.get("sell_on", {}) as Dictionary).is_empty(), "the extras lost the sell-on")
	assert_false((extras.get("solidarity", []) as Array).is_empty(), "the extras lost the solidarity")
	var items := _transfer_items(WikiPlayer.page(player))
	assert_eq(str(items.get("FEE", "")), MarketCurrency.format(8_000_000), "the page lost the fee")
	assert_eq(str(items.get("AGENT", "")), MarketCurrency.format(150_000), "the page lost the agent")
	assert_eq(str(items.get("BONUS", "")), MarketCurrency.format(100_000), "the page lost the bonus")
	var sell_line := str(items.get("SELL-ON", ""))
	assert_true(sell_line.contains("800K"), "the page lost the sell-on share: %s" % sell_line)
	assert_true(sell_line.contains("10%"), "the page lost the sell-on rate: %s" % sell_line)
	var total := 0
	for row in extras.get("solidarity", []):
		total += int((row as Dictionary).get("amount", 0))
	assert_eq(str(items.get("SOLIDARITY", "")), MarketCurrency.format(total),
		"the page lost the solidarity")
	var future_player := _player_at(_club_in("PL", 6))
	_propose(season, _club_in("PL", 6), _club_in("PL", 7), future_player,
		_terms(future_player, {"fee": 3_000_000, "sell_on": 0.25}))
	var future := _transfer_items(WikiPlayer.page(future_player))
	assert_true(str(future.get("SELL-ON", "")).contains("ON NEXT SALE"),
		"the page lost the future sell-on term: %s" % str(future.get("SELL-ON", "")))


func _aged(birth: String, years: int) -> String:
	return CalendarArithmetic.add_years(birth, years)


func test_the_clauses_verb_runs_without_the_deal_engine_loaded() -> void:
	var verb: Script = load("res://tools/market_sim/clauses.gd")
	var out: Dictionary = verb.run({"seed": "7046", "fee": "40m", "clause": "35m",
		"sell-on": "10", "solidarity": "1"})
	assert_true(bool(out.get("ok", false)), "the clauses verb did not settle: %s" % str(out))
	assert_true(bool(out.get("clause_met", false)), "a fee at the clause did not count")
	assert_eq(int(out.get("buyer_cost", 0)) >= int(out.get("fee", 0)), true,
		"the buyer cost is below the fee")
	assert_false((out.get("sell_on", {}) as Dictionary).is_empty(), "the verb lost the sell-on")
	assert_false((out.get("solidarity", []) as Array).is_empty(), "the verb lost the solidarity")


func test_the_attribution_edge_cases() -> void:
	var season = _fresh("Attribution Edges")
	assert_eq(MarketAttribution.release_clause(""), 0, "an empty player has a clause")
	assert_false(MarketAttribution.clause_met("", 1), "an empty player met a clause")
	assert_true((MarketAttribution.extras({}).get("sell_on", {}) as Dictionary).is_empty(),
		"an empty deal paid a sell-on")
	assert_true(MarketAttribution.solidarity_shares("", 1_000_000).is_empty(),
		"an empty player earned solidarity")
	assert_true(MarketAttribution.solidarity_shares("nobody", 1_000_000).is_empty(),
		"an unknown player earned solidarity")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	assert_true(MarketAttribution.training_due("", "", 1_000_000).is_empty(),
		"an empty player owed training")
	assert_true(MarketAttribution.training_due(player, to, 0).is_empty(),
		"a free move owed training")
	MarketAttribution.apply({}, DATE)
	var cash_from := MarketFinance.cash(from)
	var fee := 6_000_000
	var done := _seal(season, from, to, player, _terms(player, {"fee": fee, "sell_on": 0.0}))
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the no-sell-on deal did not sign")
	assert_eq(MarketFinance.cash(from), cash_from + fee, "a zero sell-on cost the seller the fee")
	PLDatabase.execute("UPDATE player SET date_of_birth = '' WHERE id = ?;", [player])
	assert_true(MarketAttribution.solidarity_shares(player, 1_000_000).is_empty(),
		"a player with no birth date earned solidarity")


func _rule_club(code: String) -> Dictionary:
	return {"id": "test-%s" % code, "competition_id": "", "country": code}


func _rule_player(id: String, age: int, ovr: int, pos: String = "ST") -> Dictionary:
	return {"id": id, "pos": pos, "role": pos, "ovr": ovr, "age": age}


func test_the_clause_rule_price_is_deterministic_and_bounded() -> void:
	var start := DATE
	var end := "2029-08-19"
	var player := _rule_player("band-1", 25, 80)
	var valuation := MarketValuation.value(player, {"end_date": end}, start, 80)
	assert_gt(valuation, 0, "the band fixture has no creation valuation")
	var club := _rule_club("ESP")
	var clause := MarketClauses.price(player, club, start, end, SEED, 80)
	assert_eq(clause, MarketClauses.price(player, club, start, end, SEED, 80),
		"the rule price is not reproducible")
	assert_eq(MarketClauses.price(player, club, start, end, SEED), clause,
		"an omitted potential did not fall back to the overall")
	assert_gt(clause, 0, "a mandatory association got no clause")
	assert_eq(clause % MarketClauses.step_for(clause), 0,
		"the clause is not rounded to a configured step")
	var ask := MarketClauses.ask_multiple()
	var ceiling := MarketClauses.max_multiple()
	var step := MarketClauses.step_for(clause)
	assert_true(float(clause) >= float(valuation) * ask,
		"the clause fell below the ask multiple")
	assert_true(float(clause) <= float(valuation) * ceiling + float(step),
		"the clause exceeded the ceiling multiple plus rounding")
	var minimum := int(ceil(float(valuation) * ask / float(step))) * step
	assert_true(clause >= minimum, "the clause fell below the 1.5x clamp")
	var low := _rule_player("floor-1", 40, 1, "GK")
	assert_true(MarketClauses.price(low, club, start, end, SEED, 1)
		>= MarketClauses.floor_value(), "the floor was not applied")
	assert_eq(MarketClauses.price(player, _rule_club("FRA"), start, end, SEED, 80), 0,
		"a prohibited association got a clause")
	var yes := ""
	var no := ""
	for i in range(400):
		var pid := "opt-%d" % i
		if MarketClauses.holds(SEED, pid, start, "ENG"):
			if yes == "":
				yes = pid
		elif no == "":
			no = pid
		if yes != "" and no != "":
			break
	assert_true(yes != "" and no != "", "the optional roll fixture found no both outcomes")
	assert_gt(MarketClauses.price(_rule_player(yes, 25, 75), _rule_club("ENG"),
		start, end, SEED, 75), 0, "an eligible optional roll got no clause")
	assert_eq(MarketClauses.price(_rule_player(no, 25, 75), _rule_club("ENG"),
		start, end, SEED, 75), 0, "an ineligible optional roll got a clause")


func test_the_clause_rule_prospect_bonus_boundaries_and_potential_order() -> void:
	var start := DATE
	var end := "2029-08-19"
	var club := _rule_club("ESP")
	var base_player := _rule_player("prospect-1", 21, 82)
	var base := MarketClauses.price(base_player, club, start, end, SEED, 82)
	var prospect := MarketClauses.price(base_player, club, start, end, SEED, 86)
	assert_gt(prospect, base, "an eligible U21 prospect got no premium")
	var gap_player := _rule_player("prospect-1", 21, 82)
	var gap := MarketClauses.price(gap_player, club, start, end, SEED, 85)
	assert_gt(gap, base, "a three-point gap lost its creation valuation premium")
	assert_true(float(gap) <= float(MarketValuation.value(gap_player, {"end_date": end}, start, 85))
		* MarketClauses.max_multiple() + float(MarketClauses.step_for(gap)),
		"a three-point potential gap wrongly earned the prospect bonus")
	var older := _rule_player("prospect-1", 22, 82)
	var older_pot := MarketClauses.price(older, club, start, end, SEED, 86)
	assert_gt(older_pot, MarketClauses.price(older, club, start, end, SEED, 82),
		"an older player lost the creation valuation premium")
	assert_true(float(older_pot) <= float(MarketValuation.value(older, {"end_date": end}, start, 86))
		* MarketClauses.max_multiple() + float(MarketClauses.step_for(older_pot)),
		"an older player wrongly earned the prospect bonus")
	var unborn := _rule_player("prospect-1", 0, 82)
	assert_eq(MarketClauses.price(unborn, club, start, end, SEED, 86),
		MarketClauses.price(unborn, club, start, end, SEED, 82),
		"a zero-age player wrongly earned the prospect bonus")
	var valuation := MarketValuation.value(base_player, {"end_date": end}, start, 86)
	var cap := MarketClauses.prospect_cap()
	var step := MarketClauses.step_for(prospect)
	assert_true(float(prospect) <= float(valuation) * cap + float(step),
		"the prospect price exceeded the cap plus rounding")
	assert_eq(MarketClauses.resolve_potential(70, 86, {"potential": 80}), 86,
		"development potential did not win")
	assert_eq(MarketClauses.resolve_potential(70, 0, {"potential": 80}), 80,
		"extras potential did not win next")
	assert_eq(MarketClauses.resolve_potential(70, 0, '{"potential": 77}'), 77,
		"a JSON extras potential was not parsed")
	assert_eq(MarketClauses.resolve_potential(70, 0, {"potential": 0}), 70,
		"the player overall did not fall back")
	assert_eq(MarketClauses.resolve_potential(70, 0, "not-json"), 70,
		"bad extras JSON did not fall back to the overall")
	assert_eq(MarketClauses.resolve_potential(70, 0, '{"potential": '), 70,
		"malformed brace extras JSON did not fall back to the overall")


func test_a_prohibited_overlap_beats_a_misconfigured_mandatory_list() -> void:
	var old_mandatory := MarketClauses.mandatory_associations()
	var old_prohibited := MarketClauses.prohibited_associations()
	MarketClauses.override_associations(old_mandatory + ["FRA"], old_prohibited)
	var clause_value := MarketClauses.price(_rule_player("overlap", 25, 75),
		_rule_club("FRA"), DATE, "2029-08-19", 1, 75)
	MarketClauses.override_associations(old_mandatory, old_prohibited)
	assert_eq(clause_value, 0, "a prohibited association did not win the overlap")


func _rule_contract_query(club_filter: String, clause_filter: String, extra_bind: Array,
		extra_params: Array) -> Dictionary:
	var sql := "SELECT c.player_id, c.club_id, c.start_date, c.end_date, c.release_clause, "
	sql += "c.wage, p.pos, p.role, p.ovr, p.age, p.extras, "
	sql += "COALESCE(d.potential, 0) AS dev_potential, "
	sql += "COALESCE(cl.competition_id, '') AS competition_id, COALESCE(cl.country, '') AS country "
	sql += "FROM player_contract c JOIN player p ON p.id = c.player_id "
	sql += "LEFT JOIN club cl ON cl.id = c.club_id "
	sql += "LEFT JOIN player_development d ON d.player_id = p.id "
	sql += "WHERE c.status = 'active' AND c.rowid > ? " + club_filter + " " + clause_filter + " "
	sql += "ORDER BY c.player_id LIMIT 1;"
	var binds: Array = extra_bind.duplicate()
	binds.append_array(extra_params)
	return PLDatabase.row(sql, binds)


func _rule_stored_price(row: Dictionary, seed: int) -> int:
	var ovr := int(row.get("ovr", 0))
	var facts := {"id": str(row.get("player_id", "")),
		"pos": str(row.get("pos", row.get("role", ""))),
		"role": str(row.get("role", "")), "ovr": ovr, "age": int(row.get("age", 0))}
	var potential := MarketClauses.resolve_potential(ovr, int(row.get("dev_potential", 0)),
		row.get("extras", null))
	var club := {"competition_id": str(row.get("competition_id", "")),
		"country": str(row.get("country", ""))}
	return MarketClauses.price(facts, club, str(row.get("start_date", "")),
		str(row.get("end_date", "")), seed, potential)


func test_bootstrap_contracts_follow_the_clause_rule() -> void:
	_fresh("Rule Bootstrap")
	var marker := MarketClauses.marker()
	assert_true(marker >= 0, "the new save has no clause rule marker")
	var seed := MarketClauses.db_seed()
	var max_age := MarketClauses.prospect_max_age()
	var mandatory_club := PLDatabase.row(
		"SELECT id, competition_id, country FROM club WHERE country IN ('ESP', 'POR', 'BRA') "
		+ "AND id IN (SELECT club_id FROM player_contract) ORDER BY id LIMIT 1;")
	assert_false(mandatory_club.is_empty(), "the world has no mandatory association club")
	var mandatory := _rule_contract_query("AND c.club_id = ?",
		"AND c.release_clause > 0 AND p.age > ?",
		[marker, str(mandatory_club.get("id", ""))], [max_age])
	assert_false(mandatory.is_empty(), "no mandatory association contract carried a clause")
	assert_gt(int(mandatory.get("release_clause", 0)), 0, "a mandatory contract has no clause")
	assert_eq(int(mandatory.get("release_clause", 0)), _rule_stored_price(mandatory, seed),
		"the bootstrap mandatory clause drifted")
	var prohibited_club := PLDatabase.row(
		"SELECT id, competition_id, country FROM club WHERE country = 'FRA' "
		+ "AND id IN (SELECT club_id FROM player_contract) ORDER BY id LIMIT 1;")
	assert_false(prohibited_club.is_empty(), "the world has no prohibited association club")
	var prohibited := _rule_contract_query("AND c.club_id = ?", "",
		[marker, str(prohibited_club.get("id", ""))], [])
	assert_false(prohibited.is_empty(), "no prohibited association contract exists")
	assert_eq(int(prohibited.get("release_clause", -1)), 0,
		"a prohibited association contract carries a clause")
	var optional_club := PLDatabase.row(
		"SELECT id, competition_id, country FROM club WHERE country = 'ENG' "
		+ "AND id IN (SELECT club_id FROM player_contract) ORDER BY id LIMIT 1;")
	assert_false(optional_club.is_empty(), "the world has no optional association club")
	var optional := _rule_contract_query("AND c.club_id = ?",
		"AND c.release_clause > 0 AND p.age > ?",
		[marker, str(optional_club.get("id", ""))], [max_age])
	assert_false(optional.is_empty(), "no optional association contract carried a clause")
	assert_eq(int(optional.get("release_clause", 0)), _rule_stored_price(optional, seed),
		"the bootstrap optional clause drifted")


func test_renewal_records_the_clause_rule_price() -> void:
	var season = _fresh("Rule Renewal")
	var club := _club_in("PL", 0)
	var player := _player_at(club)
	PLDatabase.execute(
		"UPDATE player_contract SET end_date = ?, option_years = 0, declined = 0 "
		+ "WHERE player_id = ? AND status = 'active';",
		["2026-08-01", player])
	var reviewed: Dictionary = MarketContractReview.run(season.save, 0, DATE)
	assert_gt(int(reviewed.get("renewed", 0)), 0, "the review renewed no contract")
	var row := _rule_contract_query("AND c.player_id = ?", "",
		[0, player], [])
	assert_eq(str(row.get("start_date", "")), DATE, "the renewal did not start on the review day")
	assert_eq(int(row.get("release_clause", -1)),
		_rule_stored_price(row, int(str(season.save.meta.get("seed", "0")))),
		"the renewal clause drifted")


func test_academy_promotion_records_the_clause_rule_price() -> void:
	var season = _fresh("Rule Academy")
	var found := ""
	var academy := PLDatabase.rows(
		"SELECT id FROM player WHERE roster = 'academy' AND club_id <> '' ORDER BY id LIMIT 1;")
	if not academy.is_empty():
		found = str((academy[0] as Dictionary).get("id", ""))
	assert_true(found != "", "the fixture has no academy player")
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;", [found])
	var out := AcademyPromotion.promote(found, DATE, "god")
	assert_true(bool(out.get("ok", false)), "the academy promotion did not run")
	var row := _rule_contract_query("AND c.player_id = ?", "", [0, found], [])
	assert_eq(str(row.get("start_date", "")), DATE, "the promotion wrote no active contract")
	assert_eq(int(row.get("release_clause", -1)),
		_rule_stored_price(row, int(str(season.save.meta.get("seed", "0")))),
		"the academy promotion clause drifted")


func test_custom_club_staff_settle_records_the_clause_rule_price() -> void:
	var season = _fresh("Rule Settle")
	var club := _club_in("PL", 0)
	var plan: Array = [{"slot_id": club,
		"finances": {"cash": 1000000, "reputation": 500, "revenue_base": 1000000,
			"wage_budget": 50000000}}]
	assert_true(CustomClubStaff.settle(season.save, plan), "the settle step failed")
	var seed := int(str(season.save.meta.get("seed", "0")))
	var rows := PLDatabase.rows(
		"SELECT c.player_id, c.club_id, c.start_date, c.end_date, c.release_clause, "
		+ "p.pos, p.role, p.ovr, p.age, p.extras, COALESCE(d.potential, 0) AS dev_potential, "
		+ "COALESCE(cl.competition_id, '') AS competition_id, COALESCE(cl.country, '') AS country "
		+ "FROM player_contract c JOIN player p ON p.id = c.player_id "
		+ "LEFT JOIN club cl ON cl.id = c.club_id "
		+ "LEFT JOIN player_development d ON d.player_id = p.id "
		+ "WHERE c.club_id = ? AND c.status = 'active' ORDER BY c.player_id LIMIT 8;", [club])
	assert_gt(rows.size(), 0, "the club has no active contracts")
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(int(row.get("release_clause", -1)), _rule_stored_price(row, seed),
			"the settle clause drifted for %s" % str(row.get("player_id", "")))


func test_deal_commit_records_the_clause_rule_price() -> void:
	var season = _fresh("Rule Deal")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var done := _seal(season, from, to, player, _terms(player, {"fee": 5_000_000}))
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the rule deal did not sign: %s" % str(done.get("reason", "")))
	var row := _rule_contract_query("AND c.player_id = ?", "",
		[0, player], [])
	assert_eq(str(row.get("start_date", "")), DATE, "the deal wrote no contract on the day")
	assert_eq(int(row.get("release_clause", -1)),
		_rule_stored_price(row, int(str(season.save.meta.get("seed", "0")))),
		"the deal contract clause drifted")


func test_loading_never_writes_the_marker_and_new_writes_exempt_legacy_rows() -> void:
	var season = _fresh("Rule Legacy")
	var legacy_player := _player_at(_club_in("PL", 0))
	var row := PLDatabase.row(
		"SELECT rowid AS ord FROM player_contract WHERE player_id = ? AND status = 'active';",
		[legacy_player])
	assert_false(row.is_empty(), "the legacy player has no active contract")
	var legacy_ord := int(row.get("ord", 0))
	PLDatabase.execute("UPDATE player_contract SET release_clause = 12345 WHERE rowid = ?;",
		[legacy_ord])
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [MarketClauses.MARKER_KEY])
	var low := MarketClauses.top_rowid()
	season.save.reload()
	assert_eq(MarketClauses.marker(), -1, "loading wrote the clause rule marker")
	assert_eq(ConstraintClause._stored({}).size(), 0,
		"an unarmed save reported stored clause breaches")
	assert_eq(int(PLDatabase.row(
		"SELECT release_clause FROM player_contract WHERE rowid = ?;", [legacy_ord]
		).get("release_clause", 0)), 12345, "loading changed a legacy clause")
	var from := _club_in("PL", 2)
	var to := _club_in("PL", 3)
	var player := _player_at(from)
	var done := _seal(season, from, to, player, _terms(player, {"fee": 5_000_000}))
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the new-rule deal did not sign: %s" % str(done.get("reason", "")))
	assert_eq(MarketClauses.marker(), low, "the first new write armed the marker wrongly")
	assert_eq(int(PLDatabase.row(
		"SELECT release_clause FROM player_contract WHERE rowid = ?;", [legacy_ord]
		).get("release_clause", 0)), 12345, "a new-rule write changed a legacy clause")
	var fresh_row := _rule_contract_query("AND c.player_id = ?", "", [0, player], [])
	assert_eq(int(fresh_row.get("release_clause", -1)),
		_rule_stored_price(fresh_row, int(str(season.save.meta.get("seed", "0")))),
		"the new-rule contract clause drifted")
	for item in ConstraintClause._stored({}):
		assert_ne(str((item as Dictionary).get("id", "")), "C-CLAUSE-03",
			"the legacy exemption reported %s" % str(item))


func test_the_marker_helpers_guard_a_missing_save() -> void:
	var season = _fresh("Rule Markers")
	assert_not_null(season, "the marker season did not restore")
	assert_false(MarketClauses.set_marker(null, 5), "a null save accepted a clause marker")
	var prior := LeagueSave.current
	LeagueSave.current = null
	assert_eq(MarketClauses.seed_value(), MarketClauses.db_seed(),
		"the seed did not fall back to the database")
	assert_true(MarketClauses._put_marker("clause_probe", 7, null),
		"the database fallback marker was not written")
	LeagueSave.current = prior
	assert_eq(int(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'clause_probe';").get("value", 0)), 7,
		"the database fallback marker stored the wrong value")


func test_clause_check_reads_a_contract_starting_after_the_bid() -> void:
	var season = _fresh("Clause Future Start")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var contract := MarketDealRecords.active_contract(player)
	var clause := int(contract.get("release_clause", 0))
	if clause <= 0:
		clause = 1_000_000
		PLDatabase.execute("UPDATE player_contract SET release_clause = ? "
			+ "WHERE player_id = ? AND status = 'active';", [clause, player])
	PLDatabase.execute("UPDATE player_contract SET start_date = '2026-08-15' "
		+ "WHERE player_id = ? AND status = 'active';", [player])
	var terms := _terms(player, {"fee": clause})
	terms["kind"] = MarketDeals.PERMANENT
	terms["clause_met"] = 1 if MarketAttribution.clause_met(player, clause) else 0
	terms["rationale"] = MarketRationale.build(MarketRationale.SQUAD_DEPTH, to, player,
		"2026-08-01", clause, maxi(int(terms["wage"]), 5000))
	var opened := MarketWars.open(season.save, to, player, terms, "2026-08-01")
	assert_true(str(opened.get("war", "")) != "", "the future dated clause war did not open")
	var breaches := ConstraintClause._met()
	assert_eq(breaches, [], "a future dated contract history lost its clause: %s"
		% JSON.stringify(breaches))
	assert_eq(season == null, false, "the season was not restored")
