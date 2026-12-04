extends GdToolsTest


const PLANT_PATH := "res://data/uefa_access_plants.json"

var SAVE_DIR := TestScratch.dir("saves_uefa_constraints")
var CACHE_DIR := TestScratch.dir("cache_uefa_constraints")


func before_all() -> void:
	UefaAccessConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	LeagueSave.create("_uefa_constraints", LeagueRules.defaults(), 0, ["PL"])


func after_all() -> void:
	UefaAccessConstraints.assert_on_breach = true
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func test_the_registry_counts_the_nine_predicates() -> void:
	var counts := ConstraintRegistry.counts("uefa_access")
	assert_eq(int(counts["total"]), 9, "the uefa-access registry should hold nine predicates")
	assert_eq(int(counts["checked"]), 9, "every tiered uefa-access predicate counts as checked")
	assert_eq(int(counts["deferred"]), 0, "no uefa-access predicate is deferred")


func test_the_oracle_names_its_scopes_and_ids() -> void:
	var scopes: Array = UefaAccessConstraints.SCOPES
	for scope in ["access", "composition", "pots", "ledger", "lag", "reserve", "priors"]:
		assert_true(scopes.has(scope), "the oracle lost the %s scope" % scope)
	var ids: Array = UefaAccessConstraints.checked_ids()
	assert_eq(ids.size(), 9, "the oracle lost a checked id")
	for raw_id in ids:
		assert_true(str(raw_id).begins_with("C-UEFA-"), "a checked id left the family")


func test_an_unknown_scope_reads_red() -> void:
	var report := UefaAccessConstraints.scan("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope read green")


func test_an_empty_context_reads_green() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("access", {})
	UefaAccessConstraints.assert_on_breach = true
	assert_true(bool(report.get("ok", false)), "an empty access context read red")


func test_a_drifted_place_count_reads_red() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("access", {
		"expected": {"UCL|Q1": 28}, "bound": {"UCL|Q1": 27}})
	UefaAccessConstraints.assert_on_breach = true
	assert_false(bool(report.get("ok", true)), "a drifted place count read green")
	assert_eq(int(report.get("count", 0)), 1, "the drifted count did not report one breach")


func test_a_wrong_lag_reads_red() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("lag", {
		"played": 0, "base_season": 1, "honour_season": 1})
	UefaAccessConstraints.assert_on_breach = true
	assert_false(bool(report.get("ok", true)), "a wrong base lag read green")


func test_a_short_league_phase_reads_red() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("composition", {
		"need": 36, "direct": 29, "winners": 4, "drops": 0,
		"title_holders": {"UCL": "ENG-MCI1", "UEL": "ENG-ARS1"}})
	UefaAccessConstraints.assert_on_breach = true
	assert_false(bool(report.get("ok", true)), "a 33-club league phase read green")


func test_the_plants_are_known_shape() -> void:
	var text := FileAccess.get_file_as_string(PLANT_PATH)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "the plant corpus is not JSON")
	var plants: Array = (parsed as Dictionary).get("plants", [])
	assert_gte(plants.size(), 9, "the plant corpus lost a plant")
	var controls := 0
	for plant in plants:
		if bool((plant as Dictionary).get("miss", false)):
			controls += 1
	assert_eq(controls, 1, "the corpus should hold exactly one control plant")


func test_every_scope_reads_green_on_a_clean_reading() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var clean := {
		"expected": {"UCL|Q1": 28}, "bound": {"UCL|Q1": 28},
		"eps": ["ENG", "ESP"], "title_holders": {"UCL": "ENG-MCI1", "UEL": "ENG-ARS1"},
		"need": 36, "direct": 24, "winners": 8, "drops": 0, "honours": 4,
		"order": ["ENG-MCI1", "ENG-ARS1"], "values": {"ENG-MCI1": 40.0, "ENG-ARS1": 20.0},
		"points": 20.0, "clubs": 2, "coefficient": 10.0,
		"played": 0, "base_season": 2, "honour_season": 1,
		"reserve": 6, "places": 5,
		"shipped": {"UCL|Q1": 28}, "derived": {"UCL|Q1": 28},
	}
	for scope in ["access", "composition", "pots", "ledger", "lag", "reserve", "priors"]:
		var report := UefaAccessConstraints.scan(str(scope), clean)
		assert_true(bool(report.get("ok", false)), "%s read red on a clean reading" % scope)
	UefaAccessConstraints.assert_on_breach = true


func test_every_scope_can_report_its_breach() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var readings := {
		"access": {"expected": {"UCL|Q1": 28}, "bound": {},
			"eps": ["ENG", "ESP", "ITA"], "title_holders": {}},
		"composition": {"need": 36, "direct": 20, "winners": 3, "drops": 0,
			"title_holders": {"UCL": "", "UEL": ""}},
		"pots": {"order": ["A", "B"], "values": {"A": 1.0, "B": 9.0}},
		"ledger": {"points": 20.0, "clubs": 2, "coefficient": 99.0},
		"lag": {"played": 0, "base_season": 1, "honour_season": 5},
		"reserve": {"reserve": 1, "places": 9},
		"priors": {"shipped": {"UCL|Q1": 28}, "derived": {"UCL|Q1": 2}},
	}
	for scope in readings.keys():
		var report := UefaAccessConstraints.scan(str(scope), readings[scope])
		assert_false(bool(report.get("ok", true)), "%s did not report its breach" % scope)
	UefaAccessConstraints.assert_on_breach = true
