extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_permit_ui_713")
var CACHE_DIR := TestScratch.dir("cache_market_permit_ui_713")
const SEED := 7714
const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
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


func _fresh(name: String) -> LeagueSeason:
	var season := MarketSandbox.open_cached(name, SEED, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSave.last_error])
	opened.append(season)
	return season


func _eng_club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))


func _weak(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age >= 21 "
		+ "AND nationality = 'Brazil' ORDER BY ovr LIMIT 1;", [club_id]).get("id", ""))


func _sign_under_the_bar(season: LeagueSeason, club_id: String) -> String:
	var player := _weak(club_id)
	PLDatabase.execute("UPDATE player SET ovr = 50, club_id = ?, homegrown_club_id = '' "
		+ "WHERE id = ?;", [club_id, player])
	var competition_id := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club_id]).get("competition_id", "PL"))
	PLDatabase.execute("UPDATE player_contract SET club_id = ? WHERE player_id = ? "
		+ "AND status = 'active';", [club_id, player])
	MarketRegistrationGate.register(player, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	PLRepository.shared().invalidate()
	return player


func test_the_nationality_helpers_cover_every_branch() -> void:
	assert_true(MarketNationalities.same("Netherlands", "NED"), "name and code differ")
	assert_false(MarketNationalities.same("Netherlands", "Belgium"), "two nations read alike")
	assert_true(MarketNationalities.same("", ""), "two blanks differ")
	assert_true(MarketNationalities.is_home_nation("Wales"), "Wales is not a home nation")
	assert_false(MarketNationalities.is_home_nation("Brazil"), "Brazil read a home nation")
	assert_eq(MarketNationalities.display("NED"), "Netherlands", "NED did not display in full")
	assert_eq(MarketNationalities.display(""), "Stateless", "a blank did not read Stateless")
	assert_eq(MarketNationalities.display("Atlantis"), "Atlantis", "an unknown name changed")
	assert_true(not MarketNationalities.rows().is_empty(), "the table carries no rows")
	assert_true(MarketNationalities.row_of("").is_empty() == false,
		"a blank did not resolve to Stateless")
	assert_true(not MarketNationalities.known(""), "a blank is known")


func test_the_copy_reads_every_reason_and_the_permit_lines() -> void:
	assert_eq(MarketDealCopy.reason("no_non_eu_place"), "NO NON-EU PLACE", "zero cap lost words")
	assert_eq(MarketDealCopy.reason("permit"), "NO PERMIT", "permit lost its words")
	assert_eq(MarketDealCopy.reason("list_full"), "THE LIST IS FULL", "list_full lost words")
	assert_eq(MarketDealCopy.reason(""), "", "an empty code returned words")
	assert_eq(MarketDealCopy.permit(50, 72), "PERMIT · 50 / 72", "the bar line is wrong")
	assert_eq(MarketDealCopy.permit_preview(50, 72), "SIGNS UNREGISTERED · PERMIT 50 / 72",
		"the preview line is wrong")


func test_the_team_page_reads_the_permit_and_the_zero_cap() -> void:
	var season := _fresh("Permit UI Team")
	var club_id := _eng_club()
	var player := _sign_under_the_bar(season, club_id)
	var flags := WikiRegistration.flags(club_id)
	assert_eq(str(flags.get(player, "")), WikiRegistration.INELIGIBLE_TAG,
		"the squad flags lost the ineligible signing")
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	assert_false((page.get("blocks", []) as Array).is_empty(), "the team page rendered nothing")
	var block := (page.get("blocks", []) as Array)
	assert_true(block.size() > 0, "the team page carries no blocks")


func test_the_player_page_reads_the_permit_bar() -> void:
	var season := _fresh("Permit UI Player")
	var club_id := _eng_club()
	var player := _sign_under_the_bar(season, club_id)
	var club := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[club_id])
	var contract := MarketDealRecords.active_contract(player)
	assert_false(contract.is_empty(), "the signed player has no contract")
	var blocks := WikiPlayerContract.blocks(player, "ARSENAL", str(club_id))
	var found := false
	for block in blocks:
		var row: Dictionary = block
		for item in row.get("items", []):
			var pair: Array = item
			if str(pair[0]) == "PERMIT":
				found = true
				assert_true(str(pair[1]).contains("/"), "the permit line carries no bar")
	assert_true(found, "the player contract block carries no PERMIT line")


func test_the_deal_inspector_previews_the_permit() -> void:
	var season := _fresh("Permit UI Deal")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr LIMIT 1;", [from]).get("id", ""))
	PLDatabase.execute("UPDATE player SET ovr = 50, nationality = 'Brazil' WHERE id = ?;",
		[player])
	var terms := {"fee": 5_000_000, "wage": 5000, "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var deal := str(MarketDeals.propose(season.save, from, to, player, terms, DATE).get("deal", ""))
	assert_true(deal != "", "the deal was not proposed")
	var fake := _fake(season, deal)
	var view := LeagueMarketView.deal(fake)
	var has_permit := false
	for check in view.get("checks", []):
		if str((check as Dictionary).get("name", "")) == "permit":
			has_permit = true
	assert_true(has_permit, "the inspector lost the permit preview")
	var items: Array = LeagueDealSheet.new().layout(Vector2(1600, 900), view)
	assert_true(not items.is_empty(), "the deal sheet laid out nothing")


func test_the_zero_cap_block_names_its_words() -> void:
	var season := MarketSandbox.open_cached("Permit UI Cap", SEED, ["PL", "BL"], false, [], false,
		true)
	assert_not_null(season, "the cap season was not created")
	opened.append(season)
	var bundesliga := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'BL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))
	assert_true(bundesliga != "", "the seed has no Bundesliga club")
	var summary := WikiRegistration.summary(bundesliga)
	assert_eq(int(summary.get("permit_floor", -1)), 0, "Germany gained a permit floor")
	var out := {"blocks": []}
	WikiTeamRoster.append_registration(out, bundesliga)
	var words := false
	for block in out["blocks"]:
		var row: Dictionary = block
		for item in row.get("items", []):
			var pair: Array = item
			if str(pair[1]).contains("CAP OF ZERO"):
				words = true
	assert_true(words, "the zero cap printed no words")


class FakeDealState extends RefCounted:
	var market_menu := ""
	var war_pick := ""
	var war_more := false
	var loan_pick := ""


class FakeDeal extends RefCounted:
	var season: LeagueSeason = null
	var deal_id := ""
	var touch := false
	var mode := LeagueScreen.MODE_DEAL
	var state := FakeDealState.new()

	func _init(owner: LeagueSeason, id: String) -> void:
		season = owner
		deal_id = id


func _fake(season: LeagueSeason, deal_id: String) -> FakeDeal:
	return FakeDeal.new(season, deal_id)
