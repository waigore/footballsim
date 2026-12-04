extends GdToolsTest


const DIR := "user://sa_two_continent_probe"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


func _mixed() -> LeagueSeason:
	return LeagueSeasonBoot.create("two_continent", "generated", "fixture_days", 505,
		["PL", "BSA", "APD"], false, [], false)


func test_a_mixed_save_is_two_continent() -> void:
	var season := _mixed()
	assert_not_null(season, "the mixed save did not boot")
	assert_true(SeasonHemisphere.both_continents(season), "the save is not two-continent")
	assert_eq(SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE), ["PL"],
		"Europe's competition list is wrong")
	var south := SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_eq(south, ["BSA", "APD"], "South America's competition list is wrong")
	season.close()


func test_rolling_one_hemisphere_leaves_the_other_live() -> void:
	var season := _mixed()
	assert_not_null(season, "the mixed save did not boot")
	for cid in SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA):
		_finish_only(season, str(cid))
	assert_eq(SeasonHemisphere.unplayed(season, "south_america"), 0, "South America is not finished")
	assert_gte(SeasonHemisphere.unplayed(season, "europe"), 1, "Europe should still be live")
	var europe_clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the hemisphere rollover failed")
	assert_eq(str(result.get("hemisphere", "")), "south_america", "the wrong hemisphere rolled")
	assert_true(str(season.save.current_date()) >= europe_clock, "the clock moved backward")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "south_america"), 1,
		"South America's season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "europe"), 0,
		"Europe's season index moved with the other hemisphere")
	season.close()


func _finish_only(season: LeagueSeason, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = ? AND status <> 'played';", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
