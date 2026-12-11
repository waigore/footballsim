extends GdToolsTest


const PLANT_PATH := "res://data/substitutions_plants.json"
var SAVE_DIR := TestScratch.dir("saves_substitutions_676")
var CACHE_DIR := TestScratch.dir("cache_substitutions_676")
const SEED := 6674
const COMP := "PL"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	SubstitutionsConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_sub_pristine", "generated", "fixture_days", SEED,
		[COMP], false)
	assert_not_null(built, "the substitutions pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	SubstitutionsConstraints.assert_on_breach = true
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
	assert_true(pristine_ready, "the substitutions pristine season was never snapped")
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


func _base() -> Dictionary:
	return {
		"named": 9, "changes": 5, "stoppages": 3,
		"bench_named": 9, "subs_made": 0, "sub_limit": 5, "subs_left": 5,
		"windows_used": 0, "window_limit": 3,
		"extra_time": false, "et_extra_sub": true, "et_extra_opportunity": true,
		"et_grant_changes": 0, "et_grant_windows": 0,
		"injuries": 0, "injury_subs": 0, "players_on": 11,
		"emergency_gk_window": false, "concussion_extra": false,
		"keeper_on": true, "cover_kind": "", "cover_changes": 0, "cover_windows": 0,
		"pick_for_gk": false, "pick_family_matched": true, "pick_rank_ok": true,
		"pick_reentered": false, "pick_unused_outfield": false, "pick_off_role": "",
		"injury_cause": "", "injury_replaced": false, "injury_changes": 0,
		"injury_windows": 0, "injury_open_play": false, "injury_token_advanced": false,
		"injury_keeper": false, "injury_cover_kind": "", "injury_same_group_empty": false,
		"injury_unused_outfield": false, "injury_played_short": false,
		"injury_stand_in_possible": false, "fatigue_open_play": true,
		"fatigue_picked_keeper": false, "foul_victim_matches": true,
	}


func test_the_clean_registry_reads_nine_predicates() -> void:
	var counts := SubstitutionsConstraints.registry_counts()
	assert_eq(int(counts["total"]), 9, "the registry should hold nine predicates")
	assert_eq(int(counts["checked"]), 9, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(SubstitutionsConstraints.checked_ids().size(), 9,
		"every tiered predicate needs a check")


func test_a_clean_kickoff_full_time_and_extra_time_are_green() -> void:
	for scope in ["kickoff", "full_time", "et_start", "removal", "selection", "injury",
			"injury_cause"]:
		var report := SubstitutionsConstraints.audit(scope, _base())
		assert_true(bool(report.get("ok", false)),
			"%s reported %s" % [scope, JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 9, "%s did not run every predicate" % scope)


func test_the_state_of_a_real_team_matches_the_bench_rules() -> void:
	var season := _fresh("real_team")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[COMP]).get("id", ""))
	assert_true(club != "", "the save holds no club")
	var rules := MatchBenchRules.for_fixture(COMP, "", 1)
	var state := SubstitutionsConstraints.state_of(TeamData.get_team(club), rules)
	assert_true(SubstitutionsConstraints.audit("kickoff", state).get("ok", false),
		"a real kickoff state breached")
	assert_eq(int(state.get("changes", 0)), int(rules.get("changes", 5)),
		"state_of lost the change limit")


func test_a_planted_counter_breach_trips_its_predicate() -> void:
	for name in ["bench_over_cap", "sixth_change", "extra_window", "double_window_stoppage",
			"injury_left_on", "et_grant_too_big", "emergency_gk_window", "keeperless_goal",
			"stand_in_change", "bench_keeper_window", "injury_short_with_bench",
			"open_play_knock_reuses_stoppage", "keeper_injury_spends_window",
			"bench_pick_reentry", "bench_pick_rank_inverted", "fatigue_in_closed_play",
			"fatigue_keeps_keeper", "foul_hits_wrong_player"]:
		_probe(name)


func test_a_short_side_with_no_window_is_not_an_injury_breach() -> void:
	var state := _base()
	state["windows_used"] = 3
	state["subs_left"] = 2
	state["players_on"] = 10
	state["injuries"] = 1
	state["injury_subs"] = 0
	state["injury_replaced"] = false
	state["injury_same_group_empty"] = true
	state["injury_unused_outfield"] = true
	state["injury_played_short"] = true
	state["injury_can_replace"] = false
	var report := SubstitutionsConstraints.audit("injury", state)
	assert_true(bool(report.get("ok", false)),
		"a side short with no window left was flagged: %s" % JSON.stringify(report.get("breaches")))
	state["injury_can_replace"] = true
	var breach := SubstitutionsConstraints.audit("injury", state)
	assert_true(_ids(breach).has("C-SUB-04"), "a replaceable short side passed")


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/substitutions_constraints.json"))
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
		if not SubstitutionsConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := SubstitutionsConstraints.audit("moon", _base())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("substitutions", [{"id": "C-SUB-99", "detail": "x"}])
	ConstraintOracles.record("substitutions", [{"id": "C-SUB-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("substitutions").size(), 1,
		"a repeated breach was recorded twice")
	for index in range(ConstraintOracles.CAP + 4):
		ConstraintOracles.record("substitutions",
			[{"id": "C-SUB-%02d" % index, "detail": "x"}])
	assert_lte(ConstraintOracles.breaches_for("substitutions").size(), ConstraintOracles.CAP,
		"the breach log did not cap per domain")
	ConstraintOracles.clear_domain("substitutions")
	assert_eq(ConstraintOracles.breaches_for("substitutions").size(), 0, "the log did not clear")


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "kickoff")
	var clean := SubstitutionsConstraints.audit(scope, _base())
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _base()
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := SubstitutionsConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
