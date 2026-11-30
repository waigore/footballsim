extends GdToolsTest


const PLANT_PATH := "res://data/rollover_plants.json"
var SAVE_DIR := TestScratch.dir("saves_rollover_676")
var CACHE_DIR := TestScratch.dir("cache_rollover_676")
const SEED := 6673

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	RolloverConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_roll_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the rollover pristine season was not created")
	TestSeasonMint.mark_finished(built)
	SeasonSettle.apply(built)
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	RolloverConstraints.assert_on_breach = true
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
	assert_true(pristine_ready, "the rollover pristine season was never snapped")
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


func _ctx() -> Dictionary:
	return {
		"played_index": 0, "index": 1,
		"played_label": "2026-27", "label": "2027-28",
		"expected_label": "2027-28",
		"trace": RolloverConstraints.steps().duplicate(),
	}


func _mutate(ctx: Dictionary, spec: Dictionary) -> Dictionary:
	var trace: Array = ctx["trace"]
	for key in ConstraintPlants.overrides(spec):
		var override: Variant = ConstraintPlants.overrides(spec)[key]
		match str(key):
			"index":
				ctx["index"] = int(override)
			"label":
				ctx["label"] = str(override)
			"drop_step":
				trace.erase(str(override))
			"duplicate_step":
				var at := trace.find(str(override))
				if at >= 0:
					trace.insert(at, str(override))
			"swap":
				var pair: Array = override
				var first := trace.find(str(pair[0]))
				var second := trace.find(str(pair[1]))
				if first >= 0 and second >= 0:
					var held: Variant = trace[first]
					trace[first] = trace[second]
					trace[second] = held
	ctx["trace"] = trace
	return ctx


func test_the_clean_registry_reads_two_predicates_and_the_declared_order() -> void:
	var counts := RolloverConstraints.registry_counts()
	assert_eq(int(counts["total"]), 2, "the registry should hold two predicates")
	assert_eq(int(counts["checked"]), 2, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(RolloverConstraints.checked_ids().size(), 2, "every tiered predicate needs a check")
	var steps := RolloverConstraints.steps()
	assert_gt(steps.size(), 10, "the declared rollover order is too short")
	assert_eq(str(steps[0]), "settle", "the order does not start with settle")
	assert_eq(str(steps[steps.size() - 1]), "market_scan", "the order does not end with the scan")


func test_the_trace_key_belongs_to_the_seam() -> void:
	assert_eq(RolloverConstraints.TRACE_KEY, ConstraintOracles.TRACE_KEY,
		"the domain kept its own trace key")


func test_a_real_rollover_writes_one_row_per_declared_step() -> void:
	var season := _fresh("clean_rollover")
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	assert_eq(season.save.season_index(), 1, "the save did not move to season two")
	assert_eq(LeagueSaveMeta.season_label(season.save), "2027-28", "the label did not follow the index")
	var trace := RolloverConstraints.trace(season)
	assert_eq(JSON.stringify(trace), JSON.stringify(RolloverConstraints.steps()),
		"the trace does not hold one row per declared step")
	var report := RolloverConstraints.scan("rollover", {
		"played_index": 0, "index": 1,
		"played_label": "2026-27", "label": "2027-28", "expected_label": "2027-28",
		"trace": trace,
	})
	assert_true(bool(report.get("ok", false)),
		"a clean rollover reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 2, "the clean scan did not run every predicate")


func test_the_oracle_reports_a_wrong_bump_and_a_broken_trace() -> void:
	var bump := _ctx()
	bump["index"] = 3
	assert_true(_ids(RolloverConstraints.scan("rollover", bump)).has("C-ROLL-01"),
		"a two-season jump was not reported")
	var order := _ctx()
	(order["trace"] as Array).erase("fixtures")
	assert_true(_ids(RolloverConstraints.scan("rollover", order)).has("C-ROLL-02"),
		"a missing step was not reported")


func test_a_planted_bump_or_order_breach_trips_its_predicate() -> void:
	for name in ["bump_two", "label_wrong", "dropped_step", "swapped_steps",
			"duplicated_step"]:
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
		FileAccess.get_file_as_string("res://data/rollover_constraints.json"))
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
		if not RolloverConstraints.SCOPES.has(ConstraintPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := RolloverConstraints.scan("moon", _ctx())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("rollover", [{"id": "C-ROLL-99", "detail": "x"}])
	ConstraintOracles.record("rollover", [{"id": "C-ROLL-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("rollover").size(), 1,
		"a repeated breach was recorded twice")
	for index in range(ConstraintOracles.CAP + 4):
		ConstraintOracles.record("rollover", [{"id": "C-ROLL-%02d" % index, "detail": "x"}])
	assert_lte(ConstraintOracles.breaches_for("rollover").size(), ConstraintOracles.CAP,
		"the breach log did not cap per domain")
	ConstraintOracles.clear_domain("rollover")
	assert_eq(ConstraintOracles.breaches_for("rollover").size(), 0, "the log did not clear")


func _probe(name: String) -> void:
	var spec := ConstraintPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var clean := RolloverConstraints.scan("rollover", _ctx())
	for raw_id in ConstraintPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean run already reported %s" % raw_id)
	var after := RolloverConstraints.scan("rollover", _mutate(_ctx(), spec))
	for raw_id in ConstraintPlants.expected(spec):
		if ConstraintPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
