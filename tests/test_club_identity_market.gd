extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_club_identity_market")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _club_in(competition_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[competition_id])
	assert_true(not row.is_empty(), "%s has no clubs" % competition_id)
	return str(row.get("id", ""))


func _raw_row(club_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT id, competition_id, country, stub, capacity FROM club WHERE id = ?;",
		[club_id])


func test_club_row_accessor_caches_the_raw_row() -> void:
	var club_id := _club_in("PL")
	var expected := _raw_row(club_id)
	PLRepositoryClubs.shared().club_row(club_id)
	PLDatabase.query_count = 0
	var row := PLRepositoryClubs.shared().club_row(club_id)
	for key in expected:
		assert_eq(str(row.get(key, "")), str(expected[key]), "club_row lost %s" % key)
	assert_eq(PLDatabase.query_count, 0, "a warm club row was re-queried")


func test_market_club_row_consumer_reuses_the_cached_row() -> void:
	var club_id := _club_in("PL")
	ClubLinks._club(club_id)
	PLDatabase.query_count = 0
	assert_eq(str(ClubLinks._club(club_id).get("id", "")), club_id,
		"ClubLinks read a different club id")
	assert_eq(PLDatabase.query_count, 0, "ClubLinks re-queried the club row")


func test_market_country_wrappers_reuse_the_cached_row() -> void:
	var club_id := _club_in("PL")
	var expected := MarketFFPMeasure.association_of(club_id)
	assert_true(expected != "", "the club has no association")
	PLDatabase.query_count = 0
	assert_eq(MarketFFPMeasure.association_of(club_id), expected,
		"MarketFFPMeasure read a different association")
	assert_eq(MarketLists._country_of(club_id), expected,
		"MarketLists read a different association")
	assert_eq(PLDatabase.query_count, 0, "a warm market club country was re-queried")


func test_club_shape_warms_the_row_cache() -> void:
	var club_id := _club_in("LL")
	PLRepositoryClubs.shared().club(club_id)
	PLDatabase.query_count = 0
	assert_eq(str(PLRepositoryClubs.shared().club_row(club_id).get("id", "")), club_id,
		"the club shape did not warm the row cache")
	assert_eq(PLDatabase.query_count, 0, "the shaped club re-queried its row")


func test_unknown_and_blank_ids_stay_empty() -> void:
	assert_true(PLRepositoryClubs.shared().club_row("NO_SUCH_CLUB").is_empty(),
		"an unknown club produced a row")
	assert_true(PLRepositoryClubs.shared().club_row("").is_empty(),
		"a blank club produced a row")
	assert_true(ClubLinks._club("NO_SUCH_CLUB").is_empty(),
		"ClubLinks invented a club row")
	assert_eq(MarketFFPMeasure.association_of("NO_SUCH_CLUB"), "",
		"an unknown club got an association")
	assert_eq(MarketFFPMeasure.association_of(""), "", "a blank club got an association")
	assert_eq(MarketLists._country_of("NO_SUCH_CLUB"), "",
		"an unknown club got a market country")
	assert_eq(MarketLists._country_of(""), "", "a blank club got a market country")


func test_invalidate_clears_the_club_row_cache() -> void:
	var club_id := _club_in("PL")
	PLRepositoryClubs.shared().club_row(club_id)
	PLRepositoryClubs.shared().invalidate()
	PLDatabase.query_count = 0
	PLRepositoryClubs.shared().club_row(club_id)
	assert_gt(PLDatabase.query_count, 0, "invalidate left the club row cache warm")
