extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var report := LeagueReportSheet.new()
var calendar := LeagueCalendarView.new()


func before_all() -> void:
	report.board.names = report.names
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


func _lines(strip: ResultEventList) -> Array:
	var out: Array = []
	for line in strip._lines:
		if (line as Control).visible:
			out.append(line)
	return out


func _comments(strip: ResultEventList) -> Array:
	var out: Array = []
	for label in strip._comments:
		if (label as Control).visible:
			out.append(label)
	return out


func _event_rects(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == "event":
			out.append(item["rect"] as Rect2)
	return out


func _ink_at(strip: ResultEventList, minute: String) -> Color:
	for line in _lines(strip):
		var node := line as ResultEventLine
		if node.minute.text == minute:
			return node.detail.get_theme_color("font_color")
	return Color.TRANSPARENT


func _door_for(items: Array, rect: Rect2) -> Rect2:
	for item in items:
		if str(item.get("kind", "")) != "play":
			continue
		var door: Rect2 = item["rect"]
		if door.position.y < rect.position.y or door.position.y >= rect.end.y:
			continue
		if door.position.x < rect.position.x or door.position.x >= rect.end.x:
			continue
		return door
	return Rect2()


func test_a_report_settles_one_line_per_event_and_no_result_card() -> void:
	for vp in VIEWPORTS:
		var view := _report_view(true)
		var items := report.layout(vp, view)
		assert_eq(_cards(report.strip).size(), 0,
			"an event settled as a full result card at %s" % vp)
		assert_eq(_lines(report.strip).size(), 3, "the report lost an event line at %s" % vp)
		assert_eq(_event_rects(items).size(), 3, "the report laid out no event at %s" % vp)


func test_each_event_line_lands_on_its_layout_row() -> void:
	for vp in VIEWPORTS:
		var view := _report_view(true)
		view["highlights"] = [{"goal_index": 0, "commentary": "A. Striker sweeps it in"}]
		var items := report.layout(vp, view)
		var rects := _event_rects(items)
		var lines := _lines(report.strip)
		for i in range(rects.size()):
			var rect: Rect2 = rects[i]
			var node := lines[i] as Control
			assert_eq(node.position.x, rect.position.x,
				"line %d left its column at %s" % [i, vp])
			assert_true(node.position.y >= rect.position.y and node.get_rect().end.y <= rect.end.y,
				"line %d left its row at %s" % [i, vp])
			var door := _door_for(items, rect)
			if door.size.x > 0.0:
				assert_almost_eq(node.get_rect().end.x, door.position.x, 1.0,
					"line %d did not fill its row up to the play door at %s" % [i, vp])
				var text_end: float = node.position.x + (node as ResultEventLine).detail.position.x \
					+ (node as ResultEventLine).detail.size.x
				assert_true(text_end <= door.position.x,
					"line %d ran its text under the play door at %s" % [i, vp])
			else:
				assert_almost_eq(node.size.x, rect.size.x, 1.0,
					"line %d lost its column width at %s" % [i, vp])
			assert_true((node as ResultEventLine).detail.size.x > 20.0,
				"line %d lost its text room at %s" % [i, vp])


func test_a_report_draws_the_scoreline_once() -> void:
	report.layout(DESKTOP, _report_view(true))
	assert_true(report.board._score.visible, "the report hid its scoreline")
	assert_eq(report.board._score.text, "2 – 0", "the report read the wrong scoreline")
	assert_eq(_cards(report.strip).size(), 0, "an event redrew both clubs and the score")


func test_an_event_line_reads_its_minute_and_player() -> void:
	report.layout(DESKTOP, _report_view(true))
	var found := false
	for line in _lines(report.strip):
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
	for line in _lines(report.strip):
		tails.append((line as ResultEventLine).detail.text)
	assert_true(tails.has("B. Winger (D. Playmaker)"), "a goal lost its assist: %s" % str(tails))


func test_a_goal_reads_gold_and_a_card_reads_its_club_ink() -> void:
	report.layout(DESKTOP, _report_view(true))
	assert_eq(_ink_at(report.strip, "12'"), UiTheme.color(&"gold"), "a goal lost its gold")
	assert_eq(_ink_at(report.strip, "30'"), UiTheme.color(&"text"), "an unfollowed card took the gold")
	var view := _report_view(true)
	view["interests"] = ["CFC"]
	report.layout(DESKTOP, view)
	assert_eq(_ink_at(report.strip, "30'"), UiTheme.color(&"gold"),
		"a followed club's card lost its ink")


func test_report_rows_name_both_clubs_for_the_interest_zones() -> void:
	report.layout(DESKTOP, _report_view(true))
	var clubs: Array = []
	for zone in report.names.zones:
		clubs.append(str(zone["club_id"]))
	assert_true(clubs.has("ARS"), "the home club has no name zone")
	assert_true(clubs.has("CFC"), "the away club has no name zone")
	assert_true(report.strip.name_zones().is_empty(), "an event line repeated its club name")


func test_the_strip_settles_every_event_the_layout_names() -> void:
	var items := report.layout(DESKTOP, _report_view(true))
	var events := 0
	for item in items:
		if str(item.get("kind", "")) == "event":
			events += 1
	assert_eq(events, 3, "the layout stopped naming its event lines")
	assert_eq(_lines(report.strip).size(), events, "a named event has no line")
	assert_eq(_comments(report.strip).size(), 0, "an unclipped event carried a commentary")


func test_a_clipped_goal_keeps_its_commentary_clear_of_its_line() -> void:
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for vp in VIEWPORTS:
			var view := _report_view(true)
			view["highlights"] = [{"goal_index": 0, "commentary": "A. Striker sweeps it in"}]
			var items := report.layout(vp, view)
			var goal := _lines(report.strip)[0] as Control
			var comment := _comments(report.strip)[0] as Label
			var row := Rect2()
			for rect in _event_rects(items):
				if absf((rect as Rect2).position.x - goal.position.x) < 0.5 \
						and (rect as Rect2).position.y <= goal.position.y \
						and (rect as Rect2).end.y >= goal.position.y:
					row = rect
			assert_true(row.encloses(goal.get_rect()),
				"the goal line left its clip row at density %s %s" % [density, vp])
			assert_true(row.encloses(comment.get_rect()),
				"the commentary left its clip row at density %s %s" % [density, vp])
			assert_gte(comment.position.y - goal.get_rect().end.y, ChromeRhythm.CLEAR,
				"the commentary touches its goal line at density %s %s" % [density, vp])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_density_switch_refreshes_the_pooled_event_line_roles() -> void:
	for step in [[ChromeDensity.BASE, 2.0], [1.0, 1.0]]:
		ChromeDensity.sync(float(step[0]), null, float(step[1]))
		for vp in VIEWPORTS:
			report.layout(vp, _report_view(true))
			var lines := _lines(report.strip)
			assert_eq(lines.size(), 3,
				"the report lost an event line at density %s %s" % [step, vp])
			for line in lines:
				var node := line as ResultEventLine
				var minute_px: int = node.minute.get_theme_font_size("font_size")
				assert_eq(minute_px, UiTypography.size(ResultEventLine.MINUTE_SIZE),
					"the minute kept a stale size at density %s %s" % [step, vp])
				assert_eq(node.detail.get_theme_font_size("font_size"),
					UiTypography.size(ResultEventLine.NAME_SIZE),
					"the detail kept a stale size at density %s %s" % [step, vp])
				var font: Font = node.minute.get_theme_font("font")
				var need: float = font.get_string_size(node.minute.text + " ",
					HORIZONTAL_ALIGNMENT_LEFT, -1, minute_px).x
				assert_lte(need, node.minute.custom_minimum_size.x + 0.01,
					"the minute clipped at density %s %s" % [step, vp])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_clipped_goal_carries_its_commentary_and_play_door() -> void:
	var view := _report_view(true)
	view["highlights"] = [{"goal_index": 0, "commentary": "A. Striker sweeps it in"}]
	var items := report.layout(DESKTOP, view)
	var comments := _comments(report.strip)
	assert_eq(comments.size(), 1, "the clip lost its commentary line")
	assert_true((comments[0] as Label).text.contains("sweeps it in"), "the clip lost its words")
	var doors := 0
	for item in items:
		if str(item.get("kind", "")) == "play":
			doors += 1
	assert_eq(doors, 1, "the clip lost its play door")


func test_event_lines_and_play_doors_fit_inside_the_window() -> void:
	for vp in VIEWPORTS:
		var view := _report_view(true)
		view["highlights"] = [{"goal_index": 0, "commentary": "A. Striker sweeps it in"}]
		var items := report.layout(vp, view)
		for line in _lines(report.strip):
			var rect := (line as Control).get_rect()
			assert_true(rect.position.x >= 0.0 and rect.end.x <= vp.x,
				"an event line ran off the window at %s: %s" % [vp, rect])
		for item in items:
			if str(item.get("kind", "")) != "play":
				continue
			var door: Rect2 = item["rect"]
			assert_true(door.position.x >= 0.0 and door.end.x <= vp.x,
				"the play door ran off the window at %s: %s" % [vp, door])
			var goal := _lines(report.strip)[0] as Control
			assert_true(goal.get_rect().end.x <= door.position.x,
				"the goal line ran under its play door at %s" % vp)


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


func test_a_pending_calendar_day_shares_one_name_band() -> void:
	var long_home := _fixture(false)
	long_home["home_name"] = "Wolverhampton Wanderers"
	var other := _fixture(false)
	other["id"] = "gw01-EVE-FUL"
	other["home_club_id"] = "EVE"
	other["away_club_id"] = "FUL"
	other["home_name"] = "Everton"
	other["away_name"] = "Fulham"
	var view := _calendar_view(false)
	view["day_fixtures"] = [long_home, other]
	calendar.layout(DESKTOP, view)
	var cards := _cards(calendar.strip)
	assert_eq(cards.size(), 2, "the calendar lost a pending card")
	var first := cards[0] as ResultCard
	var second := cards[1] as ResultCard
	assert_almost_eq((first._home as Label).position.x, (second._home as Label).position.x,
		0.01, "the pending home names do not share an edge")
	assert_almost_eq(_glyph_right(first._away as Label), _glyph_right(second._away as Label),
		0.01, "the pending away names do not share a painted right edge")


func test_a_calendar_played_card_keeps_the_pending_bands() -> void:
	var pending := _fixture(false)
	pending["home_name"] = "Brighton & Hove Albion"
	pending["away_name"] = "Nottingham Forest"
	calendar.layout(DESKTOP, _calendar_view(false))
	var before := _cards(calendar.strip)[0] as ResultCard
	var home_x: float = (before._home as Label).position.x
	var away_r: float = (before._away as Label).position.x + (before._away as Label).size.x
	var played := pending.duplicate(true)
	played["status"] = "played"
	played["home_goals"] = 2
	played["events"] = []
	var view := _calendar_view(true)
	view["day_fixtures"] = [played]
	calendar.layout(DESKTOP, view)
	var after := _cards(calendar.strip)[0] as ResultCard
	assert_eq(after.kind, "result", "the played day drew no result card")
	var heads := after._heads
	assert_almost_eq((heads[0] as Label).position.x, home_x, 0.01,
		"the home name moved sideways at the whistle")
	assert_almost_eq((heads[1] as Label).position.x + (heads[1] as Label).size.x, away_r, 0.01,
		"the away name moved sideways at the whistle")


func _visible_lines(card: ResultCard) -> Array:
	var out: Array = []
	for node in card._lines:
		if (node as Control).visible:
			out.append(node)
	return out


func _glyph_right(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	return label.position.x + font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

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
