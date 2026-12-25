extends GdToolsTest


const SAVE_DIR := "saves_afc_hub_ui"
const CACHE_DIR := "cache_afc_hub_ui"
const FRESH_SNAP := "_afc_hub_fresh.sqlite"
const DONE_SNAP := "_afc_hub_done.sqlite"
const DESK := Vector2(1600, 900)
const PHONE := Vector2(390, 844)

var pristine_ready := false
var opened: Array = []
var save_path := ""


class FakeState extends RefCounted:
	var europe := {}
	var rules := {"target": "", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}


class Fake extends RefCounted:
	const MODE_TABLE := "table"
	const MODE_RULES := "rules"
	const MODE_EUROPE := "europe"
	const MODE_EUROPE_STAGE := "europe_stage"
	const MODE_CONMEBOL := "conmebol"
	const MODE_CONMEBOL_STAGE := "conmebol_stage"
	const MODE_AFC := "afc"
	const MODE_AFC_STAGE := "afc_stage"

	var season = null
	var touch := false
	var mode := "hub"
	var state := FakeState.new()
	var pages = null
	var refreshes := 0

	func _init() -> void:
		pages = self
		state.europe = {"comp": "", "tab": "", "round": ""}

	func refresh() -> void:
		refreshes += 1

	func push_page() -> void:
		pass


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var fresh := TestAfcMint.create("_afc_hub_fresh", 2294)
	assert_not_null(fresh, "the fresh AFC pristine was not created")
	TestSeasonMint.snapshot(fresh, save_path, FRESH_SNAP)
	TestAfcMint.finish(fresh)
	TestSeasonMint.snapshot(fresh, save_path, DONE_SNAP)
	fresh.close()
	pristine_ready = true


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
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fake(name: String, snap: String, touch: bool = false) -> Fake:
	assert_true(pristine_ready, "the AFC pristines were never snapped")
	var season := TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	var fake := Fake.new()
	fake.season = season
	fake.touch = touch
	return fake


func _ids(items: Array) -> Array:
	var out: Array = []
	for item in items:
		out.append(str(item.get("id", "")))
	return out


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == kind:
			out.append(item)
	return out


func _assert_fits(items: Array, vp: Vector2, what: String) -> void:
	for item in items:
		var rect: Rect2 = item.get("rect", Rect2())
		if str(item.get("id", "")) == "back" or rect.size.x <= 0.0:
			continue
		assert_gte(rect.position.x, 0.0, "%s: %s starts off screen" % [what, item.get("kind")])
		assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
			"%s: %s overflows the width" % [what, item.get("kind")])


func test_the_afc_hub_lays_out_both_cards_and_the_nights() -> void:
	var fake := _fake("afc_hub_cards", FRESH_SNAP)
	var view: Dictionary = LeagueAfcView.hub(fake)
	var cards: Array = view.get("cards", [])
	assert_eq(cards.size(), 2, "the AFC hub did not card both competitions")
	assert_eq(str(cards[0].get("id", "")), "ACLE", "ACL Elite is not the first card")
	assert_eq(str(cards[1].get("id", "")), "ACL2", "ACL Two is not the second card")
	assert_true(view.has("tonight"), "the hub lost tonight's AFC fixtures")
	var sheet := LeagueAfcSheet.new()
	var items: Array = sheet.hub_layout(DESK, view)
	var ids := _ids(items)
	for door in ["afc:comp:ACLE", "afc:comp:ACL2", "rules:qualification", "continue"]:
		assert_true(ids.has(door), "the AFC hub lost %s" % door)
	assert_eq(sheet.afc_layer(), sheet.body, "the hub does not paint on its body layer")
	view["touch"] = true
	var phone: Array = sheet.hub_layout(PHONE, view)
	for card in _of_kind(phone, "europe_card"):
		assert_gte((card["rect"] as Rect2).size.y, 44.0, "an AFC card is under a finger")
	_assert_fits(_of_kind(phone, "europe_card"), PHONE, "phone hub")
	var empty: Array = sheet.hub_layout(PHONE, LeagueAfcView.hub(Fake.new()))
	assert_eq(_of_kind(empty, "europe_card").size(), 0, "a blank screen grew AFC cards")
	assert_gte(_of_kind(empty, "note").size(), 1, "a blank AFC hub does not say why")


func test_the_acle_league_stage_bands_eight_per_zone() -> void:
	var fake := _fake("afc_hub_acle", DONE_SNAP)
	fake.state.europe["comp"] = "ACLE"
	var view: Dictionary = LeagueAfcView.stage(fake)
	assert_eq(str(view.get("tab", "")), "table", "the stage does not open on the tables")
	assert_eq(str((view["tabs"] as Array)[0].get("label", "")), "LEAGUE STAGE",
		"ACL Elite's table tab is not the league stage")
	var zones: Array = view.get("zones", [])
	assert_eq(zones.size(), 2, "ACL Elite lost a zone")
	for zone in zones:
		var rows: Array = (zone["blocks"] as Array)[0]["rows"]
		assert_eq(rows.size(), 16, "%s does not table 16 clubs" % zone["id"])
		for row in rows:
			var top: bool = int(row["position"]) <= 8
			assert_eq(str(row["band"]), "acle" if top else "out",
				"%s position %d sits in the wrong band" % [zone["id"], int(row["position"])])
			assert_ne(str(row.get("club_name", "")), "", "a table row lost its club name")
	var sheet := LeagueAfcSheet.new()
	var desk: Array = sheet.stage_layout(DESK, view)
	assert_eq(sheet.afc_layer(), sheet.stage_board, "the stage does not paint on its board")
	var heads := _of_kind(desk, "eu_head")
	assert_eq(heads.size(), 2, "the desk stage lost a zone head")
	assert_gt((heads[1]["rect"] as Rect2).position.y, (heads[0]["rect"] as Rect2).end.y,
		"the desk zones do not stack West over East")
	assert_eq(_of_kind(desk, "eu_row").size(), 32, "the desk stage lost a table row")
	assert_true(_ids(desk).has("rules:competition:ACLE"), "the stage lost QUALIFICATION")
	view["touch"] = true
	var phone: Array = sheet.stage_layout(PHONE, view)
	var phone_heads := _of_kind(phone, "eu_head")
	assert_gt((phone_heads[1]["rect"] as Rect2).position.y,
		(phone_heads[0]["rect"] as Rect2).end.y, "the phone zones do not stack")
	assert_true(bool(phone_heads[0].get("sticky", false)), "a stacked zone head is not sticky")
	for row in _of_kind(phone, "eu_row"):
		assert_gte((row["rect"] as Rect2).size.y, 44.0, "a phone table row is under a finger")
	_assert_fits(phone, PHONE, "phone ACLE tables")


func test_the_acl2_groups_split_west_and_east() -> void:
	var fake := _fake("afc_hub_acl2", DONE_SNAP)
	fake.state.europe["comp"] = "ACL2"
	var view: Dictionary = LeagueAfcView.stage(fake)
	assert_eq(str((view["tabs"] as Array)[0].get("label", "")), "GROUP STAGE",
		"ACL Two's table tab is not the group stage")
	var zones: Array = view.get("zones", [])
	var captions: Array = []
	for zone in zones:
		for block in zone["blocks"]:
			captions.append("%s:%s" % [zone["id"], block["caption"]])
			assert_eq((block["rows"] as Array).size(), 4, "%s is not four clubs" % block["caption"])
			for row in block["rows"]:
				assert_eq(str(row["band"]), "r16" if int(row["position"]) <= 2 else "out",
					"%s banded the wrong qualifiers" % block["caption"])
	assert_eq(captions, ["west:GROUP A", "west:GROUP B", "west:GROUP C", "west:GROUP D",
		"east:GROUP E", "east:GROUP F", "east:GROUP G", "east:GROUP H"],
		"the ACL Two groups are not A–D West and E–H East")
	var phone: Array = LeagueAfcStage.layout(PHONE, view, 80.0)
	assert_eq(_of_kind(phone, "eu_row").size(), 32, "the phone groups lost a row")
	_assert_fits(phone, PHONE, "phone ACL2 groups")


func test_the_knockout_tab_reads_zone_rounds_and_the_finals() -> void:
	var fake := _fake("afc_hub_ko", DONE_SNAP)
	fake.state.europe = {"comp": "ACLE", "tab": "bracket", "round": ""}
	var elite: Dictionary = LeagueAfcView.stage(fake)
	assert_eq((elite.get("zones", []) as Array).size(), 0, "the bracket tab still built tables")
	var sections: Array = elite.get("sections", [])
	assert_eq(sections.size(), 3, "ACL Elite does not show West, East and the Finals")
	assert_eq(str(sections[2]["label"]), "FINALS · WEST v EAST", "the Finals lost their label")
	for zone in [0, 1]:
		var r16: Array = (sections[zone]["rounds"] as Array).filter(
			func(r: Dictionary) -> bool: return str(r["id"]) == "R16")
		assert_eq(r16.size(), 1, "%s has no Round of 16" % sections[zone]["id"])
		assert_eq((r16[0]["ties"] as Array).size(), 4, "a zone R16 is not four ties")
		for tie in r16[0]["ties"]:
			assert_eq(str(tie["zone"]), str(sections[zone]["id"]), "a tie crossed zones")
	var finals: Array = []
	for round in sections[2]["rounds"]:
		finals.append("%s:%d" % [round["id"], (round["ties"] as Array).size()])
	assert_eq(finals, ["QF:4", "SF:2", "F:1"], "the centralised Finals lost a round")
	var quarter: Dictionary = (sections[2]["rounds"] as Array)[0]["ties"][0]
	assert_ne(str(quarter["zone"]), LeagueAfcSeeds.zone_of(str(quarter["away"])),
		"a Finals quarter-final is not East v West")
	assert_true(str(quarter["report_leg"]).begins_with("afc-ACLE-QF-"),
		"a played tie lost its report leg")
	var desk: Array = LeagueAfcStage.layout(DESK, elite, 80.0)
	var cols := _of_kind(desk, "eu_col")
	var last: Array = cols.slice(cols.size() - 3)
	assert_eq((last[0]["rect"] as Rect2).position.y, (last[2]["rect"] as Rect2).position.y,
		"the desk Finals do not sit on one row")
	elite["touch"] = true
	var phone: Array = LeagueAfcStage.layout(PHONE, elite, 80.0)
	_assert_fits(phone, PHONE, "phone ACLE knockout")
	for tie in _of_kind(phone, "eu_tie"):
		assert_gte((tie["rect"] as Rect2).size.y, 44.0, "a phone tie is under a finger")
	fake.state.europe["comp"] = "ACL2"
	var two: Array = LeagueAfcView.stage(fake).get("sections", [])
	var west: Array = []
	for round in two[0]["rounds"]:
		west.append(str(round["id"]))
	assert_eq(west.slice(west.size() - 3), ["R16", "QF", "SF"],
		"the ACL Two West knockout lost a round")
	assert_eq(str(two[2]["label"]), "FINAL · WEST v EAST", "the ACL Two final lost its label")
	assert_eq(((two[2]["rounds"] as Array)[0]["ties"] as Array).size(), 1,
		"the ACL Two final is not one tie")


func test_an_undrawn_stage_says_so() -> void:
	var fake := _fake("afc_hub_undrawn", FRESH_SNAP)
	var view: Dictionary = LeagueAfcView.stage(fake)
	assert_eq(str(view.get("comp", "")), "ACLE", "the stage does not default to ACL Elite")
	var items: Array = LeagueAfcStage.layout(DESK, view, 80.0)
	assert_eq(_of_kind(items, "eu_row").size(), 0, "an undrawn stage tabled clubs")
	assert_gte(_of_kind(items, "note").size(), 1, "an undrawn stage does not say so")
	fake.state.europe["tab"] = "bracket"
	var bracket: Array = LeagueAfcStage.layout(DESK, LeagueAfcView.stage(fake), 80.0)
	assert_gte(_of_kind(bracket, "note").size(), 1, "an undrawn Finals section does not say so")


func test_the_actions_route_the_hub_stage_and_tabs() -> void:
	var fake := _fake("afc_hub_actions", FRESH_SNAP)
	LeagueAfcActions.open(fake)
	assert_eq(fake.mode, "afc", "open did not enter the AFC hub")
	assert_true(LeagueAfcActions.press(fake, "afc:comp:ACL2"), "a card press was not claimed")
	assert_eq(fake.mode, "afc_stage", "a card press did not open the stage")
	assert_eq(str(fake.state.europe["comp"]), "ACL2", "the stage lost its competition")
	assert_true(LeagueAfcActions.press(fake, "afc:tab:bracket"), "a tab press was not claimed")
	assert_eq(str(fake.state.europe["tab"]), "bracket", "the tab press did not switch tabs")
	assert_false(LeagueAfcActions.press(fake, "other"), "an unknown id was claimed")
	LeagueAfcActions.open_stage(fake, "")
	assert_eq(str(fake.state.europe["comp"]), "ACL2", "an empty open moved the competition")
	for mode in ["afc", "afc_stage"]:
		fake.mode = mode
		var view: Dictionary = LeagueView.build(fake)
		assert_eq(str(view.get("screen", "")), mode, "%s did not build through the table" % mode)
	var blank := Fake.new()
	LeagueAfcActions.open(blank)
	assert_eq(blank.mode, "hub", "a blank screen opened the AFC hub")
	var panel := LeaguePanel.new()
	panel.afc_on = false
	assert_false(_ids(panel.items()).has("nav:afc"), "the drawer offers AFC on a save without it")
	panel.afc_on = true
	assert_true(_ids(panel.items()).has("nav:afc"), "the drawer lost the AFC door")
	assert_true(ResourceLoader.exists("res://assets/icons/league/afc.png"),
		"the AFC drawer icon is missing")


func _texts(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		out.append_array(_texts(child))
	return out


func test_a_competition_head_routes_an_afc_cup_to_its_stage_hub() -> void:
	var fake := _fake("afc_router", FRESH_SNAP)
	assert_eq(LeagueCompDoors.door_of("ACLE", fake.season.save), "comp:ACLE",
		"the AFC cup offered no competition door")
	assert_true(LeagueCompDoors.press(fake, "comp:ACLE"),
		"the AFC competition head was not claimed")
	assert_eq(fake.mode, "afc_stage", "the AFC competition head opened another screen")
	assert_eq(str(fake.state.europe.get("comp", "")), "ACLE",
		"the AFC competition head opened another cup")


func test_the_qualification_door_opens_the_afc_rules() -> void:
	var fake := _fake("afc_hub_rules", FRESH_SNAP)
	fake.mode = fake.MODE_AFC
	assert_true(LeagueRulesDoors.press(fake, "rules:qualification"),
		"the hub QUALIFICATION chip did not answer")
	assert_eq(fake.mode, fake.MODE_RULES, "QUALIFICATION did not open the rules screen")
	assert_eq(str(fake.state.rules.get("target", "")), "ACLE",
		"the AFC hub QUALIFICATION door opened another competition")
	assert_ne(str(fake.state.rules.get("club_id", "")), "",
		"the rules screen lost its focused club")
	fake.mode = fake.MODE_AFC_STAGE
	fake.state.europe["comp"] = "ACL2"
	assert_true(LeagueRulesDoors.press(fake, "rules:competition:ACL2"),
		"the stage QUALIFICATION chip did not answer")
	assert_eq(str(fake.state.rules.get("target", "")), "ACL2",
		"the ACL Two stage QUALIFICATION door opened another competition")
	fake.mode = fake.MODE_AFC
	fake.state.europe["comp"] = "ACL2"
	assert_true(LeagueRulesDoors.press(fake, "rules:qualification"),
		"the hub QUALIFICATION chip did not answer after the stage")
	assert_eq(str(fake.state.rules.get("target", "")), "ACLE",
		"the hub QUALIFICATION door followed a stale stage competition")


func test_the_afc_rules_screen_builds_its_rounds_and_field() -> void:
	var fake := _fake("afc_rules_screen", FRESH_SNAP)
	fake.mode = fake.MODE_AFC
	LeagueRulesDoors.press(fake, "rules:qualification")
	var view: Dictionary = LeagueRulesSheet.new().view(fake)
	var described: Dictionary = view.get("described", {})
	assert_true(bool(described.get("ok", false)), "the AFC rules did not describe")
	assert_true(str(described.get("title", "")).contains("AFC"),
		"the rules screen named another competition: %s" % str(described.get("title", "")))
	assert_eq(str(described.get("subtitle", "")), "AFC", "the rules lost the AFC subtitle")
	assert_true((described.get("special", []) as Array).has(
		"WEST AND EAST MEET ONLY IN THE CENTRALISED FINALS"),
		"the ACL Elite rules lost the zone note")
	var projected: Dictionary = view.get("projected", {})
	assert_true(bool(projected.get("ok", false)), "the AFC rules did not project")
	assert_eq((projected.get("rows", []) as Array).size(), 36,
		"the ACLE rules screen lost its field")
	for vp in [DESK, PHONE]:
		fake.touch = vp == PHONE
		view["touch"] = fake.touch
		var items: Array = LeagueRulesSheet.new().layout(vp, view)
		assert_eq(_of_kind(items, "rules_row").size(), 36,
			"the ACLE rules screen lost a club row at %s" % vp)
		assert_eq(_of_kind(items, "empty").size(), 0,
			"the ACLE rules screen said it had no table at %s" % vp)
		_assert_fits(items, vp, "AFC rules screen")
	var acl2: Dictionary = CompetitionProjectionRules.describe(fake.season, "ACL2")
	assert_true(bool(acl2.get("ok", false)), "ACL Two did not describe")
	assert_eq(int((acl2.get("structure", {}) as Dictionary).get("groups", 0)), 8,
		"ACL Two lost its eight groups")
	var two: Dictionary = CompetitionProjection.project(fake.season, "ACL2")
	assert_eq((two.get("rows", []) as Array).size(), 31,
		"ACL Two lost its field")


func test_the_continental_honours_podium_lists_both_afc_winners() -> void:
	var fake := _fake("afc_hub_honours", DONE_SNAP)
	var state: Dictionary = LeagueSeasonState.build(fake.season)
	var continental: Array = state.get("continental", [])
	var named := {}
	for source in continental:
		var row: Dictionary = source
		named[str(row.get("id", ""))] = str(row.get("winner_name", ""))
	for cid in LeagueAfc.IDS:
		var champion := TestAfcMint.champion(str(cid))
		assert_ne(champion, "", "%s crowned nobody" % cid)
		assert_eq(str(named.get(str(cid), "")), LeagueUefa.club_name(champion),
			"%s winner is not in the podium honours" % cid)
	var view: Dictionary = LeaguePodiumView.build(fake, state, {})
	assert_eq((view.get("continental", []) as Array).size(), continental.size(),
		"the podium view dropped the continental honours")
	var sheet := LeaguePodiumSheet.new()
	sheet.layout(DESK, view)
	var joined := "\n".join(PackedStringArray(_texts(sheet.body)))
	assert_true(joined.contains("CONTINENTAL HONOURS"), "the podium lost its honours block")
	for cid in LeagueAfc.IDS:
		var champion := TestAfcMint.champion(str(cid))
		assert_true(joined.contains(LeagueUefa.club_name(champion)),
			"the podium lost the %s winner" % cid)
