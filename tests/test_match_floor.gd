extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_match_floor_856")
var CACHE_DIR := TestScratch.dir("cache_match_floor_856")
const SEED := 6856
const COMP := "PL"
const HOME := "ENG-MUN1"
const AWAY := "ENG-MCI1"

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Floor Evidence", "generated", "fixture_days", SEED, [COMP],
		true, ["England"])


func after_all() -> void:
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _outfield(club: String) -> Array:
	var team := PLRepositoryPlayers.shared().team(club)
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var out: Array = []
	for p in pool:
		if str(p.get("role", "")) != "GK":
			out.append(p)
	return out


func _short_xi(club: String, count: int) -> Array:
	return _outfield(club).slice(0, count - 1) + _keepers(club, 1)


func _keepers(club: String, count: int) -> Array:
	var team := PLRepositoryPlayers.shared().team(club)
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var out: Array = []
	for p in pool:
		if str(p.get("role", "")) == "GK" and out.size() < count:
			out.append(p)
	return out


func _xi(club: String, count: int) -> Array:
	if count >= 11:
		return LineupPick.pick(PLRepositoryPlayers.shared().team(club), COMP)
	return _outfield(club).slice(0, count - 1) + _keepers(club, 1)


func _shorten_squad(club: String, keep: int) -> void:
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ord;", [club]):
		ids.append(str(row["id"]))
	for i in range(ids.size() - 1, keep - 1, -1):
		PLDatabase.execute("UPDATE player SET club_id = 'ENG-NOPE1' WHERE id = ?;",
			[ids[i]])
	PLDatabase.invalidate_caches()


func _restore_squad(club: String, ids: Array) -> void:
	for id in ids:
		PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, str(id)])
	PLDatabase.invalidate_caches()


func _squad_ids(club: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ord;", [club]):
		out.append(str(row["id"]))
	return out


func _fixture() -> Dictionary:
	var fx := season.record.fixtures.one(_first_pending())
	return fx


func _first_pending() -> String:
	for row in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE competition_id = ? AND status = 'pending' "
			+ "ORDER BY kickoff, kickoff_time, id LIMIT 1;", [COMP]):
		return str(row["id"])
	return ""


func test_a_forfeit_writes_three_nil_to_the_full_side() -> void:
	assert_eq(MatchFloor.award([0, 0], 0), [0, 3], "a nil-nil home forfeit did not read 0-3")
	assert_eq(MatchFloor.award([0, 2], 1), [3, 0], "a two-nil away shortfall was not raised to 3-0")
	assert_eq(MatchFloor.award([1, 1], 0), [0, 3], "a level home forfeit was not awarded 0-3")


func test_a_bigger_live_lead_stands() -> void:
	assert_eq(MatchFloor.award([4, 0], 1), [4, 0], "a four-nil home lead was cut to 3-0")
	assert_eq(MatchFloor.award([5, 1], 1), [5, 1], "a five-one home lead was not kept")


func test_the_short_side_never_keeps_a_lead() -> void:
	assert_eq(MatchFloor.award([2, 1], 1), [3, 0], "the short side kept a lead")
	assert_eq(MatchFloor.award([0, 4], 0), [0, 4], "the full side's four-goal lead was cut")


func test_the_floor_is_seven() -> void:
	assert_true(MatchFloor.is_short(6), "six was not read as short")
	assert_false(MatchFloor.is_short(7), "seven was read as short")
	assert_false(MatchFloor.is_short(11), "eleven was read as short")


func test_a_six_bodied_engine_abandons_at_kickoff() -> void:
	var sides := {"home": _xi(HOME, 6), "away": _xi(AWAY, 11)}
	var eng := MatchEngine.new(8561, HOME, AWAY, Callable(), {}, sides)
	assert_true(eng.abandoned, "a six-bodied side kicked off")
	assert_eq(eng.phase, "full_time", "a short kick-off was not ended")
	assert_eq(eng.score, [0, 3], "the forfeit read wrong")
	assert_eq(int(eng.abandon_side), 0, "the short side was not named")
	assert_eq(str(eng.abandon_reason), MatchFloor.REASON_SIDE, "the reason read wrong")


func test_an_eleven_bodied_engine_kicks_off() -> void:
	var eng := MatchEngine.new(8562, HOME, AWAY)
	assert_false(eng.abandoned, "a full side was abandoned at kick-off")
	assert_eq(eng.phase, "restart", "a full side did not kick off")


func test_both_sides_short_is_a_void() -> void:
	var sides := {"home": _xi(HOME, 6), "away": _xi(AWAY, 5)}
	var eng := MatchEngine.new(8563, HOME, AWAY, Callable(), {}, sides)
	assert_true(eng.abandoned, "two short sides kicked off")
	assert_eq(eng.score, [0, 0], "a void was not nil-nil")
	assert_eq(str(eng.abandon_reason), MatchFloor.REASON_BOTH, "the void reason read wrong")


func test_a_late_red_abandons_and_awards() -> void:
	var eng := MatchEngine.new(8564, HOME, AWAY)
	eng.phase = "play"
	eng.score = [2, 0]
	eng.teams[0]["score"] = 2
	var left := 0
	for p in eng.players:
		if p.team == 1 and not p.is_gk and not p.sent_off:
			left += 1
			if left > 4:
				eng._send_off_or_book(p, "red")
	assert_true(eng.abandoned, "a side reduced to six played on")
	assert_eq(eng.phase, "full_time", "the referee did not end it at once")
	assert_eq(eng.score, [3, 0], "the full side's lead was not raised to 3-0")
	assert_eq(int(eng.abandon_side), 1, "the reduced side was not named")


func test_an_abandon_keeps_a_live_lead_over_three() -> void:
	var eng := MatchEngine.new(8565, HOME, AWAY)
	eng.phase = "play"
	eng.score = [4, 0]
	eng.teams[0]["score"] = 4
	var left := 0
	for p in eng.players:
		if p.team == 1 and not p.is_gk and not p.sent_off:
			left += 1
			if left > 4:
				eng._send_off_or_book(p, "red")
	assert_true(eng.abandoned, "a side reduced to six played on")
	assert_eq(eng.score, [4, 0], "a four-goal lead was cut to 3-0")


func test_no_extra_time_or_shootout_after_an_abandon() -> void:
	var eng := MatchEngine.new(8566, HOME, AWAY)
	eng.requires_winner = true
	eng.phase = "play"
	eng.score = [1, 1]
	var left := 0
	for p in eng.players:
		if p.team == 1 and not p.is_gk and not p.sent_off:
			left += 1
			if left > 4:
				eng._send_off_or_book(p, "red")
	eng._second_half_over()
	assert_eq(eng.phase, "full_time", "an abandoned tie went to extra time")
	assert_true(eng.shootout.is_empty(), "an abandoned tie went to penalties")


func test_the_snapshot_carries_the_abandon() -> void:
	var sides := {"home": _xi(HOME, 6), "away": _xi(AWAY, 11)}
	var eng := MatchEngine.new(8567, HOME, AWAY, Callable(), {}, sides)
	var other := MatchEngine.new(8568, HOME, AWAY)
	other.from_dict(eng.to_dict())
	assert_true(other.abandoned, "the restored engine forgot the abandon")
	assert_eq(str(other.abandon_reason), str(eng.abandon_reason), "the reason was lost")


func test_a_league_night_with_a_short_side_writes_a_forfeit() -> void:
	var fx := _fixture()
	assert_false(fx.is_empty(), "the season has no pending fixture")
	var short_club := str(fx["away_club_id"])
	var ids := _squad_ids(short_club)
	_shorten_squad(short_club, 6)
	var sizes := LeagueFloor.sizes(str(fx["home_club_id"]), short_club,
		str(fx.get("competition_id", "")), str(fx.get("stage", "")))
	assert_true(LeagueFloor.short_of(sizes), "the short side still picked a full XI")
	var report := LeagueFloor.resolve(season, fx, sizes)
	assert_eq(report["score"], [3, 0], "a short league side did not forfeit 3-0")
	var row := PLDatabase.row(
		"SELECT status, result_kind, home_goals, away_goals FROM league_fixture WHERE id = ?;",
		[str(fx["id"])])
	assert_eq(str(row["status"]), "played", "the forfeit left the fixture pending")
	assert_eq(str(row["result_kind"]), MatchFloor.REASON_SIDE, "the forfeit kind was not written")
	_restore_squad(short_club, ids)


func test_the_auto_path_never_runs_poisson_on_a_short_side() -> void:
	var fx := _fixture()
	var short_club := str(fx["away_club_id"])
	var ids := _squad_ids(short_club)
	_shorten_squad(short_club, 6)
	var sizes := LeagueFloor.sizes(str(fx["home_club_id"]), short_club,
		str(fx.get("competition_id", "")), str(fx.get("stage", "")))
	assert_true(LeagueFloor.short_of(sizes), "the short side still picked a full XI")
	var report := LeagueSeasonSim.fixture(season, fx)
	assert_eq(report["score"], [3, 0], "the auto path did not forfeit 3-0")
	var table := PLDatabase.row(
		"SELECT played, points FROM league_table WHERE club_id = ? AND competition_id = ?;",
		[str(fx["home_club_id"]), COMP])
	assert_eq(int(table.get("played", 0)), 1, "the full side was not credited the forfeit")
	_restore_squad(short_club, ids)


func test_the_watched_start_gates_a_short_side() -> void:
	var fx := _fixture()
	var short_club := str(fx["away_club_id"])
	var ids := _squad_ids(short_club)
	_shorten_squad(short_club, 6)
	var watch := LeagueSeasonWatch.start(season, str(fx["id"]))
	assert_true(bool(watch.get("short", false)), "a short watched fixture opened a match")
	assert_eq(str(season.watching_fixture), "", "a short fixture was left watching")
	_restore_squad(short_club, ids)


func test_the_auto_path_plays_a_short_fit_side_through_its_handicap() -> void:
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var ids := _squad_ids(away)
	_shorten_squad(away, 9)
	var sizes := LeagueFloor.sizes(home, away, COMP, str(fx.get("stage", "")))
	assert_true(int(sizes[1]) >= MatchFloor.MIN_PLAYERS and int(sizes[1]) < 11,
		"a short fit side did not read as seven to ten: %d" % int(sizes[1]))
	LeagueSeasonSim.fixture(season, fx)
	var row := PLDatabase.row(
		"SELECT status, result_kind FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	assert_eq(str(row.get("status", "")), "played", "the short fit AUTO fixture did not play")
	assert_ne(str(row.get("result_kind", "")), MatchFloor.REASON_SIDE,
		"the short fit AUTO fixture forfeited instead of kicking off short")
	_restore_squad(away, ids)


func test_a_void_writes_nothing_to_the_table() -> void:
	var home_ids := _squad_ids(HOME)
	var away_ids := _squad_ids(AWAY)
	_shorten_squad(HOME, 6)
	_shorten_squad(AWAY, 6)
	var fx := _fixture()
	var before := PLDatabase.row(
		"SELECT played, points FROM league_table WHERE club_id = ? AND competition_id = ?;",
		[HOME, COMP])
	var report := LeagueFloor.resolve(season, fx, [6, 6])
	assert_eq(report["score"], [0, 0], "a mutual void was not nil-nil")
	var after := PLDatabase.row(
		"SELECT played, points FROM league_table WHERE club_id = ? AND competition_id = ?;",
		[HOME, COMP])
	assert_eq(int(after.get("played", 0)), int(before.get("played", 0)),
		"a void counted a played match")
	assert_eq(int(after.get("points", 0)), int(before.get("points", 0)),
		"a void awarded points")
	_restore_squad(HOME, home_ids)
	_restore_squad(AWAY, away_ids)


func test_a_cup_tie_with_a_short_side_is_awarded() -> void:
	var row := PLDatabase.row(
		"SELECT f.id, f.home_club_id, f.away_club_id, f.competition_id, f.stage, f.leg "
		+ "FROM league_fixture f JOIN cup_tie t ON t.competition_id = f.competition_id "
		+ "AND t.round_id = f.stage WHERE f.status = 'pending' AND f.stage <> '' LIMIT 1;")
	if row.is_empty():
		skip_test("the generated season installed no cup tie")
		return
	var competition_id := str(row["competition_id"])
	var stage := str(row["stage"])
	var tie_index := LeagueTieStore.tie_index_of(str(row["id"]))
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id = ? AND round_id = ?;",
		[competition_id, stage])
	PLDatabase.execute(
		"INSERT INTO cup_tie (competition_id, round_id, tie_index, home_club_id, away_club_id, "
		+ "winner_club_id, home_goals, away_goals, pens_home, pens_away, extra_time) "
		+ "VALUES (?, ?, ?, ?, ?, '', 0, 0, -1, -1, 0);",
		[competition_id, stage, tie_index, str(row["home_club_id"]),
		 str(row["away_club_id"])])
	var short_club := str(row["away_club_id"])
	var ids := _squad_ids(short_club)
	_shorten_squad(short_club, 6)
	var fx := season.record.fixtures.one(str(row["id"]))
	var sizes := LeagueFloor.sizes(str(row["home_club_id"]), short_club, competition_id, stage)
	assert_true(LeagueFloor.short_of(sizes), "the cup side still picked a full XI")
	var report := LeagueFloor.resolve(season, fx, sizes)
	assert_eq(report["score"], [3, 0], "a short cup side was not awarded 3-0")
	var tie := LeagueTieStore.one(competition_id, stage, tie_index)
	assert_eq(str(tie.get("winner_club_id", "")), str(row["home_club_id"]),
		"the full side did not advance")
	_restore_squad(short_club, ids)


func test_the_engine_records_the_award_for_a_late_red() -> void:
	var eng := MatchEngine.new(8570, HOME, AWAY)
	eng.phase = "play"
	eng.score = [1, 1]
	eng.teams[0]["score"] = 1
	eng.teams[1]["score"] = 1
	_dismiss(eng, 0, 5)
	assert_true(eng.abandoned, "the reduced side played on")
	assert_eq(eng.score, [0, 3], "a level match did not award the full side 0-3")
	assert_eq(eng.on_pitch_counts(), [6, 11], "the recorded counts read wrong")


func test_a_red_that_leaves_seven_does_not_abandon() -> void:
	var eng := MatchEngine.new(8571, HOME, AWAY)
	eng.phase = "play"
	_dismiss(eng, 0, 4)
	assert_false(eng.abandoned, "a side still at seven was abandoned")
	assert_eq(eng.on_pitch_counts()[0], 7, "the side did not stop at seven")


func _dismiss(eng, team: int, count: int) -> void:
	var sent := 0
	for p in eng.players:
		if sent >= count:
			return
		if p.team == team and not p.is_gk and not p.sent_off:
			eng._send_off_or_book(p, "red")
			sent += 1


func test_the_floor_helpers_read_a_full_and_a_short_side() -> void:
	var sizes := LeagueFloor.sizes(HOME, AWAY, COMP, "")
	assert_eq(sizes, [11, 11], "a full pair did not read eleven each")
	assert_false(LeagueFloor.short_of(sizes), "a full pair was read as short")
	assert_true(LeagueFloor.short_of([11, 6]), "a six-bodied side was not short")


func test_a_forfeit_serves_one_match_of_pending_bans_for_both_sides() -> void:
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var home_ban := _ban_for(home)
	var away_ban := _ban_for(away)
	var ids := _squad_ids(away)
	_shorten_squad(away, 6)
	var sizes := LeagueFloor.sizes(home, away, COMP, str(fx.get("stage", "")))
	assert_true(LeagueFloor.short_of(sizes), "the short side still picked a full XI")
	LeagueFloor.resolve(season, fx, sizes)
	assert_eq(_ban_left(home_ban), 1, "the home side's ban was not served")
	assert_eq(_ban_left(away_ban), 1, "the short away side's ban was not served")
	_restore_squad(away, ids)
	PLDatabase.execute("DELETE FROM league_absence WHERE player_id IN (?, ?);",
		[home_ban, away_ban])


func test_a_void_serves_one_match_of_pending_bans_for_both_sides() -> void:
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var home_ban := _ban_for(home)
	var away_ban := _ban_for(away)
	var home_ids := _squad_ids(home)
	var away_ids := _squad_ids(away)
	_shorten_squad(home, 6)
	_shorten_squad(away, 6)
	var report := LeagueFloor.resolve(season, fx, [6, 6])
	assert_eq(report["score"], [0, 0], "a mutual void was not nil-nil")
	assert_eq(_ban_left(home_ban), 1, "the void did not serve the home ban")
	assert_eq(_ban_left(away_ban), 1, "the void did not serve the away ban")
	_restore_squad(home, home_ids)
	_restore_squad(away, away_ids)
	PLDatabase.execute("DELETE FROM league_absence WHERE player_id IN (?, ?);",
		[home_ban, away_ban])


func _ban_for(club: String) -> String:
	var id := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ord LIMIT 1;", [club]).get("id", ""))
	assert_true(id != "", "the club has no player to ban")
	assert_true(SeasonAvailability.suspend(id, club, 2, "red", "2026-08-15", COMP),
		"the ban did not land")
	return id


func _ban_left(player_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT matches_left FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player_id]).get("matches_left", -1))


func test_the_table_is_dropped_for_a_cup_and_a_continental_knockout() -> void:
	assert_not_null(LeagueFloor._table_for(season, {"competition_id": COMP}),
		"a league fixture lost its table")
	assert_null(LeagueFloor._table_for(season, {"competition_id": "FAC", "stage": "R1"}),
		"a cup fixture kept the league table")


func test_abandoned_kind_reads_the_scalar_door() -> void:
	assert_eq(LeagueReport.abandoned_kind(true, MatchFloor.REASON_SIDE), MatchFloor.REASON_SIDE,
		"an abandoned forfeit lost its reason")
	assert_eq(LeagueReport.abandoned_kind(false, MatchFloor.REASON_SIDE), "",
		"a played match was given an abandon reason")


func test_a_tie_that_does_not_exist_writes_nothing() -> void:
	var winner := LeagueFloor._tie_void_winner(season, {"id": "nope-FAC-R1-00-1",
		"competition_id": "NOPE", "stage": "R1"})
	assert_eq(winner, "", "a missing tie named a void winner")


func test_a_mutual_void_cup_tie_still_names_a_winner() -> void:
	var row := PLDatabase.row(
		"SELECT f.id, f.home_club_id, f.away_club_id, f.competition_id, f.stage "
		+ "FROM league_fixture f JOIN cup_tie t ON t.competition_id = f.competition_id "
		+ "AND t.round_id = f.stage WHERE f.status = 'pending' AND f.stage <> '' LIMIT 1;")
	if row.is_empty():
		skip_test("the generated season installed no cup tie")
		return
	var competition_id := str(row["competition_id"])
	var stage := str(row["stage"])
	var tie_index := LeagueTieStore.tie_index_of(str(row["id"]))
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id = ? AND round_id = ?;",
		[competition_id, stage])
	PLDatabase.execute(
		"INSERT INTO cup_tie (competition_id, round_id, tie_index, home_club_id, away_club_id, "
		+ "winner_club_id, home_goals, away_goals, pens_home, pens_away, extra_time) "
		+ "VALUES (?, ?, ?, ?, ?, '', 0, 0, -1, -1, 0);",
		[competition_id, stage, tie_index, str(row["home_club_id"]),
		 str(row["away_club_id"])])
	var fx := season.record.fixtures.one(str(row["id"]))
	var report := LeagueFloor.resolve(season, fx, [6, 6])
	assert_eq(report["score"], [0, 0], "a mutual cup void was not nil-nil")
	var tie := LeagueTieStore.one(competition_id, stage, tie_index)
	assert_true(str(tie.get("winner_club_id", "")) != "", "a void cup tie named no winner")
