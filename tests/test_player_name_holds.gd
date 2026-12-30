extends GdToolsTest


const DESKTOP := Vector2(1600.0, 900.0)
const PLAYER := "player"
const LEAGUE := "league"

var shortlist := LeaguePlayerInterestSheet.new()

var report := LeagueReportSheet.new()


func before_all() -> void:
	add_child(shortlist.strip)
	report.board.names = report.names
	add_child(report.report_layer())


func after_all() -> void:
	if is_instance_valid(shortlist.strip):
		shortlist.strip.queue_free()
	if is_instance_valid(report.board):
		report.board.queue_free()


func _player(id: String, name: String = "Marcus Rashford", pos: String = "ST",
		ovr: int = 82) -> Dictionary:
	return {"id": id, "name": name, "pos": pos, "ovr": ovr, "club_id": "ENG-MUN1",
		"club": "Manchester United", "next": "v MCI · 12/AUG", "status": "IN DEMAND · 3 BIDS"}


func _player_zone_ids(names: InterestNames) -> Array:
	var out: Array = []
	for zone in names.zones:
		if str(zone["kind"]) == InterestNames.PLAYER:
			out.append(str(zone["id"]))
	return out


func test_the_player_shortlist_publishes_a_name_zone() -> void:
	shortlist.strip.size = DESKTOP
	var items: Array = shortlist.layout(DESKTOP, {"query": "", "players": [_player("P-1")],
		"results": [], "page": 0, "pages": 1, "total": 1, "touch": false, "focus": ""})
	shortlist.settle(items, DESKTOP)
	assert_eq(shortlist.names.zones.size(), 1, "the row published no name zone")
	var zone: Dictionary = shortlist.names.zones[0]
	assert_eq(str(zone["kind"]), InterestNames.PLAYER, "the row zone is not a player")
	assert_eq(str(zone["id"]), "P-1", "the row zone lost its player")
	assert_eq(str(shortlist.names.entity_at((zone["rect"] as Rect2).get_center()).get("id", "")),
		"P-1", "the row zone did not read back")
	assert_eq(shortlist.names.at((zone["rect"] as Rect2).get_center()), "",
		"a player zone leaked into the club reader")


func _stats_view(extra: Dictionary = {}) -> Dictionary:
	var view := {"name": "SEASON ONE", "complete": false, "played": 3, "touch": false,
		"competitions": [{"id": "PL", "short": "PL"}],
		"filters": {"league": "", "month": "", "stat": "goals", "team": ""},
		"reports": [], "leaders": [{"player_id": "P-1", "name": "Ada Striker",
			"club_id": "ENG-ARS1", "club_name": "Arsenal", "competition_id": "PL",
			"stat_value": 7}]}
	view.merge(extra, true)
	return view


func test_the_stats_leader_publishes_a_name_zone_and_reads_gold() -> void:
	var sheet := LeagueStatsSheet.new()
	add_child(sheet.strip)
	sheet.strip.size = DESKTOP
	sheet.layout(DESKTOP, _stats_view({"player_interests": ["P-1"]}))
	var zones: Array = []
	for zone in sheet.names.zones:
		if str(zone["kind"]) == InterestNames.PLAYER:
			zones.append(zone)
	assert_eq(zones.size(), 1, "the leader published no name zone")
	assert_eq(str((zones[0] as Dictionary)["id"]), "P-1", "the leader zone lost its player")
	var name := sheet.strip._leaders[0]["name"] as Label
	assert_eq(name.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"a starred leader did not turn gold")
	sheet.strip.queue_free()


func _transfer_view() -> Dictionary:
	return {
		"windows": [], "any_open": true, "touch": false,
		"wars": [{"id": "W1", "player_id": "P-1", "player_name": "Ada Striker",
			"seller_name": "Arsenal", "bidders": 2, "lead": 100}],
		"recent_wars": [{"id": "W2", "player_id": "P-2", "player_name": "Bo Finisher",
			"seller_name": "Chelsea", "state": "closed"}],
		"loans": [{"id": "L1", "player_id": "P-3", "player_name": "Cy Loan",
			"loanee_name": "Everton", "loanee_club_id": "EVE", "end_date": "2027-06-30"}],
		"news": [{"headline": "ADA STRIKER JOINS ARSENAL", "player_id": "P-4",
			"player_name": "Ada Striker", "kind": "signing"}],
		"free_agents": [{"id": "P-5", "name": "Dee Agent", "pos": "ST", "ovr": 70,
			"last_club": "Leeds"}],
		"movers": [{"id": "D1", "player_id": "P-6", "player_name": "Eve Mover",
			"from_name": "Leeds", "to_name": "Hull", "fee": 1000000, "to_country": "ENG"}],
	}


func test_the_transfer_bands_publish_every_player_name() -> void:
	var sheet := LeagueTransferSheet.new()
	sheet.layout(DESKTOP, _transfer_view())
	var ids := _player_zone_ids(sheet.names)
	for player in ["P-1", "P-2", "P-3", "P-4", "P-5", "P-6"]:
		assert_true(ids.has(player), "the transfer bands lost %s" % player)


func test_the_news_feed_publishes_only_player_rows() -> void:
	var sheet := LeagueNewsSheet.new()
	sheet.layout(DESKTOP, {"count": 2, "touch": false, "page": {"starred": {}, "rows": [
		{"headline": "ADA STRIKER JOINS ARSENAL", "player_id": "P-1",
			"player_name": "Ada Striker", "kind": "signing"},
		{"headline": "ARSENAL UNDER FFP EMBARGO", "player_id": "", "kind": "ffp_embargo"},
	]}})
	assert_eq(_player_zone_ids(sheet.names), ["P-1"], "the feed missed or pinned an FFP row")


func test_the_deal_and_war_titles_publish_the_player() -> void:
	var deal := LeagueDealSheet.new()
	deal.layout(DESKTOP, {
		"empty": false, "player_id": "P-1", "deal": {"player_id": "P-1"},
		"state": "signed", "reason": "", "date": "2026-08-15",
		"terms": [["PLAYER", "Ada Striker"], ["FEE", "£1M"]],
		"checks": [], "timeline": [], "window": {}, "can_act": false,
		"free_agent": false,
	})
	assert_true(_player_zone_ids(deal.names).has("P-1"), "the deal sheet lost its player")
	var war := LeagueWarSheet.new()
	war.layout(DESKTOP, {
		"empty": false, "player_id": "P-1", "player_name": "Ada Striker",
		"seller_id": "ARS", "seller_name": "Arsenal", "seller_country": "ENG",
		"top": [], "total": 0, "more": false, "pick": "", "state": "open",
		"closes_on": "2026-09-01", "opens_on": "2026-08-01", "can_act": false,
		"timeline": [],
	})
	assert_eq(_player_zone_ids(war.names), ["P-1"], "the war sheet lost its player")


func _report_view() -> Dictionary:
	return {"fixture": {"id": "gw01-ARS-CFC", "matchday": 1, "kickoff": "2026-08-15",
		"home_club_id": "ARS", "away_club_id": "CFC", "home_name": "Arsenal",
		"away_name": "Chelsea", "home_goals": 2, "away_goals": 0, "status": "played"},
		"events": [{"minute": 12, "kind": "goal", "club_id": "ARS",
			"player_name": "A. Striker", "player_id": "P-12"},
			{"minute": 30, "kind": "yellow", "club_id": "CFC",
				"player_name": "C. Pivot", "player_id": "P-30"}],
		"highlights": [], "interests": [], "player_interests": [], "roundup": []}


func test_each_event_line_publishes_the_player_name_zone() -> void:
	report.layout(DESKTOP, _report_view())
	var players: Array = []
	for zone in report.names.zones:
		if str(zone["kind"]) == InterestNames.PLAYER:
			players.append(str(zone["id"]))
	assert_true(players.has("P-12") and players.has("P-30"), "an event lost its player zone")
	var gold := _report_view()
	gold["player_interests"] = ["P-30"]
	report.layout(DESKTOP, gold)
	var ink := Color.TRANSPARENT
	for line in report.strip._lines:
		if (line as ResultEventLine).minute.text == "30'":
			ink = (line as ResultEventLine).detail.get_theme_color("font_color")
	assert_eq(ink, UiTheme.color(&"gold"), "a starred player's card lost its gold")


func test_the_top_scorer_line_publishes_a_player_name_zone() -> void:
	var sheet := LeaguePodiumSheet.new()
	sheet.names = InterestNames.new()
	sheet.layout(DESKTOP, {"summary": {"competitions": [{
		"id": "PL", "name": "Premier League", "short": "PL",
		"champion": {"club": "Arsenal", "points": 88},
		"runner_up": {"club": "Chelsea", "points": 84}, "europe": [], "relegated": [],
		"top_scorers": [{"player_id": "P-9", "name": "Haaland", "goals": 31}],
		"table": [], "rules": {},
	}]}, "name": "Test League", "season": "2026/27", "continental": [], "touch": false})
	var zones: Array = []
	for zone in sheet.names.zones:
		if str(zone["kind"]) == InterestNames.PLAYER:
			zones.append(zone)
	assert_eq(zones.size(), 1, "the top scorer published no name zone")
	assert_eq(str((zones[0] as Dictionary)["id"]), "P-9", "the scorer zone lost its player")


func test_the_star_toggle_is_a_png_and_compacts_for_a_phone() -> void:
	var back := Rect2(24.0, 10.0, 104.0, 34.0)
	var close := Rect2(600.0, 10.0, 44.0, 34.0)
	var wide := WikiInterest.rect(Vector2(660.0, 400.0), back, close)
	assert_eq(wide.size.x, WikiInterest.W, "a desktop star door changed width")
	var compact := WikiInterest.rect(Vector2(660.0, 400.0), back, close, true)
	assert_eq(compact.size.x, WikiInterest.COMPACT_W, "the compact star door is not 44 wide")
	assert_not_null(WikiInterest.star_texture(), "the star toggle has no PNG")
	var view := WikiChromeView.new()
	add_child(view)
	WikiInterest.show(view, compact, "STARRED", true, false, true)
	WikiInterest.show(view, compact, "STAR", false, false, true)
	view.queue_free()


func test_the_search_lane_reserves_the_star_toggle() -> void:
	var season := _StarSeason.new()
	var page := {"page": PLAYER, "id": "P-1"}
	assert_eq(WikiSearch.lane(page, season, false, false),
		WikiInterest.W + WikiInterest.GAP + 12.0, "the desktop search lane lost the star")
	assert_eq(WikiSearch.lane(page, season, true, true),
		68.0 + 12.0 + WikiInterest.COMPACT_W + WikiInterest.GAP,
		"the phone search lane lost the compact star")
	assert_eq(WikiSearch.lane(page, null, false, false), 0.0,
		"a seasonless player page reserved a star lane")
	assert_eq(WikiSearch.lane({"page": LEAGUE, "id": "PL"}, season, false, false), 0.0,
		"a league page reserved a star lane")


class _StarSeason:
	var record = {}


func test_the_market_grid_hold_zones_stay_inside_their_cells() -> void:
	var view := {"date": "2026-08-20", "touch": false, "windows": [], "any_open": true,
		"wars": [], "recent_wars": [], "loans": [], "news": [], "free_agents": [],
		"movers": [], "pipelines": [], "corridors": []}
	for i in range(4):
		view["movers"].append({"id": "D%d" % i, "player_id": "P-M%d" % i,
			"player_name": "A Very Long Mover Name %d" % i, "from_name": "Arsenal",
			"to_name": "Chelsea", "fee": 1_000_000, "to_country": "ENG"})
		view["news"].append({"id": "N%d" % i, "deal_id": "D%d" % i,
			"headline": "A Very Long Headline %d" % i, "player_id": "P-N%d" % i,
			"player_name": "A Very Long News Player Name %d" % i, "kind": "signing"})
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(411, 914)]:
		for density in [1.0, 2.0]:
			TestUiGridProbe.sync(density)
			var tag := "at %s density %s" % [str(vp), str(density)]
			var sheet := LeagueTransferSheet.new()
			var items := sheet.layout(vp, view)
			var grid := TestUiGridProbe.layout(vp)
			var cell_w := float(grid["cell_w"])
			var cells: Array = []
			for raw in items:
				var item: Dictionary = raw
				var kind := str(item.get("kind", ""))
				var id := str(item.get("id", ""))
				if kind == "mover" or (kind == "market_row" and id.begins_with("deal:")):
					cells.append(item)
			assert_eq(cells.size(), 8, "the mover/news grid lost rows %s" % tag)
			for raw in cells:
				var rect: Rect2 = (raw as Dictionary)["rect"]
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a mover/news cell lost its width %s" % tag)
			for zone in sheet.names.zones:
				if str(zone.get("kind", "")) != InterestNames.PLAYER:
					continue
				var zr: Rect2 = zone["rect"]
				var host := false
				for raw in cells:
					if ((raw as Dictionary)["rect"] as Rect2).encloses(zr):
						host = true
						break
				assert_true(host, "a player hold zone left its cell %s" % tag)
			var trail := InterestNames.trail(Rect2(100.0, 0.0, 120.0, 20.0),
				UiTheme.bold(), "A Very Very Long Player Name ".repeat(4), 9, 8.0)
			assert_almost_eq(trail.size.x, 112.0, 0.01,
				"the trail hold zone was not clamped to its cell %s" % tag)
			assert_gte(trail.position.x, 100.0 - 0.01,
				"the trail hold zone slipped left of its cell %s" % tag)
	TestUiGridProbe.sync(1.0)
