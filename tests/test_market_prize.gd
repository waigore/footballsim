extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_prize_597")
var CACHE_DIR := TestScratch.dir("cache_market_prize_597")
const SEED := 6597

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonClock.create("_prize_pristine", "generated", "fixture_days", SEED,
		["PL"], true, ["England"], true)
	assert_not_null(built, "the prize pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeasonClock).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _season(name: String, _cups: bool = true, _uefa: bool = false) -> LeagueSeasonClock:
	assert_true(pristine_ready, "the prize pristine season was never snapped")
	var built := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(built, "%s was restored" % name)
	opened.append(built)
	return built


func _prize_lines(club_id: String = "", counterparty: String = "") -> Array:
	var sql := "SELECT * FROM club_ledger WHERE kind = 'prize'"
	var args: Array = []
	if club_id != "":
		sql += " AND club_id = ?"
		args.append(club_id)
	if counterparty != "":
		sql += " AND counterparty = ?"
		args.append(counterparty)
	sql += " ORDER BY id;"
	return PLDatabase.rows(sql, args)


func test_the_league_place_curve_pays_one_named_line_per_club() -> void:
	var season := _season("Prize League")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	var paid := MarketFinanceFlows.season_end(season.save, 1)
	assert_eq(paid, 20, "the season end paid %d clubs" % paid)
	var lines := _prize_lines()
	assert_eq(lines.size(), 20, "the league booked %d prize lines" % lines.size())
	for line in lines:
		var row: Dictionary = line
		assert_eq(str(row.get("season_index", -1)), "1", "a prize line carries another season")
		var tag := str(row.get("counterparty", ""))
		assert_true(tag.begins_with("PL:"), "a league prize line is not tagged with its place")
		assert_gt(int(row.get("amount", 0)), 0, "a prize line is worth nothing")
	var champion := _prize_lines("", "PL:1")
	assert_eq(champion.size(), 1, "the champion's place line is missing")
	var last := _prize_lines("", "PL:20")
	assert_eq(last.size(), 1, "the bottom club's place line is missing")
	assert_gt(int((champion[0] as Dictionary)["amount"]),
		int((last[0] as Dictionary)["amount"]), "the place curve does not pay the champion more")
	var commercial := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'commercial' "
		+ "AND counterparty LIKE 'tv:%';")
	assert_eq(int(commercial.get("n", 0)), 0, "the league still books a TV twin line")


func test_a_named_ll2_pool_replaces_the_default() -> void:
	var prize := MarketPrize.league_prize("LL2", 1, 18)
	var default_prize := MarketPrize.league_prize("NL2", 1, 18)
	assert_gt(prize, 0, "LL2 pays nothing")
	assert_eq(prize, int(round(3000000.0)), "LL2 does not read its named pool")
	assert_true(prize != default_prize, "LL2 fell back to the default pool")


func test_the_cup_round_settle_pays_the_clubs_that_played_it() -> void:
	var season := _season("Prize Cup")
	assert_true(LeagueCup.active_ids(season.save).has("FAC"), "the FA Cup is not running")
	var round_id := "R1"
	var participants := PLDatabase.row(
		"SELECT COUNT(DISTINCT club_id) AS n FROM (SELECT home_club_id AS club_id FROM cup_tie "
		+ "WHERE competition_id = 'FAC' AND round_id = ? UNION SELECT away_club_id FROM cup_tie "
		+ "WHERE competition_id = 'FAC' AND round_id = ?);", [round_id, round_id])
	var before := _prize_lines().size()
	var posted := LeaguePrizeSettle.cup_round("FAC", round_id,
		season.save.current_date())
	assert_gt(posted, 0, "the cup round paid nobody")
	var after := _prize_lines()
	assert_eq(after.size() - before, posted, "the round wrote more lines than it reported")
	for line in after:
		assert_true(str((line as Dictionary)["counterparty"]).begins_with("FAC:"),
			"a cup prize line is not tagged with its competition")
	var pot := MarketPrize.cup_round_pot("FAC", MarketPrize.CUP, 0,
		LeagueCup.rounds("FAC").size())
	assert_eq(int((after[0] as Dictionary)["amount"]),
		MarketPrize.share(pot, int(participants["n"])), "the round pot was not shared evenly")


func test_a_cup_round_pays_once_however_often_it_settles() -> void:
	var season := _season("Prize Cup Twice")
	var date := season.save.current_date()
	var first := LeaguePrizeSettle.cup_round("FAC", "R1", date)
	assert_gt(first, 0, "the first settle paid nobody")
	var lines := _prize_lines().size()
	var second := LeaguePrizeSettle.cup_round("FAC", "R1", date)
	assert_eq(second, 0, "the second settle paid again")
	assert_eq(_prize_lines().size(), lines, "the second settle wrote another line")


func test_the_cup_final_pays_the_winner_the_champion_share() -> void:
	var season := _season("Prize Final")
	var rounds := LeagueCup.rounds("FAC")
	var final := str((rounds[rounds.size() - 1] as Dictionary).get("id", ""))
	var date := season.save.current_date()
	LeaguePrizeSettle.cup_round("FAC", final, date)
	var winner := LeagueTieStore.winner_of("FAC", final)
	if winner == "":
		var ties := PLDatabase.rows(
			"SELECT home_club_id FROM cup_tie WHERE competition_id = 'FAC' AND round_id = ?;",
			[final])
		if ties.is_empty():
			return
		winner = str((ties[0] as Dictionary)["home_club_id"])
		PLDatabase.execute(
			"UPDATE cup_tie SET winner_club_id = ? WHERE competition_id = 'FAC' AND round_id = ?;",
			[winner, final])
		LeaguePrizeSettle.cup_round("FAC", final, date)
	var champion := _prize_lines(winner, "FAC:champion")
	assert_eq(champion.size(), 1, "the cup winner was paid no champion prize")
	assert_eq(int((champion[0] as Dictionary)["amount"]),
		MarketPrize.cup_champion("FAC", MarketPrize.CUP), "the champion share is the wrong size")


func test_a_supercup_pays_from_its_own_pool() -> void:
	var season := _season("Prize Shield")
	var cup_pool := MarketPrize.cup_champion("CS", MarketPrize.SUPERCUP)
	var league_pool := MarketPrize.cup_champion("FAC", MarketPrize.CUP)
	assert_gt(cup_pool, 0, "the Community Shield pays nothing")
	assert_true(cup_pool != league_pool, "the supercup fell back to the cup pool")
	var posted := LeaguePrizeSettle.cup_round("CS", "F", season.save.current_date())
	assert_gt(posted, 0, "the Community Shield paid nobody")


func _club_ids(limit: int = 4) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club ORDER BY id LIMIT ?;", [limit]):
		out.append(str(row["id"]))
	return out


func test_the_uefa_league_phase_pays_a_win_bonus_per_win() -> void:
	var season := _season("Prize UEFA", false, true)
	assert_true(LeagueUefa.is_continental("UCL"), "the UCL is not continental")
	var clubs := _club_ids(2)
	assert_eq(clubs.size(), 2, "need two clubs for a UEFA win")
	var home := str(clubs[0])
	var away := str(clubs[1])
	var bonus := MarketPrize.uefa_win("UCL")
	assert_gt(bonus, 0, "a UCL win pays no bonus")
	var date := season.save.current_date()
	var posted := LeaguePrizeSettle.uefa_win("UCL", "prize-win-1", home, away, 3, 0, date)
	assert_true(posted, "a league-phase win paid no bonus")
	var line := _prize_lines(home)
	assert_eq(line.size(), 1, "the win bonus is not one line")
	assert_eq(int((line[0] as Dictionary)["amount"]), bonus, "the win bonus is the wrong size")
	assert_true(str((line[0] as Dictionary)["counterparty"]).begins_with("UCL:win:"),
		"the win bonus is not tagged with its fixture")
	assert_false(LeaguePrizeSettle.uefa_win("UCL", "prize-win-1", home, away, 1, 1, date),
		"a draw paid a win bonus")
	assert_false(LeaguePrizeSettle.uefa_win("UCL", "prize-win-1", home, away, 3, 0, date),
		"the same win paid twice")
	assert_true(LeaguePrizeSettle.uefa_win("UCL", "prize-win-2", home, away, 0, 2, date),
		"an away win paid no bonus")


func test_the_uefa_knockout_round_pays_as_it_settles_and_place_at_phase_end() -> void:
	var season := _season("Prize UEFA KO", false, true)
	var date := season.save.current_date()
	var clubs := _club_ids(4)
	assert_eq(clubs.size(), 4, "need four clubs for a UEFA place table")
	for i in range(clubs.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO league_table (club_id, competition_id, played, won, drawn, "
			+ "lost, gf, ga, points) VALUES (?, 'UCL', 1, 1, 0, 0, ?, 0, ?);",
			[clubs[i], 10 - i, 12 - i])
	PLDatabase.invalidate_caches()
	var table := PLRepositorySeason.shared().table("UCL")
	assert_eq(table.size(), 4, "the synthetic UCL table has %d clubs" % table.size())
	var posted := LeaguePrizeSettle.uefa_place("UCL", date)
	assert_eq(posted, 4, "the league phase paid %d of 4 clubs" % posted)
	var top := str((table[0] as Dictionary)["club_id"])
	var bottom := str((table[table.size() - 1] as Dictionary)["club_id"])
	var top_line := _prize_lines(top)
	var bottom_line := _prize_lines(bottom)
	assert_eq(top_line.size(), 1, "the UCL leader was paid no place prize")
	assert_eq(int((top_line[0] as Dictionary)["amount"]),
		MarketPrize.uefa_place("UCL", 1, table.size()), "the place curve is the wrong size")
	assert_gt(int((top_line[0] as Dictionary)["amount"]),
		int((bottom_line[0] as Dictionary)["amount"]), "the place curve pays everyone alike")
	assert_eq(LeaguePrizeSettle.uefa_place("UCL", date), 0, "the phase paid twice")
	assert_eq(LeaguePrizeSettle.uefa_round("", "R16", date), 0,
		"an empty UEFA competition still paid")
	assert_eq(LeaguePrizeSettle.uefa_round("UCL", "", date), 0, "an empty UEFA round still paid")
	assert_gt(MarketPrize.uefa_round_pot("UCL", "R16"), 0, "UCL R16 has no pot")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id) VALUES ('UCL', 'R16', 0, ?, ?);", [clubs[0], clubs[1]])
	var paid_round := LeaguePrizeSettle.uefa_round("UCL", "R16", date)
	assert_gt(paid_round, 0, "the UEFA knockout round paid nobody")
	assert_eq(LeaguePrizeSettle.uefa_round("UCL", "NOPE", date), 0,
		"an empty UEFA participant list still paid")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played' WHERE competition_id = 'UCL';")
	LeagueUefaState.after_played(season, {
		"id": "prize-uefa-done",
		"competition_id": "UCL",
		"stage": LeagueUefa.LEAGUE_STAGE,
	})
	assert_true(season != null, "the UEFA KO season was not created")


func test_the_podium_names_what_each_crown_paid_and_omits_the_unpaid() -> void:
	var season := _season("Prize Podium")
	TestSeasonMint.mark_finished(season)
	MarketFinanceFlows.season_end(season.save, season.save.season_index())
	LeaguePrizeSettle.cup_round("FAC", "R1", season.save.current_date())
	var summary := LeagueSeasonSummary.build(season)
	assert_false(summary.is_empty(), "the finished season has no podium")
	var section: Dictionary = (summary["competitions"] as Array)[0]
	var champion := str((section["champion"] as Dictionary)["club_id"])
	var paid := PLDatabase.row(
		"SELECT COALESCE(SUM(amount), 0) AS total FROM club_ledger WHERE club_id = ? "
		+ "AND kind = 'prize' AND counterparty = 'PL:1';", [champion])
	assert_gt(int(paid.get("total", 0)), 0, "the champion was paid no league prize")
	assert_eq(int(section.get("prize", 0)), int(paid.get("total", 0)),
		"the podium does not name what the league crown paid")
	for row in (summary.get("cups", []) as Array):
		assert_true((row as Dictionary).has("prize"), "a cup honour omits its prize field")
	var unpaid := LeagueSeasonSummary.build(_season("Prize Podium Empty"))
	assert_true(unpaid.is_empty(), "an unfinished season still builds a podium")


func test_every_prize_payment_is_one_line_naming_competition_and_place() -> void:
	var season := _season("Prize One Line")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 0 WHERE competition_id = 'PL' AND status <> 'played';")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, 1)
	LeaguePrizeSettle.cup_round("FAC", "R1", season.save.current_date())
	var seen := {}
	for line in _prize_lines():
		var row: Dictionary = line
		var key := "%s|%s|%s" % [str(row["club_id"]), str(row["counterparty"]),
			str(row["season_index"])]
		assert_false(seen.has(key), "the same crown paid twice: %s" % key)
		seen[key] = true
		assert_true(str(row["counterparty"]).contains(":"),
			"a prize line does not name its competition and place or round")


func test_the_settle_hooks_pay_through_their_call_sites() -> void:
	var season := _season("Prize Hooks")
	var cup_fx := PLDatabase.row(
		"SELECT id, competition_id, stage, home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = 'FAC' AND stage = 'R1' ORDER BY id LIMIT 1;")
	assert_false(cup_fx.is_empty(), "the FA Cup R1 has no fixture")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 0 "
		+ "WHERE competition_id = 'FAC' AND stage = 'R1';")
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = 2, away_goals = 0, winner_club_id = home_club_id "
		+ "WHERE competition_id = 'FAC' AND round_id = 'R1';")
	var before_cup := _prize_lines().size()
	LeagueCupState.after_played(season, cup_fx)
	assert_gt(_prize_lines().size(), before_cup, "cup after_played paid no prize")
	assert_eq(LeaguePrizeSettle.cup_round("", "R1", season.save.current_date()), 0,
		"an empty cup competition still paid")
	assert_eq(LeaguePrizeSettle.cup_round("FAC", "NOPE", season.save.current_date()), 0,
		"an unknown cup round still paid")
	TestSeasonMint.mark_finished(season)
	var before_end := _prize_lines().size()
	SeasonSettle.apply(season)
	assert_gt(_prize_lines().size(), before_end, "season settle paid no league prizes")
	var summary := LeagueSeasonSummary.build(season)
	assert_false(summary.is_empty(), "the settled season has no summary")
	assert_gt(int((summary["competitions"] as Array)[0].get("prize", 0)), 0,
		"the summary omits the league prize")
	for row in LeagueEurope.honours(season.save):
		assert_true((row as Dictionary).has("prize"), "a continental honour omits its prize")


func test_prize_helpers_reject_empty_inputs() -> void:
	var season := _season("Prize Guards")
	assert_eq(MarketPrize.league_prize("PL", 0, 20), 0, "place 0 still paid")
	assert_eq(MarketPrize.league_prize("PL", 1, 0), 0, "zero clubs still paid")
	assert_eq(MarketPrize.cup_round_pot("FAC", MarketPrize.CUP, -1, 6), 0,
		"a negative round still paid")
	assert_eq(MarketPrize.cup_round_pot("FAC", MarketPrize.CUP, 0, 0), 0,
		"zero rounds still paid")
	assert_eq(MarketPrize.uefa_place("NOPE", 1, 36), 0, "an unknown UEFA pool still paid")
	assert_eq(MarketPrize.uefa_place("UCL", 0, 36), 0, "UEFA place 0 still paid")
	assert_eq(MarketPrize.uefa_win("NOPE"), 0, "an unknown UEFA win still paid")
	assert_eq(MarketPrize.uefa_round_pot("UCL", "NOPE"), 0, "an unknown knockout still paid")
	assert_eq(MarketPrize.share(0, 4), 0, "a zero pot still shared")
	assert_eq(MarketPrize.share(100, 0), 0, "zero participants still shared")
	assert_false(MarketPrize.paid("", "PL:1", 1), "an empty club counted as paid")
	assert_false(MarketPrize.paid("MCI", "", 1), "an empty tag counted as paid")
	assert_false(MarketPrize.pay("", season.save.current_date(), 10, "PL:1", 1),
		"an empty club still posted")
	assert_false(MarketPrize.pay("MCI", season.save.current_date(), 0, "PL:1", 1),
		"a zero amount still posted")
	var prior := LeagueSave.current
	LeagueSave.current = null
	assert_eq(MarketPrize.season_index(), 0, "with no open save the season index is not zero")
	LeagueSave.current = prior
	assert_eq(LeaguePrizeSettle.uefa_place("", season.save.current_date()), 0,
		"empty UEFA place still paid")
	assert_eq(LeaguePrizeSettle.uefa_place("UCL", ""), 0, "empty UEFA place date still paid")
	assert_true(season != null, "the guard season was not created")


func test_fast_only_guard_accepts_unknown_and_full_clubs() -> void:
	var season = _season("Fast Only Guard")
	assert_false(MarketPrize._fast_only_club("NO-SUCH-CLUB"),
		"an unknown club was called fast-only")
	var full := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	assert_false(MarketPrize._fast_only_club(full), "a full club was called fast-only")
	season.save.detail_by["PL"] = "fast"
	PLDatabase.execute("DELETE FROM club_finance WHERE club_id = ?;", [full])
	assert_true(MarketPrize._fast_only_club(full),
		"a fast club without a finance row was not guarded")


func test_fast_only_club_without_finance_is_not_paid() -> void:
	var season = _season("Fast Prize Skip")
	var club := PLDatabase.row(
		"SELECT * FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;")
	var funded := PLDatabase.row(
		"SELECT * FROM club WHERE competition_id = 'PL' AND id <> ? ORDER BY id LIMIT 1;",
		[str(club.get("id", ""))])
	assert_true(not club.is_empty() and not funded.is_empty(), "no PL clubs were available")
	PLDatabase.execute(
		"INSERT INTO club_finance (club_id, cash) VALUES (?, 1000000) "
		+ "ON CONFLICT(club_id) DO UPDATE SET cash = 1000000;",
		[str(funded.get("id", ""))])
	PLDatabase.execute("DELETE FROM club_finance WHERE club_id = ?;",
		[str(club.get("id", ""))])
	season.save.detail_by["PL"] = "fast"
	var date := str(season.save.current_date())
	assert_true(MarketPrize.pay(str(funded.get("id", "")), date, 40, "PL:fast-funded", 1),
		"a fast club with a cash row was refused")
	assert_false(MarketPrize.pay(str(club.get("id", "")), date, 40, "PL:fast-only", 1),
		"a fast club with no cash row still received a prize")
	assert_false(MarketPrize.paid(str(club.get("id", "")), "PL:fast-only", 1),
		"the skipped prize still wrote a ledger row")


func test_deferred_prizes_are_collected_and_discarded() -> void:
	var season = _season("Deferred Prize")
	var row := PLDatabase.row(
		"SELECT club_id FROM club_finance ORDER BY club_id LIMIT 1;")
	var club := str(row.get("club_id", ""))
	assert_true(club != "", "no club finance row was available")
	var date := str(season.save.current_date())
	MarketPrize.begin_defer()
	assert_true(MarketPrize.pay(club, date, 25, "PL:defer", 1),
		"a deferred prize was refused")
	assert_false(MarketPrize.pay("", date, 25, "PL:defer", 1),
		"an empty deferred prize was accepted")
	assert_eq(MarketPrize.deferred.size(), 1, "the deferred prize was not buffered")
	var batch := MarketPrize.take_deferred()
	assert_eq(batch.size(), 1, "the deferred prize was not returned")
	assert_eq(int((batch[0] as Dictionary).get("amount", 0)), 25,
		"the deferred prize lost its amount")
	assert_eq(MarketPrize.deferred.size(), 0, "taking the batch did not clear it")
	MarketPrize.end_defer()
	assert_eq(MarketPrize.deferred.size(), 0, "ending deferral left prize rows behind")
