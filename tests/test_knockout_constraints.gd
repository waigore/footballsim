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


func test_the_clean_registry_reads_four_predicates() -> void:
	var counts := KnockoutConstraints.registry_counts()
	assert_eq(int(counts["total"]), 4, "the registry should hold four predicates")
	assert_eq(int(counts["checked"]), 3, "three predicates carry a live oracle tier")
	assert_eq(int(counts["deferred"]), 1, "the takers law is model-ahead until the oracle lands")
	assert_eq(KnockoutConstraints.checked_ids().size(), 3,
		"the oracle checks three predicates; the takers law rides fuzz and Alloy")


func test_a_cups_and_uefa_save_is_green() -> void:
	var season := _fresh("clean_knockout")
	assert_true(season != null, "the save did not open")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 3, "the clean scan did not run every live predicate")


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
	for name in ["redrawn_decider", "decider_on_first_leg", "reading_disagrees"]:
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


func test_rollover_dispatches_the_knockout_domain() -> void:
	assert_eq(KnockoutConstraints.deferred().size(), 0,
		"the oracle DEFERRED table stays empty for model-ahead gaps")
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