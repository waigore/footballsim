extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_midseason_league_stage")
var CACHE_DIR := TestScratch.dir("cache_midseason_league_stage")
var season = null
var home := ""
var away := ""
var other := ""


func before_all() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	var job = MidseasonTestFixture.begin_epoch("League Stage BSA", "generated", ["BSA"],
		false, [], false, false, false, "europe", 7107)
	season = job.run_to_end()
	assert_false(job.failed, str(job.error))
	assert_not_null(season, "the league-stage save was not created")
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'BSA' ORDER BY id LIMIT 3;"):
		clubs.append(str(row.get("id", "")))
	assert_eq(clubs.size(), 3, "the league-stage save did not seed three clubs")
	home = str(clubs[0])
	away = str(clubs[1])
	other = str(clubs[2])


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _cache() -> SeasonMidseasonCache:
	var cache := SeasonMidseasonCache.new()
	cache.load_chunk([home, away, other])
	cache.finish()
	return cache


func _state() -> Dictionary:
	return {
		"season": season, "save": season.save, "epoch": "2026-12-01",
		"flush": SeasonMidseasonFlush.new(season.save), "cache": _cache(),
		"kinds": {"BSA": "league"}, "seed_scores": {},
		"season_seed": int(season.rng.seed),
		"cond": FixtureConditions.multiplier("clear"),
		"settled": 0, "real_scores": 0, "fast_sim": 0,
		"league_ids": ["BSA"], "league_index": 0, "league_current": "BSA",
		"league_pos": 0, "league_split_checked": false,
		"league_ties": {}, "league_ties_loaded": false,
	}


func _insert_fixture(fixture_id: String, stage: String, home_id: String,
		away_id: String) -> void:
	assert_true(PLDatabase.insert_many("league_fixture",
		["id", "competition_id", "matchday", "kickoff", "kickoff_time",
			"home_club_id", "away_club_id", "status", "stage", "leg"],
		[[fixture_id, "BSA", 1, "2026-07-01", "15:00", home_id, away_id,
			"pending", stage, 1]], "REPLACE"),
		"the staged league fixture was not stored")


func _insert_tie(stage: String, tie_index: int, home_id: String, away_id: String) -> void:
	assert_true(PLDatabase.insert_many("cup_tie",
		["competition_id", "round_id", "tie_index", "home_club_id", "away_club_id"],
		[["BSA", stage, tie_index, home_id, away_id]], "REPLACE"),
		"the staged league tie was not stored")


func test_empty_league_rows_are_an_empty_list() -> void:
	var rows: Array = SeasonMidseasonLeagueStage._load_league_rows(
		{"epoch": "2026-12-01"}, "NO-SUCH-LEAGUE")
	assert_eq(rows.size(), 0, "a missing competition returned league rows")


func test_a_full_fixture_burst_flushes_before_the_next_league_row() -> void:
	var state := _state()
	var flush: SeasonMidseasonFlush = state["flush"]
	for i in 399:
		flush.add_fixture("BSA", "", "burst-%d" % i, 1, 0)
	state["league_fixtures"] = [["burst-live", "2026-07-01", "15:00", "", 0, home, away]]
	SeasonMidseasonLeagueStage.step(state)
	assert_true(flush.fixtures.size() < 400,
		"a full fixture burst did not flush under the query cap")
	assert_eq(int(state.get("league_pos", -1)), 1,
		"the burst step did not consume the live league row")


func test_a_staged_league_row_without_a_tie_is_played_plain() -> void:
	_insert_fixture("BSA-plain-0-1", "plain", home, away)
	var state := _state()
	state["league_fixtures"] = [["BSA-plain-0-1", "2026-07-01", "15:00", "plain", 1,
		home, away]]
	SeasonMidseasonLeagueStage.step(state)
	assert_true(bool(state.get("league_ties_loaded", false)),
		"the staged league row did not load its tie map")
	assert_eq(int(state.get("settled", 0)), 1,
		"the staged league row without a tie was not settled")


func test_a_completed_staged_tie_flushes_and_reloads_league_rows() -> void:
	_insert_fixture("BSA-final-0-1", "final", home, away)
	_insert_tie("final", 0, home, away)
	var state := _state()
	state["league_fixtures"] = [["BSA-final-0-1", "2026-07-01", "15:00", "final", 1,
		home, away]]
	SeasonMidseasonLeagueStage.step(state)
	assert_false(bool(state.get("league_ties_loaded", true)),
		"a completed staged tie kept the league tie map loaded")
	assert_eq(int(state.get("settled", 0)), 1,
		"the completed staged league tie was not settled")


func test_an_open_staged_tie_keeps_the_round_unflushed() -> void:
	_insert_fixture("BSA-semi-0-1", "semi", home, away)
	_insert_tie("semi", 0, home, away)
	_insert_tie("semi", 1, away, other)
	var state := _state()
	state["league_fixtures"] = [["BSA-semi-0-1", "2026-07-01", "15:00", "semi", 1,
		home, away]]
	SeasonMidseasonLeagueStage.step(state)
	assert_true(bool(state.get("league_ties_loaded", false)),
		"an unfinished staged round dropped the league tie map")
	var ties: Dictionary = state["league_ties"]
	assert_eq(str((ties.get("semi\u001f1", {}) as Dictionary).get("winner_club_id", "x")),
		"", "an unfinished staged round wrote a winner for the idle tie")


func test_cached_lineups_keep_player_rows_for_strength() -> void:
	var cache := _cache()
	var xi: Array = cache.xi(home)
	assert_false(xi.is_empty(), "the cached club has no lineup")
	assert_true(xi[0] is Dictionary, "the cached lineup entry is not a player row")
	var strength: Dictionary = PoissonModel.team_strength({}, xi)
	assert_true(float(strength["attack"]) > 0.0, "the cached lineup computed no attack")
	assert_eq(float(PoissonModel.team_strength({})["defence"]), 0.0,
		"an empty team invented a defence")


func test_a_cached_lineup_row_without_attributes_uses_defaults() -> void:
	var cache := _cache()
	var row: Array = ["P1", home, "ST", "ST", null, null, null, null, null, null,
		null, null, null]
	var entry: Dictionary = cache._lineup_entry(row)
	for key in ["sho", "pas", "dri", "def", "phy", "ovr"]:
		assert_eq(float(entry[key]), 50.0, "the cached %s fallback is wrong" % key)
	var gk: Dictionary = entry["gk"]
	for key in ["div", "han", "ref"]:
		assert_eq(float(gk[key]), 30.0, "the cached keeper %s fallback is wrong" % key)


func test_a_league_without_a_split_returns_before_flushing() -> void:
	var state := _state()
	SeasonMidseasonLeagueStage._league_split(state, "BSA")
	assert_false(bool(state.get("league_ties_loaded", false)),
		"a league without a split reloaded its tie map")
