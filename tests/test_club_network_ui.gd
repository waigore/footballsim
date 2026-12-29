extends GdToolsTest

const VIEWPORTS := [Vector2(1600, 900), Vector2(390, 844)]
const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("club_network_ui_2255")


func after_all() -> void:
	WikiLinkDoors.reset()
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _network(name: String):
	var season = _fresh(name)
	ClubLinkSeed.ensure(season.save)
	WikiLinkDoors.reset()
	return season


func _door_ids(blocks: Array) -> Array:
	var out: Array = []
	for block in blocks:
		if str((block as Dictionary).get("k", "")) == "door":
			for item in (block as Dictionary).get("items", []):
				out.append(str((item as Dictionary).get("id", "")))
	return out


func _texts(blocks: Array) -> Array:
	var out: Array = []
	for block in blocks:
		var row: Dictionary = block
		if row.has("text"):
			out.append(str(row["text"]))
		for item in row.get("items", []):
			if item is Dictionary:
				out.append(str((item as Dictionary).get("text", "")))
			elif item is Array:
				out.append("%s %s" % [str((item as Array)[0]), str((item as Array)[1])])
		for line in row.get("rows", []):
			out.append(" | ".join(PackedStringArray((line as Dictionary).get("cells", []))))
	return out


func test_the_club_page_lists_the_network_with_doors() -> void:
	_network("page")
	var link := ClubLinks.between("ENG-MCI1", "ESP-GIR1")
	var page := WikiTeam.page("ESP-GIR1")
	var blocks: Array = page["blocks"]
	var texts := _texts(blocks)
	var section := texts.filter(func(t) -> bool: return str(t).begins_with("NETWORK"))
	assert_eq(section.size(), 1, "the club page lost its NETWORK section")
	assert_true(texts.any(func(t) -> bool:
		return str(t).begins_with("SISTER | MANCHESTER CITY | MULTI-CLUB")),
		"Girona's sister link to City is missing")
	var doors := _door_ids(blocks)
	assert_true(doors.has("link:end:" + str(link["id"])), "the END door is missing")
	assert_true(doors.has("link:fo:" + str(link["id"])), "the FIRST OPTION door is missing")
	assert_true(doors.has("link:pick:ESP-GIR1"), "the PICK AS PARENT door is missing")


func test_doors_forge_toggle_cycle_and_end_a_link() -> void:
	_network("doors")
	var parent := "POR-SLB1"
	var feeder := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'CPA' ORDER BY id LIMIT 1;").get("id", ""))
	if feeder == "":
		feeder = str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'APD' ORDER BY id DESC LIMIT 1;").get("id", ""))
	PLDatabase.execute("DELETE FROM club_link WHERE parent_club_id = ? OR feeder_club_id = ?;",
		[feeder, feeder])
	assert_true(WikiLinkDoors.act("pick", parent, DATE), "picking a parent failed")
	var doors := _door_ids(WikiTeamNetwork.blocks(feeder))
	assert_true(doors.has("link:forge:affiliation:" + feeder), "the forge doors did not appear")
	assert_true(WikiLinkDoors.act("forge", "affiliation:" + feeder, DATE), "the forge door failed")
	var link := ClubLinks.between(parent, feeder)
	assert_eq(str(link.get("kind", "")), ClubLinks.AFFILIATION, "the forged link is missing")
	assert_eq(str(link.get("origin", "")), "god", "the forged link is not a god action")
	assert_eq(WikiLinkDoors.picked, "", "the pick survived a forge")
	var link_id := str(link["id"])
	var option := int(link.get("first_option", 0))
	WikiLinkDoors.act("fo", link_id, DATE)
	assert_ne(int(ClubLinks.read(link_id).get("first_option", 0)), option,
		"FIRST OPTION did not toggle")
	var seen: Array = []
	for step in range(ClubLinks.ceiling() + 1):
		WikiLinkDoors.act("loans", link_id, DATE)
		seen.append(int(ClubLinks.read(link_id).get("max_pair_loans", -1)))
		if seen.back() == 0:
			break
	assert_eq(int(seen.back()), 0, "the loan door does not cycle back to the default: %s" % [seen])
	assert_lte(int(seen.max()), ClubLinks.ceiling(), "the loan door passed the ceiling")
	WikiLinkDoors.act("loans", link_id, DATE)
	assert_eq(int(ClubLinks.read(link_id).get("max_pair_loans", 0)), 1, "the loan door did not step")
	WikiLinkDoors.act("end", link_id, DATE)
	assert_eq(str(ClubLinks.read(link_id).get("status", "")), ClubLinks.ENDED, "END did not end it")


func test_a_refused_forge_prints_the_reason() -> void:
	_network("refuse")
	WikiLinkDoors.act("pick", "ENG-MCI1", DATE)
	WikiLinkDoors.act("forge", "affiliation:ESP-GIR1", DATE)
	assert_eq(WikiLinkDoors.notice, "THE TWO CLUBS ALREADY SHARE AN ACTIVE LINK",
		"a duplicate forge did not explain itself")
	assert_true(_texts(WikiTeamNetwork.blocks("ESP-GIR1")).has(
		"FORGE THE TWO CLUBS ALREADY SHARE AN ACTIVE LINK"), "the refusal is not on the page")
	assert_false(WikiLinkDoors.press(null, "nope"), "a malformed door was accepted")


func test_the_transfer_hub_paints_a_pipelines_lane() -> void:
	var sheet := LeagueTransferSheet.new()
	var view := {"windows": [], "news": [], "free_agents": [], "movers": [],
		"pipelines": [{"hub_id": "ENG-MCI1", "label": "CITY FOOTBALL GROUP", "clubs": 5,
			"hub_abbr": "MCI", "partners": "GIR · PAL"}],
		"corridors": [{"from_country": "BRA", "to_country": "POR", "deals": 14, "fee": 68000000}]}
	for vp in VIEWPORTS:
		var ids: Array = []
		var captions: Array = []
		for item in sheet.layout(vp, view):
			ids.append(str(item.get("id", "")))
			if str(item.get("kind", "")) == "caption":
				captions.append(str(item.get("label", "")))
		assert_true(captions.has("PIPELINES  ·  NETWORKS & CORRIDORS"),
			"the pipelines lane is missing at %s" % vp)
		assert_true(ids.has("club:ENG-MCI1"), "the network row does not open its hub at %s" % vp)
	var empty := {"windows": [], "news": [], "free_agents": [], "movers": []}
	for item in sheet.layout(VIEWPORTS[0], empty):
		assert_ne(str(item.get("label", "")), "PIPELINES  ·  NETWORKS & CORRIDORS",
			"an empty pipelines lane kept its heading")


func test_first_option_badges_the_bid_and_the_news() -> void:
	var note := MarketWarView.bid_note({"fee": 10, "first_option": true}, true, "", 0)
	assert_eq(note, "LEAD · FIRST OPTION", "the war view lost the FIRST OPTION badge")
	assert_eq(MarketWarView.bid_note({"fee": 10}, true, "", 0), "LEAD", "a plain bid grew a badge")
	var line: Dictionary = MarketWarView.timeline([{"kind": "first_option", "bidder_id": ""}])[0]
	assert_eq(str(line["label"]), "FIRST OPTION", "the war timeline printed a raw event kind")
	assert_eq(LeagueInterestNewsCopy.stage_line("bid_raised", "first_option", {}, "Benfica", ""),
		"FIRST OPTION — Benfica matched the lead", "the news stage lost FIRST OPTION")
	assert_eq(LeagueInterestNewsCopy.outcome_line("bid_raised", "first_option", {}),
		"FIRST OPTION · matched", "the news outcome lost FIRST OPTION")
	assert_eq(LeagueInterestNewsCopy.outcome_line("bid_raised", "", {}), "Bid raised",
		"a plain raise changed copy")

func test_the_pipeline_flow_line_points_at_the_other_club() -> void:
	var sale := {"id": "deal:flow:1", "kind": "permanent", "fee": 30000000, "sell_on": 0.2,
		"from_club_id": "ESP-GIR1", "to_club_id": "ENG-MCI1", "to_name": "Manchester City"}
	assert_eq(WikiTeamNetwork.flow_line(sale, "ESP-GIR1"), "→ MANCHESTER CITY", "the arrow is wrong")
	assert_true(WikiTeamNetwork.flow_fee(sale).ends_with("+ 20%"), "the sell-on fell off the fee")


func _deal(id: String, from_club: String, to_club: String, fee: int, season_index: int,
		kind: String = "permanent") -> void:
	var player := str(PLDatabase.row("SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[from_club]).get("id", ""))
	PLDatabase.execute(
		"INSERT INTO deal (id, kind, season_index, state, from_club_id, to_club_id, player_id, "
		+ "fee, sell_on, signed_on) VALUES (?, ?, ?, 'signed', ?, ?, ?, ?, 0.2, ?);",
		[id, kind, season_index, from_club, to_club, player, fee, DATE])


func test_the_pipeline_table_sorts_by_partner_and_fee_numeric() -> void:
	var season = _network("pipeline sort")
	var index: int = season.save.season_index()
	_deal("deal:sort:1", "ESP-GIR1", "ENG-MCI1", 30000000, index)
	_deal("deal:sort:2", "ENG-MCI1", "ESP-GIR1", 0, index, "loan")
	var page := WikiModel.page(WikiModel.TEAM, "ESP-GIR1")
	var tables := WikiTableChecks.tables(self, "team", page)
	assert_true(tables.has("team.pipeline"), "the pipeline table lost its team.pipeline id")
	var block: Dictionary = tables["team.pipeline"]
	var fee_keys := WikiTableChecks.sorted_keys(self, block, "fee", "desc")
	assert_eq(fee_keys.size(), 2, "the pipeline table lost a move")
	assert_eq(int(fee_keys[0]), 30000000, "a paid move did not rank above a loan")
	assert_null(fee_keys[1], "a loan fee was not an empty key")
	WikiTableChecks.sorted_keys(self, block, "move", "asc")
	var idx := (block.get("col_ids", []) as Array).find("move")
	for raw in block.get("rows", []):
		var key := str(((raw as Dictionary)["sort_keys"] as Array)[idx])
		assert_eq(key, "Manchester City", "the move key did not use the partner club name")
	WikiTableChecks.sorted_keys(self, block, "player", "asc")
