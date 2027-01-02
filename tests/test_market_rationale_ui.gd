extends GdToolsTest

const DATE := "2026-08-20"
const SEED := 6150

var opened: Array = []


func before_all() -> void:
	TestMarketFixture.open("market_rationale_ui", SEED)


func after_all() -> void:
	MarketProspects.reset()
	TestMarketFixture.close_all(opened)


func _fresh(name: String):
	var season = TestMarketFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketNeeds.invalidate()
	PLDatabase.execute("DELETE FROM club_link;")
	PLDatabase.execute("DELETE FROM market_shed;")
	return season


func _club(index: int = 0) -> String:
	return str(PLDatabase.row( "SELECT c.id FROM club c WHERE c.competition_id = 'PL' AND c.stub = 0 " + "AND EXISTS (SELECT 1 FROM player p WHERE p.club_id = c.id) ORDER BY c.id " + "LIMIT 1 OFFSET ?;", [index]).get("id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row( "SELECT id FROM player WHERE club_id = ? AND roster = 'senior' " + "ORDER BY ovr DESC, id LIMIT 1;", [club_id]).get("id", ""))


func _wage(player_id: String) -> int:
	return maxi(int(MarketContracts.active_of_player(player_id).get("wage", 5000)), 5000)


func _terms(player_id: String, fee: int, rationale: String) -> Dictionary:
	return {"kind": "permanent", "fee": fee, "wage": _wage(player_id), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0, "rationale": rationale}


func _raw(track: String, buyer: String, player: String, fee: int = 6_000_000,
		extra: Dictionary = {}) -> String:
	var raw := MarketRationale.build(track, buyer, player, DATE, fee, _wage(player), extra)
	assert_false(MarketRationale.is_empty(raw), "the %s rationale did not build" % track)
	return raw


func _snapshot(track: String) -> Dictionary:
	var snap := {
		"v": 1, "track": track,
		"player": {"pos": "CM", "group": "MID", "age": 18, "ovr": 68, "pot": 84,
			"value": 45_000_000, "ask": 51_500_000, "listed": false},
		"buyer_group": {"group": "MID", "league_median": 76, "depth": 7, "required": 6,
			"best_ovr": 72, "severity": 0.0, "incumbents": [
				{"id": "p1", "name": "Pedri", "pos": "CM", "age": 23, "ovr": 88},
				{"id": "p2", "name": "De Jong", "pos": "CM", "age": 29, "ovr": 86}]},
		"finance": {"budget_before": 120_000_000, "fee": 59_200_000, "budget_share_pct": 49,
			"wage_room_before": 18_460_000, "weekly_wage": 62_000},
	}
	match track:
		"prospect":
			snap["prospect"] = {"pot_gap": 9, "weight_kind": "corridor", "weight": 1.5}
			snap["buyer_group"]["league_median"] = 75
		"squad_depth":
			snap["buyer_group"]["depth"] = 5
		"quality_upgrade":
			snap["buyer_group"]["depth"] = 7
			snap["buyer_group"]["league_median"] = 76
		"shed_target":
			snap["buyer_group"]["depth"] = 5
			snap["player"]["listed"] = true
		"dev_loan":
			snap["loan"] = {"why": "surplus", "parent_median": 72, "linked_feeder": true}
		"option_exercise":
			snap["loan"] = {"kind": "option", "trigger_kind": "appearances_n"}
	return snap


func _raw_of(snap: Dictionary) -> String:
	return JSON.stringify(snap)


func _items_of(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str((item as Dictionary).get("kind", "")) == kind:
			out.append(item)
	return out


func _item_with_id(items: Array, key: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("id", "")) == key:
			return item
	return {}


func _bubble(items: Array, bid_id: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("kind", "")) != "bubble":
			continue
		var row: Dictionary = (item as Dictionary).get("row", {})
		if str(row.get("id", "")) == bid_id:
			return item
	return {}


func _note(items: Array, text: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "note" \
				and str((item as Dictionary).get("label", "")) == text:
			return item
	return {}


func _section(sections: Array, heading: String) -> Dictionary:
	for item in sections:
		if str((item as Dictionary).get("heading", "")) == heading:
			return item
	return {}


func test_every_track_reads_in_plain_english_without_raw_codes() -> void:
	var expected := {
		"prospect": "Prospect target · POT 84 (+9 above league median 75)",
		"squad_depth": "Squad depth needed · Buyer has 5 of 6 midfielders (best 72 OVR)",
		"quality_upgrade": "Quality upgrade · Best midfielder 72 OVR vs league median 76 OVR",
		"first_option": "First-option match · Parent club's right to match",
		"shed_target": "Listed target · Seller marked the player available · Buyer has 5 of 6 midfielders (best 72 OVR)",
		"dev_loan": "Development loan · Surplus U21 minutes",
		"option_exercise": "Loan buy-out · Option exercised",
		"free_agent_topup": "Free-agent cover · Matchday squad floor",
	}
	var counts := {
		"prospect": 4, "squad_depth": 3, "quality_upgrade": 3, "first_option": 3,
		"shed_target": 3, "dev_loan": 4, "option_exercise": 4, "free_agent_topup": 3,
	}
	for track in expected:
		var raw := _raw_of(_snapshot(track))
		var line := MarketRationaleCopy.compact(raw)
		assert_eq(line, str(expected[track]), "the %s copy drifted" % track)
		assert_false(line.contains("<null>"), "%s rendered a null" % track)
		for code in ["squad_depth", "quality_upgrade", "first_option", "shed_target",
				"dev_loan", "option_exercise", "free_agent_topup", "multi_club",
				"scouting_pact", "appearances_n"]:
			assert_false(line.contains(code), "%s leaked the raw code %s" % [track, code])
		var sections := MarketRationaleCopy.sections(raw)
		assert_eq(sections.size(), int(counts[track]),
			"%s built the wrong number of sections" % track)
	var prospect := MarketRationaleCopy.sections(_raw_of(_snapshot("prospect")))
	var why_lines: Array = (_section(prospect, "WHY") as Dictionary).get("lines", [])
	assert_eq(why_lines.size(), 1, "the prospect WHY section lost its sole scouting source")
	assert_true(str(why_lines[0]).contains("Scouting source: Transfer corridor (1.5x weight)"),
		"the prospect WHY lost the scouting source")
	var player_lines: Array = (_section(prospect, "PLAYER") as Dictionary).get("lines", [])
	assert_true(str(player_lines[0]).contains("Player value %s" % MarketCurrency.format(45_000_000)),
		"the player block lost the valuation")
	assert_true(str(player_lines[0]).contains("Asking price %s" % MarketCurrency.format(51_500_000)),
		"the player block lost the asking price")
	var buyer := _section(prospect, "BUYER MIDFIELDERS")
	assert_false(buyer.is_empty(), "the prospect buyer section lost its spelled-out heading")
	var group_lines: Array = buyer.get("lines", [])
	assert_true(str(group_lines[0]).contains("The buyer has 7 of 6 midfielders"),
		"the buyer count lost its attribution")
	assert_true(str(group_lines[0]).contains("Best midfielder 72 OVR"),
		"the buyer block lost the singular best rating")
	assert_true(str(group_lines[0]).contains("Need: None"), "the group lost its severity band")
	assert_true(str(group_lines[1]).contains("Pedri (CM, age 23, 88 OVR)"),
		"the incumbents lost their line")
	var finance_lines: Array = (_section(prospect, "FINANCES") as Dictionary).get("lines", [])
	assert_true(str(finance_lines[0]).contains(
		"Available transfer budget %s" % MarketCurrency.format(120_000_000)),
		"the finance block lost its labeled budget")
	assert_true(str(finance_lines[0]).contains(
		"Offer %s (49%% of budget)" % MarketCurrency.format(59_200_000)),
		"the finance offer lost its budget share")
	assert_true(str(finance_lines[1]).contains(
		"Weekly wage room %s/wk" % MarketCurrency.format(355_000)),
		"the wage room did not read weekly")
	assert_true(str(finance_lines[1]).contains(
		"Offered wage %s/wk" % MarketCurrency.format(62_000)),
		"the offered wage did not read weekly")
	var current := MarketRationaleCopy.sections(_raw_of(_snapshot("prospect")), 70_000_000)
	var current_finance: Array = (_section(current, "FINANCES") as Dictionary).get("lines", [])
	assert_true(str(current_finance[0]).contains(
		"Current fee %s" % MarketCurrency.format(70_000_000)),
		"the raised bid did not show its current fee")
	var uncapped := _snapshot("squad_depth")
	uncapped["finance"]["wage_room_before"] = -1
	var uncapped_lines: Array = (_section(MarketRationaleCopy.sections(_raw_of(uncapped)),
		"FINANCES") as Dictionary).get("lines", [])
	assert_true(str(uncapped_lines[1]).contains("Weekly wage room Uncapped"),
		"an uncapped wage budget did not read Uncapped")


func test_weight_sources_and_severity_bands_read_in_plain_english() -> void:
	var sources := {"multi_club": "Multi-club feeder", "affiliation": "Affiliated feeder",
		"scouting_pact": "Scouting pact", "corridor": "Transfer corridor",
		"base": "General scouting"}
	for kind in sources:
		assert_eq(MarketRationaleCopy.weight_source(str(kind)), str(sources[kind]), "the %s weight source drifted" % str(kind))
		var snap := _snapshot("prospect")
		(snap["prospect"] as Dictionary)["weight_kind"] = kind
		var raw := _raw_of(snap)
		var line := MarketRationaleCopy.compact(raw)
		assert_false(line.contains("Scouting source"), "the %s source leaked into the compact line" % str(kind))
		var why_lines: Array = (_section(MarketRationaleCopy.sections(raw), "WHY") as Dictionary).get("lines", [])
		assert_true(str(why_lines[0]).contains("Scouting source: %s (1.5x weight)" % str(sources[kind])),
			"the %s source was not named in WHY" % str(kind))
	assert_eq(MarketRationaleCopy.severity_band(0.0), "None", "zero severity drifted")
	assert_eq(MarketRationaleCopy.severity_band(0.24), "Low", "low severity drifted")
	assert_eq(MarketRationaleCopy.severity_band(0.49), "Moderate", "moderate severity drifted")
	assert_eq(MarketRationaleCopy.severity_band(0.74), "High", "high severity drifted")
	assert_eq(MarketRationaleCopy.severity_band(0.75), "Urgent", "urgent severity drifted")
	assert_eq(MarketRationaleCopy.subtitle(_raw_of(_snapshot("prospect"))), "CM · AGE 18 · OVR 68 · POT 84", "the player subtitle drifted")
	assert_eq(MarketRationaleCopy.subtitle({"pos": "ST", "age": 24, "ovr": 77, "pot": 0}), "ST · AGE 24 · OVR 77", "an unavailable potential was not omitted")
	assert_eq(MarketRationaleCopy.subtitle({"age": 24}), "", "a player without a pos read text")


func test_safe_parsing_omits_malformed_and_legacy_rationales() -> void:
	for raw in ["", "{}", "x", "[]", "{\"v\":2,\"track\":\"prospect\"}",
			"{\"v\":1,\"track\":\"mystery\"}"]:
		assert_true(MarketRationaleCopy.parse(raw).is_empty(), "the malformed rationale parsed: %s" % raw)
		assert_eq(MarketRationaleCopy.compact(raw), "", "a malformed rationale rendered copy")
		assert_true(MarketRationaleCopy.sections(raw).is_empty(), "a malformed rationale rendered sections")
	assert_eq(MarketRationaleCopy.compact({}), "", "an empty dictionary rendered copy")
	var snap := _snapshot("option_exercise")
	(snap["loan"] as Dictionary)["kind"] = "obligation"
	assert_eq(MarketRationaleCopy.compact(_raw_of(snap)), "Loan buy-out · Mandatory obligation", "an obligation buy-out lost its wording")
	(snap["loan"] as Dictionary)["kind"] = "option"
	assert_eq(MarketRationaleCopy.compact(_raw_of(snap)), "Loan buy-out · Option exercised", "an option buy-out lost its wording")
	var loan := _snapshot("dev_loan")
	(loan["loan"] as Dictionary)["why"] = "non_eu"
	assert_eq(MarketRationaleCopy.compact(_raw_of(loan)), "Development loan · Non-EU quota relief", "a non-EU loan lost its wording")


func test_release_clause_copy_labels_capped_met_live_fee_and_shortfall() -> void:
	var snapshot := _snapshot("squad_depth")
	snapshot["finance"]["fee"] = 5_500_000
	snapshot["release_clause"] = {"amount": 5_500_000, "met": true, "capped": true}
	var capped := _raw_of(snapshot)
	assert_eq(MarketRationaleCopy.compact(capped, "Liverpool", 0, false),
		"Squad depth needed · Liverpool has 5 of 6 midfielders (best 72 OVR) · Capped at £5.5M release clause",
		"a capped clause did not explain the frozen fee")
	var capped_sections := MarketRationaleCopy.sections(capped, 0, "Liverpool")
	var player_lines: Array = (_section(capped_sections, "PLAYER") as Dictionary).get("lines", [])
	assert_true(str(player_lines[0]).contains(
		"Release clause %s" % MarketCurrency.format(5_500_000)),
		"the player block lost its release clause")
	assert_eq(str((_section(capped_sections, "FINANCES") as Dictionary).get("lines", [])[2]),
		"Fee was capped at the release clause", "the finance block lost its capped clause line")
	snapshot["finance"]["fee"] = 6_000_000
	snapshot["release_clause"] = {"amount": 5_500_000, "met": true, "capped": false}
	var met := _raw_of(snapshot)
	assert_true(MarketRationaleCopy.compact(met, "Liverpool", 0, false).ends_with(
		" · Release clause met (£5.5M)"), "a met clause was not called out")
	assert_eq(str((_section(MarketRationaleCopy.sections(met, 0, "Liverpool"),
		"FINANCES") as Dictionary).get("lines", [])[2]), "Fee meets the release clause",
		"the finance block lost its met clause line")
	snapshot["finance"]["fee"] = 5_000_000
	snapshot["release_clause"] = {"amount": 5_500_000, "met": false, "capped": false}
	var below := _raw_of(snapshot)
	assert_eq(MarketRationaleCopy.compact(below, "Liverpool", 0, false),
		"Squad depth needed · Liverpool has 5 of 6 midfielders (best 72 OVR)",
		"a fee below the clause invented a clause callout")
	var below_lines: Array = (_section(MarketRationaleCopy.sections(below, 0, "Liverpool"),
		"FINANCES") as Dictionary).get("lines", [])
	assert_eq(str(below_lines[2]), "Fee is £500K below the release clause",
		"the finance block lost its clause shortfall line")
	assert_eq(MarketRationaleCopy.compact(below, "Liverpool", 7_000_000, false),
		"Squad depth needed · Liverpool has 5 of 6 midfielders (best 72 OVR) · Release clause met (£5.5M)",
		"a raised live fee did not meet the frozen clause")
	var live_lines: Array = (_section(MarketRationaleCopy.sections(below, 7_000_000, "Liverpool"),
		"FINANCES") as Dictionary).get("lines", [])
	assert_true(str(live_lines[0]).contains("Current fee £7.0M"), "the raised fee was not labeled")
	assert_eq(str(live_lines[2]), "Fee meets the release clause",
		"the raised fee did not update the clause line")
	assert_eq(MarketRationaleCopy.compact(_raw_of(_snapshot("squad_depth")), "Liverpool", 0, true),
		"Squad depth needed · Liverpool has 5 of 6 midfielders (best 72 OVR) · Release clause met",
		"a legacy snapshot on an open war lost its clause callout")
	assert_eq(MarketRationaleCopy.compact(_raw_of(_snapshot("squad_depth")), "Liverpool", 0, false),
		"Squad depth needed · Liverpool has 5 of 6 midfielders (best 72 OVR)",
		"a snapshot without a clause invented clause text")


func test_the_war_bid_row_carries_clause_met_and_live_fee() -> void:
	var snapshot := _snapshot("squad_depth")
	snapshot["finance"]["fee"] = 5_500_000
	snapshot["release_clause"] = {"amount": 5_500_000, "met": true, "capped": true}
	var row := LeagueMarketWarView.bid_row({"id": "bid:c", "state": "active",
		"buyer_id": "ENG-LIV1", "fee": 7_000_000, "clause_met": 1,
		"rationale": _raw_of(snapshot)}, 0, true, true, 10_000_000)
	assert_eq(int(row.get("clause_met", 0)), 1, "the bid row lost its clause flag")
	assert_true(str(row.get("rationale", "")).ends_with(" · Release clause met (£5.5M)"),
		"the bid row did not read the live fee and clause flag")
	var legacy := LeagueMarketWarView.bid_row({"id": "bid:l", "state": "active",
		"buyer_id": "ENG-LIV1", "fee": 6_000_000, "clause_met": 1,
		"rationale": _raw_of(_snapshot("squad_depth"))}, 0, false, true, 10_000_000)
	assert_true(str(legacy.get("rationale", "")).ends_with(" · Release clause met"),
		"a legacy war bid lost its live clause callout")
	var cleared := LeagueMarketWarView.bid_row({"id": "bid:m", "state": "active",
		"buyer_id": "ENG-LIV1", "fee": 6_000_000, "clause_met": 0,
		"rationale": _raw_of(_snapshot("squad_depth"))}, 0, false, true, 10_000_000)
	assert_false(str(cleared.get("rationale", "")).contains("Release clause"),
		"a legacy war bid with no clause still showed clause copy")


func test_the_war_view_and_sheet_show_subtitle_rationale_toggle_and_breakdown() -> void:
	var season = _fresh("war_rationale_ui")
	var seller := _club(0)
	var buyer := _club(1)
	var rival := _club(2)
	var player := _player_at(seller)
	var raw_a := _raw("prospect", buyer, player, 6_000_000)
	var raw_b := _raw("squad_depth", rival, player, 7_500_000)
	var opened_war := MarketWars.open(season.save, buyer, player, _terms(player, 6_000_000, raw_a), DATE)
	assert_true(bool(opened_war.get("ok", false)), "the probe war did not open")
	var war_id := str(opened_war.get("war", ""))
	var joined := MarketWars.join(war_id, rival, _terms(player, 7_500_000, raw_b), DATE)
	assert_true(bool(joined.get("ok", false)), "the rival did not join the probe war")
	var bid_a := str(MarketWarRecords.active_bid(war_id, buyer).get("id", ""))
	var bid_b := str(MarketWarRecords.active_bid(war_id, rival).get("id", ""))
	var screen := TestRationaleScreen.new(season)
	screen.war_id = war_id
	var view := LeagueMarketWarView.war(screen)
	assert_eq(str(view.get("player_subtitle", "")), MarketRationaleCopy.subtitle(raw_a), "the war lost its player subtitle")
	assert_false(str(view.get("player_subtitle", "")).contains("POT 0"), "the subtitle printed an unavailable potential")
	var wire_a := MarketWarRecords.active_bid(war_id, buyer)
	var wire_b := MarketWarRecords.active_bid(war_id, rival)
	var compact_a := MarketRationaleCopy.compact(raw_a, LeagueMarketView.club_name(buyer),
		int(wire_a.get("fee", 0)), int(wire_a.get("clause_met", 0)) == 1)
	var compact_b := MarketRationaleCopy.compact(raw_b, LeagueMarketView.club_name(rival),
		int(wire_b.get("fee", 0)), int(wire_b.get("clause_met", 0)) == 1)
	var sheet := LeagueWarSheet.new()
	var items: Array = sheet.layout(Vector2(1600, 900), view)
	var subtitle := _note(items, str(view.get("player_subtitle", "")))
	assert_false(subtitle.is_empty(), "the wide sheet lost the player subtitle")
	var bubble_a := _bubble(items, bid_a)
	assert_false(bubble_a.is_empty(), "the wide sheet lost the buyer bubble")
	assert_eq(str(bubble_a.get("rationale", "")), compact_a, "the bid bubble lost the compact rationale")
	var rect_a: Rect2 = bubble_a["rect"]
	var extra := MarketBoardLayout.card_extra(compact_a, rect_a.size.x, true,
		str(bubble_a.get("note", "")))
	assert_almost_eq(rect_a.size.y, MarketBoardLayout.card_height(LeagueWarSheet.BUBBLE_H, false, extra), 0.01, "the bid bubble did not grow for its rationale")
	var toggle := _item_with_id(items, "war:rationale:" + bid_a)
	assert_false(toggle.is_empty(), "the wide sheet lost the inline scouting toggle")
	assert_eq(str(toggle.get("label", "")), "SCOUTING", "the toggle lost its label")
	assert_gte((toggle["rect"] as Rect2).size.x, 44.0, "the toggle is narrower than 44")
	assert_almost_eq((toggle["rect"] as Rect2).size.y, rect_a.size.y, 0.01, "the inline toggle does not match its card height")
	var force := _item_with_id(items, MarketMenu.ACT + "forcewar")
	var block := _item_with_id(items, MarketMenu.ACT + "blockwar")
	assert_false(force.is_empty(), "FORCE WINNER vanished from the open war")
	assert_false(block.is_empty(), "BLOCK WINDOW vanished from the open war")
	assert_true(LeagueMarketDoors.press(screen, "war:rationale:" + bid_a), "the scouting toggle door was refused")
	assert_eq(str(screen.state.war_rationale), bid_a, "the scouting toggle did not open")
	var opened_view := LeagueMarketWarView.war(screen)
	assert_eq(str(opened_view.get("rationale_open", "")), bid_a, "the war view lost its open rationale")
	var expanded: Array = sheet.layout(Vector2(1600, 900), opened_view)
	var panels := _items_of(expanded, "rationale")
	assert_eq(panels.size(), 1, "the open war showed the wrong number of panels")
	var panel: Dictionary = panels[0]
	assert_eq(str(panel.get("raw", "")), raw_a, "the war panel read the wrong snapshot")
	assert_eq(int(panel.get("current_fee", 0)), 6_000_000, "the panel lost the current fee")
	assert_eq(str(panel.get("club_name", "")), LeagueMarketView.club_name(buyer),
		"the panel lost the buyer name")
	var panel_rect: Rect2 = panel["rect"]
	assert_almost_eq(panel_rect.size.y, MarketRationalePanel.height_for(panel, panel_rect.size.x), 0.01, "the war panel height drifted from its section content")
	var expanded_toggle := _item_with_id(expanded, "war:rationale:" + bid_a)
	assert_eq(str(expanded_toggle.get("label", "")), "HIDE SCOUTING", "the toggle did not say HIDE SCOUTING")
	var force2 := _item_with_id(expanded, MarketMenu.ACT + "forcewar")
	var block2 := _item_with_id(expanded, MarketMenu.ACT + "blockwar")
	assert_false(force2.is_empty(), "FORCE WINNER vanished when the panel expanded")
	assert_false(block2.is_empty(), "BLOCK WINDOW vanished when the panel expanded")
	assert_false(panel_rect.intersects(force2["rect"] as Rect2), "the scouting panel overlaps FORCE WINNER")
	assert_false(panel_rect.intersects(block2["rect"] as Rect2), "the scouting panel overlaps BLOCK WINDOW")
	assert_true(LeagueMarketDoors.press(screen, "war:rationale:" + bid_b), "the second bid's toggle was refused")
	assert_eq(str(screen.state.war_rationale), bid_b, "the scouting toggle is not single-open")
	var second: Array = sheet.layout(Vector2(1600, 900), LeagueMarketWarView.war(screen))
	var second_panels := _items_of(second, "rationale")
	assert_eq(second_panels.size(), 1, "two panels expanded at once")
	assert_eq(str((second_panels[0] as Dictionary).get("raw", "")), raw_b, "the second panel read the first bid's snapshot")
	assert_true(LeagueMarketDoors.press(screen, "war:rationale:" + bid_b), "the second toggle did not close")
	assert_eq(str(screen.state.war_rationale), "", "the toggle did not collapse")
	screen.state.war_pick = bid_a
	screen.state.war_rationale = bid_a
	screen.refresh()
	LeagueMarketDoors.press(screen, "war:pick:" + bid_b)
	assert_eq(str(screen.state.war_rationale), "", "picking another bid left its breakdown open")
	assert_eq(str(screen.state.war_pick), bid_b, "picking another bid lost its selection")
	screen.state.war_rationale = bid_b
	screen.refresh()
	LeagueMarketDoors.press(screen, "war:pick:" + bid_b)
	assert_eq(str(screen.state.war_pick), "", "picking the same bid did not deselect it")
	assert_eq(str(screen.state.war_rationale), bid_b, "pressing the bid with its own breakdown open closed it")
	screen.state.war_pick = bid_b
	screen.state.war_rationale = bid_a
	screen.refresh()
	LeagueMarketDoors.press(screen, "war:rationale:" + bid_b)
	assert_eq(str(screen.state.war_pick), bid_b, "toggling a breakdown changed the selected bid")
	assert_eq(str(screen.state.war_rationale), bid_b, "the toggle did not open the breakdown")
	screen.state.clear_market()
	screen.state.war_rationale = bid_a
	screen.state.clear_market()
	assert_eq(str(screen.state.war_rationale), "", "leaving the war kept the panel open")

	var phone := TestRationaleScreen.new(season)
	phone.war_id = war_id
	phone.touch = true
	phone.state.war_rationale = bid_a
	var phone_view := LeagueMarketWarView.war(phone)
	var phone_items: Array = sheet.layout(Vector2(913, 411), phone_view)
	var phone_bubble := _bubble(phone_items, bid_a)
	var phone_toggle := _item_with_id(phone_items, "war:rationale:" + bid_a)
	assert_false(phone_toggle.is_empty(), "the phone sheet lost the scouting toggle")
	var phone_toggle_rect: Rect2 = phone_toggle["rect"]
	assert_gte(phone_toggle_rect.size.y, 44.0, "the phone scouting toggle is under 44 tall")
	assert_gte(phone_toggle_rect.position.y, (phone_bubble["rect"] as Rect2).end.y, "the phone toggle sits above its bid card")
	assert_eq(str(phone_toggle.get("label", "")), "HIDE SCOUTING BREAKDOWN", "the phone toggle lost its full label")
	var phone_force := _item_with_id(phone_items, MarketMenu.ACT + "forcewar")
	var phone_block := _item_with_id(phone_items, MarketMenu.ACT + "blockwar")
	assert_gte((phone_force["rect"] as Rect2).size.y, 44.0, "the phone FORCE WINNER target is under 44 tall")
	assert_gte((phone_block["rect"] as Rect2).size.y, 44.0, "the phone BLOCK WINDOW target is under 44 tall")
	var phone_panels := _items_of(phone_items, "rationale")
	assert_eq(phone_panels.size(), 1, "the phone sheet lost its scouting panel")
	assert_false((phone_panels[0]["rect"] as Rect2).intersects(phone_force["rect"] as Rect2), "the phone panel overlaps FORCE WINNER")
	assert_false((phone_panels[0]["rect"] as Rect2).intersects(phone_block["rect"] as Rect2), "the phone panel overlaps BLOCK WINDOW")

	var board: Control = sheet.body_board()
	add_child(board)
	sheet.settle(phone_items, Vector2(913, 411))
	var pooled := false
	for child in board.get_children():
		if child is MarketRationalePanel and (child as Control).visible:
			pooled = true
	assert_true(pooled, "the pooled panel did not paint")
	board.queue_free()


func test_a_settled_war_outcome_mirrors_the_winning_rationale_and_toggle() -> void:
	var season = _fresh("outcome_rationale_ui")
	var seller := _club(0)
	var buyer := _club(1)
	var player := _player_at(seller)
	var raw := _raw("squad_depth", buyer, player, 6_000_000)
	var opened_war := MarketWars.open(season.save, buyer, player, _terms(player, 6_000_000, raw), DATE)
	assert_true(bool(opened_war.get("ok", false)), "the settled probe war did not open")
	var war_id := str(opened_war.get("war", ""))
	var bid_id := str(MarketWarRecords.active_bid(war_id, buyer).get("id", ""))
	var before := MarketWarRecords.active_bid(war_id, buyer)
	var expected := MarketRationaleCopy.compact(raw, LeagueMarketView.club_name(buyer),
		int(before.get("fee", 0)), int(before.get("clause_met", 0)) == 1)
	PLDatabase.execute("UPDATE market_war SET state = 'settled', winner_bid_id = ? WHERE id = ?;",
		[bid_id, war_id])
	PLDatabase.execute("UPDATE market_bid SET state = 'won' WHERE id = ?;", [bid_id])
	var screen := TestRationaleScreen.new(season)
	screen.war_id = war_id
	var view := LeagueMarketWarView.war(screen)
	assert_eq(str(view.get("outcome_rationale", "")), expected, "the sold outcome lost its compact rationale")
	var sheet := LeagueWarSheet.new()
	var vp := Vector2(1600, 900)
	var items: Array = sheet.layout(vp, view)
	var outcome := _items_of(items, "outcome")
	assert_eq(outcome.size(), 1, "the sold outcome card vanished")
	var outcome_item: Dictionary = outcome[0]
	assert_eq(str(outcome_item.get("rationale", "")), expected, "the sold outcome card lost its rationale line")
	var deal_h: float = LeagueWarSheet.OPEN_DEAL_H
	var room := vp.x - SheetLane.MARGIN * 2.0 - MarketBoardLayout.PAD_X * 2.0
	var band := MarketBoardLayout.outcome_rationale_band(expected, room)
	assert_gt(band, 0.0, "the sold rationale band is empty")
	assert_almost_eq((outcome_item["rect"] as Rect2).size.y, MarketBoardLayout.outcome_height(true, false, deal_h, band), 0.01, "the sold outcome did not grow for its rationale")
	var winner_toggle := _item_with_id(items, "war:rationale:winner")
	assert_false(winner_toggle.is_empty(), "the sold outcome lost its buyer toggle")
	assert_eq(str(winner_toggle.get("label", "")), "BUYER SCOUTING BREAKDOWN", "the sold outcome toggle lost its label")
	assert_true(LeagueMarketDoors.press(screen, "war:rationale:winner"), "the buyer scouting toggle was refused")
	assert_eq(str(screen.state.war_rationale), "winner", "the winner toggle did not open")
	var expanded: Array = sheet.layout(vp, LeagueMarketWarView.war(screen))
	var panels := _items_of(expanded, "rationale")
	assert_eq(panels.size(), 1, "the sold outcome did not expand one panel")
	assert_eq(str((panels[0] as Dictionary).get("raw", "")), raw, "the sold panel read the wrong snapshot")
	var timeline := items_after(expanded, "TIMELINE")
	assert_false(timeline.is_empty(), "the sold outcome lost its timeline")
	assert_gte((timeline["rect"] as Rect2).position.y, (panels[0]["rect"] as Rect2).end.y, "the timeline overlaps the sold scouting panel")

	PLDatabase.execute("UPDATE market_war SET state = 'open', winner_bid_id = '' WHERE id = ?;",
		[war_id])
	PLDatabase.execute("UPDATE market_bid SET state = 'active' WHERE id = ?;", [bid_id])
	var legacy_player := _player_at(_club(3))
	var legacy_war := MarketWars.open(season.save, buyer, legacy_player, _war_terms_plain(legacy_player), DATE)
	assert_true(bool(legacy_war.get("ok", false)), "the legacy probe war did not open")
	var legacy_war_id := str(legacy_war.get("war", ""))
	PLDatabase.execute("UPDATE market_war SET state = 'settled', winner_bid_id = (SELECT id "
		+ "FROM market_bid WHERE war_id = ? ORDER BY id LIMIT 1) WHERE id = ?;",
		[legacy_war_id, legacy_war_id])
	var legacy_screen := TestRationaleScreen.new(season)
	legacy_screen.war_id = legacy_war_id
	var legacy := LeagueMarketWarView.war(legacy_screen)
	assert_eq(str(legacy.get("outcome_rationale", "")), "", "a legacy settled war read rationale copy")
	var legacy_items: Array = sheet.layout(vp, legacy)
	var legacy_outcome: Array = _items_of(legacy_items, "outcome")
	assert_eq(legacy_outcome.size(), 1, "the legacy settled outcome vanished")
	assert_almost_eq(((legacy_outcome[0] as Dictionary)["rect"] as Rect2).size.y, MarketBoardLayout.outcome_height(true, false, deal_h), 0.01, "a legacy settled outcome changed its height")
	assert_true(_item_with_id(legacy_items, "war:rationale:winner").is_empty(), "a legacy settled war rendered a scouting toggle")
	assert_true(_items_of(legacy_items, "rationale").is_empty(), "a legacy settled war rendered scouting panels")


func test_legacy_wars_fall_back_to_a_player_subtitle_and_keep_legacy_heights() -> void:
	var season = _fresh("legacy_war_ui")
	var seller := _club(0)
	var buyer := _club(1)
	var player := _player_at(seller)
	var opened_war := MarketWars.open(season.save, buyer, player, _war_terms_plain(player), DATE)
	assert_true(bool(opened_war.get("ok", false)), "the legacy war did not open")
	var war_id := str(opened_war.get("war", ""))
	var screen := TestRationaleScreen.new(season)
	screen.war_id = war_id
	var view := LeagueMarketWarView.war(screen)
	assert_true(str(view.get("player_subtitle", "")).begins_with("CM") or str(view.get("player_subtitle", "")).contains(" · AGE "), "the legacy war showed no player subtitle")
	var sheet := LeagueWarSheet.new()
	var items: Array = sheet.layout(Vector2(1600, 900), view)
	var bubble := _bubble(items, str(MarketWarRecords.active_bid(war_id, buyer).get("id", "")))
	assert_false(bubble.is_empty(), "the legacy war lost its bubble")
	assert_eq(str(bubble.get("rationale", "")), "", "a legacy bid showed rationale copy")
	var bubble_rect: Rect2 = bubble["rect"]
	var bubble_extra := MarketBoardLayout.card_extra(str(bubble.get("rationale", "")),
		bubble_rect.size.x, bool(bubble.get("pickable", false)), str(bubble.get("note", "")))
	assert_almost_eq(bubble_rect.size.y,
		MarketBoardLayout.card_height(LeagueWarSheet.BUBBLE_H, false, bubble_extra), 0.01,
		"a legacy bid card changed its height")
	assert_true(_items_of(items, "rationale").is_empty(), "a legacy war rendered a scouting panel")
	for item in items:
		if str((item as Dictionary).get("id", "")).begins_with("war:rationale:"):
			assert_true(false, "a legacy war rendered a scouting toggle")


func test_the_deal_inspector_briefing_and_scouting_breakdown_toggle() -> void:
	var season = _fresh("deal_rationale_ui")
	var seller := _club(0)
	var buyer := _club(1)
	var player := _player_at(seller)
	var raw := _raw("squad_depth", buyer, player, 5_000_000)
	var buyer_name := LeagueMarketView.club_name(buyer)
	var compact := MarketRationaleCopy.compact(raw, buyer_name, 5_000_000, false)
	var deal_id := TestRationaleScreen.sign_deal(season.save, seller, buyer, player, raw, DATE)
	assert_true(deal_id != "", "the probe deal did not sign")
	var screen := TestRationaleScreen.new(season)
	screen.deal_id = deal_id
	var view := LeagueMarketDealView.deal(screen)
	assert_eq(str(view.get("state", "")), "signed", "the probe deal did not sign")
	assert_eq(str(view.get("rationale_raw", "")), raw, "the deal view lost its rationale")
	assert_eq(str(view.get("rationale", "")), compact, "the deal view lost its compact copy")
	assert_eq(int(view.get("fee", 0)), 5_000_000, "the deal view lost its fee")
	assert_eq(str(view.get("player_subtitle", "")), MarketRationaleCopy.subtitle(raw),
		"the deal view lost its player subtitle")
	assert_eq(str(view.get("briefing_rationale", "")), "Why %s moved: %s." % [buyer_name, compact], "the briefing rationale drifted")
	var sheet := LeagueDealSheet.new()
	var vp := Vector2(1600, 900)
	var items: Array = sheet.layout(vp, view)
	assert_false(_note(items, str(view.get("player_subtitle", ""))).is_empty(),
		"the deal inspector lost its player subtitle")
	assert_false(_note(items, str(view.get("briefing_rationale", ""))).is_empty(), "the deal briefing did not show the buyer rationale")
	var toggle := _item_with_id(items, "deal:rationale")
	assert_false(toggle.is_empty(), "the deal inspector lost its scouting toggle")
	assert_eq(str(toggle.get("label", "")), "SCOUTING BREAKDOWN", "the deal scouting toggle lost its label")
	assert_true(_items_of(items, "rationale").is_empty(), "a collapsed deal showed its scouting panel")
	assert_true(LeagueMarketDoors.press(screen, "deal:rationale"), "the deal scouting toggle was refused")
	assert_true(bool(LeagueMarketDealView.deal(screen).get("rationale_open", false)), "the deal scouting toggle did not open")
	var opened: Array = sheet.layout(vp, LeagueMarketDealView.deal(screen))
	var panels := _items_of(opened, "rationale")
	assert_eq(panels.size(), 1, "the deal inspector did not expand one panel")
	var panel: Dictionary = panels[0]
	assert_eq(str(panel.get("raw", "")), raw, "the deal panel read the wrong snapshot")
	assert_eq(int(panel.get("current_fee", 0)), 5_000_000, "the deal panel lost the deal fee")
	assert_eq(str(panel.get("club_name", "")), buyer_name, "the deal panel lost the buyer name")
	var panel_rect: Rect2 = panel["rect"]
	assert_almost_eq(panel_rect.size.y, MarketRationalePanel.height_for(panel, panel_rect.size.x), 0.01, "the deal panel height drifted from its section content")
	var open_toggle := _item_with_id(opened, "deal:rationale")
	assert_eq(str(open_toggle.get("label", "")), "HIDE SCOUTING BREAKDOWN", "the open deal toggle lost its hide label")
	assert_lt((open_toggle["rect"] as Rect2).position.y, panel_rect.position.y, "the deal panel sits above its toggle")
	var details := _item_with_id(opened, "deal:details")
	assert_gte((details["rect"] as Rect2).position.y, panel_rect.end.y, "the deal panel overlaps DETAILS")
	assert_true(LeagueMarketDoors.press(screen, "deal:details"), "DETAILS was refused")
	var both := LeagueMarketDealView.deal(screen)
	assert_true(bool(both.get("details", false)), "DETAILS did not open")
	assert_true(bool(both.get("rationale_open", false)), "DETAILS collapsed the scouting panel")
	assert_true(LeagueMarketDoors.press(screen, "deal:rationale"), "the toggle did not close")
	var closed := LeagueMarketDealView.deal(screen)
	assert_false(bool(closed.get("rationale_open", true)), "the scouting panel did not close")
	assert_true(bool(closed.get("details", false)), "closing scouting closed DETAILS")
	assert_true(_items_of(sheet.layout(vp, closed), "rationale").is_empty(), "a collapsed deal still rendered a scouting panel")

	var phone_items: Array = sheet.layout(Vector2(913, 411), LeagueMarketDealView.deal(screen))
	var phone_toggle := _item_with_id(phone_items, "deal:rationale")
	assert_gte((phone_toggle["rect"] as Rect2).size.y, 44.0, "the phone scouting toggle is under 44 tall")

	var empty_checks: Dictionary = LeagueMarketDealView.deal(screen).duplicate(true)
	empty_checks["checks"] = []
	empty_checks["rationale_open"] = false
	var empty_items: Array = sheet.layout(vp, empty_checks)
	assert_false(_item_with_id(empty_items, "deal:rationale").is_empty(), "a deal with no compliance rows lost its scouting toggle")

	var legacy_player := _player_at(_club(2))
	var legacy := TestRationaleScreen.sign_deal(season.save, _club(2), _club(3), legacy_player, "", DATE)
	assert_true(legacy != "", "the legacy probe deal did not sign")
	var legacy_screen := TestRationaleScreen.new(season)
	legacy_screen.deal_id = legacy
	var legacy_view := LeagueMarketDealView.deal(legacy_screen)
	assert_eq(str(legacy_view.get("rationale_raw", "")), "", "a legacy deal carried a rationale")
	assert_eq(str(legacy_view.get("briefing_rationale", "")), "", "a legacy deal showed a briefing rationale")
	assert_false(str(legacy_view.get("player_subtitle", "")).is_empty(),
		"a legacy deal showed no player subtitle")
	var legacy_items: Array = sheet.layout(vp, legacy_view)
	assert_true(_item_with_id(legacy_items, "deal:rationale").is_empty(), "a legacy deal rendered a scouting toggle")
	assert_true(_items_of(legacy_items, "rationale").is_empty(), "a legacy deal rendered a scouting panel")
	for item in legacy_items:
		if str((item as Dictionary).get("kind", "")) == "note":
			assert_false(str((item as Dictionary).get("label", "")).begins_with("Why "), "a legacy deal painted a reason line")


func _war_terms_plain(player_id: String) -> Dictionary:
	return {"kind": "permanent", "fee": 6_000_000, "wage": _wage(player_id), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}


func items_after(items: Array, caption: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "caption" \
				and str((item as Dictionary).get("label", "")) == caption:
			return item
	return {}


func test_interest_news_saga_context_and_cards_render_the_buyer_rationale() -> void:
	var season = _fresh("saga_rationale_ui")
	var seller := _club(0)
	var buyer := _club(1)
	var player := _player_at(seller)
	var raw_war := _raw("squad_depth", buyer, player, 6_000_000)
	var opened_war := MarketWars.open(season.save, buyer, player, _terms(player, 6_000_000, raw_war), DATE)
	assert_true(bool(opened_war.get("ok", false)), "the saga probe war did not open")
	var war_id := str(opened_war.get("war", ""))
	var war_context := LeagueInterestEvent.saga_context(["war|" + war_id])
	var war_row: Dictionary = (war_context.get("wars", {}) as Dictionary).get(war_id, {})
	assert_eq(str(war_row.get("rationale", "")), raw_war, "the saga context did not project the active bid rationale")
	assert_true(war_row.has("fee"), "the saga context war query lost its fee column")
	var deal_raw := _raw("quality_upgrade", buyer, player, 5_000_000)
	var deal_id := TestRationaleScreen.sign_deal(season.save, seller, buyer, player, deal_raw, DATE)
	assert_true(deal_id != "", "the saga probe deal did not sign")
	var deal_context := LeagueInterestEvent.saga_context(["deal|" + deal_id])
	var deal_row: Dictionary = (deal_context.get("deals", {}) as Dictionary).get(deal_id, {})
	assert_eq(str(deal_row.get("rationale", "")), deal_raw, "the saga context did not read the deal rationale")
	var context := {"deals": {deal_id: deal_row},
		"wars": {war_id: {"from_club_id": seller, "buyer_id": buyer,
			"resolved_player_id": player, "rationale": raw_war, "fee": 6_000_000}},
		"clubs": {seller: "Oxford United", buyer: "Barcelona"},
		"players": {player: "Alexander Reid"}}
	var rows := [{"id": 1, "club_id": buyer, "other_club_id": seller, "player_id": player,
		"club_name": "Barcelona", "other_name": "Oxford United", "player_name": "Alexander Reid",
		"subkind": "signed", "date": DATE, "payload": "{\"detail\":\"\"}", "viewed": 0}]
	var cards := LeagueInterestNewsSagas.build({"deal|%s" % deal_id: rows}, context)
	assert_eq(cards.size(), 1, "the saga builder lost the deal card")
	var card: Dictionary = cards[0]
	var deal_expected := MarketRationaleCopy.compact(deal_raw, "Barcelona",
		int(deal_row.get("fee", 0)), false)
	assert_eq(str(card.get("rationale", "")), deal_expected, "the transfer saga card lost the buyer rationale line")
	var war_cards := LeagueInterestNewsSagas.build({"war|%s" % war_id: rows}, context)
	var war_expected := MarketRationaleCopy.compact(raw_war, "Barcelona", 6_000_000, false)
	assert_eq(str((war_cards[0] as Dictionary).get("rationale", "")), war_expected, "the war saga card lost the rationale line")
	var legacy_context := context.duplicate(true)
	(legacy_context["deals"] as Dictionary)[deal_id]["rationale"] = ""
	var legacy_cards := LeagueInterestNewsSagas.build({"deal|%s" % deal_id: rows}, legacy_context)
	assert_eq(str((legacy_cards[0] as Dictionary).get("rationale", "")), "", "a legacy saga card rendered rationale copy")
	var card_width := 360.0
	var without := (card as Dictionary).duplicate(true)
	without["rationale"] = ""
	var grew := InterestNewsGeometry.measure_saga(card, card_width) \
		- InterestNewsGeometry.measure_saga(without, card_width)
	var lines := WikiWrap.lines(UiTypography.font(InterestNewsGeometry.DETAIL_SIZE),
		str(card["rationale"]), UiTypography.size(InterestNewsGeometry.DETAIL_SIZE),
		maxf(card_width - InterestNewsGeometry.EDGE - InterestNewsGeometry.INSET, 80.0))
	assert_almost_eq(grew, InterestNewsGeometry.CLEAR_AIR
		+ float(lines) * InterestNewsGeometry.rationale_line(), 0.01,
		"the saga card did not grow by the exact wrapped rationale height")
	assert_eq(InterestNewsGeometry.measure_saga(without, card_width), InterestNewsGeometry.measure_saga(legacy_cards[0], card_width), "a legacy saga card changed its measured height")
	var node := InterestNewsCard.new()
	node.size = Vector2(card_width, InterestNewsGeometry.measure_saga(card, card_width))
	node.show_event(card)
	var label := node.get_node("Rationale") as Label
	var rule := node.get_node("Rule") as ColorRect
	assert_true(label.visible, "the saga card did not show its rationale label")
	assert_eq(label.text, str(card["rationale"]), "the saga card lost its rationale text")
	assert_lte(label.position.y + label.size.y, rule.position.y + 0.01, "the rationale text overlaps the saga divider")
	var legacy_node := InterestNewsCard.new()
	legacy_node.size = Vector2(card_width,
		InterestNewsGeometry.measure_saga(legacy_cards[0], card_width))
	legacy_node.show_event(legacy_cards[0])
	assert_false((legacy_node.get_node("Rationale") as Label).visible, "a legacy saga card showed a rationale label")
	node.free()
	legacy_node.free()


func test_a_shed_target_attributes_the_depth_count_to_the_buyer() -> void:
	var snap := _snapshot("shed_target")
	var group: Dictionary = snap["buyer_group"]
	group["depth"] = 6
	group["required"] = 8
	group["group"] = "DEF"
	assert_eq(MarketRationaleCopy.compact(_raw_of(snap)),
		"Listed target · Seller marked the player available · Buyer has 6 of 8 defenders (best 72 OVR)",
		"the shed target attached the buyer's depth to the seller")
	var sections := MarketRationaleCopy.sections(_raw_of(snap))
	assert_true(_section(sections, "WHY").is_empty(),
		"the shed target still repeated its compact line under WHY")
	var buyer := _section(sections, "BUYER DEFENDERS")
	assert_false(buyer.is_empty(), "the shed target lost its spelled-out buyer heading")
	var buyer_lines: Array = buyer.get("lines", [])
	assert_true(str(buyer_lines[0]).contains("The buyer has 6 of 8 defenders"),
		"the buyer section lost its depth count")
	assert_true(str(buyer_lines[0]).contains("Best defender 72 OVR"),
		"the buyer section lost its singular best rating")
	group["required"] = 0
	assert_eq(MarketRationaleCopy.compact(_raw_of(snap)),
		"Listed target · Seller marked the player available", "a zero required printed 0 of 0")
	group["required"] = 8
	group["group"] = "UNKNOWN"
	assert_eq(MarketRationaleCopy.compact(_raw_of(snap)),
		"Listed target · Seller marked the player available · Buyer has 6 of 8 players (best 72 OVR)",
		"an unknown group lost the players fallback")
	var legacy := "{\"v\":1,\"track\":\"shed_target\",\"player\":{\"pos\":\"CB\",\"group\":\"DEF\",\"age\":24,\"ovr\":74,\"pot\":82,\"value\":12000000,\"ask\":0,\"listed\":true},\"buyer_group\":{\"group\":\"DEF\",\"depth\":6,\"required\":8,\"best_ovr\":78,\"league_median\":78,\"severity\":0.1,\"incumbents\":[]},\"finance\":{\"budget_before\":40000000,\"fee\":5500000,\"budget_share_pct\":14,\"wage_room_before\":6240000,\"weekly_wage\":80000}}"
	assert_eq(MarketRationaleCopy.compact(legacy),
		"Listed target · Seller marked the player available · Buyer has 6 of 8 defenders (best 78 OVR)",
		"a legacy v1 shed target rendered the old wording")
	assert_true(_section(MarketRationaleCopy.sections(legacy), "WHY").is_empty(),
		"a legacy v1 shed target trigger kept the count")


func test_a_shed_target_surface_copy_names_the_buying_club() -> void:
	var season = _fresh("shed_surface_copy")
	var seller := _club(0)
	var buyer := _club(1)
	var player := _player_at(seller)
	var buyer_name := LeagueMarketView.club_name(buyer)
	var raw := _raw("shed_target", buyer, player, 6_000_000)
	var opened_war := MarketWars.open(season.save, buyer, player, _terms(player, 6_000_000, raw), DATE)
	assert_true(bool(opened_war.get("ok", false)), "the shed target probe war did not open")
	var war_id := str(opened_war.get("war", ""))
	var wire := MarketWarRecords.active_bid(war_id, buyer)
	var bid_id := str(wire.get("id", ""))
	var expected := MarketRationaleCopy.compact(raw, buyer_name, int(wire.get("fee", 0)),
		int(wire.get("clause_met", 0)) == 1)
	assert_true(expected.begins_with(
		"Listed target · Seller marked the player available · %s has " % buyer_name),
		"the shed target copy lost the buyer attribution")
	var screen := TestRationaleScreen.new(season)
	screen.war_id = war_id
	var view := LeagueMarketWarView.war(screen)
	var sheet := LeagueWarSheet.new()
	var items: Array = sheet.layout(Vector2(1600, 900), view)
	var bubble := _bubble(items, bid_id)
	assert_eq(str(bubble.get("rationale", "")), expected, "the bid bubble lost the buyer attribution")
	var rest_view := view.duplicate(true)
	(rest_view["rest"] as Array).append((rest_view["bids"] as Array)[0])
	rest_view["more"] = true
	var rest_items: Array = sheet.layout(Vector2(1600, 900), rest_view)
	var bid_rows := _items_of(rest_items, "bid")
	assert_gte(bid_rows.size(), 1, "the sheet lost its ALL BIDS rows")
	assert_eq(str((bid_rows[0] as Dictionary).get("rationale", "")), expected,
		"the ALL BIDS row lost the buyer attribution")
	PLDatabase.execute("UPDATE market_war SET state = 'settled', winner_bid_id = ? WHERE id = ?;",
		[bid_id, war_id])
	PLDatabase.execute("UPDATE market_bid SET state = 'won' WHERE id = ?;", [bid_id])
	var outcome_view := LeagueMarketWarView.war(screen)
	assert_eq(str(outcome_view.get("outcome_rationale", "")), expected,
		"the settled outcome lost the buyer attribution")
	var deal_id := TestRationaleScreen.sign_deal(season.save, seller, buyer, player, raw, DATE)
	assert_true(deal_id != "", "the shed target probe deal did not sign")
	var deal_screen := TestRationaleScreen.new(season)
	deal_screen.deal_id = deal_id
	var deal_view := LeagueMarketDealView.deal(deal_screen)
	var deal_expected := MarketRationaleCopy.compact(raw, buyer_name, 6_000_000, false)
	assert_true(str(deal_view.get("briefing_rationale", "")).ends_with(deal_expected + "."),
		"the deal briefing lost the buyer attribution")
	var context := {"deals": {}, "wars": {war_id: {"from_club_id": seller, "buyer_id": buyer,
		"resolved_player_id": player, "rationale": raw, "fee": int(wire.get("fee", 0)),
		"clause_met": int(wire.get("clause_met", 0))}},
		"clubs": {seller: "Real Betis", buyer: "Liverpool"}, "players": {player: "Natan"}}
	var rows := [{"id": 1, "club_id": buyer, "other_club_id": seller, "player_id": player,
		"club_name": "Liverpool", "other_name": "Real Betis", "player_name": "Natan",
		"subkind": "signed", "date": DATE, "payload": "{\"detail\":\"\"}", "viewed": 0}]
	var cards := LeagueInterestNewsSagas.build({"war|%s" % war_id: rows}, context)
	assert_eq(cards.size(), 1, "the shed target saga builder lost the card")
	var saga_expected := MarketRationaleCopy.compact(raw, "Liverpool",
		int(wire.get("fee", 0)), int(wire.get("clause_met", 0)) == 1)
	assert_eq(str((cards[0] as Dictionary).get("rationale", "")), saga_expected,
		"the news saga card lost the buyer attribution")


func test_the_scouting_panel_renders_four_sections_as_controls() -> void:
	var raw := _raw_of(_snapshot("prospect"))
	var item := {"raw": raw, "current_fee": 70_000_000, "club_name": "Liverpool"}
	for width in [900.0, 360.0]:
		var height := MarketRationalePanel.height_for(item, width)
		assert_gt(height, 0.0, "the scouting panel measured no height at %s" % str(width))
		var panel := MarketRationalePanel.new()
		panel.apply(Rect2(0, 0, width, height), item)
		var headings: Array = []
		var bodies: Array = []
		for child in panel.get_children():
			if not (child is Label) or not (child as Label).visible:
				continue
			var label := child as Label
			if str(label.name).begins_with("Heading"):
				headings.append(label.text)
			elif str(label.name).begins_with("Body"):
				bodies.append(label.text)
		assert_eq(headings, ["WHY", "PLAYER", "BUYER MIDFIELDERS", "FINANCES"], "the scouting panel lost a section heading at %s" % str(width))
		assert_eq(bodies.size(), 4, "the scouting panel lost a section body at %s" % str(width))
		assert_true(str(bodies[0]).contains("Scouting source: Transfer corridor (1.5x weight)"), "the panel WHY lost its scouting source")
		assert_true(str(bodies[1]).contains("Player value %s" % MarketCurrency.format(45_000_000)), "the panel PLAYER lost its labeled value")
		assert_true(str(bodies[1]).contains("Asking price %s" % MarketCurrency.format(51_500_000)), "the panel PLAYER lost its asking price")
		assert_true(str(bodies[2]).contains("Liverpool has 7 of 6 midfielders"), "the panel buyer block lost its attribution")
		assert_true(str(bodies[2]).contains("Pedri (CM, age 23, 88 OVR)"), "the panel buyer block lost its incumbents")
		assert_true(str(bodies[3]).contains("Current fee %s" % MarketCurrency.format(70_000_000)), "the panel lost the raised fee")
		panel.free()
	var none := MarketRationalePanel.new()
	none.apply(Rect2(0, 0, 400, 100), {"raw": "{}", "current_fee": 0})
	assert_false(none.visible, "an empty rationale showed a scouting panel")
	assert_eq(MarketRationalePanel.height_for({"raw": "{}", "current_fee": 0}, 400.0), 0.0, "an empty rationale measured a panel height")
	none.free()


func _pricing(base_snap: Dictionary, factors: Array, base_value: int,
		potential_mult: float) -> String:
	var snap := base_snap.duplicate(true)
	snap["pricing"] = {"base_value": base_value, "potential_mult": potential_mult,
		"ask_mult": 1.0, "refusal_floor": 0, "factors": factors}
	return _raw_of(snap)


func _priced(track: String, buyer: String, player: String, fee: int,
		factors: Array) -> String:
	var canonical: Array = []
	for code in MarketRationaleCopy.PRICING_FACTORS:
		if factors.has(code):
			canonical.append(code)
	return _raw(track, buyer, player, fee, {"pricing": {"factors": canonical}})


func test_potential_premium_clause_and_player_value_note_use_base_value() -> void:
	var raw := _pricing(_snapshot("prospect"), ["homegrown_prospect"], 30_000_000, 1.4)
	var clause := "(includes youth potential; base %s)" % MarketCurrency.format(30_000_000)
	assert_eq(MarketRationaleCopy.potential_premium_clause(raw), clause,
		"the youth potential clause lost the base value")
	var flat := _pricing(_snapshot("prospect"), ["homegrown_prospect"], 30_000_000, 1.0)
	assert_eq(MarketRationaleCopy.potential_premium_clause(flat), "",
		"a flat potential multiplier still painted a clause")
	var equal_base := _pricing(_snapshot("prospect"), ["homegrown_prospect"], 45_000_000, 1.4)
	assert_eq(MarketRationaleCopy.potential_premium_clause(equal_base), "",
		"a base value equal to the valuation still painted a clause")
	assert_eq(MarketRationaleCopy.potential_premium_clause(_raw_of(_snapshot("prospect"))), "",
		"a legacy snapshot painted a youth potential clause")
	var breakdown := {"has_potential_premium": true, "base_value": 30_000_000,
		"value": 45_000_000}
	var note := "Includes high-potential youth premium (base value %s) · wage ask reflects current rating." \
		% MarketCurrency.format(30_000_000)
	assert_eq(MarketRationaleCopy.player_value_note(breakdown), note,
		"the player value note drifted")
	assert_eq(MarketRationaleCopy.player_value_note({"has_potential_premium": false,
		"base_value": 30_000_000, "value": 45_000_000}), "",
		"a non-premium breakdown painted a player value note")
	assert_eq(MarketRationaleCopy.player_value_note({"has_potential_premium": true,
		"base_value": 45_000_000, "value": 45_000_000}), "",
		"a zero-premium breakdown painted a player value note")
	assert_eq(MarketRationaleCopy.player_value_note({}), "",
		"an empty breakdown painted a player value note")


func test_pricing_helpers_read_canonical_plain_english_and_ignore_malformed_codes() -> void:
	assert_eq(MarketRationaleCopy.pricing_factor_label("homegrown_prospect"),
		"Prized homegrown prospect", "the homegrown factor label drifted")
	assert_eq(MarketRationaleCopy.pricing_factor_label("nonsense"), "",
		"an unknown factor code painted a label")
	var raw := _pricing(_snapshot("prospect"),
		["domestic_rival", "key_star", "bogus", 42, "", "prized_prospect",
			"homegrown_prospect", "homegrown_prospect"], 30_000_000, 1.4)
	assert_eq(Array(MarketRationaleCopy.pricing_reasons(raw)),
		["Prized homegrown prospect", "Key first-XI player",
			"Direct domestic rival premium"],
		"the pricing reasons lost their canonical plain English")
	assert_eq(Array(MarketRationaleCopy.pricing_reasons(raw, false)),
		["Prized homegrown prospect", "Key first-XI player"],
		"the seller-only pricing reasons kept the rival premium")
	assert_eq(MarketRationaleCopy.pricing_reason_line(raw),
		"Prized homegrown prospect · Key first-XI player · Direct domestic rival premium",
		"the pricing reason line drifted")
	assert_eq(MarketRationaleCopy.pricing_reason_line(raw, false),
		"Prized homegrown prospect · Key first-XI player",
		"the seller-only pricing reason line drifted")
	var legacy := _raw_of(_snapshot("prospect"))
	assert_eq(Array(MarketRationaleCopy.pricing_reasons(legacy)), [],
		"a legacy snapshot claimed pricing factors")
	assert_eq(MarketRationaleCopy.pricing_reason_line(legacy), "",
		"a legacy snapshot claimed a pricing reason line")
	assert_eq(MarketRationaleCopy.pricing_reason_line("not json"), "",
		"malformed JSON claimed a pricing reason line")
	var bad_factors := _snapshot("prospect")
	bad_factors["pricing"] = {"factors": "key_star"}
	assert_eq(Array(MarketRationaleCopy.pricing_reasons(_raw_of(bad_factors))), [],
		"a string factors field claimed pricing reasons")
	var bad_version := _snapshot("prospect")
	bad_version["v"] = 2
	bad_version["pricing"] = {"factors": ["key_star"]}
	assert_eq(Array(MarketRationaleCopy.pricing_reasons(_raw_of(bad_version))), [],
		"a non-v1 snapshot claimed pricing reasons")
	var raw_a := _pricing(_snapshot("prospect"), ["key_star", "domestic_rival"],
		30_000_000, 1.4)
	var raw_b := _pricing(_snapshot("squad_depth"),
		["wealthy_seller", "prized_prospect", "domestic_rival"], 30_000_000, 1.4)
	var raw_c := _pricing(_snapshot("shed_target"), ["homegrown_prospect"],
		30_000_000, 1.4)
	assert_eq(MarketRationaleCopy.war_seller_reasons([raw_a, raw_b, raw_c]),
		"Prized homegrown prospect · Key first-XI player · Wealthy seller — no pressure to sell",
		"the war seller reasons lost their canonical collapsed wording")
	assert_eq(MarketRationaleCopy.war_seller_reasons(["", "{}", "not json"]), "",
		"a legacy war claimed seller reasons")


func test_scouting_breakdown_player_section_shows_potential_base_and_asking_reasons() -> void:
	var raw := _pricing(_snapshot("prospect"),
		["key_star", "domestic_rival", "homegrown_prospect"], 30_000_000, 1.4)
	var sections := MarketRationaleCopy.sections(raw)
	assert_eq(sections.size(), 4, "the scouting breakdown lost a section")
	var player_section: Dictionary = sections[1]
	assert_eq(str(player_section.get("heading", "")), "PLAYER",
		"the second scouting section is not PLAYER")
	var lines: Array = player_section.get("lines", [])
	assert_eq(lines.size(), 2, "the scouting PLAYER section lost its pricing line")
	var expected_value := "Player value %s (includes youth potential; base %s)" % [
		MarketCurrency.format(45_000_000), MarketCurrency.format(30_000_000)]
	assert_true(str(lines[0]).contains(expected_value),
		"the scouting PLAYER section lost the potential base value")
	assert_eq(str(lines[1]),
		"Seller asking-price reasons: Prized homegrown prospect · Key first-XI player · Direct domestic rival premium",
		"the scouting PLAYER section lost the asking reasons")
	var legacy: Array = MarketRationaleCopy.sections(_raw_of(_snapshot("prospect")))
	var legacy_lines: Array = (legacy[1] as Dictionary).get("lines", [])
	assert_eq(legacy_lines.size(), 1, "a legacy snapshot claimed pricing lines")
	assert_false(str(legacy_lines[0]).contains("includes youth potential"),
		"a legacy snapshot claimed a youth premium")
	var panel := MarketRationalePanel.new()
	panel.apply(Rect2(0, 0, 900, MarketRationalePanel.height_for(
		{"raw": raw, "current_fee": 70_000_000}, 900.0)),
		{"raw": raw, "current_fee": 70_000_000})
	var body := ""
	for child in panel.get_children():
		if child is Label and (child as Label).visible \
				and str((child as Label).name).begins_with("Body1"):
			body = (child as Label).text
	assert_true(body.contains("includes youth potential"),
		"the scouting panel PLAYER body lost the youth premium clause")
	assert_true(body.contains("Seller asking-price reasons:"),
		"the scouting panel PLAYER body lost the seller asking reasons")
	panel.free()


func test_war_sheet_seller_card_shows_seller_reasons_and_grows_without_clipping() -> void:
	var season = _fresh("war_seller_reasons_ui")
	var seller := _club(0)
	var buyer := _club(1)
	var player := _player_at(seller)
	var raw := _priced("squad_depth", buyer, player, 6_000_000,
		["homegrown_prospect", "prized_prospect", "key_star", "wealthy_seller",
			"domestic_rival"])
	var opened_war := MarketWars.open(season.save, buyer, player,
		_terms(player, 6_000_000, raw), DATE)
	assert_true(bool(opened_war.get("ok", false)), "the seller reasons probe war did not open")
	var war_id := str(opened_war.get("war", ""))
	var screen := TestRationaleScreen.new(season)
	screen.war_id = war_id
	var view := LeagueMarketWarView.war(screen)
	var expected := "Prized homegrown prospect · Key first-XI player · Wealthy seller — no pressure to sell"
	assert_eq(str(view.get("seller_reasons", "")), expected,
		"the war view lost the buyer-agnostic seller reasons")
	assert_false(str(view.get("seller_reasons", "")).contains("Direct domestic rival premium"),
		"the war seller card leaked the buyer-specific rival premium")
	var sheet := LeagueWarSheet.new()
	for vp in [Vector2(1600, 900), Vector2(360, 640)]:
		var items: Array = sheet.layout(vp, view)
		var sellers := _items_of(items, "seller")
		assert_eq(sellers.size(), 1, "the seller card vanished at %s" % str(vp))
		var seller_item: Dictionary = sellers[0]
		assert_eq(str(seller_item.get("rationale", "")), expected,
			"the seller card lost its reasons")
		var seller_rect: Rect2 = seller_item["rect"]
		var extra: float = MarketBoardLayout.card_extra(expected, seller_rect.size.x, false)
		assert_gt(extra, 0.0, "the seller card reasons measured no extra height")
		assert_almost_eq(seller_rect.size.y,
			MarketBoardLayout.card_height(LeagueWarSheet.SELLER_H, false, extra), 0.01,
			"the seller card height drifted from its reasons")
		assert_gt(seller_rect.size.y,
			MarketBoardLayout.card_height(LeagueWarSheet.SELLER_H, false),
			"the seller card did not grow for its reasons")


func test_deal_briefing_shows_wrapped_seller_pricing_reasons() -> void:
	var season = _fresh("deal_pricing_ui")
	var seller := _club(0)
	var buyer := _club(1)
	var player := _player_at(seller)
	var raw := _priced("squad_depth", buyer, player, 5_000_000,
		["homegrown_prospect", "key_star", "wealthy_seller", "domestic_rival"])
	var deal_id := TestRationaleScreen.sign_deal(season.save, seller, buyer, player, raw, DATE)
	assert_true(deal_id != "", "the pricing probe deal did not sign")
	var screen := TestRationaleScreen.new(season)
	screen.deal_id = deal_id
	var view := LeagueMarketDealView.deal(screen)
	var expected := "Seller pricing: Prized homegrown prospect · Key first-XI player · Wealthy seller — no pressure to sell · Direct domestic rival premium."
	assert_eq(str(view.get("briefing_pricing", "")), expected,
		"the deal view lost the seller pricing line")
	var sheet := LeagueDealSheet.new()
	for vp in [Vector2(1600, 900), Vector2(360, 640)]:
		var items: Array = sheet.layout(vp, view)
		var why := _note(items, str(view.get("briefing_rationale", "")))
		assert_false(why.is_empty(), "the deal briefing rationale vanished at %s" % str(vp))
		assert_true(bool(why.get("wrap", false)),
			"the deal briefing rationale did not wrap at %s" % str(vp))
		var pricing := _note(items, expected)
		assert_false(pricing.is_empty(), "the deal briefing pricing vanished at %s" % str(vp))
		assert_true(bool(pricing.get("wrap", false)),
			"the deal briefing pricing did not wrap at %s" % str(vp))
		if int(vp.x) <= 400:
			assert_gt((pricing["rect"] as Rect2).size.y, SheetLane.NOTE_H,
				"the narrow deal pricing note stayed single-line")
		assert_false((why["rect"] as Rect2).intersects(pricing["rect"] as Rect2),
			"the deal briefing notes overlapped at %s" % str(vp))
