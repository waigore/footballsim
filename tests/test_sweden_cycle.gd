extends GdToolsTest


const SAVE_DIR := "saves_sweden_cycle"
const CACHE_DIR := "cache_sweden_cycle"
const MIXED_SNAP := "_swe_mixed.sqlite"
const UEFA_SNAP := "_swe_uefa.sqlite"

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
	TestSwedenMint.set_uefa_guard(false)
	var mixed = TestSwedenMint.rollover_fixture("_swe_mixed_base", 2365,
		["PL", "ASV", "SUP"])
	assert_not_null(mixed, "the Sweden and England pristine was not created")
	TestSeasonMint.snapshot(mixed, save_path, MIXED_SNAP)
	mixed.close()
	var uefa = TestSwedenMint.rollover_fixture("_swe_uefa_base", 2366,
		["ASV", "SUP"], true)
	assert_not_null(uefa, "the Sweden-only UEFA pristine was not created")
	TestSeasonMint.snapshot(uefa, save_path, UEFA_SNAP)
	uefa.close()
	pristine_ready = true


func after_all() -> void:
	TestSwedenMint.set_uefa_guard(true)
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
	assert_true(pristine_ready, "the Sweden pristine was never snapped")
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


func _finish_sweden(season) -> void:
	for cid in ["ASV", "SUP"]:
		_finish_only(season, str(cid))


func _clubs_in(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func test_each_competition_names_its_cycle() -> void:
	assert_eq(TestSwedenMint.hemisphere("ASV"), TestSwedenMint.hemisphere_sweden(),
		"Allsvenskan is not calendar-year")
	assert_eq(TestSwedenMint.hemisphere("SUP"), TestSwedenMint.hemisphere_sweden(),
		"Superettan is not calendar-year")
	assert_eq(TestSwedenMint.cup_cycle("SVC"), TestSwedenMint.hemisphere_europe(),
		"the Svenska Cupen must stay on the August-May cycle")
	assert_eq(TestSwedenMint.hemisphere("ELS"), TestSwedenMint.hemisphere_norway(),
		"Eliteserien left the Norwegian cycle")
	assert_eq(TestSwedenMint.hemisphere("PL"), TestSwedenMint.hemisphere_europe(),
		"the Premier League left Europe")


func test_a_sweden_and_england_save_runs_two_cycles() -> void:
	var season = _fresh("swe_two_cycles")
	assert_true(TestSwedenMint.multi_cycle(season), "the save is not two-cycle")
	assert_eq(TestSwedenMint.cycles(season),
		[TestSwedenMint.hemisphere_europe(), TestSwedenMint.hemisphere_sweden()],
		"the cycle list is wrong")
	assert_eq(TestSwedenMint.competitions(season, TestSwedenMint.hemisphere_sweden()),
		["ASV", "SUP"], "the calendar-year pair is wrong")
	var label := TestSwedenMint.label_of(season.save, TestSwedenMint.hemisphere_sweden())
	assert_eq(label.length(), 4, "the calendar-year label is not a year: %s" % label)
	assert_eq(label, str(season.save.rules_for("ASV").get("season_start", "")).left(4),
		"the calendar-year label does not read Allsvenskan's year")
	assert_eq(TestSwedenMint.finished_cycle(season), "",
		"a cycle finished before a ball was kicked")
	assert_false(TestSwedenMint.cycle_over(season), "the clock stopped on an open save")


func test_a_finished_sweden_cycle_rolls_alone_in_its_own_year() -> void:
	var season = _fresh("swe_roll")
	_finish_sweden(season)
	assert_eq(TestSwedenMint.finished_cycle(season), TestSwedenMint.hemisphere_sweden(),
		"the finished calendar-year pair did not end its cycle")
	assert_true(TestSwedenMint.cycle_over(season), "the clock does not stop on a finished cycle")
	var played_label := TestSwedenMint.label_of(season.save,
		TestSwedenMint.hemisphere_sweden())
	var last_kickoff := str(PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = 'ASV';").get("d", ""))
	var europe_open: int = season.record.fixtures.unplayed("PL")
	var clock := str(season.save.current_date())
	var result := TestSwedenMint.rollover(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed: %s" % result)
	assert_eq(str(result.get("hemisphere", "")), TestSwedenMint.hemisphere_sweden(),
		"the wrong cycle rolled")
	assert_eq(str(result.get("season_label", "")), str(int(played_label) + 1),
		"the calendar-year label did not move on one year")
	assert_eq(TestSwedenMint.index_of(season.save, TestSwedenMint.hemisphere_sweden()), 1,
		"the calendar-year index did not advance")
	assert_eq(TestSwedenMint.index_of(season.save, TestSwedenMint.hemisphere_europe()), 0,
		"Europe's index moved with the calendar-year pair")
	assert_eq(season.record.fixtures.unplayed("PL"), europe_open,
		"the December rollover touched the August-May season")
	assert_eq(season.record.fixtures.unplayed("ASV"), 240, "Allsvenskan did not reopen in full")
	var first_kickoff := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = 'ASV';").get("d", ""))
	assert_true(first_kickoff > last_kickoff, "next year's Allsvenskan does not start after this one")
	assert_true(str(season.save.current_date()) >= clock, "the clock moved backward")
	assert_eq(season.save.status(), "in_progress", "the save did not reopen after the cycle rolled")
	assert_eq(_clubs_in("ASV").size(), 16, "Allsvenskan is no longer sixteen clubs")
	assert_eq(_clubs_in("SUP").size(), 16, "Superettan is no longer sixteen clubs")


func test_the_december_rollover_moves_the_pyramid() -> void:
	var season = _fresh("swe_pyramid")
	_finish_sweden(season)
	var sup_table: Array = season.record.standings.table("SUP")
	var asv_table: Array = season.record.standings.table("ASV")
	var champion := str((sup_table[0] as Dictionary)["club_id"])
	var last := str((asv_table[15] as Dictionary)["club_id"])
	var result := TestSwedenMint.rollover(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed")
	assert_true(_clubs_in("ASV").has(champion), "Superettan's champion was not promoted")
	assert_true(_clubs_in("SUP").has(last), "Allsvenskan's bottom club was not relegated")


func test_the_sweden_playoff_keeps_both_leagues_at_sixteen() -> void:
	var season = _fresh("swe_playoff_roll")
	_finish_sweden(season)
	var before := {"ASV": _clubs_in("ASV"), "SUP": _clubs_in("SUP")}
	var result := TestSwedenMint.rollover(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed")
	assert_eq(int(result.get("fixtures", 0)), 2, "the rollover did not rebuild both leagues")
	assert_eq(_clubs_in("ASV").size(), 16, "Allsvenskan changed size across the play-off")
	assert_eq(_clubs_in("SUP").size(), 16, "Superettan changed size across the play-off")
	assert_eq(before["ASV"].size(), 16, "the pristine Allsvenskan was not sixteen")
	assert_eq(before["SUP"].size(), 16, "the pristine Superettan was not sixteen")


func test_uefa_makes_a_sweden_only_save_two_cycles() -> void:
	var season = _fresh("swe_uefa", UEFA_SNAP)
	assert_eq(TestSwedenMint.cycles(season),
		[TestSwedenMint.hemisphere_europe(), TestSwedenMint.hemisphere_sweden()],
		"the August-May UEFA season does not form its own cycle")
	assert_eq(TestSwedenMint.competitions(season, TestSwedenMint.hemisphere_europe()), [],
		"a Sweden-only save grew a European league")
	_finish_sweden(season)
	assert_eq(TestSwedenMint.finished_cycle(season), TestSwedenMint.hemisphere_sweden(),
		"the calendar-year pair did not end its cycle beside a live UEFA season")
	var result := TestSwedenMint.rollover(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed beside UEFA")
	assert_eq(TestSwedenMint.index_of(season.save, TestSwedenMint.hemisphere_europe()), 0,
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


func test_the_june_uefa_handoff_reads_the_last_finished_allsvenskan() -> void:
	var season = _fresh("swe_handoff", UEFA_SNAP)
	assert_true(TestSwedenMint.europe_live(season.save, "ASV"),
		"the running Allsvenskan does not feed the projection before it ends")
	assert_eq(TestSwedenMint.europe_archived("ASV"), [],
		"a fresh save holds an Allsvenskan archive")
	_finish_sweden(season)
	var champion := str((season.record.standings.table("ASV")[0] as Dictionary)["club_id"])
	var result := TestSwedenMint.rollover(season)
	assert_true(bool(result.get("ok", false)), "the calendar-year rollover failed beside UEFA")
	assert_false(TestSwedenMint.europe_live(season.save, "ASV"),
		"next year's Allsvenskan still feeds this June's projection")
	var archived := TestSwedenMint.europe_archived("ASV")
	assert_eq(archived.size(), 16, "the finished Allsvenskan was not archived")
	assert_eq(str((archived[0] as Dictionary)["club_id"]), champion,
		"the archive does not lead with the champion")
	var projected := TestSwedenMint.association_places(season, "SWE")
	var expected: Array = []
	for row in archived:
		expected.append(str((row as Dictionary)["club_id"]))
	assert_eq(projected, expected, "the projection and the rollover read different tables")
	var winner := str(_clubs_in("SUP")[0])
	var europe_index := TestSwedenMint.index_of(season.save,
		TestSwedenMint.hemisphere_europe())
	var regen := TestSwedenMint.europe_entries(season, europe_index, {"SVC": winner})
	assert_true(bool(regen.get("ok", false)), "the June entry list was not rebuilt")
	assert_false((regen.get("carried", []) as Array).has("SWE"),
		"Sweden carried its entrants despite a finished Allsvenskan")
	var entries: Dictionary = regen.get("entries", {})
	var top := _entry_of(entries, champion)
	assert_eq(str(top.get("source", "")), "ASV 1ST", "the Allsvenskan champion did not enter")
	assert_eq(str(top.get("comp", "")), "UCL", "the Allsvenskan champion is not in the Champions League")
	assert_eq(str(top.get("association", "")), "SWE", "the champion entered for another nation")
	var cup := _entry_of(entries, winner)
	assert_eq(str(cup.get("source", "")), "SVENSKA CUPEN WINNER", "the Svenska Cupen winner did not enter")
	assert_eq(str(cup.get("comp", "")), "UEL", "the Svenska Cupen slot is not in the Europa League")
	var second := _entry_of(entries,
		str((archived[1] as Dictionary)["club_id"]))
	assert_eq(str(second.get("source", "")), "ASV 2ND", "the Allsvenskan runner-up did not enter")
	assert_eq(str(second.get("comp", "")), "UECL", "the runner-up is not in the Conference League")


func test_a_finished_sweden_cycle_save_loads_deterministically() -> void:
	var season = _fresh("swe_save_load")
	_finish_sweden(season)
	TestSeasonMint.snapshot(season, save_path, "_swe_finished.sqlite")
	var first := TestSeasonMint.restore(save_path, "swe_loaded_a", "_swe_finished.sqlite")
	assert_not_null(first, "the finished snapshot was not restored")
	opened.append(first)
	var one := TestSwedenMint.rollover(first)
	assert_true(bool(one.get("ok", false)), "the restored rollover failed")
	var one_label := str(one.get("season_label", ""))
	var one_fixtures := int(one.get("fixtures", 0))
	var one_date := str(first.save.current_date())
	first.close()
	opened.erase(first)
	var second := TestSeasonMint.restore(save_path, "swe_loaded_b", "_swe_finished.sqlite")
	assert_not_null(second, "the finished snapshot was not restored twice")
	opened.append(second)
	var two := TestSwedenMint.rollover(second)
	assert_true(bool(two.get("ok", false)), "the reloaded rollover failed")
	assert_eq(str(two.get("season_label", "")), one_label,
		"the reloaded rollover moved the label differently")
	assert_eq(int(two.get("fixtures", 0)), one_fixtures,
		"the reloaded rollover rebuilt a different fixture count")
	assert_eq(str(second.save.current_date()), one_date, "the reloaded clock drifted")
