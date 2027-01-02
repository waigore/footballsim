extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_squad_quota_539")
var CACHE_DIR := TestScratch.dir("cache_squad_quota_539")
const SEED := 5391
const OPEN_DATE := "2026-08-20"
const WINTER_DATE := "2027-01-15"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonStateDoor.create("_quota_pristine", "generated", "fixture_days",
		SEED, ["PL"], false)
	assert_not_null(built, "the quota pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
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


func _fresh(name: String) -> LeagueSeasonStateDoor:
	assert_true(open_ready, "the quota pristine was never minted")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;"
		).get("id", ""))


func _competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _register(club_id: String, competition_id: String, player_id: String,
		exempt: int) -> void:
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, player_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
		+ "kind, state, reason, deal_id, season_index, u21_exempt) "
		+ "VALUES (?, ?, ?, 'permanent', 'registered', '', '', 0, ?);",
		[player_id, competition_id, club_id, exempt])


func _fill_to(club_id: String, competition_id: String, want: int) -> void:
	var used := MarketLists.slots_used(club_id, competition_id)
	while used < want:
		var rider := str(PLDatabase.row(
			"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' AND p.age >= 21 "
			+ "AND p.id NOT IN (SELECT player_id FROM player_registration "
			+ "WHERE competition_id = ?) ORDER BY p.id LIMIT 1;",
			[club_id, competition_id]).get("id", ""))
		assert_true(rider != "", "the league ran out of adults to fill the list")
		_register(club_id, competition_id, rider, 0)
		used += 1


func _youth(club_id: String, competition_id: String, dob: String, exempt: int) -> String:
	var outsider := str(PLDatabase.row(
		"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' "
		+ "AND p.id NOT IN (SELECT player_id FROM player_registration "
		+ "WHERE competition_id = ?) ORDER BY p.id LIMIT 1;",
		[club_id, competition_id]).get("id", ""))
	assert_true(outsider != "", "the league ran out of players to call up")
	PLDatabase.execute(
		"UPDATE player SET age = 20, date_of_birth = ? WHERE id = ?;", [dob, outsider])
	_register(club_id, competition_id, outsider, exempt)
	return outsider


func _listed(club_id: String, competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE club_id = ? AND competition_id = ? "
		+ "AND state = 'registered' AND u21_exempt = 0 ORDER BY player_id LIMIT 1;",
		[club_id, competition_id]).get("player_id", ""))


func test_the_submission_freezes_the_slot_count_until_the_next_window() -> void:
	var season := _fresh("Quota Freeze")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS - 1)
	var youth := _youth(club, competition, "2005-12-01", 1)
	PLDatabase.execute("UPDATE player SET age = 20 WHERE id = ?;", [youth])
	var before := MarketLists.slots_used(club, competition)
	var frozen := MarketLists.submit(club, competition, OPEN_DATE)
	assert_true(bool(frozen.get("ok", false)), "the summer submission refused: %s"
		% str(frozen.get("code", "")))
	assert_eq(MarketLists.slots_used(club, competition), before,
		"the summer submission counted a boy who only turns 21 in December")
	assert_true(MarketLists.exempt(youth, competition),
		"the frozen exemption was lost before the birthday")
	var winter := MarketLists.submit(club, competition, WINTER_DATE)
	assert_true(bool(winter.get("ok", false)), "the winter submission refused: %s"
		% str(winter.get("code", "")))
	assert_eq(MarketLists.slots_used(club, competition), before + 1,
		"a player who turned 21 did not take a slot at the next submission")
	assert_false(MarketLists.exempt(youth, competition),
		"the lapsed exemption stayed frozen past its window")


func test_a_lapsed_exemption_at_the_ceiling_is_repaired_by_the_submission() -> void:
	var season := _fresh("Quota Lapse")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_youth(club, competition, "2005-12-01", 1)
	assert_eq(MarketLists.slots_used(club, competition), MarketLists.SLOTS,
		"the exempt boy consumed a slot before his birthday")
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.REGISTERED,
		"a full but legal list read provisional before the submission")
	var winter := MarketLists.submit(club, competition, WINTER_DATE)
	assert_true(bool(winter.get("ok", false)), "the winter submission refused")
	assert_eq(MarketLists.slots_used(club, competition), MarketLists.SLOTS,
		"the lapsed exemption was not shed back to the ceiling")
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.REGISTERED,
		"an over-ceiling list was not repaired by the submission")
	assert_gte(int(winter.get("shed", 0)), 1, "the submission shed nobody")


func test_a_repaired_club_still_blocks_a_new_registration_without_a_slot() -> void:
	var season := _fresh("Quota Block")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	var outsider := str(PLDatabase.row(
		"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' AND p.age >= 21 "
		+ "AND p.id NOT IN (SELECT player_id FROM player_registration "
		+ "WHERE competition_id = ?) ORDER BY p.id LIMIT 1;",
		[club, competition]).get("id", ""))
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club, outsider])
	var admitted := MarketRegistrationGate.admit(outsider, club, competition)
	assert_false(bool(admitted.get("ok", true)), "a full list admitted a registration")
	assert_eq(str(admitted.get("code", "")), "list_full",
		"the refusal lost its list_full code")
	var listed := _listed(club, competition)
	assert_true(MarketRegistration.selectable(listed, competition),
		"a full list blocked an existing registration")
	assert_false(MarketRegistration.ineligible_ids(club, competition).has(listed),
		"a full list made an existing player unselectable")


func test_leaving_a_player_off_the_list_makes_him_unlisted_not_released() -> void:
	var season := _fresh("Quota Repair")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_make_over(club, competition)
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.PROVISIONAL,
		"the probe list never went provisional")
	var player := _listed(club, competition)
	var contract := MarketDealRecords.active_contract(player)
	assert_false(contract.is_empty(), "the probe player has no contract")
	var before := MarketLists.slots_used(club, competition)
	var repaired := MarketLists.repair(club, player, competition)
	assert_true(bool(repaired.get("ok", false)), "the repair refused: %s"
		% str(repaired.get("code", "")))
	assert_eq(str(repaired.get("state", "")), MarketRegistration.UNLISTED,
		"the player did not read unlisted")
	assert_eq(MarketLists.slots_used(club, competition), before - 1,
		"leaving him off the list did not free a slot")
	assert_eq(str(MarketRegistration.row(player, competition).get("state", "")),
		MarketRegistration.UNLISTED, "the row lost its unlisted state")
	assert_eq(str(MarketDealRecords.active_contract(player).get("status", "")), "active",
		"the unlisted player lost his contract")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player]).get(
		"club_id", "")), club, "the unlisted player left his club")
	assert_false(MarketRegistration.selectable(player, competition),
		"the unlisted player still reads selectable")
	var xi: Array = []
	for picked in LineupPick.pick(PLRepositoryPlayers.shared().team(club), competition):
		xi.append(str((picked as Dictionary).get("id", "")))
	assert_false(xi.has(player), "the XI picked an unlisted player")
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.REGISTERED,
		"a repaired list stayed provisional")


func test_a_youth_intake_never_drops_a_boy_even_at_the_ceiling() -> void:
	var season := _fresh("Quota Intake")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	var before := _count("SELECT COUNT(*) AS n FROM player WHERE club_id = ? "
		+ "AND id LIKE 'Y1-%';", [club])
	YouthIntake.apply(season.save, 1, OPEN_DATE)
	var after := _count("SELECT COUNT(*) AS n FROM player WHERE club_id = ? "
		+ "AND id LIKE 'Y1-%';", [club])
	assert_gte(after - before, 2, "the intake dropped a boy at the ceiling")
	var registered := _count(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND id LIKE 'Y1-%' "
		+ "AND roster = 'academy';", [club])
	assert_gte(registered, 2, "an intake boy was not staged in the academy")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_registration r "
		+ "JOIN player p ON p.id = r.player_id WHERE r.club_id = ? AND p.roster = 'academy';",
		[club]), 0, "an intake boy took a senior list slot")


func test_the_club_page_shows_the_state_the_ceiling_and_the_projection() -> void:
	var season := _fresh("Quota Page")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS - 1)
	_youth(club, competition, "2005-08-01", 1)
	LeagueSave.current.set_date(OPEN_DATE)
	var page := WikiTeam.page(club)
	var found := false
	var values := {}
	var kv_seen := false
	var projection := ""
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section":
			if found:
				break
			if str(row.get("text", "")) == "SQUAD":
				found = true
			continue
		if not found:
			continue
		if str(row.get("k", "")) == "kv" and not kv_seen:
			kv_seen = true
			for item in row.get("items", []):
				var pair: Array = item
				values[str(pair[0])] = str(pair[1])
		if str(row.get("k", "")) == "note":
			projection = str(row.get("text", ""))
	assert_true(found, "the club page carries no SQUAD section")
	assert_false(values.has("STATE"), "the old STATE row survived")
	assert_false(values.has("LIST STATUS"), "a registered club printed a list status")
	assert_eq(str(values.get("SLOTS", "")), "24 / 25 · 1 LEFT",
		"the tight slots row is wrong")
	assert_false(values.has("ASSOCIATION"), "the domestic summary kept the UEFA association row")
	if values.has("HOMEGROWN"):
		assert_true(str(values["HOMEGROWN"]).ends_with("/ MIN 8"),
			"the homegrown row lost its MIN format")
	assert_true(projection.contains("EXEMPT TURN 21"),
		"the club page carries no projection line: %s" % projection)


func test_the_rollover_runs_a_list_submission_step() -> void:
	var season := _fresh("Quota Rollover")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows("SELECT id FROM league_fixture;"):
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
			+ "WHERE id = ?;", [str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	season.save.set_status("complete")
	season.save.reload()
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused")
	var lists: Dictionary = result.get("lists", {})
	assert_true(bool(lists.get("ok", false)), "the rollover ran no list submission")
	assert_gte(int(lists.get("submitted", 0)), 1, "the rollover submitted no list")


func test_the_list_submission_step_batches_and_resumes() -> void:
	var season := _fresh("Quota Batch Step")
	assert_true(season.save.ensure_open(), "the batch save did not open")
	var state := MarketListsSubmitAll.submit_all_state(OPEN_DATE)
	var rows: Array = state["rows"]
	assert_gt(rows.size(), 1, "the batch test saw too few clubs")
	assert_false(MarketListsSubmitAll.submit_all_step(state, 1),
		"a one-club batch finished every club in one step")
	var guard := 0
	while not bool(state.get("done", false)) and guard < rows.size() * 8 + 20:
		guard += 1
		MarketListsSubmitAll.submit_all_step(state, 1)
	assert_true(bool(state.get("done", false)), "the batched submission never finished")
	assert_true(bool((state["out"] as Dictionary).get("ok", false)),
		"the batched submission failed: %s" % str(state["out"]))
	assert_gte(int((state["out"] as Dictionary).get("submitted", 0)), 1,
		"the batched submission submitted no club")
	assert_true(MarketListsSubmitAll.submit_all_step(state, 1),
		"a finished submission rejected a repeated step")


func test_the_player_page_offers_the_unlist_door_while_the_club_is_provisional() -> void:
	var season := _fresh("Quota Door")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_make_over(club, competition)
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.PROVISIONAL,
		"the probe list never went provisional")
	var player := _listed(club, competition)
	var page := WikiPlayer.page(player)
	var door := {}
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) != "door":
			continue
		for item in row.get("items", []):
			if str((item as Dictionary).get("id", "")).begins_with("unlist:"):
				door = item
	assert_false(door.is_empty(), "the provisional club's player page has no unlist door")
	assert_eq(str(door.get("id", "")), "unlist:%s:%s" % [player, competition],
		"the door names the wrong player or list")
	WikiDoors.unlist(_fake_screen(), "%s:%s" % [player, competition])
	assert_eq(str(MarketRegistration.row(player, competition).get("state", "")),
		MarketRegistration.UNLISTED, "the door did not list him off")
	var repaired := WikiPlayer.page(player)
	for block in repaired.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) != "door":
			continue
		for item in row.get("items", []):
			assert_false(str((item as Dictionary).get("id", "")).begins_with("unlist:"),
				"an unlisted player still offers the repair door")


func test_the_unlisted_player_reads_unlisted_on_the_club_page() -> void:
	var season := _fresh("Quota Flag")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_make_over(club, competition)
	var player := _listed(club, competition)
	MarketLists.repair(club, player, competition)
	assert_eq(str(WikiRegistration.flags(club).get(player, "")),
		WikiRegistration.UNLISTED_TAG, "the club page flags lost the unlisted tag")
	var page := WikiTeam.page(club)
	var found := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if not bool(row.get("squad_table", false)):
			continue
		var cols: Array = row.get("cols", [])
		var reg: int = cols.find("REG")
		for line in row.get("rows", []):
			var cells: Array = (line as Dictionary).get("cells", [])
			if reg >= 0 and reg < cells.size() and str(cells[reg]) == "UNLISTED":
				found = true
	assert_true(found, "the club page squad table shows no UNLISTED row")


func test_five_submissions_leave_every_list_legal() -> void:
	var season := _fresh("Quota Five Seasons")
	var clubs := PLDatabase.rows(
		"SELECT id, competition_id FROM club WHERE stub = 0 AND competition_id = 'PL' "
		+ "ORDER BY id;")
	for round in range(5):
		for club in clubs:
			_make_over(str(club.get("id", "")), str(club.get("competition_id", "")))
		for club in clubs:
			var club_id := str(club.get("id", ""))
			var competition_id := str(club.get("competition_id", ""))
			MarketLists.submit(club_id, competition_id, WINTER_DATE)
			var state := MarketRegistration.state_of(club_id, competition_id)
			assert_in(state, [MarketRegistration.REGISTERED, MarketRegistration.SHORT,
				MarketRegistration.PROVISIONAL],
				"%s reads %s at %s" % [club_id, state, competition_id])
			assert_eq(state == MarketRegistration.SHORT,
				MarketRepairFloors.blocking_of(club_id, competition_id) != "",
				"%s reads %s with a mismatched blocking quota" % [club_id, state])
			assert_lte(MarketLists.slots_used(club_id, competition_id), MarketLists.SLOTS,
				"%s stays over its ceiling after a submission" % club_id)
		var unlisted_with_room := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player_registration r "
			+ "JOIN club c ON c.id = r.club_id WHERE r.state = 'unlisted' "
			+ "AND r.competition_id = c.competition_id AND c.competition_id = 'PL' "
			+ "AND (SELECT COUNT(*) FROM player_registration o WHERE o.club_id = r.club_id "
			+ "AND o.competition_id = r.competition_id AND o.state <> 'closed' "
			+ "AND o.state <> 'unlisted' AND o.u21_exempt = 0) < 25;").get("n", 0))
		assert_eq(unlisted_with_room, 0,
			"round %d keeps players unlisted while the list has room" % round)


class FakeScreen extends RefCounted:
	var state := WikiUiState.new()


func _fake_screen() -> FakeScreen:
	return FakeScreen.new()


func _other_club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 AND id <> ? "
		+ "ORDER BY id LIMIT 1;", [_club()]).get("id", ""))


func _make_over(club_id: String, competition_id: String) -> void:
	var rider := str(PLDatabase.row(
		"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' AND p.age >= 21 "
		+ "AND p.id NOT IN (SELECT player_id FROM player_registration "
		+ "WHERE competition_id = ?) ORDER BY p.id LIMIT 1;",
		[club_id, competition_id]).get("id", ""))
	assert_true(rider != "", "the league ran out of adults")
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, rider])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
		+ "kind, state, reason, deal_id, season_index, u21_exempt) "
		+ "VALUES (?, ?, ?, 'permanent', 'registered', '', '', 0, 0);",
		[rider, competition_id, club_id])


func _adult_elsewhere(exclude: Array) -> String:
	var marks := PackedStringArray()
	for _i in range(exclude.size()):
		marks.append("?")
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> '' AND age >= 21 "
		+ "AND id NOT IN (" + ", ".join(marks) + ") ORDER BY id LIMIT 1;",
		exclude).get("id", ""))


func test_the_submission_repairs_an_over_ceiling_club_without_the_player() -> void:
	var season := _fresh("Quota Auto Repair")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_youth(club, competition, "2005-12-01", 1)
	var early := MarketLists.submit(club, competition, OPEN_DATE)
	assert_true(bool(early.get("ok", false)), "the summer submission refused")
	var late := MarketLists.submit(club, competition, WINTER_DATE)
	assert_true(bool(late.get("ok", false)), "the winter submission refused")
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.REGISTERED,
		"the submission left the club over its ceiling")
	assert_lte(MarketLists.slots_used(club, competition), MarketLists.SLOTS,
		"the submission did not shed back to the ceiling")
	assert_gte(int(late.get("shed", 0)), 1, "the submission sheds nobody")


func test_a_player_left_off_returns_at_the_next_submission() -> void:
	var season := _fresh("Quota Relist")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_make_over(club, competition)
	MarketLists.submit(club, competition, WINTER_DATE)
	assert_lte(MarketLists.slots_used(club, competition), MarketLists.SLOTS,
		"the club is over the ceiling after the shed")
	var unlisted := str(PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE club_id = ? AND competition_id = ? "
		+ "AND state = 'unlisted' ORDER BY player_id LIMIT 1;",
		[club, competition]).get("player_id", ""))
	assert_true(unlisted != "", "the shed left nobody unlisted")
	PLDatabase.execute(
		"UPDATE player_registration SET state = 'closed', reason = 'moved' "
		+ "WHERE rowid = (SELECT r.rowid FROM player_registration r "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'registered' "
		+ "AND r.u21_exempt = 0 AND r.player_id <> ? ORDER BY r.player_id LIMIT 1);",
		[club, competition, unlisted])
	assert_lte(MarketLists.slots_used(club, competition), MarketLists.SLOTS - 1,
		"the freed slot did not open room")
	var reopened := MarketLists.submit(club, competition, WINTER_DATE)
	assert_true(bool(reopened.get("ok", false)), "the follow-up submission refused")
	assert_gte(int(reopened.get("relisted", 0)), 1, "nobody was listed again")
	assert_eq(str(MarketRegistration.row(unlisted, competition).get("state", "")),
		MarketRegistration.REGISTERED, "the unlisted player never returned")


func test_a_club_inside_the_ceiling_that_breaks_a_floor_reads_short() -> void:
	var season := _fresh("Quota Short")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS - 6)
	PLDatabase.execute(
		"UPDATE player SET homegrown_club_id = '' WHERE club_id = ?;", [club])
	PLDatabase.execute(
		"UPDATE player_registration SET homegrown_club_id = '' WHERE club_id = ? "
		+ "AND competition_id = ?;", [club, competition])
	var counts := MarketRegistration.tally(club, competition)
	var reasons := MarketEligibility.breaches(competition, "ENG", counts)
	assert_in("homegrown_min", reasons, "an empty homegrown count passed the floor")
	assert_lte(MarketLists.slots_used(club, competition), MarketLists.SLOTS,
		"the probe list is over the ceiling")
	assert_eq(MarketRepairFloors.blocking_of(club, competition), "homegrown_min",
		"the reading lost the blocking quota")
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.SHORT,
		"a list inside the ceiling but short of a floor is not SHORT")
	var page := WikiTeam.page(club)
	var named := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "note" and str(row.get("text", "")).contains("BLOCKED BY"):
			named = true
	assert_true(named, "the club page names no blocking quota")


func test_release_pays_the_payoff_and_leaves_a_free_agent() -> void:
	var season := _fresh("Quota Release")
	var club := _club()
	var competition := _competition(club)
	var player := _listed(club, competition)
	var contract := MarketDealRecords.active_contract(player)
	assert_false(contract.is_empty(), "the probe player has no contract")
	var wage := int(contract.get("wage", 0))
	assert_gt(wage, 0, "the probe player has no wage")
	var cash_before := MarketFinance.cash(club)
	var out := MarketRepairRelease.release(club, player, competition, WINTER_DATE)
	assert_true(bool(out.get("ok", false)), "the release refused: %s" % str(out.get("code", "")))
	var payoff := int(out.get("payoff", 0))
	assert_gt(payoff, 0, "the release charged nothing")
	assert_eq(MarketFinance.cash(club), cash_before - payoff, "the payoff did not leave the books")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player]).get(
		"club_id", "")), "", "the released player stayed at the club")
	assert_eq(str(PLDatabase.row(
		"SELECT status FROM player_contract WHERE player_id = ? ORDER BY start_date DESC LIMIT 1;",
		[player]).get("status", "")), "released", "the contract is still active")
	assert_true(MarketContracts.free_agents(400).any(func(row): return str(
		(row as Dictionary).get("id", "")) == player), "the released player is no free agent")
	var news := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE kind = 'released' AND player_id = ?;",
		[player]).get("n", 0))
	assert_eq(news, 1, "the release wrote no news line")


func test_release_refuses_to_drop_the_club_below_a_playable_squad() -> void:
	var season := _fresh("Quota Release Floor")
	var club := _club()
	var competition := _competition(club)
	var squad := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior';", [club])
	var spare := squad.size() - 11
	for index in range(spare):
		PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;",
			[str((squad[squad.size() - 1 - index] as Dictionary)["id"])])
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' LIMIT 1;",
		[club]).get("id", ""))
	var out := MarketRepairRelease.release(club, player, competition, WINTER_DATE)
	assert_false(bool(out.get("ok", true)), "a release dropped the club below eleven")
	assert_eq(str(out.get("code", "")), "not_safe", "the floor refusal lost its code")


func test_a_full_list_no_longer_refuses_a_signing_or_a_loan_in() -> void:
	var season := _fresh("Quota Acquisition")
	var buyer := _club()
	var competition := _competition(buyer)
	var seller := _other_club()
	_fill_to(buyer, competition, MarketLists.SLOTS)
	var seller_player := _adult_elsewhere([buyer])
	assert_true(seller_player != "", "the league ran out of players")
	PLDatabase.execute("UPDATE player SET club_id = ?, nationality = 'England', homegrown_club_id = ? WHERE id = ?;", [seller, seller, seller_player])
	PLDatabase.execute("DELETE FROM player_registration WHERE player_id = ?;", [seller_player])
	while MarketLists.slots_used(buyer, competition) < MarketLists.SLOTS:
		var filler := str(PLDatabase.row(
			"SELECT p.id FROM player p WHERE p.age >= 21 AND p.id <> ? AND p.id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = ?) "
			+ "ORDER BY p.id LIMIT 1;", [seller_player, competition]).get("id", ""))
		assert_true(filler != "", "the league ran out of adults to fill the list")
		PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = ? WHERE id = ?;",
			[buyer, buyer, filler])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
			+ "kind, state, reason, deal_id, season_index, u21_exempt) "
			+ "VALUES (?, ?, ?, 'permanent', 'registered', '', '', 0, 0);",
			[filler, competition, buyer])
	assert_eq(MarketLists.slots_used(buyer, competition), MarketLists.SLOTS,
		"the buyer's list is not full before the signing")
	var terms := {"fee": 1_000, "wage": 5000, "years": 2, "agent_fee": 0, "signing_bonus": 0,
		"sell_on": 0.0}
	var deal := str(MarketDeals.propose(season.save, seller, buyer, seller_player, terms,
		OPEN_DATE).get("deal", ""))
	assert_true(deal != "", "the deal was not proposed")
	var agreed := MarketDeals.agree(deal, OPEN_DATE, {})
	assert_ne(str(agreed.get("reason", "")), MarketDealRules.LIST,
		"a full list refused the signing with %s" % str(agreed.get("reason", "")))
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED,
		"a full list blocked the agreement: %s" % str(agreed.get("reason", "")))
	var done := MarketDeals.seal(deal, OPEN_DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"a full list blocked the signing: %s" % str(done.get("reason", "")))
	var registration := MarketDealRecords.registration(seller_player, competition)
	assert_eq(str(registration.get("state", "")), MarketRegistration.INELIGIBLE,
		"the signing registered despite the full list")
	assert_eq(str(registration.get("reason", "")), "list_full",
		"the unregistered signing lost its blocking reason")
	var loan_player := _adult_elsewhere([buyer, seller_player])
	assert_true(loan_player != "", "the league ran out of players to loan")
	var loan_terms := {"wage": 5000, "wage_loanee": 5000, "fee": 0, "option_kind": "none",
		"buy_fee": 0, "years": 1, "trigger_kind": "", "start_date": OPEN_DATE}
	var loan := str(MarketLoans.propose(season.save, seller, buyer, loan_player, loan_terms,
		OPEN_DATE).get("loan", ""))
	assert_true(loan != "", "the loan was not proposed")
	var sealed := MarketLoans.seal(loan, OPEN_DATE)
	assert_ne(str(sealed.get("reason", "")), "list_full",
		"a full list refused the loan-in")


func test_the_god_doors_release_and_relist_through_the_wiki_input() -> void:
	var season := _fresh("Quota God Doors")
	var club := _club()
	var competition := _competition(club)
	var screen := _fake_screen()
	var player := _listed(club, competition)
	WikiDoors.release(screen, player)
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player]).get(
		"club_id", "")), "", "the release door left him at the club")
	_fill_to(club, competition, MarketLists.SLOTS)
	_make_over(club, competition)
	var spare := _listed(club, competition)
	WikiDoors.unlist(screen, "%s:%s" % [spare, competition])
	assert_eq(str(MarketRegistration.row(spare, competition).get("state", "")),
		MarketRegistration.UNLISTED, "the unlist door failed")
	PLDatabase.execute(
		"UPDATE player_registration SET state = 'closed' WHERE rowid = ("
		+ "SELECT r.rowid FROM player_registration r WHERE r.club_id = ? "
		+ "AND r.competition_id = ? AND r.state = 'registered' AND r.player_id <> ? "
		+ "ORDER BY r.player_id LIMIT 1);", [club, competition, spare])
	WikiDoors.relist(screen, "%s:%s" % [spare, competition])
	assert_eq(str(MarketRegistration.row(spare, competition).get("state", "")),
		MarketRegistration.REGISTERED, "the relist door left him unlisted")
	WikiDoors.unlist(screen, "")
	WikiDoors.relist(screen, "")
	WikiDoors.release(screen, "")


func test_blocking_notes_and_listing_news_cover_the_named_codes() -> void:
	var season := _fresh("Quota News Copy")
	var club := _club()
	var competition := _competition(club)
	var player := _listed(club, competition)
	assert_eq(WikiTeamRoster.blocking_note("homegrown_min"),
		"NAME A SHORTER LIST OR ADD HOMEGROWN PLAYERS")
	assert_eq(WikiTeamRoster.blocking_note("association_trained_min"),
		"NAME A SHORTER LIST OR ADD ASSOCIATION-TRAINED PLAYERS")
	assert_eq(WikiTeamRoster.blocking_note("italy_club_min"),
		"NAME A SHORTER LIST OR ADD CLUB-TRAINED PLAYERS")
	assert_eq(WikiTeamRoster.blocking_note("non_eu_cap"),
		"TOO MANY NON-EU PLAYERS FOR THE LIST")
	assert_eq(WikiTeamRoster.blocking_note("keeper_min"),
		"KEEP AT LEAST TWO GOALKEEPERS")
	assert_eq(WikiTeamRoster.blocking_note("other"), "STILL OVER THE CEILING")
	assert_true(MarketNews.registration(club, player, competition, "list_full", WINTER_DATE),
		"registration news refused")
	assert_false(MarketNews.registration(club, player, competition, "list_full", WINTER_DATE),
		"registration news duplicated")
	assert_true(MarketNews.listing(MarketNews.SHED, club, player, competition, WINTER_DATE,
		"over"), "shed news refused")
	assert_true(MarketNews.listing(MarketNews.RELISTED, club, player, competition,
		WINTER_DATE, ""), "relist news refused")
	assert_true(MarketNews.listing(MarketNews.RELEASED, club, player, competition,
		WINTER_DATE, "payoff"), "release news refused")
	var who := str(PLDatabase.row("SELECT name FROM player WHERE id = ?;", [player]).get(
		"name", player))
	var club_name := str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club]).get(
		"name", club))
	assert_true(MarketNews.headline({"kind": MarketNews.UNREGISTERED, "player_name": who,
		"to_name": club_name}).contains("NOT REGISTERED"))
	assert_true(MarketNews.headline({"kind": MarketNews.SHED, "player_name": who,
		"from_name": club_name}).contains("LEFT OFF"))
	assert_true(MarketNews.headline({"kind": MarketNews.RELISTED, "player_name": who,
		"to_name": club_name}).contains("ADDED BACK"))
	assert_true(MarketNews.headline({"kind": MarketNews.RELEASED, "player_name": who,
		"from_name": club_name}).contains("RELEASED BY"))
	assert_eq(str(MarketRepair.shed(club, "", competition, WINTER_DATE).get("code", "")),
		"no_player")
	assert_eq(str(MarketRepair.repair("", competition, WINTER_DATE).get("code", "")), "no_club")
	assert_false(MarketNews.registration("", player, competition, "list_full", WINTER_DATE))
	assert_false(MarketNews.registration(club, "", competition, "list_full", WINTER_DATE))
	assert_false(MarketNews.listing(MarketNews.SHED, "", player, competition, WINTER_DATE))
	assert_false(MarketNews.listing(MarketNews.SHED, club, "", competition, WINTER_DATE))
	assert_true(MarketRepairMarks.mark_available(club, player, competition, WINTER_DATE))
	assert_true(MarketRepairMarks.shed_marked(club).has(player))
	MarketRepairMarks.unmark_available(player)
	assert_false(MarketRepairMarks.shed_marked(club).has(player))
	WikiDoors.unlist(_fake_screen(), player)
	assert_eq(str(MarketRegistration.row(player, competition).get("state", "")),
		MarketRegistration.UNLISTED, "tail-only unlist left him listed")
	assert_eq(str(MarketRepair.shed(club, player, competition, WINTER_DATE).get("code", "")),
		"not_listed")
	WikiDoors.relist(_fake_screen(), player)
	assert_true(MarketRepair.listed_rows("", competition).is_empty())
	assert_eq(MarketRepair.next_candidate(club, "no-such-comp"), "")


func test_the_peeled_repair_helpers_cover_their_edge_paths() -> void:
	var season := _fresh("Quota Peel Edges")
	var club := _club()
	var competition := _competition(club)
	assert_eq(MarketRepairFloors.blocking_of("", ""), "")
	assert_eq(MarketRepairFloors.blocking_of(club, ""), "")
	assert_false(MarketRepairMarks.mark_available(club, "", competition, WINTER_DATE))
	MarketRepairMarks.unmark_available("")
	assert_eq(str(MarketRepairRelease.release("", "", competition, WINTER_DATE).get("code", "")),
		"no_player")
	assert_eq(str(MarketRepairRelease.release(club, "no-such-player", competition, WINTER_DATE)
		.get("code", "")), "not_at_club")
	assert_eq(MarketRepairRelease.payoff_of({"wage": 0}, WINTER_DATE), 0)
	assert_eq(MarketRepairRelease.payoff_of({"wage": 100, "end_date": ""}, ""), 5200)
	assert_eq(MarketRepairRelease.payoff_of({"wage": 100, "end_date": "2027-06-30"}, ""), 5200)
	var before := {
		"keepers": 2,
		"slots": 26,
		"association_code": "ENG",
		"homegrown": 10,
		"club_trained": 4,
		"association": 8,
		"non_eu": 0,
	}
	var after_keeper := before.duplicate()
	after_keeper["keepers"] = 1
	assert_false(MarketRepairFloors.floors_hold(club, competition, before, after_keeper))
	var after_same := before.duplicate()
	assert_true(MarketRepairFloors.floors_hold(club, competition, before, after_same))
	var after_short := before.duplicate()
	after_short["homegrown"] = 0
	assert_false(MarketRepairFloors.floors_hold(club, competition, before, after_short))
	var gk_row := {
		"player_id": "edge-gk",
		"pos": "GK",
		"u21_exempt": 0,
		"homegrown_club_id": club,
		"club_id": club,
		"nationality": "Brazil",
	}
	var after_counts := MarketRepairFloors.after_counts(before, gk_row)
	assert_eq(int(after_counts.get("keepers", 0)), 1)
	assert_eq(MarketRepairFloors.first_floor_broken(club, competition, gk_row), "keeper_min")
	var youth_row := {
		"player_id": "edge-youth",
		"pos": "ST",
		"u21_exempt": 1,
		"homegrown_club_id": "",
		"club_id": club,
		"nationality": "England",
	}
	var after_youth := MarketRepairFloors.after_counts(before, youth_row)
	assert_eq(int(after_youth.get("slots", 0)), int(before.get("slots", 0)))
	assert_eq(MarketRepairFloors.stacking_block(club, competition),
		MarketRepairFloors.floor_short(club, competition))
	_fill_to(club, competition, MarketLists.SLOTS)
	_make_over(club, competition)
	assert_eq(MarketRepairFloors.stacking_block(club, competition),
		MarketRepairFloors.floor_short(club, competition))
	assert_ne(MarketRepairFloors.first_floor_broken(club, competition, {}), "")
	var keepers := PLDatabase.rows(
		"SELECT r.player_id FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'registered' "
		+ "AND p.pos = 'GK' ORDER BY r.player_id;", [club, competition])
	assert_gte(keepers.size(), 2, "the probe club lists fewer than two keepers")
	while keepers.size() > 2:
		var drop := str((keepers.pop_back() as Dictionary).get("player_id", ""))
		PLDatabase.execute(
			"UPDATE player_registration SET state = 'closed' WHERE player_id = ? "
			+ "AND competition_id = ?;", [drop, competition])
	var keeper := str(PLDatabase.row(
		"SELECT r.player_id FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "JOIN player_contract c ON c.player_id = r.player_id AND c.status = 'active' "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'registered' "
		+ "AND p.pos = 'GK' AND c.club_id = ? ORDER BY r.player_id LIMIT 1;",
		[club, competition, club]).get("player_id", ""))
	assert_true(keeper != "", "the probe club has no contracted keeper left on the list")
	var unsafe := MarketRepair.shed(club, keeper, competition, WINTER_DATE)
	assert_false(bool(unsafe.get("ok", true)), "shedding a floor keeper was allowed")
	assert_eq(str(unsafe.get("code", "")), "keeper_min")
	var list_unsafe := MarketLists.repair(club, keeper, competition)
	assert_false(bool(list_unsafe.get("ok", true)), "the list repair dropped a floor keeper")
	assert_eq(str(list_unsafe.get("code", "")), "keeper_min")
	assert_eq(str(MarketRepairRelease.release(club, keeper, competition, WINTER_DATE)
		.get("code", "")), "not_safe")
	var player := str(PLDatabase.row(
		"SELECT r.player_id FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "JOIN player_contract c ON c.player_id = r.player_id AND c.status = 'active' "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'registered' "
		+ "AND r.u21_exempt = 0 AND p.pos <> 'GK' AND c.club_id = ? "
		+ "ORDER BY r.player_id LIMIT 1;",
		[club, competition, club]).get("player_id", ""))
	assert_true(player != "", "the probe list lost its contracted field players")
	var cash_now := MarketFinance.cash(club)
	if cash_now > 0:
		MarketFinance.post_in_season(club, WINTER_DATE, 0, MarketFinance.KIND_FEE, -cash_now,
			"drain", "", "")
		MarketFinance.invalidate()
	assert_eq(str(MarketRepairRelease.release(club, player, competition, WINTER_DATE)
		.get("code", "")), "no_cash")
	assert_true(MarketRepairMarks.mark_available(club, player, competition, WINTER_DATE))
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player])
	MarketAi._accept_shed_offer(club, WINTER_DATE)
	assert_false(MarketRepairMarks.shed_marked(club).has(player))
	for row in keepers:
		PLDatabase.execute(
			"UPDATE player_registration SET state = 'closed' WHERE player_id = ? "
			+ "AND competition_id = ?;",
			[str((row as Dictionary).get("player_id", "")), competition])
	PLDatabase.execute(
		"UPDATE player SET homegrown_club_id = ? WHERE club_id = ?;", [club, club])
	PLDatabase.execute(
		"UPDATE player_registration SET homegrown_club_id = ? WHERE club_id = ? "
		+ "AND competition_id = ?;", [club, club, competition])
	assert_eq(MarketRepairFloors.floor_short(club, competition), "keeper_min")

