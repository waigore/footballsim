extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_cup_season_455")
var CACHE_DIR := TestScratch.dir("cache_test_cup_season_455")
const SNAP_EUROPE := "_europe_cups.sqlite"
const SNAP_CUP_RUN := "_cup_run.sqlite"
const SNAP_ITALIAN := "_italian_cups.sqlite"

const UCL := "UCL"

var seasons: Array = []
var table_ids: Array = []

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_mint(String(SNAP_EUROPE), "Europe Cups", 77, ["PL", "LL", "BL", "BL2", "SA"])
	_mint(String(SNAP_CUP_RUN), "Cup Run", 99, ["PL"])
	_mint(String(SNAP_ITALIAN), "Italian Cups", 481, ["SA", "SB"])
	_build_table()

func after_all() -> void:
	for season in seasons:
		(season as LeagueSeason).close()
	seasons.clear()
	TestScratch.clear(SAVE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func _mint(snap: String, name: String, seed: int, comps: Array) -> void:
	var built := LeagueSeason.create(name, "generated", "fixture_days", seed, comps, true)
	assert_not_null(built, "the %s cup season was not created" % name)
	TestSeasonMint.snapshot(built, SAVE_DIR, snap)
	built.close()

func _restore(snap: String, name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, snap, LeagueSeason.active)
	assert_not_null(season, "%s was not restored" % name)
	seasons.append(season)
	return season

func test_every_shipped_country_runs_its_cups() -> void:
	var season := _restore(String(SNAP_EUROPE), "Europe Cups")
	assert_eq(LeagueCup.active_ids(season.save),
		["FAC", "EFLC", "CS", "CDR", "SCE", "DFBP", "DFLS", "CI", "SCI"],
		"a country's cups did not start")
	assert_eq(_ties("CDR", "PR"), 10, "the Copa preliminary round is not ten ties")
	assert_eq(_ties("SCE", "SF"), 2, "the Supercopa is not two semi-finals")
	assert_eq(_ties("DFBP", "R1"), 32, "the DFB-Pokal first round is not thirty-two ties")
	assert_eq(_ties("CS", "F"), 1, "the Community Shield is not one match")
	assert_eq(_ties("CI", "PR"), 4, "the Coppa preliminary round is not four ties")
	assert_eq(_ties("SCI", "F"), 1, "the Supercoppa is not one match")

func test_a_full_cup_season_reaches_every_final() -> void:
	var season := _restore(String(SNAP_CUP_RUN), "Cup Run")
	var guard := 0
	while season.save.status() != "complete" and guard < 900:
		TestSeasonMint.fast_advance(season)
		guard += 1
	assert_eq(season.save.status(), "complete", "the season never finished")
	for cid in ["FAC", "EFLC", "CS"]:
		assert_true(LeagueCupState.winner(str(cid)) != "", "%s crowned no winner" % cid)
		assert_eq(int(_unplayed(str(cid))), 0, "%s left a fixture pending" % cid)
		assert_true(LeagueCupState.bracket(str(cid)).size() >= 1, "%s kept no bracket" % cid)
	var fa := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'F';")
	assert_eq(int(fa["n"]), 1, "the FA Cup final is not one tie")
	var honour := LeagueCupState.honours("FAC")
	assert_true(str(honour.get("winner_name", "")) != "", "the FA Cup honours have no winner")
	assert_eq(str((honour.get("europe", {}) as Dictionary).get("competition", "")), "UEL",
		"the FA Cup winner names no European slot")
	var summary := season.summary()
	assert_eq((summary.get("cups", []) as Array).size(), 3, "the podium does not name three cups")

func test_an_italian_season_crowns_the_coppa_and_the_supercoppa() -> void:
	var season := _restore(String(SNAP_ITALIAN), "Italian Cups")
	var ties := {"PR": 4, "R1": 16, "R2": 8, "R16": 8, "QF": 4, "SF": 2, "F": 1}
	for round_id in ties:
		var legs: int = 2 if round_id == "SF" else 1
		var rows := PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = 'CI' AND stage = ? "
			+ "AND status = 'pending' ORDER BY id;", [round_id])
		assert_eq(rows.size(), int(ties[round_id]) * legs,
			"the Coppa %s did not install its fixtures" % round_id)
		PLDatabase.transaction("BEGIN TRANSACTION;")
		for fx in rows:
			LeagueSeasonSim.fixture(season, fx)
		PLDatabase.transaction("COMMIT;")
		assert_true(LeagueCup.round_complete("CI", round_id),
			"the Coppa %s did not settle" % round_id)
	assert_true(LeagueCupState.winner("CI") != "", "the Coppa crowned no winner")
	var seeds := LeagueCup.entrants("CI", "R16")
	var r16 := PLDatabase.rows(
		"SELECT home_club_id, away_club_id FROM cup_tie WHERE competition_id = 'CI' "
		+ "AND round_id = 'R16';")
	var field := {}
	for tie in r16:
		field[str(tie["home_club_id"])] = true
		field[str(tie["away_club_id"])] = true
	for club_id in seeds:
		assert_true(field.has(club_id), "a seeded club missed the round of sixteen")
	var sci := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'SCI' AND status = 'pending' "
		+ "LIMIT 1;")
	assert_false(sci.is_empty(), "the Supercoppa has no fixture")
	assert_true(str(sci.get("kickoff", "")).begins_with("2027-01"),
		"the Supercoppa does not settle in January")
	LeagueSeasonSim.fixture(season, sci)
	assert_true(LeagueCupState.winner("SCI") != "", "the Supercoppa crowned no winner")
	var coppa := LeagueCupState.honours("CI")
	assert_eq(str((coppa.get("europe", {}) as Dictionary).get("competition", "")), "UEL",
		"the Coppa winner names no European slot")
	assert_true((LeagueCupState.honours("SCI").get("europe", {}) as Dictionary).is_empty(),
		"the Supercoppa should not earn Europe")
	var cups := LeagueSeasonSummary._cups(season)
	assert_eq(cups.size(), 2, "the podium does not name Italy's two cups")
	var cup_ids := []
	for cup in cups:
		cup_ids.append(str((cup as Dictionary).get("id", "")))
	assert_true(cup_ids.has("CI") and cup_ids.has("SCI"), "the podium lost an Italian cup")

func _ties(competition_id: String, round_id: String) -> int:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? AND round_id = ?;",
		[competition_id, round_id])
	return int(row.get("n", 0))

func _unplayed(competition_id: String) -> int:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND status <> 'played';",
		[competition_id])
	return int(row.get("n", 0))

func test_a_league_night_keeps_its_own_book() -> void:
	var season := _restore(String(SNAP_CUP_RUN), "cup_settle_league")
	var fx := _first("PL")
	assert_false(fx.is_empty(), "the season installed no league fixture")
	LeagueSeasonSim.fixture(season, fx)
	var league := _count("SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = 'PL';")
	assert_true(league >= 22, "a league night recorded fewer than two elevens")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = 'FAC';"),
		0, "a league night wrote a cup appearance")


func test_a_cup_night_records_appearances_cards_and_knocks() -> void:
	var season := _restore(String(SNAP_CUP_RUN), "cup_settle_cup")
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


func test_the_knockout_playoff_never_pairs_one_association() -> void:
	var season := _restore(String(SNAP_CUP_RUN), "uefa_ko_playoff")
	_reset()
	assert_true(LeagueUefaKnockout.seed(season, UCL), "the knockout play-off was not drawn")
	var seeded: Array = table_ids.slice(8, 16)
	var ties := _ko_ties("KOPO")
	assert_eq(ties.size(), 8, "the play-off lost a tie")
	for tie in ties:
		var home := str((tie as Dictionary)["home_club_id"])
		var away := str((tie as Dictionary)["away_club_id"])
		assert_ne(LeagueUefa.association_of(home), LeagueUefa.association_of(away),
			"the play-off paired %s with %s" % [home, away])
		assert_true(seeded.has(away), "the play-off lost its seeded club %s" % away)


func test_the_round_of_16_keeps_seeds_apart_before_the_quarter_final() -> void:
	var season := _restore(String(SNAP_CUP_RUN), "uefa_ko_r16")
	_reset()
	assert_true(LeagueUefaKnockout.seed(season, UCL), "the knockout play-off was not drawn")
	var winners := _settle_play_off()
	LeagueUefaKnockout.after_round(season, UCL, "KOPO")
	var ties := _ko_ties("R16")
	assert_eq(ties.size(), 8, "the round of 16 lost a tie")
	var top: Array = table_ids.slice(0, 8)
	for tie in ties:
		var home := str((tie as Dictionary)["home_club_id"])
		var away := str((tie as Dictionary)["away_club_id"])
		assert_ne(LeagueUefa.association_of(home), LeagueUefa.association_of(away),
			"the round of 16 paired %s with %s" % [home, away])
		assert_true(top.has(away), "the higher seed %s lost the second leg at home" % away)
		assert_true(winners.has(home), "the round of 16 lost a play-off winner")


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


func _ko_ties(round_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? ORDER BY tie_index;",
		[UCL, round_id])


func _settle_play_off() -> Array:
	var winners: Array = []
	var ties := _ko_ties("KOPO")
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
