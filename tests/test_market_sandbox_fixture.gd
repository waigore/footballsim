extends GdToolsTest


const SEED := 6150


func test_the_official_fixture_hands_the_sandbox_a_cached_pristine() -> void:
	TestMarketFixture.open("sandbox_fixture_official", SEED)
	assert_true(TestMarketFixture.ready(), "the official fixture never minted")
	assert_false(TestPristineSeasons.cached(TestMarketFixture.CACHE_STEM).is_empty(),
		"the official fixture cached no pristine")
	TestMarketFixture.close()
	TestMarketFixture.open("sandbox_fixture_official", SEED)
	assert_true(TestMarketFixture.ready(), "the official fixture did not reopen")
	var season := TestMarketFixture.fresh("Sandbox Fixture Official")
	assert_not_null(season, "the official pristine did not restore")
	for row in PLDatabase.rows("SELECT club_id FROM club_finance ORDER BY club_id;"):
		var club_id := str(row["club_id"])
		assert_lte(float(PLDatabase.row("SELECT wage_budget FROM club_finance WHERE club_id = ?;",
			[club_id]).get("wage_budget", 0)), float(MarketFinance.annual_wages(club_id)) * 2.0,
			"%s opens with more wage budget than payroll" % club_id)
	TestMarketFixture.close_all([season])
	assert_false(TestPristineSeasons.cached(TestMarketFixture.CACHE_STEM).is_empty(),
		"closing the fixture dropped the process cache")


func test_an_unpriced_fixture_mints_without_the_wage_overlay() -> void:
	TestMarketFixture.open("sandbox_fixture_unpriced", SEED, false)
	assert_true(TestMarketFixture.ready(), "the unpriced fixture never minted")
	var season := TestMarketFixture.fresh("Sandbox Fixture Unpriced")
	assert_not_null(season, "the unpriced pristine did not restore")
	for row in PLDatabase.rows("SELECT club_id FROM club_finance ORDER BY club_id;"):
		var club_id := str(row["club_id"])
		assert_true(float(MarketFinance.annual_wages(club_id))
			<= float(PLDatabase.row("SELECT wage_budget FROM club_finance WHERE club_id = ?;",
				[club_id]).get("wage_budget", 0)),
			"%s opens over its wage budget" % club_id)
	TestMarketFixture.close_all([season])
	assert_false(TestPristineSeasons.cached(TestMarketFixture.UNFUNDED_STEM).is_empty(),
		"the unpriced fixture cached no pristine")
