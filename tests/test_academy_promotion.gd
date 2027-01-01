extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_academy_1358")
var CACHE_DIR := TestScratch.dir("cache_academy_1358")
const SEED := 8358
const DATE := "2026-08-20"
const LATER := "2027-08-20"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonCore.create("_academy_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the academy pristine was not created")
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


func _fresh(name: String) -> LeagueSeasonCore:
	assert_true(open_ready, "the academy pristine was never minted")
	var restored := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(restored, "%s was not restored" % name)
	opened.append(restored)
	return restored


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT club_id FROM player WHERE roster = 'academy' ORDER BY club_id, id LIMIT 1;")
		.get("club_id", ""))


func _academy(club_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY id;", [club_id])


func _promote_ready(club_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY id LIMIT 1;",
		[club_id])
	var player_id := str(row.get("id", ""))
	if player_id != "":
		PLDatabase.execute(
			"UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;", [player_id])
	return player_id


func _academy_ids(club_id: String) -> Array:
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY id;",
			[club_id]):
		ids.append(str(row.get("id", "")))
	return ids


func _park_youth(club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE player SET age = 16, date_of_birth = '' "
		+ "WHERE club_id = ? AND roster = 'academy';", [club_id])


func _home(club_id: String, plan: Dictionary, ovr: int) -> void:
	_park_youth(club_id)
	PLDatabase.execute(
		"UPDATE player SET roster = 'academy', squad = 'academy', age = 16, "
		+ "date_of_birth = '', number = 0 WHERE club_id = ? AND roster = 'senior';",
		[club_id])
	var pos_of := {"GK": "GK", "DEF": "CB", "MID": "CDM", "ATT": "ST"}
	var used := 0
	for group in plan.keys():
		for _index in range(int(plan.get(group, 0))):
			var row := PLDatabase.row(
				"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' "
				+ "AND age = 16 ORDER BY id LIMIT 1;", [club_id])
			var player_id := str(row.get("id", ""))
			if player_id == "":
				return
			PLDatabase.execute(
				"UPDATE player SET roster = 'senior', squad = 'bench', age = 28, "
				+ "date_of_birth = '', number = ?, pos = ?, ovr = ? WHERE id = ?;",
				[71 + used, str(pos_of.get(group, "CM")), ovr, player_id])
			used += 1


func _tune(player_id: String, age: int, ovr: int, pos: String) -> void:
	PLDatabase.execute(
		"UPDATE player SET age = ?, ovr = ?, pos = ?, date_of_birth = '' WHERE id = ?;",
		[age, ovr, pos, player_id])


func _open_slots(club_id: String, competition: String, target: int = 10) -> void:
	while MarketLists.slots_used(club_id, competition) > target:
		var used := MarketLists.slots_used(club_id, competition)
		PLDatabase.execute(
			"UPDATE player_registration SET state = 'closed' WHERE club_id = ? "
			+ "AND player_id = (SELECT player_id FROM player_registration WHERE club_id = ? "
			+ "AND state <> 'closed' LIMIT 1);", [club_id, club_id])
		if MarketLists.slots_used(club_id, competition) >= used:
			return


func _club_records(result: Dictionary, club_id: String) -> Array:
	var found: Array = []
	for raw in result.get("records", []):
		if str((raw as Dictionary).get("club_id", "")) == club_id:
			found.append(raw)
	return found


func _ai_record(player_id: String, group: String, depth: int, senior: int) -> Dictionary:
	return {
		"player_id": player_id, "club_id": "C-1", "age": 19, "ovr": 72, "pos": "CM",
		"group": group, "median": 70, "senior_count_before": senior,
		"group_depth_before": depth, "reason": "merit",
	}


func _breach_ids(report: Dictionary) -> Array:
	var ids: Array = []
	for row in report.get("breaches", []):
		ids.append(str((row as Dictionary).get("id", "")))
	return ids


func test_the_roster_column_reads_the_whole_tree() -> void:
	var season := _fresh("Academy Schema")
	assert_true(PlayerRoster.available(), "the save lost the roster column")
	var academy := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE roster = 'academy';").get("n", 0))
	assert_gt(academy, 0, "no club opens with academy youth")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE roster NOT IN ('senior', 'academy');")
		.get("n", 0)), 0, "a player carries an unknown roster")
	assert_eq(PlayerRoster.of(_promote_ready_id(season)), PlayerRoster.SENIOR,
		"a renamed roster read as academy")
	assert_eq(PlayerRoster.of(_academy(_club())[0]["id"]), PlayerRoster.ACADEMY,
		"an academy player read as senior")


func _promote_ready_id(_season: LeagueSeasonCore) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE roster = 'senior' ORDER BY id LIMIT 1;").get("id", ""))


func test_the_senior_squad_never_contains_an_academy_player() -> void:
	var season := _fresh("Academy Isolation")
	var club := _club()
	var seniors := PLRepositoryPlayers.shared().squad(club)
	assert_gt(seniors.size(), 0, "the probe club has no senior players")
	for p in seniors:
		assert_ne(str(p.get("roster", "")), "academy",
			"an academy player leaked into the senior squad")
	var academy := PLRepositoryPlayers.shared().academy(club)
	assert_gt(academy.size(), 0, "the academy door read nobody")
	for p in academy:
		assert_eq(str(p.get("roster", "")), "academy", "the academy door read a senior")
		assert_false(PLRepositoryPlayers.shared().squad(club).any(
			func(row): return str(row.get("id", "")) == str(p.get("id", ""))),
			"an academy player is also on the senior squad")


func test_an_academy_player_is_ineligible_for_the_xi() -> void:
	var season := _fresh("Academy Lineup")
	var club := _club()
	var youth := str(_academy(club)[0]["id"])
	PLDatabase.execute("UPDATE player SET squad = 'bench' WHERE id = ?;", [youth])
	var ineligible := LineupEligibility.ineligible(club, "PL")
	assert_true(ineligible.has(youth), "an academy player was eligible for the XI")
	var picked: Array = []
	for row in LineupPick.pick(PLRepositoryPlayers.shared().team(club), "PL"):
		picked.append(str((row as Dictionary).get("id", "")))
	assert_false(picked.has(youth), "the XI drafted an academy player")
	LineupSelection.write(club, "4-3-3", LineupPick.pick(
		PLRepositoryPlayers.shared().team(club), "PL"))
	assert_eq(str(PLDatabase.row("SELECT squad FROM player WHERE id = ?;",
		[youth]).get("squad", "")), "bench", "the XI write touched an academy player")


func test_the_market_shortlist_and_free_agents_skip_the_academy() -> void:
	var season := _fresh("Academy Market")
	var academy := {}
	for row in PLDatabase.rows("SELECT id FROM player WHERE roster = 'academy';"):
		academy[str(row["id"])] = true
	for entry in MarketShortlist.index(season.save):
		assert_false(academy.has(str((entry as Dictionary).get("id", ""))),
			"the shortlist holds an academy player")
	for row in MarketContracts.free_agents(400):
		assert_false(academy.has(str((row as Dictionary).get("id", ""))),
			"the free-agent pool holds an academy player")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p WHERE p.roster = 'academy' "
		+ "AND NOT EXISTS (SELECT 1 FROM player_contract c WHERE c.player_id = p.id "
		+ "AND c.status = 'active');").get("n", 0)),
		int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player WHERE roster = 'academy';").get("n", 0)),
		"the probe found an academy player with a contract")


func test_a_promotion_flips_membership_atomically() -> void:
	var season := _fresh("Academy Promote")
	var club := _club()
	var player_id := _promote_ready(club)
	var before_number := int(PLDatabase.row(
		"SELECT number FROM player WHERE id = ?;", [player_id]).get("number", -1))
	assert_eq(before_number, 0, "an academy player already holds a senior shirt")
	var done := AcademyPromotion.promote(player_id, DATE, "god")
	assert_true(bool(done.get("ok", false)), "the god promotion refused: %s"
		% str(done.get("detail", "")))
	var player := PLDatabase.row("SELECT * FROM player WHERE id = ?;", [player_id])
	assert_eq(str(player.get("roster", "")), "senior", "the roster did not flip")
	assert_eq(str(player.get("squad", "")), "bench", "the promoted player is not on the bench")
	assert_between(int(player.get("number", 0)), 1, 99, "the promotion claimed no shirt")
	var contract := MarketContracts.active_of_player(player_id)
	assert_false(contract.is_empty(), "the promotion wrote no contract")
	assert_eq(int(contract.get("wage", 0)) > 0, true, "the contract carries no wage")
	assert_false(MarketRegistration.row(player_id,
		PLRepository.competition_of(club)).is_empty(),
		"the promotion wrote no registration")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE kind = 'promoted' AND player_id = ?;",
		[player_id]).get("n", 0)), 1, "the promotion wrote no news line")


func test_a_second_promotion_refuses_cleanly() -> void:
	var season := _fresh("Academy Twice")
	var club := _club()
	var player_id := _promote_ready(club)
	assert_true(bool(AcademyPromotion.promote(player_id, DATE, "god").get("ok", false)),
		"the first promotion refused")
	var again := AcademyPromotion.promote(player_id, DATE, "god")
	assert_false(bool(again.get("ok", true)), "a senior was promoted twice")
	assert_eq(str(again.get("code", "")), AcademyPromotion.NOT_ACADEMY,
		"the second promotion lost its code")
	var missing := AcademyPromotion.can_promote("", "god", DATE)
	assert_eq(str(missing.get("code", "")), AcademyPromotion.NO_PLAYER,
		"an empty player did not refuse")


func test_the_age_gate_separates_ai_and_god() -> void:
	var season := _fresh("Academy Age")
	var club := _club()
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY id LIMIT 1;",
		[club])
	var player_id := str(row.get("id", ""))
	PLDatabase.execute("UPDATE player SET age = 16, date_of_birth = '' WHERE id = ?;",
		[player_id])
	assert_eq(str(AcademyPromotion.can_promote(player_id, "ai", DATE).get("code", "")),
		AcademyPromotion.TOO_YOUNG, "the AI promoted a sixteen-year-old")
	assert_true(bool(AcademyPromotion.can_promote(player_id, "god", DATE).get("ok", false)),
		"god refused a sixteen-year-old")
	PLDatabase.execute("UPDATE player SET age = 17, date_of_birth = '' WHERE id = ?;",
		[player_id])
	assert_true(bool(AcademyPromotion.can_promote(player_id, "ai", DATE).get("ok", false)),
		"the AI refused a seventeen-year-old")
	assert_true(bool(AcademyPromotion.can_promote(player_id, "god", DATE).get("ok", false)),
		"god refused a seventeen-year-old")


func test_a_full_list_refuses_an_over_21_promotion() -> void:
	var season := _fresh("Academy List Full")
	var club := _club()
	var competition := PLRepository.competition_of(club)
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY id LIMIT 1;",
		[club])
	var player_id := str(row.get("id", ""))
	PLDatabase.execute("UPDATE player SET age = 22, date_of_birth = '' WHERE id = ?;",
		[player_id])
	while MarketLists.slots_used(club, competition) < MarketLists.SLOTS:
		var rider := str(PLDatabase.row(
			"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' "
			+ "AND p.age >= 22 AND p.roster = 'senior' AND p.id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = ?) "
			+ "ORDER BY p.id LIMIT 1;", [club, competition]).get("id", ""))
		if rider == "":
			break
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
			+ "kind, state, reason, deal_id, season_index, u21_exempt) "
			+ "VALUES (?, ?, ?, 'permanent', 'registered', '', '', 0, 0);",
			[rider, competition, club])
	assert_eq(MarketLists.slots_used(club, competition), MarketLists.SLOTS,
		"the probe could not fill the list")
	var verdict := AcademyPromotion.can_promote(player_id, "god", DATE)
	assert_false(bool(verdict.get("ok", true)), "a full list accepted an over-21 promotion")
	assert_eq(str(verdict.get("code", "")), AcademyPromotion.LIST_FULL,
		"the list refusal lost its code")


func test_the_month_tick_promotes_merit_and_caps_at_two() -> void:
	var season := _fresh("Academy Ai Month")
	var club := _club()
	_home(club, {"GK": 2, "DEF": 5, "MID": 5, "ATT": 4}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 3, "the probe club needs three academy players")
	for index in range(3):
		_tune(str(ids[index]), 18, 72, "CDM")
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	var records := _club_records(promoted, club)
	assert_eq(records.size(), AcademyPromotion.AI_MONTH_CAP,
		"the AI month did not stop at the per-club cap")
	for record in records:
		assert_eq(str((record as Dictionary).get("reason", "")), "merit",
			"a merit-ready prospect was not promoted on merit")
	assert_true(bool(DevelopmentConstraints.scan("promote", {
		"records": promoted.get("records", []),
		"trigger": "monthly",
		"cap": AcademyPromotion.AI_MONTH_CAP,
	}).get("ok", false)), "the real monthly promotion records tripped the oracle")


func test_a_mixed_group_multi_promotion_passes_the_oracle() -> void:
	var season := _fresh("Academy Mixed Groups")
	var club := _club()
	_home(club, {"GK": 2, "DEF": 5, "MID": 5, "ATT": 4}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 2, "the probe club needs two academy players")
	_tune(str(ids[0]), 18, 70, "CB")
	_tune(str(ids[1]), 18, 70, "ST")
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	var records := _club_records(promoted, club)
	assert_eq(records.size(), 2, "the mixed-group club did not promote both prospects")
	var groups := {}
	for record in records:
		groups[str((record as Dictionary).get("group", ""))] = true
	assert_true(groups.has("DEF") and groups.has("ATT"),
		"the probe did not promote across two position groups: %s" % str(groups))
	assert_true(bool(DevelopmentConstraints.scan("promote", {
		"records": promoted.get("records", []),
		"trigger": "monthly",
		"cap": AcademyPromotion.AI_MONTH_CAP,
	}).get("ok", false)), "mixed-group promotion records tripped the oracle")


func test_the_promote_scan_tracks_running_counts_per_club_and_group() -> void:
	var records: Array = [
		_ai_record("P-def-1", "DEF", 5, 16),
		_ai_record("P-att-1", "ATT", 4, 17),
		_ai_record("P-def-2", "DEF", 6, 18),
	]
	var clean := DevelopmentConstraints.scan("promote", {
		"records": records, "trigger": "rollover", "cap": -1,
	})
	assert_true(bool(clean.get("ok", false)),
		"a mixed-group rollover batch tripped the oracle: %s"
		% JSON.stringify(clean.get("breaches", [])))
	(records[2] as Dictionary)["group_depth_before"] = 5
	var stale := DevelopmentConstraints.scan("promote", {
		"records": records, "trigger": "rollover", "cap": -1,
	})
	assert_false(bool(stale.get("ok", false)),
		"a repeated group depth was not reported stale")
	assert_true(_breach_ids(stale).has("C-DEV-11"),
		"the stale batch did not report C-DEV-11: %s" % str(_breach_ids(stale)))


func test_seventeen_needs_the_senior_median() -> void:
	var season := _fresh("Academy Merit Seventeen")
	var club := _club()
	_home(club, {"GK": 2, "DEF": 5, "MID": 5, "ATT": 4}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 2, "the probe club needs two academy players")
	_tune(str(ids[0]), 17, 70, "CDM")
	_tune(str(ids[1]), 17, 69, "CDM")
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	assert_eq(PlayerRoster.of(str(ids[0])), PlayerRoster.SENIOR,
		"a seventeen-year-old at the senior median was not promoted")
	assert_eq(PlayerRoster.of(str(ids[1])), PlayerRoster.ACADEMY,
		"a seventeen-year-old one below the senior median was promoted")


func test_eighteen_needs_two_below_the_senior_median() -> void:
	var season := _fresh("Academy Merit Eighteen")
	var club := _club()
	_home(club, {"GK": 2, "DEF": 5, "MID": 5, "ATT": 4}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 2, "the probe club needs two academy players")
	_tune(str(ids[0]), 18, 68, "CDM")
	_tune(str(ids[1]), 18, 67, "CDM")
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	assert_eq(PlayerRoster.of(str(ids[0])), PlayerRoster.SENIOR,
		"an eighteen-year-old two below the senior median was not promoted")
	assert_eq(PlayerRoster.of(str(ids[1])), PlayerRoster.ACADEMY,
		"an eighteen-year-old three below the senior median was promoted")


func test_a_healthy_eighteen_man_squad_promotes_nobody() -> void:
	var season := _fresh("Academy Healthy Eighteen")
	var club := _club()
	_home(club, {"GK": 2, "DEF": 6, "MID": 5, "ATT": 5}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 2, "the probe club needs academy players")
	for index in range(ids.size()):
		_tune(str(ids[index]), 17 if index % 2 == 0 else 19, 66, "CDM")
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	var records := _club_records(promoted, club)
	assert_eq(records.size(), 0,
		"a healthy eighteen-man squad promoted on the old gap: %s" % str(records))


func test_a_one_player_shortage_promotes_only_one_cover() -> void:
	var season := _fresh("Academy One Cover")
	var club := _club()
	_home(club, {"GK": 2, "DEF": 5, "MID": 4, "ATT": 4}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 2, "the probe club needs two academy players")
	_tune(str(ids[0]), 19, 66, "CDM")
	_tune(str(ids[1]), 19, 66, "CDM")
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	var records := _club_records(promoted, club)
	assert_eq(records.size(), 1, "a single shortage cover cleared two players")
	var record: Dictionary = records[0]
	assert_eq(int(record.get("senior_count_before", 0)), 15,
		"the record did not capture the fifteen-man squad")
	assert_eq(int(record.get("group_depth_before", 0)), 4,
		"the record did not capture the four-man midfield")
	assert_eq(str(record.get("reason", "")), "need", "the cover did not read as a shortage")
	var left := 0
	for player_id in ids:
		if PlayerRoster.of(str(player_id)) == PlayerRoster.ACADEMY:
			left += 1
	assert_eq(left, ids.size() - 1, "more than one player left the academy")


func test_a_position_group_floor_promotes_its_group_only() -> void:
	var pos_of := {"GK": "GK", "DEF": "CB", "MID": "CDM", "ATT": "ST"}
	for group in ["GK", "DEF", "MID", "ATT"]:
		var season := _fresh("Academy Floor " + group)
		var club := _club()
		var plan := {"GK": 2, "DEF": 5, "MID": 4, "ATT": 3}
		plan[group] = int(plan[group]) - 1
		var filler := "MID" if group != "MID" else "DEF"
		plan[filler] = int(plan[filler]) + 3
		_home(club, plan, 70)
		var ids := _academy_ids(club)
		assert_gte(ids.size(), 2, "the probe club needs two academy players")
		var other := "ST" if group != "ATT" else "CB"
		_tune(str(ids[0]), 19, 66, str(pos_of.get(group, "CDM")))
		_tune(str(ids[1]), 19, 66, other)
		var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
		assert_true(bool(promoted.get("ok", false)), "the AI month refused for %s" % group)
		assert_eq(PlayerRoster.of(str(ids[0])), PlayerRoster.SENIOR,
			"the short %s group was not covered" % group)
		assert_eq(PlayerRoster.of(str(ids[1])), PlayerRoster.ACADEMY,
			"a filled position group promoted anyway under %s" % group)


func test_rollover_graduates_a_weak_twenty_one_year_old_with_open_slots() -> void:
	var season := _fresh("Academy Open Graduation")
	var club := _club()
	var competition := PLRepository.competition_of(club)
	_home(club, {"GK": 2, "DEF": 5, "MID": 5, "ATT": 4}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 1, "the probe club needs an academy player")
	var player_id := str(ids[0])
	_tune(player_id, 21, 60, "CDM")
	_open_slots(club, competition)
	assert_lt(MarketLists.slots_used(club, competition), MarketLists.SLOTS,
		"the probe could not open a registration slot")
	var out := AcademyPromotion.run_ai_rollover(season.save, LATER, ["PL"])
	assert_true(bool(out.get("ok", false)), "the rollover promotion refused")
	assert_eq(PlayerRoster.of(player_id), PlayerRoster.SENIOR,
		"the weak twenty-one-year-old kept the academy roster")
	var player := PLDatabase.row("SELECT club_id, number FROM player WHERE id = ?;", [player_id])
	assert_eq(str(player.get("club_id", "")), "", "the graduate stayed at his club")
	assert_eq(int(player.get("number", -1)), 0, "the graduate kept a senior shirt")


func test_rollover_promotes_a_merit_ready_twenty_one_year_old_with_open_slots() -> void:
	var season := _fresh("Academy Open Merit")
	var club := _club()
	var competition := PLRepository.competition_of(club)
	_home(club, {"GK": 2, "DEF": 5, "MID": 5, "ATT": 4}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 1, "the probe club needs an academy player")
	var player_id := str(ids[0])
	_tune(player_id, 21, 70, "CDM")
	_open_slots(club, competition)
	var out := AcademyPromotion.run_ai_rollover(season.save, LATER, ["PL"])
	assert_true(bool(out.get("ok", false)), "the rollover promotion refused")
	assert_eq(PlayerRoster.of(player_id), PlayerRoster.SENIOR,
		"the merit-ready twenty-one-year-old did not promote")
	var player := PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id])
	assert_eq(str(player.get("club_id", "")), club, "the promoted player left his club")
	var records := _club_records(out, club)
	assert_eq(records.size(), 1, "the rollover did not record the promotion")
	assert_eq(str((records[0] as Dictionary).get("reason", "")), "merit",
		"the rollover promotion did not read as merit")
	assert_true(bool(DevelopmentConstraints.scan("promote", {
		"records": out.get("records", []),
		"trigger": "rollover",
		"cap": -1,
	}).get("ok", false)), "the real rollover records tripped the oracle")


func test_the_rollover_graduates_an_unpromoted_twenty_one_year_old() -> void:
	var season := _fresh("Academy Graduate")
	var club := _club()
	var competition := PLRepository.competition_of(club)
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY id LIMIT 1;",
		[club])
	var player_id := str(row.get("id", ""))
	PLDatabase.execute("UPDATE player SET age = 21, ovr = 40, date_of_birth = '' "
		+ "WHERE id = ?;", [player_id])
	while MarketLists.slots_used(club, competition) < MarketLists.SLOTS:
		var rider := str(PLDatabase.row(
			"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' "
			+ "AND p.age >= 22 AND p.roster = 'senior' AND p.id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = ?) "
			+ "ORDER BY p.id LIMIT 1;", [club, competition]).get("id", ""))
		if rider == "":
			break
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
			+ "kind, state, reason, deal_id, season_index, u21_exempt) "
			+ "VALUES (?, ?, ?, 'permanent', 'registered', '', '', 0, 0);",
			[rider, competition, club])
	var out := AcademyPromotion.run_ai_rollover(season.save, LATER, ["PL"])
	assert_true(bool(out.get("ok", false)), "the rollover promotion refused")
	var player := PLDatabase.row("SELECT * FROM player WHERE id = ?;", [player_id])
	assert_eq(str(player.get("club_id", "")), "", "the graduate stayed at his club")
	assert_eq(str(player.get("roster", "")), "senior", "the graduate kept the academy roster")
	assert_eq(int(player.get("number", -1)), 0, "the graduate kept a senior shirt")
	assert_true(MarketContracts.active_of_player(player_id).is_empty(),
		"the graduate kept a contract")


func test_a_promoted_player_can_then_be_sold() -> void:
	var season := _fresh("Academy Then Sold")
	var club := _club()
	var buyer := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND id <> ? ORDER BY id LIMIT 1;",
		[club]).get("id", ""))
	var player_id := _promote_ready(club)
	assert_true(bool(AcademyPromotion.promote(player_id, DATE, "god").get("ok", false)),
		"the setup promotion refused")
	var verdict := MarketDealRules.club({
		"player_id": player_id, "from_club_id": club, "to_club_id": buyer, "id": "probe",
	})
	assert_true(bool(verdict.get("ok", false)), "a promoted player is still refused: %s"
		% str(verdict.get("code", "")))


func test_mixed_position_callups_keep_running_counts_fresh() -> void:
	var season := _fresh("Academy Mixed Groups")
	var club := _club()
	_home(club, {"GK": 2, "DEF": 4, "MID": 4, "ATT": 3}, 70)
	var ids := _academy_ids(club)
	assert_gte(ids.size(), 2, "the probe club needs two academy players")
	_tune(str(ids[0]), 19, 66, "CB")
	_tune(str(ids[1]), 19, 66, "ST")
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	var records := _club_records(promoted, club)
	assert_eq(records.size(), 2,
		"the mixed-position shortages promoted %d players" % records.size())
	var first: Dictionary = records[0]
	var second: Dictionary = records[1]
	assert_true(str(first.get("group", "")) != str(second.get("group", "")),
		"the probe promoted two players from the same position group")
	assert_eq(int(second.get("senior_count_before", 0)),
		int(first.get("senior_count_before", 0)) + 1,
		"the second call-up did not read the incremented senior count")
	assert_true(bool(DevelopmentConstraints.scan("promote", {
		"records": promoted.get("records", []),
		"trigger": "monthly",
		"cap": AcademyPromotion.AI_MONTH_CAP,
	}).get("ok", false)), "the mixed-position promotion records tripped the oracle")


func test_the_promote_scan_checks_each_group_depth_on_its_own() -> void:
	var clean := DevelopmentConstraints.scan("promote", {
		"trigger": "monthly",
		"cap": 3,
		"records": [
			_ai_record("P-clean-1", "DEF", 5, 18),
			_ai_record("P-clean-2", "ATT", 3, 19),
			_ai_record("P-clean-3", "DEF", 6, 20),
		],
	})
	assert_true(bool(clean.get("ok", false)),
		"mixed-position clean records tripped the oracle: %s" % JSON.stringify(clean))
	var stale := DevelopmentConstraints.scan("promote", {
		"trigger": "monthly",
		"cap": 3,
		"records": [
			_ai_record("P-stale-1", "DEF", 5, 18),
			_ai_record("P-stale-2", "ATT", 3, 19),
			_ai_record("P-stale-3", "DEF", 5, 20),
		],
	})
	assert_true(_breach_ids(stale).has("C-DEV-11"),
		"a stale non-adjacent group depth was not reported: %s" % JSON.stringify(stale))
