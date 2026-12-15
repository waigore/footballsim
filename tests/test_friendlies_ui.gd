extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_friendlies_ui")
var CACHE_DIR := TestScratch.dir("cache_friendlies_ui")
const SEED := 707
const PRISTINE := "_pristine.sqlite"

var opened: Array = []


class StubScreen extends RefCounted:
	var state := {"calendar_filter": ""}


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_friendlies_ui_pristine", "generated", "fixture_days",
		SEED, ["PL"])
	assert_not_null(built, "the friendlies UI pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_calendar_filters_expose_friendlies() -> void:
	var season := _fresh("calendar_filter")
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
	var season := _fresh("calendar_layout")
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
