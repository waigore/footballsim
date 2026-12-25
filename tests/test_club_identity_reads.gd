extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_club_identity_reads")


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


func _club_name(club_id: String) -> String:
	return str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", ""))


func _club_country(club_id: String) -> String:
	return str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id]).get(
		"country", ""))


func _warm(club_id: String) -> void:
	LeagueTie.club_name(club_id)
	LeagueAfcSeeds.association_of(club_id)
	ReserveBTeams.tier_of(club_id)
	LeaguePyramidLinks.index()
	BanScopeQuery.country_of("PL")
	PLDatabase.query_count = 0


func test_name_wrappers_reuse_the_cached_name_owner() -> void:
	var club_id := _club_in("PL")
	var name := _club_name(club_id)
	assert_true(name != "", "the club has no name")
	_warm(club_id)
	assert_eq(LeagueTie.club_name(club_id), name, "LeagueTie read a different name")
	assert_eq(DutchPeriods._name(club_id), name, "DutchPeriods read a different name")
	assert_eq(LeagueRelegation._club_name(club_id), name,
		"LeagueRelegation read a different name")
	assert_eq(LeagueSeasonState._club_name(club_id), name.to_upper(),
		"LeagueSeasonState read a different name")
	assert_eq(JobView.club_name(club_id), name, "JobView read a different name")
	assert_eq(PLDatabase.query_count, 0, "a warm club name was re-queried")


func test_country_wrappers_reuse_the_cached_country_owner() -> void:
	var club_id := _club_in("PL")
	var country := _club_country(club_id)
	var local_club := _club_in("ALM")
	_warm(club_id)
	assert_true(country != "", "the club has no country")
	assert_eq(LeagueAfcSeeds.association_of(club_id), country,
		"LeagueAfcSeeds read a different country")
	assert_eq(SquadList.association(club_id), country, "SquadList read a different country")
	assert_eq(LeagueConmebolEntries._club_country(club_id), country,
		"LeagueConmebolEntries read a different country")
	assert_eq(PLDatabase.query_count, 0, "a warm club country was re-queried")
	_warm(local_club)
	assert_false(MarketAustralia.is_visa("Australia", MarketAustralia.locals_of(local_club)),
		"MarketAustralia lost the club country rule")
	assert_eq(PLDatabase.query_count, 0, "MarketAustralia re-queried the club country")


func test_competition_wrappers_reuse_the_cached_league_owner() -> void:
	var champ := _club_in("CH")
	var ll2 := _club_in("LL2")
	_warm(champ)
	_warm(ll2)
	assert_eq(LeagueSpainPyramid._tier_of(ll2), "LL2", "the Spanish tier read wrong")
	assert_eq(ReserveBTeams.tier_of(champ), "CH", "ReserveBTeams read the wrong tier")
	assert_eq(PLDatabase.query_count, 0, "a warm club competition was re-queried")
	assert_eq(ReserveBTeams.tier_of("NO_SUCH_CLUB"), "", "an unknown club got a competition")


func test_unknown_and_blank_ids_keep_the_existing_fallbacks() -> void:
	assert_eq(LeagueTie.club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueTie lost the id fallback")
	assert_eq(DutchPeriods._name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"DutchPeriods lost the id fallback")
	assert_eq(LeagueRelegation._club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueRelegation lost the id fallback")
	assert_eq(LeagueSeasonState._club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueSeasonState lost the id fallback")
	assert_eq(JobView.club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"JobView lost the id fallback")
	assert_eq(JobView.club_name(""), "", "JobView invented a name for a blank id")
	assert_eq(LeagueTie.club_name(""), "", "LeagueTie invented a name for a blank id")


func test_ban_scope_country_reads_the_club_country() -> void:
	var club_id := _club_in("PL")
	assert_eq(BanScopeQuery.country_of_club(club_id), BanScopeQuery.country_of("PL"),
		"BanScopeQuery lost the league country")
	_warm(club_id)
	assert_eq(BanScopeQuery.country_of_club("NO_SUCH_CLUB"), "",
		"an unknown club got a country")
	assert_eq(BanScopeQuery.country_of_club(""), "", "a blank club got a country")
