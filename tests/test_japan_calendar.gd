extends GdToolsTest


const SAVE_DIR := "saves_japan_calendar"
const CACHE_DIR := "cache_japan_calendar"
const J1 := {"season_start": "2027-08-07", "season_end": "2028-06-06",
	"winter_break": {"from": "2026-12-20", "to": "2027-02-12"}}

var season = null
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonBoot.create("_jpn_calendar", "generated", "", 2283, ["J1L", "J2L"])
	assert_not_null(season, "the J1 and J2 season was not created")


func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func test_the_break_follows_a_shifted_season_by_month_and_day() -> void:
	assert_eq(FixtureBreak.span(J1), ["2027-12-20", "2028-02-12"])
	var gap := FixtureBreak.window(J1)
	assert_true(FixtureBreak.covers(gap, "2027-12-20"))
	assert_true(FixtureBreak.covers(gap, "2028-02-12"))
	assert_false(FixtureBreak.covers(gap, "2028-02-13"))
	assert_false(FixtureBreak.covers([], "2028-01-01"))
	assert_true(FixtureBreak.span({"season_start": "2027-08-07"}).is_empty())
	assert_true(FixtureBreak.window({"season_start": "2027-08-07",
		"winter_break": {"from": "2026-03-01", "to": "2026-02-01"}}).is_empty())
	assert_eq(FixtureBreak.anchor("2027-08-07", "bad"), -1)


func test_thirty_eight_rounds_split_around_the_break_in_order() -> void:
	var gap := FixtureBreak.window(J1)
	var dates := FixtureBreak.dates(J1, 38, 2)
	assert_eq(dates.size(), 38)
	var before := 0
	for i in range(dates.size()):
		assert_false(FixtureBreak.covers(gap, str(dates[i])), "round %d sits in the break" % (i + 1))
		assert_true(str(dates[i]) >= "2027-08-07" and str(dates[i]) <= "2028-06-06")
		if i > 0:
			assert_true(str(dates[i]) > str(dates[i - 1]), "round %d is out of order" % (i + 1))
		if str(dates[i]) < "2027-12-20":
			before += 1
	assert_true(before >= 17 and before <= 23, "autumn rounds %d" % before)
	assert_eq(FixtureBreak.dates({"season_start": "2027-08-07", "season_end": "2028-06-06"},
		38, 2).size(), 38)


func test_no_generated_j_league_fixture_lands_in_the_break() -> void:
	for cid in ["J1L", "J2L"]:
		var gap := FixtureBreak.window(season.save.rules_for(cid))
		assert_eq(gap.size(), 2, "%s has no break window" % cid)
		var rows := PLDatabase.rows("SELECT kickoff FROM league_fixture WHERE competition_id = ?;",
			[cid])
		assert_eq(rows.size(), 380, "%s fixture count" % cid)
		for row in rows:
			assert_false(FixtureBreak.covers(gap, str(row["kickoff"])),
				"%s plays on %s" % [cid, row["kickoff"]])


func test_a_rescheduled_tie_skips_the_break() -> void:
	var span := FixtureBreak.span(season.save.rules_for("J1L"))
	var rows := PLDatabase.rows("SELECT id, kickoff FROM league_fixture WHERE competition_id = "
		+ "'J1L' AND kickoff < ? ORDER BY kickoff DESC LIMIT 1;", [span[0]])
	assert_eq(rows.size(), 1)
	var moved := FixtureScheduler.reschedule(season.save, rows, str(rows[0]["kickoff"]))
	assert_eq(moved.size(), 1, "the tie found no later date")
	var target := str((moved[0] as Dictionary).get("to", ""))
	assert_true(target > str(span[1]), "the tie moved to %s inside the break" % target)
