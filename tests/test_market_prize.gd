extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_prize_597")
var CACHE_DIR := TestScratch.dir("cache_market_prize_597")
const SEED := 6597
const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String, cups: bool = false, comps: Array = ["PL"], uefa: bool = false) -> LeagueSeason:
	var season := LeagueSeason.create(name, "generated", "fixture_days", SEED, comps, cups,
		[], uefa)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSave.last_error])
	opened.append(season)
	return season


func _rows(counterparty_like: String = "") -> Array:
	if counterparty_like == "":
		return PLDatabase.rows("SELECT * FROM club_ledger WHERE kind = 'prize' ORDER BY id;")
	return PLDatabase.rows(
		"SELECT * FROM club_ledger WHERE kind = 'prize' AND counterparty LIKE ? ORDER BY id;",
		[counterparty_like])


func test_every_prize_amount_lives_in_the_rules_file() -> void:
	var spec := MarketRules.section("prize")
	for key in ["pool", "cup", "uefa"]:
		assert_true(spec.has(key), "the prize rules lost their %s shape" % key)
	assert_eq(int((spec["cup"] as Dictionary).get("pool", {}).get("FAC", 0)), 24000000,
		"the FA Cup pool is not in the rules file")
	assert_gt(int((spec["uefa"] as Dictionary).get("base", {}).get("UCL", 0)), 0,
		"the UCL base is not in the rules file")
	assert_gt(MarketPurse.prize("LL2", 1, 20), 0, "LL2 has no named pool")


func test_ll2_uses_its_own_named_pool_not_the_default() -> void:
	var named := MarketPurse.prize("LL2", 1, 20)
	var places: Array = []
	for place in [1, 10, 20]:
		places.append(MarketPurse.prize("LL2", int(place), 20))
	assert_gt(int(places[0]), int(places[2]), "LL2 does not pay the champion more")
	assert_gt(named, int(MarketRules.section("prize").get("default_pool", 4000000)) / 2,
		"LL2 still pays the default pool")


func test_a_league_place_posts_one_named_prize_line() -> void:
	var season := _fresh("Prize League")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE status <> 'played';")
	season.record.standings.recompute()
	var paid := MarketFinanceFlows.season_end(season.save, 1)
	assert_gt(paid, 0, "the season end paid nobody")
	var lines := _rows()
	assert_eq(lines.size(), 20, "the league did not pay twenty clubs")
	var champion := str(PLDatabase.row(
		"SELECT club_id FROM league_table WHERE competition_id = 'PL' "
		+ "ORDER BY points DESC, (gf - ga) DESC, gf DESC, club_id LIMIT 1;").get("club_id", ""))
	var named := 0
	for line in lines:
		if str((line as Dictionary).get("club_id", "")) == champion \
				and str((line as Dictionary).get("counterparty", "")) == "PL:1":
			named += 1
	assert_eq(named, 1, "the champion does not hold exactly one PL:1 line")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'commercial' "
		+ "AND counterparty LIKE 'tv:%';").get("n", 0)), 0,
		"a TV twin posted beside the league prize")
	var lines_again := _rows().size()
	MarketFinanceFlows.season_end(season.save, 1)
	assert_eq(_rows().size(), lines_again, "a second season end paid the league twice")


func test_a_cup_round_pays_its_participants_and_the_winner_takes_the_share() -> void:
	var season := _fresh("Prize Cup", true)
	var cup := ""
	for cid in LeagueCup.active_ids(season.save):
		if str(cid) == "FAC":
			cup = str(cid)
	assert_true(cup != "", "the save has no FA Cup")
	LeagueCupState.start(season)
	_settle_every_round(season, cup)
	var winner := LeagueCupState.winner(cup)
	assert_true(winner != "", "the cup has no winner")
	var champion := _rows("FAC:champion")
	assert_eq(champion.size(), 1, "the final paid no single champion share")
	assert_eq(str((champion[0] as Dictionary).get("club_id", "")), winner,
		"the champion share went to the wrong club")
	var finalists := _rows("FAC:F")
	assert_eq(finalists.size(), 2, "the final pot did not split between its two clubs")
	var share := int((finalists[0] as Dictionary).get("amount", 0))
	assert_eq(share, int((finalists[1] as Dictionary).get("amount", 0)),
		"the final pot does not split evenly between its clubs")
	assert_eq(share, int(round(float(MarketPurse.cup_round_pot(cup)) / 2.0)),
		"the final pot is not the rules value split between two")
	assert_gt(int((champion[0] as Dictionary).get("amount", 0)), share,
		"the champion share is no bigger than a round share")
	var earlier := _rows("FAC:R1")
	assert_false(earlier.is_empty(), "the cup paid nothing for reaching the first round")
	var r1_clubs := int(PLDatabase.row(
		"SELECT COUNT(DISTINCT club_id) AS n FROM (SELECT home_club_id AS club_id FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = 'R1' UNION SELECT away_club_id FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = 'R1');", [cup, cup]).get("n", 0))
	assert_gt(r1_clubs, 0, "the first round has no clubs")
	assert_eq(int((earlier[0] as Dictionary).get("amount", 0)),
		int(round(float(MarketPurse.cup_round_pot(cup)) / float(r1_clubs))),
		"a round's pot does not split evenly between its clubs")


func test_the_cup_rounds_pay_once_each() -> void:
	var season := _fresh("Prize Cup Once", true)
	var cup := "FAC"
	LeagueCupState.start(season)
	_settle_every_round(season, cup)
	var first := _rows("FAC:%")
	var keyed := {}
	for line in first:
		var key := "%s|%s" % [str((line as Dictionary).get("club_id", "")),
			str((line as Dictionary).get("counterparty", ""))]
		assert_false(keyed.has(key), "the cup paid %s twice" % key)
		keyed[key] = true
	LeagueCupState.after_played(season, {"competition_id": cup,
		"stage": _last_cup_round(cup), "id": "x"})
	assert_eq(_rows("FAC:%").size(), first.size(), "a replayed final paid again")


func test_a_uefa_league_phase_win_posts_a_bonus_and_a_place() -> void:
	var season := _fresh("Prize Uefa", false, ["PL"], true)
	var ucl := "UCL"
	LeagueUefaState.start(season)
	_play_league_phase(season, ucl)
	var wins := _rows("UCL:win:%")
	assert_false(wins.is_empty(), "a UEFA league-phase win paid no bonus")
	var win := int((wins[0] as Dictionary).get("amount", 0))
	assert_eq(win, MarketPurse.uefa_win(ucl), "the win bonus is not the rules value")
	var places := _rows("UCL:place:%")
	assert_false(places.is_empty(), "the league phase paid no place money")
	assert_gt(int((places[0] as Dictionary).get("amount", 0)), 0,
		"the top league-phase place is worth nothing")


func test_a_uefa_knockout_round_pays_as_it_settles() -> void:
	var season := _fresh("Prize Uefa KO", false, ["PL"], true)
	var ucl := "UCL"
	LeagueUefaState.start(season)
	_play_league_phase(season, ucl)
	_play_knockout(season, ucl)
	var r16 := _rows("UCL:R16")
	assert_false(r16.is_empty(), "the round of 16 paid nothing")
	assert_eq(r16.size(), 16, "the round of 16 did not split between its sixteen clubs")
	var pot := int(round(float(MarketPurse.uefa_round_pot(ucl, "R16")) / 16.0))
	assert_eq(int((r16[0] as Dictionary).get("amount", 0)), pot,
		"the round of 16 pot is not the rules value split sixteen ways")
	var final := _rows("UCL:F")
	assert_eq(final.size(), 2, "the final did not split between its two clubs")
	assert_gt(int((final[0] as Dictionary).get("amount", 0)),
		int((r16[0] as Dictionary).get("amount", 0)),
		"the final pays no more per club than the round of 16")


func test_the_podium_names_the_prize_the_ledger_booked() -> void:
	var season := _fresh("Prize Podium", true)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE status <> 'played';")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, season.save.season_index())
	var summary := LeagueSeasonSummary.build(season)
	assert_false(summary.is_empty(), "the podium did not build")
	var champion: Dictionary = summary.get("champion", {})
	var club_id := str(champion.get("club_id", ""))
	assert_true(club_id != "", "the podium names no champion")
	var booked := MarketPrize.paid_to(club_id, "PL")
	assert_gt(booked, 0, "the champion's ledger holds no league prize")
	assert_eq(int(champion.get("prize", 0)), booked,
		"the podium's prize is not the line the ledger booked")
	var rank := 0
	for row in PLDatabase.rows(
			"SELECT club_id FROM league_table WHERE competition_id = 'PL' "
			+ "ORDER BY points DESC, (gf - ga) DESC, gf DESC, club_id;"):
		rank += 1
		if str(row["club_id"]) == club_id:
			break
	assert_eq(booked, MarketPurse.prize("PL", rank, 20),
		"the champion's booked prize is not the curve for its place")


func test_the_prize_verb_runs_isolated_and_posts_every_shape() -> void:
	var script: Script = load("res://tools/market_sim/ledger.gd")
	assert_not_null(script, "the ledger verb is missing")
	var out: Dictionary = script.run({"verb": "prize"})
	assert_true(bool(out.get("ok", false)), "the prize walk failed: %s" % JSON.stringify(out))
	assert_gt(int(out.get("league", 0)), 0, "the prize walk paid no league")
	assert_gt(int(out.get("cup", 0)), 0, "the prize walk paid no cup rounds")
	assert_gt(int(out.get("uefa", 0)), 0, "the prize walk paid no UEFA rounds")
	assert_eq(int(out.get("tv_twins", -1)), 0, "the prize walk posted a TV twin")


func test_no_prize_line_carries_another_season() -> void:
	var season := _fresh("Prize Season Index", true)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE status <> 'played';")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, 1)
	for line in _rows():
		assert_eq(int((line as Dictionary).get("season_index", -1)), 1,
			"a prize line carries another season")


func _last_cup_round(competition_id: String) -> String:
	var rounds := LeagueCup.rounds(competition_id)
	return str((rounds[rounds.size() - 1] as Dictionary).get("id", ""))


func _settle_every_round(season: LeagueSeason, competition_id: String) -> void:
	var guard := 0
	while LeagueCupState.winner(competition_id) == "" and guard < 40:
		guard += 1
		var round_id := LeagueCupState.stage(competition_id)
		if round_id == "":
			break
		var current := round_id
		var pending := 0
		for tie in PLDatabase.rows(
				"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? "
				+ "AND winner_club_id = '';", [competition_id, current]):
			var hg := 2 if int(tie["tie_index"]) % 2 == 0 else 1
			var ag := 1 if int(tie["tie_index"]) % 2 == 0 else 2
			PLDatabase.execute(
				"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ? "
				+ "WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
				[hg, ag, str(tie["home_club_id"]) if hg > ag else str(tie["away_club_id"]),
				 competition_id, current, int(tie["tie_index"])])
			pending += 1
		if pending == 0:
			break
		LeagueCupState.after_played(season, {"competition_id": competition_id,
			"stage": current, "id": "settle"})


func _play_league_phase(season: LeagueSeason, competition_id: String) -> void:
	_advance_uefa(season, competition_id, LeagueUefa.LEAGUE_STAGE)


func _play_knockout(season: LeagueSeason, competition_id: String) -> void:
	_advance_uefa(season, competition_id, "F")


func _advance_uefa(season: LeagueSeason, competition_id: String, until: String) -> void:
	LeagueUefaState.start(season)
	var guard := 0
	while guard < 160:
		guard += 1
		if LeagueUefa.has_stage(competition_id, until) \
				and LeagueUefa.stage_complete(competition_id, until):
			break
		if _play_open_stage(season, competition_id) == 0:
			break


func _play_open_stage(season: LeagueSeason, competition_id: String) -> int:
	var round_id := _open_stage(competition_id)
	if round_id == "":
		return 0
	if round_id == LeagueUefa.LEAGUE_STAGE:
		var played := 0
		for row in PLDatabase.rows(
				"SELECT id FROM league_fixture WHERE competition_id = ? AND stage = ? "
				+ "AND status <> 'played';", [competition_id, LeagueUefa.LEAGUE_STAGE]):
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
				+ "WHERE id = ?;", [str(row["id"])])
			LeagueUefaState.after_played(season, {"competition_id": competition_id,
				"stage": LeagueUefa.LEAGUE_STAGE, "id": str(row["id"])})
			played += 1
		return played
	var count := 0
	for tie in PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? "
			+ "AND winner_club_id = '';", [competition_id, round_id]):
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 3, away_goals = 0, winner_club_id = ? "
			+ "WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
			[str(tie["home_club_id"]), competition_id, round_id, int(tie["tie_index"])])
		count += 1
	if count > 0:
		LeagueUefaState.after_played(season, {"competition_id": competition_id,
			"stage": round_id, "id": "ko"})
	return count


func _open_stage(competition_id: String) -> String:
	for round_id in LeagueUefa.round_ids(competition_id):
		var rid := str(round_id)
		if not LeagueUefa.has_stage(competition_id, rid):
			return ""
		if LeagueUefa.stage_complete(competition_id, rid):
			continue
		return rid
	return ""
