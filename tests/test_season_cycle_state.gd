extends GdToolsTest


const CACHE_DIR := "cache_test_season_cycle_state"

var cache_path := ""
var next_id := 0


func before_all() -> void:
	cache_path = TestScratch.dir(CACHE_DIR)
	TestScratch.clear(cache_path)
	PLDatabase.cache_dir = cache_path
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var db := PLDatabase.get_db()
	assert_not_null(db, "the seed database was not opened")
	PLDatabase.execute(
		"CREATE TABLE IF NOT EXISTS league_fixture (id TEXT PRIMARY KEY, "
		+ "competition_id TEXT, status TEXT, stage TEXT);")
	PLDatabase.execute(
		"CREATE TABLE IF NOT EXISTS cup_round (competition_id TEXT, round_id TEXT);")
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.reset()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.clear(cache_path)
	PLDatabase.invalidate_caches()


func _clear_fixtures() -> void:
	PLDatabase.execute("DELETE FROM league_fixture;")


func _fixture(competition_id: String, status: String, stage: String = "") -> void:
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, status, stage) "
		+ "VALUES (?, ?, ?, ?);", ["fx-%d" % next_id, competition_id, status, stage])
	next_id += 1


func _season(actives: Array, fast: Array = [], world: bool = false) -> LeagueSeason:
	var save := LeagueSave.new()
	save.meta = {"world": "on" if world else "off"}
	save.actives = actives.duplicate()
	save.detail_by = {}
	for raw in fast:
		save.detail_by[str(raw)] = LeagueSaveDetails.DETAIL_FAST
	var season := LeagueSeason.new()
	season.save = save
	return season


func test_unplayed_returns_zero_for_missing_or_empty_cycles() -> void:
	assert_eq(SeasonCycleState.unplayed(null, SeasonHemisphere.EUROPE), 0,
		"a null season reported unplayed matches")
	var europe := _season(["PL"])
	assert_eq(SeasonCycleState.unplayed(europe, SeasonHemisphere.SOUTH_AMERICA), 0,
		"an absent cycle reported unplayed matches")
	_clear_fixtures()
	_fixture("PL", "pending")
	_fixture("PL", "pending")
	_fixture("PL", "played")
	_fixture("PL", "pending", CompetitionRules.TIE_STAGE)
	var season := _season(["PL", "BSA"])
	assert_eq(SeasonCycleState.unplayed(season, SeasonHemisphere.EUROPE), 2,
		"the Europe count included played or tie fixtures")
	assert_eq(SeasonCycleState.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 0,
		"the South America count included Europe fixtures")
	_clear_fixtures()


func test_finished_cycle_returns_a_finished_fast_cycle() -> void:
	_clear_fixtures()
	_fixture("PL", "pending")
	_fixture("BSA", "played")
	var season := _season(["PL", "BSA"], ["BSA"])
	assert_eq(SeasonCycleState.finished_cycle(season, false), "",
		"a fast cycle was reported finished while only_fast was off")
	assert_eq(SeasonCycleState.finished_cycle(season, true), SeasonHemisphere.SOUTH_AMERICA,
		"the finished fast cycle was not reported")
	_clear_fixtures()


func test_finished_cycle_returns_a_finished_full_cycle() -> void:
	_clear_fixtures()
	_fixture("PL", "played")
	_fixture("BSA", "pending")
	var season := _season(["PL", "BSA"])
	assert_eq(SeasonCycleState.finished_cycle(season), SeasonHemisphere.EUROPE,
		"the finished full cycle was not reported first")
	assert_eq(SeasonCycleState.finished_cycle(season, true), "",
		"a full cycle was reported finished when only_fast was requested")
	_clear_fixtures()


func test_finished_cycle_returns_a_cup_only_cycle() -> void:
	_clear_fixtures()
	var season := _season([], [], true)
	assert_eq(SeasonCycleState.finished_cycle(season), SeasonHemisphere.EUROPE,
		"a cycle with no active leagues did not fall through to its cups")
