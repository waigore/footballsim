extends GdToolsTest


const SAVE_DIR := "user://test_boot_write_budget_saves"
const CACHE_DIR := "user://cache_test_boot_write_budget"
const SEED := 1623

var season: LeagueSeason = null


func before_all() -> void:
	LeagueSave.dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeasonBoot.create("Write Budget", "generated", "fixture_days", SEED,
		["PL"], false)


func after_all() -> void:
	_close()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _close() -> void:
	if season != null:
		season.close()
		season = null
	LeagueSave.close()
	PLDatabase.reset()


func _held() -> LeagueSeason:
	assert_not_null(season, "the write budget season was not created: %s" % LeagueSave.last_error)
	return season


func test_the_development_bootstrap_batches_its_writes() -> void:
	var held := _held()
	PLDatabase.execute("DELETE FROM player_development;")
	PLDatabase.execute("DELETE FROM player_development_history;")
	QueryMeter.reset()
	QueryMeter.begin("dev")
	var seeded := DevelopmentBootstrap.ensure(held.save)
	var spent := QueryMeter.end("dev")
	var written := int(seeded.get("players", 0))
	assert_true(bool(seeded.get("ok", false)),
		"the development bootstrap refused: %s" % JSON.stringify(seeded))
	assert_gt(written, 0, "the bootstrap seeded no development rows")
	assert_lte(spent, int(ceil(written / 40.0)) + 5,
		"the bootstrap spent %d queries for %d players" % [spent, written])


func test_the_table_cache_survives_an_unrelated_write() -> void:
	_held()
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
