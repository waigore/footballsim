extends GdToolsTest


const SAVE_DIR := "saves_australia_season"
const CACHE_DIR := "cache_australia_season"
const SOLO_SNAP := "_aus_solo.sqlite"
const MIXED_SNAP := "_aus_mixed.sqlite"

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
	var solo := LeagueSeasonReport.create("_aus_solo_base", "generated", "fixture_days", 2602,
		["ALM"], false, [], false)
	assert_not_null(solo, "the A-League pristine was not created")
	TestSeasonMint.snapshot(solo, save_path, SOLO_SNAP)
	solo.close()
	var mixed := LeagueSeasonReport.create("_aus_mixed_base", "generated", "fixture_days", 2603,
		["PL", "ALM"], false, [], false)
	assert_not_null(mixed, "the Europe and Australia pristine was not created")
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
	assert_true(pristine_ready, "the Australia pristines were never snapped")
	var season := TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _finish(competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE status <> 'played' AND competition_id = ?;", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [3 if home < away else 1, 1 if home < away else 3, str(row["id"])])
	PLDatabase.transaction("COMMIT;")


func _roll(season) -> Dictionary:
	var cycle := SeasonHemisphere.finished_cycle(season) if SeasonHemisphere.multi_cycle(season) \
		else ""
	return SeasonRolloverRun.new(season, {
		"hemisphere": cycle,
		"competitions": SeasonHemisphere.competitions(season, cycle) if cycle != "" else [],
		"played_index": SeasonHemisphereRollover.index_of(season.save, cycle) if cycle != "" \
			else season.save.season_index(),
		"index": (SeasonHemisphereRollover.index_of(season.save, cycle) if cycle != "" \
			else season.save.season_index()) + 1,
		"played_label": SeasonHemisphereRollover.label_of(season.save, cycle) if cycle != "" \
			else season.save.season_label(),
		"from_date": str(season.save.current_date()),
	}).run()


func _alm_fixtures(unplayed_only: bool) -> Array:
	return PLDatabase.rows(
		"SELECT home_club_id, away_club_id, kickoff, matchday FROM league_fixture "
		+ "WHERE competition_id = 'ALM'" + (" AND status <> 'played';" if unplayed_only else ";"))


func test_the_generated_a_league_is_twenty_six_rounds_on_its_own_cycle() -> void:
	var season = _fresh("solo_calendar", SOLO_SNAP)
	var rows := _alm_fixtures(false)
	assert_eq(rows.size(), 156, "the generated A-League is not 156 matches")
	var games := {}
	var homes := {}
	var rounds := {}
	for row in rows:
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		games[home] = int(games.get(home, 0)) + 1
		games[away] = int(games.get(away, 0)) + 1
		homes[home] = int(homes.get(home, 0)) + 1
		rounds[int(row["matchday"])] = true
		assert_true(str(row["kickoff"]) >= "2026-10-16" and str(row["kickoff"]) <= "2027-05-09",
			"an A-League round falls outside October to May")
	assert_eq(rounds.size(), 26, "the A-League is not twenty-six rounds")
	for club in games.keys():
		assert_eq(int(games[club]), 26, "%s does not play twenty-six matches" % club)
		assert_between(int(homes.get(club, 0)), 12, 14, "%s has an unbalanced home split" % club)
	assert_eq(SeasonHemisphere.cycles(season), [SeasonHemisphere.AUSTRALIA],
		"the A-League does not ride the Australian cycle")
	assert_true(SeasonHemisphere.split_year(SeasonHemisphere.AUSTRALIA),
		"the Australian cycle lost its split-year label")
	assert_false(SeasonHemisphere.split_year(SeasonHemisphere.SOUTH_AMERICA),
		"South America became a split-year cycle")


func test_an_australia_only_save_rolls_over_in_mid_june() -> void:
	var season = _fresh("solo_roll", SOLO_SNAP)
	_finish("ALM")
	TestSeasonMint.mark_finished(season)
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the Australian rollover failed")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.season_label(), "2027-28", "the next season is not 2027-28")
	assert_eq(str(season.save.current_date()), "2027-06-15",
		"the clock did not land on the mid-June rollover")
	var rows := _alm_fixtures(true)
	assert_eq(rows.size(), 156, "the next A-League lost its third round-robin")
	for row in rows:
		assert_true(str(row["kickoff"]) >= "2027-10-16",
			"a next-season round starts before October")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'ALM' AND stub = 0;").get("n", 0)), 12,
		"the closed league gained or lost a club")
	assert_eq(ConstraintOracles.breaches_for("rollover"), [],
		"the Australian rollover tripped a rollover predicate")


func test_a_mixed_save_rolls_australia_without_moving_europe() -> void:
	var season = _fresh("mixed_roll", MIXED_SNAP)
	assert_eq(SeasonHemisphere.cycles(season),
		[SeasonHemisphere.EUROPE, SeasonHemisphere.AUSTRALIA], "the save is not two cycles")
	_finish("ALM")
	assert_true(SeasonHemisphere.finished(season, SeasonHemisphere.AUSTRALIA),
		"the Australian cycle is not finished")
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the Australian hemisphere rollover failed")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.AUSTRALIA,
		"the wrong cycle rolled")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.AUSTRALIA), 1,
		"the Australian index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"Europe moved with Australia")
	assert_eq(SeasonHemisphere.label(season.save, SeasonHemisphere.AUSTRALIA), "2027-28",
		"the Australian label is not split-year")
	assert_eq(season.save.season_label(), "2026-27", "Europe's label moved")
	assert_eq(_alm_fixtures(true).size(), 156, "the scoped rollover lost the third round-robin")
	assert_eq(ConstraintOracles.breaches_for("rollover"), [],
		"the scoped rollover tripped a rollover predicate")


func _all_drawn() -> Array:
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 1 WHERE competition_id = 'ALM';")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'ALM' ORDER BY id;"):
		ids.append(str(row["id"]))
	return ids


func _ladder(season) -> Array:
	season.record.standings.recompute()
	var out: Array = []
	for row in season.record.standings.table("ALM"):
		out.append(str((row as Dictionary)["club_id"]))
	return out


func test_a_dead_level_ladder_falls_to_seeded_lots_then_fair_play() -> void:
	var season = _fresh("ladder_lots", SOLO_SNAP)
	var ids := _all_drawn()
	var seed := int(str(season.save.meta.get("seed", "0")))
	var lots := ids.duplicate()
	lots.sort_custom(func(a: String, b: String) -> bool:
		return LadderTiebreak.lot(seed, a) > LadderTiebreak.lot(seed, b))
	assert_eq(_ladder(season), lots, "a dead level ladder did not fall to the seeded lots")
	assert_eq(_ladder(season), lots, "the seeded lots are not deterministic")
	var leader := str(lots[0])
	var fixture := str(PLDatabase.row("SELECT id FROM league_fixture WHERE competition_id = 'ALM' "
		+ "AND home_club_id = ? LIMIT 1;", [leader]).get("id", ""))
	PLDatabase.execute("INSERT INTO match_event (fixture_id, minute, kind, club_id) "
		+ "VALUES (?, 30, 'yellow', ?);", [fixture, leader])
	var booked := _ladder(season)
	assert_eq(str(booked[booked.size() - 1]), leader, "a booking did not drop the leader on Fair Play")
	assert_eq(int(LadderTiebreak.fair_play("ALM", [{"club_id": leader}],
		{"fair_play": {"red": 4}}).get(leader, 0)), 1, "a yellow is not one Fair Play point")


func test_the_ladder_tail_ranks_head_to_head_then_away_then_home() -> void:
	var season = _fresh("ladder_tail", SOLO_SNAP)
	var ids := _all_drawn()
	var a := str(ids[0])
	var b := str(ids[1])
	PLDatabase.execute("UPDATE league_fixture SET home_goals = 2, away_goals = 0 "
		+ "WHERE id = (SELECT id FROM league_fixture WHERE competition_id = 'ALM' "
		+ "AND home_club_id = ? AND away_club_id = ? LIMIT 1);", [b, a])
	var rules: Dictionary = season.save.rules_for("ALM")
	var rows: Array = [{"club_id": a, "points": 10}, {"club_id": b, "points": 10}]
	assert_eq(LadderTiebreak.sort_table("ALM", rows, rules).map(
		func(row: Dictionary) -> String: return str(row["club_id"])), [b, a],
		"head-to-head points did not split level clubs")
	var tail := ["points", "away_gd", "away_goals_rate", "home_gd", "home_goals_rate"]
	var x := {"club_id": "X", "club_name": "X", "points": 5, "away_gf": 4, "away_ga": 2,
		"away_played": 4, "home_gf": 1, "home_ga": 0, "home_played": 1}
	var y := {"club_id": "Y", "club_name": "Y", "points": 5, "away_gf": 3, "away_ga": 1,
		"away_played": 2, "home_gf": 5, "home_ga": 0, "home_played": 2}
	assert_eq(str((LadderTiebreak.rank([x, y], tail, {}) as Array)[0]["club_id"]), "Y",
		"away goals per away match did not split equal away goal difference")
	y["away_played"] = 4
	y["away_gf"] = 4
	y["away_ga"] = 2
	assert_eq(str((LadderTiebreak.rank([x, y], tail, {}) as Array)[0]["club_id"]), "Y",
		"home goal difference did not split an equal away record")
	assert_false(LadderTiebreak.applies({"clubs": 20, "h2h_tiebreak": false}),
		"a league without a ladder order picked up the A-League ladder tail")


func test_the_landing_only_pulls_the_australian_cycle_back_to_june() -> void:
	var season = _fresh("landing", MIXED_SNAP)
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.AUSTRALIA, "2027-10-23"),
		"2027-06-15", "the Australian cycle did not land in mid-June")
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.AUSTRALIA, "2027-06-01"),
		"2027-06-01", "an earlier fixture was pushed later")
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.EUROPE, "2027-08-14"),
		"2027-08-14", "Europe was pulled back")
	assert_eq(SeasonHemisphere.landing(season, "", "2027-08-14"), "2027-08-14",
		"a two-cycle save landed on one cycle's day")
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.AUSTRALIA, ""), "",
		"an empty date gained a landing")
