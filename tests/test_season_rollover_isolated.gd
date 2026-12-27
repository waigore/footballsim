extends GdToolsTest


var RUN := TestRolloverRunner.new(
	TestScratch.dir("saves_season_rollover_isolated_440"),
	TestScratch.dir("cache_season_rollover_isolated_440"))


func before_all() -> void:
	RUN.setup(false)


func after_all() -> void:
	RUN.teardown()


func test_the_isolated_season_run_rolls_and_repeats_itself() -> void:
	var script: Script = load("res://tools/market_sim/season.gd")
	var first: Dictionary = script.run({"seasons": "1", "seed": "7001", "name": "Isolated Run"})
	assert_true(bool(first.get("ok", false)), "the isolated run refused to roll over")
	var log: Array = first.get("log", [])
	assert_eq(log.size(), 1, "the isolated run did not roll over")
	for entry in log:
		assert_true(bool((entry as Dictionary).get("settle_repeat_is_a_no_op", false)),
			"a repeated settle rewrote the save at season %d" % int(entry.get("season", -1)))
		assert_eq(int((entry as Dictionary).get("archived_clubs", 0)), 20,
			"an isolated season archived no table")
	var second: Dictionary = script.run({"seasons": "1", "seed": "7001", "name": "Isolated Run"})
	assert_true(bool(second.get("ok", false)), "the repeated run refused to roll over")
	assert_eq(JSON.stringify(second.get("log", [])), JSON.stringify(log),
		"a repeated isolated run changed its answer")
