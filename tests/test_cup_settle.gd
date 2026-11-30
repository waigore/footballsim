extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_cup_settle")
var CACHE_DIR := TestScratch.dir("cache_test_cup_settle")
const SEED := 613

var season: LeagueSeason = null

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Cup Settle", "generated", "fixture_days", SEED, ["PL"], true)

func after_all() -> void:
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func test_a_league_night_keeps_its_own_book() -> void:
	var fx := _first("PL")
	assert_false(fx.is_empty(), "the season installed no league fixture")
	LeagueSeasonSim.fixture(season, fx)
	var league := _count("SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = 'PL';")
	assert_true(league >= 22, "a league night recorded fewer than two elevens")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = 'FAC';"),
		0, "a league night wrote a cup appearance")


func test_a_cup_night_records_appearances_cards_and_knocks() -> void:
	var fixtures := _round("FAC", "R1")
	assert_true(fixtures.size() >= 2, "the FA Cup first round installed no ties")
	var reds := {}
	var doubles := {}
	var knocks := {}
	var clubs := {}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for fx in fixtures:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		clubs[home] = true
		clubs[away] = true
		LeagueSeasonSim.fixture(season, fx)
		var fixture_id := str(fx["id"])
		for row in _events(fixture_id, "red"):
			reds[str(row["player_id"])] = true
		for row in _doubles(fixture_id):
			doubles[str(row["player_id"])] = true
		for row in _events(fixture_id, "injury"):
			knocks[str(row["player_id"])] = true
	PLDatabase.transaction("COMMIT;")
	var apps := _count("SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = 'FAC' "
		+ "AND apps > 0;")
	assert_true(apps >= 44, "the cup round recorded fewer than two elevens a tie")
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM league_player_stat WHERE competition_id = 'FAC';"):
		assert_true(clubs.has(str(row["club_id"])),
			"a cup appearance is filed under a club that did not play")
	assert_true(reds.size() > 0, "the round drew no red card, so the ban path stayed unproven")
	assert_true(knocks.size() > 0, "the round drew no knock, so the injury path stayed unproven")
	var banned := _ids("SELECT player_id FROM league_absence WHERE kind = 'suspension' "
		+ "AND competition_id = 'FAC';")
	for player_id in reds.keys():
		assert_true(banned.has(player_id), "a cup red did not ban the cup")
	for player_id in banned.keys():
		assert_true(reds.has(player_id) or doubles.has(player_id),
			"a cup ban was booked without a card on the night")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_absence WHERE kind = 'suspension' "
		+ "AND competition_id <> 'FAC';"), 0, "a cup red emptied an XI outside its cup")
	var hurt := _ids("SELECT player_id FROM league_absence WHERE kind = 'injury';")
	assert_eq(hurt.size(), knocks.size(), "a cup knock did not reach the body")
	for player_id in knocks.keys():
		assert_true(hurt.has(player_id), "a cup knock left a player available")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_absence WHERE kind = 'injury' "
		+ "AND competition_id <> '';"), 0, "a cup knock picked a competition")
	assert_true(_count("SELECT COUNT(*) AS n FROM league_discipline WHERE competition_id = 'FAC';") > 0,
		"a cup yellow was not recorded for the encyclopedia")


func _first(competition_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? AND status = 'pending' "
		+ "ORDER BY id LIMIT 1;", [competition_id])

func _round(competition_id: String, round_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? "
		+ "AND status = 'pending' ORDER BY id;", [competition_id, round_id])

func _events(fixture_id: String, kind: String) -> Array:
	return PLDatabase.rows(
		"SELECT player_id FROM match_event WHERE fixture_id = ? AND kind = ?;",
		[fixture_id, kind])

func _doubles(fixture_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT player_id FROM match_event WHERE fixture_id = ? AND kind = 'yellow' "
		+ "GROUP BY player_id HAVING COUNT(*) >= 2;", [fixture_id])

func _ids(sql: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(sql):
		out[str(row["player_id"])] = true
	return out

func _count(sql: String) -> int:
	return int(PLDatabase.row(sql).get("n", 0))
