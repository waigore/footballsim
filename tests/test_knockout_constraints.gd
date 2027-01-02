extends GdToolsTest


const PLANT_PATH := "res://data/knockout_plants.json"
var SAVE_DIR := TestScratch.dir("saves_knockout_702")
var CACHE_DIR := TestScratch.dir("cache_knockout_702")
const SEED := 4702
const FUZZ_SEED := 6702
const FUZZ_ITERATIONS := 16

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestCupMint.create("_ko_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the knockout pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = true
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
	assert_true(pristine_ready, "the knockout pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _shootout_player(id_in: int, team: int, number: int, is_gk: bool = false,
		sho: int = 70, ovr: int = 70) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.id = id_in
	p.team = team
	p.number = number
	p.name = "P%d" % id_in
	p.role = "GK" if is_gk else "ST"
	p.is_gk = is_gk
	p.attr = {"sho": sho, "ovr": ovr}
	return p


func _shootout_roster() -> Array:
	var roster: Array = []
	for side in range(2):
		roster.append(_shootout_player(side * 100, side, 1, true, 20, 60))
		for i in range(1, 6):
			roster.append(_shootout_player(side * 100 + i, side, i + 1, false,
				90 - i * 10, 70))
	return roster


func _shootout_sheet(seed_in: int = SEED) -> MatchDeciderSheet:
	var sheet := MatchDeciderSheet.new()
	sheet.requires_winner = true
	sheet.extra_time_allowed = false
	var roster := _shootout_roster()
	sheet.begin_shootout(roster)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_in
	var guard := 0
	while not sheet.shootout_done and guard < 40:
		guard += 1
		sheet.take_kick(rng, roster)
	return sheet


func _decider_result(watch: Dictionary, spec: Dictionary) -> MatchDeciderSheet:
	var sheet := MatchDeciderSheet.new()
	sheet.requires_winner = bool(spec.get("requires_winner", false))
	sheet.extra_time_allowed = bool(spec.get("extra_time_allowed", true))
	sheet.score = (spec.get("score", [0, 0]) as Array).duplicate()
	sheet.regulation_score = (spec.get("regulation_score", [0, 0]) as Array).duplicate()
	sheet.et_grant_done = bool(spec.get("et_grant_done", false))
	sheet.shootout = (spec.get("shootout", []) as Array).duplicate(true)
	sheet.shootout_score = (spec.get("shootout_score", [0, 0]) as Array).duplicate()
	sheet.winner = int(spec.get("winner", -1))
	sheet.team_ids = [str(watch.get("home", "")), str(watch.get("away", ""))]
	return sheet


func _pending_knockout() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE status <> 'played' AND stage <> '' "
			+ "ORDER BY competition_id, id;"):
		var cid := str(row.get("competition_id", ""))
		if LeagueCup.is_cup(cid) or (LeagueUefa.is_continental(cid)
				and str(row.get("stage", "")) != LeagueUefa.LEAGUE_STAGE):
			out.append(row)
	return out


func test_the_clean_registry_reads_seven_predicates() -> void:
	var counts := KnockoutConstraints.registry_counts()
	assert_eq(int(counts["total"]), 7, "the registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(KnockoutConstraints.checked_ids().size(), 7,
		"the oracle checks seven predicates, the takers law included")


func test_a_cups_and_uefa_save_is_green() -> void:
	var season = _fresh("clean_knockout")
	assert_true(season != null, "the save did not open")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 7, "the clean scan did not run every predicate")


func test_a_pens_only_round_records_its_kicks_and_stays_green() -> void:
	var season = _fresh("pens_only")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'EFLC' AND stage = 'PR' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1;")
	assert_false(fx.is_empty(), "the Carabao preliminary round has no fixture")
	var round_id := str(fx.get("stage", ""))
	var rule := LeagueCup.round_rule("EFLC", round_id)
	assert_false(bool(rule.get("extra_time", true)), "the Carabao preliminary round allows extra time")
	var tie := LeagueCupTie.record_auto(season, fx, 1, 1)
	var pens: Vector2i = tie.get("pens", Vector2i(-1, -1))
	assert_gte(pens.x, 0, "a level pens-only tie drew no kicks")
	season.record.report.save_result(str(fx["id"]), 1, 1, str(fx["home_club_id"]),
		str(fx["away_club_id"]), null, "EFLC", pens.x, pens.y,
		bool(tie.get("extra_time", false)), str(tie.get("winner", "")))
	var stored := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	assert_true(bool(KnockoutConstraints.scan("knockout").get("ok", false)),
		"the pens-only tie left the oracle red")


func test_a_planted_breach_trips_its_predicate() -> void:
	for name in ["redrawn_decider", "decider_on_first_leg", "reading_disagrees",
			"early_fa_cup_forced_lower", "neutral_tie_without_venue"]:
		_probe(name)
	for name in ["repeat_taker", "keeper_first", "short_side_extra"]:
		_probe_takers(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/knockout_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not KnockoutConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := KnockoutConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_the_decider_shootout_obeys_the_takers_law() -> void:
	var state := _shootout_sheet().shootout_state()
	var report := KnockoutConstraints.scan("shootout", state)
	assert_true(bool(report.get("ok", false)),
		"a lawful shootout reported %s" % JSON.stringify(report.get("breaches")))
	var orders: Array = state.get("orders", [])
	assert_eq(orders.size(), 2, "the shootout state named no two sides")
	for side in range(2):
		var ids: Array = orders[side]
		assert_gte(ids.size(), 2, "side %d named too few takers" % side)
		assert_eq(int(ids[ids.size() - 1]), int((state["keepers"] as Array)[side]),
			"side %d did not put its keeper last" % side)


func test_a_planted_taker_breach_trips_its_predicate() -> void:
	var state := _shootout_sheet().shootout_state()
	var kicks: Array = state.get("kicks", [])
	assert_gte(kicks.size(), 3, "the decider shootout took too few kicks")
	(kicks[2] as Dictionary)["player_id"] = int((kicks[0] as Dictionary)["player_id"])
	var report := KnockoutConstraints.scan("shootout", state)
	assert_true(_ids(report).has("C-KO-04"),
		"a repeated taker went unreported (got %s)" % str(_ids(report)))


func test_the_takers_law_answers_for_itself() -> void:
	var state := _shootout_sheet().shootout_state()
	var clean := KnockoutTakersLaw.shootout_findings(state)
	assert_true(clean.is_empty(), "a lawful shootout tripped %s" % str(clean))
	var kicks: Array = state.get("kicks", [])
	assert_gte(kicks.size(), 3, "the decider shootout took too few kicks")
	(kicks[2] as Dictionary)["player_id"] = int((kicks[0] as Dictionary)["player_id"])
	var breached := KnockoutTakersLaw.shootout_findings(state)
	assert_eq(breached.size(), 1, "a repeated taker went unreported by the law itself")
	var item := breached[0] as Dictionary
	assert_eq(str(item.get("id", "")), "C-KO-04", "the law named another breach id")


func test_the_xi_takers_law_keeps_a_stand_in_keeper_last() -> void:
	_fresh("stand_in_xi")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;"
		).get("id", ""))
	assert_true(club != "", "the pristine save has no PL club")
	var team := TeamData.get_team(club)
	var starters: Array = team.get("starters", [])
	assert_gte(starters.size(), 2, "the club has too few starters")
	var first := true
	for raw in starters:
		var entry: Dictionary = raw
		entry["role"] = "ST"
		entry["pos"] = "ST"
		if first:
			entry["def"] = 99
			entry["phy"] = 99
			entry["ovr"] = 99
			first = false
	var findings := KnockoutTakersLaw._xi_order_ok(club)
	assert_true(findings.is_empty(), "a stand-in keeper flagged %s" % str(findings))
	PLRepository.shared().invalidate()


func test_rollover_dispatches_the_knockout_domain() -> void:
	assert_eq(KnockoutConstraints.deferred().size(), 0, "knockout defers nothing")
	_fresh("oracle_dispatch")
	var roll_assert := RolloverConstraints.assert_on_breach
	var fix_assert := FixturesConstraints.assert_on_breach
	var market_assert := MarketConstraints.assert_on_breach
	var interest_assert := InterestConstraints.assert_on_breach
	RolloverConstraints.assert_on_breach = false
	FixturesConstraints.assert_on_breach = false
	MarketConstraints.assert_on_breach = false
	InterestConstraints.assert_on_breach = false
	var report := ConstraintOracles.after("rollover")
	RolloverConstraints.assert_on_breach = roll_assert
	FixturesConstraints.assert_on_breach = fix_assert
	MarketConstraints.assert_on_breach = market_assert
	InterestConstraints.assert_on_breach = interest_assert
	var domains: Array = []
	for row in report.get("reports", []):
		domains.append(str(row.get("domain", "")))
	assert_true(domains.has("knockout"),
		"rollover skipped the knockout domain (got %s)" % str(domains))


func _break_takers(state: Dictionary, overrides: Dictionary) -> void:
	var orders: Array = state.get("orders", [])
	var kicks: Array = state.get("kicks", [])
	if bool(overrides.get("keeper_first", false)) and (orders[0] as Array).size() > 1:
		var order: Array = orders[0]
		var keeper: Variant = order.pop_back()
		order.push_front(keeper)
	if bool(overrides.get("repeat_kick", false)) and kicks.size() > 2:
		(kicks[2] as Dictionary)["player_id"] = int((kicks[0] as Dictionary)["player_id"])
	if bool(overrides.get("extra_kick", false)):
		state["limit"] = int(state.get("limit", ShootoutLaw.ROUND)) + 1


func _probe_takers(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var state := _shootout_sheet().shootout_state()
	var clean := KnockoutConstraints.scan("shootout", state)
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)),
			"the lawful shootout already reported %s" % raw_id)
	_break_takers(state, TestPlants.overrides(spec))
	var after := KnockoutConstraints.scan("shootout", state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var clean := KnockoutConstraints.scan("knockout")
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean save already reported %s" % raw_id)
	TestPlants.apply_sql(spec)
	var after := KnockoutConstraints.scan("knockout")
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func test_a_straight_to_pens_round_takes_kicks_at_ninety() -> void:
	var sheet := MatchDeciderSheet.from_decider("pens")
	assert_true(sheet.requires_winner, "a pens-only round did not ask for a winner")
	assert_false(sheet.extra_time_allowed, "a pens-only round billed extra time")
	assert_eq(MatchDeciderSheet.second_half_decision(sheet.requires_winner,
		sheet.extra_time_allowed, [1, 1]), "shootout",
		"a pens-only round did not take kicks at ninety")
	assert_eq(MatchDeciderSheet.second_half_decision(sheet.requires_winner,
		sheet.extra_time_allowed, [1, 0]), "end",
		"a decided round still asked for a decider")


func test_a_round_that_allows_extra_time_still_breaks_for_it() -> void:
	var sheet := MatchDeciderSheet.from_decider("extra_time")
	assert_eq(MatchDeciderSheet.second_half_decision(sheet.requires_winner,
		sheet.extra_time_allowed, [1, 1]), "extra_time",
		"an extra-time round skipped the break")
	assert_eq(MatchDeciderSheet.extra_time_decision([1, 1]), "shootout",
		"a level second extra-time period did not go to kicks")
	assert_eq(MatchDeciderSheet.extra_time_decision([2, 1]), "end",
		"a decided second extra-time period still went to kicks")


func test_the_rounds_own_rule_names_the_decider() -> void:
	var carabao := MatchBenchRules.for_fixture("EFLC", "R1")
	assert_eq(str(carabao.get("decider", "")), "pens", "an early Carabao round did not go straight to kicks")
	assert_false(bool(carabao.get("extra_time", true)), "an early Carabao round billed extra time")
	var fac := MatchBenchRules.for_fixture("FAC", "R1")
	assert_eq(str(fac.get("decider", "")), "extra_time", "an FA Cup round lost its extra time")
	var league := MatchBenchRules.for_fixture("PL", "")
	assert_eq(str(league.get("decider", "")), "", "a league match asked for a decider")
	var lp := MatchBenchRules.for_fixture("UCL", "LP")
	assert_eq(str(lp.get("decider", "")), "", "a league-phase draw asked for a decider")


func test_a_two_legged_tie_plays_its_decider_only_when_level() -> void:
	var first_leg := MatchBenchRules.for_fixture("UCL", "R16", 1)
	assert_eq(str(first_leg.get("decider", "")), "", "the first leg claimed a decider")
	var level := MatchBenchRules.for_fixture("UCL", "R16", 2, true)
	assert_eq(str(level.get("decider", "")), "extra_time", "a level aggregate lost its decider")
	var ahead := MatchBenchRules.for_fixture("UCL", "R16", 2, false)
	assert_eq(str(ahead.get("decider", "")), "", "an unlevel aggregate still forced a decider")
	assert_false(bool(ahead.get("extra_time", true)), "an unlevel aggregate billed extra time")


func test_the_shootout_order_puts_the_keeper_last() -> void:
	var roster := _shootout_roster()
	var sheet := MatchDeciderSheet.new()
	sheet.begin_shootout(roster)
	for side in range(2):
		var ids: Array = sheet.shootout_ids[side]
		assert_gte(ids.size(), 2, "a side named too few takers")
		var keeper := MatchDeciderSheet.keeper_of(roster, side)
		assert_eq(int(ids[ids.size() - 1]), int(keeper.id), "the keeper was not the last taker")
	assert_eq(int(sheet.shootout_limit), ShootoutLaw.ROUND,
		"a full side did not get the five-kick round")


func test_a_short_side_takes_no_extra_kick() -> void:
	var roster := _shootout_roster()
	var left := 0
	for p in roster:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			left += 1
			if left > 3:
				p.sent_off = true
	var sheet := MatchDeciderSheet.new()
	sheet.begin_shootout(roster)
	assert_eq(int(sheet.shootout_limit), 4, "the short side was still billed five kicks")
	assert_false(LeagueShootout.decided([3, 3], [4, 4], 4), "a level short shootout was called")
	assert_true(LeagueShootout.decided([4, 3], [4, 4], 4), "a decided short shootout was not called")
	assert_true(LeagueShootout.decided([0, 3], [4, 4], 4), "a decided short shootout was not called")


func test_one_chance_law_for_both_paths() -> void:
	assert_eq(LeagueShootout.chance(50.0), 0.82, "the shared conversion law moved")
	assert_eq(LeagueShootout.chance(-200.0), 0.55, "the low floor moved")
	assert_eq(LeagueShootout.chance(0.0), 0.74, "the unboosted conversion moved")
	assert_eq(LeagueShootout.chance(200.0), 0.94, "the high ceiling moved")


func test_extra_time_goals_come_from_the_decider() -> void:
	var with_et := MatchDeciderSheet.new()
	with_et.et_grant_done = true
	with_et.regulation_score = [1, 0]
	with_et.score = [2, 1]
	assert_true(with_et.extra_time_played(), "the decider forgot it played extra time")
	assert_eq(with_et.extra_time_goals(), [1, 1], "the extra-time goals were redrawn")
	var league := MatchDeciderSheet.new()
	league.score = [1, 0]
	assert_false(league.extra_time_played(), "a league match claimed extra time")
	assert_eq(league.extra_time_goals(), [0, 0], "a league match invented extra-time goals")


func test_a_snapshot_keeps_the_rounds_decider() -> void:
	var sheet := MatchDeciderSheet.new()
	sheet.extra_time_allowed = false
	sheet.regulation_score = [0, 0]
	sheet.begin_shootout(_shootout_roster())
	var snap := sheet.snapshot()
	var other := MatchDeciderSheet.new()
	other.restore(snap)
	assert_false(other.extra_time_allowed, "the snapshot lost the pens-only rule")
	assert_eq(other.regulation_score, [0, 0], "the snapshot lost the ninety-minute score")
	assert_eq(other.shootout_ids, sheet.shootout_ids, "the snapshot lost the kick order")
	assert_eq(other.shootout_limit, sheet.shootout_limit, "the snapshot lost the kick limit")


func test_an_unknown_tie_reads_as_level() -> void:
	assert_true(LeagueTieStore.aggregate_level("", "R16", 0), "a blank competition was not level")
	assert_true(LeagueTieStore.aggregate_level("UCL", "", 0), "a blank round was not level")
	assert_true(LeagueTieStore.aggregate_level("UCL", "R16", -1), "a missing tie index was not level")


func test_the_tie_store_covers_its_peeled_edges() -> void:
	var season = _fresh("tie_store_edges")
	assert_eq(LeagueTieStore.runner_up_of("NOPE", "R1"), "", "a missing tie invented a runner-up")
	assert_eq(LeagueTieStore.tie_index_of("x"), -1, "a short fixture id was not refused")
	assert_true(LeagueTieStore.aggregate_level("UCL", "R16", 99), "a missing tie was not level")
	LeagueTieStore.install_round("TST", "R1", 1, [{"home": "a", "away": "b"}],
		{"date": "2024-01-01", "legs": 2}, "cup", season.save.season_index())
	var tie := LeagueTieStore.one("TST", "R1", 0)
	assert_false(tie.is_empty(), "install_round left the tie missing")
	assert_eq(LeagueTieStore.runner_up_of("TST", "R1"), "b", "blank winner did not yield away")
	LeagueTieStore.store("TST", "R1", 0, 1, 0, "a", Vector2i(-1, -1), false)
	assert_eq(LeagueTieStore.runner_up_of("TST", "R1"), "b", "home winner did not yield away")
	assert_false(LeagueTieStore.aggregate_level("TST", "R1", 0), "an uneven tie still read as level")
	LeagueTieStore.store("TST", "R1", 0, 0, 1, "b", Vector2i(-1, -1), false)
	assert_eq(LeagueTieStore.runner_up_of("TST", "R1"), "a", "away winner did not yield home")
	LeagueTieStore.store("TST", "R1", 0, 2, 2, "", Vector2i(-1, -1), false)
	assert_true(LeagueTieStore.aggregate_level("TST", "R1", 0), "a level tie did not read as level")
	var legs := PLDatabase.rows(
		"SELECT id, leg FROM league_fixture WHERE competition_id = 'TST' AND stage = 'R1' "
		+ "ORDER BY leg;")
	assert_eq(legs.size(), 2, "two-legged install did not stamp both fixtures")
	assert_eq(str(legs[1].get("id", "")).substr(0, 3), "cup", "second leg lost its id prefix")


func test_a_watched_pens_only_final_records_the_decider_result() -> void:
	var season = _fresh("fuzz_watched_level")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'CS' AND stage = 'F' "
		+ "AND status <> 'played' LIMIT 1;")
	assert_false(fx.is_empty(), "the Shield final is missing")
	var decider := MatchBenchRules.for_fixture("CS", "F")
	assert_eq(str(decider.get("decider", "")), "pens", "the Shield final is not pens-only")
	var watch = season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched final did not open")
	var result := _decider_result(watch, {
		"requires_winner": true, "extra_time_allowed": false, "score": [1, 1],
		"shootout": [{"team": 0, "scored": true}, {"team": 1, "scored": false}],
		"shootout_score": [4, 3], "winner": 0})
	LeagueSeasonWatch.record_decider(season, result)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	var tie := LeagueTieStore.one("CS", "F", 0)
	assert_eq(int(fixture.get("pens_home", -1)), 4, "the fixture lost the watched kicks")
	assert_eq(int(fixture.get("pens_away", -1)), 3, "the fixture lost the watched kicks")
	assert_eq(int(fixture.get("extra_time", 1)), 0, "a pens-only round recorded extra time")
	assert_eq(int(tie.get("pens_home", -1)), 4, "the tie lost the watched kicks")
	assert_eq(str(tie.get("winner_club_id", "")), str(watch["home"]),
		"the tie named another winner than the decider")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"the watched decider left the oracle red: %s" % JSON.stringify(report.get("breaches")))


func test_a_watched_neutral_final_names_its_venue() -> void:
	var season = _fresh("fuzz_neutral_edge")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'CS' AND stage = 'F' "
		+ "AND status <> 'played' LIMIT 1;")
	assert_false(fx.is_empty(), "the Shield final is missing")
	assert_eq(MatchVenue.name_of(fx, str(fx["home_club_id"])), "Wembley Stadium",
		"the Shield final did not resolve its neutral venue")
	var watch = season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched final did not open")
	var rules := MatchBenchRules.for_fixture("CS", "F")
	assert_true(bool(rules.get("neutral", false)), "the Shield final is not flagged neutral")
	assert_eq(str(rules.get("venue", "")), "Wembley Stadium", "the bench rules lost the venue")


func test_a_watched_extra_time_final_records_the_decider_result() -> void:
	var season = _fresh("fuzz_watched_et")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1;")
	assert_false(fx.is_empty(), "the FA Cup first round has no fixture")
	var decider := MatchBenchRules.for_fixture("FAC", "R1")
	assert_eq(str(decider.get("decider", "")), "extra_time", "the FA Cup lost its extra time")
	var watch = season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched FA Cup tie did not open")
	var result := _decider_result(watch, {
		"requires_winner": true, "extra_time_allowed": true, "score": [1, 1],
		"regulation_score": [1, 1], "et_grant_done": true,
		"shootout": [{"team": 0, "scored": true}, {"team": 1, "scored": false}],
		"shootout_score": [3, 2], "winner": 0})
	LeagueSeasonWatch.record_decider(season, result)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	assert_eq(int(fixture.get("extra_time", 0)), 1, "the fixture lost the watched extra time")
	assert_eq(int(fixture.get("pens_home", -1)), 3, "the fixture lost the watched kicks")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"the watched extra-time decider left the oracle red: %s"
		% JSON.stringify(report.get("breaches")))


func test_a_watched_pens_only_leg_takes_kicks_at_ninety() -> void:
	var season = _fresh("fuzz_watched_pens")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'EFLC' AND stage = 'PR' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1;")
	assert_false(fx.is_empty(), "the Carabao preliminary round has no fixture")
	var watch = season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched preliminary tie did not open")
	var result := _decider_result(watch, {
		"requires_winner": true, "extra_time_allowed": false, "score": [1, 1],
		"shootout": [{"team": 0, "scored": true}, {"team": 1, "scored": false}],
		"shootout_score": [3, 2], "winner": 0})
	LeagueSeasonWatch.record_decider(season, result)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	assert_eq(int(fixture.get("extra_time", 1)), 0, "a pens-only round recorded extra time")
	assert_eq(int(fixture.get("pens_home", -1)), 3, "the fixture lost the watched kicks")
	assert_true(bool(KnockoutConstraints.scan("knockout").get("ok", false)),
		"the watched pens-only leg left the oracle red")


func test_a_watched_uefa_qualifying_records_the_decider_result() -> void:
	var season = _fresh("fuzz_watched_uefa")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'UCL' AND stage = 'Q1' "
		+ "AND leg = 2 AND status <> 'played' ORDER BY id LIMIT 1;")
	assert_false(fx.is_empty(), "the Champions League first qualifying return leg is missing")
	var stage := str(fx.get("stage", ""))
	var tie_index := LeagueTieStore.tie_index_of(str(fx["id"]))
	var tie_row := LeagueTieStore.one("UCL", stage, tie_index)
	assert_false(tie_row.is_empty(), "the UEFA qualifying tie is missing")
	var tie_home := str(tie_row.get("home_club_id", ""))
	var tie_away := str(tie_row.get("away_club_id", ""))
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 1 "
		+ "WHERE competition_id = 'UCL' AND stage = ? AND leg = 1 "
		+ "AND home_club_id = ? AND away_club_id = ?;",
		[stage, tie_home, tie_away])
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = 1, away_goals = 1 WHERE competition_id = 'UCL' "
		+ "AND round_id = ? AND tie_index = ?;", [stage, tie_index])
	var watch = season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched UEFA tie did not open")
	var result := _decider_result(watch, {
		"requires_winner": true, "extra_time_allowed": true, "score": [1, 1],
		"regulation_score": [1, 1], "et_grant_done": true,
		"shootout": [{"team": 0, "scored": true}, {"team": 1, "scored": false}],
		"shootout_score": [5, 4], "winner": 0})
	LeagueSeasonWatch.record_decider(season, result)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	var tie := LeagueTieStore.one("UCL", stage, tie_index)
	assert_eq(int(fixture.get("pens_home", -1)), 5, "the UEFA fixture lost the watched kicks")
	assert_eq(int(fixture.get("pens_away", -1)), 4, "the UEFA fixture lost the watched kicks")
	assert_eq(int(fixture.get("extra_time", 0)), 1, "the UEFA fixture lost the watched extra time")
	var home_side := str(watch["home"]) == tie_home
	assert_eq(int(tie.get("pens_home", -1)), 5 if home_side else 4,
		"the UEFA tie lost the watched kicks")
	assert_eq(int(tie.get("pens_away", -1)), 4 if home_side else 5,
		"the UEFA tie lost the watched kicks")
	assert_eq(str(tie.get("winner_club_id", "")), str(watch["home"]),
		"the UEFA tie named another winner than the decider")
	var bare := MatchDeciderSheet.new()
	assert_true(LeagueUefaState.record_decider(null, fx, bare).is_empty(),
		"a missing season still wrote a UEFA tie")
	assert_true(LeagueUefaState.record_decider(season, {"competition_id": "PL"}, bare).is_empty(),
		"a league fixture still wrote a UEFA tie")
	assert_true(LeagueUefaState.record_decider(season,
		{"competition_id": "UCL", "stage": LeagueUefa.LEAGUE_STAGE}, bare).is_empty(),
		"a league-phase fixture still wrote a UEFA tie")


func test_every_auto_decider_keeps_the_readings_agree() -> void:
	var season = _fresh("fuzz_auto")
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for iteration in range(FUZZ_ITERATIONS):
		var pending := _pending_knockout()
		if pending.is_empty():
			break
		var fx: Dictionary = pending[rng.randi_range(0, pending.size() - 1)]
		LeagueSeasonSim.fixture(season, fx)
		var report := KnockoutConstraints.scan("knockout")
		assert_true(bool(report.get("ok", false)),
			"iteration %d left %s red: %s" % [iteration, str(fx.get("id", "")),
				JSON.stringify(report.get("breaches"))])


func test_the_auto_shootout_is_deterministic_for_a_seed() -> void:
	var first := LeagueShootout.settle(9101, "ENG-MUN1", "ENG-MCI1")
	var again := LeagueShootout.settle(9101, "ENG-MUN1", "ENG-MCI1")
	assert_eq(first, again, "the same seed settled a different auto shootout")
	assert_ne(first.x, first.y, "an auto shootout finished level")
