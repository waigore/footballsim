extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_club_identity_continental")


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


func test_country_wrappers_reuse_the_cached_country_owner() -> void:
	var club_id := _club_in("PL")
	var country := str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id]).get(
		"country", ""))
	assert_true(country != "", "the club has no country")
	LeagueAfcSeeds.association_of(club_id)
	PLDatabase.query_count = 0
	assert_eq(LeagueAfcSeeds.association_of(club_id), country,
		"LeagueAfcSeeds read a different country")
	assert_eq(LeagueConmebolEntries._club_country(club_id), country,
		"LeagueConmebolEntries read a different country")
	assert_eq(PLDatabase.query_count, 0, "a warm club country was re-queried")


func test_season_state_name_reuses_the_cached_name_owner() -> void:
	var club_id := _club_in("PL")
	var name := str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", ""))
	assert_true(name != "", "the club has no name")
	LeagueSeasonState._club_name(club_id)
	PLDatabase.query_count = 0
	assert_eq(LeagueSeasonState._club_name(club_id), name.to_upper(),
		"LeagueSeasonState read a different name")
	assert_eq(PLDatabase.query_count, 0, "a warm club name was re-queried")
	assert_eq(LeagueSeasonState._club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueSeasonState lost the id fallback")


func test_projection_afc_reads_reuse_the_cached_club_owners() -> void:
	var stub := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'CDR' AND stub = 1 LIMIT 1;").get("id", ""))
	assert_true(stub != "", "no CDR stub exists")
	var aus := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'ALM' AND country = 'AUS' "
		+ "AND stub = 0 LIMIT 1;").get("id", ""))
	assert_true(aus != "", "no Australian A-League club exists")
	CompetitionProjectionAfc._is_eligible(aus)
	CompetitionProjectionAfc._is_stub(stub)
	PLDatabase.query_count = 0
	assert_true(CompetitionProjectionAfc._is_eligible(aus),
		"an Australian club was ineligible")
	assert_true(CompetitionProjectionAfc._is_stub(stub), "a CDR stub was not a stub")
	assert_eq(PLDatabase.query_count, 0, "a warm projection club read was re-queried")
	assert_false(CompetitionProjectionAfc._is_eligible("NO_SUCH_CLUB"),
		"an unknown club was AFC eligible")
	assert_false(CompetitionProjectionAfc._is_stub("NO_SUCH_CLUB"),
		"an unknown club was a stub")
