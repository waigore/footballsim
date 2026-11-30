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
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_quota_pristine", "generated", "fixture_days", SEED, ["PL"], false)
	assert_not_null(built, "the quota pristine was not created")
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
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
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


func test_a_lapsed_exemption_can_open_the_next_season_provisional() -> void:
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
	assert_eq(MarketLists.slots_used(club, competition), MarketLists.SLOTS + 1,
		"the lapsed exemption did not take a slot")
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.PROVISIONAL,
		"an over-ceiling list did not read provisional")
	assert_eq(str(MarketLists.list_reading(club, competition)["state"]),
		MarketRegistration.PROVISIONAL, "the reading lost the provisional state")


func test_a_provisional_club_only_blocks_new_registrations_with_list_full() -> void:
	var season := _fresh("Quota Block")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_youth(club, competition, "2005-12-01", 1)
	MarketLists.submit(club, competition, WINTER_DATE)
	assert_eq(MarketRegistration.state_of(club, competition), MarketRegistration.PROVISIONAL,
		"an over-quota club read legal")
	var outsider := str(PLDatabase.row(
		"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' AND p.age >= 21 "
		+ "AND p.id NOT IN (SELECT player_id FROM player_registration "
		+ "WHERE competition_id = ?) ORDER BY p.id LIMIT 1;",
		[club, competition]).get("id", ""))
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club, outsider])
	var admitted := MarketRegistrationGate.admit(outsider, club, competition)
	assert_false(bool(admitted.get("ok", true)), "a provisional club admitted a signing")
	assert_eq(str(admitted.get("code", "")), "list_full",
		"the provisional refusal lost its list_full code")
	var listed := _listed(club, competition)
	assert_true(MarketRegistration.selectable(listed, competition),
		"provisional blocked an existing registration")
	assert_false(MarketRegistration.ineligible_ids(club, competition).has(listed),
		"provisional made an existing player unselectable")


func test_leaving_a_player_off_the_list_makes_him_unlisted_not_released() -> void:
	var season := _fresh("Quota Repair")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_youth(club, competition, "2005-12-01", 1)
	MarketLists.submit(club, competition, WINTER_DATE)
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
	for picked in StrongestXI.pick(PLRepository.shared().team(club), competition):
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
		+ "AND id LIKE 'Y0-%';", [club])
	YouthIntake.apply(season.save, 0, OPEN_DATE)
	var after := _count("SELECT COUNT(*) AS n FROM player WHERE club_id = ? "
		+ "AND id LIKE 'Y0-%';", [club])
	assert_gte(after - before, 2, "the intake dropped a boy at the ceiling")
	var registered := _count(
		"SELECT COUNT(*) AS n FROM player_registration WHERE club_id = ? "
		+ "AND competition_id = ? AND kind = 'youth' AND state = 'registered';",
		[club, competition])
	assert_gte(registered, 2, "a signed boy was left off the list")


func test_the_club_page_shows_the_state_the_ceiling_and_the_projection() -> void:
	var season := _fresh("Quota Page")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS - 1)
	_youth(club, competition, "2005-08-01", 1)
	LeagueSave.current.set_date(OPEN_DATE)
	var page := WikiTeam.page(club)
	var found := false
	var seen := 0
	var projection := ""
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section" and str(row.get("text", "")) == "SQUAD LIST":
			found = true
			seen = 0
			continue
		if not found:
			continue
		seen += 1
		if seen > 3:
			continue
		if str(row.get("k", "")) == "note":
			projection = str(row.get("text", ""))
		if str(row.get("k", "")) == "kv":
			var labels: Array = []
			for item in row.get("items", []):
				labels.append(str((item as Array)[0]))
			for want in ["STATE", "SLOTS", "HOMEGROWN"]:
				assert_in(want, labels, "the squad list block lost the %s line" % want)
	assert_true(found, "the club page carries no SQUAD LIST block")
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
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused")
	var lists: Dictionary = result.get("lists", {})
	assert_true(bool(lists.get("ok", false)), "the rollover ran no list submission")
	assert_gte(int(lists.get("submitted", 0)), 1, "the rollover submitted no list")


func test_the_player_page_offers_the_unlist_door_while_the_club_is_provisional() -> void:
	var season := _fresh("Quota Door")
	var club := _club()
	var competition := _competition(club)
	_fill_to(club, competition, MarketLists.SLOTS)
	_youth(club, competition, "2005-12-01", 1)
	MarketLists.submit(club, competition, WINTER_DATE)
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
	assert_eq(str(door.get("id", "")), "unlist:" + player, "the door names the wrong player")
	WikiScreenInput._unlist(_fake_screen(), player)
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
	_youth(club, competition, "2005-12-01", 1)
	MarketLists.submit(club, competition, WINTER_DATE)
	var player := _listed(club, competition)
	MarketLists.repair(club, player, competition)
	assert_eq(str(WikiRegistration.flags(club).get(player, "")),
		WikiRegistration.UNLISTED_TAG, "the club page flags lost the unlisted tag")
	var page := WikiTeam.page(club)
	var found := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) != "table":
			continue
		for line in row.get("rows", []):
			var cells: Array = (line as Dictionary).get("cells", [])
			if cells.size() >= 3 and str(cells[2]) == "UNLISTED":
				found = true
	assert_true(found, "the club page squad table shows no UNLISTED row")


class FakeScreen extends RefCounted:
	var state := WikiUiState.new()


func _fake_screen() -> FakeScreen:
	return FakeScreen.new()

