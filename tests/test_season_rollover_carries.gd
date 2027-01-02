extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_carries_440"),
	TestScratch.dir("cache_season_rollover_carries_440"))


func before_all() -> void:
	FX.setup()


func after_all() -> void:
	FX.teardown()


func _finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false):
	return FX.finished(name, cups, comps, uefa)


func _league_clubs(count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT ?;", [count]):
		out.append(str(row["id"]))
	return out


func _loan_between_league_clubs(season) -> String:
	var clubs := _league_clubs(2)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;", [clubs[0]]).get(
		"id", ""))
	var wage := int(MarketContracts.active_of_player(player).get("wage", 5000))
	var day := str(season.save.current_date())
	var proposed := MarketLoans.propose(season, clubs[0], clubs[1], player, {
		"wage": wage, "wage_loanee": wage, "start_date": day, "end_date": "2027-05-31"}, day)
	var loan_id := str(proposed.get("loan", ""))
	assert_eq(str(MarketLoans.seal(loan_id, day).get("state", "")), MarketLoanRecords.ACTIVE,
		"the loan did not seal")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player]).get("club_id", "")), clubs[1], "the loan did not move the player")
	return loan_id


func test_a_loan_returns_to_the_parent_before_the_new_season() -> void:
	var season = _finished("Loan Rollover")
	_loan_between_league_clubs(season)
	var clubs := _league_clubs(2)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;", [clubs[0]]).get(
		"id", ""))
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player]).get("club_id", "")), clubs[0], "the loan did not return at the rollover")


func test_a_loan_cancelled_before_the_rollover_leaves_the_loanee() -> void:
	var season = _finished("Loan Ended")
	var loan_id := _loan_between_league_clubs(season)
	var clubs := _league_clubs(2)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;", [clubs[1]]).get(
		"id", ""))
	MarketLoanRecords.update(loan_id, {"status": MarketLoanRecords.RETURNED})
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player]).get("club_id", "")), clubs[1], "an unwound loan still sent the player home")


func test_an_unserved_ban_carries_into_the_next_season() -> void:
	var season = _finished("Carried Ban")
	var row := PLDatabase.row(
		"SELECT p.id AS id, p.club_id AS club_id FROM player p "
		+ "JOIN player_contract c ON c.player_id = p.id "
		+ "WHERE c.status = 'active' AND c.end_date > '2029-06-30' AND p.age <= 23 "
		+ "ORDER BY p.id LIMIT 1;")
	assert_false(row.is_empty(), "the save has no young contracted player")
	var id := str(row["id"])
	var club := str(row["club_id"])
	var last := str(PLDatabase.row(
		"SELECT MAX(kickoff) AS day FROM league_fixture;").get("day", ""))
	if last != "":
		season.save.set_date(last)
	var heal_from := str(season.save.current_date())
	SeasonAvailability.suspend(id, club, 2, "red", "2027-05-01")
	SeasonAvailability.injure(id, club, heal_from, "severe", 200, 1.0)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, ?, ?, 7, 5);", [id, SeasonAvailability.league_of(club), club])
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	var ban := PLDatabase.row(
		"SELECT matches_left, competition_id FROM league_absence WHERE player_id = ? "
		+ "AND kind = 'suspension';", [id])
	assert_false(ban.is_empty(), "the unserved ban was wiped at the season boundary")
	assert_eq(int(ban.get("matches_left", 0)), 2, "the carried ban lost its length")
	var injury := PLDatabase.row(
		"SELECT days_left, due_on FROM league_absence WHERE player_id = ? AND kind = 'injury';",
		[id])
	assert_false(injury.is_empty(), "an open injury was wiped at the season boundary")
	var heal_to := str(season.save.current_date())
	var elapsed := maxi(CalendarArithmetic.days_from(heal_to) - CalendarArithmetic.days_from(heal_from), 0)
	var left := int(injury.get("days_left", 0))
	assert_eq(left, 200 - elapsed, "the crossing tick did not take the elapsed days")
	assert_eq(str(injury.get("due_on", "")), CalendarArithmetic.add_days(heal_to, left),
		"the carried injury's return date does not match its days left")
	var tally := PLDatabase.row(
		"SELECT 1 AS n FROM league_discipline WHERE player_id = ?;", [id])
	assert_true(tally.is_empty(), "the yellow tally crossed the season boundary")


func test_no_player_develops_across_the_rollover() -> void:
	var season = _finished("Static Cards")
	var ovr := {}
	for row in PLDatabase.rows("SELECT id, ovr FROM player;"):
		ovr[str(row["id"])] = int(row["ovr"])
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	var checked := 0
	for row in PLDatabase.rows("SELECT id, ovr FROM player;"):
		var id := str(row["id"])
		if not ovr.has(id):
			continue
		assert_eq(int(row["ovr"]), int(ovr[id]), "%s's card moved with age" % id)
		checked += 1
	assert_gt(checked, 1000, "the rollover barely kept a squad")


func test_retirement_empties_the_top_of_the_age_curve() -> void:
	var season = _finished("Retirement")
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	var old := PLDatabase.row("SELECT COUNT(*) AS n FROM player WHERE age >= 40;")
	assert_eq(int(old.get("n", 0)), 0, "a forty-year-old survived the rollover")
	var history := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_history WHERE season_index = 1 AND kind = 'retired';")
	assert_eq(int(history.get("n", 0)), int((result["aged"] as Dictionary).get("retired", 0)),
		"the retired players left no history")
