extends GdToolsTest


var opened: Array = []


class StubScreen extends RefCounted:
	var state := {"calendar_filter": ""}


func before_all() -> void:
	TestFriendliesFixture.open("friendlies_ui")
	assert_true(TestFriendliesFixture.ready(), "the friendlies pristine was not created")


func after_all() -> void:
	TestFriendliesFixture.close(opened)


func _fresh(name: String):
	var season := TestFriendliesFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_calendar_filters_expose_friendlies() -> void:
	var season = _fresh("calendar_filter")
	var filters := LeagueCalendarViewBuilder.filters(season, "")
	var ids: Array = []
	for row in filters:
		ids.append(str((row as Dictionary).get("id", "")))
	assert_true(ids.has(Friendlies.FILTER), "the calendar has no friendly filter chip")
	var chip := {}
	for row in filters:
		if str((row as Dictionary).get("id", "")) == Friendlies.FILTER:
			chip = row
	assert_eq(str(chip.get("label", "")), "FRIENDLY", "the friendly filter chip has another label")
	var screen := StubScreen.new()
	screen.state["calendar_filter"] = Friendlies.FILTER
	var friendly := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? LIMIT 1;",
		[Friendlies.ONE_OFF_ID])
	assert_false(friendly.is_empty(), "the save has no friendly fixture")
	var league := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' LIMIT 1;")
	assert_true(LeagueCalendar._keep(screen, friendly), "the friendly filter hid a friendly")
	assert_false(LeagueCalendar._keep(screen, league), "the friendly filter kept a league fixture")


func test_calendar_surfaces_friendly_and_cup_names() -> void:
	assert_eq(LeagueCalendarBoard.mark_token(Friendlies.ONE_OFF_ID), "FRIENDLY",
		"a one-off friendly is not marked FRIENDLY")
	assert_eq(LeagueCalendarBoard.mark_token(Friendlies.TOUR_EMIRATES), "EMIRATES CUP",
		"an Emirates Cup fixture is not marked with its name")
	assert_eq(LeagueExtra.league_head_text(Friendlies.TOUR_EMIRATES, 1, "D1"),
		"EMIRATES CUP  ·  DAY ONE", "the cup day heading lost its round")
	assert_eq(LeagueExtra.league_head_text("PL", 1), "PREMIER LEAGUE  ·  GW 1",
		"a league heading changed shape")
	var season = _fresh("calendar_layout")
	var fx := PLDatabase.row(
		"SELECT f.*, h.name AS home_name, a.name AS away_name FROM league_fixture f "
		+ "JOIN club h ON h.id = f.home_club_id JOIN club a ON a.id = f.away_club_id "
		+ "WHERE f.competition_id = ? ORDER BY f.kickoff, f.id LIMIT 1;",
		[Friendlies.ONE_OFF_ID])
	assert_false(fx.is_empty(), "the save has no friendly fixture to lay out")
	var view := {
		"month": str(fx["kickoff"]).substr(0, 7), "day": str(fx["kickoff"]), "touch": false,
		"filters": [], "days": {}, "day_fixtures": [fx], "interests": [],
	}
	var items: Array = LeagueCalendarView.new().layout(Vector2(1600, 900), view)
	var found := false
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "league_head":
			assert_eq(str((item as Dictionary).get("competition", "")),
				Friendlies.ONE_OFF_ID, "the friendly day listed another competition head")
			found = true
	assert_true(found, "the calendar day list hid the friendly heading")


func test_billing_names_a_season_friendly_without_a_matchday() -> void:
	var season = _fresh("billing")
	var oneoff := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[Friendlies.ONE_OFF_ID])
	assert_false(oneoff.is_empty(), "the save has no one-off friendly")
	var billing := MatchBilling.new()
	billing.bind_fixture(str(oneoff["home_club_id"]), oneoff)
	assert_true(billing.friendly, "a season friendly was not billed as a friendly")
	assert_true(billing.season_friendly, "a season friendly lost its season marker")
	assert_eq(billing.chrome_name(), "FRIENDLY", "a season friendly lost its chrome name")
	assert_eq(billing.caption(), "FRIENDLY", "a season friendly was captioned as a league round")
	assert_eq(billing.round_label(), "", "a one-off friendly grew a round label")
	assert_eq(billing.matchday, 0, "a season friendly was given a league matchday")

	assert_true(billing.prose_name().begins_with("the "),
		"a season friendly lost its prose name")
	var cup := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[Friendlies.TOUR_EMIRATES])
	assert_false(cup.is_empty(), "the save has no Emirates Cup fixture")
	var cup_billing := MatchBilling.new()
	cup_billing.bind_fixture(str(cup["home_club_id"]), cup)
	assert_eq(cup_billing.chrome_name(), "EMIRATES CUP", "a friendly cup lost its name")

	cup_billing.leg = 2
	cup_billing.legs = 2
	assert_true(cup_billing.round_label().contains("2ND LEG"),
		"a two-legged friendly cup lost its leg label")
	assert_true(cup_billing.caption().contains("EMIRATES CUP"), "the cup caption lost the cup")
	assert_false(cup_billing.caption().contains("GW"), "a friendly cup used a league matchday")
	var league := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' ORDER BY id LIMIT 1;")
	var league_billing := MatchBilling.new()
	league_billing.bind_fixture(str(league["home_club_id"]), league)
	assert_false(league_billing.friendly, "a league fixture was billed as a friendly")
	assert_eq(league_billing.caption(), "PREMIER LEAGUE · GW 1",
		"the league caption changed shape")

	assert_eq(league_billing.prose_name(), "the " + league_billing.full_name,
		"a league billing lost its prose name")
	var picker := MatchBilling.new()
	picker.bind_fixture("ENG-MUN1", {})
	assert_eq(picker.caption(), MatchBilling.FRIENDLY_CAPTION,
		"the picker friendly caption changed shape")

	assert_eq(picker.prose_name(), "a friendly", "a picker friendly lost its prose name")
	assert_eq(str(MatchBenchRules.for_fixture(Friendlies.TOUR_EMIRATES, "D1", 1, true)
		.get("decider", "pens")), "", "an Emirates round gained a decider")
	assert_eq(str(MatchBenchRules.for_fixture(Friendlies.TOUR_EMIRATES, "D1", 1, false)
		.get("decider", "pens")), "", "an aggregate wall guarded a friendly round")

	assert_eq(MatchBilling._ordinal(1), "1ST", "the ordinal lost first")
	assert_eq(MatchBilling._ordinal(2), "2ND", "the ordinal lost second")
	assert_eq(MatchBilling._ordinal(3), "3RD", "the ordinal lost third")
	assert_eq(MatchBilling._ordinal(11), "11TH", "the ordinal lost eleventh")


func test_match_venue_reads_the_friendly_neutral_venue() -> void:
	var season = _fresh("venue")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? "
		+ "AND venue <> '' ORDER BY id LIMIT 1;", [Friendlies.ONE_OFF_ID])
	assert_false(fx.is_empty(), "no neutral friendly venue is stored")
	var venue := MatchVenue.of(fx, str(fx["home_club_id"]))
	assert_true(bool(venue.get("neutral", false)), "a friendly neutral venue read as home")
	assert_eq(str(venue.get("name", "")), str(fx["venue"]), "the friendly venue named another stadium")


func test_staggered_friendly_cards_keep_their_own_next_dates() -> void:
	var season = _fresh("staggered_cards")
	PLDatabase.execute(
		"UPDATE league_fixture SET kickoff = '2026-09-20' WHERE competition_id = 'FRH_PL';")
	PLDatabase.execute(
		"UPDATE league_fixture SET kickoff = '2027-01-15' WHERE competition_id = 'FRH_LL';")
	var cards := LeaguePreseasonCards.preseason(season)
	var england := {}
	var spain := {}
	for raw in cards:
		var card: Dictionary = raw
		if str(card.get("id", "")) == Friendlies.HOSTED_PREFIX + "PL":
			england = card
		if str(card.get("id", "")) == Friendlies.HOSTED_PREFIX + "LL":
			spain = card
	assert_false(england.is_empty(), "the England hosted cup lost its card")
	assert_false(spain.is_empty(), "the Spain hosted cup lost its card")
	assert_eq(str(england.get("next_date", "")), "2026-09-20",
		"the England pre-season card lost its staggered date")
	assert_eq(str(spain.get("next_date", "")), "2027-01-15",
		"the Spain pre-season card lost its staggered date")
	assert_ne(str(england.get("next_date", "")), str(spain.get("next_date", "")),
		"staggered hosted cups collapsed into one date block")
	var friendly := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY kickoff, id LIMIT 1;",
		[Friendlies.HOSTED_PREFIX + "PL"])
	assert_false(friendly.is_empty(), "the England hosted cup has no staggered fixture")
	assert_eq(LeagueCalendarBoard.mark_token(str(friendly["competition_id"])), "ENGLAND CUP",
		"the staggered cup did not keep its calendar name")
	var filters := LeagueCalendarViewBuilder.filters(season, Friendlies.FILTER)
	var has_friendly := false
	for row in filters:
		if str((row as Dictionary).get("id", "")) == Friendlies.FILTER:
			has_friendly = true
	assert_true(has_friendly, "the staggered calendar lost its FRIENDLY filter")
