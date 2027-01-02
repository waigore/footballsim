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
	var result := TestRolloverFixtures.apply_cached(season)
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


func _scottish_cup_members(competition_id: String, role: String = "") -> Array:
	var sql := ("SELECT member_id FROM competition_member WHERE competition_id = ? "
		+ "AND member_kind = 'club'")
	var bindings: Array = [competition_id]
	if role != "":
		sql += " AND role = ?"
		bindings.append(role)
	var out: Array = []
	for row in PLDatabase.rows(sql + " ORDER BY member_id;", bindings):
		out.append(str(row["member_id"]))
	return out


func _scottish_tier_mix(competition_id: String, role: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT cl.competition_id AS comp, COUNT(*) AS n FROM competition_member m "
			+ "JOIN club cl ON cl.id = m.member_id WHERE m.competition_id = ? AND m.role = ? "
			+ "AND m.member_kind = 'club' GROUP BY 1;", [competition_id, role]):
		out[str(row["comp"])] = int(row["n"])
	return out


func _assert_scottish_cup_field(label: String) -> void:
	var scup := _scottish_cup_members("SCUP")
	var slc := _scottish_cup_members("SLC")
	assert_eq(scup.size(), 52, "%s: the Scottish Cup lost its field" % label)
	assert_eq(slc.size(), 27, "%s: the League Cup lost its field" % label)
	var seen := {}
	for club_id in scup:
		assert_false(seen.has(club_id), "%s: %s enters the Scottish Cup twice" % [label, club_id])
		seen[club_id] = true
	seen = {}
	for club_id in slc:
		assert_false(seen.has(club_id), "%s: %s enters the League Cup twice" % [label, club_id])
		seen[club_id] = true
	assert_eq(_scottish_cup_members("SCUP", "R1").size(), 40,
		"%s: the Scottish Cup R1 is not 40" % label)
	assert_eq(_scottish_cup_members("SCUP", "R32").size(), 12,
		"%s: the Scottish Cup R32 is not 12" % label)
	assert_eq(_scottish_cup_members("SLC", "R1").size(), 22,
		"%s: the League Cup R1 is not 22" % label)
	assert_eq(_scottish_cup_members("SLC", "R16").size(), 5,
		"%s: the League Cup byes are not 5" % label)
	assert_eq(_scottish_tier_mix("SCUP", "R1"), {"SCH": 10, "SL1": 10, "SL2": 10, "SCUP": 10},
		"%s: the Scottish Cup R1 is not the four agreed tiers" % label)
	assert_eq(_scottish_tier_mix("SLC", "R1"), {"SCH": 10, "SL1": 5, "SPL": 7},
		"%s: the League Cup R1 is not the agreed real-club mix" % label)


func _assert_scottish_season(season, index: int, full: Array, sizes: Dictionary,
		label: String) -> void:
	for cid in full:
		assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
			[cid]), int(sizes[str(cid)]),
			"%s: %s is not %d clubs" % [label, str(cid), int(sizes[str(cid)])])
	for cid in ["SL1", "SL2"]:
		assert_eq(_count(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ?;", [cid]),
			180, "%s: %s lost its 36-matchday calendar" % [label, str(cid)])
		var matchdays := {}
		for row in PLDatabase.rows(
				"SELECT matchday, season_index FROM league_fixture WHERE competition_id = ?;",
				[cid]):
			assert_eq(int(row["season_index"]), index,
				"%s: %s fixture belongs to another season" % [label, str(cid)])
			matchdays[int(row["matchday"])] = true
		assert_eq(matchdays.size(), 36, "%s: %s is not 36 matchdays" % [label, str(cid)])
		assert_eq(season.record.standings.table(str(cid)).size(), 10,
			"%s: %s table is not ten clubs" % [label, str(cid)])
	_assert_scottish_cup_field(label)


func test_the_scottish_four_tier_save_rolls_over_two_seasons() -> void:
	var full := ["SPL", "SCH", "SL1", "SL2"]
	var sizes := {"SPL": 12, "SCH": 10, "SL1": 10, "SL2": 10}
	var season := LeagueSeasonStateDoor.create("Scottish Full Rollover", "generated",
		"fixture_days", SEED, full, true, [], false)
	assert_not_null(season, "the Scottish four-tier rollover save was not created")
	_assert_scottish_cup_field("season one")
	TestSeasonMint.mark_finished(season)
	var first := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(first.get("ok", false)), "the four-tier rollover refused a finished season")
	assert_eq(season.save.season_index(), 1, "the save did not reach season two")
	assert_eq(season.save.status(), "in_progress", "season two did not open for business")
	_assert_scottish_season(season, 1, full, sizes, "season two")
	TestSeasonMint.mark_finished(season)
	var second := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(second.get("ok", false)), "the second Scottish rollover refused season two")
	assert_eq(season.save.season_index(), 2, "the save did not reach season three")
	assert_eq(season.save.status(), "in_progress", "season three did not open for business")
	_assert_scottish_season(season, 2, full, sizes, "season three")
	season.close()


func test_youth_nationality_maps_every_shipped_nation_and_falls_back() -> void:
	var cases := [
		[{"competition_id": "J1L", "country": "JPN"}, "Japan"],
		[{"competition_id": "KL1", "country": "KOR"}, "South Korea"],
		[{"competition_id": "ALM", "country": "AUS"}, "Australia"],
		[{"country": "NZL"}, "New Zealand"],
		[{"competition_id": "PL", "country": "ENG"}, "England"],
		[{"country": "Atlantis"}, "Default"],
	]
	for raw in cases:
		var held: Array = raw
		assert_eq(YouthIntake._nationality(held[0] as Dictionary), str(held[1]),
			"the youth nation mapping did not resolve %s" % str(held[0]))


func test_starting_overall_sits_inside_the_calibrated_band() -> void:
	assert_eq(YouthIntake.START_MIN, 40, "START_MIN")
	assert_eq(YouthIntake.START_MAX, 80, "START_MAX")
	assert_eq(YouthIntake.START_BASE_FLOOR, 41.0, "START_BASE_FLOOR")
	assert_eq(YouthIntake.START_REP_LIFT, 10.0, "START_REP_LIFT")
	assert_eq(YouthIntake.START_GRADE_LIFT, 6.0, "START_GRADE_LIFT")
	assert_eq(YouthIntake.START_SKEW_SPAN, 18.0, "START_SKEW_SPAN")
	assert_eq(YouthIntake.START_SKEW_EXP, 1.55, "START_SKEW_EXP")
	var low_band := YouthIntake.starting_band(30, 1, 1, 16)
	assert_eq(int(low_band[0]), 44, "30-rep 1+1 band min")
	assert_eq(int(low_band[1]), 62, "30-rep 1+1 band max")
	var top_band := YouthIntake.starting_band(85, 5, 5, 18)
	assert_eq(int(top_band[0]), 58, "85-rep 5+5 band min")
	assert_eq(int(top_band[1]), 76, "85-rep 5+5 band max")
	for reputation in [30, 50, 70, 85]:
		for grades in [[1, 1], [3, 3], [5, 5]]:
			var facilities := int(grades[0])
			var coaching := int(grades[1])
			for age in range(YouthIntake.START_AGE_MIN, YouthIntake.START_AGE_MAX + 1):
				var band := YouthIntake.starting_band(reputation, facilities, coaching, age)
				assert_gte(int(band[0]), YouthIntake.START_MIN, "band min below clamp")
				assert_lte(int(band[1]), YouthIntake.START_MAX, "band max above clamp")
				for seed_value in range(1, 41):
					for n in range(4):
						var player_id := "Y0-TEST-%02d" % n
						var ovr := YouthIntake.starting_ovr(seed_value, player_id, n, reputation,
							facilities, coaching, age)
						assert_gte(ovr, int(band[0]),
							"seed %d %d-rep %d+%d age %d fell below band" % [seed_value, reputation,
							facilities, coaching, age])
						assert_lte(ovr, int(band[1]),
							"seed %d %d-rep %d+%d age %d rose above band" % [seed_value, reputation,
							facilities, coaching, age])
	assert_gt(int(YouthIntake.starting_band(60, 5, 5, 17)[0]),
		int(YouthIntake.starting_band(60, 1, 1, 17)[0]), "academy grades should lift the band")
	assert_gt(int(YouthIntake.starting_band(90, 3, 3, 17)[0]),
		int(YouthIntake.starting_band(30, 3, 3, 17)[0]), "reputation should lift the band")


func test_intake_attributes_hit_the_rolled_overall_without_overshoot() -> void:
	for role in YouthIntake.ROLES:
		for target in range(YouthIntake.START_MIN, YouthIntake.START_MAX + 1):
			var attrs := YouthIntake._attributes(target, str(role))
			var card := FCRatings.card(attrs["subs"], str(role), 1)
			assert_eq(int(card["ovr"]), target,
				"%s at %d synthesized to %d" % [str(role), target, int(card["ovr"])])
			var faces := FCRatings.face_stats(attrs["subs"])
			assert_eq(int(attrs["pac"]), int(faces["pace"]), "face pace must derive from subs")
			var gk := FCRatings.keeper_stats(attrs["subs"])
			assert_eq(int((attrs["gk"] as Array)[0]), int(gk["div"]), "gk div must derive from subs")


func test_a_new_save_seeds_academy_grades_before_the_first_intake() -> void:
	var season := _fresh("Youth Academy Order")
	assert_not_null(season, "the fresh season was not created")
	var seed := int(str(season.save.meta.get("seed", "0")))
	for club_id in _clubs():
		var grades := PLDatabase.row(
			"SELECT facilities, coaching FROM club_academy WHERE club_id = ?;", [club_id])
		assert_false(grades.is_empty(), "%s has no academy grade before youth" % club_id)
		var facilities := int(grades.get("facilities", 0))
		var coaching := int(grades.get("coaching", 0))
		assert_true(facilities >= 1 and facilities <= 5, "%s facilities out of range" % club_id)
		assert_true(coaching >= 1 and coaching <= 5, "%s coaching out of range" % club_id)
		var reputation := int(PLDatabase.row(
			"SELECT reputation FROM club_finance WHERE club_id = ?;", [club_id]).get("reputation", 0))
		var youth := _youth(club_id)
		assert_gt(youth.size(), 0, "%s has no Season-0 youth" % club_id)
		for row in youth:
			var player: Dictionary = row
			var pid := str(player["id"])
			var slot := int(pid.get_slice("-", pid.get_slice_count("-") - 1)) - 1
			var salt := int(str(season.save.meta.get("season_index", "0"))) * 101 + slot
			var expected := YouthIntake.starting_ovr(seed, pid, salt, reputation, facilities,
				coaching, int(player["age"]))
			assert_eq(int(player["ovr"]), expected, "%s started outside its calibrated band" % pid)
			var subs: Variant = JSON.parse_string(str(player["subs"]))
			assert_true(subs is Dictionary, "%s subs unreadable" % pid)
			var card := FCRatings.card(subs, str(player["role"]), 1)
			assert_eq(int(card["ovr"]), int(player["ovr"]), "%s card drifted from subs" % pid)
			var dev := PLDatabase.row(
				"SELECT base_ovr, potential FROM player_development WHERE player_id = ?;", [pid])
			assert_false(dev.is_empty(), "%s has no development row" % pid)
			assert_eq(int(dev["base_ovr"]), int(player["ovr"]), "%s base_ovr differs" % pid)
			assert_eq(int(dev["potential"]), DevelopmentSeed.youth_potential(int(player["ovr"]),
				facilities, coaching, seed, pid, str(player["nationality"])),
				"%s potential curve differs" % pid)


func test_a_reseeded_academy_keeps_existing_grades() -> void:
	var season := _fresh("Youth Grade Keep")
	assert_not_null(season, "the fresh season was not created")
	var club_id := str(_clubs()[0])
	assert_true(PLDatabase.execute(
		"UPDATE club_academy SET facilities = 5, coaching = 1 WHERE club_id = ?;", [club_id]),
		"the planted grade could not be written")
	var result := DevelopmentBootstrap.ensure_academy(season.save)
	assert_true(bool(result.get("ok", false)), "the academy reseed failed")
	var kept := PLDatabase.row(
		"SELECT facilities, coaching FROM club_academy WHERE club_id = ?;", [club_id])
	assert_eq(int(kept.get("facilities", 0)), 5, "facilities were overwritten on reseed")
	assert_eq(int(kept.get("coaching", 0)), 1, "coaching was overwritten on reseed")
