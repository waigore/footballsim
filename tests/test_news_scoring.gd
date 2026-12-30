extends GdToolsTest


func test_unknown_kinds_fall_back_to_the_default_base() -> void:
	assert_eq(NewsScoring.score("no_such_kind", 0, 0, 0, false, false),
		NewsScoring.DEFAULT_BASE, "an unknown kind did not use the default base")


func test_reputation_and_rating_scale_to_their_maxima() -> void:
	assert_eq(NewsScoring.score("signed", 0, 0, 0, false, false), 40,
		"signed base drifted")
	assert_eq(NewsScoring.score("signed", 99, 0, 0, false, false), 60,
		"a top reputation did not add its full bonus")
	assert_eq(NewsScoring.score("signed", 0, 99, 0, false, false), 50,
		"a top player rating did not add its full bonus")
	assert_eq(NewsScoring.score("signed", 0, 50, 0, false, false), 45,
		"a half rating did not add half the bonus")


func test_fee_bands_step_at_each_threshold() -> void:
	assert_eq(NewsScoring.score("signed", 0, 0, 999_999, false, false), 40,
		"a fee under one million drew a band")
	assert_eq(NewsScoring.score("signed", 0, 0, 1_000_000, false, false), 44,
		"one million did not draw the first band")
	assert_eq(NewsScoring.score("signed", 0, 0, 5_000_000, false, false), 48,
		"five million did not draw the second band")
	assert_eq(NewsScoring.score("signed", 0, 0, 15_000_000, false, false), 52,
		"fifteen million did not draw the third band")
	assert_eq(NewsScoring.score("signed", 0, 0, 50_000_000, false, false), 56,
		"fifty million did not draw the top band")


func test_derby_and_followed_bonuses_apply() -> void:
	var plain := NewsScoring.score("signed", 0, 0, 0, false, false)
	assert_eq(NewsScoring.score("signed", 0, 0, 0, true, false), plain + 10,
		"the derby bonus was wrong")
	assert_eq(NewsScoring.score("signed", 0, 0, 0, false, true), plain + 14,
		"the followed bonus was wrong")


func test_the_total_clamps_to_one_hundred() -> void:
	var top := NewsScoring.score("cup_final", 99, 99, 80_000_000, true, true)
	assert_eq(top, 100, "the top story did not clamp to one hundred")
	assert_lte(top, 100, "a score passed the ceiling")
	assert_gte(NewsScoring.score("rumour", 0, 0, 0, false, false), 0,
		"a score went negative")
