extends GdToolsTest


const PLANT_PATH := "res://data/handball_plants.json"


func before_all() -> void:
	HandballConstraints.assert_on_breach = false


func after_all() -> void:
	HandballConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _base() -> Dictionary:
	return {
		"keeper": false, "in_box": true, "awarded": true, "restart": "penalty",
		"pos_x": HandballConstraints.PENALTY_D, "pos_y": HandballConstraints.FIELD_W * 0.5,
		"card": "yellow", "already_booked": false, "sent_off": false, "defending_dir": 1,
	}


func test_the_clean_registry_reads_three_predicates() -> void:
	var counts := HandballConstraints.registry_counts()
	assert_eq(int(counts["total"]), 3, "the registry should hold three predicates")
	assert_eq(int(counts["checked"]), 3, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(HandballConstraints.checked_ids().size(), 3, "three predicates run at the oracle")


func test_a_clean_box_handball_is_green() -> void:
	var report := HandballConstraints.audit("handball", _base())
	assert_true(bool(report.get("ok", false)),
		"a clean box handball reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 3, "the audit did not run every predicate")


func test_an_unknown_scope_fails_closed() -> void:
	var report := HandballConstraints.audit("moon", _base())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_mark_geometry_reads_each_end() -> void:
	assert_almost_eq(HandballConstraints.mark_x(1), HandballConstraints.PENALTY_D, 0.001,
		"a side attacking the right goal marked the wrong end")
	assert_almost_eq(HandballConstraints.mark_x(0),
		HandballConstraints.FIELD_L - HandballConstraints.PENALTY_D, 0.001,
		"a side attacking the left goal marked the wrong end")


func test_a_penalty_off_the_mark_trips_its_predicate() -> void:
	var record := _base()
	record["pos_x"] = 20.0
	assert_true(_ids(HandballConstraints.audit("handball", record)).has("C-HANDBALL-01"),
		"a penalty off the mark was not caught")


func test_outside_the_box_awards_no_card_or_penalty() -> void:
	var record := _base()
	record["in_box"] = false
	record["restart"] = "free_kick"
	record["card"] = ""
	record["pos_x"] = 60.0
	assert_true(bool(HandballConstraints.audit("handball", record).get("ok", false)),
		"an outside-box handball with no card reported a breach")


func test_a_planted_counter_breach_trips_its_predicate() -> void:
	for name in ["box_mark_missed", "box_contact_restart", "box_book_missed",
			"second_yellow_kept_on", "outside_box_booked", "keeper_punished"]:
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
		FileAccess.get_file_as_string("res://data/handball_constraints.json"))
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
		if not HandballConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "handball")
	var clean := HandballConstraints.audit(scope, _base())
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _base()
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := HandballConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
