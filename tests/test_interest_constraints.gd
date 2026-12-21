extends GdToolsTest


const PLANT_PATH := "res://data/interest_plants.json"
const PINT_PLANT_PATH := "res://data/player_interest_plants.json"
var SAVE_DIR := TestScratch.dir("saves_interest_638")
var CACHE_DIR := TestScratch.dir("cache_interest_638")
var PINT_SAVE_DIR := TestScratch.dir("saves_player_interest_c")
var PINT_CACHE_DIR := TestScratch.dir("cache_player_interest_c")
const SEED := 4638
const FUZZ_SEED := 6638
const FUZZ_ITERATIONS := 24
const PINT_SEED := 4639
const PINT_FUZZ_SEED := 6639
const PINT_FUZZ_ITERATIONS := 24

var opened: Array = []
var pristine_ready := false
var pint_pristine_ready := false


func before_all() -> void:
	InterestConstraints.assert_on_breach = false
	PlayerInterestConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonInterest.create("_int_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the interest pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true
	PLDatabase.cache_dir = PINT_CACHE_DIR
	TestScratch.save_dir = PINT_SAVE_DIR
	var pint := LeagueSeasonInterest.create("_pint_pristine", "generated", "fixture_days", PINT_SEED,
		["PL"], true, [], true)
	assert_not_null(pint, "the player-interest pristine season was not created")
	TestSeasonMint.snapshot(pint, PINT_SAVE_DIR)
	pint.close()
	pint_pristine_ready = true


func after_all() -> void:
	InterestConstraints.assert_on_breach = false
	PlayerInterestConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(PINT_SAVE_DIR)
	TestScratch.clear(PINT_CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonInterest:
	assert_true(pristine_ready, "the interest pristine season was never snapped")
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _pint_fresh(name: String) -> LeagueSeasonInterest:
	assert_true(pint_pristine_ready, "the player-interest pristine season was never snapped")
	TestScratch.save_dir = PINT_SAVE_DIR
	PLDatabase.cache_dir = PINT_CACHE_DIR
	var season := TestSeasonMint.restore(PINT_SAVE_DIR, name)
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


func _cup_club(season: LeagueSeasonInterest) -> String:
	for row in PLDatabase.rows(
			"SELECT f.home_club_id AS club_id FROM league_fixture f WHERE f.status <> 'played' "
			+ "AND f.stage <> '' ORDER BY f.id LIMIT 1;"):
		return str(row["club_id"])
	return ""


func test_the_clean_registry_reads_eleven_predicates() -> void:
	var counts := InterestConstraints.registry_counts()
	assert_eq(int(counts["total"]), 11, "the registry should hold eleven predicates")
	assert_eq(int(counts["checked"]), 11, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(InterestConstraints.checked_ids().size(), 11,
		"every tiered predicate needs a check")


func test_a_cups_and_uefa_save_is_green_and_interest_holds_every_competition() -> void:
	var season := _fresh("clean_interest")
	assert_true(season != null, "the save did not open")
	var report := InterestConstraints.scan("interest")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 11, "the clean scan did not run every predicate")


func test_following_a_club_holds_its_cup_and_uefa_nights() -> void:
	var season := _fresh("cup_interest")
	var club := _cup_club(season)
	assert_true(club != "", "the save holds no cup or UEFA fixture")
	season.set_interest(club, true)
	var unplayed := PLDatabase.rows(
		"SELECT id, watched, competition_id FROM league_fixture WHERE status <> 'played' "
		+ "AND (home_club_id = ? OR away_club_id = ?);", [club, club])
	assert_gt(unplayed.size(), 0, "the followed club has no unplayed fixture")
	var competitions := {}
	for fx in unplayed:
		competitions[str(fx["competition_id"])] = true
		assert_eq(int(fx["watched"]), 1,
			"a followed club's %s fixture stayed on Auto" % str(fx["competition_id"]))
	assert_true(competitions.size() > 1,
		"the followed club holds only one competition: %s" % str(competitions.keys()))
	assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
		"the follow left the oracle red")


func test_a_new_round_draw_re_syncs_the_followed_club() -> void:
	var season := _fresh("draw_interest")
	var competition_id := "FAC"
	var stage := LeagueCupState.stage(competition_id)
	assert_true(stage != "", "the FA Cup has no open stage")
	var pool: Array = LeagueCup.entrants(competition_id, stage)
	var club := str(pool[0])
	season.set_interest(club, true)
	assert_true(LeagueCupState.draw_round(season, competition_id, stage, pool),
		"the FA Cup round did not draw")
	var now := PLDatabase.rows(
		"SELECT watched FROM league_fixture WHERE competition_id = ? AND stage = ? "
		+ "AND (home_club_id = ? OR away_club_id = ?);", [competition_id, stage, club, club])
	assert_gt(now.size(), 0, "the drawn round holds no fixture for the followed club")
	for fx in now:
		assert_eq(int(fx["watched"]), 1,
			"the newly drawn cup tie for a followed club stayed on Auto")


func test_the_install_counter_returns_to_zero() -> void:
	_fresh("counter_interest")
	assert_eq(LeagueInterest.pending_installs(), 0,
		"an install landed without a re-sync on the clean save")


func test_the_cup_hub_marks_a_followed_tie() -> void:
	var season := _fresh("cup_surface")
	var competition_id := "FAC"
	var stage := LeagueCupState.stage(competition_id)
	assert_true(stage != "", "the FA Cup has no open stage")
	var followed := ""
	for row in PLDatabase.rows(
			"SELECT home_club_id AS home, away_club_id AS away FROM cup_tie "
			+ "WHERE competition_id = ? AND round_id = ? ORDER BY tie_index LIMIT 1;",
			[competition_id, stage]):
		followed = str(row["home"])
		season.set_interest(str(row["away"]), true)
	assert_true(followed != "", "the chosen FA Cup round holds no tie")
	season.set_interest(followed, true)
	var view := LeagueCupView.cup(season, competition_id, stage)
	var marked := false
	for tie in view.get("ties", []):
		if bool((tie as Dictionary).get("followed", false)):
			marked = true
	assert_true(marked, "the cup hub does not mark a followed tie")
	assert_eq((view.get("interests", []) as Array).size(), 2,
		"the cup view dropped the shortlist")


func test_the_europe_bracket_marks_a_followed_tie() -> void:
	var season := _fresh("europe_surface")
	var competition_id := "UCL"
	var followed := ""
	for row in PLDatabase.rows(
			"SELECT home_club_id AS home, away_club_id AS away FROM cup_tie "
			+ "WHERE competition_id = ? ORDER BY round_id, tie_index LIMIT 1;",
			[competition_id]):
		followed = str(row["home"])
		season.set_interest(str(row["away"]), true)
	assert_true(followed != "", "the save holds no UEFA tie")
	season.set_interest(followed, true)
	var interests := season.record.interest.interests()
	var rounds: Array = LeagueEuropeTies.bracket(competition_id, interests)
	if rounds.is_empty():
		rounds = LeagueEuropeTies.qualifying(competition_id, interests)
	assert_true(not rounds.is_empty(), "the save holds no UEFA round")
	var marked := false
	for round in rounds:
		for tie in (round as Dictionary).get("ties", []):
			if bool((tie as Dictionary).get("followed", false)):
				marked = true
	assert_true(marked, "the Europe bracket does not mark a followed tie")


func test_an_invalid_watch_choice_trips_the_rule() -> void:
	var season := _fresh("bad_choice")
	var row := PLDatabase.row(
		"SELECT home_club_id AS club FROM league_fixture WHERE status <> 'played' "
		+ "AND competition_id = 'PL' ORDER BY id LIMIT 1;")
	var club := str(row.get("club", ""))
	assert_true(club != "", "the pristine PL calendar is empty")
	season.set_interest(club, true)
	PLDatabase.execute(
		"UPDATE league_fixture SET watch_choice = 'maybe' WHERE status <> 'played' "
		+ "AND (home_club_id = ? OR away_club_id = ?);", [club, club])
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-09"),
		"an invalid watch choice slipped through")


func test_a_planted_breach_trips_its_predicate() -> void:
	for name in ["followed_on_auto", "install_without_sync", "explicit_auto_flipped",
			"two_sided_watch_wins"]:
		_probe(name)


func test_advance_to_date_played_ties_are_sanctioned() -> void:
	_probe("advance_to_date_played")


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/interest_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not InterestConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := InterestConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("interest", [{"id": "C-INT-99", "detail": "x"}])
	ConstraintOracles.record("interest", [{"id": "C-INT-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("interest").size(), 1,
		"a repeated breach was recorded twice")
	ConstraintOracles.clear_domain("interest")
	assert_eq(ConstraintOracles.breaches_for("interest").size(), 0, "the log did not clear")


func test_rollover_dispatches_interest_and_surfaces_mark_followed() -> void:
	assert_eq(InterestConstraints.deferred().size(), 0, "interest defers nothing")
	var season := _fresh("oracle_surfaces")
	var roll_assert := RolloverConstraints.assert_on_breach
	var fix_assert := FixturesConstraints.assert_on_breach
	var market_assert := MarketConstraints.assert_on_breach
	RolloverConstraints.assert_on_breach = false
	FixturesConstraints.assert_on_breach = false
	MarketConstraints.assert_on_breach = false
	var report := ConstraintOracles.after("rollover")
	RolloverConstraints.assert_on_breach = roll_assert
	FixturesConstraints.assert_on_breach = fix_assert
	MarketConstraints.assert_on_breach = market_assert
	var domains: Array = []
	for row in report.get("reports", []):
		domains.append(str(row.get("domain", "")))
	assert_true(domains.has("interest"),
		"rollover skipped the interest domain (got %s)" % str(domains))
	var competition_id := "FAC"
	var stage := LeagueCupState.stage(competition_id)
	assert_true(stage != "", "the FA Cup has no open stage")
	var followed := ""
	for row in PLDatabase.rows(
			"SELECT home_club_id AS home, away_club_id AS away FROM cup_tie "
			+ "WHERE competition_id = ? AND round_id = ? ORDER BY tie_index LIMIT 1;",
			[competition_id, stage]):
		followed = str(row["home"])
		season.set_interest(str(row["away"]), true)
	assert_true(followed != "", "the chosen FA Cup round holds no tie")
	season.set_interest(followed, true)
	var view := LeagueCupView.cup(season, competition_id, stage)
	var bracket := LeagueCupBracket.new()
	var wide := bracket.bracket_layout(Vector2(1600, 900), view)
	var narrow := bracket.bracket_layout(Vector2(800, 900), view)
	assert_true(not wide.is_empty() and not narrow.is_empty(),
		"the cup bracket laid out no items")
	var marked := false
	for item in wide:
		var tie: Dictionary = (item as Dictionary).get("tie", {})
		if bool(tie.get("followed", false)):
			marked = true
	for item in narrow:
		var tie: Dictionary = (item as Dictionary).get("tie", {})
		if bool(tie.get("followed", false)):
			marked = true
	assert_true(marked, "the cup bracket did not mark a followed tie")
	var card := CupTieCard.new()
	card.size = Vector2(400, 44)
	card.show_tie({"home": followed, "away": "x", "home_name": "Home", "away_name": "Away",
		"played": false, "followed": true, "legs": 1})
	assert_eq((card.get_node("ToPlay") as Label).text, "FOLLOWED",
		"the cup-tie card did not show FOLLOWED")
	var europe := _europe_stage(season)
	assert_true((europe.get("interests", []) as Array).size() >= 2,
		"the Europe stage dropped the shortlist")


func _europe_stage(season: LeagueSeasonInterest) -> Dictionary:
	var screen := _EuropeScreen.new()
	screen.season = season
	return LeagueEuropeView.stage(screen)


class _EuropeScreen extends RefCounted:
	var season: LeagueSeasonInterest = null
	var touch := false
	var state := {"europe": {"comp": "UCL", "tab": "", "round": ""}}


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var clean := InterestConstraints.scan("interest")
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean save already reported %s" % raw_id)
	TestPlants.apply_sql(spec)
	var after := InterestConstraints.scan("interest")
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func test_following_any_club_holds_every_unplayed_fixture() -> void:
	var season := _fresh("fuzz_follow")
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for iteration in range(FUZZ_ITERATIONS):
		var club := _pick("PL", rng)
		season.set_interest(club, true)
		var report := InterestConstraints.scan("interest")
		assert_true(bool(report.get("ok", false)),
			"follow %d of %s reported %s" % [iteration, club,
				JSON.stringify(report.get("breaches"))])
		season.set_interest(club, false)


func test_a_manual_choice_survives_a_re_sync() -> void:
	var season := _fresh("fuzz_manual")
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for iteration in range(FUZZ_ITERATIONS):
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
			season.record.interest.force_watch()
			var auto := season.record.fixtures.one(fixture_id)
			assert_eq(int(auto["watched"]), 0,
				"iteration %d re-forced Watch over the manual Auto" % iteration)
			assert_eq(str(auto["watch_choice"]), "auto",
				"iteration %d lost the manual Auto marker" % iteration)
			assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
				"iteration %d marked a manual Auto as a breach" % iteration)
			season.set_watch(fixture_id, true)
			season.record.interest.force_watch()
			var watch := season.record.fixtures.one(fixture_id)
			assert_eq(int(watch["watched"]), 1,
				"iteration %d cleared the manual Watch" % iteration)
			assert_eq(str(watch["watch_choice"]), "watch",
				"iteration %d lost the manual Watch marker" % iteration)
			assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
				"iteration %d marked a manual Watch as a breach" % iteration)
		season.set_interest(club, false)


func test_watch_wins_and_bulk_resets_stay_green() -> void:
	var season := _fresh("bulk_watch")
	var row := PLDatabase.row(
		"SELECT id, home_club_id AS home, away_club_id AS away FROM league_fixture "
		+ "WHERE status <> 'played' AND competition_id = 'PL' ORDER BY id LIMIT 1;")
	var fixture_id := str(row.get("id", ""))
	var home := str(row.get("home", ""))
	var away := str(row.get("away", ""))
	assert_true(fixture_id != "", "the pristine PL calendar is empty")
	season.set_interest(home, true)
	season.set_interest(away, true)
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"two followed sides did not land on Watch")
	LeagueInterest.set_watch_pref(season.save, home, false)
	season.record.interest.force_watch()
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"one Auto side beat the other side's Watch preference")
	season.set_watch(fixture_id, false)
	season.record.interest.force_watch()
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 0,
		"an explicit Auto did not beat watch-wins")
	LeagueInterest.set_club_watch(season.save, home, true)
	LeagueInterest.set_club_watch(season.save, away, true)
	for fx in PLDatabase.rows(
			"SELECT id, watched, watch_choice FROM league_fixture WHERE status <> 'played' "
			+ "AND (home_club_id = ? OR away_club_id = ?);", [home, home]):
		assert_eq(str(fx["watch_choice"]), "unset", "Watch all left a fixture marker")
		assert_eq(int(fx["watched"]), 1, "Watch all left a followed tie on Auto")
	LeagueInterest.set_club_watch(season.save, home, false)
	LeagueInterest.set_club_watch(season.save, away, false)
	for fx in PLDatabase.rows(
			"SELECT id, watched, watch_choice FROM league_fixture WHERE status <> 'played' "
			+ "AND (home_club_id = ? OR away_club_id = ?);", [home, home]):
		assert_eq(str(fx["watch_choice"]), "unset", "Auto for the club left a fixture marker")
		assert_eq(int(fx["watched"]), 0, "Auto for the club left a followed tie on Watch")
	assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
		"the bulk resets left the oracle red")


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


func _a_player(club_id: String = "") -> String:
	var sql := "SELECT id FROM player" + (" WHERE club_id = ?" if club_id != "" else "")
	sql += " ORDER BY id LIMIT 1;"
	return str(PLDatabase.row(sql, [club_id] if club_id != "" else []).get("id", ""))


func test_the_clean_registry_reads_seven_predicates() -> void:
	var counts := PlayerInterestConstraints.registry_counts()
	assert_eq(int(counts["total"]), 7, "the registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(PlayerInterestConstraints.checked_ids().size(), 7,
		"every tiered predicate needs a check")


func test_a_cups_and_uefa_save_is_green() -> void:
	var season := _pint_fresh("clean_pint")
	assert_true(season != null, "the save did not open")
	var report := PlayerInterestConstraints.scan("player_interest")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))


func test_starring_a_player_never_writes_watch() -> void:
	var season := _pint_fresh("no_watch")
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1;").get("n", 0))
	var player_id := _a_player("ENG-MUN1")
	season.set_player_interest(player_id, true)
	var after := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1;").get("n", 0))
	assert_eq(after, before, "starring a player mutated a fixture's watch flag")
	assert_true(bool(PlayerInterestConstraints.scan("player_interest").get("ok", false)),
		"the star left the oracle red")


func test_a_transfer_keeps_the_star() -> void:
	var season := _pint_fresh("survive")
	var player_id := _a_player("ENG-MUN1")
	season.set_player_interest(player_id, true)
	PLDatabase.execute("UPDATE player SET club_id = 'ENG-MCI1' WHERE id = ?;", [player_id])
	assert_true(season.record.player_interest.is_starred(player_id),
		"a transfer dropped the starred player")


func test_a_retirement_drops_and_logs() -> void:
	var season := _pint_fresh("retire")
	var player_id := _a_player("ENG-MUN1")
	season.set_player_interest(player_id, true)
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	assert_false(season.record.player_interest.is_starred(player_id),
		"a retired player stayed starred")
	assert_true(season.record.player_interest.has_pending_updates(),
		"a retired starred player logged no update")


func test_pint_a_planted_breach_trips_its_predicate() -> void:
	for name in ["orphan_star", "form_over_cap", "log_without_player"]:
		_pint_probe(name)


func test_pint_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PINT_PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_pint_probe(str(controls[0]))


func test_pint_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/player_interest_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PINT_PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not PlayerInterestConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_pint_an_unknown_scope_fails_closed() -> void:
	var report := PlayerInterestConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_pint_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("player-interest", [{"id": "C-PINT-99", "detail": "x"}])
	ConstraintOracles.record("player-interest", [{"id": "C-PINT-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("player-interest").size(), 1,
		"a repeated breach was recorded twice")
	ConstraintOracles.clear_domain("player-interest")
	assert_eq(ConstraintOracles.breaches_for("player-interest").size(), 0,
		"the log did not clear")


func test_rollover_dispatches_the_player_domain() -> void:
	assert_eq(PlayerInterestConstraints.deferred().size(), 0,
		"player-interest defers nothing")
	var roll_assert := RolloverConstraints.assert_on_breach
	var fix_assert := FixturesConstraints.assert_on_breach
	var market_assert := MarketConstraints.assert_on_breach
	RolloverConstraints.assert_on_breach = false
	FixturesConstraints.assert_on_breach = false
	MarketConstraints.assert_on_breach = false
	var report := ConstraintOracles.after("rollover")
	RolloverConstraints.assert_on_breach = roll_assert
	FixturesConstraints.assert_on_breach = fix_assert
	MarketConstraints.assert_on_breach = market_assert
	var domains: Array = []
	for row in report.get("reports", []):
		domains.append(str(row.get("domain", "")))
	assert_true(domains.has("player-interest"),
		"rollover skipped the player-interest domain (got %s)" % str(domains))


func test_the_pin_order_holds_across_pages() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PINT_FUZZ_SEED
	for iteration in range(PINT_FUZZ_ITERATIONS):
		var n := rng.randi_range(0, 30)
		var rows: Array = []
		var starred: Dictionary = {}
		for i in range(n):
			var pid := "p%d" % i
			rows.append({"player_id": pid})
			if rng.randf() < 0.3:
				starred[pid] = true
		var pinned := MarketPin.partition(rows, starred, "player_id")
		var seen_plain := false
		for row in pinned:
			var on := starred.has(str((row as Dictionary)["player_id"]))
			if not on:
				seen_plain = true
			elif seen_plain:
				assert_true(false, "iteration %d let a starred row trail a plain one"
					% iteration)
		var page := MarketPin.page(pinned, 0, 8)
		assert_lte((page["rows"] as Array).size(), 8,
			"iteration %d overflowed its page" % iteration)


func _pint_probe(name: String) -> void:
	var spec := TestPlants.plant(PINT_PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_pint_fresh("probe_" + name)
	var clean := PlayerInterestConstraints.scan("player_interest")
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean save already reported %s" % raw_id)
	TestPlants.apply_sql(spec)
	var after := PlayerInterestConstraints.scan("player_interest")
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
