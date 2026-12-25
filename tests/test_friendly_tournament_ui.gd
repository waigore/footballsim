extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)

var opened: Array = []


class ScreenStub extends RefCounted:
	var season: LeagueSeason = null
	var touch := false


func before_all() -> void:
	TestFriendliesFixture.open("friendly_tournament_ui")
	assert_true(TestFriendliesFixture.ready(), "the friendlies pristine was not created")


func after_all() -> void:
	TestFriendliesFixture.close(opened)


func _fresh(name: String):
	var season := TestFriendliesFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fx(comp: String, id: String, status: String = "pending", stage: String = "") -> Dictionary:
	return {
		"id": id, "competition_id": comp, "matchday": 1, "kickoff": "2026-07-28",
		"kickoff_time": "15:00", "home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1",
		"home_name": "Arsenal", "away_name": "Chelsea", "status": status,
		"home_goals": 2, "away_goals": 1, "watched": 0, "suggested": 0, "events": [],
		"stage": stage,
	}


func _hub_state(plan: Array, touch: bool = false) -> Dictionary:
	return {"date": "2026-07-28", "played": 0, "total": plan.size(), "plan": plan,
		"touch": touch, "filters": {}, "interests": [],
		"comp_doors": {"FRE": "comp:FRE", "PL": "comp:PL"}}


func _click(screen: LeagueScreen, id: String) -> void:
	screen.click(id)
	LeagueBusy.tick(screen)


func _screen(season: LeagueSeason) -> LeagueScreen:
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.ui_scale = 1.0
	screen.size = DESKTOP
	screen.pages.open_season(season)
	return screen


func _force_all(season: LeagueSeason, competition_id: String) -> void:
	var guard := 0
	while guard < 12:
		guard += 1
		var pending := PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? "
			+ "AND status <> 'played' ORDER BY kickoff, id;", [competition_id])
		if pending.is_empty():
			break
		for raw in pending:
			TestFriendliesFixture.force_friendly(season, raw as Dictionary)


func test_the_router_marks_only_active_competitions_clickable() -> void:
	var season = _fresh("router_doors")
	var save: LeagueSave = season.save
	assert_eq(LeagueCompDoors.door_of(Friendlies.ONE_OFF_ID, save), "",
		"a one-off friendly offered a competition door")
	assert_eq(LeagueCompDoors.door_of(Friendlies.TOUR_AUDI, save),
		"comp:" + Friendlies.TOUR_AUDI, "the Audi Cup offered no door")
	assert_eq(LeagueCompDoors.door_of("PL", save), "comp:PL",
		"the active league offered no door")
	assert_eq(LeagueCompDoors.door_of("UCL", save), "",
		"an inactive continental cup offered a door")
	assert_eq(LeagueCompDoors.door_of("UNKNOWN", save), "",
		"an unknown competition offered a door")
	var stub := ScreenStub.new()
	stub.season = season
	var doors := LeagueCompDoors.doors(stub)
	assert_true(doors.has("PL"), "the league is missing from the door map")
	assert_true(doors.has(Friendlies.TOUR_EMIRATES), "the Emirates Cup is missing from the door map")
	assert_true(doors.has("FAC"), "the domestic cup is missing from the door map")
	assert_false(doors.has(Friendlies.ONE_OFF_ID), "a one-off friendly was in the door map")
	assert_true(doors.has(Friendlies.HOSTED_PREFIX + "PL"),
		"the hosted nation cup is missing from the door map")


func test_the_hub_headers_offer_doors_chevrons_and_hover() -> void:
	var plan := [
		_fx(Friendlies.TOUR_EMIRATES, "fre-1"),
		_fx("PL", "pl-1"),
		_fx(Friendlies.ONE_OFF_ID, "fr-1"),
	]
	var sheet := LeagueSheet.new()
	var items := sheet.hub_layout(DESKTOP, _hub_state(plan))
	var heads: Array = []
	for item in items:
		if str(item["kind"]) == "league_head":
			heads.append(item)
	assert_eq(heads.size(), 3, "the hub lost a competition head")
	assert_eq(str(heads[0]["id"]), "comp:FRE", "the friendly head lost its door")
	assert_true(bool(heads[0]["clickable"]), "the friendly head is not clickable")
	assert_eq(str(heads[1]["id"]), "comp:PL", "the league head lost its door")
	assert_eq(str(heads[2]["id"]), "", "a one-off friendly head grew a door")
	assert_false(bool(heads[2]["clickable"]), "a one-off friendly head is clickable")
	var content: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
	sheet.strip.settle(content)
	assert_true((sheet.strip._heads[0] as Label).text.ends_with("›"),
		"the clickable head lost its chevron")
	assert_false((sheet.strip._heads[2] as Label).text.contains("›"),
		"a one-off friendly head drew a chevron")
	var rect: Rect2 = heads[0]["rect"]
	sheet.strip.set_mouse(rect.get_center())
	assert_true((sheet.strip._head_hovers[0] as Control).visible,
		"hovering a clickable head drew no highlight")
	sheet.strip.set_mouse(Vector2(-10, -10))
	assert_false((sheet.strip._head_hovers[0] as Control).visible,
		"leaving a clickable head kept its highlight")
	var phone := sheet.hub_layout(PHONE, _hub_state(plan, true))
	for item in phone:
		if str(item.get("kind", "")) == "league_head" and bool(item.get("clickable", false)):
			assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
				"a phone competition head is under a thumb")


func test_the_calendar_and_results_headers_are_clickable_too() -> void:
	var cal_view := {"month": "2026-07", "day": "2026-07-28", "filters": [],
		"days": {}, "day_fixtures": [_fx(Friendlies.TOUR_EMIRATES, "fre-1"),
			_fx(Friendlies.ONE_OFF_ID, "fr-1")],
		"comp_doors": {"FRE": "comp:FRE"}, "touch": false}
	var calendar := LeagueCalendarView.new()
	var items := calendar.layout(DESKTOP, cal_view)
	var c_heads: Array = []
	for item in items:
		if str(item["kind"]) == "league_head":
			c_heads.append(item)
	assert_eq(c_heads.size(), 2, "the calendar lost a competition head")
	assert_eq(str(c_heads[0]["id"]), "comp:FRE", "the calendar head lost its door")
	assert_eq(str(c_heads[1]["id"]), "", "a one-off friendly calendar head grew a door")
	calendar.settle(items)
	assert_true((calendar.board._heads[0] as Label).text.ends_with("›"),
		"the calendar clickable head lost its chevron")
	assert_false((calendar.board._heads[1] as Label).text.contains("›"),
		"a one-off friendly calendar head drew a chevron")
	calendar.board.set_mouse((c_heads[0]["rect"] as Rect2).get_center())
	assert_true((calendar.board._head_hovers[0] as Control).visible,
		"the calendar head hover drew no highlight")
	var roundup: Array = []
	for fx in [_fx(Friendlies.TOUR_EMIRATES, "fre-1", "played"),
			_fx(Friendlies.ONE_OFF_ID, "fr-1", "played")]:
		roundup.append({"fixture": fx, "events": []})
	var report_sheet := LeagueReportSheet.new()
	var report_view := {"roundup": roundup, "day": "2026-07-28", "touch": false,
		"filters": {}, "interests": [], "storylines": {},
		"comp_doors": {"FRE": "comp:FRE"}}
	var report_items := report_sheet.layout(DESKTOP, report_view)
	var r_heads: Array = []
	for item in report_items:
		if str(item["kind"]) == "league_head":
			r_heads.append(item)
	assert_eq(r_heads.size(), 2, "the results roundup lost a competition head")
	assert_eq(str(r_heads[0]["id"]), "comp:FRE", "the results head lost its door")
	assert_eq(str(r_heads[1]["id"]), "", "a one-off friendly results head grew a door")
	report_sheet.board.settle(report_items, DESKTOP)
	var labels: Array = report_sheet.board._pool("head_label")
	assert_true((labels[0] as Label).text.ends_with("›"),
		"the results clickable head lost its chevron")
	assert_false((labels[1] as Label).text.contains("›"),
		"a one-off friendly results head drew a chevron")


func test_the_friendly_hub_views_knockout_and_table_tournaments() -> void:
	var season = _fresh("friendly_views")
	var audi := LeagueFriendlyView.build(season, Friendlies.TOUR_AUDI)
	assert_eq(str(audi["shape"]), LeagueFriendlyView.KNOCKOUT, "the Audi Cup is not a knockout")
	assert_true(str(audi["host_line"]).begins_with("HOST"), "the Audi Cup lost its host line")
	assert_true(str(audi["caption"]).contains("KNOCKOUT"), "the Audi Cup lost its format caption")
	assert_eq((audi["rounds"] as Array).size(), 3, "the Audi Cup lost a round")
	var emirates := LeagueFriendlyView.build(season, Friendlies.TOUR_EMIRATES)
	assert_eq(str(emirates["shape"]), LeagueFriendlyView.TABLE, "the Emirates Cup is not a table")
	assert_eq((emirates["table"] as Array).size(), 4, "the Emirates Cup table lost clubs")
	assert_true(str(emirates["scoring_note"]).contains("+1 POINT PER GOAL"),
		"the Emirates Cup lost its scoring note")
	var icc := LeagueFriendlyView.build(season, Friendlies.TOUR_ICC)
	assert_eq((icc["table"] as Array).size(), 8, "the ICC table lost clubs")
	assert_true(str(icc["scoring_note"]).contains("SHOOTOUT WIN 2"),
		"the ICC lost its shootout scoring note")
	var hosted := LeagueFriendlyView.build(season, Friendlies.HOSTED_PREFIX + "PL")
	assert_false(bool(hosted["inactive"]), "the hosted nation cup is inactive")
	assert_true(str(hosted["host_line"]).begins_with("HOST"),
		"the hosted nation cup lost its host line")
	var cards := LeagueFriendlyView.preseason(season)
	var ids: Array = []
	for raw in cards:
		var card: Dictionary = raw
		ids.append(str(card["id"]))
		assert_true(str(card.get("hint", "")).begins_with("TAP TO READ THE"),
			"a pre-season card lost its hint")
	assert_true(ids.has(Friendlies.TOUR_AUDI), "pre-season lost the Audi Cup")
	assert_true(ids.has(Friendlies.TOUR_EMIRATES), "pre-season lost the Emirates Cup")
	assert_true(ids.has(Friendlies.TOUR_ICC), "pre-season lost the ICC")
	assert_false(ids.has(Friendlies.ONE_OFF_ID), "pre-season listed one-off friendlies")


func test_the_cups_screen_adds_a_separate_preseason_section() -> void:
	var season = _fresh("cups_section")
	var sheet := LeagueCupsSheet.new()
	var domestic := [{"id": "FAC", "name": "FA CUP", "full": "FA Cup", "stage_name": "FIRST ROUND",
		"next_date": "2026-11-07", "clubs": 80, "winner": "", "winner_id": "",
		"complete": false, "pending_draw": false}]
	var items := sheet.cups_layout(DESKTOP, {"cups": domestic,
		"preseason": LeagueFriendlyView.preseason(season), "touch": false})
	var content: Array = []
	var ids: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
		ids.append(str(item.get("id", "")))
	sheet.strip.settle(content)
	assert_true(ids.has("cup:FAC"), "the domestic cup card left the cups screen")
	assert_true(ids.has("comp:" + Friendlies.TOUR_AUDI), "the pre-season card lost its door")
	assert_gte(sheet.strip._captions.size(), 1, "the Pre-season caption was not created")
	assert_eq((sheet.strip._captions[0] as Label).text, "PRE-SEASON",
		"the pre-season section has another caption")
	var plain := sheet.cups_layout(DESKTOP, {"cups": domestic, "touch": false})
	sheet.strip.settle(plain)
	assert_false((sheet.strip._captions[0] as Label).visible,
		"a save with no friendly tournaments drew a Pre-season caption")


func test_a_knockout_hub_shows_ties_and_a_winner_when_complete() -> void:
	var season = _fresh("knockout_hub")
	_force_all(season, Friendlies.TOUR_AUDI)
	var view := LeagueFriendlyView.build(season, Friendlies.TOUR_AUDI, true)
	assert_true(bool(view["complete"]), "the settled Audi Cup is not complete")
	assert_true(str(view["winner"]) != "", "the settled Audi Cup has no winner")
	var rounds: Array = view["rounds"]
	var ties := 0
	for raw in rounds:
		var row: Dictionary = raw
		for raw_tie in row.get("ties", []):
			var tie: Dictionary = raw_tie
			ties += 1
			assert_true(bool(tie["played"]), "a settled Audi Cup tie is unplayed")
			assert_true(str(tie["played_fixture"]) != "", "a played tie lost its fixture id")
	assert_eq(ties, 4, "the Audi Cup did not lay out two semis, a final and a third place")
	var sheet := LeagueFriendlySheet.new()
	var layout := sheet.layout(PHONE, view)
	var content: Array = []
	var match_doors := 0
	for item in layout:
		if not bool(item.get("pinned", false)):
			content.append(item)
		if str(item.get("kind", "")) == "tie":
			var rect: Rect2 = item["rect"]
			assert_gte(rect.size.y, UiChrome.TAP_H, "a phone tie row is under a thumb")
			if str(item.get("id", "")).begins_with("match:"):
				match_doors += 1
	assert_eq(match_doors, 4, "a played tie lost its match report door")
	sheet.settle(content, PHONE)
	assert_gte(sheet.board.name_zones().size(), 8, "the knockout hub lost club name zones")
	assert_true(LeagueFriendlySheet.caption(view).begins_with("WINNER"),
		"the settled header does not name the winner")


func test_a_table_hub_shows_standings_fixtures_and_a_winner() -> void:
	var season = _fresh("table_hub")
	var live := LeagueFriendlyView.build(season, Friendlies.TOUR_EMIRATES, false)
	var items := LeagueFriendlySheet.new().layout(DESKTOP, live)
	var rows := 0
	var ties := 0
	var scoring := false
	for item in items:
		match str(item.get("kind", "")):
			"eu_row":
				rows += 1
			"tie":
				ties += 1
			"note":
				if str(item.get("label", "")).contains("SCORING"):
					scoring = true
	assert_eq(rows, 4, "the Emirates hub lost its standings rows")
	assert_eq(ties, 4, "the Emirates hub lost its fixtures")
	assert_true(scoring, "the Emirates hub lost its scoring note")
	_force_all(season, Friendlies.TOUR_EMIRATES)
	var done := LeagueFriendlyView.build(season, Friendlies.TOUR_EMIRATES, true)
	assert_true(bool(done["complete"]), "the settled Emirates Cup is not complete")
	assert_true(str(done["winner"]) != "", "the settled Emirates Cup has no winner")
	var sheet := LeagueFriendlySheet.new()
	var layout := sheet.layout(PHONE, done)
	var content: Array = []
	var played_doors := 0
	for item in layout:
		if not bool(item.get("pinned", false)):
			content.append(item)
		if str(item.get("kind", "")) == "tie" and str(item.get("id", "")).begins_with("match:"):
			played_doors += 1
	assert_eq(played_doors, 4, "a played table fixture lost its match report door")
	sheet.settle(content, PHONE)
	var board := sheet.board
	assert_eq((board.standings._table as Array).size(), 4,
		"the table board lost its standings rows")


func test_the_screen_routes_headers_and_returns_cleanly() -> void:
	var season = _fresh("routes_screen")
	_force_all(season, Friendlies.TOUR_AUDI)
	var screen := _screen(season)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "the season did not open on the hub")
	assert_true(LeagueCompDoors.press(screen, "comp:PL"), "the league door was not taken")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the league door did not open the table")
	assert_eq(screen.sheets.book.table.league_tab, "PL", "the table did not select the league tab")
	_click(screen, "back")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "Back did not return from the table")
	assert_true(LeagueCompDoors.press(screen, "comp:FAC"), "the cup door was not taken")
	assert_eq(screen.mode, LeagueScreen.MODE_CUP, "the cup door did not open the cup hub")
	assert_eq(screen.state.cup_focus, "FAC", "the cup hub opened another cup")
	_click(screen, "back")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "Back did not return from the cup hub")
	LeagueDoors.open_calendar(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "the calendar did not open")
	var chosen_day := screen.state.day
	assert_true(LeagueCompDoors.press(screen, "comp:" + Friendlies.TOUR_AUDI),
		"the friendly door was not taken from the calendar")
	assert_eq(screen.mode, LeagueScreen.MODE_FRIENDLY, "the friendly door opened another screen")
	assert_eq(str(screen.current_view()["id"]), Friendlies.TOUR_AUDI,
		"the friendly hub opened another tournament")
	var match_door := ""
	for item in screen.buttons:
		var id := str(item.get("id", ""))
		if id.begins_with("match:"):
			match_door = id
			break
	assert_true(match_door != "", "the settled friendly hub offered no played fixture")
	_click(screen, match_door)
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "a played friendly did not open its report")
	_click(screen, "back")
	assert_eq(screen.mode, LeagueScreen.MODE_FRIENDLY, "Back did not return to the friendly hub")
	assert_eq(screen.state.friendly_focus, Friendlies.TOUR_AUDI,
		"Back lost the friendly tournament focus")
	_click(screen, "back")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "Back did not return to the calendar")
	assert_eq(screen.state.day, chosen_day, "Back changed the selected calendar day")
	screen.queue_free()
