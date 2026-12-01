extends GdToolsTest


const PLANT_PATH := "res://data/added_time_plants.json"


func before_all() -> void:
	AddedTimeConstraints.assert_on_breach = false


func after_all() -> void:
	AddedTimeConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _base(scope: String) -> Dictionary:
	if scope == "board":
		return {"half": 1, "count": 3, "random": 10.0,
			"added": AddedTimeConstraints.board_of(1, 3, 10.0)}
	return {"cause": "goal", "restart": "", "credited": true}


func test_the_clean_registry_reads_six_predicates() -> void:
	var counts := AddedTimeConstraints.registry_counts()
	assert_eq(int(counts["total"]), 6, "the registry should hold six predicates")
	assert_eq(int(counts["checked"]), 6, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(AddedTimeConstraints.checked_ids().size(), 6, "six predicates run at the oracle")


func test_a_clean_credit_is_green() -> void:
	var report := AddedTimeConstraints.audit("credit", _base("credit"))
	assert_true(bool(report.get("ok", false)),
		"a clean goal credit reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 6, "the audit did not run every predicate")


func test_a_clean_board_is_green() -> void:
	var report := AddedTimeConstraints.audit("board", _base("board"))
	assert_true(bool(report.get("ok", false)),
		"a clean board reported %s" % JSON.stringify(report.get("breaches")))


func test_an_unknown_scope_fails_closed() -> void:
	var report := AddedTimeConstraints.audit("moon", _base("credit"))
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_a_credited_restart_trips_the_catalog() -> void:
	var record := {"cause": "corner", "restart": "corner", "credited": true}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-01"),
		"a credited corner was not caught")


func test_an_uncredited_booked_foul_trips_its_predicate() -> void:
	var record := {"cause": "card", "restart": "penalty", "credited": false}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-02"),
		"an uncredited booked foul was not caught")


func test_an_uncredited_injury_trips_its_predicate() -> void:
	var record := {"cause": "injury", "restart": "", "credited": false}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-03"),
		"an uncredited injury was not caught")


func test_a_credited_kickoff_trips_the_goal_predicate() -> void:
	var record := {"cause": "kickoff", "restart": "", "credited": true}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-04"),
		"a credited kickoff was not caught")


func test_an_uncredited_substitution_trips_its_predicate() -> void:
	var record := {"cause": "substitution", "restart": "", "credited": false}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-05"),
		"an uncredited substitution was not caught")


func test_a_board_off_the_formula_trips_its_predicate() -> void:
	var record := {"half": 2, "count": 5, "random": 20.0, "added": 999.0}
	assert_true(_ids(AddedTimeConstraints.audit("board", record)).has("C-ADDED-06"),
		"a board off the formula was not caught")


func test_a_planted_counter_breach_trips_its_predicate() -> void:
	for name in ["routine_restart_credited", "booked_foul_uncredited", "injury_uncredited",
			"goal_uncredited", "substitution_uncredited", "board_off_formula"]:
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
		FileAccess.get_file_as_string("res://data/added_time_constraints.json"))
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
		if not AddedTimeConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_every_tiered_predicate_has_a_plant() -> void:
	var covered: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			continue
		for raw_id in TestPlants.expected(spec):
			if not covered.has(str(raw_id)):
				covered.append(str(raw_id))
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/added_time_constraints.json"))
	var missing: Array = []
	for entry in registry.get("predicates", []):
		var raw_id := str((entry as Dictionary).get("id", ""))
		if not covered.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "tiered predicates with no plant: %s" % JSON.stringify(missing))


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "credit")
	var clean := AddedTimeConstraints.audit(scope, _base(scope))
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _base(scope)
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := AddedTimeConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
