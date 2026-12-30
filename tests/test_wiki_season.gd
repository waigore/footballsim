extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_wiki_season")
var CACHE_DIR := TestScratch.dir("cache_test_wiki_season")


class StubBuilderTable extends RefCounted:
	var league_tab := ""
	var detail_filter := "all"
	var tab_scroll := 0.0


class StubBuilderBook extends RefCounted:
	var table := StubBuilderTable.new()


class StubBuilderSheets extends RefCounted:
	var book := StubBuilderBook.new()


class StubBuilderScreen extends RefCounted:
	var season = null
	var touch := false
	var sheets := StubBuilderSheets.new()

const SEED := 2027
const CLUB := "ENG-MUN1"
const DAY1 := "wiki_day1.sqlite"
const DAY2 := "wiki_day2.sqlite"
const DAY4 := "wiki_day4.sqlite"
const ACADEMY_SEED := 8418
const ACADEMY_DATE := "2026-08-20"
const ACADEMY_STAGE := "academy_pristine.sqlite"
const FAST_STAGE := "wiki_fast_pristine.sqlite"

var season: LeagueSeasonReport = null
var pristine_ready := false
var wiki = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonReport.create("_wiki_pristine", "generated", "", SEED)
	assert_not_null(built, "the wiki pristine season was not created")
	FriendliesMint._clear()
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var first_league := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = 'PL';").get(
		"d", ""))
	assert_true(first_league != "", "the wiki pristine calendar has no Premier League day")
	built.save.set_date(first_league)
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.advance()
	TestSeasonMint.snapshot(built, SAVE_DIR, DAY1)
	built.advance()
	TestSeasonMint.snapshot(built, SAVE_DIR, DAY2)
	built.advance()
	TestSeasonMint.snapshot(built, SAVE_DIR, DAY4)
	built.close()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var academy := LeagueSeasonReport.create("_academy_pristine", "generated", "fixture_days",
		ACADEMY_SEED, ["PL"], false)
	assert_not_null(academy, "the academy UI pristine was not created")
	TestSeasonMint.snapshot(academy, SAVE_DIR, ACADEMY_STAGE)
	academy.close()
	var fast = LeagueSeasonReport.create("_wiki_fast_pristine", "generated", "", SEED,
		["PL", "LL"])
	assert_not_null(fast, "the wiki fast pristine was not created")
	PLDatabase.execute(
		"UPDATE save_competition SET detail = 'fast' WHERE competition_id = 'LL';")
	fast.save.reload()
	TestSeasonMint.snapshot(fast, SAVE_DIR, FAST_STAGE)
	fast.close()
	pristine_ready = true
	wiki = Control.new()
	wiki.set_script(load("res://scripts/ui/wiki_screen.gd"))
	wiki.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wiki)
	await get_tree().process_frame
	wiki.ui_scale = 1.0
	wiki.touch = false


func after_all() -> void:
	if is_instance_valid(wiki):
		wiki.queue_free()
	if season != null:
		season.close()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fresh(name: String, stage: String = TestSeasonMint.PRISTINE) -> LeagueSeasonReport:
	assert_true(pristine_ready, "the wiki pristine season was never snapped")
	if wiki != null and wiki.is_open():
		wiki.close()
	var current := TestSeasonMint.restore(SAVE_DIR, name, stage, season)
	assert_not_null(current, "%s was not restored" % name)
	season = current
	return current


func test_the_league_page_results_are_the_season_s_own_day() -> void:
	var current := _fresh("season_day", DAY1)
	var first: Dictionary = current.record.fixtures.all(1, "PL")[0]
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	assert_true(_flatten(page).contains("LATEST RESULTS"), "the results block is not labelled for the season")
	var rows := _rows_below(page, "LATEST RESULTS")
	assert_eq(rows.size(), 10, "the day's ten results are not the whole table")
	var want := FixtureCalendar.day_label(str(first["kickoff"]))
	for row in rows:
		assert_eq(str(row["cells"][0]), want, "a result row is not from the season's own day")
	var text := _flatten(page)
	assert_false(text.contains("SNAPSHOT"), "the season league page still shows snapshot copy")
	assert_eq(text.count("TOP SCORERS"), 1, "the season league page shows two scorer blocks")


func test_the_league_page_scorer_chart_is_the_season_s() -> void:
	var current := _fresh("season_scorers", DAY1)
	var scorers: Array = current.record.report.top_scorers(5)
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var rows := _rows_below(page, "TOP SCORERS")
	assert_gte(rows.size(), 1, "the season scored no goals at all")
	assert_eq(str(rows[0]["cells"][0]), str(scorers[0]["name"]), "the chart does not lead with the season's top scorer")
	assert_eq(str(rows[0]["cells"][1]), str(scorers[0]["club_name"]), "the chart names the wrong club")


func test_the_club_page_reads_the_live_row() -> void:
	var current := _fresh("season_club_live", DAY1)
	var club_id := ""
	for fx in current.record.fixtures.all(1, "PL"):
		if int(fx["home_goals"]) > 0:
			club_id = str(fx["home_club_id"])
			break
	assert_ne(club_id, "", "the first day scored no home goal")
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var text := _flatten(page)
	assert_true(text.contains("SEASON  ·  FULL SIM"), "the season block is not labelled as the season in play")
	assert_false(text.contains("RESULTS  ·  SNAPSHOT"), "the club page still shows the snapshot's results")
	assert_eq(_kv_value(page, "PLAYED"), "1", "the club page shows the snapshot's played count, not the season's")
	var row: Dictionary = current.record.standings.table()[_place_of(club_id)]
	assert_eq(_kv_value(page, "POINTS"), str(int(row["points"])), "the club page disagrees with the season table")
	assert_eq(_kv_value(page, "POSITION"), str(int(row["position"])), "the club page shows the wrong league place")
	var results := _rows_below(page, "RESULTS")
	assert_eq(results.size(), 1, "a club one game into the season lists the wrong number of results")
	var scorers_on_page := _rows_below(page, "SEASON SCORERS")
	assert_gte(scorers_on_page.size(), 1, "the club page has no season scorer chart")
	assert_false(text.contains("IN FOOTBALLSIM  ·  RECORD"), "the club page repeats the record the header already shows")
	assert_false(text.contains("IN FOOTBALLSIM"), "the club page still shows the single-match prefix")


func test_the_player_page_reads_the_season_line() -> void:
	var current := _fresh("season_player_line", DAY1)
	var scorers: Array = current.record.report.top_scorers(5)
	var scorer := str(scorers[0]["player_id"])
	var page := WikiModel.page(WikiModel.PLAYER, scorer)
	var text := _flatten(page)
	assert_false(text.contains("IN FOOTBALLSIM"), "the save player page keeps the single-match block")
	assert_true(text.contains("SEASON  ·  %s" % PLRepository.shared().meta().get("season_label", "")), "the season block lost its label")
	assert_false(text.contains("SNAPSHOT"), "the player page still talks about a snapshot")
	assert_true(text.contains("MATCH BY MATCH"), "the player page lost the match log")
	assert_eq(_kv_value(page, "APPS", true), "1", "the season line lost the appearance")
	assert_eq(_kv_value(page, "GOALS", true), str(int(scorers[0]["goals"])), "the season line lost his goals")
	assert_ne(_kv_value(page, "CARDS", true), "", "the season line has no cards")
	assert_eq(_kv_value(page, "RATING", true), "", "the season ledger promised a rating it does not keep")


func test_a_player_who_has_not_played_says_so() -> void:
	var current := _fresh("season_unused", DAY1)
	var first: Dictionary = current.record.fixtures.all(1, "PL")[0]
	var club_id := str(first["home_club_id"])
	var squad := PLRepository.shared().squad(club_id)
	var unused := str(squad[squad.size() - 1]["id"])
	var page := WikiModel.page(WikiModel.PLAYER, unused)
	var text := _flatten(page)
	assert_true(text.contains("NO APPEARANCES YET  ·  HE HAS NOT PLAYED IN THIS SAVE"), "an unused bench player reads as if he had played")
	assert_true(text.contains("NO CAREER TOTALS YET  ·  HE HAS NOT PLAYED IN THIS SAVE"), "an unused bench player has a career total")


func test_closing_the_season_returns_the_snapshot_pages() -> void:
	var current := _fresh("season_close", DAY1)
	current.close()
	PLDatabase.invalidate_caches()
	var text := _flatten(WikiModel.page(WikiModel.LEAGUE, ""))
	assert_true(text.contains("LATEST RESULTS  ·  SNAPSHOT"), "the league page did not fall back to the snapshot")
	assert_false(text.contains("LATEST RESULTS  ·  SEASON"), "the league page kept the closed season's ledger")
	assert_eq(_kv_value(WikiModel.page(WikiModel.TEAM, "ENG-MUN1"), "PLAYED"), "11", "the club page did not fall back to the snapshot")

	season = LeagueSeasonReport.open(
		LeagueSave.current.slug if LeagueSave.current != null else current.save.slug)
	assert_not_null(season, "the save could not be reopened")


func test_a_club_page_marks_an_injured_player_with_his_return_day() -> void:
	var current := _fresh("season_injury", DAY1)
	_clear_absences()
	var first: Dictionary = current.record.fixtures.all(1, "PL")[0]
	var club_id := str(first["home_club_id"])
	var id := str(PLRepositoryPlayers.shared().team(club_id)["starters"][0]["id"])
	SeasonAvailability.injure(id, club_id, "2026-08-15", "muscle", 21, 1.0)
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var rows := _squad_rows(page)
	assert_gte(rows.size(), 18, "the squad table is missing")
	var status_col := _status_col(page)
	var status := ""
	var other := ""
	for row in rows:
		var cells: Array = row["cells"]
		assert_gte(cells.size(), status_col + 1, "a squad row is missing the status cell")
		if str((row["target"] as Dictionary).get("id", "")) == id:
			status = str(cells[status_col])
		elif other == "":
			other = str(cells[status_col])
	assert_eq(status, "INJ  ·  BACK 5/SEP/2026", "the injured row does not read like a calendar")
	assert_eq(other, "", "a fit player carries a status")
	var xi := LineupPick.pick(PLRepositoryPlayers.shared().team(club_id))
	for p in xi:
		assert_ne(str(p["id"]), id, "the injured player is still in the XI")
	_clear_absences()


func test_a_ban_reads_back_from_the_fixture_that_ends_it() -> void:
	var current := _fresh("season_ban", DAY1)
	_clear_absences()
	var first: Dictionary = current.record.fixtures.all(1, "PL")[0]
	var club_id := str(first["home_club_id"])
	var id := str(PLRepositoryPlayers.shared().team(club_id)["starters"][1]["id"])
	var league := SeasonAvailability.league_of(club_id)
	SeasonAvailability.suspend(id, club_id, 2, "red", str(first["kickoff"]))
	var upcoming := PLRepository.shared().upcoming(club_id, 3, league)
	assert_gte(upcoming.size(), 3, "the season has too few fixtures left to read a ban")
	var want := "BAN  ·  %s  ·  BACK %s" % [SeasonAvailability.competition_label(league),
		FixtureCalendar.day_label(str(upcoming[2]["kickoff"]))]
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var status_col := _status_col(page)
	var status := ""
	for row in _squad_rows(page):
		if str((row["target"] as Dictionary).get("id", "")) == id:
			status = str(row["cells"][status_col])
	assert_eq(status, want, "the ban does not name the fixture it is served by")
	var profile := WikiModel.page(WikiModel.PLAYER, id)
	var shown := ""
	for block in profile["blocks"]:
		if str(block["k"]) != "kv":
			continue
		for item in block["items"]:
			if str(item[0]) == "STATUS":
				shown = str(item[1])
	assert_eq(shown, want, "the player page disagrees with the squad row")
	_clear_absences()


func test_a_fit_player_page_says_nothing_about_availability() -> void:
	_fresh("season_fit", DAY1)
	_clear_absences()
	var club_id := str(season.record.fixtures.all(1, "PL")[0]["home_club_id"])
	var rows := _squad_rows(WikiModel.page(WikiModel.TEAM, club_id))
	assert_eq(_status_col(WikiModel.page(WikiModel.TEAM, club_id)), -1,
		"an available squad carries a status column")
	var target: Dictionary = rows[0]["target"]
	var profile := WikiModel.page(WikiModel.PLAYER, str(target["id"]))
	var text := _flatten(profile)
	assert_false(text.contains("STATUS"), "a fit player shows a status")
	assert_false(text.contains("BACK"), "a fit player promises a return")


func test_the_return_wording_never_shows_a_day_count() -> void:
	var current := _fresh("season_return", DAY1)
	var today := WikiAbsence.season_day()
	assert_ne(today, "", "the open season has no day")
	var derived := FixtureCalendar.day_label(CalendarArithmetic.add_days(today, 10))
	assert_eq(WikiAbsence.injury_return({"kind": "injury", "due_on": "", "days_left": 10}),
		"BACK " + derived, "an injury without a due date has no return day")
	assert_eq(WikiAbsence.injury_return({"kind": "injury", "due_on": "", "days_left": 0}), "",
		"an injury with no day and no date promises a return")
	assert_eq(WikiAbsence.status({"kind": "injury", "due_on": "", "days_left": 0}, ""), "INJ",
		"a body with no known return loses its kind")
	assert_eq(WikiAbsence.status({"kind": "suspension", "matches_left": 0}, ""), "BAN",
		"a served ban still reads as out")
	var club_id := str(current.record.fixtures.all(1, "PL")[0]["home_club_id"])
	assert_eq(WikiAbsence.ban_return(club_id, 400), "BACK AFTER SEASON",
		"a ban past the calendar names a fixture that never comes")
	assert_eq(WikiAbsence.status({"kind": "injury", "due_on": "2026-09-05"}, club_id),
		"INJ  ·  BACK 5/SEP/2026", "the return wording is not the league's date form")


func test_the_history_door_reads_the_season_s_own_lines() -> void:
	var current := _fresh("season_history", DAY1)
	var first: Dictionary = current.record.fixtures.all(1, "PL")[0]
	var scorers: Array = current.record.report.top_scorers(5)
	var player_id := str(scorers[0]["player_id"])
	var lines := PlayerHistory.club_lines(player_id)
	assert_gte(lines.size(), 1, "the season line is missing from the history door")
	assert_ne(str(lines[0].get("club_name", "")), "", "the history door named no club")
	assert_true(PlayerHistory.available(), "the history door lost its table")
	assert_eq(PlayerHistory.club_lines(""), [], "an empty id returned history")
	assert_eq(PlayerHistory.player_spells(""), [], "an empty id returned spells")
	assert_true(PlayerHistory.club_spells(str(first["home_club_id"])) is Array,
		"the club spell read is not a list")
	var club_id := str(first["home_club_id"])
	var competition_id := PLRepository.competition_of(club_id)
	var roster := MarketRegistration.roster(club_id, competition_id)
	assert_gte(roster.size(), 1, "the registration door lost the squad")
	assert_eq(MarketRegistration.roster("", ""), [], "an empty club read a roster")
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	if manager_id != "":
		assert_ne(PLRepository.shared().manager_name(manager_id), "",
			"the manager door lost a seated manager")
	assert_eq(PLRepository.shared().manager_name(""), "", "an empty id named a manager")


func test_the_club_page_shows_the_season_s_results_and_what_is_next() -> void:
	var current := _fresh("upcoming_day_one", DAY1)
	var day_one: Array = current.record.fixtures.all(1, "PL")
	var club_id := str(day_one[0]["home_club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var text := _flatten(page)
	assert_true(text.contains("NEXT FIXTURES"), "the club page is missing what comes next")
	var results := _rows_below(page, "RESULTS")
	assert_eq(results.size(), 1, "the club one game in lists the wrong number of results")
	var next := _rows_below(page, "NEXT FIXTURES")
	assert_gte(next.size(), 1, "the season ahead is empty after one round")
	assert_lte(next.size(), 6, "the page lists more fixtures than it asked for")

	var played_on := FixtureCalendar.day_label(str(day_one[0]["kickoff"]))
	for row in next:
		assert_ne(str(row["cells"][0]), played_on, "the played day is listed as still to come")
		assert_eq((row["cells"] as Array).size(), 3, "a season's fixture ahead lost its gameweek")
		assert_true(str(row["cells"][1]).begins_with("GW "), "a season's fixture ahead has no gameweek")
		assert_true(str(row["cells"][2]).contains(" v "), "a fixture row lost its two clubs")


func test_the_fixtures_ahead_run_soonest_first() -> void:
	var current := _fresh("upcoming_order", DAY4)
	var club_id := str(current.record.fixtures.all(1, "PL")[0]["home_club_id"])
	var rows := WikiModel.repo().upcoming(club_id, 6)
	assert_gte(rows.size(), 1, "a club has no run of fixtures ahead")
	var previous := ""
	for row in rows:
		var date := str(row["kickoff"])
		assert_true(previous == "" or date >= previous, "the fixtures ahead are out of date order")
		assert_ne(str(row["status"]), "played", "a played fixture was listed as still to come")
		previous = date


func test_each_fixture_ahead_opens_the_opponent() -> void:
	var current := _fresh("upcoming_doors", DAY4)
	var club_id := str(current.record.fixtures.all(1, "PL")[0]["home_club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var rows := _rows_below(page, "NEXT FIXTURES")
	assert_gte(rows.size(), 1, "no row to check")
	for row in rows:
		var target: Dictionary = row["target"]
		assert_eq(str(target["page"]), WikiModel.TEAM, "a fixture ahead does not open a club")
		assert_ne(str(target["id"]), club_id, "a fixture ahead opens the club it belongs to")
		assert_true(WikiModel.has_page(str(target["page"]), str(target["id"])), "a fixture ahead is a dead link")


func test_without_a_season_the_page_reads_the_snapshot_ahead() -> void:
	var current := _fresh("upcoming_snapshot", DAY1)
	current.close()
	PLDatabase.invalidate_caches()
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var text := _flatten(page)
	assert_true(text.contains("NEXT FIXTURES  ·  SNAPSHOT"), "the snapshot has no schedule ahead")
	var next := _rows_below(page, "NEXT FIXTURES  ·  SNAPSHOT")
	assert_gte(next.size(), 5, "the snapshot's remaining schedule is short")
	var results := _rows_below(page, "RESULTS  ·  SNAPSHOT")
	assert_gte(results.size(), 5, "the snapshot's results block is short")


	for row in results:
		assert_true(str(row["cells"][1]).contains(" – "), "a result row lost its score")
	for row in next:
		assert_eq((row["cells"] as Array).size(), 2, "the snapshot's fixture ahead claims a gameweek it has not got")
		assert_false(str(row["cells"][1]).contains(" – "), "a fixture ahead carries a score")

	season = LeagueSeasonReport.open(
		LeagueSave.current.slug if LeagueSave.current != null else current.save.slug)
	assert_not_null(season, "the save could not be reopened")


func test_results_and_fixtures_ahead_never_overlap() -> void:
	_fresh("upcoming_overlap", DAY1)
	var played := PLRepository.shared().fixtures("ENG-MUN1", 100, "PL")
	var ahead := PLRepository.shared().upcoming("ENG-MUN1", 100, "PL")
	assert_gte(played.size(), 1, "the snapshot has no played fixture for the club")
	assert_gte(ahead.size(), 1, "the snapshot has no fixture ahead for the club")
	var ids := {}
	for row in played:
		assert_eq(int(row["played"]), 1, "an unplayed fixture was read as a result")
		ids[str(row["id"])] = true
	for row in ahead:
		assert_eq(int(row["played"]), 0, "a result was read as a fixture ahead")
		assert_false(ids.has(str(row["id"])), "a fixture is both played and still to come")
	assert_eq(played.size() + ahead.size(), 38, "a club plays 38 games in the snapshot")


func test_the_competition_ledger_reads_results_and_the_next_night() -> void:
	var current := _fresh("upcoming_ledger", DAY1)
	var day_one: Array = current.record.fixtures.all(1, "PL")
	var competition_id := str(day_one[0]["competition_id"])
	var played := LeagueLedger.competition_results(competition_id, 10)
	assert_gte(played.size(), 1, "the competition ledger has no result")
	for row in played:
		assert_eq(str(row["status"]), "played", "a result is not played")
	var ahead := LeagueLedger.competition_upcoming(competition_id, 8)
	assert_gte(ahead.size(), 1, "the competition ledger has no fixture ahead")
	assert_true(LeagueLedger.next_kickoff(competition_id) != "", "no next night was read")
	assert_eq(LeagueLedger.competition_results("", 10), [], "an empty competition read results")
	assert_eq(LeagueLedger.competition_upcoming("", 8), [], "an empty competition read ahead")
	assert_eq(LeagueLedger.next_kickoff(""), "", "an empty competition named a night")


func test_a_finished_season_says_nothing_is_left() -> void:
	var current := _fresh("upcoming_finished", DAY1)
	var club_id := str(current.record.fixtures.all(1, "PL")[0]["home_club_id"])
	_finish_by_hand(current)
	assert_eq(str(current.state().get("status", "")), "complete", "the season never finished")
	assert_eq(WikiModel.repo().upcoming(club_id, 6).size(), 0, "a finished season still has fixtures ahead")
	var text := _flatten(WikiModel.page(WikiModel.TEAM, club_id))
	assert_true(text.contains("NO FIXTURES LEFT  ·  THE SEASON IS COMPLETE"), "a finished season does not say so")


func test_only_a_team_page_in_a_season_carries_the_door() -> void:
	_fresh("interest_door_target")
	assert_eq(WikiInterest.target(_team_page(), season), CLUB, "the team page has no door")
	assert_eq(WikiInterest.target({"page": WikiModel.LEAGUE, "id": ""}, season), "",
		"the league page carries a door")
	assert_eq(WikiInterest.target(_team_page(), null), "", "a page outside a season carries a door")


func test_the_door_reads_the_season_s_shortlist() -> void:
	_fresh("interest_shortlist")
	season.set_interest(CLUB, false)
	assert_eq(WikiInterest.label(season, CLUB), "FOLLOW", "an unmarked club does not offer FOLLOW")
	assert_false(WikiInterest.followed(season, CLUB), "an unmarked club reads as followed")
	assert_true(season.set_interest(CLUB, true), "the club was not marked")
	assert_eq(WikiInterest.label(season, CLUB), "FOLLOWING", "a marked club does not read FOLLOWING")
	assert_true(WikiInterest.followed(season, CLUB), "a marked club does not read as followed")
	season.set_interest(CLUB, false)


func test_the_door_clears_back_and_the_close_door() -> void:
	var back := Rect2(24.0, 10.0, 104.0, 34.0)
	var close := Rect2(600.0, 10.0, 44.0, 34.0)
	var r := WikiInterest.rect(Vector2(660.0, 400.0), back, close)
	assert_gte(r.position.x, back.end.x + 8.0, "the door crowds BACK")
	assert_lte(r.end.x, close.position.x, "the door covers the close door")
	assert_eq(r.size.y, back.size.y, "the door is not on the header row")
	assert_eq(WikiInterest.rect(Vector2(260.0, 400.0), back, close).size.x, 0.0,
		"a narrow sheet still placed the door")


func test_the_door_carries_the_club_and_its_state() -> void:
	_fresh("interest_door_state")
	season.set_interest(CLUB, true)
	var d := WikiInterest.door(_team_page(), season, Vector2(660.0, 400.0),
		Rect2(24.0, 10.0, 104.0, 34.0), Rect2(600.0, 10.0, 44.0, 34.0))
	assert_eq(str(d.get("id", "")), "interest:" + CLUB, "the door is not addressed to the club")
	assert_true(bool(d.get("followed", false)), "the door lost the followed state")
	assert_eq(str(d.get("text", "")), "FOLLOWING", "the door lost its wording")
	assert_true(WikiInterest.door({"page": WikiModel.LEAGUE, "id": ""}, season,
		Vector2(660.0, 400.0), Rect2(24.0, 10.0, 104.0, 34.0),
		Rect2(600.0, 10.0, 44.0, 34.0)).is_empty(), "the league page produced a door")
	season.set_interest(CLUB, false)


func test_a_press_names_the_club_to_the_host() -> void:
	_fresh("interest_press")
	var heard: Array = []
	wiki.interest_toggled.connect(func(club_id: String) -> void: heard.append(club_id))
	wiki.open(WikiModel.TEAM, CLUB)
	wiki.click("interest:" + CLUB)
	assert_eq(heard, [CLUB], "the press did not name the club")
	wiki.interest_toggled.disconnect(wiki.interest_toggled.get_connections()[0]["callable"])
	wiki.close()


func test_the_host_moves_the_season_s_shortlist() -> void:
	_fresh("interest_host")
	var host := WikiHost.new(null)
	season.set_interest(CLUB, false)
	host._on_interest_toggled(CLUB)
	assert_true(season.record.interest.interests().has(CLUB), "the host did not follow the club")
	host._on_interest_toggled(CLUB)
	assert_false(season.record.interest.interests().has(CLUB), "the host did not unfollow the club")
	host._on_interest_toggled("")
	assert_false(season.record.interest.interests().has(""), "an empty club reached the shortlist")


func test_the_player_page_reads_his_events_fixture_by_fixture() -> void:
	var current := _fresh("log_events", DAY2)
	var scorer: Dictionary = current.record.report.top_scorers(1)[0]
	var id := str(scorer["player_id"])
	var club_id := _club_of(id)
	var page := WikiModel.page(WikiModel.PLAYER, id)
	var rows := _log_rows(page)
	assert_gte(rows.size(), 1, "the player page lists no match at all")
	var stored := LeagueLedger.player_events(id, club_id, 20)
	assert_eq(rows.size(), stored.size(), "the page and the save disagree on how many matches he played")
	for i in range(rows.size()):
		var fx: Dictionary = stored[i]
		var cells: Array = rows[i]["cells"]
		assert_eq(cells.size(), 5, "a log row is missing a cell")
		assert_eq(str(cells[0]), FixtureCalendar.day_label(str(fx["kickoff"])),
			"the log row is not on the match's own day")
		assert_eq(str(cells[1]), "GW %d" % int(fx["matchday"]), "the log row lost its gameweek")
		assert_eq(str(cells[2]), "%s (%s)" % [str(fx["opponent_name"]), "H" if bool(fx["home"]) else "A"],
			"the log row does not name the opponent and the venue")
		assert_eq(str(cells[3]), "%d – %d" % [int(fx["home_goals"]), int(fx["away_goals"])],
			"the log row does not carry the score")
		assert_eq(str(cells[4]), _parts(str(fx["fixture_id"]), id),
			"the log row does not carry every event he had in that match")
		assert_eq(str((rows[i]["target"] as Dictionary).get("page", "")), WikiModel.TEAM,
			"a log row is not a door")
		assert_eq(str((rows[i]["target"] as Dictionary).get("id", "")), str(fx["opponent_id"]),
			"a log row does not open the club he played")


func test_the_log_lists_the_newest_match_first_and_caps_the_list() -> void:
	var current := _fresh("log_order", DAY2)
	var scorer: Dictionary = current.record.report.top_scorers(1)[0]
	var id := str(scorer["player_id"])
	var club_id := _club_of(id)
	var played := LeagueLedger.player_events(id, club_id, 20)
	var last := ""
	for fx in played:
		if last != "":
			assert_true(str(fx["kickoff"]) <= last, "the log is not newest first")
		last = str(fx["kickoff"])
	var one := LeagueLedger.player_events(id, club_id, 1)
	assert_eq(one.size(), mini(played.size(), 1), "the list ignores its cap")
	if played.size() > 1:
		assert_eq(str(one[0]["fixture_id"]), str(played[0]["fixture_id"]),
			"the cap does not keep the most recent match")


func test_a_player_with_no_events_says_so() -> void:
	var current := _fresh("log_quiet", DAY2)
	var club_id := str(current.record.fixtures.all(1, "PL")[0]["home_club_id"])
	var squad := PLRepository.shared().squad(club_id)
	var quiet := ""
	for p in squad:
		var line := PLRepository.shared().sim_player(str(p["id"]))
		if int(line.get("apps", 0)) > 0 and _log_rows(WikiModel.page(WikiModel.PLAYER, str(p["id"]))).size() == 0:
			quiet = str(p["id"])
			break
	if quiet == "":
		return
	var text := _flatten(WikiModel.page(WikiModel.PLAYER, quiet))
	assert_true(text.contains("MATCH BY MATCH"), "a quiet player lost the log's heading")
	assert_true(text.contains("NO GOALS OR CARDS YET"), "a quiet player has no empty state")


func test_a_capped_log_says_older_matches_are_left_out() -> void:
	var current := _fresh("log_capped", DAY2)
	var found := PLDatabase.rows(
		"SELECT player_id, club_id, COUNT(DISTINCT fixture_id) AS n FROM match_event "
		+ "GROUP BY player_id HAVING n > 1 LIMIT 1;")
	var scorer: Dictionary = current.record.report.top_scorers(1)[0]
	var id := str(scorer["player_id"])
	var club_id := _club_of(id)
	if not found.is_empty():
		id = str(found[0]["player_id"])
		club_id = str(found[0]["club_id"])
	var all := LeagueLedger.player_events(id, club_id, 20)
	var cap: int = 1 if all.size() > 1 else 0
	var blocks := WikiPlayerLog.blocks(id, club_id, cap)
	var rows: Array = []
	var notes: Array = []
	for block in blocks:
		if str(block["k"]) == "table":
			rows = block["rows"]
		if str(block["k"]) == "note":
			notes.append(str(block["text"]))
	assert_eq(rows.size(), mini(all.size(), cap), "the capped log shows more than its cap")
	assert_eq(not notes.is_empty(), all.size() > cap,
		"a capped log does not say whether it left matches out")


func test_the_part_line_names_an_own_goal_apart_from_his_goals() -> void:
	assert_eq(WikiPlayerLog.parts([{"kind": "goal", "own_goal": true}]), "1 OWN GOAL",
		"an own goal did not read as an own goal")
	assert_eq(WikiPlayerLog.parts([
		{"kind": "goal", "own_goal": true}, {"kind": "goal", "own_goal": true},
	]), "2 OWN GOALS", "two own goals are not plural")
	assert_eq(WikiPlayerLog.parts([
		{"kind": "goal", "penalty": false}, {"kind": "goal", "own_goal": true},
		{"kind": "assist", "penalty": false},
	]), "1 GOAL  ·  1 OWN GOAL  ·  1 ASSIST",
		"an own goal was folded into his own goals")
	assert_eq(WikiPlayerLog.parts([{"kind": "own_goal"}]), "",
		"a bare own-goal kind invented a line")


func test_the_part_line_names_every_kind() -> void:
	assert_eq(WikiPlayerLog.parts([
		{"kind": "goal", "penalty": false}, {"kind": "goal", "penalty": true},
		{"kind": "assist", "penalty": false}, {"kind": "yellow", "penalty": false},
	]), "2 GOALS (1 PEN)  ·  1 ASSIST  ·  BOOKED", "a mixed match does not read as one line")
	assert_eq(WikiPlayerLog.parts([{"kind": "red", "penalty": false},
		{"kind": "injury", "penalty": false}]), "SENT OFF  ·  INJURED",
		"a dismissal and an injury lose their names")
	assert_eq(WikiPlayerLog.parts([{"kind": "goal", "penalty": false}]), "1 GOAL",
		"one goal is not singular")
	assert_eq(WikiPlayerLog.parts([]), "", "a match with no events reads as a line")


func test_a_home_fixture_reads_as_home_and_empty_asks_read_nothing() -> void:
	_fresh("log_home", DAY2)
	var row := PLDatabase.row(
		"SELECT e.player_id, e.club_id, e.fixture_id FROM match_event e "
		+ "JOIN league_fixture f ON f.id = e.fixture_id "
		+ "WHERE e.club_id = f.home_club_id AND f.status = 'played' LIMIT 1;")
	assert_false(row.is_empty(), "no played fixture had a home event")
	var id := str(row["player_id"])
	var played := LeagueLedger.player_events(id, str(row["club_id"]), 20)
	var at_home := {}
	for fx in played:
		if str(fx["fixture_id"]) == str(row["fixture_id"]):
			at_home = fx
	assert_true(bool(at_home.get("home", false)), "his own fixture does not read as home")
	var hit := ""
	for log_row in _log_rows(WikiModel.page(WikiModel.PLAYER, id)):
		if str(log_row["cells"][0]) == FixtureCalendar.day_label(str(at_home["kickoff"])):
			hit = str(log_row["cells"][2])
	assert_true(hit.ends_with("(H)"), "the page does not mark the match as home")
	assert_eq(LeagueLedger.player_events("", "ENG-MUN1", 5), [], "a read with no player answered")
	assert_eq(LeagueLedger.player_events(id, "", 5), [], "a read with no club answered")


func test_without_a_season_the_page_keeps_no_log() -> void:
	var current := _fresh("log_closed", DAY2)
	var scorer: Dictionary = current.record.report.top_scorers(1)[0]
	current.close()
	PLDatabase.invalidate_caches()
	var text := _flatten(WikiModel.page(WikiModel.PLAYER, str(scorer["player_id"])))
	assert_false(text.contains("MATCH BY MATCH"), "a closed season still lists its matches")
	season = LeagueSeasonReport.open(
		LeagueSave.current.slug if LeagueSave.current != null else current.save.slug)
	assert_not_null(season, "the save could not be reopened")


func test_inactive_competitions_read_not_simulated_in_this_save() -> void:
	_fresh("save_context_inactive")
	var league := WikiModel.page(WikiModel.LEAGUE, "LL")
	var text := _flatten(league)
	assert_true(str(league["subtitle"]).contains("NOT IN THIS SAVE"),
		"an inactive league lost its inactive subtitle")
	assert_eq(text.count("NOT SIMULATED IN THIS SAVE"), 3,
		"an inactive league must mark its table, scorers and results")
	assert_false(text.contains("SNAPSHOT"), "an inactive league page still shows snapshot copy")
	var club_id := str(PLRepository.shared().club_ids("LL")[0])
	var team := WikiModel.page(WikiModel.TEAM, club_id)
	var team_text := _flatten(team)
	assert_true(team_text.contains("SEASON  ·  NOT IN THIS SAVE"),
		"an inactive club lost its inactive heading")
	assert_false(team_text.contains("SNAPSHOT"), "an inactive club page still shows snapshot copy")
	assert_false(team_text.contains("THE SNAPSHOT ENDS HERE"),
		"an inactive club page still shows the snapshot footer note")
	assert_eq(_kv_value(team, "POSITION"), "—", "an inactive club still shows a table position")
	assert_eq(team_text.count("NOT SIMULATED IN THIS SAVE"), 2,
		"an inactive club must mark its results and fixtures")
	var cup := WikiModel.page(WikiModel.CUP, "FAC")
	assert_eq(str(cup.get("snapshot", "")), "", "a bound cup page kept a snapshot date")


func test_bound_repository_doors_never_read_the_snapshot() -> void:
	_fresh("save_doors")
	var meta := PLRepository.shared().meta()
	for key in ["season_label", "current_date", "season_index", "name", "seed", "created_at"]:
		assert_true(meta.has(key), "the bound meta door lost %s" % key)
	for key in ["snapshot_date", "source", "ratings_source"]:
		assert_false(meta.has(key), "the bound meta door exposed %s" % key)
	assert_eq(PLRepository.shared().table("PL").size(), 20,
		"the bound table door lost the live league")
	assert_eq(PLRepository.shared().table("LL"), [],
		"the bound table door fell back to table_row")
	assert_eq(PLRepository.shared().leaders(6, "goals", "LL"), [],
		"the bound leaders door fell back to season_stat")
	assert_eq(PLRepository.shared().fixtures("", 8, "LL"), [],
		"the bound fixtures door fell back to fixture")
	assert_eq(PLRepository.shared().upcoming("", 6, "LL"), [],
		"the bound upcoming door fell back to fixture")
	var ll_club := str(PLRepository.shared().club_ids("LL")[0])
	assert_true((PLRepository.shared().club(ll_club)["table"] as Dictionary).is_empty(),
		"the bound club door fell back to table_row")
	var bulk := PLRepository.shared().clubs_by_ids([ll_club])
	assert_true(((bulk[ll_club] as Dictionary)["table"] as Dictionary).is_empty(),
		"the bound bulk club door fell back to table_row")
	assert_true(PositionRace.series(ll_club).is_empty(),
		"the bound position race fell back to fixture")


func test_simulated_valuation_form_moves_only_after_sim_appearances() -> void:
	var current := _fresh("save_valuation")
	var club_id := "ENG-MUN1"
	var player_id := str(PLRepository.shared().squad(club_id)[0]["id"])
	var before_player := PLRepository.shared().player(player_id)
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
	PLRepository.shared().invalidate()
	var after_player := PLRepository.shared().player(player_id)
	var line: Dictionary = after_player["season"]
	assert_eq(int(line.get("matches", -1)), 4, "the season line lost its matches")
	assert_eq(int(line.get("apps", -1)), 4, "the season line lost its apps")
	assert_eq(int(line.get("goals", -1)), 8, "the season line lost its goals")
	assert_eq(int(line.get("yellow", -1)), 1, "the season line lost its cards")
	assert_eq(str(line.get("season_label", "")), current.save.season_label(),
		"the season line lost its label")
	assert_eq(int((after_player["career"] as Dictionary).get("matches", -1)), 4,
		"the career line lost the live season")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red) "
		+ "VALUES (0, ?, 'Archived', 'PL', ?, 2, 1, 0, 0, 0);", [player_id, club_id])
	PLRepository.shared().invalidate()
	var archived := PLRepository.shared().player(player_id)
	assert_eq(int((archived["career"] as Dictionary).get("matches", -1)), 6,
		"the career line did not add the archived season")
	assert_eq(int((archived["season"] as Dictionary).get("matches", -1)), 4,
		"the season line picked up an archived row")
	var worth_after := MarketValuation.value(archived, contract, day)
	assert_gt(worth_after, worth_before, "simulated form did not move the player's value")
	assert_ne(MarketValuation.form_mult(archived["season"], pos), 1.0,
		"simulated form left the multiplier neutral")


func test_the_unbound_encyclopedia_keeps_the_real_world_snapshot() -> void:
	var current := _fresh("unbound_snapshot")
	assert_not_null(current, "the snapshot save was not restored")
	current.close()
	PLDatabase.invalidate_caches()
	var meta := PLRepository.shared().meta()
	assert_ne(str(meta.get("snapshot_date", "")), "", "the unbound meta lost its snapshot date")
	assert_eq(str(meta.get("source", "")), "ESPN", "the unbound meta lost its source")
	var league := WikiModel.page(WikiModel.LEAGUE, "")
	var text := _flatten(league)
	assert_true(text.contains("TOP SCORERS  ·  SNAPSHOT"), "the unbound league lost its snapshot scorers")
	assert_true(text.contains("LATEST RESULTS  ·  SNAPSHOT"), "the unbound league lost its snapshot results")
	assert_true(text.contains("REAL DATA: ESPN"), "the unbound league lost its data credit")
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var player := WikiModel.page(WikiModel.PLAYER, player_id)
	var player_text := _flatten(player)
	assert_true(player_text.contains("IN FOOTBALLSIM"), "the unbound player lost its single-match block")
	assert_true(player_text.contains("SEASON  ·  "), "the unbound player lost its real season block")
	var snapshot := PLRepository.shared().player(player_id)
	assert_gte(int((snapshot["season"] as Dictionary).get("matches", 0)), 1,
		"the unbound player lost the real-world season figures")
	season = LeagueSeasonReport.open(current.save.slug)
	assert_not_null(season, "the save could not be reopened")


func test_the_bar_names_the_save_its_clock_and_never_the_snapshot() -> void:
	var current := _fresh("save_footer", DAY1)
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	var context: String = wiki.status_bar._context.text
	var want := "%s · %s · %s" % [current.save.name(), current.save.season_label(),
		FixtureCalendar.day_label(current.save.current_date())]
	assert_eq(context, want, "the save bar shows the wrong context")
	assert_false(context.contains("SNAPSHOT"), "the save bar still shows snapshot copy")
	assert_false(context.begins_with("SAVE"), "the save bar went back to the SAVE label")
	var labels: Array = []
	for node in wiki.chrome._labels.items:
		var label := node as Label
		if label.visible:
			labels.append(label.text)
	var joined := " ".join(PackedStringArray(labels))
	assert_false(joined.contains("SAVE  ·"), "the old gold SAVE footer survived")
	assert_false(joined.contains("DATA  ·"), "the old gold DATA footer survived")
	assert_eq(wiki.status_bar._tip.text, "HOLD A CLUB NAME TO FOLLOW IT",
		"a save-backed league page lost its follow tip")
	wiki.body.scroll_to(140.0)
	await get_tree().process_frame
	assert_eq(wiki.status_bar._tip.text, "HOLD A CLUB NAME TO FOLLOW IT",
		"the follow tip changed while scrolling")
	wiki.touch = true
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	assert_eq(wiki.status_bar._tip.text, "LONG-PRESS A CLUB NAME TO FOLLOW IT",
		"the touch bar lost its long-press tip")
	wiki.touch = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_eq(wiki.status_bar._tip.text, "HOLD A CLUB OR PLAYER NAME TO FOLLOW",
		"a club page with a squad lost its mixed follow tip")


func _finish_by_hand(current: LeagueSeasonReport) -> void:
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture WHERE status != 'played';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 2 if home < away else 0
		var ag := 2 if away < home else 0
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	current.record.standings.recompute()
	current.save.set_status("complete")


func _team_page() -> Dictionary:
	return {"page": WikiModel.TEAM, "id": CLUB}


func _clear_absences() -> void:
	PLDatabase.execute("DELETE FROM league_absence;")


func _squad_rows(page: Dictionary) -> Array:
	for block in page["blocks"]:
		if str(block["k"]) == "table" and (block["cols"] as Array).has("OVR"):
			return block["rows"]
	return []


func _status_col(page: Dictionary) -> int:
	for block in page["blocks"]:
		var cols: Array = block.get("cols", [])
		if str(block["k"]) == "table" and cols.has("OVR"):
			var at := cols.find("STATUS")
			return at if at >= 0 else -1
	return -1


func _rows_below(page: Dictionary, section: String) -> Array:
	var seen := false
	for block in page["blocks"]:
		var kind := str(block["k"])
		if kind == "section":
			if seen:
				return []
			seen = str(block["text"]) == section
			continue
		if seen and kind == "table":
			return block["rows"]
		if seen:
			return []
	return []


func _kv_value(page: Dictionary, label: String, from_last: bool = false) -> String:
	var blocks: Array = page["blocks"].duplicate()
	if from_last:
		blocks.reverse()
	for block in blocks:
		if str(block["k"]) != "kv":
			continue
		for item in block["items"]:
			if str(item[0]) == label:
				return str(item[1])
		if not from_last:
			return ""
	return ""


func _place_of(club_id: String) -> int:
	var rows := season.record.standings.table()
	for i in range(rows.size()):
		if str(rows[i]["club_id"]) == club_id:
			return i
	return 0


func _club_of(player_id: String) -> String:
	return str(PLRepository.shared().player(player_id).get("club_id", ""))


func _log_rows(page: Dictionary) -> Array:
	var seen := false
	for block in page["blocks"]:
		var kind := str(block["k"])
		if kind == "section":
			if seen:
				return []
			seen = str(block["text"]) == "MATCH BY MATCH"
			continue
		if seen and kind == "table":
			return block["rows"]
		if seen:
			return []
	return []


func _parts(fixture_id: String, player_id: String) -> String:
	var rows := PLDatabase.rows(
		"SELECT kind, penalty FROM match_event WHERE fixture_id = ? AND player_id = ?;",
		[fixture_id, player_id])
	var goals := 0
	var pens := 0
	var assists := 0
	var yellow := 0
	var red := 0
	var injury := 0
	for row in rows:
		var kind := str(row["kind"])
		if kind == "goal":
			goals += 1
			pens += int(row.get("penalty", 0))
		elif kind == "assist":
			assists += 1
		elif kind == "yellow":
			yellow += 1
		elif kind == "red":
			red += 1
		elif kind == "injury":
			injury += 1
	var out: Array = []
	if goals > 0:
		var text := "%d GOALS" % goals
		if goals == 1:
			text = "1 GOAL"
		if pens > 0:
			text += " (%d PEN)" % pens
		out.append(text)
	if assists > 0:
		var assist_text := "%d ASSISTS" % assists
		if assists == 1:
			assist_text = "1 ASSIST"
		out.append(assist_text)
	if yellow > 0:
		out.append("BOOKED")
	if red > 0:
		out.append("SENT OFF")
	if injury > 0:
		out.append("INJURED")
	return "  ·  ".join(PackedStringArray(out))


func _flatten(page: Dictionary) -> String:
	var text := "%s %s" % [page.get("title", ""), page.get("subtitle", "")]
	for block in page.get("blocks", []):
		text += " " + str(block.get("text", ""))
		for row in block.get("rows", []):
			text += " " + " ".join(PackedStringArray(row.get("cells", [])))
		for item in block.get("items", []):
			text += " " + str(item)
	return text


func test_encyclopedia_says_full_sim_and_fast_sim_and_orders_full_first() -> void:
	_fresh("wiki_detail_fast", FAST_STAGE)
	var fast_page := WikiModel.page(WikiModel.LEAGUE, "LL")
	assert_true(str(fast_page["subtitle"]).contains("FAST SIM"),
		"the fast league lost FAST SIM")
	var full_page := WikiModel.page(WikiModel.LEAGUE, "PL")
	assert_true(str(full_page["subtitle"]).contains("FULL SIM"),
		"the full league lost FULL SIM")
	var fast_club := str(PLRepository.shared().club_ids("LL")[0])
	var full_club := str(PLRepository.shared().club_ids("PL")[0])
	assert_true(_flatten(WikiModel.page(WikiModel.TEAM, fast_club)).contains(
		"SEASON  ·  FAST SIM"), "the fast club lost FAST SIM")
	assert_true(_flatten(WikiModel.page(WikiModel.TEAM, full_club)).contains(
		"SEASON  ·  FULL SIM"), "the full club lost FULL SIM")
	var index: Array = WikiCompetitions.index("PL").get("items", [])
	var pos_pl := -1
	var pos_ll := -1
	for i in range(index.size()):
		var entry: Dictionary = index[i]
		if str(entry.get("short", "")) == "PL":
			pos_pl = i
		elif str(entry.get("short", "")) == "LA LIGA":
			pos_ll = i
	assert_true(pos_pl >= 0 and pos_ll >= 0, "the encyclopedia index lost a league")
	assert_lt(pos_pl, pos_ll, "the encyclopedia listed a Fast league ahead of a Full one")


func test_cup_and_continental_helpers_and_fast_badges() -> void:
	var current := _fresh("cup_detail_fast", FAST_STAGE)
	var save = current.save
	assert_eq(str(LeagueCupView.card(current, "FAC").get("detail", "")), "full",
		"an England cup did not read Full")
	assert_eq(str(LeagueCupView.card(current, "CDR").get("detail", "")), "fast",
		"a Spain cup did not read Fast")
	assert_eq(LeagueContinental.detail_of(save, "UCL"), "full", "UEFA did not read Full")
	var card := CupCard.new()
	add_child(card)
	card.show_cup({"id": "CDR", "name": "COPA", "full": "Copa del Rey", "detail": "fast",
		"complete": false, "pending_draw": false, "stage_name": "FIRST", "clubs": 20})
	assert_true(card._badge.visible, "a fast cup card lost its FAST badge")
	assert_eq(card._badge.text, "FAST", "the cup badge says the wrong word")
	card.queue_free()
	var europe := EuropeCard.new()
	add_child(europe)
	europe.show_card(Rect2(0.0, 0.0, 300.0, 78.0),
		{"id": "UCL", "short": "CHAMPIONS LEAGUE", "name": "Champions League",
		"stage": "LEAGUE PHASE", "alive": 36, "entry": "Top 4", "next": "2026-09-15",
		"detail": "fast"})
	assert_true(europe._stage.text.begins_with("FAST"),
		"a fast continental card lost its FAST badge")
	europe.queue_free()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _youth() -> Dictionary:
	return PLDatabase.row(
		"SELECT id, club_id FROM player WHERE roster = 'academy' ORDER BY id LIMIT 1;")


func test_the_roster_door_forgets_and_reads_empty_ids() -> void:
	_fresh("Roster Edges", ACADEMY_STAGE)
	assert_true(PlayerRoster.available(), "the save lost the roster column")
	assert_false(PlayerRoster.is_academy(""), "an empty id read as academy")
	assert_eq(PlayerRoster.of(""), PlayerRoster.SENIOR, "an empty id lost the senior default")
	var youth := str(_youth()["id"])
	assert_true(PlayerRoster.is_academy(youth), "an academy player did not read as academy")
	PlayerRoster.forget()
	assert_true(PlayerRoster.available(), "forget left the roster door stale")
	assert_eq(PlayerRoster.senior(), " AND roster = 'senior'", "senior filter is wrong")
	assert_eq(PlayerRoster.academy(), " AND roster = 'academy'", "academy filter is wrong")


func test_a_curve_row_and_promote_badge_paint() -> void:
	_fresh("Curve Paint", ACADEMY_STAGE)
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(640.0, 120.0)
	row.show_row({
		"k": "curve", "history": [{"age": 17.0, "ovr": 60}, {"age": 18.0, "ovr": 64}],
		"projection": [{"age": 18.0, "ovr": 64}, {"age": 22.0, "ovr": 72}],
		"current": [18.0, 64], "peak": 24.0, "y_min": 50, "y_max": 80,
		"age_min": 16.0, "age_max": 30.0, "accent": "#4a90d9", "label": "RISING",
	}, false)
	assert_gt(row.get_child_count(), 4, "the curve painted no children")
	row.size = Vector2(640.0, 28.0)
	row.show_row({
		"k": "trow", "cells": ["Kid", "ST", "17", "62", "78", "GROW", ""],
		"widths": [0.3, 0.12, 0.1, 0.1, 0.1, 0.12, 0.16], "text_cols": [0, 1, 5],
		"index": 0, "action": {"text": "PROMOTE", "id": "promote:x", "enabled": true,
			"accent": "#4a90d9"},
	}, false)
	assert_gt(row.get_child_count(), 0, "an enabled promote badge painted nothing")
	row.show_row({
		"k": "trow", "cells": ["Kid", "ST", "15", "50", "70", "GROW", ""],
		"widths": [0.3, 0.12, 0.1, 0.1, 0.1, 0.12, 0.16], "text_cols": [0, 1, 5],
		"index": 1, "action": {"text": "TOO YOUNG", "id": "", "enabled": false,
			"accent": "#4a90d9"},
	}, false)
	row.show_row({
		"k": "trow", "cells": ["Kid"], "widths": [1.0], "text_cols": [0], "index": 2,
		"action": {"text": "", "enabled": true},
	}, false)
	row.queue_free()


func test_the_body_lays_out_a_curve_and_hits_a_promote_action() -> void:
	_fresh("Body Curve", ACADEMY_STAGE)
	var youth := _youth()
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
		[str(youth["id"])])
	var body := WikiBody.new()
	body.size = Vector2(900.0, 700.0)
	add_child(body)
	await get_tree().process_frame
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	body.set_page(page, false)
	var saw_curve := false
	for row in body.rows():
		if str(row.get("k", "")) == "curve":
			saw_curve = true
	assert_true(saw_curve, "the player page laid out no curve row")
	var club_page := WikiModel.page(WikiModel.TEAM, str(youth["club_id"]), "SIMPLIFIED")
	body.set_page(club_page, false)
	var hit := ""
	for row in body.rows():
		if str(row.get("k", "")) != "trow":
			continue
		var action: Dictionary = row.get("action", {})
		if not bool(action.get("enabled", false)):
			continue
		var rect: Rect2 = row["rect"]
		body.scroll_to(maxi(rect.position.y - 40.0, 0.0))
		var local_y := clampf(rect.get_center().y - body.scroll, 1.0, body.size.y - 1.0)
		hit = body.button_id(body.position + Vector2(rect.end.x - 8.0, local_y))
		if hit != "":
			break
	assert_true(str(hit).begins_with("promote:"), "the body missed the promote action")
	assert_eq(body.button_id(body.position + Vector2(-4.0, 10.0)), "",
		"an outside tap still named a door")
	body.queue_free()


func test_promote_confirm_asks_answers_and_cancels() -> void:
	var current := _fresh("Promote Flow", ACADEMY_STAGE)
	var youth := _youth()
	var player_id := str(youth["id"])
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
		[player_id])
	var sheet := ConfirmSheet.new()
	add_child(sheet)
	var host := _PromoteHost.new()
	host.season = current
	add_child(host)
	var flow := WikiPromote.new()
	flow.bind(sheet, host)
	flow.ask("")
	assert_false(flow.is_open(), "an empty promote opened the confirm")
	flow.ask(player_id)
	assert_true(flow.is_open(), "a live promote did not open")
	assert_true(sheet.visible, "the promote sheet is hidden")
	assert_eq(flow.hit(sheet.rect_for("confirm").get_center()), "promote_yes",
		"confirm did not read yes")
	assert_eq(flow.hit(sheet.rect_for("cancel").get_center()), "promote_no",
		"cancel did not read no")
	flow.sync()
	flow.cancel(host)
	assert_false(flow.is_open(), "cancel left the flow open")
	assert_eq(host.refresh_count, 1, "cancel did not refresh")
	flow.ask(player_id)
	flow.answer(host)
	assert_false(flow.is_open(), "answer left the flow open")
	assert_eq(str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;",
		[player_id]).get("roster", "")), "senior", "answer did not promote")
	assert_eq(host.refresh_count, 2, "answer did not refresh")
	flow.clear()
	assert_eq(WikiPromote.new().hit(Vector2.ZERO), "", "an unbound flow named a door")
	sheet.queue_free()
	host.queue_free()


func test_promote_doors_own_input_while_open() -> void:
	var current := _fresh("Promote Doors", ACADEMY_STAGE)
	var youth := _youth()
	var player_id := str(youth["id"])
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
		[player_id])
	var fake := _PromoteHost.new()
	fake.season = current
	add_child(fake)
	var sheet := ConfirmSheet.new()
	add_child(sheet)
	fake.promote = WikiPromote.new()
	fake.promote.bind(sheet, fake)
	var input := WikiScreenInput.new(fake)
	input.click("promote:")
	assert_false(fake.promote.is_open(), "an empty promote door opened")
	input.click("promote:%s" % player_id)
	assert_true(fake.promote.is_open(), "the promote door did not open")
	assert_eq(input.button_at(sheet.rect_for("confirm").get_center()), "promote_yes",
		"an open promote did not own the press")
	input.scroll_by(40.0)
	assert_false(input.tap(Vector2(10, 10)), "an open promote still answered a body tap")
	assert_true(input.key(KEY_ESCAPE), "escape did not own the promote")
	assert_false(fake.promote.is_open(), "escape left the promote open")
	input.click("promote:%s" % player_id)
	assert_true(input.key(KEY_ENTER), "enter did not own the promote")
	assert_false(fake.promote.is_open(), "enter left the promote open")
	assert_eq(str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;",
		[player_id]).get("roster", "")), "senior", "enter did not promote")
	WikiDoors.ask_promote(fake, "")
	WikiDoors.answer_promote(fake, "promote_no")
	assert_true(WikiDoors.press(fake, "dev_view:FAMILY"), "the family door was not claimed")
	assert_eq(Prefs.load_dev_view(), "FAMILY", "the family door did not stick")
	Prefs.save_dev_view("OVERVIEW")
	sheet.queue_free()
	fake.queue_free()


func test_completeness_promotes_academy_before_signing_agents() -> void:
	_fresh("Completeness Promote", ACADEMY_STAGE)
	var club := str(_youth()["club_id"])
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND roster = 'academy';", [club]):
		PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
			[str(row["id"])])
	var seniors := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr ASC;",
		[club])
	for i in range(maxi(seniors.size() - 4, 0)):
		var player_id := str(seniors[i]["id"])
		PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
		PLDatabase.execute("UPDATE player_contract SET status = 'expired' WHERE player_id = ? "
			+ "AND status = 'active';", [player_id])
	MarketNeeds.invalidate()
	var need := MarketCompleteness.shortfall(club)
	assert_gt(int(need.get("players", 0)), 0, "the probe club is not short")
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND roster = 'academy';",
		[club]).get("n", 0))
	var signed := MarketCompleteness.ensure_club(club, ACADEMY_DATE)
	assert_gt(signed, 0, "completeness filled nobody")
	var after := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND roster = 'academy';",
		[club]).get("n", 0))
	assert_lt(after, before, "completeness did not promote academy youth first")
	assert_eq(MarketCompleteness.ensure_club("", ACADEMY_DATE), 0, "an empty club still signed")


func test_the_academy_hub_labels_blocked_rows_and_empty_youth() -> void:
	_fresh("Academy Labels", ACADEMY_STAGE)
	var youth := _youth()
	var club := str(youth["club_id"])
	var out := {"blocks": []}
	WikiTeamAcademy.append_academy(out, "", {})
	assert_eq((out["blocks"] as Array).size(), 0, "an empty club still painted a hub")
	WikiTeamAcademy.append_academy(out, club, {"stub": 1})
	assert_eq((out["blocks"] as Array).size(), 0, "a stub club still painted a hub")
	assert_eq(WikiTeamAcademy._blocked_label({"code": AcademyPromotion.LIST_FULL}), "LIST FULL",
		"list full lost its label")
	assert_eq(WikiTeamAcademy._blocked_label({"code": AcademyPromotion.TOO_YOUNG}), "TOO YOUNG",
		"too young lost its label")
	assert_eq(WikiTeamAcademy._blocked_label({"code": AcademyPromotion.NO_CLUB}), "NO CLUB",
		"no club lost its label")
	assert_eq(WikiTeamAcademy._blocked_label({"code": "other"}), "PROMOTE",
		"an unknown code lost the promote label")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": AcademyPromotion.LIST_FULL}),
		"LIST FULL", "the player page lost LIST FULL")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": AcademyPromotion.NOT_ACADEMY}),
		"NOT ACADEMY", "the player page lost NOT ACADEMY")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": AcademyPromotion.NO_CLUB}),
		"NO CLUB", "the player page lost NO CLUB")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": "x"}), "PROMOTE",
		"the player page lost the default label")
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE club_id = ? AND roster = 'academy';",
		[club])
	out = {"blocks": []}
	WikiTeamAcademy.append_academy(out, club, {"color": Color.WHITE})
	var kinds: Array = []
	for block in out["blocks"]:
		kinds.append(str(block.get("k", "")))
	assert_has(kinds, "note", "an empty academy lost its note")


func test_the_wiki_screen_binds_a_promote_flow() -> void:
	var current := _fresh("Screen Bind", ACADEMY_STAGE)
	var screen = load("res://scripts/ui/wiki_screen.gd").new()
	add_child(screen)
	await get_tree().process_frame
	assert_not_null(screen.promote, "the screen lost its promote flow")
	assert_true(screen.promote is WikiPromote, "the promote flow is the wrong type")
	screen.bind_season(current)
	var youth := _youth()
	screen.open(WikiModel.PLAYER, str(youth["id"]))
	await get_tree().process_frame
	assert_true(screen.is_open(), "the player page did not open")
	assert_true(WikiDoors.press(screen, "dev_view:FAMILY"), "the live family door failed")
	assert_eq(Prefs.load_dev_view(), "FAMILY", "the live family door did not stick")
	Prefs.save_dev_view("OVERVIEW")
	screen.queue_free()


func test_the_manager_page_refreshes_palette_on_a_data_change() -> void:
	var current := _fresh("manager_palette_refresh")
	var source := CLUB
	var target := "ENG-CHE1"
	var date := str(current.save.current_date())
	var manager_id := str(JobSeat.row(source).get("manager_id", ""))
	assert_ne(manager_id, "", "the pristine fixture has no seated manager")
	var source_pal := WikiClubPalette.from_club(WikiModel.repo().club(source))
	var target_pal := WikiClubPalette.from_club(WikiModel.repo().club(target))
	wiki.ui_scale = 3.0
	wiki.touch = false
	wiki.open(WikiModel.MANAGER, manager_id)
	await get_tree().process_frame
	var before: Dictionary = wiki.page_data.get("palette", {})
	JobAppoint.sack(current.save, target, date, "performance")
	JobAppoint.appoint(current.save, target, manager_id, date, {"god": true})
	wiki.body.scroll_to(minf(120.0, wiki.body.max_scroll()))
	var scrolled: float = wiki.body.scroll
	wiki.state.changed.emit("data")
	await get_tree().process_frame
	var after: Dictionary = wiki.page_data.get("palette", {})
	var kept_scroll: float = wiki.body.scroll
	wiki.close()
	wiki.ui_scale = 1.0
	wiki.touch = false
	assert_eq(before, source_pal, "the manager page did not open on the source club palette")
	assert_eq(after, target_pal, "the data change did not refresh the manager palette")
	assert_ne(after.get("bar"), before.get("bar"), "the refreshed manager page kept the old accent")
	assert_almost_eq(kept_scroll, scrolled, 0.5,
		"the live manager refresh jumped the scroll position")


func _first_sortable(page_data: Dictionary) -> Dictionary:
	for raw in page_data.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) != "table":
			continue
		var col_ids: Array = block.get("col_ids", [])
		var sortable: Array = block.get("sortable", [])
		for i in range(col_ids.size()):
			if bool(sortable[i]) and str(col_ids[i]) != "":
				return {"table_id": str(block.get("table_id", "")),
					"col": str(col_ids[i])}
	return {}


func _sort_table(page_data: Dictionary, table_id: String) -> Dictionary:
	for raw in page_data.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "table" \
				and str(block.get("table_id", "")) == table_id:
			return block
	return {}


func test_bound_encyclopedia_tables_carry_ids_and_typed_keys() -> void:
	var current := _fresh("sort_bound_pages", DAY1)
	var scorer_id := str(current.record.report.top_scorers(5)[0]["player_id"])
	var scorer_club := str(WikiModel.repo().player(scorer_id).get("club_id", ""))
	assert_ne(scorer_club, "", "the top scorer has no club")
	var league := WikiTableChecks.tables(self, "league", WikiModel.page(WikiModel.LEAGUE, ""))
	for table_id in ["league.table", "league.scorers", "league.results"]:
		assert_true(league.has(table_id), "the bound league page lost %s" % table_id)
	var results: Dictionary = league["league.results"]
	for key in WikiTableChecks.sorted_keys(self, results, "date", "desc"):
		if not WikiTableSort.is_empty(key):
			assert_true(WikiTableSort.is_iso_date(str(key)),
				"a bound result key is formatted: %s" % str(key))
	WikiTableChecks.sorted_keys(self, results, "home", "asc")
	WikiTableChecks.sorted_keys(self, results, "away", "asc")
	var scorers: Dictionary = league["league.scorers"]
	WikiTableChecks.sorted_keys(self, scorers, "player", "asc")
	WikiTableChecks.sorted_keys(self, scorers, "club", "asc")
	WikiTableChecks.sorted_keys(self, scorers, "apps", "desc")
	WikiTableChecks.sorted_keys(self, scorers, "goals", "desc")
	WikiTableChecks.sorted_keys(self, league["league.table"], "pos", "asc")
	WikiTableChecks.sorted_keys(self, league["league.table"], "pts", "desc")
	var team := WikiTableChecks.tables(self, "team", WikiModel.page(WikiModel.TEAM, scorer_club))
	for table_id in ["team.squad", "team.results", "team.fixtures", "team.scorers"]:
		assert_true(team.has(table_id), "the bound club page lost %s" % table_id)
	var fixtures: Dictionary = team["team.fixtures"]
	assert_eq(fixtures.get("col_ids", []), ["date", "gw", "fixture"],
		"the bound fixtures lost their gameweek column")
	for key in WikiTableChecks.sorted_keys(self, fixtures, "gw", "asc"):
		if not WikiTableSort.is_empty(key):
			assert_eq(typeof(key), TYPE_INT, "a gameweek key was not numeric")
	WikiTableChecks.sorted_keys(self, fixtures, "date", "asc")
	WikiTableChecks.sorted_keys(self, fixtures, "fixture", "asc")
	WikiTableChecks.sorted_keys(self, team["team.results"], "date", "desc")
	WikiTableChecks.sorted_keys(self, team["team.results"], "fixture", "asc")
	WikiTableChecks.sorted_keys(self, team["team.scorers"], "apps", "desc")
	WikiTableChecks.sorted_keys(self, team["team.scorers"], "goals", "desc")
	if team.has("team.lists"):
		var lists: Dictionary = team["team.lists"]
		for key in WikiTableChecks.sorted_keys(self, lists, "pos", "asc"):
			if not WikiTableSort.is_empty(key):
				assert_eq(typeof(key), TYPE_INT, "a list position key was not an integer rank")
		WikiTableChecks.sorted_keys(self, lists, "player", "asc")
		WikiTableChecks.sorted_keys(self, lists, "trained", "asc")
		WikiTableChecks.sorted_keys(self, lists, "state", "asc")
	if team.has("team.academy"):
		var academy: Dictionary = team["team.academy"]
		assert_false(bool((academy.get("sortable", []) as Array)[6]),
			"the academy action column became sortable")
		WikiTableChecks.sorted_keys(self, academy, "player", "asc")
		WikiTableChecks.sorted_keys(self, academy, "role", "asc")
		WikiTableChecks.sorted_keys(self, academy, "age", "desc")
		WikiTableChecks.sorted_keys(self, academy, "phase", "asc")
	var player := WikiTableChecks.tables(self, "player", WikiModel.page(WikiModel.PLAYER, scorer_id))
	assert_true(player.has("player.log"), "the bound player page lost its match log")
	var log: Dictionary = player["player.log"]
	for key in WikiTableChecks.sorted_keys(self, log, "date", "desc"):
		if not WikiTableSort.is_empty(key):
			assert_true(WikiTableSort.is_iso_date(str(key)), "a match log date key is formatted")
	for key in WikiTableChecks.sorted_keys(self, log, "gw", "desc"):
		if not WikiTableSort.is_empty(key):
			assert_eq(typeof(key), TYPE_INT, "a match log gameweek key was not numeric")
	for key in WikiTableChecks.sorted_keys(self, log, "opponent", "asc"):
		if not WikiTableSort.is_empty(key):
			assert_false(str(key).contains("("), "the opponent key kept its H/A marker")
	WikiTableChecks.sorted_keys(self, log, "score", "desc")
	WikiTableChecks.sorted_keys(self, log, "his_part", "asc")
	assert_true(player.has("player.career"), "the bound player page lost its career table")
	var career: Dictionary = player["player.career"]
	for key in WikiTableChecks.sorted_keys(self, career, "season", "desc"):
		if not WikiTableSort.is_empty(key):
			assert_eq(typeof(key), TYPE_INT, "a career season key was not numeric")
	WikiTableChecks.sorted_keys(self, career, "club", "asc")
	WikiTableChecks.sorted_keys(self, career, "comp", "asc")
	WikiTableChecks.sorted_keys(self, career, "apps", "desc")
	WikiTableChecks.sorted_keys(self, career, "goals", "desc")
	WikiTableChecks.sorted_keys(self, career, "assists", "desc")
	if player.has("player.transfers"):
		var transfers: Dictionary = player["player.transfers"]
		WikiTableChecks.sorted_keys(self, transfers, "club", "asc")
		WikiTableChecks.sorted_keys(self, transfers, "from", "desc")
		WikiTableChecks.sorted_keys(self, transfers, "to", "desc")
		WikiTableChecks.sorted_keys(self, transfers, "fee", "desc")
	var manager_id := str(JobSeat.row(CLUB).get("manager_id", ""))
	if manager_id != "":
		var manager := WikiTableChecks.tables(self, "manager",
			WikiModel.page(WikiModel.MANAGER, manager_id))
		if manager.has("manager.spells"):
			var spells: Dictionary = manager["manager.spells"]
			for key in WikiTableChecks.sorted_keys(self, spells, "dates", "desc"):
				if not WikiTableSort.is_empty(key):
					assert_true(WikiTableSort.is_iso_date(str(key)),
						"a spell date key is formatted: %s" % str(key))
			WikiTableChecks.sorted_keys(self, spells, "club", "asc")
			WikiTableChecks.sorted_keys(self, spells, "role", "asc")
			WikiTableChecks.sorted_keys(self, spells, "points", "desc")
			WikiTableChecks.sorted_keys(self, spells, "trophies", "desc")
	var cup := WikiTableChecks.tables(self, "cup", WikiModel.page(WikiModel.CUP, "FAC"))
	for table_id in cup:
		var block: Dictionary = cup[table_id]
		if table_id == "cup.bracket":
			assert_eq((block.get("col_ids", []) as Array)[1], "",
				"the bracket separator lost its blank id")
			assert_false(bool((block.get("sortable", []) as Array)[1]),
				"the bracket separator is sortable")
			WikiTableChecks.sorted_keys(self, block, "home", "asc")
			WikiTableChecks.sorted_keys(self, block, "away", "asc")
			WikiTableChecks.sorted_keys(self, block, "score", "desc")
		elif table_id == "cup.fixtures":
			WikiTableChecks.sorted_keys(self, block, "date", "asc")
			WikiTableChecks.sorted_keys(self, block, "home", "asc")
			WikiTableChecks.sorted_keys(self, block, "away", "asc")
		elif table_id == "cup.results":
			WikiTableChecks.sorted_keys(self, block, "date", "desc")
			WikiTableChecks.sorted_keys(self, block, "home", "asc")
			WikiTableChecks.sorted_keys(self, block, "away", "asc")


func test_saved_sorts_reapply_on_every_bound_page_and_absent_columns_fall_back() -> void:
	var current := _fresh("sort_reapply_bound", DAY1)
	var scorer_id := str(current.record.report.top_scorers(5)[0]["player_id"])
	var manager_id := str(JobSeat.row(CLUB).get("manager_id", ""))
	var pages := [[WikiModel.LEAGUE, ""], [WikiModel.TEAM, CLUB],
		[WikiModel.PLAYER, scorer_id], [WikiModel.CUP, "FAC"]]
	if manager_id != "":
		pages.append([WikiModel.MANAGER, manager_id])
	var backup := Prefs.load_table_sorts()
	wiki.ui_scale = 1.0
	for entry in pages:
		var kind := str(entry[0])
		var page_id := str(entry[1])
		if wiki.is_open():
			wiki.close()
		wiki.open(kind, page_id)
		await get_tree().process_frame
		var target := _first_sortable(wiki.page_data)
		if target.is_empty():
			assert_ne(kind, WikiModel.LEAGUE, "the bound league page has no sortable table")
			continue
		var table_id := str(target["table_id"])
		var col_id := str(target["col"])
		wiki.sync.refresh()
		var baseline := QueryMeter.measured("wiki:%s" % kind)
		Prefs.save_table_sorts({table_id: {"col": col_id, "dir": "asc"}})
		wiki.sync.refresh()
		assert_eq(QueryMeter.measured("wiki:%s" % kind), baseline,
			"a saved sort added page queries on %s" % kind)
		var block := _sort_table(wiki.page_data, table_id)
		assert_false(block.is_empty(), "the %s page lost %s after refresh" % [kind, table_id])
		assert_eq(str(block.get("sort_col", "")), col_id,
			"a saved sort did not reapply on %s" % kind)
		assert_eq(str(block.get("sort_dir", "")), "asc",
			"the saved sort direction was lost on %s" % kind)
		var absent := {table_id: {"col": "missing_column", "dir": "asc"}}
		Prefs.save_table_sorts(absent)
		wiki.sync.refresh()
		block = _sort_table(wiki.page_data, table_id)
		assert_eq(str(block.get("sort_col", "x")), "",
			"an absent saved column drew an active header on %s" % kind)
		assert_eq(Prefs.load_table_sorts(), absent,
			"an absent saved column erased the preference on %s" % kind)
		PLDatabase.query_count = 0
		assert_true(wiki.sync.set_table_sort("%s:%s" % [table_id, col_id]),
			"re-sorting %s was refused" % kind)
		assert_eq(PLDatabase.query_count, 0, "re-sorting %s ran SQL" % kind)
		assert_eq(QueryMeter.measured("wiki:%s" % kind), baseline,
			"re-sorting %s changed the cold-open query count" % kind)
		block = _sort_table(wiki.page_data, table_id)
		assert_eq(str(block.get("sort_col", "")), col_id,
			"the live sort was not applied on %s" % kind)
	if wiki.is_open():
		wiki.close()
	Prefs.save_table_sorts(backup)


class _PromoteHost:
	extends Control
	var promote: WikiPromote = null
	var ffp_clear = null
	var season = null
	var interest := _NoInterest.new()
	var sync := _DevSync.new()
	var state := _State.new()
	var body = null
	var buttons: Array = []
	var names := InterestNames.new()
	var strip := WikiPageStrip.new()
	var ui_scale := 1.0
	var drag_from := Vector2(-10000, -10000)
	var touch := false
	var vp := Vector2(1200.0, 800.0)
	var refresh_count := 0

	func refresh() -> void:
		refresh_count += 1

	func design_vp() -> Vector2:
		return vp

	func back() -> void:
		pass

	func close() -> void:
		pass

	func push(_page: String, _id: String) -> void:
		pass

	func current() -> Dictionary:
		return {"page": WikiModel.PLAYER, "id": "x"}

	func current_season():
		return season


class _DevSync:
	extends RefCounted
	func set_dev_view(mode: String) -> bool:
		Prefs.save_dev_view(mode)
		return true

	func set_attr_view(_mode: String) -> bool:
		return false


class _State:
	extends RefCounted
	signal changed(scope: String)

	func is_open() -> bool:
		return true

	func truncate_to(_i: int) -> void:
		pass


class _NoInterest:
	extends RefCounted
	func click(_id: String) -> bool:
		return false
	func is_open() -> bool:
		return false
	func close() -> void:
		pass
	func tick(_d: float) -> bool:
		return false


func test_table_builder_filters_fast_and_full_leagues() -> void:
	var current := _fresh("builder_filter", FAST_STAGE)
	var screen := StubBuilderScreen.new()
	screen.season = current
	var state := {"competitions": [{"id": "PL", "name": "Premier League", "detail": "full"},
		{"id": "LL", "name": "La Liga", "detail": "fast"}],
		"tables": {"PL": [], "LL": []}, "rules_by": {}}
	screen.sheets.book.table.detail_filter = "fast"
	screen.sheets.book.table.league_tab = "PL"
	var fast_view := LeagueTableViewBuilder.build(screen, state, {})
	assert_eq(str(fast_view.get("league_tab", "")), "LL", "the FAST filter did not pick La Liga")
	assert_eq(str(fast_view.get("detail", "")), "fast", "the builder lost the fast detail")
	assert_true(bool(fast_view.get("fast_notice", false)), "the fast builder lost its notice")
	screen.sheets.book.table.detail_filter = "full"
	var full_view := LeagueTableViewBuilder.build(screen, state, {})
	assert_eq(str(full_view.get("league_tab", "")), "PL",
		"the FULL filter did not pick the Premier League")
	assert_eq(str(full_view.get("detail", "")), "full", "the builder lost the full detail")
	assert_false(bool(full_view.get("fast_notice", false)), "a full table grew a fast notice")
	screen.sheets.book.table.detail_filter = "all"
	screen.sheets.book.table.league_tab = ""
	var primary := LeagueTableViewBuilder.build(screen, state, {})
	assert_eq(str(primary.get("league_tab", "")), "PL", "the builder lost its primary fallback")


func test_fast_detail_helpers_handle_missing_saves_and_cups() -> void:
	var current := _fresh("detail_helpers", FAST_STAGE)
	assert_eq(LeagueContinental.detail_of(null, "UCL"), "full", "a null save lost its detail")
	assert_eq(LeagueCup.detail_of(null, "FAC"), "full", "a null save lost its cup detail")
	assert_eq(LeagueCup.detail_of(current.save, ""), "full", "an empty cup id lost its detail")
	assert_eq(LeagueCup.detail_of(current.save, "FAC"), "full", "an England cup did not read Full")
	assert_eq(LeagueCup.detail_of(current.save, "CDR"), "fast", "a Spain cup did not read Fast")
