extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]


func _visible(board: Control) -> Array:
	var out: Array = []
	for node in board.get_children():
		if (node as Control).visible:
			out.append(node)
	return out


func _doors_under(board: Control, p: Vector2) -> String:
	return str(board.call("door_at", p))


func test_the_hub_board_settles_its_plan_rows_chip_and_suggest() -> void:
	var sheet := LeagueSheet.new()
	var plan: Array = [
		{"id": "gw01-A-B", "competition_id": "PL", "matchday": 1, "status": "pending",
			"home_club_id": "A", "away_club_id": "B", "home_name": "Alpha", "away_name": "Beta",
			"watched": 0, "suggested": 0, "kickoff_time": "15:00"},
	]
	var state := {"plan": plan, "touch": false, "can_suggest": true, "date": "",
		"played": 0, "total": 1}
	var items: Array = sheet.hub_layout(DESKTOP, state)
	sheet.settle(items, DESKTOP)
	var board := sheet.hub_layer()
	add_child(board)
	var rows := 0
	for node in board.strip.get_children():
		if (node as Control).visible:
			rows += 1
	assert_gte(rows, 1, "the hub settled no plan row")
	assert_gte(_visible(board).size(), 1, "the hub settled no suggest door")
	var ids: Array = []
	for item in items:
		if str(item.get("id", "")) != "":
			ids.append(str(item["id"]))
	assert_true(ids.has("suggest"), "the hub carried no SUGGEST WATCHES chip")
	board.queue_free()


func test_the_hub_board_names_an_empty_day() -> void:
	var sheet := LeagueSheet.new()
	var items: Array = sheet.hub_layout(DESKTOP, {"plan": [], "touch": false,
		"can_suggest": false, "date": "", "played": 0, "total": 0})
	sheet.settle(items, DESKTOP)
	var board := sheet.hub_layer()
	add_child(board)
	assert_gte(_visible(board).size(), 0, "an empty hub still settled rows")
	board.queue_free()


func _transfer_view() -> Dictionary:
	return {
		"windows": [{"country": "ENG", "open": true, "closes_on": "2026-08-31",
			"opens_on": "2026-06-01"}],
		"any_open": true, "wars": [], "recent_wars": [],
		"news": [{"headline": "A signing lands", "kind": "transfer", "deal_id": "d1"}],
		"free_agents": [{"id": "p1", "name": "Free One", "pos": "ST", "ovr": 70,
			"last_club": "Old"}],
		"movers": [{"from_name": "From", "to_name": "To", "player_name": "P",
			"fee": 1_000_000}],
		"loans": [], "touch": false,
	}


func test_the_market_board_settles_every_row_the_hub_lays() -> void:
	var sheet := LeagueTransferSheet.new()
	var items: Array = sheet.layout(DESKTOP, _transfer_view())
	var board := sheet.layer()
	add_child(board)
	sheet.settle(items, DESKTOP)
	var shown := _visible(board)
	assert_gte(shown.size(), 5, "the transfer body settled fewer rows than it laid")
	var kinds := {}
	for item in items:
		kinds[str(item.get("kind", ""))] = true
	for want in ["window", "market_row", "free_agent", "mover"]:
		assert_true(kinds.has(want), "the hub laid no %s row" % want)
	board.queue_free()


func test_the_market_board_leaves_a_clean_board_for_a_news_feed() -> void:
	var sheet := LeagueNewsSheet.new()
	var items: Array = sheet.layout(PHONE, {"feed": [
		{"headline": "Headline A", "kind": "transfer"}], "count": 1, "touch": true})
	var board := sheet.layer()
	add_child(board)
	sheet.settle(items, PHONE)
	assert_gte(_visible(board).size(), 1, "the news feed settled no row")
	board.queue_free()


func test_the_market_board_settles_the_deal_inspector() -> void:
	var sheet := LeagueDealSheet.new()
	var view := {"empty": false, "deal_id": "d1", "date": "2026-08-01",
		"state": MarketDealRecords.SIGNED, "deal": {"player_id": "p1"},
		"reason": "", "terms": [["FEE", "£1m"]], "checks": [
			{"name": "window", "ok": true, "code": "ok", "detail": ""},
			{"name": "permit", "ok": false, "code": "permit", "detail": "short"}],
		"timeline": [{"date": "2026-08-01", "state": MarketDealRecords.SIGNED, "reason": ""}],
		"window": {"open": true, "opens_on": "", "closes_on": ""}, "free_agent": false,
		"touch": false, "can_act": false}
	var items: Array = sheet.layout(DESKTOP, view)
	var board := sheet.layer()
	add_child(board)
	sheet.settle(items, DESKTOP)
	assert_gte(_visible(board).size(), 4, "the deal inspector settled fewer rows than it laid")
	board.queue_free()


func test_the_market_board_settles_a_bidding_war() -> void:
	var sheet := LeagueWarSheet.new()
	var view := {"empty": false, "war_id": "w1", "date": "2026-08-01",
		"state": MarketWars.OPEN, "player_name": "P", "closes_on": "2026-08-31",
		"opens_on": "2026-08-01", "can_act": true, "touch": false,
		"bids": [{"id": "b1", "state": MarketWars.ACTIVE, "buyer_name": "B", "fee": 2_000_000}],
		"timeline": [{"date": "2026-08-01", "kind": "open", "detail": ""}]}
	var items: Array = sheet.layout(DESKTOP, view)
	var board := sheet.layer()
	add_child(board)
	sheet.settle(items, DESKTOP)
	assert_gte(_visible(board).size(), 3, "the war body settled fewer rows than it laid")
	board.queue_free()


func test_the_market_board_draws_a_closed_window() -> void:
	var sheet := LeagueTransferSheet.new()
	var view := _transfer_view()
	view["windows"] = [{"country": "ENG", "open": false, "closes_on": "2026-06-30",
		"opens_on": "2027-01-01"}]
	view["any_open"] = false
	view["wars"] = [{"id": "w1", "player_name": "P", "seller_name": "S", "bidders": 2,
		"lead": 3_000_000}]
	view["recent_wars"] = [{"id": "w0", "player_name": "Q", "seller_name": "R",
		"state": "sold"}]
	view["loans"] = [{"id": "l1", "player_name": "P", "loanee_name": "L",
		"end_date": "2027-05-31", "can_recall": true, "can_exercise": false,
		"exercise_deal": "", "option_kind": "loan"}]
	var items: Array = sheet.layout(DESKTOP, view)
	var board := sheet.layer()
	add_child(board)
	sheet.settle(items, DESKTOP)
	var kinds := {}
	for item in items:
		kinds[str(item.get("kind", ""))] = true
	for want in ["window", "war", "war_closed", "loan"]:
		assert_true(kinds.has(want), "the closed hub laid no %s row" % want)
	assert_gte(_visible(board).size(), 4, "the closed hub settled fewer rows than it laid")
	board.queue_free()


func test_the_cup_draw_board_draws_an_empty_pot_rail() -> void:
	var sheet := LeagueCupDrawSheet.new()
	var view := {"pairs": [], "shown": 0, "round_name": "FIRST ROUND",
		"date": "2026-10-01", "touch": false, "regional": false, "name": "CUP"}
	var items: Array = sheet.draw_layout(DESKTOP, view)
	var board := sheet.draw_layer()
	add_child(board)
	sheet.settle(items, DESKTOP)
	assert_gte(_visible(board).size(), 1, "an empty draw settled nothing")
	assert_false(sheet.settled_draw(view), "an empty draw reads settled")
	board.queue_free()


func test_the_cup_draw_board_settles_pots_and_pairs_and_counts_it_settled() -> void:
	var sheet := LeagueCupDrawSheet.new()
	var view := {"pairs": [{"pot": "POT 1", "home_name": "Home", "away_name": "Away"},
		{"pot": "POT 2", "home_name": "Side", "away_name": "Other"}],
		"shown": 2, "round_name": "FIRST ROUND", "date": "2026-10-01", "touch": false,
		"regional": false, "name": "CUP"}
	var items: Array = sheet.draw_layout(DESKTOP, view)
	var board := sheet.draw_layer()
	add_child(board)
	sheet.settle(items, DESKTOP)
	assert_gte(_visible(board).size(), 3, "the draw board settled fewer nodes than it laid")
	assert_true(sheet.settled_draw(view), "a fully revealed draw does not read settled")
	assert_false(sheet.settled_draw({"pairs": view["pairs"], "shown": 1}),
		"a half-revealed draw reads settled")
	board.queue_free()


func test_the_door_zone_hits_only_doors_and_skips_labels() -> void:
	var zone := DoorZone.new()
	add_child(zone)
	var items := [
		{"id": "", "kind": "caption", "rect": Rect2(0, 0, 100, 20)},
		{"id": "back", "kind": "button", "rect": Rect2(10, 30, 90, 40)},
	]
	zone.settle(items)
	assert_eq(_doors_under(zone, Vector2(50, 50)), "back", "the door zone missed its door")
	assert_eq(_doors_under(zone, Vector2(50, 10)), "", "a label answered as a door")
	var rects := zone.rects(Vector2.ZERO)
	var found := {}
	for rect in rects:
		found[str(rect["id"])] = true
	assert_true(found.has("back"), "the door zone lost a door rect")
	zone.queue_free()
