extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_knockout_fuzz_702")
var CACHE_DIR := TestScratch.dir("cache_knockout_fuzz_702")
const SEED := 7702
const CASES := 120

var opened: Array = []


func before_all() -> void:
	KnockoutConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("Knockout Fuzz", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the fuzz season was created: %s" % LeagueSave.last_error)
	TestSeasonMint.snapshot(built, SAVE_DIR)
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
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	PLRepository.shared().invalidate()
	opened.append(season)
	return season


func test_the_decider_is_deterministic_for_a_seed() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for _i in range(CASES):
		var rule := {"legs": 1, "extra_time": rng.randf() < 0.5}
		var aggregate := Vector2i(rng.randi_range(0, 3), rng.randi_range(0, 3))
		var first := LeagueTieDecider.settle(SEED + _i, rule, 1, "ENG-MUN1", "ENG-MCI1",
			aggregate)
		var again := LeagueTieDecider.settle(SEED + _i, rule, 1, "ENG-MUN1", "ENG-MCI1",
			aggregate)
		assert_eq(first["winner"], again["winner"], "the same seed named two winners")
		assert_eq(first["pens"], again["pens"], "the same seed settled two shootouts")


func test_a_level_tie_without_extra_time_takes_kicks_at_ninety() -> void:
	for i in range(CASES):
		var rule := {"legs": 1, "extra_time": false}
		var decided := LeagueTieDecider.settle(SEED + i, rule, 1, "ENG-MUN1", "ENG-MCI1",
			Vector2i(1, 1))
		assert_false(bool(decided["extra_time"]),
			"a straight-to-kicks round played extra time")
		assert_ne(int((decided["pens"] as Vector2i).x), int((decided["pens"] as Vector2i).y),
			"a straight-to-kicks tie settled without a shootout winner")


func test_a_first_leg_never_takes_a_decider() -> void:
	var rule := {"legs": 2, "extra_time": true}
	var decided := LeagueTieDecider.settle(SEED, rule, 1, "ENG-MUN1", "ENG-MCI1",
		Vector2i(1, 1))
	assert_false(bool(decided["extra_time"]), "a first leg played extra time")
	assert_eq(decided["pens"], Vector2i(-1, -1), "a first leg took penalties")


func test_a_watched_tie_matches_an_auto_tie_for_the_same_clubs() -> void:
	var home := "ENG-MUN1"
	var away := "ENG-MCI1"
	var rules := MatchBenchRules.for_watch("FAC", "R1", 1, [0, 0])
	var eng := MatchEngine.new(SEED + 3, home, away, Callable(), rules)
	eng._build_shootout_order()
	for side in [0, 1]:
		var club := home if side == 0 else away
		var auto := LeagueShootout.order(TeamData.get_team(club).get("starters", []))
		var ids: Array = eng.shootout_ids[side]
		assert_eq(ids.size(), auto.size(), "the watched and auto outfield pools differ")
		var previous := INF
		for raw in ids:
			var score := ShootoutLaw.pen_score(float(eng.by_id[int(raw)].attr["sho"]),
				float(eng.by_id[int(raw)].attr["ovr"]))
			assert_lte(score, previous, "the watched takers are not best-first")
			previous = score
		var auto_previous := INF
		for p in auto:
			var score := LeagueShootout.pen_score(p)
			assert_lte(score, auto_previous, "the auto takers are not best-first")
			auto_previous = score


func test_a_real_save_is_green_after_a_played_round() -> void:
	var season := _fresh("green_after_round")
	for round_id in ["R1", "R2"]:
		if not LeagueCup.has_round("FAC", round_id):
			LeagueCupState.draw_round(season, "FAC", round_id,
				LeagueCup.entrants("FAC", round_id))
		for fx in PLDatabase.rows(
				"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = ? "
				+ "AND status = 'pending';", [round_id]):
			LeagueSeasonSim.fixture(season, fx)
	for scope in KnockoutConstraints.SCOPES:
		var report := KnockoutConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"scope %s reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
