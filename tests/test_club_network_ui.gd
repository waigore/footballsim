extends GdToolsTest

const DATE := "2026-08-20"
const PIN_LABELS := ["PICK AS PARENT", "PICKED AS PARENT", "AFFILIATE TO", "PACT WITH",
	"SISTER OF", "CANCEL", "FIRST OPTION", "LOANS", "END", "FORGE"]

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("club_network_ui_2255")


func after_all() -> void:
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _network(name: String):
	var season = _fresh(name)
	ClubLinkSeed.ensure(season.save)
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


func test_the_club_page_lists_the_network_read_only() -> void:
	_network("page")
	var page := WikiTeam.page("ESP-GIR1")
	var blocks: Array = page["blocks"]
	var texts := _texts(blocks)
	var section := texts.filter(func(t) -> bool: return str(t).begins_with("NETWORK"))
	assert_eq(section.size(), 1, "the club page lost its NETWORK section")
	assert_true(texts.any(func(t) -> bool:
		return str(t).begins_with("SISTER | MANCHESTER CITY | MULTI-CLUB")),
		"Girona's sister link to City is missing")
	var network_blocks := WikiTeamNetwork.blocks("ESP-GIR1")
	assert_eq(_door_ids(network_blocks), [], "the network tab still offers doors")
	assert_false(network_blocks.any(func(b) -> bool:
		return str((b as Dictionary).get("k", "")) == "door"),
		"the network tab emitted a door block")
	for label in PIN_LABELS:
		assert_false(texts.has(str(label)), "the removed control %s survived" % str(label))


func test_an_unlinked_club_explains_its_empty_network() -> void:
	_network("empty")
	var row := PLDatabase.row(
		"SELECT c.id FROM club c WHERE NOT EXISTS (SELECT 1 FROM club_link l "
		+ "WHERE l.status = 'active' AND (l.parent_club_id = c.id "
		+ "OR l.feeder_club_id = c.id)) ORDER BY c.id LIMIT 1;")
	var club_id := str(row.get("id", ""))
	assert_ne(club_id, "", "the fixture has every club linked")
	var blocks := WikiTeamNetwork.blocks(club_id)
	var texts := _texts(blocks)
	assert_true(texts.has("NETWORK  ·  ACTIVE LINKS (0)"), "the empty heading is missing")
	assert_true(texts.has(WikiTeamNetwork.EMPTY_NOTE), "the empty note is missing")
	assert_false(blocks.any(func(b) -> bool: return str((b as Dictionary).get("k", "")) == "table"),
		"an unlinked club still shows a table")
	assert_eq(_door_ids(blocks), [], "an unlinked club still shows doors")
	for label in PIN_LABELS:
		assert_false(texts.has(str(label)), "the removed control %s survived" % str(label))


func test_the_link_door_is_retired_and_no_ui_mutates_links() -> void:
	assert_false(WikiDoors.ROUTES.has("link:"), "the link: door is still routed")
	assert_false(WikiDoors.press(null, "link:pick:ESP-GIR1"), "a link door was accepted")
	assert_false(WikiDoors.press(null, "link:end:link:ESP-GIR1:ENG-MCI1:1"),
		"an end door was accepted")
	var source := FileAccess.get_file_as_string("res://scripts/ui/wiki_team_network.gd")
	assert_false(source.contains("FORGE_KINDS"), "FORGE_KINDS survived")
	assert_false(source.contains("WikiLinkDoors"), "WikiLinkDoors survived")
	for name in DirAccess.get_files_at("res://scripts/ui"):
		var file := str(name)
		if not file.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://scripts/ui/" + file)
		for call in ["ClubLinks.forge", "ClubLinks.edit", "ClubLinks.end"]:
			assert_false(text.contains(call), "%s calls %s" % [file, call])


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
	var page := WikiTeam.page("ESP-GIR1")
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
