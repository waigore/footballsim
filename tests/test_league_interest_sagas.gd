extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_interest_sagas")
var CACHE_DIR := TestScratch.dir("cache_interest_sagas")
const SEED := 1680

var pristine := ""
var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_saga_pristine", "generated", "", SEED, ["PL", "LL"], false)
	assert_not_null(built, "the saga pristine was not created")
	built.save.ensure_open()
	PLDatabase.execute(
		"UPDATE club_finance SET wage_budget = MAX(wage_budget, 2 * (SELECT COALESCE("
		+ "SUM(wage), 0) * 52 FROM player_contract c WHERE c.club_id = club_finance.club_id "
		+ "AND c.status = 'active')), cash = MAX(cash, 50000000);")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine = ""
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	LeagueSave.current = season.save
	return season


func _clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr DESC, id "
		+ "LIMIT 1;", [club_id]).get("id", ""))


func _terms(player_id: String, fee: int = 0) -> Dictionary:
	var wage := int(MarketDealRecords.active_contract(player_id).get("wage", 5000))
	return {"kind": MarketDeals.PERMANENT, "fee": fee, "wage": maxi(wage, 5000), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}


func _views(season: LeagueSeason, filter_value: String = "", club: String = "") -> Dictionary:
	var fake := FakeNewsScreen.new()
	fake.season = season
	fake.touch = false
	fake.set_meta("inews_filter", filter_value)
	fake.set_meta("inews_club", club)
	return LeagueInterestNewsView.build(fake, season.state(), season)


func _card(view: Dictionary, door: String) -> Dictionary:
	for raw in view.get("events", []):
		var card: Dictionary = raw
		if str(card.get("door", "")) == door:
			return card
	return {}


func _fill_list(season: LeagueSeason, buyer: String, competition_id: String,
		exclude_player: String) -> void:
	var used := MarketLists.slots_used(buyer, competition_id)
	var spare: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age >= 21 "
			+ "AND id <> ? AND id NOT IN (SELECT player_id FROM player_registration "
			+ "WHERE competition_id = ?) ORDER BY id LIMIT ?;",
			[buyer, exclude_player, competition_id,
				maxi(MarketLists.SLOTS - used, 0)]):
		spare.append(str(row["id"]))
	for id in spare:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
			+ "kind, state, reason, deal_id, season_index, u21_exempt) "
			+ "VALUES (?, ?, ?, 'permanent', 'registered', '', '', 0, 0);",
			[id, competition_id, buyer])
	assert_gte(MarketLists.slots_used(buyer, competition_id), MarketLists.SLOTS,
		"the probe did not fill the list")


func _assert_news_clean(label: String) -> void:
	var was := MarketConstraints.assert_on_breach
	MarketConstraints.assert_on_breach = false
	var report := MarketConstraints.scan("news")
	MarketConstraints.assert_on_breach = was
	assert_true(bool(report.get("ok", false)),
		"%s breached %s" % [label, str(report.get("breaches", []))])


func test_the_meulensteen_fixture_lines_and_reason_humanising() -> void:
	assert_eq(LeagueInterestNewsCopy.move_line("GAE", "Go Ahead Eagles", "RMA", "Real Madrid"),
		"GO AHEAD EAGLES → REAL MADRID", "the move line lost its seller to buyer order")
	assert_eq(LeagueInterestNewsCopy.move_line("GAE", "Go Ahead Eagles", "RMA", "Real Madrid",
		true), "GO AHEAD EAGLES\n↓\nREAL MADRID", "the narrow stacked move lost its arrow")
	assert_eq(LeagueInterestNewsCopy.stage_line("interest_open", "", {}, "Real Madrid",
		"M. Meulensteen"), "Bid opened — Real Madrid entered the race",
		"the bid-opened stage line moved")
	assert_eq(LeagueInterestNewsCopy.stage_line("war_resolved", "", {"deal_state": "signed"},
		"Real Madrid", "M. Meulensteen"),
		"Deal settled — Real Madrid won; M. Meulensteen joins Real Madrid",
		"the deal-settled stage line moved")
	assert_eq(LeagueInterestNewsCopy.stage_line("unregistered", "list_full", {},
		"Real Madrid", "M. Meulensteen"),
		"Signed but not listed — cannot register (squad list full)",
		"the unregistered stage line lost its humanised reason")
	assert_eq(LeagueInterestNewsCopy.outcome_line("unregistered", "list_full", {},
		"Real Madrid"), "Signed but not listed · squad list full",
		"the latest outcome lost its plain words")
	var expected := {
		"list_full": "squad list full", "homegrown_min": "homegrown quota",
		"association_trained_min": "association-trained quota",
		"italy_club_min": "Italian club-trained quota",
		"italy_association_min": "Italian association-trained quota",
		"non_eu_cap": "non-EU quota", "window_closed": "window closed",
		"permit": "work permit", "ffp": "FFP embargo",
	}
	for code in expected:
		assert_eq(LeagueInterestNewsCopy.humanize_registration(str(code)),
			str(expected[code]), "%s was humanised wrong" % str(code))
	assert_eq(LeagueInterestNewsCopy.humanize_registration("mystery_code"),
		"registration rules blocked the move", "an unknown code leaked raw")
	assert_eq(LeagueInterestNewsCopy.stage_line("unregistered", "mystery_code", {}, "", ""),
		"Signed but not listed — cannot register (registration rules blocked the move)",
		"an unknown code reached the stage line")


func test_deal_saga_groups_stages_orders_them_and_caps_at_five() -> void:
	var season := _fresh("deal_saga")
	var clubs := _clubs("PL")
	var seller := str(clubs[0])
	var buyer := str(clubs[1])
	var player := _player_at(seller)
	var date := str(season.save.current_date())
	var deal_id := str(MarketDeals.propose(season.save, seller, buyer, player, _terms(player),
		date).get("deal", ""))
	assert_true(deal_id != "", "the deal was not proposed")
	var stages := [
		["interest_open", "2026-08-01", "{}"],
		["bid_raised", "2026-08-02", "{\"detail\":\"raise\"}"],
		["bid_withdrawn", "2026-08-03", "{\"detail\":\"out\"}"],
		["war_resolved", "2026-08-04", "{\"deal_state\":\"clearance_pending\"}"],
		["signed", "2026-08-05", "{\"detail\":\"\"}"],
		["rumour", "2026-08-06", "{}"],
		["unregistered", "2026-08-07", "{\"detail\":\"list_full\"}"],
	]
	var flip := true
	for index in range(stages.size()):
		var entry: Array = stages[index]
		var club_id := buyer if flip else seller
		var other_id := seller if flip else buyer
		flip = not flip
		assert_true(LeagueInterestEvent.add(season.save, LeagueInterestEvent.KIND_TRANSFER,
			str(entry[0]), str(entry[1]), club_id, other_id, player, "", "deal", deal_id,
			str(entry[2]), "saga-%d" % index), "a stage was not captured")
	var view := _views(season)
	var transfers := 0
	for raw in view["events"]:
		if str((raw as Dictionary).get("group", "")) == "transfers":
			transfers += 1
	assert_eq(transfers, 1, "the deal stages did not fold into one card")
	var card := _card(view, "deal:" + deal_id)
	assert_false(card.is_empty(), "the deal saga card went missing")
	assert_true(bool(card.get("saga", false)), "the card was not read as a saga")
	assert_eq(str(card.get("seller_name", "")), PLRepository.shared().club_name(seller),
		"region C did not take the deal seller")
	assert_eq(str(card.get("buyer_name", "")), PLRepository.shared().club_name(buyer),
		"region C did not take the deal buyer")
	assert_eq(str(card.get("player_name", "")),
		PLRepository.shared().player_name(player), "region B lost the player")
	assert_eq((card.get("stages", []) as Array).size(), 5,
		"the card did not cap at five stages")
	assert_eq(int(card.get("earlier", 0)), 2, "the earlier-stage count is wrong")
	assert_eq(int(card.get("stage_total", 0)), 7, "the saga lost a stage count")
	var visible: Array = card["stages"]
	assert_true(str((visible[0] as Dictionary).get("text", "")).begins_with("Bid withdrawn"),
		"the visible stages are not the five newest")
	assert_eq(str((visible[0] as Dictionary).get("date_label", "")), "3/AUG",
		"a stage lost its short date")
	assert_true(str((visible[4] as Dictionary).get("text", "")).contains(
		"Signed but not listed — cannot register (squad list full)"),
		"the latest stage lost its unregistered copy")
	assert_eq(str(card.get("outcome", "")), "Signed but not listed · squad list full",
		"region D lost the latest outcome")
	assert_true(bool(card.get("new", false)), "a saga with unread stages read read")


func test_war_clearance_pending_to_signed_emits_the_completion_stage() -> void:
	var season := _fresh("war_clearance")
	var seller := str(_clubs("LL")[0])
	var buyer := str(_clubs("PL")[0])
	season.set_interest(seller, true)
	season.set_interest(buyer, true)
	var player := _player_at(seller)
	var date := str(season.save.current_date())
	var opened := MarketWars.open(season.save, buyer, player, _terms(player), date)
	assert_eq(str(opened.get("state", "")), MarketWars.OPEN, "the war did not open")
	var war_id := str(opened.get("war", ""))
	var closes := str(MarketWars.load_war(war_id).get("closes_on", date))
	var resolved := MarketWars.resolve(war_id, closes)
	assert_eq(str(resolved.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"a cross-association winner did not wait for clearance")
	var deal_id := str(MarketWars.load_war(war_id).get("winner_deal_id", ""))
	var clears_on := str(MarketDealRecords.load(deal_id).get("clears_on", ""))

	var before := _views(season)
	var pending := _card(before, "war:" + war_id)
	assert_true(not pending.is_empty(), "the war saga card went missing before clearance")
	var pending_texts: Array = []
	for stage in pending.get("stages", []):
		pending_texts.append(str((stage as Dictionary).get("text", "")))
	assert_true(pending_texts.has("Deal agreed — waiting on international clearance"),
		"the pending stage claimed the deal was already settled")

	var cleared := MarketDeals.resolve_clearance(deal_id, clears_on, {"clearance": "pass"})
	assert_eq(str(cleared.get("state", "")), MarketDealRecords.SIGNED,
		"the clear did not sign the deal")
	var view := _views(season)
	var card := _card(view, "war:" + war_id)
	assert_false(card.is_empty(), "the war saga card went missing after clearance")
	var texts: Array = []
	for stage in card.get("stages", []):
		texts.append(str((stage as Dictionary).get("text", "")))
	assert_true(texts.has("Cleared and signed — move completed"),
		"the clearance completion stage was not emitted")
	assert_eq(str((texts[texts.size() - 1])), "Cleared and signed — move completed",
		"the saga did not end on the completion stage")
	assert_eq(str(card.get("outcome", "")), "Completed · signed",
		"region D did not read completed")
	assert_eq(str(card.get("seller_name", "")), PLRepository.shared().club_name(seller),
		"the war saga seller is wrong")
	assert_eq(str(card.get("buyer_name", "")), PLRepository.shared().club_name(buyer),
		"the war saga buyer is wrong")
	assert_true(_card(view, "deal:" + deal_id).is_empty(),
		"the war deal split into a sibling deal card")
	_assert_news_clean("the cleared war saga")


func test_a_war_deal_unregistered_stays_on_the_war_card() -> void:
	var season := _fresh("war_unregistered")
	var clubs := _clubs("PL")
	var seller := str(clubs[0])
	var buyer := str(clubs[1])
	season.set_interest(seller, true)
	season.set_interest(buyer, true)
	var player := _player_at(seller)
	_fill_list(season, buyer, "PL", player)
	var date := str(season.save.current_date())
	var opened := MarketWars.open(season.save, buyer, player, _terms(player), date)
	var war_id := str(opened.get("war", ""))
	var closes := str(MarketWars.load_war(war_id).get("closes_on", date))
	var resolved := MarketWars.resolve(war_id, closes)
	assert_eq(str(resolved.get("state", "")), MarketDealRecords.SIGNED,
		"the list-full war did not still sign")
	var deal_id := str(MarketWars.load_war(war_id).get("winner_deal_id", ""))
	var row := PLDatabase.row(
		"SELECT ref_kind, ref_id FROM interest_event WHERE subkind = 'unregistered' "
		+ "ORDER BY id DESC LIMIT 1;")
	assert_eq(str(row.get("ref_kind", "")), "war", "UNREGISTERED lost its war ref kind")
	assert_eq(str(row.get("ref_id", "")), war_id, "UNREGISTERED lost its war id")
	var view := _views(season)
	var card := _card(view, "war:" + war_id)
	assert_false(card.is_empty(), "the war saga card went missing")
	var texts: Array = []
	for stage in card.get("stages", []):
		texts.append(str((stage as Dictionary).get("text", "")))
	assert_true(texts.has("Signed but not listed — cannot register (squad list full)"),
		"the unregistered stage did not fold into the war saga")
	assert_eq(str(card.get("outcome", "")), "Signed but not listed · squad list full",
		"region D did not surface the registration failure")
	assert_true(_card(view, "deal:" + deal_id).is_empty(),
		"the war deal split into a sibling deal card")
	_assert_news_clean("the unregistered war saga")


func test_registration_dedupe_is_saga_scoped_and_unknown_codes_are_generic() -> void:
	var season := _fresh("registration_dedupe")
	var clubs := _clubs("PL")
	var seller := str(clubs[0])
	var buyer := str(clubs[1])
	season.set_interest(buyer, true)
	var player := _player_at(seller)
	var date := str(season.save.current_date())
	assert_true(MarketNewsWrite.registration(buyer, player, "PL", "list_full", date, "deal:A"),
		"the first failing deal was swallowed")
	assert_true(MarketNewsWrite.registration(buyer, player, "PL", "list_full", date, "deal:B"),
		"a second failing deal for the same player and club was swallowed")
	assert_false(MarketNewsWrite.registration(buyer, player, "PL", "list_full", date, "deal:A"),
		"the same deal repeated its unregistered stage")
	var rows := PLDatabase.rows(
		"SELECT ref_kind, ref_id, dedupe_key FROM interest_event WHERE subkind = 'unregistered' "
		+ "ORDER BY id;")
	assert_eq(rows.size(), 2, "two failing deals did not write two stages")
	var refs: Array = []
	for raw in rows:
		var row: Dictionary = raw
		refs.append(str(row.get("ref_id", "")))
		assert_true(str(row.get("dedupe_key", "")).contains(str(row.get("ref_id", ""))),
			"the unregistered dedupe key is not saga-scoped")
	assert_true(refs.has("deal:A") and refs.has("deal:B"),
		"the unregistered stages did not keep their own deal refs")
	assert_true(MarketNewsWrite.registration(buyer, player, "PL", "mystery_code", date,
		"C"), "the unknown-code registration did not write")
	var view := _views(season)
	var card := _card(view, "deal:C")
	assert_false(card.is_empty(), "the unknown-code card went missing")
	assert_eq(str(card.get("outcome", "")),
		"Signed but not listed · registration rules blocked the move",
		"an unknown code reached region D")
	for stage in card.get("stages", []):
		assert_false(str((stage as Dictionary).get("text", "")).contains("mystery_code"),
			"an unknown code reached the stage line")


func test_counts_new_count_and_club_lens_read_cards() -> void:
	var season := _fresh("card_counts")
	var clubs := _clubs("PL")
	var deal_a := str(MarketDeals.propose(season.save, str(clubs[0]), str(clubs[1]),
		_player_at(str(clubs[0])), _terms(_player_at(str(clubs[0]))),
		str(season.save.current_date())).get("deal", ""))
	var deal_b := str(MarketDeals.propose(season.save, str(clubs[2]), str(clubs[3]),
		_player_at(str(clubs[2])), _terms(_player_at(str(clubs[2]))),
		str(season.save.current_date())).get("deal", ""))
	var date := str(season.save.current_date())
	LeagueInterestEvent.add(season.save, LeagueInterestEvent.KIND_TRANSFER, "signed", date,
		str(clubs[0]), str(clubs[1]), _player_at(str(clubs[0])), "", "deal", deal_a, "{}",
		"count-a1")
	LeagueInterestEvent.add(season.save, LeagueInterestEvent.KIND_TRANSFER, "unregistered", date,
		str(clubs[1]), str(clubs[0]), _player_at(str(clubs[0])), "", "deal", deal_a,
		"{\"detail\":\"list_full\"}", "count-a2")
	LeagueInterestEvent.add(season.save, LeagueInterestEvent.KIND_TRANSFER, "signed", date,
		str(clubs[2]), str(clubs[3]), _player_at(str(clubs[2])), "", "deal", deal_b, "{}",
		"count-b1")
	LeagueInterestEvent.add(season.save, LeagueInterestEvent.KIND_INJURY, "knock", date,
		str(clubs[0]), "", _player_at(str(clubs[0])), "", "absence", "", "{\"days\":7}",
		"count-injury")
	PLDatabase.execute("UPDATE interest_event SET viewed = 1 WHERE kind = 'injury';")
	var view := _views(season)
	assert_eq((view["events"] as Array).size(), 3, "the view did not mix sagas and flats")
	assert_eq((view["counts"] as Dictionary), {"all": 3, "transfers": 2, "injuries": 1,
		"suspensions": 0, "jobs": 0}, "the counts did not read cards")
	assert_eq(int(view["new_count"]), 2, "the NEW count did not read cards with unread stages")
	var filtered := _views(season, "transfers")
	assert_eq((filtered["events"] as Array).size(), 2, "the transfer filter did not keep sagas")
	var lens := _views(season, "", str(clubs[0]))
	assert_eq((lens["events"] as Array).size(), 2, "the club lens dropped a club's card")
	assert_eq(int((lens["counts"] as Dictionary).get("transfers", 0)), 1,
		"the TRANSFERS count ignored the club lens")
	PLDatabase.execute(
		"UPDATE interest_event SET viewed = 1 WHERE ref_id = ?;", [deal_a])
	var read := _views(season)
	assert_eq(int(read["new_count"]), 1, "a fully read saga still counted as NEW")


func test_plus_earlier_survives_the_feed_window() -> void:
	var season := _fresh("feed_window")
	var clubs := _clubs("PL")
	var seller := str(clubs[0])
	var buyer := str(clubs[1])
	var player := _player_at(seller)
	var date := str(season.save.current_date())
	var deal_id := str(MarketDeals.propose(season.save, seller, buyer, player, _terms(player),
		date).get("deal", ""))
	for day in range(1, 8):
		LeagueInterestEvent.add(season.save, LeagueInterestEvent.KIND_TRANSFER, "signed",
			"2026-08-%02d" % day, seller, buyer, player, "", "deal", deal_id, "{}",
			"window-stage-%d" % day)
	PLDatabase.execute(
		"WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 299) "
		+ "INSERT INTO interest_event (season_index, date, kind, subkind, club_id, "
		+ "other_club_id, player_id, manager_id, ref_kind, ref_id, payload, viewed, dedupe_key) "
		+ "SELECT 0, date('2026-09-01', '+' || n || ' day'), 'injury', 'knock', ?, '', ?, "
		+ "'', 'absence', '', '{\"days\":7}', 0, 'bulk-window-' || n FROM seq;",
		[seller, player])
	var view := _views(season)
	var card := _card(view, "deal:" + deal_id)
	assert_false(card.is_empty(), "the saga card fell out of the window")
	assert_eq(int(card.get("stage_total", 0)), 7, "the truncated saga lost earlier stages")
	assert_eq((card.get("stages", []) as Array).size(), 5, "the truncated saga broke the five cap")
	assert_eq(int(card.get("earlier", 0)), 2,
		"the earlier count did not survive the feed row window")


func test_null_safe_detail_and_club_only_prose() -> void:
	var row := {"id": 1, "kind": "transfer", "subkind": "unregistered", "club_id": "C1",
		"club_name": "CLUB ONE", "other_club_id": "", "other_name": null, "player_name": "P",
		"payload": "{\"detail\":\"list_full\"}", "viewed": 0}
	var card := LeagueInterestNewsView._decorate(row, "transfers")
	assert_false(str(card.get("detail", "")).contains("<null>"),
		"a null counterparty rendered as <null>")
	assert_false(str(card.get("detail", "")).contains("→"),
		"a club-only event rendered an arrow")
	assert_eq(str(card.get("outcome", "")), "Signed but not listed · squad list full",
		"the orphan unregistered card lost its reason")
	assert_eq(LeagueInterestNewsCopy.detail_line("", "", "", ""), "",
		"an empty move rendered a lone arrow")
	assert_eq(LeagueInterestNewsCopy.detail_line("C1", "CLUB ONE", "", ""), "CLUB ONE",
		"a single club lost its name")
	assert_eq(LeagueInterestNewsCopy.safe_text(null), "", "a null read as text")
	assert_eq(LeagueInterestNewsCopy.detail_line("C1", "CLUB ONE", "C2", ""),
		"CLUB ONE → C2", "a missing counterparty name lost its id fallback")


func test_sheet_grid_card_anatomy_and_no_inner_scroll() -> void:
	var saga := {
		"saga": true, "badge": "TRANSFER", "date": "2026-08-06", "new": true,
		"player_name": "M. Meulensteen", "player_id": "P1",
		"seller_id": "GAE", "seller_name": "Go Ahead Eagles",
		"buyer_id": "RMA", "buyer_name": "Real Madrid",
		"outcome": "Signed but not listed · squad list full",
		"stages": [
			{"date": "2026-08-03", "date_label": "3/AUG", "text": "Bid raised — Real Madrid improved their offer"},
			{"date": "2026-08-04", "date_label": "4/AUG", "text": "Deal agreed — waiting on international clearance"},
			{"date": "2026-08-05", "date_label": "5/AUG", "text": "Bid opened — Real Madrid entered the race"},
			{"date": "2026-08-06", "date_label": "6/AUG", "text": "Deal settled — Real Madrid won; M. Meulensteen joins Real Madrid"},
			{"date": "2026-08-06", "date_label": "6/AUG", "text": "Signed but not listed — cannot register (squad list full)"},
		],
		"earlier": 2, "stage_total": 7, "door": "war:W1", "club_id": "RMA",
		"club_name": "Real Madrid", "club_ids": ["RMA", "GAE"], "group": "transfers",
	}
	var flat := {"id": 2, "badge": "INJURY", "group": "injuries", "date": "2026-08-05",
		"club_id": "MCI", "club_name": "Manchester City", "headline": "HAALAND INJURED · HAMSTRING",
		"detail": "MANCHESTER CITY · RETURNS 3 WEEKS", "new": false, "door": "player:P2",
		"saga": false}
	var view := {"touch": false, "date": "2026-08-06", "filter": "", "club": "",
		"groups": LeagueInterestNewsView.GROUPS,
		"counts": {"all": 3, "transfers": 2, "injuries": 1, "suspensions": 0, "jobs": 0},
		"new_count": 2, "clubs": [], "events": [saga, flat, saga.duplicate(true)]}
	var desktop := LeagueInterestNewsSheet.new().layout(Vector2(1600, 900), view)
	var phone := LeagueInterestNewsSheet.new().layout(Vector2(913, 411), view)
	var wide_cards: Array = []
	var narrow_cards: Array = []
	for item in desktop:
		if str(item.get("kind", "")) == "interest_card":
			wide_cards.append(item)
	for item in phone:
		if str(item.get("kind", "")) == "interest_card":
			narrow_cards.append(item)
	assert_eq(wide_cards.size(), 3, "the sheet dropped or split a card")
	assert_eq(narrow_cards.size(), 3, "the phone sheet dropped or split a card")
	assert_ne((wide_cards[0] as Dictionary)["rect"].position.x,
		(wide_cards[1] as Dictionary)["rect"].position.x,
		"the desktop grid did not use two columns")
	assert_eq((narrow_cards[0] as Dictionary)["rect"].position.x,
		(narrow_cards[1] as Dictionary)["rect"].position.x,
		"the phone grid did not use one column")
	assert_gt((narrow_cards[1] as Dictionary)["rect"].position.y,
		(narrow_cards[0] as Dictionary)["rect"].position.y, "the phone cards overlap")
	for item in wide_cards:
		var card: Dictionary = item
		var rect: Rect2 = card["rect"]
		if bool((card.get("event", {}) as Dictionary).get("saga", false)):
			assert_eq(rect.size.y, InterestNewsCard.measure_saga(card["event"], rect.size.x),
				"the saga card height drifted from its content")
	var card_node := InterestNewsCard.new()
	add_child(card_node)
	card_node.size = Vector2(700.0, InterestNewsCard.measure_saga(saga, 700.0))
	card_node.show_event(saga)
	assert_eq((card_node.get_node("Badge") as Label).text, "TRANSFER", "region A lost its badge")
	assert_eq((card_node.get_node("Headline") as Label).text, "M. MEULENSTEEN",
		"region B lost the player")
	assert_eq((card_node.get_node("Seller") as Label).text, "GO AHEAD EAGLES",
		"region C lost the seller")
	assert_eq((card_node.get_node("Buyer") as Label).text, "REAL MADRID",
		"region C lost the buyer")
	assert_eq((card_node.get_node("Arrow") as Label).text, "→", "region C lost its arrow")
	assert_eq((card_node.get_node("Detail") as Label).text,
		"Signed but not listed · squad list full", "region D lost the outcome")
	assert_eq((card_node.get_node("New") as Label).text, "NEW", "region A lost NEW")
	assert_eq((card_node.get_node("Earlier") as Label).text, "+2 earlier stages",
		"region G lost the earlier count")
	assert_true((card_node.get_node("Stage0") as Label).text.contains("3/AUG"),
		"region F lost its date")
	assert_true((card_node.get_node("Rule") as ColorRect).visible, "region E lost its rule")
	assert_true(card_node.find_children("*", "ScrollContainer", true, false).is_empty(),
		"the card grew an inner scroll")
	card_node.size = Vector2(220.0, InterestNewsCard.measure_saga(saga, 220.0))
	card_node.show_event(saga)
	assert_eq((card_node.get_node("Arrow") as Label).text, "↓",
		"a narrow card did not stack the move")
	card_node.queue_free()
	assert_false(LeagueInterestNewsSheet.caption(view).is_empty(), "the header lost its caption")


class FakeNewsScreen:
	const MODE_INTEREST_NEWS := "interest_news"
	const MODE_REPORT := "report"
	var state := LeagueUiState.new()
	var season: LeagueSeason = null
	var touch := false
	var mode := "interest_news"

	func refresh() -> void:
		pass
