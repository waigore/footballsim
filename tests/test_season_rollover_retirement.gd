extends GdToolsTest


var RUN := TestRolloverRunner.new(
	TestScratch.dir("saves_season_rollover_retirement_440"),
	TestScratch.dir("cache_season_rollover_retirement_440"))


func before_all() -> void:
	RUN.setup()


func after_all() -> void:
	RUN.teardown()


func test_retirement_empties_the_top_of_the_age_curve() -> void:
	var season = RUN.finished("Retirement")
	var result: Dictionary = TestRolloverRunner.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	var old := PLDatabase.row("SELECT COUNT(*) AS n FROM player WHERE age >= 40;")
	assert_eq(int(old.get("n", 0)), 0, "a forty-year-old survived the rollover")
	var history := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_history WHERE season_index = 1 AND kind = 'retired';")
	assert_eq(int(history.get("n", 0)), int((result["aged"] as Dictionary).get("retired", 0)),
		"the retired players left no history")
