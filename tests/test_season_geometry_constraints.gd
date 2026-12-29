extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_geometry_672")
var CACHE_DIR := TestScratch.dir("cache_geometry_672")
var FIX_SAVE_DIR := TestScratch.dir("saves_fixtures_676")
var FIX_CACHE_DIR := TestScratch.dir("cache_fixtures_676")
const PLANT_PATH := "res://data/season_geometry_plants.json"
const FIX_PLANT_PATH := "res://data/fixtures_plants.json"
const SEED := 6672
const FIX_SEED := 4242
const COMPS := ["PL", "CH"]
const FUZZ_ITERATIONS := 30

var opened: Array = []
var pristine_ready := false
var fix_pristine_ready := false


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	FixturesConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonCore.create("_geometry_pristine", "generated", "fixture_days", SEED,
		COMPS, false)
	assert_not_null(built, "the geometry pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true
	PLDatabase.cache_dir = FIX_CACHE_DIR
	TestScratch.save_dir = FIX_SAVE_DIR
	var fix := LeagueSeasonCore.create("_fix_pristine", "generated", "fixture_days", FIX_SEED,
		["PL"], true, [], true)
	assert_not_null(fix, "the fixtures pristine season was not created")
	TestSeasonMint.snapshot(fix, FIX_SAVE_DIR)
	fix.close()
	fix_pristine_ready = true


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	SeasonGeometryConstraints.audit_enabled = false
	FixturesConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeasonCore).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(FIX_SAVE_DIR)
	TestScratch.clear(FIX_CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonCore:
	assert_true(pristine_ready, "the geometry pristine season was never snapped")
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fix_fresh(name: String) -> LeagueSeasonCore:
	assert_true(fix_pristine_ready, "the fixtures pristine season was never snapped")
	TestScratch.save_dir = FIX_SAVE_DIR
	PLDatabase.cache_dir = FIX_CACHE_DIR
	var season := TestSeasonMint.restore(FIX_SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _pl_club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
		"id", ""))


func test_the_clean_registry_reads_six_predicates_with_no_deferral() -> void:
	var counts := SeasonGeometryConstraints.registry_counts()
	assert_eq(int(counts["total"]), 31, "the registry should hold thirty-one predicates")
	assert_eq(int(counts["checked"]), 31, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(SeasonGeometryConstraints.checked_ids().size(), 31,
		"every tiered predicate needs a check")


func test_every_scope_is_green_on_a_clean_season() -> void:
	var season := _fresh("clean")
	for scope in SeasonGeometryConstraints.SCOPES:
		var report := SeasonGeometryConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the clean %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 31, "the %s scan did not run every predicate"
			% str(scope))


func test_the_greek_pair_and_cup_field_scan_clean_and_catch_drift() -> void:
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	var season := LeagueSeasonCore.create("_greece_geometry", "generated", "fixture_days", 1886,
		["GSL", "GSL2"], true, ["Greece"])
	assert_not_null(season, "the Greek geometry season was not created")
	opened.append(season)
	assert_eq(GeometryPyramidScopes.balance_breaches(["GSL", "GSL2"]).size(), 0,
		"the Greek direct swap is unbalanced")
	var clean := GeometryCupScopes.cup_breaches()
	assert_eq(clean.size(), 0, "the clean Greek cup field reported %s"
		% JSON.stringify(clean))
	var slot := str(PLDatabase.row(
		"SELECT member_id FROM competition_member WHERE competition_id = 'GFC' "
		+ "AND member_kind = 'club' AND role = 'R1' ORDER BY member_id LIMIT 1;").get(
		"member_id", ""))
	var filial := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'GSL2' AND reserve_of <> '' "
		+ "AND stub = 0 ORDER BY id LIMIT 1;").get("id", ""))
	assert_true(slot != "" and filial != "", "the Greek cup field or reserve side is missing")
	PLDatabase.execute(
		"UPDATE competition_member SET member_id = ? WHERE competition_id = 'GFC' "
		+ "AND member_id = ?;", [filial, slot])
	PLDatabase.invalidate_caches()
	var drifted := GeometryCupScopes.cup_breaches()
	var found_filial := false
	for item in drifted:
		if str((item as Dictionary).get("detail", "")).contains("reserve side"):
			found_filial = true
	assert_true(found_filial, "a reserve side in the Greek cup field was not caught")
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = 'GFC' AND member_id = ?;",
		[filial])
	PLDatabase.invalidate_caches()
	var short := GeometryCupScopes.cup_breaches()
	var found_short := false
	for item in short:
		if str((item as Dictionary).get("detail", "")).contains("50-club field"):
			found_short = true
	assert_true(found_short, "a short Greek cup field was not caught")


func test_a_drifted_domestic_projection_is_caught() -> void:
	var report := SeasonGeometryConstraints.scan("projection", {
		"rollover": ["PLACEHOLDER-CLUB|CH"], "projected": ["PLACEHOLDER-CLUB|PL"]})
	assert_false(bool(report.get("ok", true)), "a drifted domestic projection read green")
	assert_eq(int(report.get("count", 0)), 2, "the drift did not report both sides")


func test_a_moved_league_member_trips_the_membership_count() -> void:
	var season := _fresh("member_moved")
	var club := _pl_club()
	PLDatabase.execute("UPDATE club SET competition_id = 'CH' WHERE id = ?;", [club])
	PLDatabase.invalidate_caches()
	var report := SeasonGeometryConstraints.scan("league")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_MEMBERSHIP),
		"a moved league member was not reported")


func test_a_second_live_european_entry_is_reported() -> void:
	var season := _fresh("europe")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "SELECT 'UEL', 'club', member_id, 'LP' FROM competition_member "
		+ "WHERE competition_id = 'UCL' AND member_kind = 'club' AND role = 'LP' LIMIT 1;")
	PLDatabase.invalidate_caches()
	var report := SeasonGeometryConstraints.scan("europe")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_EUROPE),
		"a second live European entry was not reported")


func test_a_club_outside_the_pyramid_is_reported() -> void:
	var season := _fresh("outside")
	PLDatabase.execute("UPDATE club SET competition_id = 'ZZ' WHERE id = ?;", [_pl_club()])
	PLDatabase.invalidate_caches()
	var report := SeasonGeometryConstraints.scan("league")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_DEEPEST),
		"a club outside every league tier was not reported")


func test_an_unbalanced_pyramid_is_reported() -> void:
	var season := _fresh("unbalanced")
	PLDatabase.execute(
		"UPDATE league_rules SET relegation_places = relegation_places + 1 "
		+ "WHERE competition_id = 'PL';")
	var report := SeasonGeometryConstraints.scan("pyramid")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_BALANCE),
		"an unbalanced promotion and relegation pair was not reported")


func test_a_cup_double_entry_is_reported() -> void:
	var season := _fresh("cup")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "SELECT 'FAC', 'club', member_id, 'R3' FROM competition_member "
		+ "WHERE competition_id = 'FAC' AND member_kind = 'club' AND role = 'R1' LIMIT 1;")
	PLDatabase.invalidate_caches()
	var report := SeasonGeometryConstraints.scan("cup")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_CUP),
		"a cup double entry was not reported")


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh("probe_" + name)
	var scope := TestPlants.scope(spec, "league")
	var expected := TestPlants.expected(spec)
	var pre := _ids(SeasonGeometryConstraints.scan(scope))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	TestPlants.apply_sql(spec)
	PLDatabase.invalidate_caches()
	var after := _ids(SeasonGeometryConstraints.scan(scope))
	for raw_id in expected:
		if TestPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["league_member_moved", "second_european_entry", "club_out_of_pyramid",
			"pyramid_unbalanced", "cup_double_entry", "fac_early_round_lower",
			"turkey_ladder_geometry", "danish_cup_r2_same_league",
			"danish_cup_qf_wrong_winner", "swiss_duplicate_lie_club", "israel_cup_field"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/season_geometry_constraints.json"))
	var known: Array = []
	var deferred: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
		if (entry.get("tiers", []) as Array).is_empty():
			deferred.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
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
		if not SeasonGeometryConstraints.SCOPES.has(TestPlants.scope(spec, "league")):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := SeasonGeometryConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_the_audit_hook_skips_when_idle_and_runs_when_enabled() -> void:
	var season := _fresh("audit")
	SeasonGeometryConstraints.audit_enabled = false
	var idle := SeasonGeometryConstraints.after_geometry()
	assert_true(bool(idle.get("skipped", false)), "the idle audit did not skip")
	SeasonGeometryConstraints.audit_enabled = true
	var report := SeasonGeometryConstraints.after_geometry()
	assert_true(report.has("ok"), "the enabled audit returned no report")
	assert_true(bool(report.get("ok", false)),
		"a clean season reported %s" % JSON.stringify(report.get("breaches")))
	SeasonGeometryConstraints.audit_enabled = false


func test_the_breach_log_dedupes_caps_and_clears() -> void:
	var season := _fresh("breach_log")
	SeasonGeometryConstraints.clear()
	SeasonGeometryConstraints.scan("league")
	ConstraintOracles.record(SeasonGeometryConstraints.DOMAIN,
		[{"id": "C-GEOM-99", "detail": "x"}])
	ConstraintOracles.record(SeasonGeometryConstraints.DOMAIN,
		[{"id": "C-GEOM-99", "detail": "x"}])
	var once := SeasonGeometryConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-GEOM-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(SeasonGeometryConstraints.CAP + 4):
		ConstraintOracles.record(SeasonGeometryConstraints.DOMAIN,
			[{"id": "C-GEOM-C%02d" % index, "detail": "x"}])
	assert_lte(SeasonGeometryConstraints.breaches().size(), SeasonGeometryConstraints.CAP,
		"the breach log did not cap")
	SeasonGeometryConstraints.clear()
	assert_eq(SeasonGeometryConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(SeasonGeometryConstraints.deferred().size(), 0, "the domain defers nothing")


func test_the_breach_log_lives_under_the_shared_namespaced_key() -> void:
	var season := _fresh("shared_breach")
	ConstraintOracles.clear()
	ConstraintOracles.record(SeasonGeometryConstraints.DOMAIN,
		[{"id": "C-GEOM-98", "detail": "x"}])
	var parsed: Variant = JSON.parse_string(str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = ?;",
		[ConstraintBreaches.META_KEY]).get("value", "{}")))
	assert_true(parsed is Dictionary, "the shared breach log is not an object")
	assert_true((parsed as Dictionary).has("season-geometry:C-GEOM-98"),
		"the breach was not named under season-geometry:")
	assert_eq(ConstraintOracles.breaches_for("season-geometry").size(), 1,
		"the seam does not read the geometry breach")
	assert_true(PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;",
		["season_geometry_constraint_breaches"]).is_empty(),
		"the domain still writes its own breach key")
	ConstraintOracles.clear()


func test_a_dutch_playoff_pair_counts_its_extra_drop() -> void:
	var season := _fresh("dutch_pair")
	PLDatabase.execute("UPDATE league_rules SET playoff_format = 'dutch_nacompetitie', "
		+ "promotion_places = 2 WHERE competition_id = 'CH';")
	PLDatabase.execute("UPDATE league_rules SET relegation_places = 1, "
		+ "relegation_playoff_places = 2 WHERE competition_id = 'PL';")
	var balanced := SeasonGeometryConstraints.scan("pyramid")
	assert_false(_ids(balanced).has(SeasonGeometryConstraints.ID_BALANCE),
		"the dutch pair counted the extra drop twice: %s"
		% JSON.stringify(balanced.get("breaches")))
	PLDatabase.execute("UPDATE league_rules SET relegation_playoff_places = 0 "
		+ "WHERE competition_id = 'PL';")
	var unbalanced := SeasonGeometryConstraints.scan("pyramid")
	assert_true(_ids(unbalanced).has(SeasonGeometryConstraints.ID_BALANCE),
		"the dutch pair hid a promotion mismatch")


func test_period_rules_count_the_period_entrants() -> void:
	var season := _fresh("periods")
	PLDatabase.execute("UPDATE league_rules SET period_rounds = '1-6' "
		+ "WHERE competition_id = 'CH';")
	var report := SeasonGeometryConstraints.scan("pyramid")
	assert_false(_ids(report).has(SeasonGeometryConstraints.ID_PERIODS),
		"a one-period shape under-counted its entrants: %s"
		% JSON.stringify(report.get("breaches")))


func test_the_scope_collector_fails_closed_on_an_unknown_name() -> void:
	assert_eq(SeasonGeometryConstraintScopes.collect("moon").size(), 0,
		"an unknown scope collected breaches")


func test_the_scope_reads_leagues_when_no_competition_is_active() -> void:
	var season := _fresh("inactive")
	PLDatabase.execute("UPDATE save_competition SET active = 0;")
	var leagues := LeagueGeometryScopes.active_leagues()
	assert_true(leagues.has("PL"), "the inactive save lost its league tiers")


func test_a_settled_multi_tier_season_keeps_the_membership_invariants() -> void:
	var season := _fresh("settled")
	TestSeasonMint.mark_finished(season)
	SeasonSettle.apply(season)
	PLDatabase.invalidate_caches()
	for scope in ["league", "europe", "pyramid"]:
		var report := SeasonGeometryConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the settled %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])


func _clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _pick(competition_id: String, rng: RandomNumberGenerator) -> String:
	var ids := _clubs(competition_id)
	return str(ids[rng.randi_range(0, ids.size() - 1)])


func _swap(up: String, down: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("UPDATE club SET competition_id = 'CH' WHERE id = ?;", [up])
	PLDatabase.execute("UPDATE club SET competition_id = 'PL' WHERE id = ?;", [down])
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()


func test_balanced_swaps_keep_the_membership_invariants() -> void:
	var season := _fresh("fuzz_swaps")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for iteration in range(FUZZ_ITERATIONS):
		_swap(_pick("PL", rng), _pick("CH", rng))
		var report := SeasonGeometryConstraints.scan("league")
		assert_true(bool(report.get("ok", false)),
			"balanced swap %d reported %s" % [iteration, JSON.stringify(report.get("breaches"))])


func test_drawn_cup_rounds_keep_the_first_club_drawn_home() -> void:
	_fresh("fuzz_host")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var top := _clubs("PL")
	var low := _clubs("CH")
	assert_true(not top.is_empty() and not low.is_empty(), "the fuzz has no tier pair")
	for iteration in range(FUZZ_ITERATIONS):
		var high := str(top[rng.randi_range(0, top.size() - 1)])
		var under := str(low[rng.randi_range(0, low.size() - 1)])
		for round_id in ["R1", "R5"]:
			assert_eq(CupHosting.host_order("FAC", str(round_id), high, under), [high, under],
				"iteration %d: the FA Cup %s swapped the first club drawn" % [iteration, round_id])
			assert_eq(CupHosting.host_order("FAC", str(round_id), under, high), [under, high],
				"iteration %d: the FA Cup %s moved the first club drawn" % [iteration, round_id])
		assert_eq(CupHosting.host_order("EFLC", "R1", high, under), [under, high],
			"iteration %d: the Carabao first round stopped hosting the lower club" % iteration)


func test_a_lopsided_move_is_caught() -> void:
	var season := _fresh("fuzz_lopsided")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var club := _pick("PL", rng)
	PLDatabase.execute("UPDATE club SET competition_id = 'CH' WHERE id = ?;", [club])
	PLDatabase.invalidate_caches()
	var report := SeasonGeometryConstraints.scan("league")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_MEMBERSHIP),
		"a lopsided move was not reported")


func test_the_spanish_cascade_swaps_equal_sizes() -> void:
	var built := LeagueSeasonCore.create("_geometry_fuzz_spain", "generated", "fixture_days", SEED,
		["LL", "LL2", "LL3", "LL4"], false)
	assert_not_null(built, "the Spanish cascade fuzz season was not created")
	opened.append(built)
	var report := SeasonGeometryConstraints.scan("pyramid")
	assert_false(_ids(report).has(SeasonGeometryConstraints.ID_SPAIN),
		"a fresh Spanish cascade breached C-GEOM-09: %s" % JSON.stringify(report.get("breaches")))
	var spec := TestPlants.plant(PLANT_PATH, "spain_pyramid_unbalanced")
	assert_true(not spec.is_empty(), "the corpus lost its Spain plant")
	TestPlants.apply_sql(spec)
	PLDatabase.invalidate_caches()
	var drifted := SeasonGeometryConstraints.scan("pyramid")
	assert_true(_ids(drifted).has(SeasonGeometryConstraints.ID_SPAIN),
		"the Spain plant did not report C-GEOM-09")


func test_the_clean_registry_reads_two_predicates() -> void:
	var counts := FixturesConstraints.registry_counts()
	assert_eq(int(counts["total"]), 2, "the registry should hold two predicates")
	assert_eq(int(counts["checked"]), 2, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(FixturesConstraints.checked_ids().size(), 2,
		"every tiered predicate needs a check")


func test_a_real_cups_and_uefa_save_is_green() -> void:
	var season := _fix_fresh("clean_fixtures")
	assert_true(season != null, "the save did not open")
	var report := FixturesConstraints.scan("fixtures")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 2, "the clean scan did not run every predicate")
	var fixtures := int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture;").get("n", 0))
	assert_gt(fixtures, 380, "the save holds no cup and UEFA fixtures")


func test_a_planted_schedule_breach_trips_its_predicate() -> void:
	for name in ["duplicate_key", "same_date_clash"]:
		_fix_probe(name)


func test_fix_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(FIX_PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_fix_probe(str(controls[0]))


func test_fix_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/fixtures_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(FIX_PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not FixturesConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_fix_an_unknown_scope_fails_closed() -> void:
	var report := FixturesConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("fixtures", [{"id": "C-FIX-99", "detail": "x"}])
	ConstraintOracles.record("fixtures", [{"id": "C-FIX-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("fixtures").size(), 1,
		"a repeated breach was recorded twice")
	for index in range(ConstraintOracles.CAP + 4):
		ConstraintOracles.record("fixtures", [{"id": "C-FIX-%02d" % index, "detail": "x"}])
	assert_lte(ConstraintOracles.breaches_for("fixtures").size(), ConstraintOracles.CAP,
		"the breach log did not cap per domain")
	ConstraintOracles.clear_domain("fixtures")
	assert_eq(ConstraintOracles.breaches_for("fixtures").size(), 0, "the log did not clear")


func _fix_probe(name: String) -> void:
	var spec := TestPlants.plant(FIX_PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fix_fresh("probe_" + name)
	var clean := FixturesConstraints.scan("fixtures")
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean save already reported %s" % raw_id)
	TestPlants.apply_sql(spec)
	var after := FixturesConstraints.scan("fixtures")
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
