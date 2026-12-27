extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_reserve_teams")
var CACHE_DIR := TestScratch.dir("cache_test_reserve_teams")
const SEED := 5151
const PORTUGUESE := ["LP1", "LP2"]
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeasonCore = null
var slug := ""


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = _finished("Portuguese Pair", SEED, PORTUGUESE)
	assert_not_null(season, "the Portuguese pair season was not created")
	slug = season.save.slug
	TestSeasonMint.snapshot(season, SAVE_DIR, PRISTINE)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _finished(name: String, seed: int, comps: Array) -> LeagueSeasonCore:
	var built := LeagueSeasonCore.create(name, "generated", "fixture_days", seed, comps)
	if built == null:
		return null
	TestSeasonMint.mark_finished(built)
	return built


func _fresh() -> LeagueSeasonCore:
	if season != null:
		season.close()
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE)
	assert_not_null(season, "the Portuguese pair did not reopen")
	return season


func test_the_shared_helpers_refuse_null_and_foreign_inputs() -> void:
	assert_eq(ReserveBTeams.resolve(null, "LP2", "por_dropped", "x").size(), 0,
		"a null season resolved a clash")
	assert_eq(ReserveBTeams.clashes([], "LP2", "x").size(), 0, "no active LP2 still clashed")


func test_the_shared_drop_refills_the_portuguese_second_tier() -> void:
	var current := _fresh()
	var filial := ""
	for club_id in PLRepository.shared().club_ids("LP2"):
		if PortugalBTeams.is_filial(str(club_id)):
			filial = str(club_id)
			break
	var senior := PortugalBTeams.senior_of(filial)
	LeaguePyramid.move_club(senior, "LP2")
	var leaving := ""
	for club_id in PLRepository.shared().club_ids("LP2"):
		var other := str(club_id)
		if other != filial and not PortugalBTeams.is_filial(other):
			leaving = other
			break
	LeaguePyramid.move_club(leaving, "LP1")
	var found := PortugalBTeams.resolve(current)
	assert_true(found.size() > 0, "the cohabitation did not clash")
	assert_eq(PLCompetitions.clubs("LP2"), 18,
		"the shared refill did not keep Liga Portugal 2 at eighteen")
	var refilled: Array = (found[0] as Dictionary).get("refilled", [])
	assert_true(refilled.size() > 0, "the shared drop promoted no replacement")
	assert_true(PortugalBTeams.is_filial(str(refilled[0])),
		"the replacement changed the reserve mix")
	assert_eq(PortugalBTeams.tier_of(PortugalBTeams.senior_of(str(refilled[0]))), "LP1",
		"the replacement reserve has no senior in Liga Portugal")
	current.close()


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


func test_invalidate_clears_the_cached_reserve_owner() -> void:
	var filial := _filial()
	var club_id := str(filial.get("id", ""))
	ReserveBTeams.senior_of(club_id)
	PLRepository.shared().invalidate()
	PLDatabase.query_count = 0
	ReserveBTeams.senior_of(club_id)
	assert_gt(PLDatabase.query_count, 0, "invalidate left the reserve_of cache warm")


