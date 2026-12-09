extends GdToolsTest


const PLANT_PATH := "res://data/player_interest_plants.json"
var SAVE_DIR := TestScratch.dir("saves_player_interest_c")
var CACHE_DIR := TestScratch.dir("cache_player_interest_c")
const SEED := 4639
const FUZZ_SEED := 6639
const FUZZ_ITERATIONS := 24

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PlayerInterestConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_pint_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the player-interest pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	PlayerInterestConstraints.assert_on_breach = false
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
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.release(folder)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the player-interest pristine season was never snapped")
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


func _a_player(club_id: String = "") -> String:
	var sql := "SELECT id FROM player" + (" WHERE club_id = ?" if club_id != "" else "")
	sql += " ORDER BY id LIMIT 1;"
	return str(PLDatabase.row(sql, [club_id] if club_id != "" else []).get("id", ""))


func test_the_clean_registry_reads_seven_predicates() -> void:
	var counts := PlayerInterestConstraints.registry_counts()
	assert_eq(int(counts["total"]), 7, "the registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(PlayerInterestConstraints.checked_ids().size(), 7,
		"every tiered predicate needs a check")


func test_a_cups_and_uefa_save_is_green() -> void:
	var season := _fresh("clean_pint")
	assert_true(season != null, "the save did not open")
	var report := PlayerInterestConstraints.scan("player_interest")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))


func test_starring_a_player_never_writes_watch() -> void:
	var season := _fresh("no_watch")
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1;").get("n", 0))
	var player_id := _a_player("ENG-MUN1")
	season.set_player_interest(player_id, true)
	var after := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1;").get("n", 0))
	assert_eq(after, before, "starring a player mutated a fixture's watch flag")
	assert_true(bool(PlayerInterestConstraints.scan("player_interest").get("ok", false)),
		"the star left the oracle red")


func test_a_transfer_keeps_the_star() -> void:
	var season := _fresh("survive")
	var player_id := _a_player("ENG-MUN1")
	season.set_player_interest(player_id, true)
	PLDatabase.execute("UPDATE player SET club_id = 'ENG-MCI1' WHERE id = ?;", [player_id])
	assert_true(season.record.player_interest.is_starred(player_id),
		"a transfer dropped the starred player")


func test_a_retirement_drops_and_logs() -> void:
	var season := _fresh("retire")
	var player_id := _a_player("ENG-MUN1")
	season.set_player_interest(player_id, true)
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	assert_false(season.record.player_interest.is_starred(player_id),
		"a retired player stayed starred")
	assert_true(season.record.player_interest.has_pending_updates(),
		"a retired starred player logged no update")


func test_a_planted_breach_trips_its_predicate() -> void:
	for name in ["orphan_star", "form_over_cap", "log_without_player"]:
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
		FileAccess.get_file_as_string("res://data/player_interest_constraints.json"))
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
		if not PlayerInterestConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := PlayerInterestConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("player-interest", [{"id": "C-PINT-99", "detail": "x"}])
	ConstraintOracles.record("player-interest", [{"id": "C-PINT-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("player-interest").size(), 1,
		"a repeated breach was recorded twice")
	ConstraintOracles.clear_domain("player-interest")
	assert_eq(ConstraintOracles.breaches_for("player-interest").size(), 0,
		"the log did not clear")


func test_rollover_dispatches_the_player_domain() -> void:
	assert_eq(PlayerInterestConstraints.deferred().size(), 0,
		"player-interest defers nothing")
	var roll_assert := RolloverConstraints.assert_on_breach
	var fix_assert := FixturesConstraints.assert_on_breach
	var market_assert := MarketConstraints.assert_on_breach
	RolloverConstraints.assert_on_breach = false
	FixturesConstraints.assert_on_breach = false
	MarketConstraints.assert_on_breach = false
	var report := ConstraintOracles.after("rollover")
	RolloverConstraints.assert_on_breach = roll_assert
	FixturesConstraints.assert_on_breach = fix_assert
	MarketConstraints.assert_on_breach = market_assert
	var domains: Array = []
	for row in report.get("reports", []):
		domains.append(str(row.get("domain", "")))
	assert_true(domains.has("player-interest"),
		"rollover skipped the player-interest domain (got %s)" % str(domains))


func test_the_pin_order_holds_across_pages() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for iteration in range(FUZZ_ITERATIONS):
		var n := rng.randi_range(0, 30)
		var rows: Array = []
		var starred: Dictionary = {}
		for i in range(n):
			var pid := "p%d" % i
			rows.append({"player_id": pid})
			if rng.randf() < 0.3:
				starred[pid] = true
		var pinned := MarketPin.partition(rows, starred, "player_id")
		var seen_plain := false
		for row in pinned:
			var on := starred.has(str((row as Dictionary)["player_id"]))
			if not on:
				seen_plain = true
			elif seen_plain:
				assert_true(false, "iteration %d let a starred row trail a plain one"
					% iteration)
		var page := MarketPin.page(pinned, 0, 8)
		assert_lte((page["rows"] as Array).size(), 8,
			"iteration %d overflowed its page" % iteration)


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var clean := PlayerInterestConstraints.scan("player_interest")
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean save already reported %s" % raw_id)
	TestPlants.apply_sql(spec)
	var after := PlayerInterestConstraints.scan("player_interest")
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
