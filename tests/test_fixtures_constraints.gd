extends GdToolsTest


const PLANT_PATH := "res://data/fixtures_plants.json"
var SAVE_DIR := TestScratch.dir("saves_fixtures_676")
var CACHE_DIR := TestScratch.dir("cache_fixtures_676")
const SEED := 4242

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	FixturesConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_fix_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the fixtures pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	FixturesConstraints.assert_on_breach = true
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
	assert_true(pristine_ready, "the fixtures pristine season was never snapped")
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


func test_the_clean_registry_reads_two_predicates() -> void:
	var counts := FixturesConstraints.registry_counts()
	assert_eq(int(counts["total"]), 2, "the registry should hold two predicates")
	assert_eq(int(counts["checked"]), 2, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(FixturesConstraints.checked_ids().size(), 2,
		"every tiered predicate needs a check")


func test_a_real_cups_and_uefa_save_is_green() -> void:
	var season := _fresh("clean_fixtures")
	assert_true(season != null, "the save did not open")
	var report := FixturesConstraints.scan("fixtures")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 2, "the clean scan did not run every predicate")
	var fixtures := int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture;").get("n", 0))
	assert_gt(fixtures, 380, "the save holds no cup and UEFA fixtures")


func test_a_planted_schedule_breach_trips_its_predicate() -> void:
	for name in ["duplicate_key", "same_date_clash"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in ConstraintPlants.all(PLANT_PATH):
		if ConstraintPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/fixtures_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in ConstraintPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in ConstraintPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not FixturesConstraints.SCOPES.has(ConstraintPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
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


func _probe(name: String) -> void:
	var spec := ConstraintPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var clean := FixturesConstraints.scan("fixtures")
	for raw_id in ConstraintPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean save already reported %s" % raw_id)
	ConstraintPlants.apply_sql(spec)
	var after := FixturesConstraints.scan("fixtures")
	for raw_id in ConstraintPlants.expected(spec):
		if ConstraintPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
