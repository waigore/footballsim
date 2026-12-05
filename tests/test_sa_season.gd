extends GdToolsTest


const SAVE_DIR := "saves_sa_season"
const CACHE_DIR := "cache_sa_season"
const MIXED_SNAP := "_sa_mixed.sqlite"
const PL_SNAP := "_sa_pl.sqlite"

var pristine_ready := false
var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	LeagueSave.dir = TestScratch.dir(SAVE_DIR)
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var mixed := LeagueSeasonBoot.create("_sa_mixed_base", "generated", "fixture_days", 505,
		["PL", "BSA", "APD"], false, [], false)
	assert_not_null(mixed, "the two-continent pristine was not created")
	TestSeasonMint.snapshot(mixed, LeagueSave.dir, MIXED_SNAP)
	mixed.close()
	var pl := LeagueSeason.create("_sa_pl_base", "generated", "fixture_days", 505)
	assert_not_null(pl, "the Europe-only pristine was not created")
	TestSeasonMint.mark_finished(pl)
	SeasonSettle.apply(pl)
	TestSeasonMint.snapshot(pl, LeagueSave.dir, PL_SNAP)
	pl.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(LeagueSave.dir)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the two-continent pristine was never snapped")
	var season := TestSeasonMint.restore(LeagueSave.dir, name, MIXED_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_the_default_start_is_more_tiers_with_europe_on_a_tie() -> void:
	assert_eq(SeasonStart.default_start(2, 0), "europe", "Europe should win when it has more")
	assert_eq(SeasonStart.default_start(0, 2), "south_america",
		"South America should win when it has more")
	assert_eq(SeasonStart.default_start(2, 2), "europe", "Europe should win a tie")
	assert_eq(SeasonStart.default_start(0, 0), "europe", "a tie of zero should be Europe")


func test_a_later_start_epoch_shifts_the_window_forward() -> void:
	var rules := LeagueRules.defaults("generated", "fixture_days", "BSA")
	var original := str(rules["season_start"])
	SeasonStart.apply_epoch(rules, "BSA", "europe")
	assert_true(str(rules["season_start"]) >= SeasonStart.EUROPE_EPOCH,
		"a South American league under a European start did not move forward")
	assert_true(str(rules["season_start"]) > original,
		"the South American start should not have been pulled forward")


func test_a_south_american_start_leaves_its_window_alone() -> void:
	var rules := LeagueRules.defaults("generated", "fixture_days", "BSA")
	var original := str(rules["season_start"])
	SeasonStart.apply_epoch(rules, "BSA", "south_america")
	assert_eq(str(rules["season_start"]), original,
		"a South American start should not move its own league")


func test_the_kickoff_note_names_the_opened_season() -> void:
	var note := SeasonStart.kickoff_note("europe", "BSA")
	assert_true(note.contains("SOUTH AMERICA"), "the note should name South America")
	assert_true(note.contains("2027"), "the note should name the season that opens")
	assert_eq(SeasonStart.kickoff_note("europe", "PL"), "",
		"a European league under a European start needs no note")


func test_setup_constraints_guard_the_default_start_and_continental_toggle() -> void:
	var ok := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "south_america"})
	assert_true(bool(ok.get("ok", false)), "a South-heavy default should pass")
	var bad := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "europe"})
	var ids: Array = []
	for breach in (bad.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-SETUP-04"), "a wrong default start should breach")
	var override_ok := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "europe", "override": true})
	assert_true(bool(override_ok.get("ok", false)), "an override should silence the default")
	var continental := LeagueSetupConstraints.scan("continental", {
		"floors": {"Brazil": "BSA"}, "competitions": ["BSA"],
		"toggles": {"south_america": true}})
	assert_true(bool(continental.get("ok", false)),
		"a live South America floor should allow the CONMEBOL toggle: %s"
		% JSON.stringify(continental.get("breaches", [])))
	var dead := LeagueSetupConstraints.scan("continental", {
		"floors": {"England": "PL"}, "competitions": ["PL"],
		"toggles": {"south_america": true}})
	var dead_ids: Array = []
	for breach in (dead.get("breaches", []) as Array):
		dead_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(dead_ids.has("C-SETUP-05"),
		"a CONMEBOL toggle with no South America floor should breach")


func test_a_mixed_save_is_two_continent() -> void:
	var season := _fresh("two_continent")
	assert_true(SeasonHemisphere.both_continents(season), "the save is not two-continent")
	assert_eq(SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE), ["PL"],
		"Europe's competition list is wrong")
	var south := SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_eq(south, ["BSA", "APD"], "South America's competition list is wrong")


func test_rolling_one_hemisphere_leaves_the_other_live() -> void:
	var season := _fresh("two_continent_roll")
	for cid in SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA):
		_finish_only(season, str(cid))
	assert_eq(SeasonHemisphere.unplayed(season, "south_america"), 0, "South America is not finished")
	assert_gte(SeasonHemisphere.unplayed(season, "europe"), 1, "Europe should still be live")
	var europe_clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the hemisphere rollover failed")
	assert_eq(str(result.get("hemisphere", "")), "south_america", "the wrong hemisphere rolled")
	assert_true(str(season.save.current_date()) >= europe_clock, "the clock moved backward")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "south_america"), 1,
		"South America's season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "europe"), 0,
		"Europe's season index moved with the other hemisphere")


func test_rolling_finished_europe_leaves_south_america_live() -> void:
	var season := _fresh("two_continent_europe_roll")
	for cid in SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE):
		_finish_only(season, str(cid))
	assert_eq(SeasonHemisphere.unplayed(season, SeasonHemisphere.EUROPE), 0,
		"Europe is not finished")
	assert_gte(SeasonHemisphere.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 1,
		"South America should still be live")
	var south_clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the Europe rollover failed")
	assert_eq(str(result.get("hemisphere", "")), "europe", "the wrong hemisphere rolled")
	assert_true(str(season.save.current_date()) >= south_clock,
		"the clock moved backward")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "europe"), 1,
		"Europe's season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "south_america"), 0,
		"South America's season index moved with the other hemisphere")


func _finished_pl(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the Europe-only pristine was never snapped")
	var season := TestSeasonMint.restore(LeagueSave.dir, name, PL_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_rolling_a_finished_single_continent_save_opens_the_next_season() -> void:
	var season := _finished_pl("one_continent_roll")
	assert_false(SeasonHemisphere.both_continents(season), "the save is not single-continent")
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the full rollover failed")
	assert_false(result.has("hemisphere"), "the full rollover claimed a hemisphere")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.status(), "in_progress", "the next season did not open")
	assert_eq(season.record.fixtures.unplayed(), 380, "the next season is not a full calendar")
	assert_eq(season.record.fixtures.played(), 0, "the next season opens with played fixtures")
	assert_true(str(season.save.current_date()) >= "2027-06-01",
		"the next season's clock is still in the old season")


func _finish_only(season: LeagueSeason, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = ? AND status <> 'played';", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
