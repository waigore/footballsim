extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_advance_fuzz_1100")
var CACHE_DIR := TestScratch.dir("cache_advance_fuzz_1100")
const SEED := 1100
const TARGETS := 5

var pristine := ""
var opened: Array = []


func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("Advance Fuzz", "generated", "", SEED)
	assert_not_null(built, "the advance fuzz pristine was not created")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine = ""
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func test_seeded_targets_keep_the_bounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for index in range(TARGETS):
		var season := TestSeasonMint.restore(SAVE_DIR, "fuzz_%d" % index, pristine)
		assert_not_null(season, "fuzz save %d was not restored" % index)
		opened.append(season)
		var span := rng.randi_range(1, 10)
		var target := FixtureCalendar.add_days(str(season.save.current_date()), span)
		var watch := rng.randi_range(0, 1) == 1
		if watch:
			for fx in season.record.fixtures.all():
				if str(fx["kickoff"]) > str(season.save.current_date()) \
						and str(fx["kickoff"]) < target:
					season.set_watch(str(fx["id"]), true)
					break
		var before := SeasonAdvanceConstraints.snapshot(season)
		var result: Dictionary = LeagueSeasonAdvance.to_date(season, target).run_to_end()
		var report := SeasonAdvanceConstraints.scan("to_date",
			{"season": season, "target": target, "before": before})
		assert_true(bool(report.get("ok", false)),
			"target %d/%d reported %s" % [index, span, JSON.stringify(report.get("breaches"))])
		if not bool(result.get("complete", false)):
			assert_eq(str(season.save.current_date()), target,
				"target %d landed on another day" % index)
		assert_true(bool(SeasonAdvanceConstraints.scan("state").get("ok", false)),
			"fuzz save %d failed the state gate" % index)
