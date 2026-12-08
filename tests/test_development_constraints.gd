extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_devconstraints_1362")
var CACHE_DIR := TestScratch.dir("cache_devconstraints_1362")
const SEED := 9362
const DATE := "2026-10-01"
const MONTH := "2026-10"
const PLANT_PATH := "res://data/development_plants.json"
const REGISTRY_PATH := "res://data/development_constraints.json"
const FUZZ_SEED := 7362
const FUZZ_ITERATIONS := 6

var opened: Array = []
var open_ready := false


func before_all() -> void:
	DevelopmentConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_devconstraints_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the development pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	DevelopmentConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = true


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(open_ready, "the development pristine was never minted")
	var restored := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(restored, "%s was not restored" % name)
	opened.append(restored)
	return restored


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for row in report.get("breaches", []):
		out.append(str((row as Dictionary).get("id", "")))
	return out


func _apply(name: String) -> void:
	TestPlants.apply_sql(TestPlants.plant(PLANT_PATH, name))


func test_the_oracle_reads_clean_on_a_fresh_season() -> void:
	var season := _fresh("Dev Oracle")
	for scope in DevelopmentConstraints.SCOPES:
		var report := DevelopmentConstraints.scan(scope, {})
		assert_true(bool(report.get("ok", false)),
			"the %s scope reported %s" % [scope, JSON.stringify(report.get("breaches"))])
	var unknown := DevelopmentConstraints.scan("moon", {})
	assert_false(bool(unknown.get("ok", true)), "an unknown scope passed")


func test_the_registry_reads_seven_predicates() -> void:
	var counts := DevelopmentConstraints.registry_counts()
	assert_eq(int(counts["total"]), 7, "the registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(DevelopmentConstraints.checked_ids().size(), 7,
		"every tiered predicate needs a check")


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
	assert_false(registry.is_empty(), "the registry did not parse")
	var known := {}
	for predicate in registry["predicates"]:
		known[str((predicate as Dictionary).get("id", ""))] = true
	for raw_id in DevelopmentConstraints.SUB_KEYS:
		assert_eq(DevelopmentFamilies.family_of(str(raw_id)) != "", true,
			"%s maps to no family" % str(raw_id))
	var problems: Array = []
	var controls := 0
	for spec in TestPlants.all(PLANT_PATH):
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("plant %s expects unknown %s" % [
					str((spec as Dictionary).get("name", "")), str(raw_id)])
		if not DevelopmentConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("plant %s names scope %s" % [
				str((spec as Dictionary).get("name", "")), str(TestPlants.scope(spec))])
		if TestPlants.miss(spec):
			controls += 1
	assert_true(problems.is_empty(), str(problems))
	assert_eq(controls, 1, "the corpus needs exactly one must-miss control")


func test_the_bounds_plant_trips_the_sub_stat_predicate() -> void:
	_fresh("Dev Bounds Plant")
	assert_false(_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-02"),
		"the clean save already reports the bounds")
	_apply("sub_above_ceiling")
	assert_true(_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-02"),
		"an over-ceiling sub-stat was not reported")


func test_the_card_plant_trips_the_derivation_predicate() -> void:
	_fresh("Dev Card Plant")
	assert_false(_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-03"),
		"the clean save already reports the card")
	_apply("card_disagrees")
	assert_true(_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-03"),
		"a stale overall was not reported")


func test_the_shape_plants_trip_the_world_predicate() -> void:
	_fresh("Dev Shape Plant")
	_apply("peak_out_of_band")
	assert_true(_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-04"),
		"an out-of-band peak age was not reported")
	_fresh("Dev Grade Plant")
	_apply("grade_out_of_band")
	assert_true(_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-04"),
		"an out-of-band grade was not reported")


func test_the_isolation_plants_trip_the_isolation_predicate() -> void:
	_fresh("Dev Squad Plant")
	_apply("academy_in_senior_squad")
	assert_true(_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-05"),
		"an academy player in the XI was not reported")
	_fresh("Dev Reg Plant")
	_apply("academy_holds_registration")
	assert_true(_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-05"),
		"an academy registration was not reported")


func test_the_promotion_plant_trips_the_promotion_predicate() -> void:
	_fresh("Dev Promote Plant")
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE roster = 'academy' ORDER BY id LIMIT 1;")
	var player_id := str(row.get("id", ""))
	assert_true(player_id != "", "the probe found no academy player")
	_apply("promotion_without_registration")
	assert_true(_ids(DevelopmentConstraints.scan("promote", {"player_id": player_id})).has(
		"C-DEV-06"), "a roster flip without a contract was not reported")


func test_the_intake_plant_trips_the_intake_predicate() -> void:
	_fresh("Dev Intake Plant")
	assert_false(_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-07"),
		"the clean save already reports the intake")
	_apply("intake_without_development")
	assert_true(_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-07"),
		"an intake youth without a development row was not reported")


func test_the_control_plant_is_never_mistaken_for_a_catch() -> void:
	_fresh("Dev Control Plant")
	_apply("control_noop")
	var report := DevelopmentConstraints.scan("tick", {})
	assert_true(bool(report.get("ok", false)),
		"the control plant tripped %s" % JSON.stringify(_ids(report)))


func test_the_month_tick_is_deterministic_and_idempotent() -> void:
	var season := _fresh("Dev Tick")
	var target := str(PLDatabase.row(
		"SELECT player_id FROM player_development ORDER BY player_id LIMIT 1;").get("player_id", ""))
	DevelopmentTick.month(season.save, DATE)
	var first := str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;", [target]).get("subs", ""))
	var first_ovr := int(PLDatabase.row("SELECT ovr FROM player WHERE id = ?;",
		[target]).get("ovr", 0))
	var repeat := DevelopmentTick.month(season.save, DATE)
	assert_true(bool(repeat.get("skipped", false)), "a repeat month was not a no-op")
	assert_eq(str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;",
		[target]).get("subs", "")), first, "a repeat month moved the subs")
	assert_eq(int(PLDatabase.row("SELECT ovr FROM player WHERE id = ?;",
		[target]).get("ovr", 0)), first_ovr, "a repeat month moved the overall")
	var twin := _fresh("Dev Tick Twin")
	var twin_target := str(PLDatabase.row(
		"SELECT player_id FROM player_development ORDER BY player_id LIMIT 1;").get("player_id", ""))
	DevelopmentTick.month(twin.save, DATE)
	assert_eq(str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;",
		[twin_target]).get("subs", "")), first, "a twin save diverged on the same month")


func test_a_seeded_world_rollover_keeps_every_predicate() -> void:
	for i in range(FUZZ_ITERATIONS):
		var name := "Dev Fuzz %d" % (FUZZ_SEED + i)
		var season := _fresh(name)
		for row in PLDatabase.rows("SELECT id FROM league_fixture;"):
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
				+ "WHERE id = ?;", [str(row["id"])])
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()
		var rollover := SeasonRollover.apply(season)
		assert_true(bool(rollover.get("ok", false)), "iteration %d did not roll over" % i)
		for scope in DevelopmentConstraints.SCOPES:
			var report := DevelopmentConstraints.scan(scope, {})
			assert_true(bool(report.get("ok", false)),
				"iteration %d left %s red: %s" % [i, scope, JSON.stringify(report.get("breaches"))])


func test_rollover_dispatches_the_development_domain() -> void:
	assert_eq(DevelopmentConstraints.deferred().size(), 0, "development defers nothing")
	assert_true((ConstraintOracles.REGISTRY["rollover"] as Array).has("development"),
		"the rollover registry skips the development domain")
	var season := _fresh("Dev Dispatch")
	for row in PLDatabase.rows("SELECT id FROM league_fixture;"):
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 0 "
			+ "WHERE id = ?;", [str(row["id"])])
	season.record.standings.recompute()
	season.save.set_status("complete")
	season.save.reload()
	var rollover := SeasonRollover.apply(season)
	assert_true(bool(rollover.get("ok", false)), "the rollover refused")
	var trace: Variant = JSON.parse_string(str(
		season.save.meta.get(ConstraintOracles.TRACE_KEY, "[]")))
	assert_true(trace is Array, "the rollover wrote no trace")
	assert_true((trace as Array).has("academy"), "the rollover skipped the academy step")
	assert_true((trace as Array).has("youth"), "the rollover skipped the youth step")
