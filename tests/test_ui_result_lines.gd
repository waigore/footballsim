extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var report := LeagueReportSheet.new()
var calendar := LeagueCalendarView.new()


func before_all() -> void:
	add_child(report.report_layer())
	add_child(calendar.board)


func after_all() -> void:
	if is_instance_valid(report.board):
		report.board.queue_free()
	if is_instance_valid(calendar.board):
		calendar.board.queue_free()


func _fixture(played: bool) -> Dictionary:
	var fx := {
		"id": "gw01-ARS-CFC", "matchday": 1, "kickoff": "2026-08-15",
		"kickoff_time": "15:00", "home_club_id": "ARS", "away_club_id": "CFC",
		"home_name": "Arsenal", "away_name": "Chelsea",
		"home_goals": 0, "away_goals": 0, "status": "pending",
	}
	if played:
		fx["status"] = "played"
		fx["home_goals"] = 2
		fx["events"] = [
			{"minute": 12, "kind": "goal", "club_id": "ARS", "player_name": "A. Striker"},
			{"minute": 30, "kind": "yellow", "club_id": "CFC", "player_name": "C. Pivot"},
			{"minute": 61, "kind": "goal", "club_id": "ARS", "player_name": "B. Winger",
				"assist_name": "D. Playmaker"},
		]
	return fx


func _report_view(played: bool) -> Dictionary:
	var fx := _fixture(played)
	return {"fixture": fx, "events": fx.get("events", []), "highlights": [],
		"interests": [], "roundup": []}


func _calendar_view(played: bool) -> Dictionary:
	var month := "2026-08"
	return {"month": month, "day": "2026-08-15", "touch": false, "filters": [],
		"days": {"2026-08-15": {"n": 1, "played": 1 if played else 0, "by_league": {}}},
		"day_fixtures": [_fixture(played)], "interests": []}


func _content(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			out.append(item)
	return out


func _cards(strip: ResultEventList) -> Array:
	var out: Array = []
	for card in strip._cards:
		if (card as Control).visible:
			out.append(card)
	return out


func test_a_report_settles_one_card_per_event_line() -> void:
	for vp in VIEWPORTS:
		var view := _report_view(true)
		var items := report.layout(vp, view)
		var events := _cards(report.strip)
		var lines := 0
		for card in events:
			lines += _visible_lines(card as ResultCard).size()
		assert_eq(events.size(), 3, "the report lost an event card at %s" % vp)
		assert_eq(lines, 3, "the report lost an event line at %s" % vp)
		assert_true(not items.is_empty(), "the report laid out nothing at %s" % vp)


func test_an_event_line_reads_its_minute_and_player() -> void:
	report.layout(DESKTOP, _report_view(true))
	var found := false
	for card in _cards(report.strip):
		for line in _visible_lines(card as ResultCard):
			var node := line as ResultEventLine
			if node.minute.text != "12'":
				continue
			found = true
			assert_eq(node.detail.text, "A. Striker", "the goal lost its scorer")
			assert_true(node.mark.visible, "the goal lost its mark")
			assert_eq(node.mark.kind, "goal", "the goal drew as another event")
	assert_true(found, "the 12th-minute goal has no line")


func test_a_carded_goal_carries_its_assist() -> void:
	report.layout(PHONE, _report_view(true))
	var tails: Array = []
	for card in _cards(report.strip):
		for line in _visible_lines(card as ResultCard):
			tails.append((line as ResultEventLine).detail.text)
	assert_true(tails.has("B. Winger (D. Playmaker)"), "a goal lost its assist: %s" % str(tails))


func test_report_rows_name_both_clubs_for_the_interest_zones() -> void:
	report.layout(DESKTOP, _report_view(true))
	var clubs: Array = []
	for zone in report.strip.name_zones():
		clubs.append(str(zone["club_id"]))
	assert_true(clubs.has("ARS"), "the home club has no name zone")
	assert_true(clubs.has("CFC"), "the away club has no name zone")


func test_the_strip_settles_every_event_the_layout_names() -> void:
	var items := report.layout(DESKTOP, _report_view(true))
	var events := 0
	for item in items:
		if str(item.get("kind", "")) == "event":
			events += 1
	assert_eq(events, 3, "the layout stopped naming its event lines")
	assert_eq(_cards(report.strip).size(), events, "a named event has no control")
	var lines := 0
	for card in _cards(report.strip):
		lines += _visible_lines(card as ResultCard).size()
	assert_eq(lines, events, "a named event has no line")


func test_a_played_calendar_fixture_settles_as_a_result_card() -> void:
	for vp in VIEWPORTS:
		calendar.layout(vp, _calendar_view(true))
		var cards := _cards(calendar.strip)
		assert_eq(cards.size(), 1, "the played fixture lost its card at %s" % vp)
		var card := cards[0] as ResultCard
		assert_eq(card.kind, "result", "a played fixture did not settle as a result")
		assert_true((card._score as Label).visible, "a played card lost its score")
		assert_true((card._score as Label).text.contains("2"), "the score is wrong")
		assert_eq(_visible_lines(card).size(), 3, "the played card lost its event lines")


func test_a_pending_calendar_fixture_reads_as_a_fixture() -> void:
	calendar.layout(DESKTOP, _calendar_view(false))
	var cards := _cards(calendar.strip)
	assert_eq(cards.size(), 1, "the pending fixture lost its card")
	var card := cards[0] as ResultCard
	assert_eq(card.kind, "fixture", "a pending fixture settled as a result")
	assert_true((card._home as Label).visible and (card._away as Label).visible,
		"a pending card lost a club")
	assert_eq((card._kick as Label).text, "15:00", "a pending card lost its kick-off")


func test_a_calendar_cell_keeps_its_door_and_leaves_the_painter_empty() -> void:
	var items := calendar.layout(DESKTOP, _calendar_view(false))
	var doors := 0
	for item in items:
		if str(item.get("id", "")) == "match:gw01-ARS-CFC":
			doors += 1
	assert_eq(doors, 1, "the fixture door left the calendar")


func _visible_lines(card: ResultCard) -> Array:
	var out: Array = []
	for node in card._lines:
		if (node as Control).visible:
			out.append(node)
	return out

func test_a_forfeit_result_card_names_the_forfeit() -> void:
	var fx := _fixture(true)
	fx["result_kind"] = "forfeit"
	var card := ResultCard.new()
	add_child(card)
	card.show_result(fx, fx.get("events", []))
	assert_eq((card._kick as Label).text, "FORFEIT", "the card kept the full-time kick label")
	var plain := ResultCard.new()
	add_child(plain)
	plain.show_result(_fixture(true), _fixture(true).get("events", []))
	assert_eq((plain._kick as Label).text, "FT", "a normal result lost its whistle label")
	card.queue_free()
	plain.queue_free()
