extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_multi_league")
var CACHE_DIR := TestScratch.dir("cache_test_multi_league")
const SEED := 4242
const PRISTINE := "_pristine.sqlite"
const PL_ONLY := "_pl_only.sqlite"

var season: LeagueSeason = null

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestWorldCache.open("Two Leagues", "generated", "", SEED, ["PL", "LL"])
	assert_not_null(season, "the multi-league season was not created")
	var first_league := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id IN ('PL', 'LL');").get(
		"d", ""))
	assert_true(first_league != "", "the multi-league calendar has no opening day")
	LeagueSeasonAdvance.to_date(season, first_league).run_to_end()
	TestSeasonMint.snapshot(season, SAVE_DIR, PRISTINE)
	var solo := TestWorldCache.open("Old World", "generated", "", SEED + 1)
	assert_not_null(solo, "the PL-only calendar was not minted")
	FriendliesMint._clear()
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	TestSeasonMint.snapshot(solo, SAVE_DIR, PL_ONLY)
	solo.close()

func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func test_the_save_runs_both_competitions() -> void:
	assert_not_null(season, "the multi-league season was not created")
	assert_eq(season.save.competition_ids(), ["PL", "LL"], "the save lost an active competition")
	var state := season.state()
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage <> ?;",
		[TieReports.STAGE]).get("n", 0))
	assert_eq(int(state["total"]), total, "two leagues are not two full calendars")
	assert_eq((state["competitions"] as Array).size(), 2, "the state lists one competition")
	assert_eq((state["tables"] as Dictionary)["PL"].size(), 20, "the PL table is short")
	assert_eq((state["tables"] as Dictionary)["LL"].size(), 20, "the La Liga table is short")
	var per_comp := {"PL": 0, "LL": 0}
	for fx in season.record.fixtures.all():
		var cid := str(fx["competition_id"])
		per_comp[cid] = int(per_comp.get(cid, 0)) + 1
	assert_eq(int(per_comp["PL"]), 380, "the Premier League calendar is short")
	assert_eq(int(per_comp["LL"]), 380, "the La Liga calendar is short")
	var ids := {}
	for fx in season.record.fixtures.all():
		assert_false(ids.has(str(fx["id"])), "two fixtures share an id across leagues")
		ids[str(fx["id"])] = true

func test_same_day_fixtures_are_grouped_by_league() -> void:
	var plan := season.plan()
	assert_eq(plan.size(), 20, "both leagues should play on the opening day")
	var seen := ""
	var switches := 0
	for fx in plan:
		var cid := str(fx["competition_id"])
		if cid != seen:
			switches += 1
			seen = cid
	assert_eq(switches, 2, "the day is not grouped into two league blocks")

func test_unsaved_competitions_keep_one_block_per_league() -> void:
	var save := TestScratch.stray_save
	save.actives = ["PL"]
	var fixtures := LeagueFixtures.new(save)
	var rows: Array = []
	for spec in [["UCL-Q1", "12:30"], ["UECL-Q1", "12:30"], ["UCL-Q1", "15:00"],
			["UECL-Q1", "15:00"], ["UCL-Q1", "17:30"]]:
		rows.append({"id": "%s-%s" % [spec[0], spec[1]], "competition_id": spec[0],
			"kickoff": "2026-07-14", "kickoff_time": spec[1], "status": "pending"})
	var ordered := fixtures._in_save_order(rows)
	var comps: Array = []
	for fx in ordered:
		var cid := str(fx["competition_id"])
		if comps.is_empty() or comps[-1] != cid:
			comps.append(cid)
	assert_eq(comps, ["UCL-Q1", "UECL-Q1"],
		"an interleaved kick-off reopens a league's block mid-day")
	var heads: Array = []
	for item in LeaguePlanSheet.layout(ordered, {}, 0.0, 800.0, 0.0):
		if str(item["kind"]) == "league_head":
			heads.append(str(item["competition"]))
	assert_eq(heads, ["UCL-Q1", "UECL-Q1"], "the day heads one league twice")

func test_the_roundup_groups_by_league() -> void:
	var reports: Array = []
	for fx in season.plan():
		reports.append({"fixture": fx, "events": []})
	var items: Array = LeagueReportSheet.new().layout(Vector2(1000.0, 1400.0), {"roundup": reports})
	var heads: Array = []
	for item in items:
		if str(item.get("kind", "")) == "league_head":
			heads.append(item)
	assert_eq(heads.size(), 2, "a mixed roundup should head each league once")
	assert_eq(str(heads[0]["competition"]), "PL", "the roundup lost the first league's head")
	assert_eq(str(heads[1]["competition"]), "LL", "the roundup lost the second league's head")
	var single: Array = LeagueReportSheet.new().layout(Vector2(1000.0, 800.0),
		{"roundup": [{"fixture": season.plan()[0], "events": []}]})
	var single_heads := 0
	for item in single:
		if str(item.get("kind", "")) == "league_head":
			single_heads += 1
	assert_eq(single_heads, 0, "a one-league roundup does not need a head")

func test_a_mixed_roundup_offers_league_chips() -> void:
	var reports := _day_reports()
	assert_gt(reports.size(), 1, "the opening day has no fixtures")
	var items: Array = LeagueReportSheet.new().layout(Vector2(1000.0, 1400.0),
		{"roundup": reports})
	var chips := _choice_chips(items)
	assert_true(chips.has("resultleague:"), "a mixed roundup has no ALL chip")
	assert_true(chips.has("resultleague:PL"), "a mixed roundup has no PL chip")
	assert_true(chips.has("resultleague:LL"), "a mixed roundup has no LL chip")
	assert_true(bool(chips["resultleague:"]["selected"]), "a fresh roundup did not select ALL")
	assert_false(bool(chips["resultleague:PL"]["selected"]),
		"a fresh roundup pre-selected a league")
	assert_true(bool(chips["resultleague:PL"].get("pinned", false)),
		"a league chip scrolls away with the list")
	for vp in [Vector2(1000.0, 1400.0), Vector2(913.0, 411.0)]:
		var touch_items: Array = LeagueReportSheet.new().layout(vp,
			{"roundup": reports, "touch": true})
		for chip in _choice_chips(touch_items).values():
			var rect: Rect2 = chip["rect"]
			assert_gte(rect.size.y, UiTokens.TAP_H,
				"a result chip is too short for a thumb at %s" % vp)
			assert_lte(rect.end.x, vp.x - 20.0, "a result chip runs off the sheet at %s" % vp)

func test_a_league_chip_cuts_the_roundup() -> void:
	var reports := _day_reports()
	var full: Array = _result_rows(LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports}))
	assert_gt(full.size(), 1, "the opening day laid out no result rows")
	var ll: Array = _result_rows(LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports, "filters": {"league": "LL"}}))
	assert_eq(ll.size(), full.size() / 2, "the LL chip kept the wrong number of results")
	for row in ll:
		assert_eq(str((row["report"]["fixture"] as Dictionary)["competition_id"]), "LL",
			"the LL chip kept another league's result")
	var restored: Array = _result_rows(LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports, "filters": {"league": ""}}))
	assert_eq(restored.size(), full.size(), "ALL did not restore the whole day")

func test_a_single_league_day_hides_the_competition_chips() -> void:
	var one: Array = [{"fixture": season.plan()[0], "events": []}]
	for filters in [{}, {"league": "PL"}]:
		var items: Array = LeagueReportSheet.new().layout(Vector2(1000.0, 800.0),
			{"roundup": one, "filters": filters})
		assert_true(_choice_chips(items).is_empty(),
			"a one-league day drew a competition chip")

func test_the_interest_filter_keeps_only_followed_clubs() -> void:
	var reports := _day_reports()
	var club := ""
	for report in reports:
		var fx: Dictionary = report["fixture"]
		if str(fx["competition_id"]) == "LL":
			club = str(fx["home_club_id"])
			break
	assert_true(club != "", "the opening day has no La Liga fixture")
	var marks := [club]
	var bare: Array = LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports})
	assert_false(_choice_chips(bare).has("resultinterest"),
		"the day showed an interest filter for an empty shortlist")
	var chips := _choice_chips(LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports, "interests": marks}))
	assert_true(chips.has("resultinterest"), "a followed club raised no interest chip")
	assert_false(bool(chips["resultinterest"]["selected"]), "the interest filter started on")
	var kept: Array = _result_rows(LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports, "interests": marks, "filters": {"interest": true}}))
	assert_eq(kept.size(), 1, "the interest filter kept more than the followed match")
	var followed: Dictionary = kept[0]["report"]["fixture"]
	assert_true(str(followed["home_club_id"]) == club or str(followed["away_club_id"]) == club,
		"the interest filter kept a match with no followed club")
	var combined: Array = _result_rows(LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports, "interests": marks,
			"filters": {"league": "LL", "interest": true}}))
	assert_eq(combined.size(), 1, "the league and interest filters did not combine")
	var blocked: Array = LeagueReportSheet.new().layout(Vector2(1000.0, 4000.0),
		{"roundup": reports, "interests": marks,
			"filters": {"league": "PL", "interest": true}})
	assert_true(_result_rows(blocked).is_empty(), "a combined filter kept an unfollowed league")
	var notes := 0
	for item in blocked:
		if str(item.get("kind", "")) == "note":
			notes += 1
	assert_eq(notes, 1, "an empty filtered roundup said nothing")

func test_the_screen_presses_the_chips_into_a_short_list() -> void:
	var world := TestSeasonMint.restore(SAVE_DIR, "Chip World", PRISTINE, LeagueSeason.active)
	assert_not_null(world, "the chip world was not restored")
	var chip_screen := LeagueScreen.new()
	add_child(chip_screen)
	chip_screen.season = world
	chip_screen.mode = LeagueScreen.MODE_HUB
	chip_screen.visible = true
	chip_screen.refresh()
	chip_screen.click("continue")
	await _doors_clear(chip_screen)
	assert_eq(chip_screen.mode, LeagueScreen.MODE_REPORT,
		"a mixed day did not open its roundup")
	var ids := {}
	for item in chip_screen.buttons:
		ids[str(item["id"])] = true
	assert_true(ids.has("resultleague:PL") and ids.has("resultleague:LL"),
		"the live roundup drew no league chips")
	var full: Array = _match_rows(chip_screen.buttons)
	assert_gt(full.size(), 1, "the live roundup laid out no rows")
	chip_screen.click("resultleague:LL")
	assert_eq(str(chip_screen.state.report_filter["league"]), "LL", "the LL chip was not recorded")
	var ll: Array = _match_rows(chip_screen.buttons)
	assert_eq(ll.size(), full.size() / 2, "the LL chip did not halve the day")
	for fx in ll:
		assert_eq(str(fx["competition_id"]), "LL", "the live roundup kept a PL row")
	chip_screen.click("resultleague:LL")
	assert_eq(str(chip_screen.state.report_filter["league"]), "", "the LL chip did not toggle back")
	assert_eq(_match_rows(chip_screen.buttons).size(), full.size(),
		"ALL did not restore the live day")

	var club := str((chip_screen.state.roundup[0]["fixture"] as Dictionary)["home_club_id"])
	assert_true(world.set_interest(club, true), "the shortlist refused a club")
	chip_screen.refresh()
	chip_screen.click("resultinterest")
	assert_eq(_match_rows(chip_screen.buttons).size(), 1,
		"the live interest filter kept more than one match")
	assert_true(world.set_interest(club, false), "the shortlist kept a club")
	chip_screen.refresh()
	chip_screen.click("continue")
	await _doors_clear(chip_screen)
	var guard := 0
	while chip_screen.mode != LeagueScreen.MODE_REPORT and guard < 60:
		chip_screen.click("continue")
		await _doors_clear(chip_screen)
		guard += 1
	assert_eq(chip_screen.mode, LeagueScreen.MODE_REPORT,
		"Continue did not settle a new day")
	assert_eq(str(chip_screen.state.report_filter["league"]), "",
		"the new day kept the old league filter")
	assert_false(bool(chip_screen.state.report_filter["interest"]),
		"the new day kept the old interest filter")
	chip_screen.queue_free()
	world.close()

func _day_reports() -> Array:
	var reports: Array = []
	for fx in season.plan():
		reports.append({"fixture": fx, "events": []})
	return reports

func _choice_chips(items: Array) -> Dictionary:
	var chips := {}
	for item in items:
		if str(item.get("kind", "")) == "choice":
			chips[str(item["id"])] = item
	return chips

func _result_rows(items: Array) -> Array:
	var rows: Array = []
	for item in items:
		if str(item.get("kind", "")) == "result":
			rows.append(item)
	return rows

func _match_rows(items: Array) -> Array:
	var rows: Array = []
	for item in items:
		if str(item.get("kind", "")) == "result" \
				and str(item.get("id", "")).begins_with("match:"):
			rows.append(item["report"]["fixture"])
	return rows

func _doors_clear(host: LeagueScreen) -> void:
	for i in range(4):
		await get_tree().process_frame
		if not host.busy:
			return
	LeagueBusy.run_to_end(host)
	await get_tree().process_frame

func test_continue_sims_every_league_on_the_shared_clock() -> void:
	var before := season.state()
	var result := season.advance()
	assert_eq((result["played"] as Array).size(), 20, "Continue did not sim both leagues")
	assert_eq((result["pending"] as Array).size(), 0, "a mixed day left a match waiting")
	assert_false(bool(result["complete"]), "the season finished in August")
	var after := season.state()
	assert_eq(int(after["played"]), int(before["played"]) + 20, "the ledger lost a league's day")
	assert_true(str(after["date"]) > str(before["date"]), "the shared clock did not move")
	for cid in ["PL", "LL"]:
		var points := 0
		for row in (after["tables"] as Dictionary)[cid]:
			assert_eq(int(row["played"]), 1, "%s did not count its first gameweek" % row["club_id"])
			points += int(row["points"])
		assert_gte(points, 20, "%s paid no points" % cid)

func test_leaders_are_competition_correct() -> void:
	for cid in ["PL", "LL"]:
		var rows: Array = season.record.report.top_scorers(5, str(cid))
		assert_gte(rows.size(), 1, "%s has no scorer" % cid)
		var leaders: Array = PLRepositorySeason.shared().sim_leaders(5, str(cid))
		assert_gte(leaders.size(), 1, "%s has no leader chart" % cid)
		for row in leaders:
			assert_eq(str(row["competition_id"]), str(cid), "the leader chart mixed competitions")

func test_the_summary_waits_for_every_active_league() -> void:


	var slug := str(season.save.slug)
	assert_true(season.summary().is_empty(), "an unfinished multi-league season had a podium")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0;")
	season.record.standings.recompute()
	assert_eq(season.record.fixtures.unplayed(), 0, "the completion gate is not on every league")
	var summary := season.summary()
	assert_false(summary.is_empty(), "a finished multi-league season has no summary")
	var sections: Array = summary.get("competitions", [])
	assert_eq(sections.size(), 2, "the podium is not one section per league")
	assert_eq(str(sections[0]["id"]), "PL", "the podium lost the league order")
	assert_eq(str(sections[1]["id"]), "LL", "the podium lost the league order")
	assert_eq((sections[1]["table"] as Array).size(), 20, "a podium section has no table")

	assert_true(str(slug) != "", "the save has no slug")

func test_the_boot_orders_and_closes_competitions() -> void:


	assert_eq(LeagueSeasonBoot.known_competitions(["LL", "PL"]), ["PL", "LL"],
		"the boot lost the published fixture order")
	assert_eq(LeagueSeasonBoot.known_competitions(["CH"]), ["PL", "CH"],
		"the boot did not close a lower tier over its chain")
	assert_eq(LeagueSeasonBoot.known_competitions([]), ["PL"],
		"an empty pick did not fall back to a known competition")

func test_the_picker_scopes_its_clubs_and_count_to_a_single_league_save() -> void:
	var single := TestSeasonMint.restore(SAVE_DIR, "Old World", PL_ONLY, LeagueSeason.active)
	assert_not_null(single, "the PL-only save was not restored for the picker")
	var picker = load("res://scripts/ui/team_select.gd").new()
	picker.setup("ENG-MUN1", "ENG-MCI1")
	assert_eq(picker.ids.size(), 20,
		"the picker kept other competitions' clubs in a PL-only save: %d" % picker.ids.size())
	assert_eq(picker.header_line(), "20 CLUBS · 1 COMPETITION",
		"the single-league picker header read: %s" % picker.header_line())
	picker.free()
	single.close()


func test_a_pl_only_save_still_opens_as_pl_active() -> void:
	var single := TestSeasonMint.restore(SAVE_DIR, "Old World", PL_ONLY, LeagueSeason.active)
	assert_not_null(single, "the PL-only save was not restored")
	assert_eq(single.save.competition_ids(), ["PL"], "a default save is not PL-only")
	assert_eq(single.record.fixtures.all(-1).size(), 380, "a PL-only save is not one calendar")
	var slug := str(single.save.slug)
	single.close()
	var reopened := LeagueSeason.open(slug)
	assert_not_null(reopened, "the PL-only save did not reopen")
	assert_eq(reopened.save.competition_ids(), ["PL"], "an old save opened with the wrong actives")
	assert_eq(PLRepositorySeason.shared().table("LL").size(), 0, "a PL-only save exposes La Liga")
	reopened.close()

func test_the_per_competition_rules_are_templates() -> void:
	var pl := LeagueRulesTemplates.template("PL")
	var ll := LeagueRulesTemplates.template("LL")
	assert_eq(int(pl["matchdays"]), 38, "the PL template lost its rounds")
	assert_eq(int(ll["relegation_places"]), 3, "La Liga lost its drop")
	assert_eq(int(ll["ucl_places"]), 4, "La Liga lost its European places")
	assert_ne(int(pl["midweek_matchdays"]), int(ll["midweek_matchdays"]),
		"the two competitions share one calendar template")

func test_a_pre_multi_save_is_migrated_on_open() -> void:
	var season := TestSeasonMint.restore(SAVE_DIR, "Legacy World", PL_ONLY, LeagueSeason.active)
	assert_not_null(season, "the legacy save was not restored")
	var save: LeagueSave = season.save
	var slug := str(save.slug)


	PLDatabase.execute("DROP TABLE save_competition;")
	PLDatabase.execute("DELETE FROM save_meta WHERE key = 'competitions';")
	PLDatabase.execute("DROP INDEX IF EXISTS league_fixture_comp_idx;")
	PLDatabase.execute("ALTER TABLE league_fixture DROP COLUMN competition_id;")
	PLDatabase.execute("ALTER TABLE league_player_stat RENAME TO league_player_stat_legacy;")
	PLDatabase.execute(
		"CREATE TABLE league_player_stat (player_id TEXT PRIMARY KEY, club_id TEXT NOT NULL, "
		+ "apps INTEGER NOT NULL DEFAULT 0, goals INTEGER NOT NULL DEFAULT 0, "
		+ "assists INTEGER NOT NULL DEFAULT 0, yellow INTEGER NOT NULL DEFAULT 0, "
		+ "red INTEGER NOT NULL DEFAULT 0);")
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, club_id, apps, goals, assists, yellow, red) "
		+ "SELECT player_id, club_id, apps, goals, assists, yellow, red "
		+ "FROM league_player_stat_legacy;")
	PLDatabase.execute("DROP TABLE league_player_stat_legacy;")
	PLDatabase.execute("ALTER TABLE league_table RENAME TO league_table_two;")
	PLDatabase.execute(
		"CREATE TABLE league_table (club_id TEXT PRIMARY KEY, "
		+ "played INTEGER NOT NULL DEFAULT 0, won INTEGER NOT NULL DEFAULT 0, "
		+ "drawn INTEGER NOT NULL DEFAULT 0, lost INTEGER NOT NULL DEFAULT 0, "
		+ "gf INTEGER NOT NULL DEFAULT 0, ga INTEGER NOT NULL DEFAULT 0, "
		+ "points INTEGER NOT NULL DEFAULT 0);")
	PLDatabase.execute(
		"INSERT INTO league_table (club_id, played, won, drawn, lost, gf, ga, points) "
		+ "SELECT club_id, played, won, drawn, lost, gf, ga, points FROM league_table_two;")
	PLDatabase.execute("DROP TABLE league_table_two;")
	season.close()
	var reopened := LeagueSave.open(slug)
	assert_not_null(reopened, "the legacy save did not open")
	assert_eq(reopened.competition_ids(), ["PL"], "the legacy save did not open as PL-active")
	var rows := PLDatabase.rows(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'PL';")
	assert_eq(int(rows[0]["n"]), 380, "the migration did not stamp the legacy fixtures")
	assert_false(PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'save_competition';").is_empty(),
		"the migration did not recreate the active-competition table")
	reopened.close()

func test_bound_meta_and_doors_read_the_save_only() -> void:
	var current := TestSeasonMint.restore(SAVE_DIR, "Bound Doors", PL_ONLY, LeagueSeason.active)
	assert_not_null(current, "the bound save was not restored")
	var repo := PLRepository.shared()
	var meta := repo.meta()
	for key in ["season_label", "current_date", "season_index", "name", "seed", "created_at"]:
		assert_true(meta.has(key), "the bound meta door lost %s" % key)
	for key in ["snapshot_date", "source", "ratings_source"]:
		assert_false(meta.has(key), "the bound meta door exposed %s" % key)
	assert_eq(repo.table("PL").size(), 20, "the bound table door lost the live league")
	assert_eq(repo.table("LL"), [], "the bound table door fell back to table_row")
	assert_eq(repo.leaders(6, "goals", "LL"), [],
		"the bound leaders door fell back to season_stat")
	assert_eq(repo.fixtures("", 8, "LL"), [], "the bound fixtures door fell back to fixture")
	assert_eq(repo.upcoming("", 6, "LL"), [], "the bound upcoming door fell back to fixture")
	var ll_club := str(repo.club_ids("LL")[0])
	assert_true((repo.club(ll_club)["table"] as Dictionary).is_empty(),
		"the bound club door fell back to table_row")
	var bulk := repo.clubs_by_ids([ll_club])
	assert_true(((bulk[ll_club] as Dictionary)["table"] as Dictionary).is_empty(),
		"the bound bulk club door fell back to table_row")
	assert_true(PositionRace.series(ll_club).is_empty(),
		"the bound position race fell back to fixture")
	current.close()


func test_simulated_valuation_form_moves_only_after_sim_appearances() -> void:
	var current := TestSeasonMint.restore(SAVE_DIR, "Valuation Doors", PL_ONLY, LeagueSeason.active)
	assert_not_null(current, "the valuation save was not restored")
	var save := current.save
	var repo := PLRepository.shared()
	var club_id := "ENG-MUN1"
	var player_id := str(repo.squad(club_id)[0]["id"])
	var before_player := repo.player(player_id)
	assert_true((before_player["season"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world season line")
	assert_true((before_player["career"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world career line")
	var pos := str(before_player["pos"])
	assert_eq(MarketValuation.form_mult(before_player["season"], pos), 1.0,
		"a player with no simulated appearances has a moved form multiplier")
	assert_ne(MarketValuation.form_mult({"apps": 4, "goals": 8, "assists": 4}, pos), 1.0,
		"the form multiplier ignored the apps key")
	var contract := {"end_date": "2027-06-30"}
	var day := "2026-08-15"
	var worth_before := MarketValuation.value(before_player, contract, day)
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 0, 4, 8, 4, 1, 0);",
		[player_id, club_id])
	repo.invalidate()
	var after_player := repo.player(player_id)
	var line: Dictionary = after_player["season"]
	assert_eq(int(line.get("matches", -1)), 4, "the season line lost its matches")
	assert_eq(int(line.get("apps", -1)), 4, "the season line lost its apps")
	assert_eq(int(line.get("goals", -1)), 8, "the season line lost its goals")
	assert_eq(int(line.get("yellow", -1)), 1, "the season line lost its cards")
	assert_eq(str(line.get("season_label", "")), save.season_label(),
		"the season line lost its label")
	assert_eq(int((after_player["career"] as Dictionary).get("matches", -1)), 4,
		"the career line lost the live season")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red) "
		+ "VALUES (0, ?, 'Archived', 'PL', ?, 2, 1, 0, 0, 0);", [player_id, club_id])
	repo.invalidate()
	var archived := repo.player(player_id)
	assert_eq(int((archived["career"] as Dictionary).get("matches", -1)), 6,
		"the career line did not add the archived season")
	assert_eq(int((archived["season"] as Dictionary).get("matches", -1)), 4,
		"the season line picked up an archived row")
	var worth_after := MarketValuation.value(archived, contract, day)
	assert_gt(worth_after, worth_before, "simulated form did not move the player's value")
	assert_ne(MarketValuation.form_mult(archived["season"], pos), 1.0,
		"simulated form left the multiplier neutral")
	current.close()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)

func test_the_picker_filters_by_league_and_mixes_sides() -> void:
	var picker = load("res://scripts/ui/team_select.gd").new()
	picker.set_league("LL")
	assert_eq(picker.ids.size(), 20, "the La Liga filter is not one league")
	for id in picker.ids:
		assert_eq(str(PLRepositoryCatalogue.shared().club(str(id))["competition_id"]), "LL",
			"%s is not a La Liga club" % id)
	picker.set_league("")
	assert_eq(picker.ids.size(), 1384, "the ALL filter is not every competition")
	picker.set_league("BL")
	assert_eq(picker.ids.size(), 18, "the Bundesliga filter is not one league")
	picker.set_league("BL2")
	assert_eq(picker.ids.size(), 18, "the 2. Bundesliga filter is not one league")
	for id in picker.ids:
		assert_eq(str(PLRepositoryCatalogue.shared().club(str(id))["competition_id"]), "BL2",
			"%s is not a 2. Bundesliga club" % id)
	picker.set_league("")
	picker.setup("ENG-ARS1", "ESP-BAR1")
	assert_eq(picker.home_id(), "ENG-ARS1", "the home pick was lost")
	assert_eq(picker.away_id(), "ESP-BAR1", "a cross-league away pick was refused")
	var seen: Array = []
	picker.confirmed.connect(func(home, away): seen.append([home, away]))
	picker.confirm()
	assert_eq(seen.size(), 1, "the cross-league fixture did not confirm")
	assert_eq(str(seen[0][0]), "ENG-ARS1", "the confirmed home side changed")
	assert_eq(str(seen[0][1]), "ESP-BAR1", "the confirmed away side changed")

func test_the_picker_offers_the_german_tiers() -> void:
	var picker = load("res://scripts/ui/team_select.gd").new()
	for pair in [["BL", 18], ["BL2", 18]]:
		picker.set_league(str(pair[0]))
		assert_eq(picker.ids.size(), int(pair[1]), "%s filter is not one league" % pair[0])
		for id in picker.ids:
			assert_eq(str(PLRepositoryCatalogue.shared().club(str(id))["competition_id"]), str(pair[0]),
				"%s is not a %s club" % [id, pair[0]])


	assert_eq(LeagueCompetitionLabels.competition_chip_label({"id": "BL", "short_name": "BUNDESLIGA"}, 150.0),
		"BUNDESLIGA", "a wide chip lost its name")
	assert_eq(LeagueCompetitionLabels.competition_chip_label({"id": "BL", "short_name": "BUNDESLIGA"}, 66.0),
		"BL", "a narrow chip did not fall back to its code")
	assert_eq(LeagueCompetitionLabels.competition_chip_label({"id": "BL2", "short_name": "2. BUNDESLIGA"}, 66.0),
		"2.BL", "the second tier's narrow chip is not its code")
	assert_eq(LeagueCompetitionLabels.competition_chip_label({"id": "", "short_name": "ALL"}, 66.0), "ALL",
		"the ALL chip was shortened")
	assert_eq(LeagueCompetitionLabels.competition_chip_label({"id": "PL", "short_name": "PREMIER LEAGUE"}, 66.0),
		"PL", "the Premier League chip is not its code")
	assert_eq(LeagueCompetitionLabels.competition_chip_label({"id": "LL", "short_name": "LA LIGA"}, 66.0),
		"LL", "the La Liga chip is not its code")
	assert_eq(LeagueCompetitionLabels.competition_chip_label({"id": "XX", "short_name": "SOMEWHERE"}, 66.0),
		"SOMEW", "an unknown competition chip was not clipped")
	picker.set_league("")

func test_a_cross_league_german_friendly_names_both_tiers() -> void:
	var mixed := PreMatchModel.build("GER-FCB1", "ENG-ARS1", {}, null)
	assert_eq(str(mixed["caption"]), "FRIENDLY · BUNDESLIGA v PREMIER LEAGUE",
		"a Bundesliga v Premier League friendly has no mixed caption")
	var tiers := PreMatchModel.build("GER-DOR1", "GER-BSC1", {}, null)
	assert_eq(str(tiers["caption"]), "FRIENDLY · BUNDESLIGA v 2. BUNDESLIGA",
		"a cross-tier German friendly has no mixed caption")
	var same := PreMatchModel.build("GER-FCB1", "GER-DOR1", {}, null)
	assert_eq(str(same["caption"]), MatchBilling.FRIENDLY_CAPTION,
		"a same-league German friendly borrowed a league's round")

func test_a_cross_league_friendly_says_so() -> void:
	var mixed := PreMatchModel.build("ENG-ARS1", "ESP-BAR1", {}, null)
	assert_eq(str(mixed["caption"]), "FRIENDLY · PREMIER LEAGUE v LA LIGA",
		"a cross-league friendly has no mixed caption")
	var same := PreMatchModel.build("ENG-ARS1", "ENG-MUN1", {}, null)
	assert_eq(str(same["caption"]), MatchBilling.FRIENDLY_CAPTION,
		"a same-league friendly borrowed a league's round")

func test_the_hub_groups_a_mixed_day() -> void:
	var sheet := LeagueSheet.new()
	var plan := [
		{"id": "p1", "competition_id": "PL", "matchday": 3, "kickoff": "2026-08-29",
			"home_name": "Arsenal", "away_name": "Chelsea", "home_club_id": "ENG-ARS1",
			"away_club_id": "ENG-CHE1", "status": "pending", "watched": 0},
		{"id": "l1", "competition_id": "LL", "matchday": 3, "kickoff": "2026-08-29",
			"home_name": "Barcelona", "away_name": "Sevilla", "home_club_id": "ESP-BAR1",
			"away_club_id": "ESP-SEV1", "status": "pending", "watched": 0},
	]
	var items: Array = sheet.hub_layout(Vector2(1280, 720), {
		"plan": plan, "interests": [], "can_suggest": false,
		"competitions": [{"id": "PL", "short": "PREMIER LEAGUE", "matchday": 3},
			{"id": "LL", "short": "LA LIGA", "matchday": 3}],
		"played": 0, "total": 760,
	})
	var heads: Array = []
	for item in items:
		if str(item["kind"]) == "league_head":
			heads.append(str(item["competition"]))
	assert_eq(heads, ["PL", "LL"], "a mixed day is not grouped by league")
	assert_eq(items.filter(func(i): return str(i["kind"]) == "table_row").size(), 0,
		"the hub still lays out a side table")

func test_the_tables_sheet_tabs_per_league() -> void:
	var table := LeagueTableView.new()
	var rows_pl: Array = []
	var rows_ll: Array = []
	for i in range(20):
		rows_pl.append({"club_id": "PL-%d" % i, "club_abbr": "P%d" % i, "position": i + 1,
			"played": 1, "won": 1, "drawn": 0, "lost": 0, "gf": 2, "ga": 0, "points": 3})
		rows_ll.append({"club_id": "LL-%d" % i, "club_abbr": "L%d" % i, "position": i + 1,
			"played": 1, "won": 1, "drawn": 0, "lost": 0, "gf": 1, "ga": 0, "points": 3})
	var view := {"table": rows_pl, "rules": {}, "interests": [],
		"competitions": [{"id": "PL", "short": "PREMIER LEAGUE"}, {"id": "LL", "short": "LA LIGA"}]}
	var items: Array = table.layout(Vector2(1280, 720), view)
	var tabs: Array = []
	for item in items:
		if str(item["kind"]) == "choice":
			tabs.append(str(item["id"]))
	assert_eq(tabs, ["tbl:league:PL", "tbl:league:LL"], "the table has no league tabs")
	assert_true(table.press("tbl:league:LL", null), "the La Liga tab took no press")
	assert_eq(table.league_tab, "LL", "the table stayed on the first league")
	assert_false(table.press("tbl:league:LL", null), "a repeated tab press repainted")

func test_stats_filters_reports_and_leaders() -> void:
	var extra := LeagueStatsSheet.new()
	var view := {
		"filters": {"league": "LL", "month": "", "team": "BAR", "stat": "assists"},
		"competitions": [{"id": "PL", "short": "PREMIER LEAGUE"}, {"id": "LL", "short": "LA LIGA"}],
		"reports": [], "leaders": [{"name": "L. Yamal", "abbr": "BAR", "competition_id": "LL",
			"goals": 3, "assists": 7, "stat_value": 7}],
		"complete": false,
	}
	var items: Array = extra.layout(Vector2(1280, 720), view)
	var ids: Array = []
	for item in items:
		ids.append(str(item["id"]))
	assert_has(ids, "statsleague:LL", "the league filter has no selected league")
	assert_has(ids, "statsstat:assists", "the leader stat door is missing")
	assert_has(ids, "statsteam", "the team filter field is missing")
	var leaders := 0
	for item in items:
		if str(item["kind"]) == "leader":
			leaders += 1
			assert_eq(int((item["row"] as Dictionary)["stat_value"]), 7,
				"the assists chart printed another stat")
	assert_eq(leaders, 1, "the leader chart row is missing")


func test_the_picker_legend_names_every_league_key() -> void:
	var rows := LeagueCompetitionLabels.competition_rows()
	assert_eq(rows.size(), 1 + ActiveCompetitions.active().size(), "the chip list lost a league")
	assert_eq(str(rows[0]["short_name"]), "ALL", "the first chip is not ALL")
	var legend := LeagueCompetitionLabels.picker_league_keys(rows)
	assert_true(legend.begins_with("1  ALL"), "key 1 is not named as ALL: %s" % legend)
	var parts := legend.split("   ·   ")
	assert_eq(parts.size(), mini(rows.size(), LeagueCompetitionLabels.PICKER_KEY_CHIPS),
		"the legend does not name one key per chip: %s" % legend)
	for i in range(parts.size()):
		var short: String = str(rows[i]["short_name"])
		var ordinal: String = "%d  %s" % [i + 1, short]
		var expected: String = ordinal
		if i >= 9:
			expected = "⇧%d  %s" % [i - 8, short]
		assert_eq(str(parts[i]), expected, "chip %d is not advertised as %s" % [i + 1, expected])
		assert_eq(str(parts[i]).length(), ordinal.length(),
			"the shift key made the footer longer at chip %d" % (i + 1))
	assert_false(legend.contains("/"), "the legend still prints a bare key range: %s" % legend)
	assert_eq(LeagueCompetitionLabels.picker_league_keys([{"id": "", "short_name": "ALL"}]), "",
		"a sheet with no league chips advertised keys")
	assert_false(LeagueCompetitionLabels.league_key_row(KEY_1, rows).is_empty(),
		"key 1 names no chip")
	assert_eq(str(LeagueCompetitionLabels.league_key_row(KEY_1, rows)["id"]), "", "key 1 is not ALL")
	assert_true(LeagueCompetitionLabels.league_key_row(KEY_1, []).is_empty(),
		"a key with no chips still named one")
	assert_true(LeagueCompetitionLabels.league_key_row(KEY_1 + 2, rows.slice(0, 2)).is_empty(),
		"a key past the last chip named one")
	assert_true(LeagueCompetitionLabels.league_key_row(KEY_0, rows).is_empty(), "key 0 named a chip")
	var picker = load("res://scripts/ui/team_select.gd").new()
	assert_true(picker.key(KEY_1), "key 1 is not taken")
	assert_eq(picker.league_filter, "", "key 1 did not select ALL")
	for i in range(1, mini(rows.size(), 9)):
		assert_true(picker.key(KEY_1 + i), "key %d is not taken" % (i + 1))
		assert_eq(picker.league_filter, str(rows[i]["id"]), "key %d selects the wrong chip" % (i + 1))
	picker.free()


func chip_rows(n: int) -> Array:
	var out: Array = []
	for i in range(n):
		out.append({"id": "X%d" % i, "short_name": "X%d" % i, "name": "Chip %d" % i})
	return out


func test_every_advertised_chip_key_is_accepted() -> void:
	var rows := chip_rows(LeagueCompetitionLabels.PICKER_KEY_CHIPS + 2)
	var parts := LeagueCompetitionLabels.picker_league_keys(rows).split("   ·   ")
	for part in parts:
		var bits := str(part).split("  ", false, 1)
		assert_eq(bits.size(), 2, "a footer entry names no chip: %s" % part)
		var key_name: String = str(bits[0])
		var shift := key_name.begins_with("⇧")
		var digits: String = key_name
		if shift:
			digits = key_name.substr(1)
		var row := LeagueCompetitionLabels.league_key_row(KEY_1 + int(digits) - 1, rows, shift)
		assert_false(row.is_empty(), "the footer advertises %s and the sheet refuses it" % key_name)
		assert_eq(str(row["short_name"]), str(bits[1]), "%s selects the wrong chip" % key_name)
	var picker = load("res://scripts/ui/team_select.gd").new()
	for part in LeagueCompetitionLabels.picker_league_keys(LeagueCompetitionLabels.competition_rows()).split("   ·   "):
		var bits := str(part).split("  ", false, 1)
		var key_name: String = str(bits[0])
		var shift := key_name.begins_with("⇧")
		var digits: String = key_name
		if shift:
			digits = key_name.substr(1)
		assert_true(picker.key(KEY_1 + int(digits) - 1, shift),
			"the footer advertises %s and the picker refuses it" % key_name)
	picker.free()


func test_chips_past_the_last_key_are_click_only() -> void:
	var rows := chip_rows(LeagueCompetitionLabels.PICKER_KEY_CHIPS + 2)
	var parts := LeagueCompetitionLabels.picker_league_keys(rows).split("   ·   ")
	assert_eq(parts.size(), LeagueCompetitionLabels.PICKER_KEY_CHIPS,
		"the footer named a key the picker has no room for")
	assert_eq(str(parts[9]), "⇧1  X9", "the tenth chip does not wear shift 1")
	assert_eq(str(parts[LeagueCompetitionLabels.PICKER_KEY_CHIPS - 1]), "⇧9  X17",
		"the last keyed chip is not shift 9")
	assert_eq(str(LeagueCompetitionLabels.league_key_row(KEY_1, rows, true)["id"]), "X9",
		"shift 1 does not reach the tenth chip")
	assert_eq(str(LeagueCompetitionLabels.league_key_row(KEY_9, rows, true)["id"]), "X17",
		"shift 9 does not reach the eighteenth chip")
	assert_true(LeagueCompetitionLabels.league_key_row(KEY_0, rows, true).is_empty(),
		"shift 0 named a chip")
	assert_false(LeagueCompetitionLabels.picker_league_keys(rows).contains("X18"),
		"the footer named a chip past the last key")

func test_the_podium_frames_one_block_per_league() -> void:
	var book := LeagueBook.new()
	var one := {"champion": {"club": "A", "points": 1}, "runner_up": {"club": "B", "points": 0},
		"europe": [], "relegated": []}
	var summary := {"competitions": [one, one], "champion": one["champion"],
		"runner_up": one["runner_up"], "europe": [], "relegated": []}
	var two_h: float = book.frame_height({"summary": summary})
	var one_h: float = book.frame_height({"summary": one})
	assert_gt(two_h, one_h * 1.8, "the podium did not make room for a second league")
	assert_eq(LeagueBook._podium_sections(summary).size(), 2, "the podium lost a league block")

func test_the_podium_makes_room_for_the_promoting_tier_and_the_tie() -> void:
	var book := LeagueBook.new()
	var second := {"champion": {"club": "A", "points": 1}, "runner_up": {"club": "B", "points": 0},
		"europe": [], "relegated": [{"club": "C"}], "table": [],
		"rules": {"promotion_places": 2, "promotion_playoff_places": 1}}
	var plain := {"champion": {"club": "A", "points": 1}, "runner_up": {"club": "B", "points": 0},
		"europe": [], "relegated": [{"club": "C"}], "table": [], "rules": {}}
	var with_up: float = book.frame_height({"summary": second})
	var without: float = book.frame_height({"summary": plain})
	assert_gt(with_up, without, "a promoting tier painted without room")
	var tied := {"competitions": [plain, second], "relegation": {"text": "A 2 – 1 B"}}
	var untied := {"competitions": [plain, second]}
	assert_gt(book.frame_height({"summary": tied}), book.frame_height({"summary": untied}),
		"the Relegation block painted without room")

func test_the_stats_doors_write_their_filter() -> void:
	var screen := FakeStats.new()
	screen.state.stats_filter = {"league": "", "month": "", "team": "", "stat": "goals"}
	assert_true(LeagueStatsActions.press(screen, "statsleague:LL"), "the league door was not handled")
	assert_eq(str(screen.state.stats_filter["league"]), "LL", "the league filter did not change")
	assert_true(LeagueStatsActions.press(screen, "statsstat:assists"), "the stat door was not handled")
	assert_eq(str(screen.state.stats_filter["stat"]), "assists", "the leader stat did not change")
	assert_true(LeagueStatsActions.press(screen, "statsteam"), "the team field press was not handled")
	assert_false(LeagueStatsActions.press(screen, "back"), "a foreign door was swallowed")
	assert_eq(screen.refreshes, 3, "a filter door did not repaint")


	assert_true(LeagueStatsActions.press(screen, "statsmonth:1"), "the month door was not handled")
	assert_eq(str(screen.state.stats_filter["month"]), "", "a month was invented with no season")

func test_the_month_door_steps_from_the_clock() -> void:
	assert_not_null(season, "the shared season was not created")
	assert_true(season.save.ensure_open(), "the shared season save did not open")
	var screen := FakeStats.new()
	screen.season = season
	screen.state.stats_filter = {"league": "", "month": "", "team": "", "stat": "goals"}
	assert_true(LeagueStatsActions.press(screen, "statsmonth:1"), "the month door was not handled")
	var date := str(season.state().get("date", ""))
	var base := date.substr(0, 7)
	assert_eq(str(screen.state.stats_filter["month"]), LeagueMonth.shift(base, 1),
		"the month door did not step once from the clock")

func test_the_league_view_builders_cover_their_edges() -> void:
	assert_not_null(season, "the shared season was not created")
	assert_true(season.save.ensure_open(), "the shared season save did not open")
	PLDatabase.execute(
		"UPDATE league_fixture SET home_goals = 1, away_goals = 0, status = 'played' "
		+ "WHERE competition_id = 'PL';")
	season.record.standings.recompute()
	var dates: Array = season.record.fixtures.dates()
	assert_gt(dates.size(), 0, "the shared season has no fixture days")
	var month := str(dates[0]).substr(0, 7)
	var club_id := str(PLRepositoryCatalogue.shared().club_ids("PL")[0])
	var club: Dictionary = PLRepositoryCatalogue.shared().club(club_id)
	var abbr := str(club.get("abbr", ""))
	assert_ne(abbr, "", "a Premier League club has no abbr")
	var stats := FakeStats.new()
	stats.season = season
	stats.touch = true
	stats.state.stats_filter = {"league": "PL", "month": month, "team": abbr, "stat": "assists"}
	var filtered := LeagueStatsView.build(stats, season.state())
	assert_true(filtered.has("leaders"), "the stats view lost its leaders")
	assert_true(filtered.has("reports"), "the stats view lost its matchdays")
	assert_eq(str((filtered["filters"] as Dictionary).get("stat", "")), "assists",
		"the assists filter did not stick")
	stats.state.stats_filter = {"league": "", "month": "1900-01", "team": "", "stat": "goals"}
	var blank_month := LeagueStatsView.build(stats, season.state())
	assert_eq((blank_month["reports"] as Array).size(), 0, "a dead month still listed matchdays")
	stats.state.stats_filter = {"league": "", "month": "", "team": "zzznope", "stat": "goals"}
	var blank_team := LeagueStatsView.build(stats, season.state())
	assert_eq((blank_team["leaders"] as Array).size(), 0, "an unknown team still had leaders")
	assert_eq((blank_team["reports"] as Array).size(), 0, "an unknown team still had matchdays")
	stats.season = null
	var empty := LeagueStatsView.build(stats, {})
	assert_eq((empty["reports"] as Array).size(), 0, "a null season still listed matchdays")
	assert_eq((empty["leaders"] as Array).size(), 0, "a null season still listed leaders")
	var book := FakeBook.new()
	book.table.league_tab = "XX"
	var table_screen := FakeTableScreen.new()
	table_screen.sheets.book = book
	table_screen.touch = true
	var comps: Array = [{"id": "PL", "short": "PREMIER LEAGUE"}, {"id": "LL", "short": "LA LIGA"}]
	var table_view := LeagueTableViewBuilder.build(table_screen,
		{"competitions": comps, "primary": "LL", "tables": {"LL": [{"club": "A"}]},
			"rules_by": {"LL": {"places": 20}}, "name": "World", "date": "2026-08-01",
			"interests": []}, {})
	assert_eq(str(table_view["league_tab"]), "LL", "an unknown tab did not fall back")
	assert_false(LeagueTableViewBuilder.has_comp(comps, "XX"), "has_comp invented a league")
	assert_true(LeagueTableViewBuilder.has_comp(comps, "PL"), "has_comp missed PL")
	var interest := FakeInterestScreen.new()
	interest.state.interest_query = "ars"
	var no_season := LeagueInterestView.build(interest, {"interests": ["ENG-ARS1"]}, null)
	assert_eq((no_season["clubs"] as Array).size(), 0, "a null season kept a shortlist")
	var report := FakeReportScreen.new()
	report.state.roundup = [{"events": []}]
	report.state.report_filter = {}
	var bare := LeagueReportView.build(report, {"interests": []})
	assert_eq(str(bare.get("day", "x")), "", "a fixture-less roundup invented a day")
	report.state.roundup = [{"fixture": {"kickoff": "2026-08-15"}, "events": []}]
	var with_day := LeagueReportView.build(report, {"interests": []})
	assert_eq(str(with_day.get("day", "")), "2026-08-15", "a roundup lost its kickoff day")
	assert_eq(LeagueCalendarViewBuilder.filters(null, "").size(), 1,
		"a null season invented competition chips")
	var cal_screen := FakeCalScreen.new()
	cal_screen.season = season
	cal_screen.state.calendar_filter = ""
	cal_screen.state.month = month
	cal_screen.state.day = str(dates[0])
	cal_screen.state.days_cache = {}
	cal_screen.state.day_fixtures = []
	var cal_view := LeagueCalendarViewBuilder.build(cal_screen, {"interests": []}, season)
	assert_true(cal_view.has("filters"), "the calendar view lost its filter chips")
	if season.save != null:
		for cid in LeagueEurope.active_ids(season.save):
			var euro := LeagueCalendarViewBuilder.filters(season, str(cid))
			assert_gt(euro.size(), 1, "an active European competition offered no chips")

func test_the_wizard_floor_keeps_the_cascade_and_repaints() -> void:
	var screen := FakeWizard.new()
	LeagueWizardActions.set_floor(screen, "England", "PL")
	assert_eq(screen.state.wizard["competitions"], ["PL"], "England's top floor left the form")
	LeagueWizardActions.set_floor(screen, "Spain", "LL")
	assert_eq(screen.state.wizard["competitions"], ["PL", "LL"], "La Liga did not join the wizard")
	assert_eq(screen.refreshes, 2, "the wizard did not repaint after a pick")
	LeagueWizardActions.set_floor(screen, "England", LeagueFloors.OFF)
	assert_eq(screen.state.wizard["competitions"], ["LL"], "the Premier League did not come off")
	LeagueWizardActions.set_floor(screen, "", "SB")
	assert_eq(screen.state.wizard["competitions"], ["LL"], "an empty nation changed the set")
	LeagueWizardActions.set_floor(screen, "Spain", "LL2")
	assert_eq(screen.state.wizard["competitions"], ["LL", "LL2"],
		"La Liga 2 did not bring La Liga with it")


func test_a_region_fill_buys_the_deepest_floors_and_turns_its_cups_on() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	screen.state.wizard["uefa"] = false
	screen.state.wizard["cups_off"] = ["Spain", "Brazil"]
	LeagueWizardActions.press(screen, "wregion:europe")
	var floors: Dictionary = screen.state.wizard["floors"]
	for country in LeagueRegions.countries_in("europe"):
		var chain := LeagueTiers.chain(str(country))
		assert_eq(str(floors.get(country, "")), str(chain[chain.size() - 1]),
			"%s did not reach its deepest floor" % country)
	assert_eq(LeagueWizardActions.competitions_of(screen), LeagueFloors.floor_set(floors),
		"the payload is not the close-up of the filled floors")
	assert_eq(str(floors.get("Brazil", "")), LeagueFloors.OFF, "the fill touched South America")
	assert_false((screen.state.wizard["cups_off"] as Array).has("Spain"),
		"the fill kept a remembered cups-off entry")
	assert_true((screen.state.wizard["cups_off"] as Array).has("Brazil"),
		"the fill wiped another region's cups-off entry")
	for country in LeagueRegions.countries_in("europe"):
		assert_true(LeagueWizardActions.cups_on(screen).has(country),
			"%s cups did not turn on with the fill" % country)
	assert_true(LeagueWizardActions.continental_live(screen, "europe"),
		"Europe's continental toggle stayed dark after the fill")
	assert_true(bool(screen.state.wizard["uefa"]),
		"Europe's continental toggle is off after the fill")
	assert_false(LeagueWizardActions.continental_live(screen, "south_america"),
		"the fill made South America live")


func test_a_region_clear_turns_its_floors_and_continental_off_and_wipes_cups() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	LeagueWizardActions.press(screen, "wregion:europe")
	LeagueWizardActions.toggle_cups(screen, "Spain")
	assert_eq(screen.state.wizard["cups_off"], ["Spain"], "the cups tweak did not take")
	LeagueWizardActions.press(screen, "wregion:europe")
	var floors: Dictionary = screen.state.wizard["floors"]
	for country in LeagueRegions.countries_in("europe"):
		assert_eq(str(floors.get(country, "")), LeagueFloors.OFF,
			"%s stayed in the save after the clear" % country)
	assert_eq(screen.state.wizard["cups_off"], [], "the clear kept a remembered cups choice")
	assert_true(LeagueWizardActions.competitions_of(screen).is_empty(),
		"the cleared save still carries a competition")
	assert_false(LeagueWizardActions.continental_live(screen, "europe"),
		"Europe's continental toggle stayed live with no floor")
	assert_false(bool(screen.state.wizard["uefa"]),
		"Europe's continental toggle stayed on with no floor")


func test_fill_tweak_clear_fill_keeps_the_region_consistent() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	LeagueWizardActions.press(screen, "wregion:south_america")
	LeagueWizardActions.toggle_cups(screen, "Argentina")
	assert_false(LeagueWizardActions.cups_on(screen).has("Argentina"),
		"the per-nation cups tweak did not take")
	assert_eq(screen.state.wizard["cups_off"], ["Argentina"], "the tweak was not remembered")
	LeagueWizardActions.press(screen, "wregion:south_america")
	assert_eq(screen.state.wizard["cups_off"], [], "the clear kept the cups tweak")
	LeagueWizardActions.press(screen, "wregion:south_america")
	assert_true(LeagueWizardActions.cups_on(screen).has("Argentina"),
		"the refill kept a stale cups-off entry")
	var floors: Dictionary = screen.state.wizard["floors"]
	assert_eq(LeagueWizardRegions.state(floors, LeagueRegions.countries_in("south_america")),
		LeagueWizardRegions.FULL, "the refill did not fill every nation")
	assert_eq(LeagueWizardActions.competitions_of(screen), LeagueFloors.floor_set(floors),
		"the refilled payload is not the close-up of the floors")
	assert_true(LeagueWizardActions.continental_live(screen, "south_america"),
		"South America's continental toggle is dark after the refill")
	assert_true(bool(screen.state.wizard["conmebol"]),
		"South America's continental toggle is off after the refill")
	assert_eq(str(floors.get("England", "")), "PL", "the refill touched Europe")

func test_the_stat_hub_view_normalises_families_metrics_and_scopes() -> void:
	assert_not_null(season, "the shared season was not created")
	assert_true(season.save.ensure_open(), "the shared season save did not open")
	var screen := FakeStats.new()
	screen.season = season
	screen.state.stats_filter = {"tab": "explorer", "explore_kind": "clubs",
		"club_family": "nope", "club_metric": "nope", "scope": "nope", "scope_id": "nope",
		"position": "ST", "query": "", "sort_desc": true, "focus": {}}
	var clubs := LeagueStatsView.build(screen, season.state())
	assert_eq(str(clubs["hub"]), "explorer", "the live view did not open the explorer")
	assert_eq(str(clubs["hub_family"]), "coefficients", "an invalid family did not fall back")
	assert_eq(str(clubs["hub_metric"]), "club.uefa_five_year",
		"an invalid metric did not fall back to the first entry")
	assert_eq(str(clubs["hub_scope"]), "continent", "a continental metric lost its default scope")
	var index := StatCohortIndex.shared()
	var regions: Array = index.scope_ids("continent")
	assert_eq(str(clubs["hub_scope_id"]), str(regions[0]) if not regions.is_empty() else "",
		"the first continental scope was not selected")
	assert_eq((clubs["hub_families"] as Array).size(), 4, "the club hub lost a family chip")
	assert_eq((clubs["hub_metrics"] as Array).size(), 5, "the coefficient family lost a metric chip")
	assert_eq((clubs["hub_scopes"] as Array).size(), 4, "the hub lost a scope chip")
	assert_eq(str(clubs["hub_scope_label"]), index.scope_label("club.uefa_five_year",
		"continent", str(clubs["hub_scope_id"])), "the scope cycle lost its label")

	screen.state.stats_filter = {"tab": "explorer", "explore_kind": "players",
		"player_family": "attributes", "player_metric": "nope", "scope": "",
		"scope_id": "", "position": "nope", "query": "", "sort_desc": true, "focus": {}}
	var players := LeagueStatsView.build(screen, season.state())
	assert_eq(str(players["hub"]), "explorer", "the live view lost its players explorer")
	assert_eq(str(players["hub_family"]), "attributes", "the attribute family did not stick")
	assert_eq(str(players["hub_metric"]), "player.pac", "an invalid player metric did not fall back")
	assert_eq(str(players["hub_scope"]), "league", "a player view did not default to the league scope")
	assert_eq(str((players["filters"] as Dictionary)["position"]), "",
		"an invalid position family did not clear")
	assert_eq((players["hub_positions"] as Array).size(), 8,
		"the position row lost its ALL chip or a family")
	var leagues: Array = index.scope_ids("league")
	assert_eq(str(players["hub_scope_id"]), str(leagues[0]) if not leagues.is_empty() else "",
		"the first league scope was not selected")
	assert_eq(str((players["hub_positions"] as Array)[0]["label"]), "ALL",
		"the position row does not start with ALL")


func test_the_stat_hub_actions_update_filters_and_sort() -> void:
	assert_not_null(season, "the shared season was not created")
	assert_true(season.save.ensure_open(), "the shared season save did not open")
	var screen := FakeStats.new()
	screen.season = season
	screen.state.stats_filter = {"tab": "clubs", "club_family": "coefficients",
		"club_metric": "club.uefa_five_year", "player_family": "overall",
		"player_metric": "player.overall", "scope": "continent", "scope_id": "",
		"position": "", "query": "ars", "sort_desc": true,
		"focus": {"page": "team", "id": "ENG-ARS1"}}
	assert_true(LeagueStatsActions.press(screen, "statstab:players"),
		"the players tab door was not handled")
	assert_eq(str(screen.state.stats_filter["tab"]), "players", "the tab did not switch")
	assert_eq(str(screen.state.stats_filter["query"]), "", "switching tab kept the search query")
	assert_true((screen.state.stats_filter["focus"] as Dictionary).is_empty(),
		"switching tab kept the focused row")
	assert_true(LeagueStatsActions.press(screen, "statstab:explorer"),
		"the explorer tab door was not handled")
	assert_true(LeagueStatsActions.press(screen, "statskind:players"),
		"the explorer players switch was not handled")
	screen.state.stats_filter["focus"] = {"page": "player", "id": "P1"}
	assert_true(LeagueStatsActions.press(screen, "statsfamily:attributes"),
		"the attribute family door was not handled")
	assert_eq(str(screen.state.stats_filter["player_family"]), "attributes",
		"the player family did not change")
	assert_eq(str(screen.state.stats_filter["player_metric"]), "player.pac",
		"a family switch did not pick its first metric")
	assert_eq(str(screen.state.stats_filter["scope"]), "league",
		"a metric switch did not reset the scope to its default")
	assert_true((screen.state.stats_filter["focus"] as Dictionary).is_empty(),
		"a family switch kept the focused row")
	assert_true(LeagueStatsActions.press(screen, "statsmetric:player.overall"),
		"the player metric door was not handled")
	assert_eq(str(screen.state.stats_filter["player_family"]), "overall",
		"a metric switch did not change its family")
	assert_eq(str(screen.state.stats_filter["player_metric"]), "player.overall",
		"the player metric did not change")
	assert_true(LeagueStatsActions.press(screen, "statsscope:country"),
		"the country scope door was not handled")
	assert_eq(str(screen.state.stats_filter["scope"]), "country", "the scope did not change")
	var countries: Array = StatCohortIndex.shared().scope_ids("country")
	assert_eq(str(screen.state.stats_filter["scope_id"]),
		str(countries[0]) if not countries.is_empty() else "",
		"a scope switch did not pick its first cohort")
	if countries.size() > 1:
		assert_true(LeagueStatsActions.press(screen, "statscycle:1"),
			"the scope cycle door was not handled")
		assert_eq(str(screen.state.stats_filter["scope_id"]), str(countries[1]),
			"the scope cycle did not step forward")
	assert_true(LeagueStatsActions.press(screen, "statspos:ST"),
		"the position door was not handled")
	assert_eq(str(screen.state.stats_filter["position"]), "ST", "the position filter did not stick")
	assert_true(LeagueStatsActions.press(screen, "statspos:all"),
		"the ALL position door was not handled")
	assert_eq(str(screen.state.stats_filter["position"]), "", "ALL did not clear the position")
	var before_refreshes := screen.refreshes
	assert_true(LeagueStatsActions.press(screen, "statssort:value"),
		"the sort header was not handled")
	assert_eq(bool(screen.state.stats_filter["sort_desc"]), false,
		"the sort header did not flip the order")
	assert_true(LeagueStatsActions.press(screen, "statssort:value"),
		"the sort header did not flip back")
	assert_eq(bool(screen.state.stats_filter["sort_desc"]), true, "the sort order did not return")
	assert_eq(screen.refreshes, before_refreshes + 2, "the sort header did not repaint")
	assert_true(LeagueStatsActions.press(screen, "statsscope:world"),
		"the World scope door was not handled")
	assert_eq(str(screen.state.stats_filter["scope_id"]), "",
		"the World scope kept a cohort id")
	assert_false(LeagueStatsActions.press(screen, "statscycle:1"),
		"the World scope answered a cycle door")


func test_the_stat_jump_door_opens_the_hub_from_europe() -> void:
	var screen := FakeJumpScreen.new()
	assert_true(LeagueStatsActions.press(screen,
		"statjump:club.uefa_five_year:continent"), "the leaderboard door was not handled")
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "the leaderboard door did not open the hub")
	var filters: Dictionary = screen.state.stats_filter
	assert_eq(str(filters["tab"]), "clubs", "the jump left the clubs tab")
	assert_eq(str(filters["club_family"]), "coefficients", "the jump lost the metric family")
	assert_eq(str(filters["club_metric"]), "club.uefa_five_year", "the jump lost the metric")
	assert_eq(str(filters["scope"]), "continent", "the jump lost the continent scope")
	assert_eq(str(filters["scope_id"]), "europe", "the UEFA jump did not pick Europe")
	assert_eq(str(filters["query"]), "", "the jump kept a query")
	assert_eq(bool(filters["sort_desc"]), true, "the jump did not sort best first")
	assert_true((filters["focus"] as Dictionary).is_empty(), "the jump kept a focused row")
	assert_eq(screen.refreshes, 1, "the jump did not repaint the hub")


func test_the_stat_hub_back_requests_the_wiki_when_it_was_stashed() -> void:
	assert_not_null(season, "the shared season was not created")
	var screen := LeagueScreen.new()
	screen.season = season
	screen.mode = LeagueScreen.MODE_STATS
	screen.nav.clear()
	screen.state.stats_return = {"mode": LeagueScreen.MODE_TABLE,
		"nav": [{"mode": LeagueScreen.MODE_HUB}]}
	var sent: Array = []
	screen.wiki_return_requested.connect(func() -> void: sent.append(true))
	assert_true(LeagueDoors.can_back(screen), "a stashed wiki return did not enable BACK")
	LeagueDoors.back(screen)
	assert_eq(sent.size(), 1, "BACK at the hub root did not emit the wiki return")
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "the sheet moved before the host answered")
	screen.state.stats_return = {}
	assert_false(LeagueDoors.can_back(screen),
		"BACK stayed enabled with no stash and no nav page")
	screen.queue_free()

func test_stat_hub_tabs_keep_independent_defaults_and_state() -> void:
	assert_not_null(season, "the season fixture did not open")
	var screen := FakeStats.new()
	screen.season = season
	var filters: Dictionary = screen.state.stats_filter
	var index := StatCohortIndex.shared()
	var overview_view := LeagueStatsView.build(screen, season.state())
	assert_eq(str(overview_view["hub"]), "overview", "a fresh hub did not open on overview")
	assert_eq(str(overview_view["hub_scope"]), "league", "fresh overview scope drifted")
	var leagues: Array = index.scope_ids("league")
	assert_eq(str(overview_view["hub_scope_id"]), str(leagues[0]),
		"fresh overview did not pick the first league")
	assert_eq(int((filters["overview"] as Dictionary)["page"]), 0,
		"fresh overview page drifted")
	LeagueStatsActions.press(screen, "statscycle:1")
	var chosen_league := str((filters["overview"] as Dictionary)["scope_id"])
	assert_ne(chosen_league, str(leagues[0]), "cycling did not move the overview league")
	var switched := LeagueStatsActions.press(screen, "statstab:players")
	assert_true(switched, "the players tab door refused")
	var players_view := LeagueStatsView.build(screen, season.state())
	assert_eq(str(players_view["hub"]), "players", "the hub did not switch to players")
	var ptable: Dictionary = players_view["table"]
	assert_true(ptable.has("cols_wide"), "the players tab did not build a curated table")
	var pstate: Dictionary = filters["players"]
	assert_true(LeagueStatsPlayersSpec.is_category(str(pstate["category"])),
		"players did not resolve a curated category")
	assert_eq(str(players_view["hub_scope"]), "league", "players inherited the overview scope")
	assert_eq(str(players_view["hub_scope_id"]), str(leagues[0]),
		"players did not open on the first active league")
	assert_eq(str(filters["position"]), "", "players did not start on all positions")
	assert_eq(bool(filters["sort_desc"]), true, "players did not start best-first")
	assert_eq(int(pstate["page"]), 0, "players did not start on page 1")
	assert_eq(str((filters["overview"] as Dictionary)["scope_id"]), chosen_league,
		"opening players overwrote the overview league")
	assert_true(LeagueStatsActions.press(screen, "statspos:ST"), "the ST position door refused")
	assert_true(LeagueStatsActions.press(screen, "statscat:season_leaders"),
		"the season leaders category refused")
	assert_true(LeagueStatsActions.press(screen, "statscolsort:goals"),
		"the goals sort door refused")
	assert_true(LeagueStatsActions.press(screen, "statscolsort:goals"),
		"the goals flip door refused")
	pstate["page"] = 1
	assert_true(LeagueStatsActions.press(screen, "statstab:clubs"), "returning to clubs refused")
	var clubs_view := LeagueStatsView.build(screen, season.state())
	assert_eq(str(clubs_view["hub"]), "clubs", "the hub did not switch to clubs")
	var cstate: Dictionary = filters["clubs"]
	assert_eq(str(clubs_view["hub_family"]), "coefficients", "fresh clubs family drifted")
	assert_eq(str(clubs_view["hub_metric"]), "club.uefa_five_year", "fresh clubs metric drifted")
	assert_eq(str(clubs_view["hub_scope"]), "league", "fresh clubs scope drifted")
	assert_eq(str(clubs_view["hub_scope_id"]), str(leagues[0]),
		"clubs did not open on the first active league")
	assert_eq(bool(clubs_view["hub_sort_desc"]), true, "fresh clubs sort drifted")
	assert_eq(int(cstate["page"]), 0, "the players page leaked into clubs")
	assert_eq(str(pstate["position"]), "ST", "players lost its position filter")
	assert_eq(bool(pstate["sort_desc"]), false, "players lost its sort order")
	assert_eq(int(pstate["page"]), 1, "players lost its saved page")
	assert_true(LeagueStatsActions.press(screen, "statstab:players"), "returning to players refused")
	assert_eq(str(filters["scope"]), "league", "players lost its scope")
	assert_eq(str(filters["scope_id"]), str(leagues[0]), "players lost its selected league")
	assert_eq(str(filters["position"]), "ST", "players did not restore its position")
	assert_eq(bool(filters["sort_desc"]), false, "players did not restore its sort order")
	assert_eq(int((filters["players"] as Dictionary)["page"]), 1, "players did not restore its page")


func test_stat_hub_switching_clears_search_focus_and_search_page() -> void:
	assert_not_null(season, "the season fixture did not open")
	var screen := FakeStats.new()
	screen.season = season
	var filters: Dictionary = screen.state.stats_filter
	assert_true(LeagueStatsActions.press(screen, "statstab:players"), "players tab refused")
	LeagueStatsView.build(screen, season.state())
	assert_true(LeagueDoors.text_key(screen, 0, "A".unicode_at(0)), "search typing refused")
	assert_eq(str(filters["query"]), "A", "typed search text was not stored")
	assert_eq(int((filters["players"] as Dictionary)["page"]), 0, "typing search did not reset the page")
	filters["focus"] = {"page": "player", "id": "P1"}
	assert_true(LeagueDoors.text_key(screen, 0, "R".unicode_at(0)), "second search key refused")
	assert_true((filters["focus"] as Dictionary).is_empty(), "typing search kept the row highlight")
	(filters["players"] as Dictionary)["page"] = 2
	assert_true(LeagueStatsActions.press(screen, "statstab:clubs"), "clubs tab refused")
	assert_eq(int((filters["players"] as Dictionary)["page"]), 0,
		"leaving an active search did not reset the players page")
	assert_eq(str(filters["query"]), "", "switching tabs kept the search text")
	assert_true((filters["focus"] as Dictionary).is_empty(), "switching tabs kept the highlight")
	(filters["clubs"] as Dictionary)["page"] = 1
	assert_true(LeagueStatsActions.press(screen, "statstab:players"), "players tab refused again")
	assert_true(LeagueStatsActions.press(screen, "statstab:clubs"), "clubs tab refused again")
	assert_eq(int((filters["clubs"] as Dictionary)["page"]), 1,
		"leaving without a search lost the clubs page")


func test_stat_hub_filter_changes_reset_only_the_active_tab_page() -> void:
	assert_not_null(season, "the season fixture did not open")
	var screen := FakeStats.new()
	screen.season = season
	var filters: Dictionary = screen.state.stats_filter
	assert_true(LeagueStatsActions.press(screen, "statstab:players"), "players tab refused")
	LeagueStatsView.build(screen, season.state())
	var doors: Array = ["statscat:career", "statssub:assists",
		"statsscope:league", "statscycle:1", "statspos:ST", "statscolsort:apps"]
	for door in doors:
		(filters["players"] as Dictionary)["page"] = 2
		filters["focus"] = {"page": "player", "id": "P1"}
		(filters["clubs"] as Dictionary)["page"] = 4
		assert_true(LeagueStatsActions.press(screen, str(door)), "%s refused" % str(door))
		assert_eq(int((filters["players"] as Dictionary)["page"]), 0,
			"%s kept the active tab page" % str(door))
		assert_true((filters["focus"] as Dictionary).is_empty(),
			"%s kept the focused highlight" % str(door))
		assert_eq(int((filters["clubs"] as Dictionary)["page"]), 4,
			"%s touched the other tab page" % str(door))


func test_stat_hub_jump_leaves_the_other_tab_untouched() -> void:
	var screen := FakeJumpScreen.new()
	var filters: Dictionary = screen.state.stats_filter
	var players: Dictionary = filters["players"]
	players["category"] = "career"
	players["sub"] = "assists"
	players["scope"] = "country"
	players["scope_id"] = "ESP"
	players["position"] = "ST"
	players["sort_col"] = "apps"
	players["sort_desc"] = false
	players["page"] = 2
	assert_true(LeagueStatsActions.press(screen, "statjump:club.uefa_five_year:continent"),
		"the leaderboard jump refused")
	assert_eq(str(filters["tab"]), "clubs", "the jump opened the wrong tab")
	assert_eq(str((filters["clubs"] as Dictionary)["metric"]), "club.uefa_five_year",
		"the jump lost its metric")
	assert_eq(str((filters["clubs"] as Dictionary)["family"]), "coefficients",
		"the jump lost its metric family")
	assert_eq(str(players["category"]), "career", "the jump changed the players family")
	assert_eq(str(players["sub"]), "assists", "the jump changed the players sub-view")
	assert_eq(str(players["scope"]), "country", "the jump changed the players scope")
	assert_eq(str(players["scope_id"]), "ESP", "the jump changed the players scope choice")
	assert_eq(str(players["position"]), "ST", "the jump changed the players position")
	assert_eq(str(players["sort_col"]), "apps", "the jump changed the players sort column")
	assert_eq(bool(players["sort_desc"]), false, "the jump changed the players sort")
	assert_eq(int(players["page"]), 2, "the jump changed the players page")


func test_stat_hub_leaderboard_focus_opens_the_focused_page() -> void:
	assert_not_null(season, "the season fixture did not open")
	var index := StatCohortIndex.shared()
	var full := index.leaderboard("player.overall", "league", "PL")
	assert_gt(full.size(), 75, "the PL player cohort is too small for a page jump")
	var target: Dictionary = full[73]
	var target_id := str(target.get("id", ""))
	var screen := FakeStats.new()
	screen.season = season
	var filters: Dictionary = screen.state.stats_filter
	filters["tab"] = "explorer"
	var explorer: Dictionary = filters["explorer"]
	explorer["explore_kind"] = "players"
	explorer["player_family"] = "overall"
	explorer["player_metric"] = "player.overall"
	explorer["scope"] = "league"
	explorer["scope_id"] = "PL"
	explorer["position"] = ""
	explorer["sort_desc"] = true
	explorer["page"] = 0
	filters["query"] = ""
	filters["focus"] = {"page": "player", "id": target_id}
	filters["focus_scroll"] = true
	var view := LeagueStatsView.build(screen, season.state())
	assert_eq(int(view["hub_page"]), 1, "the hub did not jump to the focused page")
	assert_eq(int(explorer["page"]), 1, "the focused page was not saved on the tab")
	var rows: Array = view["hub_rows"]
	assert_lte(rows.size(), 50, "the focused page returned more than 50 rows")
	var seen := false
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("id", "")) == target_id:
			seen = true
			assert_true(bool(row.get("focus", false)), "the focused row lost its highlight")
		else:
			assert_false(bool(row.get("focus", false)), "an unfocused row stayed highlighted")
	assert_true(seen, "the focused player is missing from its page")
	filters["focus"] = {"page": "player", "id": "missing-player"}
	explorer["page"] = 0
	filters["focus_scroll"] = true
	var missing := LeagueStatsView.build(screen, season.state())
	assert_eq(int(missing["hub_page"]), 0, "a missing focused entity did not open on page 1")
	for raw in missing["hub_rows"]:
		assert_false(bool((raw as Dictionary).get("focus", false)),
			"a missing focused entity left a highlight")


func test_the_stat_catalog_scope_helpers_fall_back_to_the_league() -> void:
	var clubs: Array = StatMetricCatalog.for_family(StatMetrics.CLUB, "coefficients")
	assert_true(StatMetricCatalog.find_entry(clubs, "").is_empty(),
		"an empty metric id matched a catalog entry")
	assert_eq(StatMetricCatalog.default_scope_for("club.cash", StatMetrics.CLUB),
		StatMetrics.LEAGUE, "a league club metric did not default to the league scope")
	assert_eq(StatMetricCatalog.default_scope_for("club.nope", StatMetrics.CLUB),
		StatMetrics.LEAGUE, "an unknown club metric did not default to the league scope")
	assert_eq(StatMetricCatalog.resolve_scope(StatMetrics.POSITION_LEAGUE,
		"player.overall", StatMetrics.PLAYER), StatMetrics.LEAGUE,
		"a position-in-league scope did not collapse to the league scope")
	assert_eq(StatMetricCatalog.resolve_scope("nope", "club.cash", StatMetrics.CLUB),
		StatMetrics.LEAGUE, "an unknown scope did not fall back to the metric default")


func test_the_stat_catalog_selection_and_scope_id_helpers() -> void:
	var valid := StatMetricCatalog.resolve_selection(StatMetrics.PLAYER, "attributes",
		"player.pac")
	assert_eq(str(valid["family"]), "attributes", "a valid player family did not stick")
	assert_eq(str(valid["metric"]), "player.pac", "a valid player metric did not stick")
	var bad_family := StatMetricCatalog.resolve_selection(StatMetrics.CLUB, "nope", "club.pac")
	var coefficients: Array = StatMetricCatalog.for_family(StatMetrics.CLUB, "coefficients")
	assert_eq(str(bad_family["family"]), "coefficients",
		"an unknown club family did not fall back to the first family")
	assert_eq(str(bad_family["metric"]),
		str((coefficients[0] as Dictionary).get("id", "")),
		"an unknown family did not pick the first metric")
	var bad_metric := StatMetricCatalog.resolve_selection(StatMetrics.PLAYER, "form", "nope")
	var forms: Array = StatMetricCatalog.for_family(StatMetrics.PLAYER, "form")
	assert_eq(str(bad_metric["family"]), "form", "a valid family was discarded for a bad metric")
	assert_eq(str(bad_metric["metric"]), str((forms[0] as Dictionary).get("id", "")),
		"an unknown metric did not fall back to the first family entry")
	assert_eq(StatMetricCatalog.first_scope_id(StatMetrics.WORLD), "",
		"the world scope kept a cohort id")
	var league_ids: Array = StatCohortIndex.shared().scope_ids(StatMetrics.LEAGUE)
	assert_eq(StatMetricCatalog.first_scope_id(StatMetrics.LEAGUE), str(league_ids[0]),
		"the league scope did not pick the first active league")
	assert_eq(StatMetricCatalog.first_scope_id("nope"), "",
		"an unknown scope produced a cohort id")


func test_the_stat_cohort_scope_helpers_cover_guard_branches() -> void:
	assert_not_null(season, "the season fixture did not open")
	assert_true(season.save.ensure_open(), "the season save did not open")
	var index := StatCohortIndex.shared()
	assert_eq(index.scope_ids("world"), [""], "the world scope lost its empty cohort key")
	assert_eq(index.scope_ids("nope"), [], "an unknown scope returned cohorts")
	assert_eq(index.scope_id_of("club.nope", "ENG-ARS1", "league"), "",
		"an unknown metric returned a scope id")
	assert_eq(index.scope_id_of("club.capacity", "ENG-ARS1", ""), "PL",
		"an empty scope did not take the metric default")
	assert_eq(index.scope_id_of("club.capacity", "ENG-ARS1", "world"), "",
		"the world scope returned a scope id")
	assert_eq(index.scope_id_of("player.overall", "NOPE-PLAYER", "league"), "",
		"a missing player returned a scope id")
	assert_eq(index.scope_id_of("club.capacity", "NOPE-CLUB", "league"), "",
		"a missing club returned a scope id")
	assert_eq(index.scope_label("club.capacity", "nope", "PL"), "",
		"an unknown scope produced a label")
	assert_eq(index.scope_label("club.capacity", "world", ""), "WORLD",
		"the world label was not WORLD")
	assert_eq(index.scope_label("club.capacity", "continent", "nope"), "NOPE",
		"an unknown region did not echo its id")
	assert_eq(index.scope_id_of("club.capacity", "ENG-ARS1", "continent"), "europe",
		"a mapped club lost its continent id")
	assert_false(index.reading("club.capacity", "ENG-ARS1", "world").is_empty(),
		"a club has no world reading")


func test_the_stat_hub_guards_reject_unknown_choices() -> void:
	assert_not_null(season, "the season fixture did not open")
	var screen := FakeStats.new()
	screen.season = season
	assert_true(LeagueStatsActions.press(screen, "statstab:explorer"), "the explorer tab refused")
	var filters: Dictionary = screen.state.stats_filter
	var explorer: Dictionary = filters["explorer"]
	explorer["player_metric"] = ""
	assert_true(LeagueStatsActions.press(screen, "statskind:players"),
		"the explorer players switch refused")
	assert_eq(str(explorer["player_metric"]), "player.overall",
		"an empty explorer metric did not fall back to the first entry")
	assert_false(LeagueStatsActions.press(screen, "statsscope:nope"),
		"an unknown scope door was accepted")
	assert_false(LeagueStatsActions.press(screen, "statspos:NOPE"),
		"an unknown position door was accepted")
	explorer["scope"] = "nope"
	assert_false(LeagueStatsActions.press(screen, "statscycle:1"),
		"an unknown scope answered the cycle door")


func test_the_stat_hub_view_all_and_scope_fallbacks_keep_the_league() -> void:
	assert_not_null(season, "the season fixture did not open")
	var screen := FakeStats.new()
	screen.season = season
	var filters: Dictionary = screen.state.stats_filter
	var overview: Dictionary = filters["overview"]
	overview["scope"] = "country"
	overview["scope_id"] = "ENG"
	assert_true(LeagueStatsActions.press(screen, "statscard:view_all:top_scorers"),
		"the top scorers VIEW ALL door refused")
	var players: Dictionary = filters["players"]
	assert_eq(str(players["scope"]), "country", "VIEW ALL did not copy a valid scope")
	assert_eq(str(players["scope_id"]), "ENG", "VIEW ALL did not copy the scope id")
	assert_eq(str(players["category"]), "season_leaders", "VIEW ALL lost its category")
	assert_eq(str(players["sub"]), "goals", "VIEW ALL lost its sub-view")
	assert_true(LeagueStatsActions.press(screen, "statstab:overview"), "the overview tab refused")
	overview["scope"] = "nope"
	assert_true(LeagueStatsActions.press(screen, "statscard:view_all:top_scorers"),
		"the top scorers VIEW ALL door refused an invalid scope")
	assert_eq(str(players["scope"]), "league",
		"an invalid overview scope did not fall back to the league scope")


func test_the_stat_hub_view_clamps_unknown_and_world_scopes() -> void:
	assert_not_null(season, "the season fixture did not open")
	var screen := FakeStats.new()
	screen.season = season
	var filters: Dictionary = screen.state.stats_filter
	var clubs: Dictionary = filters["clubs"]
	clubs["scope"] = "world"
	clubs["scope_id"] = "PL"
	filters["tab"] = "clubs"
	var world := LeagueStatsView.build(screen, season.state())
	assert_eq(str(world["hub_scope"]), "world", "the world scope did not stick on the clubs tab")
	assert_eq(str(world["hub_scope_id"]), "", "the world scope kept a cohort id")
	assert_eq(str(world["hub_scope_label"]), "WORLD", "the world scope label was not WORLD")
	filters["tab"] = "overview"
	(filters["overview"] as Dictionary)["scope"] = "nope"
	var fallback := LeagueStatsView.build(screen, season.state())
	assert_eq(str(fallback["hub_scope"]), "league",
		"an unknown overview scope did not fall back to the league scope")


func test_the_stat_jump_without_a_scope_takes_the_metric_default() -> void:
	var screen := FakeJumpScreen.new()
	assert_true(LeagueStatsActions.press(screen, "statjump:player.overall"),
		"the scoped jump refused a bare metric")
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "the bare jump did not open the hub")
	var filters: Dictionary = screen.state.stats_filter
	assert_eq(str(filters["tab"]), "explorer", "the bare jump did not open the explorer")
	assert_eq(str((filters["explorer"] as Dictionary)["scope"]), "league",
		"a bare jump did not take the metric default scope")


class FakeStats:
	const MODE_STATS := LeagueScreen.MODE_STATS
	const MODE_WIZARD := ""
	const MODE_SYSTEM := ""
	const MODE_INTEREST := ""
	const MODE_PLAYER_INTEREST := ""
	const MODE_JOB_PICK := ""
	var mode := LeagueScreen.MODE_STATS
	var state := LeagueUiState.new()
	var season = null
	var touch := false
	var refreshes := 0

	func refresh() -> void:
		refreshes += 1

class FakeTable:
	var league_tab := ""

class FakeBook:
	var table := FakeTable.new()

class FakeSheets:
	var book := FakeBook.new()

class FakeTableScreen:
	var sheets := FakeSheets.new()
	var touch := false
	var season = null

class FakeInterestScreen:
	var state := LeagueUiState.new()
	var touch := false
	var focus := LeagueFieldFocus.new()

class FakeReportScreen:
	var state := LeagueUiState.new()
	var touch := false

class FakeCalScreen:
	var state := LeagueUiState.new()
	var touch := false
	var season = null

class FakeWizard:
	var state := LeagueUiState.new()
	var refreshes := 0

	func _init() -> void:
		state.wizard = {"competitions": ["PL"]}

	func refresh() -> void:
		refreshes += 1

class FakePages:
	func push_page() -> void:
		pass

class FakeJumpScreen:
	const MODE_STATS := LeagueScreen.MODE_STATS
	const MODE_TABLE := LeagueScreen.MODE_TABLE
	const MODE_HUB := LeagueScreen.MODE_HUB
	var state := LeagueUiState.new()
	var season = null
	var mode := LeagueScreen.MODE_EUROPE_STAGE
	var pages := FakePages.new()
	var touch := false
	var refreshes := 0

	func refresh() -> void:
		refreshes += 1
