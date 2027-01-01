extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_interest_news")
var CACHE_DIR := TestScratch.dir("cache_interest_news")
const SEED := 1643

var pristine := ""
var opened: Array = []


func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonInterest.create("Interest News", "generated", "", SEED)
	assert_not_null(built, "the news pristine was not created")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	pristine = ""
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(season, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1 OFFSET ?;",
		[offset]).get("id", ""))


func _player(season, club: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [club]).get("id", ""))


func _pulse_clubs() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id;"):
		out.append(str(row["id"]))
	return out


func _pulse_player(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[club_id]).get("id", ""))


func _pulse_seed_results(club_id: String) -> void:
	var rows := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND (home_club_id = ? OR away_club_id = ?) "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 4;", [club_id, club_id])
	for raw in rows:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
			+ "WHERE id = ?;", [str((raw as Dictionary)["id"])])


func _pulse_make_brink(club_id: String) -> void:
	_pulse_seed_results(club_id)
	PLDatabase.execute(
		"UPDATE league_table SET played = 10, won = 0, drawn = 0, lost = 10, "
		+ "points = 0, gf = 2, ga = 30 WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE club_seat SET board_patience = 0.35, appointed_on = '2000-01-01' "
		+ "WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = (SELECT MAX(reputation) FROM club_finance "
		+ "WHERE club_id IN (SELECT id FROM club WHERE competition_id = 'PL')) "
		+ "WHERE club_id = ?;", [club_id])


func _pulse_make_form(season, club_id: String) -> String:
	var player_id := _pulse_player(club_id)
	var fixtures := PLDatabase.rows(
		"SELECT id, kickoff FROM league_fixture WHERE competition_id = 'PL' "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 3;")
	for i in range(fixtures.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
			+ "rating, goals, assists, yellow, red, own_goal, result) "
			+ "VALUES (?, ?, ?, ?, 8.2, 1, 0, 0, 0, 0, 'W');",
			[player_id, str((fixtures[i] as Dictionary)["id"]),
			 str((fixtures[i] as Dictionary)["kickoff"]), season.save.season_index()])
	return player_id


func _pulse_make_crisis(season, club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 1, ffp_state = 'breach', updated_on = ?, "
		+ "season_index = ? WHERE club_id = ?;",
		[str(season.save.current_date()), str(season.save.season_index()), club_id])


func _pulse_craft_mix(season) -> void:
	var clubs := _pulse_clubs()
	_pulse_make_brink(str(clubs[0]))
	_pulse_make_brink(str(clubs[1]))
	_pulse_make_crisis(season, str(clubs[2]))
	_pulse_make_form(season, str(clubs[3]))
	WorldPulse.clear_cache()


func test_injury_and_suspension_land_in_the_inbox() -> void:
	var season = _fresh("abc")
	var club := _club(season)
	var other := _club(season, 1)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var player := _player(season, club)
	assert_true(player != "", "the club has no player")
	LeagueSeasonInterest.active = season
	assert_true(SeasonAvailability.injure(player, club, str(season.save.current_date()),
		"muscle", 14), "the injury did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 1, "the injury was not captured")
	var player2 := _player(season, other)
	SeasonAvailability.injure(player2, other, str(season.save.current_date()), "knock", 4)
	assert_eq(LeagueInterestEvent.count(season.save), 1,
		"an unfollowed injury was captured")
	assert_true(SeasonAvailability.suspend(player, club, 2, "red",
		str(season.save.current_date())), "the suspension did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 2, "the suspension was not captured")


func test_transfer_capture_respects_the_per_club_mask() -> void:
	var season = _fresh("mask")
	var club := _club(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var date := str(season.save.current_date())
	assert_true(LeagueInterestEvent.capture_transfer(season.save, date, "signed", club,
		"", "P1", "deal", "D1"), "a signed deal was not captured")
	assert_false(LeagueInterestEvent.capture_transfer(season.save, date, "rumour", club,
		"", "P1", "deal", "D2"), "a rumour was captured with rumours off")
	LeagueInterestAlerts.set_mask(season.save, club,
		LeagueInterestAlerts.flip(LeagueInterestAlerts.mask_for(season.save, club),
			LeagueInterestAlerts.BIT_RUMOUR))
	assert_true(LeagueInterestEvent.capture_transfer(season.save, date, "rumour", club,
		"", "P1", "deal", "D3"), "the rumour toggle did not gate capture")
	assert_eq(LeagueInterestEvent.count(season.save), 2, "the inbox dropped a transfer")


func test_job_news_writes_into_the_inbox_for_both_clubs() -> void:
	var season = _fresh("jobs")
	var club := _club(season)
	var other := _club(season, 1)
	assert_true(season.set_interest(club, true), "the save did not take the first follow")
	assert_true(season.set_interest(other, true), "the save did not take the second follow")
	LeagueSaveBoot.attach(season.save)
	assert_true(JobNews.write("poach", str(season.save.current_date()), club, "M1", other,
		"head coach"), "the job news did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 2,
		"a poach did not reach both followed clubs")
	var rows := LeagueInterestEvent.feed(season.save)
	var clubs: Array = []
	for row in rows:
		clubs.append(str(row.get("club_id", "")))
	assert_true(clubs.has(club) and clubs.has(other), "the inbox named the wrong clubs")


func test_a_ffp_sanction_lands_in_the_inbox() -> void:
	var season = _fresh("ffp")
	var club := _club(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	LeagueSaveBoot.attach(season.save)
	assert_true(MarketNewsWrite.ffp("ffp_book", club, 3, str(season.save.current_date())),
		"the sanction did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 1, "the sanction was not captured")


func test_the_view_groups_filters_and_decorates() -> void:
	var season = _fresh("view")
	var club := _club(season)
	var other := _club(season, 1)
	assert_true(season.set_interest(club, true), "the save did not take the first follow")
	assert_true(season.set_interest(other, true), "the save did not take the second follow")
	var date := str(season.save.current_date())
	LeagueInterestEvent.capture_injury(season.save, date, club, _player(season, club),
		"muscle", 21, FixtureCalendar.add_days(date, 21))
	LeagueInterestEvent.capture_transfer(season.save, date, "signed", club, other, "P1",
		"deal", "D9")
	LeagueInterestEvent.capture_job(season.save, date, "sack", other, "M2", "", "", 7)
	var state := LeagueUiState.new()
	var fake := FakeNewsScreen.new()
	fake.state = state
	fake.season = season
	var view := LeagueInterestNewsView.build(fake, season.state(), season)
	assert_eq((view["events"] as Array).size(), 3, "the view dropped an event")
	assert_eq(int((view["counts"] as Dictionary).get("injuries", 0)), 1, "the injury count moved")
	fake.set_meta("inews_filter", "injuries")
	var only := LeagueInterestNewsView.build(fake, season.state(), season)
	assert_eq((only["events"] as Array).size(), 1, "the filter did not narrow the cards")
	var card: Dictionary = (only["events"] as Array)[0]
	assert_true(str(card.get("headline", "")).contains("INJURED"),
		"the injury card lost its headline")
	assert_true(str(card.get("door", "")).begins_with("player:"),
		"the injury card lost its player door")
	fake.set_meta("inews_filter", "")
	fake.set_meta("inews_club", other)
	var club_view := LeagueInterestNewsView.build(fake, season.state(), season)
	var seen_other := false
	for row in club_view["events"]:
		if str((row as Dictionary).get("club_id", "")) == other \
				or str((row as Dictionary).get("club_name", "")) == str(
					PLDatabase.row("SELECT name FROM club WHERE id = ?;", [other]).get("name", "")):
			seen_other = true
	assert_true(seen_other, "the club filter dropped the club's events")


func test_the_sheet_draws_cards_and_a_primary_continue() -> void:
	var season = _fresh("sheet")
	var club := _club(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	LeagueInterestEvent.capture_transfer(season.save, str(season.save.current_date()),
		"signed", club, "", "P1", "deal", "D11")
	var state := LeagueUiState.new()
	var fake := FakeNewsScreen.new()
	fake.state = state
	fake.season = season
	for raw in [Vector2(1600, 900), Vector2(913, 411)]:
		var vp: Vector2 = raw
		var touch: bool = vp.y < 500.0
		fake.touch = touch
		var view := LeagueInterestNewsView.build(fake, season.state(), season)
		var sheet := LeagueInterestNewsSheet.new()
		var items: Array = sheet.layout(vp, view)
		var cont := _item(items, "continue")
		assert_false(cont.is_empty(), "the sheet dropped Continue at %s" % vp)
		assert_true(bool(cont.get("primary", false)), "Continue lost its primary slot at %s" % vp)
		assert_eq(cont["rect"], LeagueExtra.primary_rect(vp, 140.0, touch),
			"Continue left the header door at %s" % vp)
		var cards := 0
		for item in items:
			if str(item.get("kind", "")) == "interest_card":
				cards += 1
				assert_eq(str(item.get("id", "")), "deal:D11",
					"the card lost its deep link at %s" % vp)
		assert_eq(cards, 1, "the sheet drew another card count at %s" % vp)
		var chips := 0
		for item in items:
			if str(item.get("kind", "")) == "chip":
				chips += 1
		assert_gte(chips, 5, "the category chips went missing at %s" % vp)


func test_club_chips_wrap_onto_the_next_row() -> void:
	var clubs: Array = []
	for i in range(4):
		clubs.append({"id": "C%d" % i, "abbr": "C%d" % i})
	var view := {"touch": false, "date": "2026-08-14", "filter": "", "club": "",
		"groups": LeagueInterestNewsView.GROUPS,
		"counts": {"all": 0, "transfers": 0, "injuries": 0, "suspensions": 0, "jobs": 0},
		"new_count": 0, "clubs": clubs, "events": []}
	var items: Array = LeagueInterestNewsSheet.new().layout(Vector2(1600, 900), view)
	var chips: Array = []
	for item in items:
		if str((item as Dictionary).get("id", "")).begins_with("inews:club:"):
			chips.append((item as Dictionary)["rect"] as Rect2)
	assert_eq(chips.size(), 5, "the club lens dropped a chip")
	var first: Rect2 = chips[0]
	var wrapped: Rect2 = chips[4]
	assert_gt(wrapped.position.y, first.end.y, "the fifth club chip stayed on the first row")
	assert_almost_eq(wrapped.position.x, first.position.x, 0.01,
		"the wrapped club chip left the first column")
	for i in range(chips.size()):
		for j in range(i + 1, chips.size()):
			assert_false((chips[i] as Rect2).intersects(chips[j] as Rect2),
				"club chips %d and %d overlap" % [i, j])


func test_leaving_the_sheet_marks_the_events_viewed() -> void:
	var season = _fresh("viewed")
	var club := _club(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	LeagueInterestEvent.capture_injury(season.save, str(season.save.current_date()), club,
		_player(season, club), "knock", 5, "")
	assert_eq(LeagueInterestEvent.unviewed(season.save,
		str(season.save.current_date())).size(), 1, "the event was not unviewed")
	LeagueInterest.set_auto_advance(season.save, false)
	var fake := FakeNewsScreen.new()
	fake.season = season
	fake.mode = "interest_news"
	LeagueSeasonDoors.continue_day(fake)
	assert_eq(LeagueInterestEvent.unviewed(season.save,
		str(season.save.current_date())).size(), 0, "Continue did not mark the news viewed")


func _item(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item.get("id", "")) == id:
			return item
	return {}


func test_the_card_grid_uses_responsive_columns_at_both_densities() -> void:
	var events: Array = []
	for i in range(6):
		events.append({"id": i, "badge": "INJURY", "date": "2026-08-14",
			"club_id": "C%d" % i, "club_name": "Club %d" % i,
			"headline": "Headline %d" % i, "detail": "Detail %d" % i,
			"new": true, "door": "club:C%d" % i, "saga": false})
	var view := {"touch": false, "date": "2026-08-14", "filter": "", "club": "",
		"groups": LeagueInterestNewsView.GROUPS,
		"counts": {"all": 6, "transfers": 0, "injuries": 6, "suspensions": 0, "jobs": 0},
		"new_count": 6, "clubs": [], "events": events}
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var row: Array = []
		for i in range(viewports.size()):
			var vp: Vector2 = viewports[i]
			var items: Array = LeagueInterestNewsSheet.new().layout(vp, view)
			var cards: Array = []
			for item in items:
				if str((item as Dictionary).get("kind", "")) == "interest_card":
					cards.append((item as Dictionary)["rect"] as Rect2)
			assert_eq(cards.size(), 6, "the sheet dropped a card at %s" % vp)
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, expected[i], "news chose the wrong columns at %s" % vp)
			for j in range(cards.size()):
				var rect: Rect2 = cards[j]
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a news card width drifted at %s" % vp)
				assert_almost_eq(rect.position.x,
					TestUiGridProbe.cell_x(j % cols, cols, cell_w), 0.01,
					"a news card left its column at %s" % vp)
				assert_gte(rect.position.x, TestUiGridProbe.MARGIN - 0.01,
					"a news card crossed the left margin at %s" % vp)
				assert_lte(rect.end.x, vp.x - TestUiGridProbe.MARGIN + 0.01,
					"a news card crossed the right margin at %s" % vp)
			for a in range(cards.size()):
				for b in range(a + 1, cards.size()):
					assert_false((cards[a] as Rect2).intersects(cards[b] as Rect2),
						"two news cards overlap at %s" % vp)
			row.append([cols, cell_w, cards[0].position.x])
		seen.append(row)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the news card columns moved with display density")
	var phone_view: Dictionary = view.duplicate(true)
	phone_view["touch"] = true
	var phone_items: Array = LeagueInterestNewsSheet.new().layout(Vector2(411, 914),
		phone_view)
	for item in phone_items:
		if str((item as Dictionary).get("kind", "")) == "interest_card":
			assert_gte(((item as Dictionary)["rect"] as Rect2).size.y, TestUiGridProbe.TAP_H,
				"a phone news card is under a finger")
			break


class FakeNewsScreen:
	const MODE_INTEREST_NEWS := "interest_news"
	const MODE_REPORT := "report"
	var state := LeagueUiState.new()
	var season = null
	var touch := false
	var mode := "interest_news"
	var busy_finish := Callable()
	var busy_stop_ok := false

	func refresh() -> void:
		pass


func _baseline(label: Label) -> float:
	return label.position.y + WikiText.ascent(label,
		int(label.get_theme_font_size("font_size")))


func _flat_event(club_id: String, club_name: String) -> Dictionary:
	return {"id": 7, "badge": "INJURY", "date": "2026-08-14", "club_id": club_id,
		"club_name": club_name, "headline": "CASEMIRO INJURED · MUSCLE",
		"detail": "%s · RETURNS 3 WEEKS" % club_name.to_upper(), "new": true,
		"door": "player:P7", "saga": false}


func test_the_flat_card_draws_four_clear_bands_with_an_inline_flag() -> void:
	_fresh("flat_flag")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE country = 'ENG' AND stub = 0 ORDER BY id LIMIT 1;",
		[]).get("id", ""))
	assert_ne(club, "", "the pristine had no flagged club")
	var card := InterestNewsCard.new()
	add_child(card)
	card.size = Vector2(360.0, 96.0)
	var event := _flat_event(club, "Manchester United")
	card.show_event(event)
	var flag := card.get_node("Flag0") as TextureRect
	var bases := InterestNewsGeometry.flat_baselines()
	assert_true(flag.visible, "the flagged flat card dropped its flag")
	assert_almost_eq(flag.position.y, _baseline(card.get_node("Club") as Label) - flag.size.y,
		0.001, "the flag left the club-name line")
	assert_lte(flag.position.y + flag.size.y, _baseline(card.get_node("Club") as Label) + 0.001,
		"the flag hangs below the club-name baseline")
	assert_gt(flag.position.y, _baseline(card.get_node("Badge") as Label),
		"the flag rises above the badge baseline")
	assert_almost_eq(flag.position.x, InterestNewsGeometry.INSET, 0.001,
		"the flag left the left inset")
	var club_label := card.get_node("Club") as Label
	assert_almost_eq(club_label.position.x, flag.position.x + flag.size.x + 6.0, 0.001,
		"the club name lost its flag gap")
	var badge_y := _baseline(card.get_node("Badge") as Label)
	var club_y := _baseline(club_label)
	var head_y := _baseline(card.get_node("Headline") as Label)
	var detail_y := _baseline(card.get_node("Detail") as Label)
	assert_almost_eq(badge_y, float(bases[0]), 0.001, "the badge moved off band 1")
	assert_almost_eq(_baseline(card.get_node("Date") as Label), float(bases[0]), 0.001,
		"the date moved off band 1")
	assert_almost_eq(club_y, float(bases[1]), 0.001, "the club moved off band 2")
	assert_almost_eq(_baseline(card.get_node("New") as Label), float(bases[1]), 0.001,
		"NEW moved off band 2")
	assert_almost_eq(head_y, float(bases[2]), 0.001, "the headline moved off band 3")
	assert_almost_eq(detail_y, float(bases[3]), 0.001, "the detail moved off band 4")
	assert_gte(club_y - badge_y, 8.0, "band 2 did not clear band 1")
	assert_gte(head_y - club_y, 8.0, "band 3 did not clear band 2")
	assert_gte(detail_y - head_y, 8.0, "band 4 did not clear band 3")
	var bare := event.duplicate(true)
	bare["club_id"] = "NOFLAG"
	card.show_event(bare)
	var bare_flag := card.get_node_or_null("Flag0") as TextureRect
	assert_true(bare_flag == null or not bare_flag.visible,
		"the no-flag card kept a flag")
	assert_almost_eq(club_label.position.x, InterestNewsGeometry.INSET, 0.001,
		"the no-flag club left a blank gap")
	card.queue_free()


func test_the_flat_card_keeps_clear_air_at_a_narrow_right_edge() -> void:
	var card := InterestNewsCard.new()
	add_child(card)
	card.size = Vector2(240.0, 96.0)
	var event := _flat_event("NOFLAG", "Manchester United")
	card.show_event(event)
	var badge := card.get_node("Badge") as Label
	var date := card.get_node("Date") as Label
	var club := card.get_node("Club") as Label
	var fresh := card.get_node("New") as Label
	assert_lte(badge.position.x + badge.size.x, date.position.x - 8.0 + 0.01,
		"the badge ran into the date")
	assert_lte(club.position.x + club.size.x, fresh.position.x - 8.0 + 0.01,
		"the club name ran into NEW")
	assert_eq(fresh.text, "NEW", "the fresh card lost NEW")
	event["new"] = false
	card.show_event(event)
	assert_eq(fresh.text, "", "the read card kept NEW")
	assert_lte(club.position.x + club.size.x, 240.0 - 12.0 + 0.01,
		"the read club name ran past the right edge")
	card.queue_free()


func test_the_board_and_card_draw_every_event() -> void:
	var season = _fresh("board")
	var club := _club(season)
	var event := {"id": 1, "badge": "INJURY", "date": str(season.save.current_date()),
		"club_id": club, "club_name": "Arsenal", "headline": "SAKA INJURED",
		"detail": "ARSENAL · 3 WEEKS", "new": true, "door": "player:P1"}
	var board := InterestNewsBoard.new()
	add_child(board)
	board.settle([
		{"kind": "note", "label": "No news", "rect": Rect2(0, 0, 100, 20)},
		{"kind": "chip", "label": "ALL 3", "rect": Rect2(0, 30, 80, 24)},
		{"kind": "interest_card", "event": event, "rect": Rect2(0, 60, 300, 96)},
		{"kind": "interest_card", "event": event.duplicate(true), "rect": Rect2(310, 60, 300, 96)},
	], false)
	assert_eq(board._news_cards.size(), 2, "the board pooled another card count")
	assert_true((board._news_cards[0] as InterestNewsCard).visible, "the first card stayed hidden")
	assert_eq(((board._news_cards[0] as InterestNewsCard).get_node("Headline") as Label).text,
		"SAKA INJURED", "the card lost its headline")
	var card := InterestNewsCard.new()
	add_child(card)
	card.show_event(event)
	assert_eq((card.get_node("New") as Label).text, "NEW", "the new badge went missing")
	event["new"] = false
	card.show_event(event)
	assert_eq((card.get_node("New") as Label).text, "", "the viewed card kept NEW")
	card.queue_free()
	board.queue_free()


func test_the_dashboard_doors_and_leaving_refresh() -> void:
	var season = _fresh("doors")
	var club := _club(season)
	season.set_interest(club, true)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club]).get("id", ""))
	LeagueInterestEvent.capture_injury(season.save, str(season.save.current_date()), club,
		player, "knock", 4, "")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_INTEREST_NEWS
	screen.visible = true
	screen.refresh()
	assert_true(LeagueInterestDoors.press(screen, "inews:filter:injuries"),
		"the category filter door answered nothing")
	assert_eq(str(screen.get_meta("inews_filter", "")), "injuries", "the filter did not stick")
	assert_true(LeagueInterestDoors.press(screen, "inews:club:" + club),
		"the club filter door answered nothing")
	assert_eq(str(screen.get_meta("inews_club", "")), club, "the club filter did not stick")
	screen.mode = LeagueScreen.MODE_HUB
	screen.refresh()
	assert_eq(LeagueInterestEvent.unviewed(season.save,
		str(season.save.current_date())).size(), 0, "leaving the dashboard did not mark viewed")
	assert_false(LeagueInterestDoors.press(screen, "inews:filter:all"),
		"a non-news screen took a filter")
	assert_true(LeagueInterestDoors.press(screen, "interest:news"),
		"the TOI NEWS door answered nothing")
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS_HUB, "the TOI NEWS door landed elsewhere")
	assert_eq(str(screen.state.news_filter.get("lens", "")), "following",
		"the TOI NEWS door did not open the following lens")
	assert_eq(str(screen.state.news_filter.get("category", "")), "",
		"the TOI NEWS door kept a category")
	screen.queue_free()


func test_opening_pulse_is_browse_only_and_writes_no_row() -> void:
	var season = _fresh("pulse_screen")
	_pulse_craft_mix(season)
	var watched_club := str(_pulse_clubs()[0])
	season.set_interest(watched_club, true)
	LeagueInterest.set_auto_advance(season.save, true)
	WorldPulse.clear_cache()
	var before_write := PLDatabase.write_stamp
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.ui_scale = 1.0
	screen.size = Vector2(1600, 900)
	screen.season = season
	screen.visible = true
	LeaguePanelDoors.nav(screen, "pulse")
	screen.refresh()
	assert_eq(screen.mode, LeagueScreen.MODE_PULSE, "the nav did not land on pulse")
	var ids := []
	for raw in screen.buttons:
		ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(ids.has("back"), "the pulse screen lost its BACK door")
	assert_false(ids.has("continue"), "the pulse screen carries a CONTINUE door")
	var reason := LeagueReason.build(screen)
	assert_false(bool(reason.get("visible", false)),
		"the pulse screen raised the YOU ARE SEEING THIS pill")
	var view := LeagueView.build(screen)
	assert_eq(str(view.get("screen", "")), "pulse", "the view builder did not run for pulse")
	assert_true(str(view.get("caption", "")).ends_with("ARCS"),
		"the pulse screen lost its arc caption: %s" % str(view.get("caption", "")))
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"opening Pulse changed the Auto advance setting")
	assert_eq(PLDatabase.write_stamp, before_write, "opening Pulse wrote a row")
	var pulse_doors := 0
	for id in ids:
		if str(id).begins_with("pulse:"):
			pulse_doors += 1
	assert_gte(pulse_doors, 6, "the pulse screen lost its lens or category doors")
	remove_child(screen)
	screen.free()


func test_the_view_edge_cases_are_exercised() -> void:
	var season = _fresh("view_edges")
	var club := _club(season)
	var other := _club(season, 1)
	season.set_interest(club, true)
	season.set_interest(other, true)
	var date := str(season.save.current_date())
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club]).get("id", ""))
	LeagueInterestEvent.capture_suspension(season.save, date, club, player, "red", 2, "")
	LeagueInterestEvent.capture_job(season.save, date, "sack", other, "M1", "", "", 1)
	LeagueInterestEvent.add(season.save, "transfer", "mystery", date, club, other, player,
		"", "", "", "[]", "edge-1")
	LeagueInterestEvent.add(season.save, "transfer", "signed", date, club, "", player,
		"", "war", "W1", "{}", "edge-2")
	LeagueInterestEvent.add(season.save, "transfer", "signed", date, club, "", player,
		"", "deal", "D1", "{}", "edge-3")
	var fake := FakeNewsScreen.new()
	fake.state = LeagueUiState.new()
	fake.season = season
	var view := LeagueInterestNewsView.build(fake, season.state(), season)
	assert_gte((view["events"] as Array).size(), 5, "the edge view dropped an event")
	assert_eq(LeagueInterestNewsView._ban_reason("red"), "RED CARD", "red read another ban")
	assert_eq(LeagueInterestNewsView._ban_reason("second_yellow"), "TWO YELLOWS",
		"two yellows read another ban")
	assert_eq(LeagueInterestNewsView._ban_reason("yellow"), "YELLOW CARDS",
		"yellow read another ban")
	assert_eq(LeagueInterestNewsView._ban_reason("odd"), "ODD", "an odd ban lost its label")
	assert_eq(LeagueInterestNewsView._competition(""), "ALL COMPETITIONS",
		"an empty competition lost its label")
	assert_true(LeagueInterestNewsView._payload("[]").is_empty(),
		"an array payload read as data")
	var injury := LeagueInterestNewsView._decorate({"kind": "injury", "subkind": "knock",
		"club_id": club, "player_id": player, "player_name": "P", "club_name": "C",
		"payload": "{}", "viewed": 0}, "injuries")
	assert_true(str(injury.get("headline", "")).contains("INJURED"), "the injury edge lost its headline")
	var mystery := LeagueInterestNewsView._decorate({"kind": "transfer", "subkind": "mystery",
		"club_id": club, "club_name": "C", "payload": "", "viewed": 0}, "transfers")
	assert_true(str(mystery.get("headline", "")).contains("MYSTERY"),
		"an unknown transfer kind lost its label")
	var war := LeagueInterestNewsView._decorate({"kind": "transfer", "subkind": "signed",
		"club_id": club, "club_name": "C", "ref_kind": "war", "ref_id": "W1",
		"payload": "", "viewed": 0}, "transfers")
	assert_eq(str(war.get("door", "")), "war:W1", "the war door went missing")
	var deal := LeagueInterestNewsView._decorate({"kind": "transfer", "subkind": "signed",
		"club_id": club, "club_name": "C", "ref_kind": "deal", "ref_id": "D1",
		"payload": "", "viewed": 0}, "transfers")
	assert_eq(str(deal.get("door", "")), "deal:D1", "the deal door went missing")
	var injury_club := LeagueInterestNewsView._decorate({"kind": "injury", "subkind": "knock",
		"club_id": club, "club_name": "C", "player_id": "", "payload": "{}", "viewed": 0},
		"injuries")
	assert_true(str(injury_club.get("door", "")).begins_with("club:"),
		"the club fallback door went missing")
	assert_false(LeagueInterestNewsView.build(FakeNewsScreen.new(), {}, null)["events"] != [],
		"a null season drew events")
	fake.touch = true
	var shaped := LeagueInterestNewsView.build(fake, season.state(), season)
	var sheet := LeagueInterestNewsSheet.new()
	for raw in [Vector2(1600, 900), Vector2(913, 411)]:
		var vp: Vector2 = raw
		var items: Array = sheet.layout(vp, shaped)
		var chips := 0
		for item in items:
			if str(item.get("id", "")).begins_with("inews:club:"):
				chips += 1
		assert_gte(chips, 2, "the club chips went missing at %s" % vp)
	assert_false(LeagueViewPageBuilders.interest_news(fake).is_empty(), "the page builder dropped the view")


func _followed(season) -> String:
	var today := str(season.save.current_date())
	var club := str(PLDatabase.row(
		"SELECT home_club_id FROM league_fixture WHERE kickoff = ? ORDER BY id LIMIT 1;",
		[today]).get("home_club_id", ""))
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	return club


func _fake(season, mode: String) -> FakeReasonScreen:
	var fake := FakeReasonScreen.new()
	fake.season = season
	fake.mode = mode
	return fake


func test_the_band_hides_without_auto_advance_or_a_shortlist() -> void:
	var season = _fresh("hidden")
	var fake := _fake(season, LeagueModes.MODE_HUB)
	assert_false(bool(LeagueReason.build(fake).get("visible", false)),
		"the band showed with no shortlist")
	_followed(season)
	assert_true(bool(LeagueReason.build(fake).get("visible", false)),
		"the band hid with Auto advance active")
	LeagueInterest.set_auto_advance(season.save, false)
	assert_false(bool(LeagueReason.build(fake).get("visible", false)),
		"the band showed with Auto advance off")
	fake.mode = LeagueModes.MODE_TABLE
	LeagueInterest.set_auto_advance(season.save, true)
	assert_false(bool(LeagueReason.build(fake).get("visible", false)),
		"the band showed on a screen it does not own")


func test_the_hub_band_names_the_followed_fixture_club() -> void:
	var season = _fresh("hub")
	var club := _followed(season)
	var data := LeagueReason.build(_fake(season, LeagueModes.MODE_HUB))
	assert_true(bool(data.get("visible", false)), "the hub band hid")
	var found := false
	for row in data.get("rows", []):
		if str((row as Dictionary).get("club_id", "")) == club:
			found = true
			assert_true(str((row as Dictionary).get("text", "")).contains("fixtures"),
				"the hub reason named another cause")
	assert_true(found, "the hub band dropped the followed club")


func test_a_stop_notice_wins_and_is_truthful() -> void:
	var season = _fresh("stop")
	_followed(season)
	var fake := _fake(season, LeagueModes.MODE_HUB)
	fake.state.advance_notice = "STOPPED AT 20/AUG/2026"
	var data := LeagueReason.build(fake)
	assert_true((data.get("rows", []) as Array).is_empty(),
		"a stopped band still listed club reasons")
	var text := " ".join(PackedStringArray(data.get("lines", [])))
	assert_true(text.contains("stopped Auto advance"), "the stopped band lost its reason")
	assert_true(text.contains("CONTINUE"), "the stopped band lost the continue hint")


func test_the_news_band_groups_events_by_club() -> void:
	var season = _fresh("news")
	var club := _followed(season)
	var date := str(season.save.current_date())
	LeagueInterestEvent.capture_injury(season.save, date, club,
		str(PLDatabase.row("SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club])
			.get("id", "")), "muscle", 14, "")
	var data := LeagueReason.build(_fake(season, LeagueScreen.MODE_INTEREST_NEWS))
	var found := false
	for row in data.get("rows", []):
		if str((row as Dictionary).get("club_id", "")) == club:
			found = true
	assert_true(found, "the news band dropped the followed club")


func test_the_transfers_band_falls_back_truthfully() -> void:
	var season = _fresh("manual")
	var club := _followed(season)
	var data := LeagueReason.build(_fake(season, LeagueModes.MODE_TRANSFERS))
	var text := " ".join(PackedStringArray(data.get("lines", [])))
	assert_true(text.contains("manually"), "the manual fallback lost its wording")
	var found := false
	for row in data.get("rows", []):
		if str((row as Dictionary).get("club_id", "")) == club:
			found = true
	assert_true(found, "the manual fallback dropped the followed club")


func test_the_layer_toggles_and_exposes_club_links() -> void:
	var season = _fresh("layer")
	var club := _followed(season)
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.visible = true
	screen.refresh()
	screen.get_meta("reason_layer")._process(0.3)
	assert_true(screen.get_meta("reason_layer").visible, "the layer did not show on the hub")
	var pill: Rect2 = screen.get_meta("reason_layer").pill_rect
	assert_true(pill.size.x > 0.0, "the pill drew no hit area")
	assert_eq(screen.button_at(pill.get_center()), "reason:toggle",
		"the pill did not answer its press")
	screen.click("reason:toggle")
	assert_true(bool(screen.get_meta("reason_open", false)), "the pill did not open the tray")
	assert_true(screen.get_meta("reason_layer").visible, "the open tray hid the band")
	var hit := ""
	for zone in screen.get_meta("reason_layer")._zones:
		if str((zone as Dictionary).get("id", "")) == "club:" + club:
			hit = screen.get_meta("reason_layer").hit(((zone as Dictionary)["rect"] as Rect2).get_center())
	assert_eq(hit, "club:" + club, "the club name is not a clickable door")
	screen.queue_free()


class FakeReasonScreen:
	var state := LeagueUiState.new()
	var season = null
	var mode := "hub"
	var touch := false
