extends GdToolsTest


const SAVE_DIR := "saves_sa_season"
const CACHE_DIR := "cache_sa_season"
const MIXED_SNAP := "_sa_mixed.sqlite"
const PL_SNAP := "_sa_pl.sqlite"
const ARG_SNAP := "_sa_arg.sqlite"
const BSA_SNAP := "_sa_bsa.sqlite"
const BSB_SNAP := "_sa_bsb.sqlite"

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
	var mixed := TestRolloverFixtures.create("_sa_mixed_base", "generated", "fixture_days", 505,
		["PL", "BSA", "APD"], false, [], false)
	assert_not_null(mixed, "the two-continent pristine was not created")
	TestSeasonMint.snapshot(mixed, save_path, MIXED_SNAP)
	mixed.close()
	var pl := TestRolloverFixtures.create(
		"_sa_pl_base", "generated", "fixture_days", 505)
	assert_not_null(pl, "the Europe-only pristine was not created")
	TestSeasonMint.mark_finished(pl)
	SeasonSettle.apply(pl)
	TestSeasonMint.snapshot(pl, save_path, PL_SNAP)
	pl.close()
	var arg := TestRolloverFixtures.create("_sa_arg_base", "generated", "fixture_days", 303,
		["APD", "APN"], false, [], false)
	assert_not_null(arg, "the Argentina pristine was not created")
	TestSeasonMint.snapshot(arg, save_path, ARG_SNAP)
	arg.close()
	var bsa := TestRolloverFixtures.create("_sa_bsa_base", "generated", "fixture_days", 900,
		["BSA"], false, [], false)
	assert_not_null(bsa, "the Série A pristine was not created")
	TestSeasonMint.snapshot(bsa, save_path, BSA_SNAP)
	bsa.close()
	var bsb := TestRolloverFixtures.create("_sa_bsb_base", "generated", "fixture_days", 777,
		["BSA", "BSB"], false, [], false)
	assert_not_null(bsb, "the Brazil pair pristine was not created")
	TestSeasonMint.snapshot(bsb, save_path, BSB_SNAP)
	bsb.close()
	pristine_ready = true


func after_all() -> void:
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
	assert_true(pristine_ready, "the South America pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_the_default_start_counts_calendar_year_against_split_year_tiers() -> void:
	assert_eq(SeasonStart.default_start(2, 0), "south_america",
		"a calendar-year majority should choose South America")
	assert_eq(SeasonStart.default_start(0, 2), "europe",
		"a split-year majority should choose Europe")
	assert_eq(SeasonStart.default_start(2, 2), "europe", "a tie should choose Europe")
	assert_eq(SeasonStart.default_start(0, 0), "europe", "a tie of zero should choose Europe")


func test_classification_keeps_midseason_competitions_on_their_base_dates() -> void:
	PLDatabase.reset()
	var bsa := SeasonStart.classify("europe", "BSA")
	assert_eq(str(bsa["mode"]), "midseason", "a January-December league is not mid-season in July")
	assert_eq(int(bsa["years"]), 0, "a straddling league should keep its base year")
	assert_eq(str(bsa["start"]), "2026-01-28", "the Brazilian start moved")
	assert_eq(str(bsa["end"]), "2026-12-06", "the Brazilian end moved")
	var pl := SeasonStart.classify("europe", "PL")
	assert_eq(str(pl["mode"]), "opening", "a European league is not opening in July")
	assert_eq(int(pl["years"]), 0, "an opening European league should not shift")
	assert_eq(str(pl["start"]), "2026-08-15", "the Premier League start moved")
	var car := SeasonStart.classify("europe", "CAR")
	assert_eq(str(car["mode"]), "midseason", "Copa Argentina should land mid-season in July")
	assert_eq(str(car["start"]), "2026-01-21", "Copa Argentina kept another start")


func test_classification_shifts_a_split_season_back_for_january_start() -> void:
	PLDatabase.reset()
	var pl := SeasonStart.classify("south_america", "PL")
	assert_eq(str(pl["mode"]), "midseason", "a European league is not mid-season in January")
	assert_eq(int(pl["years"]), -1, "a European league should shift back a year")
	assert_eq(str(pl["start"]), "2025-08-15", "the Premier League start did not shift back")
	assert_eq(str(pl["end"]), "2026-05-23", "the Premier League end did not shift back")
	var ucl := SeasonStart.classify("south_america", "UCL")
	assert_eq(str(ucl["mode"]), "midseason", "the Champions League is not mid-season in January")
	assert_eq(int(ucl["years"]), -1, "the Champions League should shift back a year")
	assert_eq(str(ucl["start"]), "2025-07-07", "the Champions League start did not shift")
	var sce := SeasonStart.classify("south_america", "SCE")
	assert_eq(str(sce["mode"]), "opening", "the February supercup should stay opening")
	assert_eq(int(sce["years"]), 0, "the February supercup should not shift")
	assert_eq(str(sce["start"]), "2027-02-02", "the February supercup moved")
	var bsa := SeasonStart.classify("south_america", "BSA")
	assert_eq(str(bsa["mode"]), "opening", "a January league is opening in January")
	assert_eq(int(bsa["years"]), 0, "a January league should stay in 2026")
	assert_eq(str(bsa["start"]), "2026-01-28", "a January league start moved")
	var apd := SeasonStart.classify("south_america", "APD")
	assert_eq(str(apd["start"]), "2026-01-25", "the Argentine start moved")
	var els := SeasonStart.classify("south_america", "ELS")
	assert_eq(str(els["start"]), "2026-03-14", "the Norwegian start moved")
	var asv := SeasonStart.classify("south_america", "ASV")
	assert_eq(str(asv["start"]), "2026-04-04", "the Swedish start moved")


func test_a_rules_block_that_ends_before_the_epoch_shifts_forward_to_open() -> void:
	var rules := {"season_start": "2025-01-25", "season_end": "2025-06-01"}
	var info := SeasonStart.classify_rules(rules, "europe")
	assert_eq(str(info["mode"]), "opening", "an old season should open")
	assert_eq(int(info["years"]), 2, "the smallest forward shift should reach the epoch")
	assert_eq(str(info["start"]), "2027-01-25", "the shifted start should be in 2027")
	assert_eq(str(info["end"]), "2027-06-01", "the shifted end should be in 2027")


func test_shift_rules_moves_every_date_bearing_field_without_touching_the_source() -> void:
	var rules := {
		"kind": "cup",
		"season_start": "2026-08-15", "season_end": "2027-05-23",
		"rounds": [{"id": "R1", "date": "2026-08-15", "second_leg": "2026-08-22",
			"zone_dates": {"east": "2026-08-16", "west": "2026-08-17"}}],
		"finals": {"rounds": [{"dates": ["2027-05-15", "2027-05-29"]}]},
		"playoff": {"dates": ["2027-05-30"],
			"ladder": {"dates": ["2027-05-25", "2027-05-28"]},
			"cross_tier": {"dates": ["2027-06-02", "2027-06-05"]}},
		"winter_break": {"from": "2026-12-20", "to": "2027-02-12"},
		"league_stage": {"matchdays": {"east": ["2027-09-15"], "west": ["2027-09-14"]}},
		"group_stage": {"matchdays": ["2027-09-15"]},
		"clubs": 20,
	}
	var shifted := SeasonStart.shift_rules(rules, -1)
	assert_eq(str(shifted["season_start"]), "2025-08-15", "the season start did not shift")
	assert_eq(str(shifted["season_end"]), "2026-05-23", "the season end did not shift")
	assert_eq(str(shifted["rounds"][0]["date"]), "2025-08-15", "the round date did not shift")
	assert_eq(str(shifted["rounds"][0]["second_leg"]), "2025-08-22",
		"the second leg did not shift")
	assert_eq(str(shifted["rounds"][0]["zone_dates"]["east"]), "2025-08-16",
		"the zone date did not shift")
	assert_eq(str(shifted["finals"]["rounds"][0]["dates"][1]), "2026-05-29",
		"the finals date did not shift")
	assert_eq(str(shifted["playoff"]["dates"][0]), "2026-05-30",
		"the play-off date did not shift")
	assert_eq(str(shifted["playoff"]["ladder"]["dates"][0]), "2026-05-25",
		"the ladder date did not shift")
	assert_eq(str(shifted["playoff"]["cross_tier"]["dates"][0]), "2026-06-02",
		"the cross-tier date did not shift")
	assert_eq(str(shifted["winter_break"]["from"]), "2025-12-20",
		"the winter break start did not shift")
	assert_eq(str(shifted["winter_break"]["to"]), "2026-02-12",
		"the winter break end did not shift")
	assert_eq(str(shifted["league_stage"]["matchdays"]["east"][0]), "2026-09-15",
		"the AFC league-stage date did not shift")
	assert_eq(str(shifted["group_stage"]["matchdays"][0]), "2026-09-15",
		"the AFC group-stage date did not shift")
	assert_eq(int(shifted["clubs"]), 20, "a non-date field changed")
	assert_eq(str(rules["season_start"]), "2026-08-15", "shift_rules mutated its input")


func test_apply_epoch_uses_the_classification_offset() -> void:
	var rules := LeagueRulesTemplates.defaults("generated", "fixture_days", "PL")
	var info := SeasonStart.apply_epoch(rules, "PL", "south_america")
	assert_eq(str(info["mode"]), "midseason", "apply_epoch lost the classification")
	assert_eq(int(info["years"]), -1, "apply_epoch lost the offset")
	assert_eq(str(rules["season_start"]), "2025-08-15", "the Premier League start did not shift")
	assert_eq(str(rules["season_end"]), "2026-05-23", "the Premier League end did not shift")
	var bsa := LeagueRulesTemplates.defaults("generated", "fixture_days", "BSA")
	var original := str(bsa["season_start"])
	var bsa_info := SeasonStart.apply_epoch(bsa, "BSA", "europe")
	assert_eq(int(bsa_info["years"]), 0, "a mid-season league must not shift")
	assert_eq(str(bsa["season_start"]), original, "a mid-season league moved")


func test_the_midseason_note_matches_the_full_world_and_small_saves() -> void:
	PLDatabase.reset()
	var full: Array = ["PL", "LL", "BL", "SA", "ER", "BSA", "APD", "CAR", "CDB", "LIB", "SUD",
		"UCL", "UEL", "KL1", "KL2", "ELS", "OBO", "ASV", "SUP", "J1L", "J2L", "ALM", "AUC",
		"NMC", "SVC", "ACLE", "ACL2"]
	assert_eq(SeasonStart.midseason_note("europe", full),
		"SOUTH AMERICA / KOR / NORDICS LAND MID-SEASON (2026)", "the July full-world note drifted")
	assert_eq(SeasonStart.midseason_note("south_america", full),
		"EUROPE / AUS / JPN LAND MID-SEASON (2025–26)",
		"the January full-world note drifted")
	assert_eq(SeasonStart.midseason_note("europe", ["PL"]), "",
		"an England-only July save needs no note")
	assert_eq(SeasonStart.midseason_note("south_america", ["BSA"]), "",
		"a Brazil-only January save needs no note")
	assert_eq(SeasonStart.midseason_note("europe", ["ELS", "OBO"]),
		"NORDICS LANDS MID-SEASON (2026)", "the singular Norway note drifted")
	assert_eq(SeasonStart.midseason_note("europe", ["KL1"]), "KOR LANDS MID-SEASON (2026)",
		"the singular Korean note drifted")
	assert_eq(SeasonStart.midseason_note("south_america", ["J1L"]),
		"JPN LANDS MID-SEASON (2025–26)", "the singular Japanese note drifted")
	assert_eq(SeasonStart.midseason_note("south_america", ["ALM"]),
		"AUS LANDS MID-SEASON (2025–26)", "the singular Australian note drifted")
	var before := PLDatabase.query_count
	for _i in range(4):
		assert_eq(SeasonStart.midseason_note("europe", full),
			"SOUTH AMERICA / KOR / NORDICS LAND MID-SEASON (2026)",
			"the repeated note drifted")
	assert_eq(PLDatabase.query_count, before, "a warm note re-queried the database")


func test_setup_constraints_guard_the_default_start_alignment_and_note() -> void:
	var ok := LeagueSetupConstraints.scan("season_start", {
		"calendar_year_tiers": 2, "split_year_tiers": 0, "start": "south_america"})
	assert_true(bool(ok.get("ok", false)), "a calendar-heavy default should pass")
	var bad := LeagueSetupConstraints.scan("season_start", {
		"calendar_year_tiers": 0, "split_year_tiers": 2, "start": "south_america"})
	var ids: Array = []
	for breach in (bad.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-SETUP-04"), "a wrong default start should breach")
	var override_ok := LeagueSetupConstraints.scan("season_start", {
		"calendar_year_tiers": 0, "split_year_tiers": 2, "start": "south_america",
		"override": true})
	assert_true(bool(override_ok.get("ok", false)), "an override should silence the default")
	var tie_ok := LeagueSetupConstraints.scan("season_start", {
		"calendar_year_tiers": 3, "split_year_tiers": 3, "start": "europe"})
	assert_true(bool(tie_ok.get("ok", false)), "a tie should accept Europe")
	var aligned := LeagueSetupConstraints.scan("season_start", {
		"alignment_cases": [{"start": "south_america",
			"rules": {"season_start": "2026-08-15", "season_end": "2027-05-23"},
			"expect": {"mode": "midseason", "years": -1, "start": "2025-08-15",
				"end": "2026-05-23"}}]})
	assert_true(bool(aligned.get("ok", false)), "a clean alignment case should pass")
	var wrong := LeagueSetupConstraints.scan("season_start", {
		"alignment_cases": [{"start": "south_america",
			"rules": {"season_start": "2026-08-15", "season_end": "2027-05-23"},
			"expect": {"mode": "opening", "years": 0, "start": "2026-08-15",
				"end": "2027-05-23"}}]})
	var wrong_ids: Array = []
	for breach in (wrong.get("breaches", []) as Array):
		wrong_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(wrong_ids.has("C-SETUP-16"), "a wrong classification should breach")
	var note_ok := LeagueSetupConstraints.scan("season_start", {
		"note_cases": [{"start": "europe", "competitions": ["ELS", "OBO"],
			"expect": "NORDICS LANDS MID-SEASON (2026)"}]})
	assert_true(bool(note_ok.get("ok", false)), "a clean note case should pass")
	var note_bad := LeagueSetupConstraints.scan("season_start", {
		"note_cases": [{"start": "europe", "competitions": ["PL"],
			"expect": "EUROPE LANDS MID-SEASON (2026)"}]})
	var note_ids: Array = []
	for breach in (note_bad.get("breaches", []) as Array):
		note_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(note_ids.has("C-SETUP-17"), "a wrong kickoff note should breach")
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


func test_a_january_save_aligns_leagues_cups_supercups_and_continentals() -> void:
	PLDatabase.reset()
	var season := TestRolloverFixtures.create("Align January", "generated", "fixture_days", 404,
		["PL"], true, ["England"], true, false, "south_america")
	assert_not_null(season, "the January save was not created")
	opened.append(season)
	assert_eq(str(season.save.meta.get("season_start_epoch", "")), "south_america",
		"the epoch key was not written")
	assert_eq(str(season.save.meta.get("opening_date", "")), "2026-01-01",
		"the opening date was not written")
	var alignment: Dictionary = JSON.parse_string(
		str(season.save.meta.get("season_alignment", "{}")))
	assert_eq(str((alignment.get("PL", {}) as Dictionary).get("mode", "")), "midseason",
		"the Premier League was not recorded mid-season")
	assert_eq(int((alignment.get("PL", {}) as Dictionary).get("years", 0)), -1,
		"the Premier League offset was not recorded")
	var first_pl := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = 'PL';")
	assert_eq(str(season.save.rules_for("PL").get("season_start", "")),
		str(first_pl.get("d", "")), "the league start does not match its first fixture")
	assert_true(str(first_pl.get("d", "")).begins_with("2025-08-"),
		"the league window did not shift back")
	var fac := CompetitionRules.rules("FAC")
	assert_eq(str((fac.get("rounds", []) as Array)[0]["date"]), "2025-11-07",
		"the FA Cup first round did not shift back")
	var ucl := CompetitionRules.rules("UCL")
	assert_eq(str((ucl.get("rounds", []) as Array)[0]["date"]), "2025-07-07",
		"the Champions League first qualifying round did not shift back")
	var sci := CompetitionRules.rules("SCI")
	assert_eq(str((sci.get("rounds", []) as Array)[0]["date"]), "2027-01-06",
		"the Italian supercup moved off its accepted 2027 date")
	var early := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND kickoff < ?;", ["2025-08-15"])
	assert_eq(int(early.get("n", -1)), 0, "a league fixture sits before the aligned start")
	var opening_cup := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = 'CS';")
	assert_true(str(opening_cup.get("d", "")) >= "2026-01-01",
		"an opening competition sits before the epoch")
	season.close()


func test_a_july_save_aligns_the_continental_rules_and_writes_its_epoch() -> void:
	PLDatabase.reset()
	var season := TestRolloverFixtures.create("Align July", "generated", "fixture_days", 405,
		["PL"], true, ["England"], true, false, "europe")
	assert_not_null(season, "the July save was not created")
	opened.append(season)
	assert_eq(str(season.save.meta.get("season_start_epoch", "")), "europe",
		"the July epoch key was not written")
	assert_eq(str(season.save.meta.get("opening_date", "")), "2026-07-01",
		"the July opening date was not written")
	var alignment: Dictionary = JSON.parse_string(
		str(season.save.meta.get("season_alignment", "{}")))
	assert_eq(str((alignment.get("PL", {}) as Dictionary).get("mode", "")), "opening",
		"the Premier League was not recorded opening")
	assert_eq(str(season.save.rules_for("PL").get("season_start", "")), "2026-08-15",
		"the Premier League start moved in July")
	var fac := CompetitionRules.rules("FAC")
	assert_eq(str((fac.get("rounds", []) as Array)[0]["date"]), "2026-11-07",
		"the FA Cup first round moved in July")
	var ucl := CompetitionRules.rules("UCL")
	assert_eq(str((ucl.get("rounds", []) as Array)[0]["date"]), "2026-07-07",
		"the Champions League moved in July")
	season.close()


func test_a_mixed_save_is_two_continent() -> void:
	var season = _fresh("two_continent")
	assert_true(SeasonHemisphere.multi_cycle(season), "the save is not two-continent")
	assert_eq(SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE), ["PL"],
		"Europe's competition list is wrong")
	var south := SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_eq(south, ["BSA", "APD"], "South America's competition list is wrong")


func test_rolling_one_hemisphere_leaves_the_other_live() -> void:
	var season = _fresh("two_continent_roll")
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
	var season = _fresh("two_continent_europe_roll")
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


func _epoch_save(name: String, comps: Array, seed: int):
	var season := TestRolloverFixtures.create(name, "generated", "fixture_days", seed, comps,
		false, [], false, false, "south_america")
	assert_not_null(season, "%s was not created" % name)
	if season != null:
		opened.append(season)
	return season


func _tour_snapshot() -> String:
	return JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, home_club_id, away_club_id, venue FROM league_fixture "
		+ "WHERE competition_id IN (?, ?, ?) ORDER BY id;",
		[Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]))


func test_single_cycle_midseason_save_mints_friendlies_on_its_first_rollover() -> void:
	var season = _epoch_save("fw_mid_roll", ["PL"], 1007)
	assert_true(FriendliesWindowFixture.windows(season).is_empty(),
		"the mid-season Premier League got a season-one window")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';").get("n", 0)),
		0, "the mid-season Premier League played season-one friendlies")
	TestSeasonMint.mark_finished(season)
	var rolled := SeasonRollover.apply(season)
	assert_true(bool(rolled.get("ok", false)), "the single-cycle rollover failed")
	assert_eq(season.save.season_index(), 1, "the rollover did not open season two")
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("PL"), "season two left the Premier League without a window")
	var win: Dictionary = windows["PL"]
	assert_true(str(win["start"]) >= "2026-01-01" and str(win["start"]) <= str(win["end"])
		and str(win["end"]) < str(win["mw1"]),
		"the season-two window ran outside the new calendar")
	assert_true(Friendlies.competition_ids().has(Friendlies.HOSTED_PREFIX + "PL"),
		"season two skipped the English hosted friendly cup")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(Friendlies.competition_ids().has(tour),
			"%s was not minted for season two" % tour)
	var played := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id JOIN club h ON h.id = f.home_club_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' AND h.competition_id = 'PL';").get("n", 0))
	assert_gte(played, 3, "the Premier League clubs did not enter the pre-season band")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the season-two windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))


func test_scoped_rollover_without_europe_keeps_the_tour_cycle_tours() -> void:
	var season = _epoch_save("fw_no_eu_tour", ["ALM", "BSA"], 1009)
	assert_eq(str(Friendlies.rules(Friendlies.TOUR_AUDI).get("cycle", "")), "south_america",
		"the opening tours did not ride the South American cycle")
	var tours_before := _tour_snapshot()
	_finish_only(season, "ALM")
	var australia_roll := SeasonRollover.apply(season)
	assert_true(bool(australia_roll.get("ok", false)), "the Australian rollover failed")
	assert_eq(str(australia_roll.get("hemisphere", "")), "australia",
		"the wrong cycle rolled")
	assert_true(FriendliesWindowFixture.windows(season).has("ALM"),
		"the rolled A-League got no pre-season window")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s was stolen by the Australian rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 0,
			"%s was re-minted by the non-tour rollover" % tour)
	assert_eq(_tour_snapshot(), tours_before,
		"the Australian rollover overwrote the South American tour cups")
	var alm_before := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;"))
	_finish_only(season, "BSA")
	var south_roll := SeasonRollover.apply(season)
	assert_true(bool(south_roll.get("ok", false)), "the South American rollover failed")
	assert_eq(str(south_roll.get("hemisphere", "")), "south_america",
		"the wrong cycle rolled second")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s lost its tour cycle on the tour-cycle rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 1,
			"%s was not re-minted on the tour-cycle rollover" % tour)
	assert_eq(alm_before, JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;")), "the South American rollover touched live A-League fixtures")


func _finished_pl(name: String):
	assert_true(pristine_ready, "the Europe-only pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, PL_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_rolling_a_finished_single_continent_save_opens_the_next_season() -> void:
	var season = _finished_pl("one_continent_roll")
	assert_false(SeasonHemisphere.multi_cycle(season), "the save is not single-continent")
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the full rollover failed")
	assert_false(result.has("hemisphere"), "the full rollover claimed a hemisphere")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.status(), "in_progress", "the next season did not open")
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage <> ?;",
		[TieReports.STAGE]).get("n", 0))
	var league_total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND stage <> ?;", [TieReports.STAGE]).get("n", 0))
	assert_eq(league_total, 380, "the next season lost its league calendar")
	assert_eq(season.record.fixtures.unplayed(), total,
		"the next season is not a full calendar")
	assert_eq(season.record.fixtures.played(), 0, "the next season opens with played fixtures")
	assert_true(str(season.save.current_date()) >= "2027-06-01",
		"the next season's clock is still in the old season")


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


func _close_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	TestRolloverFixtures.clear_active()
	LeagueSaveBoot.close()


func test_brazil_declares_the_cbf_order_and_the_others_do_not() -> void:
	_close_all()
	assert_true(LeagueStandingsOrder.wins_before_gd("BSA"), "Série A does not sort by wins first")
	assert_true(LeagueStandingsOrder.wins_before_gd("BSB"), "Série B does not sort by wins first")
	assert_false(LeagueStandingsOrder.wins_before_gd("PL"),
		"the Premier League took the Brazilian order")
	assert_false(LeagueStandingsOrder.wins_before_gd("LL"), "La Liga took the Brazilian order")


func test_the_table_sql_reads_the_same_rank_keys() -> void:
	_close_all()
	assert_eq(LeagueStandingsOrder.sql("BSA"),
		"t.points DESC, t.won DESC, (t.gf - t.ga) DESC, t.gf DESC, c.name ASC",
		"the wins-first table order drifted from the rank keys")
	assert_eq(LeagueStandingsOrder.sql("PL"),
		"t.points DESC, (t.gf - t.ga) DESC, t.gf DESC, c.name ASC",
		"the plain table order drifted from the rank keys")
	assert_eq(LeagueStandingsOrder.sql(""),
		"t.points DESC, (t.gf - t.ga) DESC, t.gf DESC, c.name ASC",
		"the default table order drifted from the rank keys")


func test_argentina_tables_read_from_the_played_fixtures() -> void:
	var season = _fresh("arg_tables", ARG_SNAP)
	var apertura := ArgentinaTables.table(season, "APD", "apertura")
	assert_eq(apertura.size(), 30, "the Apertura table is not 30 clubs")
	TestSeasonMint.mark_finished(season)
	var annual := ArgentinaTables.table(season, "APD", "")
	assert_eq(annual.size(), 30, "the Annual table is not 30 clubs")
	var played := int((annual[0] as Dictionary)["played"])
	assert_gte(played, 1, "the Annual table lost its match count")
	var promedio := ArgentinaTables.promedio(season)
	assert_eq(promedio.size(), 30, "the Promedio table is not 30 clubs")


func test_argentina_swaps_two_up_and_two_down() -> void:
	var season = _fresh("arg_swap", ARG_SNAP)
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_true(payload.has("direct_swap"), "the Argentine swap was not built")
	var doomed := ArgentinaRelegation.relegated(season, ArgentinaTables.table(season, "APD", ""))
	assert_eq(doomed.size(), 2, "exactly two APD clubs should relegate")
	assert_ne(str(doomed[0]), str(doomed[1]), "the same club relegated twice")
	assert_true(LeagueDirectSwap.apply(season, payload["direct_swap"]),
		"the Argentine swap should apply")


func test_argentina_helpers_cover_halves_and_null_guards() -> void:
	assert_true(ArgentinaTables.is_argentina("APD"), "APD should count as Argentina")
	assert_true(ArgentinaTables.is_argentina("APN"), "APN should count as Argentina")
	assert_false(ArgentinaTables.is_argentina("BSA"), "BSA should not count as Argentina")
	assert_true(ArgentinaTables.closura_is_half("apd-clausura-1"), "clausura mark should match")
	assert_false(ArgentinaTables.closura_is_half("apd-apertura-1"), "apertura is not clausura")
	assert_eq(ArgentinaTables.print_table(), "APD", "the print helper drifted")
	assert_eq(ArgentinaTables.table(null, "APD"), [], "a null season should yield no table")
	assert_eq(ArgentinaTables.promedio(null), [], "a null season should yield no promedio")
	var season = _fresh("arg_halves", ARG_SNAP)
	TestSeasonMint.mark_finished(season)
	var clausura := ArgentinaTables.table(season, "APD", "clausura")
	assert_eq(clausura.size(), 30, "the Clausura table is not 30 clubs")
	assert_true(LeagueDirectSwap.runs(["APD", "APN"]), "Argentina should run a direct swap")
	assert_false(LeagueDirectSwap.runs(["APD"]), "a lone APD should not run a swap")
	assert_true(LeagueDirectSwap.build(null).is_empty(), "a null build should be empty")
	var unfinished = _fresh("arg_open", ARG_SNAP)
	assert_true(LeagueDirectSwap.build(unfinished).is_empty(),
		"an unfinished season should not build a swap")


func test_a_more_winning_club_outranks_a_better_goal_difference() -> void:
	var season = _fresh("cbf_order", BSA_SNAP)
	var table: Array = season.record.standings.table("BSA")
	assert_eq(table.size(), 20, "Série A is not 20 clubs")
	var a := str(table[0]["club_id"])
	var b := str(table[1]["club_id"])
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'BSA';")
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id = 'BSA';")
	_seed_row(a, "BSA", 10, 6, 0, 4, 12, 12, 18)
	_seed_row(b, "BSA", 10, 5, 3, 2, 20, 8, 18)
	var rows: Array = season.record.standings.table("BSA")
	var a_pos := int(_row(rows, a).get("position", 0))
	var b_pos := int(_row(rows, b).get("position", 0))
	assert_eq(a_pos, 1, "the club with more wins should be first")
	assert_eq(b_pos, 2, "the club with the better goal difference should be second")


func test_brazil_swaps_four_up_and_four_down() -> void:
	var season = _fresh("sa_swap", BSB_SNAP)
	var top_before: Array = []
	for row in season.record.standings.table("BSA"):
		top_before.append(str(row["club_id"]))
	var bottom_before: Array = []
	for row in season.record.standings.table("BSB"):
		bottom_before.append(str(row["club_id"]))
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_true(payload.has("direct_swap"), "no direct swap was built")
	var links: Array = (payload["direct_swap"] as Dictionary).get("links", [])
	assert_eq(links.size(), 1, "Brazil built the wrong number of links")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), 4, "four clubs should go up")
	assert_eq((link["to_bottom"] as Array).size(), 4, "four clubs should go down")
	for club in (link["to_top"] as Array):
		assert_eq(LeaguePyramid.competition_of(str(club)), "BSA", "%s did not go up" % club)
		assert_false(top_before.has(str(club)), "%s was already in Série A" % club)
	for club in (link["to_bottom"] as Array):
		assert_eq(LeaguePyramid.competition_of(str(club)), "BSB", "%s did not go down" % club)
		assert_false(bottom_before.has(str(club)), "%s was already in Série B" % club)


func test_a_single_brazilian_tier_swaps_nothing() -> void:
	var season = _fresh("sa_single", BSA_SNAP)
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_false(payload.has("direct_swap"), "a lone tier still swapped")


func _seed_row(club_id: String, competition_id: String, played: int, won: int, drawn: int,
		lost: int, gf: int, ga: int, points: int) -> void:
	PLDatabase.execute(
		"INSERT INTO league_table (club_id, competition_id, season_index, played, won, drawn, "
		+ "lost, gf, ga, points) VALUES (?, ?, 0, ?, ?, ?, ?, ?, ?, ?);",
		[club_id, competition_id, played, won, drawn, lost, gf, ga, points])


func _row(rows: Array, club_id: String) -> Dictionary:
	for row in rows:
		if str((row as Dictionary)["club_id"]) == club_id:
			return row
	return {}
