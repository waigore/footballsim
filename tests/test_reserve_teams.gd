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
