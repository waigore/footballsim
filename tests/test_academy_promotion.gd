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
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_academy_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the academy pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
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


func _promote_ready_id(_season: LeagueSeason) -> String:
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
	var contract := MarketDealRecords.active_contract(player_id)
	assert_false(contract.is_empty(), "the promotion wrote no contract")
	assert_eq(int(contract.get("wage", 0)) > 0, true, "the contract carries no wage")
	assert_false(MarketDealRecords.registration(player_id,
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
	var competition := PLRepository.competition_of(club)
	for row in _academy(club):
		PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
			[str(row["id"])])
	while MarketLists.slots_used(club, competition) > 10:
		PLDatabase.execute(
			"UPDATE player_registration SET state = 'closed' WHERE club_id = ? "
			+ "AND player_id = (SELECT player_id FROM player_registration WHERE club_id = ? "
			+ "AND state <> 'closed' LIMIT 1);", [club, club])
	var before := _academy(club).size()
	var promoted := AcademyPromotion.run_ai_month(season.save, DATE)
	assert_true(bool(promoted.get("ok", false)), "the AI month refused")
	assert_lte(int(promoted.get("promoted", 0)), AcademyPromotion.AI_MONTH_CAP * 20,
		"the AI promoted past the league cap")
	var after := _academy(club).size()
	assert_gt(before - after, 0, "the AI month promoted nobody from the probe club")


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
	assert_true(MarketDealRecords.active_contract(player_id).is_empty(),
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
