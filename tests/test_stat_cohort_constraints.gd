extends GdToolsTest

const PLANT_PATH := "res://data/stat_cohorts_plants.json"
const REGISTRY_PATH := "res://data/stat_cohorts_constraints.json"
const SEED := 291055
const PRISTINE := "_stat_constraints_pristine"
const PRISTINE_SNAP := "_pristine.sqlite"

var save_dir := TestScratch.dir("saves_stat_cohort_constraints")
var cache_dir := TestScratch.dir("cache_stat_cohort_constraints")
var opened: Array = []
var plants_loaded := false
var plants: Array = []
var pristine_ready := false


func before_all() -> void:
	StatCohortConstraints.assert_on_breach = false
	StatCohortIndex.shared().invalidate()
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestSeasonMint._build_pristine(PRISTINE, SEED, ["PL"], save_dir, true, false,
		false)
	assert_true(built, "the stat constraint pristine season was not created")
	pristine_ready = true


func after_all() -> void:
	StatCohortConstraints.assert_on_breach = false
	for season in opened:
		season.close()
	opened.clear()
	PLDatabase.close()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	StatCohortIndex.shared().invalidate()


func _fresh(name: String):
	assert_true(pristine_ready, "the stat constraint pristine was never snapped")
	for season in opened:
		season.close()
	opened.clear()
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	var season := TestSeasonMint.restore(save_dir, name, PRISTINE_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	StatCohortIndex.shared().invalidate()
	return season


func _load_plants() -> void:
	if plants_loaded:
		return
	plants_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	if parsed is Dictionary:
		plants = (parsed as Dictionary).get("plants", [])


func _plant(name: String) -> Dictionary:
	_load_plants()
	for raw in plants:
		if str((raw as Dictionary).get("name", "")) == name:
			return raw
	return {}


func _expected(spec: Dictionary) -> Array:
	var out: Array = []
	for raw in spec.get("expected", []):
		out.append(str(raw))
	return out


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in (report.get("breaches", []) as Array):
		var raw_id := str((item as Dictionary).get("id", ""))
		if not out.has(raw_id):
			out.append(raw_id)
	return out


func _probe(name: String) -> void:
	var spec := _plant(name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var scope := str(spec.get("scope", ""))
	var clean := StatCohortConstraints.scan(scope)
	for raw_id in _expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "clean save already reported %s" % str(raw_id))
	for raw in spec.get("sql", []):
		PLDatabase.execute(str(raw), [])
	var overrides: Variant = spec.get("overrides", {})
	var after := StatCohortConstraints.scan(scope, overrides if overrides is Dictionary else {})
	var miss := bool(spec.get("miss", false))
	for raw_id in _expected(spec):
		if miss:
			assert_false(_ids(after).has(str(raw_id)), "control mistook a catch of %s" % str(raw_id))
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func test_the_registry_reads_seven_predicates_with_no_deferral() -> void:
	var counts := StatCohortConstraints.registry_counts()
	assert_eq(int(counts["total"]), 9, "nine predicates")
	assert_eq(int(counts["checked"]), 9, "all carry a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(StatCohortConstraints.checked_ids().size(), 9, "all are checked")
	assert_eq(StatCohortConstraints.SCOPES.size(), 9, "every predicate has a scope")
	assert_true(StatCohortConstraints.DEFERRED.is_empty(), "the oracle defers nothing")


func test_every_scope_is_green_on_a_clean_save() -> void:
	_fresh("clean_constraints")
	for scope in StatCohortConstraints.SCOPES:
		var report := StatCohortConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the clean %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 9, "%s ran every predicate" % str(scope))


func test_the_read_plant_trips_the_write_predicate() -> void:
	_probe("read_writes_the_save")


func test_the_percentile_plant_trips_the_math_predicate() -> void:
	_probe("percentile_drifts")


func test_the_value_plant_trips_the_accessor_predicate() -> void:
	_probe("value_disagrees_with_accessor")


func test_the_family_plant_trips_the_membership_predicate() -> void:
	_probe("unknown_position_family")


func test_the_cache_plant_trips_the_coherence_predicate() -> void:
	_probe("cohort_stale_cache")


func test_the_profile_plant_trips_the_profile_predicate() -> void:
	_probe("radar_profile_drift")


func test_the_profile_axes_plant_trips_the_profile_predicate() -> void:
	_probe("radar_profile_axes_drift")


func test_the_average_plant_trips_the_average_predicate() -> void:
	_probe("radar_average_drift")


func test_the_average_count_plant_trips_the_average_predicate() -> void:
	_probe("radar_average_count_drift")


func test_the_clean_sheet_override_plant_trips_the_clean_sheet_predicate() -> void:
	_probe("clean_sheets_credit_drifts")


func test_the_clean_sheet_row_plant_trips_the_clean_sheet_predicate() -> void:
	_probe("clean_sheets_exceed_apps")


func test_the_curated_override_plant_trips_the_curated_predicate() -> void:
	_probe("curated_board_breaks_invariant")


func test_the_corpus_holds_a_must_miss_control() -> void:
	_load_plants()
	var controls: Array = []
	for raw in plants:
		if bool((raw as Dictionary).get("miss", false)):
			controls.append(str((raw as Dictionary).get("name", "")))
	assert_eq(controls.size(), 1, "the corpus needs exactly one must-miss control")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	_load_plants()
	var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
	var known: Array = []
	if registry is Dictionary:
		for entry in (registry as Dictionary).get("predicates", []):
			known.append(str((entry as Dictionary).get("id", "")))
	assert_eq(known.size(), 9, "the registry file holds nine predicates")
	var problems: Array = []
	var names: Array = []
	for raw in plants:
		var spec: Dictionary = raw
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in _expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not StatCohortConstraints.SCOPES.has(str(spec.get("scope", ""))):
			problems.append("%s: unknown scope" % name)
		if not (spec.get("expected", []) is Array) or _expected(spec).is_empty():
			problems.append("%s: expected must be a non-empty list" % name)
		if spec.has("miss") and not (spec.get("miss") is bool):
			problems.append("%s: miss must be true or false" % name)
		if spec.has("overrides") and not (spec.get("overrides") is Dictionary):
			problems.append("%s: overrides must be an object" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := StatCohortConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")
