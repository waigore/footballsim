extends GdToolsTest


const SAVE_DIR := "saves_korea_season"
const CACHE_DIR := "cache_korea_season"
const SOLO_SNAP := "_kor_solo.sqlite"
const MIXED_SNAP := "_kor_mixed.sqlite"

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
	var solo := LeagueSeasonBoot.create("_kor_solo_base", "generated", "", 2288,
		["KL1", "KL2"])
	assert_not_null(solo, "the K League pristine was not created")
	TestSeasonMint.snapshot(solo, save_path, SOLO_SNAP)
	solo.close()
	var mixed := LeagueSeasonBoot.create("_kor_mixed_base", "generated", "", 2289,
		["PL", "KL1"])
	assert_not_null(mixed, "the Europe and Korea pristine was not created")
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
	assert_true(pristine_ready, "the Korea pristines were never snapped")
	var season := TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _finish(season, competition_id: String) -> void:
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
	season.record.standings.recompute()


func _finish_kl1(season) -> void:
	_finish(season, "KL1")
	assert_true(LeagueSplits.maybe_apply_for(season, "KL1"), "the KL1 split did not install")
	_finish(season, "KL1")


func _roll(season) -> Dictionary:
	var cycle := SeasonHemisphere.finished_cycle(season) if SeasonHemisphere.multi_cycle(season) \
		else ""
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


func _fixtures(competition_id: String, where: String = "") -> Array:
	return PLDatabase.rows("SELECT home_club_id, away_club_id, kickoff, matchday "
		+ "FROM league_fixture WHERE competition_id = ?" + where + ";", [competition_id])


func _assert_round_robin(competition_id: String, matches: int, rounds: int, last: String) -> void:
	var rows := _fixtures(competition_id)
	assert_eq(rows.size(), matches, "%s is not %d matches" % [competition_id, matches])
	var games := {}
	var days := {}
	for row in rows:
		games[str(row["home_club_id"])] = int(games.get(str(row["home_club_id"]), 0)) + 1
		games[str(row["away_club_id"])] = int(games.get(str(row["away_club_id"]), 0)) + 1
		days[int(row["matchday"])] = true
		assert_true(str(row["kickoff"]) >= "2026-02-28" and str(row["kickoff"]) <= last,
			"a %s round falls on %s" % [competition_id, row["kickoff"]])
	assert_eq(days.size(), rounds, "%s is not %d rounds" % [competition_id, rounds])
	for club in games.keys():
		assert_eq(int(games[club]), rounds, "%s does not play %d matches" % [club, rounds])


func test_the_k_leagues_play_triple_round_robins_on_the_calendar_year() -> void:
	var season = _fresh("calendar", SOLO_SNAP)
	_assert_round_robin("KL1", 198, 33, "2026-10-18")
	_assert_round_robin("KL2", 273, 39, "2026-11-22")
	assert_eq(SeasonHemisphere.cycles(season), [SeasonHemisphere.KOREA],
		"the K Leagues do not ride the Korean cycle")
	assert_false(SeasonHemisphere.split_year(SeasonHemisphere.KOREA),
		"the Korean cycle became split-year")
	assert_eq(season.save.season_label(), "2026", "the Korea-only save is not labelled 2026")
	assert_eq(SeasonHemisphere.next_label(season, "2026"), "2027",
		"the Korea-only label does not step a calendar year")
	assert_eq(KoreaSchedule.window({"season_start": "2026-02-28", "season_end": "2026-11-22"},
		"KL1")["season_end"], "2026-10-18", "the KL1 pre-split window was not clipped")
	assert_eq(KoreaSchedule.window({"season_start": "2026-02-28", "season_end": "2026-11-22"},
		"KL2")["season_end"], "2026-11-22", "the KL2 window was clipped")
	assert_eq(KoreaSchedule.build("generated", {}, 1, "PL"), [], "Korea built another league")


func test_final_a_and_b_lock_after_matchday_thirty_three() -> void:
	var season = _fresh("split", SOLO_SNAP)
	assert_false(TwoBandSplit.maybe_apply(season, "KL1"), "the split locked before matchday 33")
	_finish(season, "KL1")
	var before: Array = season.record.standings.table("KL1")
	assert_true(LeagueSplits.maybe_apply_for(season, "KL1"), "the split did not install")
	assert_false(TwoBandSplit.maybe_apply(season, "KL1"), "the split installed twice")
	var lock := TwoBandSplit.locked(season.save, "KL1")
	var order: Array = (lock["top"] as Array) + (lock["bottom"] as Array)
	for i in range(12):
		assert_eq(str(order[i]), str((before[i] as Dictionary)["club_id"]),
			"place %d moved at the lock" % (i + 1))
	var post := _fixtures("KL1", " AND matchday > 33")
	assert_eq(post.size(), 30, "the split is not thirty matches")
	var days := {}
	for row in post:
		days[int(row["matchday"])] = true
		var top: Array = lock["top"]
		assert_eq(top.has(str(row["home_club_id"])), top.has(str(row["away_club_id"])),
			"a post-split match crosses Final A and Final B")
		assert_true(str(row["kickoff"]) <= "2026-11-22", "a split round falls after November")
	assert_eq(days.size(), 5, "the split is not five rounds")
	var sixth := str((lock["top"] as Array)[5])
	var seventh := str((lock["bottom"] as Array)[0])
	PLDatabase.execute("UPDATE league_table SET points = 0 WHERE club_id = ? "
		+ "AND competition_id = 'KL1';", [sixth])
	PLDatabase.execute("UPDATE league_table SET points = 999 WHERE club_id = ? "
		+ "AND competition_id = 'KL1';", [seventh])
	var ranked: Array = season.record.standings.table("KL1")
	assert_eq(str((ranked[5] as Dictionary)["club_id"]), sixth, "Final A lost its sixth club")
	assert_eq(str((ranked[6] as Dictionary)["club_id"]), seventh, "Final B climbed into Final A")
	SeasonArchive.clear_live(season)
	assert_true(TwoBandSplit.locked(season.save, "KL1").is_empty(), "the archive kept the lock")


func test_goals_scored_rank_before_goal_difference() -> void:
	var season = _fresh("gf_first", SOLO_SNAP)
	var rules: Dictionary = season.save.rules_for("KL1")
	var rows := [
		{"club_id": "A", "club_name": "A", "points": 50, "gf": 40, "ga": 10, "won": 15},
		{"club_id": "B", "club_name": "B", "points": 50, "gf": 45, "ga": 40, "won": 14},
	]
	var out := LadderTiebreak.sort_table("KL1", rows, rules)
	assert_eq(str((out[0] as Dictionary)["club_id"]), "B", "goal difference outranked goals scored")
	var lock := {"top": ["A"], "bottom": ["B"]}
	var locked := LeagueStandingsLocks.ladder_locked("KL1", rows, lock, rules, 1)
	assert_eq([str(locked[0]["club_id"]), int(locked[1]["position"])], ["A", 2],
		"the locked ladder let Final B rise above Final A")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 1 WHERE competition_id = 'KL1';")
	season.record.standings.recompute()
	var level: Array = season.record.standings.table("KL1")
	var scorer := str((level[level.size() - 1] as Dictionary)["club_id"])
	var row := PLDatabase.row("SELECT id, home_club_id FROM league_fixture "
		+ "WHERE competition_id = 'KL1' AND away_club_id = ? LIMIT 1;", [scorer])
	var rival := str(row.get("home_club_id", ""))
	PLDatabase.execute("UPDATE league_fixture SET home_goals = 4, away_goals = 4 WHERE id = ?;",
		[str(row.get("id", ""))])
	PLDatabase.execute("UPDATE league_fixture SET home_goals = 0, away_goals = 0 WHERE id = "
		+ "(SELECT id FROM league_fixture WHERE competition_id = 'KL1' AND home_club_id = ? "
		+ "AND away_club_id <> ? LIMIT 1);", [rival, scorer])
	season.record.standings.recompute()
	var table: Array = season.record.standings.table("KL1")
	assert_eq(str((table[0] as Dictionary)["club_id"]), scorer,
		"the club with the most goals did not top a level table")


func test_exact_ties_fall_back_to_club_name() -> void:
	var season = _fresh("name_tail", SOLO_SNAP)
	var rules: Dictionary = season.save.rules_for("KL1")
	var rows := [
		{"club_id": "A", "club_name": "Zeta", "points": 20, "gf": 10, "ga": 10, "won": 5},
		{"club_id": "B", "club_name": "Alpha", "points": 20, "gf": 10, "ga": 10, "won": 5},
	]
	var out := LadderTiebreak.sort_table("KL1", rows, rules)
	assert_eq([str(out[0]["club_id"]), str(out[1]["club_id"])], ["B", "A"],
		"club name did not break the exact tie")
	assert_eq(CompetitionProjectionTiebreakers.pick("KL1", rules).back(), "CLUB NAME",
		"the Rules screen does not end on club name")


func test_head_to_head_gate_waits_for_equal_home_and_away() -> void:
	var season = _fresh("h2h_gate", SOLO_SNAP)
	var rules: Dictionary = season.save.rules_for("KL1")
	var seed := PLDatabase.row("SELECT home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = 'KL1' ORDER BY id LIMIT 1;")
	var a := str(seed["home_club_id"])
	var b := str(seed["away_club_id"])
	var pair := PLDatabase.rows("SELECT id, home_club_id FROM league_fixture "
		+ "WHERE competition_id = 'KL1' AND ((home_club_id = ? AND away_club_id = ?) "
		+ "OR (home_club_id = ? AND away_club_id = ?)) ORDER BY id;", [a, b, b, a])
	var at_a: Array = []
	var at_b: Array = []
	for row in pair:
		if str(row["home_club_id"]) == a:
			at_a.append(str(row["id"]))
		else:
			at_b.append(str(row["id"]))
	assert_eq(pair.size(), 3, "the pair did not meet three times")
	assert_true(not at_a.is_empty() and not at_b.is_empty(),
		"the triple round robin did not give each club a home meeting")
	var group: Array = [{"club_id": a}, {"club_id": b}]
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 0 WHERE id = ?;", [str(at_a[0])])
	assert_false(LadderTiebreak.both_legs(LadderTiebreak.mini_table("KL1", group, rules), group),
		"one meeting opened head-to-head")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 0, "
		+ "away_goals = 1 WHERE id = ?;", [str(at_b[0])])
	assert_true(LadderTiebreak.both_legs(LadderTiebreak.mini_table("KL1", group, rules), group),
		"one meeting at each ground did not open head-to-head")
	var third_a_home := at_a.size() > 1
	var third_id := str(at_a[1]) if third_a_home else str(at_b[1])
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
		+ "away_goals = ? WHERE id = ?;", [1 if third_a_home else 0,
			0 if third_a_home else 1, third_id])
	assert_false(LadderTiebreak.both_legs(LadderTiebreak.mini_table("KL1", group, rules), group),
		"three uneven meetings kept head-to-head open")


func test_a_korea_only_save_rolls_over_in_december_to_a_new_year() -> void:
	var season = _fresh("solo_roll", SOLO_SNAP)
	_finish_kl1(season)
	_finish(season, "KL2")
	TestSeasonMint.mark_finished(season)
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the Korean rollover failed")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.season_label(), "2027", "the next season is not 2027")
	var rows := _fixtures("KL1", " AND status <> 'played'")
	assert_eq(rows.size(), 198, "the next KL1 lost its pre-split rounds")
	for row in rows:
		assert_true(str(row["kickoff"]).begins_with("2027"), "a next-season round is not in 2027")
	assert_true(TwoBandSplit.locked(season.save, "KL1").is_empty(), "the split lock survived")
	assert_eq(ConstraintBreaches.breaches_for("rollover"), [],
		"the Korean rollover tripped a rollover predicate")


func test_a_mixed_save_rolls_korea_without_moving_europe() -> void:
	var season = _fresh("mixed_roll", MIXED_SNAP)
	assert_eq(SeasonHemisphere.cycles(season),
		[SeasonHemisphere.EUROPE, SeasonHemisphere.KOREA], "the save is not two cycles")
	assert_eq(SeasonHemisphere.label(season.save, SeasonHemisphere.KOREA), "2026",
		"the Korean label is not the calendar year")
	_finish_kl1(season)
	assert_true(SeasonHemisphere.finished(season, SeasonHemisphere.KOREA),
		"the Korean cycle is not finished")
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the Korean hemisphere rollover failed")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.KOREA, "the wrong cycle rolled")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.KOREA), 1,
		"the Korean index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"Europe moved with Korea")
	assert_eq(SeasonHemisphere.label(season.save, SeasonHemisphere.KOREA), "2027",
		"the Korean label did not step a year")
	assert_eq(season.save.season_label(), "2026-27", "Europe's label moved")
	assert_eq(_fixtures("KL1", " AND status <> 'played'").size(), 198,
		"the scoped rollover lost the pre-split rounds")
	assert_eq(ConstraintBreaches.breaches_for("rollover"), [],
		"the scoped rollover tripped a rollover predicate")
