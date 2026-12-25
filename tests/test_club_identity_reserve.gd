extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_club_identity_reserve")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _filial() -> Dictionary:
	var row := PLDatabase.row(
		"SELECT id, reserve_of FROM club WHERE reserve_of <> '' AND stub = 0 ORDER BY id LIMIT 1;")
	assert_true(not row.is_empty(), "the seed has no reserve team")
	return row


func _senior() -> String:
	var row := PLDatabase.row(
		"SELECT id FROM club WHERE reserve_of = '' AND stub = 0 ORDER BY id LIMIT 1;")
	assert_true(not row.is_empty(), "the seed has no senior club")
	return str(row.get("id", ""))


func test_reserve_of_accessor_reuses_its_cached_owner() -> void:
	var filial := _filial()
	var club_id := str(filial.get("id", ""))
	var senior := str(filial.get("reserve_of", ""))
	ReserveBTeams.senior_of(club_id)
	PLDatabase.query_count = 0
	assert_eq(PLRepository.shared().club_reserve_of(club_id), senior,
		"the reserve_of accessor read a different senior")
	assert_eq(PLDatabase.query_count, 0, "a warm reserve_of was re-queried")


func test_filial_wrappers_share_the_cached_reserve_of_owner() -> void:
	var filial := _filial()
	var club_id := str(filial.get("id", ""))
	var senior := str(filial.get("reserve_of", ""))
	ReserveBTeams.senior_of(club_id)
	PLDatabase.query_count = 0
	assert_eq(ReserveBTeams.senior_of(club_id), senior, "ReserveBTeams lost the senior")
	assert_true(ReserveBTeams.is_filial(club_id), "ReserveBTeams called a reserve a senior")
	assert_true(LeagueSpainPyramid.is_filial(club_id),
		"LeagueSpainPyramid lost the filial")
	assert_true(LeagueSpainLadder.is_filial(club_id), "LeagueSpainLadder lost the filial")
	assert_true(DutchEurope._is_filial(club_id), "DutchEurope lost the filial")
	assert_false(PortugalPlayoff._eligible(club_id), "PortugalPlayoff listed a filial")
	assert_false(BelgiumPlayoff._eligible(club_id), "BelgiumPlayoff listed a filial")
	assert_true(GeometryPyramidScopes._is_filial(club_id),
		"GeometryPyramidScopes lost the filial")
	assert_eq(PLDatabase.query_count, 0, "a warm reserve_of was re-queried")


func test_clubs_by_ids_warms_the_reserve_of_owner() -> void:
	var filial := _filial()
	var club_id := str(filial.get("id", ""))
	var senior := str(filial.get("reserve_of", ""))
	PLRepository.shared().clubs_by_ids([club_id])
	PLDatabase.query_count = 0
	assert_eq(PLRepository.shared().club_reserve_of(club_id), senior,
		"a batch club read missed its reserve_of senior")
	assert_eq(PLDatabase.query_count, 0, "a batch-warmed reserve_of was re-queried")


func test_senior_clubs_are_not_filials_and_unknown_ids_are_empty() -> void:
	var club_id := _senior()
	ReserveBTeams.senior_of(club_id)
	PLDatabase.query_count = 0
	assert_eq(ReserveBTeams.senior_of(club_id), "", "a senior club got a senior")
	assert_false(ReserveBTeams.is_filial(club_id), "a senior club was called a filial")
	assert_true(PortugalPlayoff._eligible(club_id), "PortugalPlayoff dropped a senior")
	assert_true(BelgiumPlayoff._eligible(club_id), "BelgiumPlayoff dropped a senior")
	assert_false(DutchEurope._is_filial(club_id), "DutchEurope called a senior a filial")
	assert_false(LeagueSpainPyramid.is_filial(club_id),
		"LeagueSpainPyramid called a senior a filial")
	assert_false(LeagueSpainLadder.is_filial(club_id),
		"LeagueSpainLadder called a senior a filial")
	assert_false(GeometryPyramidScopes._is_filial(club_id),
		"GeometryPyramidScopes called a senior a filial")
	assert_eq(PLDatabase.query_count, 0, "a warm senior reserve_of was re-queried")
	assert_eq(PLRepository.shared().club_reserve_of("NO_SUCH_CLUB"), "",
		"an unknown club got a senior")
	assert_eq(PLRepository.shared().club_reserve_of(""), "",
		"a blank club got a senior")
