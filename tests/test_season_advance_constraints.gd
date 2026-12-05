extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_advance_1100")
var CACHE_DIR := TestScratch.dir("cache_advance_1100")
const SEED := 1100

var pristine := ""
var opened: Array = []


func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("Advance Constraints", "generated", "", SEED)
	assert_not_null(built, "the advance pristine was not created")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine = ""
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_registry_reads_seven_predicates() -> void:
	var counts := SeasonAdvanceConstraints.registry_counts()
	assert_eq(int(counts["total"]), 7, "the registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(SeasonAdvanceConstraints.checked_ids().size(), 7,
		"every tiered predicate needs a check")


func test_a_clean_save_has_no_live_mode_and_a_honest_gate() -> void:
	var season := _fresh("clean_state")
	var report := SeasonAdvanceConstraints.scan("state")
	assert_true(bool(report.get("ok", false)),
		"a clean save reported %s" % JSON.stringify(report.get("breaches")))
	var columns := {}
	for row in PLDatabase.rows("PRAGMA table_info(league_rules);"):
		columns[str(row["name"])] = true
	assert_false(columns.has("advance_mode"), "the rules row kept advance_mode")


func test_the_step_law_accepts_one_day_and_rejects_a_skip() -> void:
	var one := SeasonAdvanceConstraints.scan("step", {"from": "2026-08-15", "to": "2026-08-16"})
	assert_true(bool(one.get("ok", false)), "a one-day step was flagged")
	var skip := SeasonAdvanceConstraints.scan("step", {"from": "2026-08-15", "to": "2026-08-17"})
	assert_true(_ids(skip).has("C-ADV-01"), "a two-day step was not caught")


func test_a_target_run_lands_and_keeps_its_bounds() -> void:
	var season := _fresh("clean_target")
	var before := SeasonAdvanceConstraints.snapshot(season)
	var target := FixtureCalendar.add_days(str(season.save.current_date()), 9)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(bool(report.get("ok", false)),
		"a clean target run reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(str(season.save.current_date()), target, "the oracle saw another landing date")


func test_a_played_target_day_trips_the_exclusive_law() -> void:
	var season := _fresh("played_target")
	var before := SeasonAdvanceConstraints.snapshot(season)
	var target := FixtureCalendar.add_days(str(season.save.current_date()), 5)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE kickoff >= ? AND id = (SELECT id FROM league_fixture WHERE kickoff >= ? "
		+ "ORDER BY kickoff LIMIT 1);", [target, target])
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(_ids(report).has("C-ADV-03"), "a played target day slipped through")


func test_an_unplayed_past_day_trips_the_drained_law() -> void:
	var season := _fresh("drained")
	var before := SeasonAdvanceConstraints.snapshot(season)
	var target := FixtureCalendar.add_days(str(season.save.current_date()), 5)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'pending' WHERE id = (SELECT id FROM league_fixture "
		+ "WHERE kickoff < ? AND status = 'played' ORDER BY kickoff DESC LIMIT 1);", [target])
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(_ids(report).has("C-ADV-04"), "an unplayed past day slipped through")
	assert_eq(str(report.get("scope", "")), "to_date", "the report named another scope")


func test_a_run_that_drains_the_season_still_passes_the_gate() -> void:
	var season := _fresh("drained_gate")
	var current := str(season.save.current_date())
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE kickoff <> ?;", [current])
	var target := FixtureCalendar.add_days(current, 3)
	var before := SeasonAdvanceConstraints.snapshot(season)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(bool(report.get("ok", false)),
		"a drained run reported %s" % JSON.stringify(report.get("breaches")))
	assert_true(bool(SeasonAdvanceConstraints.scan("state").get("ok", false)),
		"a complete save failed the gate")


func test_an_unknown_scope_fails_closed() -> void:
	var report := SeasonAdvanceConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")
