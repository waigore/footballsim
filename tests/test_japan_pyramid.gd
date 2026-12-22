extends GdToolsTest


const SAVE_DIR := "saves_japan_pyramid"
const CACHE_DIR := "cache_japan_pyramid"
const SOLO_SNAP := "_jpn_solo.sqlite"
const MIXED_SNAP := "_jpn_mixed.sqlite"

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
	var solo = LeagueSeasonBoot.create("_jpn_solo_base", "generated", "", 2283, ["J1L", "J2L"])
	assert_not_null(solo, "the J1 and J2 pristine was not created")
	TestSeasonMint.mark_finished(solo)
	TestSeasonMint.snapshot(solo, save_path, SOLO_SNAP)
	solo.close()
	var mixed = LeagueSeasonBoot.create("_jpn_mixed_base", "generated", "", 2284,
		["PL", "J1L", "J2L"])
	assert_not_null(mixed, "the England and Japan pristine was not created")
	TestSeasonMint.mark_finished(mixed)
	TestSeasonMint.snapshot(mixed, save_path, MIXED_SNAP)
	mixed.close()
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


func _fresh(name: String, snap: String):
	assert_true(pristine_ready, "the Japanese pristines were never snapped")
	var season = TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(rows: Array, from: int, to: int) -> Array:
	var out: Array = []
	for i in range(from, to):
		out.append(str((rows[i] as Dictionary)["club_id"]))
	return out


func _members(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? AND stub = 0 "
			+ "ORDER BY id;", [competition_id]):
		out.append(str(row["id"]))
	return out


func _roll(season) -> Dictionary:
	return SeasonRolloverRun.new(season, {
		"hemisphere": "", "competitions": [],
		"played_index": season.save.season_index(),
		"index": season.save.season_index() + 1,
		"played_label": season.save.season_label(),
		"from_date": str(season.save.current_date()),
	}).run()


func test_the_play_off_belongs_to_j2_under_j1() -> void:
	var season = _fresh("guards", SOLO_SNAP)
	assert_true(JapanPlayoff.runs(season, "J2L"), "J2 does not sit under J1")
	assert_false(JapanPlayoff.runs(season, "J1L"), "J1 claims the J2 play-off")
	assert_false(JapanPlayoff.runs(null, "J2L"), "a null season ran the play-off")
	assert_eq(LeaguePlayoffs.bracket_for(JapanPlayoff.FORMAT), "japan")
	assert_false(JapanPlayoff.format({"playoff_format": "poland_pl1"}))
	assert_true(JapanPlayoff.build(season, "J2L", {"playoff_format": "poland_pl1"}).is_empty())
	assert_true(JapanPlayoff.build(season, "J2L", {"playoff_format": JapanPlayoff.FORMAT,
		"promotion_playoff_places": 5}).is_empty(), "the build ran on a five-club field")


func test_higher_seeds_host_ninety_minute_semis_and_the_final() -> void:
	var season = _fresh("bracket", SOLO_SNAP)
	var bracket := LeaguePlayoffs.build(season, "J2L")
	assert_eq(str(bracket.get("format", "")), JapanPlayoff.FORMAT)
	var table: Array = season.record.standings.table("J2L")
	var semis: Array = ((bracket["rounds"] as Array)[0] as Dictionary)["ties"]
	assert_eq([str(semis[0]["home"]), str(semis[0]["away"]), str(semis[1]["home"]),
		str(semis[1]["away"])], [str(table[2]["club_id"]), str(table[5]["club_id"]),
		str(table[3]["club_id"]), str(table[4]["club_id"])], "the semi-finals are not 3v6 and 4v5")
	var final: Dictionary = (((bracket["rounds"] as Array)[1] as Dictionary)["ties"] as Array)[0]
	assert_true(int(final["home_position"]) < int(final["away_position"]),
		"the lower seed hosted the final")
	for tie in semis + [final]:
		assert_eq(((tie as Dictionary)["legs"] as Array).size(), 1, "a tie is not one leg")
		assert_false(bool(tie["extra_time"]), "a tie went to extra time")
		assert_eq(int(tie["pens_home"]), -1, "a tie went to penalties")
		assert_true(str(tie["decided_by"]) in ["ninety", JapanPlayoff.LEVEL])
	assert_eq(str(bracket["promoted_club_id"]), str(final["winner_club_id"]))
	assert_eq(LeaguePlayoffs.build(season, "J2L")["rounds"], bracket["rounds"],
		"one seed settled two different play-offs")


func test_a_level_tie_after_ninety_goes_to_the_higher_seed() -> void:
	var season = _fresh("level", SOLO_SNAP)
	var table: Array = season.record.standings.table("J2L")
	var high := LeagueTie.seed_at(table, 2)
	var low := LeagueTie.seed_at(table, 5)
	var level := {}
	for i in range(80):
		var tie := JapanPlayoff.ninety(season, "PROBE %d" % i, high, low)
		if int(tie["home_goals"]) == int(tie["away_goals"]):
			level = tie
			break
	assert_false(level.is_empty(), "eighty probes never ended level")
	assert_eq(str(level["decided_by"]), JapanPlayoff.LEVEL)
	assert_eq(str(level["winner_club_id"]), str(high["club_id"]))
	assert_eq(int(level["pens_home"]), -1)
	assert_true(str(level["text"]).ends_with("(higher place)"))


func _assert_swap(bracket: Dictionary, j1: Array, j2: Array) -> void:
	var up: Array = _ids(j2, 0, 2) + [str(bracket["promoted_club_id"])]
	var down: Array = _ids(j1, 17, 20)
	var top := _members("J1L")
	var second := _members("J2L")
	assert_eq(top.size(), 20, "J1 is not twenty clubs")
	assert_eq(second.size(), 20, "J2 is not twenty clubs")
	for club_id in up:
		assert_true(top.has(club_id), "%s did not go up" % club_id)
	for club_id in down:
		assert_true(second.has(club_id), "%s did not go down" % club_id)
	for club_id in _ids(j2, 17, 20):
		assert_true(second.has(club_id), "the closed J2 floor dropped %s" % club_id)
	assert_eq(ConstraintBreaches.breaches_for("rollover"), [],
		"the Japanese rollover tripped a rollover predicate")


func test_a_japan_only_save_swaps_three_and_three() -> void:
	var season = _fresh("solo_roll", SOLO_SNAP)
	var bracket := LeaguePlayoffs.build(season, "J2L")
	var j1: Array = season.record.standings.table("J1L")
	var j2: Array = season.record.standings.table("J2L")
	assert_false(_ids(j2, 0, 2).has(str(bracket["promoted_club_id"])))
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the Japanese rollover failed")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	_assert_swap(bracket, j1, j2)


func test_a_mixed_save_rolls_japan_beside_england() -> void:
	var season = _fresh("mixed_roll", MIXED_SNAP)
	var bracket := LeaguePlayoffs.build(season, "J2L")
	var j1: Array = season.record.standings.table("J1L")
	var j2: Array = season.record.standings.table("J2L")
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the mixed rollover failed")
	assert_eq(_members("PL").size(), 20, "England lost its twenty")
	_assert_swap(bracket, j1, j2)
