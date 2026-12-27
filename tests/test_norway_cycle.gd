extends GdToolsTest


const SAVE_DIR := "saves_norway_cycle"
const CACHE_DIR := "cache_norway_cycle"
const MIXED_SNAP := "_nor_mixed.sqlite"
const UEFA_SNAP := "_nor_uefa.sqlite"
const REAL_SNAP := "_nor_real.sqlite"

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	UefaAccessConstraints.assert_on_breach = false
	var mixed := TestRolloverFixtures.create("_nor_mixed_base", "generated", "fixture_days", 1907,
		["PL", "ELS", "OBO"], false, [], false)
	assert_not_null(mixed, "the Norway and England pristine was not created")
	TestSeasonMint.snapshot(mixed, save_path, MIXED_SNAP)
	mixed.close()
	var uefa := TestRolloverFixtures.create("_nor_uefa_base", "generated", "fixture_days", 1910,
		["ELS", "OBO"], false, [], true)
	assert_not_null(uefa, "the Norway-only UEFA pristine was not created")
	TestSeasonMint.snapshot(uefa, save_path, UEFA_SNAP)
	uefa.close()
	var real := TestRolloverFixtures.create("_nor_real_base", "real", "fixture_days", 1908,
		["PL"], false, [], false)
	assert_not_null(real, "the real-mode pristine was not created")
	TestSeasonMint.snapshot(real, save_path, REAL_SNAP)
	real.close()
	pristine_ready = true


func after_all() -> void:
	UefaAccessConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String, snap: String = MIXED_SNAP):
	assert_true(pristine_ready, "the Norway pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _finish_only(season, competition_id: String) -> void:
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


func _finish_norway(season) -> void:
	for cid in SeasonHemisphere.CALENDAR_LEAGUES:
		_finish_only(season, str(cid))


func _clubs_in(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func test_each_competition_names_its_cycle() -> void:
	assert_eq(SeasonHemisphere.of("ELS"), SeasonHemisphere.NORWAY, "Eliteserien is not calendar-year")
	assert_eq(SeasonHemisphere.of("OBO"), SeasonHemisphere.NORWAY, "OBOS-ligaen is not calendar-year")
	assert_eq(SeasonHemisphere.of("PL"), SeasonHemisphere.EUROPE, "the Premier League left Europe")
	assert_eq(SeasonHemisphere.of("BSA"), SeasonHemisphere.SOUTH_AMERICA, "Série A left its cycle")
	assert_eq(SeasonHemisphere.cup_cycle("NMC"), SeasonHemisphere.EUROPE,
		"the NM Cupen must stay on the August–May cycle")
	assert_eq(SeasonHemisphere.cup_cycle("LIB"), SeasonHemisphere.SOUTH_AMERICA,
		"the Libertadores left South America")


func test_a_norway_and_england_save_runs_two_cycles() -> void:
	var season = _fresh("nor_two_cycles")
	assert_true(SeasonHemisphere.multi_cycle(season), "the save is not two-cycle")
	assert_eq(SeasonHemisphere.cycles(season), ["europe", "norway"], "the cycle list is wrong")
	assert_eq(SeasonHemisphere.competitions(season, SeasonHemisphere.NORWAY), ["ELS", "OBO"],
		"the calendar-year pair is wrong")
	var label := SeasonHemisphereRollover.label_of(season.save, SeasonHemisphere.NORWAY)
	assert_eq(label.length(), 4, "the calendar-year label is not a year: %s" % label)
	assert_eq(label, str(season.save.rules_for("ELS").get("season_start", "")).left(4),
		"the calendar-year label does not read Eliteserien's year")
	assert_eq(SeasonHemisphere.finished_cycle(season), "", "a cycle finished before a ball was kicked")
	assert_false(SeasonHemisphere.cycle_over(season), "the clock stopped on an open save")


func test_a_real_mode_save_rolls_to_generated_fixtures() -> void:
	var real = _fresh("Real Rollover", REAL_SNAP)
	assert_not_null(real, "the real-mode save was not created")
	var rows := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'PL' AND stage <> ?;",
		[TieReports.STAGE])
	assert_eq(rows.size(), 380, "season one did not install the real calendar")
	for row in rows:
		assert_true(str(row["id"]).begins_with("real-"), "a real fixture lost its real id")
	TestSeasonMint.mark_finished(real)
	var result := SeasonRollover.apply(real)
	assert_true(bool(result.get("ok", false)), "the real-mode rollover refused")
	assert_eq(real.save.season_index(), 1, "the save did not move to season two")
	var next := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'PL' AND stage <> ?;",
		[TieReports.STAGE])
	assert_eq(next.size(), 380, "season two did not generate a full calendar")
	for row in next:
		assert_false(str(row["id"]).begins_with("real-"),
			"season two reused a real fixture id")


func test_a_finished_norway_cycle_rolls_alone_in_its_own_year() -> void:
	var season = _fresh("nor_roll")
	_finish_norway(season)
	assert_eq(SeasonHemisphere.finished_cycle(season), SeasonHemisphere.NORWAY,
		"the finished calendar-year pair did not end its cycle")
	assert_true(SeasonHemisphere.cycle_over(season), "the clock does not stop on a finished cycle")
	var played_label := SeasonHemisphereRollover.label_of(season.save, SeasonHemisphere.NORWAY)
	var last_kickoff := str(PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = 'ELS';").get("d", ""))
	var europe_open: int = season.record.fixtures.unplayed("PL")
	var clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed: %s" % result)
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.NORWAY, "the wrong cycle rolled")
	assert_eq(str(result.get("season_label", "")), str(int(played_label) + 1),
		"the calendar-year label did not move on one year")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.NORWAY), 1,
		"the calendar-year index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"Europe's index moved with the calendar-year pair")
	assert_eq(season.record.fixtures.unplayed("PL"), europe_open,
		"the December rollover touched the August–May season")
	assert_eq(season.record.fixtures.unplayed("ELS"), 240, "Eliteserien did not reopen in full")
	var first_kickoff := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = 'ELS';").get("d", ""))
	assert_true(first_kickoff > last_kickoff, "next year's Eliteserien does not start after this one")
	assert_true(str(season.save.current_date()) >= clock, "the clock moved backward")
	assert_eq(season.save.status(), "in_progress", "the save did not reopen after the cycle rolled")
	assert_eq(_clubs_in("ELS").size(), 16, "Eliteserien is no longer sixteen clubs")
	assert_eq(_clubs_in("OBO").size(), 16, "OBOS-ligaen is no longer sixteen clubs")


func test_the_step_ladder_feeds_a_two_leg_final_hosted_second_by_eliteserien() -> void:
	var season = _fresh("nor_ladder")
	_finish_norway(season)
	var obo_table: Array = season.record.standings.table("OBO")
	var els_table: Array = season.record.standings.table("ELS")
	var comps := SeasonHemisphere.competitions(season, SeasonHemisphere.NORWAY)
	var bracket: Dictionary = SeasonHemisphere.scoped(season, comps, func() -> Dictionary:
		return LeagueLadderPlayoff.build(season, "OBO", season.save.rules_for("OBO")))
	var rounds: Array = bracket.get("rounds", [])
	var names: Array = []
	for row in rounds:
		names.append(str((row as Dictionary)["name"]))
	assert_eq(names, ["ROUND 1", "ROUND 2", "ROUND 3", "FINAL"], "the step-ladder shape moved")
	var first: Dictionary = ((rounds[0] as Dictionary)["ties"] as Array)[0]
	var first_legs: Array = first.get("legs", [])
	assert_eq(first_legs.size(), 1, "round 1 is not a single leg")
	assert_eq(str((first_legs[0] as Dictionary)["home"]), str((obo_table[4] as Dictionary)["club_id"]),
		"5th does not host 6th")
	var final: Dictionary = ((rounds[3] as Dictionary)["ties"] as Array)[0]
	var legs: Array = final.get("legs", [])
	assert_eq(legs.size(), 2, "the final is not two legs")
	var fourteenth := str((els_table[13] as Dictionary)["club_id"])
	assert_eq(str((legs[1] as Dictionary)["home"]), fourteenth,
		"Eliteserien's 14th does not host the second leg")
	assert_ne(str((legs[0] as Dictionary)["home"]), fourteenth,
		"the step-ladder winner does not host the first leg")
	var winner := str(bracket.get("winner_club_id", ""))
	if winner == fourteenth:
		assert_eq(str(bracket.get("promoted_club_id", "")), "", "a surviving 14th still promoted a club")
	else:
		assert_eq(str(bracket.get("relegated_club_id", "")), fourteenth,
			"a beaten 14th was not relegated")


func test_the_december_rollover_moves_the_pyramid() -> void:
	var season = _fresh("nor_pyramid")
	_finish_norway(season)
	var obo_table: Array = season.record.standings.table("OBO")
	var els_table: Array = season.record.standings.table("ELS")
	var champion := str((obo_table[0] as Dictionary)["club_id"])
	var last := str((els_table[15] as Dictionary)["club_id"])
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed")
	assert_true(_clubs_in("ELS").has(champion), "OBOS-ligaen's champion was not promoted")
	assert_true(_clubs_in("OBO").has(last), "Eliteserien's bottom club was not relegated")


func test_uefa_makes_a_norway_only_save_two_cycles() -> void:
	var season = _fresh("nor_uefa", UEFA_SNAP)
	assert_eq(SeasonHemisphere.cycles(season), ["europe", "norway"],
		"the August–May UEFA season does not form its own cycle")
	assert_eq(SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE), [],
		"a Norway-only save grew a European league")
	_finish_norway(season)
	assert_eq(SeasonHemisphere.finished_cycle(season), SeasonHemisphere.NORWAY,
		"the calendar-year pair did not end its cycle beside a live UEFA season")
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed beside UEFA")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"the UEFA season rolled with the calendar-year pair")


func _entry_of(entries: Dictionary, club_id: String) -> Dictionary:
	for cid in entries.keys():
		var rows: Dictionary = entries[cid]
		if rows.has(club_id):
			var row: Dictionary = rows[club_id]
			var out := row.duplicate()
			out["comp"] = str(cid)
			return out
	return {}


func test_the_june_uefa_handoff_reads_the_last_finished_eliteserien() -> void:
	var season = _fresh("nor_handoff", UEFA_SNAP)
	assert_true(LeagueEuropeCalendar.live(season.save, "ELS"),
		"the running Eliteserien does not feed the projection before it ends")
	assert_eq(LeagueEuropeCalendar.archived("ELS"), [], "a fresh save holds an Eliteserien archive")
	_finish_norway(season)
	var champion := str((season.record.standings.table("ELS")[0] as Dictionary)["club_id"])
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed beside UEFA")
	assert_false(LeagueEuropeCalendar.live(season.save, "ELS"),
		"next year's Eliteserien still feeds this June's projection")
	var archived := LeagueEuropeCalendar.archived("ELS")
	assert_eq(archived.size(), 16, "the finished Eliteserien was not archived")
	assert_eq(str((archived[0] as Dictionary)["club_id"]), champion,
		"the archive does not lead with the champion")
	var projected := CompetitionProjectionTables.association_places(season, "NOR", {})
	var expected: Array = []
	for row in archived:
		expected.append(str((row as Dictionary)["club_id"]))
	assert_eq(projected, expected, "the projection and the rollover read different tables")
	var winner := str(_clubs_in("OBO")[0])
	var europe_index := SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE)
	var regen := LeagueEuropeEntries.regenerate(season, europe_index, {"NMC": winner})
	assert_true(bool(regen.get("ok", false)), "the June entry list was not rebuilt")
	assert_false((regen.get("carried", []) as Array).has("NOR"),
		"Norway carried its entrants despite a finished Eliteserien")
	var entries: Dictionary = regen.get("entries", {})
	var top := _entry_of(entries, champion)
	assert_eq(str(top.get("source", "")), "ELS 1ST", "the Eliteserien champion did not enter")
	assert_eq(str(top.get("association", "")), "NOR", "the champion entered for another nation")
	var cup := _entry_of(entries, winner)
	assert_eq(str(cup.get("source", "")), "NM CUPEN WINNER", "the NM Cupen winner did not enter")
	assert_eq(str(cup.get("comp", "")), "UEL", "the NM Cupen slot is not in the Europa League")
