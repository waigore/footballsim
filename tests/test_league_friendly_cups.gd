extends GdToolsTest


var opened: Array = []


func before_all() -> void:
	TestFriendliesFixture.open("league_friendly_cups")
	assert_true(TestFriendliesFixture.ready(), "the friendlies pristine was not created")


func after_all() -> void:
	TestFriendliesFixture.close(opened)


func _fresh(name: String):
	var season := TestFriendliesFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_tournament_ids_separate_cups_from_one_off_friendlies() -> void:
	var season = _fresh("tournament_ids")
	assert_false(FriendliesQuery.is_tournament(Friendlies.ONE_OFF_ID),
		"the one-off friendly id was treated as a tournament")
	assert_false(FriendliesQuery.is_tournament("PL"), "a league was treated as a friendly tournament")
	for cid in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC,
			Friendlies.HOSTED_PREFIX + "PL"]:
		assert_true(FriendliesQuery.is_tournament(str(cid)),
			"%s was not treated as a friendly tournament" % cid)
		assert_true(FriendliesQuery.has_fixture(str(cid)),
			"%s lost its fixtures" % cid)
		assert_gt(FriendliesQuery.tournament_fixtures(str(cid)).size(), 0,
			"%s returned an empty fixture list" % cid)
	assert_false(FriendliesQuery.has_fixture(""), "an empty competition id had fixtures")
	assert_true(FriendliesQuery.tournament_fixtures("").is_empty(),
		"an empty competition id returned fixtures")
	var audi := FriendliesQuery.tournament_fixtures(Friendlies.TOUR_AUDI)
	assert_eq(audi.size(), 2, "the Audi Cup lost its semi-final fixtures")
	assert_eq(str((audi[0] as Dictionary).get("competition_id", "")),
		Friendlies.TOUR_AUDI, "the Audi fixture list named another competition")


func test_friendly_cup_tables_keep_their_format_shapes() -> void:
	_fresh("table_shapes")
	assert_eq(FriendlyCupTable.table(Friendlies.TOUR_AUDI).size(), 0,
		"the Audi Cup grew a standings table")
	assert_eq(FriendlyCupTable.table(Friendlies.TOUR_EMIRATES).size(), 4,
		"the Emirates Cup lost its table clubs")
	assert_eq(FriendlyCupTable.table(Friendlies.TOUR_ICC).size(), 8,
		"the ICC lost its table clubs")
	var emirates := FriendlyCupRules.build(Friendlies.FORMAT_EMIRATES, "2026/27", "",
		"", "Emirates Stadium", ["2026-07-25", "2026-07-26"], true)
	assert_eq(int((emirates.get("scoring", {}) as Dictionary).get("goal_bonus", 0)), 1,
		"the Emirates scoring note lost its goal bonus")
	var icc := FriendlyCupRules.build(Friendlies.FORMAT_ICC, "2026/27", "", "", "",
		["2026-07-25", "2026-07-26", "2026-07-27"], true)
	assert_eq(int((icc.get("scoring", {}) as Dictionary).get("pens_win", 0)), 2,
		"the ICC scoring note lost its shootout win points")
