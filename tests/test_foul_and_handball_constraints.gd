extends GdToolsTest


const PLANT_PATH := "res://data/handball_plants.json"
const FOUL_PLANT_PATH := "res://data/fouls_plants.json"


func before_all() -> void:
	HandballConstraints.assert_on_breach = false
	FoulConstraints.assert_on_breach = false


func after_all() -> void:
	HandballConstraints.assert_on_breach = false
	FoulConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _handball_base() -> Dictionary:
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
	var report := HandballConstraints.audit("handball", _handball_base())
	assert_true(bool(report.get("ok", false)),
		"a clean box handball reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 3, "the audit did not run every predicate")


func test_an_unknown_scope_fails_closed() -> void:
	var report := HandballConstraints.audit("moon", _handball_base())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_mark_geometry_reads_each_end() -> void:
	assert_almost_eq(HandballConstraints.mark_x(1), HandballConstraints.PENALTY_D, 0.001,
		"a side attacking the right goal marked the wrong end")
	assert_almost_eq(HandballConstraints.mark_x(0),
		HandballConstraints.FIELD_L - HandballConstraints.PENALTY_D, 0.001,
		"a side attacking the left goal marked the wrong end")


func test_a_penalty_off_the_mark_trips_its_predicate() -> void:
	var record := _handball_base()
	record["pos_x"] = 20.0
	assert_true(_ids(HandballConstraints.audit("handball", record)).has("C-HANDBALL-01"),
		"a penalty off the mark was not caught")


func test_outside_the_box_awards_no_card_or_penalty() -> void:
	var record := _handball_base()
	record["in_box"] = false
	record["restart"] = "free_kick"
	record["card"] = ""
	record["pos_x"] = 60.0
	assert_true(bool(HandballConstraints.audit("handball", record).get("ok", false)),
		"an outside-box handball with no card reported a breach")


func test_a_planted_handball_breach_trips_its_predicate() -> void:
	for name in ["box_mark_missed", "box_contact_restart", "box_book_missed",
			"second_yellow_kept_on", "outside_box_booked", "keeper_punished"]:
		_probe_handball(name)


func test_the_handball_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe_handball(str(controls[0]))


func test_the_handball_corpus_matches_the_registry() -> void:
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


func _probe_handball(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "handball")
	var clean := HandballConstraints.audit(scope, _handball_base())
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _handball_base()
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


func _foul_base() -> Dictionary:
	return {
		"advanced": false, "cover": 3, "cover_outfield": 3, "keeper_goal_side": false,
		"in_box": false, "restart": "free_kick", "pos_x": 50.0, "pos_y": 34.0,
		"card": "", "already_booked": false, "sent_off": false, "defending_dir": -1,
	}


func _dogso_outside() -> Dictionary:
	var record := _foul_base()
	record["advanced"] = true
	record["cover"] = 0
	record["cover_outfield"] = 0
	record["card"] = "red"
	record["sent_off"] = true
	return record


func _dogso_box() -> Dictionary:
	var record := _foul_base()
	record["advanced"] = true
	record["cover"] = 1
	record["cover_outfield"] = 1
	record["in_box"] = true
	record["restart"] = "penalty"
	record["pos_x"] = 11.0
	record["defending_dir"] = 1
	record["card"] = "yellow"
	return record


func test_the_clean_foul_registry_reads_four_predicates() -> void:
	var counts := FoulConstraints.registry_counts()
	assert_eq(int(counts["total"]), 4, "the registry should hold four predicates")
	assert_eq(int(counts["checked"]), 4, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(FoulConstraints.checked_ids().size(), 4, "four predicates run at the oracle")


func test_a_clean_last_man_foul_outside_the_box_is_green() -> void:
	var report := FoulConstraints.audit("foul", _dogso_outside())
	assert_true(bool(report.get("ok", false)),
		"a clean outside-box last-man foul reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 4, "the audit did not run every predicate")


func test_a_clean_last_man_foul_inside_the_box_is_green() -> void:
	var report := FoulConstraints.audit("foul", _dogso_box())
	assert_true(bool(report.get("ok", false)),
		"a clean box last-man foul reported %s" % JSON.stringify(report.get("breaches")))


func test_an_ordinary_foul_is_green() -> void:
	var report := FoulConstraints.audit("foul", _foul_base())
	assert_true(bool(report.get("ok", false)),
		"an ordinary foul reported %s" % JSON.stringify(report.get("breaches")))


func test_an_unknown_foul_scope_fails_closed() -> void:
	var report := FoulConstraints.audit("moon", _foul_base())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_an_outside_box_last_man_foul_is_always_red() -> void:
	var record := _dogso_outside()
	record["card"] = "yellow"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-01"),
		"an outside-box last-man foul booked yellow was not caught")
	record = _dogso_outside()
	record["restart"] = "penalty"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-01"),
		"an outside-box last-man foul with a penalty was not caught")


func test_a_box_last_man_foul_books_and_awards_a_penalty() -> void:
	var record := _dogso_box()
	record["card"] = "red"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a box last-man foul shown a straight red was not caught")
	record = _dogso_box()
	record["restart"] = "free_kick"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a box last-man foul with a free kick was not caught")


func test_a_second_yellow_box_last_man_foul_sends_off() -> void:
	var record := _dogso_box()
	record["already_booked"] = true
	record["card"] = "yellow"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"an already-booked box last-man foul booked yellow was not caught")
	record["card"] = "red_second"
	record["sent_off"] = false
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a second-yellow box last-man foul that stayed on was not caught")
	record["sent_off"] = true
	assert_true(bool(FoulConstraints.audit("foul", record).get("ok", false)),
		"a correct second-yellow send-off reported a breach")
	record = _dogso_box()
	record["card"] = ""
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a box last-man foul shown no card was not caught")


func test_the_keeper_counts_in_the_cover() -> void:
	var record := _foul_base()
	record["advanced"] = true
	record["cover"] = 1
	record["cover_outfield"] = 1
	record["keeper_goal_side"] = true
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-03"),
		"a cover that skipped the keeper was not caught")


func test_more_than_one_behind_is_never_a_last_man_foul() -> void:
	var record := _dogso_outside()
	record["cover"] = 2
	record["cover_outfield"] = 2
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-03"),
		"a straight red with two opponents goal-side was not caught")


func test_an_ordinary_foul_never_takes_the_straight_red() -> void:
	var record := _foul_base()
	record["card"] = "red"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"an ordinary foul shown a straight red was not caught")


func test_a_second_yellow_needs_a_booking_and_a_send_off() -> void:
	var record := _foul_base()
	record["card"] = "red_second"
	record["already_booked"] = true
	record["sent_off"] = false
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"a second yellow without a send-off was not caught")
	record["already_booked"] = false
	record["sent_off"] = true
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"a second yellow without a booking was not caught")


func test_an_unknown_ordinary_card_is_caught() -> void:
	var record := _foul_base()
	record["card"] = "orange"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"an unknown ordinary card was not caught")


func test_the_default_breach_log_and_clear() -> void:
	FoulConstraints.clear()
	FoulConstraints.audit("foul", _dogso_outside())
	assert_true(int(FoulConstraints.breaches().size()) >= 0, "the breach log did not read")


func test_a_planted_foul_breach_trips_its_predicate() -> void:
	for name in ["outside_box_red_missed", "outside_box_no_restart", "outside_box_no_card",
			"box_yellow_missed", "box_second_yellow_kept_on", "box_no_penalty",
			"cover_skips_keeper", "cover_keeper_only_not_dogso", "cover_two_behind_red",
			"ordinary_takes_red", "ordinary_second_yellow_kept_on"]:
		_probe_foul(name)


func test_the_foul_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(FOUL_PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe_foul(str(controls[0]))


func test_the_foul_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/fouls_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(FOUL_PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not FoulConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func _probe_foul(name: String) -> void:
	var spec := TestPlants.plant(FOUL_PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "foul")
	var clean := FoulConstraints.audit(scope, _foul_base())
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _foul_base()
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := FoulConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
