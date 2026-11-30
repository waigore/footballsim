extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_knockout_fuzz_702")
var CACHE_DIR := TestScratch.dir("cache_knockout_fuzz_702")
const SEED := 6702
const ITERATIONS := 16

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_ko_fuzz_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the knockout fuzz pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = true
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
	assert_true(pristine_ready, "the knockout fuzz pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _pending_knockout() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE status <> 'played' AND stage <> '' "
			+ "ORDER BY competition_id, id;"):
		var cid := str(row.get("competition_id", ""))
		if LeagueCup.is_cup(cid) or (LeagueUefa.is_continental(cid)
				and str(row.get("stage", "")) != LeagueUefa.LEAGUE_STAGE):
			out.append(row)
	return out


func test_a_watched_pens_only_final_records_the_engine_result() -> void:
	var season := _fresh("fuzz_watched_level")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'CS' AND stage = 'F' "
		+ "AND status <> 'played' LIMIT 1;")
	assert_false(fx.is_empty(), "the Shield final is missing")
	var decider := MatchBenchRules.for_fixture("CS", "F")
	assert_eq(str(decider.get("decider", "")), "pens", "the Shield final is not pens-only")
	var watch := season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched final did not open")
	var engine := MatchEngine.new(SEED + 91, str(watch["home"]), str(watch["away"]))
	engine.requires_winner = true
	engine.extra_time_allowed = false
	engine.score = [1, 1]
	engine.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	engine.shootout_score = [4, 3]
	engine.winner = 0
	engine.phase = "full_time"
	season.record_engine(engine)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	var tie := LeagueCupTie.one("CS", "F", 0)
	assert_eq(int(fixture.get("pens_home", -1)), 4, "the fixture lost the watched kicks")
	assert_eq(int(fixture.get("pens_away", -1)), 3, "the fixture lost the watched kicks")
	assert_eq(int(fixture.get("extra_time", 1)), 0, "a pens-only round recorded extra time")
	assert_eq(int(tie.get("pens_home", -1)), 4, "the tie lost the watched kicks")
	assert_eq(str(tie.get("winner_club_id", "")), str(watch["home"]),
		"the tie named another winner than the engine")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"the watched decider left the oracle red: %s" % JSON.stringify(report.get("breaches")))


func test_a_watched_extra_time_final_records_the_engine_result() -> void:
	var season := _fresh("fuzz_watched_et")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1;")
	assert_false(fx.is_empty(), "the FA Cup first round has no fixture")
	var decider := MatchBenchRules.for_fixture("FAC", "R1")
	assert_eq(str(decider.get("decider", "")), "extra_time", "the FA Cup lost its extra time")
	var watch := season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched FA Cup tie did not open")
	var engine := MatchEngine.new(SEED + 92, str(watch["home"]), str(watch["away"]))
	engine.requires_winner = true
	engine.extra_time_allowed = true
	engine.score = [1, 1]
	engine.regulation_score = [1, 1]
	engine.et_grant_done = true
	engine.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	engine.shootout_score = [3, 2]
	engine.winner = 0
	engine.phase = "full_time"
	season.record_engine(engine)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	assert_eq(int(fixture.get("extra_time", 0)), 1, "the fixture lost the watched extra time")
	assert_eq(int(fixture.get("pens_home", -1)), 3, "the fixture lost the watched kicks")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"the watched extra-time decider left the oracle red: %s"
		% JSON.stringify(report.get("breaches")))


func test_a_watched_pens_only_leg_takes_kicks_at_ninety() -> void:
	var season := _fresh("fuzz_watched_pens")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'EFLC' AND stage = 'PR' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1;")
	assert_false(fx.is_empty(), "the Carabao preliminary round has no fixture")
	var watch := season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched preliminary tie did not open")
	var engine := MatchEngine.new(SEED + 92, str(watch["home"]), str(watch["away"]))
	engine.requires_winner = true
	engine.extra_time_allowed = false
	engine.score = [1, 1]
	engine.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	engine.shootout_score = [3, 2]
	engine.winner = 0
	engine.phase = "full_time"
	season.record_engine(engine)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	assert_eq(int(fixture.get("extra_time", 1)), 0, "a pens-only round recorded extra time")
	assert_eq(int(fixture.get("pens_home", -1)), 3, "the fixture lost the watched kicks")
	assert_true(bool(KnockoutConstraints.scan("knockout").get("ok", false)),
		"the watched pens-only leg left the oracle red")


func test_a_watched_uefa_qualifying_records_the_engine_result() -> void:
	var season := _fresh("fuzz_watched_uefa")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'UCL' AND stage = 'Q1' "
		+ "AND leg = 2 AND status <> 'played' ORDER BY id LIMIT 1;")
	assert_false(fx.is_empty(), "the Champions League first qualifying return leg is missing")
	var stage := str(fx.get("stage", ""))
	var tie_index := LeagueCupTie.tie_index_of(str(fx["id"]))
	var tie_row := LeagueCupTie.one("UCL", stage, tie_index)
	assert_false(tie_row.is_empty(), "the UEFA qualifying tie is missing")
	var tie_home := str(tie_row.get("home_club_id", ""))
	var tie_away := str(tie_row.get("away_club_id", ""))
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 1 "
		+ "WHERE competition_id = 'UCL' AND stage = ? AND leg = 1 "
		+ "AND home_club_id = ? AND away_club_id = ?;",
		[stage, tie_home, tie_away])
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = 1, away_goals = 1 WHERE competition_id = 'UCL' "
		+ "AND round_id = ? AND tie_index = ?;", [stage, tie_index])
	var watch := season.start_watch(str(fx["id"]))
	assert_false(watch.is_empty(), "the watched UEFA tie did not open")
	var engine := MatchEngine.new(SEED + 93, str(watch["home"]), str(watch["away"]))
	engine.requires_winner = true
	engine.extra_time_allowed = true
	engine.score = [1, 1]
	engine.regulation_score = [1, 1]
	engine.et_grant_done = true
	engine.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	engine.shootout_score = [5, 4]
	engine.winner = 0
	engine.phase = "full_time"
	season.record_engine(engine)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	var tie := LeagueCupTie.one("UCL", stage, tie_index)
	assert_eq(int(fixture.get("pens_home", -1)), 5, "the UEFA fixture lost the watched kicks")
	assert_eq(int(fixture.get("pens_away", -1)), 4, "the UEFA fixture lost the watched kicks")
	assert_eq(int(fixture.get("extra_time", 0)), 1, "the UEFA fixture lost the watched extra time")
	var home_side := str(watch["home"]) == tie_home
	assert_eq(int(tie.get("pens_home", -1)), 5 if home_side else 4,
		"the UEFA tie lost the watched kicks")
	assert_eq(int(tie.get("pens_away", -1)), 4 if home_side else 5,
		"the UEFA tie lost the watched kicks")
	assert_eq(str(tie.get("winner_club_id", "")), str(watch["home"]),
		"the UEFA tie named another winner than the engine")
	var bare := MatchEngine.new(SEED + 94)
	assert_true(LeagueUefaState.record_watched(null, fx, bare).is_empty(),
		"a missing season still wrote a UEFA tie")
	assert_true(LeagueUefaState.record_watched(season, {"competition_id": "PL"}, bare).is_empty(),
		"a league fixture still wrote a UEFA tie")
	assert_true(LeagueUefaState.record_watched(season,
		{"competition_id": "UCL", "stage": LeagueUefa.LEAGUE_STAGE}, bare).is_empty(),
		"a league-phase fixture still wrote a UEFA tie")


func test_every_auto_decider_keeps_the_readings_agree() -> void:
	var season := _fresh("fuzz_auto")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for iteration in range(ITERATIONS):
		var pending := _pending_knockout()
		if pending.is_empty():
			break
		var fx: Dictionary = pending[rng.randi_range(0, pending.size() - 1)]
		LeagueSeasonSim.fixture(season, fx)
		var report := KnockoutConstraints.scan("knockout")
		assert_true(bool(report.get("ok", false)),
			"iteration %d left %s red: %s" % [iteration, str(fx.get("id", "")),
				JSON.stringify(report.get("breaches"))])


func test_a_watched_uefa_aggregate_records_the_engine_result() -> void:
	var season := _fresh("fuzz_watched_uefa")
	var leg_one := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-1';")
	var leg_two := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-2';")
	assert_false(leg_one.is_empty(), "the UCL Q1 first leg is missing")
	assert_false(leg_two.is_empty(), "the UCL Q1 second leg is missing")
	var first := season.start_watch(str(leg_one["id"]))
	assert_false(first.is_empty(), "the watched first leg did not open")
	var one := MatchEngine.new(SEED + 93, str(first["home"]), str(first["away"]))
	one.requires_winner = false
	one.extra_time_allowed = false
	one.score = [2, 0]
	one.phase = "full_time"
	season.record_engine(one)
	var second := season.start_watch(str(leg_two["id"]))
	assert_false(second.is_empty(), "the watched second leg did not open")
	var two := MatchEngine.new(SEED + 94, str(second["home"]), str(second["away"]))
	two.requires_winner = false
	two.extra_time_allowed = true
	two.score = [1, 0]
	two.phase = "full_time"
	season.record_engine(two)
	var tie := LeagueCupTie.one("UCL", "Q1", 0)
	assert_eq(int(tie.get("home_goals", -1)), 2, "the watched legs lost the aggregate")
	assert_eq(int(tie.get("away_goals", -1)), 1, "the watched legs lost the aggregate")
	assert_eq(str(tie.get("winner_club_id", "")), str(tie.get("home_club_id", "")),
		"the aggregate did not settle the tie")
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;",
		[str(leg_two["id"])])
	assert_eq(int(fixture.get("extra_time", 1)), 0, "an unlevel aggregate played extra time")
	assert_eq(int(fixture.get("pens_home", -1)), -1, "an unlevel aggregate went to kicks")
	var report := KnockoutConstraints.scan("knockout")
	assert_true(bool(report.get("ok", false)),
		"the watched UEFA legs left the oracle red: %s" % JSON.stringify(report.get("breaches")))


func test_the_auto_shootout_is_deterministic_for_a_seed() -> void:
	var first := LeagueShootout.settle(9101, "ENG-MUN1", "ENG-MCI1")
	var again := LeagueShootout.settle(9101, "ENG-MUN1", "ENG-MCI1")
	assert_eq(first, again, "the same seed settled a different auto shootout")
	assert_ne(first.x, first.y, "an auto shootout finished level")