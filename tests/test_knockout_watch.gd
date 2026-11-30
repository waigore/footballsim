extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_knockout_watch_702")
var CACHE_DIR := TestScratch.dir("cache_knockout_watch_702")
const SEED := 4702
const PRISTINE := "_pristine_knockout.sqlite"

var opened: Array = []


func before_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("Knockout Watch", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the watched knockout season was created: %s" % LeagueSave.last_error)
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()


func after_all() -> void:
	KnockoutConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "%s was not restored: %s" % [name, LeagueSave.last_error])
	PLRepository.shared().invalidate()
	opened.append(season)
	return season


func _level_engine(seed: int, home: String, away: String) -> MatchEngine:
	var eng := MatchEngine.new(seed, home, away)
	eng.requires_winner = true
	eng.score = [0, 0]
	eng.teams[0]["score"] = 0
	eng.teams[1]["score"] = 0
	return eng


func _settle(eng) -> void:
	eng.run_to_full_time(-1)


func test_the_engine_can_go_straight_to_kicks() -> void:
	var eng := _level_engine(7021, "ENG-MUN1", "ENG-MCI1")
	eng.straight_to_kicks = true
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.tick()
	assert_eq(eng.phase, "shootout", "a straight-to-kicks tie did not take kicks at 90")
	assert_false(eng.extra_time_played, "a straight-to-kicks tie played extra time")
	_settle(eng)
	assert_eq(int(eng.score[0]), int(eng.score[1]), "penalties changed the match score")


func test_a_regular_tie_still_plays_extra_time_first() -> void:
	var eng := _level_engine(7022, "ENG-MUN1", "ENG-MCI1")
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.tick()
	assert_eq(eng.phase, "et_break", "an extra-time round skipped extra time")
	assert_false(eng.extra_time_played, "extra time was marked before it began")
	_settle(eng)
	assert_true(eng.extra_time_played, "the extra-time flag was never set")


func test_the_shootout_score_and_winner_carry_out() -> void:
	var eng := _level_engine(7023, "ENG-MUN1", "ENG-MCI1")
	eng.straight_to_kicks = true
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.tick()
	_settle(eng)
	assert_ne(int(eng.shootout_score[0]), int(eng.shootout_score[1]),
		"the carried shootout finished level")
	assert_true(int(eng.winner) >= 0, "the shootout named no winner")


func test_a_watched_straight_to_kicks_round_is_owned_by_the_engine() -> void:
	var season := _fresh("watched_kicks")
	var fx := _pending_cup_round(season, "EFLC", "R1")
	assert_false(fx.is_empty(), "no straight-to-kicks cup fixture is pending")
	var fixture_id := str(fx["id"])
	assert_true(season.set_watch(fixture_id, true), "the cup watch was refused")
	var watch := season.start_watch(fixture_id)
	assert_eq(str(watch.get("fixture_id", "")), fixture_id, "the cup watch did not open")
	var rules := MatchBenchRules.for_watch("EFLC", "R1", 1, [0, 0])
	assert_eq(str(rules.get("decider", "")), "kicks", "a Carabao early round is not straight to kicks")
	var eng := MatchEngine.new(SEED + 31, str(watch["home"]), str(watch["away"]),
		Callable(), rules)
	eng.requires_winner = true
	eng.straight_to_kicks = true
	eng.score = [0, 0]
	eng.teams[0]["score"] = 0
	eng.teams[1]["score"] = 0
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.tick()
	_settle(eng)
	season.record_engine(eng)
	var stored := season.report(fixture_id)
	assert_true(bool(stored.get("played", false)), "the watched tie stayed unplayed")
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])
	assert_eq(int(fixture.get("pens_home", -1)), int(eng.shootout_score[0]),
		"the fixture pens do not match the engine")
	assert_eq(int(fixture.get("pens_away", -1)), int(eng.shootout_score[1]),
		"the fixture pens do not match the engine")
	assert_false(int(fixture.get("extra_time", 0)) == 1,
		"a straight-to-kicks round recorded extra time")
	var tie := LeagueCupTie.one("EFLC", "R1", LeagueCupView.tie_index(fixture_id))
	assert_eq(int(tie.get("pens_home", -1)), int(eng.shootout_score[0]),
		"the tie pens do not match the fixture")
	assert_true(bool(KnockoutConstraints.scan("watched").get("ok", false)),
		"the watched records broke the owner rule")


func test_a_watched_extra_time_tie_print_reads_the_engine() -> void:
	var season := _fresh("watched_extra")
	var fx := _pending_cup_round(season, "FAC", "R1")
	assert_false(fx.is_empty(), "no extra-time cup fixture is pending")
	var fixture_id := str(fx["id"])
	assert_true(season.set_watch(fixture_id, true), "the cup watch was refused")
	var watch := season.start_watch(fixture_id)
	var rules := MatchBenchRules.for_watch("FAC", "R1", 1, [0, 0])
	assert_eq(str(rules.get("decider", "")), "extra", "an FA Cup round is not extra time")
	var eng := MatchEngine.new(SEED + 41, str(watch["home"]), str(watch["away"]),
		Callable(), rules)
	eng.requires_winner = true
	eng.score = [1, 1]
	eng.teams[0]["score"] = 1
	eng.teams[1]["score"] = 1
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.tick()
	_settle(eng)
	season.record_engine(eng)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])
	assert_eq(int(fixture.get("pens_home", -1)), int(eng.shootout_score[0]),
		"the report pens do not match the engine")
	assert_eq(LeagueCupView.score_suffix(fixture),
		"PENS %d–%d" % [int(eng.shootout_score[0]), int(eng.shootout_score[1])],
		"the report reads a different shootout")


func _pending_cup_round(season: LeagueSeason, competition_id: String, round_id: String) -> Dictionary:
	if not LeagueCup.has_round(competition_id, round_id):
		LeagueCupState.draw_round(season, competition_id, round_id,
			LeagueCup.entrants(competition_id, round_id))
	return PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? "
		+ "AND status = 'pending' ORDER BY id LIMIT 1;", [competition_id, round_id])
