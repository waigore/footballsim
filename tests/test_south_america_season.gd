extends GdToolsTest


const SAVE_DIR := "saves_south_america_season"
const CACHE_DIR := "cache_south_america_season"
const SNAP := "_sa_four_pairs.sqlite"
const LEAGUES := ["URU1", "URU2", "CHI1", "CHI2"]

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var season := LeagueSeasonReport.create("_sa_pairs_base", "generated", "fixture_days", 2254,
		LEAGUES, true, ["Uruguay", "Chile"], false)
	assert_not_null(season, "the Uruguay and Chile pristine was not created")
	TestSeasonMint.snapshot(season, save_path, SNAP)
	season.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the South America pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _league_fixtures(competition_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = '';",
		[competition_id]).get("n", 0))


func test_the_pairs_open_full_calendars() -> void:
	var season = _fresh("sa_pairs_open")
	assert_eq(_league_fixtures("URU1"), 240, "Uruguay's Primera is not 240 fixtures")
	assert_eq(_league_fixtures("URU2"), 182, "Uruguay's Segunda is not 182 fixtures")
	assert_eq(_league_fixtures("CHI1"), 240, "Chile's Primera is not 240 fixtures")
	assert_eq(season.record.standings.table("URU2").size(), 14, "the Segunda table is not 14")


func test_the_uruguayan_and_chilean_cups_draw_round_one() -> void:
	_fresh("sa_cups_open")
	for cup in ["CAU", "CCH"]:
		var r1 := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = 'R1';",
			[cup]).get("n", 0))
		assert_eq(r1, 16, "%s round one is not sixteen ties" % cup)


func _members(season, competition_id: String) -> Array:
	var out: Array = []
	for row in season.record.standings.table(competition_id):
		out.append(str(row["club_id"]))
	return out


func test_each_pair_swaps_two_up_and_two_down() -> void:
	var season = _fresh("sa_pairs_swap")
	var tops: Array = _members(season, "URU1") + _members(season, "CHI1")
	var bottoms: Array = _members(season, "URU2") + _members(season, "CHI2")
	TestSeasonMint.mark_finished(season)
	var built := LeagueDirectSwap.build(season)
	var links: Array = built.get("links", [])
	assert_eq(links.size(), 2, "Uruguay and Chile did not build one link each")
	for link in links:
		var up: Array = (link as Dictionary)["to_top"]
		var down: Array = (link as Dictionary)["to_bottom"]
		assert_eq(up.size(), 2, "two clubs should go up")
		assert_eq(down.size(), 2, "two clubs should go down")
		for club in up:
			assert_true(bottoms.has(str(club)), "%s was not a second-tier club" % club)
		for club in down:
			assert_true(tops.has(str(club)), "%s was not a first-tier club" % club)


func test_a_finished_season_rolls_into_the_next_calendar_year() -> void:
	var season = _fresh("sa_pairs_roll")
	TestSeasonMint.mark_finished(season)
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover failed")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.status(), "in_progress", "the next season did not open")
	assert_true(str(season.save.current_date()) >= "2027-01-01",
		"the next season's clock is still in 2026")
	var sizes := {"URU1": 16, "URU2": 14, "CHI1": 16, "CHI2": 16}
	for cid in sizes.keys():
		assert_eq(season.record.standings.table(str(cid)).size(), int(sizes[cid]),
			"%s changed size across the rollover" % cid)
	assert_eq(_league_fixtures("URU1"), 240, "the next Primera lost its calendar")
	assert_eq(season.record.fixtures.played(), 0, "the next season opens with played fixtures")
