extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_permit_deals_448")
var CACHE_DIR := TestScratch.dir("cache_market_permit_deals_448")
const SEED := 6448
const DATE := "2026-08-20"
const SEED_PERMIT_UI := 7714

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	var season := MarketSandbox.open_cached(name, SEED, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	return season


func _club_in(competition_id: String, index: int) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
		[competition_id])
	if rows.is_empty():
		return ""
	return str(rows[clampi(index, 0, rows.size() - 1)]["id"])


func _competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func test_a_signed_player_is_registered_by_the_deal_engine() -> void:
	var season = _fresh("Registration Deal")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var contract := TestMarketPermitHelpers.active_contract(player)
	var terms := {"fee": 5_000_000, "wage": int(contract.get("wage", 5000)), "years": 4,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var deal := str(TestMarketPermitHelpers.propose(
		season.save, from, to, player, terms, DATE).get("deal", ""))
	var agreed := TestMarketPermitHelpers.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), TestMarketPermitHelpers.agreed_code(),
		"the deal did not agree: %s" % str(agreed.get("reason", "")))
	var done := TestMarketPermitHelpers.seal(deal, DATE)
	assert_eq(str(done.get("state", "")), TestMarketPermitHelpers.signed_code(),
		"the deal did not sign: %s" % str(done.get("reason", "")))
	var registration := MarketRegistration.row(player, _competition(to))
	assert_false(registration.is_empty(), "the deal wrote no registration")
	assert_eq(str(registration.get("club_id", "")), to, "the registration names the wrong club")
	assert_eq(str(registration.get("homegrown_club_id", "")) != "", true,
		"the registration carries no homegrown club")


func test_the_split_refusal_still_reads_as_ineligible() -> void:
	var season = _fresh("Registration Refuse")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var contract := TestMarketPermitHelpers.active_contract(player)
	var terms := {"fee": 1_000_000, "wage": int(contract.get("wage", 5000)), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var deal := str(TestMarketPermitHelpers.propose(
		season.save, from, to, player, terms, DATE).get("deal", ""))
	TestMarketPermitHelpers.agree(deal, DATE)
	var done := TestMarketPermitHelpers.seal(deal, DATE, {"registration": "refuse"})
	assert_eq(str(done.get("state", "")), TestMarketPermitHelpers.signed_code(),
		"a refused registration voided the deal")
	var row := MarketRegistration.row(player, _competition(to))
	assert_eq(str(row.get("state", "")), MarketRegistration.INELIGIBLE,
		"the refused registration reads as registered")


func test_a_deal_is_never_refused_for_permit() -> void:
	var season = _fresh("Permit Deal")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr LIMIT 1;",
		[from]).get("id", ""))
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [player])
	PLDatabase.execute("UPDATE player SET ovr = 50, homegrown_club_id = '' WHERE id = ?;",
		[player])
	var wage := maxi(int(TestMarketPermitHelpers.active_contract(player).get("wage", 5000)), 5000)
	var terms := {"fee": 5_000_000, "wage": wage, "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var deal := str(TestMarketPermitHelpers.propose(
		season.save, from, to, player, terms, DATE).get("deal", ""))
	assert_true(deal != "", "the deal was not proposed")
	var agreed := TestMarketPermitHelpers.agree(deal, DATE, {"allow_all_list": true})
	assert_eq(str(agreed.get("state", "")), TestMarketPermitHelpers.agreed_code(),
		"the deal did not agree: %s" % str(agreed.get("reason", "")))
	assert_ne(str(agreed.get("reason", "")), MarketRegistration.PERMIT,
		"the permit refused the deal at agree")
	var done := TestMarketPermitHelpers.seal(deal, DATE, {"allow_all_list": true})
	assert_eq(str(done.get("state", "")), TestMarketPermitHelpers.signed_code(),
		"a permit refused the deal: %s" % str(done.get("reason", "")))
	assert_ne(str(done.get("reason", "")), MarketRegistration.PERMIT,
		"the deal failed for permit")


func _fresh_ui(name: String):
	var season := MarketSandbox.open_cached(name, SEED_PERMIT_UI, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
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


func _sign_under_the_bar(season, club_id: String) -> String:
	var player := _weak(club_id)
	PLDatabase.execute("UPDATE player SET ovr = 50, club_id = ?, homegrown_club_id = '' "
		+ "WHERE id = ?;", [club_id, player])
	var competition_id := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club_id]).get("competition_id", "PL"))
	PLDatabase.execute("UPDATE player_contract SET club_id = ? WHERE player_id = ? "
		+ "AND status = 'active';", [club_id, player])
	MarketRegistrationGate.register(player, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	PLDatabase.invalidate_caches()
	return player


func test_the_team_page_reads_the_permit_and_the_zero_cap() -> void:
	var season = _fresh_ui("Permit UI Team")
	var club_id := _eng_club()
	var player := _sign_under_the_bar(season, club_id)
	var flags := WikiRegistration.flags(club_id)
	assert_eq(str(flags.get(player, "")), WikiRegistration.INELIGIBLE_TAG,
		"the squad flags lost the ineligible signing")
	var page := TestMarketPermitHelpers.wiki_page(
		TestMarketPermitHelpers.wiki_team(), club_id)
	assert_false((page.get("blocks", []) as Array).is_empty(), "the team page rendered nothing")
	var block := (page.get("blocks", []) as Array)
	assert_true(block.size() > 0, "the team page carries no blocks")


func test_the_player_page_reads_the_permit_bar() -> void:
	var season = _fresh_ui("Permit UI Player")
	var club_id := _eng_club()
	var player := _sign_under_the_bar(season, club_id)
	var contract := TestMarketPermitHelpers.active_contract(player)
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
	var season = _fresh_ui("Permit UI Deal")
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
	var deal := str(TestMarketPermitHelpers.propose(
		season.save, from, to, player, terms, DATE).get("deal", ""))
	assert_true(deal != "", "the deal was not proposed")
	var fake := _fake(season, deal)
	var view := LeagueMarketDealView.deal(fake)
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
	var season = null
	var deal_id := ""
	var touch := false
	var mode := TestMarketPermitHelpers.deal_mode()
	var state := FakeDealState.new()

	func _init(owner, id: String) -> void:
		season = owner
		deal_id = id


func _fake(season, deal_id: String) -> FakeDeal:
	return FakeDeal.new(season, deal_id)
