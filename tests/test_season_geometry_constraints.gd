extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_geometry_672")
var CACHE_DIR := TestScratch.dir("cache_geometry_672")
const PLANT_PATH := "res://data/season_geometry_plants.json"
const SEED := 6672
const COMPS := ["PL", "CH"]

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_geometry_pristine", "generated", "fixture_days", SEED,
		COMPS, false)
	assert_not_null(built, "the geometry pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	SeasonGeometryConstraints.audit_enabled = false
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
	assert_true(pristine_ready, "the geometry pristine season was never snapped")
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


func _pl_club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
		"id", ""))


func test_the_clean_registry_reads_six_predicates_with_no_deferral() -> void:
	var counts := SeasonGeometryConstraints.registry_counts()
	assert_eq(int(counts["total"]), 10, "the registry should hold ten predicates")
	assert_eq(int(counts["checked"]), 10, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(SeasonGeometryConstraints.checked_ids().size(), 10,
		"every tiered predicate needs a check")


func test_every_scope_is_green_on_a_clean_season() -> void:
	var season := _fresh("clean")
	for scope in SeasonGeometryConstraints.SCOPES:
		var report := SeasonGeometryConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the clean %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 10, "the %s scan did not run every predicate"
			% str(scope))


func test_a_moved_league_member_trips_the_membership_count() -> void:
	var season := _fresh("member_moved")
	var club := _pl_club()
	PLDatabase.execute("UPDATE club SET competition_id = 'CH' WHERE id = ?;", [club])
	PLRepository.shared().invalidate()
	var report := SeasonGeometryConstraints.scan("league")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_MEMBERSHIP),
		"a moved league member was not reported")


func test_a_second_live_european_entry_is_reported() -> void:
	var season := _fresh("europe")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "SELECT 'UEL', 'club', member_id, 'LP' FROM competition_member "
		+ "WHERE competition_id = 'UCL' AND member_kind = 'club' AND role = 'LP' LIMIT 1;")
	PLRepository.shared().invalidate()
	var report := SeasonGeometryConstraints.scan("europe")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_EUROPE),
		"a second live European entry was not reported")


func test_a_club_outside_the_pyramid_is_reported() -> void:
	var season := _fresh("outside")
	PLDatabase.execute("UPDATE club SET competition_id = 'ZZ' WHERE id = ?;", [_pl_club()])
	PLRepository.shared().invalidate()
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
	PLRepository.shared().invalidate()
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
	PLRepository.shared().invalidate()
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
			"pyramid_unbalanced", "cup_double_entry", "fac_early_round_lower"]:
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
	SeasonGeometryConstraints._record([{"id": "C-GEOM-99", "detail": "x"}])
	SeasonGeometryConstraints._record([{"id": "C-GEOM-99", "detail": "x"}])
	var once := SeasonGeometryConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-GEOM-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(SeasonGeometryConstraints.CAP + 4):
		SeasonGeometryConstraints._record([{"id": "C-GEOM-C%02d" % index, "detail": "x"}])
	assert_lte(SeasonGeometryConstraints.breaches().size(), SeasonGeometryConstraints.CAP,
		"the breach log did not cap")
	SeasonGeometryConstraints.clear()
	assert_eq(SeasonGeometryConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(SeasonGeometryConstraints.deferred().size(), 0, "the domain defers nothing")


func test_the_breach_log_lives_under_the_shared_namespaced_key() -> void:
	var season := _fresh("shared_breach")
	ConstraintOracles.clear()
	SeasonGeometryConstraints._record([{"id": "C-GEOM-98", "detail": "x"}])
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
	var leagues := SeasonGeometryConstraintScopes.active_leagues()
	assert_true(leagues.has("PL"), "the inactive save lost its league tiers")


func test_a_settled_multi_tier_season_keeps_the_membership_invariants() -> void:
	var season := _fresh("settled")
	TestSeasonMint.mark_finished(season)
	SeasonSettle.apply(season)
	PLRepository.shared().invalidate()
	for scope in ["league", "europe", "pyramid"]:
		var report := SeasonGeometryConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the settled %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
