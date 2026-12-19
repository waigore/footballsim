extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_greece_calendar")
var CACHE_DIR := TestScratch.dir("cache_test_greece_calendar")


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func test_the_greek_calendar_keeps_the_split_inside_the_season() -> void:
	for mode in ["generated", "real"]:
		var season := LeagueSeason.create("Greek Calendar " + mode, mode, "fixture_days", 1886,
			["GSL"])
		assert_not_null(season, "the %s Greek season was not created" % mode)
		var regular := PLDatabase.row(
			"SELECT COUNT(*) AS n, MIN(matchday) AS lo, MAX(matchday) AS hi, "
			+ "MAX(kickoff) AS last FROM league_fixture WHERE competition_id = 'GSL';")
		assert_eq(int(regular["n"]), 182, "%s regular season is not 182 fixtures" % mode)
		assert_eq(int(regular["lo"]), 1, "%s regular season does not start at matchday 1" % mode)
		assert_eq(int(regular["hi"]), 26, "%s regular season is not 26 matchdays" % mode)
		assert_true(str(regular["last"]) <= "2027-03-31",
			"%s regular season runs past March" % mode)
		TestSeasonMint.mark_finished(season)
		assert_true(GreekSplit.maybe_apply(season), "%s split did not install" % mode)
		var post := PLDatabase.row(
			"SELECT COUNT(*) AS n, MIN(matchday) AS lo, MAX(matchday) AS hi, "
			+ "MAX(kickoff) AS last FROM league_fixture WHERE competition_id = 'GSL' "
			+ "AND matchday > 26;")
		assert_eq(int(post["n"]), 54, "%s split is not 54 fixtures" % mode)
		assert_eq(int(post["lo"]), 27, "%s split does not start at matchday 27" % mode)
		assert_eq(int(post["hi"]), 36, "%s split does not end at matchday 36" % mode)
		assert_true(str(post["last"]) < "2027-07-01", "%s split runs into July" % mode)
		season.close()
