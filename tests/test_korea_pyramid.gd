extends GdToolsTest


const SAVE_DIR := "saves_korea_pyramid"
const CACHE_DIR := "cache_korea_pyramid"
const SOLO_SNAP := "_kor_pyr_solo.sqlite"
const MIXED_SNAP := "_kor_pyr_mixed.sqlite"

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
	var solo = LeagueSeasonBoot.create("_kor_pyr_solo_base", "generated", "", 2290, ["KL1", "KL2"])
	assert_not_null(solo, "the K League pristine was not created")
	TestSeasonMint.mark_finished(solo)
	assert_true(LeagueSplits.maybe_apply_for(solo, "KL1"), "the KL1 split did not install")
	TestSeasonMint.mark_finished(solo)
	TestSeasonMint.snapshot(solo, save_path, SOLO_SNAP)
	solo.close()
	var mixed = LeagueSeasonBoot.create("_kor_pyr_mixed_base", "generated", "", 2291,
		["PL", "KL1", "KL2"])
	assert_not_null(mixed, "the England and Korea pristine was not created")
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
	assert_true(pristine_ready, "the Korean pristines were never snapped")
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


func _roll(season, cycle: String) -> Dictionary:
	var played: int = SeasonHemisphereRollover.index_of(season.save, cycle) if cycle != "" \
		else season.save.season_index()
	return SeasonRolloverRun.new(season, {
		"hemisphere": cycle,
		"competitions": SeasonHemisphere.competitions(season, cycle) if cycle != "" else [],
		"played_index": played,
		"index": played + 1,
		"played_label": SeasonHemisphereRollover.label_of(season.save, cycle) if cycle != "" \
			else season.save.season_label(),
		"from_date": str(season.save.current_date()),
	}).run()


func _round(bracket: Dictionary, index: int) -> Array:
	return ((bracket["rounds"] as Array)[index] as Dictionary)["ties"]


func test_the_play_off_belongs_to_k_league_two_under_k_league_one() -> void:
	var season = _fresh("guards", SOLO_SNAP)
	var rules: Dictionary = season.save.rules_for("KL2")
	assert_true(KoreaPlayoff.runs(season, "KL2"), "K League 2 does not sit under K League 1")
	assert_false(KoreaPlayoff.runs(season, "KL1"), "K League 1 claims the play-off")
	assert_false(KoreaPlayoff.runs(null, "KL2"), "a null season ran the play-off")
	assert_eq(LeaguePlayoffs.bracket_for(KoreaPlayoff.FORMAT), "korea")
	assert_eq(KoreaPlayoff.crossings(rules), 2, "the K League does not cross two ties")
	assert_eq(KoreaPlayoff.crossings({}), 0, "an empty rule set crossed ties")
	assert_false(KoreaPlayoff.format({"playoff_format": "poland_pl1"}))
	assert_true(KoreaPlayoff.build(season, "KL2", {"playoff_format": "poland_pl1"}).is_empty())
	assert_true(KoreaPlayoff.build(season, "KL2", {"playoff_format": KoreaPlayoff.FORMAT})
		.is_empty(), "the build ran without a ladder")
	assert_eq(GeometryPyramidScopes.balance_breaches(["KL1", "KL2"]), [],
		"the Korean pyramid does not balance three down and three up")


func test_the_ladder_and_cross_tier_ties_follow_the_k_league_plan() -> void:
	var season = _fresh("bracket", SOLO_SNAP)
	var bracket := LeaguePlayoffs.build(season, "KL2")
	assert_eq(str(bracket.get("format", "")), KoreaPlayoff.FORMAT)
	var k2: Array = season.record.standings.table("KL2")
	var k1: Array = season.record.standings.table("KL1")
	var ladder := _round(bracket, 0)
	assert_eq([str(ladder[0]["home"]), str(ladder[0]["away"])], _ids(k2, 3, 5),
		"the first play-off is not 4th hosting 5th")
	assert_eq([str(ladder[1]["home"]), str(ladder[1]["away"])],
		[str(k2[2]["club_id"]), str(ladder[0]["winner_club_id"])],
		"the second play-off is not 3rd hosting the first winner")
	for tie in ladder:
		assert_eq(((tie as Dictionary)["legs"] as Array).size(), 1, "a play-off is not one match")
		assert_false(bool(tie["extra_time"]), "a play-off went to extra time")
		assert_eq(int(tie["pens_home"]), -1, "a play-off went to penalties")
		assert_true(str(tie["decided_by"]) in ["ninety", KoreaPlayoff.LEVEL])
	var cross := _round(bracket, 1)
	assert_eq([str(cross[0]["home"]), str(cross[0]["away"])],
		[str(k1[10]["club_id"]), str(k2[1]["club_id"])], "the first tie is not 11th against 2nd")
	assert_eq([str(cross[1]["home"]), str(cross[1]["away"])],
		[str(k1[9]["club_id"]), str(ladder[1]["winner_club_id"])],
		"the second tie is not 10th against the ladder winner")
	for tie in cross:
		var legs: Array = (tie as Dictionary)["legs"]
		assert_eq(legs.size(), 2, "a promotion-relegation tie is not two legs")
		assert_eq(str(legs[0]["home"]), str(tie["away"]), "the K League 1 club hosted the first leg")
		assert_false(bool(tie["away_goals_rule"]), "away goals count in a cross-tier tie")
		assert_eq(int(tie["away_goals"]), _leg_goals(tie, str(tie["away"])),
			"the cross-tier aggregate lost the K League 2 goals")
		assert_eq(int(tie["foreign_cap"]), KoreaPlayoff.CROSS_CAP, "the cross-tier cap is not four")
		assert_ne(str(tie["decided_by"]), KoreaPlayoff.LEVEL, "a cross-tier tie fell to place")
		var up := str(tie["winner_club_id"]) == str(tie["away"])
		assert_eq((bracket["promoted_club_ids"] as Array).has(str(tie["away"])), up,
			"a cross-tier winner was not promoted")
		assert_eq((bracket["relegated_club_ids"] as Array).has(str(tie["home"])), up,
			"a cross-tier loser was not relegated")
	assert_eq(str(bracket["playoff_winner_club_id"]), str(ladder[1]["winner_club_id"]))
	assert_eq(LeaguePlayoffs.build(season, "KL2")["rounds"], bracket["rounds"],
		"one seed settled two different play-offs")


func test_a_level_play_off_after_ninety_goes_to_the_higher_place() -> void:
	var season = _fresh("level", SOLO_SNAP)
	var table: Array = season.record.standings.table("KL2")
	var high := LeagueTie.seed_at(table, 2)
	var low := LeagueTie.seed_at(table, 3)
	var level := {}
	for i in range(80):
		var tie := KoreaPlayoff.ninety(season, "PROBE %d" % i, high, low)
		if int(tie["home_goals"]) == int(tie["away_goals"]):
			level = tie
			break
	assert_false(level.is_empty(), "eighty probes never ended level")
	assert_eq(str(level["decided_by"]), KoreaPlayoff.LEVEL)
	assert_eq(str(level["winner_club_id"]), str(high["club_id"]))
	assert_true(str(level["text"]).ends_with("(higher place)"))


func _assert_swap(bracket: Dictionary, k1: Array, k2: Array) -> void:
	var up: Array = [str(k2[0]["club_id"])] + (bracket["promoted_club_ids"] as Array)
	var down: Array = [str(k1[11]["club_id"])] + (bracket["relegated_club_ids"] as Array)
	var top := _members("KL1")
	var second := _members("KL2")
	assert_eq(top.size(), 12, "K League 1 is not twelve clubs")
	assert_eq(second.size(), 14, "K League 2 is not fourteen clubs")
	for club_id in up:
		assert_true(top.has(club_id), "%s did not go up" % club_id)
	for club_id in down:
		assert_true(second.has(club_id), "%s did not go down" % club_id)
	for club_id in _ids(k1, 0, 9):
		assert_true(top.has(club_id), "%s left K League 1 from a safe place" % club_id)
	assert_eq(ConstraintBreaches.breaches_for("rollover"), [],
		"the Korean rollover tripped a rollover predicate")


func test_a_korea_only_save_swaps_twelfth_for_first_and_settles_both_ties() -> void:
	var season = _fresh("solo_roll", SOLO_SNAP)
	var bracket := LeaguePlayoffs.build(season, "KL2")
	var k1: Array = season.record.standings.table("KL1")
	var k2: Array = season.record.standings.table("KL2")
	var result := _roll(season, "")
	assert_true(bool(result.get("ok", false)), "the Korean rollover failed")
	assert_eq(season.save.season_label(), "2027", "the next season is not 2027")
	_assert_swap(bracket, k1, k2)


func test_a_mixed_save_moves_korean_clubs_without_touching_england() -> void:
	var season = _fresh("mixed_roll", MIXED_SNAP)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = "
		+ "CASE WHEN home_club_id < away_club_id THEN 3 ELSE 1 END, away_goals = "
		+ "CASE WHEN home_club_id < away_club_id THEN 1 ELSE 3 END "
		+ "WHERE competition_id IN ('KL1', 'KL2');")
	season.record.standings.recompute()
	assert_true(LeagueSplits.maybe_apply_for(season, "KL1"), "the KL1 split did not install")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 0 WHERE competition_id = 'KL1' AND status <> 'played';")
	season.record.standings.recompute()
	assert_true(SeasonHemisphere.finished(season, SeasonHemisphere.KOREA),
		"the Korean cycle is not finished")
	var england := _members("PL")
	var bracket: Dictionary = SeasonHemisphere.scoped(season, ["KL1", "KL2"],
		func() -> Dictionary: return LeaguePlayoffs.build(season, "KL2"))
	assert_false(bracket.is_empty(), "the scoped play-off did not build beside England")
	var k1: Array = season.record.standings.table("KL1")
	var k2: Array = season.record.standings.table("KL2")
	var result := _roll(season, SeasonHemisphere.KOREA)
	assert_true(bool(result.get("ok", false)), "the Korean hemisphere rollover failed")
	assert_eq(_members("PL"), england, "England's clubs moved with Korea")
	_assert_swap(bracket, k1, k2)


func _leg_goals(tie: Dictionary, club_id: String) -> int:
	var total := 0
	for raw in tie["legs"]:
		var leg: Dictionary = raw
		total += int(leg["home_goals"]) if str(leg["home"]) == club_id else int(leg["away_goals"])
	return total
