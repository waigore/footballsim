extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_ui_453")
var CACHE_DIR := TestScratch.dir("cache_market_ui_453")
var FIXTURE := TestScratch.dir("fixture_market_ui_453").path_join("world.sqlite")
const SEED := 7453
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"

var current: LeagueSeasonClock = null


func _split2(vp: Vector2) -> Dictionary:
	return TestUiGridProbe.layout(vp, TestUiGridProbe.MIN_COL_W, 2, TestUiGridProbe.GUTTER)


func _two_pane(vp: Vector2) -> bool:
	return int(_split2(vp)["cols"]) >= 2


func _bid_lane_x(vp: Vector2) -> float:
	var split := _split2(vp)
	return 24.0 + minf(LeagueWarSheet.SELLER_W, float(split["cell_w"])) \
		+ float(split["gutter"])


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var script: Script = load("res://tools/market_sim/ui_fixture.gd")
	var built: Dictionary = script.run({"out": FIXTURE, "seed": str(SEED), "deals": "8"})
	assert_true(bool(built.get("ok", false)), "the ui-fixture could not be written")


func after_all() -> void:
	_close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _close() -> void:
	if current != null:
		current.close()
		current = null


func _open() -> LeagueSeasonClock:
	_close()
	current = LeagueSeasonClock.open(FIXTURE)
	assert_not_null(current, "the ui-fixture save did not open")
	return current


func _clubs() -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
		out.append(str(row["id"]))
	return out


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _terms(player_id: String, fee: int = 100_000, wage: int = -1) -> Dictionary:
	var current_wage := int(MarketDealRecords.active_contract(player_id).get("wage", 5000))
	return {"fee": fee, "wage": current_wage if wage < 0 else wage, "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}


func _propose(season: LeagueSeasonClock, from: String, to: String, player: String,
		terms: Dictionary, date: String = DATE) -> String:
	return str(MarketDeals.propose(season.save, from, to, player, terms, date).get("deal", ""))


func _registration(player_id: String, club_id: String) -> Dictionary:
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	return MarketDealRecords.registration(player_id, str(club.get("competition_id", "")))


func test_force_skips_consent_cash_and_ffp_but_not_the_window() -> void:
	var season := _open()
	var clubs := _clubs()
	var closed_from := str(clubs[0])
	var closed_player := _player_at(closed_from)
	var closed := _propose(season, closed_from, str(clubs[1]), closed_player,
		_terms(closed_player, 100_000), CLOSED)
	var refused := MarketDeals.force(closed, CLOSED)
	assert_eq(str(refused.get("state", "")), MarketDealRecords.FAILED,
		"force signed through a closed window")
	assert_eq(str(refused.get("reason", "")), MarketDealRules.WINDOW_CLOSED,
		"the closed-window force lost its code")

	var from := str(clubs[2])
	var to := str(clubs[3])
	var player := _player_at(from)
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var forced := MarketDeals.force(_propose(season, from, to, player,
		_terms(player, 999_000_000, maxi(wage - 1000, 1))), DATE)
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"force did not skip consent, cash and FFP: %s" % str(forced.get("reason", "")))
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player]).get("club_id", "")), to, "the forced player did not move")


func test_a_forced_signing_past_a_full_list_reads_ineligible() -> void:
	var season := _open()
	var clubs := _clubs()
	var seller := str(clubs[4])
	var buyer := str(clubs[5])
	var competition := str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[buyer]).get("competition_id", ""))
	var used := MarketLists.slots_used(buyer, competition)
	var spare: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id <> ? AND age >= 21 AND id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = ?) LIMIT ?;",
			[buyer, competition, maxi(MarketLists.SLOTS - used, 0)]):
		spare.append(str(row["id"]))
	for id in spare:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
			+ "kind, state, reason, deal_id, season_index, u21_exempt) "
			+ "VALUES (?, ?, ?, 'permanent', 'registered', '', '', 0, 0);",
			[id, competition, buyer])
	assert_gte(MarketLists.slots_used(buyer, competition), MarketLists.SLOTS,
		"the probe did not fill the list")
	var player := _player_at(seller)
	var out := MarketDeals.force(_propose(season, seller, buyer, player, _terms(player), DATE), DATE)
	assert_eq(str(out.get("state", "")), MarketDealRecords.SIGNED,
		"a full list voided the forced deal: %s" % str(out.get("reason", "")))
	var registration := _registration(player, buyer)
	assert_eq(str(registration.get("state", "")), "ineligible",
		"a full-list signing reads as registered")
	assert_eq(str(registration.get("reason", "")), "list_full",
		"the registration lost its list code")
	for id in spare:
		PLDatabase.execute(
			"DELETE FROM player_registration WHERE player_id = ? AND club_id = ?;", [id, buyer])


func test_block_kills_the_instance_and_vetoes_the_buyer_for_the_window() -> void:
	var season := _open()
	var clubs := _clubs()
	var from := str(clubs[6])
	var buyer := str(clubs[7])
	var other := str(clubs[8])
	var player := _player_at(from)
	var deal := _propose(season, from, buyer, player, _terms(player))
	MarketDeals.agree(deal, DATE)
	var blocked := MarketDeals.block(deal, DATE, "veto")
	assert_eq(str(blocked.get("state", "")), MarketDealRecords.BLOCKED, "the veto did not land")
	var again := MarketDeals.agree(_propose(season, from, buyer, player, _terms(player)), DATE)
	assert_eq(str(again.get("reason", "")), MarketDealRules.BLOCKED,
		"the same buyer escaped the veto")
	var else_where := MarketDeals.agree(_propose(season, from, other, player, _terms(player)), DATE)
	assert_ne(str(else_where.get("reason", "")), MarketDealRules.BLOCKED,
		"another buyer inherited the veto")


func test_rewrite_reruns_every_validator_and_can_fail() -> void:
	var season := _open()
	var clubs := _clubs()
	var from := str(clubs[9])
	var to := str(clubs[10])
	var player := _player_at(from)
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var cut := _terms(player, 100_000, maxi(wage - 1000, 1))
	var deal := _propose(season, from, to, player, cut)
	var refused := MarketDeals.agree(deal, DATE)
	assert_eq(str(refused.get("reason", "")), MarketDealRules.CONSENT, "the cut was not refused")
	var again := MarketDeals.rewrite(deal, cut, DATE)
	assert_eq(str(again.get("reason", "")), MarketDealRules.CONSENT,
		"the rewrite did not re-run the consent check")
	var fixed := MarketDeals.rewrite(deal, _terms(player, 100_000, wage), DATE)
	assert_ne(str(fixed.get("reason", "")), MarketDealRules.CONSENT,
		"the rewritten terms still failed consent")


class FakeScreen extends RefCounted:
	const MODE_HUB := LeagueModes.MODE_HUB
	const MODE_WIZARD := LeagueModes.MODE_WIZARD
	const MODE_LOAD := LeagueModes.MODE_LOAD
	const MODE_TRANSFERS := LeagueModes.MODE_TRANSFERS
	const MODE_DEAL := LeagueModes.MODE_DEAL
	const MODE_WAR := LeagueModes.MODE_WAR
	const MODE_NEWS := LeagueModes.MODE_NEWS
	const MODE_NETWORKS := LeagueModes.MODE_NETWORKS
	const MODE_CUP_DRAW := LeagueModes.MODE_CUP_DRAW
	var season: LeagueSeasonClock = null
	var mode := LeagueModes.MODE_TRANSFERS
	var touch := false
	var deal_id := ""
	var war_id := ""
	var market_view := ""
	var state := LeagueUiState.new()
	var body = null
	var focus := LeagueFieldFocus.new()
	var delete := LeagueDelete.new()
	var market_confirm := MarketGodConfirm.new()
	var nav := LeagueNavStack.new()
	var panel := LeaguePanel.new()
	var pages = null
	var refreshes := 0
	func _init(owner: LeagueSeasonClock) -> void:
		season = owner
		pages = self
	func refresh() -> void:
		refreshes += 1
	func push_page() -> void:
		nav.push(LeagueNavStack.snapshot(self))
	func close() -> void:
		pass
	func show_report(_fixture_id: String) -> void:
		pass
	func show_roundup(_reports: Array) -> void:
		pass
	func open_season(_target: LeagueSeasonClock, _show_podium: bool = false) -> void:
		pass
	func delete_confirm_open() -> bool:
		return false


func _fake(season: LeagueSeasonClock) -> FakeScreen:
	return FakeScreen.new(season)


func _signed_deal(index: int = 0) -> Dictionary:
	var rows := PLDatabase.rows(
		"SELECT * FROM deal WHERE state = 'signed' ORDER BY fee DESC, id;")
	if rows.is_empty():
		return {}
	return rows[clampi(index, 0, rows.size() - 1)]


func test_the_hub_surfaces_windows_news_free_agents_and_movers() -> void:
	var season := _open()
	var fake := _fake(season)
	var view := LeagueMarketView.hub(fake)
	assert_eq((view.get("windows", []) as Array).size(), MarketWindows.codes().size(),
		"the hub lost an association band")
	assert_false((view.get("news", []) as Array).is_empty(), "the hub carried no news")
	assert_false((view.get("free_agents", []) as Array).is_empty(), "the hub carried no free agents")
	assert_false((view.get("movers", []) as Array).is_empty(), "the hub carried no top movers")
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var items: Array = LeagueTransferSheet.new().layout(vp, view)
		var kinds := {}
		for item in items:
			kinds[str(item["kind"])] = true
		for want in ["window", "market_row", "free_agent", "mover", "button"]:
			assert_true(kinds.has(want), "the hub lost its %s row at %s" % [want, vp])


func test_the_inspector_names_the_state_the_reason_and_the_god_doors() -> void:
	var season := _open()
	var fake := _fake(season)
	var signed := _signed_deal(0)
	assert_false(signed.is_empty(), "the fixture holds no signed deal")
	fake.deal_id = str(signed["id"])
	LeagueMarketDoors.ask(fake, "force")
	assert_false(fake.market_confirm.is_open(), "a signed deal opened a god confirm")
	var view := LeagueMarketDealView.deal(fake)
	assert_eq(str(view.get("state", "")), MarketDealRecords.SIGNED, "the inspector lost the state")
	assert_false(bool(view.get("can_act", true)), "a signed deal still offers god doors")
	var vp := Vector2(1600, 900)
	var items: Array = LeagueDealSheet.new().layout(vp, view)
	var doors := 0
	var terms := 0
	var verdict := false
	var route: Dictionary = {}
	var package: Dictionary = {}
	var flagged := 0
	for item in items:
		if str(item["id"]).begins_with(MarketMenu.ACT):
			doors += 1
		if str(item["kind"]) == "term":
			terms += 1
		if str(item["kind"]) == "verdict":
			verdict = true
		if str(item["kind"]) == "outcome":
			route = item
		if str(item["kind"]) == "package":
			package = item
		if item.get("seller_flag") != null and item.get("buyer_flag") != null:
			flagged += 1
	assert_eq(doors, 0, "a signed deal still offers god buttons")
	assert_eq(terms, 0, "the inspector still paints kv term rows")
	assert_true(verdict, "the inspector lost its verdict strip")
	assert_false(route.is_empty(), "the inspector lost its route card")
	assert_false(package.is_empty(), "the inspector lost its package card")
	assert_eq(flagged, 1, "the route card lost its two club flags")
	var inline := 0
	for item in items:
		if str(item.get("id", "")).begins_with("god:"):
			inline += 1
	assert_eq(inline, 0, "the inspector still paints an inline god door")

	var forced := PLDatabase.row(
		"SELECT * FROM deal WHERE state = 'signed' AND god = 'force' ORDER BY id LIMIT 1;")
	if not forced.is_empty():
		fake.deal_id = str(forced["id"])
		var forced_view := LeagueMarketDealView.deal(fake)
		var notes := {}
		for check in forced_view.get("checks", []):
			var row: Dictionary = check
			assert_true(bool(row.get("ok", false)),
				"a forced signed deal shows a live blocker: %s" % str(row.get("code", "")))
			notes[str(row.get("name", ""))] = str(row.get("detail", ""))
		assert_eq(str(notes.get("wage_budget", "")), "wage_budget_override",
			"the sealed wage check lost its override note")
		assert_eq(str(notes.get("ffp", "")), "ffp_override",
			"the sealed ffp check lost its override note")
		assert_eq(str(notes.get("list", "")), "arrears_override",
			"the sealed list check lost its override note")

	var failed := PLDatabase.row(
		"SELECT * FROM deal WHERE state = 'failed' ORDER BY id LIMIT 1;")
	if not failed.is_empty():
		fake.deal_id = str(failed["id"])
		var fail_view := LeagueMarketDealView.deal(fake)
		assert_eq(str(fail_view.get("state", "")), MarketDealRecords.FAILED,
			"the inspector lost a failed state")
		assert_true(str(fail_view.get("reason", "")) != "",
			"the inspector lost the reason code a deal failed with")
		var failed_window := bool((fail_view.get("window", {}) as Dictionary).get(
			"open", false))
		var failed_free := bool(fail_view.get("free_agent", false))
		assert_eq(bool(fail_view.get("can_act", true)), failed_window or failed_free,
			"a failed deal lost its rewrite strip rule")


func test_a_signed_deal_view_reads_the_recorded_seal_verdict() -> void:
	var season := _open()
	var fake := _fake(season)
	var signed := _signed_deal(0)
	fake.deal_id = str(signed["id"])
	var view := LeagueMarketDealView.deal(fake)
	var list_note := "arrears_override" if str(signed.get("god", "")) == "force" else "at signing"
	for check in view.get("checks", []):
		var row: Dictionary = check
		assert_true(bool(row.get("ok", false)),
			"a signed deal still shows a live blocker: %s" % str(row.get("code", "")))
		match str(row.get("name", "")):
			"club":
				assert_eq(str(row.get("detail", "")), "sealed", "the sealed club check lost its note")
			"window":
				assert_eq(str(row.get("detail", "")), "sealed", "the sealed window check lost its note")
			"list":
				assert_eq(str(row.get("detail", "")), list_note,
					"the sealed list check lost its note")
	assert_eq(str(view.get("briefing", "")), MarketDealCopy.briefing(view),
		"the view lost its briefing")
	assert_false(str(view.get("briefing", "")).contains("NO REFUSAL"),
		"the briefing repeated the verdict")
	assert_eq(MarketDealCopy.verdict("signed", "", ""), "SIGNED · NO REFUSAL",
		"a clean signed deal lost its verdict")
	assert_eq(MarketDealCopy.verdict("agreed", "", ""), "AGREED",
		"an open deal claimed no refusal")
	assert_eq(MarketDealCopy.verdict("clearance_pending", "", "2026-09-01"),
		"AWAITING CLEARANCE · CLEARS 2026-09-01", "clearance lost its standing copy")
	assert_eq(MarketDealCopy.check_result({"name": "club", "ok": false, "code": "not_at_club"}),
		"HE IS NOT AT THAT CLUB", "a failure kept its raw code")
	assert_eq(MarketDealCopy.check_result(
		{"name": "wage_budget", "ok": true, "detail": "wage_budget_override"}),
		"OVERRIDDEN BY GOD · WAGE BUDGET", "an override lost its note")
	for state in ["agreed", "clearance_pending", "signed", "failed", "blocked", "collapsed"]:
		var line := MarketDealCopy.briefing({"state": state, "player_name": "Ada",
			"from_name": "Arsenal", "to_name": "Chelsea", "fee_text": "£5.0M",
			"wage_text": "£20K/WK", "reason": "no_cash"})
		assert_true(line != "", "the %s briefing is empty" % state)
		assert_false(line.contains("NO REFUSAL"), "the %s briefing claimed no refusal" % state)


func test_a_sealed_view_keeps_permit_and_cup_tied_warnings() -> void:
	var view := {
		"empty": false, "deal_id": "deal:warn:1", "deal": {}, "player_id": "P-1",
		"player_name": "Ada", "from_name": "Arsenal", "to_name": "Chelsea",
		"from_id": "ENG-ARS1", "to_id": "ENG-CHE1", "from_country": "ENG",
		"to_country": "ENG", "fee_text": "£5.0M", "wage_text": "£20K/WK",
		"agent_text": "£0", "bonus_text": "£0", "sell_on_text": "0%", "years": 3,
		"date": DATE, "state": "signed", "reason": "", "clears_on": "", "details": false,
		"trail": true, "touch": false, "can_act": false, "window": {"open": true},
		"timeline": [],
		"checks": [
			{"name": "club", "ok": true, "code": "ok", "detail": "sealed", "warning": false},
			{"name": "permit", "ok": true, "code": "permit", "warning": true,
				"detail": "SIGNS UNREGISTERED · PERMIT 50 / 72"},
			{"name": "cup_tied", "ok": true, "code": "cup_tied", "warning": true,
				"detail": "CUP-TIED · FA CUP"},
		],
	}
	var items: Array = LeagueDealSheet.new().layout(Vector2(1600, 900), view)
	var shown := {}
	for item in items:
		if str(item["kind"]) == "check":
			shown[str((item["row"] as Dictionary).get("name", ""))] = true
	assert_true(shown.has("permit"), "the sealed deal hid its permit warning")
	assert_true(shown.has("cup_tied"), "the sealed deal hid its cup-tied warning")
	assert_false(shown.has("club"), "the sealed deal painted a pass without Details")
	view["details"] = true
	var opened: Array = LeagueDealSheet.new().layout(Vector2(1600, 900), view)
	var seen := {}
	for item in opened:
		if str(item["kind"]) == "check":
			seen[str((item["row"] as Dictionary).get("name", ""))] = true
	assert_true(seen.has("club"), "Details did not reveal the passes")


func test_market_sheet_rows_are_frameless_except_plate_callouts() -> void:
	var view := {
		"empty": false, "deal_id": "deal:style:1", "deal": {}, "player_id": "P-1",
		"player_name": "Ada", "from_name": "Arsenal", "to_name": "Chelsea",
		"from_id": "ENG-ARS1", "to_id": "ENG-CHE1", "from_country": "ENG",
		"to_country": "ENG", "fee_text": "£5.0M", "wage_text": "£20K/WK",
		"agent_text": "£0", "bonus_text": "£0", "sell_on_text": "0%", "years": 3,
		"date": DATE, "state": "signed", "reason": "", "clears_on": "", "details": true,
		"trail": true, "touch": false, "can_act": false, "window": {"open": true},
		"timeline": [{"date": DATE, "state": "signed", "reason": ""}],
		"checks": [
			{"name": "club", "ok": true, "code": "ok", "detail": "sealed", "warning": false},
			{"name": "permit", "ok": true, "code": "permit", "warning": true,
				"detail": "SIGNS UNREGISTERED · PERMIT 50 / 72"},
			{"name": "cash", "ok": false, "code": "not_at_club", "detail": ""},
		],
	}
	for fixture in [[Vector2(1600, 900), false], [Vector2(1280, 720), false],
			[Vector2(913, 411), true], [Vector2(411, 914), true]]:
		var vp: Vector2 = fixture[0]
		view["touch"] = bool(fixture[1])
		var sheet := LeagueDealSheet.new()
		var items: Array = sheet.layout(vp, view)
		sheet.settle(items, vp)
		var seen := {}
		for child in sheet.body_board().get_children():
			if not (child is SheetRow) or not (child as Control).visible:
				continue
			var row := child as SheetRow
			var left := (row.get_node("Left") as Label).text
			var box := row.get_theme_stylebox("panel")
			if left == "CASH":
				assert_true(box is StyleBoxFlat, "the failing check lost its framed callout")
				assert_gte((row.get_node("Left") as Label).position.x, 8.0,
					"the failing check callout pressed its text against the border")
				seen["cash"] = true
			elif left == "CLUB" or left == "PERMIT" or left.begins_with(DATE):
				assert_true(box is StyleBoxEmpty,
					"the %s row kept a visible panel at %s" % [left, vp])
				assert_almost_eq((row.get_node("Left") as Label).position.x, 0.0, 0.01,
					"the %s row gained an inner inset at %s" % [left, vp])
				seen[left.substr(0, 4)] = true
		assert_true(seen.has("cash"), "the deal body lost its failing check row at %s" % vp)
		assert_true(seen.has("CLUB"), "the deal body lost its passing check row at %s" % vp)
		assert_true(seen.has("PERM"), "the deal body lost its warning check row at %s" % vp)
		assert_true(seen.has("2026"), "the deal body lost its timeline row at %s" % vp)
		sheet.body_board().queue_free()


func test_the_deal_briefing_splits_wide_and_stacks_on_a_phone() -> void:
	var view := {
		"empty": false, "deal_id": "deal:brief:1", "deal": {}, "player_id": "P-1",
		"player_name": "Ada", "from_name": "Arsenal", "to_name": "Chelsea",
		"from_id": "ENG-ARS1", "to_id": "ENG-CHE1", "from_country": "ENG",
		"to_country": "ENG", "fee_text": "£5.0M", "wage_text": "£20K/WK",
		"agent_text": "£0", "bonus_text": "£0", "sell_on_text": "0%", "years": 3,
		"date": DATE, "state": "signed", "reason": "", "clears_on": "", "details": false,
		"trail": true, "touch": false, "can_act": false, "window": {"open": true},
		"timeline": [{"date": DATE, "state": "signed", "reason": ""}],
		"checks": [{"name": "club", "ok": true, "code": "ok", "detail": "sealed",
			"warning": false}],
	}
	var desktop: Array = LeagueDealSheet.new().layout(Vector2(1600, 900), view)
	var route: Dictionary = {}
	var pkg: Dictionary = {}
	for item in desktop:
		if str(item["kind"]) == "outcome":
			route = item
		if str(item["kind"]) == "package":
			pkg = item
	assert_false(route.is_empty(), "the desktop deal lost its route card")
	assert_false(pkg.is_empty(), "the desktop deal lost its package card")
	assert_eq((route["rect"] as Rect2).position.y, (pkg["rect"] as Rect2).position.y,
		"the wide cards do not sit side by side")
	assert_gt((pkg["rect"] as Rect2).position.x, (route["rect"] as Rect2).position.x,
		"the package is not right of the route")
	var phone_view: Dictionary = view.duplicate(true)
	phone_view["touch"] = true
	var phone: Array = LeagueDealSheet.new().layout(Vector2(360, 640), phone_view)
	var phone_route: Dictionary = {}
	var phone_pkg: Dictionary = {}
	for item in phone:
		var id := str(item.get("id", ""))
		if str(item["kind"]) == "outcome":
			phone_route = item
		if str(item["kind"]) == "package":
			phone_pkg = item
		if id == "deal:details" or id == "deal:trail":
			assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
				"%s is under a finger" % id)
	assert_gt((phone_pkg["rect"] as Rect2).position.y,
		(phone_route["rect"] as Rect2).end.y, "the phone package is not below the route")


func test_the_deal_panel_toggles_are_independent_and_session_only() -> void:
	var season := _open()
	var fake := _fake(season)
	var signed := _signed_deal(0)
	fake.deal_id = str(signed["id"])
	var view := LeagueMarketDealView.deal(fake)
	assert_false(bool(view.get("details", true)), "passes opened by default")
	assert_true(bool(view.get("trail", false)), "a signed deal collapsed its paper trail")
	assert_true(LeagueMarketDoors.press(fake, "deal:details"), "DETAILS was refused")
	assert_true(bool(LeagueMarketDealView.deal(fake).get("details", false)), "DETAILS did not open")
	assert_true(bool(LeagueMarketDealView.deal(fake).get("trail", true)),
		"DETAILS toggled the paper trail")
	assert_true(LeagueMarketDoors.press(fake, "deal:trail"), "PAPER TRAIL was refused")
	assert_false(bool(LeagueMarketDealView.deal(fake).get("trail", true)),
		"PAPER TRAIL did not close")
	assert_true(bool(LeagueMarketDealView.deal(fake).get("details", false)),
		"PAPER TRAIL toggled Details")
	var blocked := PLDatabase.row(
		"SELECT * FROM deal WHERE state = 'blocked' ORDER BY id LIMIT 1;")
	if not blocked.is_empty():
		fake.deal_id = str(blocked["id"])
		MarketDealCopy.clear_panels(fake)
		assert_false(bool(LeagueMarketDealView.deal(fake).get("trail", true)),
			"a blocked deal expanded its paper trail")


func test_a_closed_window_disables_the_panel_with_its_reason_and_opening_date() -> void:
	var season := _open()
	var fake := _fake(season)
	var closed := "2027-06-01"
	var club := str(PLDatabase.row(
		"SELECT club_id FROM club_finance ORDER BY club_id LIMIT 1;").get("club_id", ""))
	var state := MarketWindows.state(closed, "ENG")
	var view := {"empty": false, "deal_id": "x", "deal": {"to_club_id": club, "player_id": "",
		"from_club_id": "", "fee": 1, "wage": 1, "years": 1, "state": "proposed"},
		"state": "proposed", "reason": "", "terms": [], "checks": [], "timeline": [],
		"window": state, "free_agent": false, "can_act": false, "touch": false,
		"date": closed}
	var items: Array = LeagueDealSheet.new().layout(Vector2(1600, 900), view)
	var note := ""
	var doors := 0
	for item in items:
		if str(item["kind"]) == "note" and str(item.get("label", "")).contains("WINDOW"):
			note = str(item["label"])
		if str(item["id"]).begins_with(MarketMenu.ACT):
			doors += 1
	assert_eq(doors, 0, "a closed-window deal offered god buttons")
	assert_true(note.contains("WINDOW IS CLOSED"), "the closed panel names no reason")
	assert_false(bool(state.get("open", true)), "the probe window is open")
	assert_true(str(state.get("opens_on", "")) != "", "the closed panel names no opening date")


func test_every_market_surface_is_reachable_from_the_nav_and_returns() -> void:
	var season := _open()
	var fake := _fake(season)
	var found := false
	for item in LeaguePanel.ITEMS:
		if str(item["id"]) == "nav:transfers":
			found = true
	assert_true(found, "the left panel has no TRANSFERS row")
	LeaguePanelDoors.nav(fake, "transfers")
	assert_eq(fake.mode, LeagueModes.MODE_TRANSFERS, "the panel did not open the hub")
	var deal := _signed_deal(0)
	LeagueMarketDoors.open_deal(fake, str(deal["id"]))
	assert_eq(fake.mode, LeagueModes.MODE_DEAL, "the hub did not open the inspector")
	assert_eq(fake.nav.depth(), 1, "the inspector did not push a page")
	LeagueDoors.back(fake)
	assert_eq(fake.mode, LeagueModes.MODE_TRANSFERS, "BACK did not return to the hub")
	assert_eq(fake.nav.depth(), 0, "BACK did not pop the page")
	LeagueDoors.go(fake, LeagueModes.MODE_NEWS)
	assert_eq(fake.mode, LeagueModes.MODE_NEWS, "the feed did not open")
	LeagueDoors.back(fake)
	assert_eq(fake.mode, LeagueModes.MODE_TRANSFERS, "the feed did not return to the hub")


func test_a_phone_market_sheet_keeps_every_door_finger_sized_and_scrolls() -> void:
	var season := _open()
	var fake := _fake(season)
	fake.touch = true
	var hub := LeagueMarketView.hub(fake)
	var vp := Vector2(913, 411)
	var items: Array = LeagueTransferSheet.new().layout(vp, hub)
	var bottom := 0.0
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item["kind"])
		bottom = maxf(bottom, rect.end.y)
		if kind in ["button", "window", "market_row", "free_agent", "mover"]:
			assert_gte(rect.size.y, UiChrome.TAP_H, "%s is under a finger" % kind)
		if kind in ["window", "market_row", "free_agent", "mover"]:
			assert_true(str(item["id"]) != "", "a %s row is not a door" % kind)
	assert_gt(bottom, vp.y, "a full phone market sheet does not scroll")
	var deal := _signed_deal(0)
	fake.deal_id = str(deal["id"])
	for item in LeagueDealSheet.new().layout(vp, LeagueMarketDealView.deal(fake)):
		var id := str(item["id"])
		if id.begins_with("god:") or id == "deal:details" or id == "deal:trail":
			assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
				"%s is under a finger" % id)


func test_the_market_panel_exposes_no_club_context_inbox_or_tasks() -> void:
	var season := _open()
	var fake := _fake(season)
	fake.deal_id = str(_signed_deal(0)["id"])
	var hub := LeagueMarketView.hub(fake)
	var deal := LeagueMarketDealView.deal(fake)
	for view in [hub, deal]:
		for banned in ["my_club", "inbox", "tasks", "manager", "career"]:
			assert_false((view as Dictionary).has(banned), "the market exposes %s" % banned)
	for item in LeaguePanel.ITEMS:
		assert_false(str(item["label"]).to_lower().contains("my club"),
			"the panel offers a club-manager row")


func test_the_fixture_save_is_what_the_market_suites_open() -> void:
	assert_true(FileAccess.file_exists(FIXTURE), "the ui-fixture was not written")
	var season := _open()
	assert_true(season.save.theme_ready(), "the ui-fixture is not a market save")
	assert_gt(int(PLDatabase.row("SELECT COUNT(*) AS n FROM deal;").get("n", 0)), 0,
		"the ui-fixture holds no deals")
	assert_gt(MarketNews.count(season.save.season_index()), 0, "the ui-fixture holds no news")
	var script: Script = load("res://tools/market_sim/ui_fixture.gd")
	var out := TestScratch.dir("fixture_market_ui_453_second").path_join("world.sqlite")
	var again: Dictionary = script.run({"out": out, "seed": str(SEED), "deals": "4"})
	assert_true(bool(again.get("ok", false)), "the ui-fixture refused a second write")
	assert_true(FileAccess.file_exists(out), "the second ui-fixture was not written")


func test_the_club_and_player_pages_read_the_list_and_contract() -> void:
	var season := _open()
	var buyer := str(PLDatabase.row(
		"SELECT club_id FROM player_registration WHERE state = 'registered' "
		+ "ORDER BY player_id LIMIT 1;").get("club_id", ""))
	var team := WikiTeam.page(buyer)
	var has_squad_list := false
	var has_summary := false
	var summary_labels: Array = []
	var in_squad := false
	for block in team.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section":
			if str(row.get("text", "")) == "SQUAD LIST":
				has_squad_list = true
			in_squad = str(row.get("text", "")) == "SQUAD"
			continue
		if in_squad and str(row.get("k", "")) == "kv":
			has_summary = true
			for item in row.get("items", []):
				summary_labels.append(str((item as Array)[0]))
	assert_false(has_squad_list, "the club page still carries a SQUAD LIST block")
	for old in ["STATE", "ASSOCIATION", "HEADROOM", "MARQUEE", "MATCHDAY"]:
		assert_false(summary_labels.has(old),
			"the club squad summary kept the old %s row" % old)
	if has_summary:
		assert_gte(summary_labels.size(), 1, "an empty squad summary block was emitted")
	var player_row := PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE club_id = ? AND state = 'registered' "
		+ "AND u21_exempt = 0 LIMIT 1;", [buyer])
	if player_row.is_empty():
		return
	var page := WikiPlayer.page(str(player_row["player_id"]))
	var has_registration := false
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for pair in (block as Dictionary).get("items", []):
			if str((pair as Array)[0]) == "REGISTRATION":
				has_registration = true
	assert_true(has_registration, "the player page carries no registration state")


func test_a_loan_back_deal_and_a_residency_strip_read_on_their_sheets() -> void:
	var season := _open()
	var fake := _fake(season)
	var clubs := _clubs()
	var from := str(clubs[8])
	var player := _player_at(from)
	fake.deal_id = _propose(season, from, str(clubs[9]), player, _terms(player))
	LeagueMarketDoors.god(fake, "forceback:" + str(fake.deal_id))
	var view := LeagueMarketDealView.deal(fake)
	assert_eq(str(view.get("state", "")), MarketDealRecords.SIGNED, "the loan-back did not sign")
	var line := str(view.get("loan_back_text", ""))
	assert_true(line.begins_with("LOANED BACK TO "), "the deal lost its loan-back line: %s" % line)
	var painted := false
	for item in LeagueDealSheet.new().layout(Vector2(913, 411), view):
		if str((item as Dictionary).get("label", "")) == line:
			painted = true
	assert_true(painted, "the deal sheet did not paint the loan-back line")
	assert_true(MarketDealCopy.loan_back({"status": "returned"}, "Club").ends_with("THE BUYER"),
		"an ended loan-back still reads as live")
	assert_eq(MarketDealCopy.loan_back({}, "Club"), "", "a plain deal grew a loan-back line")
	PLDatabase.execute("INSERT OR REPLACE INTO player_residency (player_id, association, days, "
		+ "threshold_days, checked_on, granted_on, nationality) VALUES (?, 'ESP', 365, 730, ?, "
		+ "'', '');", [player, DATE])
	var page := WikiPlayer.page(player)
	var strip := ""
	var bar := ""
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "note" and str(row.get("text", "")).begins_with("["):
			bar = str(row.get("text", ""))
		for pair in row.get("items", []) if str(row.get("k", "")) == "kv" else []:
			if str((pair as Array)[0]) == "EU RESIDENCY":
				strip = str((pair as Array)[1])
	assert_eq(strip, "1.0 / 2.0 YRS · ESP", "the player page lost the residency clock")
	assert_true(bar.contains("NEXT MILESTONE: EU-EXEMPT"), "the residency bar lost its milestone")
	var granted := {"days": 800, "threshold_days": 730, "granted_on": DATE, "nationality": "Spain"}
	assert_true(MarketDealCopy.residency(granted).begins_with("EU-EXEMPT · SPAIN"),
		"a granted passport does not read as exempt")
	assert_eq(MarketDealCopy.residency_bar({"days": 0, "threshold_days": 730}, 4), "[....]",
		"an empty clock drew a filled bar")


func test_the_market_views_and_their_edge_states() -> void:
	var season := _open()
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_TRANSFERS
	var hub := LeagueView.build(fake)
	assert_false(hub.is_empty(), "the hub view is empty")
	fake.deal_id = str(_signed_deal(0).get("id", ""))
	fake.mode = LeagueModes.MODE_DEAL
	var deal := LeagueView.build(fake)
	assert_eq(str(deal.get("state", "")), MarketDealRecords.SIGNED,
		"the inspector view lost its state")
	fake.mode = LeagueModes.MODE_NEWS
	var news := LeagueView.build(fake)
	assert_true(news.has("feed"), "the news view lost its feed")
	LeagueNewsSheet.new().layout(Vector2(913, 411), news)
	LeagueDealSheet.new().layout(Vector2(913, 411), {"empty": true, "touch": true})
	var closed := {"windows": [{"country": "ENG", "open": false, "opens_on": "2027-06-10"}],
		"any_open": false, "news": [], "free_agents": [], "movers": [], "touch": true,
		"date": "2027-06-01"}
	var closed_items: Array = LeagueTransferSheet.new().layout(Vector2(913, 411), closed)
	assert_gt(closed_items.size(), 0, "the closed hub drew nothing")
	fake.mode = LeagueModes.MODE_REPORT
	fake.state.roundup = [{"fixture": {"kickoff": DATE, "home_club_id": "a", "away_club_id": "b",
		"home_goals": 1, "away_goals": 0, "status": "played", "competition_id": "PL",
		"matchday": 1, "home_name": "Home", "away_name": "Away"},
		"events": [], "score": [1, 0], "played": true}]
	fake.state.report_filter = {}
	var roundup := LeagueView.build(fake)
	assert_false(roundup.has("market_news"), "RESULTS still carries a transfer digest")
	assert_true(roundup.has("roundup"), "the roundup view lost its results")
	LeagueMarketDoors.open_deal(fake, "")
	var clubs := _clubs()
	var from: String = str(clubs[2])
	var to: String = str(clubs[3])
	var player := _player_at(from)
	var forced := _propose(season, from, to, player, _terms(player))
	LeagueMarketDoors.god(fake, "force:" + forced)
	assert_eq(str(MarketDealRecords.load(forced).get("state", "")), MarketDealRecords.SIGNED,
		"the inspector force did not sign")
	var block_from: String = str(clubs[4])
	var blocked := _propose(season, block_from, str(clubs[5]), _player_at(block_from),
		_terms(_player_at(block_from)))
	LeagueMarketDoors.god(fake, "block:" + blocked)
	assert_eq(str(MarketDealRecords.load(blocked).get("state", "")), MarketDealRecords.BLOCKED,
		"the inspector block did not land")
	var rewrite_from: String = str(clubs[6])
	var rewritten := _propose(season, rewrite_from, str(clubs[7]), _player_at(rewrite_from),
		_terms(_player_at(rewrite_from)))
	LeagueMarketDoors.god(fake, "rewrite:" + rewritten)
	assert_ne(str(MarketDealRecords.load(rewritten).get("state", "")), "",
		"the inspector rewrite lost the deal")


func _war_terms(player_id: String, fee: int = 6_000_000) -> Dictionary:
	var terms := _terms(player_id, fee)
	terms["kind"] = MarketDeals.PERMANENT
	return terms


func test_the_war_sheet_lays_out_empty_and_live() -> void:
	var sheet := LeagueWarSheet.new()
	assert_eq(sheet._chrome_title({}), "TRANSFER NEGOTIATIONS", "the sheet lost its name")
	var empty := sheet.layout(Vector2(1600, 900),
		{"empty": true, "touch": false, "date": DATE})
	var empty_kinds := {}
	for item in empty:
		empty_kinds[str(item["kind"])] = true
	assert_true(empty_kinds.has("note"), "the empty sheet lost its closed note")
	var live := {
		"empty": false, "war_id": "war:probe:1", "date": DATE, "state": MarketWars.OPEN,
		"player_id": "probe-player", "player_name": "Probe", "closes_on": "2026-08-31",
		"opens_on": DATE, "can_act": true, "touch": true, "ask": 8_000_000,
		"seller_id": "ENG-LIV1", "seller_name": "Liverpool", "seller_country": "ENG",
		"total": 2, "bids": [
			{"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer A",
				"buyer_id": "ENG-ARS1", "buyer_country": "ENG", "fee": 6_000_000,
				"score": 0.8, "lead": true, "live": true, "weight": 1.0},
			{"id": "bid:b", "state": MarketWars.WITHDRAWN, "buyer_name": "Buyer B",
				"buyer_id": "ESP-RMA1", "buyer_country": "ESP", "fee": 5_000_000,
				"score": 0.4, "live": false, "weight": 0.3},
		],
		"top": [
			{"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer A",
				"buyer_id": "ENG-ARS1", "buyer_country": "ENG", "fee": 6_000_000,
				"score": 0.8, "lead": true, "live": true, "weight": 1.0},
			{"id": "bid:b", "state": MarketWars.WITHDRAWN, "buyer_name": "Buyer B",
				"buyer_id": "ESP-RMA1", "buyer_country": "ESP", "fee": 5_000_000,
				"score": 0.4, "live": false, "weight": 0.3},
		],
		"rest": [],
		"timeline": [{"date": DATE, "kind": "open", "detail": ""},
			{"date": DATE, "kind": "join", "detail": "joined"}],
	}
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var items: Array = LeagueWarSheet.new().layout(vp, live)
		var kinds := {}
		var seller: Dictionary = {}
		var lead: Dictionary = {}
		var force_war: Dictionary = {}
		var block_war: Dictionary = {}
		var hint := ""
		var more := ""
		for item in items:
			kinds[str(item["kind"])] = true
			var id := str(item.get("id", ""))
			assert_false(id.begins_with("god:"), "the sheet still paints an inline god door")
			assert_false(id == "market:menu" or id == "market:close",
				"the sheet still paints the old menu doors")
			assert_false(str(item.get("label", "")) == "···", "the sheet still paints the dots door")
			if str(item["kind"]) == "note":
				assert_false(str(item.get("label", "")).contains("TAP A BID"),
					"the sheet still paints the old helper line")
				if str(item.get("label", "")).begins_with("SELECT A LIVE BID"):
					hint = str(item["label"])
			if str(item["kind"]) == "seller":
				seller = item
			if str(item["kind"]) == "bubble" and bool(item.get("lead", false)):
				lead = item
			if id == MarketMenu.ACT + "forcewar":
				force_war = item
			if id == MarketMenu.ACT + "blockwar":
				block_war = item
			if id == "war:more":
				more = id
		for want in ["title", "seller", "bubble", "step", "note", "button", "caption"]:
			assert_true(kinds.has(want), "the live sheet lost its %s at %s" % [want, vp])
		assert_eq(str(seller.get("id", "")), "club:ENG-LIV1", "the seller is not a club door")
		assert_ne(seller.get("flag"), null, "the seller card lost its flag")
		assert_true(str(lead.get("note", "")).contains("LEAD"),
			"the lead bid is not labelled LEAD")
		assert_eq(str(lead.get("id", "")), "war:pick:bid:a", "a bubble does not select its bid")
		assert_true(bool(force_war.get("disabled", false)), "FORCE WINNER is live with no bid picked")
		assert_eq(str(force_war.get("label", "")), "FORCE WINNER", "FORCE WINNER lost its label")
		assert_false(bool(block_war.get("disabled", true)), "BLOCK WINDOW is off while the war is open")
		assert_eq(hint, "SELECT A LIVE BID TO FORCE A WINNER", "the sheet lost its selection hint")
		assert_eq(leader_has_pick(items, "war:pick:bid:b"), false, "a dead bid is still pickable")
		assert_ne(leader_has_pick(items, "war:pick:bid:a"), false, "the picked bid is unpickable")
		assert_eq(more, "", "two bids do not need a More control")
	live["can_act"] = false
	live["state"] = MarketWars.SETTLED
	var closed: Array = LeagueWarSheet.new().layout(Vector2(1600, 900), live)
	var closed_buttons := 0
	var closed_hints := 0
	for item in closed:
		if str(item.get("id", "")).begins_with(MarketMenu.ACT):
			closed_buttons += 1
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")).begins_with("SELECT A LIVE BID"):
			closed_hints += 1
	assert_eq(closed_buttons, 0, "a closed outcome war still offers god buttons")
	assert_eq(closed_hints, 0, "a closed outcome war still shows the selection hint")


static func leader_has_pick(items: Array, id: String) -> bool:
	for item in items:
		if str(item.get("id", "")) == id:
			return true
	return false


func _war_open_view(total: int) -> Dictionary:
	var bids: Array = []
	for i in range(total):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE,
			"buyer_name": "Buyer %d" % i, "buyer_id": "ENG-C%d" % i,
			"buyer_country": "ENG", "fee": 8_000_000 - i * 100_000,
			"score": 0.9 - float(i) * 0.1, "lead": i == 0, "live": true,
			"weight": 1.0 - float(i) * 0.12})
	return {
		"empty": false, "war_id": "war:header:1", "date": DATE, "state": MarketWars.OPEN,
		"layout": "open", "player_id": "probe-player", "player_name": "Probe",
		"closes_on": "2026-08-31", "opens_on": DATE, "can_act": true, "touch": false,
		"ask": 8_000_000, "seller_id": "ENG-LIV1", "seller_name": "Liverpool",
		"seller_country": "ENG", "total": total, "sole_bidder": total == 1,
		"bids": bids, "top": bids.slice(0, 3), "rest": bids.slice(3),
		"timeline": [{"date": DATE, "kind": "open", "detail": ""}],
	}


func test_the_open_war_sheet_has_one_combined_live_bids_header() -> void:
	var expected := {
		0: "LIVE BIDS · 0 LIVE",
		1: "LIVE BIDS · 1 LIVE — SOLE BIDDER",
		2: "LIVE BIDS · 2 LIVE",
		6: "LIVE BIDS · 6 LIVE",
	}
	for total in expected:
		for vp in [Vector2(1600, 900), Vector2(360, 640)]:
			var view := _war_open_view(int(total))
			var items: Array = LeagueWarSheet.new().layout(vp, view)
			var headers: Array = []
			for item in items:
				var kind := str(item.get("kind", ""))
				var label := str(item.get("label", ""))
				assert_false(kind == "caption" and label == "BIDS",
					"a separate BIDS caption remains at %s" % vp)
				assert_false(kind == "caption" and label == "%d LIVE" % int(total),
					"a separate live count remains at %s" % vp)
				assert_false(kind == "note" and label == "SOLE BIDDER",
					"a separate SOLE BIDDER note remains at %s" % vp)
				if kind == "caption" and label.begins_with("LIVE BIDS"):
					headers.append(item)
			assert_eq(headers.size(), 1,
				"the open war paints %d live-bids headers at %s" % [headers.size(), vp])
			assert_eq(str((headers[0] as Dictionary).get("label", "")),
				str(expected[int(total)]), "the header copy is wrong at %s" % vp)
			var want_x: float = _bid_lane_x(vp) if _two_pane(vp) else 24.0
			assert_eq((headers[0]["rect"] as Rect2).position.x, want_x,
				"the header does not start at the bid lane's left edge at %s" % vp)


func test_the_open_war_sheet_left_aligns_wide_bids_and_the_more_door() -> void:
	var wide := Vector2(1600, 900)
	var lane_x := _bid_lane_x(wide)
	var view := _war_open_view(6)
	var items: Array = LeagueWarSheet.new().layout(wide, view)
	var header: Dictionary = {}
	var seller: Dictionary = {}
	var bubbles: Array = []
	var more: Dictionary = {}
	for item in items:
		var kind := str(item.get("kind", ""))
		if kind == "caption" and str(item.get("label", "")).begins_with("LIVE BIDS"):
			header = item
		if kind == "seller":
			seller = item
		if kind == "bubble":
			bubbles.append(item)
		if str(item.get("id", "")) == "war:more":
			more = item
	assert_eq(bubbles.size(), 3, "the wide sheet lost its top three bubbles")
	assert_false(more.is_empty(), "the wide sheet lost its ALL 6 BIDS door")
	assert_eq(str(more.get("label", "")), "ALL 6 BIDS", "the wide door lost its label")
	assert_eq((header["rect"] as Rect2).position.x, lane_x,
		"the wide header does not start at the bid lane's left edge")
	assert_eq((header["rect"] as Rect2).position.y, (seller["rect"] as Rect2).position.y,
		"the wide header does not sit beside the seller card")
	assert_lte((more["rect"] as Rect2).size.x, 220.0, "the wide door is wider than 220")
	for bubble in bubbles:
		var rect: Rect2 = (bubble as Dictionary)["rect"]
		assert_eq(rect.position.x, lane_x, "a wide bid card is not left-aligned")
		assert_gte(rect.size.x, 240.0, "a wide bid card is narrower than 240")
		assert_lte(rect.size.x, 460.0, "a wide bid card is wider than 460")
	assert_eq((more["rect"] as Rect2).position.x, lane_x,
		"the wide expand door does not share the bid lane's left edge")
	var phone := Vector2(360, 640)
	var phone_view := _war_open_view(6)
	phone_view["touch"] = true
	var phone_items: Array = LeagueWarSheet.new().layout(phone, phone_view)
	var phone_more: Dictionary = {}
	var phone_bubbles := 0
	var phone_clubs := 0
	for item in phone_items:
		var kind := str(item.get("kind", ""))
		if kind == "bubble":
			phone_bubbles += 1
			var rect: Rect2 = (item as Dictionary)["rect"]
			assert_eq(rect.position.x, 24.0, "a phone bid card left the lane's left edge")
		if kind == "button" and str(item.get("label", "")) == "CLUB":
			phone_clubs += 1
			var club_rect: Rect2 = (item as Dictionary)["rect"]
			assert_almost_eq(club_rect.end.x, phone.x - 24.0, 0.01,
				"the phone card and CLUB button do not fill the lane together")
			assert_gte(club_rect.size.x, 44.0, "a phone CLUB button is narrower than 44")
		if str(item.get("id", "")) == "war:more":
			phone_more = item
	assert_eq(phone_bubbles, 3, "the phone sheet lost its top three bubbles")
	assert_eq(phone_clubs, 3, "a phone bid card lost its CLUB button")
	assert_false(phone_more.is_empty(), "the phone sheet lost its ALL 6 BIDS door")
	assert_eq((phone_more["rect"] as Rect2).end.x, phone.x - 24.0,
		"the phone expand door is not right-aligned under the cards")


func test_a_six_bid_war_scrolls_on_a_phone_and_fits_on_desktop() -> void:
	var bids: Array = []
	for i in range(6):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE if i % 2 == 0
			else MarketWars.WITHDRAWN, "buyer_name": "Buyer %d" % i,
			"buyer_id": "ENG-C%d" % i, "buyer_country": "ENG",
			"fee": 9_000_000 - i * 500_000, "score": 0.9 - float(i) * 0.1,
			"lead": i == 0, "live": i % 2 == 0, "weight": 1.0 - float(i) * 0.14})
	var timeline: Array = []
	for i in range(6):
		timeline.append({"date": DATE, "kind": "raise", "detail": "step %d" % i})
	var view := {
		"empty": false, "war_id": "war:phone:1", "date": DATE, "state": MarketWars.OPEN,
		"player_id": "probe-player", "player_name": "Probe", "closes_on": "2026-08-31",
		"opens_on": DATE, "can_act": true, "touch": true, "bids": bids,
		"top": bids.slice(0, 3), "rest": bids.slice(3), "total": 6, "ask": 8_000_000,
		"seller_id": "ENG-LIV1", "seller_name": "Liverpool", "seller_country": "ENG",
		"timeline": timeline,
	}
	var vp := Vector2(360.0, 640.0)
	assert_eq(MarketRules.count("war", "max_bidders", 6), 6, "a full war no longer holds six bids")
	var items: Array = LeagueWarSheet.new().layout(vp, view)
	var bubbles := 0
	var more: Dictionary = {}
	for item in items:
		var rect: Rect2 = item["rect"]
		assert_gte(rect.position.x, 0.0, "a war row starts left of the phone")
		assert_lte(rect.end.x, vp.x, "a war row runs past the phone's right edge")
		if str(item["kind"]) == "bubble":
			bubbles += 1
		if str(item.get("id", "")) == "war:more":
			more = item
	assert_eq(bubbles, 3, "the phone shows more than the top three bids")
	assert_eq(str(more.get("label", "")), "ALL 6 BIDS", "the More control does not count the war")
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true, 0.0)
	assert_gt(body.max_scroll(), 0.0, "a six-bid war does not scroll on a 360 phone")
	var door: Rect2 = more["rect"]
	var at := door.get_center()
	if not Rect2(body.position, body.size).has_point(at):
		body.scroll_to(body.max_scroll())
		at = door.get_center() - Vector2(0.0, body.scroll)
	assert_eq(body.hit(at), "war:more", "the More door is not pressable")
	body.free()
	var expanded: Dictionary = view.duplicate(true)
	expanded["more"] = true
	expanded["touch"] = false
	var rows := 0
	for item in LeagueWarSheet.new().layout(Vector2(1600, 900), expanded):
		if str(item["kind"]) == "bid":
			rows += 1
	assert_eq(rows, 3, "the expanded table lost the bids below the top three")
	var desk_body := LeagueBody.new()
	desk_body.set_sheet(LeagueWarSheet.new().layout(Vector2(1600, 900), view), Vector2(1600, 900),
		true, 0.0)
	assert_eq(desk_body.max_scroll(), 0.0, "a six-bid war needs a scroll on desktop")
	desk_body.free()


func test_the_war_view_copies_status_delta_and_timeline() -> void:
	assert_eq(MarketWarView.layout_for(MarketWars.OPEN), "open", "an open war is not the open layout")
	for state in [MarketWars.SETTLED, MarketWars.COLLAPSED, MarketWars.BLOCKED,
			MarketWars.EXPIRED]:
		assert_eq(MarketWarView.layout_for(str(state)), "outcome",
			"a closed war is not the outcome layout")
	assert_eq(MarketWarView.status_line(MarketWars.OPEN, {"closes_on": "2026-08-31"}, ""),
		"OPEN · CLOSES 2026-08-31", "the open status line lost its close date")
	assert_eq(MarketWarView.status_line(MarketWars.SETTLED, {}, "2026-08-21"),
		"SOLD · 2026-08-21", "the settled status line is not a sale")
	assert_eq(MarketWarView.status_line(MarketWars.COLLAPSED, {}, "2026-08-22"),
		"COLLAPSED · 2026-08-22", "the collapsed status line lost its case")
	assert_eq(MarketWarView.status_line(MarketWars.BLOCKED, {}, "2026-08-23"),
		"BLOCKED · 2026-08-23", "the blocked status line lost its case")
	assert_eq(MarketWarView.ask_delta(23_200_000, 23_800_000),
		"£600K below asking price (−3%)",
		"the below-ask delta did not label its relation to the asking price")
	assert_eq(MarketWarView.ask_delta(25_000_000, 23_800_000),
		"£1.2M above asking price (+5%)",
		"the above-ask delta did not label its relation to the asking price")
	assert_eq(MarketWarView.ask_delta(10_000_000, 10_000_000), "At asking price",
		"a fee on the ask is not at asking price")
	assert_eq(MarketWarView.ask_delta(23_800_001, 23_800_000),
		"£1 above asking price (+0%)", "a tiny above-ask delta used the wrong sign")
	assert_eq(MarketWarView.ask_delta(10_000_000, 0), "", "a missing ask invented a delta")
	var bid := {"id": "bid:a", "state": MarketWars.ACTIVE, "fee": 25_000_000,
		"seller_score": 0.8, "live": true}
	var note := MarketWarView.bid_note(bid, true, "bid:a", 23_800_000)
	assert_eq(note, "LEAD · £1.2M above asking price (+5%) · SELECTED",
		"the bid note lost its token order")
	assert_false(note.contains("SELLER") or note.contains("80"),
		"the bid note leaked the seller fit score")
	var done := {"id": "bid:b", "state": MarketWars.WITHDRAWN, "fee": 10_000_000, "live": false}
	assert_eq(MarketWarView.bid_note(done, false, "", 20_000_000),
		"£10.0M below asking price (−50%) · WITHDRAWN",
		"a dead bid lost its terminal state")
	var events := [
		{"date": "2026-07-31", "kind": "open", "bidder_id": "ENG-NFO1", "detail": ""},
		{"date": "2026-08-01", "kind": "settle", "bidder_id": "ENG-NFO1",
			"detail": "deal:probe:1"},
		{"date": "2026-08-02", "kind": "collapse", "bidder_id": "", "detail": "no_bids"},
		{"date": "2026-08-03", "kind": "withdraw", "bidder_id": "ENG-ARS1",
			"detail": "ai_withdraw"},
	]
	assert_eq(MarketWarView.closed_date(events, {}), "2026-08-01",
		"the closed date is not the settle date")
	var timeline := MarketWarView.timeline(events)
	assert_eq(str((timeline[1] as Dictionary).get("label", "")), "SOLD",
		"the settle row is not a sale")
	assert_false(str((timeline[1] as Dictionary).get("right", "")).contains("deal:"),
		"the settle row leaked the raw deal id")
	assert_eq(str((timeline[2] as Dictionary).get("right", "")), "NO BIDS",
		"the collapse row did not translate its reason")
	assert_eq(str((timeline[3] as Dictionary).get("right", "")),
		MarketWarView.club_name("ENG-ARS1"), "the withdraw row did not name the buyer only")
	assert_eq(MarketWarView.outcome_note("blocked", []),
		"THIS PLAYER IS VETOED FOR EVERY BUYER THIS WINDOW",
		"the blocked headline lost its locked copy")
	var sized := LeagueMarketWarView.bid_row({"id": "bid:size", "fee": 5_000_000,
		"seller_score": 1.0}, 0, false, true, 10_000_000)
	assert_eq(float(sized.get("weight", -1.0)), 0.5,
		"the bubble weight is not the fee share")


func test_the_war_view_and_sheet_cover_closed_state_edges() -> void:
	assert_eq(MarketWarView.outcome_kind(MarketWars.BLOCKED), "blocked",
		"a blocked war is not the blocked outcome")
	assert_eq(MarketWarView.outcome_kind(MarketWars.EXPIRED), "expired",
		"an expired war is not the expired outcome")
	assert_eq(MarketWarView.outcome_kind("odd"), "collapsed", "an unknown state is not collapsed")
	assert_eq(MarketWarView.status_line(MarketWars.EXPIRED, {}, "2026-09-01"),
		"EXPIRED · 2026-09-01", "the expired status line lost its date")
	assert_eq(MarketWarView.status_line("odd", {}, "2026-09-01"), "ODD · 2026-09-01",
		"an unknown status lost its date")
	assert_eq(MarketWarView.status_line("odd", {}, ""), "ODD",
		"an unknown status without a date invented one")
	assert_eq(MarketWarView.status_line("", {}, ""), "CLOSED",
		"a blank status is not CLOSED")
	assert_eq(MarketWarView.closed_date([], {"closes_on": "2026-09-01"}), "2026-09-01",
		"a war with no events lost its close date")
	var won := [{"id": "bid:w", "state": MarketWars.WON, "buyer_id": "ENG-MUN1",
		"buyer_name": "Man Utd", "buyer_country": "ENG", "fee": 1_000_000}]
	assert_eq(str(MarketWarView.winner_of({"winner_bid_id": ""}, won, []).get("id", "")),
		"ENG-MUN1", "the winner fallback lost the won bid")
	assert_eq(str(MarketWarView.winner_of({"winner_bid_id": ""}, [],
		[{"kind": "settle", "bidder_id": "ENG-LIV1"}]).get("id", "")),
		"ENG-LIV1", "the winner fallback lost the settle bidder")
	assert_true(MarketWarView.winner_of({}, [], []).is_empty(),
		"a war with no winner invented one")
	var events := [
		{"date": "d", "kind": "open", "bidder_id": "ENG-MUN1"},
		{"date": "d", "kind": "open", "bidder_id": ""},
		{"date": "d", "kind": "raise", "bidder_id": "ENG-MUN1"},
		{"date": "d", "kind": "block", "bidder_id": ""},
		{"date": "d", "kind": "odd", "detail": "no_bids"},
		{"date": "d", "kind": "collapse", "detail": ""},
		{"date": "d", "kind": "withdraw", "bidder_id": "", "detail": "season_end"},
	]
	var rows := MarketWarView.timeline(events)
	assert_eq(str((rows[3] as Dictionary).get("label", "")), "BLOCKED",
		"the block row is not a block")
	assert_eq(str((rows[4] as Dictionary).get("right", "")), "NO BIDS",
		"an unknown event lost its reason")
	assert_eq(str((rows[5] as Dictionary).get("right", "")), "",
		"a collapse with no reason invented one")
	assert_eq(str((rows[6] as Dictionary).get("right", "")), "",
		"an anonymous withdraw invented a club")
	assert_eq(MarketWarView.reason_label("raw_reason"), "", "a raw code leaked")
	assert_eq(MarketWarView.reason_label("human"), "human", "a human reason lost its text")
	assert_eq(MarketWarView.reason_label("season_end"), "SEASON ENDED",
		"the season-end collapse lost its locked copy")
	assert_eq(MarketWarView.reason_label("no_valid_bid"), "NO VALID BID REMAINED",
		"the no-valid-bid collapse lost its locked copy")
	assert_eq(MarketWarView.reason_label("no_deal"), "TERMS COULD NOT BE SIGNED",
		"the no-deal collapse lost its locked copy")
	for code in ["no_bids", "ai_withdraw", "outbid", "blocked", "failed"]:
		assert_ne(MarketWarView.reason_label(str(code)), "", "%s lost its reason" % code)
	assert_eq(MarketWarView.outcome_note("collapsed",
		[{"kind": "collapse", "detail": ""}]), "BIDDING COLLAPSED",
		"a silent collapse lost its fallback")
	assert_eq(MarketWarView.outcome_note("collapsed",
		[{"kind": "collapse", "detail": "season_end"}]), "SEASON ENDED",
		"a collapse lost its reason")
	assert_eq(MarketWarView.outcome_note("expired", []),
		"THIS NEGOTIATION EXPIRED", "an expired war lost its note")
	assert_eq(MarketWarView.outcome_note("sold", []), "",
		"a sale invented an outcome note")
	assert_eq(MarketWarView.club_name(""), "", "an empty club id has a name")
	assert_eq(MarketWarView.club_name("NOPE"), "NOPE", "an unknown club lost its fallback id")
	assert_true(bool(LeagueWarSheet.new()._verbs({"can_act": true, "pick": ""})[0].get(
		"disabled", false)), "FORCE is live without a picked bid")
	assert_true(bool(LeagueWarSheet.new()._verbs({"can_act": false, "pick": "bid:a"})[0].get(
		"disabled", false)), "FORCE is live on a closed war")
	var edge := {
		"empty": false, "layout": "open", "state": MarketWars.OPEN, "can_act": true,
		"pick": "bid:a", "player_name": "Probe", "player_id": "", "seller_name": "",
		"seller_id": "", "seller_country": "", "ask": 0, "total": 1, "sole_bidder": true,
		"top": [{"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer",
			"buyer_id": "", "live": true, "lead": true, "weight": 0.0,
			"note": "LEAD · At asking price"}],
		"rest": [], "timeline": [],
	}
	for vp in [Vector2(1600, 900), Vector2(360, 640)]:
		var items: Array = LeagueWarSheet.new().layout(vp, edge)
		var seller: Dictionary = {}
		var sole := false
		var header := ""
		var title := ""
		for item in items:
			if str(item.get("kind", "")) == "seller":
				seller = item
			if str(item.get("kind", "")) == "note" and str(item.get("label", "")) == "SOLE BIDDER":
				sole = true
			if str(item.get("kind", "")) == "caption" \
					and str(item.get("label", "")).begins_with("LIVE BIDS"):
				header = str(item.get("label", ""))
			if str(item.get("kind", "")) == "title":
				title = str(item.get("id", ""))
		assert_eq(str(seller.get("id", "")), "", "a nameless seller still has a club door")
		assert_eq(str(seller.get("value", "")), "NO ASK", "a missing ask is not NO ASK")
		assert_false(sole, "a separate SOLE BIDDER note remains at %s" % vp)
		assert_eq(header, "LIVE BIDS · 1 LIVE — SOLE BIDDER",
			"a sole bidder lost its combined header at %s" % vp)
		assert_eq(title, "", "a nameless player still opens a page")
	var bare := {"empty": false, "layout": "outcome", "outcome_kind": "collapsed",
		"can_act": false, "player_name": "Probe", "top": [], "timeline": []}
	var bare_items: Array = LeagueWarSheet.new().layout(Vector2(1280, 800), bare)
	var bare_status := ""
	for item in bare_items:
		if str(item.get("kind", "")) == "note" and str(item.get("label", "")) == "CLOSED":
			bare_status = str(item.get("label", ""))
	assert_eq(bare_status, "CLOSED", "a view with no status line and no date is not CLOSED")
	bare["state"] = MarketWars.COLLAPSED
	var state_items: Array = LeagueWarSheet.new().layout(Vector2(1280, 800), bare)
	for item in state_items:
		if str(item.get("kind", "")) == "note" and str(item.get("label", "")) == "COLLAPSED":
			bare_status = str(item.get("label", ""))
	assert_eq(bare_status, "COLLAPSED", "a view with a state but no date lost its state")


func test_the_war_sheet_paints_a_sold_outcome_without_bid_chrome() -> void:
	var settled := {
		"empty": false, "war_id": "war:done:1", "layout": "outcome", "outcome_kind": "sold",
		"state": MarketWars.SETTLED, "status_line": "SOLD · 2026-08-21",
		"player_id": "probe-player", "player_name": "Probe", "opens_on": DATE,
		"can_act": false, "touch": true, "ask": 23_800_000, "fee": 23_200_000,
		"ask_delta": "£600K below asking price (−3%)", "deal_id": "deal:probe:1", "can_open_deal": true,
		"seller_id": "ENG-MUN1", "seller_name": "Man Utd", "seller_country": "ENG",
		"winner_id": "ENG-NFO1", "winner_name": "Forest", "winner_country": "ENG",
		"total": 0, "top": [], "rest": [], "timeline": [
			{"date": "2026-07-31", "kind": "open", "label": "OPENED", "right": "Forest"},
			{"date": "2026-08-21", "kind": "settle", "label": "SOLD", "right": "Forest"}],
	}
	for vp in [Vector2(1600, 900), Vector2(360, 640)]:
		var items: Array = LeagueWarSheet.new().layout(vp, settled)
		var outcome: Dictionary = {}
		var deal: Dictionary = {}
		var has_bids := false
		for item in items:
			var kind := str(item.get("kind", ""))
			if kind == "outcome":
				outcome = item
			if str(item.get("id", "")) == "deal:deal:probe:1":
				deal = item
			if kind == "bubble" or kind == "bid" or kind == "seller":
				has_bids = true
			if kind == "caption" \
					and str(item.get("label", "")).begins_with("LIVE BIDS"):
				has_bids = true
		assert_false(outcome.is_empty(), "the sold war lost its outcome card at %s" % vp)
		assert_true(bool(outcome.get("sold", false)), "the sold card is not a sale at %s" % vp)
		assert_eq(str(outcome.get("metrics", "")), "Asking price £23.8M · Fee £23.2M",
			"the sold card lost its labeled asking price or fee at %s" % vp)
		assert_eq(str(outcome.get("delta", "")), "£600K below asking price (−3%)",
			"the sold card lost its delta at %s" % vp)
		assert_false(deal.is_empty(), "the sold war lost OPEN DEAL at %s" % vp)
		assert_false(bool(deal.get("disabled", true)), "OPEN DEAL is disabled at %s" % vp)
		assert_false(has_bids, "a sold war still paints auction chrome at %s" % vp)
		var footer := false
		for item in items:
			if str(item.get("kind", "")) == "note" \
					and str(item.get("label", "")).begins_with("THIS NEGOTIATION IS CLOSED"):
				footer = true
		assert_true(footer, "the sold war lost its closed footer at %s" % vp)
	var sheet := LeagueWarSheet.new()
	var board: Control = sheet.body_board()
	add_child(board)
	sheet.settle(sheet.layout(Vector2(1600, 900), settled), Vector2(1600, 900))
	await get_tree().process_frame

	var card_text := ""
	var deal_text := ""
	for child in board.get_children():
		if not (child is Control) or not (child as Control).visible:
			continue
		if (child as Control).has_node("Buyer") and (child as Control).has_node("Delta"):
			card_text = "%s|%s|%s" % [
				((child as Control).get_node("Buyer") as Label).text,
				((child as Control).get_node("Metrics") as Label).text,
				((child as Control).get_node("Delta") as Label).text]
		if (child as Control).has_node("Text"):
			deal_text = ((child as Control).get_node("Text") as Label).text
	assert_eq(card_text,
		"Forest|Asking price £23.8M · Fee £23.2M|£600K below asking price (−3%)",
		"the outcome card did not paint its buyer, asking price, fee and delta")
	assert_eq(deal_text, "OPEN DEAL", "the outcome card did not paint OPEN DEAL")
	board.queue_free()
	var open_view := {
		"empty": false, "layout": "open", "state": MarketWars.OPEN, "touch": false,
		"status_line": "OPEN · CLOSES 2026-08-31", "player_id": "probe-player",
		"player_name": "Probe", "can_act": true, "ask": 23_800_000,
		"seller_id": "ENG-MUN1", "seller_name": "Man Utd", "seller_country": "ENG",
		"total": 1, "top": [{"id": "bid:a", "state": MarketWars.ACTIVE,
			"buyer_name": "Forest", "buyer_id": "ENG-NFO1", "buyer_country": "ENG",
			"fee": 23_200_000, "live": true, "lead": true, "weight": 1.0}],
		"rest": [], "timeline": [],
	}
	var swap := LeagueWarSheet.new()
	var swap_board: Control = swap.body_board()
	add_child(swap_board)
	swap.settle(swap.layout(Vector2(1600, 900), open_view), Vector2(1600, 900))
	await get_tree().process_frame
	swap.settle(swap.layout(Vector2(1600, 900), settled), Vector2(1600, 900))
	await get_tree().process_frame
	var ghosts := 0
	for child in swap_board.get_children():
		if child is Panel and (child as Control).visible \
				and (child as Control).has_node("Name"):
			ghosts += 1
	assert_eq(ghosts, 0, "the outcome layout kept the open layout's cards")
	swap_board.queue_free()
	var collapsed := settled.duplicate(true)
	collapsed["outcome_kind"] = "collapsed"
	collapsed["status_line"] = "COLLAPSED · 2026-08-21"
	collapsed["outcome_note"] = "NO BIDS"
	collapsed["ask_delta"] = ""
	collapsed["deal_id"] = ""
	collapsed["can_open_deal"] = false
	var closed: Array = LeagueWarSheet.new().layout(Vector2(1280, 800), collapsed)
	var card: Dictionary = {}
	var door := false
	var live_header := false
	for item in closed:
		if str(item.get("kind", "")) == "outcome":
			card = item
		if str(item.get("label", "")) == "OPEN DEAL":
			door = true
		if str(item.get("kind", "")) == "caption" \
				and str(item.get("label", "")).begins_with("LIVE BIDS"):
			live_header = true
	assert_false(card.is_empty(), "the collapsed war lost its outcome card")
	assert_false(bool(card.get("sold", true)), "the collapsed card is a sale")
	assert_eq(str(card.get("body", "")), "NO BIDS", "the collapsed card lost its headline")
	assert_false(door, "the collapsed war offered OPEN DEAL")
	assert_false(live_header, "a collapsed war still paints a live-bids header")
	var no_deal := settled.duplicate(true)
	no_deal["deal_id"] = ""
	no_deal["can_open_deal"] = false
	var parked := false
	for item in LeagueWarSheet.new().layout(Vector2(1280, 800), no_deal):
		if str(item.get("label", "")) != "OPEN DEAL":
			continue
		parked = true
		assert_eq(str(item.get("id", "")), "", "a war without a deal still opens one")
		assert_true(bool(item.get("disabled", false)), "a war without a deal left OPEN DEAL live")
	assert_true(parked, "a sold war without a deal lost its OPEN DEAL door")


func _war_geom_view(total: int = 2, sole_bidder: bool = false) -> Dictionary:
	var bids: Array = []
	for i in range(total):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE,
			"buyer_name": "Buyer %d" % i, "buyer_id": "ENG-G%d" % i,
			"buyer_country": "ENG", "fee": 7_000_000 - i * 500_000,
			"score": 0.9 - float(i) * 0.1, "lead": i == 0, "live": true,
			"weight": 1.0 - float(i) * 0.2})
	return {
		"empty": false, "war_id": "war:geom:1", "date": DATE, "state": MarketWars.OPEN,
		"player_id": "probe-player", "player_name": "Probe", "closes_on": "2026-08-31",
		"opens_on": DATE, "can_act": false, "touch": false, "ask": 8_000_000,
		"seller_id": "ENG-LIV1", "seller_name": "Liverpool", "seller_country": "ENG",
		"total": total, "bids": bids, "top": bids.duplicate(true), "rest": [],
		"sole_bidder": sole_bidder,
		"timeline": [{"date": DATE, "kind": "open", "detail": ""}],
	}


func _named_label(root: Node, text: String) -> Label:
	for child in root.get_children():
		if child is Label and (child as Label).visible and (child as Label).text == text:
			return child as Label
	return null


func test_the_war_sheet_puts_the_bid_column_beside_the_seller_when_wide() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 800), Vector2(1000, 700)]:
		var items: Array = LeagueWarSheet.new().layout(vp, _war_geom_view())
		var seller: Dictionary = {}
		var header: Dictionary = {}
		var timeline: Dictionary = {}
		var column_end := 0.0
		for item in items:
			var kind := str(item.get("kind", ""))
			if kind == "seller":
				seller = item
			if kind == "caption" and str(item.get("label", "")).begins_with("LIVE BIDS"):
				header = item
			if kind == "bubble":
				column_end = maxf(column_end, (item["rect"] as Rect2).end.y)
			if kind == "caption" and str(item.get("label", "")) == "TIMELINE":
				timeline = item
		var seller_rect: Rect2 = seller["rect"]
		var header_rect: Rect2 = header["rect"]
		var seller_w: float = minf(LeagueWarSheet.SELLER_W, float(_split2(vp)["cell_w"]))
		var lane_x := 24.0 + seller_w + float(_split2(vp)["gutter"])
		assert_eq(str(header.get("label", "")), "LIVE BIDS · 2 LIVE",
			"the wide sheet lost its combined live-bids header at %s" % vp)
		assert_almost_eq(seller_rect.position.x, 24.0, 0.01,
			"the seller card left its margin at %s" % vp)
		assert_almost_eq(seller_rect.size.x, seller_w, 0.01,
			"the seller card lost its column width at %s" % vp)
		assert_almost_eq(header_rect.position.x, lane_x, 0.01,
			"the live-bids header did not start at the bid column left edge at %s" % vp)
		assert_almost_eq(header_rect.position.y, seller_rect.position.y, 0.01,
			"the live-bids header did not start at the seller top edge at %s" % vp)
		assert_almost_eq(header_rect.end.x, vp.x - 24.0, 0.01,
			"the live-bids header band did not end at the bid column right edge at %s" % vp)
		column_end = maxf(column_end + 4.0, seller_rect.end.y)
		assert_almost_eq((timeline["rect"] as Rect2).position.y, column_end + 12.0, 0.01,
			"the timeline did not start 12 units below the lower column at %s" % vp)


func test_the_war_sheet_stacks_the_bid_column_under_the_seller_when_narrow() -> void:
	for vp in [Vector2(979, 700), Vector2(913, 411), Vector2(360, 640)]:
		var items: Array = LeagueWarSheet.new().layout(vp, _war_geom_view())
		var seller: Dictionary = {}
		var header: Dictionary = {}
		var timeline: Dictionary = {}
		var column_end := 0.0
		for item in items:
			var kind := str(item.get("kind", ""))
			if kind == "seller":
				seller = item
			if kind == "caption" and str(item.get("label", "")).begins_with("LIVE BIDS"):
				header = item
			if kind == "bubble":
				column_end = maxf(column_end, (item["rect"] as Rect2).end.y)
			if kind == "caption" and str(item.get("label", "")) == "TIMELINE":
				timeline = item
		var seller_rect: Rect2 = seller["rect"]
		var header_rect: Rect2 = header["rect"]
		assert_almost_eq(seller_rect.position.x, 24.0, 0.01,
			"the seller card left its margin at %s" % vp)
		assert_almost_eq(seller_rect.size.x, vp.x - 48.0, 0.01,
			"the seller card is not full width at %s" % vp)
		assert_almost_eq(header_rect.position.x, 24.0, 0.01,
			"the live-bids header did not start at the phone left edge at %s" % vp)
		assert_almost_eq(header_rect.position.y, seller_rect.end.y + 10.0, 0.01,
			"the bid column did not sit 10 units under the seller card at %s" % vp)
		assert_almost_eq(header_rect.end.x, vp.x - 24.0, 0.01,
			"the live-bids header band did not end at the screen margin at %s" % vp)
		assert_almost_eq((timeline["rect"] as Rect2).position.y, column_end + 4.0 + 12.0, 0.01,
			"the timeline did not start 12 units below the bid column at %s" % vp)


func test_the_war_sheet_paints_the_live_bids_header_at_the_bid_column_edge() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 800), Vector2(913, 411), Vector2(360, 640)]:
		var sheet := LeagueWarSheet.new()
		var board: Control = sheet.body_board()
		add_child(board)
		sheet.settle(sheet.layout(vp, _war_geom_view()), vp)
		var header_label := _named_label(board, "LIVE BIDS · 2 LIVE")
		assert_not_null(header_label, "the sheet did not paint the live-bids header at %s" % vp)
		assert_eq(_named_label(board, "BIDS"), null,
			"the sheet still paints a separate BIDS caption at %s" % vp)
		assert_eq(_named_label(board, "2 LIVE"), null,
			"the sheet still paints a separate live count at %s" % vp)
		if header_label == null:
			board.queue_free()
			continue
		var lane_x := 24.0
		if _two_pane(vp):
			lane_x = _bid_lane_x(vp)
		assert_almost_eq(header_label.position.x, lane_x, 0.01,
			"the painted live-bids header did not start at the bid column left edge at %s" % vp)
		assert_almost_eq(header_label.position.x + header_label.size.x, vp.x - 24.0, 0.01,
			"the painted live-bids header band did not end at the bid column right edge at %s" % vp)
		board.queue_free()


func test_market_board_text_at_right_alignment_is_opt_in() -> void:
	var board := MarketBoard.new()
	add_child(board)
	var caption_role := &"caption"
	var caption_font: Font = UiTypography.font(caption_role)
	var band_h: float = ChromeRhythm.pitch(18.0, caption_font, caption_role)
	var rect := Rect2(40.0, 10.0, 300.0, band_h)
	var left_label := WikiText.new_label(caption_role, true, UiTheme.color(&"dim"))
	board.add_child(left_label)
	MarketBoardChrome.text_at(left_label, rect, "caption",
		{"label": "LIVE BIDS · 2 LIVE"}, caption_role)
	var width: float = ChromeRhythm.width(caption_font, "LIVE BIDS · 2 LIVE", caption_role)
	assert_almost_eq(left_label.position.x, rect.position.x, 0.01,
		"the default caption moved off its left edge")
	var right_label := WikiText.new_label(caption_role, true, UiTheme.color(&"dim"))
	board.add_child(right_label)
	MarketBoardChrome.text_at(right_label, rect, "caption",
		{"label": "LIVE BIDS · 2 LIVE", "align": "right"}, caption_role)
	assert_almost_eq(right_label.position.x, rect.end.x - width, 0.01,
		"a right-aligned caption is not flush with its band right edge")
	assert_almost_eq(right_label.position.x + right_label.size.x, rect.end.x, 0.01,
		"a right-aligned caption box is not flush with its band right edge")
	board.queue_free()


func test_the_war_sheet_keeps_the_live_bids_header_at_the_bid_edge_after_relayout() -> void:
	var sheet := LeagueWarSheet.new()
	var board: Control = sheet.body_board()
	add_child(board)
	var view := _war_geom_view()
	for vp in [Vector2(1600, 900), Vector2(913, 411), Vector2(360, 640), Vector2(1280, 800)]:
		sheet.settle(sheet.layout(vp, view), vp)
		var header_label := _named_label(board, "LIVE BIDS · 2 LIVE")
		assert_not_null(header_label, "the pooled board lost its live-bids header at %s" % vp)
		if header_label == null:
			continue
		var lane_x := 24.0
		if _two_pane(vp):
			lane_x = _bid_lane_x(vp)
		assert_almost_eq(header_label.position.x, lane_x, 0.01,
			"the pooled live-bids header left the bid column edge at %s" % vp)
	board.queue_free()


func test_the_war_sheet_counts_only_live_bids() -> void:
	var season := _open()
	MarketSandbox.fund_wage_room()
	var clubs := _clubs()
	var seller := str(clubs[12])
	var buyer := str(clubs[13])
	var other := str(clubs[14])
	var player := _player_at(seller)
	var opened := MarketWars.open(season.save, buyer, player, _war_terms(player), DATE)
	assert_eq(str(opened.get("state", "")), MarketWars.OPEN,
		"the live-count probe did not open a war")
	var war_id := str(opened.get("war", ""))
	MarketWars.join(war_id, other, _war_terms(player, 7_500_000), DATE)
	var withdrawn := MarketWars.withdraw(war_id, other, DATE)
	assert_true(bool(withdrawn.get("ok", false)), "the probe could not withdraw a bid")
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_WAR
	fake.war_id = war_id
	var view := LeagueView.build(fake)
	assert_eq(int(view.get("total", 0)), 1, "a withdrawn bid still counted as live")
	assert_true(bool(view.get("sole_bidder", false)),
		"one live bid did not read as a sole bidder")
	var sheet := LeagueWarSheet.new()
	var board: Control = sheet.body_board()
	add_child(board)
	var vp := Vector2(1600, 900)
	sheet.settle(sheet.layout(vp, view), vp)
	var header_label := _named_label(board, "LIVE BIDS · 1 LIVE — SOLE BIDDER")
	assert_not_null(header_label, "the sheet did not paint the one-bid live-bids header")
	assert_eq(_named_label(board, "LIVE BIDS · 2 LIVE"), null,
		"the sheet counted a withdrawn bid")
	if header_label != null:
		var lane_x := _bid_lane_x(vp)
		assert_almost_eq(header_label.position.x, lane_x, 0.01,
			"the live-bids header did not sit at the bid column left edge")
	board.queue_free()
	MarketWars.block(war_id, DATE)


func test_the_deal_sheet_paints_club_flags_on_from_and_to() -> void:
	var view := {
		"empty": false, "deal_id": "deal:flag:1", "deal": {}, "player_id": "p1",
		"player_name": "A Player", "date": DATE, "state": "proposed", "reason": "",
		"checks": [], "timeline": [], "window": {"open": true},
		"from_id": "ENG-ARS1", "to_id": "ENG-CHE1", "from_name": "Arsenal",
		"to_name": "Chelsea", "from_country": "ENG", "to_country": "ENG", "can_act": true,
		"fee_text": "£1", "wage_text": "£1/WK", "years": 1,
	}
	var sheet := LeagueDealSheet.new()
	var board: Control = sheet.body_board()
	add_child(board)
	sheet.settle(sheet.layout(Vector2(1280, 800), view), Vector2(1280, 800))
	await get_tree().process_frame
	var flagged := 0
	for child in board.get_children():
		if not (child is Control) or not (child as Control).visible:
			continue
		if (child as Control).has_node("SellerFlag") \
				and ((child as Control).get_node("SellerFlag") as TextureRect).visible \
				and ((child as Control).get_node("SellerFlag") as TextureRect).texture != null:
			flagged += 1
		if (child as Control).has_node("BuyerFlag") \
				and ((child as Control).get_node("BuyerFlag") as TextureRect).visible \
				and ((child as Control).get_node("BuyerFlag") as TextureRect).texture != null:
			flagged += 1
	assert_eq(flagged, 2, "the deal sheet paints no club flags on FROM and TO")
	board.queue_free()


func test_the_war_sheet_renders_its_body_as_controls() -> void:
	var view := {
		"empty": false, "war_id": "war:paint:1", "date": DATE, "state": MarketWars.OPEN,
		"player_id": "paint-player", "player_name": "Painter", "closes_on": "2026-08-31",
		"opens_on": DATE, "can_act": true, "touch": false, "ask": 9_000_000,
		"seller_id": "ENG-LIV1", "seller_name": "Liverpool", "seller_country": "ENG",
		"total": 2, "bids": [
			{"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer A",
				"buyer_id": "ENG-ARS1", "buyer_country": "ENG", "fee": 7_000_000,
				"score": 0.9, "lead": true, "live": true, "weight": 1.0},
			{"id": "bid:b", "state": MarketWars.WITHDRAWN, "buyer_name": "Buyer B",
				"buyer_id": "ESP-RMA1", "buyer_country": "ESP", "fee": 5_000_000,
				"score": 0.3, "live": false, "weight": 0.2},
		],
		"top": [
			{"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer A",
				"buyer_id": "ENG-ARS1", "buyer_country": "ENG", "fee": 7_000_000,
				"score": 0.9, "lead": true, "live": true, "weight": 1.0},
			{"id": "bid:b", "state": MarketWars.WITHDRAWN, "buyer_name": "Buyer B",
				"buyer_id": "ESP-RMA1", "buyer_country": "ESP", "fee": 5_000_000,
				"score": 0.3, "live": false, "weight": 0.2},
		],
		"rest": [],
		"timeline": [{"date": DATE, "kind": "open", "detail": ""},
			{"date": DATE, "kind": "raise", "detail": "up"}],
	}
	var sheet := LeagueWarSheet.new()
	assert_false(sheet.has_method("draw_body"), "the sheet still paints a body")
	var vp := Vector2(1280, 800)
	var items: Array = sheet.layout(vp, view)
	var board: Control = sheet.body_board()
	add_child(board)
	sheet.settle(items, vp)
	await get_tree().process_frame
	var cards := 0
	var named := false
	var flagged := false
	for child in board.get_children():
		if child is Panel and (child as Control).visible \
				and (child as Control).has_node("Name"):
			cards += 1
			var name := (child as Control).get_node("Name") as Label
			var note := (child as Control).get_node("Note") as Label
			var flag := (child as Control).get_node("Flag") as TextureRect
			if name.visible and name.text == "Buyer A" and note.text.contains("LEAD"):
				named = true
			if flag.visible and flag.texture != null:
				flagged = true
	assert_eq(cards, 3, "the sheet paints a seller card and two bid bubbles")
	assert_true(named, "the lead bubble lost its bidder or its LEAD line")
	assert_true(flagged, "the cards lost their country flags")
	board.queue_free()


func test_live_interest_opens_the_war_and_god_doors() -> void:
	var season := _open()
	MarketSandbox.fund_wage_room()
	var clubs := _clubs()
	var seller := str(clubs[0])
	var buyer := str(clubs[1])
	var second := str(clubs[2])
	var player := _player_at(seller)
	var opened := MarketWars.open(season.save, buyer, player, _war_terms(player), DATE)
	assert_eq(str(opened.get("state", "")), MarketWars.OPEN, "the hub war did not open")
	var war_id := str(opened.get("war", ""))
	MarketWars.join(war_id, second, _war_terms(player, 7_000_000), DATE)
	var fake := _fake(season)
	var hub := LeagueMarketView.hub(fake)
	assert_gte((hub.get("wars", []) as Array).size(), 1, "the hub lost LIVE INTEREST")
	var kinds := {}
	for item in LeagueTransferSheet.new().layout(Vector2(1600, 900), hub):
		kinds[str(item["kind"])] = true
		if str(item["kind"]) == "war":
			assert_eq(str(item["id"]), "war:" + war_id, "a live war row is not a door")
	assert_true(kinds.has("war"), "the hub layout lost its war row")
	var demand := WikiPlayerDeals.demand_blocks(player)
	assert_gte(demand.size(), 1, "the player page lost IN DEMAND")
	assert_eq(str((demand[0] as Dictionary).get("text", "")), "IN DEMAND",
		"the player page renamed IN DEMAND")
	var seller_blocks := WikiTeamWars.blocks(seller)
	assert_gte(seller_blocks.size(), 1, "the seller page lost LIVE INTEREST")
	assert_eq(str((seller_blocks[0] as Dictionary).get("text", "")), "LIVE INTEREST",
		"the seller page renamed LIVE INTEREST")
	var buyer_blocks := WikiTeamWars.blocks(buyer)
	assert_gte(buyer_blocks.size(), 1, "the buyer page lost LIVE INTEREST")
	LeagueMarketDoors.press(fake, "war:" + war_id)
	assert_eq(fake.mode, LeagueModes.MODE_WAR, "the war door did not open MODE_WAR")
	assert_eq(fake.war_id, war_id, "the war door lost the war id")
	fake.mode = LeagueModes.MODE_WAR
	var war_view := LeagueView.build(fake)
	assert_false(bool(war_view.get("empty", true)), "the war view is empty")
	assert_true(bool(war_view.get("can_act", false)), "an open war cannot act")
	assert_eq(str(war_view.get("player_id", "")), player, "the sheet lost the player's door")
	assert_eq(str(war_view.get("seller_country", "")), "ENG",
		"the sheet lost the seller's country")
	var top: Array = war_view.get("top", [])
	assert_eq(top.size(), mini(2, int(war_view.get("total", 0))),
		"the war lost its ranked bubbles")
	assert_true(bool((top[0] as Dictionary).get("lead", false)), "the lead bubble is not first")
	assert_eq(int(war_view.get("total", 0)), 2, "the war counted the wrong number of bidders")
	var lead_id := str((top[0] as Dictionary).get("id", ""))
	assert_eq(str(war_view.get("pick", "")), "", "a fresh war starts with a bid picked")
	LeagueMarketDoors.press(fake, "war:pick:" + lead_id)
	assert_eq(str(fake.state.war_pick), lead_id, "the bubble did not pick its bid")
	LeagueMarketDoors.press(fake, MarketMenu.ACT + "forcewar")
	assert_true(fake.market_confirm.is_open(), "FORCE ran without a confirm")
	assert_eq(fake.market_confirm.verb, "forcewar", "the confirm lost its verb")
	var rest := String(fake.market_confirm.rest)
	assert_eq(rest, "%s:%s" % [war_id, lead_id], "the confirm lost its target")
	var affordable := str((top[top.size() - 1] as Dictionary).get("id", ""))
	if affordable != lead_id:
		LeagueMarketDoors.press(fake, "war:pick:" + affordable)
		assert_eq(str(fake.state.war_pick), affordable, "the second bubble did not pick its bid")
		LeagueMarketDoors.press(fake, MarketMenu.ACT + "forcewar")
	fake.market_confirm.answer(fake)
	var final := MarketWars.load_war(war_id)
	assert_ne(str(final.get("state", "")), MarketWars.OPEN, "FORCE left the war open (%s / %s / %s)" % [
		str(final.get("state", "")), str(final.get("reason", "")), str(fake.market_view)])
	var final_view := LeagueView.build(fake)
	assert_eq(str(final_view.get("layout", "")), "outcome", "a closed war kept the auction layout")
	assert_false(bool(final_view.get("can_act", true)), "a closed war still offers god doors")
	if str(final.get("state", "")) == MarketWars.SETTLED:
		assert_eq(str(final_view.get("status_line", "")),
			"SOLD · " + str(final_view.get("settle_date", "")),
			"the settled status line is not the settle date")
		assert_true(bool(final_view.get("can_open_deal", false)),
			"a settled war lost its deal door")
		assert_eq(str(final_view.get("deal_id", "")), str(final.get("winner_deal_id", "")),
			"the settled view lost the winner deal")
		assert_eq(int(final_view.get("fee", 0)), int((final_view.get("winner", {}) as Dictionary).get("fee", 0)),
			"the settled view lost the winning fee")
		assert_ne(str(final_view.get("ask_delta", "")), "",
			"a settled war with an ask lost its delta")
	var other_seller := str(clubs[3])
	var other := _player_at(other_seller)
	var blocked_open := MarketWars.open(season.save, str(clubs[4]), other,
		_war_terms(other), DATE)
	assert_eq(str(blocked_open.get("state", "")), MarketWars.OPEN, "the block probe did not open")
	var block_id := str(blocked_open.get("war", ""))
	LeagueMarketDoors.press(fake, "war:" + block_id)
	LeagueMarketDoors.god(fake, "blockwar:" + block_id)
	assert_eq(str(MarketWars.load_war(block_id).get("state", "")), MarketWars.BLOCKED,
		"BLOCK WINDOW did not land")
	LeagueMarketDoors.open_war(fake, "")
	assert_eq(fake.war_id, block_id, "an empty war door cleared the screen")


func _loan_terms(player_id: String, overrides: Dictionary = {}) -> Dictionary:
	var wage := int(MarketDealRecords.active_contract(player_id).get("wage", 5000))
	var terms := {"wage": wage, "wage_loanee": wage / 2, "start_date": DATE,
		"end_date": "2027-05-31", "fee": 0, "option_kind": "none", "buy_fee": 0,
		"trigger_kind": "season_end", "trigger_value": ""}
	for key in overrides:
		terms[key] = overrides[key]
	return terms


func test_the_hub_carries_the_on_loan_band_and_the_recall_door() -> void:
	var season := _open()
	var clubs := _clubs()
	var parent := str(clubs[0])
	var loanee := str(clubs[1])
	var player := _player_at(parent)
	var proposed := MarketLoans.propose(season.save, parent, loanee, player,
		_loan_terms(player), DATE)
	var sealed := MarketLoans.seal(str(proposed.get("loan", "")), DATE)
	assert_true(bool(sealed.get("ok", false)), "the hub loan did not seal")
	var fake := _fake(season)
	var hub := LeagueMarketView.hub(fake)
	assert_gte((hub.get("loans", []) as Array).size(), 1, "the hub lost its ON LOAN band")
	var loan_id := str(sealed.get("loan", ""))
	var pick_door := ""
	var kinds := {}
	var idle_strip := 0
	var prompt := false
	for item in LeagueTransferSheet.new().layout(Vector2(1600, 900), hub):
		kinds[str(item["kind"])] = true
		if str(item.get("id", "")) == "loan:pick:" + loan_id:
			pick_door = str(item["id"])
		if str(item.get("id", "")).begins_with(MarketMenu.ACT):
			idle_strip += 1
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")) == "SELECT A LOAN TO RECALL OR EXERCISE":
			prompt = true
	assert_true(kinds.has("loan"), "the hub layout lost its loan row")
	assert_eq(pick_door, "loan:pick:" + loan_id, "the loan row does not select its loan")
	assert_eq(idle_strip, 0, "the hub showed its strip with no loan selected")
	assert_true(prompt, "the hub lost its ON LOAN prompt")
	LeagueMarketDoors.ask(fake, "recall")
	assert_false(fake.market_confirm.is_open(), "a disabled RECALL LOAN opened a confirm")
	LeagueMarketDoors.press(fake, pick_door)
	assert_eq(str(fake.state.loan_pick), loan_id, "the loan row did not pick the loan")
	var picked_view := LeagueMarketView.hub(fake)
	var picked_strip: Dictionary = {}
	var picked_exercise: Dictionary = {}
	var line := ""
	for item in LeagueTransferSheet.new().layout(Vector2(1600, 900), picked_view):
		var id := str(item.get("id", ""))
		if id == MarketMenu.ACT + "recall":
			picked_strip = item
		if id == MarketMenu.ACT + "exercise":
			picked_exercise = item
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")) == "RECALL ONLY · NO OPTION TO BUY":
			line = str(item.get("label", ""))
	assert_false(bool(picked_strip.get("disabled", true)), "RECALL LOAN is off for a plain loan")
	assert_true(bool(picked_exercise.get("disabled", false)),
		"EXERCISE OPTION is live on a plain loan")
	assert_eq(line, "RECALL ONLY · NO OPTION TO BUY", "a plain loan lost its selection line")
	LeagueMarketDoors.press(fake, MarketMenu.ACT + "recall")
	assert_true(fake.market_confirm.is_open(), "RECALL ran without a confirm")
	fake.market_confirm.answer(fake)
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player]).get(
		"club_id", "")), parent, "the hub recall did not bring him home")
	assert_eq(str(fake.state.loan_pick), "", "a successful recall kept the loan picked")
	var day := LeagueMarketView.date(fake)
	var done := "DONE · %s IS BACK AT %s" % [LeagueMarketView.player_name(player).to_upper(),
		LeagueMarketView.club_name(parent).to_upper()]
	assert_eq(str(fake.state.market_notice_for(day)), done,
		"a successful recall lost its done line")
	var recalled_view := LeagueMarketView.hub(fake)
	assert_eq(str(recalled_view.get("notice", "")), done,
		"the hub view lost the recall done line")
	var heading_seen := false
	for item in LeagueTransferSheet.new().layout(Vector2(1600, 900), recalled_view):
		if str(item.get("kind", "")) == "note" and str(item.get("label", "")) == done:
			heading_seen = true
	assert_true(heading_seen, "the ON LOAN heading did not show the recall done line")
	assert_eq(str(LeagueMarketNotice.current(fake, "2099-01-01")), "",
		"the recall message survived a day change")


func test_a_compulsory_loan_shows_no_recall_door() -> void:
	var season := _open()
	var clubs := _clubs()
	var parent := str(clubs[2])
	var loanee := str(clubs[3])
	var player := _player_at(parent)
	var proposed := MarketLoans.propose(season.save, parent, loanee, player,
		_loan_terms(player, {"option_kind": "obligation", "buy_fee": 2_000_000,
			"trigger_kind": "appearances_n", "trigger_value": "10"}), DATE)
	var sealed := MarketLoans.seal(str(proposed.get("loan", "")), DATE)
	assert_true(bool(sealed.get("ok", false)), "the compulsory loan did not seal")
	var fake := _fake(season)
	var hub := LeagueMarketView.hub(fake)
	var loan_id := str(sealed.get("loan", ""))
	hub["loan_pick"] = loan_id
	fake.state.loan_pick = loan_id
	var recall: Dictionary = {}
	var exercise: Dictionary = {}
	var line := ""
	for item in LeagueTransferSheet.new().layout(Vector2(1600, 900), hub):
		if str(item.get("id", "")) == MarketMenu.ACT + "recall":
			recall = item
		if str(item.get("id", "")) == MarketMenu.ACT + "exercise":
			exercise = item
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")) == "COMPULSORY BUY · CANNOT BE RECALLED":
			line = str(item.get("label", ""))
	assert_true(bool(recall.get("disabled", false)), "a compulsory loan still offers a recall")
	assert_true(bool(exercise.get("disabled", true)), "a compulsory loan offers no exercise")
	assert_eq(line, "COMPULSORY BUY · CANNOT BE RECALLED",
		"a compulsory loan lost its selection line")
	LeagueMarketDoors.ask(fake, "recall")
	assert_false(fake.market_confirm.is_open(), "a disabled RECALL LOAN opened a confirm")
	LeagueMarketDoors.ask(fake, "exercise")
	assert_false(fake.market_confirm.is_open(), "a disabled EXERCISE OPTION opened a confirm")
	assert_eq(str(MarketLoans.recall(loan_id, DATE).get("reason", "")),
		"recall_obligation", "the recall cut through a compulsory buy")


func test_an_option_loan_shows_an_exercise_door() -> void:
	var season := _open()
	var clubs := _clubs()
	var parent := str(clubs[0])
	var loanee := str(clubs[1])
	var player := _player_at(parent)
	PLDatabase.execute("UPDATE club_finance SET cash = 100000000 WHERE club_id = ?;", [loanee])
	MarketSandbox.fund_wage_room()
	var proposed := MarketLoans.propose(season.save, parent, loanee, player,
		_loan_terms(player, {"option_kind": "option", "buy_fee": 2_000_000,
			"trigger_kind": ""}), DATE)
	var sealed := MarketLoans.seal(str(proposed.get("loan", "")), DATE)
	assert_true(bool(sealed.get("ok", false)), "the option loan did not seal: %s" % str(
		sealed.get("reason", "")))
	var fake := _fake(season)
	var hub := LeagueMarketView.hub(fake)
	hub["loan_pick"] = str(sealed.get("loan", ""))
	var exercise: Dictionary = {}
	var recall: Dictionary = {}
	var option_line := "%s → %s" % [LeagueMarketView.player_name(player).to_upper(),
		LeagueMarketView.club_name(loanee).to_upper()]
	var line := ""
	for item in LeagueTransferSheet.new().layout(Vector2(1600, 900), hub):
		if str(item.get("id", "")) == MarketMenu.ACT + "exercise":
			exercise = item
		if str(item.get("id", "")) == MarketMenu.ACT + "recall":
			recall = item
		if str(item.get("kind", "")) == "note" and str(item.get("label", "")) == option_line:
			line = str(item.get("label", ""))
	assert_eq(str(exercise.get("id", "")), MarketMenu.ACT + "exercise",
		"the exercise verb lost its door")
	assert_false(bool(exercise.get("disabled", true)), "an option loan disabled EXERCISE")
	assert_false(bool(recall.get("disabled", true)), "an option loan disabled RECALL LOAN")
	assert_eq(line, option_line, "an option loan lost its player line")
	var cash := MarketFinance.cash(loanee)
	fake.state.loan_pick = str(sealed.get("loan", ""))
	LeagueMarketDoors.god(fake, "exercise:" + str(sealed.get("loan", "")))
	assert_eq(str(MarketLoanRecords.load(str(sealed.get("loan", ""))).get("status", "")),
		MarketLoanRecords.CONVERTED, "the exercise door did not convert the loan")
	assert_eq(str(fake.state.loan_pick), "", "a successful exercise kept the loan picked")
	assert_eq(MarketFinance.cash(loanee), cash - 2_000_000,
		"the exercise door did not pay the fee")
	assert_eq(str(fake.state.market_notice_for(LeagueMarketView.date(fake))), "",
		"a successful exercise left a strip message")


class DoorTarget extends RefCounted:
	signal entity_requested(page: String, id: String)
	signal club_requested(club_id: String)
	var mode := LeagueModes.MODE_TRANSFERS
	var state := LeagueUiState.new()
	var focus := LeagueFieldFocus.new()
	var delete := LeagueDelete.new()
	var war_id := ""
	var deal_id := ""
	var market_view := ""
	var refreshes := 0
	func refresh() -> void:
		refreshes += 1


func test_every_god_verb_names_its_target_and_asks_first() -> void:
	var season := _open()
	MarketSandbox.fund_wage_room()
	var clubs := _clubs()
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _player_at(from)
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_DEAL
	fake.deal_id = _propose(season, from, to, player, _terms(player))
	var force := LeagueMarketDoors.ask_copy(fake, "force")
	assert_eq(str(force.get("ok", "")), "FORCE", "the deal force lost its verb label")
	assert_true(str(force.get("body", "")).contains("signs for"),
		"the deal force does not state the move")
	var deal_id := str(fake.deal_id)
	LeagueMarketDoors.ask(fake, "force")
	assert_true(fake.market_confirm.is_open(), "FORCE THE DEAL opened no confirm")
	assert_eq(fake.market_confirm.verb, "force", "the deal confirm lost its verb")
	assert_eq(fake.market_confirm.rest, deal_id, "the deal confirm lost its target")
	fake.market_confirm.cancel(fake)
	assert_eq(str(MarketDealRecords.load(deal_id).get("state", "")),
		MarketDealRecords.PROPOSED, "cancelling the deal confirm changed the deal")
	var back := LeagueMarketDoors.ask_copy(fake, "forceback")
	assert_eq(str(back.get("ok", "")), "FORCE", "the loan-back force lost its verb label")
	assert_true(str(back.get("body", "")).contains("on loan"),
		"the loan-back force does not state the return loan")
	var block := LeagueMarketDoors.ask_copy(fake, "block")
	assert_eq(str(block.get("ok", "")), "BLOCK", "the deal block lost its verb label")
	var rewrite := LeagueMarketDoors.ask_copy(fake, "rewrite")
	assert_eq(str(rewrite.get("ok", "")), "REWRITE", "the rewrite lost its verb label")
	var war := MarketWars.open(season.save, str(clubs[2]), _player_at(str(clubs[3])),
		_war_terms(_player_at(str(clubs[3]))), DATE)
	fake.mode = LeagueModes.MODE_WAR
	fake.war_id = str(war.get("war", ""))
	var blocked := LeagueMarketDoors.ask_copy(fake, "blockwar")
	assert_eq(str(blocked.get("ok", "")), "BLOCK", "the window block lost its verb label")
	var parent := str(clubs[4])
	var loanee := str(clubs[5])
	var loan_player := _player_at(parent)
	var proposed := MarketLoans.propose(season.save, parent, loanee, loan_player,
		_loan_terms(loan_player, {"option_kind": "option", "buy_fee": 2_000_000,
			"trigger_kind": ""}), DATE)
	MarketLoans.seal(str(proposed.get("loan", "")), DATE)
	fake.mode = LeagueModes.MODE_TRANSFERS
	fake.state.loan_pick = str(proposed.get("loan", ""))
	var recall := LeagueMarketDoors.ask_copy(fake, "recall")
	assert_eq(str(recall.get("ok", "")), "RECALL", "the recall lost its verb label")
	var exercise := LeagueMarketDoors.ask_copy(fake, "exercise")
	assert_eq(str(exercise.get("ok", "")), "EXERCISE", "the exercise lost its verb label")
	assert_true(LeagueMarketDoors.ask_copy(fake, "nonsense").is_empty(),
		"an unknown verb invented a confirm")


func _open_probe_war(season: LeagueSeasonClock) -> Dictionary:
	var clubs := _clubs()
	for raw_seller in clubs:
		var seller := str(raw_seller)
		var player := _player_at(seller)
		if player == "" or not MarketDealRecords.live_for(player).is_empty() \
				or not MarketWars.live_for(player).is_empty():
			continue
		for raw_buyer in clubs:
			var buyer := str(raw_buyer)
			if buyer == seller:
				continue
			var opened := MarketWars.open(season.save, buyer, player, _war_terms(player), DATE)
			if str(opened.get("state", "")) == MarketWars.OPEN:
				return {"war": str(opened.get("war", "")), "buyer": buyer, "seller": seller,
					"player": player}
	return {}


func _join_probe_bid(war_id: String, player: String, skip: Array) -> String:
	for raw in _clubs():
		var club := str(raw)
		if skip.has(club):
			continue
		MarketWars.join(war_id, club, _war_terms(player, 7_000_000), DATE)
		if MarketWars.bids(war_id, true).size() >= 2:
			return club
	return ""


func test_the_market_picks_and_toggles_selection() -> void:
	var season := _open()
	MarketSandbox.fund_wage_room()
	var probe := _open_probe_war(season)
	var war_id := str(probe.get("war", ""))
	var buyer := str(probe.get("buyer", ""))
	var bid_id := str(MarketWarRecords.active_bid(war_id, buyer).get("id", ""))
	assert_ne(bid_id, "", "the probe war opened no live bid")
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_WAR
	fake.war_id = war_id
	LeagueMarketDoors.ask(fake, "forcewar")
	assert_false(fake.market_confirm.is_open(), "FORCE opened with no bid selected")
	LeagueMarketDoors.press(fake, "war:pick:" + bid_id)
	assert_eq(str(fake.state.war_pick), bid_id, "the bubble did not pick")
	LeagueMarketDoors.press(fake, "war:pick:" + bid_id)
	assert_eq(str(fake.state.war_pick), "", "a second press did not unpick")
	LeagueMarketDoors.press(fake, "war:more")
	assert_true(bool(fake.state.war_more), "MORE did not expand the table")
	LeagueMarketDoors.press(fake, "war:more")
	assert_false(bool(fake.state.war_more), "MORE did not fold the table")
	LeagueMarketDoors.press(fake, "loan:pick:loan:1")
	assert_eq(str(fake.state.loan_pick), "loan:1", "the loan row did not pick")
	LeagueMarketDoors.press(fake, "loan:pick:loan:1")
	assert_eq(str(fake.state.loan_pick), "", "a second loan press did not unpick")


func test_the_body_answers_only_its_pinned_doors() -> void:
	var body := LeagueBody.new()
	add_child(body)
	body.set_sheet([{"id": "back", "kind": "button", "pinned": true,
		"rect": Rect2(10.0, 70.0, 40.0, 20.0)}], Vector2(400, 400), true, 0.0)
	assert_eq(body.pinned_hit(Vector2(20.0, 20.0) + body.position), "back",
		"the pinned door did not answer")
	assert_eq(body.pinned_hit(Vector2(200.0, 200.0)), "", "an empty spot answered")
	body.free()


func test_the_entity_door_routes_players_and_managers() -> void:
	var target := DoorTarget.new()
	var seen: Array = []
	target.entity_requested.connect(func(page: String, id: String) -> void:
		seen.append("%s:%s" % [page, id]))
	assert_true(LeagueDoors.press(target, "player:p-1"), "the player door was not taken")
	assert_true(LeagueDoors.press(target, "manager:m-1"), "the manager door was not taken")
	assert_eq(seen, ["player:p-1", "manager:m-1"], "the entity doors lost their page or id")


func test_the_peeled_board_rows_and_chrome_cover_every_kind() -> void:
	var board := MarketBoard.new()
	add_child(board)
	var rect := Rect2(8.0, 8.0, 420.0, 36.0)
	var items: Array = [
		{"kind": "caption", "rect": rect, "label": "WINDOWS"},
		{"kind": "title", "rect": rect, "label": "MARKET"},
		{"kind": "note", "rect": rect, "label": "quiet"},
		{"kind": "button", "rect": rect, "label": "BID", "primary": true},
		{"kind": "button", "rect": rect, "label": "WAIT", "disabled": true},
		{"kind": "button", "rect": rect, "label": "LOOK"},
		{"kind": "field", "rect": rect, "value": "12.0M", "hint": "fee"},
		{"kind": "field", "rect": rect, "value": "", "hint": "fee"},
		{"kind": "seller", "rect": Rect2(8.0, 8.0, 280.0, 72.0), "name": "Buyer",
			"value": "8.0M", "note": "lead", "lead": true, "selected": true, "live": true},
		{"kind": "bubble", "rect": Rect2(8.0, 8.0, 280.0, 72.0), "name": "Quiet",
			"value": "", "note": "", "lead": false, "selected": false, "live": false},
		{"kind": "window", "rect": rect, "window": {"name": "ENGLAND", "open": true,
			"closes_on": "2026-09-01"}},
		{"kind": "window", "rect": rect, "window": {"country": "ESP", "open": false,
			"opens_on": "2027-01-01"}},
		{"kind": "market_row", "rect": rect, "row": {"headline": "A move"}, "right": "TODAY",
			"right_inset": 40.0},
		{"kind": "war", "rect": rect, "row": {"player_name": "A", "seller_name": "B",
			"bidders": 3, "lead": 1_000_000}},
		{"kind": "war_closed", "rect": rect, "row": {"player_name": "A", "seller_name": "B",
			"state": "settled"}},
		{"kind": "free_agent", "rect": rect, "row": {"name": "Free", "pos": "ST", "ovr": "72",
			"last_club": "X"}},
		{"kind": "loan", "rect": rect, "row": {"player_name": "P", "loanee_name": "C",
			"end_date": "2027-06-30"}},
		{"kind": "mover", "rect": rect, "row": {"from_name": "A", "to_name": "B",
			"player_name": "P", "fee": 2_000_000}},
		{"kind": "bid", "rect": rect, "row": {"buyer_name": "A", "fee": 3_000_000,
			"state": MarketWars.ACTIVE}, "lead": true, "selected": true},
		{"kind": "bid", "rect": rect, "row": {"buyer_name": "B", "fee": 1_000_000,
			"state": "out"}, "lead": false, "selected": false},
		{"kind": "term", "rect": rect, "label": "FEE", "value": "5.0M"},
		{"kind": "check", "rect": rect, "row": {"name": "list", "ok": true}},
		{"kind": "check", "rect": rect, "row": {"name": "permit", "ok": true,
			"detail": "50 / 72"}},
		{"kind": "check", "rect": rect, "row": {"name": "cash", "ok": false, "code": "BROKE"}},
		{"kind": "step", "rect": rect, "row": {"date": "2026-08-20", "kind": "offer",
			"reason": "sent"}},
		{"kind": "step", "rect": rect, "row": {"date": "2026-08-21", "state": "accepted",
			"detail": "done"}},
	]
	board.settle(items, Vector2(900, 1200))
	var visible := 0
	for child in board.get_children():
		if child is Control and (child as Control).visible:
			visible += 1
	assert_gte(visible, 10, "the peeled board painted too little chrome")
	var row := SheetRow.new()
	add_child(row)
	MarketBoardRows.paint(row, rect, "market_row", {"row": {"headline": "plain"}, "right": "NOW"})
	assert_eq((row.get_node("Left") as Label).text, "plain", "a plain market row lost its left")
	row.queue_free()
	board.queue_free()


func test_a_pinned_row_paints_the_gold_edge() -> void:
	var row := SheetRow.new()
	add_child(row)
	var rect := Rect2(0, 0, 300, 28)
	MarketBoardRows.paint(row, rect, "window", {"pinned": true,
		"window": {"name": "SUMMER", "open": true, "closes_on": "2026-08-31"}})
	var box := row.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.border_width_left, 2, "a pinned window lost its gold edge")
	assert_eq(box.border_color, UiTheme.color(&"gold"), "a pinned window painted another edge")
	MarketBoardRows.paint(row, rect, "step", {"pinned": true,
		"row": {"date": "2026-08-20", "kind": "offer", "reason": "sent"}})
	assert_eq((row.get_node("Left") as Label).get_theme_color("font_color"),
		UiTheme.color(&"gold"), "a pinned step lost its gold ink")
	row.queue_free()


func test_the_market_pager_band_offers_prev_next_and_the_page_label() -> void:
	var items: Array = []
	var lane := SheetLane.new(Vector2(900, 600), 10.0, 26.0, 4.0)
	LeagueMarketPager.band(items, lane, {"pages": 3, "page": 1, "key": "news"},
		"tpage:news", false)
	var ids: Array = []
	var labels: Array = []
	for item in items:
		ids.append(str((item as Dictionary).get("id", "")))
		labels.append(str((item as Dictionary).get("label", "")))
	assert_true(ids.has("tpage:news:prev"), "a middle page lost PREV")
	assert_true(ids.has("tpage:news:next"), "a middle page lost NEXT")
	assert_true(labels.has("NEWS · PAGE 2 / 3"), "the pager lost its page label")


func test_the_page_door_turns_and_rejects_a_bad_tail() -> void:
	var fake := _fake(_open())
	fake.state.market_pages = {"news": 1}
	assert_true(LeagueMarketDoors.press(fake, "tpage:news:next"), "NEXT was refused")
	assert_eq(int(fake.state.market_pages.get("news", 0)), 2, "NEXT did not move the page")
	assert_true(LeagueMarketDoors.press(fake, "tpage:news:prev"), "PREV was refused")
	assert_eq(int(fake.state.market_pages.get("news", 0)), 1, "PREV did not move the page")
	assert_false(LeagueMarketDoors.turn_page(fake, "news"), "a bad tail turned the page")


func test_the_season_index_guards_a_missing_screen() -> void:
	assert_eq(LeagueMarketView.season_index(null), 0, "a null screen had a season index")
	assert_eq(LeagueMarketView.date(null), "", "a null screen had a date")


func _six_bid_war_probe(touch: bool) -> Dictionary:
	var bids: Array = []
	for i in range(6):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE if i % 2 == 0
			else MarketWars.WITHDRAWN, "buyer_name": "Buyer %d" % i,
			"buyer_id": "ENG-C%d" % i, "buyer_country": "ENG",
			"fee": 9_000_000 - i * 500_000, "score": 0.9 - float(i) * 0.1,
			"lead": i == 0, "live": i % 2 == 0, "weight": 1.0 - float(i) * 0.14})
	var timeline: Array = []
	for i in range(6):
		timeline.append({"date": DATE, "kind": "raise", "detail": "step %d" % i})
	return {
		"empty": false, "war_id": "war:phone:1", "date": DATE, "state": MarketWars.OPEN,
		"player_id": "probe-player", "player_name": "Probe", "closes_on": "2026-08-31",
		"opens_on": DATE, "can_act": true, "touch": touch, "bids": bids,
		"top": bids.slice(0, 3), "rest": bids.slice(3), "total": 6, "ask": 8_000_000,
		"seller_id": "ENG-LIV1", "seller_name": "Liverpool", "seller_country": "ENG",
		"timeline": timeline,
	}


func _deal_card_probe(touch: bool) -> Dictionary:
	return {
		"empty": false, "deal_id": "deal:card:1", "deal": {}, "player_id": "P-1",
		"player_name": "Ada", "from_name": "Arsenal", "to_name": "Chelsea",
		"from_id": "ENG-ARS1", "to_id": "ENG-CHE1", "from_country": "ENG",
		"to_country": "ENG", "fee_text": "£5.0M", "wage_text": "£20K/WK",
		"agent_text": "£0", "bonus_text": "£0", "sell_on_text": "0%", "years": 3,
		"date": DATE, "state": "signed", "reason": "", "clears_on": "", "details": false,
		"trail": false, "can_act": false, "touch": touch, "window": {"open": true},
		"timeline": [], "checks": [],
	}


func test_the_war_sheet_shares_card_heights_and_aligns_wide_bids() -> void:
	var bids: Array = []
	for i in range(2):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE,
			"buyer_name": "Buyer %d" % i, "buyer_id": "ENG-C%d" % i,
			"buyer_country": "ENG", "fee": 8_000_000 - i * 1_000_000,
			"score": 0.8 - i * 0.1, "lead": i == 0, "live": true,
			"weight": 0.8 - i * 0.2})
	var cases := [
		{"vp": Vector2(1600, 900), "touch": false},
		{"vp": Vector2(360, 640), "touch": true},
	]
	for entry in cases:
		var vp: Vector2 = entry["vp"]
		var touch := bool(entry["touch"])
		var tag := "at %s" % str(vp)
		var view := {"empty": false, "layout": "open", "state": MarketWars.OPEN,
			"can_act": false, "touch": touch, "player_name": "Probe", "player_id": "p1",
			"seller_id": "ENG-LIV1", "seller_name": "Liverpool",
			"seller_country": "ENG", "ask": 8_000_000, "total": 2, "top": bids,
			"rest": [], "timeline": []}
		var items: Array = LeagueWarSheet.new().layout(vp, view)
		var seller: Dictionary = {}
		var bubbles: Array = []
		var bids_caption: Dictionary = {}
		var timeline: Dictionary = {}
		for item in items:
			var kind := str(item.get("kind", ""))
			if kind == "seller":
				seller = item
			if kind == "bubble":
				bubbles.append(item)
			if kind == "caption" and str(item.get("label", "")).begins_with("LIVE BIDS"):
				bids_caption = item
			if kind == "caption" and str(item.get("label", "")) == "TIMELINE":
				timeline = item
		assert_false(seller.is_empty(), "the open sheet lost its seller card at %s" % tag)
		assert_eq(bubbles.size(), 2, "the open sheet lost its bid bubbles at %s" % tag)
		assert_false(bids_caption.is_empty(), "the open sheet lost its BIDS caption at %s" % tag)
		assert_false(timeline.is_empty(), "the open sheet lost its TIMELINE caption at %s" % tag)
		var seller_rect: Rect2 = seller["rect"]
		assert_almost_eq(seller_rect.size.y,
			MarketBoardLayout.card_height(LeagueWarSheet.SELLER_H, touch), 0.01,
			"the seller card left the shared height at %s" % tag)
		var bid_rects: Array = []
		for item in bubbles:
			var rect: Rect2 = item["rect"]
			bid_rects.append(rect)
			var bubble: Dictionary = item
			var expected_extra := MarketBoardLayout.card_extra(
				str(bubble.get("rationale", "")), rect.size.x,
				bool(bubble.get("pickable", false)), str(bubble.get("note", "")))
			assert_almost_eq(rect.size.y,
				MarketBoardLayout.card_height(LeagueWarSheet.BUBBLE_H, touch, expected_extra),
				0.01, "a bid bubble left the shared height at %s" % tag)
		var bids_rect: Rect2 = bids_caption["rect"]
		var timeline_rect: Rect2 = timeline["rect"]
		var first_bid: Rect2 = bid_rects[0]
		var last_bubble: Rect2 = bid_rects[bid_rects.size() - 1]
		if _two_pane(vp):
			assert_almost_eq(bids_rect.position.y, seller_rect.position.y, 0.01,
				"wide BIDS does not start at the seller top at %s" % tag)
			assert_gt(first_bid.position.x, seller_rect.end.x,
				"the wide bid column does not sit beside the seller at %s" % tag)
			assert_almost_eq(timeline_rect.position.y,
				maxf(last_bubble.end.y + 4.0, seller_rect.end.y) + 12.0, 0.01,
				"the lane did not continue past both columns at %s" % tag)
		else:
			assert_almost_eq(bids_rect.position.y, seller_rect.end.y + 10.0, 0.01,
				"narrow BIDS did not drop 10 units under the seller at %s" % tag)
			assert_almost_eq(timeline_rect.position.y, last_bubble.end.y + 16.0, 0.01,
				"the narrow lane did not continue after the bids at %s" % tag)


func test_the_war_outcome_card_and_bands_share_their_heights() -> void:
	for touch in [false, true]:
		var tag := "touch %s" % str(touch)
		var view := {"empty": false, "layout": "outcome", "outcome_kind": "sold",
			"state": MarketWars.SETTLED, "status_line": "SOLD · 2026-08-21",
			"player_id": "p1", "player_name": "Probe", "opens_on": DATE,
			"can_act": false, "touch": touch, "ask": 10_000_000, "fee": 9_000_000,
			"ask_delta": "£1.0M below asking price (−10%)", "deal_id": "deal:probe:1",
			"can_open_deal": true, "seller_id": "ENG-MUN1", "seller_name": "Man Utd",
			"seller_country": "ENG", "winner_id": "ENG-NFO1", "winner_name": "Forest",
			"winner_country": "ENG", "total": 0, "top": [], "rest": [], "timeline": []}
		var items: Array = LeagueWarSheet.new().layout(Vector2(1600, 900), view)
		var outcome: Dictionary = {}
		var deal: Dictionary = {}
		for item in items:
			if str(item.get("kind", "")) == "outcome":
				outcome = item
			if str(item.get("id", "")) == "deal:deal:probe:1":
				deal = item
		assert_false(outcome.is_empty(), "the sold war lost its outcome card at %s" % tag)
		assert_false(deal.is_empty(), "the sold war lost its deal door at %s" % tag)
		var rect: Rect2 = outcome["rect"]
		var deal_h: float = UiChrome.tap_h(LeagueWarSheet.OPEN_DEAL_H, touch)
		assert_almost_eq(rect.size.y,
			MarketBoardLayout.outcome_height(true, touch, deal_h), 0.01,
			"the war outcome card left its shared height at %s" % tag)
		var route: Rect2 = outcome["route_rect"]
		var metrics: Rect2 = outcome["metrics_rect"]
		assert_almost_eq(route.size.y, MarketBoardLayout.outcome_route_h(touch), 0.01,
			"the war route band left its shared height at %s" % tag)
		assert_almost_eq(metrics.size.y, MarketBoardLayout.outcome_metrics_h(touch), 0.01,
			"the war metrics band left its shared height at %s" % tag)
		assert_almost_eq(route.position.y, rect.position.y + 12.0, 0.01,
			"the war route band lost its top inset at %s" % tag)
		assert_almost_eq(metrics.position.y, route.end.y + 2.0, 0.01,
			"the war metrics band lost its gap under the route at %s" % tag)
		var deal_rect: Rect2 = deal["rect"]
		assert_almost_eq(deal_rect.position.y, metrics.end.y + 8.0, 0.01,
			"the war deal door lost its gap under the metrics at %s" % tag)


func test_a_six_bid_war_fits_on_a_desktop_and_scrolls_on_a_phone() -> void:
	var desktop_items: Array = LeagueWarSheet.new().layout(Vector2(1600, 900),
		_six_bid_war_probe(false))
	var desk_body := LeagueBody.new()
	desk_body.set_sheet(desktop_items, Vector2(1600, 900), true, 0.0)
	assert_eq(desk_body.max_scroll(), 0.0, "a six-bid war needs a desktop scroll")
	desk_body.free()
	for vp in [Vector2(360, 640), Vector2(411, 914)]:
		var phone_items: Array = LeagueWarSheet.new().layout(vp, _six_bid_war_probe(true))
		for item in phone_items:
			var rect: Rect2 = item["rect"]
			assert_gte(rect.position.x, 0.0, "a war row starts left of the phone at %s" % str(vp))
			assert_lte(rect.end.x, vp.x, "a war row runs past the phone at %s" % str(vp))
		var phone_body := LeagueBody.new()
		phone_body.set_sheet(phone_items, vp, true, 0.0)
		if vp.x <= 360.0:
			assert_gt(phone_body.max_scroll(), 0.0,
				"a six-bid war does not scroll on a 360x640 phone at %s" % str(vp))
		assert_eq(phone_body.max_hscroll(), 0.0,
			"a six-bid war scrolls sideways at %s" % str(vp))
		phone_body.free()


func test_the_deal_sheet_cards_share_the_card_height() -> void:
	var cases := [
		{"vp": Vector2(1600, 900), "touch": false},
		{"vp": Vector2(360, 640), "touch": true},
	]
	for entry in cases:
		var vp: Vector2 = entry["vp"]
		var touch := bool(entry["touch"])
		var tag := "at %s" % str(vp)
		var route: Dictionary = {}
		var pkg: Dictionary = {}
		for item in LeagueDealSheet.new().layout(vp, _deal_card_probe(touch)):
			if str(item["kind"]) == "outcome":
				route = item
			if str(item["kind"]) == "package":
				pkg = item
		assert_false(route.is_empty(), "the deal lost its route card at %s" % tag)
		assert_false(pkg.is_empty(), "the deal lost its package card at %s" % tag)
		var want: float = MarketBoardLayout.deal_card_height(touch)
		var route_rect: Rect2 = route["rect"]
		var pkg_rect: Rect2 = pkg["rect"]
		assert_almost_eq(route_rect.size.y, want, 0.01,
			"the route card left the shared deal height at %s" % tag)
		assert_almost_eq(pkg_rect.size.y, want, 0.01,
			"the package card left the shared deal height at %s" % tag)
		assert_gte(route_rect.size.y, MarketBoardLayout.package_height() - 0.01,
			"the deal cards fell under the package stack at %s" % tag)
		var inner: Rect2 = route["route_rect"]
		var route_h: float = MarketBoardLayout.outcome_route_h(touch)
		var pad: float = MarketBoardLayout.PAD_X
		assert_almost_eq(inner.size.y, route_h, 0.01,
			"the route band left its shared height at %s" % tag)
		assert_almost_eq(inner.position.y,
			route_rect.position.y + (route_rect.size.y - route_h) * 0.5, 0.01,
			"the route band is not centred in its card at %s" % tag)
		assert_almost_eq(inner.position.x, route_rect.position.x + pad, 0.01,
			"the route band left the card left padding at %s" % tag)
		assert_almost_eq(inner.size.x, route_rect.size.x - pad * 2.0, 0.01,
			"the route band left the card right padding at %s" % tag)
		if _two_pane(vp):
			assert_almost_eq(route_rect.position.y, pkg_rect.position.y, 0.01,
				"the wide deal cards do not sit side by side at %s" % tag)
		else:
			assert_gt(pkg_rect.position.y, route_rect.end.y,
				"the phone package is not below the route at %s" % tag)


func _bid_card(lead: bool, selected: bool, pickable: bool) -> Dictionary:
	var host := Control.new()
	add_child(host)
	var card: Dictionary = MarketBoardChrome.make_card(host, 0)
	MarketBoardChrome.card_at(card, Rect2(0.0, 0.0, 300.0, 56.0), {
		"name": "Chelsea", "value": "€62M", "note": "HIGHEST" if lead else "",
		"lead": lead, "selected": selected, "pickable": pickable, "live": true})
	var panel: Panel = card["panel"]
	var box := panel.get_theme_stylebox("panel") as StyleBoxFlat
	var mark: Panel = card["mark"]
	var mark_box := mark.get_theme_stylebox("panel") as StyleBoxFlat
	return {"host": host, "fill": box.bg_color, "width": box.border_width_left,
		"mark_visible": mark.visible,
		"mark_fill": mark_box.bg_color.a if mark_box != null else -1.0}


func test_selected_and_highest_bids_can_be_told_apart_in_every_combination() -> void:
	var keys := {}
	for lead in [false, true]:
		for selected in [false, true]:
			var out := _bid_card(lead, selected, true)
			(out["host"] as Node).queue_free()
			assert_true(bool(out["mark_visible"]), "an actionable bid showed no round mark")
			assert_eq(float(out["mark_fill"]) > 0.5, selected,
				"the round mark did not follow the selection")
			if lead:
				assert_ne(out["fill"], UiTheme.color(&"panel_light"),
					"the highest bid lost its own fill")
			var key := "%s|%s|%s" % [str(out["fill"]), str(out["width"]),
				str(float(out["mark_fill"]) > 0.5)]
			keys[key] = true
	assert_eq(keys.size(), 4, "two bid combinations look the same")
	var locked := _bid_card(false, false, false)
	assert_false(bool(locked["mark_visible"]),
		"a bid showed a round mark when the player cannot act")
	var row := SheetRow.new()
	MarketBoardRows.paint(row, Rect2(0.0, 0.0, 300.0, 34.0), "bid", {
		"row": {"buyer_name": "Chelsea", "fee": 62000000, "state": "active"},
		"lead": true, "selected": true, "pickable": true})
	var mark := row.get_node_or_null("Mark") as Panel
	assert_not_null(mark, "a selectable bid row showed no round mark")
	assert_true(mark.visible, "the selectable bid row hid its mark")
	var rbox := mark.get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(rbox.bg_color.a > 0.5, "the selected bid row mark did not fill")
	row.queue_free()


func _press_hits(items: Array, vp: Vector2, points: Array) -> Array:
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true, 0.0)
	var out: Array = []
	var top := LeagueBody.TOP
	for raw in points:
		var at: Vector2 = raw
		var scroll := 0.0
		if at.y < top + 8.0 or at.y > top + body.size.y - 8.0:
			scroll = clampf(at.y - top - body.size.y * 0.5, 0.0, body.max_scroll())
		body.scroll_to(scroll)
		out.append(body.hit(Vector2(at.x, at.y - scroll)))
	body.free()
	return out


func _press_points(rect: Rect2) -> Array:
	var out: Array = []
	for fx in [0.05, 0.25, 0.5, 0.75, 0.95]:
		for fy in [0.1, 0.5, 0.9]:
			out.append(Vector2(rect.position.x + rect.size.x * float(fx),
				rect.position.y + rect.size.y * float(fy)))
	return out


func _assert_press_separation(items: Array, tag: String) -> void:
	var selects: Array = []
	var areas: Array = []
	for item in items:
		var id := str((item as Dictionary).get("id", ""))
		if id.begins_with("war:pick:") or id.begins_with("loan:pick:") \
				or id.begins_with("deal:"):
			selects.append(item)
		if id.begins_with("club:"):
			areas.append(item)
	for a in selects:
		var ar: Rect2 = (a as Dictionary)["rect"]
		for b in areas:
			if a == b:
				continue
			var br: Rect2 = (b as Dictionary)["rect"]
			assert_false(ar.intersects(br), "a select area overlaps a club area %s" % tag)


func _assert_club_buttons(items: Array, vp: Vector2, touch: bool, tag: String) -> int:
	var selects: Array = []
	for item in items:
		var kind := str((item as Dictionary).get("kind", ""))
		var id := str((item as Dictionary).get("id", ""))
		if kind == "bubble" or kind == "bid" or kind == "loan" or id.begins_with("deal:"):
			selects.append(item)
	var count := 0
	for item in items:
		if str(item.get("kind", "")) != "button" \
				or str(item.get("label", "")) != MarketCardSplit.CLUB_LABEL:
			continue
		count += 1
		var rect: Rect2 = (item as Dictionary)["rect"]
		assert_gte(rect.size.x, 44.0, "a CLUB button is narrower than 44 %s" % tag)
		assert_gte(rect.position.x, 0.0, "a CLUB button starts off screen %s" % tag)
		assert_lte(rect.end.x, vp.x, "a CLUB button runs off screen %s" % tag)
		if touch:
			assert_gte(rect.size.y, 44.0, "a touch CLUB button is under 44 tall %s" % tag)
		assert_true(ChromeRhythm.holds(MarketCardSplit.CLUB_LABEL, UiTheme.bold(),
			MarketCardSplit.CLUB_SIZE, rect.size.x - ChromeRhythm.INSET_X * 2.0),
			"a CLUB button clips its label %s" % tag)
		var mate: Dictionary = {}
		for item_sel in selects:
			var sr: Rect2 = (item_sel as Dictionary)["rect"]
			if is_equal_approx(sr.position.y, rect.position.y) and sr.end.x <= rect.position.x:
				mate = item_sel
		assert_false(mate.is_empty(), "a CLUB button sits on no selectable card %s" % tag)
		if not mate.is_empty():
			var mr: Rect2 = mate["rect"]
			assert_almost_eq(rect.position.x - mr.end.x, 4.0, 0.01,
				"the gap beside a card or row is not 4 %s" % tag)
			assert_almost_eq(rect.size.y, mr.size.y, 0.01,
				"a CLUB button does not match its row height %s" % tag)
		var got := _press_hits(items, vp, [rect.get_center()])
		assert_eq(str(got[0]), str(item["id"]),
			"the CLUB centre did not open its club %s" % tag)
	return count


func _rich_war_view(touch: bool) -> Dictionary:
	var bids: Array = []
	for i in range(6):
		var live := i < 4
		var state := MarketWars.ACTIVE if live else MarketWars.LOST
		if i == 4:
			state = MarketWars.WITHDRAWN
		bids.append({"id": "bid:%d" % i, "state": state, "buyer_name": "Buyer %d" % i,
			"buyer_id": "ENG-C%d" % i, "buyer_country": "ENG",
			"fee": 9_000_000 - i * 500_000, "score": 0.9 - float(i) * 0.1,
			"lead": i == 0, "live": live, "weight": 1.0 - float(i) * 0.14})
	return {"empty": false, "war_id": "war:press:1", "date": DATE, "state": MarketWars.OPEN,
		"layout": "open", "player_id": "probe-player", "player_name": "Probe",
		"closes_on": "2026-08-31", "opens_on": DATE, "can_act": true, "touch": touch,
		"bids": bids, "top": bids.slice(0, 3), "rest": bids.slice(3), "total": 4,
		"ask": 8_000_000, "seller_id": "ENG-LIV1", "seller_name": "Liverpool",
		"seller_country": "ENG", "timeline": [{"date": DATE, "kind": "open", "detail": ""}],
		"more": true, "pick": ""}


func _hub_loan_view(touch: bool) -> Dictionary:
	return {"date": DATE, "touch": touch, "windows": [], "any_open": true,
		"wars": [], "recent_wars": [], "news": [], "free_agents": [], "movers": [],
		"loans": [
			{"id": "L1", "player_id": "P-1", "player_name": "Ada Striker",
				"loanee_name": "Everton", "loanee_club_id": "ENG-EVE1",
				"loanee_country": "ENG", "end_date": "2027-06-30", "exercise_deal": ""},
			{"id": "L2", "player_id": "P-2", "player_name": "Bo Finisher",
				"loanee_name": "Leeds", "loanee_club_id": "ENG-LEE1",
				"loanee_country": "ENG", "end_date": "2027-06-30",
				"exercise_deal": "deal:c2"},
		], "loan_pick": ""}


func test_a_live_bid_card_and_row_select_everywhere_and_club_opens_beside_them() -> void:
	for vp in [Vector2(1600, 900), Vector2(1000, 700), Vector2(999, 700),
			Vector2(913, 411), Vector2(411, 914), Vector2(360, 640)]:
		for touch in [false, true]:
			var tag := "at %s touch %s" % [str(vp), str(touch)]
			var items: Array = LeagueWarSheet.new().layout(vp, _rich_war_view(touch))
			var selects: Array = []
			for item in items:
				var id := str((item as Dictionary).get("id", ""))
				if id.begins_with("war:pick:"):
					selects.append(item)
			assert_eq(selects.size(), 4, "the war sheet lost a live pick door %s" % tag)
			for item in selects:
				var rect: Rect2 = (item as Dictionary)["rect"]
				var id := str(item["id"])
				for got in _press_hits(items, vp, _press_points(rect)):
					assert_eq(str(got), id,
						"a press on the card or row missed its select door %s" % tag)
			assert_eq(_assert_club_buttons(items, vp, touch, tag), 6,
				"every bid card and row needs a CLUB button %s" % tag)
			_assert_press_separation(items, tag)


func test_a_card_with_an_unknown_club_takes_the_whole_lane() -> void:
	for touch in [false, true]:
		for vp in [Vector2(1600, 900), Vector2(360, 640)]:
			var tag := "at %s touch %s" % [str(vp), str(touch)]
			var view := _rich_war_view(touch)
			for bid in view["bids"]:
				(bid as Dictionary)["buyer_id"] = ""
			var items: Array = LeagueWarSheet.new().layout(vp, view)
			var lane_x: float = 24.0
			if _two_pane(vp):
				lane_x = _bid_lane_x(vp)
			for item in items:
				assert_false(str(item.get("label", "")) == MarketCardSplit.CLUB_LABEL,
					"an unknown club grew a CLUB button %s" % tag)
				if str(item.get("kind", "")) != "bubble":
					continue
				var rect: Rect2 = (item as Dictionary)["rect"]
				assert_almost_eq(rect.position.x, lane_x, 0.01,
					"a card with no club left the lane %s" % tag)
				if not _two_pane(vp):
					assert_almost_eq(rect.size.x, vp.x - 48.0, 0.01,
						"a card with no club did not take the full lane %s" % tag)


func test_a_loan_row_selects_across_its_face_and_club_opens_beside_it() -> void:
	for vp in [Vector2(1600, 900), Vector2(1000, 700), Vector2(999, 700),
			Vector2(913, 411), Vector2(411, 914), Vector2(360, 640)]:
		for touch in [false, true]:
			var tag := "at %s touch %s" % [str(vp), str(touch)]
			var items: Array = LeagueTransferSheet.new().layout(vp, _hub_loan_view(touch))
			var active: Dictionary = {}
			var converted: Dictionary = {}
			var club_ids: Array = []
			for item in items:
				var id := str((item as Dictionary).get("id", ""))
				if id == "loan:pick:L1":
					active = item
				elif id == "deal:deal:c2":
					converted = item
				elif id == "loan:pick:L2":
					assert_true(false, "a converted loan still offers a select door %s" % tag)
				if str(item.get("kind", "")) == "button" \
						and str(item.get("label", "")) == MarketCardSplit.CLUB_LABEL:
					club_ids.append(id)
			assert_false(active.is_empty(), "the active loan row lost its select door %s" % tag)
			assert_false(converted.is_empty(),
				"the converted loan row does not open its deal %s" % tag)
			assert_true(club_ids.has("club:ENG-EVE1") and club_ids.has("club:ENG-LEE1"),
				"a loan row lost its CLUB button %s" % tag)
			for pair in [[active, "loan:pick:L1"], [converted, "deal:deal:c2"]]:
				var rect: Rect2 = (pair[0] as Dictionary)["rect"]
				for got in _press_hits(items, vp, _press_points(rect)):
					assert_eq(str(got), str(pair[1]),
						"a press on the loan row missed its whole-row door %s" % tag)
			assert_eq(_assert_club_buttons(items, vp, touch, tag), 2,
				"each loan row needs a CLUB button %s" % tag)
			_assert_press_separation(items, tag)


func test_a_loan_row_with_an_unknown_club_takes_the_whole_lane() -> void:
	var view := _hub_loan_view(true)
	(view["loans"] as Array)[0]["loanee_club_id"] = ""
	var items: Array = LeagueTransferSheet.new().layout(Vector2(360, 640), view)
	var row: Dictionary = {}
	var has_club := false
	for item in items:
		var id := str((item as Dictionary).get("id", ""))
		if id == "loan:pick:L1":
			row = item
		if id == "club:ENG-EVE1":
			has_club = true
	assert_false(row.is_empty(), "the loan row lost its select door")
	assert_false(has_club, "an unknown borrowing club grew a CLUB button")
	assert_almost_eq((row["rect"] as Rect2).size.x, 360.0 - 48.0, 0.01,
		"a loan row with no club did not take the full lane")


func test_a_long_loan_row_keeps_text_clear_of_ends_at_360() -> void:
	for touch in [false, true]:
		var view := _hub_loan_view(touch)
		var loan: Dictionary = (view["loans"] as Array)[0]
		loan["player_name"] = "A Very Long Player Name That Keeps Going ".repeat(6)
		loan["loanee_name"] = "A Very Long Borrowing Club Name ".repeat(6)
		var items: Array = LeagueTransferSheet.new().layout(Vector2(360, 640), view)
		var row_item: Dictionary = {}
		for item in items:
			if str(item.get("id", "")) == "loan:pick:L1":
				row_item = item
		assert_false(row_item.is_empty(), "the 360 hub lost its loan row")
		var rect: Rect2 = row_item["rect"]
		var row := SheetRow.new()
		add_child(row)
		MarketBoardRows.paint(row, rect, "loan", row_item)
		var left := row.get_node("Left") as Label
		var right := row.get_node("Right") as Label
		assert_true(left.text.ends_with(ChromeRhythm.ELLIPSIS),
			"the long loan text did not ellipsize at 360")
		var left_end: float = left.position.x + ChromeRhythm.width(UiTheme.bold(),
			left.text, 11)
		var right_w: float = ChromeRhythm.width(UiTheme.medium(), right.text, 9)
		assert_lte(left_end, right.position.x - ChromeRhythm.CLEAR + 0.01,
			"the loan text runs into ENDS <date> at 360")
		assert_almost_eq(right.position.x + right_w, rect.size.x - ChromeRhythm.INSET_X,
			0.01, "ENDS <date> is not at the normal right inset")
		row.queue_free()


func test_selected_bid_cards_and_rows_show_a_two_unit_ring() -> void:
	var focus := Control.new()
	focus.theme = UiTheme.theme()
	add_child(focus)
	var box := Rect2(24.0, 90.0, 380.0, 74.0)
	var leader := MarketBoardChrome.make_card(focus, 0)
	MarketBoardChrome.card_at(leader, box, {"name": "Leader", "value": "£10M",
		"note": "LEAD", "lead": true, "selected": false, "live": true})
	var plain := (leader["panel"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(plain.border_width_left, 1, "the unselected leader lost its one-unit edge")
	assert_eq(plain.border_color, UiTheme.color(&"gold"), "the leader edge is not gold")
	var chosen := MarketBoardChrome.make_card(focus, 1)
	MarketBoardChrome.card_at(chosen, box, {"name": "Leader", "value": "£10M",
		"note": "LEAD · SELECTED", "lead": true, "selected": true, "live": true})
	var ring := (chosen["panel"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ring.border_width_left, 2, "a selected leader did not get the two-unit ring")
	assert_eq(ring.border_color, UiTheme.color(&"gold"), "the selected ring is not gold")
	assert_ne(ring.border_width_left, plain.border_width_left,
		"a selected leader looks the same as an unselected one")
	var other := MarketBoardChrome.make_card(focus, 2)
	MarketBoardChrome.card_at(other, box, {"name": "Other", "value": "£9M",
		"note": "SELECTED", "lead": false, "selected": true, "live": true})
	var other_box := (other["panel"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(other_box.border_width_left, 2, "a selected bid card lost its two-unit ring")
	var dead := MarketBoardChrome.make_card(focus, 3)
	MarketBoardChrome.card_at(dead, box, {"name": "Gone", "value": "£9M",
		"note": "WITHDRAWN", "lead": false, "selected": true, "live": false})
	var dead_box := (dead["panel"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(dead_box.border_width_left, 0, "a dead bid card still paints a ring")
	focus.queue_free()
	var row_bid := SheetRow.new()
	add_child(row_bid)
	MarketBoardRows.paint(row_bid, Rect2(0, 0, 300, 34), "bid",
		{"row": {"buyer_name": "A", "fee": 1_000_000, "state": MarketWars.ACTIVE},
			"selected": true, "live": true})
	var bid_box := row_bid.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(bid_box.border_width_left, 2, "a selected bid row lost its two-unit ring")
	assert_eq(bid_box.bg_color, UiTheme.color(&"gold").darkened(0.74),
		"a selected bid row lost the gold-tinted fill")
	row_bid.queue_free()
	var row_loan := SheetRow.new()
	add_child(row_loan)
	MarketBoardRows.paint(row_loan, Rect2(0, 0, 300, 34), "loan",
		{"row": {"player_name": "P", "loanee_name": "C", "end_date": "2027-06-30"},
			"selected": true})
	var loan_box := row_loan.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(loan_box.border_width_left, 2, "a selected loan row lost its two-unit ring")
	assert_eq(loan_box.bg_color, UiTheme.color(&"gold").darkened(0.74),
		"a selected loan row lost the gold-tinted fill")
	row_loan.queue_free()
	var row_dead := SheetRow.new()
	add_child(row_dead)
	MarketBoardRows.paint(row_dead, Rect2(0, 0, 300, 34), "bid",
		{"row": {"buyer_name": "A", "fee": 1_000_000, "state": MarketWars.WITHDRAWN},
			"selected": true, "live": false})
	var dead_row := row_dead.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(dead_row.border_width_left, 1, "a dead bid row still paints a selected ring")
	var dead_left := row_dead.get_node("Left") as Label
	assert_true(dead_left.text.contains("WITHDRAWN"), "a dead bid row lost its state")
	assert_eq(dead_left.get_theme_color("font_color"), UiTheme.color(&"dim"),
		"a dead bid row did not stay dim")
	row_dead.queue_free()


func test_only_a_live_bid_can_be_selected_or_forced() -> void:
	for state in [MarketWars.WITHDRAWN, MarketWars.LOST, MarketWars.WON]:
		var probe := _rich_war_view(false)
		var top: Array = probe["top"]
		(top[1] as Dictionary)["state"] = state
		(top[1] as Dictionary)["live"] = false
		probe["pick"] = "bid:1"
		var dead: Dictionary = {}
		var force: Dictionary = {}
		for item in LeagueWarSheet.new().layout(Vector2(1600, 900), probe):
			var id := str((item as Dictionary).get("id", ""))
			var row: Dictionary = (item as Dictionary).get("row", {})
			if str(row.get("id", "")) == "bid:1":
				dead = item
			if id == MarketMenu.ACT + "forcewar":
				force = item
		assert_false(dead.is_empty(), "the %s bid lost its card" % state)
		assert_eq(str(dead.get("id", "")), "", "a %s bid still has a select door" % state)
		assert_false(bool(dead.get("selected", true)), "a %s bid reads selected" % state)
		assert_true(str(dead.get("note", "")).contains(state.to_upper()),
			"a %s bid lost its state" % state)
		assert_true(bool(force.get("disabled", false)),
			"FORCE WINNER stayed live while the pick was a %s bid" % state)


func test_a_pick_that_stops_being_live_turns_force_off() -> void:
	var season := _open()
	MarketSandbox.fund_wage_room()
	var probe := _open_probe_war(season)
	var war_id := str(probe.get("war", ""))
	var buyer := str(probe.get("buyer", ""))
	var seller := str(probe.get("seller", ""))
	var player := str(probe.get("player", ""))
	assert_ne(war_id, "", "the probe war did not open")
	assert_ne(_join_probe_bid(war_id, player, [buyer, seller]), "",
		"no second bidder joined the probe war")
	var bid_id := str(MarketWarRecords.active_bid(war_id, buyer).get("id", ""))
	assert_ne(bid_id, "", "the probe war has no live bid for its opener")
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_WAR
	fake.war_id = war_id
	LeagueMarketDoors.press(fake, "war:pick:" + bid_id)
	assert_eq(str(fake.state.war_pick), bid_id, "a live bid did not pick")
	var before := LeagueView.build(fake)
	assert_eq(str(before.get("pick", "")), bid_id, "the live pick was lost from the view")
	var withdrawn := MarketWars.withdraw(war_id, buyer, DATE)
	assert_eq(str(withdrawn.get("state", "")), MarketWars.OPEN,
		"the other bidder should keep the war open")
	var after := LeagueView.build(fake)
	assert_eq(str(after.get("pick", "")), "",
		"a pick that stopped being live still counts as selected")
	assert_true(LeagueMarketDoors.ask_copy(fake, "forcewar").is_empty(),
		"FORCE WINNER still offers a confirm for a bid that stopped being live")
	LeagueMarketDoors.ask(fake, "forcewar")
	assert_false(fake.market_confirm.is_open(),
		"FORCE WINNER opened a confirm for a bid that stopped being live")
	var force: Dictionary = {}
	for item in LeagueWarSheet.new().layout(Vector2(1600, 900), after):
		if str(item.get("id", "")) == MarketMenu.ACT + "forcewar":
			force = item
	assert_true(bool(force.get("disabled", false)),
		"FORCE WINNER stayed live after the pick stopped being live")
	fake.state.war_pick = ""
	LeagueMarketDoors.press(fake, "war:pick:" + bid_id)
	assert_eq(str(fake.state.war_pick), "", "a withdrawn bid was selected again")



func _deal_live_probe(touch: bool = false, state: String = MarketDealRecords.PROPOSED) -> Dictionary:
	var view := _deal_card_probe(touch)
	view["state"] = state
	view["can_act"] = true
	view["window"] = {"open": true}
	view["checks"] = [
		{"name": "club", "ok": true, "code": "ok", "detail": "sealed", "warning": false},
		{"name": "list", "ok": false, "code": "list_full", "detail": "", "warning": false},
	]
	return view


func _deal_verb_states(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		var id := str((item as Dictionary).get("id", ""))
		if id.begins_with(MarketMenu.ACT):
			out[id.substr(MarketMenu.ACT.length())] = not bool(
				(item as Dictionary).get("disabled", false))
	return out


func _deal_strip_line(items: Array) -> String:
	for item in items:
		if str((item as Dictionary).get("kind", "")) != "note":
			continue
		var label := str((item as Dictionary).get("label", ""))
		if label in ["STEP IN ON THIS DEAL", "REWRITE TERMS TO RE-OPEN THIS DEAL",
				"WINDOW SHUT · TERMS CANNOT CHANGE", "LOAN BACK NEEDS A PERMANENT SALE"]:
			return label
	return ""


func test_the_deal_inspector_inline_strip_layout_and_visibility() -> void:
	for entry in [[Vector2(1600, 900), false], [Vector2(411, 914), true],
			[Vector2(360, 640), true]]:
		var vp: Vector2 = entry[0]
		var touch := bool(entry[1])
		var tag := "at %s" % str(vp)
		var items: Array = LeagueDealSheet.new().layout(vp, _deal_live_probe(touch))
		var strip: Array = []
		var line: Dictionary = {}
		var route: Dictionary = {}
		var package: Dictionary = {}
		var compliance: Dictionary = {}
		for item in items:
			var id := str(item.get("id", ""))
			if id.begins_with(MarketMenu.ACT):
				strip.append(item)
			if str(item.get("kind", "")) == "note" \
					and str(item.get("label", "")) == "STEP IN ON THIS DEAL":
				line = item
			if str(item.get("kind", "")) == "outcome":
				route = item
			if str(item.get("kind", "")) == "package":
				package = item
			if str(item.get("kind", "")) == "caption" and str(item.get("label", "")) == "COMPLIANCE":
				compliance = item
		assert_eq(strip.size(), 4, "the deal strip lost a verb %s" % tag)
		var want := ["force", "forceback", "block", "rewrite"]
		var want_labels := ["FORCE THE DEAL", "FORCE BUY + LOAN BACK", "BLOCK THE DEAL",
			"REWRITE TERMS"]
		for index in range(want.size()):
			var verb: String = want[index]
			var found: Dictionary = strip[index]
			assert_eq(str(found.get("id", "")), MarketMenu.ACT + verb,
				"the deal strip order or verb changed %s" % tag)
			assert_eq(str(found.get("label", "")), want_labels[index],
				"the deal strip label changed %s" % tag)
		for verb in want:
			var found: Dictionary = {}
			for item in strip:
				var row: Dictionary = item
				if str(row.get("id", "")) == MarketMenu.ACT + verb:
					found = row
			assert_false(found.is_empty(), "the deal strip lost %s %s" % [verb, tag])
			assert_false(bool(found.get("disabled", true)),
				"%s is disabled while the deal can be acted on %s" % [verb, tag])
			if verb == "force":
				assert_true(bool(found.get("primary", false)), "FORCE THE DEAL is not gold %s" % tag)
		var card_end := maxf((route.get("rect", Rect2()) as Rect2).end.y,
			(package.get("rect", Rect2()) as Rect2).end.y)
		assert_false(line.is_empty(), "the deal lost its strip text line %s" % tag)
		assert_almost_eq((line["rect"] as Rect2).position.y, card_end + ChromeRhythm.CLEAR,
			0.01, "the text line does not sit 8 under the deal cards %s" % tag)
		var first: Rect2 = strip[0]["rect"]
		assert_almost_eq(first.position.y, (line["rect"] as Rect2).end.y + MarketMenu.LINE_AFTER,
			0.01, "the buttons do not sit under the text line %s" % tag)
		var strip_end := 0.0
		var row_ys := {}
		for item in strip:
			var rect: Rect2 = (item as Dictionary)["rect"]
			strip_end = maxf(strip_end, rect.end.y)
			assert_gte(rect.position.x, 24.0 - 0.01, "the strip starts left of the margin %s" % tag)
			assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "the strip runs past the margin %s" % tag)
			assert_gte(rect.size.y, 44.0, "a strip button is too short %s" % tag)
			row_ys[rect.position.y] = int(row_ys.get(rect.position.y, 0)) + 1
		assert_false(compliance.is_empty(), "the deal lost its COMPLIANCE caption %s" % tag)
		assert_almost_eq((compliance["rect"] as Rect2).position.y,
			strip_end + ChromeRhythm.CLEAR, 0.01,
			"the strip does not clear COMPLIANCE by 8 %s" % tag)
		if _two_pane(vp):
			assert_eq(row_ys.size(), 1, "the wide strip did not keep four columns %s" % tag)
			assert_eq(int(row_ys.values()[0]), 4, "the wide strip lost a column %s" % tag)
		else:
			var cols: int = MarketMenu.columns(LeagueDealSheet.new()._verbs(_deal_live_probe(touch)),
				vp.x - 48.0, 4)
			assert_eq(row_ys.size(), ceili(4.0 / float(cols)),
				"the phone strip wrapped on the wrong column count %s" % tag)
			if cols == 2:
				assert_eq(int(row_ys.values()[0]), 2, "the phone strip lost a column %s" % tag)


func test_the_deal_strip_jumps_from_four_columns_to_two() -> void:
	var verbs: Array = LeagueDealSheet.new()._verbs(_deal_live_probe(false))
	var w: float = MarketMenu.strip_width(verbs)
	var three_w: float = 3.0 * w + 2.0 * MarketMenu.GAP + 1.0
	assert_eq(MarketMenu.columns(verbs, three_w, 4), 2,
		"the deal strip fell back to three columns")
	assert_eq(MarketMenu.columns(verbs, 4.0 * w + 3.0 * MarketMenu.GAP + 1.0, 4), 4,
		"the deal strip lost its four-column row")
	assert_eq(MarketMenu.columns(verbs, 2.0 * w + MarketMenu.GAP + 1.0, 4), 2,
		"the deal strip did not keep two columns")
	assert_eq(MarketMenu.columns(verbs, w - 1.0, 4), 1,
		"a narrow deal strip did not drop to one column")
	var items: Array = []
	MarketMenu.place(items, 0.0, 0.0, three_w, false, verbs, 4)
	var rows := {}
	for item in items:
		var y: float = (item["rect"] as Rect2).position.y
		rows[y] = int(rows.get(y, 0)) + 1
	assert_eq(rows.size(), 2, "a three-column width did not wrap the deal strip to two rows")
	for count in rows.values():
		assert_eq(int(count), 2, "a three-column width left a 3 + 1 row split")


func test_the_deal_inspector_verbs_follow_the_state_matrix() -> void:
	var vp := Vector2(1600, 900)
	for state in [MarketDealRecords.PROPOSED, MarketDealRecords.NEGOTIATING,
			MarketDealRecords.AGREED]:
		var open_view := _deal_live_probe(false, str(state))
		var open_items: Array = LeagueDealSheet.new().layout(vp, open_view)
		assert_eq(_deal_verb_states(open_items),
			{"force": true, "forceback": true, "block": true, "rewrite": true},
			"a %s deal lost a verb" % str(state))
		assert_eq(_deal_strip_line(open_items), "STEP IN ON THIS DEAL",
			"a %s deal lost its prompt" % str(state))
		var loan_view := _deal_live_probe(false, str(state))
		loan_view["kind"] = MarketDeals.LOAN
		var loan_items: Array = LeagueDealSheet.new().layout(vp, loan_view)
		assert_eq(_deal_verb_states(loan_items),
			{"force": true, "forceback": false, "block": true, "rewrite": true},
			"a loan deal kept FORCE BUY + LOAN BACK")
		assert_eq(_deal_strip_line(loan_items), "LOAN BACK NEEDS A PERMANENT SALE",
			"a loan deal lost its loan-back note")
	for state in [MarketDealRecords.FAILED, MarketDealRecords.WITHDRAWN]:
		var stopped := _deal_live_probe(false, str(state))
		var stopped_items: Array = LeagueDealSheet.new().layout(vp, stopped)
		assert_eq(_deal_verb_states(stopped_items),
			{"force": false, "forceback": false, "block": true, "rewrite": true},
			"a %s deal enabled the wrong verbs" % str(state))
		assert_eq(_deal_strip_line(stopped_items), "REWRITE TERMS TO RE-OPEN THIS DEAL",
			"a %s deal lost its rewrite note" % str(state))
	var blocked := _deal_live_probe(false, MarketDealRecords.BLOCKED)
	var blocked_items: Array = LeagueDealSheet.new().layout(vp, blocked)
	assert_eq(_deal_verb_states(blocked_items),
		{"force": false, "forceback": false, "block": false, "rewrite": true},
		"a blocked deal enabled the wrong verbs")
	assert_eq(_deal_strip_line(blocked_items), "REWRITE TERMS TO RE-OPEN THIS DEAL",
		"a blocked deal lost its rewrite note")
	var signed := _deal_live_probe(false, MarketDealRecords.SIGNED)
	var signed_items: Array = LeagueDealSheet.new().layout(vp, signed)
	assert_eq(_deal_verb_states(signed_items), {}, "a signed deal offered god buttons")
	assert_eq(_deal_strip_line(signed_items), "", "a signed deal showed a strip line")
	var clearance := _deal_live_probe(false, MarketDealRecords.CLEARANCE_PENDING)
	clearance["clears_on"] = "2026-08-25"
	var clearance_items: Array = LeagueDealSheet.new().layout(vp, clearance)
	assert_eq(_deal_verb_states(clearance_items),
		{"force": true, "forceback": true, "block": true, "rewrite": true},
		"an open-window clearance deal enabled the wrong verbs")
	assert_eq(_deal_strip_line(clearance_items), "STEP IN ON THIS DEAL",
		"an open-window clearance deal lost its prompt")
	var shut_clearance := _deal_live_probe(false, MarketDealRecords.CLEARANCE_PENDING)
	shut_clearance["window"] = {"open": false, "opens_on": "2027-01-01"}
	shut_clearance["free_agent"] = false
	var shut_items: Array = LeagueDealSheet.new().layout(vp, shut_clearance)
	assert_eq(_deal_verb_states(shut_items),
		{"force": true, "forceback": true, "block": true, "rewrite": false},
		"a shut-window clearance deal enabled the wrong verbs")
	assert_eq(_deal_strip_line(shut_items), "WINDOW SHUT · TERMS CANNOT CHANGE",
		"a shut-window clearance deal lost its note")
	var closed := _deal_live_probe(false, MarketDealRecords.PROPOSED)
	closed["window"] = {"open": false, "opens_on": "2027-01-01"}
	closed["free_agent"] = false
	var closed_items: Array = LeagueDealSheet.new().layout(vp, closed)
	assert_eq(_deal_verb_states(closed_items), {}, "a closed-window deal offered god buttons")
	var reason := ""
	for item in closed_items:
		if str((item as Dictionary).get("kind", "")) == "note":
			var label := str((item as Dictionary).get("label", ""))
			if label.contains("WINDOW IS CLOSED"):
				reason = label
	assert_true(reason.contains("WINDOW IS CLOSED"), "the closed-window deal lost its reason line")
	var free_view := _deal_live_probe(false, MarketDealRecords.PROPOSED)
	free_view["free_agent"] = true
	free_view["from_id"] = ""
	free_view["deal"] = {"from_club_id": "", "kind": MarketDeals.PERMANENT}
	free_view["window"] = {"open": false, "opens_on": "2027-01-01"}
	var free_items: Array = LeagueDealSheet.new().layout(vp, free_view)
	assert_eq(_deal_verb_states(free_items),
		{"force": true, "forceback": false, "block": true, "rewrite": true},
		"a free-agent deal lost its inline strip")
	assert_eq(_deal_strip_line(free_items), "LOAN BACK NEEDS A PERMANENT SALE",
		"a free-agent deal kept FORCE BUY + LOAN BACK")
	assert_false(bool(LeagueDealSheet.verb_enabled(closed, "block")),
		"a closed-window deal enabled BLOCK THE DEAL")
	assert_false(bool(LeagueDealSheet.verb_enabled(blocked, "force")),
		"a blocked deal enabled FORCE THE DEAL")
	assert_true(bool(LeagueDealSheet.verb_enabled(blocked, "rewrite")),
		"a blocked deal disabled REWRITE TERMS")
	assert_true(bool(LeagueDealSheet.verb_enabled(shut_clearance, "force")),
		"a shut-window clearance deal disabled FORCE THE DEAL")
	assert_true(bool(LeagueDealSheet.verb_enabled(shut_clearance, "block")),
		"a shut-window clearance deal disabled BLOCK THE DEAL")
	assert_false(bool(LeagueDealSheet.verb_enabled(shut_clearance, "rewrite")),
		"a shut-window clearance deal enabled REWRITE TERMS")
	var base_items: Array = LeagueDealSheet.new().layout(vp, _deal_live_probe(false))
	var toggled := _deal_live_probe(false)
	toggled["details"] = true
	toggled["trail"] = true
	var toggled_items: Array = LeagueDealSheet.new().layout(vp, toggled)
	for item in base_items:
		var id := str((item as Dictionary).get("id", ""))
		if not id.begins_with(MarketMenu.ACT):
			continue
		for other in toggled_items:
			if str((other as Dictionary).get("id", "")) != id:
				continue
			assert_eq((item as Dictionary)["rect"], (other as Dictionary)["rect"],
				"opening DETAILS or PAPER TRAIL moved %s" % id)
	for pair in [["war_closed", "THE NEGOTIATION HAS CLOSED"],
			["no_bid", "THAT BID IS NO LONGER LIVE"],
			["outbid", "THAT BID IS NO LONGER LIVE"],
			["recall_obligation", "HE CANNOT BE RECALLED"],
			["not_an_option", "NO OPTION TO BUY"],
			["loan_back", "THE LOAN BACK WAS REFUSED"],
			["registration", "HE CANNOT BE REGISTERED"],
			["something_new", "THE GAME REFUSED IT"]]:
		assert_eq(MarketDealCopy.refusal(str(pair[0])), str(pair[1]),
			"the refusal wording for %s is wrong" % str(pair[0]))


func _war_strip_line(items: Array) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "note" \
				and str((item as Dictionary).get("label", "")).begins_with("SELECT "):
			return item as Dictionary
	return {}


func test_the_war_strip_placement_hint_and_selection() -> void:
	var vp := Vector2(1600, 900)
	var view := _war_open_view(3)
	var items: Array = LeagueWarSheet.new().layout(vp, view)
	var strip: Array = []
	var seller: Dictionary = {}
	var bubbles: Array = []
	var hint: Dictionary = {}
	var timeline: Dictionary = {}
	for item in items:
		var id := str(item.get("id", ""))
		if id.begins_with(MarketMenu.ACT):
			strip.append(item)
		if str(item.get("kind", "")) == "seller":
			seller = item
		if str(item.get("kind", "")) == "bubble":
			bubbles.append(item)
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")) == "SELECT A LIVE BID TO FORCE A WINNER":
			hint = item
		if str(item.get("kind", "")) == "caption" and str(item.get("label", "")) == "TIMELINE":
			timeline = item
	assert_eq(strip.size(), 2, "the open war lost a verb")
	var region_end := (seller["rect"] as Rect2).end.y
	for bubble in bubbles:
		region_end = maxf(region_end, (bubble["rect"] as Rect2).end.y + 4.0)
	assert_false(hint.is_empty(), "the open war lost its selection hint")
	assert_eq(str(hint.get("label", "")), "SELECT A LIVE BID TO FORCE A WINNER",
		"the open war lost its selection prompt")
	assert_almost_eq((hint["rect"] as Rect2).position.y, region_end + ChromeRhythm.CLEAR, 0.01,
		"the war text line does not sit 8 under the top bids")
	var strip_top := 999999.0
	var strip_end := 0.0
	var strip_x := 999999.0
	for item in strip:
		var rect: Rect2 = (item as Dictionary)["rect"]
		strip_top = minf(strip_top, rect.position.y)
		strip_end = maxf(strip_end, rect.end.y)
		strip_x = minf(strip_x, rect.position.x)
		assert_gte(rect.size.y, 44.0, "a war strip button is too short")
		assert_false(bool(item.get("pinned", false)), "the war strip is pinned")
	assert_almost_eq(strip_x, (hint["rect"] as Rect2).position.x, 0.01,
		"the war strip does not line up with its text line")
	assert_almost_eq(strip_top, (hint["rect"] as Rect2).end.y + MarketMenu.LINE_AFTER, 0.01,
		"the buttons do not sit under the war text line")
	assert_almost_eq((timeline["rect"] as Rect2).position.y,
		maxf(region_end, strip_end) + 12.0, 0.01,
		"the timeline does not clear the bid region by 12")
	var selected := _war_open_view(3)
	selected["pick"] = "bid:0"
	var selected_items: Array = LeagueWarSheet.new().layout(vp, selected)
	var force_enabled := false
	var selected_line := ""
	var lead: Dictionary = {}
	for item in selected_items:
		var id := str(item.get("id", ""))
		if id == MarketMenu.ACT + "forcewar" and not bool(item.get("disabled", false)):
			force_enabled = true
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")).begins_with("SELECTED · "):
			selected_line = str(item.get("label", ""))
		if str(item.get("kind", "")) == "bubble" and bool(item.get("lead", false)):
			lead = item
	assert_true(force_enabled, "a selected bid did not enable FORCE WINNER")
	assert_eq(selected_line, "SELECTED · BUYER 0 · %s" % MarketCurrency.format(8_000_000),
		"the selected bid lost its selected line")
	assert_true(str(lead.get("note", "")).ends_with("SELECTED"),
		"the selected bid note lost SELECTED")
	for item in selected_items:
		if str(item.get("id", "")).begins_with(MarketMenu.ACT):
			for base in strip:
				if str((base as Dictionary).get("id", "")) == str(item.get("id", "")):
					assert_eq((item as Dictionary)["rect"], (base as Dictionary)["rect"],
						"selecting a bid moved a strip button")
	var folded := _war_open_view(6)
	folded["pick"] = "bid:5"
	var folded_line := ""
	for item in LeagueWarSheet.new().layout(vp, folded):
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")).begins_with("SELECTED · "):
			folded_line = str(item.get("label", ""))
	assert_eq(folded_line, "SELECTED · BUYER 5 · %s" % MarketCurrency.format(7_500_000),
		"a selected bid inside the folded list lost its selected line")
	var collapsed := _war_open_view(6)
	var expanded := _war_open_view(6)
	expanded["more"] = true
	var collapsed_items: Array = LeagueWarSheet.new().layout(vp, collapsed)
	var expanded_items: Array = LeagueWarSheet.new().layout(vp, expanded)
	for item in collapsed_items:
		var id := str((item as Dictionary).get("id", ""))
		if id.begins_with(MarketMenu.ACT):
			for other in expanded_items:
				if str((other as Dictionary).get("id", "")) != id:
					continue
				assert_eq((item as Dictionary)["rect"], (other as Dictionary)["rect"],
					"opening ALL BIDS moved the action buttons")
	var collapsed_line := _war_strip_line(collapsed_items)
	var expanded_line := _war_strip_line(expanded_items)
	if not collapsed_line.is_empty() and not expanded_line.is_empty():
		assert_eq(collapsed_line["rect"], expanded_line["rect"],
			"opening ALL BIDS moved the status line")
	var empty := _war_open_view(0)
	var empty_hint := ""
	var empty_force_disabled := false
	var empty_block_disabled := true
	for item in LeagueWarSheet.new().layout(vp, empty):
		if str(item.get("kind", "")) == "note":
			empty_hint = str(item.get("label", ""))
		if str(item.get("id", "")) == MarketMenu.ACT + "forcewar":
			empty_force_disabled = bool(item.get("disabled", false))
		if str(item.get("id", "")) == MarketMenu.ACT + "blockwar":
			empty_block_disabled = bool(item.get("disabled", false))
	assert_eq(empty_hint, "NO LIVE BIDS TO FORCE", "an empty war lost its no-bids line")
	assert_true(empty_force_disabled, "an empty war left FORCE WINNER live")
	assert_false(empty_block_disabled, "an empty war disabled BLOCK WINDOW")
	var idle := _war_open_view(3)
	idle["can_act"] = false
	var idle_buttons := 0
	var idle_lines := 0
	for item in LeagueWarSheet.new().layout(vp, idle):
		if str(item.get("id", "")).begins_with(MarketMenu.ACT):
			idle_buttons += 1
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")) in [
					"SELECT A LIVE BID TO FORCE A WINNER", "NO LIVE BIDS TO FORCE"]:
			idle_lines += 1
	assert_eq(idle_buttons, 0, "an open war that cannot be acted on offers god buttons")
	assert_eq(idle_lines, 0, "an open war that cannot be acted on shows the strip line")


func _hub_strip_view(loan: Dictionary, page: Dictionary = {}) -> Dictionary:
	return {
		"windows": [], "any_open": true, "wars": [], "recent_wars": [], "news": [],
		"free_agents": [], "movers": [], "networks_count": 0,
		"loans": [loan], "loans_page": page, "loan_pick": "", "touch": true, "date": DATE,
	}


func _hub_notes(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "note":
			out.append(str((item as Dictionary).get("label", "")))
	return out


func _hub_strip(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if str((item as Dictionary).get("id", "")).begins_with(MarketMenu.ACT):
			out.append(item)
	return out


func test_the_hub_strip_placement_hints_and_row_styles() -> void:
	var loan := {"id": "loan:probe", "player_id": "p1", "player_name": "Player",
		"loanee_name": "Arsenal", "loanee_club_id": "ENG-ARS1", "loanee_country": "ENG",
		"end_date": "2027-05-31", "exercise_deal": "", "can_recall": true,
		"can_exercise": false}
	var vp := Vector2(360, 640)
	var view := _hub_strip_view(loan, {"pages": 2, "page": 0, "key": "loans"})
	var items: Array = LeagueTransferSheet.new().layout(vp, view)
	var row: Dictionary = {}
	var news: Dictionary = {}
	var heading: Dictionary = {}
	for item in items:
		var id := str(item.get("id", ""))
		if id == "loan:pick:loan:probe":
			row = item
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")) == "SELECT A LOAN TO RECALL OR EXERCISE":
			heading = item
		if str(item.get("kind", "")) == "caption" and str(item.get("label", "")) == "NEWS":
			news = item
	assert_false(row.is_empty(), "the hub lost its loan row")
	assert_false(heading.is_empty(), "the hub lost its ON LOAN prompt line")
	assert_true((heading["rect"] as Rect2).position.y < (row["rect"] as Rect2).position.y,
		"the ON LOAN prompt does not sit under the heading")
	assert_eq(_hub_strip(items).size(), 0, "the hub showed a strip with no loan picked")
	view["loan_pick"] = "loan:probe"
	var selected_items: Array = LeagueTransferSheet.new().layout(vp, view)
	var strip: Array = _hub_strip(selected_items)
	assert_eq(strip.size(), 2, "the hub strip lost a verb")
	var line: Dictionary = {}
	for item in selected_items:
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")) == "RECALL ONLY · NO OPTION TO BUY":
			line = item
		if str(item.get("kind", "")) == "caption" and str(item.get("label", "")) == "NEWS":
			news = item
	assert_false(line.is_empty(), "a plain loan lost its selection line")
	assert_almost_eq((line["rect"] as Rect2).position.y,
		(row["rect"] as Rect2).end.y + ChromeRhythm.CLEAR, 0.01,
		"the hub strip line does not sit 8 under the chosen row")
	var strip_top := 999999.0
	var strip_end := 0.0
	for item in strip:
		var rect: Rect2 = (item as Dictionary)["rect"]
		strip_top = minf(strip_top, rect.position.y)
		strip_end = maxf(strip_end, rect.end.y)
		assert_gte(rect.size.y, 44.0, "a touch hub button is short")
		assert_false(bool(item.get("pinned", false)), "the hub strip is pinned")
	assert_almost_eq(strip_top, (line["rect"] as Rect2).end.y + MarketMenu.LINE_AFTER, 0.01,
		"the hub buttons do not sit under their text line")
	assert_false(bool(strip[0].get("disabled", true)), "a plain loan disabled RECALL LOAN")
	assert_true(bool(strip[1].get("disabled", false)), "a plain loan left EXERCISE live")
	assert_false(news.is_empty(), "the hub lost its NEWS caption")
	assert_gte((news["rect"] as Rect2).position.y, strip_end + ChromeRhythm.CLEAR - 0.01,
		"the NEWS section overlaps the strip")
	var selected_row: Dictionary = {}
	for item in selected_items:
		if str(item.get("id", "")) == "loan:pick:loan:probe":
			selected_row = item
			assert_true(bool(item.get("selected", false)), "the picked loan row is not selected")
	var above := {"id": "L0", "player_id": "p0", "player_name": "First",
		"loanee_name": "Chelsea", "loanee_club_id": "ENG-CHE1", "loanee_country": "ENG",
		"end_date": "2027-05-31", "exercise_deal": "", "can_recall": true,
		"can_exercise": false}
	var two := _hub_strip_view(above)
	two["loans"].append(loan)
	var two_idle: Array = LeagueTransferSheet.new().layout(vp, two)
	two["loan_pick"] = "loan:probe"
	var two_picked: Array = LeagueTransferSheet.new().layout(vp, two)
	var first_idle := Rect2()
	var first_picked := Rect2()
	var second_idle := Rect2()
	var second_picked := Rect2()
	for item in two_idle:
		if str(item.get("id", "")) == "loan:pick:L0":
			first_idle = item["rect"]
		if str(item.get("id", "")) == "loan:pick:loan:probe":
			second_idle = item["rect"]
	for item in two_picked:
		if str(item.get("id", "")) == "loan:pick:L0":
			first_picked = item["rect"]
		if str(item.get("id", "")) == "loan:pick:loan:probe":
			second_picked = item["rect"]
	assert_eq(first_picked, first_idle, "selecting a loan moved a row above it")
	assert_eq(second_picked, second_idle, "selecting a loan moved the chosen row")
	var sheet_row := SheetRow.new()
	add_child(sheet_row)
	MarketBoardRows.paint(sheet_row, Rect2(0.0, 0.0, 312.0, 44.0), "loan",
		{"row": loan, "selected": true})
	var box := sheet_row.get_theme_stylebox("panel") as StyleBoxFlat
	var left := sheet_row.get_node("Left") as Label
	assert_eq(box.border_width_left, 2, "the selected loan row lost its 2-unit ring")
	assert_eq(box.bg_color, UiTheme.color(&"gold").darkened(0.74),
		"the selected loan row lost its gold fill")
	assert_eq(left.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the selected loan row lost its gold left text")
	sheet_row.queue_free()
	var compulsory := loan.duplicate(true)
	compulsory["can_recall"] = false
	var compulsory_view := _hub_strip_view(compulsory)
	compulsory_view["loan_pick"] = "loan:probe"
	var compulsory_items: Array = LeagueTransferSheet.new().layout(vp, compulsory_view)
	var compulsory_strip: Array = _hub_strip(compulsory_items)
	assert_eq(_hub_notes(compulsory_items).has("COMPULSORY BUY · CANNOT BE RECALLED"), true,
		"a compulsory loan lost its selection line")
	assert_true(bool(compulsory_strip[0].get("disabled", false)),
		"a compulsory loan left RECALL LOAN live")
	assert_true(bool(compulsory_strip[1].get("disabled", false)),
		"a compulsory loan left EXERCISE OPTION live")
	var option_loan := loan.duplicate(true)
	option_loan["can_exercise"] = true
	var option_view := _hub_strip_view(option_loan)
	option_view["loan_pick"] = "loan:probe"
	var option_items: Array = LeagueTransferSheet.new().layout(vp, option_view)
	var option_strip: Array = _hub_strip(option_items)
	assert_eq(_hub_notes(option_items).has("PLAYER → ARSENAL"), true,
		"an option loan lost its player line")
	assert_false(bool(option_strip[0].get("disabled", true)),
		"an option loan disabled RECALL LOAN")
	assert_false(bool(option_strip[1].get("disabled", true)),
		"an option loan disabled EXERCISE OPTION")


func test_no_market_sheet_emits_the_retired_menu_or_old_hint() -> void:
	var loan := {"id": "L1", "player_name": "Player", "loanee_name": "Arsenal",
		"loanee_club_id": "ENG-ARS1", "loanee_country": "ENG", "end_date": "2027-05-31",
		"exercise_deal": ""}
	for raw_vp in [Vector2(1600, 900), Vector2(360, 640)]:
		var vp: Vector2 = raw_vp
		var touch := vp.x < 1000.0
		var closed := _war_open_view(0)
		closed["layout"] = "outcome"
		closed["state"] = MarketWars.SETTLED
		closed["can_act"] = false
		var layouts: Array = [
			LeagueWarSheet.new().layout(vp, _rich_war_view(touch)),
			LeagueWarSheet.new().layout(vp, _war_geom_view(2)),
			LeagueWarSheet.new().layout(vp, closed),
			LeagueDealSheet.new().layout(vp, _deal_live_probe(touch)),
			LeagueDealSheet.new().layout(vp, _deal_card_probe(touch)),
			LeagueTransferSheet.new().layout(vp, _hub_strip_view(loan)),
		]
		for items in layouts:
			var strip_seen := false
			for item in items:
				var row: Dictionary = item
				assert_false(str(row.get("id", "")) in ["market:menu", "market:close"],
					"a market sheet emits the retired menu door")
				assert_false(str(row.get("label", "")) == "···", "a market sheet emits ···")
				if str(row.get("id", "")).begins_with(MarketMenu.ACT):
					strip_seen = true
					assert_false(bool(row.get("pinned", false)),
						"a market action strip is pinned")
					assert_gte((row["rect"] as Rect2).size.y, 44.0,
						"an inline action button is under 44 units")
				assert_false(str(row.get("label", "")).contains("TAP A BID"),
					"a market sheet keeps the retired helper line")


func test_a_touch_market_body_reserves_the_bottom_band_for_the_strip() -> void:
	var vp := Vector2(360, 640)
	var items: Array = LeagueWarSheet.new().layout(vp, _rich_war_view(true))
	var strip_in_content := false
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true, 0.0)
	var metrics: Dictionary = body.scroll_metrics
	assert_gte(float((metrics["axes"] as Dictionary)["v"]["reserve"]),
		ChromeRhythm.BOTTOM_BAND_H - 0.01,
		"the market body no longer reserves the bottom band")
	for item in body.content:
		if str((item as Dictionary).get("id", "")).begins_with(MarketMenu.ACT):
			strip_in_content = true
	assert_true(strip_in_content, "the war strip is not scrolling content")
	body.free()
	for item in items:
		var kind := str((item as Dictionary).get("kind", ""))
		var id := str((item as Dictionary).get("id", ""))
		if kind in ["bubble", "bid"] or id.begins_with(MarketMenu.ACT) \
				or str((item as Dictionary).get("label", "")) == MarketCardSplit.CLUB_LABEL:
			assert_gte(((item as Dictionary)["rect"] as Rect2).size.y, 44.0,
				"a touch bid card, row, button or CLUB chip is under 44 units")
	var loan := {"id": "L1", "player_name": "Player", "loanee_name": "Arsenal",
		"loanee_club_id": "ENG-ARS1", "loanee_country": "ENG", "end_date": "2027-05-31",
		"exercise_deal": ""}
	var hub_items: Array = LeagueTransferSheet.new().layout(vp, _hub_strip_view(loan))
	for item in hub_items:
		var kind := str((item as Dictionary).get("kind", ""))
		var id := str((item as Dictionary).get("id", ""))
		if kind == "loan" or id.begins_with(MarketMenu.ACT) \
				or str((item as Dictionary).get("label", "")) == MarketCardSplit.CLUB_LABEL:
			assert_gte(((item as Dictionary)["rect"] as Rect2).size.y, 44.0,
				"a touch loan row, button or CLUB chip is under 44 units")


class DateSave extends RefCounted:
	var day := ""
	func _init(day_in: String) -> void:
		day = day_in
	func current_date() -> String:
		return day


class DateSeason extends RefCounted:
	var save: DateSave = null
	func _init(day_in: String) -> void:
		save = DateSave.new(day_in)


class DateScreen extends RefCounted:
	var season: DateSeason = null
	var deal_id := ""
	var touch := false
	var state := LeagueUiState.new()
	var market_confirm := MarketGodConfirm.new()
	var market_view := ""
	var refreshes := 0
	func _init(day_in: String) -> void:
		season = DateSeason.new(day_in)
	func refresh() -> void:
		refreshes += 1


class ScrollScreen extends RefCounted:
	var state := LeagueUiState.new()
	var body: LeagueBody = null
	var view := {}
	var vp := Vector2(360, 640)
	func _init() -> void:
		body = LeagueBody.new()
	func refresh() -> void:
		var next: Dictionary = view.duplicate(true)
		next["loan_pick"] = str(state.loan_pick)
		next["touch"] = true
		body.set_sheet(LeagueTransferSheet.new().layout(vp, next), vp, false, 0.0)


func _open_player_at(club_id: String) -> String:
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND COALESCE(roster, 'senior') = 'senior' "
			+ "ORDER BY ovr DESC, id LIMIT 12;", [club_id]):
		var id := str((row as Dictionary).get("id", ""))
		if MarketLoanRecords.active_for(id).is_empty():
			return id
	return ""


func _fresh_deal(season: LeagueSeasonClock) -> Dictionary:
	for raw_seller in _clubs():
		var seller := str(raw_seller)
		var player := _open_player_at(seller)
		if player == "" or not MarketDealRecords.live_for(player).is_empty() \
				or not MarketWars.live_for(player).is_empty():
			continue
		for raw_buyer in _clubs():
			var buyer := str(raw_buyer)
			if buyer == seller:
				continue
			var deal := _propose(season, seller, buyer, player, _terms(player))
			if deal != "":
				return {"deal": deal, "from": seller, "to": buyer, "player": player}
	return {}


func _fresh_loan(season: LeagueSeasonClock, overrides: Dictionary = {}) -> Dictionary:
	MarketSandbox.fund_wage_room()
	var clubs := _clubs()
	for raw_parent in clubs:
		var parent := str(raw_parent)
		var player := _open_player_at(parent)
		if player == "" or not MarketDealRecords.live_for(player).is_empty() \
				or not MarketWars.live_for(player).is_empty():
			continue
		for raw_loanee in clubs:
			var loanee := str(raw_loanee)
			if loanee == parent:
				continue
			var proposed := MarketLoans.propose(season.save, parent, loanee, player,
				_loan_terms(player, overrides), DATE)
			var sealed := MarketLoans.seal(str(proposed.get("loan", "")), DATE)
			if bool(sealed.get("ok", false)):
				return {"loan": str(sealed.get("loan", "")), "parent": parent,
					"loanee": loanee, "player": player}
	return {}


func test_the_deal_door_respects_the_verb_matrix_and_closed_window() -> void:
	var season := _open()
	MarketSandbox.fund_wage_room()
	var probe := _fresh_deal(season)
	assert_false(probe.is_empty(), "no fresh deal could be proposed")
	var deal_id := str(probe["deal"])
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_DEAL
	fake.deal_id = deal_id
	assert_true(LeagueMarketDoors.enabled(fake, "force"), "a proposed deal disabled FORCE")
	assert_true(LeagueMarketDoors.enabled(fake, "forceback"), "a proposed deal disabled LOAN BACK")
	MarketDealRecords.set_state(deal_id, MarketDealRecords.FAILED, DATE, MarketDealRules.CONSENT)
	assert_false(LeagueMarketDoors.enabled(fake, "force"), "a failed deal enabled FORCE")
	assert_false(LeagueMarketDoors.enabled(fake, "forceback"), "a failed deal enabled LOAN BACK")
	assert_true(LeagueMarketDoors.enabled(fake, "block"), "a failed deal disabled BLOCK")
	assert_true(LeagueMarketDoors.enabled(fake, "rewrite"), "a failed deal disabled REWRITE")
	LeagueMarketDoors.ask(fake, "force")
	assert_false(fake.market_confirm.is_open(), "a failed deal opened FORCE confirm")
	LeagueMarketNotice.record(fake, "NOT DONE · THE BUYER CANNOT PAY", DATE)
	LeagueMarketDoors.ask(fake, "rewrite")
	assert_true(fake.market_confirm.is_open(), "a failed deal refused REWRITE confirm")
	assert_eq(LeagueMarketNotice.current(fake, DATE), "", "using an action kept the notice")
	fake.market_confirm.cancel(fake)
	MarketDealRecords.set_state(deal_id, MarketDealRecords.BLOCKED, DATE, MarketDealRules.BLOCKED)
	assert_false(LeagueMarketDoors.enabled(fake, "block"), "a blocked deal enabled BLOCK")
	assert_true(LeagueMarketDoors.enabled(fake, "rewrite"), "a blocked deal disabled REWRITE")
	var clearance := _fresh_deal(season)
	assert_false(clearance.is_empty(), "no clearance deal could be proposed")
	var clearance_id := str(clearance["deal"])
	MarketDealRecords.set_state(clearance_id, MarketDealRecords.CLEARANCE_PENDING, DATE, "")
	MarketDealRecords.update(clearance_id, {"clears_on": "2026-08-25"})
	var shut := DateScreen.new(CLOSED)
	shut.deal_id = clearance_id
	var shut_view := LeagueMarketDealView.deal(shut)
	assert_false(bool((shut_view.get("window", {}) as Dictionary).get("open", true)),
		"the shut-window probe window is open")
	assert_eq(str(shut_view.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"the clearance deal lost its state")
	assert_true(LeagueMarketDoors.enabled(shut, "force"),
		"a shut-window clearance deal disabled FORCE")
	assert_true(LeagueMarketDoors.enabled(shut, "block"),
		"a shut-window clearance deal disabled BLOCK")
	assert_false(LeagueMarketDoors.enabled(shut, "rewrite"),
		"a shut-window clearance deal enabled REWRITE")
	LeagueMarketDoors.ask(shut, "force")
	assert_true(shut.market_confirm.is_open(), "a shut-window clearance deal refused FORCE confirm")
	assert_eq(shut.market_confirm.verb, "force", "the clearance confirm lost its verb")
	shut.market_confirm.cancel(shut)
	LeagueMarketDoors.god(shut, "force:" + clearance_id)
	assert_eq(str(MarketDealRecords.load(clearance_id).get("state", "")),
		MarketDealRecords.SIGNED, "FORCE did not sign a shut-window clearance deal")
	var blockable := _fresh_deal(season)
	assert_false(blockable.is_empty(), "no blockable deal could be proposed")
	var block_id := str(blockable["deal"])
	MarketDealRecords.set_state(block_id, MarketDealRecords.CLEARANCE_PENDING, DATE, "")
	var block_shut := DateScreen.new(CLOSED)
	block_shut.deal_id = block_id
	LeagueMarketDoors.god(block_shut, "block:" + block_id)
	assert_eq(str(MarketDealRecords.load(block_id).get("state", "")),
		MarketDealRecords.BLOCKED, "BLOCK did not stop a shut-window clearance deal")


func test_a_refused_force_winner_reports_the_reason_and_clears_the_pick() -> void:
	var season := _open()
	MarketSandbox.fund_wage_room()
	var probe := _open_probe_war(season)
	var war_id := str(probe.get("war", ""))
	var buyer := str(probe.get("buyer", ""))
	var seller := str(probe.get("seller", ""))
	var player := str(probe.get("player", ""))
	var bid_id := str(MarketWarRecords.active_bid(war_id, buyer).get("id", ""))
	assert_ne(war_id, "", "the probe war did not open")
	assert_ne(bid_id, "", "the probe war has no live bid")
	assert_ne(_join_probe_bid(war_id, player, [buyer, seller]), "",
		"no second bidder joined the refusal probe")
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_WAR
	fake.war_id = war_id
	LeagueMarketDoors.press(fake, "war:pick:" + bid_id)
	assert_eq(str(fake.state.war_pick), bid_id, "the probe bid did not pick")
	MarketWars.withdraw(war_id, buyer, DATE)
	LeagueMarketDoors.god(fake, "forcewar:%s:%s" % [war_id, bid_id])
	var day := LeagueMarketView.date(fake)
	assert_eq(str(fake.state.war_pick), "", "a refused FORCE WINNER kept the bid picked")
	assert_eq(str(fake.state.market_notice_for(day)),
		"NOT DONE · THAT BID IS NO LONGER LIVE", "a refused FORCE WINNER lost its reason")
	var failed := LeagueMarketWarView.war(fake)
	assert_eq(str(failed.get("layout", "")), "open", "a refused FORCE WINNER closed the war")
	assert_eq(str(failed.get("notice", "")), "NOT DONE · THAT BID IS NO LONGER LIVE",
		"the war view lost the refusal notice")
	var line := ""
	for item in LeagueWarSheet.new().layout(Vector2(1600, 900), failed):
		if str(item.get("kind", "")) == "note" \
				and str(item.get("label", "")).begins_with("NOT DONE · "):
			line = str(item.get("label", ""))
	assert_eq(line, "NOT DONE · THAT BID IS NO LONGER LIVE",
		"the war strip did not show the refusal")
	LeagueMarketDoors.ask(fake, "blockwar")
	assert_true(fake.market_confirm.is_open(), "a refused FORCE WINNER blocked BLOCK WINDOW")
	assert_eq(str(fake.state.market_notice_for(day)), "", "using an action kept the refusal")
	fake.market_confirm.cancel(fake)
	assert_eq(MarketDealCopy.refusal("some_unknown_code"), "THE GAME REFUSED IT",
		"an unknown reason leaked its raw code")


func test_a_refused_exercise_reports_the_pay_reason() -> void:
	var season := _open()
	var probe := _fresh_loan(season, {"option_kind": "option", "buy_fee": 2_000_000,
		"trigger_kind": ""})
	assert_false(probe.is_empty(), "no option loan could be sealed")
	var loanee := str(probe["loanee"])
	var loan_id := str(probe["loan"])
	var old_cash := MarketFinance.cash(loanee)
	PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;", [loanee])
	var fake := _fake(season)
	fake.state.loan_pick = loan_id
	LeagueMarketDoors.god(fake, "exercise:" + loan_id)
	var day := LeagueMarketView.date(fake)
	assert_eq(str(MarketLoanRecords.load(loan_id).get("status", "")),
		MarketLoanRecords.ACTIVE, "a refused exercise converted the loan")
	assert_eq(str(fake.state.loan_pick), loan_id, "a refused exercise dropped the selection")
	assert_eq(str(fake.state.market_notice_for(day)), "NOT DONE · THE BUYER CANNOT PAY",
		"a refused exercise lost its pay reason")
	assert_false(str(fake.state.market_notice_for(day)).contains("no_cash"),
		"a refused exercise leaked its raw reason code")
	var hub := LeagueMarketView.hub(fake)
	var prompt_item := {}
	var refused_item := {}
	var row_item := {}
	for item in LeagueTransferSheet.new().layout(Vector2(1600, 900), hub):
		var entry: Dictionary = item
		if str(entry.get("kind", "")) == "note" \
				and str(entry.get("label", "")) == "SELECT A LOAN TO RECALL OR EXERCISE":
			prompt_item = entry
		if str(entry.get("kind", "")) == "note" \
				and str(entry.get("label", "")) == "NOT DONE · THE BUYER CANNOT PAY":
			refused_item = entry
		if str(entry.get("id", "")) == "loan:pick:" + loan_id:
			row_item = entry
	assert_false(prompt_item.is_empty(), "the ON LOAN heading lost its prompt")
	assert_false(row_item.is_empty(), "the refused loan row disappeared")
	assert_false(refused_item.is_empty(), "the refused strip lost its reason")
	assert_gte((refused_item["rect"] as Rect2).position.y,
		(row_item["rect"] as Rect2).end.y + ChromeRhythm.CLEAR - 0.01,
		"the refusal did not sit on the selected row's strip line")
	assert_gt((refused_item["rect"] as Rect2).position.y,
		(prompt_item["rect"] as Rect2).position.y, "the refusal stayed on the heading line")
	PLDatabase.execute("UPDATE club_finance SET cash = ? WHERE club_id = ?;", [old_cash, loanee])


func test_the_market_notice_clears_on_pick_page_and_screen() -> void:
	var season := _open()
	var fake := _fake(season)
	var text := "NOT DONE · THE BUYER CANNOT PAY"
	LeagueMarketNotice.record(fake, text, DATE)
	assert_eq(LeagueMarketNotice.current(fake, DATE), text, "the notice did not record")
	LeagueMarketDoors.pick_loan(fake, "loan:notice")
	assert_eq(LeagueMarketNotice.current(fake, DATE), "", "picking a loan kept the notice")
	LeagueMarketNotice.record(fake, text, DATE)
	fake.state.market_pages = {"loans": 0}
	fake.state.loan_pick = "loan:notice"
	assert_true(LeagueMarketDoors.turn_page(fake, "loans:next"), "the loans page did not turn")
	assert_eq(str(fake.state.loan_pick), "", "turning the loans page kept the loan picked")
	assert_eq(LeagueMarketNotice.current(fake, DATE), "", "turning a page kept the notice")
	LeagueMarketNotice.record(fake, text, DATE)
	LeagueDoors.go(fake, LeagueModes.MODE_NEWS)
	assert_eq(LeagueMarketNotice.current(fake, DATE), "", "changing screen kept the notice")
	LeagueMarketNotice.record(fake, text, DATE)
	fake.state.clear_market()
	assert_eq(LeagueMarketNotice.current(fake, DATE), "", "clear_market kept the notice")


func _twelve_loan_view() -> Dictionary:
	var loans: Array = []
	for i in range(12):
		loans.append({"id": "L%d" % i, "player_id": "P-%d" % i,
			"player_name": "Player %d" % i, "loanee_name": "Club %d" % i,
			"loanee_club_id": "ENG-C%d" % i, "loanee_country": "ENG",
			"end_date": "2027-05-31", "exercise_deal": "", "can_recall": true,
			"can_exercise": false})
	return {"windows": [], "any_open": true, "wars": [], "recent_wars": [], "news": [],
		"free_agents": [], "movers": [], "networks_count": 0,
		"loans": loans, "loans_page": {"pages": 2, "page": 0, "key": "loans"},
		"loan_pick": "", "touch": true, "date": DATE}


func test_picking_the_last_loan_scrolls_the_whole_strip_into_view() -> void:
	var screen := ScrollScreen.new()
	screen.view = _twelve_loan_view()
	screen.refresh()
	assert_gt(screen.body.max_scroll(), 0.0, "a full loan page does not scroll on a phone")
	LeagueMarketDoors.pick_loan(screen, "L11")
	assert_eq(str(screen.state.loan_pick), "L11", "the last loan did not pick")
	var row := Rect2()
	var strip := Rect2()
	var found_row := false
	var found_strip := false
	for item in screen.body.content:
		var entry: Dictionary = item
		var id := str(entry.get("id", ""))
		var rect: Rect2 = entry.get("rect", Rect2())
		if id == "loan:pick:L11":
			row = rect
			found_row = true
		elif id.begins_with(MarketMenu.ACT):
			strip = strip.merge(rect) if found_strip else rect
			found_strip = true
	assert_true(found_row, "the last loan row is missing")
	assert_true(found_strip, "the picked loan lost its strip")
	var reserve := float((screen.body.scroll_metrics["axes"]["v"] as Dictionary)["reserve"])
	var usable := screen.body.size.y - reserve
	var top := LeagueBody.TOP + screen.body.scroll
	assert_gte(row.position.y, top - 0.01, "the picked loan row scrolled off the top")
	assert_gte(strip.position.y, top - 0.01, "the strip scrolled off the top")
	assert_lte(strip.end.y, top + usable + 0.01,
		"the strip enters the reserved 56-unit bottom band")
	var expected: float = clampf(LeagueMarketScroll.target(0.0, LeagueBody.TOP, usable, row, strip),
		0.0, screen.body.max_scroll())
	assert_almost_eq(screen.body.scroll, expected, 0.01,
		"selecting the last loan did not scroll by the smallest amount")
	screen.body.free()


func test_the_market_scroll_target_keeps_the_strip_visible() -> void:
	assert_eq(LeagueMarketScroll.target(100.0, 58.0, 500.0, Rect2(0.0, 300.0, 100.0, 44.0),
		Rect2(0.0, 352.0, 300.0, 68.0)), 100.0, "an already visible selection scrolled")
	var below: float = LeagueMarketScroll.target(0.0, 58.0, 500.0,
		Rect2(0.0, 900.0, 100.0, 44.0), Rect2(0.0, 952.0, 300.0, 68.0))
	assert_almost_eq(below, 1020.0 - 500.0 - 58.0, 0.01,
		"a selection below the fold did not scroll by the smallest amount")
	var above: float = LeagueMarketScroll.target(400.0, 58.0, 500.0,
		Rect2(0.0, 100.0, 100.0, 44.0), Rect2(0.0, 152.0, 300.0, 68.0))
	assert_almost_eq(above, 42.0, 0.01, "a selection above the fold did not scroll up")
	var small: float = LeagueMarketScroll.target(0.0, 58.0, 100.0,
		Rect2(0.0, 900.0, 100.0, 44.0), Rect2(0.0, 952.0, 300.0, 68.0))
	assert_gte(952.0, 58.0 + small - 0.01, "the strip scrolled off the top")
	assert_lte(1020.0, 58.0 + 100.0 + small + 0.01,
		"the strip did not fully show when both could not fit")


func _grid_transfer_view(touch: bool) -> Dictionary:
	var windows: Array = []
	var wars: Array = []
	var loans: Array = []
	var news: Array = []
	var frees: Array = []
	var movers: Array = []
	for i in range(4):
		windows.append({"country": "C%d" % i, "name": "LAND %d" % i, "open": true,
			"closes_on": "2026-09-01"})
		wars.append({"id": "W%d" % i, "player_id": "P-%d" % i, "player_name": "Ada %d" % i,
			"seller_name": "Arsenal", "seller_country": "ENG", "bidders": 2, "lead": 1})
		loans.append({"id": "L%d" % i, "player_id": "Q-%d" % i, "player_name": "Loan %d" % i,
			"loanee_name": "Club %d" % i, "loanee_club_id": "ENG-C%d" % i,
			"loanee_country": "ENG", "end_date": "2027-06-30", "exercise_deal": ""})
		news.append({"id": "N%d" % i, "deal_id": "D%d" % i, "headline": "NEWS %d" % i,
			"player_id": "R-%d" % i, "player_name": "News %d" % i, "kind": "signing"})
		frees.append({"id": "F%d" % i, "name": "Free %d" % i, "pos": "ST", "ovr": 70})
		movers.append({"id": "M%d" % i, "player_id": "S-%d" % i, "player_name": "Move %d" % i,
			"from_name": "A", "to_name": "B", "fee": 1000000, "to_country": "ENG"})
	return {"date": DATE, "touch": touch, "windows": windows, "any_open": true,
		"wars": wars, "recent_wars": wars, "news": news, "free_agents": frees,
		"movers": movers, "networks_count": 4, "loans": loans,
		"loan_pick": ""}


func _grid_rows(items: Array, kind: String, prefix: String = "") -> Array:
	var out: Array = []
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != kind:
			continue
		if prefix != "" and not str(item.get("id", "")).begins_with(prefix):
			continue
		out.append(item)
	return out


func test_the_market_bands_flow_on_the_responsive_grid() -> void:
	var viewports := [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411),
		Vector2(411, 914)]
	var expected := [3, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var per_density: Array = []
		for v in range(viewports.size()):
			var vp: Vector2 = viewports[v]
			var touch := vp.x < 980.0
			var items := LeagueTransferSheet.new().layout(vp, _grid_transfer_view(touch))
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			var usable := float(grid["usable_w"])
			assert_eq(cols, expected[v], "the market grid chose wrong columns at %s" % str(vp))
			assert_almost_eq(usable, vp.x - 48.0, 0.01,
				"the market grid lost the 24-unit margins at %s" % str(vp))
			var bands := [
				_grid_rows(items, "window", "transfer:window:"),
				_grid_rows(items, "war", "war:"),
				_grid_rows(items, "war_closed", "war:"),
				_grid_rows(items, "loan", "loan:pick:"),
				_grid_rows(items, "market_row", "deal:D"),
				_grid_rows(items, "free_agent", "player:"),
				_grid_rows(items, "mover", "deal:M"),
			]
			var signature: Array = []
			for b in range(bands.size()):
				var rows: Array = bands[b]
				var want_w := cell_w
				if b == 3:
					want_w = cell_w - MarketCardSplit.CLUB_GAP - MarketCardSplit.club_width()
				assert_eq(rows.size(), 4, "a market band lost rows at %s" % str(vp))
				for i in range(rows.size()):
					var rect: Rect2 = (rows[i] as Dictionary)["rect"]
					assert_almost_eq(rect.size.x, want_w, 0.01,
						"a market cell width drifted at %s" % str(vp))
					var cell_x: float = TestUiGridProbe.cell_x(i % cols, cols, cell_w)
					assert_almost_eq(rect.position.x, cell_x, 0.01,
						"a market cell left its column at %s" % str(vp))
					assert_lte(rect.end.x, cell_x + cell_w + 0.01,
						"a market cell ran past its column at %s" % str(vp))
					assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
						"a market cell ran past the margin at %s" % str(vp))
				for a in range(rows.size()):
					for j in range(a + 1, rows.size()):
						assert_false(((rows[a] as Dictionary)["rect"] as Rect2).intersects(
							(rows[j] as Dictionary)["rect"] as Rect2),
							"two market cells overlap at %s" % str(vp))
				signature.append(cols)
				signature.append(cell_w)
				signature.append(((rows[0] as Dictionary)["rect"] as Rect2).position.x)
			per_density.append(signature)
		seen.append(per_density)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the market band grid moved with display density")


func test_the_selected_loan_strip_flushes_full_width_under_its_visual_row() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(411, 914)]:
		for density in [1.0, 2.0]:
			TestUiGridProbe.sync(density)
			var tag := "at %s density %s" % [str(vp), str(density)]
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			var usable := float(grid["usable_w"])
			var touch: bool = vp.x < 980.0
			var view := _grid_transfer_view(touch)
			view["loan_pick"] = "L1"
			var items := LeagueTransferSheet.new().layout(vp, view)
			var row_h: float = UiChrome.tap_h(LeagueBoardSheet.ROW_H, touch)
			var rows: Array = []
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "loan":
					rows.append(item)
			assert_eq(rows.size(), 4, "the loan grid lost a row %s" % tag)
			var picked: Rect2 = (rows[1] as Dictionary)["rect"]
			var row_y: float = picked.position.y
			var row_bottom := row_y + row_h
			var strip_line: Dictionary = {}
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "note" \
						and str(item.get("label", "")) == "RECALL ONLY · NO OPTION TO BUY":
					strip_line = item
			assert_false(strip_line.is_empty(), "the selected loan lost its strip line %s" % tag)
			var line_rect: Rect2 = strip_line["rect"]
			assert_almost_eq(line_rect.position.x, 24.0, 0.01, "the strip line lost its margin %s" % tag)
			assert_almost_eq(line_rect.size.x, usable, 0.01, "the strip line is not full width %s" % tag)
			assert_almost_eq(line_rect.position.y, row_bottom + ChromeRhythm.CLEAR, 0.01,
				"the strip line did not sit under its visual row %s" % tag)
			var strip_end := line_rect.end.y
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("id", "")).begins_with(MarketMenu.ACT):
					var rect: Rect2 = item["rect"]
					assert_gte(rect.position.x, 24.0 - 0.01,
						"a strip verb lost its margin %s" % tag)
					assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
						"a strip verb ran past the margin %s" % tag)
					assert_gte(rect.size.y, 44.0, "a strip verb is under 44 %s" % tag)
					strip_end = maxf(strip_end, rect.end.y)
			assert_almost_eq(strip_end, line_rect.end.y + MarketMenu.LINE_AFTER
				+ UiChrome.tap_h(MarketMenu.BUTTON_H, touch), 0.01,
				"the strip verbs did not sit under their line %s" % tag)
			var next_index := (int(floor(1.0 / float(cols))) + 1) * cols
			var next_row: Rect2 = (rows[next_index] as Dictionary)["rect"]
			assert_gte(next_row.position.y, strip_end + ChromeRhythm.CLEAR - 0.01,
				"the next visual loan row entered the strip %s" % tag)
			assert_almost_eq(next_row.position.x, 24.0, 0.01,
				"the next visual loan row did not start at column 0 %s" % tag)
			assert_almost_eq(next_row.size.x,
				cell_w - MarketCardSplit.CLUB_GAP - MarketCardSplit.club_width(), 0.01,
				"the next visual loan row lost its cell width %s" % tag)
	TestUiGridProbe.sync(1.0)


func test_the_deal_and_war_sheets_split_at_the_responsive_two_pane_threshold() -> void:
	for vp in [Vector2(979, 700), Vector2(980, 700), Vector2(1024, 600), Vector2(1280, 720),
			Vector2(1600, 900)]:
		var split := _split2(vp)
		var two := int(split["cols"]) >= 2
		var cell_w := float(split["cell_w"])
		var gutter := float(split["gutter"])
		var usable := float(split["usable_w"])
		var tag := "at %s" % str(vp)
		var route: Dictionary = {}
		var pkg: Dictionary = {}
		for raw in LeagueDealSheet.new().layout(vp, _deal_card_probe(false)):
			if str(raw["kind"]) == "outcome":
				route = raw
			if str(raw["kind"]) == "package":
				pkg = raw
		var rr: Rect2 = route["rect"]
		var pr: Rect2 = pkg["rect"]
		if two:
			assert_almost_eq(rr.position.y, pr.position.y, 0.01,
				"the deal panes did not share a row %s" % tag)
			assert_almost_eq(rr.position.x, 24.0, 0.01, "the deal route left the margin %s" % tag)
			assert_almost_eq(rr.size.x, cell_w, 0.01, "the deal route lost its cell width %s" % tag)
			assert_almost_eq(pr.position.x, 24.0 + cell_w + gutter, 0.01,
				"the deal package lost the 12-unit gutter %s" % tag)
			assert_almost_eq(pr.size.x, cell_w, 0.01, "the deal package lost its cell width %s" % tag)
			assert_almost_eq(pr.end.x, 24.0 + usable, 0.01,
				"the deal package ran past the margin %s" % tag)
		else:
			assert_almost_eq(rr.size.x, usable, 0.01, "the stacked route lost full width %s" % tag)
			assert_gt(pr.position.y, rr.end.y, "the narrow package did not stack %s" % tag)
			assert_almost_eq(pr.size.x, usable, 0.01, "the stacked package lost full width %s" % tag)
		var seller: Dictionary = {}
		var header: Dictionary = {}
		var bubble: Dictionary = {}
		for raw in LeagueWarSheet.new().layout(vp, _war_geom_view()):
			var kind := str(raw.get("kind", ""))
			if kind == "seller":
				seller = raw
			if kind == "caption" and str(raw.get("label", "")).begins_with("LIVE BIDS"):
				header = raw
			if kind == "bubble" and bubble.is_empty():
				bubble = raw
		var sr: Rect2 = seller["rect"]
		var hr: Rect2 = header["rect"]
		var br: Rect2 = bubble["rect"]
		if two:
			var want_seller := minf(LeagueWarSheet.SELLER_W, cell_w)
			assert_almost_eq(sr.size.x, want_seller, 0.01,
				"the war seller lost its column cap %s" % tag)
			assert_almost_eq(hr.position.x, 24.0 + want_seller + gutter, 0.01,
				"the war bid lane did not follow the 12-unit gutter %s" % tag)
			assert_almost_eq(hr.end.x, 24.0 + usable, 0.01,
				"the war bid lane ran past the margin %s" % tag)
			assert_gte(br.position.x, hr.position.x - 0.01,
				"the war bid bubble left the bid lane %s" % tag)
			assert_almost_eq(hr.position.y, sr.position.y, 0.01,
				"the war bid lane did not share the seller top %s" % tag)
		else:
			assert_almost_eq(sr.size.x, usable, 0.01,
				"the stacked war seller lost full width %s" % tag)
			assert_almost_eq(hr.position.x, 24.0, 0.01,
				"the stacked war header lost its margin %s" % tag)
			assert_almost_eq(hr.position.y, sr.end.y + 10.0, 0.01,
				"the stacked war lane did not drop under the seller %s" % tag)
			assert_almost_eq(hr.end.x, 24.0 + usable, 0.01,
				"the stacked war header ran past the margin %s" % tag)


const NETWORK_CHIPS := ["networks:filter:all", "networks:filter:affiliations",
	"networks:filter:multi_club", "networks:filter:pact"]
const NETWORK_VIEWPORTS := [Vector2(1600, 900), Vector2(1280, 720), Vector2(390, 844)]


func _seed_links(season: LeagueSeasonClock) -> void:
	PLDatabase.execute("DELETE FROM club_link;")
	season.save.put_meta(ClubLinkSeed.META_KEY, "")
	ClubLinkSeed.ensure(season.save)


func _items_ids(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _items_notes(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "note":
			out.append(str(item.get("label", "")))
	return out


func test_the_hub_view_carries_the_networks_count() -> void:
	var season := _open()
	_seed_links(season)
	var fake := _fake(season)
	var view := LeagueMarketView.hub(fake)
	var total := int(ClubLinkFlows.counts().get("all", 0))
	assert_gt(total, 0, "the fixture seeded no club links")
	assert_true(view.has("networks_count"), "the hub view lost networks_count")
	assert_eq(int(view.get("networks_count", -1)), total, "the hub lost its active link count")
	assert_false(view.has("pipelines"), "the hub view kept pipelines")
	assert_false(view.has("corridors"), "the hub view kept corridors")


func test_the_transfer_hub_renders_the_club_networks_entry() -> void:
	var season := _open()
	_seed_links(season)
	var fake := _fake(season)
	var view := LeagueMarketView.hub(fake)
	var total := int(view.get("networks_count", 0))
	var sheet := LeagueTransferSheet.new()
	for vp in [Vector2(1600, 900), Vector2(411, 914)]:
		var items := sheet.layout(vp, view)
		var row := {}
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("id", "")) == "transfer:networks":
				row = item
			assert_false(str(item.get("label", "")).contains("PIPELINES"),
				"a PIPELINES caption survived at %s" % vp)
		assert_false(row.is_empty(), "the hub lost CLUB NETWORKS at %s" % vp)
		assert_eq(str(row.get("kind", "")), "market_row", "the entry is not a row")
		assert_eq(str((row.get("row", {}) as Dictionary).get("headline", "")),
			"CLUB NETWORKS", "the entry lost its headline")
		assert_eq(str(row.get("right", "")), "%d ACTIVE LINKS" % total,
			"the entry lost its active count")
	fake.touch = true
	var touch_view := LeagueMarketView.hub(fake)
	for raw in sheet.layout(Vector2(411, 914), touch_view):
		var item: Dictionary = raw
		if str(item.get("id", "")) == "transfer:networks":
			assert_gte((item["rect"] as Rect2).size.y, 44.0,
				"the networks entry is under a finger on touch")


func test_the_networks_door_opens_the_hub_and_back_returns() -> void:
	var season := _open()
	_seed_links(season)
	var fake := _fake(season)
	assert_true(LeagueMarketDoors.press(fake, "transfer:networks"), "the hub door failed")
	assert_eq(fake.mode, LeagueModes.MODE_NETWORKS, "the door opened another mode")
	assert_eq(fake.nav.depth(), 1, "the hub did not push a page")
	LeagueDoors.back(fake)
	assert_eq(fake.mode, LeagueModes.MODE_TRANSFERS, "BACK did not return to transfers")
	assert_eq(fake.nav.depth(), 0, "BACK did not pop the page")


func test_the_networks_view_builds_chips_filters_and_page_rows() -> void:
	var season := _open()
	_seed_links(season)
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_NETWORKS
	var counts := ClubLinkFlows.counts()
	for filter in ["all", "affiliations", "multi_club", "pact"]:
		fake.set_meta("networks_filter", filter)
		var view := LeagueNetworksView.build(fake)
		assert_eq(str(view.get("filter", "")), filter, "the filter did not stick")
		var links: Array = view.get("links", [])
		var expect := mini(int(counts.get(filter, 0)), LeagueNetworksView.PAGE_SIZE)
		assert_eq(links.size(), expect, "the %s page dropped rows" % filter)
		for raw in links:
			var link: Dictionary = raw
			assert_true(link.has("parent_name") and link.has("terms")
				and link.has("kind_label"), "a link row lost its shape")
			if filter != "all":
				assert_eq(ClubLinkFlows.filter_key(str(link.get("kind", ""))), filter,
					"the %s filter let another kind through" % filter)
	fake.set_meta("networks_filter", "all")
	var full := LeagueNetworksView.build(fake)
	var chips: Array = full.get("chips", [])
	assert_eq(chips.size(), 4, "the hub lost a filter chip")
	var order := ["all", "affiliations", "multi_club", "pact"]
	for i in range(4):
		var chip: Dictionary = chips[i]
		var key := str(order[i])
		assert_eq(str(chip.get("id", "")), "networks:filter:" + key,
			"the %s chip is out of order" % key)
		assert_eq(str(chip.get("filter", "")), key, "a chip carries another filter")
		assert_eq(str(chip.get("label", "")), "%s %d" % [
			str(LeagueNetworksView.CHIP_LABELS[key]), int(counts.get(key, 0))],
			"a chip count drifted")
		assert_eq(bool(chip.get("selected", false)), i == 0, "a chip selected wrongly")
	fake.state.market_pages["networks"] = 3
	assert_true(LeagueMarketDoors.press(fake, "networks:filter:pact"), "the pact chip failed")
	assert_eq(str(fake.get_meta("networks_filter", "")), "pact", "the pact filter did not set")
	assert_eq(int(fake.state.market_pages.get("networks", -1)), 0,
		"changing the filter did not reset the page")
	assert_true(LeagueMarketDoors.press(fake, "networks:filter:ghost"), "a bad filter failed")
	assert_eq(str(fake.get_meta("networks_filter", "")), "all",
		"a bad filter did not fall back to all")


func test_the_networks_hub_shows_every_empty_state() -> void:
	var season := _open()
	_seed_links(season)
	PLDatabase.execute("DELETE FROM club_link;")
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_NETWORKS
	var pairs := {
		"all": LeagueNetworksSheet.EMPTY_LINKS,
		"affiliations": LeagueNetworksSheet.EMPTY_AFFILIATIONS,
		"multi_club": LeagueNetworksSheet.EMPTY_MULTI,
		"pact": LeagueNetworksSheet.EMPTY_PACT,
	}
	for filter in pairs.keys():
		fake.set_meta("networks_filter", filter)
		var view := LeagueNetworksView.build(fake)
		assert_eq(view.get("links", []), [], "an empty hub still listed links")
		var notes := _items_notes(LeagueNetworksSheet.new().layout(
			NETWORK_VIEWPORTS[0], view))
		assert_true(notes.has(str(pairs[filter])), "the %s empty state lost its note" % filter)
	var all_notes := _items_notes(LeagueNetworksSheet.new().layout(
		NETWORK_VIEWPORTS[0], LeagueNetworksView.build(fake)))
	assert_true(all_notes.has(LeagueNetworksSheet.EMPTY_MOVES),
		"the empty moves state lost its note")
	assert_true(all_notes.has(LeagueNetworksSheet.EMPTY_CORRIDORS),
		"the empty corridors state lost its note")


func test_the_networks_sheet_layouts_chips_rows_and_club_doors() -> void:
	var season := _open()
	_seed_links(season)
	var fake := _fake(season)
	fake.mode = LeagueModes.MODE_NETWORKS
	var sheet := LeagueNetworksSheet.new()
	for vp in NETWORK_VIEWPORTS:
		for density in [1.0, 2.0]:
			TestUiGridProbe.sync(density)
			var view := LeagueNetworksView.build(fake)
			var items := sheet.layout(vp, view)
			var ids := _items_ids(items)
			for chip_id in NETWORK_CHIPS:
				assert_true(ids.has(str(chip_id)),
					"the sheet lost %s at %s" % [str(chip_id), vp])
			var links: Array = view.get("links", [])
			assert_gt(links.size(), 0, "the layout fixture has no links")
			for raw in links:
				var link: Dictionary = raw
				assert_true(ids.has("club:" + str(link.get("parent_id", ""))),
					"a parent club door is missing at %s" % vp)
				assert_true(ids.has("club:" + str(link.get("feeder_id", ""))),
					"a feeder club door is missing at %s" % vp)
			var band := ChromeRhythm.bottom_band_rect(vp)
			for raw in items:
				var item: Dictionary = raw
				if bool(item.get("pinned", false)):
					assert_false((item["rect"] as Rect2).intersects(band),
						"a pinned item entered the bottom band at %s" % vp)
	TestUiGridProbe.sync(1.0)
	fake.touch = true
	var touch_view := LeagueNetworksView.build(fake)
	for raw in LeagueNetworksSheet.new().layout(Vector2(390, 844), touch_view):
		var item: Dictionary = raw
		if str(item.get("id", "")).begins_with("club:"):
			assert_gte((item["rect"] as Rect2).size.y, 44.0,
				"a club door is under a finger on touch")
