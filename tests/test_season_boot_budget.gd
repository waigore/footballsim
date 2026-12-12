extends GdToolsTest


const SAVE_DIR := "user://test_season_boot_budget_saves"
const CACHE_DIR := "user://cache_test_season_boot_budget"
const SEED := 1626

var held: Array = []


func before_all() -> void:
	LeagueSave.dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	_close()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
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
		(season as LeagueSeason).close()
	held.clear()
	LeagueSave.close()
	PLDatabase.reset()


func test_a_boot_create_settles_the_calendar_once() -> void:
	var season := LeagueSeasonBoot.create("Boot Budget", "generated", "fixture_days", SEED,
		["PL", "LL"], true, [], true, true)
	assert_not_null(season, "the boot create returned no season: %s" % LeagueSave.last_error)
	held.append(season)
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
