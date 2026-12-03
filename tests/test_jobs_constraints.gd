extends GdToolsTest


const PLANT_PATH := "res://data/jobs_plants.json"
var SAVE_DIR := TestScratch.dir("saves_jobs_c_1015")
var CACHE_DIR := TestScratch.dir("cache_jobs_c_1015")
const SEED := 1016
const PRISTINE := "jobs_c_pristine.sqlite"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	JobsConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_jobs_c_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the jobs constraint pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	pristine_ready = true


func after_all() -> void:
	JobsConstraints.assert_on_breach = false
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
	assert_true(pristine_ready, "the jobs constraint pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _apply(plant: Dictionary) -> void:
	for statement in plant.get("sql", []):
		PLDatabase.execute(str(statement))


func test_the_registry_reads_nine_predicates() -> void:
	var counts := JobsConstraints.registry_counts()
	assert_eq(int(counts["total"]), 9, "the registry should hold nine predicates")
	assert_eq(int(counts["checked"]), 9, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(JobsConstraints.checked_ids().size(), 9, "every tiered predicate needs a check")


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/jobs_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	var controls := 0
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		if TestPlants.miss(spec):
			controls += 1
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not JobsConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	if controls == 0:
		problems.append("the corpus holds no must-miss control")
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_the_clean_scan_reads_every_predicate() -> void:
	var season := _fresh("clean")
	var report := JobsConstraints.scan("world", {})
	assert_true(bool(report.get("ok", false)),
		"a clean season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 9, "the clean scan did not run every predicate")
	assert_true(not season.save.meta.is_empty(), "the season did not open")


func test_an_unknown_scope_fails_closed() -> void:
	var report := JobsConstraints.scan("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_the_seat_plant_trips_the_seat_predicate() -> void:
	var season := _fresh("seat_plant")
	_apply(TestPlants.plant(PLANT_PATH, "seat_removed"))
	var report := JobsConstraints.scan("seated", {})
	assert_true(_ids(report).has("C-JOB-01"), "a missing seat was not reported")
	assert_true(not season.save.meta.is_empty(), "the season did not open")


func test_the_contract_plant_trips_the_employment_predicate() -> void:
	var season := _fresh("contract_plant")
	_apply(TestPlants.plant(PLANT_PATH, "double_contract"))
	var report := JobsConstraints.scan("appoint", {})
	assert_true(_ids(report).has("C-JOB-02"), "a double contract was not reported")
	assert_true(not season.save.meta.is_empty(), "the season did not open")


func test_the_stamp_plant_trips_the_accrual_predicate() -> void:
	var season := _fresh("stamp_plant")
	var fx: Dictionary = season.record.fixtures.pending_upto(
		season.save.current_date())[0]
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	JobCareer.stamp(fixture_id, home, away)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE id = ?;", [fixture_id])
	JobCareer.accrue(fixture_id, home, away, 1, 0, "")
	_apply(TestPlants.plant(PLANT_PATH, "stamp_mismatch"))
	var report := JobsConstraints.scan("accrue", {})
	assert_true(_ids(report).has("C-JOB-06"), "a mismatched stamp was not reported")


func test_the_control_plant_is_never_mistaken_for_a_catch() -> void:
	_fresh("control_plant")
	_apply(TestPlants.plant(PLANT_PATH, "control_noop"))
	var report := JobsConstraints.scan("seated", {})
	assert_true(bool(report.get("ok", false)),
		"the control plant tripped %s" % JSON.stringify(_ids(report)))
