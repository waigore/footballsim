extends GdToolsTest


const PLANT_PATH := "res://data/knockout_plants.json"
var SAVE_DIR := TestScratch.dir("saves_knockout_702")
var CACHE_DIR := TestScratch.dir("cache_knockout_702")
const SEED := 6702

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_knockout_pristine", "generated", "fixture_days",
		SEED, ["PL"], true, [], true)
	assert_not_null(built, "the knockout pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	KnockoutConstraints.assert_on_breach = true
	KnockoutConstraints.audit_enabled = false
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
	assert_eq(int(counts["checked"]), 4, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(KnockoutConstraints.checked_ids().size(), 4,
		"every tiered predicate needs a check")


func test_a_real_cups_and_uefa_save_is_green() -> void:
	var season := _fresh("clean_knockout")
	assert_true(season != null, "the save did not open")
	for scope in KnockoutConstraints.SCOPES:
		var report := KnockoutConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"scope %s reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])


func test_a_planted_breach_trips_its_predicate() -> void:
	for name in ["fixture_pens_drift", "first_leg_extra_time", "winner_not_a_club",
			"shootout_level"]:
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
		FileAccess.get_file_as_string("res://data/knockout_constraints.json"))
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
		if not KnockoutConstraints.SCOPES.has(ConstraintPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := KnockoutConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_a_first_leg_never_plays_extra_time() -> void:
	assert_false(LeagueTieDecider.plays_extra_time({"legs": 2, "extra_time": true}, 1),
		"a first leg claimed extra time")
	assert_true(LeagueTieDecider.plays_extra_time({"legs": 2, "extra_time": true}, 2),
		"a deciding second leg lost extra time")
	assert_false(LeagueTieDecider.plays_extra_time({"legs": 1, "extra_time": false}, 1),
		"a straight-to-kicks round claimed extra time")


func test_the_shared_shootout_law_takes_once_before_repeat() -> void:
	var score := [2, 2]
	var taken := [5, 5]
	assert_false(ShootoutLaw.decided(score, taken, 5, 5), "a level shootout was called early")
	taken = [5, 4]
	score = [3, 2]
	assert_false(ShootoutLaw.decided(score, taken, 5, 5), "a kick short was called decided")
	taken = [5, 5]
	score = [4, 3]
	assert_true(ShootoutLaw.decided(score, taken, 5, 5), "a decided shootout was not called")


func test_a_short_side_takes_no_extra_kick() -> void:
	var first := LeagueShootout.settle(9001, "ENG-MUN1", "ENG-MCI1")
	var again := LeagueShootout.settle(9001, "ENG-MUN1", "ENG-MCI1")
	assert_eq(first, again, "the shootout is not deterministic for a seed")
	assert_ne(first.x, first.y, "a shootout finished level")


func _probe(name: String) -> void:
	var spec := ConstraintPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var scope := ConstraintPlants.scope(spec)
	for raw_id in ConstraintPlants.expected(spec):
		assert_false(_ids(KnockoutConstraints.scan(scope)).has(str(raw_id)),
			"the clean save already reported %s" % raw_id)
	ConstraintPlants.apply_sql(spec)
	var after := KnockoutConstraints.scan(scope)
	for raw_id in ConstraintPlants.expected(spec):
		if ConstraintPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
