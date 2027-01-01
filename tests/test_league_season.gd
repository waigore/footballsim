extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_season_issue58")
var CACHE_DIR := TestScratch.dir("cache_test_season_issue58")
const SEED := 2026

var season: LeagueSeason = null

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Loop Season", "generated", "fixture_days", SEED)

func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func test_a_new_season_opens_on_the_first_matchday() -> void:
	assert_not_null(season, "the season was not created")
	var state := season.state()
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage <> ?;",
		[TieReports.STAGE]).get("n", 0))
	assert_eq(str(state["name"]), "Loop Season", "the season lost its name")
	assert_eq(int(state["total"]), total, "the calendar is not a full season")
	assert_eq(int(state["played"]), 0, "a new season has played games")
	assert_eq(int(state["matchday"]), 1, "a new season does not start at gameweek one")
	assert_eq(state["table"].size(), 20, "the table does not list every club")
	assert_true(season.plan().size() > 0, "the opening day has no fixtures")
	assert_true(state["summary"].is_empty(), "an unplayed season reported a winner")
	assert_eq(str(state["date"]), str(season.save.current_date()),
		"the clock does not start on the opening day")
	assert_true(str(state["date"]) < "2026-08-15",
		"the clock did not open on the pre-season window")
	assert_eq(season._next_date(str(state["date"])), FixtureCalendar.add_days(str(state["date"]), 1),
		"the clock stopped while the round robin was still open")


func _advance_to_league_start() -> void:
	var first_league := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = 'PL';").get(
		"d", ""))
	var guard := 0
	while str(season.save.current_date()) < first_league and guard < 400:
		season.advance()
		guard += 1


func test_continue_settles_the_autos_and_moves_the_clock() -> void:
	_advance_to_league_start()
	var before := season.state()
	var result := season.advance()
	assert_eq((result["played"] as Array).size(), 10, "the matchday was not auto-simmed")
	assert_eq((result["pending"] as Array).size(), 0, "an auto matchday left matches waiting")
	assert_false(bool(result["complete"]), "the season finished in August")
	var after := season.state()
	assert_eq(int(after["played"]), int(before["played"]) + 10, "the ledger lost a matchday")
	assert_true(str(after["date"]) > str(before["date"]), "the clock did not move")
	var reports: Array = result["played"]
	for report in reports:
		assert_true(bool(report["played"]), "an auto fixture is not marked played")
		assert_gte((report["events"] as Array).size(), 0, "a report has no event list")
		assert_eq((report["score"] as Array).size(), 2, "a report has no score")
	var points := 0
	for row in after["table"]:
		points += int(row["points"])
		assert_eq(int(row["played"]), 1, "the table did not count the first gameweek")
		assert_eq(int(row["home_played"]) + int(row["away_played"]), 1,
			"the side records did not count the first gameweek")
		assert_eq(int(row["home_gf"]) + int(row["away_gf"]), int(row["gf"]),
			"the side goals do not add up to the overall goals")
		assert_eq(int(row["home_ga"]) + int(row["away_ga"]), int(row["ga"]),
			"the side goals against do not add up")
	assert_gte(points, 20, "the table paid no points")

func test_a_watch_holds_the_clock_until_the_match_is_played() -> void:
	var date := str(season.state()["date"])
	var fixtures := _advance_to_fixtures()
	date = str(season.state()["date"])
	assert_eq(fixtures.size(), 10, "the second matchday is short")
	var held := str(fixtures[0]["id"])
	assert_true(season.set_watch(held, true), "the planner did not take a watch flag")
	var result := season.advance()
	assert_eq((result["pending"] as Array).size(), 1, "the watched fixture did not block")
	assert_eq((result["played"] as Array).size(), 9, "the autos did not play around the watch")
	assert_eq(str((result["pending"] as Array)[0]["id"]), held, "another fixture was held")
	assert_eq(str(season.state()["date"]), date, "the clock ran past a watched fixture")
	var watch := season.start_watch(held)
	assert_eq(str(watch["fixture_id"]), held, "the watch did not take the fixture")
	var seen := [0]
	season.match_recorded.connect(func(_r): seen[0] += 1)
	TestMatchEnvelope.finish_active(SEED, str(watch["home"]), str(watch["away"]), 2, 1)
	assert_eq(seen[0], 1, "the watched result did not signal the hub")
	var stored := season.report(held)
	assert_true(bool(stored["played"]), "the watched fixture stayed unplayed")
	assert_eq((stored["score"] as Array)[0], 2, "the watched score was not stored")


	assert_eq(str(season.state()["date"]), date, "the clock ran off the day the watch was played")
	var on_day := false
	for fx in season.plan():
		if str(fx["id"]) == held:
			on_day = str(fx["status"]) == "played"
	assert_true(on_day, "the played fixture left its own day")
	season.advance()
	assert_true(str(season.state()["date"]) > date, "Continue did not move the clock on")
	assert_eq(season.watching_fixture, "", "the season is still waiting for that watch")


func test_leaving_a_watch_early_finishes_it_on_the_engine() -> void:
	var fixtures := _advance_to_fixtures()
	var held := str(fixtures[fixtures.size() - 1]["id"])
	season.set_watch(held, true)
	var blocked := season.advance()
	var pending: Array = blocked["pending"]
	assert_eq(pending.size(), 1, "the watch did not hold the clock")
	assert_true(int(pending[0]["watched"]) == 1, "the pending fixture is not a watch")
	assert_eq(str(pending[0]["id"]), held, "Continue would open another fixture")
	var watch := season.start_watch(held)
	assert_eq(str(watch["fixture_id"]), held, "the watch did not take the fixture")
	season.finishing = true
	assert_false(season.set_watch(held, false), "a finishing watch took a planner flag")
	assert_true(season.start_watch(held).is_empty(), "a finishing watch started a second match")
	var facts := TestMatchEnvelope.finish_late(SEED + 3, str(watch["home"]), str(watch["away"]))
	assert_false(bool(facts["zero_budget"]), "a zero budget played the rest out")
	assert_true(bool(facts["completed"]), "the rest of the match was not played out")
	assert_eq(str(facts["phase"]), "full_time", "the engine never reached full time")
	var stored := season.report(held)
	assert_true(bool(stored["played"]), "the left-behind watch was not saved")
	assert_eq(int((stored["score"] as Array)[0]), int((facts["score"] as Array)[0]),
		"the saved score is not the engine's")
	assert_false(season.finishing, "the season still thinks it is finishing")
	assert_eq(season.watching_fixture, "", "the season still waits for that watch")

func test_suggestions_follow_storylines_from_matchweek_one() -> void:
	var state := season.state()
	var date := str(state["date"])
	assert_eq(bool(state["can_suggest"]),
		bool(MatchStorylines.day(date).get("has_suggestions", false)),
		"the hub's Suggest Watches gate disagrees with the storyline day")
	var ids := season.suggest()
	assert_lte(ids.size(), LeaguePlanner.PICK_CAP, "Suggest Watches picked too many fixtures")
	assert_gte(ids.size(), 0, "Suggest Watches returned a bad count")
	var flagged := 0
	for fx in season.plan():
		if int(fx["suggested"]) == 1:
			flagged += 1
	assert_eq(flagged, ids.size(), "the suggestion flags were not stored")
	assert_lt(FileAccess.get_file_as_string(
		"res://scripts/sim/league/league_planner.gd").find("SUGGEST_AFTER_ROUNDS"), 0,
		"the retired round-5 gate returned")

func test_the_calendar_keeps_rolling_through_midwinter() -> void:


	_play_until(14)
	assert_gte(season.record.fixtures.completed_matchdays(), 14, "the season stalled before round 14")
	var state := season.state()
	assert_eq(season.matches_remaining(), int(state["total"]) - int(state["played"]),
		"the ledger is short")

func test_a_second_watch_mid_season_records_and_rolls_on() -> void:
	_play_until(20)
	var fixtures := season.plan()
	assert_true(fixtures.size() > 0, "round 21 has no fixtures")
	var held := str(fixtures[fixtures.size() - 1]["id"])
	season.set_watch(held, true)
	var result := season.advance()
	assert_eq((result["pending"] as Array).size(), 1, "the second watch did not block")
	var watch := season.start_watch(held)
	TestMatchEnvelope.finish_active(SEED + 1, str(watch["home"]), str(watch["away"]), 0, 0)
	assert_true(bool(season.report(held)["played"]), "the second watch did not store")
	assert_eq((season.report(held)["score"] as Array)[1], 0, "the second watch lost its score")

func test_a_watched_result_keeps_a_goal_its_scorer_left_behind() -> void:
	var fixtures := _advance_to_fixtures()
	assert_false(fixtures.is_empty(), "the clock holds no fixture to watch")
	var held := str(fixtures[0]["id"])
	season.set_watch(held, true)
	season.advance()
	var watch := season.start_watch(held)
	var facts := TestMatchEnvelope.finish_substituted_goals(SEED + 17,
		str(watch["home"]), str(watch["away"]))
	assert_eq(int((facts["score"] as Array)[0]), 1, "the home goal did not land")
	assert_eq(int((facts["score"] as Array)[1]), 1, "the away goal did not land")
	assert_true(bool(facts["bench"]), "the bench refused the change")
	var stored_scorer := str(facts["scorer_key"])
	var stored_away := str(facts["away_key"])
	var before_line: Dictionary = facts["before_line"]
	var report := season.report(held)
	var goals := 0
	for e in report["events"]:
		if str(e["kind"]) == "goal":
			goals += 1
	assert_eq(goals, int((report["score"] as Array)[0]) + int((report["score"] as Array)[1]),
		"the report's goal rows do not total the stored score")
	var named := {}
	for e in season.record.report.events(held):
		if str(e["kind"]) == "goal":
			named[str(e["player_id"])] = true
	assert_true(named.has(stored_scorer), "the substituted scorer's goal left the record")
	assert_true(named.has(stored_away), "the away goal left the record")
	var line := LeagueLedger.player_line(stored_scorer)
	assert_eq(int(line.get("apps", 0)), int(before_line.get("apps", 0)) + 1,
		"the substituted scorer lost his appearance")
	assert_eq(int(line.get("goals", 0)), int(before_line.get("goals", 0)) + 1,
		"the substituted scorer lost his goal from the season line")

func test_a_fast_skipped_watch_keeps_every_goal_and_one_scoreline() -> void:
	var fixtures := _advance_to_fixtures()
	assert_false(fixtures.is_empty(), "the clock holds no fixture to watch")
	var held := str(fixtures[0]["id"])
	season.set_watch(held, true)
	season.advance()
	var watch := season.start_watch(held)
	var facts := TestMatchEnvelope.finish_skipped_goal(SEED + 19,
		str(watch["home"]), str(watch["away"]))
	assert_true(bool(facts["bench"]), "the bench refused the change")
	assert_true(bool(facts["completed"]), "the fast skip never reached full time")
	var report := season.report(held)
	var stored: Array = report["score"]
	var goals: Array = []
	for e in report["events"]:
		if str(e["kind"]) == "goal":
			goals.append(e)
	assert_eq(goals.size(), int(stored[0]) + int(stored[1]),
		"the recorded goal rows do not total the stored score")
	var named := false
	for e in goals:
		if str(e["player_id"]) == str(facts["scorer_key"]):
			named = true
	assert_true(named, "the fast-skipped watch lost the goal its scorer left behind")
	var planned: Dictionary = {}
	for fx in season.plan():
		if str(fx["id"]) == held:
			planned = fx
	assert_false(planned.is_empty(), "the played fixture left its own day")
	var sides := LeagueRoundup.sides(LeagueBlock.report_of(planned))
	var card := [0, 0]
	for side in ["home", "away"]:
		var at: int = 0 if side == "home" else 1
		for e in sides[side]:
			if LeagueRoundup.is_goal(e):
				card[at] = int(card[at]) + 1
	assert_eq(int(card[0]), int(stored[0]), "the day card counts another home score")
	assert_eq(int(card[1]), int(stored[1]), "the day card counts another away score")


func test_a_watched_goal_keeps_the_assist_that_made_it() -> void:
	var fixtures := _advance_to_fixtures()
	assert_false(fixtures.is_empty(), "the clock holds no fixture to watch")
	var held := str(fixtures[0]["id"])
	season.set_watch(held, true)
	season.advance()
	var watch := season.start_watch(held)
	var facts := TestMatchEnvelope.finish_assisted_goal(SEED + 23,
		str(watch["home"]), str(watch["away"]))
	var report := season.report(held)
	var goals: Array = []
	var assists: Array = []
	for e in report["events"]:
		if str(e["kind"]) == "goal":
			goals.append(e)
		elif str(e["kind"]) == "assist":
			assists.append(e)
	assert_eq(goals.size(), 1, "the watched goal left the report")
	assert_eq(assists.size(), 1, "the watched goal lost the assist that made it")
	assert_eq(str(assists[0]["player_id"]), str(facts["helper_key"]),
		"the report gives the assist to the wrong man")
	assert_eq(int(assists[0]["minute"]), int(goals[0]["minute"]),
		"the assist is not on the goal's own minute")
	var lines := LeagueRoundup.lines(report)
	var painted := ""
	for row in lines:
		if LeagueRoundup.is_goal(row):
			painted = LeagueRoundup.line(row)
	assert_true(painted.ends_with("(%s)" % str(facts["helper_name"])),
		"the goal line does not name the helper: " + painted)
	var line := LeagueLedger.player_line(str(facts["helper_key"]))
	assert_gte(int(line.get("assists", 0)), 1, "the season line dropped the assist")


func test_the_season_walks_to_a_complete_round_robin() -> void:
	_ledger_play_remaining()
	assert_eq(season.matches_remaining(), 0, "the season could not be finished")
	assert_eq(str(season.state()["status"]), "complete", "the season did not close")
	var table: Array = season.state()["table"]
	var played := 0
	for row in table:
		played += int(row["played"])
		assert_eq(int(row["played"]), 38, "%s did not play 38 games" % row["club_id"])
		assert_eq(int(row["home_played"]), 19, "%s did not play 19 at home" % row["club_id"])
		assert_eq(int(row["away_played"]), 19, "%s did not play 19 away" % row["club_id"])
		assert_eq(int(row["home_won"]) + int(row["away_won"]), int(row["won"]),
			"%s lost a win in the side split" % row["club_id"])
		assert_eq(int(row["home_drawn"]) + int(row["away_drawn"]), int(row["drawn"]),
			"%s lost a draw in the side split" % row["club_id"])
		assert_eq(int(row["home_lost"]) + int(row["away_lost"]), int(row["lost"]),
			"%s lost a defeat in the side split" % row["club_id"])
	assert_eq(played, 760, "the table does not hold two appearances per fixture")


func test_the_clock_stops_once_the_round_robin_is_complete() -> void:
	assert_eq(season.record.fixtures.unplayed(), 0, "the season still has fixtures to play")
	assert_eq(season._next_date(str(season.save.current_date())), "",
		"the clock planned another day after the last fixture")

func test_the_podium_reads_the_saved_rules() -> void:
	var summary: Dictionary = season.summary()
	assert_false(summary.is_empty(), "a finished season has no summary")
	assert_eq(str(summary["champion"]["club"]), str(season.state()["table"][0]["club_name"]), "the champion is not top")
	assert_eq(str(summary["runner_up"]["club"]), str(season.state()["table"][1]["club_name"]), "the runner-up is not second")
	assert_eq((summary["europe"] as Array).size(), 6, "the v1 European cut is not six")
	assert_eq((summary["relegated"] as Array).size(), 3, "the drop is not three clubs")
	assert_eq(int((summary["relegated"] as Array)[0]["position"]), 18, "the drop does not start at 18th")
	assert_gte((summary["top_scorers"] as Array).size(), 1, "the season has no scorers")
	var champion_points := int(summary["champion"]["points"])
	var second_points := int(summary["runner_up"]["points"])
	assert_gte(champion_points, second_points, "the champion is behind the runner-up")

func test_a_finished_season_reopens_on_the_podium() -> void:
	var slug := str(season.save.slug)
	season.close()
	var reopened := LeagueSeason.open(slug)
	assert_not_null(reopened, "the finished season did not reopen")
	assert_eq(str(reopened.state()["status"]), "complete", "the reopened season lost its status")
	assert_false(reopened.summary().is_empty(), "the reopened season lost its podium")
	assert_eq(reopened.advance()["complete"], true, "a finished season played on")
	season = reopened

func test_the_encyclopedia_reads_the_live_table() -> void:
	var rows := PLRepositorySeason.shared().table()
	assert_eq(rows.size(), 20, "the repository table is short while a save is open")
	assert_eq(int(rows[0]["position"]), 1, "the live table has no positions")
	assert_true(rows[0].has("club_name"), "the live table lost its club labels")
	var mine := season.record.standings.table()
	assert_eq(str(rows[0]["club_id"]), str(mine[0]["club_id"]), "the repository is not reading the save")

func test_a_lonely_season_object_is_safe() -> void:
	var lonely := LeagueSeason.new()
	assert_true(lonely.state().is_empty(), "an unopened season reported state")
	assert_eq(lonely.plan().size(), 0, "an unopened season planned fixtures")
	assert_true(lonely.report("nope").is_empty(), "an unopened season produced a report")
	assert_true(lonely.summary().is_empty(), "an unopened season produced a podium")
	assert_true(lonely.start_watch("nope").is_empty(), "an unopened season started a watch")
	assert_eq(lonely.matches_remaining(), 0, "an unopened season has matches")
	assert_false(bool(lonely.advance().get("ok", false)), "an unopened season advanced")
	lonely.close()


func test_the_season_chain_inherits_each_layer_and_shares_its_roots() -> void:
	var lonely := LeagueSeason.new()
	assert_true(lonely is LeagueSeasonCore, "the leaf is not a core season")
	assert_true(lonely is LeagueSeasonClock, "the leaf is not a clock layer")
	assert_true(lonely is LeagueSeasonStateDoor, "the leaf is not a state door")
	assert_true(lonely is LeagueSeasonInterest, "the leaf is not an interest layer")
	assert_true(lonely is LeagueSeasonReport, "the leaf is not a report layer")
	assert_true(LeagueSeasonCore.new() is LeagueSeasonCore, "the core layer did not construct")
	assert_true(LeagueSeasonClock.new() is LeagueSeasonCore, "the clock layer did not inherit")
	assert_true(LeagueSeasonStateDoor.new() is LeagueSeasonCore, "the state door did not inherit")
	assert_true(LeagueSeasonInterest.new() is LeagueSeasonCore, "the interest layer did not inherit")
	assert_true(LeagueSeasonReport.new() is LeagueSeasonCore, "the report layer did not inherit")
	assert_true(season is LeagueSeasonCore, "a created season is not a core instance")
	assert_eq(LeagueSeasonCore.active, LeagueSeason.active,
		"the chain layers do not share the active season")
	assert_true(LeagueSeason.active is LeagueSeason, "the active season is not the leaf")
	assert_eq(LeagueSeasonCore.COMPETITION_ORDER, LeagueSeason.COMPETITION_ORDER,
		"the chain layers do not share the competition order")


func test_chain_layers_open_interest_and_report_guards() -> void:
	var lonely := LeagueSeason.new()
	lonely.roll_clock()
	assert_false(lonely.set_interest("ENG-ARS1", true), "an unopened season followed a club")
	assert_false(lonely.set_player_interest("P1", true), "an unopened season starred a player")
	assert_true(lonely.goal_clip("fx", 0).is_empty(), "an unopened season returned a goal clip")
	assert_true(season.report("missing-fixture").is_empty(), "an unknown fixture returned a report")
	assert_true(season.goal_clip("", 0).is_empty(), "an empty fixture id returned a goal clip")
	assert_true(season.goal_clip("missing-fixture", 0).is_empty(),
		"an unknown fixture returned a goal clip")
	season.cancel_watch()
	season.capture_goal({})
	assert_false(season.set_interest("NO-SUCH-CLUB", true), "an unknown club was followed")
	assert_true(season.set_interest("ENG-ARS1", true), "a valid club was not followed")
	assert_true(season.set_interest("ENG-ARS1", false), "unfollowing a club failed")
	assert_false(season.set_player_interest("NO-SUCH-PLAYER", true), "an unknown player was starred")
	var player_row := PLDatabase.row("SELECT id FROM player LIMIT 1;")
	var player_id := str(player_row.get("id", ""))
	assert_false(player_id == "", "the seed has no player row")
	assert_true(season.set_player_interest(player_id, true), "a valid player was not starred")
	assert_true(season.set_player_interest(player_id, false), "un-starring failed")
	var slug := str(season.save.slug)
	season.close()
	var boot_open := LeagueSeasonBoot.open(slug)
	assert_not_null(boot_open, "LeagueSeasonBoot.open failed")
	assert_true(boot_open is LeagueSeasonCore, "LeagueSeasonBoot.open did not return a core season")
	boot_open.close()
	var core_open := LeagueSeasonCore.open(slug)
	assert_not_null(core_open, "LeagueSeasonCore.open failed")
	core_open.close()
	var clock_open := LeagueSeasonClock.open(slug)
	assert_not_null(clock_open, "LeagueSeasonClock.open failed")
	clock_open.close()
	var door_open := LeagueSeasonStateDoor.open(slug)
	assert_not_null(door_open, "LeagueSeasonStateDoor.open failed")
	door_open.close()
	var interest_open := LeagueSeasonInterest.open(slug)
	assert_not_null(interest_open, "LeagueSeasonInterest.open failed")
	interest_open.close()
	var report_open := LeagueSeasonReport.open(slug)
	assert_not_null(report_open, "LeagueSeasonReport.open failed")
	report_open.close()
	season = LeagueSeason.open(slug)
	assert_not_null(season, "reopening the season after layer open checks failed")

func test_engine_finish_without_watching_is_a_no_op() -> void:
	var before := season.record.fixtures.played()
	TestMatchEnvelope.finish_active(SEED, "ENG-MUN1", "ENG-MCI1", 1, 1)
	assert_eq(season.record.fixtures.played(), before, "an unrelated match reached the season")
	assert_eq(season.watching_fixture, "", "the season is waiting for a match nobody started")

func test_an_unknown_date_falls_back_to_the_saved_gameweek() -> void:
	assert_eq(season.matchday_of("1999-01-01"), season.save.matchday(), "an empty day lost the gameweek")


func test_every_side_total_matches_the_fixture_ledger() -> void:
	var rows: Array = season.record.standings.table()
	assert_eq(rows.size(), 20, "the table is short")
	var home := {}
	for row in PLDatabase.rows(
		"SELECT home_club_id AS club, COUNT(*) AS n, SUM(home_goals) AS gf, "
		+ "SUM(away_goals) AS ga FROM league_fixture WHERE status = 'played' "
		+ "AND competition_id = 'PL' GROUP BY home_club_id;"
	):
		home[str(row["club"])] = row
	assert_eq(home.size(), 20, "not every club has a home record")
	for row in rows:
		var club := str(row["club_id"])
		assert_true(home.has(club), "%s is missing from the fixture ledger" % club)
		var h: Dictionary = home[club]
		assert_eq(int(row["home_played"]), int(h["n"]), "%s lost home games" % club)
		assert_eq(int(row["home_gf"]), int(h["gf"]), "%s lost home goals" % club)
		assert_eq(int(row["home_ga"]), int(h["ga"]), "%s lost home goals against" % club)
		assert_eq(int(row["home_played"]) + int(row["away_played"]), int(row["played"]),
			"%s side games do not add up" % club)
		assert_eq(int(row["home_gf"]) + int(row["away_gf"]), int(row["gf"]),
			"%s side goals do not add up" % club)
		assert_eq(int(row["home_ga"]) + int(row["away_ga"]), int(row["ga"]),
			"%s side goals against do not add up" % club)


func test_opening_a_save_rebuilds_its_side_totals() -> void:
	var slug := str(season.save.slug)
	PLDatabase.execute(
		"UPDATE league_table SET home_played = 0, home_gf = 0, away_played = 0, "
		+ "away_gf = 0, away_ga = 0;")
	season.close()
	var reopened := LeagueSeason.open(slug)
	assert_not_null(reopened, "the save did not reopen")
	var rows: Array = reopened.record.standings.table()
	assert_eq(int(rows[0]["home_played"]), 19, "opening the save did not rebuild the home record")
	var home := 0
	var goals := 0
	for row in rows:
		home += int(row["home_played"])
		goals += int(row["home_gf"]) + int(row["away_gf"])
	assert_eq(home, 380, "the rebuilt home records do not add up to the fixture ledger")
	var total := PLDatabase.row(
		"SELECT SUM(home_goals) + SUM(away_goals) AS n FROM league_fixture "
		+ "WHERE status = 'played' AND competition_id = 'PL';")
	assert_eq(goals, int(total["n"]), "the rebuilt side goals are not the fixture ledger")
	season = reopened


func test_recompute_restores_a_drifted_side_record() -> void:
	var before: Array = season.record.standings.table()
	var row: Dictionary = before[0]
	PLDatabase.execute(
		"UPDATE league_table SET home_gf = 999, away_played = 0, points = 0 "
		+ "WHERE club_id = ?;", [str(row["club_id"])])
	season.record.standings.recompute()
	var found := {}
	for r in season.record.standings.table():
		if str(r["club_id"]) == str(row["club_id"]):
			found = r
	assert_false(found.is_empty(), "the drifted club vanished from the table")
	assert_eq(int(found["home_gf"]), int(row["home_gf"]), "the recompute lost the home goals")
	assert_eq(int(found["away_played"]), int(row["away_played"]), "the recompute lost the away games")
	assert_eq(int(found["points"]), int(row["points"]), "the recompute lost the points")

func test_the_rank_order_reads_points_goals_and_the_last_word() -> void:
	var rows := [
		{"club_name": "Bravo", "points": 9, "won": 3, "gf": 7, "ga": 5},
		{"club_name": "Alpha", "points": 9, "won": 2, "gf": 7, "ga": 5},
		{"club_name": "Delta", "points": 9, "won": 3, "gf": 8, "ga": 6},
		{"club_name": "Charlie", "points": 10, "won": 1, "gf": 4, "ga": 8},
	]
	rows.sort_custom(LeagueStandingsRank.rank_order())
	assert_eq(_names(rows), ["Charlie", "Delta", "Alpha", "Bravo"],
		"the default order is not points, goal difference, goals, name")
	rows.sort_custom(LeagueStandingsRank.rank_order(true))
	assert_eq(_names(rows), ["Charlie", "Delta", "Bravo", "Alpha"],
		"the wins-first order did not read wins before goal difference")
	assert_eq(LeagueStandingsRank.goal_difference({"gd": 4, "gf": 0, "ga": 9}), 4,
		"a precomputed goal difference was not read")
	assert_eq(LeagueStandingsRank.goal_difference({"gf": 5, "ga": 2}), 3,
		"the goal difference was not derived from goals")


func test_the_outcome_classifies_a_result_once() -> void:
	assert_eq(int(LeagueStandingsRank.outcome(2, 1)["won"]), 1, "a win was not read as a win")
	assert_eq(int(LeagueStandingsRank.outcome(2, 1)["drawn"]), 0, "a win was read as a draw")
	assert_eq(int(LeagueStandingsRank.outcome(1, 1)["drawn"]), 1, "a draw was not read as a draw")
	assert_eq(int(LeagueStandingsRank.outcome(0, 3)["lost"]), 1, "a loss was not read as a loss")


func test_the_table_builder_tallies_fixtures_once() -> void:
	var rules := LeagueRulesTemplates.defaults()
	var rows := LeagueStandingsRank.table_from_fixtures(["A", "B", "C"], [
		{"home_club_id": "A", "away_club_id": "B", "home_goals": 2, "away_goals": 1},
		{"home_club_id": "B", "away_club_id": "A", "home_goals": 0, "away_goals": 0},
		{"home_club_id": "A", "away_club_id": "ZZ", "home_goals": 9, "away_goals": 0},
	], rules, false, LeagueStandingsRank.by_club_id)
	assert_eq(rows.size(), 3, "the builder invented or dropped a club")
	assert_eq(str(rows[0]["club_id"]), "A", "the builder did not rank the leader first")
	assert_eq(int(rows[0]["points"]), 4, "the builder lost the leader's points")
	assert_eq(int(rows[0]["played"]), 2, "the builder counted an unknown club's fixture")
	assert_eq(int(rows[2]["position"]), 3, "the builder did not number the tail last")


func test_the_shared_tally_keeps_total_and_side_records() -> void:
	var rules := LeagueRulesTemplates.defaults()
	var acc := {"A": {"played": 0, "won": 0, "drawn": 0, "lost": 0, "gf": 0, "ga": 0,
		"points": 0, "home_played": 0, "home_won": 0, "home_drawn": 0, "home_lost": 0,
		"home_gf": 0, "home_ga": 0}}
	LeagueStandingsRank.tally(acc, "A", 2, 1, rules, "home")
	LeagueStandingsRank.tally(acc, "A", 0, 0, rules, "home")
	LeagueStandingsRank.tally(acc, "A", 1, 3, rules, "home")
	LeagueStandingsRank.tally(acc, "missing", 1, 0, rules)
	var s: Dictionary = acc["A"]
	assert_eq(int(s["played"]), 3, "the tally lost a fixture")
	assert_eq(int(s["won"]), 1, "the tally lost a win")
	assert_eq(int(s["drawn"]), 1, "the tally lost a draw")
	assert_eq(int(s["lost"]), 1, "the tally lost a loss")
	assert_eq(int(s["gf"]), 3, "the tally lost goals for")
	assert_eq(int(s["ga"]), 4, "the tally lost goals against")
	assert_eq(int(s["points"]), 4, "the tally lost its points")
	assert_eq(int(s["home_played"]), 3, "the tally lost the home record")
	assert_eq(int(s["home_won"]), 1, "the tally lost a home win")
	assert_eq(int(s["home_drawn"]), 1, "the tally lost a home draw")
	assert_eq(int(s["home_lost"]), 1, "the tally lost a home loss")
	assert_eq(int(s["home_gf"]), 3, "the tally lost home goals for")
	assert_eq(int(s["home_ga"]), 4, "the tally lost home goals against")
	assert_false(acc.has("missing"), "the tally invented an unlisted club")


func test_the_split_lock_bands_and_points_are_read_from_meta() -> void:
	var rows: Array = [
		{"club_id": "A", "club_name": "Alpha", "points": 3, "won": 1, "gf": 4, "ga": 6},
		{"club_id": "B", "club_name": "Bravo", "points": 20, "won": 6, "gf": 16, "ga": 8},
		{"club_id": "C", "club_name": "Charlie", "points": 10, "won": 3, "gf": 9, "ga": 9},
		{"club_id": "D", "club_name": "Delta", "points": 30, "won": 10, "gf": 24, "ga": 4},
	]
	var ordered := LeagueStandingsLocks.half_locked("SPL", rows, {"top": ["D"], "bottom": ["C"]})
	var ids: Array = []
	for row in ordered:
		ids.append(str((row as Dictionary)["club_id"]))
	assert_eq(ids, ["D", "C", "B", "A"], "the split lock did not keep the bands in order")
	assert_eq(int((ordered[3] as Dictionary)["position"]), 4,
		"the split lock lost its tail position")
	var bands := LeagueStandingsLocks.half_locked("GSL", rows.duplicate(true),
		{"championship": ["A"], "europe": ["B"], "relegation": ["D"]})
	ids = []
	for row in bands:
		ids.append(str((row as Dictionary)["club_id"]))
	assert_eq(ids, ["A", "B", "D", "C"], "the championship bands did not hold their clubs")
	var lock := {"top": ["D"], "bottom": ["C"]}
	season.save.put_meta("spl_split_lock", JSON.stringify(lock))
	assert_eq(LeagueStandingsLocks.lock_of(season.save, "SPL"), lock,
		"the Scottish split lock was not read from the save")
	season.save.put_meta("spl_split_lock", "")
	assert_true(LeagueStandingsLocks.lock_of(season.save, "SPL").is_empty(),
		"an empty split lock read as a band")
	assert_true(LeagueStandingsLocks.lock_of(season.save, "PL").is_empty(),
		"a league without a split lock read one")
	assert_true(LeagueStandingsLocks.lock_of(null, "SPL").is_empty(),
		"a missing save read a split lock")
	var acc := {"A|GSL": {"points": 10}}
	season.save.put_meta("slg_split_lock", JSON.stringify({"pts_delta": {"A": -2, "Z": -4}}))
	LeagueStandingsLocks.apply_points(season.save, acc)
	assert_eq(int((acc["A|GSL"] as Dictionary)["points"]), 8,
		"the Greek split lock did not apply its points delta")
	season.save.put_meta("slg_split_lock", "")


func test_the_standings_facade_keeps_the_public_rank_helpers() -> void:
	var rules := LeagueRulesTemplates.defaults()
	var acc := {"A": {"played": 0, "won": 0, "drawn": 0, "lost": 0, "gf": 0, "ga": 0,
		"points": 0}}
	LeagueStandings.tally(acc, "A", 1, 0, rules)
	assert_eq(int((acc["A"] as Dictionary)["points"]), 3, "the facade lost its tally")
	var rows := LeagueStandings.table_from_fixtures(["A"], [], rules, false,
		LeagueStandings.by_club_id)
	assert_eq(rows.size(), 1, "the facade lost the table builder")
	rows.sort_custom(LeagueStandings.rank_order(false, LeagueStandings.by_name))
	assert_eq(LeagueStandings.order_sql(""), LeagueStandingsOrder.sql(""),
		"the facade drifted from the canonical order")
	assert_false(LeagueStandings.wins_before_gd("PL"), "the facade misread wins_first")


func _names(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary)["club_name"]))
	return out


func _advance_to_fixtures() -> Array:
	var guard := 0
	while guard < 400:
		var fixtures: Array = []
		for fx in season.plan():
			if str(fx["status"]) != "played":
				fixtures.append(fx)
		if not fixtures.is_empty():
			return fixtures
		if season.record.fixtures.unplayed() == 0:
			break
		season.advance()
		guard += 1
	return []


func _play_until(rounds: int) -> void:
	if season.record.fixtures.completed_matchdays() >= rounds:
		return
	_ledger_play_matchdays(rounds)


func _ledger_play_matchdays(rounds: int) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE status <> 'played' AND matchday <= ?;", [rounds]):
		_ledger_score_row(row)
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	_sync_clock_to_unplayed()


func _ledger_play_remaining() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE status <> 'played';"):
		_ledger_score_row(row)
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	if season.record.fixtures.unplayed() == 0:
		season.save.set_status("complete")


func _ledger_score_row(row: Dictionary) -> void:
	var home := str(row["home_club_id"])
	var away := str(row["away_club_id"])
	var hg := 2 if home < away else 0
	var ag := 2 if away < home else 0
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
		+ "WHERE id = ?;", [hg, ag, str(row["id"])])


func _sync_clock_to_unplayed() -> void:
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
	if row.get("d", null) == null:
		season.save.set_status("complete")
		return
	var date := str(row["d"])
	season.save.set_date(date)
	season.save.set_matchday(season.matchday_of(date))


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _tff_fixture(id: String, home: String, away: String, hg: int, ag: int,
		kind: String = "") -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, stage, result_kind) "
		+ "VALUES (?, 'TSL', 1, '2027-01-01', ?, ?, ?, ?, 'played', '', ?);",
		[id, home, away, hg, ag, kind])


func _tff_clear() -> void:
	PLDatabase.execute("DELETE FROM league_fixture WHERE id LIKE 'test-h2h-%';")
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id = 'TSL';")


func test_tff_head_to_head_orders_a_finished_tie_and_falls_back_mid_season() -> void:
	var clubs := PLDatabase.rows(
		"SELECT id, name FROM club WHERE competition_id = 'TSL' AND stub = 0 ORDER BY name LIMIT 3;")
	assert_eq(clubs.size(), 3, "the seed lacks three Super Lig clubs")
	var a := str(clubs[0]["id"])
	var b := str(clubs[1]["id"])
	var c := str(clubs[2]["id"])
	var rows: Array = [
		{"club_id": a, "club_name": str(clubs[0]["name"]), "points": 12, "gf": 4, "ga": 6},
		{"club_id": b, "club_name": str(clubs[1]["name"]), "points": 12, "gf": 5, "ga": 5},
		{"club_id": c, "club_name": str(clubs[2]["name"]), "points": 12, "gf": 8, "ga": 4},
	]
	_tff_clear()
	_tff_fixture("test-h2h-ab1", a, b, 2, 0)
	_tff_fixture("test-h2h-ab2", b, a, 0, 2)
	_tff_fixture("test-h2h-bc1", b, c, 2, 0)
	_tff_fixture("test-h2h-bc2", c, b, 0, 2)
	_tff_fixture("test-h2h-ac1", a, c, 1, 0)
	_tff_fixture("test-h2h-ac2", c, a, 0, 1)
	var sorted := TffHeadToHead.sort_table("TSL", rows, {})
	assert_eq(_tff_ids(sorted), [a, b, c], "the head-to-head mini-table did not order the tie")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, played, gf, ga, points) "
		+ "VALUES (?, 'TSL', 2, ?, ?, ?);", [a, 4, 6, 12])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, played, gf, ga, points) "
		+ "VALUES (?, 'TSL', 2, ?, ?, ?);", [b, 5, 5, 12])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, played, gf, ga, points) "
		+ "VALUES (?, 'TSL', 2, ?, ?, ?);", [c, 8, 4, 12])
	var table := season.record.standings.table("TSL")
	assert_eq(_tff_ids(table), [a, b, c], "the standings table did not apply the head-to-head order")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'test-h2h-ac2';")
	var mid := TffHeadToHead.sort_table("TSL", rows, {})
	assert_eq(_tff_ids(mid), [c, b, a], "mid-season did not fall back to overall goal difference")
	_tff_clear()
	_tff_fixture("test-h2h-draw1", a, b, 0, 0)
	_tff_fixture("test-h2h-draw2", b, a, 0, 0)
	_tff_fixture("test-h2h-forfeit", c, b, 3, 0, "forfeit")
	var equal: Array = [
		{"club_id": a, "club_name": str(clubs[0]["name"]), "points": 10, "gf": 5, "ga": 5},
		{"club_id": b, "club_name": str(clubs[1]["name"]), "points": 10, "gf": 5, "ga": 5},
	]
	var forfeit_sorted := TffHeadToHead.sort_table("TSL", equal, {})
	assert_eq(_tff_ids(forfeit_sorted), [a, b], "fewer forfeit losses did not break the tie")
	_tff_clear()


func _tff_ids(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(str((raw as Dictionary).get("club_id", "")))
	return out


func test_greek_head_to_head_uses_regular_season_finish_and_stays_in_band() -> void:
	var clubs := PLDatabase.rows(
		"SELECT id, name FROM club WHERE competition_id = 'GSL' AND stub = 0 ORDER BY name LIMIT 3;")
	assert_eq(clubs.size(), 3, "the seed lacks three Super League 1 clubs")
	var a := str(clubs[0]["id"])
	var b := str(clubs[1]["id"])
	var c := str(clubs[2]["id"])
	PLDatabase.execute("DELETE FROM league_fixture WHERE id LIKE 'test-gre-%';")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, stage, result_kind) "
		+ "VALUES ('test-gre-ab1', 'GSL', 1, '2027-01-01', ?, ?, 1, 1, 'played', '', '');", [a, b])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, stage, result_kind) "
		+ "VALUES ('test-gre-ba2', 'GSL', 2, '2027-01-08', ?, ?, 1, 1, 'played', '', '');", [b, a])
	var rows: Array = [
		{"club_id": a, "club_name": str(clubs[0]["name"]), "points": 10, "gf": 20, "ga": 15},
		{"club_id": b, "club_name": str(clubs[1]["name"]), "points": 10, "gf": 10, "ga": 9},
	]
	var seats := {b: 1, a: 2}
	var sorted := TffHeadToHead.sort_table("GSL", rows, LeagueRulesTemplates.template("GSL"), seats)
	assert_eq(str((sorted[0] as Dictionary)["club_id"]), b,
		"the regular-season finish did not break the tied Greek head-to-head")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, stage, result_kind) "
		+ "VALUES ('test-gre-cb1', 'GSL', 1, '2027-01-01', ?, ?, 1, 1, 'played', '', '');", [c, b])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, stage, result_kind) "
		+ "VALUES ('test-gre-bc2', 'GSL', 2, '2027-01-08', ?, ?, 1, 1, 'played', '', '');", [b, c])
	var tie: Array = [
		{"club_id": a, "club_name": str(clubs[0]["name"]), "points": 10, "gf": 1, "ga": 9},
		{"club_id": b, "club_name": str(clubs[1]["name"]), "points": 10, "gf": 5, "ga": 5},
		{"club_id": c, "club_name": str(clubs[2]["name"]), "points": 10, "gf": 9, "ga": 1},
	]
	var lock := {"championship": [a], "europe": [b, c], "relegation": []}
	var locked := TffHeadToHead.sort_locked("GSL", tie, LeagueRulesTemplates.template("GSL"), lock)
	assert_eq(str((locked[0] as Dictionary)["club_id"]), a,
		"head-to-head sorting crossed into the championship band")
	assert_eq(str((locked[1] as Dictionary)["club_id"]), b,
		"the regular-season finish did not order the tied European band")
	var two: Array = [
		{"club_id": a, "club_name": str(clubs[0]["name"]), "points": 10, "gf": 5, "ga": 5},
		{"club_id": b, "club_name": str(clubs[1]["name"]), "points": 10, "gf": 5, "ga": 5},
	]
	var scottish := TffHeadToHead.sort_locked("SPL", two,
		LeagueRulesTemplates.template("SPL"), {"top": [a], "bottom": [b]})
	assert_eq(scottish.size(), 2, "the two-band locked sort dropped rows")
	assert_gte(season.record.standings.table().size(), 1, "the combined table is empty")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id LIKE 'test-gre-%';")


func test_the_czech_tier_templates_and_projection_are_shipped() -> void:
	var cz1 := LeagueRulesTemplates.template("CZ1")
	assert_eq(int(cz1.get("clubs", 0)), 16, "Chance Liga template is not sixteen clubs")
	assert_eq(int(cz1.get("matchdays", 0)), 35, "Chance Liga template is not 35 matchdays")
	assert_eq(int(cz1.get("split_after", 0)), 30, "Chance Liga template lost its MD 30 split")
	assert_eq(cz1.get("split_bands", []), [6, 4, 6], "Chance Liga template bands changed")
	assert_eq(int(cz1.get("relegation_places", 0)), 1, "Chance Liga template drops one")
	assert_eq(int(cz1.get("relegation_playoff_places", 0)), 2,
		"Chance Liga template barrage band changed")
	assert_true(bool(cz1.get("h2h_tiebreak", false)), "Chance Liga template lost head-to-head")
	var cz2 := LeagueRulesTemplates.template("CZ2")
	assert_eq(int(cz2.get("clubs", 0)), 16, "Chance Národní Liga template is not sixteen clubs")
	assert_eq(int(cz2.get("matchdays", 0)), 30, "Chance Národní Liga template is not 30 matchdays")
	assert_eq(int(cz2.get("promotion_places", 0)), 1, "Chance Národní Liga template promotes one")
	assert_eq(int(cz2.get("promotion_playoff_places", 0)), 2,
		"Chance Národní Liga template barrage band changed")
	assert_eq(int(cz2.get("floor_places", 0)), 2, "Chance Národní Liga template floor changed")
	assert_eq(str(cz2.get("playoff_format", "")), "czech_barrage",
		"Chance Národní Liga bracket changed")
	assert_true(bool(cz2.get("h2h_tiebreak", false)),
		"Chance Národní Liga template lost head-to-head")
	assert_true(LeaguePyramidLinks.is_shipped("CZ1"),
		"Chance Liga is not a shipped tier")
	assert_true(LeaguePyramidLinks.is_shipped("CZ2"),
		"Chance Národní Liga is not a shipped tier")


func test_the_boot_facade_routes_through_the_fixture_steps() -> void:
	var rules := LeagueRulesTemplates.defaults()
	assert_eq(LeagueSeasonBoot.build_fixtures("generated", rules, 17, "PL"),
		LeagueSeasonFixtureSteps.build_fixtures("generated", rules, 17, "PL"),
		"the boot facade built other fixtures than its steps")
	assert_eq(LeagueSeasonBoot.known_competitions(["PL"]),
		LeagueSeasonSteps.known_competitions(["PL"]),
		"the boot facade listed other competitions than its steps")
	assert_eq(LeagueSeasonBoot.regions_of(["PL", "J1L"]),
		LeagueSeasonSteps.regions_of(["PL", "J1L"]),
		"the boot facade listed other regions than its steps")
	var regions := LeagueSeasonSteps.regions_of(["PL", "J1L"])
	assert_true(bool(regions.get("europe", false)), "the steps lost Europe's region")
	assert_true(bool(regions.get("asia_oceania", false)), "the steps lost Asia's region")
	assert_eq(LeagueSeasonSteps.regions_of(["XX"]), {}, "an unknown country claimed a region")


func test_the_fixture_steps_route_start_mode_and_report_missing() -> void:
	var ctx := {"saved_mode": "generated", "seed": 29, "season_start": "europe",
		"first": "", "built": [], "rules_map": {}, "align": {}}
	var out := LeagueSeasonFixtureSteps.build_for_context(ctx, "PL", 0)
	assert_true(bool(out.get("ok", false)), "the started context built no fixtures")
	assert_true(bool((ctx["align"] as Dictionary).has("PL")), "the context dropped its alignment")
	assert_false((ctx["built"] as Array).is_empty(), "the context dropped its built fixtures")
	var missing := LeagueSeasonFixtureSteps.build_for_context(ctx, "NOPE", 1)
	assert_false(bool(missing.get("ok", true)), "an unknown competition built fixtures")
	assert_true(str(missing.get("error", "")).contains("NOPE"), "the error lost the competition")
	var swiss := LeagueSeasonFixtureSteps.build_fixtures("generated",
		LeagueRulesTemplates.defaults("generated", "", "SSL"), 31, "SSL")
	assert_false(swiss.is_empty(), "the Swiss route built no fixtures")
	var zoned := LeagueSeasonFixtureSteps.build_fixtures("generated",
		LeagueRulesTemplates.defaults("generated", "", "APD"), 37, "APD")
	assert_false(zoned.is_empty(), "the zoned route built no fixtures")


func test_the_boot_steps_cover_custom_refs_and_group_routes() -> void:
	assert_true(LeagueSeasonFixtureSteps.is_custom_ref("custom:abc"),
		"a custom prefix was not custom")
	assert_false(LeagueSeasonFixtureSteps.is_custom_ref("PL"), "a shipped league looked custom")
	assert_false(LeagueSeasonFixtureSteps.is_custom_ref("NOPE"),
		"an unknown id looked custom")
	assert_true(LeagueSeasonFixtureSteps.is_custom_ref({"doc": {}}),
		"a document was not custom")
	assert_false(LeagueSeasonFixtureSteps.is_custom_ref({}), "an empty row looked custom")
	assert_true(LeagueSeasonCustom.is_custom_ref("custom:abc"), "a custom prefix was not custom")
	assert_false(LeagueSeasonCustom.is_custom_ref("PL"), "a shipped league looked custom")
	assert_false(LeagueSeasonCustom.is_custom_ref("NOPE"), "an unknown id looked custom")
	assert_true(LeagueSeasonCustom.is_custom_ref({"doc": {}}), "a document was not custom")
	assert_false(LeagueSeasonCustom.is_custom_ref({}), "an empty row looked custom")
	var missing_rules := LeagueSeasonCustom.rules_for({}, "custom:missing", "generated")
	assert_eq(int(missing_rules.get("clubs", -1)),
		int(LeagueRulesTemplates.defaults("generated", "", "custom:missing").get("clubs", -2)),
		"a custom league without a document lost its default rules")
	var doc := {"id": "doc-only", "rules": {"clubs": 7}}
	var doc_rules := LeagueSeasonCustom.rules_for(
		{"custom_docs": [{"id": "doc-only", "doc": doc}]}, "custom:doc-only", "generated")
	assert_eq(int(doc_rules.get("clubs", 0)), 7,
		"a custom league document was not applied to its rules")
	var prepared := LeagueSeasonCustom.prepare(
		{"competitions": ["PL", "custom:missing"], "custom_competitions": []})
	assert_false(bool(prepared.get("ok", true)), "a missing custom league was accepted")
	var every := LeagueSeasonSteps._off_countries(["__none__"])
	assert_gt(every.size(), 1, "the cup countries were not listed")
	var first := str(every[0])
	var off := LeagueSeasonSteps._off_countries([first])
	assert_eq(off.size(), every.size() - 1, "the off list lost a country")
	assert_false(off.has(first), "an enabled country was closed")
	assert_eq(LeagueSeasonSteps._off_countries([]), [], "an empty list closed every country")
	var grouped := {"groups": 2, "matchdays": 6, "season_start": "2026-08-21",
		"season_end": "2027-05-30", "midweek_matchdays": 6}
	var fixtures := LeagueSeasonBoot.build_fixtures("generated", grouped, 11, "PL")
	assert_gt(fixtures.size(), 0, "the grouped fixture route built nothing")
	PLDatabase.execute("DELETE FROM group_member WHERE competition_id = 'TESTG';")
	LeagueSeasonFixtureSteps.write_groups("TESTG", [["TEST-A"], ["TEST-B"]])
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM group_member WHERE competition_id = 'TESTG';").get("n", 0)),
		2, "the group writer lost its members")
	PLDatabase.execute("DELETE FROM group_member WHERE competition_id = 'TESTG';")


func test_a_custom_league_builds_fixtures_from_its_members() -> void:
	var cid := CustomCompetitionSchema.CUSTOM_PREFIX + "test-standalone"
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 4;"):
		clubs.append([cid, str(row["id"]), "member"])
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id = ?;", [cid])
	LeagueMembership.add_roles(clubs)
	var rules := {"clubs": 4, "matchdays": 6, "season_start": "2026-08-21",
		"season_end": "2027-05-30", "midweek_matchdays": 0}
	var fixtures := LeagueSeasonBoot.build_fixtures("generated", rules, 13, cid)
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id = ?;", [cid])
	assert_eq(fixtures.size(), 12, "a custom league of home-elsewhere members built no season")
	assert_eq(LeagueSeasonBoot.build_fixtures("generated", rules, 13, cid), [],
		"a custom league without members invented fixtures")


func test_the_boot_steps_install_a_custom_competition() -> void:
	TestCustomCompetitionFixture.setup()
	var out := TestCustomCompetitionFixture.attached_case()
	assert_true(bool(out.get("created", false)), str(out.get("error", "")))
	assert_true(bool(out.get("active", false)), "the custom competition did not join the save")
	var failed := LeagueSeasonSteps._fail({}, "boom")
	assert_false(bool(failed.get("ok", true)), "a failed step reported success")
	assert_eq(str(failed.get("error", "")), "boom", "a failed step lost its message")
	var job := LeagueBusyJob.new()
	var bad := LeagueSeasonSteps.begin({"name": "Broken Custom", "calendar_mode": "generated",
		"seed": 7, "competitions": [{"doc": {}}], "cups": false, "countries": [],
		"uefa": false, "conmebol": false, "afc": false, "placements": [],
		"custom_competitions": [], "built": [], "rules_map": {}, "first": "",
		"slug": "", "season": null}, job)
	assert_false(bool(bad.get("ok", false)), "a broken custom competition was accepted")
	TestCustomCompetitionFixture.teardown()


func test_a_new_world_save_runs_all_64_leagues_full_first() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var job := LeagueSeasonBoot.begin_create("World Save", "generated", "", SEED,
		["CH"], false, [], true, false, "europe", [], false, [], true)
	var made: Variant = job.run_to_end()
	assert_false(job.failed, "the world creation failed: %s" % job.error)
	var world = made
	assert_not_null(world, "the world creation returned no season")
	if world == null:
		return
	var save = world.save
	assert_eq(save.competition_ids().size(), LeagueWorld.shipped_leagues().size(),
		"the new save did not run every shipped league")
	assert_eq(LeagueWorld.shipped_leagues().size(), 64, "the shipped league set changed shape")
	assert_eq(save.full_competition_ids(), ["PL", "CH"],
		"the Full set did not close up the chosen floor")
	assert_eq(str(save.competition_ids()[0]), "PL", "the save did not lead with a Full league")
	assert_true(save.is_fast("L1") and save.is_fast("BSA") and save.is_fast("LL"),
		"an unselected league was not Fast")
	var seen_fast := false
	for cid in save.competition_ids():
		if save.is_fast(str(cid)):
			seen_fast = true
		else:
			assert_false(seen_fast, "a Full league sat after a Fast league")
	var rows: Array = PLDatabase.rows(
		"SELECT competition_id, position, detail, pending_detail FROM save_competition "
		+ "WHERE active = 1 ORDER BY position;")
	assert_eq(rows.size(), 64, "the save_competition rows did not cover the world")
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		assert_eq(int(row["position"]), i, "save_competition positions were not contiguous")
		assert_eq(str(row["pending_detail"]), "", "a new save queued a detail switch")
		var detail := str(row["detail"])
		assert_true(detail == "full" or detail == "fast", "a row stored an invalid detail")
	assert_true(world.record.fixtures.all(-1, "BSA").size() > 0,
		"a Fast league built no fixtures")
	var early := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' "
		+ "AND kickoff < (SELECT value FROM save_meta WHERE key = 'opening_date');")
	assert_eq(int(early.get("n", -1)), 0, "an unplayed fixture sat before the opening date")
	var summary := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE summary_only = 1 "
		+ "AND kickoff < (SELECT value FROM save_meta WHERE key = 'opening_date');")
	assert_true(int(summary.get("n", 0)) > 0, "pre-start Fast fixtures were not caught up")
	world.close()


func test_a_world_save_refuses_zero_full_leagues() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var job := LeagueSeasonBoot.begin_create("No Full", "generated", "", SEED,
		[], false, [], false, false, "europe", [], false, [], true)
	var made: Variant = job.run_to_end()
	assert_true(job.failed, "a world save with zero Full leagues was created")
	assert_null(made, "a failed world save still returned a season")
	assert_eq(job.error, "Pick at least one nation for Full Simulation.",
		"the zero-Full refusal lost its plain-English reason")


func test_a_world_save_marks_installed_custom_leagues_full() -> void:
	TestCustomCompetitionFixture.setup()
	var example_id := str(TestCustomCompetitionFixture.example["id"])
	var job := LeagueSeasonBoot.begin_create("World Custom", "generated", "",
		TestCustomCompetitionFixture.SEED, ["PL"], false, [], true, false, "europe",
		[], false, [example_id], true)
	var made: Variant = job.run_to_end()
	assert_false(job.failed, "the custom world creation failed: %s" % job.error)
	var world = made
	assert_not_null(world, "the custom world creation returned no season")
	if world != null:
		var save = world.save
		var custom_id := TestCustomCompetitionFixture.custom_id
		assert_true(save.actives.has(custom_id), "the custom league missed the world save")
		assert_true(save.is_full(custom_id), "the custom league did not run in Full detail")
		assert_eq(save.full_competition_ids(), ["PL", custom_id],
			"the custom league did not sit after the shipped Full leagues")
		assert_eq(save.competition_ids().size(), 65, "the world lost a competition")
		var custom_at: int = save.actives.find(custom_id)
		var fast_at: int = save.actives.find("BSA")
		assert_true(custom_at >= 0 and fast_at >= 0 and custom_at < fast_at,
			"a Fast league sat before the custom Full league")
		world.close()
	TestCustomCompetitionFixture.teardown()
