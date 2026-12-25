extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_club_identity_jobs_market")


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


func test_job_view_name_reuses_the_cached_name_owner() -> void:
	var club_id := _club_in("PL")
	var name := str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", ""))
	assert_true(name != "", "the club has no name")
	JobView.club_name(club_id)
	PLDatabase.query_count = 0
	assert_eq(JobView.club_name(club_id), name, "JobView read a different name")
	assert_eq(PLDatabase.query_count, 0, "a warm club name was re-queried")
	assert_eq(JobView.club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"JobView lost the id fallback")
	assert_eq(JobView.club_name(""), "", "JobView invented a name for a blank id")


func test_australia_locals_reuse_the_cached_country_owner() -> void:
	var local_club := _club_in("ALM")
	MarketAustralia.locals_of(local_club)
	PLDatabase.query_count = 0
	assert_false(MarketAustralia.is_visa("Australia", MarketAustralia.locals_of(local_club)),
		"MarketAustralia lost the club country rule")
	assert_eq(PLDatabase.query_count, 0, "MarketAustralia re-queried the club country")


func test_ban_scope_country_reads_the_club_country() -> void:
	var club_id := _club_in("PL")
	assert_eq(BanScopeQuery.country_of_club(club_id), BanScopeQuery.country_of("PL"),
		"BanScopeQuery lost the league country")
	assert_eq(BanScopeQuery.country_of_club("NO_SUCH_CLUB"), "",
		"an unknown club got a country")
	assert_eq(BanScopeQuery.country_of_club(""), "", "a blank club got a country")
