extends GdToolsTest


const PLANT_PATH := "res://data/interest_plants.json"
var SAVE_DIR := TestScratch.dir("saves_interest_638")
var CACHE_DIR := TestScratch.dir("cache_interest_638")
const SEED := 4638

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
	var built := LeagueSeason.create("_int_pristine", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(built, "the interest pristine season was not created")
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
	assert_true(pristine_ready, "the interest pristine season was never snapped")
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


func _cup_club(season: LeagueSeason) -> String:
	for row in PLDatabase.rows(
			"SELECT f.home_club_id AS club_id FROM league_fixture f WHERE f.status <> 'played' "
			+ "AND f.stage <> '' ORDER BY f.id LIMIT 1;"):
		return str(row["club_id"])
	return ""


func test_the_clean_registry_reads_three_predicates() -> void:
	var counts := InterestConstraints.registry_counts()
	assert_eq(int(counts["total"]), 3, "the registry should hold three predicates")
	assert_eq(int(counts["checked"]), 3, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(InterestConstraints.checked_ids().size(), 3,
		"every tiered predicate needs a check")


func test_a_cups_and_uefa_save_is_green_and_interest_holds_every_competition() -> void:
	var season := _fresh("clean_interest")
	assert_true(season != null, "the save did not open")
	var report := InterestConstraints.scan("interest")
	assert_true(bool(report.get("ok", false)),
		"a real season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 3, "the clean scan did not run every predicate")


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


func test_a_planted_breach_trips_its_predicate() -> void:
	for name in ["followed_on_auto", "install_without_sync"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in ConstraintPlants.all(PLANT_PATH):
		if ConstraintPlants.miss(spec):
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
	for spec in ConstraintPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in ConstraintPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not InterestConstraints.SCOPES.has(ConstraintPlants.scope(spec)):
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


func _europe_stage(season: LeagueSeason) -> Dictionary:
	var screen := _EuropeScreen.new()
	screen.season = season
	return LeagueEuropeView.stage(screen)


class _EuropeScreen extends RefCounted:
	var season: LeagueSeason = null
	var touch := false
	var state := {"europe": {"comp": "UCL", "tab": "", "round": ""}}


func _probe(name: String) -> void:
	var spec := ConstraintPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var clean := InterestConstraints.scan("interest")
	for raw_id in ConstraintPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean save already reported %s" % raw_id)
	ConstraintPlants.apply_sql(spec)
	var after := InterestConstraints.scan("interest")
	for raw_id in ConstraintPlants.expected(spec):
		if ConstraintPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
