extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_interest_fuzz_638")
var CACHE_DIR := TestScratch.dir("cache_interest_fuzz_638")
const SEED := 6638
const ITERATIONS := 24

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	InterestConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_int_fuzz_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the interest fuzz pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	InterestConstraints.assert_on_breach = false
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
	assert_true(pristine_ready, "the interest fuzz pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _pick(competition_id: String, rng: RandomNumberGenerator) -> String:
	var ids := _clubs(competition_id)
	return str(ids[rng.randi_range(0, ids.size() - 1)])


func test_following_any_club_holds_every_unplayed_fixture() -> void:
	var season := _fresh("fuzz_follow")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for iteration in range(ITERATIONS):
		var club := _pick("PL", rng)
		season.set_interest(club, true)
		var report := InterestConstraints.scan("interest")
		assert_true(bool(report.get("ok", false)),
			"follow %d of %s reported %s" % [iteration, club,
				JSON.stringify(report.get("breaches"))])
		season.set_interest(club, false)


func test_a_manual_watch_never_escapes_interest() -> void:
	var season := _fresh("fuzz_manual")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for iteration in range(ITERATIONS):
		var club := _pick("PL", rng)
		season.set_interest(club, true)
		var fixture_id := ""
		for fx in PLDatabase.rows(
				"SELECT id FROM league_fixture WHERE status <> 'played' "
				+ "AND (home_club_id = ? OR away_club_id = ?) ORDER BY id LIMIT 1;",
				[club, club]):
			fixture_id = str(fx["id"])
		if fixture_id != "":
			season.set_watch(fixture_id, false)
			assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
				"iteration %d let a manual Auto escape interest" % iteration)
		season.set_interest(club, false)


func test_every_install_re_syncs_before_continue() -> void:
	var season := _fresh("fuzz_install")
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM league_fixture WHERE stage <> '';"):
		var competition_id := str(row["competition_id"])
		var stage := LeagueCupState.stage(competition_id) if LeagueCup.is_cup(competition_id) \
			else LeagueEurope.stage_of(competition_id)
		if stage == "":
			continue
		var pool: Array = LeagueCup.entrants(competition_id, stage) \
			if LeagueCup.is_cup(competition_id) else []
		if pool.size() < 2:
			continue
		season.set_interest(str(pool[0]), true)
		if LeagueCup.is_cup(competition_id):
			LeagueCupState.draw_round(season, competition_id, stage, pool)
		assert_eq(LeagueInterest.pending_installs(), 0,
			"an install left the counter pending after %s %s" % [competition_id, stage])
	assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
		"the install corpus left the oracle red")
