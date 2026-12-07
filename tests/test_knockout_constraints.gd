extends GdToolsTest


const PLANT_PATH := "res://data/knockout_plants.json"
var SAVE_DIR := TestScratch.dir("saves_knockout_702")
var CACHE_DIR := TestScratch.dir("cache_knockout_702")
const SEED := 4702

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_ko_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the knockout pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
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


func test_the_clean_registry_reads_seven_predicates() -> void:
	var counts := KnockoutConstraints.registry_counts()
	assert_eq(int(counts["total"]), 7, "the registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(KnockoutConstraints.checked_ids().size(), 7,
		"the oracle checks seven predicates, the takers law included")


func test_a_cups_and_uefa_save_is_green() -> void:
	var season := _fresh("clean_knockout")
	assert_true(season != null, "the save did not open")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 7, "the clean scan did not run every predicate")


func test_a_pens_only_round_records_its_kicks_and_stays_green() -> void:
	var season := _fresh("pens_only")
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


func test_the_engine_shootout_obeys_the_takers_law() -> void:
	var state := _taker_state()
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
	var state := _taker_state()
	var kicks: Array = state.get("kicks", [])
	assert_gte(kicks.size(), 3, "the engine shootout took too few kicks")
	(kicks[2] as Dictionary)["player_id"] = int((kicks[0] as Dictionary)["player_id"])
	var report := KnockoutConstraints.scan("shootout", state)
	assert_true(_ids(report).has("C-KO-04"),
		"a repeated taker went unreported (got %s)" % str(_ids(report)))


func test_the_takers_law_answers_for_itself() -> void:
	var state := _taker_state()
	var clean := KnockoutTakersLaw.shootout_findings(state)
	assert_true(clean.is_empty(), "a lawful shootout tripped %s" % str(clean))
	var kicks: Array = state.get("kicks", [])
	assert_gte(kicks.size(), 3, "the engine shootout took too few kicks")
	(kicks[2] as Dictionary)["player_id"] = int((kicks[0] as Dictionary)["player_id"])
	var breached := KnockoutTakersLaw.shootout_findings(state)
	assert_eq(breached.size(), 1, "a repeated taker went unreported by the law itself")
	var item := breached[0] as Dictionary
	assert_eq(str(item.get("id", "")), "C-KO-04", "the law named another breach id")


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


func _taker_state(seed_value: int = 4702) -> Dictionary:
	var eng := MatchEngine.new(seed_value)
	eng.requires_winner = true
	eng.extra_time_allowed = false
	eng._begin_shootout()
	var guard := 0
	while not eng.shootout_done and guard < 40:
		guard += 1
		eng._take_shootout_kick()
	return KnockoutConstraints.shootout_state(eng)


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
	var state := _taker_state()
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


func _level_engine(seed_value: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_value)
	eng.requires_winner = true
	eng.score = [0, 0]
	eng.teams[0]["score"] = 0
	eng.teams[1]["score"] = 0
	return eng


func _has_event(eng, kind: String) -> bool:
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			return true
	return false


func test_a_straight_to_pens_round_takes_kicks_at_ninety() -> void:
	var eng := _level_engine(301)
	eng.extra_time_allowed = false
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "shootout", "a pens-only round did not take kicks at ninety")
	assert_eq(eng.half, 2, "a pens-only round still played extra time")
	assert_false(_has_event(eng, "extra_time"), "a pens-only round called extra time")
	assert_true(_has_event(eng, "shootout_start"), "the shootout was not announced")


func test_a_round_that_allows_extra_time_still_breaks_for_it() -> void:
	var eng := _level_engine(302)
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "et_break", "an extra-time round skipped the break")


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
	var eng := _level_engine(303)
	eng._begin_shootout()
	for side in range(2):
		var ids: Array = eng.shootout_ids[side]
		assert_gte(ids.size(), 2, "a side named too few takers")
		var keeper = eng._gk_of(side)
		assert_eq(int(ids[ids.size() - 1]), int(keeper.id), "the keeper was not the last taker")
	assert_eq(int(eng.shootout_limit), MatchEngine.new(1).shootout_limit,
		"a full side did not get the five-kick round")


func test_a_short_side_takes_no_extra_kick() -> void:
	var eng := _level_engine(304)
	var left := 0
	for p in eng.players:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			left += 1
			if left > 3:
				p.sent_off = true
	eng._begin_shootout()
	assert_eq(int(eng.shootout_limit), 4, "the short side was still billed five kicks")
	assert_false(LeagueShootout.decided([3, 3], [4, 4], 4), "a level short shootout was called")
	assert_true(LeagueShootout.decided([4, 3], [4, 4], 4), "a decided short shootout was not called")
	assert_true(LeagueShootout.decided([0, 3], [4, 4], 4), "a decided short shootout was not called")


func test_one_chance_law_for_both_paths() -> void:
	assert_eq(LeagueShootout.chance(50.0), 0.82, "the shared conversion law moved")
	assert_eq(LeagueShootout.chance(-200.0), 0.55, "the low floor moved")
	assert_eq(LeagueShootout.chance(0.0), 0.74, "the unboosted conversion moved")
	assert_eq(LeagueShootout.chance(200.0), 0.94, "the high ceiling moved")


func test_extra_time_goals_come_from_the_engine() -> void:
	var eng := _level_engine(305)
	eng.et_grant_done = true
	eng.regulation_score = [1, 0]
	eng.score = [2, 1]
	assert_true(eng.extra_time_played(), "the engine forgot it played extra time")
	assert_eq(eng.extra_time_goals(), [1, 1], "the extra-time goals were redrawn")
	var league := _level_engine(306)
	league.score = [1, 0]
	assert_false(league.extra_time_played(), "a league match claimed extra time")
	assert_eq(league.extra_time_goals(), [0, 0], "a league match invented extra-time goals")


func test_a_snapshot_keeps_the_rounds_decider() -> void:
	var eng := _level_engine(307)
	eng.extra_time_allowed = false
	eng.regulation_score = [0, 0]
	var snap := eng.to_dict()
	var other := MatchEngine.new(2, "ENG-MUN1", "ENG-MCI1")
	other.from_dict(snap)
	assert_false(other.extra_time_allowed, "the snapshot lost the pens-only rule")
	assert_eq(other.regulation_score, [0, 0], "the snapshot lost the ninety-minute score")


func test_an_unknown_tie_reads_as_level() -> void:
	assert_true(LeagueTieStore.aggregate_level("", "R16", 0), "a blank competition was not level")
	assert_true(LeagueTieStore.aggregate_level("UCL", "", 0), "a blank round was not level")
	assert_true(LeagueTieStore.aggregate_level("UCL", "R16", -1), "a missing tie index was not level")


func test_the_tie_store_covers_its_peeled_edges() -> void:
	var season := _fresh("tie_store_edges")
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
