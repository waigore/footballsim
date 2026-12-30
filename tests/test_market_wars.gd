extends GdToolsTest

const DATE := "2026-08-20"
const SEED := 6150

var opened: Array = []

func before_all() -> void:
	TestMarketFixture.open("market_wars_613")
	opened.clear()

func after_all() -> void:
	TestMarketFixture.close_all(opened)

func _fresh(name: String):
	var season := TestMarketFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season

func _club(index: int) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET ?;",
		[index]).get("id", ""))

func _player_at(club_id: String, index: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1 OFFSET ?;",
		[club_id, index]).get("id", ""))

func _terms(player_id: String, fee: int) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var current := int(contract.get("wage", 0))
	var worth := MarketValuation.value(PLRepositoryPlayers.shared().player(player_id), contract, DATE)
	return {"kind": MarketDeals.PERMANENT, "fee": fee,
		"wage": maxi(current, MarketValuation.weekly_wage(worth, current)), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
		"clause_met": 1 if MarketAttribution.clause_met(player_id, fee) else 0}

func _open(season, buyer: String, player: String, fee: int = 6_000_000) -> Dictionary:
	return MarketWars.open(season.save, buyer, player, _terms(player, fee), DATE)

func test_a_meaningful_bid_opens_and_joins_one_war() -> void:
	var season = _fresh("War Open")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	assert_eq(str(opened_war.get("state", "")), MarketWars.OPEN, "the war did not open")
	var war_id := str(opened_war.get("war", ""))
	assert_eq(MarketWars.bids(war_id, true).size(), 1, "the opening bid is missing")
	assert_eq(MarketWars.open_for_club(seller).size(), 1, "the seller's live war is missing")
	assert_eq(MarketWars.open_for_club(_club(1)).size(), 1, "the buyer's live war is missing")
	assert_eq(MarketWars.open_for_club(""), [], "an empty club read a live war")
	var joined := _open(season, _club(2), player, 7_000_000)
	assert_eq(str(joined.get("action", "")), "joined", "a second war opened for the same player")
	assert_eq(MarketWars.bids(war_id, true).size(), 2, "the join was not recorded")
	var again := _open(season, _club(3), player, 8_000_000)
	assert_eq(str(again.get("action", "")), "joined", "open was not idempotent")
	assert_eq(MarketWars.bids(war_id, true).size(), 3, "the third bidder did not join")

func test_the_open_board_names_the_player_seller_lead_and_bid_count() -> void:
	var season = _fresh("War Board")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	MarketWars.join(war_id, _club(2), _terms(player, 9_000_000), DATE)
	var board := MarketWarRecords.open_board(season.save.season_index(), 8)
	assert_false(board.is_empty(), "the open board is empty")
	var found: Dictionary = {}
	for row in board:
		if str(row.get("id", "")) == war_id:
			found = row
	assert_false(found.is_empty(), "the fresh war is missing from the board")
	assert_eq(str(found.get("player_name", "")), PLRepositoryPlayers.shared().player_name(player),
		"the board lost the player name")
	assert_eq(str(found.get("seller_name", "")), PLRepositoryPlayers.shared().club_name(seller),
		"the board lost the seller name")
	assert_eq(int(found.get("bidders", 0)), 2, "the board lost a live bidder")
	assert_eq(int(found.get("lead", 0)), 9_000_000, "the board lost the leading fee")


func test_the_recent_board_returns_a_closed_war_by_its_close_date() -> void:
	var season = _fresh("War Recent Board")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	MarketWars.collapse(war_id, DATE, "probe")
	var recent := MarketWarRecords.recent_board(season.save.season_index(), DATE, 8)
	var found: Dictionary = {}
	for row in recent:
		if str(row.get("id", "")) == war_id:
			found = row
	assert_false(found.is_empty(), "the closed war is missing from the recent board")
	assert_eq(str(found.get("player_name", "")), PLRepositoryPlayers.shared().player_name(player),
		"the recent board lost the player name")
	assert_eq(str(found.get("seller_name", "")), PLRepositoryPlayers.shared().club_name(seller),
		"the recent board lost the seller name")


func test_the_board_readers_stay_empty_before_the_tables_exist() -> void:
	var season = _fresh("War Board Empty")
	var index = season.save.season_index()
	var save_path := PLDatabase.current_path()
	PLDatabase.close()
	var empty_dir := TestScratch.dir("market_board_empty_613")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(empty_dir))
	var empty := empty_dir.path_join("empty.sqlite")
	var file := FileAccess.open(empty, FileAccess.WRITE)
	assert_not_null(file, "the empty board database was not created")
	if file == null:
		return
	file.close()
	assert_true(PLDatabase.open_path(empty), "the empty board database did not open")
	assert_true(MarketWarRecords.open_board(index, 5).is_empty(),
		"an empty board returned open wars")
	assert_true(MarketWarRecords.recent_board(index, DATE, 5).is_empty(),
		"an empty board returned recent wars")
	assert_true(MarketDealRecords.signed_movers(index, 5).is_empty(),
		"an empty board returned signed movers")
	assert_true(MarketDealRecords.free_agents(5).is_empty(),
		"an empty board returned free agents")
	assert_true(PLDatabase.open_path(save_path), "the market save did not reopen")
	PLDatabase.invalidate_caches()


func test_open_wars_persist_across_a_restore() -> void:
	var season = _fresh("War Persist")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	TestSeasonMint.snapshot(season, TestMarketFixture.save_dir(), "war_persist.sqlite")
	var restored := TestSeasonMint.restore(TestMarketFixture.save_dir(), "War Persist Again",
		"war_persist.sqlite")
	assert_not_null(restored, "the war save did not restore")
	opened.append(restored)
	assert_false(MarketWars.live_for(player).is_empty(), "the live war did not survive the save")
	assert_eq(MarketWars.bids(war_id, true).size(), 1, "the persisted bid is missing")

func test_raise_and_withdraw_move_a_bid() -> void:
	var season = _fresh("War Raise")
	var player := _player_at(_club(0))
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	MarketWars.join(war_id, _club(2), _terms(player, 7_000_000), DATE)
	var before := int(MarketWarRecords.active_bid(war_id, _club(1)).get("fee", 0))
	MarketWars.raise(war_id, _club(1), {"fee": before + 1_000_000}, DATE)
	var after := int(MarketWarRecords.active_bid(war_id, _club(1)).get("fee", 0))
	assert_gt(after, before, "the raise did not lift the bid")
	MarketWars.withdraw(war_id, _club(2), DATE, "probe")
	var withdrawn := MarketWarRecords.active_bid(war_id, _club(2))
	assert_true(withdrawn.is_empty(), "the withdrawn bid is still active")
	var events := MarketWars.events(war_id)
	assert_gte(events.size(), 4, "the timeline lost a step")

func test_resolve_signs_the_winner_through_the_deal_path() -> void:
	var season = _fresh("War Resolve")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	MarketWars.join(war_id, _club(2), _terms(player, 8_000_000), DATE)
	var war := MarketWars.load_war(war_id)
	MarketWars.resolve(war_id, str(war.get("closes_on", DATE)))
	var final := MarketWars.load_war(war_id)
	assert_ne(str(final.get("state", "")), MarketWars.OPEN, "the eve left the war open")
	if str(final.get("state", "")) == MarketWars.SETTLED:
		var deal := MarketDealRecords.load(str(final.get("winner_deal_id", "")))
		assert_false(deal.is_empty(), "the winner wrote no deal")
		assert_eq(str(deal.get("war_id", "")), war_id, "the deal does not carry its war")
		assert_eq(str(deal.get("state", "")), MarketDealRecords.SIGNED, "the winner did not sign")
		assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
			[player]).get("club_id", "")), str(deal.get("to_club_id", "")),
			"the winner did not move the player")

func test_a_club_cap_refuses_and_never_writes_a_same_day_deal() -> void:
	var season = _fresh("War Cap")
	var seller := _club(0)
	var buyer := _club(1)
	for i in range(3):
		var player := _player_at(seller, i)
		var out := _open(season, buyer, player)
		assert_eq(str(out.get("state", "")), MarketWars.OPEN, "a capped opening failed early")
	var deals := int(PLDatabase.row("SELECT COUNT(*) AS n FROM deal;").get("n", 0))
	var refused := _open(season, buyer, _player_at(seller, 3))
	assert_false(bool(refused.get("ok", false)), "the fourth live bid was allowed")
	assert_eq(str(refused.get("reason", "")), "club_cap", "the cap refusal is unnamed")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM deal;").get("n", 0)), deals,
		"a cap hit fell back to a same-day seal")

func test_committed_money_nets_off_the_budget() -> void:
	var season = _fresh("War Budget")
	var buyer := _club(1)
	var before := MarketNeeds.budget(buyer)
	var out := _open(season, buyer, _player_at(_club(0), 0))
	assert_eq(str(out.get("state", "")), MarketWars.OPEN, "the war did not open")
	assert_gt(MarketWars.committed(buyer), 0, "the bid promised no money")
	assert_lt(MarketNeeds.budget(buyer), before, "the budget ignored the committed bid")

func test_a_block_carries_a_player_veto_for_every_buyer() -> void:
	var season = _fresh("War Block")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	var war := MarketWars.load_war(war_id)
	var window_id := str(war.get("window_id", ""))
	var blocked := MarketWars.block(war_id, DATE)
	assert_eq(str(blocked.get("state", "")), MarketWars.BLOCKED, "the block did not land")
	assert_true(MarketWars.blocked(player, window_id), "the player veto was not written")
	var deal := str(MarketDeals.propose(season.save, seller, _club(4), player,
		_terms(player, 6_000_000), DATE).get("deal", ""))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.BLOCKED,
		"a blocked player could sign with another buyer")

func test_the_seller_matrix_excludes_wage_and_reads_the_derby() -> void:
	var weights := MarketWarMatrix.weights("seller")
	assert_false(weights.has("wage"), "the seller matrix still reads a wage")
	assert_true(PreMatchCopy.derby("ENG-MUN1", "ENG-MCI1"), "the English derby is not read")
	assert_false(PreMatchCopy.derby("ESP-RMA", "ESP-ATM"), "a Spanish pair reads as a derby")
	assert_true(MarketWarMatrix.meaningful({"fee": 5_000_000}, _club(1), ""),
		"the meaningful fee threshold is not five million")
	assert_false(MarketWarMatrix.meaningful({"fee": 4_000_000}, _small_buyer(), ""),
		"a small fee opened a war for a small club")
	assert_true(MarketWarMatrix.meaningful({"fee": 1, "clause_met": 1}, _club(1), ""),
		"a clause-met bid is not meaningful")
	assert_true(MarketWarMatrix.meaningful(
		{"fee": 1, "kind": "loan", "obligation_kind": "obligation"}, _club(1), ""),
		"a loan obligation is not meaningful")
	assert_false(MarketWarMatrix.meaningful({"fee": 1}, "", ""),
		"an empty buyer still reads as meaningful")

func test_force_settles_a_chosen_bid() -> void:
	var season = _fresh("War Force")
	var player := _player_at(_club(0))
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	MarketWars.join(war_id, _club(2), _terms(player, 8_000_000), DATE)
	var bid_id := str(MarketWarRecords.active_bid(war_id, _club(2)).get("id", ""))
	var forced := MarketWars.force(war_id, bid_id, DATE)
	assert_true(bool(forced.get("ok", false)) or str(forced.get("state", "")) != MarketWars.OPEN,
		"force left the war open: %s" % str(forced))
	var final := MarketWars.load_war(war_id)
	assert_ne(str(final.get("state", "")), MarketWars.OPEN, "force did not close the war")
	assert_eq(str(final.get("god", "")), "force", "force did not mark the war")

func test_withdrawing_the_last_bid_collapses_the_war() -> void:
	var season = _fresh("War Collapse")
	var player := _player_at(_club(0))
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	var out := MarketWars.withdraw(war_id, _club(1), DATE, "alone")
	assert_eq(str(out.get("state", "")), MarketWars.COLLAPSED, "the last withdraw did not collapse")
	assert_true(MarketWars.bids(war_id, true).is_empty(), "a collapsed war still has active bids")

func test_raise_with_no_active_bid_joins() -> void:
	var season = _fresh("War Raise Join")
	var player := _player_at(_club(0))
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	var joined := MarketWars.raise(war_id, _club(2), _terms(player, 7_500_000), DATE)
	assert_eq(str(joined.get("action", "")), "joined", "raise did not join a new bidder")
	assert_eq(MarketWars.bids(war_id, true).size(), 2, "the raise-join lost a bid")

func test_due_resolves_a_war_on_its_close_day() -> void:
	var season = _fresh("War Due")
	var player := _player_at(_club(0))
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	var war := MarketWars.load_war(war_id)
	var closes := str(war.get("closes_on", DATE))
	MarketWars._due_key = ""
	var first := MarketWars.due(season.save, closes)
	assert_true(bool(first.get("ok", false)), "due refused the close day")
	assert_gte(int(first.get("resolved", 0)), 1, "due resolved no war")
	var final := MarketWars.load_war(war_id)
	assert_ne(str(final.get("state", "")), MarketWars.OPEN, "due left the war open")
	var again := MarketWars.due(season.save, closes)
	assert_true(bool(again.get("skipped", false)), "due did not skip a second pass")

func test_bidder_score_ranks_an_active_bid() -> void:
	var season = _fresh("War Score")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	var war := MarketWars.load_war(war_id)
	var bid := MarketWarRecords.active_bid(war_id, _club(1))
	var score := MarketWarMatrix.bidder_score(war, bid)
	assert_gt(score, 0.0, "the bidder score stayed at zero")
	var ranked := MarketWarMatrix.rank(war, MarketWars.bids(war_id))
	assert_eq(ranked.size(), 1, "rank dropped the active bid")
	assert_true(float((ranked[0] as Dictionary).get("seller_score", 0.0)) > 0.0,
		"rank wrote no seller score")
	assert_eq(MarketWarMatrix._bid_fee({"kind": "loan"},
		{"obligation_kind": "obligation", "buy_fee": 9, "loan_fee": 1}), 9,
		"an obligation loan fee is not the buy fee")
	assert_eq(MarketWarMatrix._bid_fee({"kind": "loan"},
		{"obligation_kind": "none", "loan_fee": 4}), 4,
		"a loan fee is not the loan fee")
	assert_eq(MarketWarMatrix._country(""), "", "an empty club still has a country")
	assert_false(MarketWarMatrix._derby("", _club(1)), "an empty seller is a derby")

func _small_buyer() -> String:
	return str(PLDatabase.row(
		"SELECT f.club_id FROM club_finance f JOIN club c ON c.id = f.club_id "
		+ "WHERE c.competition_id = 'PL' ORDER BY f.reputation ASC, f.club_id LIMIT 1;",
		[]).get("club_id", ""))

func test_the_season_settle_collapses_every_open_war() -> void:
	var season = _fresh("War Settle")
	var seller := _club(0)
	var player := _player_at(seller)
	var war_id := str(_open(season, _club(1), player).get("war", ""))
	assert_eq(str(MarketWars.load_war(war_id).get("state", "")), MarketWars.OPEN,
		"the war did not open")
	TestSeasonMint.mark_finished(season)
	SeasonSettle.apply(season)
	var collapsed := MarketWars.load_war(war_id)
	assert_eq(str(collapsed.get("state", "")), MarketWars.COLLAPSED,
		"the season settle left the war open")
	var reasons: Array = []
	for event in MarketWars.events(war_id):
		reasons.append(str((event as Dictionary).get("detail", "")))
	assert_true(reasons.has("season_end"), "the settle collapse carried no reason")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_war WHERE state = 'open';").get("n", 0)), 0,
		"an open war survived the settle")

func _news_count(kind: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE kind = ?;", [kind]).get("n", 0))

func test_every_war_step_writes_one_feed_item() -> void:
	var season = _fresh("War News Kinds")
	var player := _player_at(_club(0))
	var war_id := str(_open(season, _club(1), player).get("war", ""))
	assert_eq(_news_count(MarketNews.INTEREST_OPEN), 1, "the opening bid wrote no headline")
	MarketWars.join(war_id, _club(2), _terms(player, 7_000_000), DATE)
	assert_eq(_news_count(MarketNews.BID_RAISED), 1, "a join wrote no headline")
	MarketWars.raise(war_id, _club(1), {"fee": 9_500_000}, DATE)
	assert_eq(_news_count(MarketNews.BID_RAISED), 2, "a raise wrote no headline")
	MarketWars.withdraw(war_id, _club(2), DATE, "probe")
	assert_eq(_news_count(MarketNews.BID_WITHDRAWN), 1, "a withdrawal wrote no headline")
	var closes := str(MarketWars.load_war(war_id).get("closes_on", DATE))
	MarketWars.resolve(war_id, closes)
	assert_eq(str(MarketWars.load_war(war_id).get("state", "")), MarketWars.SETTLED,
		"the resolve did not settle the war")
	assert_eq(_news_count(MarketNews.WAR_RESOLVED), 1, "a resolved war wrote no headline")
	var solo := str(_open(season, _club(4), _player_at(_club(3))).get("war", ""))
	MarketWars.withdraw(solo, _club(4), DATE, "alone")
	assert_eq(_news_count(MarketNews.WAR_COLLAPSED), 1, "a collapse wrote no headline")
	var blocked := str(_open(season, _club(6), _player_at(_club(5))).get("war", ""))
	MarketWars.block(blocked, DATE)
	assert_eq(_news_count(MarketNews.WAR_BLOCKED), 1, "a block wrote no headline")
	var force_player := _player_at(_club(7))
	var force_war := str(_open(season, _club(8), force_player).get("war", ""))
	var bid := str(MarketWarRecords.active_bid(force_war, _club(8)).get("id", ""))
	MarketWars.force(force_war, bid, DATE)
	assert_eq(_news_count(MarketNews.FORCED), 1, "a forced winner wrote no headline")

func test_a_resolved_war_writes_one_headline_not_a_deal_line() -> void:
	var season = _fresh("War One Headline")
	var player := _player_at(_club(0))
	var war_id := str(_open(season, _club(1), player).get("war", ""))
	MarketWars.join(war_id, _club(2), _terms(player, 8_000_000), DATE)
	var closes := str(MarketWars.load_war(war_id).get("closes_on", DATE))
	MarketWars.resolve(war_id, closes)
	var war := MarketWars.load_war(war_id)
	assert_eq(str(war.get("state", "")), MarketWars.SETTLED, "the resolve did not settle")
	var deal_id := str(war.get("winner_deal_id", ""))
	var rows := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE deal_id = ?;", [deal_id]).get("n", 0))
	assert_eq(rows, 0, "the winning deal wrote a second headline beside its war")
	var war_rows := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE war_id = ? AND kind = ?;",
		[war_id, MarketNews.WAR_RESOLVED]).get("n", 0))
	assert_eq(war_rows, 1, "a resolved war wrote no single headline")
	MarketNews.on_state(deal_id, MarketDealRecords.SIGNED, closes)
	var after := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE deal_id = ?;", [deal_id]).get("n", 0))
	assert_eq(after, 0, "on_state reused the winning deal as a plain signing")

func test_every_war_feed_row_opens_the_war_sheet() -> void:
	var season = _fresh("War Doors")
	var player := _player_at(_club(0))
	var war_id := str(_open(season, _club(1), player).get("war", ""))
	MarketWars.join(war_id, _club(2), _terms(player, 7_500_000), DATE)
	var closes := str(MarketWars.load_war(war_id).get("closes_on", DATE))
	MarketWars.resolve(war_id, closes)
	var feed := MarketNews.feed()
	assert_gt(feed.size(), 0, "the war season wrote no feed rows")
	var war_rows := 0
	for item in LeagueNewsSheet.new().layout(Vector2(1600, 900), {"feed": feed, "count": feed.size()}):
		if str(item.get("kind", "")) != "market_row":
			continue
		var row: Dictionary = item["row"]
		var row_war := str(row.get("war_id", ""))
		if row_war == "":
			assert_eq(str(item["id"]), "deal:" + str(row.get("deal_id", "")),
				"a deal feed row lost its deal door")
			continue
		assert_eq(str(item["id"]), "war:" + row_war, "a war feed row is not a war door")
		war_rows += 1
	assert_gt(war_rows, 0, "the news sheet drew no war row")

func test_the_continue_digest_lists_live_and_newly_resolved_wars() -> void:
	var season = _fresh("War Digest")
	var player := _player_at(_club(0))
	var war_id := str(_open(season, _club(1), player).get("war", ""))
	var today := MarketNews.digest(DATE)
	assert_lte(today.size(), MarketNews.DIGEST_ROWS, "the digest passed its row budget")
	var opened_kind := ""
	for item in today:
		if str((item as Dictionary).get("war_id", "")) == war_id:
			opened_kind = str(item.get("kind", ""))
	assert_eq(opened_kind, MarketNews.INTEREST_OPEN,
		"the open day digest lost the war's own headline")
	var later := "2026-08-21"
	var closes := str(MarketWars.load_war(war_id).get("closes_on", DATE))
	assert_true(closes >= later, "the war closed before the probe day")
	var live := {}
	for item in MarketNews.digest(later):
		if str((item as Dictionary).get("war_id", "")) == war_id:
			live[str(item.get("kind", ""))] = str(item.get("headline", ""))
	assert_true(live.has(MarketNews.WAR_LIVE), "a later Continue day lost the live war")
	assert_true(str(live.get(MarketNews.WAR_LIVE, "")) != "",
		"the live war row has no headline")
	MarketWars.join(war_id, _club(2), _terms(player, 8_000_000), DATE)
	MarketWars.resolve(war_id, closes)
	assert_eq(str(MarketWars.load_war(war_id).get("state", "")), MarketWars.SETTLED,
		"the resolve did not settle the war")
	var kinds := {}
	for item in MarketNews.digest(closes):
		if str((item as Dictionary).get("war_id", "")) == war_id:
			kinds[str(item.get("kind", ""))] = true
	assert_true(kinds.has(MarketNews.WAR_RESOLVED), "the resolve day lost the war headline")
	assert_false(kinds.has(MarketNews.WAR_LIVE), "a settled war is still listed live")


func test_the_digest_caps_live_wars_and_orders_them() -> void:
	var season = _fresh("War Digest Cap")
	var war_ids: Array = []
	for i in range(14):
		var seller := _club(i)
		var buyer := _club((i + 1) % 20)
		if buyer == seller:
			buyer = _club((i + 2) % 20)
		war_ids.append(str(_open(season, buyer, _player_at(seller, 0), 6_000_000 + i * 1000).get(
			"war", "")))
	assert_eq(war_ids.size(), 14, "the probe wars did not all open")
	assert_true(MarketNews._newest_first({"date": "2026-08-22", "id": 1},
		{"date": "2026-08-21", "id": 9}), "a later date did not sort first")
	assert_true(MarketNews._newest_first({"date": "2026-08-21", "id": 9},
		{"date": "2026-08-21", "id": 2}), "a higher id on the same day did not sort first")
	assert_false(MarketNews._newest_first({"date": "2026-08-20", "id": 1},
		{"date": "2026-08-21", "id": 1}), "an earlier date sorted first")
	var later := "2026-08-21"
	var digest := MarketNews.digest(later)
	assert_eq(digest.size(), MarketNews.DIGEST_ROWS, "the digest did not cap live wars")
	var skipped := MarketNews._live(later, {str(war_ids[0]): true})
	for item in skipped:
		assert_ne(str((item as Dictionary).get("war_id", "")), str(war_ids[0]),
			"a seen war still landed in the live rows")


func test_a_live_war_refuses_a_bilateral_deal() -> void:
	var season = _fresh("War Excludes Bargain")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	assert_eq(str(opened_war.get("state", "")), MarketWars.OPEN, "the war did not open")
	var buyer := _club(3)
	var cash := MarketFinance.cash(buyer)
	var deal := str(MarketDeals.propose(season.save, seller, buyer, player,
		_terms(player, 6_000_000), DATE).get("deal", ""))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_false(bool(agreed.get("ok", false)), "a bilateral deal bypassed the live war")
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.LIVE_WAR,
		"the refusal does not name the live war")
	assert_eq(MarketFinance.cash(buyer), cash, "a refused deal moved cash")
	assert_false(MarketWars.live_for(player).is_empty(), "the refusal closed the war")

func test_a_live_deal_refuses_a_new_war() -> void:
	var season = _fresh("War Deal First")
	var seller := _club(0)
	var player := _player_at(seller)
	var deal := str(MarketDeals.propose(season.save, seller, _club(1), player,
		_terms(player, 6_000_000), DATE).get("deal", ""))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED,
		"the deal did not go live: %s" % str(agreed.get("reason", "")))
	var out := _open(season, _club(2), player)
	assert_false(bool(out.get("ok", false)), "a war opened over a live deal")
	assert_eq(str(out.get("reason", "")), MarketDealRules.LIVE_DEAL,
		"the refusal does not name the live deal")
	assert_true(MarketWars.live_for(player).is_empty(), "a refused war was stored")

func test_a_war_winner_keeps_one_headline() -> void:
	var season = _fresh("War Headline")
	var seller := _club(0)
	var player := _player_at(seller)
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	MarketWars.join(war_id, _club(2), _terms(player, 6_500_000), DATE)
	var war := MarketWars.load_war(war_id)
	MarketWars.resolve(war_id, str(war.get("closes_on", DATE)))
	var final := MarketWars.load_war(war_id)
	assert_eq(str(final.get("state", "")), MarketWars.SETTLED,
		"the war did not settle: %s" % str(final.get("state", "")))
	var deal := MarketDealRecords.load(str(final.get("winner_deal_id", "")))
	assert_eq(str(deal.get("war_id", "")), war_id, "the winner deal lost its war")
	assert_eq(str(deal.get("state", "")), MarketDealRecords.SIGNED, "the winner did not sign")
	var doubled := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE deal_id = ? AND kind IN ('signed', 'forced');",
		[str(final.get("winner_deal_id", ""))]).get("n", 0))
	assert_eq(doubled, 0, "a war winner wrote a second headline")
	var headlines := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE war_id = ? AND kind = ?;",
		[war_id, MarketNews.WAR_RESOLVED]).get("n", 0))
	assert_eq(headlines, 1, "the war wrote no single resolved headline")

func test_war_guards_refuse_without_side_effects() -> void:
	var season = _fresh("War Guards")
	var player := _player_at(_club(0))
	var incomplete := MarketWars.open(season.save, "", player, _terms(player, 6_000_000), DATE)
	assert_false(bool(incomplete.get("ok", true)), "an empty buyer opened a war")
	assert_eq(str(incomplete.get("reason", "")), "terms_incomplete",
		"the incomplete open is unnamed")
	assert_eq(str(MarketWars.join("war:missing", _club(1), _terms(player, 6_000_000), DATE)
		.get("reason", "")), "war_closed", "a missing war still joined")
	assert_eq(str(MarketWars.withdraw("war:missing", _club(1), DATE).get("reason", "")),
		"no_war", "a missing withdraw is unnamed")
	assert_eq(MarketWars.collapse_open(""), 0, "an empty collapse day closed wars")
	assert_eq(int(MarketWars.due(season.save, "").get("resolved", -1)), 0,
		"an empty due day resolved wars")
	assert_eq(str(MarketWars.force("war:missing", "bid:missing", DATE).get("reason", "")),
		"war_closed", "a missing force is unnamed")
	var opened_war := _open(season, _club(1), player)
	var war_id := str(opened_war.get("war", ""))
	MarketWars.collapse(war_id, DATE, "probe")
	assert_eq(str(MarketWars.raise(war_id, _club(2), _terms(player, 7_000_000), DATE)
		.get("reason", "")), "war_closed", "a collapsed war still raised")
	assert_eq(str(MarketWars.block(war_id, DATE).get("reason", "")), "war_closed",
		"a collapsed war still blocked")
	assert_eq(str(MarketWars.force(war_id, "bid:missing", DATE).get("reason", "")),
		"war_closed", "a collapsed force is unnamed")
	assert_eq(str(MarketWars.resolve(war_id, DATE).get("state", "")), MarketWars.COLLAPSED,
		"resolve reopened a collapsed war")
	var other := _player_at(_club(0), 1)
	var live := _open(season, _club(2), other)
	var live_id := str(live.get("war", ""))
	assert_eq(str(MarketWars.force(live_id, "bid:missing", DATE).get("reason", "")),
		"no_bid", "a missing bid still forced")
	MarketWars.withdraw(live_id, _club(2), DATE, "alone")
	assert_eq(str(MarketWars.withdraw(live_id, _club(2), DATE).get("state", "")),
		MarketWars.COLLAPSED, "a second withdraw on an empty war drifted")


func test_war_bids_derive_clause_met_on_open_join_and_raise() -> void:
	var season = _fresh("War Clause Met")
	var seller := _club(0)
	var player := _player_at(seller)
	PLDatabase.execute(
		"UPDATE player_contract SET release_clause = 1000000 WHERE player_id = ? "
		+ "AND status = 'active';", [player])
	var open_terms := _terms(player, 400_000)
	open_terms["clause_met"] = 1
	var opened_war := MarketWars.open(season.save, _club(1), player, open_terms, DATE)
	var war_id := str(opened_war.get("war", ""))
	assert_true(war_id != "", "the clause war did not open: %s" % str(opened_war))
	assert_eq(int(MarketWarRecords.active_bid(war_id, _club(1)).get("clause_met", -1)), 0,
		"an opening below-clause bid kept a stale clause_met")
	var join_terms := _terms(player, 500_000)
	join_terms["clause_met"] = 1
	var joined := MarketWars.join(war_id, _club(2), join_terms, DATE)
	assert_eq(str(joined.get("action", "")), "joined", "the second club did not join")
	assert_eq(int(MarketWarRecords.active_bid(war_id, _club(2)).get("clause_met", -1)), 0,
		"a joining below-clause bid kept a stale clause_met")
	MarketWars.raise(war_id, _club(1), {"fee": 1_200_000}, DATE)
	var raised := MarketWarRecords.active_bid(war_id, _club(1))
	assert_eq(int(raised.get("fee", 0)), 1_200_000, "the raise did not move the fee")
	assert_eq(int(raised.get("clause_met", -1)), 1,
		"a raise to the clause did not recompute clause_met")
	MarketWars.raise(war_id, _club(2), {"fee": 900_000, "clause_met": 1}, DATE)
	assert_eq(int(MarketWarRecords.active_bid(war_id, _club(2)).get("clause_met", -1)), 0,
		"a raise below the clause kept a stale clause_met")
