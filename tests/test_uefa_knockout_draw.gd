extends GdToolsTest


const SEED := 630631
const UCL := "UCL"

var SAVE_DIR := TestScratch.dir("saves_uefa_ko_draw")
var CACHE_DIR := TestScratch.dir("cache_uefa_ko_draw")

var season: LeagueSeason = null
var table_ids: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("UEFA KO Draw", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(season, "the UEFA season was not created")
	_build_table()


func after_all() -> void:
	if season != null:
		season.close()
	season = null
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _club(country: String, skip: int) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE country = ? AND stub = 0 ORDER BY id LIMIT 1 OFFSET ?;",
		[country, skip])
	if rows.is_empty():
		return ""
	return str((rows[0] as Dictionary).get("id", ""))


func _build_table() -> void:
	table_ids = [
		_club("ENG", 0), _club("ESP", 0), _club("GER", 0), _club("ITA", 0),
		_club("ESP", 1), _club("GER", 1), _club("ITA", 1), _club("ESP", 2),
		_club("ENG", 1), _club("ESP", 3), _club("GER", 2), _club("GER", 3),
		_club("ITA", 2), _club("ITA", 3), _club("ESP", 4), _club("ESP", 5),
		_club("ENG", 2), _club("ITA", 4), _club("GER", 4), _club("GER", 5),
		_club("ITA", 5), _club("ESP", 6), _club("ITA", 6), _club("ENG", 3),
	]
	for club_id in table_ids:
		assert_true(str(club_id) != "", "the seed has no club for every table row")


func _reset() -> void:
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id = ?;", [UCL])
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id = ?;", [UCL])
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id = ?;", [UCL])
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = ?;", [UCL])
	for i in range(table_ids.size()):
		PLDatabase.execute(
			"INSERT INTO league_table (club_id, competition_id, points) VALUES (?, ?, ?);",
			[str(table_ids[i]), UCL, 24 - i])
	PLRepository.shared().invalidate()


func _ties(round_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? ORDER BY tie_index;",
		[UCL, round_id])


func _settle_play_off() -> Array:
	var winners: Array = []
	var ties := _ties("KOPO")
	assert_eq(ties.size(), 8, "the play-off lost a tie")
	for i in range(ties.size()):
		var tie: Dictionary = ties[i]
		var winner := str(tie["home_club_id"])
		if i == 0:
			winner = str(tie["away_club_id"])
		PLDatabase.execute(
			"UPDATE cup_tie SET winner_club_id = ? WHERE competition_id = ? "
			+ "AND round_id = 'KOPO' AND tie_index = ?;", [winner, UCL, i])
		winners.append(winner)
	return winners


func test_the_knockout_playoff_never_pairs_one_association() -> void:
	_reset()
	assert_true(LeagueUefaKnockout.seed(season, UCL), "the knockout play-off was not drawn")
	var seeded: Array = table_ids.slice(8, 16)
	var ties := _ties("KOPO")
	assert_eq(ties.size(), 8, "the play-off lost a tie")
	for tie in ties:
		var home := str((tie as Dictionary)["home_club_id"])
		var away := str((tie as Dictionary)["away_club_id"])
		assert_ne(LeagueUefa.association_of(home), LeagueUefa.association_of(away),
			"the play-off paired %s with %s" % [home, away])
		assert_true(seeded.has(away), "the play-off lost its seeded club %s" % away)


func test_the_round_of_16_keeps_seeds_apart_before_the_quarter_final() -> void:
	_reset()
	assert_true(LeagueUefaKnockout.seed(season, UCL), "the knockout play-off was not drawn")
	var winners := _settle_play_off()
	LeagueUefaKnockout.after_round(season, UCL, "KOPO")
	var ties := _ties("R16")
	assert_eq(ties.size(), 8, "the round of 16 lost a tie")
	var top: Array = table_ids.slice(0, 8)
	for tie in ties:
		var home := str((tie as Dictionary)["home_club_id"])
		var away := str((tie as Dictionary)["away_club_id"])
		assert_ne(LeagueUefa.association_of(home), LeagueUefa.association_of(away),
			"the round of 16 paired %s with %s" % [home, away])
		assert_true(top.has(away), "the higher seed %s lost the second leg at home" % away)
		assert_true(winners.has(home), "the round of 16 lost a play-off winner")
