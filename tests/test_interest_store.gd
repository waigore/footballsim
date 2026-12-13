extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_interest_store")
var CACHE_DIR := TestScratch.dir("cache_interest_store")
const SEED := 1638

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
	var built := LeagueSeason.create("Interest Store", "generated", "", SEED)
	assert_not_null(built, "the interest pristine was not created")
	LeagueInterest.set_setup_done(built.save, false)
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


func test_a_new_save_starts_on_and_a_loaded_save_defaults_once() -> void:
	var season := _fresh("defaults")
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"a new save did not start with Auto advance on")
	assert_false(LeagueInterest.setup_done(season.save), "a new save skipped setup")
	assert_eq(LeagueInterest.count(season.save), 0, "a new save followed a club")
	assert_false(LeagueInterest.active(season.save),
		"Auto advance was active with an empty shortlist")
	var club := _club(season)
	season.set_interest(club, true)
	assert_true(LeagueInterest.active(season.save),
		"Auto advance stayed inactive after following a club")
	LeagueInterest.set_auto_advance(season.save, false)
	assert_false(LeagueInterest.active(season.save), "Auto advance stayed active when off")
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [LeagueInterest.AUTO_KEY])
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [LeagueInterest.SETUP_KEY])
	season.save.meta.erase(LeagueInterest.AUTO_KEY)
	season.save.meta.erase(LeagueInterest.SETUP_KEY)
	LeagueInterest.ensure_defaults(season.save)
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"an existing save with a shortlist did not default on")
	assert_true(LeagueInterest.setup_done(season.save),
		"an existing save was sent back through setup")


func test_alerts_default_on_except_rumours_and_follow_cleanup() -> void:
	var season := _fresh("alerts")
	var club := _club(season)
	season.set_interest(club, true)
	var mask := LeagueInterestAlerts.mask_for(season.save, club)
	assert_eq(mask, LeagueInterestAlerts.DEFAULT_MASK, "the default mask changed")
	assert_true(LeagueInterestAlerts.allows_kind(mask, "signed"),
		"completed deals were off by default")
	assert_false(LeagueInterestAlerts.allows_kind(mask, "rumour"),
		"rumours were on by default")
	LeagueInterestAlerts.set_mask(season.save, club,
		LeagueInterestAlerts.flip(mask, LeagueInterestAlerts.BIT_RUMOUR))
	assert_true(LeagueInterestAlerts.allows_kind(
		LeagueInterestAlerts.mask_for(season.save, club), "rumour"),
		"the rumour toggle did not stick")
	LeagueInterestAlerts.reset(season.save, club)
	assert_false(LeagueInterestAlerts.allows_kind(
		LeagueInterestAlerts.mask_for(season.save, club), "rumour"),
		"reset kept rumours on")
	season.set_interest(club, false)
	assert_true(PLDatabase.row(
		"SELECT club_id FROM league_interest_alerts WHERE club_id = ?;", [club]).is_empty(),
		"unfollowing left the alert row behind")


func test_the_inbox_tracks_viewed_and_dedupes() -> void:
	var season := _fresh("inbox")
	var club := _club(season)
	season.set_interest(club, true)
	var date := str(season.save.current_date())
	assert_true(LeagueInterestEvent.add(season.save, "injury", "muscle", date, club,
		"", "P1", "", "absence", "e1", "{}"), "the event did not save")
	LeagueInterestEvent.add(season.save, "injury", "muscle", date, club,
		"", "P1", "", "absence", "e1", "{}")
	assert_eq(LeagueInterestEvent.count(season.save), 1, "a duplicate event landed")
	assert_eq(LeagueInterestEvent.unviewed(season.save, date).size(), 1,
		"the inbox did not hold the unviewed event")
	assert_eq(LeagueInterestEvent.mark_viewed(season.save, date), 1,
		"the viewed mark did not land")
	assert_eq(LeagueInterestEvent.unviewed(season.save, date).size(), 0,
		"the event stayed unviewed")


func test_capture_records_only_followed_clubs_and_honours_masks() -> void:
	var season := _fresh("capture")
	var club := _club(season)
	var other := _club(season, 1)
	season.set_interest(club, true)
	var date := str(season.save.current_date())
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club]).get("id", ""))
	assert_true(LeagueInterestEvent.capture_injury(season.save, date, club, player,
		"muscle", 14, ""), "the followed injury was not captured")
	assert_false(LeagueInterestEvent.capture_injury(season.save, date, other, player,
		"muscle", 14, ""), "an unfollowed injury was captured")
	assert_true(LeagueInterestEvent.capture_transfer(season.save, date, "signed", club,
		"", "P1", "deal", "D1"), "a signed deal was not captured")
	assert_false(LeagueInterestEvent.capture_transfer(season.save, date, "rumour", club,
		"", "P1", "deal", "D2"), "a rumour was captured with rumours off")
	assert_eq(LeagueInterestEvent.count(season.save), 2, "the inbox dropped an event")
