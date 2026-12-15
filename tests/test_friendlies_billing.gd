extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_friendlies_billing")
var CACHE_DIR := TestScratch.dir("cache_friendlies_billing")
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
	var built := LeagueSeason.create("_friendlies_billing_pristine", "generated", "fixture_days",
		SEED, ["PL"])
	assert_not_null(built, "the friendlies billing pristine was not created")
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


func test_billing_names_a_season_friendly_without_a_matchday() -> void:
	var season := _fresh("billing")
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
	var season := _fresh("venue")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? "
		+ "AND venue <> '' ORDER BY id LIMIT 1;", [Friendlies.ONE_OFF_ID])
	assert_false(fx.is_empty(), "no neutral friendly venue is stored")
	var venue := MatchVenue.of(fx, str(fx["home_club_id"]))
	assert_true(bool(venue.get("neutral", false)), "a friendly neutral venue read as home")
	assert_eq(str(venue.get("name", "")), str(fx["venue"]), "the friendly venue named another stadium")
