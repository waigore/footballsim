extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_czech_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_czech_pyramid")
const SEED := 1895
const CZECH := ["CZ1"]

var season: LeagueSeason = null


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Czech Pair", "generated", "fixture_days", SEED, CZECH)
	assert_not_null(season, "the Czech season was not created")


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	if season != null:
		season.close()
		season = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _mark_pre_split_played() -> void:
	CzechSplit.clear(season)
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'CZ1' AND matchday > 30;")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE competition_id = 'CZ1' AND matchday <= 30;"):
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func test_the_split_locks_three_bands_after_md_30() -> void:
	_mark_pre_split_played()
	assert_true(CzechSplit.pre_split_complete(season), "the pre-split field is not complete")
	assert_true(CzechSplit.maybe_apply(season), "the split did not install")
	var lock := CzechSplit.locked(season.save, "CZ1")
	assert_eq((lock["championship"] as Array).size(), 6, "the championship band is not six")
	assert_eq((lock["locked"] as Array).size(), 4, "the middle band is not four")
	assert_eq((lock["relegation"] as Array).size(), 6, "the relegation band is not six")
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = 'CZ1' AND matchday > 30;")
	assert_eq(post.size(), 30, "the split is not thirty fixtures")
	var middle: Array = lock["locked"]
	var champ: Array = lock["championship"]
	var releg: Array = lock["relegation"]
	var matchdays := {}
	var homes := {}
	for row in post:
		matchdays[int(row["matchday"])] = true
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		homes[home] = int(homes.get(home, 0)) + 1
		assert_false(middle.has(home) or middle.has(away), "the middle band got a fixture")
		var home_champ := champ.has(home)
		var away_champ := champ.has(away)
		var home_releg := releg.has(home)
		var away_releg := releg.has(away)
		assert_true((home_champ and away_champ) or (home_releg and away_releg),
			"a cross-band fixture exists")
	assert_eq(matchdays.size(), 5, "the split is not five matchdays")
	for club_id in champ:
		assert_true(int(homes.get(str(club_id), 0)) == 3 or int(homes.get(str(club_id), 0)) == 2,
			"%s is not 3H/2A in championship" % club_id)
	for club_id in releg:
		assert_true(int(homes.get(str(club_id), 0)) == 3 or int(homes.get(str(club_id), 0)) == 2,
			"%s is not 3H/2A in relegation" % club_id)
	for i in range(3):
		assert_eq(int(homes.get(str(champ[i]), 0)), 3,
			"championship seed %d does not host three" % (i + 1))
		assert_eq(int(homes.get(str(releg[i]), 0)), 3,
			"relegation seed %d does not host three" % (i + 1))
	for i in range(3, 6):
		assert_eq(int(homes.get(str(champ[i]), 0)), 2,
			"championship seed %d does not host two" % (i + 1))
		assert_eq(int(homes.get(str(releg[i]), 0)), 2,
			"relegation seed %d does not host two" % (i + 1))


func test_band_locked_standings_hold_after_settle() -> void:
	_mark_pre_split_played()
	assert_true(CzechSplit.maybe_apply(season), "the split did not install")
	var lock := CzechSplit.locked(season.save, "CZ1")
	CzechSplit.settle(season)
	season.record.standings.recompute()
	var table := season.record.standings.table("CZ1")
	for i in range(6):
		assert_true((lock["championship"] as Array).has(str((table[i] as Dictionary)["club_id"])),
			"the championship band does not hold position %d" % (i + 1))
	for i in range(6, 10):
		assert_true((lock["locked"] as Array).has(str((table[i] as Dictionary)["club_id"])),
			"the middle band does not hold position %d" % (i + 1))
	for i in range(10, 16):
		assert_true((lock["relegation"] as Array).has(str((table[i] as Dictionary)["club_id"])),
			"the relegation band does not hold position %d" % (i + 1))
	var sixth := str((lock["championship"] as Array)[5])
	var seventh := str((lock["locked"] as Array)[0])
	var eleventh := str((lock["relegation"] as Array)[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'CZ1';",
		[sixth])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'CZ1';",
		[seventh])
	PLDatabase.execute(
		"UPDATE league_table SET points = 998 WHERE club_id = ? AND competition_id = 'CZ1';",
		[eleventh])
	var locked := season.record.standings.table("CZ1")
	var pos6 := ""
	var pos7 := ""
	var pos11 := ""
	for i in range(locked.size()):
		var club := str((locked[i] as Dictionary)["club_id"])
		if club == sixth:
			pos6 = str(int((locked[i] as Dictionary)["position"]))
		if club == seventh:
			pos7 = str(int((locked[i] as Dictionary)["position"]))
		if club == eleventh:
			pos11 = str(int((locked[i] as Dictionary)["position"]))
	assert_eq(pos6, "6", "a championship club fell below the middle")
	assert_eq(pos7, "7", "a middle club rose into the championship")
	assert_true(int(pos11) >= 11, "a relegation club rose above the middle")
