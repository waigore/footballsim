extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_interest_capture")
var CACHE_DIR := TestScratch.dir("cache_interest_capture")
const SEED := 1643

var pristine := ""
var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonInterest.create("Interest Capture", "generated", "", SEED)
	assert_not_null(built, "the capture pristine was not created")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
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


func test_injuries_and_suspensions_reach_the_inbox() -> void:
	var season := _fresh("injuries")
	var club := _club(season)
	var other := _club(season, 1)
	season.set_interest(club, true)
	LeagueSeasonCore.active = season
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club]).get("id", ""))
	assert_true(SeasonAvailability.injure(player, club, str(season.save.current_date()),
		"muscle", 14), "the injury did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 1, "the injury was not captured")
	SeasonAvailability.injure(player, other, str(season.save.current_date()), "knock", 4)
	assert_eq(LeagueInterestEvent.count(season.save), 1,
		"an unfollowed injury was captured")
	assert_true(SeasonAvailability.suspend(player, club, 2, "red",
		str(season.save.current_date())), "the suspension did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 2, "the suspension was not captured")


func test_transfer_and_job_hooks_reach_the_inbox() -> void:
	var season := _fresh("hooks")
	var club := _club(season)
	var other := _club(season, 1)
	season.set_interest(club, true)
	LeagueSaveBoot.attach(season.save)
	var date := str(season.save.current_date())
	assert_true(MarketNewsWrite.ffp("ffp_book", club, 3, date), "the sanction did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 1, "the sanction was not captured")
	assert_true(JobNews.write("poach", date, club, "M1", other, "head coach"),
		"the job news did not save")
	assert_eq(LeagueInterestEvent.count(season.save), 2, "the job news was not captured")


func test_the_remaining_capture_branches() -> void:
	var season := _fresh("branches")
	var club := _club(season)
	var other := _club(season, 1)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club]).get("id", ""))
	season.set_interest(club, true)
	LeagueSaveBoot.attach(season.save)
	var date := str(season.save.current_date())
	var deal := {"id": "CAP-D1", "from_club_id": club, "to_club_id": other,
		"player_id": player, "season_index": 0}
	assert_true(MarketNewsWrite.create("signed", deal, date), "the deal news did not save")
	assert_gte(LeagueInterestEvent.count(season.save), 1, "the deal was not captured")
	assert_true(MarketNewsWrite.registration(club, player, "PL", "code", date),
		"the registration news did not save")
	assert_true(MarketNewsWrite.listing("shed", club, player, "PL", date),
		"the listing news did not save")
	assert_gte(LeagueInterestEvent.count(season.save), 3, "a later deal event was dropped")
	JobNews.write("block", date, club, "M1")
	LeagueSaveBoot.attach(null)
	JobNews.write("sack", date, club, "M1")
	LeagueSaveBoot.attach(season.save)
	LeagueSeasonCore.active = season
	SeasonAvailability.injure(player, club, "", "knock", 4)
