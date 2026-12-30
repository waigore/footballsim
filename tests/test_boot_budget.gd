extends GdToolsTest


const SAVE_DIR := "user://test_boot_budget_saves"
const CACHE_DIR := "user://cache_test_boot_budget"
const WRITE_SEED := 1623
const SEASON_SEED := 1626

var held: Array = []


func before_all() -> void:
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR


func after_all() -> void:
	_close()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func before_each() -> void:
	_close()
	PLDatabase.defer_schedule = false
	FixtureScheduler.apply_calls = 0
	FixturesConstraints.scan_calls = 0
	LeagueInterest.resync_calls = 0


func _close() -> void:
	for season in held:
		(season as LeagueSeasonCore).close()
	held.clear()
	LeagueSaveBoot.close()
	PLDatabase.reset()


func _open(name: String, seed_value: int, competitions: Array, cups: bool = false,
		uefa: bool = false) -> LeagueSeasonCore:
	var season := LeagueSeasonBoot.create(name, "generated", "fixture_days", seed_value,
		competitions, cups, [], uefa)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	held.append(season)
	return season


func test_the_development_bootstrap_batches_its_writes() -> void:
	var season := _open("Write Budget", WRITE_SEED, ["PL"])
	PLDatabase.execute("DELETE FROM player_development;")
	PLDatabase.execute("DELETE FROM player_development_history;")
	QueryMeter.reset()
	QueryMeter.begin("dev")
	var seeded := DevelopmentBootstrap.ensure(season.save)
	var spent := QueryMeter.end("dev")
	var written := int(seeded.get("players", 0))
	assert_true(bool(seeded.get("ok", false)),
		"the development bootstrap refused: %s" % JSON.stringify(seeded))
	assert_gt(written, 0, "the bootstrap seeded no development rows")
	assert_lte(spent, int(ceil(written / 40.0)) + 5,
		"the bootstrap spent %d queries for %d players" % [spent, written])


func test_a_sliced_creation_opens_the_same_season() -> void:
	var job := LeagueSeasonBoot.begin_create("Slice Budget", "generated", "", SEASON_SEED,
		["PL"], false, [], false, false, "")
	var slices := 0
	while not job.finished():
		job.step(1000)
		slices += 1
	assert_false(job.failed, "the sliced creation failed: %s" % job.error)
	assert_gt(slices, 100, "the creation did not yield across frames")
	var season := job.result as LeagueSeasonCore
	assert_not_null(season, "the sliced creation returned no season")
	if season != null:
		held.append(season)
		assert_gt(season.record.fixtures.unplayed(), 0,
			"the sliced creation installed no fixtures")
		assert_eq(season.save.status(), "in_progress",
			"the sliced creation left the wrong status")
		assert_eq(FixtureScheduler.apply_calls, 1,
			"the sliced creation applied the calendar more than once")
		assert_eq(FixturesConstraints.scan_calls, 1,
			"the sliced creation scanned the fixtures more than once")
		assert_eq(LeagueInterest.resync_calls, 1,
			"the sliced creation re-synced interest more than once")


func test_the_table_cache_survives_an_unrelated_write() -> void:
	_open("Write Budget", WRITE_SEED, ["PL"])
	assert_true(PLDatabase.table_exists("club"), "the save lost its club table")
	var before := PLDatabase.query_count
	assert_true(PLDatabase.table_exists("club"), "the second table probe missed the table")
	assert_eq(PLDatabase.query_count - before, 0, "the table probe re-read sqlite_master")
	PLDatabase.execute("UPDATE save_meta SET value = value WHERE key = 'name';")
	before = PLDatabase.query_count
	assert_true(PLDatabase.table_exists("club"), "the probe forgot the table after a write")
	assert_eq(PLDatabase.query_count - before, 0, "a plain write dropped the table cache")
	PLDatabase.execute("CREATE TABLE boot_budget_probe (id INTEGER);")
	assert_true(PLDatabase.table_exists("boot_budget_probe"), "a new table hid from the probe")
	PLDatabase.execute("DROP TABLE boot_budget_probe;")
	assert_false(PLDatabase.table_exists("boot_budget_probe"), "a dropped table stayed cached")


func test_a_boot_create_settles_the_calendar_once() -> void:
	_open("Boot Budget", SEASON_SEED, ["PL", "LL"], true, true)
	assert_eq(FixtureScheduler.apply_calls, 1, "the boot applied the calendar more than once")
	assert_eq(FixturesConstraints.scan_calls, 1, "the boot scanned the fixtures more than once")
	assert_eq(LeagueInterest.resync_calls, 1, "the boot re-synced interest more than once")
	assert_false(PLDatabase.defer_schedule, "the boot left the schedule suspended")
	assert_eq(LeagueInterest.pending_installs(), 0, "the boot left installs without a re-sync")
	var fixed := FixturesConstraints.scan("fixtures")
	assert_true(bool(fixed.get("ok", false)),
		"the boot left a schedule breach: %s" % str(fixed.get("breaches", [])))
	var interest := InterestConstraints.scan("interest")
	assert_true(bool(interest.get("ok", false)),
		"the boot left an interest breach: %s" % str(interest.get("breaches", [])))
