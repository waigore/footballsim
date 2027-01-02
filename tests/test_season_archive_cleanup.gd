extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_season_archive_cleanup")
var CACHE_DIR := TestScratch.dir("cache_test_season_archive_cleanup")
const SEED := 3170

var season: LeagueSeasonClock = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonClock.create("Archive Cleanup", "generated", "fixture_days", SEED)
	season.advance()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	LeagueSeasonClock.active = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func test_clear_match_events_clears_goal_highlights() -> void:
	var fixture_id := ""
	var competition_id := ""
	for raw in season.record.fixtures.all():
		var row: Dictionary = raw
		if season.record.clips.list(str(row["id"])).is_empty():
			continue
		fixture_id = str(row["id"])
		competition_id = str(row["competition_id"])
		break
	assert_false(fixture_id.is_empty(), "no played fixture produced a goal highlight clip")
	assert_true(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ?;",
		[fixture_id]).get("n", 0)) > 0, "fixture has no match events to clear")
	assert_true(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM goal_highlight WHERE fixture_id = ?;",
		[fixture_id]).get("n", 0)) > 0, "fixture has no goal highlight rows to clear")
	SeasonArchive.clear_match_events([competition_id])
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ?;",
		[fixture_id]).get("n", 0)), 0, "match events survived clear_match_events")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM goal_highlight WHERE fixture_id = ?;",
		[fixture_id]).get("n", 0)), 0, "goal highlights survived clear_match_events")
