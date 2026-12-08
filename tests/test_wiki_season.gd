extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_wiki_season")
var CACHE_DIR := TestScratch.dir("cache_test_wiki_season")
const SEED := 2027
const CLUB := "ENG-MUN1"
const DAY1 := "wiki_day1.sqlite"
const DAY2 := "wiki_day2.sqlite"
const DAY4 := "wiki_day4.sqlite"

var season: LeagueSeason = null
var pristine_ready := false
var wiki = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_wiki_pristine", "generated", "fixture_days", SEED)
	assert_not_null(built, "the wiki pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.advance()
	TestSeasonMint.snapshot(built, SAVE_DIR, DAY1)
	built.advance()
	TestSeasonMint.snapshot(built, SAVE_DIR, DAY2)
	built.advance()
	TestSeasonMint.snapshot(built, SAVE_DIR, DAY4)
	built.close()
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
	PLRepository.shared().invalidate()


func _fresh(name: String, stage: String = TestSeasonMint.PRISTINE) -> LeagueSeason:
	assert_true(pristine_ready, "the wiki pristine season was never snapped")
	if wiki != null and wiki.is_open():
		wiki.close()
	var current := TestSeasonMint.restore(SAVE_DIR, name, stage, season)
	assert_not_null(current, "%s was not restored" % name)
	season = current
	return current


func test_the_league_page_results_are_the_season_s_own_day() -> void:
	var current := _fresh("season_day", DAY1)
	var first: Dictionary = current.record.fixtures.all(1)[0]
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	assert_true(_flatten(page).contains("LATEST RESULTS  ·  SEASON"), "the results block is not labelled for the season")
	var rows := _rows_below(page, "LATEST RESULTS  ·  SEASON")
	assert_eq(rows.size(), 10, "the day's ten results are not the whole table")
	var want := FixtureCalendar.day_label(str(first["kickoff"]))
	for row in rows:
		assert_eq(str(row["cells"][0]), want, "a result row is not from the season's own day")
	assert_true(_flatten(page).contains("TOP SCORERS  ·  SNAPSHOT"), "the real-world scorer chart lost its label")


func test_the_league_page_scorer_chart_is_the_season_s() -> void:
	var current := _fresh("season_scorers", DAY1)
	var scorers: Array = current.record.report.top_scorers(5)
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var rows := _rows_below(page, "FOOTBALLSIM  ·  IN-SIM SCORERS")
	assert_gte(rows.size(), 1, "the season scored no goals at all")
	assert_eq(str(rows[0]["cells"][0]), str(scorers[0]["name"]), "the chart does not lead with the season's top scorer")
	assert_eq(str(rows[0]["cells"][1]), str(scorers[0]["club_name"]), "the chart names the wrong club")


func test_the_club_page_reads_the_live_row() -> void:
	var current := _fresh("season_club_live", DAY1)
	var club_id := ""
	for fx in current.record.fixtures.all(1):
		if int(fx["home_goals"]) > 0:
			club_id = str(fx["home_club_id"])
			break
	assert_ne(club_id, "", "the first day scored no home goal")
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var text := _flatten(page)
	assert_true(text.contains("SEASON  ·  IN PLAY"), "the season block is not labelled as the season in play")
	assert_false(text.contains("RESULTS  ·  SNAPSHOT"), "the club page still shows the snapshot's results")
	assert_eq(_kv_value(page, "PLAYED"), "1", "the club page shows the snapshot's played count, not the season's")
	var row: Dictionary = current.record.standings.table()[_place_of(club_id)]
	assert_eq(_kv_value(page, "POINTS"), str(int(row["points"])), "the club page disagrees with the season table")
	assert_eq(_kv_value(page, "POSITION"), str(int(row["position"])), "the club page shows the wrong league place")
	var results := _rows_below(page, "RESULTS  ·  SEASON")
	assert_eq(results.size(), 1, "a club one game into the season lists the wrong number of results")
	var scorers_on_page := _rows_below(page, "IN FOOTBALLSIM  ·  SEASON SCORERS")
	assert_gte(scorers_on_page.size(), 1, "the club page has no season scorer chart")
	assert_false(text.contains("IN FOOTBALLSIM  ·  RECORD"), "the club page repeats the record the header already shows")


func test_the_player_page_reads_the_season_line() -> void:
	var current := _fresh("season_player_line", DAY1)
	var scorers: Array = current.record.report.top_scorers(5)
	var scorer := str(scorers[0]["player_id"])
	var page := WikiModel.page(WikiModel.PLAYER, scorer)
	var text := _flatten(page)
	assert_true(text.contains("IN FOOTBALLSIM  ·  SEASON"), "the ledger block is not labelled for the season")
	assert_true(text.contains("SEASON  ·  %s" % PLRepository.shared().meta().get("season_label", "")), "the real-world season block lost its label")
	assert_false(text.contains("SNAPSHOT"), "the player page still talks about a snapshot")
	assert_eq(_kv_value(page, "APPS", true), "1", "the season line lost the appearance")
	assert_eq(_kv_value(page, "GOALS", true), str(int(scorers[0]["goals"])), "the season line lost his goals")
	assert_ne(_kv_value(page, "CARDS", true), "", "the season line has no cards")
	assert_eq(_kv_value(page, "RATING", true), "", "the season ledger promised a rating it does not keep")


func test_a_player_who_has_not_played_says_so() -> void:
	var current := _fresh("season_unused", DAY1)
	var first: Dictionary = current.record.fixtures.all(1)[0]
	var club_id := str(first["home_club_id"])
	var squad := PLRepository.shared().squad(club_id)
	var unused := str(squad[squad.size() - 1]["id"])
	var page := WikiModel.page(WikiModel.PLAYER, unused)
	assert_true(_flatten(page).contains("NO APPEARANCES YET"), "an unused bench player reads as if he had played")


func test_closing_the_season_returns_the_snapshot_pages() -> void:
	var current := _fresh("season_close", DAY1)
	current.close()
	PLRepository.shared().invalidate()
	var text := _flatten(WikiModel.page(WikiModel.LEAGUE, ""))
	assert_true(text.contains("LATEST RESULTS  ·  SNAPSHOT"), "the league page did not fall back to the snapshot")
	assert_false(text.contains("LATEST RESULTS  ·  SEASON"), "the league page kept the closed season's ledger")
	assert_eq(_kv_value(WikiModel.page(WikiModel.TEAM, "ENG-MUN1"), "PLAYED"), "11", "the club page did not fall back to the snapshot")

	season = LeagueSeason.open(LeagueSave.current.slug if LeagueSave.current != null else current.save.slug)
	assert_not_null(season, "the save could not be reopened")


func test_a_club_page_marks_an_injured_player_with_his_return_day() -> void:
	var current := _fresh("season_injury", DAY1)
	_clear_absences()
	var first: Dictionary = current.record.fixtures.all(1)[0]
	var club_id := str(first["home_club_id"])
	var id := str(TeamData.get_team(club_id)["starters"][0]["id"])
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
	var xi := LineupSelection.pick(TeamData.get_team(club_id))
	for p in xi:
		assert_ne(str(p["id"]), id, "the injured player is still in the XI")
	_clear_absences()


func test_a_ban_reads_back_from_the_fixture_that_ends_it() -> void:
	var current := _fresh("season_ban", DAY1)
	_clear_absences()
	var first: Dictionary = current.record.fixtures.all(1)[0]
	var club_id := str(first["home_club_id"])
	var id := str(TeamData.get_team(club_id)["starters"][1]["id"])
	SeasonAvailability.suspend(id, club_id, 2, "red", "2026-08-15")
	var upcoming := PLRepository.shared().upcoming(club_id, 3)
	assert_gte(upcoming.size(), 3, "the season has too few fixtures left to read a ban")
	var league := SeasonAvailability.league_of(club_id)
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
	var club_id := str(season.record.fixtures.all(1)[0]["home_club_id"])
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
	var derived := FixtureCalendar.day_label(FixtureCalendar.add_days(today, 10))
	assert_eq(WikiAbsence.injury_return({"kind": "injury", "due_on": "", "days_left": 10}),
		"BACK " + derived, "an injury without a due date has no return day")
	assert_eq(WikiAbsence.injury_return({"kind": "injury", "due_on": "", "days_left": 0}), "",
		"an injury with no day and no date promises a return")
	assert_eq(WikiAbsence.status({"kind": "injury", "due_on": "", "days_left": 0}, ""), "INJ",
		"a body with no known return loses its kind")
	assert_eq(WikiAbsence.status({"kind": "suspension", "matches_left": 0}, ""), "BAN",
		"a served ban still reads as out")
	var club_id := str(current.record.fixtures.all(1)[0]["home_club_id"])
	assert_eq(WikiAbsence.ban_return(club_id, 400), "BACK AFTER SEASON",
		"a ban past the calendar names a fixture that never comes")
	assert_eq(WikiAbsence.status({"kind": "injury", "due_on": "2026-09-05"}, club_id),
		"INJ  ·  BACK 5/SEP/2026", "the return wording is not the league's date form")


func test_the_history_door_reads_the_season_s_own_lines() -> void:
	var current := _fresh("season_history", DAY1)
	var first: Dictionary = current.record.fixtures.all(1)[0]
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
	var day_one: Array = current.record.fixtures.all(1)
	var club_id := str(day_one[0]["home_club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var text := _flatten(page)
	assert_true(text.contains("NEXT FIXTURES  ·  SEASON"), "the club page is missing what comes next")
	var results := _rows_below(page, "RESULTS  ·  SEASON")
	assert_eq(results.size(), 1, "the club one game in lists the wrong number of results")
	var next := _rows_below(page, "NEXT FIXTURES  ·  SEASON")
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
	var club_id := str(current.record.fixtures.all(1)[0]["home_club_id"])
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
	var club_id := str(current.record.fixtures.all(1)[0]["home_club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var rows := _rows_below(page, "NEXT FIXTURES  ·  SEASON")
	assert_gte(rows.size(), 1, "no row to check")
	for row in rows:
		var target: Dictionary = row["target"]
		assert_eq(str(target["page"]), WikiModel.TEAM, "a fixture ahead does not open a club")
		assert_ne(str(target["id"]), club_id, "a fixture ahead opens the club it belongs to")
		assert_true(WikiModel.has_page(str(target["page"]), str(target["id"])), "a fixture ahead is a dead link")


func test_without_a_season_the_page_reads_the_snapshot_ahead() -> void:
	var current := _fresh("upcoming_snapshot", DAY1)
	current.close()
	PLRepository.shared().invalidate()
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

	season = LeagueSeason.open(LeagueSave.current.slug if LeagueSave.current != null else current.save.slug)
	assert_not_null(season, "the save could not be reopened")


func test_results_and_fixtures_ahead_never_overlap() -> void:
	_fresh("upcoming_overlap", DAY1)
	var played := PLRepository.shared().fixtures("ENG-MUN1", 100)
	var ahead := PLRepository.shared().upcoming("ENG-MUN1", 100)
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
	var day_one: Array = current.record.fixtures.all(1)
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
	var club_id := str(current.record.fixtures.all(1)[0]["home_club_id"])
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
	var club_id := str(current.record.fixtures.all(1)[0]["home_club_id"])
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
	assert_true(text.contains("IN FOOTBALLSIM  ·  MATCH BY MATCH"),
		"a quiet player lost the log's heading")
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
	PLRepository.shared().invalidate()
	var text := _flatten(WikiModel.page(WikiModel.PLAYER, str(scorer["player_id"])))
	assert_false(text.contains("MATCH BY MATCH"), "a closed season still lists its matches")
	season = LeagueSeason.open(LeagueSave.current.slug if LeagueSave.current != null else current.save.slug)
	assert_not_null(season, "the save could not be reopened")


func _finish_by_hand(current: LeagueSeason) -> void:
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
			seen = str(block["text"]) == "IN FOOTBALLSIM  ·  MATCH BY MATCH"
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


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func test_a_player_row_is_a_name_zone_and_golds_when_starred() -> void:
	_fresh("player_zones")
	var players := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ord LIMIT 1;", [CLUB])
	assert_false(players.is_empty(), "the club has no squad")
	var player_id := str(players[0]["id"])
	wiki.open(WikiModel.PLAYER, player_id)
	await get_tree().process_frame
	var zones: Array = wiki.names.zones
	var title_kind := ""
	for zone in zones:
		if str(zone.get("id", "")) == player_id:
			title_kind = str(zone.get("kind", ""))
	assert_eq(title_kind, InterestNames.PLAYER, "the player title was not a player name zone")
	season.set_player_interest(player_id, true)
	wiki.open(WikiModel.PLAYER, player_id)
	await get_tree().process_frame
	assert_true(bool(wiki.body.followed.get(player_id, false)),
		"a starred player was not gold on the page")
	season.set_player_interest(player_id, false)
