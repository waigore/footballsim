extends GdToolsTest


const PLANT_PATH := "res://data/interest_plants.json"
var SAVE_DIR := TestScratch.dir("saves_interest_638")
var CACHE_DIR := TestScratch.dir("cache_interest_638")
const SEED := 4638

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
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


func test_the_oracle_dispatches_the_interest_scan_on_rollover() -> void:
	var season := _fresh("oracle_dispatch")
	assert_true(season != null, "the save did not open")
	var result := ConstraintOracles.after("rollover", {"trace": RolloverConstraints.steps()})
	var domains: Array = []
	for report in result.get("reports", []):
		domains.append(str((report as Dictionary).get("domain", "")))
	assert_true(domains.has("interest"), "the rollover dispatch did not run the interest scan")


func test_the_registry_helpers_read_the_deferred_table() -> void:
	assert_true(InterestConstraints.deferred().is_empty(), "the interest registry defers a predicate")
	assert_eq(InterestConstraints.checked_ids().size(), 3, "the checker ids drifted")


func test_a_split_shortlist_table_trips_the_one_list_predicate() -> void:
	var season := _fresh("split_shortlist")
	PLDatabase.execute("ALTER TABLE league_interest ADD COLUMN competition_id TEXT NOT NULL DEFAULT '';")
	var report := InterestConstraints.scan("interest")
	assert_true(_ids(report).has(InterestConstraints.ID_ONE),
		"a two-column shortlist was not reported")


func test_the_cup_hub_cards_and_narrow_bracket_render() -> void:
	var season := _fresh("cup_narrow")
	var cards := LeagueCupView.cups(season)
	assert_true(not cards.is_empty(), "the cups hub read no card")
	var competition_id := "FAC"
	var stage := LeagueCupState.stage(competition_id)
	var view := LeagueCupView.cup(season, competition_id, stage)
	view["touch"] = true
	var stacked := LeagueCupBracket.new().bracket_layout(Vector2(600.0, 800.0), view)
	var ties := 0
	for item in stacked:
		if str(item["kind"]) == "tie":
			ties += 1
	assert_gt(ties, 0, "the narrow bracket laid out no ties")
	var columns := LeagueCupBracket.new().bracket_layout(Vector2(1400.0, 900.0), view)
	var col_ties := 0
	for item in columns:
		if str(item["kind"]) == "tie":
			col_ties += 1
	assert_gt(col_ties, 0, "the wide bracket laid out no ties")


func test_a_cup_fixture_on_the_hub_carries_a_followed_chip() -> void:
	var season := _fresh("hub_cup_chip")
	var competition_id := "FAC"
	var stage := LeagueCupState.stage(competition_id)
	var followed := ""
	for row in PLDatabase.rows(
			"SELECT f.id, f.home_club_id AS home FROM league_fixture f WHERE f.competition_id = ? "
			+ "AND f.stage = ? ORDER BY f.id LIMIT 1;", [competition_id, stage]):
		followed = str(row["home"])
		PLDatabase.execute(
			"UPDATE league_fixture SET kickoff = ? WHERE id = ?",
			[str(season.save.current_date()), str(row["id"])])
	assert_true(followed != "", "the FA Cup holds no fixture")
	season.set_interest(followed, true)
	var plan: Array = []
	for fx in season.plan():
		if str(fx.get("competition_id", "")) == competition_id:
			plan.append(fx)
	assert_true(not plan.is_empty(), "the cup fixture is not on today's plan")
	var items := LeaguePlanSheet.layout(plan, LeagueInterestMark.set_of([followed]),
		24.0, 1200.0, 60.0, false)
	var chip := _chip_for(items, str(plan[0]["id"]))
	assert_true(bool(chip.get("followed", false)),
		"the followed cup fixture carries no FOLLOWED chip")
	assert_eq(str(chip.get("id", "x")), "", "the followed cup chip is still a door")


func _chip_for(items: Array, fixture_id: String) -> Dictionary:
	for item in items:
		if str(item["kind"]) != "chip" or not item.has("fixture"):
			continue
		if str((item["fixture"] as Dictionary)["id"]) == fixture_id:
			return item
	return {}


func test_the_europe_stage_view_carries_the_shortlist() -> void:
	var season := _fresh("europe_stage")
	var competition_id := "UCL"
	var followed := ""
	for row in PLDatabase.rows(
			"SELECT home_club_id AS club_id FROM cup_tie WHERE competition_id = ? "
			+ "ORDER BY round_id, tie_index LIMIT 1;", [competition_id]):
		followed = str(row["club_id"])
	assert_true(followed != "", "the save holds no UEFA tie")
	season.set_interest(followed, true)
	var screen := FakeScreen.new(season)
	var view := LeagueEuropeView.stage(screen)
	assert_eq((view.get("interests", []) as Array).size(), 1,
		"the Europe stage view dropped the shortlist")
	assert_true(not (view.get("qualifying", []) as Array).is_empty()
		or not (view.get("bracket", []) as Array).is_empty(),
		"the Europe stage view holds no ties")


class FakeScreen extends RefCounted:
	var season: LeagueSeason = null
	var state := {"europe": {"comp": "UCL", "tab": "qualifying", "round": ""}}
	var touch := false
	func _init(s: LeagueSeason) -> void:
		season = s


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
