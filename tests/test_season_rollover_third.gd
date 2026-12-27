extends GdToolsTest


var RUN := TestRolloverRunner.new(
	TestScratch.dir("saves_season_rollover_third_440"),
	TestScratch.dir("cache_season_rollover_third_440"))


func before_all() -> void:
	RUN.setup()


func after_all() -> void:
	RUN.teardown()


func test_a_second_season_can_be_played_out() -> void:
	var season = RUN.finished("Third Season")
	var first: Dictionary = TestRolloverRunner.apply(season)
	assert_true(bool(first.get("ok", false)), "season two did not start")
	RUN.mark_finished(season)
	assert_eq(season.save.status(), "complete", "season two never completed")
	var second: Dictionary = TestRolloverRunner.apply(season)
	assert_true(bool(second.get("ok", false)), "season three did not start")
	assert_eq(season.save.season_index(), 2, "the save did not reach season three")
	assert_eq(season.save.season_label(), "2028-29", "the third label is wrong")
	assert_eq(RUN.archive_table(1, "PL").size(), 20, "season two was not archived")
	assert_eq(RUN.archive_table(2, "PL").size(), 0, "season three was archived before it played")
	assert_eq(int(RUN.archive_table(1, "PL")[0]["position"]), 1,
		"season two's archive is unordered")
