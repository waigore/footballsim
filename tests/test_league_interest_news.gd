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
	var built := LeagueSeason.create("Interest News", "generated", "", SEED)
	assert_not_null(built, "the news pristine was not created")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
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


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(season: LeagueSeason, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1 OFFSET ?;",
		[offset]).get("id", ""))


func _player(season: LeagueSeason, club: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [club]).get("id", ""))


func test_injury_and_suspension_land_in_the_inbox() -> void:
	var season := _fresh("abc")
	var club := _club(season)
	var other := _club(season, 1)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var player := _player(season, club)
	assert_true(player != "", "the club has no player")
	LeagueSeason.active = season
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
	var season := _fresh("mask")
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
	var season := _fresh("jobs")
	var club := _club(season)
	var other := _club(season, 1)
	assert_true(season.set_interest(club, true), "the save did not take the first follow")
	assert_true(season.set_interest(other, true), "the save did not take the second follow")
	LeagueSave.current = season.save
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
	var season := _fresh("ffp")
	var club := _club(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	LeagueSave.current = season.save
	assert_true(MarketNewsWrite.ffp("ffp_book", club, 3, str(season.save.current_date())),
		"the sanction did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 1, "the sanction was not captured")


func test_the_view_groups_filters_and_decorates() -> void:
	var season := _fresh("view")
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
	state.interest_news_filter = "injuries"
	var only := LeagueInterestNewsView.build(fake, season.state(), season)
	assert_eq((only["events"] as Array).size(), 1, "the filter did not narrow the cards")
	var card: Dictionary = (only["events"] as Array)[0]
	assert_true(str(card.get("headline", "")).contains("INJURED"),
		"the injury card lost its headline")
	assert_true(str(card.get("door", "")).begins_with("player:"),
		"the injury card lost its player door")
	state.interest_news_filter = ""
	state.interest_news_club = other
	var club_view := LeagueInterestNewsView.build(fake, season.state(), season)
	var seen_other := false
	for row in club_view["events"]:
		if str((row as Dictionary).get("club_id", "")) == other \
				or str((row as Dictionary).get("club_name", "")) == str(
					PLDatabase.row("SELECT name FROM club WHERE id = ?;", [other]).get("name", "")):
			seen_other = true
	assert_true(seen_other, "the club filter dropped the club's events")


func test_the_sheet_draws_cards_and_a_primary_continue() -> void:
	var season := _fresh("sheet")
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


func test_leaving_the_sheet_marks_the_events_viewed() -> void:
	var season := _fresh("viewed")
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


class FakeNewsScreen:
	const MODE_INTEREST_NEWS := "interest_news"
	const MODE_REPORT := "report"
	var state := LeagueUiState.new()
	var season: LeagueSeason = null
	var touch := false
	var mode := "interest_news"
	var busy_finish := Callable()
	var busy_stop_ok := false

	func refresh() -> void:
		pass
