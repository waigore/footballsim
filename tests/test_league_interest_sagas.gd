extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_interest_sagas")
var CACHE_DIR := TestScratch.dir("cache_interest_sagas")
const SEED := 1680
const SD_SEED := 7731
const SD_WORLD := ["PL", "CH", "LL", "LL2", "ELS", "ASV", "BSA", "KL1", "ALM", "J1L"]

var pristine := ""
var opened: Array = []
var sd_active := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonInterest.create("_saga_pristine", "generated", "", SEED, ["PL", "LL"], false)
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
		season.close()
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


func _fresh(name: String):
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
	var wage := int(PLDatabase.row(
		"SELECT wage FROM player_contract WHERE player_id = ? AND status = 'active' "
		+ "ORDER BY start_date DESC LIMIT 1;", [player_id]).get("wage", 5000))
	return {"kind": "permanent", "fee": fee, "wage": maxi(wage, 5000), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}


func _views(season, filter_value: String = "", club: String = "") -> Dictionary:
	var fake := FakeNewsScreen.new()
	fake.season = season
	fake.touch = false
	fake.set_meta("inews_filter", filter_value)
	fake.set_meta("inews_club", club)
	return LeagueInterestNewsView.build(fake, {}, season)


func _insert_deal(seller: String, buyer: String, player: String, date: String) -> String:
	var count := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM deal WHERE player_id = ? AND opened_on = ?;",
		[player, date]).get("n", 0))
	var deal_id := "deal:%s:%s:%d" % [player, date, count + 1]
	var wage := int(_terms(player).get("wage", 5000))
	PLDatabase.execute(
		"INSERT INTO deal (id, kind, season_index, state, from_club_id, to_club_id, "
		+ "player_id, fee, wage, years, opened_on, deal_terms, war_id) "
		+ "VALUES (?, 'permanent', 0, 'proposed', ?, ?, ?, 0, ?, 3, ?, '{}', '');",
		[deal_id, seller, buyer, player, wage, date])
	return deal_id


func _card(view: Dictionary, door: String) -> Dictionary:
	for raw in view.get("events", []):
		var card: Dictionary = raw
		if str(card.get("door", "")) == door:
			return card
	return {}


func _fill_list(season, buyer: String, competition_id: String,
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
	var season = _fresh("deal_saga")
	var clubs := _clubs("PL")
	var seller := str(clubs[0])
	var buyer := str(clubs[1])
	var player := _player_at(seller)
	var date := str(season.save.current_date())
	var deal_id := _insert_deal(seller, buyer, player, date)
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


func test_a_war_deal_unregistered_stays_on_the_war_card() -> void:
	var season = _fresh("war_unregistered")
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
	assert_eq(str(resolved.get("state", "")), "signed",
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
	var season = _fresh("registration_dedupe")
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
	var season = _fresh("card_counts")
	var clubs := _clubs("PL")
	var date := str(season.save.current_date())
	var deal_a := _insert_deal(str(clubs[0]), str(clubs[1]), _player_at(str(clubs[0])), date)
	var deal_b := _insert_deal(str(clubs[2]), str(clubs[3]), _player_at(str(clubs[2])), date)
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
	var season = _fresh("feed_window")
	var clubs := _clubs("PL")
	var seller := str(clubs[0])
	var buyer := str(clubs[1])
	var player := _player_at(seller)
	var date := str(season.save.current_date())
	var deal_id := _insert_deal(seller, buyer, player, date)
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
			assert_eq(rect.size.y, InterestNewsGeometry.measure_saga(card["event"], rect.size.x),
				"the saga card height drifted from its content")
	var card_node := InterestNewsCard.new()
	add_child(card_node)
	card_node.size = Vector2(700.0, InterestNewsGeometry.measure_saga(saga, 700.0))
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
	card_node.size = Vector2(160.0, InterestNewsGeometry.measure_saga(saga, 160.0))
	card_node.show_event(saga)
	assert_eq((card_node.get_node("Arrow") as Label).text, "↓",
		"a narrow card did not stack the move")
	card_node.queue_free()
	assert_false(LeagueInterestNewsSheet.caption(view).is_empty(), "the header lost its caption")


func after_each() -> void:
	if not sd_active:
		return
	sd_active = false
	LeagueSave.current = null
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _sd_world(name: String, competitions: Array = SD_WORLD) -> LeagueSave:
	sd_active = true
	var save := LeagueSave.create(name, {}, SD_SEED, competitions)
	assert_not_null(save, "%s was not created" % name)
	return save


func _sd_mark(save: LeagueSave, ids: Array, detail: String) -> void:
	var binds: Array = []
	for raw in ids:
		binds.append([detail, str(raw)])
	if not binds.is_empty():
		PLDatabase.update_many(
			"UPDATE save_competition SET detail = ? WHERE competition_id = ?;", binds)
	save.reload()


func _sd_nation(summary: Dictionary, country: String) -> Dictionary:
	for raw in summary["regions"]:
		for nation_raw in (raw as Dictionary).get("nations", []):
			var nation: Dictionary = nation_raw
			if str(nation.get("country", "")) == country:
				return nation
	return {}


func _sd_competition_ids(nation: Dictionary) -> Array:
	var out: Array = []
	for raw in nation.get("competitions", []):
		out.append(str((raw as Dictionary).get("competition_id", "")))
	return out


func _sd_club_in(competition_id: String, index: int = 0) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
		[competition_id])
	if index >= rows.size():
		return ""
	return str((rows[index] as Dictionary)["id"])


func _sd_club_name(club_id: String) -> String:
	return str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get("name", ""))


func test_simulation_detail_summary_lists_regions_floors_and_boundaries() -> void:
	var save := _sd_world("sd-summary")
	_sd_mark(save, ["CH", "LL2", "KL1", "ALM"], "fast")
	var out := SimulationDetail.summary(save)
	var regions: Array = out["regions"]
	assert_eq(regions.size(), 3, "summary hid a region with an active competition")
	assert_eq(str((regions[0] as Dictionary)["id"]), "europe", "regions left their order")
	assert_eq(str((regions[1] as Dictionary)["id"]), "south_america", "regions left their order")
	assert_eq(str((regions[2] as Dictionary)["id"]), "asia_oceania", "regions left their order")
	var europe: Dictionary = regions[0]
	var countries: Array = []
	for raw in europe["nations"]:
		countries.append(str((raw as Dictionary)["country"]))
	assert_eq(countries, ["England", "Spain", "Norway", "Sweden"],
		"Europe nations did not follow the region order")
	var south: Dictionary = regions[1]
	assert_eq(_sd_nation(out, "Brazil")["country"], "Brazil",
		"Brazil was missing from South America")
	assert_eq(str((south["nations"] as Array)[0]["country"]), "Brazil",
		"Brazil led the wrong region")
	var asia: Dictionary = regions[2]
	var asia_countries: Array = []
	for raw in asia["nations"]:
		asia_countries.append(str((raw as Dictionary)["country"]))
	assert_eq(asia_countries, ["Australia", "Japan", "South Korea"],
		"Asia-Oceania nations did not follow the region order")
	var england := _sd_nation(out, "England")
	assert_eq(str(england["cycle"]), "europe", "England played outside Europe")
	assert_eq(str(england["current_floor"]), "PL", "England's full floor drifted")
	assert_eq(str(england["target_floor"]), "PL", "England's target floor drifted")
	assert_false(bool(england["has_pending"]), "England reported a pending switch")
	assert_eq(str(england["next_season_label"]), "2027-28", "England's next label drifted")
	assert_eq(str(england["next_rollover_date"]), "2027-05-23", "England's boundary drifted")
	assert_eq(str(england["locked_floor"]), "", "England reported a lock")
	assert_eq(str(england["lock_reason"]), "", "England reported a lock reason")
	assert_eq(_sd_competition_ids(england), ["PL", "CH"], "England's tiers left their order")
	var pl := (england["competitions"] as Array)[0] as Dictionary
	assert_eq(str(pl["name"]), "PREMIER LEAGUE", "the competition name was dropped")
	assert_eq(str(pl["detail"]), "full", "PL was not full")
	assert_eq(str(pl["pending_detail"]), "", "PL reported a pending switch")
	assert_eq(str(pl["effective_detail"]), "full", "PL's effective detail drifted")
	assert_false(bool(pl["locked"]), "PL was locked without a custom club")
	var ch := (england["competitions"] as Array)[1] as Dictionary
	assert_eq(str(ch["detail"]), "fast", "CH was not fast")
	assert_eq(str(ch["effective_detail"]), "fast", "CH's effective detail drifted")
	var spain := _sd_nation(out, "Spain")
	assert_eq(str(spain["current_floor"]), "LL", "Spain's full floor drifted")
	assert_eq(str(spain["next_rollover_date"]), "2027-06-06", "Spain's boundary ignored LL2")
	var norway := _sd_nation(out, "Norway")
	assert_eq(str(norway["cycle"]), "norway", "Norway joined the wrong cycle")
	assert_eq(str(norway["current_floor"]), "ELS", "Norway's floor drifted")
	assert_eq(str(norway["next_season_label"]), "2027", "Norway's label drifted")
	assert_eq(str(norway["next_rollover_date"]), "2026-11-29", "Norway's boundary drifted")
	var sweden := _sd_nation(out, "Sweden")
	assert_eq(str(sweden["cycle"]), "sweden", "Sweden joined the wrong cycle")
	assert_eq(str(sweden["next_season_label"]), "2027", "Sweden's label drifted")
	assert_eq(str(sweden["next_rollover_date"]), "2026-11-08", "Sweden's boundary drifted")
	var brazil := _sd_nation(out, "Brazil")
	assert_eq(str(brazil["cycle"]), "south_america", "Brazil joined the wrong cycle")
	assert_eq(str(brazil["current_floor"]), "BSA", "Brazil's floor drifted")
	assert_eq(str(brazil["next_season_label"]), "2027", "Brazil's label drifted")
	assert_eq(str(brazil["next_rollover_date"]), "2026-12-06", "Brazil's boundary drifted")
	var korea := _sd_nation(out, "South Korea")
	assert_eq(str(korea["cycle"]), "korea", "South Korea joined the wrong cycle")
	assert_eq(str(korea["next_season_label"]), "2027", "South Korea's label drifted")
	assert_eq(str(korea["next_rollover_date"]), "2026-11-22", "South Korea's boundary drifted")
	var australia := _sd_nation(out, "Australia")
	assert_eq(str(australia["cycle"]), "australia", "Australia joined the wrong cycle")
	assert_eq(str(australia["next_season_label"]), "2027-28", "Australia's label drifted")
	assert_eq(str(australia["next_rollover_date"]), "2027-06-15",
		"Australia's boundary missed the June 15 anchor")
	var japan := _sd_nation(out, "Japan")
	assert_eq(str(japan["cycle"]), "europe", "Japan left its European calendar cycle")
	assert_eq(str(japan["next_season_label"]), "2027-28", "Japan's label drifted")
	assert_eq(str(japan["next_rollover_date"]), "2027-06-06", "Japan's boundary drifted")
	assert_eq(int(out["pending_count"]), 0, "a clean world reported pending switches")
	assert_eq(out["pending_items"], [], "a clean world listed pending switches")
	var europe_boundary := SimulationDetail.next_boundary(save, "PL")
	assert_eq(str(europe_boundary["cycle"]), "europe", "the boundary cycle drifted")
	assert_eq(int(europe_boundary["next_season_index"]), 1, "the next season index drifted")
	assert_eq(str(europe_boundary["next_season_label"]), "2027-28", "the boundary label drifted")
	assert_eq(str(europe_boundary["estimated_date"]), "2027-05-23", "the boundary date drifted")
	save.put_meta("season_index_south_america", "4")
	save.put_meta("season_label_south_america", "2030")
	var brazil_boundary := SimulationDetail.next_boundary(save, "BSA")
	assert_eq(int(brazil_boundary["next_season_index"]), 5,
		"the boundary ignored the cycle season index")
	assert_eq(str(brazil_boundary["next_season_label"]), "2031",
		"the boundary ignored the cycle season label")
	assert_eq(str(brazil_boundary["estimated_date"]), "2026-12-06", "Brazil's boundary drifted")
	save.put_meta("season_label_australia", "")
	var anchorless := SimulationDetail.next_boundary(save, "ALM")
	assert_eq(str(anchorless["next_season_label"]), "", "an empty label was invented")
	assert_eq(str(anchorless["estimated_date"]), "2027-05-09",
		"an empty label skipped the rules season end")
	var empty := LeagueSave.new()
	var empty_summary := SimulationDetail.summary(empty)
	assert_eq(empty_summary["regions"], [], "an empty save listed regions")
	assert_eq(empty_summary["pending_items"], [], "an empty save listed pending items")
	assert_eq(SimulationDetail.summary(null)["regions"], [], "a null save listed regions")
	assert_eq(SimulationDetail.effective_detail(null, "PL"), "full",
		"a null save lost the default detail")
	var null_boundary := SimulationDetail.next_boundary(null, "PL")
	assert_eq(str(null_boundary["cycle"]), "europe", "a null boundary invented a cycle")
	assert_eq(int(null_boundary["next_season_index"]), 0, "a null boundary invented an index")
	assert_eq(str(null_boundary["next_season_label"]), "", "a null boundary invented a label")
	var null_lock := SimulationDetail.lock_of(null, "PL")
	assert_false(bool(null_lock["locked"]), "a null save reported a lock")
	assert_eq(null_lock["custom_clubs"], [], "a null save reported custom clubs")


func test_simulation_detail_queue_nation_floor_cascades_normalizes_and_cancels() -> void:
	var save := _sd_world("sd-nation-floor")
	_sd_mark(save, ["CH", "LL2"], "fast")
	var first := SimulationDetail.queue_nation_floor(save, "England", "CH")
	assert_true(bool(first["ok"]), "a valid England floor was rejected")
	assert_eq(str(first["code"]), "", "a valid floor returned an error code")
	assert_eq(int(first["changed"]), 1, "the floor queued the wrong row count")
	assert_eq(int(first["pending_count"]), 1, "the floor counted the wrong pending total")
	assert_eq(save.pending_detail_of("PL"), "", "the floor kept a no-op pending marker")
	assert_eq(save.pending_detail_of("CH"), "full", "the floor did not queue CH full")
	assert_eq(SimulationDetail.effective_detail(save, "CH"), "full",
		"the effective detail ignored the pending switch")
	var out := SimulationDetail.summary(save)
	var england := _sd_nation(out, "England")
	assert_eq(str(england["current_floor"]), "PL", "the current floor moved early")
	assert_eq(str(england["target_floor"]), "CH", "the target floor missed the queued CH")
	assert_true(bool(england["has_pending"]), "the nation did not report its pending switch")
	assert_eq(int(out["pending_count"]), 1, "the summary counted the wrong pending total")
	var items: Array = out["pending_items"]
	assert_eq(items.size(), 1, "the summary listed the wrong pending items")
	var item: Dictionary = items[0]
	assert_eq(str(item["competition_id"]), "CH", "the pending item named the wrong league")
	assert_eq(str(item["name"]), "CHAMPIONSHIP", "the pending item dropped the league name")
	assert_eq(str(item["country"]), "England", "the pending item named the wrong nation")
	assert_eq(str(item["cycle"]), "europe", "the pending item named the wrong cycle")
	assert_eq(str(item["current_detail"]), "fast", "the pending item misreported the current detail")
	assert_eq(str(item["pending_detail"]), "full", "the pending item misreported the target detail")
	assert_eq(str(item["next_season_label"]), "2027-28", "the pending item named the wrong label")
	assert_eq(str(item["next_rollover_date"]), "2027-05-10",
		"the pending item named the wrong boundary")
	var same := SimulationDetail.queue_nation_floor(save, "England", "CH")
	assert_true(bool(same["ok"]), "queueing the same floor failed")
	assert_eq(int(same["changed"]), 0, "queueing the same floor rewrote a row")
	assert_eq(int(same["pending_count"]), 1, "queueing the same floor lost the pending count")
	var norm := SimulationDetail.queue_nation_floor(save, "England", "PL")
	assert_true(bool(norm["ok"]), "queueing the current floor failed")
	assert_eq(int(norm["changed"]), 1, "queueing the current floor left a stale pending row")
	assert_eq(int(norm["pending_count"]), 0, "queueing the current floor kept a pending marker")
	assert_eq(save.pending_detail_of("CH"), "", "CH kept a redundant pending switch")
	assert_eq(save.pending_detail_of("PL"), "", "PL kept a redundant pending switch")
	var again := SimulationDetail.queue_nation_floor(save, "England", "CH")
	assert_true(bool(again["ok"]), "requeueing CH failed")
	var drop := SimulationDetail.queue_nation_floor(save, "England", "")
	assert_true(bool(drop["ok"]), "dropping England to Fast failed")
	assert_eq(int(drop["changed"]), 2, "dropping England changed the wrong row count")
	assert_eq(int(drop["pending_count"]), 1, "dropping England counted the wrong pending total")
	assert_eq(save.pending_detail_of("PL"), "fast", "dropping England did not queue PL fast")
	assert_eq(save.pending_detail_of("CH"), "", "dropping England kept CH pending full")
	var cancelled := SimulationDetail.cancel_nation(save, "England")
	assert_true(bool(cancelled["ok"]), "cancelling England failed")
	assert_eq(int(cancelled["changed"]), 1, "cancelling England cleared the wrong row count")
	assert_eq(int(cancelled["pending_count"]), 0, "cancelling England left pending switches")
	assert_eq(save.pending_detail_of("PL"), "", "cancelling England left PL pending")
	assert_eq(save.detail_of("PL"), "full", "cancelling England moved the stored detail")
	var spain := SimulationDetail.queue_nation_floor(save, "Spain", "LL")
	assert_true(bool(spain["ok"]), "queueing Spain's current floor failed")
	assert_eq(int(spain["changed"]), 0, "queueing Spain's current floor rewrote a row")
	assert_eq(int(spain["pending_count"]), 0, "queueing Spain's current floor queued a switch")
	var bad_floor := SimulationDetail.queue_nation_floor(save, "England", "L1")
	assert_false(bool(bad_floor["ok"]), "an inactive league passed as a floor")
	assert_eq(str(bad_floor["code"]), "invalid_floor", "an inactive floor used the wrong code")
	var unknown := SimulationDetail.queue_nation_floor(save, "Atlantis", "PL")
	assert_false(bool(unknown["ok"]), "an unknown nation was accepted")
	assert_eq(str(unknown["code"]), "unknown_country", "an unknown nation used the wrong code")
	var blank := SimulationDetail.queue_nation_floor(save, "", "PL")
	assert_eq(str(blank["code"]), "unknown_country", "a blank nation was accepted")
	var null_save := SimulationDetail.queue_nation_floor(null, "England", "PL")
	assert_eq(str(null_save["code"]), "unknown_country", "a null save accepted a floor")
	var cancel_unknown := SimulationDetail.cancel_nation(save, "Atlantis")
	assert_eq(str(cancel_unknown["code"]), "unknown_country",
		"cancelling an unknown nation passed")
	var cancel_null := SimulationDetail.cancel_nation(null, "England")
	assert_eq(str(cancel_null["code"]), "unknown_country", "cancelling on a null save passed")


func test_simulation_detail_queue_competition_cascades_and_normalizes() -> void:
	var save := _sd_world("sd-competition-cascade")
	_sd_mark(save, ["CH", "LL2"], "fast")
	var up := SimulationDetail.queue_competition(save, "CH", "full")
	assert_true(bool(up["ok"]), "queueing CH full failed")
	assert_eq(str(up["code"]), "", "queueing CH full returned an error code")
	assert_eq(int(up["changed"]), 1, "CH full changed the wrong row count")
	assert_eq(int(up["pending_count"]), 1, "CH full counted the wrong pending total")
	assert_eq(save.pending_detail_of("CH"), "full", "CH full did not store a pending switch")
	assert_eq(save.pending_detail_of("PL"), "", "CH full queued a no-op above itself")
	assert_eq(SimulationDetail.effective_detail(save, "CH"), "full", "CH full stayed fast")
	var back := SimulationDetail.queue_competition(save, "CH", "fast")
	assert_true(bool(back["ok"]), "queueing CH fast failed")
	assert_eq(int(back["changed"]), 1, "CH fast did not clear the pending switch")
	assert_eq(int(back["pending_count"]), 0, "CH fast kept a redundant pending switch")
	assert_eq(save.pending_detail_of("CH"), "", "CH fast stored a redundant pending switch")
	assert_eq(SimulationDetail.effective_detail(save, "CH"), "fast", "CH fast did not restore")
	var ll2 := SimulationDetail.queue_competition(save, "LL2", "full")
	assert_true(bool(ll2["ok"]), "queueing LL2 full failed")
	assert_eq(int(ll2["changed"]), 1, "LL2 full queued the wrong row count")
	assert_eq(save.pending_detail_of("LL2"), "full", "LL2 full did not queue its tier")
	assert_eq(save.pending_detail_of("LL"), "", "LL2 full queued a no-op above itself")
	var down := SimulationDetail.queue_competition(save, "LL", "fast")
	assert_true(bool(down["ok"]), "queueing LL fast failed")
	assert_eq(int(down["changed"]), 2, "LL fast did not cascade both Spanish tiers")
	assert_eq(int(down["pending_count"]), 1, "LL fast counted the wrong pending total")
	assert_eq(save.pending_detail_of("LL"), "fast", "LL fast did not queue the top tier")
	assert_eq(save.pending_detail_of("LL2"), "",
		"LL fast did not clear the lower pending upgrade")
	assert_eq(save.detail_of("LL"), "full", "LL fast moved the stored detail")
	assert_eq(SimulationDetail.effective_detail(save, "LL"), "fast",
		"LL fast stayed effective full")
	var rest := SimulationDetail.queue_competition(save, "LL", "full")
	assert_true(bool(rest["ok"]), "restoring LL full failed")
	assert_eq(int(rest["changed"]), 1, "restoring LL full did not clear the pending switch")
	assert_eq(int(rest["pending_count"]), 0, "restoring LL full kept a pending switch")
	assert_eq(save.pending_detail_of("LL"), "", "restoring LL full kept a stale pending row")
	var bad := SimulationDetail.queue_competition(save, "PL", "medium")
	assert_false(bool(bad["ok"]), "an invalid detail was accepted")
	assert_eq(str(bad["code"]), "invalid_detail", "an invalid detail used the wrong code")
	var missing := SimulationDetail.queue_competition(save, "L1", "full")
	assert_eq(str(missing["code"]), "unknown_competition", "an inactive competition was accepted")
	var null_save := SimulationDetail.queue_competition(null, "PL", "full")
	assert_eq(str(null_save["code"]), "unknown_competition", "a null save accepted a switch")


func test_simulation_detail_last_full_guard_rejects_atomically() -> void:
	var save := _sd_world("sd-last-full", ["PL", "CH"])
	_sd_mark(save, ["CH"], "fast")
	var down := SimulationDetail.queue_competition(save, "PL", "fast")
	assert_false(bool(down["ok"]), "the last Full league was allowed to drop to Fast")
	assert_eq(str(down["code"]), "last_full_league", "the last Full guard used the wrong code")
	assert_eq(str(down["reason"]), "At least one league must stay in Full Simulation.",
		"the last Full guard used the wrong reason")
	assert_eq(save.pending_detail_of("PL"), "", "a rejected switch still wrote PL")
	assert_eq(save.pending_detail_of("CH"), "", "a rejected switch still wrote CH")
	var blank := SimulationDetail.queue_nation_floor(save, "England", "")
	assert_false(bool(blank["ok"]), "the last Full nation was allowed to drop to Fast")
	assert_eq(str(blank["code"]), "last_full_league", "a floor rejection used the wrong code")
	assert_eq(str(blank["reason"]), "At least one league must stay in Full Simulation.",
		"a floor rejection used the wrong reason")
	assert_eq(save.pending_detail_of("PL"), "", "a rejected floor still wrote PL")
	var empty := _sd_world("sd-last-full-one", ["PL"])
	var all_fast := SimulationDetail.queue_nation_floor(empty, "England", "")
	assert_eq(str(all_fast["code"]), "last_full_league", "a lone league dropped to Fast")
	var cancel := SimulationDetail.cancel_all(empty)
	assert_true(bool(cancel["ok"]), "cancelling a clean lone league failed")
	assert_eq(int(cancel["changed"]), 0, "cancelling a clean lone league rewrote rows")
	assert_eq(int(cancel["pending_count"]), 0, "a clean lone league reported pending switches")


func test_simulation_detail_custom_club_locks_league_upper_tier_and_summary() -> void:
	var save := _sd_world("sd-custom-club-lock")
	_sd_mark(save, ["CH"], "fast")
	var slot := _sd_club_in("CH")
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": slot, "custom_club_id": "club-1", "club_name": "Redbridge FC"}]))
	var host := SimulationDetail.lock_of(save, "CH")
	assert_true(bool(host["locked"]), "a league hosting a custom club stayed unlocked")
	assert_eq(str(host["code"]), "custom_club", "a hosted league used the wrong lock code")
	assert_eq(str(host["reason"]), "Locked to Full: hosts custom club Redbridge FC",
		"a hosted league used the wrong lock reason")
	assert_eq(host["custom_clubs"], ["Redbridge FC"], "the hosted lock dropped the club name")
	var upper := SimulationDetail.lock_of(save, "PL")
	assert_true(bool(upper["locked"]), "an upper tier above a hosted league stayed unlocked")
	assert_eq(str(upper["reason"]),
		"Locked to Full: required above CHAMPIONSHIP (hosts custom club Redbridge FC)",
		"an upper tier used the wrong lock reason")
	var other := SimulationDetail.lock_of(save, "LL")
	assert_false(bool(other["locked"]), "an unrelated league was locked")
	assert_eq(str(other["code"]), "", "an unlocked league reported a lock code")
	assert_eq(str(other["reason"]), "", "an unlocked league reported a lock reason")
	assert_eq(other["custom_clubs"], [], "an unlocked league reported custom clubs")
	var unknown := SimulationDetail.lock_of(save, "NOT-A-LEAGUE")
	assert_false(bool(unknown["locked"]), "an unknown league was locked")
	var reject := SimulationDetail.queue_competition(save, "CH", "fast")
	assert_false(bool(reject["ok"]), "a hosted league dropped to Fast")
	assert_eq(str(reject["code"]), "custom_club", "a hosted drop used the wrong code")
	assert_eq(str(reject["reason"]), "Locked to Full: hosts custom club Redbridge FC",
		"a hosted drop used the wrong reason")
	assert_eq(save.pending_detail_of("CH"), "", "a rejected hosted drop still wrote CH")
	var upper_reject := SimulationDetail.queue_competition(save, "PL", "fast")
	assert_false(bool(upper_reject["ok"]), "an upper tier dropped above a hosted league")
	assert_eq(str(upper_reject["code"]), "custom_club", "an upper-tier drop used the wrong code")
	assert_eq(str(upper_reject["reason"]),
		"Locked to Full: required above CHAMPIONSHIP (hosts custom club Redbridge FC)",
		"an upper-tier drop used the wrong reason")
	assert_eq(save.pending_detail_of("PL"), "", "a rejected upper-tier drop still wrote PL")
	var floor_reject := SimulationDetail.queue_nation_floor(save, "England", "")
	assert_false(bool(floor_reject["ok"]), "a nation hosting a custom club dropped to Fast")
	assert_eq(str(floor_reject["code"]), "custom_club", "a floor drop used the wrong code")
	assert_true(str(floor_reject["reason"]).contains("Redbridge FC"),
		"a floor drop did not name the custom club")
	var out := SimulationDetail.summary(save)
	var england := _sd_nation(out, "England")
	assert_eq(str(england["locked_floor"]), "CH", "the summary picked the wrong locked floor")
	assert_eq(str(england["lock_reason"]), "Locked to Full: hosts custom club Redbridge FC",
		"the summary picked the wrong lock reason")
	var comps: Array = england["competitions"]
	var pl_entry: Dictionary = comps[0]
	assert_true(bool(pl_entry["locked"]), "the summary left the upper tier unlocked")
	assert_eq(str(pl_entry["lock_code"]), "custom_club", "the upper tier lock code drifted")
	assert_true(str(pl_entry["lock_reason"]).contains("required above CHAMPIONSHIP"),
		"the upper tier lock reason drifted")
	var ch_entry: Dictionary = comps[1]
	assert_true(bool(ch_entry["locked"]), "the summary left the host league unlocked")
	assert_eq(str(ch_entry["lock_reason"]), "Locked to Full: hosts custom club Redbridge FC",
		"the host league lock reason drifted")
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": _sd_club_in("CH", 0), "custom_club_id": "club-1", "club_name": "Beta FC"},
		{"slot_id": _sd_club_in("CH", 1), "custom_club_id": "club-2", "club_name": "Alpha FC"}]))
	var both := SimulationDetail.lock_of(save, "CH")
	assert_eq(str(both["reason"]), "Locked to Full: hosts custom clubs Alpha FC, Beta FC",
		"two custom clubs used the wrong plural wording")
	assert_eq(both["custom_clubs"], ["Alpha FC", "Beta FC"], "the custom club names were not sorted")
	var upper_both := SimulationDetail.lock_of(save, "PL")
	assert_eq(str(upper_both["reason"]),
		"Locked to Full: required above CHAMPIONSHIP (hosts custom clubs Alpha FC, Beta FC)",
		"an upper tier missed the plural custom clubs")
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": slot, "custom_club_id": "club-1", "club_name": ""}]))
	var fallback := SimulationDetail.lock_of(save, "CH")
	assert_eq(str(fallback["reason"]),
		"Locked to Full: hosts custom club %s" % _sd_club_name(slot),
		"a nameless custom club did not fall back to the club row")
	save.put_meta(CustomClubLoadCheck.META_KEY, "not-json")
	var broken := SimulationDetail.lock_of(save, "CH")
	assert_false(bool(broken["locked"]), "broken custom club metadata locked a league")
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([{"custom_club_id": "club-3"}]))
	var slotless := SimulationDetail.lock_of(save, "CH")
	assert_false(bool(slotless["locked"]), "a slotless custom club entry locked a league")
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": slot, "custom_club_id": "club-1", "club_name": "Redbridge FC"}]))
	PLDatabase.execute("UPDATE club SET competition_id = 'PL' WHERE id = ?;", [slot])
	PLRepository.shared().invalidate()
	var promoted_host := SimulationDetail.lock_of(save, "PL")
	assert_eq(str(promoted_host["reason"]), "Locked to Full: hosts custom club Redbridge FC",
		"the lock did not follow the club's live league")
	var promoted_old := SimulationDetail.lock_of(save, "CH")
	assert_false(bool(promoted_old["locked"]), "the old league kept the lock after promotion")


func test_simulation_detail_custom_competition_is_locked_full() -> void:
	var save := _sd_world("sd-custom-competition", ["PL", "CH"])
	var cid := "custom:11111111-1111-4111-8111-111111111111"
	PLDatabase.execute(
		"INSERT INTO competition (id, name, short_name, season_label, country, rules) "
		+ "VALUES (?, 'Custom League', 'CUSTOMLEAGUE', '2026-27', 'England', ?);",
		[cid, JSON.stringify({"kind": "league"})])
	PLDatabase.execute(
		"INSERT INTO save_competition (competition_id, active, position) VALUES (?, 1, 99);",
		[cid])
	save.reload()
	assert_true(save.actives.has(cid), "the custom competition was not active")
	var lock := SimulationDetail.lock_of(save, cid)
	assert_true(bool(lock["locked"]), "a custom competition stayed unlocked")
	assert_eq(str(lock["code"]), "custom_competition", "a custom competition used the wrong code")
	assert_eq(str(lock["reason"]), "Locked to Full: custom competition",
		"a custom competition used the wrong reason")
	assert_eq(lock["custom_clubs"], [], "a custom competition reported custom clubs")
	var rejected := SimulationDetail.queue_competition(save, cid, "fast")
	assert_false(bool(rejected["ok"]), "a custom competition dropped to Fast")
	assert_eq(str(rejected["code"]), "custom_competition",
		"a rejected custom competition used the wrong code")
	var same := SimulationDetail.queue_competition(save, cid, "full")
	assert_true(bool(same["ok"]), "queueing a custom competition full failed")
	assert_eq(int(same["changed"]), 0, "queueing a custom competition full rewrote a row")
	var out := SimulationDetail.summary(save)
	var england := _sd_nation(out, "England")
	assert_eq(_sd_competition_ids(england), ["PL", "CH", cid],
		"the custom competition lost its nation placement")
	var last: Dictionary = (england["competitions"] as Array)[2]
	assert_true(bool(last["locked"]), "the summary left the custom competition unlocked")
	assert_eq(str(last["lock_code"]), "custom_competition", "the custom lock code drifted")
	assert_eq(str(last["lock_reason"]), "Locked to Full: custom competition",
		"the custom lock reason drifted")
	var cancelled := SimulationDetail.cancel_competition(save, cid)
	assert_true(bool(cancelled["ok"]), "cancelling a custom competition failed")
	assert_eq(int(cancelled["changed"]), 0, "cancelling a clean custom competition rewrote a row")


func test_simulation_detail_ungrouped_nation_and_empty_region_guards() -> void:
	var save := _sd_world("sd-minimal", ["PL"])
	var out := SimulationDetail.summary(save)
	var regions: Array = out["regions"]
	assert_eq(regions.size(), 1, "empty regions were listed")
	var europe: Dictionary = regions[0]
	assert_eq(str(europe["id"]), "europe", "the lone region left its seat")
	var england := _sd_nation(out, "England")
	assert_eq(str(england["current_floor"]), "PL", "the lone league left its floor")
	PLDatabase.execute(
		"INSERT INTO competition (id, name, short_name, season_label, country, rules) "
		+ "VALUES ('ZZZ', 'Orphan League', 'ORPHAN', '2026-27', '', ?);",
		[JSON.stringify({"kind": "league"})])
	PLDatabase.execute(
		"INSERT INTO save_competition (competition_id, active, position) VALUES ('ZZZ', 1, 99);")
	save.reload()
	var loose_out := SimulationDetail.summary(save)
	var loose_regions: Array = loose_out["regions"]
	assert_eq(loose_regions.size(), 2, "the orphan competition was dropped")
	var loose: Dictionary = loose_regions[1]
	assert_eq(str(loose["id"]), LeagueRegions.UNGROUPED, "the orphan competition left UNGROUPED")
	var nations: Array = loose["nations"]
	assert_eq(nations.size(), 1, "the orphan nation was duplicated")
	var orphan: Dictionary = nations[0]
	assert_eq(str(orphan["country"]), "", "the orphan nation invented a country")
	assert_eq(str(orphan["cycle"]), "europe", "the orphan nation invented a cycle")
	assert_eq(_sd_competition_ids(orphan), ["ZZZ"], "the orphan nation lost its competition")
	assert_eq(str(orphan["current_floor"]), "", "the orphan nation invented a floor")
	var lock := SimulationDetail.lock_of(save, "ZZZ")
	assert_false(bool(lock["locked"]), "the orphan competition was locked")


func test_simulation_detail_cancel_competition_all_and_pending_summary() -> void:
	var save := _sd_world("sd-cancel-flow")
	_sd_mark(save, ["CH", "LL2"], "fast")
	var up := SimulationDetail.queue_competition(save, "CH", "full")
	assert_true(bool(up["ok"]), "queueing CH full failed")
	var down := SimulationDetail.queue_competition(save, "LL", "fast")
	assert_true(bool(down["ok"]), "queueing LL fast failed")
	var out := SimulationDetail.summary(save)
	assert_eq(int(out["pending_count"]), 2, "the pending count drifted")
	var items: Array = out["pending_items"]
	assert_eq(items.size(), 2, "the pending items drifted")
	assert_eq(str((items[0] as Dictionary)["competition_id"]), "CH",
		"the pending items left their order")
	assert_eq(str((items[1] as Dictionary)["competition_id"]), "LL",
		"the pending items left their order")
	var spain := _sd_nation(out, "Spain")
	assert_eq(str(spain["current_floor"]), "LL", "Spain's current floor drifted")
	assert_eq(str(spain["target_floor"]), "", "Spain's target floor kept the dropped league")
	assert_true(bool(spain["has_pending"]), "Spain did not report its pending drop")
	var cancelled := SimulationDetail.cancel_competition(save, "CH")
	assert_true(bool(cancelled["ok"]), "cancelling CH failed")
	assert_eq(int(cancelled["changed"]), 1, "cancelling CH cleared the wrong row count")
	assert_eq(int(cancelled["pending_count"]), 1, "cancelling CH counted the wrong pending total")
	assert_eq(save.pending_detail_of("CH"), "", "cancelling CH left its pending switch")
	assert_eq(save.pending_detail_of("LL"), "fast", "cancelling CH also cleared LL")
	var repeat := SimulationDetail.cancel_competition(save, "CH")
	assert_true(bool(repeat["ok"]), "cancelling CH twice failed")
	assert_eq(int(repeat["changed"]), 0, "cancelling CH twice rewrote a row")
	var unknown := SimulationDetail.cancel_competition(save, "L1")
	assert_eq(str(unknown["code"]), "unknown_competition",
		"cancelling an inactive league passed")
	var null_cancel := SimulationDetail.cancel_competition(null, "PL")
	assert_eq(str(null_cancel["code"]), "unknown_competition", "cancelling on a null save passed")
	var rest := SimulationDetail.cancel_nation(save, "Spain")
	assert_true(bool(rest["ok"]), "cancelling Spain failed")
	assert_eq(int(rest["changed"]), 1, "cancelling Spain cleared the wrong row count")
	assert_eq(int(rest["pending_count"]), 0, "cancelling Spain left pending switches")
	assert_eq(save.pending_detail_of("LL"), "", "cancelling Spain left LL pending")
	var queued := SimulationDetail.queue_competition(save, "CH", "full")
	assert_true(bool(queued["ok"]), "queueing CH full again failed")
	var queued2 := SimulationDetail.queue_competition(save, "ELS", "fast")
	assert_true(bool(queued2["ok"]), "queueing ELS fast failed")
	var all := SimulationDetail.cancel_all(save)
	assert_true(bool(all["ok"]), "cancelling everything failed")
	assert_eq(int(all["changed"]), 2, "cancelling everything cleared the wrong row count")
	assert_eq(int(all["pending_count"]), 0, "cancelling everything left pending switches")
	assert_eq(save.pending_detail_of("CH"), "", "cancelling everything left CH pending")
	assert_eq(save.pending_detail_of("ELS"), "", "cancelling everything left ELS pending")
	var all_summary := SimulationDetail.summary(save)
	assert_eq(int(all_summary["pending_count"]), 0, "the clean summary reported pending switches")
	assert_eq(all_summary["pending_items"], [], "the clean summary listed pending items")
	var null_all := SimulationDetail.cancel_all(null)
	assert_eq(str(null_all["code"]), "unknown_competition", "cancelling everything on null passed")


func test_simulation_detail_owners_back_the_facade() -> void:
	var save := _sd_world("sd-owners")
	_sd_mark(save, ["CH"], "fast")
	assert_eq(SimulationDetail.FULL, SimulationDetailReads.FULL,
		"the facade drifted from the reads FULL constant")
	assert_eq(SimulationDetail.FAST, SimulationDetailReads.FAST,
		"the facade drifted from the reads FAST constant")
	assert_eq(SimulationDetail.LAST_FULL_REASON, SimulationDetailQueue.LAST_FULL_REASON,
		"the facade drifted from the queue last-Full reason")
	var ids: Array = SimulationDetailReads.active_chain(save, "England")
	assert_eq(ids, ["PL", "CH"], "the reads owner listed the wrong England chain")
	assert_eq(SimulationDetailReads.nation_of("PL"), "England",
		"the reads owner resolved the wrong nation")
	var hosts: Dictionary = SimulationDetailReads.hosts_of(save)
	assert_false(bool(SimulationDetailReads.lock_against("PL", hosts)["locked"]),
		"the reads owner locked a plain league")
	var queued: Dictionary = SimulationDetailQueue.queue_competition(save, "CH", "full")
	assert_true(bool(queued["ok"]), "the queue owner rejected a valid switch")
	assert_eq(SimulationDetailReads.effective_detail(save, "CH"), "full",
		"the reads owner missed the queued switch")
	var summary: Dictionary = SimulationDetailReads.summary(save)
	assert_eq(int(summary["pending_count"]), 1, "the reads owner dropped the queued switch")
	var cleared: Dictionary = SimulationDetailQueue.cancel_all(save)
	assert_true(bool(cleared["ok"]), "the queue owner failed to cancel")
	assert_eq(int(cleared["changed"]), 1, "the queue owner cleared the wrong rows")


class FakeNewsScreen:
	const MODE_INTEREST_NEWS := "interest_news"
	const MODE_REPORT := "report"
	var season = null
	var touch := false
	var mode := "interest_news"

	func refresh() -> void:
		pass
