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
	var built := LeagueSeasonInterest.create("Interest Store", "generated", "", SEED)
	assert_not_null(built, "the interest pristine was not created")
	LeagueInterest.set_setup_done(built.save, false)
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


func _fresh(name: String) -> LeagueSeasonInterest:
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(season: LeagueSeasonInterest, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1 OFFSET ?;",
		[offset]).get("id", ""))


func test_the_preference_persists_and_a_loaded_save_defaults_once() -> void:
	var season := _fresh("defaults")
	LeagueInterest.set_auto_advance(season.save, true)
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"the Auto advance value did not persist")
	assert_eq(LeagueInterest.count(season.save), 0, "a new save followed a club")
	assert_false(LeagueInterest.active(season.save),
		"Auto advance was active with an empty shortlist")
	var club := _club(season)
	season.set_interest(club, true)
	assert_true(LeagueInterest.watch_pref(season.save, club),
		"a new follow did not prefer watch")
	LeagueInterest.set_watch_pref(season.save, club, false)
	assert_false(LeagueInterest.watch_pref(season.save, club),
		"the watch preference did not stick")
	LeagueInterest.set_watch_pref(season.save, club, true)
	assert_true(LeagueInterest.watch_pref(season.save, club),
		"the watch preference did not reset")
	assert_true(LeagueInterest.active(season.save),
		"Auto advance stayed inactive after following a club")
	LeagueInterest.set_auto_advance(season.save, false)
	assert_false(LeagueInterest.active(season.save), "Auto advance stayed active when off")
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [LeagueInterest.AUTO_KEY])
	season.save.meta.erase(LeagueInterest.AUTO_KEY)
	LeagueInterest.ensure_defaults(season.save)
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"an existing save with a shortlist did not default on")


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


func test_the_accessors_and_capture_helpers_are_exercised() -> void:
	var season := _fresh("accessors")
	var club := _club(season)
	season.set_interest(club, true)
	assert_true(LeagueInterest.ready(season.save), "the save was not the open database")
	assert_true(LeagueInterest.follows(season.save, club), "the follow did not read back")
	assert_eq(LeagueInterest.ids(season.save), [club], "the shortlist ids moved")
	assert_eq(LeagueInterest.count(season.save), 1, "the shortlist count moved")
	assert_eq(LeagueInterest.set_setup_done(season.save, false), true,
		"the setup mark did not save")
	assert_false(LeagueInterest.setup_done(season.save), "the setup mark did not read back")
	assert_true(LeagueInterest.set_setup_done(season.save, true), "setup did not close")
	assert_true(LeagueInterest.set_auto_advance(season.save, true), "Auto advance did not save")
	assert_eq(LeagueInterest.auto_advance(season.save), "on", "Auto advance did not read back")
	var mask := LeagueInterestAlerts.mask_for(season.save, club)
	assert_true(LeagueInterestAlerts.has(mask, LeagueInterestAlerts.BIT_SIGNED),
		"the signed bit was missing")
	assert_eq(LeagueInterestAlerts.bit_for("rumour"), LeagueInterestAlerts.BIT_RUMOUR,
		"the rumour bit moved")
	assert_eq(str(LeagueInterestAlerts.category("bids").get("id", "")), "bids",
		"the category lookup moved")
	assert_true(LeagueInterestEvent.is_transfer("signed"), "a transfer kind was missed")
	assert_false(LeagueInterestEvent.is_transfer("injury"), "an injury read as a transfer")
	var date := str(season.save.current_date())
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club]).get("id", ""))
	assert_true(LeagueInterestEvent.capture_suspension(season.save, date, club, player,
		"red", 2, "PL"), "the suspension was not captured")
	assert_true(LeagueInterestEvent.capture_job(season.save, date, "sack", club, "M1",
		"", "form", 1), "the job news was not captured")
	LeagueInterestEvent.add(season.save, "transfer", "rumour", date, club, "", player,
		"deal", "D-RO", "{}", "ro-1")
	assert_eq(LeagueInterestEvent.unviewed(season.save, date).size(), 2,
		"an off-category event should not count as unviewed")
	var feed := LeagueInterestEvent.feed(season.save)
	assert_gte(feed.size(), 3, "the feed dropped the stored events")
	assert_gte(LeagueInterestEvent.count(season.save), 3, "the inbox lost an event")
	assert_eq(LeagueInterestEvent.mark_viewed(season.save, "2000-01-01"), 0,
		"an empty day marked events")


func test_the_missing_auto_key_falls_back_to_the_shortlist() -> void:
	var season := _fresh("fallback")
	var club := _club(season)
	season.set_interest(club, true)
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [LeagueInterest.AUTO_KEY])
	season.save.meta.erase(LeagueInterest.AUTO_KEY)
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"a missing key with a shortlist did not default on")


func test_the_guard_paths_are_exercised() -> void:
	assert_false(LeagueInterest.ready(null), "a null save read as ready")
	assert_false(LeagueInterest.follows(null, "X"), "a null save followed a club")
	assert_eq(LeagueInterest.ids(null), [], "a null save listed a shortlist")
	assert_eq(LeagueInterest.count(null), 0, "a null save counted a shortlist")
	assert_eq(LeagueInterest.auto_advance(null), "off", "a null save read Auto advance on")
	assert_false(LeagueInterest.set_auto_advance(null, true), "a null save took a preference")
	assert_true(LeagueInterest.watch_pref(null, "X"), "a null save read an Auto preference")
	assert_false(LeagueInterest.set_watch_pref(null, "X", false),
		"a null save took a watch preference")
	assert_false(LeagueInterest.set_club_watch(null, "X", false), "a null save took a club watch")
	assert_true(LeagueInterest.setup_done(null), "a null save read setup as open")
	assert_false(LeagueInterest.set_setup_done(null, true), "a null save took a setup mark")
	LeagueInterest.ensure_defaults(null)
	var stray := TestScratch.stray_save
	assert_false(LeagueInterest.ready(stray), "an unopened save read as ready")
	assert_false(LeagueInterest.set_watch_pref(stray, "", false),
		"an empty club took a watch preference")
	assert_false(LeagueInterest.set_club_watch(stray, "", false), "an empty club took a club watch")
	assert_false(LeagueInterest.follows(stray, "X"), "an unopened save followed a club")
	assert_eq(LeagueInterest.ids(stray), [], "an unopened save listed a shortlist")
	assert_eq(LeagueInterestAlerts.mask_for(null, "X"), LeagueInterestAlerts.DEFAULT_MASK,
		"a null save returned another mask")
	assert_eq(LeagueInterestAlerts.mask_for(stray, "X"), LeagueInterestAlerts.DEFAULT_MASK,
		"an unopened save returned another mask")
	assert_eq(LeagueInterestAlerts.mask_for(stray, ""), LeagueInterestAlerts.DEFAULT_MASK,
		"an empty club returned another mask")
	assert_false(LeagueInterestAlerts.set_mask(null, "X", 1), "a null save took a mask")
	assert_false(LeagueInterestAlerts.set_mask(stray, "", 1), "an empty club took a mask")
	LeagueInterestAlerts.ensure(null, "X")
	LeagueInterestAlerts.ensure(stray, "")
	assert_false(LeagueInterestAlerts.reset(null, "X"), "a null save reset a mask")
	LeagueInterestAlerts.remove(null, "X")
	LeagueInterestAlerts.remove(stray, "")
	assert_eq(LeagueInterestAlerts.bit_for("nope"), 0, "an unknown kind took a bit")
	assert_true(LeagueInterestAlerts.allows_kind(0, "nope"), "an unknown kind was blocked")
	assert_true(LeagueInterestAlerts.category("nope").is_empty(), "an unknown category opened")
	assert_false(LeagueInterestEvent.add(null, "injury", "", "", ""), "a null save took an event")
	assert_false(LeagueInterestEvent.add(stray, "injury", "", "2026-08-15", "X"),
		"an unopened save took an event")
	assert_eq(LeagueInterestEvent.unviewed(null, "2026-08-15"), [],
		"a null save listed unviewed events")
	assert_eq(LeagueInterestEvent.mark_viewed(null, "2026-08-15"), 0,
		"a null save marked events")
	assert_eq(LeagueInterestEvent.count(null), 0, "a null save counted events")
	assert_eq(LeagueInterestEvent.feed(null), [], "a null save fed events")
	assert_false(LeagueInterestEvent.capture_injury(null, "2026-08-15", "X", "P", "knock",
		3, ""), "a null save captured an injury")
	assert_false(LeagueInterestEvent.capture_suspension(null, "2026-08-15", "X", "P", "red",
		1, "PL"), "a null save captured a suspension")
	assert_false(LeagueInterestEvent.capture_transfer(null, "2026-08-15", "signed", "X",
		"", "P", "deal", "D"), "a null save captured a transfer")
	assert_false(LeagueInterestEvent.capture_job(null, "2026-08-15", "sack", "X", "M",
		"", "", 1), "a null save captured job news")


func test_the_oracle_reports_each_auto_advance_break() -> void:
	var season := _fresh("oracle_breaks")
	var save := season.save
	var date := str(save.current_date())
	save.put_meta(LeagueInterest.AUTO_KEY, "on")
	assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
		"a readable Auto advance value reported a breach")
	PLDatabase.execute(
		"INSERT OR IGNORE INTO league_interest_alerts (club_id, transfers_mask) "
		+ "SELECT id, 63 FROM club WHERE id NOT IN (SELECT club_id FROM league_interest) LIMIT 1;")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-04"),
		"an alert without a follow slipped through")
	PLDatabase.execute("DELETE FROM league_interest_alerts;")
	save.put_meta(LeagueInterest.AUTO_KEY, "maybe")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-04"),
		"an invalid Auto advance value slipped through")
	save.put_meta(LeagueInterest.AUTO_KEY, "off")
	var club := _club(season)
	PLDatabase.execute("INSERT OR IGNORE INTO league_interest (club_id) VALUES (?);", [club])
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-04"),
		"a followed club without alert settings slipped through")
	PLDatabase.execute("INSERT OR IGNORE INTO league_interest_alerts (club_id, transfers_mask) VALUES (?, 63);", [club])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, home_club_id, "
		+ "away_club_id, status, watched, season_index) SELECT 'oracle-skip', 'PL', 1, "
		+ "'2020-01-01', MIN(id), MAX(id), 'pending', 1, 0 FROM club WHERE competition_id = 'PL';")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-05"),
		"a skipped watched fixture slipped through")
	LeagueInterestEvent.add(save, "injury", "knock", "2020-01-02", club, "", "P1", "",
		"absence", "oracle-old", "{}", "oracle-old")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-05"),
		"a skipped unviewed event slipped through")
	LeagueInterestEvent.add(save, "injury", "knock", date, club, "", "P1", "", "absence",
		"oracle-bad", "{}", "oracle-bad")
	PLDatabase.execute("UPDATE interest_event SET viewed = 2 WHERE dedupe_key = 'oracle-bad';")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-06"),
		"an invalid viewed mark slipped through")
	PLDatabase.execute("UPDATE interest_event SET kind = '' WHERE dedupe_key = 'oracle-bad';")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-06"),
		"an event without a kind slipped through")
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, home_club_id, "
		+ "away_club_id, status, watched, season_index) SELECT 'oracle-day', 'PL', 1, "
		+ "'2020-01-03', MIN(id), MAX(id), 'pending', 0, 0 FROM club WHERE competition_id = 'PL';")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-07"),
		"an unplayed fixture before the clock slipped through")
	save.put_meta("status", "complete")
	assert_true(_ids(InterestConstraints.scan("interest")).has("C-INT-08"),
		"a complete season with unplayed fixtures slipped through")
	save.put_meta("status", "in_progress")
	PLDatabase.execute("DELETE FROM save_meta WHERE key = 'current_date';")
	save.meta.erase("current_date")
	InterestConstraints.scan("interest")
	save.set_date(date)


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out
