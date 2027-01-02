extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_constraints_590")
var CACHE_DIR := TestScratch.dir("cache_market_constraints_590")
const SEED := 6590
const DATE := "2026-08-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestMarketFixture.create("_constraints_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the constraints pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	assert_true(pristine_ready, "the constraints pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketSandbox.fund_wage_room()
	return season


func _club(offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1 OFFSET ?;",
		[offset]).get("id", ""))


func _sign(season, fee: int = 10000001, years: int = 3) -> String:
	var from := _club(0)
	var to := _club(1)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [from]).get("id", ""))
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var terms := {"fee": fee, "wage": maxi(wage, 5000), "years": years, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var opened_deal := MarketDeals.propose(season.save, from, to, player, terms, DATE)
	var deal_id := str(opened_deal.get("deal", ""))
	if deal_id == "":
		return ""
	var agreed := MarketDeals.agree(deal_id, DATE, {})
	if str(agreed.get("state", "")) == MarketDealRecords.CLEARANCE_PENDING:
		MarketDeals.resolve_clearance(deal_id, str(agreed.get("clears_on", DATE)),
			{"clearance": "pass", "defer": true})
	MarketDeals.seal(deal_id, DATE, {"allow_all_list": true})
	return deal_id


func _propose(season, from: String, to: String, player: String,
		terms: Dictionary) -> String:
	var out := MarketDeals.propose(season.save, from, to, player, terms, DATE)
	return str(out.get("deal", ""))


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_corpus_matches_the_registry() -> void:
	var text := FileAccess.get_file_as_string("res://data/market_plants.json")
	assert_true(text != "", "the plant corpus did not load")
	var doc: Dictionary = JSON.parse_string(text)
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_constraints.json"))
	var known: Array = []
	var deferred: Array = []
	var model_ahead: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
		var tiers: Array = entry.get("tiers", [])
		if tiers.is_empty():
			deferred.append(str(entry.get("id", "")))
		elif tiers.has("C") and not tiers.has("A") and entry.get("deferred") is Dictionary:
			model_ahead.append(str(entry.get("id", "")))
	var names: Array = []
	var problems: Array = []
	for spec in doc.get("plants", []):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		var expected: Array = spec.get("expected", [])
		if expected.is_empty():
			problems.append("%s: no expected id" % name)
		for raw_id in expected:
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
			if deferred.has(str(raw_id)):
				problems.append("%s: %s is deferred" % [name, str(raw_id)])
		if not MarketConstraints.SCOPES.has(MarketPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))
	assert_eq(MarketPlants.names().size(), names.size(), "the loader read a different corpus")
	var unreachable: Array = []
	for spec in doc.get("plants", []):
		var owned := _scope_ids(MarketPlants.scope(spec))
		for raw_id in spec.get("expected", []):
			if model_ahead.has(str(raw_id)):
				continue
			if not owned.has(str(raw_id)):
				unreachable.append("%s: %s at scope %s" % [str(spec.get("name", "")),
					str(raw_id), MarketPlants.scope(spec)])
	assert_true(unreachable.is_empty(),
		"a plant names an id its scope does not check: %s" % str(unreachable))


func _scope_ids(scope: String) -> Array:
	var out: Array = []
	for family in MarketConstraints.FAMILIES.get(scope, []):
		for raw_id in family.ids():
			if not out.has(str(raw_id)):
				out.append(str(raw_id))
	return out


func test_an_unknown_plant_fails_closed() -> void:
	assert_false(MarketPlants.has("ghost_plant"), "the corpus holds an unknown name")
	var oracle := MarketSandbox.run("constraints", {"plant": "ghost_plant", "seed": "7591"})
	assert_false(bool(oracle.get("ok", true)), "the oracle passed an unknown plant")
	assert_eq(str(oracle.get("reason", "")), "unknown_plant",
		"the oracle named another reason")
	var fuzz := MarketSandbox.run("fuzz", {"plant": "ghost_plant", "deals": "1", "days": "1"})
	assert_eq(str(fuzz.get("reason", "")), "unknown_plant", "the fuzz verb did not fail closed")


func test_a_control_plant_is_not_mistaken_for_a_catch() -> void:
	var controls: Array = []
	for spec in MarketPlants.all():
		if MarketPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	var name := str(controls[0])
	var result := MarketSandbox.run("constraints", {"plant": name, "seed": "7591"})
	assert_true(bool(result.get("ok", false)),
		"the control plant reported a catch: %s" % str(result.get("reason", "")))
	assert_false(bool(result.get("caught", true)), "a touching-only plant reported its id")
	assert_eq(str(result.get("expected", "")), str(MarketPlants.expected(
		MarketPlants.plant(name))[0]), "the control lost its expected id")


func test_a_plant_applied_to_a_dirty_save_reports_dirty_save() -> void:
	var season = _fresh("dirty_plant")
	assert_true(_sign(season) != "", "the dirty plant deal was not signed")
	var verb: Script = load("res://tools/market_sim/constraints.gd")
	PLDatabase.execute("UPDATE club_finance SET cash = -1 WHERE club_id = "
		+ "(SELECT club_id FROM club_finance ORDER BY club_id LIMIT 1);")
	var expected := MarketConstraints.scan("boot")
	assert_true(_ids(expected).has("C-BOOT-01"), "the save was not dirty before the plant")
	var out: Dictionary = verb.call("_planted", "boot", "boot_red_cash", "", {"ok": true})
	assert_false(bool(out.get("ok", true)), "a dirty save passed the plant")
	assert_eq(str(out.get("reason", "")), "dirty_save", "the dirty save named another reason")


func test_registry_matches_the_oracle() -> void:
	var counts := MarketConstraints.registry_counts()
	assert_eq(int(counts["total"]), 93, "the registry should hold 93 predicates")
	assert_eq(int(counts["checked"]), 93, "every predicate carries a live oracle tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is model-ahead")
	assert_eq(MarketConstraints.checked_ids().size(), 93, "every live predicate needs a family")
	var missing: Array = []
	for raw_id in MarketConstraints.checked_ids():
		if MarketConstraints.DEFERRED.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "families defer %s" % str(missing))
	var text := FileAccess.get_file_as_string("res://data/market_constraints.json")
	var registry: Dictionary = JSON.parse_string(text)
	var deferred: Array = []
	for entry in registry.get("predicates", []):
		if (entry.get("tiers", []) as Array).is_empty():
			deferred.append(str(entry.get("id", "")))
	deferred.sort()
	var listed := MarketConstraints.DEFERRED.duplicate()
	listed.sort()
	assert_eq(listed, deferred, "the oracle's deferred set must equal the registry's")


func test_clean_world_month_and_boot_are_green() -> void:
	var season = _fresh("clean")
	var deal_id := _sign(season)
	assert_true(deal_id != "", "the clean deal was not signed")
	assert_true(bool(MarketConstraints.scan("deal", deal_id).get("ok", false)),
		"the deal scope reported a breach")
	assert_true(bool(MarketConstraints.scan("world", deal_id).get("ok", false)),
		"the world scope reported a breach")
	assert_true(bool(MarketConstraints.after_month().get("ok", false)),
		"the month scope reported a breach")
	assert_true(bool(MarketConstraints.scan("boot").get("ok", false)),
		"the bootstrap scope reported a breach")
	MarketConstraints.arm_rollback()
	assert_true(bool(MarketConstraints.after_rollback().get("ok", false)),
		"an untouched rollback reported a breach")


func test_the_wage_plant_catches_a_missed_refusal() -> void:
	var season = _fresh("wage_plant")
	assert_true(_sign(season) != "", "the wage probe deal was not signed")
	var plant := MarketSandbox.transcript("constraints", {"plant": "wage_over_budget",
		"seed": "7591"})
	var refused := MarketSandbox.run("constraints", {"plant": "wage_over_budget", "seed": "7591"})
	assert_true(bool(refused.get("ok", false)), "the wage plant was missed")
	assert_eq(str(refused.get("expected", "")), "C-WAGE-01", "the plant named another id")
	assert_eq(plant, MarketSandbox.transcript("constraints", {"plant": "wage_over_budget",
		"seed": "7591"}), "the wage plant is not deterministic")


func test_a_completed_league_pays_one_named_place_and_scans_green() -> void:
	var season = _fresh("prize_place")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, season.save.season_index())
	var clubs := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_table WHERE competition_id = 'PL';").get("n", 0))
	var paid := int(PLDatabase.row(
		"SELECT COUNT(DISTINCT counterparty) AS n FROM club_ledger WHERE kind = ? "
		+ "AND counterparty LIKE 'PL:%';", [MarketFinance.KIND_PRIZE]).get("n", 0))
	assert_eq(paid, clubs, "the league paid %d of its %d places" % [paid, clubs])
	var report := MarketConstraints.scan("world")
	assert_true(bool(report.get("ok", false)),
		"a clean paid league reported %s" % JSON.stringify(report.get("breaches")))


func test_the_missing_prize_plant_is_caught() -> void:
	var result := MarketSandbox.run("constraints", {"plant": "missing_prize", "seed": "7591"})
	assert_true(bool(result.get("ok", false)), "the missing prize plant was missed")
	assert_eq(str(result.get("expected", "")), "C-PRIZE-01", "the plant named another id")
	assert_eq(MarketSandbox.transcript("constraints", {"plant": "missing_prize", "seed": "7591"}),
		MarketSandbox.transcript("constraints", {"plant": "missing_prize", "seed": "7591"}),
		"the missing prize plant is not deterministic")


func test_the_tv_twin_plant_is_caught() -> void:
	var result := MarketSandbox.run("constraints", {"plant": "tv_twin", "seed": "7591"})
	assert_true(bool(result.get("ok", false)), "the TV twin plant was missed")
	assert_eq(str(result.get("expected", "")), "C-PRIZE-02", "the plant named another id")


func test_the_fast_plants_are_caught() -> void:
	for name in ["fast_marker_corrupt", "fast_contract_wrong_club", "fast_contract_missing",
			"fast_contract_duplicate_active"]:
		var result := MarketSandbox.run("constraints", {"plant": name, "seed": "7591"})
		assert_true(bool(result.get("ok", false)), "%s was missed" % str(name))
		assert_eq(str(result.get("expected", "")), "C-FAST-01",
			"%s named another id" % str(name))


func test_a_duplicate_prize_crown_is_reported() -> void:
	var season = _fresh("prize_dup")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, season.save.season_index())
	var clean := MarketConstraints.scan("world")
	assert_true(bool(clean.get("ok", false)),
		"the paid league reported %s" % JSON.stringify(clean.get("breaches")))
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) SELECT season_index, date, club_id, kind, amount, counterparty "
		+ "FROM club_ledger WHERE kind = ? AND counterparty LIKE 'PL:%' LIMIT 1;",
		[MarketFinance.KIND_PRIZE])
	var after := MarketConstraints.scan("world")
	assert_true(_ids(after).has("C-PRIZE-02"), "a doubled crown was not reported")


func test_a_tv_twin_line_is_reported() -> void:
	var season = _fresh("prize_twin")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, season.save.season_index())
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) SELECT season_index, date, club_id, 'commercial', amount, 'tv:PL' "
		+ "FROM club_ledger WHERE kind = ? LIMIT 1;", [MarketFinance.KIND_PRIZE])
	var after := MarketConstraints.scan("world")
	assert_true(_ids(after).has("C-PRIZE-02"), "a competition TV twin was not reported")


func test_a_finished_but_unsettled_league_is_green_on_the_month_scan() -> void:
	var season = _fresh("prize_unsettled")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	var month := MarketConstraints.scan("month")
	assert_true(bool(month.get("ok", false)),
		"an unsettled finished league breached the month scan: %s"
		% JSON.stringify(month.get("breaches", [])))
	var world := MarketConstraints.scan("world")
	assert_true(_ids(world).has("C-PRIZE-01"),
		"the world scan skipped the unsettled league's unpaid places")


func test_prize_shape_and_scope_guards() -> void:
	var season = _fresh("prize_shape")
	assert_eq(ConstraintPrize.check({"scope": "deal"}), [], "deal scope still scanned prizes")
	assert_true(ConstraintPrize.ids().has("C-PRIZE-01"), "C-PRIZE-01 is not registered")
	var club := _club(0)
	var season_index = season.save.season_index()
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) VALUES (?, ?, ?, ?, 1, ?);",
		[season_index, DATE, club, MarketFinance.KIND_PRIZE, "broken"])
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) VALUES (?, ?, ?, ?, 0, ?);",
		[season_index, DATE, club, MarketFinance.KIND_PRIZE, "PL:zero"])
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) VALUES (?, '', ?, ?, 1, ?);",
		[season_index, club, MarketFinance.KIND_PRIZE, "PL:nodate"])
	var after := MarketConstraints.scan("world")
	assert_true(_ids(after).has("C-PRIZE-01"), "a malformed prize line was not reported")
	var month := MarketConstraints.scan("month")
	assert_true(_ids(month).has("C-PRIZE-01"), "month scope skipped prize shape")
	var named := false
	for item in after.get("breaches", []):
		if str(item.get("id", "")) == "C-PRIZE-01" and str(item.get("deal_id", "")) == club:
			named = true
			break
	assert_true(named, "a malformed prize line named no club")


func test_valuation_scope_guards() -> void:
	var season = _fresh("valuation_shape")
	assert_eq(ConstraintValuation.check({"scope": "deal"}), [], "deal scope still scanned valuation")
	assert_true(ConstraintValuation.ids().has("C-VAL-01"), "C-VAL-01 is not registered")
	var clean := ConstraintValuation.check({"scope": "world"})
	assert_eq(clean, [], "the valuation sample reported %s" % JSON.stringify(clean))
	var ignored := ConstraintValuation.check({"scope": "world", "valuation_probe": {
		"age": 18, "ovr": 81, "potential": 99, "base_value": 1000, "value": 1000,
		"potential_mult": 1.0}})
	assert_true(not ignored.is_empty(), "an ignored potential gap was not reported")
	assert_eq(str(ignored[0].get("id", "")), "C-VAL-01", "the probe named another id")
	var inflated := ConstraintValuation.check({"scope": "world", "valuation_wage_probe": {
		"base_value": 10000000, "value": 16500000, "weekly_wage": 36300, "current_wage": 0}})
	assert_true(not inflated.is_empty(), "a potential-inflated wage was not reported")
	assert_true(season != null, "the valuation season was not restored")


func test_seller_pricing_scope_guards() -> void:
	var season = _fresh("seller_pricing_shape")
	assert_eq(ConstraintSellerPricing.check({"scope": "month"}), [],
		"month scope still scanned seller pricing")
	assert_true(ConstraintSellerPricing.ids().has("C-SELL-01"), "C-SELL-01 is not registered")
	var clean := ConstraintSellerPricing.check({"scope": "world"})
	assert_eq(clean, [], "the seller pricing sample reported %s" % JSON.stringify(clean))
	var raw := '{"v":1,"track":"squad_depth","player":{"pos":"CM","group":"MID","age":20,' \
		+ '"ovr":60,"pot":60,"value":10000000,"ask":0,"listed":false},"buyer_group":' \
		+ '{"group":"MID","league_median":60,"depth":5,"required":6,"best_ovr":60,' \
		+ '"severity":0.25,"incumbents":[]},"finance":{"budget_before":0,"fee":5000000,' \
		+ '"budget_share_pct":0,"wage_room_before":-1,"weekly_wage":0},"pricing":' \
		+ '{"base_value":9000000,"potential_mult":1.0,"ask_mult":1.2,' \
		+ '"refusal_floor":12000000,"factors":["key_star"]}}'
	var below := ConstraintSellerPricing.check({"bundle": {"deal": {"id": "probe-deal",
		"kind": "permanent", "god": "", "fee": 5000000, "player_id": "probe-player",
		"from_club_id": "probe-seller", "opened_on": DATE, "rationale": raw,
		"deal_terms": "{}"}}})
	assert_true(not below.is_empty(), "a bid below the refusal floor was not reported")
	assert_eq(str(below[0].get("id", "")), "C-SELL-01", "the probe named another id")
	var listed_raw := raw.replace('"listed":false', '"listed":true')
	var listed := ConstraintSellerPricing.check({"bundle": {"deal": {"id": "probe-listed",
		"kind": "permanent", "god": "", "fee": 12000000, "player_id": "probe-player",
		"from_club_id": "probe-seller", "opened_on": DATE, "rationale": listed_raw,
		"deal_terms": "{}"}}})
	assert_true(not listed.is_empty(), "a listed player's refusal floor was not reported")
	assert_true(season != null, "the seller pricing season was not restored")


func test_a_gap_place_and_split_settle_day_are_reported() -> void:
	var season = _fresh("prize_gap")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, season.save.season_index())
	PLDatabase.execute("UPDATE club_ledger SET counterparty = 'PL:word' WHERE id = "
		+ "(SELECT id FROM club_ledger WHERE kind = ? AND counterparty = 'PL:20' LIMIT 1);",
		[MarketFinance.KIND_PRIZE])
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) SELECT season_index, date, club_id, kind, amount, 'PL:21' "
		+ "FROM club_ledger WHERE kind = ? AND counterparty = 'PL:1' LIMIT 1;",
		[MarketFinance.KIND_PRIZE])
	PLDatabase.execute("UPDATE club_ledger SET date = '2027-06-01' WHERE kind = ? "
		+ "AND counterparty = 'PL:1';", [MarketFinance.KIND_PRIZE])
	var after := MarketConstraints.scan("world")
	assert_true(_ids(after).has("C-PRIZE-01"), "a gapped or split league settle was not reported")


func test_an_empty_league_table_is_skipped() -> void:
	var season = _fresh("prize_empty_table")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 0 WHERE competition_id = 'PL' AND status <> 'played';")
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id = 'PL';")
	var after := MarketConstraints.scan("world")
	assert_true(bool(after.get("ok", false)),
		"an empty table still reported %s" % JSON.stringify(after.get("breaches")))


func test_a_cup_round_left_unpaid_is_reported() -> void:
	var season = _fresh("prize_cup_unpaid")
	var home := _club(0)
	var away := _club(1)
	PLDatabase.execute("INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, "
		+ "status) VALUES ('FAC', 'R1', 1, 'complete');")
	PLDatabase.execute("INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, "
		+ "status) VALUES ('FAC', 'F', 2, 'open');")
	PLDatabase.execute("INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, "
		+ "home_club_id, away_club_id) VALUES ('FAC', 'R1', 0, ?, ?);", [home, away])
	var after := MarketConstraints.scan("world")
	assert_true(_ids(after).has("C-PRIZE-01"), "an unpaid cup round was not reported")


func test_a_finished_but_unsettled_cup_round_is_green_on_the_month_scan() -> void:
	var season = _fresh("prize_cup_unsettled")
	var home := _club(0)
	var away := _club(1)
	PLDatabase.execute("INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, "
		+ "status) VALUES ('FAC', 'R1', 1, 'complete');")
	PLDatabase.execute("INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, "
		+ "status) VALUES ('FAC', 'F', 2, 'open');")
	PLDatabase.execute("INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, "
		+ "home_club_id, away_club_id) VALUES ('FAC', 'R1', 0, ?, ?);", [home, away])
	var month := MarketConstraints.scan("month")
	assert_true(bool(month.get("ok", false)),
		"an unsettled completed cup round breached the month scan: %s"
		% JSON.stringify(month.get("breaches", [])))
	var world := MarketConstraints.scan("world")
	assert_true(_ids(world).has("C-PRIZE-01"),
		"the world scan skipped the unsettled cup round's unpaid clubs")


func test_fast_only_cup_participants_are_not_owed_prizes() -> void:
	var season = _fresh("prize_cup_fast")
	var home := _club(0)
	var away := _club(1)
	season.save.detail_by["PL"] = "fast"
	PLDatabase.execute("DELETE FROM club_finance WHERE club_id IN (?, ?);", [home, away])
	PLDatabase.execute("INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, "
		+ "status) VALUES ('FAC', 'F', 1, 'complete');")
	PLDatabase.execute("INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, "
		+ "home_club_id, away_club_id, winner_club_id) VALUES ('FAC', 'F', 0, ?, ?, ?);",
		[home, away, home])
	var after := MarketConstraints.scan("world")
	assert_false(_ids(after).has("C-PRIZE-01"),
		"fast-only cup participants were owed prizes: %s"
		% JSON.stringify(after.get("breaches", [])))


func test_a_cup_final_with_no_champion_and_split_days_is_reported() -> void:
	var season = _fresh("prize_cup_final")
	var home := _club(0)
	var away := _club(1)
	var season_index = season.save.season_index()
	PLDatabase.execute("INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, "
		+ "status) VALUES ('FAC', 'F', 1, 'complete');")
	PLDatabase.execute("INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, "
		+ "home_club_id, away_club_id) VALUES ('FAC', 'F', 0, ?, ?);", [home, away])
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) VALUES (?, '2026-08-20', ?, ?, 100, 'FAC:F');",
		[season_index, home, MarketFinance.KIND_PRIZE])
	PLDatabase.execute("INSERT INTO club_ledger (season_index, date, club_id, kind, amount, "
		+ "counterparty) VALUES (?, '2026-08-21', ?, ?, 100, 'FAC:F');",
		[season_index, away, MarketFinance.KIND_PRIZE])
	var after := MarketConstraints.scan("world")
	assert_true(_ids(after).has("C-PRIZE-01"), "a broken cup final was not reported")


func test_the_wage_month_reads_posted_lines_and_the_budget() -> void:
	var season = _fresh("wage_month")
	MarketFinanceFlows.month(season.save.current_date())
	assert_true(bool(MarketConstraints.scan("month").get("ok", false)),
		"a posted month reported a wage breach")
	var club := _club(0)
	var short := MarketConstraints.scan("month", "", {"wage_short": [{"club_id": club,
		"amount": 1}]})
	assert_true(_ids(short).has("C-WAGE-03"), "a short wage line was not reported")
	assert_true(bool(MarketConstraints.scan("month").get("ok", false)),
		"the clean reread kept the planted breach")


func test_the_arrears_flag_reads_the_cash_and_clears() -> void:
	var season = _fresh("arrears_flag")
	var club := _club(0)
	MarketFinance.post(club, DATE, MarketFinance.KIND_FEE, -MarketFinance.cash(club) - 1,
		"seller")
	MarketFinanceFlows.month(DATE)
	assert_true(MarketFinance.in_arrears(club), "a red month left the club clear")
	assert_true(bool(MarketConstraints.scan("month").get("ok", false)),
		"a red month that agrees with its flag reported a breach")
	PLDatabase.execute("UPDATE club_finance SET in_arrears = 0 WHERE club_id = ?;", [club])
	var silent := MarketConstraints.scan("month")
	assert_true(_ids(silent).has("C-ARREARS-01"), "a silent red club was not reported")
	PLDatabase.execute("UPDATE club_finance SET cash = 100000000 WHERE club_id = ?;", [club])
	MarketFinanceFlows.month(DATE)
	assert_false(MarketFinance.in_arrears(club), "a black month kept the flag")
	var after := MarketConstraints.scan("month")
	assert_true(bool(after.get("ok", false)),
		"the recovered month still reported a breach: %s" % JSON.stringify(after.get("breaches")))


func test_the_arrears_gate_refuses_and_exempts() -> void:
	var season = _fresh("arrears_gate")
	var club := _club(0)
	MarketFinance.post(club, DATE, MarketFinance.KIND_FEE, -MarketFinance.cash(club) - 1,
		"seller")
	MarketFinanceFlows.month(DATE)
	assert_true(bool(MarketConstraints.scan("month").get("ok", false)),
		"the live gate reported a breach")
	var forced := MarketConstraints.scan("month", "", {"gate": [{"ok": true, "code": "ok"}]})
	assert_true(_ids(forced).has("C-ARREARS-02"), "an admitted arrears signing was not reported")
	var wrong := MarketConstraints.scan("month", "", {"gate": [{"ok": false, "code": "ffp"}]})
	assert_true(_ids(wrong).has("C-ARREARS-02"), "a wrong refusal code was not reported")


func test_the_arrears_stamp_reads_once_on_a_forced_signing() -> void:
	var season = _fresh("arrears_stamp")
	var from := _club(0)
	var to := _club(1)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[from]).get("id", ""))
	assert_true(player != "", "the seed has no player to move")
	MarketFinance.post(to, DATE, MarketFinance.KIND_FEE, -MarketFinance.cash(to) - 1, "seller")
	MarketFinanceFlows.month(DATE)
	assert_true(MarketFinance.in_arrears(to), "the club is not in arrears before the force")
	PLDatabase.execute("UPDATE club_finance SET cash = 100000000 WHERE club_id = ?;", [to])
	var terms := {"fee": 0, "wage": 5000, "years": 2, "agent_fee": 0, "signing_bonus": 0,
		"sell_on": 0.0}
	var deal := _propose(season, from, to, player, terms)
	assert_true(deal != "", "the forced deal was not proposed")
	var forced := MarketDeals.force(deal, DATE)
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"god could not force the signing: %s" % str(forced.get("reason", "")))
	PLDatabase.execute("UPDATE club_finance SET in_arrears = 0 WHERE club_id = ?;", [to])
	var once := MarketConstraints.scan("world", deal)
	assert_true(bool(once.get("ok", false)),
		"one override stamp reported a breach: %s" % JSON.stringify(once.get("breaches")))
	PLDatabase.execute("INSERT INTO deal_event (deal_id, date, state, reason) "
		+ "VALUES (?, ?, 'signed', 'arrears_override');", [deal, DATE])
	var twice := MarketConstraints.scan("world", deal)
	assert_true(_ids(twice).has("C-ARREARS-02"), "a second override stamp was not reported")


func test_the_wage_budget_is_recomputed_from_revenue() -> void:
	var season = _fresh("wage_anchor")
	MarketFinanceFlows.month(DATE)
	assert_true(bool(MarketConstraints.scan("month").get("ok", false)),
		"an anchored month reported a breach")
	var club := _club(0)
	PLDatabase.execute("UPDATE club_finance SET wage_budget = 1 WHERE club_id = ?;", [club])
	var stale := MarketConstraints.scan("month")
	assert_true(_ids(stale).has("C-WAGE-03"), "a budget below its revenue was not reported")


func test_world_scan_writes_nothing() -> void:
	var season = _fresh("readonly")
	assert_true(_sign(season) != "", "the read only deal was not signed")
	var before := _fingerprint()
	assert_true(bool(MarketConstraints.scan("world").get("ok", false)),
		"the world scan reported a breach")
	assert_eq(_fingerprint(), before, "the world scan changed the save")


func _fingerprint() -> Dictionary:
	var out := {}
	for table in ["club_ledger", "club_finance", "deal", "player_registration",
			"amort_schedule"]:
		var row := PLDatabase.row("SELECT COUNT(*) AS n, COALESCE(SUM(rowid), 0) AS s FROM "
			+ table + ";")
		out[table] = [int(row.get("n", 0)), int(row.get("s", 0))]
	return out


func test_rollback_leaves_totals_unchanged() -> void:
	var season = _fresh("rollback")
	assert_true(_sign(season) != "", "the rollback deal was not signed")
	MarketConstraints.arm_rollback()
	PLDatabase.execute("UPDATE club_finance SET cash = cash + 7 WHERE club_id = "
		+ "(SELECT club_id FROM club_finance ORDER BY club_id LIMIT 1);")
	var report := MarketConstraints.after_rollback()
	assert_true(_ids(report).has("C-MONEY-03"), "a cash move during rollback was not reported")


func test_breaches_are_capped_and_deduplicated() -> void:
	var season = _fresh("cap")
	assert_true(_sign(season) != "", "the cap deal was not signed")
	MarketConstraints.clear()
	for index in range(70):
		ConstraintOracles.record("market", [{"id": "C-CAP-%02d" % index, "deal_id": "d",
			"detail": "x"}])
	assert_eq(MarketConstraints.breaches().size(), MarketConstraints.CAP,
		"the breach log must cap at %d" % MarketConstraints.CAP)
	MarketConstraints.clear()


func test_the_world_obligation_scan_reads_a_positive_option_fee() -> void:
	var season = _fresh("option fee oracle")
	var deal := _sign(season, 10_000_001, 3)
	assert_true(deal != "", "the option fee deal did not sign")
	PLDatabase.execute("UPDATE deal SET kind = 'loan_option' WHERE id = ?;", [deal])
	var clean := ConstraintLoan._obligation()
	assert_eq(clean, [], "a positive option fee was misread as zero: %s"
		% JSON.stringify(clean))
	PLDatabase.execute("UPDATE deal SET fee = 0 WHERE id = ?;", [deal])
	var caught := ConstraintLoan._obligation()
	assert_true(_ids({"breaches": caught}).has("C-OBLIG-04"),
		"a zero option fee was not caught")
	assert_eq(season == null, false, "the season was not restored")
