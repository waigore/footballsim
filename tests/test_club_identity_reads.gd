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


func _filial() -> Dictionary:
	var row := PLDatabase.row(
		"SELECT id, reserve_of FROM club WHERE reserve_of <> '' AND stub = 0 ORDER BY id LIMIT 1;")
	assert_true(not row.is_empty(), "the seed has no reserve side")
	return row


func _warm(club_id: String) -> void:
	LeagueTie.club_name(club_id)
	ReserveBTeams.tier_of(club_id)
	LeaguePyramidLinks.index()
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
	assert_eq(PLDatabase.query_count, 0, "a warm club name was re-queried")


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
	assert_eq(LeagueTie.club_name(""), "", "LeagueTie invented a name for a blank id")


func test_reserve_wrappers_reuse_the_cached_reserve_owner() -> void:
	var row := _filial()
	var filial := str(row.get("id", ""))
	var senior := str(row.get("reserve_of", ""))
	var plain := _club_in("PL")
	assert_true(ReserveBTeams.is_filial(filial), "the reserve side is not a filial")
	assert_eq(ReserveBTeams.senior_of(filial), senior,
		"the reserve side read the wrong senior")
	assert_eq(ReserveBTeams.senior_of(senior), "", "a senior side is its own reserve")
	assert_true(LeagueSpainPyramid.is_filial(filial), "the Spanish owner lost the filial")
	assert_true(LeagueSpainLadder.is_filial(filial), "the ladder owner lost the filial")
	assert_true(DutchEurope._is_filial(filial), "DutchEurope lost the filial")
	assert_true(GeometryPyramidScopes._is_filial(filial),
		"GeometryPyramidScopes lost the filial")
	ReserveBTeams.senior_of(filial)
	ReserveBTeams.senior_of(plain)
	LeagueSpainPyramid.is_filial(filial)
	LeagueSpainLadder.is_filial(filial)
	DutchEurope._is_filial(filial)
	GeometryPyramidScopes._is_filial(filial)
	PLDatabase.query_count = 0
	assert_true(ReserveBTeams.is_filial(filial), "a warm filial changed")
	assert_eq(ReserveBTeams.senior_of(filial), senior, "a warm senior changed")
	assert_true(LeagueSpainPyramid.is_filial(filial), "the warm Spanish owner changed")
	assert_true(LeagueSpainLadder.is_filial(filial), "the warm ladder owner changed")
	assert_true(DutchEurope._is_filial(filial), "the warm Dutch owner changed")
	assert_true(GeometryPyramidScopes._is_filial(filial), "the warm geometry owner changed")
	assert_false(ReserveBTeams.is_filial(plain), "a top-flight club is a filial")
	assert_false(DutchEurope._is_filial(plain), "DutchEurope called a senior club a filial")
	assert_false(LeagueSpainPyramid.is_filial(plain),
		"LeagueSpainPyramid called a senior club a filial")
	assert_eq(PLDatabase.query_count, 0, "a warm reserve_of was re-queried")
	assert_eq(ReserveBTeams.senior_of("NO_SUCH_CLUB"), "", "an unknown club got a senior")
	assert_false(ReserveBTeams.is_filial("NO_SUCH_CLUB"), "an unknown club became a filial")
	assert_eq(ReserveBTeams.senior_of(""), "", "a blank club got a senior")
	assert_false(ReserveBTeams.is_filial(""), "a blank club became a filial")

