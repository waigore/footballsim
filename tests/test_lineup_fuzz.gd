extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_lineup_fuzz_671")
var CACHE_DIR := TestScratch.dir("cache_lineup_fuzz_671")
const SEED := 6671
const COMP := "PL"
const ITERATIONS := 40

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	LineupConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_lineup_fuzz_pristine", "generated", "fixture_days", SEED,
		[COMP], false)
	assert_not_null(built, "the lineup fuzz pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	LineupConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the lineup fuzz pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[COMP]).get("id", ""))


func _roster(club: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? ORDER BY id;", [club]):
		out.append(str(row.get("id", "")))
	return out


func _draw(rng: RandomNumberGenerator, roster: Array) -> Dictionary:
	PLDatabase.execute("DELETE FROM league_absence WHERE club_id = ?;", [_club()])
	PLDatabase.execute("DELETE FROM player_registration WHERE competition_id = ?;", [COMP])
	var ineligible: Array = []
	var unavailable: Array = []
	for id in roster:
		if rng.randf() < 0.18:
			ineligible.append(id)
			PLDatabase.execute(
				"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
				+ "state) VALUES (?, ?, ?, 'ineligible');", [id, COMP, _club()])
		if rng.randf() < 0.35:
			unavailable.append(id)
			PLDatabase.execute(
				"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, "
				+ "grade, days_left, matches_left) VALUES (?, ?, ?, 'injury', 'knock', 5, 0);",
				[id, COMP, _club()])
	if rng.randf() < 0.30:
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ? AND role = 'GK';", [_club()]):
			var id := str(row.get("id", ""))
			if unavailable.has(id):
				continue
			unavailable.append(id)
			PLDatabase.execute(
				"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, "
				+ "grade, days_left, matches_left) VALUES (?, ?, ?, 'injury', 'knock', 5, 0);",
				[id, COMP, _club()])
	PLRepository.shared().invalidate()
	return {"ineligible": ineligible, "unavailable": unavailable}


func _assert_invariants(club: String, team: Dictionary, drawn: Dictionary) -> void:
	var ineligible := {}
	for id in drawn["ineligible"]:
		ineligible[str(id)] = true
	var unavailable := {}
	for id in drawn["unavailable"]:
		unavailable[str(id)] = true
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var fit := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if not ineligible.has(id) and not unavailable.has(id):
			fit += 1
	var xi := LineupSelection.pick(team, COMP)
	for p in xi:
		var id := str(p.get("id", ""))
		assert_false(ineligible.has(id),
			"the XI fielded an ineligible player while %d were fit" % fit)
		if fit >= LineupConstraints.WINDOW_MIN:
			assert_false(unavailable.has(id),
				"the XI fielded an unavailable player while %d were fit" % fit)
	var keepers_fit := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if str(p.get("role", "")) == "GK" and not ineligible.has(id) and not unavailable.has(id):
			keepers_fit += 1
	if keepers_fit > 0:
		var keepers := 0
		for p in xi:
			if str(p.get("role", "")) == "GK":
				keepers += 1
		assert_eq(keepers, 1, "the XI did not hold exactly one keeper while one was fit")
	else:
		assert_true(not xi.is_empty(), "the keeperless XI named nobody at all")
		var fit_outfield: Array = []
		for p in xi:
			var pid := str(p.get("id", ""))
			if str(p.get("role", "")) == "GK" or unavailable.has(pid) or ineligible.has(pid):
				continue
			fit_outfield.append(p)
		var named: Variant = KeeperNomination.stand_in(fit_outfield)
		if named == null:
			named = KeeperNomination.stand_in(xi)
		assert_not_null(named, "the keeperless XI named no stand-in")
		assert_eq(str((xi[0] as Dictionary).get("id", "")), str((named as Dictionary)["id"]),
			"the keeper slot is not the highest-def fit outfielder")
		for p in xi:
			assert_ne(str(p.get("role", "")), "GK",
				"a card keeper was fielded while none was fit")


func _ids(xi: Array) -> Array:
	var out: Array = []
	for p in xi:
		out.append(str(p.get("id", "")))
	return out


func _other_club(club_id: String) -> String:
	for id in TeamData.team_ids(COMP):
		if str(id) != club_id:
			return str(id)
	return ""


func _assert_saved_parity(season: LeagueSeason, club: String) -> void:
	assert_true(LineupSelection.apply(club, COMP), "the fuzz XI was not saved")
	PLRepository.shared().invalidate()
	var team := TeamData.get_team(club)
	var saved := LineupConstraints.saved_xi(team)
	var picked := LineupSelection.pick(team, COMP)
	assert_eq(_ids(saved), _ids(picked), "the saved XI is not the XI the pick fields")
	assert_true(LineupConstraints.saved_matches(club, COMP),
		"the saved-XI parity check reported a drift")
	var fixture := {"competition_id": COMP, "matchday": 1}
	var brief := PreMatchModel.build(club, _other_club(club), fixture, season)
	assert_eq(_ids(brief.get("home_xi", [])), _ids(saved),
		"the pre-match XI is not the saved XI")


func test_the_saved_xi_is_the_xi_both_paths_field() -> void:
	var season := _fresh("saved_parity")
	var club := _club()
	var roster := _roster(club)
	var rng := RandomNumberGenerator.new()
	for iteration in range(ITERATIONS):
		rng.seed = SEED + iteration * 977
		_draw(rng, roster)
		_assert_saved_parity(season, club)
	var saved := LineupConstraints.saved_xi(TeamData.get_team(club))
	assert_true(saved.size() > 0, "the saved XI is empty")
	var benched := str((saved[0] as Dictionary).get("id", ""))
	PLDatabase.execute("UPDATE player SET squad = 'bench' WHERE id = ?;", [benched])
	PLRepository.shared().invalidate()
	assert_false(LineupConstraints.saved_matches(club, COMP),
		"a drifted saved XI passed the parity check")
	assert_true(LineupSelection.apply(club, COMP), "the XI was not restored after the drift control")
	PLRepository.shared().invalidate()
	assert_true(LineupConstraints.saved_matches(club, COMP),
		"the restored saved XI still drifts")


func test_a_seeded_corpus_never_fields_an_ineligible_or_unavailable_player() -> void:
	var season := _fresh("fuzz")
	var club := _club()
	var roster := _roster(club)
	var rng := RandomNumberGenerator.new()
	for iteration in range(ITERATIONS):
		rng.seed = SEED + iteration * 977
		var drawn := _draw(rng, roster)
		var team := TeamData.get_team(club)
		_assert_invariants(club, team, drawn)


func test_the_same_seed_draws_the_same_masks() -> void:
	var season := _fresh("fuzz_seed")
	var club := _club()
	var roster := _roster(club)
	var first := RandomNumberGenerator.new()
	first.seed = SEED
	var one := _draw(first, roster)
	var second := RandomNumberGenerator.new()
	second.seed = SEED
	var two := _draw(second, roster)
	assert_eq(one["ineligible"], two["ineligible"], "the same seed split eligibility differently")
	assert_eq(one["unavailable"], two["unavailable"],
		"the same seed split availability differently")
