extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_greece_calendar")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_generated_greek_regular_season_ends_in_march() -> void:
	var rules := LeagueRulesTemplates.template("GSL")
	var clubs: Array = []
	for i in range(14):
		clubs.append("GSL-T%02d" % i)
	_assert_regular(FixtureCalendar.generate(clubs, rules, 1886, "GSL"), "generated")


func test_real_greek_regular_season_ends_in_march() -> void:
	_assert_regular(FixtureCalendar.real_rows("GSL"), "real")


func _assert_regular(rows: Array, label: String) -> void:
	assert_eq(rows.size(), 182, "%s regular season is not 182 fixtures" % label)
	var low := 999
	var high := 0
	var last := ""
	for raw in rows:
		var fx: Dictionary = raw
		var matchday := int(fx.get("matchday", 0))
		low = mini(low, matchday)
		high = maxi(high, matchday)
		if str(fx.get("kickoff", "")) > last:
			last = str(fx.get("kickoff", ""))
	assert_eq(low, 1, "%s regular season does not start at matchday 1" % label)
	assert_eq(high, 26, "%s regular season is not 26 matchdays" % label)
	assert_true(last <= "2027-03-31", "%s regular season runs past March" % label)
