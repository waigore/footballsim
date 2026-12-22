extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_youth_451")
var CACHE_DIR := TestScratch.dir("cache_youth_451")
const SEED := 7451
const DATE := "2026-08-20"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonStateDoor.create("_youth_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the youth pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	open_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String, seed_value: int = SEED) -> LeagueSeasonStateDoor:
	if seed_value != SEED:
		var season := LeagueSeasonStateDoor.create(name, "generated", "fixture_days", seed_value,
			["PL"], false)
		assert_not_null(season, "%s was not created" % name)
		opened.append(season)
		return season
	assert_true(open_ready, "the youth pristine was never minted")
	var restored := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(restored, "%s was not restored" % name)
	opened.append(restored)
	return restored


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _clubs() -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
		out.append(str(row["id"]))
	return out


func _youth(club_id: String, season_index: int = 0) -> Array:
	return PLDatabase.rows("SELECT * FROM player WHERE club_id = ? AND id LIKE ? ORDER BY id;",
		[club_id, "Y%d-%%" % season_index])


func test_a_new_save_boots_with_two_to_eight_academy_youth_per_club() -> void:
	var season := _fresh("Youth Intake")
	assert_not_null(season, "the save was not restored")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE stub = 0 AND competition_id = 'PL';"),
		20, "the probe club count drifted")
	for club_id in _clubs():
		var made := _youth(club_id).size()
		assert_between(made, 2, 8, "%s gained %d youth" % [club_id, made])
		assert_eq(_count("SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND roster = 'academy';",
			[club_id]), made, "%s holds a youth outside the academy" % club_id)


func test_every_youth_is_academy_staged_without_a_contract_or_registration() -> void:
	var season := _fresh("Youth Shape")
	assert_not_null(season, "the save was not restored")
	var rows := PLDatabase.rows("SELECT * FROM player WHERE id LIKE 'Y0-%' ORDER BY id;")
	assert_gt(rows.size(), 0, "the intake wrote no player")
	for row in rows:
		var id := str(row["id"])
		assert_between(int(row["age"]), 16, 18, "%s is %d" % [id, int(row["age"])])
		assert_eq(str(row.get("roster", "")), "academy", "%s is not on the academy roster" % id)
		assert_eq(str(row.get("squad", "")), "academy", "%s is not in the academy squad" % id)
		assert_eq(int(row.get("number", -1)), 0, "%s claimed a senior shirt" % id)
		assert_eq(str(row.get("homegrown_club_id", "")), str(row["club_id"]),
			"%s is not homegrown at his club" % id)
		assert_true(MarketContracts.active_of_player(id).is_empty(),
			"%s holds a senior contract" % id)
		assert_eq(_count("SELECT COUNT(*) AS n FROM player_registration WHERE player_id = ?;",
			[id]), 0, "%s holds a senior registration" % id)
		var development := PLDatabase.row(
			"SELECT potential, peak_age FROM player_development WHERE player_id = ?;", [id])
		assert_false(development.is_empty(), "%s has no development row" % id)
		assert_gte(int(development.get("potential", 0)), int(row["ovr"]),
			"%s potential sits below his overall" % id)
		assert_false(PLDatabase.row(
			"SELECT month_key FROM player_development_history WHERE player_id = ?;",
			[id]).is_empty(), "%s has no development history" % id)


func test_youth_never_take_a_senior_list_slot() -> void:
	var season := _fresh("Youth Slots")
	assert_not_null(season, "the save was not restored")
	for club_id in _clubs():
		assert_eq(MarketLists.slots_used(club_id),
			_count("SELECT COUNT(*) AS n FROM player_registration r "
				+ "WHERE r.club_id = ? AND r.state <> 'closed' AND r.state <> 'unlisted' "
				+ "AND r.u21_exempt = 0;", [club_id]),
			"%s read a slot that is not his own" % club_id)
		assert_lte(MarketLists.slots_used(club_id), MarketLists.SLOTS,
			"%s passed the list ceiling" % club_id)


func test_a_fixed_seed_produces_the_same_names() -> void:
	var one := _fresh("Youth Names One")
	var first: Array = []
	for row in PLDatabase.rows("SELECT name FROM player WHERE id LIKE 'Y0-%' ORDER BY id LIMIT 40;"):
		first.append(str(row["name"]))
	var two := _fresh("Youth Names Two")
	var second: Array = []
	for row in PLDatabase.rows("SELECT name FROM player WHERE id LIKE 'Y0-%' ORDER BY id LIMIT 40;"):
		second.append(str(row["name"]))
	assert_eq(first.size(), 40, "the probe found too few youth")
	assert_eq(second, first, "the same seed produced different names")


func test_promotion_makes_an_academy_youth_senior_once() -> void:
	var season := _fresh("Youth Promote")
	assert_not_null(season, "the save was not restored")
	var row := PLDatabase.row(
		"SELECT id, club_id FROM player WHERE id LIKE 'Y0-%' ORDER BY id LIMIT 1;")
	var player_id := str(row["id"])
	var club_id := str(row["club_id"])
	assert_false(bool(AcademyPromotion.can_promote(player_id, "god", DATE).get("ok", false)),
		"a sixteen-year-old was promotable")
	PLDatabase.execute("UPDATE player SET age = 17, date_of_birth = '' WHERE id = ?;", [player_id])
	var before := MarketLists.slots_used(club_id)
	var done := AcademyPromotion.promote(player_id, DATE, "god")
	assert_true(bool(done.get("ok", false)), "the promotion refused: %s"
		% str(done.get("detail", "")))
	assert_eq(PlayerRoster.of(player_id), "senior", "the roster did not flip")
	var contract := MarketContracts.active_of_player(player_id)
	assert_false(contract.is_empty(), "the promoted player holds no contract")
	assert_eq(str(contract.get("club_id", "")), club_id, "the contract names another club")
	var registration := MarketRegistration.row(player_id,
		str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
			[club_id]).get("competition_id", "")))
	assert_false(registration.is_empty(), "the promoted player is unregistered")
	assert_eq(int(registration.get("u21_exempt", 0)), 1, "a U21 promotion used a slot")
	assert_eq(MarketLists.slots_used(club_id), before, "a U21 promotion moved the slot count")
	assert_eq(str(PLDatabase.row("SELECT homegrown_club_id FROM player WHERE id = ?;",
		[player_id]).get("homegrown_club_id", "")), club_id,
		"the promotion dropped homegrown provenance")
	var again := AcademyPromotion.promote(player_id, DATE, "god")
	assert_false(bool(again.get("ok", true)), "a senior was promoted twice")
	assert_eq(str(again.get("code", "")), AcademyPromotion.NOT_ACADEMY,
		"the re-promotion refused with the wrong code")


func test_an_academy_player_is_refused_a_market_deal() -> void:
	var season := _fresh("Youth Market")
	assert_not_null(season, "the save was not restored")
	var from: String = str(_clubs()[0])
	var to: String = str(_clubs()[1])
	var candidates: Array = []
	for row in _youth(from):
		if str(row.get("roster", "")) == "academy":
			candidates.append(row)
	assert_gt(candidates.size(), 0, "the probe club has no academy youth")
	var player_id := str((candidates[0] as Dictionary)["id"])
	var terms := {"fee": 100_000, "wage": 1_000, "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var deal := MarketDeals.propose(season.save, from, to, player_id, terms, DATE)
	var agreed := MarketDeals.agree(str(deal.get("deal", "")), DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.ACADEMY,
		"an academy player was not refused: %s" % str(agreed.get("reason", "")))
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player_id]).get("club_id", "")), from, "an academy player moved")


func test_retirement_certainly_takes_a_forty_year_old_and_frees_his_records() -> void:
	assert_eq(SeasonAgeing.chance(40), 1.0, "a forty-year-old can stay on")
	var season := _fresh("Youth Retirement")
	var row := PLDatabase.row("SELECT id, club_id FROM player WHERE id LIKE 'Y0-%' ORDER BY id LIMIT 1;")
	var player_id := str(row["id"])
	PLDatabase.execute("UPDATE player SET age = 40, date_of_birth = '' WHERE id = ?;", [player_id])
	var retired := SeasonAgeing.retire(season, 1, DATE)
	assert_gte(retired, 1, "the intake's forty-year-old survived")
	assert_true(PLDatabase.row("SELECT id FROM player WHERE id = ?;", [player_id]).is_empty(),
		"the retired player left his row")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_contract WHERE player_id = ?;", [player_id]),
		0, "the retired player left a contract")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_registration WHERE player_id = ?;",
		[player_id]), 0, "the retired player left a registration")


func test_the_rollover_runs_intake_after_the_review() -> void:
	var season := _fresh("Youth Rollover")
	for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture;"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(row["id"])])
	season.record.standings.recompute()
	season.save.set_status("complete")
	season.save.reload()
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused")
	var youth: Dictionary = result.get("youth", {})
	assert_true(bool(youth.get("ok", false)), "the rollover skipped intake")
	assert_gt(int(youth.get("players", 0)), 0, "the rollover wrote no youth")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player WHERE id LIKE 'Y1-%';"),
		int(youth.get("players", 0)), "the rollover intake is not in the table")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player WHERE id LIKE 'Y1-%' "
		+ "AND roster = 'academy';"), int(youth.get("players", 0)),
		"the rollover intake did not land in the academy")


func test_the_isolated_youth_run_repeats_its_names() -> void:
	var script: Script = load("res://tools/market_sim/youth.gd")
	var first: Dictionary = script.run({"seasons": "1", "clubs": "20", "seed": "7051"})
	assert_true(bool(first.get("ok", false)), "the isolated youth run refused")
	assert_eq(int(first.get("over_40", -1)), 0, "a forty-year-old survived the isolated run")
	var log: Array = first.get("log", [])
	assert_eq(log.size(), 1, "the isolated run did not cover one season")
	for entry in log:
		assert_between(int((entry as Dictionary).get("intake_players", 0)), 40, 160,
			"a season's intake is off its band")
	var second: Dictionary = script.run({"seasons": "1", "clubs": "20", "seed": "7051"})
	assert_true(bool(second.get("ok", false)), "the repeated youth run refused")
	assert_eq(JSON.stringify(second.get("names", [])), JSON.stringify(first.get("names", [])),
		"a repeated isolated run changed its names")


func test_a_scoped_intake_skips_clubs_outside_its_competitions() -> void:
	var season := _fresh("Youth Scope")
	var result := YouthIntake.apply(season.save, 2, DATE, ["NONE"])
	assert_true(bool(result.get("ok", false)), "the scoped intake refused")
	assert_eq(int(result.get("clubs", -1)), 0, "a foreign scope signed a club intake")
	assert_eq(int(result.get("players", -1)), 0, "a foreign scope wrote a youth player")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player WHERE id LIKE 'Y2-%';"), 0,
		"a foreign scope left rows in the player table")
	var home := YouthIntake.apply(season.save, 2, DATE, ["PL"])
	assert_true(bool(home.get("ok", false)), "the home scope refused")
	assert_gt(int(home.get("players", 0)), 0, "the home scope wrote no youth")
	assert_eq(int(home.get("players", 0)),
		_count("SELECT COUNT(*) AS n FROM player WHERE id LIKE 'Y2-%';"),
		"the home scope count did not match the player table")


func test_the_list_helpers_read_slots_homegrown_and_exemption() -> void:
	var season := _fresh("Youth List Helpers")
	var club := str(PLDatabase.row(
		"SELECT club_id FROM player WHERE id LIKE 'Y0-%' ORDER BY id LIMIT 1;").get("club_id", ""))
	var competition := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club]).get("competition_id", ""))
	assert_ne(club, "", "the probe found no youth club")
	var reading := MarketLists.list_reading(club, competition)
	assert_eq(int(reading["slots"]), MarketLists.SLOTS, "the reading lost its ceiling")
	assert_gte(int(reading["used"]), 0, "the reading lost its used count")
	assert_gte(int(reading["homegrown"]), 1, "a youth club read no homegrown player")
	assert_eq(MarketLists.slots_used("", competition), 0, "an empty club used a slot")
	assert_eq(MarketLists.homegrown(""), 0, "an empty club held a homegrown player")
	assert_false(bool(MarketLists.registrable("", club, competition).get("ok", true)),
		"an empty player was registrable")
	var youth := str(PLDatabase.row(
		"SELECT id FROM player WHERE id LIKE 'Y0-%' ORDER BY id LIMIT 1;").get("id", ""))
	var adult := str(PLDatabase.row(
		"SELECT id FROM player WHERE age >= 21 AND roster = 'senior' ORDER BY id LIMIT 1;").get("id", ""))
	assert_true(MarketLists.player_exempt(youth), "a youth consumed a slot")
	assert_false(MarketLists.player_exempt(adult), "an adult was exempt")
	assert_false(MarketLists.player_exempt(""), "an empty player was exempt")
