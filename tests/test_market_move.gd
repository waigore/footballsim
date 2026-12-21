extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_move_454")
var CACHE_DIR := TestScratch.dir("cache_move_454")
const SEED := 7454
const DATE := "2026-08-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonClock.create("_move_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the move pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeasonClock).close()
	opened.clear()
	pristine_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonClock:
	assert_true(pristine_ready, "the move pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _clubs() -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
		out.append(str(row["id"]))
	return out


func _starter(club_id: String) -> String:
	var xi := LineupPick.pick(PLRepositoryPlayers.shared().team(club_id), "PL")
	for p in xi:
		var id := str(p.get("id", ""))
		if id != "" and not MarketDealRecords.active_contract(id).is_empty():
			return id
	return ""


func _terms(player_id: String) -> Dictionary:
	return {"fee": 5_000_000,
		"wage": int(MarketDealRecords.active_contract(player_id).get("wage", 5000)),
		"years": 3, "agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}


func _move(season: LeagueSeasonClock, from: String, to: String, player: String) -> Dictionary:
	var opened_deal := MarketDeals.propose(season.save, from, to, player, _terms(player), DATE)
	assert_true(str(opened_deal.get("deal", "")) != "", "the move deal was not proposed")
	return MarketDeals.force(str(opened_deal.get("deal", "")), DATE)


func _play_for(season: LeagueSeasonClock, club_id: String) -> Dictionary:
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND status <> 'played' "
		+ "AND (home_club_id = ? OR away_club_id = ?) ORDER BY kickoff, id LIMIT 1;",
		[club_id, club_id])
	if fx.is_empty():
		return {}
	return LeagueSeasonSim.fixture(season, fx)


func _lines(player: String) -> Array:
	return PLDatabase.rows(
		"SELECT club_id, competition_id, apps, goals FROM league_player_stat "
		+ "WHERE player_id = ? ORDER BY club_id;", [player])


func _has_section(page: Dictionary, text: String) -> bool:
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) == "section" \
				and str((block as Dictionary).get("text", "")) == text:
			return true
	return false


func _squads(page: Dictionary) -> Array:
	var out: Array = []
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "table":
			continue
		for row in (block as Dictionary).get("rows", []):
			for cell in (row as Dictionary).get("cells", []):
				out.append(str(cell))
	return out


func test_a_midseason_mover_keeps_a_line_for_both_clubs() -> void:
	var season := _fresh("Move Attribution")
	var clubs := _clubs()
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _starter(from)
	assert_true(not _play_for(season, from).is_empty(), "the from club played no fixture")
	assert_eq(_lines(player).size(), 1, "the pre-move appearance wrote no line")
	var done := _move(season, from, to, player)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the move did not sign: %s" % str(done.get("reason", "")))
	season.record.report.add_player_line(player, to,
		{"apps": 1, "goals": 0, "assists": 0, "yellow": 0, "red": 0})
	var lines := _lines(player)
	assert_eq(lines.size(), 2, "the mover did not hold a line for both clubs")
	var seen := {}
	for line in lines:
		seen[str(line.get("club_id", ""))] = int(line.get("apps", 0))
	assert_gte(int(seen.get(from, 0)), 1, "the former club lost its line")
	assert_gte(int(seen.get(to, 0)), 1, "the new club never got a line")


func test_the_player_page_shows_career_by_club_and_transfer_history() -> void:
	var season := _fresh("Move Player Page")
	var clubs := _clubs()
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _starter(from)
	_play_for(season, from)
	_move(season, from, to, player)
	season.record.report.add_player_line(player, to,
		{"apps": 1, "goals": 0, "assists": 0, "yellow": 0, "red": 0})
	PLDatabase.invalidate_caches()
	var page := WikiPlayer.page(player)
	assert_true(_has_section(page, "CAREER BY CLUB"), "the player page has no club lines")
	assert_true(_has_section(page, "TRANSFER HISTORY"), "the player page has no transfer history")
	var cards := _squads(page)
	assert_true(cards.has(str(PLRepositoryPlayers.shared().club(from).get("name", "")).to_upper()),
		"the club line for the former club is missing")
	assert_true(cards.has(str(PLRepositoryPlayers.shared().club(to).get("name", "")).to_upper()),
		"the club line for the new club is missing")


func test_the_club_page_shows_the_spell() -> void:
	var season := _fresh("Move Club Page")
	var clubs := _clubs()
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _starter(from)
	var name := str(PLDatabase.row("SELECT name FROM player WHERE id = ?;",
		[player]).get("name", "")).to_upper()
	_move(season, from, to, player)
	PLDatabase.invalidate_caches()
	var page := WikiTeam.page(from)
	assert_true(_has_section(page, "TRANSFERS"), "the club page has no transfers section")
	assert_true(_squads(page).has(name), "the club page lost the player's spell")


func test_the_club_squad_reflects_the_move() -> void:
	var season := _fresh("Move Squad")
	var clubs := _clubs()
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _starter(from)
	_move(season, from, to, player)
	PLDatabase.invalidate_caches()
	var squad_to: Array = []
	for p in PLRepositoryPlayers.shared().squad(to):
		squad_to.append(str(p["id"]))
	var squad_from: Array = []
	for p in PLRepositoryPlayers.shared().squad(from):
		squad_from.append(str(p["id"]))
	assert_true(squad_to.has(player), "the new club's squad does not hold the mover")
	assert_false(squad_from.has(player), "the former club's squad still holds the mover")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player]).get("club_id", "")), to, "the player did not register to the new club")


func test_the_player_page_reads_his_registered_club() -> void:
	var season := _fresh("Move Encyclopedia")
	var clubs := _clubs()
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _starter(from)
	_move(season, from, to, player)
	PLDatabase.invalidate_caches()
	var page := WikiPlayer.page(player)
	var abbr := str(PLRepositoryPlayers.shared().club(to).get("abbr", ""))
	assert_eq(str(page.get("eyebrow", "")), abbr, "the player page names his old club")


func test_pending_and_ineligible_players_are_not_picked() -> void:
	var season := _fresh("Move Selection")
	var clubs := _clubs()
	var club := str(clubs[2])
	var competition := str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club]).get("competition_id", ""))
	var pending := _starter(club)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, kind, "
		+ "state, reason, deal_id, season_index) VALUES (?, ?, ?, 'permanent', 'pending', "
		+ "'clearance', '', 0);", [pending, competition, club])
	var picked := false
	for p in LineupPick.pick(PLRepositoryPlayers.shared().team(club), competition):
		if str(p.get("id", "")) == pending:
			picked = true
	assert_false(picked, "a pending player was picked for the XI")
	assert_false(MarketRegistration.selectable(pending, competition),
		"the selection filter admits a pending player")
	_play_for(season, club)
	assert_eq(_lines(pending).size(), 0, "a pending player recorded an appearance")
	var ineligible := _starter(club)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, kind, "
		+ "state, reason, deal_id, season_index) VALUES (?, ?, ?, 'permanent', 'ineligible', "
		+ "'list_full', '', 0);", [ineligible, competition, club])
	picked = false
	for p in LineupPick.pick(PLRepositoryPlayers.shared().team(club), competition):
		if str(p.get("id", "")) == ineligible:
			picked = true
	assert_false(picked, "an ineligible player was picked for the XI")


func test_a_moved_player_is_still_selectable() -> void:
	var season := _fresh("Move Cup Tied")
	var clubs := _clubs()
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _starter(from)
	_play_for(season, from)
	_move(season, from, to, player)
	var competition := str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[to]).get("competition_id", ""))
	assert_true(MarketRegistration.selectable(player, competition),
		"a mover reads as cup-tied")


func test_the_move_verb_keeps_both_clubs_lines() -> void:
	var script: Script = load("res://tools/market_sim/move.gd")
	var run: Dictionary = script.run({"midseason": "1", "clubs": "20", "seed": "7054"})
	assert_true(bool(run.get("ok", false)), "the isolated move run refused: %s" % str(run))
	assert_eq(int((run.get("clubs", []) as Array).size()), 2,
		"the isolated move did not hold two club lines")
	assert_true(not (run.get("history", []) as Array).is_empty(),
		"the isolated move wrote no history")
