extends GdToolsTest

const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("club_links_2255")


func after_all() -> void:
	WikiLinkDoors.reset()
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(index: int) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET ?;",
		[index]).get("id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _fund(club_id: String) -> void:
	PLDatabase.execute("UPDATE club_finance SET cash = 500000000 WHERE club_id = ?;", [club_id])


func _cash(club_id: String) -> int:
	return int(PLDatabase.row("SELECT cash FROM club_finance WHERE club_id = ?;",
		[club_id]).get("cash", 0))


func _terms(player_id: String, fee: int) -> Dictionary:
	var wage := int(PLDatabase.row("SELECT wage FROM player_contract WHERE player_id = ? "
		+ "AND status = 'active' LIMIT 1;", [player_id]).get("wage", 0))
	return {"kind": "permanent", "fee": fee,
		"wage": maxi(wage, 50000), "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0, "clause_met": 0}


func test_the_seed_writes_the_real_world_networks_once() -> void:
	var season = _fresh("seed")
	PLDatabase.execute("DELETE FROM club_link;")
	season.save.put_meta(ClubLinkSeed.META_KEY, "")
	var first := ClubLinkSeed.ensure(season.save)
	assert_true(bool(first.get("ok", false)), "the seed did not run")
	assert_gt(int(first.get("links", 0)), 10, "the seed wrote too few links")
	var city := ClubLinks.between("ESP-GIR1", "ENG-MCI1")
	assert_eq(str(city.get("kind", "")), ClubLinks.MULTI, "City Football Group lost Girona")
	assert_eq(str(city.get("group_name", "")), "City Football Group", "the group name was lost")
	assert_eq(str(city.get("origin", "")), "seed", "a seeded link lost its origin")
	var again := ClubLinkSeed.ensure(season.save)
	assert_true(bool(again.get("skipped", false)), "the seed ran twice on one save")
	assert_true(bool(FeederNetworkConstraints.scan("network").get("ok", false)),
		"the seeded network is not well formed")
	assert_false(bool(ClubLinkSeed.ensure(null).get("ok", true)), "a null save seeded links")


func test_forge_refuses_bad_links() -> void:
	_fresh("forge_refusals")
	var a := _club(0)
	var b := _club(1)
	var c := _club(2)
	var cases := [
		[a, a, ClubLinks.PACT, {}, "self_link"],
		["", b, ClubLinks.PACT, {}, "no_club"],
		[a, "XXX-NONE", ClubLinks.PACT, {}, "no_club"],
		[a, b, "franchise", {}, "kind"],
		[a, b, ClubLinks.MULTI, {"max_pair_loans": 5}, "loans"],
		[a, b, ClubLinks.AFFILIATION, {"annual_fee": -1}, "fee"],
		[a, b, ClubLinks.PACT, {"sell_on_rate": 0.6}, "sell_on"],
		[a, b, ClubLinks.AFFILIATION, {"loan_wage_parent": 101}, "wage_share"],
	]
	for item in cases:
		var out := ClubLinks.forge(item[0], item[1], item[2], item[3], DATE)
		assert_eq(str(out.get("code", "")), str(item[4]), "forge %s gave the wrong code" % str(item))
	assert_true(bool(ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {}, DATE).get("ok", false)),
		"a clean affiliation was refused")
	assert_eq(str(ClubLinks.forge(b, a, ClubLinks.PACT, {}, DATE).get("code", "")), "duplicate",
		"a reversed pair was not a duplicate")
	assert_true(bool(ClubLinks.forge(b, c, ClubLinks.AFFILIATION, {}, DATE).get("ok", false)),
		"a chained affiliation was refused")
	assert_eq(str(ClubLinks.forge(c, a, ClubLinks.AFFILIATION, {}, DATE).get("code", "")), "cycle",
		"a retainer loop was forged")
	assert_true(bool(ClubLinks.forge(c, a, ClubLinks.PACT, {}, DATE).get("ok", false)),
		"a pact that closes no retainer loop was refused")


func test_edit_and_end_follow_god_actions() -> void:
	_fresh("edit_end")
	var a := _club(0)
	var b := _club(1)
	var made := ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {}, DATE, "ai")
	var link_id := str(made.get("link", ""))
	var row := ClubLinks.read(link_id)
	assert_eq(int(row.get("annual_fee", 0)), 1200000, "the affiliation lost its default fee")
	assert_eq(int(row.get("first_option", 0)), 1, "the affiliation lost its first option")
	assert_eq(str(row.get("origin", "")), "ai", "the forge lost its origin")
	var edited := ClubLinks.edit(link_id, {"annual_fee": 500000, "max_pair_loans": 2})
	assert_true(bool(edited.get("ok", false)), "a clean edit was refused")
	row = ClubLinks.read(link_id)
	assert_eq(int(row.get("annual_fee", 0)), 500000, "the edit lost the fee")
	assert_eq(str(row.get("origin", "")), "god", "an edited link is not marked god")
	assert_eq(str(ClubLinks.edit(link_id, {"max_pair_loans": 9}).get("code", "")), "loans",
		"an off-band edit was written")
	assert_eq(ClubLinks.for_club(a).size(), 1, "the club lost its link")
	assert_eq(ClubLinks.first_option_parent(b), a, "the feeder lost its first option parent")
	assert_true(bool(ClubLinks.end(link_id, DATE).get("ok", false)), "the link did not end")
	assert_eq(str(ClubLinks.read(link_id).get("ended_on", "")), DATE, "the end date was lost")
	assert_eq(str(ClubLinks.end(link_id, DATE).get("code", "")), "no_link", "a link ended twice")
	assert_eq(str(ClubLinks.edit(link_id, {}).get("code", "")), "no_link", "an ended link was edited")
	assert_true(ClubLinks.between(a, b).is_empty(), "an ended link still reads active")
	assert_eq(ClubLinks.read(""), {}, "an empty id loaded a link")


func test_a_link_ceiling_overrides_the_pair_loan_cap() -> void:
	_fresh("pair_cap")
	var a := _club(0)
	var b := _club(1)
	assert_eq(ClubLinks.pair_cap(a, b, 2), 2, "an unlinked pair lost the default cap")
	ClubLinks.forge(a, b, ClubLinks.MULTI, {"max_pair_loans": 3}, DATE)
	assert_eq(ClubLinks.pair_cap(b, a, 2), 3, "the link ceiling was not read")
	assert_eq(ClubLinks.ceiling(), 4, "the global link ceiling drifted")
	assert_eq(ClubLinks.pair_key(b, a), ClubLinks.pair_key(a, b), "the pair key is not symmetric")
	assert_true(ClubLinks.partner_set().has(ClubLinks.pair_key(a, b)), "the partner set is empty")
	assert_eq(int(ClubLinks.defaults(ClubLinks.PACT).get("max_pair_loans", -1)), 0,
		"the pact defaults drifted")
	assert_eq(ClubLinks.defaults("ghost"), {}, "an unknown kind has defaults")


func test_retainers_post_once_a_season_and_balance() -> void:
	var season = _fresh("retainers")
	PLDatabase.execute("DELETE FROM club_link;")
	var a := _club(0)
	var b := _club(1)
	var c := _club(2)
	_fund(a)
	ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {"annual_fee": 1000}, DATE)
	ClubLinks.forge(a, c, ClubLinks.PACT, {}, DATE)
	var index: int = season.save.season_index()
	var cash_a := _cash(a)
	var cash_b := _cash(b)
	assert_eq(ClubLinkSeason.pay_retainers(index, DATE), 1, "the retainer was not posted")
	assert_eq(ClubLinkSeason.pay_retainers(index, DATE), 0, "the retainer posted twice")
	assert_true(ClubLinkSeason.paid(a, b, index), "the paid check missed the retainer")
	assert_eq(_cash(a), cash_a - 1000, "the parent was not debited")
	assert_eq(_cash(b), cash_b + 1000, "the feeder was not credited")
	assert_true(bool(FeederNetworkConstraints.scan("network").get("ok", false)),
		"a posted retainer breached the network")


func test_renewal_ends_unaffordable_ai_affiliations_only() -> void:
	var season = _fresh("renewal")
	PLDatabase.execute("DELETE FROM club_link;")
	var a := _club(0)
	var b := _club(1)
	var c := _club(2)
	var ai := str(ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {}, DATE, "ai").get("link", ""))
	var god := str(ClubLinks.forge(a, c, ClubLinks.AFFILIATION, {}, DATE, "god").get("link", ""))
	PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;", [a])
	assert_eq(ClubLinkSeason.renew(DATE), 1, "the broke parent kept its ai affiliation")
	assert_eq(str(ClubLinks.read(ai).get("status", "")), ClubLinks.ENDED, "the ai link stayed")
	assert_eq(str(ClubLinks.read(god).get("status", "")), ClubLinks.ACTIVE, "the god link ended")
	var out := ClubLinkSeason.rollover(season.save, season.save.season_index(), DATE)
	assert_true(bool(out.get("ok", false)), "the rollover step failed")
	assert_eq(int(out.get("formed", -1)), 0, "an England-only save formed a South American pact")
	assert_false(bool(ClubLinkSeason.rollover(null, 0, DATE).get("ok", true)),
		"a null save rolled the network")


func test_the_first_option_parent_matches_and_ranks_first() -> void:
	var season = _fresh("first_option")
	PLDatabase.execute("DELETE FROM club_link;")
	var seller := _club(0)
	var buyer := _club(1)
	var parent := _club(2)
	var rival := _club(3)
	_fund(parent)
	_fund(buyer)
	_fund(rival)
	ClubLinks.forge(parent, seller, ClubLinks.AFFILIATION, {}, DATE)
	var player := _player_at(seller)
	var opened_war := MarketWars.open(season.save, buyer, player, _terms(player, 6_000_000), DATE)
	var war_id := str(opened_war.get("war", ""))
	assert_true(war_id != "", "the war did not open: %s" % str(opened_war))
	var held := MarketWarRecords.active_bid(war_id, parent)
	assert_false(held.is_empty(), "the first option parent did not match")
	assert_eq(int(held.get("fee", 0)), 6_000_000, "the parent did not match the lead")
	var war := MarketWarRecords.load(war_id)
	assert_eq(ClubLinkWars.holder(war), parent, "the war lost its option holder")
	assert_eq(ClubLinkWars.invoke(war_id, buyer, DATE), "", "the parent bid twice")
	MarketWars.join(war_id, rival, _terms(player, 9_000_000), DATE)
	ClubLinkWars.meet(war, DATE)
	held = MarketWarRecords.active_bid(war_id, parent)
	assert_eq(int(held.get("fee", 0)), 9_000_000, "the parent did not meet the raised lead")
	var rows := [{"buyer_id": rival, "fee": 9_000_000}, {"buyer_id": parent, "fee": 9_000_000}]
	assert_eq(str((ClubLinkWars.prioritise(war, rows)[0] as Dictionary).get("buyer_id", "")),
		parent, "the matched parent was not ranked first")
	var short := [{"buyer_id": rival, "fee": 9_000_000}, {"buyer_id": parent, "fee": 1}]
	assert_eq(ClubLinkWars.prioritise(war, short), short, "an underbidding parent jumped the queue")
	assert_eq(ClubLinkWars.invoke("ghost", buyer, DATE), "", "a ghost war was invoked")


func test_linked_clubs_are_preferred_as_friendly_opponents() -> void:
	var clubs: Array = []
	for i in range(8):
		clubs.append({"id": "C%02d" % i, "competition_id": "L%d" % (i % 2),
			"nation": "N%d" % (i % 2), "capacity": 30000})
	var links := {ClubLinks.pair_key("C00", "C05"): true}
	var filled := FriendlyPairing.fill_oneoffs(clubs, {}, 11, 0, links)
	var linked := false
	for pair in filled.get("pairs", []):
		var key := ClubLinks.pair_key(str(pair["home"]), str(pair["away"]))
		if links.has(key):
			linked = true
	assert_true(linked, "the linked clubs never met in a friendly")

func _network(name: String):
	var season = _fresh(name)
	ClubLinkSeed.ensure(season.save)
	WikiLinkDoors.reset()
	return season


func _deal(id: String, from_club: String, to_club: String, fee: int, season_index: int,
		kind: String = "permanent") -> void:
	var player := str(PLDatabase.row("SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[from_club]).get("id", ""))
	PLDatabase.execute(
		"INSERT INTO deal (id, kind, season_index, state, from_club_id, to_club_id, player_id, "
		+ "fee, sell_on, signed_on) VALUES (?, ?, ?, 'signed', ?, ?, ?, ?, 0.2, ?);",
		[id, kind, season_index, from_club, to_club, player, fee, DATE])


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


func test_networks_corridors_and_pipeline_flow() -> void:
	var season = _network("flows")
	var networks := ClubLinkFlows.networks()
	var city: Array = networks.filter(func(n) -> bool:
		return str((n as Dictionary).get("hub_id", "")) == "ENG-MCI1")
	assert_eq(city.size(), 1, "City Football Group is not one network")
	assert_gte(int((city[0] as Dictionary)["clubs"]), 3, "the City network lost clubs")
	assert_true(str((city[0] as Dictionary)["partners"]).contains("GIR"), "Girona left City")
	var bulls: Array = networks.filter(func(n) -> bool:
		return str((n as Dictionary).get("id", "")) == "Red Bull")
	assert_eq(str((bulls[0] as Dictionary)["hub_id"]), "GER-RBL1", "Red Bull is not hubbed on Leipzig")
	var index: int = season.save.season_index()
	_deal("deal:flow:1", "ESP-GIR1", "ENG-MCI1", 30000000, index)
	_deal("deal:flow:2", "ENG-MCI1", "ESP-GIR1", 0, index, "loan")
	var moves := ClubLinkFlows.club_moves("ESP-GIR1", index)
	assert_eq(moves.size(), 2, "the pipeline flow missed a linked move")
	var sale: Dictionary = moves.filter(func(m) -> bool:
		return str((m as Dictionary)["id"]) == "deal:flow:1")[0]
	assert_eq(WikiTeamNetwork.flow_line(sale, "ESP-GIR1"), "→ MANCHESTER CITY", "the arrow is wrong")
	assert_true(WikiTeamNetwork.flow_fee(sale).ends_with("+ 20%"), "the sell-on fell off the fee")
	var corridors := ClubLinkFlows.corridors(index, 4)
	var lanes: Array = corridors.map(func(c) -> String:
		return "%s>%s" % [str((c as Dictionary)["from_country"]), str((c as Dictionary)["to_country"])])
	assert_true(lanes.has("ESP>ENG"), "the ESP → ENG corridor is missing")
